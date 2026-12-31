-- The Mail rules page, and the menu on items that adds to it.
local _, NS = ...
local W, UI, Rules, Items = NS.W, NS.UI, NS.Rules, NS.Items
UI.PARENT.rules = "inventory"
local function family() return NS.Characters(function(c) return NS.Visible(c) and NS.SameGroup(c, NS.me) end) end
local function named(id)
  local name = C_Item.GetItemInfo(id); if not name then W.Await(id) end
  local _, _, _, _, icon = C_Item.GetItemInfoInstant(id)
  return name or "...", icon or "Interface\\Icons\\INV_Misc_QuestionMark"
end

-- Right-click an item in any of HearthSide's lists.
function UI.ItemMenu(owner, id)
  local item = Items.Facts(id)
  if not item or item.bind == 1 or item.bind == 4 then return end -- bound to whoever has it
  MenuUtil.CreateContextMenu(owner, function(_, root)
    root:CreateTitle(item.name)
    local mail = root:CreateButton("Always mail to")
    local current = Rules.Item(id)
    if current then mail:CreateButton("Nobody in particular", function() Rules.SetItem(id, nil) end) end
    for _, guid in ipairs(family()) do if guid ~= current then
      local c = NS.db.characters[guid]
      mail:CreateButton(NS.Colored(c), function() Rules.SetItem(id, guid); NS.Print(item.name .. " goes to " .. c.name .. ". At a mailbox, press Mail rules.") end)
    end end
    local keep = root:CreateButton("Keep stocked on")
    for _, guid in ipairs(family()) do
      local c, n = NS.db.characters[guid], Rules.Keep(guid, id)
      keep:CreateButton(NS.Colored(c) .. (n > 0 and " (" .. n .. ")" or ""), function()
        if n == 0 then Rules.SetKeep(guid, id, math.max(1, item.stack)) end
        UI.Open("rules")
      end)
    end
  end)
end

function UI.pages.rules(p)
  local top = W.Text(p, "GameFontHighlightSmall"); top:SetPoint("TOPLEFT", 60, 0); top:SetPoint("RIGHT", -140, 0)
  top:SetText("At a mailbox, press Mail rules to select what goes to each character in turn. Right-click any item in the Inventory to add it here.")
  local function head(text, x) local t = W.Text(p, "GameFontNormal"); t:SetPoint("TOPLEFT", x, -34); t:SetText(text) end
  head("Where things go", 8); head("Keep stocked", 354)
  local left = W.Inset(p); left:SetPoint("TOPLEFT", 0, -52); left:SetPoint("BOTTOM", 0, 4); left:SetWidth(338)
  local right = W.Inset(p); right:SetPoint("TOPLEFT", left, "TOPRIGHT", 8, 0); right:SetPoint("BOTTOMRIGHT", 0, 4)
  local list = W.Scroll(left); list:SetPoint("TOPLEFT", 6, -6); list:SetPoint("BOTTOMRIGHT", -24, 6)
  local stock = W.Scroll(right); stock:SetPoint("TOPLEFT", 6, -6); stock:SetPoint("BOTTOMRIGHT", -24, 6)
  local none = W.Text(right, "GameFontDisable", "CENTER"); none:SetPoint("CENTER"); none:SetWidth(240)
  none:SetText("Nothing yet. Right-click an item in the Inventory and pick Keep stocked on.")
  local kinds = {}
  for i, k in ipairs(Rules.KINDS) do
    local t = W.Text(list.child, "GameFontHighlight"); t:SetPoint("TOPLEFT", 6, -8 - (i - 1) * 30); t:SetText(k[2])
    local d = CreateFrame("DropdownButton", nil, list.child, "WowStyle1DropdownTemplate"); d:SetWidth(160); d:SetPoint("TOPLEFT", 142, -2 - (i - 1) * 30)
    d:SetupMenu(function(_, root)
      local function choice(text, guid) root:CreateRadio(text, function(v) return Rules.Kind(k[1]) == v end, function(v) Rules.SetKind(k[1], v) end, guid) end
      choice("Nobody in particular", nil)
      for _, guid in ipairs(family()) do choice(NS.Colored(NS.db.characters[guid]), guid) end
    end)
    kinds[i] = d
  end
  local FIRST = #Rules.KINDS * 30 + 8
  local cap = W.Text(list.child, "GameFontNormalSmall"); cap:SetPoint("TOPLEFT", 6, -FIRST); cap:SetText("These items, whatever their kind")
  local function base(parent)
    local r = CreateFrame("Frame", nil, parent); r:SetHeight(28)
    r.icon = r:CreateTexture(nil, "ARTWORK"); r.icon:SetSize(22, 22); r.icon:SetPoint("LEFT", 4, 0); r.icon:SetTexCoord(0.08, 0.92, 0.08, 0.92)
    r.name = W.Text(r, "GameFontHighlightSmall"); r.name:SetPoint("TOPLEFT", 32, -2); r.name:SetPoint("RIGHT", -92, 0); r.name:SetWordWrap(false)
    r.who = W.Text(r, "GameFontHighlightSmall"); r.who:SetPoint("TOPLEFT", 32, -15); r.who:SetPoint("RIGHT", -92, 0); r.who:SetWordWrap(false)
    return r
  end
  local rows = W.Pool(function()
    local r = base(list.child)
    r.drop = W.Button(r, "Remove", 70, function() Rules.SetItem(r.id, nil) end); r.drop:SetPoint("RIGHT", -4, 0)
    return r
  end)
  local keeps = W.Pool(function()
    local r = base(stock.child)
    local function change(by) return function()
      local step = IsShiftKeyDown() and 1 or 5
      local n = Rules.Keep(r.guid, r.id) + by * step
      if step == 5 then n = by > 0 and math.floor(n / 5) * 5 or math.ceil(n / 5) * 5 end
      Rules.SetKeep(r.guid, r.id, n)
    end end
    r.more = W.Button(r, "+", 24, change(1)); r.more:SetPoint("RIGHT", -4, 0)
    r.n = W.Text(r, "GameFontHighlight", "CENTER"); r.n:SetWidth(36); r.n:SetPoint("RIGHT", r.more, "LEFT", 0, 0)
    r.less = W.Button(r, "-", 24, change(-1)); r.less:SetPoint("RIGHT", r.n, "LEFT", 0, 0)
    W.Tooltip(r.more, function(tip) tip:AddLine("Shift-click to change it by one") end)
    return r
  end)
  return function()
    for _, d in ipairs(kinds) do if d.GenerateMenu then d:GenerateMenu() end end -- shows the current choices
    local items = Rules.Items()
    cap:SetShown(#items > 0)
    for i, id in ipairs(items) do
      local r = rows(i); local name, icon = named(id)
      r.id = id; r:ClearAllPoints(); r:SetPoint("TOPLEFT", 0, -FIRST - 18 - (i - 1) * 30); r:SetPoint("RIGHT")
      r.icon:SetTexture(icon); r.name:SetText(name); r.who:SetText("to " .. NS.Colored(NS.db.characters[Rules.Item(id)]))
    end
    rows.Hide(#items); list.Fit(FIRST + 18 + #items * 30)
    local n = 0
    for _, guid in ipairs(family()) do
      local ids = {}; for id in pairs(NS.db.stock[guid] or {}) do ids[#ids + 1] = id end
      table.sort(ids)
      for _, id in ipairs(ids) do
        n = n + 1; local r = keeps(n); local name, icon = named(id)
        local c = NS.db.characters[guid]; local _, have = Items.Held(c, id)
        r.id, r.guid = id, guid; r:ClearAllPoints(); r:SetPoint("TOPLEFT", 0, -(n - 1) * 32); r:SetPoint("RIGHT")
        r.icon:SetTexture(icon); r.name:SetText(name); r.n:SetText(Rules.Keep(guid, id))
        r.who:SetText(NS.Colored(c) .. (have < Rules.Keep(guid, id) and "|cffffd100" or "|cff40ff40") .. "  has " .. have .. "|r")
      end
    end
    keeps.Hide(n); stock.Fit(n * 32); none:SetShown(n == 0)
  end
end
