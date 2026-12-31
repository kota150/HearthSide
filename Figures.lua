-- The little drawn characters that wander around the Gathering. Each is six pictures from Art/Figures.tga stacked up: the
-- class's back piece, two boots, its outfit, the race's head, a pair of eyes and the class's hat.
-- Races with a painted sheet (FigureSheets.lua) are one picture instead, which leans, stretches and squashes.
local _, NS = ...
local Figures = {}
NS.Figures = Figures
local SHEET, CELL = "Interface\\AddOns\\HearthSide\\Art\\Figures", 1 / 8
local BASE = 62 -- how wide a cell is on screen for a human, in pixels
local TALL = 1.62 -- how tall a figure is, in cells
local SQUARE, INSET = 170 / 512, 4 / 170 -- a painted sheet: 3 x 3 squares, with this much space under the feet
local figs, stage, project, bounds = {}, nil, nil, nil
local random, sin, abs, max, min = math.random, math.sin, math.abs, math.max, math.min

local function show(t, part, flip)
  local n = NS.FigureParts[part]; if not n then t:Hide(); return end
  local col, row = n % 8, math.floor(n / 8)
  local l, r = col * CELL + 0.001, (col + 1) * CELL - 0.001
  if flip then l, r = r, l end
  t:SetTexCoord(l, r, row * CELL + 0.001, (row + 1) * CELL - 0.001); t:Show()
end
local function make(button)
  local f = CreateFrame("Frame", nil, button); f:SetAllPoints()
  local function layer(sub) local t = f:CreateTexture(nil, "ARTWORK", nil, sub); t:SetTexture(SHEET); return t end
  f.shadow = f:CreateTexture(nil, "BACKGROUND"); f.shadow:SetAtlas("scoreboard-charactermodels-shadow")
  f.ring = f:CreateTexture(nil, "BORDER"); f.ring:SetAtlas("charactercreate-ring-select"); f.ring:Hide()
  f.back, f.legA, f.legB, f.body, f.head, f.eyes, f.hat = layer(0), layer(1), layer(2), layer(3), layer(4), layer(5), layer(6)
  f.parts = { f.back, f.legA, f.legB, f.body, f.head, f.eyes, f.hat }
  f.whole = f:CreateTexture(nil, "ARTWORK"); f.whole:Hide()
  f.z = {}
  for i = 1, 3 do f.z[i] = NS.W.Text(f, i == 1 and "GameFontHighlightLarge" or "GameFontHighlightSmall", "CENTER"); f.z[i]:SetText(i == 1 and "Z" or "z"); f.z[i]:Hide() end
  return f
end

-- Somewhere to walk to, away from where the others are or are heading, so names stay readable.
-- Mostly they keep to the space between their neighbours; now and then one crosses to somewhere else.
local ROOM = 1.1 -- how close two of them should stand; less when the window is narrow
local function wander(f)
  local lo, hi, n = -bounds.y, bounds.y, 1
  for _, o in ipairs(figs) do if o ~= f and o:IsVisible() then n = n + 1 end end
  local room = min(ROOM, 2 * bounds.y / n * 0.85)
  for _, o in ipairs(figs) do
    if o ~= f and o:IsVisible() then
      local to = o.goal and o.goal.y or o.y
      if o.y < f.y or o.y == f.y and o.guid < f.guid then lo = max(lo, max(o.y, to) + room) else hi = min(hi, min(o.y, to) - room) end
    end
  end
  local y = hi > lo and lo + random() * (hi - lo) or max(-bounds.y, min(bounds.y, (lo + hi) / 2))
  if room == ROOM and random() < 0.08 then y = bounds.y * (random() * 2 - 1) end
  f.goal = { x = bounds.near + random() * (bounds.far - bounds.near), y = y }
end
local MOODS = { "walk", "walk", "walk", "stand", "stand", "hop", "look" }
local function decide(f)
  local mood = MOODS[random(#MOODS)]
  -- Too close to someone who's also standing about: move along.
  for _, o in ipairs(figs) do if o ~= f and o:IsVisible() and not o.goal and abs(o.y - f.y) < 0.9 then mood = "walk" end end
  f.mood, f.goal = mood, nil
  if mood == "walk" then wander(f); f.left = 12
  elseif mood == "hop" then f.left = 0.45 * random(2, 4)
  else f.left = 0.5 + random() * 1.6; if mood == "look" then f.flip = not f.flip end end
end

-- A painted character: one picture, standing on its feet. It stretches going up and squashes on landing.
local function placeWhole(f, lift, step, eyes)
  local t, side, dir = f.whole, f.side, f.flip and -1 or 1
  local stretch = f.asleep and sin(f.clock * 1.6) * 0.03 or sin(f.clock * 2.6) * 0.012
  if lift > 0 then stretch = min(0.06, lift / side * 0.5) - 0.03 end
  local high, wide = side * (1 + stretch), side * (1 - stretch * 0.7)
  t:SetSize(wide, high); t:SetPoint("BOTTOM", f, "BOTTOM", 0, lift - INSET * high)
  local lean = (f.asleep and 0.05 or step * 0.06) * side * dir
  t:SetVertexOffset(1, lean, 0); t:SetVertexOffset(3, lean, 0) -- the two top corners
  if f.facing ~= f.flip or not f.showing then
    local n = NS.FigureOrder[f.class]
    local l, r, top = (n % 3) * SQUARE + 0.001, (n % 3 + 1) * SQUARE - 0.001, math.floor(n / 3) * SQUARE
    if f.flip then l, r = r, l end
    t:SetTexCoord(l, r, top + 0.001, top + SQUARE - 0.001)
  end
  f.showing, f.facing = eyes, f.flip
end
-- Puts every part in place for this moment. lift: off the ground, step: -1 to 1 through a stride.
local function place(f, lift, step, eyes)
  local u, b = f.unit, f:GetParent()
  if not f.still then
    local px, py = project(f.x, f.y, 0)
    b:ClearAllPoints(); b:SetPoint("BOTTOM", stage, "BOTTOMLEFT", px, py)
  end
  local k = max(0.5, 1 - lift / u)
  f.shadow:SetSize(u * 0.95 * k, u * 0.3 * k)
  if f.sheet then return placeWhole(f, lift, step, eyes) end
  local dir, breath = f.flip and -1 or 1, sin(f.clock * 2.6) * 0.008
  local function at(t, x, y) t:SetPoint("BOTTOM", f, "BOTTOM", x * dir * u, y * u + lift) end
  -- Everything below is in cells, up from the soles of the boots.
  local tilt = step * 0.02
  at(f.legA, -0.075 + step * 0.07, -0.32 + max(0, step) * 0.07); at(f.legB, 0.075 - step * 0.07, -0.32 + max(0, -step) * 0.07)
  at(f.body, 0, 0.01 + breath); at(f.back, -tilt, 0.01 + breath)
  at(f.head, tilt, 0.42 + breath * 2); at(f.eyes, tilt, 0.42 + breath * 2); at(f.hat, tilt * 1.4, 0.42 + breath * 2.4)
  if f.showing ~= eyes or f.facing ~= f.flip then
    f.showing, f.facing = eyes, f.flip
    show(f.legA, "leg", f.flip); show(f.legB, "leg", f.flip); show(f.back, f.class .. "back", f.flip); show(f.body, f.class .. "body", f.flip)
    show(f.head, f.race .. f.sex, f.flip); show(f.hat, f.class .. "hat", f.flip)
    local glow = eyes == "eyesOpen" and NS.FigureGlow[f.race]
    show(f.eyes, glow and "eyesGlow" or eyes, f.flip)
    if glow then f.eyes:SetVertexColor(unpack(glow)) else f.eyes:SetVertexColor(1, 1, 1) end
  end
end
local function tick(f, dt)
  f.clock = f.clock + dt
  local lift, step, eyes = 0, 0, f.clock % f.blink < 0.13 and "eyesShut" or "eyesOpen"
  if f.asleep then
    eyes = "eyesShut"
    for i, z in ipairs(f.z) do
      local t = (f.clock * 0.4 + i / 3) % 1
      z:SetPoint("CENTER", f, "BOTTOM", ((f.flip and -1 or 1) * ((f.sheet and 0.62 or 0.35) + 0.2 * t) + 0.04 * sin(t * 9)) * f.unit, (1.15 + 0.5 * t) * f.unit); z:SetAlpha(sin(t * math.pi))
    end
  elseif f.joy and f.joy > 0 then
    f.joy = f.joy - dt; eyes = "eyesHappy"; lift = abs(sin(f.joy * 8)) * f.spring
  elseif f.still or not NS.db.settings.animate or f.held then eyes = f.held and "eyesHappy" or eyes
  else
    f.left = f.left - dt
    if f.mood == "walk" and f.goal then
      local dx, dy = f.goal.x - f.x, f.goal.y - f.y
      local far = math.sqrt(dx * dx + dy * dy)
      if far < 0.05 then f.left = 0
      else
        local go = min(far, dt * f.speed)
        f.x, f.y = f.x + dx / far * go, f.y + dy / far * go
        if abs(dy) > 0.02 then f.flip = dy < 0 end
        step = sin(f.clock * 11); lift = abs(step) * f.unit * 0.07
      end
    elseif f.mood == "hop" then lift = abs(sin(f.left / 0.45 * math.pi)) * f.unit * 0.2 end
    if f.left <= 0 then decide(f) end
  end
  place(f, lift, step, eyes)
end

-- Gives a figure the looks of this character. Returns how tall it is; pass a height to get exactly that.
local function dress(f, c, height)
  f.race = NS.FigureParts[(c.race or "") .. "2"] and c.race or "Human"
  f.sex, f.class = c.sex == 3 and 3 or 2, NS.FigureBoots[c.class or ""] and c.class or "WARRIOR"
  f.sheet = NS.FigureSheets[f.race .. f.sex]
  local tall = TALL * (f.sheet and 1.16 or 1) -- there's more to see in the painted ones
  local size = NS.FigureSize[f.race] or 1
  -- The painted ones are nearly as wide as they're tall, so the big races are only a little bigger than the small ones.
  height = height or f.sheet and BASE * TALL * 0.88 * (0.5 + 0.5 * size)
  f.unit = height and height / tall or BASE * size; f.spring = f.unit * (f.still and 0.12 or 0.28); f.showing = nil
  local boots = NS.FigureBoots[f.class]
  f.legA:SetVertexColor(boots[1] * 0.85, boots[2] * 0.85, boots[3] * 0.85); f.legB:SetVertexColor(unpack(boots))
  for _, t in ipairs(f.parts) do t:SetSize(f.unit, f.unit); t:SetShown(not f.sheet) end
  f.whole:SetShown(f.sheet ~= nil)
  if f.sheet then
    f.whole:SetTexture("Interface\\AddOns\\HearthSide\\Art\\" .. f.sheet[1] .. (f.still and "Big" or "")); f.side = f.unit * tall / f.sheet[2]
  end
  f.shadow:SetPoint("CENTER", f, "BOTTOM", 0, 1)
  return f.unit * tall
end
-- One big character standing still, for the Gear page. Click it and it hops.
function Figures.Portrait(parent)
  local b = CreateFrame("Button", nil, parent)
  local f = make(b); b.figure = f
  f.still, f.clock, f.blink, f.flip = true, 0, 4, false
  b:SetScript("OnClick", function() Figures.Cheer(b, 0.8) end)
  b:SetScript("OnUpdate", function(_, dt) if f.race then tick(f, min(dt, 0.1)) end end)
  function b:Put(c)
    local w, h = parent:GetWidth() - 112, parent:GetHeight() - 66 -- between the columns of gear, above the weapons
    local painted = NS.FigureSheets[(c.race or "") .. (c.sex == 3 and 3 or 2)]
    local high = max(60, min(w * (painted and 0.88 or 1.05), h * 0.75))
    self:ClearAllPoints(); self:SetPoint("BOTTOM", parent, "BOTTOM", 0, 58 + (h - high) / 2); self:SetSize(min(w, high), high)
    dress(f, c, high); tick(f, 0); self:Show()
  end
  return b
end

-- Shows who's on the page. people: { guid, c, asleep, chosen } in order; homes: where each stands when it first appears.
-- buttons(i) gives the clickable frame for the i-th; the caller puts the name and signs on it.
function Figures.Show(on, people, homes, buttons, projection, area)
  local moved = not bounds or abs(bounds.y - area.y) > 0.3 -- another window, or a new size: everyone takes their place again
  stage, project, bounds = on, projection, area
  for i, who in ipairs(people) do
    local button = buttons(i)
    local f = button.figure
    if not f then f = make(button); button.figure = f; figs[#figs + 1] = f end
    local c = who.c
    if f.guid ~= who.guid or moved then
      f.guid, f.clock, f.blink, f.speed, f.joy, f.showing = who.guid, random() * 5, 3 + random() * 3, 0.7 + random() * 0.5, nil, nil
      f.x, f.y, f.flip = homes[i][1], homes[i][2], homes[i][2] > 0
      f.mood, f.left, f.goal = "stand", 0.5 + random() * 2, nil
    end
    local high = dress(f, c)
    f.x, f.y = max(area.near, min(area.far, f.x)), max(-area.y, min(area.y, f.y))
    f.asleep = who.asleep
    f.ring:SetPoint("CENTER", f, "BOTTOM", 0, 1); f.ring:SetSize(f.unit * 1.25, f.unit * 0.45)
    f.ring:SetShown(who.chosen or false)
    for _, z in ipairs(f.z) do z:SetShown(who.asleep or false) end
    button:SetSize(f.unit * (f.sheet and 1.3 or 0.8), high)
    tick(f, 0)
  end
  Figures.Sort()
end
-- Whoever is nearer is drawn in front.
function Figures.Sort()
  local order = {}
  for _, f in ipairs(figs) do if f:IsVisible() then order[#order + 1] = f end end
  table.sort(order, function(a, b) if a.x ~= b.x then return a.x < b.x end return a.guid < b.guid end)
  local base = stage:GetFrameLevel()
  for i, f in ipairs(order) do local l = base + i * 2; if f:GetParent():GetFrameLevel() ~= l then f:GetParent():SetFrameLevel(l); f:SetFrameLevel(l) end end
end
function Figures.Update(dt)
  dt = min(dt, 0.1)
  local moved
  for _, f in ipairs(figs) do if f:IsVisible() then tick(f, dt); moved = true end end
  if moved then Figures.Sort() end
end
-- Happy jumping: a short one to say hello, a longer one when mail is on its way.
function Figures.Cheer(button, seconds)
  local f = button.figure; if not f then return end
  f.joy, f.asleep = seconds, false
  for _, z in ipairs(f.z) do z:Hide() end
end
function Figures.Hold(button, on) if button.figure then button.figure.held = on end end
