-- The Crafts tab on a character, the To Craft tab in the main window, and the small farming list on screen.
local _, NS = ...
local W, Crafts, UI = NS.W, NS.Crafts, NS.UI
local pages = UI.pages
local GREEN, GOLD, GRAY = "|cff40ff40", "|cffffd100", "|cff808080"

-- Professions with a window full of recipes: blacksmithing, leatherworking, alchemy, cooking, mining (smelting), tailoring,
-- engineering, enchanting and first aid. Fishing, herbalism and skinning have nothing to scan.
local CRAFTING = { [164] = true, [165] = true, [171] = true, [185] = true, [186] = true, [197] = true, [202] = true, [333] = true, [129] = true }

local function itemName(id)
  local name, _, quality = C_Item.GetItemInfo(id)
  if not name then W.Await(id) end
  return name or "...", quality or 1
end
local function recipeIcon(r)
  local icon = r.icon
  if r.item then local _, _, _, _, i = C_Item.GetItemInfoInstant(r.item); icon = i or icon end
  return icon or "Interface\\Icons\\INV_Misc_QuestionMark"
end
local function recipeTip(tip, r, times)
  if r.item then W.ShowItem(tip, r.item) else tip:AddLine(r.name) end
  tip:AddLine(" "); tip:AddLine("Materials" .. (times > 1 and " for " .. times or ""), 1, 0.82, 0)
  local list = {}; for id, n in pairs(r.reagents) do list[#list + 1] = { id, n * times } end
  table.sort(list, function(a, b) return a[1] < b[1] end)
  for _, m in ipairs(list) do
    local have = Crafts.Stock(m[1]); local enough = have >= m[2]
    tip:AddDoubleLine((itemName(m[1])), have .. " / " .. m[2], 1, 1, 1, enough and 0.25 or 1, enough and 1 or 0.5, 0.25)
  end
end
UI.RecipeTip = recipeTip
local function whoHas(tip, id)
  for _, guid in ipairs(NS.Characters(function(c) return NS.Visible(c) and NS.SameGroup(c, NS.me) end)) do
    local c, n = NS.db.characters[guid], 0
    for _, place in ipairs({ "bags", "bank", "inMail" }) do n = n + (c[place] and c[place].items[id] or 0) end
    if n > 0 then tip:AddDoubleLine(NS.Colored(c), tostring(n), 1, 1, 1, 1, 1, 1) end
  end
end
local function row(parent, height, icon)
  local r = CreateFrame("Button", nil, parent); r:SetHeight(height)
  r:SetHighlightTexture("Interface\\QuestFrame\\UI-QuestTitleHighlight", "ADD")
  r.listsOwners = true
  r.icon = r:CreateTexture(nil, "ARTWORK"); r.icon:SetSize(icon, icon); r.icon:SetPoint("LEFT", 4, 0); r.icon:SetTexCoord(0.08, 0.92, 0.08, 0.92)
  return r
end

-- What one character can craft ---------------------------------------------------------------------------------------------------
function pages.crafts(p)
  local box = CreateFrame("EditBox", nil, p, "SearchBoxTemplate"); box:SetSize(200, 22); box:SetPoint("TOPLEFT", 60, 4)
  box:HookScript("OnTextChanged", function() NS.Schedule("search", 0.15, UI.Refresh) end)
  local inset = W.Inset(p); inset:SetPoint("TOPLEFT", 0, -24); inset:SetPoint("BOTTOMRIGHT", 0, 24)
  local list = W.Scroll(inset); list:SetPoint("TOPLEFT", 6, -6); list:SetPoint("BOTTOMRIGHT", -24, 6)
  local empty = W.Text(inset, "GameFontDisable", "CENTER"); empty:SetPoint("CENTER"); empty:SetWidth(420)
  local note = W.Text(p, "GameFontDisableSmall"); note:SetPoint("BOTTOMLEFT", 6, 7); note:SetPoint("RIGHT", -24, 0); note:SetWordWrap(false)
  local heads = W.Pool(function() return W.Text(list.child, "GameFontNormal") end)
  local rows = W.Pool(function()
    local r = row(list.child, 28, 24)
    r.name = W.Text(r, "GameFontHighlight"); r.name:SetPoint("LEFT", 36, 0); r.name:SetWidth(270); r.name:SetWordWrap(false)
    r.can = W.Text(r, "GameFontHighlightSmall", "RIGHT"); r.can:SetPoint("RIGHT", -190, 0)
    r.on = W.Text(r, "GameFontNormalSmall", "RIGHT"); r.on:SetPoint("RIGHT", -92, 0)
    r.add = W.Button(r, "Add", 60, function() NS.Sound("IG_MAINMENU_OPTION_CHECKBOX_ON"); Crafts.Add(UI.guid, r.id, 1) end); r.add:SetPoint("RIGHT", -6, 0)
    W.Tooltip(r, function(tip, self) recipeTip(tip, NS.db.recipes[self.id], 1) end)
    return r
  end)
  return function()
    local c, search = NS.db.characters[UI.guid], box:GetText():lower()
    local y, nh, n, known, again, unscanned = 0, 0, 0, 0, {}, {}
    for _, prof in ipairs(NS.Professions(c)) do
      local found, unread = {}, false
      for id, name in pairs(prof.data.recipes or {}) do
        known = known + 1
        if not NS.db.recipes[id] then unread = true
        elseif search == "" or name:lower():find(search, 1, true) then found[#found + 1] = { id = id, name = name } end
      end
      if unread then again[#again + 1] = prof.name end
      if not prof.data.scanned and CRAFTING[prof.id] then unscanned[#unscanned + 1] = prof.name end
      table.sort(found, function(a, b) if a.name ~= b.name then return a.name < b.name end return a.id < b.id end)
      if #found > 0 then
        nh = nh + 1; local h = heads(nh); h:SetText(prof.name); h:ClearAllPoints(); h:SetPoint("TOPLEFT", 6, -y - 6); y = y + 24
      end
      for _, f in ipairs(found) do
        n = n + 1
        local r, recipe = rows(n), NS.db.recipes[f.id]
        r.id = f.id; r:ClearAllPoints(); r:SetPoint("TOPLEFT", 0, -y); r:SetPoint("RIGHT"); y = y + 28
        r.icon:SetTexture(recipeIcon(recipe))
        r.name:SetText(f.name .. (recipe.makes > 1 and " x" .. recipe.makes or ""))
        local can, on = Crafts.CanMake(f.id), Crafts.Planned(UI.guid, f.id)
        r.can:SetText(can > 0 and GREEN .. "Materials for " .. can .. "|r" or GRAY .. "Missing materials|r")
        r.on:SetText(on > 0 and "On list: " .. on or "")
      end
    end
    rows.Hide(n); heads.Hide(nh); list.Fit(y)
    empty:SetShown(n == 0)
    local open = #again > 0 and again or unscanned
    local hint = #open > 0 and "Open " .. table.concat(open, " and ") .. " once on this character to fill this in." or ""
    empty:SetText(search ~= "" and known > 0 and "Nothing matches." or hint ~= "" and hint or "This character has no crafting recipes.")
    note:SetText(n > 0 and (hint ~= "" and hint or "Materials count everything your characters have. Add puts it on the To Craft list.") or "")
  end
end

-- Everything you want made, and what it takes ---------------------------------------------------------------------------------------
local STATUS = { ready = GREEN .. "Ready to craft|r", mail = "Mail materials", parts = "Make parts first", missing = GOLD .. "Needs materials|r" }
local GROUPS = { { "farm", "Farm" }, { "buy", "Buy from a vendor" }, { "make", "Make first" }, { "ready", "Have enough" } }
function pages.tocraft(p)
  local function head(text, x) local t = W.Text(p, "GameFontNormal"); t:SetPoint("TOPLEFT", x, 2); t:SetText(text) end
  head("To craft", 60); head("Materials", 366)
  local left = W.Inset(p); left:SetPoint("TOPLEFT", 0, -18); left:SetPoint("BOTTOM", 0, 32); left:SetWidth(350)
  local right = W.Inset(p); right:SetPoint("TOPLEFT", left, "TOPRIGHT", 8, 0); right:SetPoint("BOTTOMRIGHT", 0, 32)
  local list = W.Scroll(left); list:SetPoint("TOPLEFT", 6, -6); list:SetPoint("BOTTOMRIGHT", -24, 6)
  local mats = W.Scroll(right); mats:SetPoint("TOPLEFT", 6, -6); mats:SetPoint("BOTTOMRIGHT", -24, 6)
  local empty = W.Text(left, "GameFontDisable", "CENTER"); empty:SetPoint("CENTER"); empty:SetWidth(270)
  empty:SetText("Nothing yet. Click a character on the Alts tab, open its Crafts tab and add what you want made.")
  local make = W.Button(p, "What can we make?", 150, function() UI.Open("makers") end); make:SetPoint("TOPRIGHT", 0, 6)
  local s = NS.db.settings
  local down = W.Check(p, "Break down into raw materials", function() return s.breakDown end, function(v) s.breakDown = v; NS.Changed() end); down:SetPoint("BOTTOMLEFT", 0, 3)
  local hud = W.Check(p, "Show the farming list on screen", function() return s.farmList end, function(v) s.farmList = v; NS.Changed() end); hud:SetPoint("BOTTOMLEFT", 358, 3)
  local rows = W.Pool(function()
    local r = row(list.child, 38, 30)
    r.name = W.Text(r, "GameFontHighlight"); r.name:SetPoint("TOPLEFT", 42, -5); r.name:SetWidth(176); r.name:SetWordWrap(false)
    r.info = W.Text(r, "GameFontHighlightSmall"); r.info:SetPoint("TOPLEFT", 42, -21); r.info:SetWidth(194); r.info:SetWordWrap(false)
    local function change(by) return function() local e = r.entry; Crafts.Add(e.guid, e.recipe, IsShiftKeyDown() and by * 5 or by) end end
    r.more = W.Button(r, "+", 24, change(1)); r.more:SetPoint("RIGHT", -4, 0)
    r.n = W.Text(r, "GameFontHighlight", "CENTER"); r.n:SetWidth(30); r.n:SetPoint("RIGHT", r.more, "LEFT", 0, 0)
    r.less = W.Button(r, "-", 24, change(-1)); r.less:SetPoint("RIGHT", r.n, "LEFT", 0, 0)
    W.Tooltip(r, function(tip, self) recipeTip(tip, NS.db.recipes[self.entry.recipe], self.entry.n) end)
    return r
  end)
  local heads = W.Pool(function() return W.Text(mats.child, "GameFontNormalSmall") end)
  local items = W.Pool(function()
    local r = row(mats.child, 24, 20)
    r.name = W.Text(r, "GameFontHighlight"); r.name:SetPoint("LEFT", 30, 0); r.name:SetPoint("RIGHT", -92, 0); r.name:SetWordWrap(false)
    r.n = W.Text(r, "GameFontHighlight", "RIGHT"); r.n:SetPoint("RIGHT", -6, 0)
    W.Tooltip(r, function(tip, self)
      W.ShowItem(tip, self.m.id); tip:AddLine(" "); whoHas(tip, self.m.id)
      if self.m.make > 0 then tip:AddLine(NS.Colored(NS.db.characters[self.m.by]) .. " can make this", 1, 1, 1) end
    end)
    return r
  end)
  return function()
    down.Refresh(); hud.Refresh()
    local plan, elsewhere = Crafts.List()
    local _, status = Crafts.Plan()
    for i, e in ipairs(plan) do
      local r, recipe, c = rows(i), NS.db.recipes[e.recipe], NS.db.characters[e.guid]
      r.entry = e; r:ClearAllPoints(); r:SetPoint("TOPLEFT", 0, -(i - 1) * 40); r:SetPoint("RIGHT")
      r.icon:SetTexture(recipeIcon(recipe)); r.name:SetText(recipe.name or "?"); r.n:SetText(e.n)
      r.info:SetText(NS.Colored(c) .. ": " .. STATUS[status[e]])
    end
    rows.Hide(#plan); list.Fit(#plan * 40)
    empty:SetShown(#plan == 0)
    if elsewhere > 0 and #plan == 0 then empty:SetText("Nothing for this faction. " .. NS.Plural(elsewhere, "craft") .. " on the list belong to characters you can't mail from here.") end
    local groups, y, nh, n = Crafts.Sorted(), 0, 0, 0
    for _, g in ipairs(GROUPS) do
      if #groups[g[1]] > 0 then
        nh = nh + 1; local h = heads(nh); h:SetText(g[2]); h:ClearAllPoints(); h:SetPoint("TOPLEFT", 4, -y - 5); y = y + 20
        for _, m in ipairs(groups[g[1]]) do
          n = n + 1; local r = items(n)
          r.m = m; r:ClearAllPoints(); r:SetPoint("TOPLEFT", 0, -y); r:SetPoint("RIGHT"); y = y + 24
          local _, _, _, _, icon = C_Item.GetItemInfoInstant(m.id)
          r.icon:SetTexture(icon or "Interface\\Icons\\INV_Misc_QuestionMark"); r.name:SetText((itemName(m.id)))
          r.n:SetText(g[1] == "make" and "make " .. m.make or (g[1] == "ready" and GREEN or GOLD) .. m.have .. " / " .. m.need .. "|r")
        end
        y = y + 4
      end
    end
    heads.Hide(nh); items.Hide(n); mats.Fit(y)
  end
end

-- The farming list on screen --------------------------------------------------------------------------------------------------------------
local hud
local MOST = 10
function UI.DrawFarmList()
  if not NS.me then return end
  local farm = NS.db.settings.farmList and Crafts.Sorted().farm or {}
  if #farm == 0 then if hud then hud:Hide() end return end
  if not hud then
    hud = CreateFrame("Frame", "HearthSideFarmList", UIParent); hud:SetFrameStrata("LOW"); hud:SetSize(210, 40)
    local bg = hud:CreateTexture(nil, "BACKGROUND"); bg:SetAllPoints(); bg:SetColorTexture(0, 0, 0, 0.45)
    hud.title = W.Text(hud, "GameFontNormalSmall"); hud.title:SetPoint("TOPLEFT", 8, -6); hud.title:SetText("To farm")
    W.Movable(hud, "farmPlace"); hud:RestorePlace(500, 100)
    hud:SetScript("OnMouseUp", function(_, button) if button == "RightButton" then UI.Open("tocraft") end end)
    W.Tooltip(hud, function(tip) tip:AddLine("Drag to move. Right-click for the To Craft list.") end)
    hud.rows = W.Pool(function(i)
      local r = CreateFrame("Frame", nil, hud); r:SetHeight(18); r:SetPoint("TOPLEFT", 6, -4 - i * 19); r:SetPoint("RIGHT", -8, 0)
      r.icon = r:CreateTexture(nil, "ARTWORK"); r.icon:SetSize(16, 16); r.icon:SetPoint("LEFT"); r.icon:SetTexCoord(0.08, 0.92, 0.08, 0.92)
      r.n = W.Text(r, "GameFontHighlightSmall", "RIGHT"); r.n:SetPoint("RIGHT")
      r.name = W.Text(r, "GameFontHighlightSmall"); r.name:SetPoint("LEFT", 22, 0); r.name:SetPoint("RIGHT", -58, 0); r.name:SetWordWrap(false)
      return r
    end)
    hud.more = W.Text(hud, "GameFontDisableSmall"); hud.more:SetPoint("BOTTOMLEFT", 28, 6)
  end
  local n = math.min(MOST, #farm)
  for i = 1, n do
    local r, m = hud.rows(i), farm[i]
    local _, _, _, _, icon = C_Item.GetItemInfoInstant(m.id)
    r.icon:SetTexture(icon or "Interface\\Icons\\INV_Misc_QuestionMark"); r.name:SetText((itemName(m.id))); r.n:SetText(m.have .. " / " .. m.need)
  end
  hud.rows.Hide(n)
  hud.more:SetText(#farm > n and "and " .. #farm - n .. " more" or "")
  hud:SetScale(NS.db.settings.scale); hud:SetHeight(28 + n * 19 + (#farm > n and 16 or 0)); hud:Show()
end
NS.Listen("CHANGED", UI.DrawFarmList)
