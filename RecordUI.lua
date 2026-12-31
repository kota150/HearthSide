-- What everyone can make, gold over time, and the long-term sections of a character's Progress tab.
local _, NS = ...
local W, UI, Record, Crafts = NS.W, NS.UI, NS.Record, NS.Crafts
local pages = UI.pages
local GREEN, GOLD, GRAY = "|cff40ff40", "|cffffd100", "|cff808080"
UI.PARENT.makers, UI.PARENT.gold = "tocraft", "alts"

UI.ProgressSection(function(c, _, head, line)
  head("Keys and attunements")
  local n = 0
  for _, k in ipairs(Record.KEYS) do
    local done = c.keys and c.keys[k.name]
    if done or (c.level or 0) >= k.level then n = n + 1; line(k.name, done and GREEN .. "Done|r" or GRAY .. "Not yet|r") end
  end
  if n == 0 then line(GRAY .. "None needed at this level.|r") end
  local now, a = NS.Now(), c.auctions
  if a then
    head("Auctions, seen " .. NS.Age(a.seen))
    for _, e in ipairs(a.list) do
      local name = C_Item.GetItemInfo(e.id); if not name then W.Await(e.id) end
      line((name or "...") .. (e.n > 1 and " x" .. e.n or ""), e.ends <= now and GOLD .. "Ended|r" or "ends in " .. NS.Span(e.ends - now))
    end
    if #a.list == 0 then line(GRAY .. "None.|r") end
  end
  head("Reputation")
  local reps = Record.Reps(c)
  for _, r in ipairs(reps) do line(r.name, (_G["FACTION_STANDING_LABEL" .. r.reaction] or "?") .. (r.max > 0 and GRAY .. ("  %d / %d|r"):format(r.value, r.max) or "")) end
  if #reps == 0 then line(GRAY .. "Log in to this character once.|r") end
end)

-- What can we make? -------------------------------------------------------------------------------------------------------------------
local MOST = 150
function pages.makers(p)
  local box = CreateFrame("EditBox", nil, p, "SearchBoxTemplate"); box:SetSize(220, 22); box:SetPoint("TOPLEFT", 60, 4)
  box:HookScript("OnTextChanged", function() NS.Schedule("search", 0.15, UI.Refresh) end)
  local only = false
  local ready = W.Check(p, "Only with materials", function() return only end, function(v) only = v; UI.Refresh() end); ready:SetPoint("LEFT", box, "RIGHT", 10, 0)
  local inset = W.Inset(p); inset:SetPoint("TOPLEFT", 0, -24); inset:SetPoint("BOTTOMRIGHT", 0, 24)
  local list = W.Scroll(inset); list:SetPoint("TOPLEFT", 6, -6); list:SetPoint("BOTTOMRIGHT", -24, 6)
  local empty = W.Text(inset, "GameFontDisable", "CENTER"); empty:SetPoint("CENTER"); empty:SetWidth(420)
  local note = W.Text(p, "GameFontDisableSmall"); note:SetPoint("BOTTOMLEFT", 6, 7)
  local rows = W.Pool(function()
    local r = CreateFrame("Button", nil, list.child); r:SetHeight(34); r.listsOwners = true
    r:SetHighlightTexture("Interface\\QuestFrame\\UI-QuestTitleHighlight", "ADD")
    r.icon = r:CreateTexture(nil, "ARTWORK"); r.icon:SetSize(28, 28); r.icon:SetPoint("LEFT", 4, 0); r.icon:SetTexCoord(0.08, 0.92, 0.08, 0.92)
    r.name = W.Text(r, "GameFontHighlight"); r.name:SetPoint("TOPLEFT", 40, -3); r.name:SetPoint("RIGHT", -230, 0); r.name:SetWordWrap(false)
    r.who = W.Text(r, "GameFontHighlightSmall"); r.who:SetPoint("TOPLEFT", 40, -19); r.who:SetPoint("RIGHT", -230, 0); r.who:SetWordWrap(false)
    r.can = W.Text(r, "GameFontHighlightSmall", "RIGHT"); r.can:SetPoint("RIGHT", -84, 0)
    r.add = W.Button(r, "Add", 64, function() NS.Sound("IG_MAINMENU_OPTION_CHECKBOX_ON"); Crafts.Add(r.entry.by[1], r.entry.id, 1) end); r.add:SetPoint("RIGHT", -6, 0)
    W.Tooltip(r, function(tip, self) UI.RecipeTip(tip, NS.db.recipes[self.entry.id], 1) end)
    return r
  end)
  return function()
    ready.Refresh()
    local search, found, known = box:GetText():lower(), {}, false
    local byID = {}
    for _, guid in ipairs(NS.Characters(function(c) return NS.Visible(c) and NS.SameGroup(c, NS.me) end)) do
      for _, prof in pairs(NS.db.characters[guid].professions or {}) do
        for id, name in pairs(prof.recipes or {}) do
          if NS.db.recipes[id] then
            known = true
            local e = byID[id]
            if e then e.by[#e.by + 1] = guid
            elseif search == "" or name:lower():find(search, 1, true) then
              e = { id = id, name = name, prof = prof.name, by = { guid }, can = Crafts.CanMake(id) }
              if not only or e.can > 0 then byID[id] = e; found[#found + 1] = e end
            end
          end
        end
      end
    end
    table.sort(found, function(a, b) if a.name ~= b.name then return a.name < b.name end return a.id < b.id end)
    local n = math.min(#found, MOST)
    for i = 1, n do
      local e, r = found[i], rows(i)
      local recipe = NS.db.recipes[e.id]
      r.entry = e; r:ClearAllPoints(); r:SetPoint("TOPLEFT", 0, -(i - 1) * 36); r:SetPoint("RIGHT")
      local icon = recipe.icon; if recipe.item then local _, _, _, _, own = C_Item.GetItemInfoInstant(recipe.item); icon = own or icon end
      r.icon:SetTexture(icon or "Interface\\Icons\\INV_Misc_QuestionMark"); r.name:SetText(e.name)
      local who = {}; for k, guid in ipairs(e.by) do if k <= 3 then who[k] = NS.Colored(NS.db.characters[guid]) end end
      r.who:SetText(e.prof .. ": " .. table.concat(who, ", ") .. (#e.by > 3 and " and " .. #e.by - 3 .. " more" or ""))
      local on = 0; for _, guid in ipairs(e.by) do on = on + Crafts.Planned(guid, e.id) end
      r.can:SetText(on > 0 and GOLD .. "On list: " .. on .. "|r" or e.can > 0 and GREEN .. "Materials for " .. e.can .. "|r" or GRAY .. "Missing materials|r")
    end
    rows.Hide(n); list.Fit(n * 36); empty:SetShown(n == 0)
    empty:SetText(known and "Nothing matches." or "Open each crafter's profession windows once, and everything they can make shows up here.")
    note:SetText(#found > MOST and ("Showing %d of %d. Search to narrow it down."):format(MOST, #found) or #found > 0 and NS.Plural(#found, "recipe") .. ". Add puts one on the To Craft list for the first character named." or "")
  end
end

-- Gold over time -------------------------------------------------------------------------------------------------------------------------
local DAYS = 30
local function change(now, before) local d = now - before; return (d < 0 and "|cffff6040-|r" or GREEN .. "+|r") .. W.Money(math.abs(d)) end
function pages.gold(p)
  local title = W.Text(p, "GameFontNormal"); title:SetPoint("TOPLEFT", 60, 2); title:SetText("Everyone's gold, last " .. DAYS .. " days")
  local inset = W.Inset(p); inset:SetPoint("TOPLEFT", 0, -20); inset:SetPoint("BOTTOMRIGHT", 0, 90)
  local top = W.Text(inset, "GameFontHighlightSmall"); top:SetPoint("TOPLEFT", 10, -8)
  local early = W.Text(inset, "GameFontDisable", "CENTER"); early:SetPoint("CENTER"); early:SetText("Come back tomorrow: this fills in one day at a time.")
  local bars = W.Pool(function(i)
    local b = CreateFrame("Frame", nil, inset)
    b.fill = b:CreateTexture(nil, "ARTWORK"); b.fill:SetPoint("BOTTOMLEFT", 2, 0); b.fill:SetPoint("BOTTOMRIGHT", -2, 0); b.fill:SetColorTexture(1, 0.82, 0, 0.85)
    W.Tooltip(b, function(tip, self)
      tip:AddLine(i == DAYS and "Today" or i == DAYS - 1 and "Yesterday" or DAYS - i .. " days ago"); tip:AddLine(W.Money(self.amount), 1, 1, 1)
      if self.before then tip:AddLine(change(self.amount, self.before) .. " on the day before", 1, 1, 1) end
    end)
    return b
  end)
  local sums = {}
  for i, d in ipairs({ 1, 7, 30 }) do
    local cap = W.Text(p, "GameFontNormalSmall"); cap:SetPoint("BOTTOMLEFT", 14 + (i - 1) * 220, 62); cap:SetText(d == 1 and "Since yesterday" or "In " .. d .. " days")
    local v = W.Text(p, "GameFontHighlight"); v:SetPoint("BOTTOMLEFT", 14 + (i - 1) * 220, 42); sums[i] = { v, d }
  end
  local note = W.Text(p, "GameFontDisableSmall"); note:SetPoint("BOTTOMLEFT", 6, 7); note:SetText("Counts each character's gold when you last played it. A character's first login counts as gold gained.")
  return function()
    Record.Gold()
    local h, most = Record.History(DAYS + 1), 1
    for i = 2, DAYS + 1 do most = math.max(most, h[i] or 0) end
    local wide, high = (inset:GetWidth() - 20) / DAYS, inset:GetHeight() - 40
    local shown = 0
    for i = 1, DAYS do
      local b, v = bars(i), h[i + 1]
      b:ClearAllPoints(); b:SetPoint("BOTTOMLEFT", 10 + (i - 1) * wide, 8); b:SetSize(wide, high)
      b:SetShown(v ~= false)
      if v then shown = shown + 1; b.amount, b.before = v, h[i] or nil; b.fill:SetHeight(math.max(1, high * v / most)) end
    end
    early:SetShown(shown < 2); top:SetText("Most: " .. W.Money(most))
    for _, s in ipairs(sums) do local before = h[DAYS + 1 - s[2]]; s[1]:SetText(before and change(h[DAYS + 1], before) or GRAY .. "Not known yet|r") end
  end
end
