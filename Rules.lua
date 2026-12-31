-- Mail rules ("cloth goes to the tailor") and amounts to keep on a character ("20 potions on the priest"). They only ever
-- select items at a mailbox: you still press Fill and Send.
local _, NS = ...
local Rules = {}
NS.Rules = Rules
local TRADE_GOODS = 7
-- Kinds of trade goods, by the game's own numbers for them.
Rules.KINDS = { { 5, "Cloth" }, { 6, "Leather and hides" }, { 7, "Metal and stone" }, { 9, "Herbs" }, { 12, "Enchanting" }, { 10, "Elemental" }, { 1, "Engineering parts" }, { 8, "Meat and fish" }, { 11, "Gems and the rest" } }

-- Rules belong to a faction and ruleset, because mail does too.
local function book() local key = NS.Group(NS.me); local b = NS.db.rules[key] or { kinds = {}, items = {} }; NS.db.rules[key] = b; return b end
local function alive(guid) local c = guid and NS.db.characters[guid]; return c and NS.SameGroup(c, NS.me) and guid or nil end
function Rules.Kind(kind) return alive(book().kinds[kind]) end
function Rules.SetKind(kind, guid) book().kinds[kind] = guid; NS.Changed() end
function Rules.Item(id) return alive(book().items[id]) end
function Rules.SetItem(id, guid) book().items[id] = guid; NS.Changed() end
function Rules.Items()
  local list = {}
  for id in pairs(book().items) do if Rules.Item(id) then list[#list + 1] = id end end
  table.sort(list); return list
end
-- Where the rules send an item: its own rule first, then the one for its kind.
function Rules.For(id)
  local to = Rules.Item(id); if to then return to end
  local _, _, _, _, _, class, sub = C_Item.GetItemInfoInstant(id)
  return class == TRADE_GOODS and Rules.Kind(sub) or nil
end

-- Keeping things stocked -----------------------------------------------------------------------------------------------------
function Rules.Keep(guid, id) return NS.db.stock[guid] and NS.db.stock[guid][id] or 0 end
function Rules.SetKeep(guid, id, n)
  local t = NS.db.stock[guid] or {}
  NS.db.stock[guid] = t
  t[id] = n > 0 and math.min(n, 9999) or nil
  if not next(t) then NS.db.stock[guid] = nil end
  NS.Changed()
end
-- { id, want, have } for what a character is short of.
function Rules.Short(guid)
  local list, c = {}, NS.db.characters[guid]
  for id, want in pairs(NS.db.stock[guid] or {}) do
    local _, have = NS.Items.Held(c, id)
    if have < want then list[#list + 1] = { id = id, want = want, have = have } end
  end
  table.sort(list, function(a, b) return a.id < b.id end)
  return list
end

-- What to mail from here: guid -> item -> how many. Shortages first, then the rules get the rest. What you need yourself,
-- for your own crafts or to stay stocked, is left alone.
function Rules.Plan()
  local plan, left, stacks = {}, {}, NS.Mail.Stacks()
  for _, s in ipairs(stacks) do left[s.id] = (left[s.id] or 0) + s.count end
  local wants = NS.Crafts.Wants(NS.guid)
  for id, n in pairs(left) do
    local keep = math.max(wants[id] or 0, Rules.Keep(NS.guid, id))
    if keep > 0 then local _, own = NS.Items.Held(NS.me, id); left[id] = math.max(0, math.min(n, own - keep)) end
  end
  local function give(guid, id, n)
    n = math.min(n, left[id] or 0); if n <= 0 then return end
    left[id] = left[id] - n
    plan[guid] = plan[guid] or {}; plan[guid][id] = (plan[guid][id] or 0) + n
  end
  for _, guid in ipairs(NS.Characters(function(c, guid) return guid ~= NS.guid and NS.SameGroup(c, NS.me) end)) do
    for _, s in ipairs(Rules.Short(guid)) do give(guid, s.id, s.want - s.have) end
  end
  for id, n in pairs(left) do local to = n > 0 and Rules.For(id); if to and to ~= NS.guid then give(to, id, n) end end
  return plan, stacks
end
function Rules.ToSend(guid, plan, stacks)
  if not plan then plan, stacks = Rules.Plan() end
  local picks, byItem = {}, {}
  for _, s in ipairs(stacks) do byItem[s.id] = byItem[s.id] or {}; table.insert(byItem[s.id], s) end
  for id, n in pairs(plan[guid] or {}) do NS.Crafts.Pick(byItem[id] or {}, n, picks) end
  return picks
end
-- Everyone the rules have something for, in list order.
function Rules.Recipients(plan)
  return NS.Characters(function(_, guid) return plan[guid] ~= nil end)
end

NS.Track.Reason(function(c, guid, add)
  for _, s in ipairs(Rules.Short(guid)) do
    local name = C_Item.GetItemInfo(s.id); if not name then NS.W.Await(s.id) end
    local best, most
    for other, o in pairs(NS.db.characters) do
      if other ~= guid and NS.Visible(o) and NS.SameGroup(o, c) then local _, n = NS.Items.Held(o, s.id); if n > (most or 0) then best, most = o, n end end
    end
    add(20, ("Low on %s: %d of %d"):format(name or "...", s.have, s.want) .. (best and (", %s has %d"):format(best.name:match("^%S+"), most) or ""))
  end
end)
NS.Listen("FORGOT", function(guid)
  NS.db.stock[guid] = nil
  for _, b in pairs(NS.db.rules) do for _, t in pairs(b) do for k, to in pairs(t) do if to == guid then t[k] = nil end end end end
end)
