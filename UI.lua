-- The main window: Alts, Inventory and Settings, plus a page for each character with its Gear, Bags and Bank.
local _, NS = ...
local W, Gear, G = NS.W, NS.Gear, NS.Gathering
local UI = { view = "alts", pages = {} }
NS.UI = UI
UI.PARENT = { sweep = "inventory" } -- pages reached from another one, and which
local win, pages = nil, UI.pages
local MAIN, CHARACTER = { "Alts", "Today", "Inventory", "To Craft", "Settings" }, { "Gear", "Bags", "Bank", "Crafts", "Progress" }
local VIEWS, CHARACTER_VIEWS = { "alts", "today", "inventory", "tocraft", "settings" }, { "gear", "bags", "bank", "crafts", "progress" }

-- Hide, Forget -------------------------------------------------------------------------------------------------------------
StaticPopupDialogs.HEARTHSIDE_FORGET = {
  text = "Forget %s? Everything HearthSide saved about this character is deleted. It comes back the next time you log in to it.",
  button1 = "Forget", button2 = CANCEL, timeout = 0, whileDead = true, hideOnEscape = true, preferredIndex = 3,
  OnAccept = function(_, guid) NS.Forget(guid) end,
}
local function menu(owner, guid)
  local c = NS.db.characters[guid]
  MenuUtil.CreateContextMenu(owner, function(_, root)
    root:CreateTitle(c.name)
    root:CreateButton("Hide", function() c.hidden = true; NS.Print(c.name .. " is hidden. You can show it again in Settings."); NS.Changed() end)
    if guid ~= NS.guid then root:CreateButton("Forget...", function() StaticPopup_Show("HEARTHSIDE_FORGET", c.name, nil, guid) end) end
  end)
end
UI.Menu = menu

-- Alts ------------------------------------------------------------------------------------------------------------------------
local ROW = 48
function pages.alts(p)
  -- Everything under the Gathering hangs from this, so it can move up when the scene isn't there.
  local body = CreateFrame("Frame", nil, p); body:SetPoint("BOTTOMRIGHT")
  local function head(text, x, justify, right)
    local t = W.Text(body, "GameFontNormalSmall", justify)
    if right then t:SetPoint("TOPRIGHT", -x, 0) else t:SetPoint("TOPLEFT", x, 0) end
    t:SetText(text)
  end
  head("Character", 20, "LEFT"); head("Item level", 222, "CENTER"); head("Professions", 296, "LEFT"); head("Gold and bank", 32, "RIGHT", true)
  local inset = W.Inset(body); inset:SetPoint("TOPLEFT", 0, -16); inset:SetPoint("BOTTOMRIGHT", 0, 30)
  local list = W.Scroll(inset); list:SetPoint("TOPLEFT", 6, -6); list:SetPoint("BOTTOMRIGHT", -24, 6)
  local tip = W.Text(p, "GameFontDisableSmall"); tip:SetPoint("BOTTOMLEFT", 6, 8); tip:SetText("Click a character for gear, bags and bank")
  local camp = W.Button(p, "The Gathering", 120, function() G.Toggle() end); camp:SetPoint("BOTTOM", 0, 2)
  local total = W.Text(p, "GameFontNormal", "RIGHT"); total:SetPoint("BOTTOMRIGHT", -24, 7)
  local over = CreateFrame("Button", nil, p); over:SetPoint("BOTTOMRIGHT", -20, 2); over:SetSize(190, 24)
  over:SetScript("OnClick", function() UI.Open("gold") end)
  W.Tooltip(over, function(t) t:AddLine("Click for gold over time") end)
  local headers = W.Pool(function() return W.Text(list.child, "GameFontNormalSmall") end)
  local rows = W.Pool(function()
    local r = CreateFrame("Button", nil, list.child)
    r:SetHeight(ROW - 3); r:RegisterForClicks("LeftButtonUp", "RightButtonUp")
    local bg = r:CreateTexture(nil, "BACKGROUND"); bg:SetAllPoints(); bg:SetColorTexture(1, 1, 1, 0.05)
    r:SetHighlightTexture("Interface\\QuestFrame\\UI-QuestTitleHighlight", "ADD")
    r.name = W.Text(r, "GameFontNormal"); r.name:SetPoint("TOPLEFT", 12, -8); r.name:SetWidth(206); r.name:SetWordWrap(false)
    r.info = W.Text(r, "GameFontDisableSmall"); r.info:SetPoint("TOPLEFT", 12, -25); r.info:SetWidth(206); r.info:SetWordWrap(false)
    r.ilvl = W.Text(r, "GameFontHighlightLarge", "CENTER"); r.ilvl:SetPoint("LEFT", 214, 0); r.ilvl:SetWidth(60)
    r.none = W.Text(r, "GameFontDisableSmall"); r.none:SetPoint("LEFT", 290, 0); r.none:SetText("No professions")
    r.bars = {}
    for i = 1, 2 do
      local b = CreateFrame("Frame", nil, r, "ColoredProgressBarTemplate")
      b:SetSize(128, 29); b:SetPoint("LEFT", 282 + (i - 1) * 130, 0)
      b:SetFillTextureByColorType(ColoredProgressBarMixin.ColorType.Blue); b.Text:SetFontObject("GameFontHighlightSmall")
      r.bars[i] = b
    end
    r.gold = W.Text(r, "GameFontHighlight", "RIGHT"); r.gold:SetPoint("TOPRIGHT", -8, -8)
    r.bank = W.Text(r, "GameFontDisableSmall", "RIGHT"); r.bank:SetPoint("TOPRIGHT", -8, -26)
    r:SetScript("OnClick", function(self, button) if button == "RightButton" then menu(self, self.guid) else UI.OpenCharacter(self.guid) end end)
    W.Tooltip(r, function(t, self) NS.CharacterTooltip(t, self.guid); t:AddLine("Right-click to hide or forget", 0.5, 0.5, 0.5) end)
    return r
  end)
  return function()
    local used = G.Dock(p)
    body:SetPoint("TOPLEFT", 0, used > 0 and -used or 0)
    camp:SetShown(used == 0)
    local y, group, nh, copper = 0, nil, 0, 0
    local shown = NS.Characters(NS.Visible)
    for i, guid in ipairs(shown) do
      local c = NS.db.characters[guid]
      if NS.Group(c) ~= group then
        group = NS.Group(c); nh = nh + 1
        local h = headers(nh); h:SetText(NS.GroupLabel(c)); h:ClearAllPoints(); h:SetPoint("TOPLEFT", 6, -y - 4); y = y + 20
      end
      local r = rows(i)
      r.guid = guid
      r:ClearAllPoints(); r:SetPoint("TOPLEFT", 0, -y); r:SetPoint("RIGHT"); y = y + ROW
      r.name:SetText(NS.Colored(c)); r.info:SetText(("Level %d %s, %s"):format(c.level or 0, NS.ClassName(c), guid == NS.guid and "you" or NS.Age(c.seen)))
      r.ilvl:SetText(c.itemLevel or "-")
      local profs, main = NS.Professions(c), 0
      for _, prof in ipairs(profs) do
        if prof.primary and main < 2 then
          main = main + 1
          local b = r.bars[main]
          b:SetText(prof.name .. " " .. prof.rank); b:SetFillPercent(prof.max > 0 and prof.rank / prof.max or 0)
        end
      end
      for k = 1, 2 do r.bars[k]:SetShown(k <= main) end
      r.none:SetShown(main == 0)
      r.gold:SetText(W.Money(c.gold)); copper = copper + (c.gold or 0)
      r.bank:SetText("Bank: " .. (c.bank and NS.Age(c.bank.seen) or "never opened"))
    end
    rows.Hide(#shown); headers.Hide(nh)
    list.Fit(y)
    total:SetText("Total " .. W.Money(copper))
  end
end

-- Item grids, shared by Inventory, Bags and Bank ------------------------------------------------------------------------------------
local wanted = {}
-- An item's name and quality; asks the game for them if it hasn't loaded the item yet.
local function itemInfo(id)
  local name, _, quality = C_Item.GetItemInfo(id)
  if not name and not wanted[id] then wanted[id] = true; C_Item.RequestLoadItemDataByID(id) end
  return name, quality or 0
end
NS.On("GET_ITEM_INFO_RECEIVED", function(id)
  id = NS.Safe(id)
  if id and wanted[id] and win and win:IsShown() then NS.Schedule("wanted", 0.2, function() NS.Fire("CHANGED") end) end
end)
local function itemGrid(parent, tooltip)
  local g = W.Scroll(parent)
  local items = W.Pool(function()
    local b = W.ItemButton(g.child, 36)
    b.listsOwners = tooltip ~= nil
    W.Tooltip(b, function(t, self) W.ShowItem(t, self.item); if tooltip then tooltip(t, self.item) end end)
    b:SetScript("OnClick", function(self, button)
      if button == "RightButton" then UI.ItemMenu(self, self.item); return end
      local _, link = C_Item.GetItemInfo(self.item); if link then HandleModifiedItemClick(link) end
    end)
    return b
  end)
  -- counts: item ID -> number. Returns how many different items passed the search.
  function g.Draw(counts, search)
    local list = {}
    search = search and search ~= "" and search:lower() or nil
    for id, n in pairs(counts) do
      local name, quality = itemInfo(id)
      if not search or (name and name:lower():find(search, 1, true)) then list[#list + 1] = { id = id, n = n, name = name or "", quality = quality } end
    end
    table.sort(list, function(a, b)
      if a.quality ~= b.quality then return a.quality > b.quality end
      if a.name ~= b.name then return a.name < b.name end
      return a.id < b.id
    end)
    local cols = math.max(1, math.floor((g:GetWidth() + 4) / 40))
    for i, it in ipairs(list) do
      local b = items(i)
      b:ClearAllPoints(); b:SetPoint("TOPLEFT", ((i - 1) % cols) * 40 * 37 / 36, -math.floor((i - 1) / cols) * 40 * 37 / 36)
      b:Put(it.id, it.n)
    end
    items.Hide(#list)
    g.Fit(math.ceil(#list / cols) * 40)
    return #list
  end
  return g
end

-- Inventory ----------------------------------------------------------------------------------------------------------------------------
local PLACES = { { "bags", "bags" }, { "bank", "bank" }, { "inMail", "in mail" } }
function pages.inventory(p)
  UI.who, UI.where = nil, nil
  local function dropdown(width, setup)
    local d = CreateFrame("DropdownButton", nil, p, "WowStyle1DropdownTemplate"); d:SetWidth(width); d:SetupMenu(setup); return d
  end
  local function choice(root, key, text, value) root:CreateRadio(text, function(v) return UI[key] == v end, function(v) UI[key] = v; UI.Refresh() end, value) end
  local who = dropdown(200, function(_, root)
    choice(root, "who", "All characters", nil)
    for _, guid in ipairs(NS.Characters(NS.Visible)) do choice(root, "who", NS.Colored(NS.db.characters[guid]), guid) end
  end)
  who:SetPoint("TOPLEFT", 2, 4)
  local where = dropdown(130, function(_, root)
    choice(root, "where", "Bags and bank", nil); choice(root, "where", "Bags", "bags"); choice(root, "where", "Bank", "bank")
  end)
  where:SetPoint("LEFT", who, "RIGHT", 10, 0)
  UI.box = CreateFrame("EditBox", nil, p, "SearchBoxTemplate")
  UI.box:SetSize(190, 22); UI.box:SetPoint("LEFT", where, "RIGHT", 18, 0)
  UI.box:HookScript("OnTextChanged", function() NS.Schedule("search", 0.15, UI.Refresh) end)
  local inset = W.Inset(p); inset:SetPoint("TOPLEFT", 0, -28); inset:SetPoint("BOTTOMRIGHT", 0, 24)
  local note = W.Text(p, "GameFontDisableSmall"); note:SetPoint("BOTTOMLEFT", 6, 7); note:SetPoint("RIGHT", -256, 0); note:SetWordWrap(false)
  local sweep = W.Button(p, "Clean sweep", 110, function() UI.Open("sweep") end); sweep:SetPoint("BOTTOMRIGHT", -22, 0)
  local rules = W.Button(p, "Mail rules", 110, function() UI.Open("rules") end); rules:SetPoint("RIGHT", sweep, "LEFT", -4, 0)
  local empty = W.Text(inset, "GameFontDisable", "CENTER"); empty:SetPoint("CENTER"); empty:SetWidth(380)
  local function people() return UI.who and NS.db.characters[UI.who] and { UI.who } or NS.Characters(NS.Visible) end
  local function included(place) return not UI.where or UI.where == place end
  local grid = itemGrid(inset, function(tip, id)
    tip:AddLine(" ")
    for _, guid in ipairs(people()) do
      local c, parts = NS.db.characters[guid], {}
      for _, pl in ipairs(PLACES) do
        local n = included(pl[1]) and c[pl[1]] and c[pl[1]].items[id]
        if n then parts[#parts + 1] = n .. " " .. pl[2] end
      end
      if #parts > 0 then tip:AddDoubleLine(NS.Colored(c), table.concat(parts, ", "), 1, 1, 1, 1, 1, 1) end
    end
  end)
  grid:SetPoint("TOPLEFT", 8, -8); grid:SetPoint("BOTTOMRIGHT", -24, 6)
  return function()
    local counts, unseen = {}, {}
    for _, guid in ipairs(people()) do
      local c = NS.db.characters[guid]
      for _, pl in ipairs(PLACES) do
        if included(pl[1]) and c[pl[1]] then for id, n in pairs(c[pl[1]].items) do counts[id] = (counts[id] or 0) + n end end
      end
      if included("bank") and not c.bank then unseen[#unseen + 1] = c.name end
    end
    local found = grid.Draw(counts, UI.box:GetText())
    local one = UI.who and NS.db.characters[UI.who]
    empty:SetShown(found == 0)
    empty:SetText(next(counts) and "Nothing matches \"" .. UI.box:GetText() .. "\"." or one and UI.where == "bank" and not one.bank and "Open the bank once on this character." or "Nothing here.")
    if #unseen > 0 then note:SetText("Open the bank once on: " .. table.concat(unseen, ", "))
    elseif one then note:SetText("Bags: " .. NS.Age(one.bags and one.bags.seen) .. "    Bank: " .. NS.Age(one.bank.seen))
    else note:SetText("Hover an item to see who has it") end
  end
end
function UI.Search(text)
  UI.Open("inventory")
  if not UI.box then return end
  UI.who, UI.where = nil, nil
  UI.box:SetText(text or "")
  UI.Refresh()
end

-- One character: gear, bags, bank -----------------------------------------------------------------------------------------------------------
function pages.gear(p)
  local left = W.Inset(p); left:SetPoint("TOPLEFT", 0, 4); left:SetPoint("BOTTOMRIGHT", -250, 4)
  local model = CreateFrame("PlayerModel", nil, left); model:SetPoint("TOPLEFT", 56, -8); model:SetPoint("BOTTOMRIGHT", -56, 58)
  local figure = NS.Figures.Portrait(left)
  local slots = {}
  local function slot(id, point, x, y)
    local b = W.ItemButton(left, 36)
    b:SetPoint(point, x * 37 / 36, y * 37 / 36)
    b.gap = b:CreateTexture(nil, "OVERLAY"); b.gap:SetAllPoints(); b.gap:SetTexture("Interface\\Buttons\\CheckButtonHilight"); b.gap:SetVertexColor(1, 0.35, 0.25); b.gap:SetBlendMode("ADD")
    W.Tooltip(b, function(t, self)
      if self.item then W.ShowItem(t, self.item) else t:AddLine(_G[Gear.NAMES[id]] or "Empty"); t:AddLine("Nothing equipped", 0.6, 0.6, 0.6) end
    end)
    slots[id] = b
  end
  for i, id in ipairs(Gear.LEFT) do slot(id, "TOPLEFT", 10, -8 - (i - 1) * 40) end
  for i, id in ipairs(Gear.RIGHT) do slot(id, "TOPRIGHT", -10, -8 - (i - 1) * 40) end
  for i, id in ipairs(Gear.BOTTOM) do slot(id, "BOTTOM", (i - 2) * 42, 12) end

  local function box(height, above)
    local b = W.Inset(p); b:SetHeight(height); b:SetWidth(240)
    if above then b:SetPoint("TOPRIGHT", above, "BOTTOMRIGHT", 0, -8) else b:SetPoint("TOPRIGHT", 0, 4) end
    return b
  end
  local top = box(84)
  local cap = W.Text(top, "GameFontNormalSmall"); cap:SetPoint("TOPLEFT", 12, -12); cap:SetText("Item level")
  local ilvl = W.Text(top, "GameFontHighlightHuge"); ilvl:SetPoint("TOPLEFT", 12, -28)
  local info = W.Text(top, "GameFontDisableSmall"); info:SetPoint("BOTTOMLEFT", 12, 12); info:SetPoint("RIGHT", -8, 0); info:SetWordWrap(false)

  local todo = box(150, top)
  local cap2 = W.Text(todo, "GameFontNormalSmall"); cap2:SetPoint("TOPLEFT", 12, -12); cap2:SetText("To do, shown when you log in to it")
  local notes = W.Scroll(todo); notes:SetPoint("TOPLEFT", 8, -28); notes:SetPoint("BOTTOMRIGHT", -24, 34)
  local rows = W.Pool(function(i)
    return W.Check(notes.child, "", function() return false end, function() table.remove(NS.db.characters[UI.guid].todo, i); NS.Changed() end)
  end)
  local new = CreateFrame("EditBox", nil, todo, "InputBoxTemplate"); new:SetAutoFocus(false); new:SetMaxLetters(80)
  new:SetSize(150, 22); new:SetPoint("BOTTOMLEFT", 16, 8)
  local function add()
    local text = new:GetText():match("^%s*(.-)%s*$")
    local c = NS.db.characters[UI.guid]
    if text ~= "" and c then c.todo = c.todo or {}; table.insert(c.todo, text); new:SetText(""); NS.Changed() end
    new:ClearFocus()
  end
  new:SetScript("OnEnterPressed", add)
  local plus = W.Button(todo, "Add", 54, add); plus:SetPoint("BOTTOMRIGHT", -8, 8)

  local nextSpot = box(78, todo)
  local spotName = W.Text(nextSpot, "GameFontNormalSmall"); spotName:SetPoint("TOPLEFT", 12, -12)
  local bar = CreateFrame("Frame", nil, nextSpot, "ColoredProgressBarTemplate"); bar:SetPoint("TOPLEFT", 8, -24); bar:SetSize(222, 29)
  bar:SetFillTextureByColorType(ColoredProgressBarMixin.ColorType.Blue); bar.Text:SetFontObject("GameFontHighlightSmall")
  local need = W.Text(nextSpot, "GameFontHighlightSmall"); need:SetPoint("TOPLEFT", 12, -56)

  return function()
    local c = NS.db.characters[UI.guid]
    local both = Gear.TwoHanded(c)
    for id, b in pairs(slots) do
      local item = c.gear and c.gear[id]
      b:Put(item)
      b.gap:SetShown(c.gear ~= nil and not item and not Gear.OPTIONAL[id] and not (id == 17 and both))
      if not item then b:SetItemButtonTexture("Interface\\PaperDoll\\UI-Backpack-EmptySlot") end
    end
    local look = UI.guid .. (UI.guid == NS.guid and tostring(c.gearSeen) or "")
    local solid = NS.db.settings.style == "models"
    model:SetShown(solid)
    if solid then figure:Hide() else figure:Put(c) end
    if solid and model.look ~= look then
      model.look = look
      model:ClearModel()
      if UI.guid == NS.guid then model:SetUnit("player")
      else local d = NS.StandIn(c); if d then model:SetDisplayInfo(d) end end
    end
    ilvl:SetText(c.itemLevel or "?")
    info:SetText(("Level %d %s, %s"):format(c.level or 0, NS.ClassName(c), UI.guid == NS.guid and "you" or "played " .. NS.Age(c.seen)))
    local list = c.todo or {}
    for i, text in ipairs(list) do
      local r = rows(i); r:SetPoint("TOPLEFT", 0, -(i - 1) * 24); r.label:SetWidth(170); r.label:SetWordWrap(false); r.label:SetText(text); r:SetChecked(false)
    end
    rows.Hide(#list); notes.Fit(#list * 24)
    local s = G.NextSpot()
    spotName:SetText(s and "Next gathering spot: " .. s.name or "Every gathering spot is unlocked")
    bar:SetShown(s ~= nil); need:SetShown(s ~= nil)
    if s then
      bar:SetFillPercent(G.Progress(s) / s.need); bar:SetText("")
      need:SetText(("%d of %s at level %d"):format(G.Progress(s), NS.Plural(s.need, "character"), s.level))
    end
  end
end
local function containerPage(key, never)
  return function(p)
    local inset = W.Inset(p); inset:SetPoint("TOPLEFT", 0, 4); inset:SetPoint("BOTTOMRIGHT", 0, 24)
    local grid = itemGrid(inset); grid:SetPoint("TOPLEFT", 8, -8); grid:SetPoint("BOTTOMRIGHT", -24, 6)
    local empty = W.Text(inset, "GameFontDisable", "CENTER"); empty:SetPoint("CENTER")
    local note = W.Text(p, "GameFontDisableSmall"); note:SetPoint("BOTTOMLEFT", 6, 7)
    return function()
      local c = NS.db.characters[UI.guid]
      local data = c[key]
      local n = grid.Draw(data and data.items or {})
      empty:SetShown(n == 0); empty:SetText(data and "Empty." or never)
      local text = data and (key == "bank" and "Bank: " or "Bags: ") .. NS.Age(data.seen) or ""
      if key == "bags" and c.freeSlots then text = text .. ", " .. NS.Plural(c.freeSlots, "free slot") end
      if key == "bags" and c.inMail then text = text .. ". " .. NS.Plural(#c.inMail.letters, "letter") .. " on the way" end
      note:SetText(text)
    end
  end
end
pages.bags = containerPage("bags", "Log in to this character once.")
pages.bank = containerPage("bank", "Open the bank once on this character.")
function UI.OpenCharacter(guid)
  if not NS.db.characters[guid] then return end
  UI.Open("gear", guid)
end

-- Settings -------------------------------------------------------------------------------------------------------------------------------------
function pages.settings(p)
  local s = NS.db.settings
  local inset = W.Inset(p); inset:SetPoint("TOPLEFT", 0, 4); inset:SetPoint("BOTTOMRIGHT", 0, 4)
  local checks, y = {}, -14
  local function check(text, key, after)
    local b = W.Check(inset, text, function() return s[key] end, function(v) s[key] = v; if after then after() end; NS.Changed() end)
    b:SetPoint("TOPLEFT", 12, y); y = y - 27; checks[#checks + 1] = b
  end
  local function title(text, x, top) local t = W.Text(inset, "GameFontNormal"); t:SetPoint("TOPLEFT", x, top); t:SetText(text) end
  title("General", 14, y); y = y - 20
  check("Recipe lines on item tooltips", "recipeTooltip")
  check("To Craft lines on item tooltips", "craftTooltip")
  check("Who has it, on item tooltips", "itemCounts")
  check("Open the Gathering at mailboxes", "mailPanel")
  check("Minimap button", "minimap", function() UI.PlaceMinimap() end)
  y = y - 8; title("The Gathering", 14, y); y = y - 20
  local looks = {}
  for _, look in ipairs({ { "figures", "Little drawn characters" }, { "models", "3D models" }, { "list", "No characters, just a list" } }) do
    local b = CreateFrame("CheckButton", nil, inset, "UIRadioButtonTemplate"); b:SetPoint("TOPLEFT", 17, y - 5); y = y - 24
    b.label = W.Text(b, "GameFontHighlight"); b.label:SetPoint("LEFT", b, "RIGHT", 9, 0); b.label:SetText(look[2])
    b:SetScript("OnClick", function() s.style = look[1]; NS.Sound("IG_MAINMENU_OPTION_CHECKBOX_ON"); NS.Changed(); UI.Refresh() end)
    b.key = look[1]; looks[#looks + 1] = b
  end
  y = y - 4
  check("Show it on the Alts tab", "altsScene")
  check("Animate the characters", "animate", function() NS.Fire("ANIMATE") end)
  check("3D models: try alts' own gear", "savedGear")
  local exp = W.Text(inset, "GameFontDisableSmall"); exp:SetPoint("TOPLEFT", 44, y + 2); exp:SetWidth(270)
  exp:SetText("Experimental: borrows your current character's face, and only for alts of the same gender.")
  y = y - 34
  title("Window scale", 14, y - 4)
  local scale = W.Text(inset, "GameFontHighlight", "CENTER"); scale:SetPoint("TOPLEFT", 168, y - 4); scale:SetWidth(50)
  local function resize(by) return function() s.scale = math.max(0.7, math.min(1.4, math.floor((s.scale + by) * 20 + 0.5) / 20)); NS.Changed() end end
  local less, more = W.Button(inset, "-", 26, resize(-0.05)), W.Button(inset, "+", 26, resize(0.05))
  less:SetPoint("TOPLEFT", 140, y); more:SetPoint("TOPLEFT", 220, y)

  title("Gathering spot", 350, -14)
  local radios = {}
  local function radio(key, i)
    local b = CreateFrame("CheckButton", nil, inset, "UIRadioButtonTemplate"); b:SetPoint("TOPLEFT", 352, -14 - i * 24)
    b.label = W.Text(b, "GameFontHighlight"); b.label:SetPoint("LEFT", b, "RIGHT", 6, 0)
    b:SetScript("OnClick", function() s.spot = key; NS.Sound("IG_MAINMENU_OPTION_CHECKBOX_ON"); NS.Changed(); UI.Refresh() end)
    b.key = key; radios[i] = b
  end
  radio("auto", 1); for i, spot in ipairs(G.SPOTS) do radio(spot.key, i + 1) end
  local top = -14 - (#G.SPOTS + 2) * 24 - 10
  title("Hidden characters", 350, top)
  local list = W.Scroll(inset); list:SetPoint("TOPLEFT", 350, top - 18); list:SetPoint("BOTTOMRIGHT", -26, 10)
  local none = W.Text(inset, "GameFontDisableSmall"); none:SetPoint("TOPLEFT", 352, top - 20); none:SetText("None. Right-click a character to hide it.")
  local rows = W.Pool(function()
    local r = CreateFrame("Frame", nil, list.child); r:SetHeight(24)
    r.name = W.Text(r, "GameFontHighlight"); r.name:SetPoint("LEFT", 2, 0); r.name:SetPoint("RIGHT", -62, 0); r.name:SetWordWrap(false)
    r.show = W.Button(r, "Show", 56, function() NS.db.characters[r.guid].hidden = nil; NS.Changed() end); r.show:SetPoint("RIGHT", 0, 0)
    return r
  end)
  return function()
    for _, b in ipairs(checks) do b.Refresh() end
    for _, b in ipairs(looks) do b:SetChecked(s.style == b.key) end
    scale:SetText(math.floor(s.scale * 100 + 0.5) .. "%")
    for i, b in ipairs(radios) do
      local spot = G.SPOTS[i - 1]
      local open = not spot or G.Unlocked(spot)
      b:SetChecked(s.spot == b.key); b:SetEnabled(open)
      b.label:SetText(not spot and "Automatic: the newest one" or open and spot.name
        or ("%s |cff808080(%d of %s at level %d)|r"):format(spot.name, G.Progress(spot), NS.Plural(spot.need, "character"), spot.level))
      b.label:SetFontObject(open and "GameFontHighlight" or "GameFontDisable")
    end
    local hidden = NS.Characters(function(c) return c.hidden end)
    for i, guid in ipairs(hidden) do
      local r = rows(i); r.guid = guid; r:SetPoint("TOPLEFT", 0, -(i - 1) * 26); r:SetPoint("RIGHT"); r.name:SetText(NS.Colored(NS.db.characters[guid]))
    end
    rows.Hide(#hidden); list.Fit(#hidden * 26); none:SetShown(#hidden == 0)
  end
end

-- The window ----------------------------------------------------------------------------------------------------------------------------------------
local made = {}
local WIDE, HIGH = 700, 612 -- the smallest it goes: room for the Gathering and a few characters
local function build()
  win = CreateFrame("Frame", "HearthSideWindow", UIParent, "PortraitFrameTemplate")
  UI.win = win
  win:SetSize(WIDE, HIGH); win:SetFrameStrata("MEDIUM"); win:SetToplevel(true); win:Hide()
  W.Movable(win, "windowPlace")
  win:SetResizable(true)
  local saved = NS.db.settings.windowPlace
  if saved and saved[5] then win:SetSize(math.max(WIDE, saved[5]), math.max(HIGH, saved[6])) end
  win:RestorePlace(0, 0)
  table.insert(UISpecialFrames, "HearthSideWindow")
  local grip = CreateFrame("Button", nil, win, "PanelResizeButtonTemplate")
  grip:SetPoint("BOTTOMRIGHT", -4, 4); grip:SetFrameLevel(win:GetFrameLevel() + 520); grip:Init(win, WIDE, HIGH, 1100, 800)
  win.onResizeStopCallback = function() C_Timer.After(0, function() win:SavePlace() end); return true end
  win.back = W.Button(win, "All characters", 120, function() UI.Open(UI.PARENT[UI.view] or "alts") end); win.back:SetPoint("TOPRIGHT", -12, -30)
  for i = 1, #MAIN do
    local t = CreateFrame("Button", "HearthSideWindowTab" .. i, win, "PanelTabButtonTemplate", i)
    t:SetText(MAIN[i])
    if i == 1 then t:SetPoint("TOPLEFT", win, "BOTTOMLEFT", 12, 2) end
    t:SetScript("OnClick", function()
      NS.Sound("IG_CHARACTER_INFO_TAB")
      if UI.guid then UI.Open(CHARACTER_VIEWS[i], UI.guid) else UI.Open(VIEWS[i]) end
    end)
  end
  PanelTemplates_SetNumTabs(win, #MAIN)
  win:SetScript("OnShow", function() NS.Sound("IG_CHARACTER_INFO_OPEN") end)
  win:SetScript("OnHide", function() NS.Sound("IG_CHARACTER_INFO_CLOSE") end)
  win:HookScript("OnSizeChanged", function() NS.Schedule("resize", 0.05, UI.Refresh) end)
end
function UI.Refresh()
  if not win or not win:IsShown() then return end
  -- The character being looked at was just forgotten.
  if UI.guid and not NS.db.characters[UI.guid] then UI.Open("alts"); return end
  win:SetScale(NS.db.settings.scale)
  local c = UI.guid and NS.db.characters[UI.guid]
  win:SetTitle(c and c.name or "HearthSide")
  if c then win:GetPortrait():SetTexCoord(0, 1, 0, 1); W.Portrait(win:GetPortrait(), c)
  else win:GetPortrait():SetTexCoord(0, 1, 0, 1); win:SetPortraitToAsset("Interface\\Icons\\INV_Misc_Rune_01") end
  local parent = UI.PARENT[UI.view]
  win.back:SetShown(c ~= nil or parent ~= nil); win.back:SetText(parent and "Back" or "All characters")
  made[UI.view].refresh()
end
function UI.Open(view, guid)
  if not NS.me then NS.Print("Nothing is recorded yet. Try /reload."); return end
  if not win then build() end
  UI.view, UI.guid = view, guid
  if not made[view] then
    local p = CreateFrame("Frame", nil, win); p:SetPoint("TOPLEFT", 10, -64); p:SetPoint("BOTTOMRIGHT", -10, 6)
    made[view] = p
    p.refresh = pages[view](p)
  end
  for name, p in pairs(made) do p:SetShown(name == view) end
  local names, tab = guid and CHARACTER or MAIN, 1
  for i, v in ipairs(guid and CHARACTER_VIEWS or VIEWS) do if v == (UI.PARENT[view] or view) then tab = i end end
  for i = 1, #MAIN do win.Tabs[i]:SetText(names[i]); PanelTemplates_TabResize(win.Tabs[i], 0) end
  PanelTemplates_SetTab(win, tab)
  win:Show()
  UI.Refresh()
end
function UI.Toggle() if win and win:IsShown() then win:Hide() else UI.Open("alts") end end
NS.Listen("CHANGED", UI.Refresh)

-- When you log in: this character's notes, and other characters' mail that's about to run out -----------------------------------------------------------
local notice
function UI.Notices()
  local mine, mail = NS.me.todo or {}, {}
  for _, guid in ipairs(NS.Characters(function(c, guid) return guid ~= NS.guid and NS.Visible(c) end)) do
    local c = NS.db.characters[guid]
    local signs, words = NS.Signs(c, guid)
    if signs.red then for _, w in ipairs(words) do if w:find("expires") then mail[#mail + 1] = NS.Colored(c) .. ": " .. w end end end
  end
  return mine, mail
end
function UI.ShowNotices()
  local mine, mail = UI.Notices()
  if #mine + #mail == 0 then if notice then notice:Hide() end return end
  if not notice then
    notice = CreateFrame("Frame", "HearthSideNotes", UIParent, "PortraitFrameTemplate")
    notice:SetWidth(340); notice:SetPoint("TOP", 0, -140); notice:SetFrameStrata("MEDIUM")
    notice:SetPortraitToAsset("Interface\\Icons\\INV_Misc_Note_01")
    notice:SetMovable(true); notice:EnableMouse(true); notice:SetClampedToScreen(true); notice:RegisterForDrag("LeftButton")
    notice:SetScript("OnDragStart", notice.StartMoving); notice:SetScript("OnDragStop", notice.StopMovingOrSizing)
    table.insert(UISpecialFrames, "HearthSideNotes")
    notice.rows = W.Pool(function(i)
      local b = W.Check(notice, "", function() return false end, function() table.remove(NS.me.todo, i); NS.Changed(); UI.ShowNotices() end)
      b.label:SetWidth(270); return b
    end)
    notice.mail = W.Text(notice, "GameFontHighlight"); notice.mail:SetWidth(310)
  end
  notice:SetTitle(#mine > 0 and "To do on " .. NS.me.name or "Mail is about to expire")
  local y = -64
  for i, text in ipairs(mine) do
    local r = notice.rows(i); r:ClearAllPoints(); r:SetPoint("TOPLEFT", 14, y); r.label:SetText(text); r:SetChecked(false)
    y = y - math.max(26, r.label:GetStringHeight() + 10)
  end
  notice.rows.Hide(#mine)
  notice.mail:SetText(table.concat(mail, "\n")); notice.mail:ClearAllPoints(); notice.mail:SetPoint("TOPLEFT", 18, y - 4)
  if #mail > 0 then y = y - 8 - notice.mail:GetStringHeight() end
  notice:SetHeight(-y + 14); notice:Show()
end
NS.Listen("READY", function()
  C_Timer.After(3, function()
    local _, mail = UI.Notices()
    for _, line in ipairs(mail) do NS.Print(line) end
    UI.ShowNotices()
  end)
end)

-- Minimap button -----------------------------------------------------------------------------------------------------------------------------------------------
local mini, icons
local function hint(tip)
  tip:AddLine("HearthSide")
  tip:AddLine("Click for all your characters", 1, 1, 1); tip:AddLine("Right-click for the Gathering", 1, 1, 1)
end
function UI.PlaceMinimap()
  local s = NS.db.settings
  if icons then
    s.icon.hide = not s.minimap
    if s.minimap then icons:Show("HearthSide") else icons:Hide("HearthSide") end
    return
  end
  local a, r = math.rad(s.minimapAngle), Minimap:GetWidth() / 2 + 5
  local x, y = math.cos(a), math.sin(a)
  if GetMinimapShape and GetMinimapShape() == "SQUARE" then
    local q = math.sqrt(2) * r - 10
    x, y = math.max(-r, math.min(x * q, r)), math.max(-r, math.min(y * q, r))
  else x, y = x * r, y * r end
  mini:ClearAllPoints(); mini:SetPoint("CENTER", Minimap, "CENTER", x, y); mini:SetShown(s.minimap)
end
NS.Listen("READY", function()
  local s, picture = NS.db.settings, "Interface\\Icons\\INV_Misc_Rune_01"
  -- If another addon brought the usual minimap button library, join its buttons.
  local broker = LibStub and LibStub("LibDataBroker-1.1", true)
  broker = broker and broker:NewDataObject("HearthSide", { type = "launcher", label = "HearthSide", icon = picture, OnClick = HearthSide_OnCompartmentClick, OnTooltipShow = hint })
  icons = broker and LibStub("LibDBIcon-1.0", true)
  if icons then
    s.icon = s.icon or { minimapPos = s.minimapAngle }; s.icon.hide = not s.minimap
    icons:Register("HearthSide", broker, s.icon)
    return
  end
  mini = CreateFrame("Button", "HearthSideMinimapButton", Minimap)
  mini:SetSize(31, 31); mini:SetFrameStrata("MEDIUM"); mini:SetFrameLevel(8); mini:RegisterForClicks("LeftButtonUp", "RightButtonUp"); mini:RegisterForDrag("LeftButton")
  local icon = mini:CreateTexture(nil, "ARTWORK"); icon:SetTexture(picture); icon:SetTexCoord(0.08, 0.92, 0.08, 0.92); icon:SetSize(18, 18); icon:SetPoint("CENTER", 0, 1)
  local ring = mini:CreateTexture(nil, "OVERLAY"); ring:SetTexture("Interface\\Minimap\\MiniMap-TrackingBorder"); ring:SetSize(53, 53); ring:SetPoint("TOPLEFT")
  mini:SetHighlightTexture("Interface\\Minimap\\UI-Minimap-ZoomButton-Highlight")
  mini:SetScript("OnClick", HearthSide_OnCompartmentClick)
  W.Tooltip(mini, hint, "ANCHOR_LEFT")
  mini:SetScript("OnDragStart", function(self) self:SetScript("OnUpdate", function()
    local mx, my = Minimap:GetCenter(); local cx, cy = GetCursorPosition(); local k = Minimap:GetEffectiveScale()
    s.minimapAngle = math.deg(math.atan2(cy / k - my, cx / k - mx)); UI.PlaceMinimap()
  end) end)
  mini:SetScript("OnDragStop", function(self) self:SetScript("OnUpdate", nil) end)
  UI.PlaceMinimap()
end)
