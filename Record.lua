-- The long game: reputations, keys and attunements, auctions, and how much gold everyone has over time.
local _, NS = ...
local Safe, Track = NS.Safe, NS.Track
local Record = {}
NS.Record = Record

-- Reputations --------------------------------------------------------------------------------------------------------------
-- A faction under a closed heading isn't listed, so what's read is added to what was known.
function Record.Reputations()
  local c, R = NS.me, C_Reputation
  if not c or not R or not R.GetNumFactions then return end
  local reps = c.reps or {}
  for i = 1, Safe(R.GetNumFactions()) or 0 do
    local f = R.GetFactionDataByIndex(i)
    local id, name, reaction = f and Safe(f.factionID), f and Safe(f.name), f and Safe(f.reaction)
    if id and id > 0 and name and reaction and (not f.isHeader or f.isHeaderWithRep) then
      local low, high, now = Safe(f.currentReactionThreshold) or 0, Safe(f.nextReactionThreshold) or 0, Safe(f.currentStanding) or 0
      reps[id] = { name = name, reaction = reaction, value = now - low, max = high - low }
    end
  end
  c.reps = reps
  NS.Changed()
end
NS.On("UPDATE_FACTION", function() NS.Schedule("reputation", 2, Record.Reputations) end)
-- Best liked first.
function Record.Reps(c)
  local list = {}
  for id, r in pairs(c.reps or {}) do list[#list + 1] = { id = id, name = r.name, reaction = r.reaction, value = r.value, max = r.max } end
  table.sort(list, function(a, b)
    if a.reaction ~= b.reaction then return a.reaction > b.reaction end
    if a.value ~= b.value then return a.value > b.value end
    return a.name < b.name
  end)
  return list
end

-- Keys and attunements -------------------------------------------------------------------------------------------------------
-- Done when one of the quests is finished or the item is in hand. "level" is when it starts to matter.
Record.KEYS = {
  { name = "Molten Core", level = 55, quests = { 7848 } }, { name = "Onyxia's Lair", level = 50, quests = { 6502, 6602 }, item = 16309 },
  { name = "Blackwing Lair", level = 55, quests = { 7761 } }, { name = "Naxxramas", level = 60, quests = { 9121, 9122, 9123, 9378 } },
  { name = "Upper Blackrock Spire: Seal of Ascension", level = 55, quests = { 4743 }, item = 12344 }, { name = "Blackrock Depths: Shadowforge Key", level = 50, item = 11000 },
  { name = "Scholomance: Skeleton Key", level = 55, item = 13704 }, { name = "Stratholme: Key to the City", level = 55, item = 12382 }, { name = "Dire Maul: Crescent Key", level = 55, item = 18249 },
  { name = "Searing Gorge: Key to Searing Gorge", level = 45, item = 5396 }, { name = "Scarlet Monastery: The Scarlet Key", level = 35, item = 7146 }, { name = "Gnomeregan: Workshop Key", level = 25, item = 6893 },
}
function Record.Keys()
  local c = NS.me; if not c then return end
  local done = c.keys or {}
  for i, k in ipairs(Record.KEYS) do
    local has = k.item and (Safe(C_Item.GetItemCount(k.item, true)) or 0) > 0
    for _, q in ipairs(k.quests or {}) do if Safe(C_QuestLog.IsQuestFlaggedCompleted(q)) then has = true end end
    if has then done[Record.KEYS[i].name] = true end
  end
  c.keys = done
  NS.Changed()
end
NS.On("QUEST_TURNED_IN", function() NS.Schedule("keys", 2, Record.Keys) end)
NS.On("BAG_UPDATE_DELAYED", function() NS.Schedule("keys", 2, Record.Keys) end)

-- Auctions ----------------------------------------------------------------------------------------------------------------------
-- Known from the last time the character looked at its own auctions.
function Record.Auctions()
  local c, A = NS.me, C_AuctionHouse
  if not c or not A or not A.GetNumOwnedAuctions then return end
  local list, now = {}, NS.Now()
  for i = 1, Safe(A.GetNumOwnedAuctions()) or 0 do
    local a = A.GetOwnedAuctionInfo(i)
    local id, left = a and a.itemKey and Safe(a.itemKey.itemID), a and Safe(a.timeLeftSeconds)
    if id and left and Safe(a.status) ~= Enum.AuctionStatus.Sold then list[#list + 1] = { id = id, n = Safe(a.quantity) or 1, ends = math.floor(now + left), price = Safe(a.buyoutAmount) } end
  end
  table.sort(list, function(a, b) if a.ends ~= b.ends then return a.ends < b.ends end return a.id < b.id end)
  c.auctions = { list = list, seen = now }
  NS.Changed()
end
NS.On("OWNED_AUCTIONS_UPDATED", function() NS.Schedule("auctions", 0.5, Record.Auctions) end)
function Record.Ended(c)
  local over = 0
  for _, a in ipairs(c.auctions and c.auctions.list or {}) do if a.ends <= NS.Now() then over = over + 1 end end
  return over
end
-- Opening the mailbox is how you find out what became of them, so ended ones are dropped then.
NS.On("MAIL_INBOX_UPDATE", function()
  local a = NS.me and NS.me.auctions; if not a then return end
  for i = #a.list, 1, -1 do if a.list[i].ends <= NS.Now() then table.remove(a.list, i) end end
end)
Track.Reason(function(c, _, add)
  local over = Record.Ended(c)
  if over > 0 then add(22, NS.Plural(over, "auction") .. (over == 1 and " has" or " have") .. " ended: check the mail") end
end)
Track.Upcoming(function(c, add)
  local open, first = 0, nil
  for _, a in ipairs(c.auctions and c.auctions.list or {}) do if a.ends > NS.Now() then open = open + 1; first = first or a.ends end end
  if first then add(open == 1 and "Auction ends" or "First of " .. open .. " auctions ends", first) end
end)

-- Gold over time -------------------------------------------------------------------------------------------------------------------
-- One number a day: what everyone on the Alts tab has together.
local KEEP = 365
local function today() return math.floor(NS.Now() / NS.DAY) end
function Record.Total()
  local sum = 0
  for _, c in pairs(NS.db.characters) do if NS.Visible(c) then sum = sum + (c.gold or 0) end end
  return sum
end
function Record.Gold()
  if not NS.me then return end
  local g, day = NS.db.gold, today()
  g[day] = Record.Total()
  for d in pairs(g) do if d < day - KEEP then g[d] = nil end end
end
-- The totals of the last n days, oldest first. A day without a login keeps the number before it; nil before the first one.
function Record.History(n)
  local g, day, list, last = NS.db.gold, today(), {}, nil
  local from = day - n + 1
  local newest
  for d, v in pairs(g) do if d < from and (not newest or d > newest) then newest, last = d, v end end
  for i = 1, n do last = g[from + i - 1] or last; list[i] = last or false end
  return list
end
NS.On("PLAYER_MONEY", function() NS.Schedule("gold", 2, Record.Gold) end)
NS.On("PLAYER_LOGOUT", Record.Gold)
NS.Listen("READY", function()
  NS.Schedule("gold", 2, Record.Gold); NS.Schedule("keys", 3, Record.Keys); NS.Schedule("reputation", 3, Record.Reputations)
end)
