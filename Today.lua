-- The Today tab: who needs you most and why, and what's coming up. Also the Progress tab on a character.
local _, NS = ...
local W, UI, Track = NS.W, NS.UI, NS.Track
local pages = UI.pages
local GREEN, GRAY = "|cff40ff40", "|cff808080"
local MOST = 4 -- reasons shown for each character

function pages.today(p)
  local function head(text, x) local t = W.Text(p, "GameFontNormal"); t:SetPoint("TOPLEFT", x, 2); t:SetText(text) end
  head("Who needs you", 60); head("Coming up", 426)
  local left = W.Inset(p); left:SetPoint("TOPLEFT", 0, -18); left:SetPoint("BOTTOMRIGHT", -270, 24)
  local right = W.Inset(p); right:SetPoint("TOPRIGHT", 0, -18); right:SetPoint("BOTTOMRIGHT", 0, 24); right:SetWidth(262)
  local list = W.Scroll(left); list:SetPoint("TOPLEFT", 6, -6); list:SetPoint("BOTTOMRIGHT", -24, 6)
  local soon = W.Scroll(right); soon:SetPoint("TOPLEFT", 6, -6); soon:SetPoint("BOTTOMRIGHT", -24, 6)
  local none = W.Text(right, "GameFontDisable", "CENTER"); none:SetPoint("CENTER"); none:SetWidth(200)
  none:SetText("Nothing yet. Cooldowns, lockouts and mail with a time limit show up here.")
  local tip = W.Text(p, "GameFontDisableSmall"); tip:SetPoint("BOTTOMLEFT", 6, 7); tip:SetText("Open a profession window after using a cooldown and HearthSide keeps track of it")
  local rows = W.Pool(function()
    local r = CreateFrame("Button", nil, list.child); r:RegisterForClicks("LeftButtonUp", "RightButtonUp")
    local bg = r:CreateTexture(nil, "BACKGROUND"); bg:SetAllPoints(); bg:SetColorTexture(1, 1, 1, 0.05)
    r:SetHighlightTexture("Interface\\QuestFrame\\UI-QuestTitleHighlight", "ADD")
    r.icon = r:CreateTexture(nil, "ARTWORK"); r.icon:SetSize(32, 32); r.icon:SetPoint("TOPLEFT", 6, -7)
    r.name = W.Text(r, "GameFontNormal"); r.name:SetPoint("TOPLEFT", 46, -7); r.name:SetPoint("RIGHT", -84, 0); r.name:SetWordWrap(false)
    r.info = W.Text(r, "GameFontDisableSmall", "RIGHT"); r.info:SetPoint("TOPRIGHT", -8, -8)
    r.why = {}
    for i = 1, MOST do local t = W.Text(r, "GameFontHighlightSmall"); t:SetPoint("TOPLEFT", 46, -9 - i * 15); t:SetPoint("RIGHT", -8, 0); t:SetWordWrap(false); r.why[i] = t end
    r:SetScript("OnClick", function(self, button) if button == "RightButton" then UI.Menu(self, self.guid) else UI.OpenCharacter(self.guid) end end)
    W.Tooltip(r, function(t, self) NS.CharacterTooltip(t, self.guid) end)
    return r
  end)
  local times = W.Pool(function()
    local r = CreateFrame("Frame", nil, soon.child); r:SetHeight(34)
    r.what = W.Text(r, "GameFontHighlightSmall"); r.what:SetPoint("TOPLEFT", 4, -4); r.what:SetPoint("RIGHT", -4, 0); r.what:SetWordWrap(false)
    r.who = W.Text(r, "GameFontDisableSmall"); r.who:SetPoint("TOPLEFT", 4, -18); r.who:SetPoint("RIGHT", -70, 0); r.who:SetWordWrap(false)
    r.at = W.Text(r, "GameFontNormalSmall", "RIGHT"); r.at:SetPoint("TOPRIGHT", -4, -18)
    return r
  end)
  return function()
    local order, cast = {}, NS.Characters(NS.Visible)
    for i, guid in ipairs(cast) do
      local needs, score = Track.Needs(NS.db.characters[guid], guid)
      order[i] = { guid = guid, needs = needs, score = score, place = i, seen = NS.db.characters[guid].seen or 0 }
    end
    table.sort(order, function(a, b)
      if a.score ~= b.score then return a.score > b.score end
      if a.seen ~= b.seen then return a.seen < b.seen end -- of two who need nothing, the one you haven't played for longer
      return a.place < b.place
    end)
    local y = 0
    for i, o in ipairs(order) do
      local c, r = NS.db.characters[o.guid], rows(i)
      local shown = math.min(#o.needs, MOST)
      local height = 29 + math.max(1, shown) * 15
      r.guid = o.guid; r:ClearAllPoints(); r:SetPoint("TOPLEFT", 0, -y); r:SetPoint("RIGHT"); r:SetHeight(height); y = y + height + 3
      W.Portrait(r.icon, c)
      r.name:SetText(NS.Colored(c) .. GRAY .. "  " .. (c.level or "?") .. "|r"); r.info:SetText(o.guid == NS.guid and "you" or NS.Age(c.seen))
      for k = 1, MOST do
        local need = o.needs[k]
        local text = need and need.text or k == 1 and GRAY .. "Doing fine|r" or ""
        if k == MOST and #o.needs > MOST then text = GRAY .. "and " .. NS.Plural(#o.needs - MOST + 1, "more thing") .. "|r" end
        r.why[k]:SetText(text); r.why[k]:SetShown(k <= math.max(1, shown))
      end
    end
    rows.Hide(#order); list.Fit(y)
    local coming, now = Track.Soon(), NS.Now()
    for i, e in ipairs(coming) do
      local r = times(i)
      r:ClearAllPoints(); r:SetPoint("TOPLEFT", 0, -(i - 1) * 36); r:SetPoint("RIGHT")
      r.what:SetText(e.text); r.who:SetText(NS.Colored(NS.db.characters[e.guid])); r.at:SetText("in " .. NS.Span(e.at - now))
    end
    times.Hide(#coming); soon.Fit(#coming * 36); none:SetShown(#coming == 0)
  end
end

-- One character's timers. Later files add sections of their own: fn(c, guid, head, line), where head(text) starts one and
-- line(left, right, tooltip) adds to it.
local sections = {}
function UI.ProgressSection(fn) sections[#sections + 1] = fn end
function pages.progress(p)
  local inset = W.Inset(p); inset:SetPoint("TOPLEFT", 0, 4); inset:SetPoint("BOTTOMRIGHT", 0, 4)
  local list = W.Scroll(inset); list:SetPoint("TOPLEFT", 10, -8); list:SetPoint("BOTTOMRIGHT", -24, 6)
  local heads = W.Pool(function() return W.Text(list.child, "GameFontNormal") end)
  local lines = W.Pool(function()
    local r = CreateFrame("Frame", nil, list.child); r:SetHeight(20)
    r.left = W.Text(r, "GameFontHighlight"); r.left:SetPoint("LEFT", 12, 0); r.left:SetPoint("RIGHT", -210, 0); r.left:SetWordWrap(false)
    r.right = W.Text(r, "GameFontHighlightSmall", "RIGHT"); r.right:SetPoint("RIGHT", -8, 0)
    return r
  end)
  return function()
    local c, y, nh, n = NS.db.characters[UI.guid], 0, 0, 0
    local function head(text)
      nh = nh + 1; local h = heads(nh); h:SetText(text); h:ClearAllPoints(); h:SetPoint("TOPLEFT", 6, -y - (nh > 1 and 12 or 6)); y = y + (nh > 1 and 32 or 26)
    end
    local function line(left, right)
      n = n + 1; local r = lines(n); r:ClearAllPoints(); r:SetPoint("TOPLEFT", 0, -y); r:SetPoint("RIGHT"); y = y + 20
      r.left:SetText(left); r.right:SetText(right or "")
    end
    for _, fn in ipairs(sections) do fn(c, UI.guid, head, line) end
    heads.Hide(nh); lines.Hide(n); list.Fit(y)
  end
end
UI.ProgressSection(function(c, guid, head, line)
  local now = NS.Now()
  local function when(at, done) return at <= now and GREEN .. done .. "|r" or "in " .. NS.Span(at - now) end
  head("Profession cooldowns")
  local cds = Track.Cooldowns(c)
  for _, cd in ipairs(cds) do line(Track.CooldownName(cd), when(cd.ready, "Ready")) end
  if #cds == 0 then line(GRAY .. "None seen. After using one, open that profession's window once.|r") end
  head("Raids and dungeons")
  for _, l in ipairs(c.lockouts or {}) do
    line(l.name .. (l.size and l.size ~= "" and GRAY .. "  " .. l.size .. "|r" or "") .. (l.bosses and l.bosses > 0 and l.killed and ("  %d of %d bosses"):format(l.killed, l.bosses) or ""),
      l.reset <= now and GREEN .. "Has reset|r" or "resets in " .. NS.Span(l.reset - now))
  end
  if #(c.lockouts or {}) == 0 then line(GRAY .. (c.lockouts and "Not saved to anything.|r" or "Log in to this character once.|r")) end
  head("Time played")
  local played = Track.Played(c, guid)
  if played then line(("%d days, %d hours"):format(math.floor(played / NS.DAY), math.floor(played % NS.DAY / 3600))) else line(GRAY .. "Type /played once on this character.|r") end
end)
