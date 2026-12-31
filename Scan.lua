-- What this character has: bags, bank, gold, professions, recipes, rested XP and its mailbox.
-- An addon only sees the character you're playing, so everything about your other characters is what was saved here.
local _, NS = ...
local Safe = NS.Safe
local Scan = {}
NS.Scan = Scan
local C = C_Container

-- Bags and bank -----------------------------------------------------------------------------------------------------
local BAG = Enum.BagIndex
Scan.BAGS = { BAG.Backpack, BAG.Bag_1, BAG.Bag_2, BAG.Bag_3, BAG.Bag_4, BAG.ReagentBag }
Scan.BANK = {}
-- Forever's bank is bank bags 1 to 9. (Container -1 is the keyring here, not the bank as it is in Classic.)
for i = 1, 9 do Scan.BANK[#Scan.BANK + 1] = BAG["CharacterBankTab_" .. i] end

-- item ID -> count, and how many slots could be read at all.
local function contents(ids)
  local items, total = {}, 0
  for _, bag in ipairs(ids) do
    local slots = Safe(C.GetContainerNumSlots(bag)) or 0
    total = total + slots
    for slot = 1, slots do
      local info = C.GetContainerItemInfo(bag, slot)
      local id, n = info and Safe(info.itemID), info and Safe(info.stackCount)
      if id then items[id] = (items[id] or 0) + (n or 1) end
    end
  end
  return items, total
end
function Scan.Bags()
  if not NS.me then return end
  local items, slots = contents(Scan.BAGS)
  if slots == 0 then return end -- not loaded yet: keep what we had
  NS.me.bags = { items = items, seen = NS.Now() }
  local free = 0
  for _, bag in ipairs(Scan.BAGS) do
    local n, kind = C.GetContainerNumFreeSlots(bag)
    if bag ~= BAG.ReagentBag and (kind or 0) == 0 then free = free + (Safe(n) or 0) end -- quivers and herb bags don't count
  end
  NS.me.freeSlots = free
  NS.Changed()
end
function Scan.Bank()
  if not NS.me or not Scan.bankOpen then return end
  local items, slots = contents(Scan.BANK)
  if slots == 0 then return end
  NS.me.bank = { items = items, seen = NS.Now() }
  NS.Changed()
end
local function bankIsOpen(open)
  Scan.bankOpen = open
  if open then NS.Schedule("bank", 0.3, Scan.Bank) end
end
NS.On("BAG_UPDATE_DELAYED", function() NS.Schedule("bags", 0.2, Scan.Bags); if Scan.bankOpen then NS.Schedule("bank", 0.3, Scan.Bank) end end)
NS.On("PLAYERBANKSLOTS_CHANGED", function() NS.Schedule("bank", 0.3, Scan.Bank) end)
NS.On("BANKFRAME_OPENED", function() bankIsOpen(true) end)
NS.On("BANKFRAME_CLOSED", function() bankIsOpen(false) end)

-- Gold and rested XP --------------------------------------------------------------------------------------------------
function Scan.Gold() if NS.me then NS.me.gold = Safe(GetMoney()) or NS.me.gold; NS.Changed() end end
function Scan.Rested()
  local c = NS.me; if not c then return end
  local most, bonus = Safe(UnitXPMax("player")), Safe(GetXPExhaustion())
  if not most or most == 0 then return end
  c.rested = { percent = math.min(100, (bonus or 0) / (most * 1.5) * 100), inInn = Safe(IsResting()) and true or false, seen = NS.Now() }
  NS.Changed()
end
NS.On("PLAYER_MONEY", Scan.Gold)
NS.On("UPDATE_EXHAUSTION", Scan.Rested)
NS.On("PLAYER_UPDATE_RESTING", Scan.Rested)
NS.On("PLAYER_LOGOUT", Scan.Rested)

-- Professions ---------------------------------------------------------------------------------------------------------
-- GetProfessions returns the two primary professions, then the secondary ones; any of them can be nil.
function Scan.Professions()
  local c = NS.me; if not c or not GetProfessions then return end
  local old, new, found = c.professions or {}, {}, { GetProfessions() }
  for i = 1, 8 do
    if found[i] then
      local name, _, rank, max, _, _, skill = GetProfessionInfo(found[i])
      if Safe(name) and Safe(skill) then
        skill = NS.SkillParent[skill] or skill
        local p = old[skill] or {}
        p.name, p.rank, p.max, p.primary = name, rank or 0, max or 0, i <= 2 or nil
        new[skill] = p
      end
    end
  end
  -- Nothing at all usually means the skills haven't loaded. Dropping a profession still leaves an answer once they have.
  if not next(new) and next(old) and not Scan.skillsLoaded then return end
  if next(new) then Scan.skillsLoaded = true end
  c.professions = new
  NS.Changed()
end
NS.On("SKILL_LINES_CHANGED", function() NS.Schedule("skills", 0.5, Scan.Professions) end)

-- Recipes: only readable while a profession window is open.
function Scan.Recipes()
  local T, c = C_TradeSkillUI, NS.me
  if not c or not T or not T.GetRecipeInfo then return end
  -- A guildmate's linked profession, or an NPC's, isn't ours.
  for _, foreign in ipairs({ "IsTradeSkillLinked", "IsTradeSkillGuild", "IsTradeSkillGuildMember", "IsNPCCrafting" }) do
    if T[foreign] and T[foreign]() then return end
  end
  local base = T.GetBaseProfessionInfo and T.GetBaseProfessionInfo()
  local skill = base and Safe(base.professionID)
  local p = skill and c.professions and c.professions[NS.SkillParent[skill] or skill]
  if not p then return end
  -- The full list if the client offers it. The other one leaves out whatever the window's own filters hide, so what it
  -- finds is added to what we knew.
  local all = T.GetAllRecipeIDs and T.GetAllRecipeIDs()
  local ids = all or (T.GetFilteredRecipeIDs and T.GetFilteredRecipeIDs()) or {}
  local learned, any = all and {} or p.recipes or {}, false
  for _, id in ipairs(ids) do
    local info = T.GetRecipeInfo(id)
    if info and Safe(info.learned) and Safe(info.name) then learned[id] = info.name; any = true; NS.Crafts.Learn(id, NS.SkillParent[skill] or skill); NS.Track.Cooldown(id, NS.SkillParent[skill] or skill, info.name) end
  end
  if not any then return end -- every crafter knows something: an empty answer means it's still loading
  p.recipes, p.scanned = learned, NS.Now()
  NS.Changed()
end
local function recipesSoon() NS.Schedule("recipes", 0.5, Scan.Recipes) end
NS.On("TRADE_SKILL_SHOW", recipesSoon)
NS.On("TRADE_SKILL_LIST_UPDATE", recipesSoon)
NS.On("NEW_RECIPE_LEARNED", function(id)
  id = Safe(id)
  local r = id and NS.RecipeBySpell(id)
  local p = r and NS.me and NS.me.professions and NS.me.professions[r.skill]
  -- If the profession was never scanned, leave it so: one known recipe would make the rest look unknown.
  if p and p.scanned then p.recipes[id] = r.name or C_Spell.GetSpellName(id) or "?"; NS.Changed() end
  recipesSoon()
end)

-- Mailbox ----------------------------------------------------------------------------------------------------------------
function Scan.Inbox()
  local c = NS.me; if not c then return end
  local letters, now = {}, NS.Now()
  for i = 1, (GetInboxNumItems()) or 0 do
    local days = Safe((select(7, GetInboxHeaderInfo(i))))
    if days then letters[#letters + 1] = math.floor(now + days * NS.DAY) end
  end
  table.sort(letters)
  c.mailbox = { letters = letters, seen = now }
  NS.Changed()
end
NS.On("MAIL_INBOX_UPDATE", function() NS.Schedule("inbox", 0.3, Scan.Inbox) end)
-- The minimap's new mail icon: something has arrived that the mailbox hasn't shown us yet.
NS.On("UPDATE_PENDING_MAIL", function()
  local c = NS.me; if not c then return end
  c.mailbox = c.mailbox or { letters = {} }
  c.mailbox.new = Safe(HasNewMail()) and true or nil
  NS.Changed()
end)

NS.Listen("READY", function()
  Scan.Gold(); Scan.Rested(); Scan.Professions()
  NS.Schedule("bags", 1, Scan.Bags)
end)
