-- HearthSide: startup, events, slash commands and who this character is.
local ADDON, NS = ...
NS.NAME = "HearthSide"
NS.DAY, NS.MAX_LEVEL = 86400, 60

BINDING_HEADER_HEARTHSIDE = "HearthSide"
BINDING_NAME_HEARTHSIDE_TOGGLE = "Open or close HearthSide"
BINDING_NAME_HEARTHSIDE_CAMP = "Open or close the Gathering"

-- Small helpers ----------------------------------------------------------------------------------------------------
-- The game can mark a value "secret": an addon that compares or stores one gets an error. Treat those as unknown.
function NS.Safe(v)
  if issecretvalue and issecretvalue(v) then return nil end
  return v
end
local Safe = NS.Safe
function NS.Now() return GetServerTime() end
function NS.Print(text) DEFAULT_CHAT_FRAME:AddMessage("|cffe8a33dHearthSide|r: " .. text) end
function NS.Sound(kit) local id = SOUNDKIT and SOUNDKIT[kit]; if id then PlaySound(id) end end
function NS.Plural(n, word) return n .. " " .. word .. (n == 1 and "" or "s") end
function NS.Age(t)
  if not t then return "never" end
  local days = math.floor((NS.Now() - t) / NS.DAY)
  if NS.Now() - t < 3600 then return "just now" end
  if days < 1 then return "today" elseif days == 1 then return "yesterday" end
  return days .. " days ago"
end
function NS.ItemID(link) return type(link) == "string" and tonumber(link:match("item:(%d+)")) or nil end

-- Messages between the addon's own files.
local listeners = {}
function NS.Listen(what, fn) listeners[what] = listeners[what] or {}; table.insert(listeners[what], fn) end
function NS.Fire(what, ...) for _, fn in ipairs(listeners[what] or {}) do fn(...) end end

-- Runs fn once after a delay; asking again before then replaces the earlier request.
local pending = {}
function NS.Schedule(key, delay, fn)
  local token = {}; pending[key] = token
  C_Timer.After(delay, function() if pending[key] == token then pending[key] = nil; fn() end end)
end
function NS.Cancel(key) pending[key] = nil end
-- Many events arrive in bursts; the windows redraw once at the end of one.
function NS.Changed() NS.Schedule("changed", 0.05, function() NS.Fire("CHANGED") end) end

-- Game events: NS.On("EVENT", fn). An event this client doesn't have is skipped.
local frame, handlers = CreateFrame("Frame"), {}
function NS.On(event, fn)
  if not handlers[event] then
    handlers[event] = {}
    if not pcall(frame.RegisterEvent, frame, event) then NS.missingEvents = (NS.missingEvents or "") .. " " .. event end
  end
  table.insert(handlers[event], fn)
end
frame:SetScript("OnEvent", function(_, event, ...)
  if not NS.db and event ~= "ADDON_LOADED" then return end
  for _, fn in ipairs(handlers[event] or {}) do fn(...) end
end)

-- Saved data ---------------------------------------------------------------------------------------------------------
local DEFAULTS = {
  recipeTooltip = true, itemCounts = true, mailPanel = true, style = "figures", altsScene = true, animate = true, savedGear = false,
  craftTooltip = true, breakDown = true, farmList = false,
  minimap = true, minimapAngle = 215, scale = 1, spot = "auto",
}
local function initDB()
  if type(HearthSideDB) ~= "table" then HearthSideDB = {} end
  local db = HearthSideDB
  db.version = db.version or 1
  db.settings, db.unlocked, db.characters = db.settings or {}, db.unlocked or {}, db.characters or {}
  db.gold = db.gold or {}
  db.rules, db.stock = db.rules or {}, db.stock or {}
  db.recipes, db.craft = db.recipes or {}, db.craft or {}
  if db.settings.scene == false then db.settings.style = "list" end -- from before there were three to choose from
  db.settings.scene = nil
  for _, c in pairs(db.characters or {}) do if c.itemLevel == 0 then c.itemLevel = nil end end -- 0.2.0 could save a 0 at login
  for k, v in pairs(DEFAULTS) do if db.settings[k] == nil then db.settings[k] = v end end
  NS.db = db
end

-- Characters ---------------------------------------------------------------------------------------------------------
-- UnitName gives the first name and, on Forever, the surname. Mail needs both.
local function fullName()
  local first, last = UnitName("player")
  first, last = Safe(first), Safe(last)
  if type(first) ~= "string" then return nil end
  if type(last) ~= "string" or last == "" then return first end
  local const = Constants and Constants.CharacterNameSeparatorConsts
  return first .. (const and const.CHARACTERNAME_SURNAME_SEPARATOR or " ") .. last
end
local function rule(name)
  local id = Enum and Enum.GameRule and Enum.GameRule[name]
  return id and C_GameRules and C_GameRules.IsGameRuleActive and C_GameRules.IsGameRuleActive(id) or false
end
function NS.Ruleset()
  if rule("HardcoreRuleset") then return "Hardcore" end
  local pvp, rp = rule("PvPRuleset"), rule("RPRuleset")
  return pvp and rp and "RP-PvP" or pvp and "PvP" or rp and "RP" or "Normal"
end
local function identify()
  local guid, name = Safe(UnitGUID("player")), fullName()
  if not guid or not name then return end
  local c = NS.db.characters[guid] or { created = NS.Now() }
  NS.db.characters[guid] = c
  local _, class = UnitClass("player")
  local _, race, raceID = UnitRace("player")
  c.name, c.class, c.race, c.raceID, c.sex = name, class, race, raceID, UnitSex("player")
  c.level, c.faction, c.ruleset = UnitLevel("player"), UnitFactionGroup("player"), NS.Ruleset()
  -- Where names are only unique per realm, mail stays inside the realm too.
  c.realm = not (RegionalUniqueNamesEnabled and RegionalUniqueNamesEnabled()) and GetRealmName() or nil
  c.seen = NS.Now()
  NS.guid, NS.me = guid, c
end
-- Mail only works between characters with the same group.
function NS.Group(c) return (c.ruleset or "?") .. "|" .. (c.realm or "") .. "|" .. (c.faction or "?") end
function NS.GroupLabel(c) return (c.faction or "?") .. ", " .. (c.ruleset or "?") .. (c.realm and " (" .. c.realm .. ")" or "") end
function NS.SameGroup(a, b) return NS.Group(a) == NS.Group(b) end
function NS.Colored(c, text)
  local color = RAID_CLASS_COLORS and RAID_CLASS_COLORS[c.class or ""]
  return "|c" .. (color and color.colorStr or "ffffffff") .. (text or c.name) .. "|r"
end
function NS.ClassName(c)
  local names = c.sex == 3 and LOCALIZED_CLASS_NAMES_FEMALE or LOCALIZED_CLASS_NAMES_MALE
  return names and names[c.class] or (c.class or "?"):sub(1, 1) .. (c.class or "?"):sub(2):lower()
end
-- GUIDs of the characters that pass keep(c, guid): this character's group first, then by level and name.
function NS.Characters(keep)
  local list, chars = {}, NS.db.characters
  for guid, c in pairs(chars) do if not keep or keep(c, guid) then list[#list + 1] = guid end end
  table.sort(list, function(x, y)
    local a, b = chars[x], chars[y]
    local ga, gb = NS.Group(a), NS.Group(b)
    if ga ~= gb then
      local mine = NS.me and NS.Group(NS.me)
      if ga == mine or gb == mine then return ga == mine end
      return ga < gb
    end
    if a.level ~= b.level then return (a.level or 0) > (b.level or 0) end
    if a.name ~= b.name then return a.name < b.name end
    return x < y
  end)
  return list
end
function NS.Visible(c) return not c.hidden end
-- Who a typed or sent-to name is, among the characters this one can mail.
function NS.FindRecipient(name)
  local function key(s) return (s:gsub("%-.*$", ""):gsub("%s", ""):lower()) end
  if type(name) ~= "string" then return end
  for guid, c in pairs(NS.db.characters) do
    if guid ~= NS.guid and NS.me and NS.SameGroup(c, NS.me) and key(c.name) == key(name) then return guid, c end
  end
end
function NS.Forget(guid)
  if guid == NS.guid then NS.Print("That's the character you're playing. It would come straight back."); return end
  local c = NS.db.characters[guid]; if not c then return end
  NS.db.characters[guid] = nil
  NS.Print("Forgot " .. c.name .. ".")
  NS.Fire("FORGOT", guid); NS.Changed()
end

-- What a character needs, shared by the Gathering, tooltips and warnings ----------------------------------------------
-- Letters waiting for a character: how many, and when the first one runs out.
function NS.Letters(c)
  local count, soonest, now = 0, nil, NS.Now()
  local function add(t) if t > now then count = count + 1; if not soonest or t < soonest then soonest = t end end end
  for _, t in ipairs(c.mailbox and c.mailbox.letters or {}) do add(t) end
  for _, t in ipairs(c.inMail and c.inMail.letters or {}) do add(t) end
  if count == 0 and c.mailbox and c.mailbox.new then count = 1 end
  return count, soonest
end
-- Rested XP, as a share of the most it can hold (one and a half levels). It builds while logged out: a full bar takes
-- ten days in an inn and four times as long anywhere else. Second result: true when it's an estimate.
function NS.Rested(c, guid)
  local r = c.rested
  if not r or (c.level or 0) >= NS.MAX_LEVEL then return nil end
  if guid == NS.guid then return r.percent, false end
  local hours = math.max(0, NS.Now() - (r.seen or NS.Now())) / 3600
  return math.min(100, r.percent + hours * (100 / 240) / (r.inInn and 1 or 4)), true
end
-- { asleep, mail, red, ready, bags } plus a line of words for each sign.
function NS.Signs(c, guid)
  local s, words = {}, {}
  local rested, about = NS.Rested(c, guid)
  if rested then
    s.asleep = rested >= 99.5
    words[#words + 1] = s.asleep and "Fully rested: a good one to level" or ("Rested: %s%d%%"):format(about and "about " or "", rested)
  end
  local letters, soonest = NS.Letters(c)
  if letters > 0 then
    s.mail = true
    local left = soonest and soonest - NS.Now()
    s.red = left and left < 3 * NS.DAY or false
    words[#words + 1] = (soonest and NS.Plural(letters, "letter") .. " waiting" or "New mail is waiting")
      .. (s.red and (", the first expires " .. (left < NS.DAY and "today" or "in " .. NS.Plural(math.floor(left / NS.DAY), "day"))) or "")
  end
  for _, cd in ipairs(NS.Track.Cooldowns(c)) do
    if cd.ready <= NS.Now() then s.ready = true; words[#words + 1] = "Ready to craft: " .. NS.Track.CooldownName(cd) end
  end
  if c.freeSlots and c.freeSlots <= 4 then
    s.bags = true
    words[#words + 1] = c.freeSlots == 0 and "Bags are full" or "Only " .. NS.Plural(c.freeSlots, "free bag slot")
  end
  return s, words
end
-- The lines shown when hovering a character anywhere in the addon.
function NS.CharacterTooltip(tip, guid)
  local c = NS.db.characters[guid]; if not c then return end
  tip:AddLine(NS.Colored(c))
  tip:AddLine(("Level %d %s"):format(c.level or 0, NS.ClassName(c)) .. (c.itemLevel and ", item level " .. c.itemLevel or ""), 1, 1, 1)
  for _, p in ipairs(NS.Professions(c)) do tip:AddDoubleLine(p.name, p.rank .. " / " .. p.max, 1, 0.82, 0, 1, 1, 1) end
  tip:AddLine(guid == NS.guid and "This is you" or "Last played " .. NS.Age(c.seen), 0.6, 0.6, 0.6)
  local _, words = NS.Signs(c, guid)
  for _, w in ipairs(words) do tip:AddLine(w, 0.5, 0.8, 1) end
  for _, note in ipairs(c.todo or {}) do tip:AddLine("To do: " .. note, 1, 0.82, 0, true) end
end
-- Primary professions first, then by name.
function NS.Professions(c)
  local list = {}
  for id, p in pairs(c.professions or {}) do list[#list + 1] = { id = id, name = p.name, rank = p.rank, max = p.max, primary = p.primary, data = p } end
  table.sort(list, function(a, b)
    if (a.primary and 1 or 0) ~= (b.primary and 1 or 0) then return a.primary end
    return a.name < b.name
  end)
  return list
end

-- Startup --------------------------------------------------------------------------------------------------------------
NS.On("ADDON_LOADED", function(name) if name == ADDON then initDB() end end)
NS.On("PLAYER_LOGIN", function()
  if not NS.db then initDB() end
  identify()
  if not NS.me then NS.Print("The game didn't say who you are, so nothing is recorded this session. Try /reload."); return end
  -- Letters sent from another character are in this one's mailbox now, with 30 days to collect them.
  local c = NS.me
  if c.inMail then
    c.mailbox = c.mailbox or { letters = {} }
    for _, t in ipairs(c.inMail.letters or {}) do table.insert(c.mailbox.letters, t) end
    c.inMail = nil
  end
  NS.Fire("READY")
  NS.Changed()
end)
NS.On("PLAYER_LEVEL_UP", function(level) if NS.me then NS.me.level = Safe(level) or UnitLevel("player"); NS.Fire("LEVEL"); NS.Changed() end end)
NS.On("PLAYER_LOGOUT", function() if NS.me then NS.me.seen = NS.Now() end end)

-- Commands ---------------------------------------------------------------------------------------------------------------
local function debugReport()
  local version, build, _, interface = GetBuildInfo()
  NS.Print(("client %s.%s, interface %s"):format(version, build, tostring(interface)))
  if NS.missingEvents then NS.Print("events this client lacks:" .. NS.missingEvents) end
  local c = NS.me; if not c then NS.Print("this character isn't recorded"); return end
  NS.Print(("you: %s, %s, race %s (%s), gender %s, %s"):format(c.name, tostring(c.class), tostring(c.race), tostring(c.raceID), tostring(c.sex), NS.GroupLabel(c)))
  NS.Print(("bags: %s; bank: %s; gear: %s; item level %s"):format(NS.Age(c.bags and c.bags.seen), NS.Age(c.bank and c.bank.seen), NS.Age(c.gearSeen), tostring(c.itemLevel)))
  for _, p in ipairs(NS.Professions(c)) do
    local n = 0; for _ in pairs(p.data.recipes or {}) do n = n + 1 end
    NS.Print(("%s (%d): %d/%d, %s"):format(p.name, p.id, p.rank, p.max, p.data.scanned and n .. " recipes, scanned " .. NS.Age(p.data.scanned) or "recipes not scanned"))
  end
  NS.Fire("DEBUG")
end
local function command(text)
  local word, rest = (text or ""):match("^%s*(%S*)%s*(.-)%s*$")
  word = word:lower()
  if word == "" then HearthSide_Toggle()
  elseif word == "camp" then HearthSide_ToggleGathering()
  elseif word == "today" then NS.UI.Open("today")
  elseif word == "rules" then NS.UI.Open("rules")
  elseif word == "gold" then NS.UI.Open("gold")
  elseif word == "make" then NS.UI.Open("makers")
  elseif word == "craft" then NS.UI.Open("tocraft")
  elseif word == "search" then NS.UI.Search(rest)
  elseif word == "debug" then debugReport()
  elseif word == "forget" then
    local hits = NS.Characters(function(c) return c.name:lower() == rest:lower() end)
    if #hits == 1 then NS.Forget(hits[1])
    elseif #hits == 0 then NS.Print("No character called \"" .. rest .. "\". Type the full name, as it's shown in the list.")
    else NS.Print("More than one character is called that. Right-click the right one in the list instead.") end
  else NS.Print("/hs, /hs today, /hs camp, /hs craft, /hs rules, /hs make, /hs gold, /hs search <item>, /hs forget <full name>, /hs debug") end
end
SLASH_HEARTHSIDE1, SLASH_HEARTHSIDE2 = "/hearthside", "/hs"
SlashCmdList.HEARTHSIDE = command
function HearthSide_Toggle() NS.UI.Toggle() end
function HearthSide_ToggleGathering() NS.Gathering.Toggle() end
function HearthSide_OnCompartmentClick(_, button) if button == "RightButton" then HearthSide_ToggleGathering() else HearthSide_Toggle() end end
