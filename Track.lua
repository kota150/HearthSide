-- What a character is waiting for: profession cooldowns, raid and dungeon lockouts, and how long it has been played.
local _, NS = ...
local Safe = NS.Safe
local Track = {}
NS.Track = Track

-- Cooldowns ------------------------------------------------------------------------------------------------------------
-- Read while a profession window is open. One is kept after it runs out, so HearthSide can say it's ready again.
local SHORTEST = 3600 -- anything quicker isn't worth logging in for
function Track.Cooldown(id, skill, name)
  local c, T = NS.me, C_TradeSkillUI
  if not c or not T.GetRecipeCooldown then return end
  local left, _, charges = T.GetRecipeCooldown(id)
  left, charges = Safe(left), Safe(charges)
  local old = c.cooldowns and c.cooldowns[id]
  if type(left) == "number" and (charges or 0) == 0 and left > 0 then
    if left >= SHORTEST or old then
      c.cooldowns = c.cooldowns or {}
      c.cooldowns[id] = { name = name, skill = skill, ready = math.floor(NS.Now() + left) }
    end
  elseif old and old.ready > NS.Now() then old.ready = NS.Now() end
end
-- { name, ready, more } soonest first. Recipes that share a cooldown, like transmutes, count as one.
function Track.Cooldowns(c)
  local all, list = {}, {}
  for id, cd in pairs(c.cooldowns or {}) do
    local p = c.professions and c.professions[cd.skill]
    if p and p.recipes and p.recipes[id] then all[#all + 1] = { id = id, name = cd.name, skill = cd.skill, ready = cd.ready } end
  end
  table.sort(all, function(a, b) if a.ready ~= b.ready then return a.ready < b.ready end return a.id < b.id end)
  for _, cd in ipairs(all) do
    local same
    for _, o in ipairs(list) do if o.skill == cd.skill and math.abs(o.ready - cd.ready) <= 5 then same = o end end
    if same then same.more = same.more + 1 else cd.more = 0; list[#list + 1] = cd end
  end
  return list
end
function Track.CooldownName(cd) return cd.name .. (cd.more > 0 and " and " .. NS.Plural(cd.more, "other") or "") end

-- Lockouts ----------------------------------------------------------------------------------------------------------------
function Track.Lockouts()
  local c = NS.me; if not c or not GetNumSavedInstances then return end
  local list = {}
  for i = 1, Safe(GetNumSavedInstances()) or 0 do
    local name, _, reset, _, locked, extended, _, raid, _, size, bosses, killed = GetSavedInstanceInfo(i)
    name, reset = Safe(name), Safe(reset)
    if name and reset and reset > 0 and (Safe(locked) or Safe(extended)) then
      list[#list + 1] = { name = name, size = Safe(size), raid = Safe(raid) and true or nil, reset = NS.Now() + reset, bosses = Safe(bosses), killed = Safe(killed) }
    end
  end
  table.sort(list, function(a, b) if a.reset ~= b.reset then return a.reset < b.reset end return a.name < b.name end)
  c.lockouts = list
  NS.Changed()
end
NS.On("UPDATE_INSTANCE_INFO", function() NS.Schedule("lockouts", 0.5, Track.Lockouts) end)

-- Time played ----------------------------------------------------------------------------------------------------------------
-- The game only says when asked with /played. From then on, HearthSide adds up the time itself.
NS.On("TIME_PLAYED_MSG", function(total)
  total = Safe(total)
  if NS.me and type(total) == "number" then NS.me.played = total; Track.since = NS.Now(); NS.Changed() end
end)
function Track.Played(c, guid)
  if not c.played then return nil end
  return c.played + (guid == NS.guid and Track.since and NS.Now() - Track.since or 0)
end
NS.On("PLAYER_LOGOUT", function()
  if NS.me and NS.me.played and Track.since then NS.me.played = Track.Played(NS.me, NS.guid); Track.since = NS.Now() end
end)

-- "3 days", "5 hours", "20 minutes".
function NS.Span(seconds)
  seconds = math.max(0, seconds)
  if seconds >= 1.5 * NS.DAY then return NS.Plural(math.floor(seconds / NS.DAY + 0.5), "day") end
  if seconds >= 5400 then return NS.Plural(math.floor(seconds / 3600 + 0.5), "hour") end
  return NS.Plural(math.max(1, math.floor(seconds / 60 + 0.5)), "minute")
end

-- Who needs you ----------------------------------------------------------------------------------------------------------------
-- Other files add reasons with Track.Reason(fn): fn(c, guid, add), where add(weight, text) puts one on the list.
local reasons = {}
function Track.Reason(fn) reasons[#reasons + 1] = fn end
-- { text, weight } heaviest first, and how badly the character needs you: the heaviest counts in full, the rest for a quarter.
function Track.Needs(c, guid)
  local list = {}
  local function add(weight, text) list[#list + 1] = { weight = weight, text = text, order = #list } end
  for _, fn in ipairs(reasons) do fn(c, guid, add) end
  table.sort(list, function(a, b) if a.weight ~= b.weight then return a.weight > b.weight end return a.order < b.order end)
  local score = 0
  for i, r in ipairs(list) do score = score + (i == 1 and r.weight or r.weight / 4) end
  return list, score
end
Track.Reason(function(c, guid, add)
  local now = NS.Now()
  local signs = NS.Signs(c, guid)
  local letters, soonest = NS.Letters(c)
  if signs.red then add(soonest - now < NS.DAY and 120 or 100, "Mail expires in " .. NS.Span(soonest - now))
  elseif letters > 0 then add(25, soonest and NS.Plural(letters, "letter") .. " waiting" or "New mail is waiting") end
  for _, cd in ipairs(Track.Cooldowns(c)) do if cd.ready <= now then add(60, Track.CooldownName(cd) .. ": ready to craft") end end
  for _, note in ipairs(c.todo or {}) do add(50, "To do: " .. note) end
  if signs.bags then add(c.freeSlots == 0 and 45 or 40, c.freeSlots == 0 and "Bags are full" or "Only " .. NS.Plural(c.freeSlots, "free bag slot")) end
  if guid ~= NS.guid then
    for _, l in ipairs(c.lockouts or {}) do if l.reset <= now then add(35, l.name .. " has reset") end end
  end
  local rested = NS.Rested(c, guid)
  if signs.asleep then add(30, "Fully rested") elseif rested and rested >= 50 then add(rested * 0.2, ("Rested: %d%%"):format(rested)) end
end)
-- Everything with a time on it, for everyone: { guid, text, at }, soonest first.
local upcoming = {}
function Track.Upcoming(fn) upcoming[#upcoming + 1] = fn end
function Track.Soon()
  local list, now = {}, NS.Now()
  for _, guid in ipairs(NS.Characters(NS.Visible)) do
    local function add(text, at) if at > now then list[#list + 1] = { guid = guid, text = text, at = at, order = #list } end end
    for _, fn in ipairs(upcoming) do fn(NS.db.characters[guid], add) end
  end
  table.sort(list, function(a, b) if a.at ~= b.at then return a.at < b.at end return a.order < b.order end)
  return list
end
Track.Upcoming(function(c, add)
  for _, cd in ipairs(Track.Cooldowns(c)) do add(Track.CooldownName(cd), cd.ready) end
  for _, l in ipairs(c.lockouts or {}) do add(l.name .. " resets", l.reset) end
  local _, soonest = NS.Letters(c); if soonest then add("Mail expires", soonest) end
end)

NS.Listen("READY", function() if RequestRaidInfo then RequestRaidInfo() end end)
