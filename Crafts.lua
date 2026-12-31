-- What your characters can craft, what you've put on the To Craft list, and what's still missing to make it.
local _, NS = ...
local Safe = NS.Safe
local Crafts = {}
NS.Crafts = Crafts

-- Sold by ordinary vendors without a limit, so buying beats farming.
Crafts.VENDOR = {}
for id in ([[159 1179 1205 1645 1708 2320 2321 2324 2325 2594 2596 2604 2605 2678 2692 2880 3371 3372 3466 3713 3857 4289 4291 4340 4341 4342
  4399 4400 4470 4536 6217 6260 6261 6530 8343 8766 8925 10290 10647 10648 14341 17034 17035 17194 17196 18256 18567]]):gmatch("%d+") do Crafts.VENDOR[tonumber(id)] = true end
-- Alchemy and enchanting can turn materials into each other and back, so a missing bar isn't treated as "transmute one".
local NEVER_BREAK_DOWN = { [171] = true, [333] = true }

-- Recipe details, read while a profession window is open. Shared by everyone who knows the recipe.
local read = {}
function Crafts.Learn(id, skill)
  local T = C_TradeSkillUI
  if read[id] or not T.GetRecipeSchematic then return end
  local s = T.GetRecipeSchematic(id, false)
  if not s or not s.reagentSlotSchematics then return end
  local reagents = {}
  for _, slot in ipairs(s.reagentSlotSchematics) do
    local item, n = slot.reagents and slot.reagents[1] and Safe(slot.reagents[1].itemID), Safe(slot.quantityRequired)
    if slot.reagentType == Enum.CraftingReagentType.Basic and item and n and n > 0 then reagents[item] = (reagents[item] or 0) + n end
  end
  if not next(reagents) then return end -- not loaded yet
  local item = Safe(s.outputItemID)
  if not item and T.GetRecipeOutputItemData then local out = T.GetRecipeOutputItemData(id); item = out and Safe(out.itemID) end
  NS.db.recipes[id] = { name = Safe(s.name), skill = skill, item = item, icon = Safe(s.icon), makes = math.max(1, Safe(s.quantityMin) or 1), reagents = reagents }
  read[id] = true
end

-- Everyone who can trade by mail with you, and what they own -------------------------------------------------------------
local cache = {}
local function forget() cache = {} end
NS.Listen("CHANGED", forget)
local function team() return NS.Characters(function(c) return NS.Visible(c) and NS.SameGroup(c, NS.me) end) end
local function owned(c)
  local t = {}
  for _, place in ipairs({ "bags", "bank", "inMail" }) do
    for id, n in pairs(c[place] and c[place].items or {}) do t[id] = (t[id] or 0) + n end
  end
  return t
end
local function world()
  if cache.world then return cache.world end
  local w = { stock = {}, own = {}, makers = {} }
  for _, guid in ipairs(team()) do
    local c = NS.db.characters[guid]
    w.own[guid] = owned(c)
    for id, n in pairs(w.own[guid]) do w.stock[id] = (w.stock[id] or 0) + n end
    for skill, p in pairs(c.professions or {}) do
      if not NEVER_BREAK_DOWN[skill] then
        for id in pairs(p.recipes or {}) do
          local r = NS.db.recipes[id]
          if r and r.item then
            local m = w.makers[r.item] or { first = guid }
            w.makers[r.item] = m
            if not m[guid] or id < m[guid] then m[guid] = id end
          end
        end
      end
    end
  end
  cache.world = w
  return w
end
local function copy(t) local new = {}; for k, v in pairs(t or {}) do new[k] = v end return new end
function Crafts.Stock(id) return world().stock[id] or 0 end
-- How many times a recipe could be made with everything your characters own.
function Crafts.CanMake(id)
  local r, most = NS.db.recipes[id], nil
  for item, n in pairs(r and r.reagents or {}) do local k = math.floor(Crafts.Stock(item) / n); most = most and math.min(most, k) or k end
  return most or 0
end

-- The list: { guid, recipe, n } ----------------------------------------------------------------------------------------------
function Crafts.Find(guid, recipe) for i, p in ipairs(NS.db.craft) do if p.guid == guid and p.recipe == recipe then return p, i end end end
function Crafts.Planned(guid, recipe) local p = Crafts.Find(guid, recipe); return p and p.n or 0 end
function Crafts.Add(guid, recipe, by)
  local p, i = Crafts.Find(guid, recipe)
  if not p then
    if by <= 0 then return end
    p = { guid = guid, recipe = recipe, n = 0 }; table.insert(NS.db.craft, p); i = #NS.db.craft
  end
  p.n = math.min(999, p.n + by)
  if p.n <= 0 then table.remove(NS.db.craft, i) end
  forget(); NS.Changed()
end
-- What's on the list for characters you can mail from here, and how many entries belong to other factions or rulesets.
function Crafts.List()
  local list, elsewhere = {}, 0
  for _, p in ipairs(NS.db.craft) do
    local c = NS.db.characters[p.guid]
    if c and NS.db.recipes[p.recipe] then if NS.SameGroup(c, NS.me) then list[#list + 1] = p else elsewhere = elsewhere + 1 end end
  end
  return list, elsewhere
end

-- Works down the list in order, using up what you own as it goes, so nothing is counted twice.
-- Returns materials, each { id, need, have, missing, make, by, vendor, uses }, and a status for each entry of the list.
function Crafts.Plan()
  if cache.plan then return cache.plan, cache.status end
  local w = world()
  local stock, own, all, status = copy(w.stock), {}, {}, {}
  for guid, t in pairs(w.own) do own[guid] = copy(t) end
  local wants = {} -- what each character needs to be holding: guid -> item -> how many
  local breakdown, missed = NS.db.settings.breakDown, false
  local parts = false
  local function use(id, n, label, busy, holder)
    local m = all[id] or { id = id, need = 0, have = 0, missing = 0, make = 0, vendor = Crafts.VENDOR[id], uses = {} }
    all[id] = m
    local take = math.min(stock[id] or 0, n)
    stock[id] = (stock[id] or 0) - take
    m.need, m.have = m.need + n, m.have + take
    if not m.uses[label] then m.uses[label] = true; m.uses[#m.uses + 1] = label end
    local rest = n - take
    local mine = wants[holder] or {}
    wants[holder] = mine
    mine[id] = (mine[id] or 0) + n
    if rest == 0 then return end
    local maker = breakdown and not m.vendor and not busy[id] and w.makers[id]
    local by = maker and (maker[holder] and holder or maker.first) -- whoever needs it makes it, if they can
    local r = maker and NS.db.recipes[maker[by]]
    if not r then m.missing = m.missing + rest; missed = true; return end
    parts = true
    local times = math.ceil(rest / r.makes)
    m.make, m.by = m.make + times * r.makes, by
    if by == holder then mine[id] = mine[id] - rest end -- made on the spot, so nobody has to send it
    stock[id] = stock[id] + times * r.makes - rest
    busy[id] = true
    for item, each in pairs(r.reagents) do use(item, each * times, label, busy, by) end
    busy[id] = nil
  end
  for _, p in ipairs(Crafts.List()) do
    local r, mine, here = NS.db.recipes[p.recipe], own[p.guid] or {}, true
    for item, each in pairs(r.reagents) do if (mine[item] or 0) < each * p.n then here = false end end
    missed, parts = false, false
    for item, each in pairs(r.reagents) do use(item, each * p.n, r.name or "?", {}, p.guid) end
    if here and not missed and not parts then for item, each in pairs(r.reagents) do mine[item] = mine[item] - each * p.n end end
    status[p] = missed and "missing" or parts and "parts" or here and "ready" or "mail"
  end
  local list = {}
  for _, m in pairs(all) do list[#list + 1] = m end
  cache.plan, cache.status, cache.byItem, cache.wants = list, status, all, wants
  return list, status
end
-- What a character still has to be sent for the list: item -> how many. Counts mail already on its way to it.
function Crafts.Lacks(guid)
  Crafts.Plan()
  local own, lacks = world().own[guid] or {}, {}
  for id, n in pairs(cache.wants[guid] or {}) do if n > (own[id] or 0) then lacks[id] = n - (own[id] or 0) end end
  return lacks
end
-- Adds n of an item to picks, from its stacks: whole ones first, biggest first, so at most one has to be split. Returns
-- how many it couldn't find.
function Crafts.Pick(stacks, n, picks)
  local part
  table.sort(stacks, function(a, b) if a.count ~= b.count then return a.count > b.count end return a.key < b.key end)
  for _, s in ipairs(stacks) do
    if n > 0 and s.count <= n then picks[#picks + 1] = { stack = s, n = s.count }; n = n - s.count
    elseif n > 0 then part = s end
  end
  if n > 0 and part then picks[#picks + 1] = { stack = part, n = n }; n = 0 end
  return n
end
-- What a character has to be holding for its part of the list: item -> how many.
function Crafts.Wants(guid) Crafts.Plan(); return cache.wants[guid] or {} end
-- The part of that you're carrying: { stack, n } for each stack to put in the mail. What you need for crafts of your own
-- stays with you. Second result: true if your bank has more of it.
function Crafts.ToSend(guid)
  local lacks, picks, more, byItem = Crafts.Lacks(guid), {}, false, {}
  if guid == NS.guid or not next(lacks) then return picks, false end
  local own, keep = world().own[NS.guid] or {}, cache.wants[NS.guid] or {}
  for _, s in ipairs(NS.Mail.Stacks()) do if lacks[s.id] then byItem[s.id] = byItem[s.id] or {}; table.insert(byItem[s.id], s) end end
  for id, n in pairs(lacks) do
    n = math.min(n, (own[id] or 0) - (keep[id] or 0))
    n = Crafts.Pick(byItem[id] or {}, n, picks)
    if n > 0 and NS.me.bank and NS.me.bank.items[id] then more = true end
  end
  return picks, more
end
-- Materials sorted into what to do about them.
function Crafts.Sorted()
  local groups = { farm = {}, buy = {}, make = {}, ready = {} }
  for _, m in ipairs((Crafts.Plan())) do
    table.insert(m.missing > 0 and (m.vendor and groups.buy or groups.farm) or m.make > 0 and groups.make or groups.ready, m)
  end
  for _, g in pairs(groups) do
    table.sort(g, function(a, b) if a.missing ~= b.missing then return a.missing > b.missing end return a.id < b.id end)
  end
  return groups
end

-- Keeping it up to date ---------------------------------------------------------------------------------------------------------
NS.On("UNIT_SPELLCAST_SUCCEEDED", function(unit, _, spell)
  if Safe(unit) ~= "player" or not NS.me then return end
  spell = Safe(spell)
  local p = spell and Crafts.Find(NS.guid, spell)
  if not p then return end
  Crafts.Add(NS.guid, spell, -1)
  if p.n <= 0 then NS.Print((NS.db.recipes[spell].name or "That") .. " is done, and off the To Craft list.") end
end)
NS.Listen("FORGOT", function(guid)
  for i = #NS.db.craft, 1, -1 do if NS.db.craft[i].guid == guid then table.remove(NS.db.craft, i) end end
  forget()
end)

-- Item tooltips: is this something you're collecting?
function Crafts.AddLines(tooltip, id)
  if not NS.me or not NS.db.settings.craftTooltip or #NS.db.craft == 0 then return end
  Crafts.Plan()
  local m = cache.byItem[id]; if not m then return end
  local r, g, b = 0.25, 1, 0.25
  if m.missing > 0 then r, g, b = 1, 0.82, 0 end
  tooltip:AddDoubleLine("To craft: " .. table.concat(m.uses, ", ", 1, math.min(3, #m.uses)) .. (#m.uses > 3 and "..." or ""),
    m.missing > 0 and ("%d / %d"):format(m.have, m.need) or m.make > 0 and ("make %d"):format(m.make) or "enough", 1, 0.82, 0, r, g, b)
end
NS.Listen("READY", function()
  TooltipDataProcessor.AddTooltipPostCall(Enum.TooltipDataType.Item, function(tooltip, data)
    if tooltip == GameTooltip or tooltip == ItemRefTooltip then local id = type(data) == "table" and Safe(data.id); if id then Crafts.AddLines(tooltip, id) end end
  end)
end)
