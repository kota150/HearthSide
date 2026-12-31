-- A stand-in for the WoW client: enough to load the addon, move items, send mail and lay out every window, so tests can
-- check behaviour and tests/render.py can draw it. A widget method that isn't listed for its kind is an error, as in the game.
CLOCK = 1000
local EPOCH = 1798400000
MEASURE = MEASURE or function(text, font) return #text * 6 end

-- Widgets ------------------------------------------------------------------------------------------------------------------
local KIND, methods = {}, {}
local function kind(name, parent, quiet)
  local set = setmetatable({}, { __index = parent and methods[parent] })
  for m in (quiet or ""):gmatch("%S+") do set[m] = function() end end
  methods[name] = set; KIND[name] = parent or true
  return set
end
local R = kind("Region", nil, "SetIgnoreParentScale")
local T = kind("Texture", "Region", "SetBlendMode SetDesaturated AddMaskTexture SetRotation")
local FS = kind("FontString", "Region", "SetMaxLines SetNonSpaceWrap SetShadowOffset")
local F = kind("Frame", "Region", "SetToplevel SetClampedToScreen EnableMouse RegisterForDrag SetHitRectInsets StartMoving StopMovingOrSizing SetResizable EnableMouseWheel")
local B = kind("Button", "Frame", "RegisterForClicks SetPushedTexture SetDisabledTexture SetDisabledFontObject LockHighlight UnlockHighlight")
local CB = kind("CheckButton", "Button")
local E = kind("EditBox", "Frame", "SetAutoFocus SetMaxLetters ClearFocus SetFocus HighlightText")
local SF = kind("ScrollFrame", "Frame", "SetVerticalScroll")
local TT = kind("GameTooltip", "Frame")
local IB = kind("ItemButton", "Button")
local DD = kind("DropdownButton", "Button")
local MS = kind("ModelScene", "Frame", "SetCameraNearClip SetCameraFarClip SetLightVisible SetLightType SetLightDirection SetLightAmbientColor SetLightDiffuseColor")
local PM = kind("PlayerModel", "Frame")
local A = kind("Actor", nil, "SetYaw Undress")

local function widget(k, parent, name)
  ORDER = ORDER + 1
  local set = methods[k]; assert(set, "no such widget: " .. tostring(k))
  local o = setmetatable({ kind = k, parent = parent, name = name, scripts = {}, points = {}, shown = true, order = ORDER, alpha = 1, scale = 1, kids = {}, level = parent and (parent.level or 0) + 1 or 0 },
    { __index = function(_, key)
      if set[key] then return set[key] end
      if type(key) == "string" and key:match("^%u%l+%u") and not rawget(_, key) and (key:match("^Set") or key:match("^Get") or key:match("^Is") or key:match("^Register") or key:match("^Enable") or key:match("^Clear")) then
        error(k .. " has no method " .. key, 2)
      end
    end })
  if parent then parent.kids[#parent.kids + 1] = o end
  return o
end
local function run_script(o, name, ...) local s = o.scripts[name]; if s then s(o, ...) end end

-- Geometry: { left, bottom, right, top } in screen units, y up, honouring each frame's own scale.
local FRACTION = { TOPLEFT = { 0, 1 }, TOP = { .5, 1 }, TOPRIGHT = { 1, 1 }, LEFT = { 0, .5 }, CENTER = { .5, .5 }, RIGHT = { 1, .5 }, BOTTOMLEFT = { 0, 0 }, BOTTOM = { .5, 0 }, BOTTOMRIGHT = { 1, 0 } }
local function scaleOf(o) local s = 1; while o do s = s * o.scale; o = o.parent end return s end
function LINES(o, width)
  local text, lines = (o.text or ""):gsub("|T.-|t", "##"), {}
  local function bare(s) return (s:gsub("|c%x%x%x%x%x%x%x%x", ""):gsub("|r", "")) end
  for para in (text .. "\n"):gmatch("(.-)\n") do
    local cur = ""
    for word in para:gmatch("%S+") do
      local try = cur == "" and word or cur .. " " .. word
      if width and o.wrap ~= false and cur ~= "" and MEASURE(bare(try), o.font) > width then lines[#lines + 1] = cur; cur = word else cur = try end
    end
    lines[#lines + 1] = cur
  end
  return lines, bare
end
local HEIGHT = { GameFontHighlightHuge = 24, GameFontHighlightLarge = 18, GameFontBlack = 15 }
function LINE_HEIGHT(font) return HEIGHT[font] or (font or ""):find("Small") and 12 or 14 end
local function textSize(o, width)
  local lines, bare = LINES(o, width)
  local w = 0; for _, l in ipairs(lines) do w = math.max(w, MEASURE(bare(l), o.font)) end
  return w, #lines * LINE_HEIGHT(o.font)
end
function RECT(o)
  if o == UIParent then return { 0, 0, o.w, o.h } end
  local s, x, y = scaleOf(o), {}, {}
  local any
  for _, p in ipairs(o.points) do
    local rel = p[2] and RECT(p[2]) or { 0, 0, UIParent.w, UIParent.h }
    local at, from = FRACTION[p[3]], FRACTION[p[1]]
    x[from[1]] = rel[1] + (rel[3] - rel[1]) * at[1] + p[4] * s; y[from[2]] = rel[2] + (rel[4] - rel[2]) * at[2] + p[5] * s
    any = true
  end
  if not any then return nil end
  local w, h = (o.w or 0) * s, (o.h or 0) * s
  local function span(v, size) -- where it starts and ends, given one or two fixed points and a size
    if v[0] and v[1] then return v[0], v[1] end
    for _, f in ipairs({ 0, 1, .5 }) do if v[f] then return v[f] - size * f, v[f] + size * (1 - f) end end
  end
  if o.kind == "FontString" then
    local set = o.w and o.w > 0 and o.w or (x[0] and x[1] and (x[1] - x[0]) / s) or nil
    local tw, th = textSize(o, set)
    if not (o.w and o.w > 0) then w = tw * s end
    if not (o.h and o.h > 0) then h = th * s end
  end
  local l, r = span(x, w); local b, t = span(y, h)
  return { l, b, r, t }
end

function R:SetPoint(p, a, b, c, d)
  assert(FRACTION[p], "bad point " .. tostring(p))
  local rel, rp, x, y
  if type(a) == "table" then rel = a; if type(b) == "string" then rp, x, y = b, c, d else x, y = b, c end
  elseif type(a) == "string" then rp, x, y = a, b, c else x, y = a, b end
  for i = #self.points, 1, -1 do if self.points[i][1] == p then table.remove(self.points, i) end end
  self.points[#self.points + 1] = { p, rel or self.parent, rp or p, x or 0, y or 0 }
  local seen, look = {}, rel or self.parent
  if look == self then error("anchored to itself") end
end
function R:SetAllPoints(r) r = type(r) == "table" and r or self.parent; self.points = { { "TOPLEFT", r, "TOPLEFT", 0, 0 }, { "BOTTOMRIGHT", r, "BOTTOMRIGHT", 0, 0 } } end
function R:ClearAllPoints() self.points = {} end
function R:GetPoint(i) local p = self.points[i or 1]; if p then return p[1], p[2], p[3], p[4], p[5] end end
function R:GetWidth() local r = RECT(self); return r and (r[3] - r[1]) / scaleOf(self) or self.w or 0 end
function R:GetHeight() local r = RECT(self); return r and (r[4] - r[2]) / scaleOf(self) or self.h or 0 end
function R:GetCenter() local r = RECT(self); return (r[1] + r[3]) / 2, (r[2] + r[4]) / 2 end
function R:SetSize(w, h) self:SetWidth(w); self:SetHeight(h) end
function R:SetWidth(w) assert(type(w) == "number"); self.w = w; run_script(self, "OnSizeChanged", w, self.h or 0) end
function R:SetHeight(h) assert(type(h) == "number"); self.h = h; run_script(self, "OnSizeChanged", self.w or 0, h) end
function R:SetScale(s) assert(s > 0); self.scale = s end
function R:GetEffectiveScale() return scaleOf(self) end
function R:SetAlpha(a) self.alpha = a end
function R:GetAlpha() return self.alpha end
function R:IsShown() return self.shown end
function R:IsVisible() local o = self; while o do if not o.shown then return false end; o = o.parent end return true end
local function told(o, script) for _, k in ipairs(o.kids) do if k.shown then told(k, script); run_script(k, script) end end end
function R:Show() if not self.shown then self.shown = true; if self:IsVisible() then run_script(self, "OnShow"); told(self, "OnShow") end end end
function R:Hide() if self.shown then local was = self:IsVisible(); self.shown = false; if was then run_script(self, "OnHide"); told(self, "OnHide") end end end
function R:SetShown(v) assert(type(v) == "boolean" or v == nil, "SetShown needs true or false"); if v then self:Show() else self:Hide() end end
function R:SetParent(p)
  for i, k in ipairs(self.parent.kids) do if k == self then table.remove(self.parent.kids, i) break end end
  self.parent = p; p.kids[#p.kids + 1] = self
end
function R:GetParent() return self.parent end

function T:SetTexture(t) self.texture, self.atlas, self.color4 = t, nil, nil end
function T:GetTexture() return self.texture end
function T:SetAtlas(a) assert(ATLAS[a], "no atlas " .. tostring(a)); self.atlas, self.texture, self.coord = a, nil, nil end
function T:SetColorTexture(r, g, b, a) self.color4, self.texture, self.atlas = { r, g, b, a or 1 }, nil, nil end
function T:SetTexCoord(...) assert(select("#", ...) == 4); self.coord = { ... } end
function T:SetVertexOffset(i, x, y) assert(i >= 1 and i <= 4 and x and y); self.lean = x end
function T:SetVertexColor(r, g, b) self.tint = { r, g, b } end

function FS:SetText(t) assert(t == nil or type(t) == "string" or type(t) == "number"); self.text = tostring(t or "") end
function FS:GetText() return self.text end
function FS:SetFontObject(f) self.font = f end
function FS:SetTextColor(r, g, b) self.tint = { r, g, b } end
function FS:SetJustifyH(j) self.justify = j end
function FS:SetJustifyV(j) self.justifyV = j end
function FS:SetWordWrap(v) self.wrap = v end
function FS:GetStringHeight() local _, h = textSize(self, self.w); return h end
function FS:GetStringWidth() return (textSize(self)) end

function F:SetScript(e, f) self.scripts[e] = f end
function F:GetScript(e) return self.scripts[e] end
function F:HookScript(e, f) local old = self.scripts[e]; self.scripts[e] = old and function(...) old(...); f(...) end or f end
function F:CreateTexture(_, layer, _, sub) local t = widget("Texture", self); t.layer, t.sub = layer or "ARTWORK", sub or 0; return t end
function F:CreateFontString(_, layer, font) local t = widget("FontString", self); t.layer, t.font = layer or "OVERLAY", font; return t end
function F:SetFrameLevel(l) assert(l >= 0 and l <= 10000); self.level = l end
function F:GetFrameLevel() return self.level end
function F:SetFrameStrata(s) self.strata = s end
function F:SetMovable(v) self.movable = v end
function F:RegisterEvent(e) if not EVENTS[e] then error("unknown event " .. e) end self.events = self.events or {}; self.events[e] = true end

function B:SetNormalTexture(t) self.normal = self.normal or self:CreateTexture(nil, "ARTWORK"); self.normal:SetTexture(t); self.normal:SetAllPoints() end
function B:SetHighlightTexture() end
function B:SetText(t) self.Text = self.Text or self:CreateFontString(nil, "OVERLAY", "GameFontNormal"); if #self.Text.points == 0 then self.Text:SetPoint("CENTER"); self.Text.justify = "CENTER" end; self.Text:SetText(t) end
function B:GetText() return self.Text and self.Text.text end
function B:SetEnabled(v) assert(type(v) == "boolean", "SetEnabled needs true or false"); self.disabled = not v end
function B:Enable() self.disabled = false end
function B:Disable() self.disabled = true end
function B:IsEnabled() return not self.disabled end
function B:Click(button) if not self.disabled and self.scripts.OnClick then self.scripts.OnClick(self, button or "LeftButton") end end
function CB:SetChecked(v) self.checked = v and true or false end
function CB:GetChecked() return self.checked end
function CB:Click() if self.disabled then return end self.checked = not self.checked; self.scripts.OnClick(self, "LeftButton") end
function E:SetText(t) self.text = t; run_script(self, "OnTextChanged") end
function E:GetText() return self.text or "" end
function SF:SetScrollChild(c) self.scrollChild = c; c.points = { { "TOPLEFT", self, "TOPLEFT", 0, 0 } } end

function IB:SetItemButtonTexture(t) self.icon.texture = t; self.icon.shown = t ~= nil end
function IB:SetItemButtonQuality(q, item) assert(q == nil or type(q) == "number"); self.quality = q end
function IB:SetItemButtonCount(n) self.count = n; self.Count.text = n and n > 1 and tostring(n) or "" end
function SetItemButtonDesaturated(b, v) assert(type(v) == "boolean" or v == nil); b.gray = v end

function DD:SetupMenu(fn) self.menu = fn end

function TT:SetOwner(o) assert(o); self.owner, self.lines = o, {} end
function TT:GetOwner() return self.owner end
function TT:IsOwned(o) return self.owner == o end
function TT:AddLine(t) assert(type(t) == "string"); self.lines[#self.lines + 1] = t end
function TT:AddDoubleLine(a, b) assert(a and b); self.lines[#self.lines + 1] = a .. " = " .. b end
function TT:SetBagItem(bag, slot) self.lines[#self.lines + 1] = "bag " .. bag .. " " .. slot; showItem(self, BAGS[bag][slot].id) end
function TT:SetItemByID(id) showItem(self, id) end
function TT:SetHyperlink(l) showItem(self, tonumber(l:match("item:(%d+)"))) end

-- Model scenes. A camera at (d, 0, z) looking back along x, reporting pixels from the top left of a doubled canvas, so the
-- renderer sees what the game would show. The field of view is measured corner to corner, as a screenshot from the game proved.
function MS:SetCameraFieldOfView(v) self.fov = v end
function MS:SetCameraOrientationByYawPitchRoll(y, p, r) self.look = { y, p, r } end
function MS:SetCameraPosition(x, y, z) self.eye = { x, y, z } end
function MS:Project3DPointTo2D(x, y, z)
  local w, h = self:GetWidth() * 2, self:GetHeight() * 2
  local k = math.sqrt(w * w + h * h) / 2 / math.tan(self.fov / 2) / (self.eye[1] - x)
  return w / 2 + (y - self.eye[2]) * k, h / 2 - (z - self.eye[3]) * k, self.eye[1] - x
end
function MS:CreateActor(_, template) assert(template == "ModelSceneActorTemplate"); local a = widget("Actor", nil); a.scene = self; self.actors = self.actors or {}; table.insert(self.actors, a); a.x, a.y, a.z = 0, 0, 0; return a end
function A:SetPosition(x, y, z) self.x, self.y, self.z = x, y, z end
function A:SetScale(s) self.scale = s end
function A:SetAlpha(a) self.alpha = a end
function A:GetAlpha() return self.alpha end
function A:Show() self.shown = true end
function A:Hide() self.shown = false end
function A:SetAnimation(n, variation, speed, offset) self.anim, self.speed = n, speed or 1 end
function A:SetOnModelLoadedCallback(f) self.callback = f end
function A:GetOnModelLoadedCallback() return self.callback end
function A:IsLoaded() return self.ready or false end
local function loading(a, model)
  a.model, a.ready = model, false
  MODELLOADS = MODELLOADS + 1
  if BROKENMODELS then return false end
  C_Timer.After(0.3, function() if a.model == model then a.ready = true; if a.callback then a.callback(a) end end end)
  return true
end
function A:SetModelByFileID(id) assert(type(id) == "number"); return loading(self, id) end
function A:SetModelByCreatureDisplayID(id) assert(type(id) == "number"); return loading(self, "display" .. id) end
function A:SetModelByUnit(unit, _, _, _, _, _, race) assert(unit == "player"); return loading(self, "unit" .. (race or "")) end
function A:TryOn(link) assert(type(link) == "string"); self.worn = (self.worn or 0) + 1 end
function PM:ClearModel() self.model = nil end
function PM:SetUnit(u) self.model = u end
function PM:SetDisplayInfo(id) assert(type(id) == "number"); self.model = id end

-- Templates --------------------------------------------------------------------------------------------------------------------
local TEMPLATES = {}
local function portrait(f)
  f.look = "window"
  f.PortraitContainer = widget("Frame", f); f.PortraitContainer.points = { { "TOPLEFT", f, "TOPLEFT", 0, 0 } }; f.PortraitContainer.level = 400
  local p = f.PortraitContainer:CreateTexture(nil, "OVERLAY"); p:SetSize(60, 60); p:SetPoint("TOPLEFT", -5, 7); f.portrait = p; p.round = true
  local bar = widget("Frame", f); bar:SetPoint("TOPLEFT", 58, -1); bar:SetPoint("TOPRIGHT", -24, -1); bar:SetHeight(20); bar.level = 510
  f.TitleText = bar:CreateFontString(nil, "OVERLAY", "GameFontNormal"); f.TitleText:SetPoint("CENTER"); f.TitleText.justify = "CENTER"
  f.CloseButton = widget("Button", f); f.CloseButton:SetSize(24, 24); f.CloseButton:SetPoint("TOPRIGHT", 0, 0); f.CloseButton.look = "close"; f.CloseButton.level = 510
  f.CloseButton.scripts.OnClick = function() f:Hide() end
  f.SetTitle = function(self, t) self.TitleText:SetText(t) end
  f.GetPortrait = function(self) return self.portrait end
  f.SetPortraitToAsset = function(self, t) self.portrait:SetTexture(t) end
end
TEMPLATES.PortraitFrameTemplate = portrait
TEMPLATES.ButtonFrameTemplate = function(f) portrait(f); f.Inset = widget("Frame", f); f.Inset:SetPoint("TOPLEFT", 4, -60); f.Inset:SetPoint("BOTTOMRIGHT", -6, 26); f.Inset.look = "inset" end
TEMPLATES.InsetFrameTemplate = function(f) f.look = "inset" end
TEMPLATES.UIPanelButtonTemplate = function(f) f.look = "button" end
TEMPLATES.PanelTabButtonTemplate = function(f) f.look = "tab"; f.h = 32; f.parent.Tabs = f.parent.Tabs or {}; table.insert(f.parent.Tabs, f)
  local n = #f.parent.Tabs; if n > 1 then f:SetPoint("TOPLEFT", f.parent.Tabs[n - 1], "TOPRIGHT", 3, 0) end end
TEMPLATES.UICheckButtonTemplate = function(f) f.look = "check"; f:SetSize(32, 32) end
TEMPLATES.UIRadioButtonTemplate = function(f) f.look = "radio"; f:SetSize(16, 16) end
TEMPLATES.InputBoxTemplate = function(f) f.look = "edit" end
TEMPLATES.SearchBoxTemplate = function(f) f.look = "edit"; f.hint = "Search" end
TEMPLATES.WowStyle1DropdownTemplate = function(f) f.look = "dropdown"; f:SetHeight(25) end
TEMPLATES.PanelResizeButtonTemplate = function(f) f:SetSize(16, 16); f.look = "grip"; f.Init = function(self, target) assert(target) end end
TEMPLATES.ScrollFrameTemplate = function(f) f.look = "scroll"; f.clips = true; f.ScrollBar = { SetHideIfUnscrollable = function(_, v) assert(v ~= nil) end } end
TEMPLATES.ColoredProgressBarTemplate = function(f)
  f.look = "bar"; f:SetSize(67, 29); f.Text = f:CreateFontString(nil, "OVERLAY", "GameFontNormalSmall"); f.Text:SetPoint("CENTER", 0, 0); f.Text.justify = "CENTER"
  f.SetText = function(self, t) self.Text:SetText(t) end
  f.SetFillPercent = function(self, p) assert(p >= 0 and p <= 1); self.fill = p end
  f.SetFillTextureByColorType = function(self, c) assert(c) end
end
function CreateFrame(k, name, parent, template, id)
  local f = widget(k, parent, name); frames[#frames + 1] = f; f.id = id
  if k == "ItemButton" then
    f:SetSize(37, 37); f.icon = f:CreateTexture(nil, "BORDER"); f.icon:SetAllPoints(); f.look = "item"
    f.Count = f:CreateFontString(nil, "ARTWORK", "NumberFontNormal"); f.Count:SetPoint("BOTTOMRIGHT", -5, 2)
  end
  if template then assert(TEMPLATES[template], "no template " .. template)(f) end
  if name then _G[name] = f end
  if k == "Frame" and name == nil and not parent then f.shown = true end
  return f
end

-- World state, put back to the start by RESET ---------------------------------------------------------------------------------------
EVENTS = {}
for e in ([[ADDON_LOADED PLAYER_LOGIN PLAYER_LOGOUT PLAYER_LEVEL_UP BAG_UPDATE_DELAYED PLAYERBANKSLOTS_CHANGED BANKFRAME_OPENED BANKFRAME_CLOSED PLAYER_MONEY UPDATE_EXHAUSTION
  PLAYER_UPDATE_RESTING SKILL_LINES_CHANGED TRADE_SKILL_SHOW TRADE_SKILL_LIST_UPDATE NEW_RECIPE_LEARNED MAIL_INBOX_UPDATE UPDATE_PENDING_MAIL PLAYER_EQUIPMENT_CHANGED
  PLAYER_AVG_ITEM_LEVEL_UPDATE MAIL_SEND_SUCCESS MAIL_FAILED MAIL_SHOW MAIL_CLOSED ITEM_LOCK_CHANGED GET_ITEM_INFO_RECEIVED UNIT_SPELLCAST_SUCCEEDED UPDATE_INSTANCE_INFO TIME_PLAYED_MSG UPDATE_FACTION QUEST_TURNED_IN OWNED_AUCTIONS_UPDATED]]):gmatch("%S+") do EVENTS[e] = true end
Enum = { BagIndex = { Keyring = -1, Backpack = 0, Bag_1 = 1, Bag_2 = 2, Bag_3 = 3, Bag_4 = 4, ReagentBag = 5 }, ItemClass = { Recipe = 9 }, TooltipDataType = { Item = 0 }, CraftingReagentType = { Modifying = 0, Basic = 1 }, ModelLightType = { Directional = 0, Point = 1 },
  GameRule = { HardcoreRuleset = 1, PvPRuleset = 2, RPRuleset = 3 } }
for i = 1, 9 do Enum.BagIndex["CharacterBankTab_" .. i] = 5 + i end
Constants = { CharacterNameSeparatorConsts = { CHARACTERNAME_SURNAME_SEPARATOR = " " } }
SOUNDKIT = setmetatable({}, { __index = function(_, k) return #k end })
ColoredProgressBarMixin = { ColorType = { Blue = 1 } }
ATLAS = {}
for a in ([[raceicon-human-male raceicon-human-female raceicon-gnome-male raceicon-gnome-female raceicon-dwarf-male raceicon-dwarf-female raceicon-nightelf-male raceicon-nightelf-female
  raceicon-orc-male raceicon-orc-female raceicon-troll-male raceicon-troll-female raceicon-tauren-male raceicon-tauren-female raceicon-undead-male raceicon-undead-female raceicon-skyborne-male-c60 raceicon-skyborne-female-c60
  housing-dashboard-bg-elwynn housing-dashboard-bg-duratar shop-card-generic-tradingpost charactercreate-startingzone-worgen charactercreate-startingzone-magharorc charactercreate-startingzone-kultiran charactercreate-startingzone-troll charactercreate-startingzone-pandaren charactercreate-startingzone-vulpera
  scoreboard-charactermodels-shadow charactercreate-ring-select QuestBG-Parchment]]):gmatch("%S+") do ATLAS[a] = true; ATLAS[a:gsub("^raceicon%-", "raceicon128-")] = true end
C_Texture = { GetAtlasInfo = function(a) if ATLAS[a] then return { file = "atlas:" .. a, leftTexCoord = 0, rightTexCoord = 1, topTexCoord = 0, bottomTexCoord = 1, width = 100, height = 100 } end end }
function GetRaceAtlas(race, gender, big) return (big and "raceicon128-" or "raceicon-") .. (race == "scourge" and "undead" or race) .. "-" .. gender end
CLASS_ICON_TCOORDS, RAID_CLASS_COLORS, LOCALIZED_CLASS_NAMES_MALE = {}, {}, {}
for i, c in ipairs({ { "WARRIOR", "ffc69b6d" }, { "MAGE", "ff3fc7eb" }, { "ROGUE", "fffff468" }, { "DRUID", "ffff7c0a" }, { "HUNTER", "ffaad372" }, { "SHAMAN", "ff0070dd" }, { "PRIEST", "ffffffff" }, { "WARLOCK", "ff8788ee" }, { "PALADIN", "fff48cba" } }) do
  local col, row = (i - 1) % 4, math.floor((i - 1) / 4)
  CLASS_ICON_TCOORDS[c[1]] = { col / 4, (col + 1) / 4, row / 4, (row + 1) / 4 }; RAID_CLASS_COLORS[c[1]] = { colorStr = c[2] }; LOCALIZED_CLASS_NAMES_MALE[c[1]] = c[1]:sub(1, 1) .. c[1]:sub(2):lower()
end
LOCALIZED_CLASS_NAMES_FEMALE = LOCALIZED_CLASS_NAMES_MALE
ITEM_MIN_SKILL, ITEM_CONJURED, ITEM_BIND_QUEST, ITEM_SOULBOUND, CANCEL = "Requires %s (%d)", "Conjured Item", "Quest Item", "Soulbound", "Cancel"
HEADSLOT, NECKSLOT, SHOULDERSLOT, BACKSLOT = "Head", "Neck", "Shoulders", "Back"
-- id = { name, quality, icon, class, note in the tooltip }
ITEMS = {
  [2589] = { "Linen Cloth", 1, "INV_Fabric_Linen_01" }, [2592] = { "Wool Cloth", 1, "INV_Fabric_Wool_01" }, [2770] = { "Copper Ore", 1, "INV_Ore_Copper_01" }, [858] = { "Lesser Healing Potion", 1, "INV_Potion_50", 0 },
  [2840] = { "Copper Bar", 1, "INV_Ingot_02" }, [6948] = { "Hearthstone", 1, "INV_Misc_Rune_01", 15, "Soulbound" }, [5350] = { "Conjured Water", 1, "INV_Drink_06", 0, "Conjured Item" }, [12] = { "Quest Thing", 1, "INV_Misc_Note_01", 12, "Quest Item" },
  [2092] = { "Worn Dagger", 1, "INV_Weapon_ShortBlade_05" }, [935] = { "Night Watch Shortsword", 2, "INV_Sword_04" }, [1482] = { "Shadowfang", 3, "INV_Sword_13" }, [765] = { "Silverleaf", 1, "INV_Misc_Herb_10" }, [2450] = { "Briarthorn", 1, "INV_Misc_Root_01" },
  [1206] = { "Moss Agate", 2, "INV_Misc_Gem_Emerald_02" }, [2598] = { "Pattern: Red Linen Robe", 2, "INV_Scroll_03", 9 }, [99999] = { "Pattern: Strange New Hat", 2, "INV_Scroll_03", 9 }, [8953] = { "Book of Class Things", 1, "INV_Misc_Book_09", 9 },
}
ITEMS[7001] = { "Fine Robe", 2, "INV_Chest_Cloth_12", 4, where = "INVTYPE_CHEST", sub = 1, level = 25, needs = 18, stack = 1 }; ITEMS[7002] = { "Old Robe", 1, "INV_Chest_Cloth_12", 4, where = "INVTYPE_CHEST", sub = 1, level = 9, stack = 1 }
for _, id in ipairs({ 2589, 2592, 2996 }) do if ITEMS[id] then ITEMS[id].sub = 5 end end
C_Item = {}
function C_Item.GetItemInfoInstant(l) local id = tonumber(l) or tonumber(tostring(l):match("item:(%d+)")); local i = ITEMS[id]; if not i then return end return id, "", "", "", "Interface\\Icons\\" .. i[3], i[4] or 7, i.sub or 0 end
function C_Item.GetItemInfo(l) local id = tonumber(l) or tonumber(tostring(l):match("item:(%d+)")); local i = ITEMS[id]; if not i or UNLOADED[id] then return end return i[1], "|Hitem:" .. id .. "|h[" .. i[1] .. "]|h", i[2], i.level or 10, i.needs or 0, "", "", i.stack or 20, i.where or "", 0, 0, i[4] or 7, i.sub or 0, i.bind or 0 end
function C_Item.RequestLoadItemDataByID(id) REQUESTED[id] = true end
C_TooltipInfo = { GetBagItem = function(bag, slot) local s = BAGS[bag][slot]; local i = s and ITEMS[s.id]; if i then return { lines = { { leftText = i[1] }, { leftText = i[5] } } } end end }
TooltipDataProcessor = { AddTooltipPostCall = function(_, fn) local old = POSTCALL; POSTCALL = old and function(...) old(...); fn(...) end or fn end }
function showItem(tip, id) tip.lines[#tip.lines + 1] = ITEMS[id] and ITEMS[id][1] or "item " .. id; POSTCALL(tip, { id = id, lines = TOOLTIP or {} }) end

-- Recipes: a bolt from cloth, a robe from bolts, and two alchemy recipes that turn into each other.
RECIPES = { [2963] = { name = "Bolt of Linen Cloth", item = 2996, reagents = { [2589] = 2 } }, [2389] = { name = "Red Linen Robe", item = 2572, reagents = { [2996] = 3, [2320] = 2, [2604] = 2 } },
  [3915] = { name = "Brown Linen Shirt", item = 4344, reagents = { [2996] = 1, [2320] = 1 } }, [7418] = { name = "Enchant Bracer - Minor Health", reagents = { [10940] = 1 } },
  [501] = { name = "Transmute: A to B", item = 9002, reagents = { [9001] = 1 } }, [502] = { name = "Transmute: B to A", item = 9001, reagents = { [9002] = 1 } } }
for id, i in pairs({ [2996] = { "Bolt of Linen Cloth", 1, "INV_Fabric_Linen_02" }, [2572] = { "Red Linen Robe", 2, "INV_Chest_Cloth_12" }, [2320] = { "Coarse Thread", 1, "INV_Fabric_Linen_01" }, [2604] = { "Red Dye", 1, "INV_Potion_54" },
  [4344] = { "Brown Linen Shirt", 1, "INV_Shirt_01" }, [10940] = { "Strange Dust", 1, "INV_Enchant_DustStrange" }, [9001] = { "Thing A", 1, "INV_Ingot_02" }, [9002] = { "Thing B", 1, "INV_Ingot_02" } }) do ITEMS[id] = i end

-- Containers. BAGS[bag] = { size = n, kind = 0, [slot] = { id, n, bound, locked } }; the server takes LAG seconds to move anything.
local function later(fn) if LAG > 0 then C_Timer.After(LAG, fn) else fn() end end
C_Container = {}
function C_Container.GetContainerNumSlots(b) return BAGS[b] and (b < 6 or BANKOPEN) and BAGS[b].size or 0 end
function C_Container.GetContainerNumFreeSlots(b) if C_Container.GetContainerNumSlots(b) == 0 then return 0, 0 end local n = 0; for i = 1, BAGS[b].size do if not BAGS[b][i] then n = n + 1 end end return n, BAGS[b].kind or 0 end
function C_Container.GetContainerItemInfo(b, s) local i = C_Container.GetContainerNumSlots(b) > 0 and BAGS[b][s]; if i then return { itemID = i.id, stackCount = i.n or 1, isLocked = i.locked or false, isBound = i.bound or false, quality = ITEMS[i.id][2], iconFileID = 1, hyperlink = "item:" .. i.id } end end
function C_Container.PickupContainerItem(b, s)
  local at = BAGS[b][s]
  if CURSOR then
    if CURSOR.split then -- the rest of a split stack lands on the server a moment later
      local c = CURSOR; CURSOR = nil
      assert(not at, "dropped a split stack on something")
      if NOSPLIT then c.from.locked = nil; return end
      later(function() c.from.n = c.from.n - c.n; c.from.locked = nil; BAGS[b][s] = { id = c.from.id, n = c.n }; fire("ITEM_LOCK_CHANGED"); fire("BAG_UPDATE_DELAYED") end)
    else CURSOR.item.locked = nil; CURSOR = nil end
  elseif at and not at.locked then at.locked = true; CURSOR = { item = at, bag = b, slot = s }; fire("ITEM_LOCK_CHANGED") end
end
function C_Container.SplitContainerItem(b, s, n) local i = BAGS[b][s]; if CURSOR or i.locked or n >= (i.n or 1) then return end i.locked = true; CURSOR = { split = true, from = i, n = n } end
function CursorHasItem() return CURSOR ~= nil end
function ClearCursor() if CURSOR then (CURSOR.item or CURSOR.from).locked = nil; CURSOR = nil end end
function GetCursorInfo() if CURSOR then return "item", (CURSOR.item or CURSOR.from).id end end
C_Cursor = { GetCursorItem = function() if CURSOR and CURSOR.bag then return { IsBagAndSlot = function() return true end, GetBagAndSlot = function() return CURSOR and CURSOR.bag or -9, CURSOR and CURSOR.slot end } end end }

-- Mail. The window, its Send page, and a server that delivers or refuses.
ATTACHMENTS_MAX_SEND = 12
function HasSendMailItem(i) return ATTACHED[i] ~= nil end
function GetSendMailItem(i) local a = ATTACHED[i]; if a then return ITEMS[a.item.id][1], a.item.id, 1, a.item.n or 1 end end
function ClickSendMailItemButton(i, clear)
  if clear then local a = ATTACHED[i]; if a then a.item.locked = nil; ATTACHED[i] = nil end return end
  if CURSOR and CURSOR.item and not ITEMS[CURSOR.item.id].unmailable then local c = CURSOR; CURSOR = nil; later(function() ATTACHED[i] = c end) end
end
function MailFrameTab_OnClick(_, n) MAILTAB = n end
function SendMail(to, subject) SENTMAIL[#SENTMAIL + 1] = { to = to, subject = subject, items = {} }; local m = SENTMAIL[#SENTMAIL]
  for i = 1, 12 do if ATTACHED[i] then m.items[#m.items + 1] = { ATTACHED[i].item.id, ATTACHED[i].item.n or 1 } end end
  later(function()
    if REFUSE then fire("MAIL_FAILED"); return end
    for i = 1, 12 do local a = ATTACHED[i]; if a then BAGS[a.bag][a.slot] = nil; ATTACHED[i] = nil end end
    MONEY = MONEY - 30 * math.max(1, #m.items); fire("MAIL_SEND_SUCCESS"); fire("BAG_UPDATE_DELAYED"); fire("PLAYER_MONEY")
  end)
end
function hooksecurefunc(name, fn) local old = _G[name]; _G[name] = function(...) old(...); fn(...) end end
function GetInboxNumItems() return #INBOX end
function GetInboxHeaderInfo(i) return nil, nil, "Someone", "Subject", 0, 0, INBOX[i] end
function HasNewMail() return NEWMAIL end
function openMailbox() MailFrame:Show(); fire("MAIL_SHOW"); run(0.5) end
function closeMailbox() MailFrame:Hide(); fire("MAIL_CLOSED"); run(0.2) end

-- The rest --------------------------------------------------------------------------------------------------------------------------------
function GetTime() return CLOCK end
function GetServerTime() return EPOCH + math.floor(CLOCK) end
C_Timer = { After = function(s, f) TIMERS[#TIMERS + 1] = { CLOCK + s, f } end }
function PlaySound(id) assert(id); SOUNDS = SOUNDS + 1 end
function UnitName() return ME.first, ME.last end
function UnitGUID() return ME.guid end
function UnitClass() return ME.class, ME.class end
function UnitRace() return ME.race, ME.race, ME.raceID or 1 end
function UnitSex() return ME.sex or 2 end
function UnitLevel() return ME.level end
function UnitFactionGroup() return ME.faction or "Alliance" end
function UnitXPMax() return 1000 end
function GetXPExhaustion() return ME.rested end
function IsResting() return ME.inn or false end
function GetRealmName() return "Realm" end
function RegionalUniqueNamesEnabled() return true end
C_GameRules = { IsGameRuleActive = function(id) return ME.rules and ME.rules[id] or false end }
function GetMoney() return MONEY end
function GetMoneyString(c) return ("%d|cffffd700g|r %02d|cffc7c7cfs|r %02d|cffeda55fc|r"):format(math.floor(c / 10000), math.floor(c / 100) % 100, c % 100) end
function GetProfessions() local p = ME.professions or {}; return p[1] and 1, p[2] and 2, nil, p[3] and 3, p[4] and 4 end
function GetProfessionInfo(i) local p = ME.professions[i]; return p[1], 1, p[3], p[4], 0, 0, p[2] end
C_Reputation = { GetNumFactions = function() return #FACTIONS end, GetFactionDataByIndex = function(i) local f = FACTIONS[i]; return { factionID = f[1], name = f[2], reaction = f[3], currentReactionThreshold = f[4], nextReactionThreshold = f[5], currentStanding = f[6], isHeader = f[7] or false, isHeaderWithRep = false } end }
for i, n in ipairs({ "Hated", "Hostile", "Unfriendly", "Neutral", "Friendly", "Honored", "Revered", "Exalted" }) do _G["FACTION_STANDING_LABEL" .. i] = n end
C_QuestLog = { IsQuestFlaggedCompleted = function(id) return QUESTS[id] or false end }
function C_Item.GetItemCount(id) local n = 0; for _, b in pairs(BAGS) do for _, s in ipairs(b) do if s.id == id then n = n + (s.n or 1) end end end return n end
Enum.AuctionStatus = { Active = 0, Sold = 1 }
C_AuctionHouse = { GetNumOwnedAuctions = function() return #AUCTIONS end, GetOwnedAuctionInfo = function(i) local a = AUCTIONS[i]; return { itemKey = { itemID = a[1] }, quantity = a[2], timeLeftSeconds = a[3], status = a[4] or 0, buyoutAmount = 100 } end }
function GetNumSavedInstances() return #SAVED end
function GetSavedInstanceInfo(i) return unpack(SAVED[i], 1, 12) end
function RequestRaidInfo() C_Timer.After(0.5, function() fire("UPDATE_INSTANCE_INFO") end) end
C_TradeSkillUI = { GetRecipeCooldown = function(id) local cd = COOLDOWNS[id]; return cd, cd ~= nil, 0, 0 end, GetBaseProfessionInfo = function() return { professionID = TRADE and TRADE.skill or 0 } end, GetAllRecipeIDs = function() local t = {}; for id in pairs(TRADE.recipes) do t[#t + 1] = id end return t end,
  GetRecipeInfo = function(id) return { learned = TRADE.recipes[id], name = RECIPES[id] and RECIPES[id].name or "Recipe " .. id } end,
  GetRecipeSchematic = function(id) local r, slots = RECIPES[id], {}; if not r then return { name = "", quantityMin = 1, reagentSlotSchematics = {} } end
    for item, n in pairs(r.reagents) do slots[#slots + 1] = { reagentType = 1, quantityRequired = n, reagents = { { itemID = item } } } end
    slots[#slots + 1] = { reagentType = 0, quantityRequired = 1, reagents = { { itemID = 2770 } } }
    return { name = r.name, outputItemID = r.item, icon = 136244, quantityMin = r.makes or 1, reagentSlotSchematics = slots } end, IsTradeSkillLinked = function() return TRADE.linked end, GetTradeSkillDisplayName = function(id) return ({ [197] = "Tailoring", [171] = "Alchemy" })[id] end }
C_Spell = { GetSpellName = function(id) return "Spell " .. id end }
C_PaperDollInfo = { GetMinItemLevel = function() return 0 end }
function GetAverageItemLevel() return ILVL + 5, ILVL end
function GetInventoryItemID(_, s) return GEAR[s] end
function GetInventoryItemLink(_, s) return GEAR[s] and "|Hitem:" .. GEAR[s] .. "::|h[x]|h" end
function GetBuildInfo() return "1.60.1", "71619", "", 16001 end
function IsModifiedClick(what) return what == "SPLITSTACK" and SHIFT or false end
function HandleModifiedItemClick() end
function IsShiftKeyDown() return SHIFT or false end
function GetCursorPosition() return 0, 0 end
StaticPopupDialogs, SlashCmdList = {}, {}
function StaticPopup_Show(which, text, _, data) POPUP = { which, text, data } end
MenuUtil = { CreateContextMenu = function(owner, fn) MENU = {}; fn(owner, { CreateTitle = function() end, CreateButton = function(_, t, f) MENU[t] = f; return { CreateButton = function(_, u, g) MENU[t .. " " .. u:gsub("|c%x%x%x%x%x%x%x%x", ""):gsub("|r", "")] = g end } end }) end }
function PanelTemplates_SetNumTabs(f, n) f.numTabs = n end
function PanelTemplates_SetTab(f, n) f.selectedTab = n; for i, t in ipairs(f.Tabs) do t.selected = i == n end end
function PanelTemplates_SelectTab(t) t.selected = true; t:Disable() end
function PanelTemplates_DeselectTab(t) t.selected = false; t:Enable() end
function PanelTemplates_TabResize(t) t.w = MEASURE(t.Text.text, "GameFontNormalSmall") + 32 end

function fire(event, ...) assert(EVENTS[event], event); for _, f in ipairs(frames) do if f.events and f.events[event] then f.scripts.OnEvent(f, event, ...) end end end
function step(dt)
  CLOCK = CLOCK + dt
  local due = {}
  for i = #TIMERS, 1, -1 do if TIMERS[i][1] <= CLOCK then table.insert(due, 1, table.remove(TIMERS, i)) end end
  for _, t in ipairs(due) do t[2]() end
  for _, f in ipairs(frames) do if f.scripts.OnUpdate and f:IsVisible() then f.scripts.OnUpdate(f, dt) end end
end
function run(seconds, dt) dt = dt or 0.05; for _ = 1, math.floor(seconds / dt + 0.5) do step(dt) end end
function days(n) CLOCK = CLOCK + n * 86400 end
function enter(f) f.scripts.OnEnter(f); return table.concat(GameTooltip.lines, "\n") end
function slash(text) SlashCmdList.HEARTHSIDE(text) end

function RESET()
  CLOCK, ORDER, frames, TIMERS, ERRORS, PRINTED, SOUNDS, MODELLOADS = 1000, 0, {}, {}, {}, {}, 0, 0
  UNLOADED, REQUESTED, SENTMAIL, ATTACHED, INBOX = {}, {}, {}, {}, {}
  CURSOR, REFUSE, NOSPLIT, NEWMAIL, TRADE, BANKOPEN, SHIFT, BROKENMODELS, TOOLTIP, MENU, POPUP = nil
  SAVED, COOLDOWNS, FACTIONS, QUESTS, AUCTIONS = {}, {}, {}, {}, {}
  LAG, MONEY, ILVL, GEAR = 0.2, 1234567, 31, { [1] = 935, [5] = 935, [16] = 1482 }
  BAGS = { [0] = { size = 16, { id = 6948, bound = true }, { id = 2589, n = 20 }, { id = 2589, n = 12 }, { id = 858, n = 5 }, { id = 5350, n = 10 }, { id = 12 } }, [1] = { size = 6, { id = 2770, n = 10 } } }
  for i = 6, 14 do BAGS[i] = { size = 0 } end
  ME = { guid = "Player-1-01", first = "Anna", last = "Ironwood", class = "MAGE", race = "Human", sex = 3, level = 42, rested = 500, inn = true, professions = { { "Tailoring", 197, 180, 225 }, { "Enchanting", 333, 150, 225 }, { "Fishing", 356, 75, 150 } } }
  POSTCALL = nil
  HearthSideFarmList = nil
  HearthSideWindow, HearthSideGathering, HearthSideNotes, HearthSideMailTab, HearthSideMinimapButton = nil
  GuildBankToonsMailHelper, GuildBankToonsDonatePanel = nil
  UIParent = widget("Frame", nil, "UIParent"); UIParent.w, UIParent.h = 1600, 900
  Minimap = widget("Frame", UIParent); Minimap:SetSize(140, 140); Minimap:SetPoint("TOPRIGHT", -20, -20)
  GameTooltip = widget("GameTooltip", UIParent); GameTooltip.lines = {}; ItemRefTooltip = widget("GameTooltip", UIParent)
  UISpecialFrames = {}
  DEFAULT_CHAT_FRAME = { AddMessage = function(_, m) PRINTED[#PRINTED + 1] = m end }
  MailFrame = CreateFrame("Frame", "MailFrame", UIParent, "PortraitFrameTemplate"); MailFrame:SetSize(338, 424); MailFrame:SetPoint("TOPLEFT", 16, -116); MailFrame:SetTitle("Send Mail"); MailFrame.shown = false
  for i, t in ipairs({ "Inbox", "Send Mail" }) do local b = CreateFrame("Button", "MailFrameTab" .. i, MailFrame, "PanelTabButtonTemplate"); b:SetText(t); PanelTemplates_TabResize(b); if i == 1 then b:SetPoint("TOPLEFT", MailFrame, "BOTTOMLEFT", 11, 2) end end
  OpenMailFrame = CreateFrame("Frame", "OpenMailFrame", UIParent, "PortraitFrameTemplate"); OpenMailFrame:SetSize(338, 424); OpenMailFrame:SetPoint("TOPLEFT", MailFrame, "TOPRIGHT", 46, 0); OpenMailFrame.shown = false
  SendMailNameEditBox, SendMailSubjectEditBox = CreateFrame("EditBox", nil, MailFrame), CreateFrame("EditBox", nil, MailFrame)
  SendMailMailButton = CreateFrame("Button", nil, MailFrame); SendMailMailButton:SetScript("OnClick", function() SendMail(SendMailNameEditBox:GetText(), SendMailSubjectEditBox:GetText()) end)
  StackSplitFrame = { OpenStackSplitFrame = function(_, max, owner) SPLIT = { max, owner } end }
end
RESET()
