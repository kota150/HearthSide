-- Small building blocks for the windows, all made from the game's own templates and art.
local _, NS = ...
local W = {}
NS.W = W

function W.Text(parent, font, justify, layer)
  local t = parent:CreateFontString(nil, layer or "OVERLAY", font or "GameFontHighlight")
  t:SetJustifyH(justify or "LEFT")
  return t
end
function W.Button(parent, text, width, onClick)
  local b = CreateFrame("Button", nil, parent, "UIPanelButtonTemplate")
  b:SetSize(width, 22); b:SetText(text); b:SetScript("OnClick", onClick)
  return b
end
function W.Inset(parent) return CreateFrame("Frame", nil, parent, "InsetFrameTemplate") end
function W.Check(parent, text, get, set)
  local b = CreateFrame("CheckButton", nil, parent, "UICheckButtonTemplate")
  b:SetSize(26, 26)
  b.label = W.Text(b, "GameFontHighlight"); b.label:SetPoint("LEFT", b, "RIGHT", 4, 0); b.label:SetText(text)
  b:SetScript("OnClick", function(self)
    local on = self:GetChecked() and true or false
    NS.Sound(on and "IG_MAINMENU_OPTION_CHECKBOX_ON" or "IG_MAINMENU_OPTION_CHECKBOX_OFF")
    set(on)
  end)
  b.Refresh = function() b:SetChecked(get()) end
  return b
end
-- A scrolling area. Put things in .child, then call Fit(height).
function W.Scroll(parent)
  local s = CreateFrame("ScrollFrame", nil, parent, "ScrollFrameTemplate")
  s.child = CreateFrame("Frame", nil, s); s.child:SetSize(1, 1); s:SetScrollChild(s.child)
  s.ScrollBar:SetHideIfUnscrollable(true)
  s:SetScript("OnSizeChanged", function(self, width) self.child:SetWidth(width) end)
  function s.Fit(height) s.child:SetSize(math.max(1, s:GetWidth()), math.max(1, height)) end
  return s
end
-- Reuses frames: pool(i) makes the i-th one the first time; pool.Hide(n) hides everything after n.
function W.Pool(make)
  local made = {}
  return setmetatable({ made = made, Hide = function(n) for i = n + 1, #made do made[i]:Hide() end end },
    { __call = function(_, i) made[i] = made[i] or make(i); made[i]:Show(); return made[i] end })
end
function W.Tooltip(frame, fill, anchor)
  frame:SetScript("OnEnter", function(self)
    GameTooltip:SetOwner(self, anchor or "ANCHOR_RIGHT")
    fill(GameTooltip, self)
    GameTooltip:Show()
  end)
  frame:SetScript("OnLeave", function() GameTooltip:Hide() end)
end
-- The game's race portrait, or the class icon for a race it has no picture of.
function W.Portrait(texture, c)
  local race = (c.race or ""):lower()
  local atlas = GetRaceAtlas(race, c.sex == 3 and "female" or "male", true)
  for _, name in ipairs({ atlas .. "-c60", atlas }) do
    if C_Texture.GetAtlasInfo(name) then texture:SetTexCoord(0, 1, 0, 1); texture:SetAtlas(name); return end
  end
  W.ClassIcon(texture, c)
end
function W.ClassIcon(texture, c)
  texture:SetTexture("Interface\\TargetingFrame\\UI-Classes-Circles")
  local at = CLASS_ICON_TCOORDS[c.class or ""]
  if at then texture:SetTexCoord(unpack(at)) else texture:SetTexCoord(0, 0.25, 0, 0.25) end
end
-- A game item slot. SetItem takes an item ID or link; the picture and border fill in when the game has loaded the item.
local waiting = {}
function W.ItemButton(parent, size)
  local b = CreateFrame("ItemButton", nil, parent)
  b:SetScale((size or 37) / 37)
  b:RegisterForClicks("LeftButtonUp", "RightButtonUp")
  function b:Put(item, count)
    self.item = item
    if not item then self:SetItemButtonTexture(nil); self:SetItemButtonQuality(nil); self:SetItemButtonCount(0); return end
    local _, _, _, _, icon = C_Item.GetItemInfoInstant(item)
    self:SetItemButtonTexture(icon or "Interface\\Icons\\INV_Misc_QuestionMark")
    local name, _, quality = C_Item.GetItemInfo(item)
    self:SetItemButtonQuality(quality, item)
    self:SetItemButtonCount(count or 1)
    if not name then local id = NS.ItemID(item) or item; waiting[id] = true end
  end
  return b
end
NS.On("GET_ITEM_INFO_RECEIVED", function(id)
  id = NS.Safe(id)
  if id and waiting[id] then waiting[id] = nil; NS.Schedule("items", 0.1, function() NS.Fire("CHANGED") end) end
end)
-- Asks the game to load an item, and redraws the windows once it has.
function W.Await(id) if not waiting[id] then waiting[id] = true; C_Item.RequestLoadItemDataByID(id) end end
function W.ShowItem(tip, item)
  if type(item) == "number" then tip:SetItemByID(item) else tip:SetHyperlink(item) end
end
function W.Money(copper) return GetMoneyString(copper or 0, true) end
-- Remembers where a window was dragged to.
function W.Movable(f, key)
  f:SetMovable(true); f:SetClampedToScreen(true); f:EnableMouse(true); f:RegisterForDrag("LeftButton")
  f:SetScript("OnDragStart", function(self) if not self.docked then self:StartMoving() end end)
  f:SetScript("OnDragStop", function(self) self:StopMovingOrSizing(); self:SavePlace() end)
  function f:SavePlace()
    if self.docked then return end
    local point, _, to, x, y = self:GetPoint(1)
    NS.db.settings[key] = { point, to, x, y, self:GetWidth(), self:GetHeight() }
  end
  function f:RestorePlace(x, y)
    local p = NS.db.settings[key]
    self:ClearAllPoints()
    if p then self:SetPoint(p[1], UIParent, p[2], p[3], p[4]) else self:SetPoint("CENTER", UIParent, "CENTER", x or 0, y or 0) end
  end
end
