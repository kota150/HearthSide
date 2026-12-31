-- The Gathering: small versions of your characters around a campfire. Open it anywhere to see how everyone is doing;
-- at a mailbox it also sends mail.
local _, NS = ...
local W, Mail = NS.W, NS.Mail
local G = { awake = {}, page = 1 }
NS.Gathering = G
local WIDTH, SCENE_H, DOCK_H, TOP, FOOT, MAIL_H = 560, 236, 228, 60, 30, 180
local PER_PAGE = 6
local win, host, scene, slots, folk, props, view = nil, nil, nil, {}, {}, {}, { height = 1.15, distance = 9, fov = 0.9 }
-- The scene has two homes: the Alts tab, and a window of its own (which is also where mail is sent from).
local function mailing() return Mail.open and win ~= nil and win:IsShown() or false end

-- Gathering spots --------------------------------------------------------------------------------------------------------
-- To add a spot, add an entry: who unlocks it, its backdrop (an atlas; Alliance, then Horde), light, and props as
-- { model file, x (toward you), y (to the right), size, turn }. Characters are about 2 units tall.
local FIRE, BRAZIER, BENCH, BARREL, TABLE = 189705, 198067, 198012, 190885, 198604
local CRATE, ANCHOR, KEG, ROCKETS = 198168, 197838, 198004, 198269
local MAILBOX, LAMP = { Alliance = 199999, Horde = 200007 }, 198316
G.SPOTS = {
  { key = "campfire", name = "Roadside campfire", need = 0, level = 0,
    art = { Alliance = "housing-dashboard-bg-elwynn", Horde = "housing-dashboard-bg-duratar" }, crop = { 0.04, 0.96, 0.05, 0.90 },
    ambient = { 0.62, 0.58, 0.62 }, light = { 1, 0.8, 0.55 },
    props = { { FIRE, 0.7, 0, 0.5 }, { MAILBOX, -1.7, 0, 0.8 } } },
  { key = "inn", name = "Inn common room", need = 1, level = 20,
    art = { Alliance = "shop-card-generic-tradingpost", Horde = "shop-card-generic-tradingpost" }, crop = { 0.03, 0.97, 0.18, 0.70 },
    ambient = { 0.72, 0.6, 0.5 }, light = { 1, 0.82, 0.6 },
    props = { { BRAZIER, 0.2, 0, 0.55 }, { TABLE, -2.2, -2.3, 0.8 }, { TABLE, -2.2, 2.3, 0.8 }, { BARREL, -1.9, -3.95, 0.8 }, { BENCH, -2.4, 0, 0.7 } } },
  { key = "city", name = "Capital city square", need = 2, level = 40,
    art = { Alliance = "charactercreate-startingzone-worgen", Horde = "charactercreate-startingzone-magharorc" }, crop = { 0.05, 0.95, 0.30, 0.95 },
    ambient = { 0.7, 0.68, 0.7 }, light = { 1, 0.9, 0.75 },
    props = { { MAILBOX, -1.5, 0, 0.8 }, { BRAZIER, 0.6, 0, 0.35 }, { LAMP, -2.4, -3.6, 0.6 }, { LAMP, -2.4, 3.6, 0.6 } } },
  { key = "harbor", name = "Harbor dock", need = 3, level = 50,
    art = { Alliance = "charactercreate-startingzone-kultiran", Horde = "charactercreate-startingzone-troll" }, crop = { 0.05, 0.95, 0.35, 0.95 },
    ambient = { 0.72, 0.6, 0.58 }, light = { 1, 0.75, 0.5 },
    props = { { BRAZIER, 0.5, 0, 0.4 }, { CRATE, -2.2, -2.5, 0.8, 0.4 }, { BARREL, -2, -3.6, 0.8 }, { ANCHOR, -2.3, 2.9, 0.5 }, { LAMP, -2.4, 0.2, 0.6 } } },
  { key = "festival", name = "Festival grounds", need = 5, level = 60,
    art = { Alliance = "charactercreate-startingzone-pandaren", Horde = "charactercreate-startingzone-vulpera" }, crop = { 0.05, 0.95, 0.35, 0.95 },
    ambient = { 0.75, 0.66, 0.6 }, light = { 1, 0.85, 0.6 },
    props = { { FIRE, 0.7, 0, 0.6 }, { KEG, -2.2, -2.4, 0.8 }, { KEG, -2, -3.5, 0.8, 0.8 }, { ROCKETS, -2.1, 2.5, 1.2 }, { ROCKETS, -1.9, 3.4, 1, 0.9 }, { LAMP, -2.5, -1.1, 0.6 }, { LAMP, -2.5, 1.1, 0.6 } } },
}
local byKey = {}
for i, s in ipairs(G.SPOTS) do s.order = i; byKey[s.key] = s end

-- How many characters have reached a spot's level.
function G.Progress(spot)
  local n = 0
  for _, c in pairs(NS.db.characters) do if (c.level or 0) >= spot.level then n = n + 1 end end
  return math.min(n, spot.need)
end
function G.Unlocked(spot) return NS.db.unlocked[spot.key] or false end
function G.NextSpot() for _, s in ipairs(G.SPOTS) do if not G.Unlocked(s) then return s end end end
function G.Spot()
  local pick = byKey[NS.db.settings.spot]
  if pick and G.Unlocked(pick) then return pick end
  for i = #G.SPOTS, 1, -1 do if G.Unlocked(G.SPOTS[i]) then return G.SPOTS[i] end end
  return G.SPOTS[1]
end
-- Unlocks are only ever added, so forgetting a character never takes a spot away.
function G.CheckUnlocks()
  for _, s in ipairs(G.SPOTS) do
    if not G.Unlocked(s) and G.Progress(s) >= s.need then
      NS.db.unlocked[s.key] = true
      if s.need > 0 then
        NS.Print("New gathering spot: |cffffd100" .. s.name .. "|r. " .. (NS.db.settings.spot == "auto" and "Your characters have moved in." or "Pick it in Settings."))
        NS.Sound("UI_EPICLOOT_TOAST")
      end
    end
  end
end
NS.Listen("READY", G.CheckUnlocks)
NS.Listen("LEVEL", G.CheckUnlocks)

-- Who stands where ----------------------------------------------------------------------------------------------------------
-- You first. At a mailbox: the characters you can mail, the ones you mailed last first. Elsewhere: everybody.
function G.Cast()
  local chars = NS.db.characters
  local list = NS.Characters(function(c, guid) return guid == NS.guid or (NS.Visible(c) and (not mailing() or NS.SameGroup(c, NS.me))) end)
  local order = {}; for i, guid in ipairs(list) do order[guid] = i end
  table.sort(list, function(a, b)
    if (a == NS.guid) ~= (b == NS.guid) then return a == NS.guid end
    if mailing() then
      local x, y = chars[a].lastMailed or 0, chars[b].lastMailed or 0
      if x ~= y then return x > y end
    end
    return order[a] < order[b]
  end)
  return list
end
-- Places around the fire, nearest first, alternating sides.
local PLACES = { { -0.75, 1.15 }, { -0.75, -1.15 }, { -0.15, 2.35 }, { -0.15, -2.35 }, { 0.35, 3.45 }, { 0.35, -3.45 } }
local TALL = { Dwarf = 1.5, Gnome = 1.15, Tauren = 2.5, NightElf = 2.3, Troll = 2.25, Orc = 2.05, Human = 2, Scourge = 1.9, Skyborne = 2.2 }
function NS.StandIn(c)
  local set = NS.StandIns[c.race or ""]
  set = set and set[c.sex == 3 and 3 or 2]
  return set and (set[c.class or ""] or set.ANY)
end

-- The scene ------------------------------------------------------------------------------------------------------------------
local STAND, WAVE, CHEER, SLEEP = 0, 67, 68, 100 -- the game's animation numbers

local function play(slot, anim)
  local a = slot.actor
  if NS.db.settings.animate then a:SetAnimation(anim) else a:SetAnimation(anim, 0, 0, 0.1) end
end
local function pose(slot)
  local c = slot.guid and NS.db.characters[slot.guid]
  if not c then return end
  local asleep = NS.Signs(c, slot.guid).asleep and slot.guid ~= NS.guid and not G.awake[slot.guid]
  slot.asleep = asleep
  play(slot, asleep and SLEEP or STAND)
end
local function emote(slot, anim)
  if slot.figure then NS.Figures.Cheer(slot, anim == CHEER and 2.4 or 0.8); return end
  if not slot.loaded or not NS.db.settings.animate then return end
  local guid = slot.guid
  play(slot, anim)
  C_Timer.After(2.6, function() if slot.guid == guid then pose(slot) end end)
end
local function slotOf(guid)
  for _, set in ipairs({ slots, folk }) do for _, s in ipairs(set) do if s.guid == guid and s:IsShown() then return s end end end
end

-- Puts a character's model on an actor. Returns false if the game can't.
local function dress(slot, guid, c)
  local a = slot.actor
  slot.loaded = false
  a:SetAlpha(0)
  a:SetOnModelLoadedCallback(function()
    if slot.guid ~= guid then return end
    slot.loaded = true
    slot.face:Hide()
    if slot.tryOn then
      a:Undress()
      for _, link in pairs(c.gear or {}) do a:TryOn(link) end
    end
    pose(slot)
  end)
  slot.tryOn = false
  local ok
  if guid == NS.guid then ok = a:SetModelByUnit("player", true, true, false, true)
  elseif NS.db.settings.savedGear and NS.me.sex == c.sex and c.raceID then
    -- Experimental: your own model redrawn as the alt's race, wearing the gear it was last seen in.
    slot.tryOn = true
    ok = a:SetModelByUnit("player", true, false, false, true, false, c.raceID)
  end
  if not ok and guid ~= NS.guid then
    slot.tryOn = false
    local display = NS.StandIn(c)
    ok = display and a:SetModelByCreatureDisplayID(display)
  end
  -- Anything already loaded doesn't announce itself again.
  if ok and a:IsLoaded() then a:GetOnModelLoadedCallback()(a) end
  -- Still nothing after a while: show the class icon instead, which works just the same.
  C_Timer.After(ok and 4 or 0, function() if slot.guid == guid and not slot.loaded then slot.face:Show() end end)
end

-- Where a point in the scene is on the panel, in pixels from the scene's bottom left. The game measures a scene's field of
-- view from corner to corner (checked against a screenshot: every model landed within a few pixels).
local function focal() local w, h = host.stage:GetWidth(), host.stage:GetHeight(); return math.sqrt(w * w + h * h) / 2 / math.tan(view.fov / 2) end
local function project(x, y, z)
  local k = focal() / (view.distance - x)
  return host:GetWidth() / 2 + y * k, host:GetHeight() / 2 + (z - view.height) * k
end
local function aim()
  -- Far enough back that 4.3 units either side of the fire fit across the panel, and 1.84 above and below the middle.
  view.distance = focal() * math.max(4.3 / (host.stage:GetWidth() / 2), 1.84 / (host.stage:GetHeight() / 2))
  scene:SetCameraFieldOfView(view.fov)
  scene:SetCameraNearClip(0.1); scene:SetCameraFarClip(100)
  scene:SetCameraOrientationByYawPitchRoll(math.pi, 0, 0)
  scene:SetCameraPosition(view.distance, 0, view.height)
end

local function setSpot(spot, faction)
  local shape = host.stage:GetWidth() / host.stage:GetHeight()
  local drawn = NS.db.settings.style == "figures"
  local key = spot.key .. faction .. NS.db.settings.style .. math.floor(shape * 100)
  if G.shown == key then return end
  G.shown = key
  -- Trim the picture so the ground is under everyone's feet: the atlas says which part of its file it is, and the crop
  -- narrows that further.
  local info, c = C_Texture.GetAtlasInfo(spot.art[faction] or spot.art.Alliance), spot.crop
  if info then
    local l, t = info.leftTexCoord, info.topTexCoord
    local w, h = info.rightTexCoord - l, info.bottomTexCoord - t
    -- On a wider panel show less height rather than stretching, keeping the ground (three quarters down) where it is.
    local tall = (c[4] - c[3]) * math.min(1, 538 / 230 / shape)
    local from = c[3] + 0.75 * (c[4] - c[3] - tall)
    host.art:SetTexture(info.file or info.filename)
    host.art:SetTexCoord(l + w * c[1], l + w * c[2], t + h * from, t + h * (from + tall))
  else host.art:SetColorTexture(0.05, 0.05, 0.08) end
  scene:SetLightVisible(true)
  scene:SetLightType(Enum.ModelLightType.Directional)
  scene:SetLightDirection(-0.8, 0.25, -0.55)
  scene:SetLightAmbientColor(unpack(spot.ambient)); scene:SetLightDiffuseColor(unpack(spot.light))
  for i = 1, math.max(#props, #spot.props) do
    local p = spot.props[i]
    if p then
      local file = type(p[1]) == "table" and (p[1][faction] or p[1].Alliance) or p[1]
      props[i] = props[i] or scene:CreateActor(nil, "ModelSceneActorTemplate")
      props[i]:SetModelByFileID(file); props[i]:SetScale(p[4]); props[i]:SetYaw(p[5] or 0)
      -- The little people need the front of the scene to run around in, so the fire moves back.
      local x = drawn and math.min(p[2], -1) or p[2]
      props[i]:SetPosition(x / p[4], p[3] / p[4], 0) -- an actor's position is measured in its own scale
      props[i]:Show()
    elseif props[i] then props[i]:Hide() end
  end
end

-- Characters: click areas, names and signs ------------------------------------------------------------------------------------
local function dropped(guid)
  local kind = GetCursorInfo()
  if kind ~= "item" or not mailing() then return false end
  local at = C_Cursor.GetCursorItem()
  local bag, slot
  if at and at.IsBagAndSlot and at:IsBagAndSlot() then bag, slot = at:GetBagAndSlot() end
  ClearCursor()
  if guid == NS.guid then return true end
  Mail.SetTarget(guid)
  for _, s in ipairs(Mail.Stacks()) do
    if s.bag == bag and s.slot == slot then Mail.Select(s); NS.Sound("IG_ABILITY_ICON_DROP"); return true end
  end
  Mail.status = "That item can't be mailed."; NS.Fire("MAIL")
  return true
end
local function clicked(guid)
  if dropped(guid) then return end
  local slot = slotOf(guid)
  if slot and slot.asleep then G.awake[guid] = true end
  if mailing() then
    if slot then emote(slot, WAVE) end
    if guid == NS.guid then return end
    NS.Sound("IG_MAINMENU_OPTION_CHECKBOX_ON")
    Mail.SetTarget(guid)
    NS.Changed()
  else
    if slot then emote(slot, WAVE) end
    NS.UI.OpenCharacter(guid)
  end
end
local function tooltip(tip, self)
  if not self.guid then return end
  NS.CharacterTooltip(tip, self.guid)
  local you = self.guid == NS.guid
  if G.wanted and G.wanted[self.guid] then tip:AddLine(G.wantedName .. ": " .. G.wanted[self.guid], 0.25, 1, 0.25) end
  if mailing() and not you and #NS.Items.ToSweep(self.guid) > 0 then tip:AddLine("Clean sweep: some of what you have belongs with it", 1, 0.82, 0) end
  if mailing() and not you and #NS.Crafts.ToSend(self.guid) > 0 then tip:AddLine("You're carrying materials for its To Craft list", 1, 0.82, 0) end
  if not (mailing() and you) then tip:AddLine(mailing() and "Click to write to this character" or "Click for gear, bags and bank", 0.25, 1, 0.25) end
end
-- At the mailbox, pointing at an item puts a star over everyone who could use it.
local function signsOf(c, guid)
  local signs = NS.Signs(c, guid)
  signs.wants = mailing() and G.wanted and G.wanted[guid] and true or nil
  return signs
end
local SIGNS = { "wants", "mail", "ready", "bags", "asleep" }
local ICONS = { wants = "Interface\\Icons\\Spell_ChargePositive", ready = "Interface\\Icons\\Trade_BlackSmithing", mail = "Interface\\Icons\\INV_Letter_15", bags = "Interface\\Icons\\INV_Misc_Bag_08", asleep = "Interface\\Icons\\Spell_Nature_Sleep" }
local function signIcons(parent, size)
  local set = {}
  for _, k in ipairs(SIGNS) do
    local t = parent:CreateTexture(nil, "OVERLAY"); t:SetSize(size, size); t:SetTexture(ICONS[k]); t:SetTexCoord(0.08, 0.92, 0.08, 0.92); t:Hide()
    set[k] = t
  end
  -- Shows the ones that apply, side by side. place(texture, i, n) puts the i-th of n.
  function set.Update(signs, place)
    local on = {}
    for _, k in ipairs(SIGNS) do set[k]:SetShown(signs[k] or false); if signs[k] then on[#on + 1] = set[k] end end
    if signs.red then set.mail:SetVertexColor(1, 0.25, 0.2) else set.mail:SetVertexColor(1, 1, 1) end
    for i, t in ipairs(on) do t:ClearAllPoints(); place(t, i, #on) end
  end
  return set
end
W.SignIcons = signIcons

local function makeSlot(i)
  local s = CreateFrame("Button", nil, host.over)
  s.actor = scene:CreateActor(nil, "ModelSceneActorTemplate")
  s.shadow = host.under:CreateTexture(nil, "ARTWORK"); s.shadow:SetAtlas("scoreboard-charactermodels-shadow")
  s.ring = host.under:CreateTexture(nil, "OVERLAY"); s.ring:SetAtlas("charactercreate-ring-select"); s.ring:Hide()
  s.name = W.Text(s, "GameFontNormalSmall", "CENTER"); s.sub = W.Text(s, "GameFontHighlightSmall", "CENTER")
  s.name:SetWidth(98)
  s.sub:SetPoint("BOTTOM", s, "TOP", 0, 1); s.name:SetPoint("BOTTOM", s.sub, "TOP", 0, 1)
  s.signs = signIcons(s, 18)
  s.face = s:CreateTexture(nil, "ARTWORK"); s.face:SetSize(44, 44); s.face:SetPoint("CENTER"); s.face:Hide()
  s:RegisterForClicks("LeftButtonUp", "RightButtonUp")
  s:SetScript("OnClick", function(self, button) if button == "RightButton" then NS.UI.Menu(self, self.guid) else clicked(self.guid) end end)
  s:SetScript("OnReceiveDrag", function(self) dropped(self.guid) end)
  W.Tooltip(s, tooltip)
  slots[i] = s
  return s
end
local slotPool = W.Pool(makeSlot)

-- The little drawn characters, on the same ground as the models.
local folkPool = W.Pool(function(i)
  local s = CreateFrame("Button", nil, host.crowd)
  -- Names and signs have a layer of their own, so nobody walks in front of them.
  s.tag = CreateFrame("Frame", nil, host.crowd); s.tag:SetAllPoints(s)
  s:SetScript("OnShow", function() s.tag:Show() end)
  s:HookScript("OnHide", function() s.tag:Hide() end)
  s.name = W.Text(s.tag, "GameFontNormalSmall", "CENTER"); s.name:SetPoint("BOTTOM", s, "TOP", 0, 2)
  s.signs = signIcons(s.tag, 16)
  s:RegisterForClicks("LeftButtonUp", "RightButtonUp")
  s:SetScript("OnClick", function(self, button) if button == "RightButton" then NS.UI.Menu(self, self.guid) else clicked(self.guid) end end)
  s:SetScript("OnReceiveDrag", function(self) dropped(self.guid) end)
  W.Tooltip(s, tooltip)
  -- They stop and smile while you point at them, so they're easy to click.
  s:HookScript("OnEnter", function(self) NS.Figures.Hold(self, true) end)
  s:HookScript("OnLeave", function(self) NS.Figures.Hold(self, false) end)
  s:HookScript("OnHide", function(self) NS.Figures.Hold(self, false) end)
  folk[i] = s
  return s
end)
-- First name above the surname, so a long one doesn't run into its neighbour's.
local function label(c, guid)
  local first, last = c.name:match("^(%S+)%s+(.+)$")
  return NS.Colored(c, (first or c.name) .. (guid == NS.guid and " (you)" or "")) .. (last and "\n" .. NS.Colored(c, last) or "")
end
local function drawFolk(cast, first)
  local people = {}
  for i = 1, PER_PAGE do
    local guid = cast[first + i]
    local c = guid and NS.db.characters[guid]
    if c then
      local signs = signsOf(c, guid)
      local s = folkPool(i)
      s.guid = guid
      s.name:SetText(label(c, guid)); s.tag:SetFrameLevel(host.crowd:GetFrameLevel() + 18)
      people[i] = { guid = guid, c = c, asleep = signs.asleep and guid ~= NS.guid and not G.awake[guid] or false, chosen = mailing() and Mail.target == guid }
      s.asleep = people[i].asleep
      s.signs.Update({ mail = signs.mail, red = signs.red, bags = signs.bags }, function(t, k, total) t:SetPoint("BOTTOM", s.name, "TOP", (k - (total + 1) / 2) * 18, 1) end)
    end
  end
  folkPool.Hide(#people)
  local far = 2.1
  local wide = host.stage:GetWidth() / 2 / (focal() / (view.distance - far)) -- how much fits where they're nearest
  -- Everyone starts evenly spread out: the first in the middle, the rest to either side.
  local homes, n = {}, #people
  for i = 1, n do
    local seat = math.floor(n / 2) + (i % 2 == 1 and (i + 1) / 2 or 1 - i / 2)
    if n % 2 == 1 then seat = (n + 1) / 2 + (i % 2 == 1 and (1 - i) / 2 or i / 2) end
    homes[i] = { i % 2 == 1 and 0.3 or 0.9, (wide - 0.6) * (2 * (seat - 0.5) / n - 1) }
  end
  NS.Figures.Show(host.crowd, people, homes, folkPool, project, { y = wide - 0.6, near = -0.4, far = far })
end
local function drawScene(cast)
  local me = NS.me
  setSpot(G.Spot(), me.faction == "Horde" and "Horde" or "Alliance")
  local size = host:GetWidth() .. "x" .. host:GetHeight()
  if view.aimed ~= size then aim(); view.aimed = size end
  local first = (G.page - 1) * PER_PAGE
  local n, drawn = 0, NS.db.settings.style == "figures"
  host.crowd:SetShown(drawn)
  if drawn then drawFolk(cast, first); cast = {} else folkPool.Hide(0) end
  for i = 1, PER_PAGE do
    local guid = cast[first + i]
    local c = guid and NS.db.characters[guid]
    if c then
      n = i
      local s = slotPool(i)
      local x, y = PLACES[i][1], PLACES[i][2]
      local tall = TALL[c.race or ""] or 2
      s.actor:SetPosition(x, y, 0); s.actor:SetYaw(-y * 0.12); s.actor:Show()
      -- What the model depends on. The scene is only redrawn for someone when that changes.
      local look = table.concat({ guid, c.race or "", c.sex or "", c.class or "" }, "|")
      if guid == NS.guid or NS.db.settings.savedGear then for k = 1, 19 do look = look .. "|" .. (c.gear and c.gear[k] or "") end end
      local new = s.look ~= look
      s.guid, s.look = guid, look
      if new then s.face:Hide(); W.ClassIcon(s.face, c); dress(s, guid, c)
      elseif s.loaded then
        local asleep = NS.Signs(c, guid).asleep and guid ~= NS.guid and not G.awake[guid]
        if (asleep or false) ~= (s.asleep or false) then pose(s) end
      end
      local px, bottom = project(x, y, 0)
      local _, top = project(x, y, tall)
      local h = math.max(40, top - bottom)
      s:ClearAllPoints(); s:SetPoint("BOTTOM", host, "BOTTOMLEFT", px, bottom); s:SetSize(math.min(84, h * 0.62), math.min(h, host:GetHeight() - bottom - 68))
      s.shadow:ClearAllPoints(); s.shadow:SetPoint("CENTER", host, "BOTTOMLEFT", px, bottom); s.shadow:SetSize(72, 24); s.shadow:Show()
      s.ring:ClearAllPoints(); s.ring:SetPoint("CENTER", host, "BOTTOMLEFT", px, bottom); s.ring:SetSize(84, 30)
      s.ring:SetShown(mailing() and Mail.target == guid or false)
      s.name:SetText(label(c, guid))
      s.sub:SetText(c.itemLevel and "Item level " .. c.itemLevel or "Level " .. (c.level or "?"))
      s.signs.Update(signsOf(c, guid), function(t, k, total) t:SetPoint("BOTTOM", s.name, "TOP", (k - (total + 1) / 2) * 20, 2) end)
    end
  end
  slotPool.Hide(n)
  for i = n + 1, #slots do local s = slots[i]; s.guid, s.look = nil, nil; s.actor:Hide(); s.shadow:Hide(); s.ring:Hide() end
end

-- The plain list, for slower computers or anyone who prefers it.
local listPool
local function drawList(cast)
  for i, guid in ipairs(cast) do
    local c = NS.db.characters[guid]
    local r = listPool(i)
    r.guid = guid
    r:ClearAllPoints(); r:SetPoint("TOPLEFT", 0, -(i - 1) * 24); r:SetPoint("RIGHT")
    r.name:SetText(NS.Colored(c) .. (guid == NS.guid and " (you)" or ""))
    r.info:SetText("Level " .. (c.level or "?") .. (c.itemLevel and ", item level " .. c.itemLevel or ""))
    r.chosen:SetShown(mailing() and Mail.target == guid or false)
    r.signs.Update(signsOf(c, guid), function(t, k) t:SetPoint("RIGHT", r, "RIGHT", -6 - (k - 1) * 20, 0) end)
  end
  listPool.Hide(#cast)
  host.list.Fit(#cast * 24)
end
local function makeRow()
  local r = CreateFrame("Button", nil, host.list.child)
  r:SetHeight(24); r:RegisterForClicks("LeftButtonUp")
  r:SetHighlightTexture("Interface\\QuestFrame\\UI-QuestTitleHighlight", "ADD")
  r.chosen = r:CreateTexture(nil, "BACKGROUND"); r.chosen:SetAllPoints(); r.chosen:SetColorTexture(1, 0.82, 0, 0.22)
  r.name = W.Text(r, "GameFontNormal"); r.name:SetPoint("LEFT", 10, 0)
  r.info = W.Text(r, "GameFontHighlightSmall"); r.info:SetPoint("LEFT", 250, 0)
  r.signs = signIcons(r, 16)
  r:SetScript("OnClick", function(self) clicked(self.guid) end)
  r:SetScript("OnReceiveDrag", function(self) dropped(self.guid) end)
  W.Tooltip(r, tooltip)
  return r
end

-- The mailing controls ----------------------------------------------------------------------------------------------------------
local mailBox
-- Marks everyone who could use an item (nil for nobody).
function G.Highlight(id)
  local before = G.wanted
  G.wanted = nil
  for _, need in ipairs(id and NS.Items.WhoNeeds(id) or {}) do G.wanted = G.wanted or {}; G.wanted[need.guid] = need.why end
  G.wantedName = G.wanted and NS.Items.Facts(id).name
  if (before or G.wanted) and G.IsOpen() then G.Draw() end
end
-- Right-click an item: pick someone who could use it, which selects both.
function G.SendMenu(owner, stack)
  local needs = NS.Items.WhoNeeds(stack.id)
  if #needs == 0 then return end
  MenuUtil.CreateContextMenu(owner, function(_, root)
    root:CreateTitle("Who could use this?")
    for _, need in ipairs(needs) do
      local c = NS.db.characters[need.guid]
      root:CreateButton(NS.Colored(c) .. ": " .. need.why, function()
        Mail.SetTarget(need.guid)
        if not Mail.selected[stack.key] then Mail.Select(stack) end
        NS.Changed()
      end)
    end
  end)
end
local function buildMail()
  local m = CreateFrame("Frame", nil, win)
  m:SetPoint("TOPLEFT", 8, -TOP - SCENE_H - 6); m:SetPoint("TOPRIGHT", -8, -TOP - SCENE_H - 6); m:SetHeight(MAIL_H)
  m.step = W.Text(m, "GameFontNormalSmall"); m.step:SetPoint("TOPLEFT", 6, -4); m.step:SetText("2. Click items in your bags (Shift-click for part of a stack)")
  local inset = W.Inset(m); inset:SetPoint("TOPLEFT", 0, -20); inset:SetSize(322, 114)
  m.grid = W.Scroll(inset); m.grid:SetPoint("TOPLEFT", 6, -6); m.grid:SetPoint("BOTTOMRIGHT", -22, 5)
  m.none = W.Text(inset, "GameFontDisable", "CENTER"); m.none:SetPoint("CENTER"); m.none:SetText("Nothing in your bags can be mailed.")
  m.postage = W.Text(m, "GameFontHighlightSmall"); m.postage:SetPoint("BOTTOMLEFT", 6, 6)
  m.items = W.Pool(function()
    local b = W.ItemButton(m.grid.child, 32)
    b.gold = b:CreateTexture(nil, "OVERLAY", nil, 6); b.gold:SetTexture("Interface\\Buttons\\CheckButtonHilight"); b.gold:SetBlendMode("ADD"); b.gold:SetAllPoints()
    b.part = W.Text(b, "NumberFontNormal", "LEFT"); b.part:SetPoint("TOPLEFT", 3, -3); b.part:SetTextColor(1, 0.82, 0)
    b:SetScript("OnClick", function(self, button)
      local s = self.stack
      if button == "RightButton" then G.SendMenu(self, s)
      elseif IsModifiedClick("SPLITSTACK") and s.count > 1 then
        StackSplitFrame:OpenStackSplitFrame(s.count, self, "BOTTOMLEFT", "TOPLEFT")
      else NS.Sound("IG_ABILITY_ICON_DROP"); Mail.Toggle(s) end
    end)
    b.SplitStack = function(self, n) Mail.Select(self.stack, n) end
    W.Tooltip(b, function(tip, self)
      tip:SetBagItem(self.stack.bag, self.stack.slot)
      G.Highlight(self.stack.id)
      if G.wanted then tip:AddLine("Right-click to send it to someone who could use it", 0.25, 1, 0.25) end
    end)
    b:HookScript("OnLeave", function() G.Highlight(nil) end)
    return b
  end)
  m.crafts = W.Button(m, "To Craft items", 112, function() NS.Sound("IG_ABILITY_ICON_DROP"); Mail.SelectCrafts() end)
  m.crafts:SetPoint("TOPLEFT", 0, -137)
  m.sweep = W.Button(m, "Clean sweep", 100, function() NS.Sound("IG_ABILITY_ICON_DROP"); Mail.SelectSweep() end); m.sweep:SetPoint("LEFT", m.crafts, "RIGHT", 5, 0)
  m.rules = W.Button(m, "Mail rules", 100, function() NS.Sound("IG_ABILITY_ICON_DROP"); Mail.SelectRules() end); m.rules:SetPoint("LEFT", m.sweep, "RIGHT", 5, 0)
  local paper = CreateFrame("Frame", nil, m); paper:SetPoint("TOPLEFT", 332, -6); paper:SetPoint("RIGHT", 0, 0); paper:SetHeight(74)
  local bg = paper:CreateTexture(nil, "BACKGROUND"); bg:SetAllPoints(); bg:SetAtlas("QuestBG-Parchment")
  m.to = W.Text(paper, "GameFontBlack"); m.to:SetPoint("TOPLEFT", 12, -12); m.to:SetPoint("RIGHT", -8, 0); m.to:SetWordWrap(false)
  m.subject = W.Text(paper, "GameFontBlackSmall"); m.subject:SetPoint("TOPLEFT", 12, -32); m.subject:SetPoint("RIGHT", -8, 0); m.subject:SetWordWrap(false)
  m.count = W.Text(paper, "GameFontBlackSmall"); m.count:SetPoint("TOPLEFT", 12, -50)
  m.fill = W.Button(m, "3. Fill", 100, function() Mail.Fill() end); m.fill:SetPoint("TOPLEFT", paper, "BOTTOMLEFT", 0, -6)
  m.send = W.Button(m, "4. Send", 100, function() Mail.Send() end); m.send:SetPoint("TOPRIGHT", paper, "BOTTOMRIGHT", 0, -6)
  m.status = W.Text(m, "GameFontNormalSmall"); m.status:SetPoint("TOPLEFT", m.fill, "BOTTOMLEFT", 2, -6); m.status:SetPoint("RIGHT", -4, 0)
  m.status:SetJustifyV("TOP"); m.status:SetHeight(38)
  mailBox = m
end
local function drawMail()
  if not mailBox or not mailBox:IsShown() then return end
  local m, stacks = mailBox, Mail.Stacks()
  for i, s in ipairs(stacks) do
    local b = m.items(i)
    local chosen = Mail.selected[s.key]
    b.stack = s
    b:ClearAllPoints(); b:SetPoint("TOPLEFT", ((i - 1) % 8) * 41, -math.floor((i - 1) / 8) * 41) -- in the button's own scale
    b:Put(s.link or s.id, s.count)
    b.gold:SetShown(chosen ~= nil)
    b.part:SetText(chosen and chosen.n < s.count and chosen.n or "")
    SetItemButtonDesaturated(b, s.locked and not chosen)
  end
  m.items.Hide(#stacks)
  m.none:SetShown(#stacks == 0)
  m.grid.Fit(math.ceil(#stacks / 8) * 41 * 32 / 37)
  local letters, total = Mail.Letters()
  local to = Mail.target and NS.db.characters[Mail.target]
  m.to:SetText("To: " .. (to and to.name or "click a character"))
  m.subject:SetText("Subject: " .. (letters[1] and Mail.Subject(letters[1]) or ""))
  m.count:SetText(#letters > 0 and ("Letter 1 of %d"):format(#letters) or "")
  m.postage:SetText(total > 0 and NS.Plural(total, "item") .. ", postage " .. W.Money(Mail.Postage(total)) or "No items selected")
  m.fill:SetEnabled(not Mail.busy and to ~= nil and total > 0)
  local free = not Mail.busy and not Mail.sending
  m.crafts:SetEnabled(free)
  m.sweep:SetEnabled(free); m.rules:SetEnabled(free)
  m.send:SetEnabled(not Mail.busy and Mail.filled ~= nil and not Mail.sending)
  m.status:SetText(Mail.status)
end

-- The panel ---------------------------------------------------------------------------------------------------------------------
local function buildHost()
  host = W.Inset(UIParent); G.host = host
  host.stage = CreateFrame("Frame", nil, host); host.stage:SetPoint("TOPLEFT", 3, -3); host.stage:SetPoint("BOTTOMRIGHT", -3, 3)
  host.art = host.stage:CreateTexture(nil, "BACKGROUND"); host.art:SetAllPoints()
  host.under = CreateFrame("Frame", nil, host.stage); host.under:SetAllPoints()
  scene = CreateFrame("ModelScene", nil, host.stage); scene:SetAllPoints(); G.scene = scene
  host.over = CreateFrame("Frame", nil, host.stage); host.over:SetAllPoints()
  host.crowd = CreateFrame("Frame", nil, host.stage); host.crowd:SetAllPoints()
  scene:SetScript("OnUpdate", function(_, elapsed)
    if host.crowd:IsShown() then NS.Figures.Update(elapsed) end
    for _, s in ipairs(slots) do
      if s.loaded and s.actor:GetAlpha() < 1 then s.actor:SetAlpha(math.min(1, s.actor:GetAlpha() + elapsed * 3)) end
    end
  end)
  host.next = CreateFrame("Button", nil, host.over); host.next:SetSize(26, 26); host.next:SetPoint("BOTTOMRIGHT", -4, 4)
  host.prev = CreateFrame("Button", nil, host.over); host.prev:SetSize(26, 26); host.prev:SetPoint("RIGHT", host.next, "LEFT", -40, 0)
  for b, art in pairs({ [host.next] = "NextPage", [host.prev] = "PrevPage" }) do
    b:SetNormalTexture("Interface\\Buttons\\UI-SpellbookIcon-" .. art .. "-Up"); b:SetPushedTexture("Interface\\Buttons\\UI-SpellbookIcon-" .. art .. "-Down")
    b:SetDisabledTexture("Interface\\Buttons\\UI-SpellbookIcon-" .. art .. "-Disabled"); b:SetHighlightTexture("Interface\\Buttons\\UI-Common-MouseHilight", "ADD")
  end
  local function turn(by) return function() G.page = G.page + by; NS.Sound("IG_ABILITY_PAGE_TURN"); G.Draw() end end
  host.next:SetScript("OnClick", turn(1)); host.prev:SetScript("OnClick", turn(-1))
  host.pages = W.Text(host.over, "GameFontHighlightSmall", "CENTER"); host.pages:SetPoint("LEFT", host.prev, "RIGHT", 0, 0); host.pages:SetPoint("RIGHT", host.next, "LEFT", 0, 0)
  host.note = W.Text(host.over, "GameFontNormalSmall", "CENTER"); host.note:SetPoint("TOP", 0, -10)
  host.note:SetText("Log in to your other characters once and they'll join you here.")
  host.list = W.Scroll(host); host.list:SetPoint("TOPLEFT", 6, -6); host.list:SetPoint("BOTTOMRIGHT", -24, 6); host.list:Hide()
  listPool = W.Pool(makeRow)
end
-- Moves the scene to one of its homes.
local function settle(parent, inset, top, height)
  if not host then buildHost() end
  if host.home == parent then return end
  host.home = parent
  host:SetParent(parent); host:ClearAllPoints()
  host:SetPoint("TOPLEFT", inset, top); host:SetPoint("TOPRIGHT", -inset, top); host:SetHeight(height)
  local level = parent:GetFrameLevel() + 1
  host:SetFrameLevel(level); host.stage:SetFrameLevel(level + 1); host.under:SetFrameLevel(level + 2); scene:SetFrameLevel(level + 3); host.over:SetFrameLevel(level + 6); host.crowd:SetFrameLevel(level + 8)
  host.next:SetFrameLevel(level + 30); host.prev:SetFrameLevel(level + 30)
  for _, s in ipairs(slots) do s:SetFrameLevel(level + 7) end
  host:Show()
end
local function build()
  win = CreateFrame("Frame", "HearthSideGathering", UIParent, "ButtonFrameTemplate")
  G.win = win
  win:SetSize(WIDTH, TOP + SCENE_H + FOOT); win:SetFrameStrata("MEDIUM"); win:SetToplevel(true); win:Hide()
  win:SetTitle("The Gathering"); win:SetPortraitToAsset("Interface\\Icons\\INV_Misc_Rune_01")
  win.Inset:Hide()
  W.Movable(win, "campPlace")
  table.insert(UISpecialFrames, "HearthSideGathering")
  win.hint = W.Text(win, "GameFontNormalSmall"); win.hint:SetPoint("TOPLEFT", 64, -36)
  win.foot = W.Text(win, "GameFontDisableSmall", "CENTER"); win.foot:SetPoint("BOTTOM", 0, 10)
  buildMail()
  win:SetScript("OnShow", function() NS.Sound("IG_CHARACTER_INFO_OPEN"); G.Refresh(); NS.UI.Refresh() end)
  win:SetScript("OnHide", function()
    NS.Sound("IG_CHARACTER_INFO_CLOSE")
    G.byHand = false
    G.UpdateTab()
    NS.UI.Refresh() -- the Alts tab takes the scene back
  end)
end

-- Draws the characters wherever the scene is now.
function G.Draw()
  local cast = G.Cast()
  local scenic = NS.db.settings.style ~= "list"
  local pages = scenic and math.max(1, math.ceil(#cast / PER_PAGE)) or 1
  G.page = math.max(1, math.min(G.page, pages))
  host.prev:SetShown(pages > 1); host.next:SetShown(pages > 1); host.pages:SetShown(pages > 1)
  host.prev:SetEnabled(G.page > 1); host.next:SetEnabled(G.page < pages); host.pages:SetText(G.page .. " / " .. pages)
  host.note:SetShown(#cast < 2 and host.home ~= win)
  host.stage:SetShown(scenic); host.list:SetShown(not scenic)
  if scenic then drawScene(cast) else drawList(cast) end
  return cast
end
-- For the Alts tab: puts the scene across the top of the page and returns the height it takes, or 0 when it isn't there.
function G.Dock(page)
  if not NS.db.settings.altsScene or NS.db.settings.style == "list" or G.IsOpen() then
    if host and host.home == page then host:Hide(); host.home = nil end
    return 0
  end
  settle(page, 0, 4, DOCK_H)
  G.Draw()
  return DOCK_H
end
function G.Refresh()
  if not win or not win:IsShown() or not NS.me then return end
  settle(win, 8, -TOP, SCENE_H)
  win:SetScale(NS.db.settings.scale)
  win:SetHeight(TOP + SCENE_H + (Mail.open and MAIL_H + 14 or FOOT))
  mailBox:SetShown(Mail.open or false)
  win.foot:SetShown(not Mail.open)
  win.foot:SetText(NS.db.settings.style ~= "list" and G.Spot().name or "")
  local cast = G.Draw()
  win.hint:SetText(#cast < 2 and "Log in to your other characters once and they'll join you here."
    or Mail.open and "1. Click a character, or drop an item on one" or "Click a character to see its gear, bags and bank")
  drawMail()
end
NS.Listen("CHANGED", G.Refresh)
NS.Listen("MAIL", drawMail)
NS.Listen("ANIMATE", function() for _, s in ipairs(slots) do if s.loaded then pose(s) end end end)
NS.Listen("SENT", function(guid) local s = slotOf(guid); if s and G.IsOpen() then emote(s, CHEER) end end)

-- Opening, and sharing the space beside the mailbox with GuildHold ------------------------------------------------------------------
-- GuildHold's mail panels have names of their own, so HearthSide can tell when one is up without any change to GuildHold.
local function guildPanel()
  for _, name in ipairs({ "GuildBankToonsMailHelper", "GuildBankToonsDonatePanel" }) do
    if _G[name] and _G[name]:IsShown() then return _G[name] end
  end
end
local function place()
  if not win then return end
  if Mail.open and MailFrame:IsShown() then
    win.docked = true
    win:ClearAllPoints()
    -- An open letter sits right beside the mail window; stand on its far side.
    win:SetPoint("TOPLEFT", OpenMailFrame and OpenMailFrame:IsShown() and OpenMailFrame or MailFrame, "TOPRIGHT", 6, 0)
  else
    win.docked = false
    win:RestorePlace(0, 60)
  end
end
function G.Open()
  if not NS.me then return end
  if not win then build() end
  place()
  win:Show(); G.Refresh()
  G.UpdateTab()
end
function G.Close() if win then win:Hide() end end
function G.IsOpen() return win and win:IsShown() or false end
function G.Toggle()
  if G.IsOpen() then G.Close(); return end
  G.Open(); G.byHand = true
end

local tab
function G.UpdateTab()
  if not tab then return end
  if G.IsOpen() then PanelTemplates_SelectTab(tab) else PanelTemplates_DeselectTab(tab) end
  tab:Enable() -- a selected tab is normally switched off; this one closes the Gathering
end
local function toggleAtMailbox()
  NS.Sound("IG_CHARACTER_INFO_TAB")
  if G.IsOpen() then
    G.Close()
    if G.swapped then G.swapped:Show(); G.swapped = nil end
  else
    G.swapped = guildPanel()
    if G.swapped then G.swapped:Hide() end
    G.Open()
  end
end
local function buildTab()
  if tab or not MailFrame then return end
  -- The tab lives on a frame of its own, so the mail window's list of tabs stays exactly as the game made it.
  local holder = CreateFrame("Frame", nil, MailFrame); holder:SetSize(1, 1); holder:SetPoint("BOTTOMLEFT")
  tab = CreateFrame("Button", "HearthSideMailTab", holder, "PanelTabButtonTemplate")
  tab:SetText("Alts"); tab:SetPoint("TOPLEFT", MailFrameTab2, "TOPRIGHT", 3, 0)
  PanelTemplates_TabResize(tab, 0)
  tab:SetScript("OnClick", toggleAtMailbox)
  if OpenMailFrame then
    OpenMailFrame:HookScript("OnShow", function() if G.IsOpen() then place() end end)
    OpenMailFrame:HookScript("OnHide", function() if G.IsOpen() then place() end end)
  end
end
NS.Listen("MAIL_OPEN", function()
  G.swapped, G.page = nil, 1
  -- A moment later, so the mail window and GuildHold's panel are up first.
  NS.Schedule("mailpanel", 0.1, function()
    if not Mail.open then return end
    buildTab()
    if G.IsOpen() then
      local panel = guildPanel(); if panel then panel:Hide(); G.swapped = panel end
      place(); G.Refresh()
    elseif NS.db.settings.mailPanel and not guildPanel() then G.Open() end
    G.UpdateTab()
  end)
end)
NS.Listen("MAIL_CLOSE", function()
  if G.IsOpen() then if G.byHand then place(); G.Refresh() else G.Close() end end
  G.swapped = nil
end)
