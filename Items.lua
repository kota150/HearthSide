-- About one item across all your characters: how many each has, who could use it, and what's scattered between them.
local _, NS = ...
local Safe = NS.Safe
local Items = {}
NS.Items = Items
local PLACES = { { "bags", "bags" }, { "bank", "bank" }, { "inMail", "in mail" } }
local HEARTHSTONE = 6948

-- "32 bags, 8 bank" and the total.
function Items.Held(c, id)
  local parts, total = {}, 0
  for _, place in ipairs(PLACES) do
    local n = c[place[1]] and c[place[1]].items[id]
    if n then parts[#parts + 1] = n .. " " .. place[2]; total = total + n end
  end
  return table.concat(parts, ", "), total
end

-- Counts on every item tooltip ---------------------------------------------------------------------------------------------
local MOST = 8
function Items.AddCounts(tooltip, id)
  if not NS.me or not NS.db.settings.itemCounts or id == HEARTHSTONE then return end
  -- HearthSide's own windows already list who has something.
  local owner = tooltip.GetOwner and tooltip:GetOwner()
  if owner and owner.listsOwners then return end
  local lines, all = {}, 0
  for _, guid in ipairs(NS.Characters(NS.Visible)) do
    local c = NS.db.characters[guid]
    local text, n = Items.Held(c, id)
    if n > 0 then lines[#lines + 1] = { NS.Colored(c), text }; all = all + n end
  end
  if #lines == 0 then return end
  for i = 1, math.min(#lines, MOST) do tooltip:AddDoubleLine(lines[i][1], lines[i][2], 1, 1, 1, 1, 1, 1) end
  if #lines > MOST then tooltip:AddLine("and " .. NS.Plural(#lines - MOST, "more character"), 0.6, 0.6, 0.6) end
  if #lines > 1 then tooltip:AddDoubleLine("All characters", tostring(all), 1, 0.82, 0, 1, 0.82, 0) end
end

-- Who could wear it ----------------------------------------------------------------------------------------------------------
local WEAPON, ARMOR = 2, 4
local function set(text) local t = {}; for n in text:gmatch("%d+") do t[tonumber(n)] = true end return t end
-- Weapon types each class can train: 0 axe, 1 two-handed axe, 2 bow, 3 gun, 4 mace, 5 two-handed mace, 6 polearm, 7 sword,
-- 8 two-handed sword, 10 staff, 13 fist, 15 dagger, 16 thrown, 18 crossbow, 19 wand.
local WEAPONS = { WARRIOR = set("0 1 2 3 4 5 6 7 8 10 13 15 16 18"), PALADIN = set("0 1 4 5 6 7 8"), HUNTER = set("0 1 2 3 6 7 8 10 13 15 16 18"),
  ROGUE = set("2 3 4 7 13 15 16 18"), PRIEST = set("4 10 15 19"), SHAMAN = set("0 1 4 5 10 13 15"), MAGE = set("7 10 15 19"), WARLOCK = set("7 10 15 19"), DRUID = set("4 5 10 13 15") }
-- The armor each class wears (1 cloth, 2 leather, 3 mail, 4 plate), before and from level 40.
local WEARS = { WARRIOR = { 3, 4 }, PALADIN = { 3, 4 }, HUNTER = { 2, 3 }, SHAMAN = { 2, 3 }, ROGUE = { 2, 2 }, DRUID = { 2, 2 }, PRIEST = { 1, 1 }, MAGE = { 1, 1 }, WARLOCK = { 1, 1 } }
local SHIELD, SHIELDS = 6, { WARRIOR = true, PALADIN = true, SHAMAN = true }
-- Trinkets are left out: their item level says little about which is better.
local SLOTS = { INVTYPE_HEAD = { 1 }, INVTYPE_NECK = { 2 }, INVTYPE_SHOULDER = { 3 }, INVTYPE_CHEST = { 5 }, INVTYPE_ROBE = { 5 }, INVTYPE_WAIST = { 6 }, INVTYPE_LEGS = { 7 }, INVTYPE_FEET = { 8 },
  INVTYPE_WRIST = { 9 }, INVTYPE_HAND = { 10 }, INVTYPE_FINGER = { 11, 12 }, INVTYPE_CLOAK = { 15 }, INVTYPE_WEAPON = { 16 }, INVTYPE_WEAPONMAINHAND = { 16 }, INVTYPE_2HWEAPON = { 16 },
  INVTYPE_SHIELD = { 17 }, INVTYPE_HOLDABLE = { 17 }, INVTYPE_WEAPONOFFHAND = { 17 }, INVTYPE_RANGED = { 18 }, INVTYPE_RANGEDRIGHT = { 18 }, INVTYPE_THROWN = { 18 } }
local FREE = { INVTYPE_NECK = true, INVTYPE_FINGER = true, INVTYPE_CLOAK = true, INVTYPE_HOLDABLE = true } -- anyone can wear these
local DUAL = { ROGUE = true, WARRIOR = true, HUNTER = true }
local function facts(item)
  local name, _, quality, level, needs, _, _, stack, where, _, _, class, sub, bind = C_Item.GetItemInfo(item)
  if name then return { name = name, quality = quality or 0, level = level or 0, needs = needs or 0, stack = stack or 1, where = where, class = class, sub = sub, bind = bind or 0 } end
end
Items.Facts = facts
-- How many item levels better it is than what the character has on, and the level of the old one. Nil if it isn't, or
-- HearthSide can't tell.
function Items.Upgrade(c, item)
  local slots = item.where and SLOTS[item.where]
  if not slots or not c.gear or (c.level or 0) < item.needs or item.quality < 2 then return end
  if item.class == WEAPON then
    if not (WEAPONS[c.class] or {})[item.sub] then return end
    if item.where == "INVTYPE_WEAPONOFFHAND" and not DUAL[c.class] then return end
  elseif item.class == ARMOR then
    if item.sub == SHIELD then if not SHIELDS[c.class] then return end
    elseif not FREE[item.where] and item.sub ~= (WEARS[c.class] or {})[(c.level or 0) >= 40 and 2 or 1] then return end
  else return end
  if item.where ~= "INVTYPE_2HWEAPON" and (slots[1] == 16 or slots[1] == 17) and NS.Gear.TwoHanded(c) then return end -- two hands against one: no fair comparison
  local worst
  for _, slot in ipairs(slots) do
    local on = c.gear[slot]
    if on then
      local old = facts(on); if not old then return end -- not loaded yet
      worst = math.min(worst or old.level, old.level)
    else worst = 0 end
  end
  if item.where == "INVTYPE_2HWEAPON" and not NS.Gear.TwoHanded(c) and c.gear[17] then return end
  if item.level > worst then return item.level - worst, worst end
end

-- Everyone else you could mail it to who has a use for it: { guid, why, weight }, best first.
function Items.WhoNeeds(id)
  local list, item = {}, facts(id)
  if not item or not NS.me then return list end
  local recipe = item.class == Enum.ItemClass.Recipe and NS.RecipeByItem(id)
  for _, guid in ipairs(NS.Characters(function(c, guid) return guid ~= NS.guid and NS.Visible(c) and NS.SameGroup(c, NS.me) end)) do
    local c, why, weight = NS.db.characters[guid], nil, 0
    local function because(w, text) if w > weight then why, weight = text, w end end
    if recipe then
      local p = c.professions and c.professions[recipe.skill]
      if p and p.scanned and not p.recipes[recipe.spell] then
        if p.rank >= recipe.rank then because(100, "can learn it") else because(30, ("can learn it at %d (has %d)"):format(recipe.rank, p.rank)) end
      end
    else
      local lacks = NS.Crafts.Lacks(guid)[id]
      if lacks then because(90, "needs " .. lacks .. " for To Craft") end
      for _, p in pairs(c.professions or {}) do
        local n = 0
        for spell in pairs(p.recipes or {}) do local r = NS.db.recipes[spell]; if r and r.reagents[id] then n = n + 1 end end
        if n > 0 then because(50 + math.min(n, 30), p.name .. ": " .. NS.Plural(n, "recipe")) end
      end
      local better, old = Items.Upgrade(c, item)
      if better then because(70 + math.min(better, 15), old == 0 and "has nothing in that slot" or ("item level %d, wearing %d"):format(item.level, old)) end
    end
    if why then list[#list + 1] = { guid = guid, why = why, weight = weight, order = #list } end
  end
  table.sort(list, function(a, b) if a.weight ~= b.weight then return a.weight > b.weight end return a.order < b.order end)
  return list
end

-- Clean sweep: materials spread over several characters who can mail each other ------------------------------------------------
-- Only trade goods and reagents. Potions, food and arrows are usually spread out on purpose.
local MATERIAL = { [3] = true, [5] = true, [7] = true }
-- { id, name, quality, total, holders = { { guid, n } most first }, to }. "to" is where it makes sense to collect it.
function Items.Scattered()
  local held, list = {}, {}
  for _, guid in ipairs(NS.Characters(function(c) return NS.Visible(c) and NS.SameGroup(c, NS.me) end)) do
    local c = NS.db.characters[guid]
    local seen = {}
    for _, place in ipairs(PLACES) do for id in pairs(c[place[1]] and c[place[1]].items or {}) do seen[id] = true end end
    for id in pairs(seen) do
      local _, n = Items.Held(c, id)
      held[id] = held[id] or {}; table.insert(held[id], { guid = guid, n = n, order = #held[id] })
    end
  end
  for id, holders in pairs(held) do
    if #holders > 1 then
      local _, _, _, _, _, class = C_Item.GetItemInfoInstant(id)
      local item = MATERIAL[class or -1] and facts(id)
      if MATERIAL[class or -1] and not item then NS.W.Await(id) end
      if item and item.stack > 1 and item.bind ~= 1 and item.bind ~= 4 then
        table.sort(holders, function(a, b) if a.n ~= b.n then return a.n > b.n end return a.order < b.order end)
        local total, to = 0, holders[1].guid
        for _, h in ipairs(holders) do total = total + h.n end
        -- Someone who crafts with it is a better home than whoever happens to have the most.
        local best = 0
        for _, h in ipairs(holders) do
          local uses = 0
          for _, p in pairs(NS.db.characters[h.guid].professions or {}) do for spell in pairs(p.recipes or {}) do local r = NS.db.recipes[spell]; if r and r.reagents[id] then uses = uses + 1 end end end
          if uses > best then best, to = uses, h.guid end
        end
        list[#list + 1] = { id = id, name = item.name, quality = item.quality, total = total, holders = holders, to = to }
      end
    end
  end
  table.sort(list, function(a, b)
    if #a.holders ~= #b.holders then return #a.holders > #b.holders end
    if a.name ~= b.name then return a.name < b.name end
    return a.id < b.id
  end)
  return list
end
-- The stacks in your bags that belong with that character, leaving what your own crafts need.
function Items.ToSweep(guid)
  local mine, picks = {}, {}
  local own = NS.Crafts.Wants(NS.guid)
  for _, s in ipairs(Items.Scattered()) do if s.to == guid and guid ~= NS.guid and not own[s.id] then mine[s.id] = true end end
  for _, stack in ipairs(NS.Mail.Stacks()) do if mine[stack.id] and not stack.locked then picks[#picks + 1] = { stack = stack, n = stack.count } end end
  return picks
end

NS.Listen("READY", function()
  TooltipDataProcessor.AddTooltipPostCall(Enum.TooltipDataType.Item, function(tooltip, data)
    if tooltip == GameTooltip or tooltip == ItemRefTooltip then local id = type(data) == "table" and Safe(data.id); if id then Items.AddCounts(tooltip, id) end end
  end)
end)
