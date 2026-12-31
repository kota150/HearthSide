-- The Clean sweep page: materials spread over several characters, and where to collect them.
local _, NS = ...
local W, UI, Items = NS.W, NS.UI, NS.Items
local GRAY = "|cff808080"

function UI.pages.sweep(p)
  local top = W.Text(p, "GameFontHighlightSmall"); top:SetPoint("TOPLEFT", 60, 0); top:SetPoint("RIGHT", -140, 0)
  top:SetText("Materials more than one character has. At a mailbox, click a character and press Clean sweep to select what belongs with it.")
  local inset = W.Inset(p); inset:SetPoint("TOPLEFT", 0, -30); inset:SetPoint("BOTTOMRIGHT", 0, 4)
  local list = W.Scroll(inset); list:SetPoint("TOPLEFT", 6, -6); list:SetPoint("BOTTOMRIGHT", -24, 6)
  local none = W.Text(inset, "GameFontDisable", "CENTER"); none:SetPoint("CENTER"); none:SetText("Nothing is scattered. Nice and tidy.")
  local rows = W.Pool(function()
    local r = CreateFrame("Button", nil, list.child); r:SetHeight(36)
    r.listsOwners = true
    r:SetHighlightTexture("Interface\\QuestFrame\\UI-QuestTitleHighlight", "ADD")
    r.icon = r:CreateTexture(nil, "ARTWORK"); r.icon:SetSize(28, 28); r.icon:SetPoint("LEFT", 4, 0); r.icon:SetTexCoord(0.08, 0.92, 0.08, 0.92)
    r.name = W.Text(r, "GameFontHighlight"); r.name:SetPoint("TOPLEFT", 40, -4); r.name:SetWidth(330); r.name:SetWordWrap(false)
    r.who = W.Text(r, "GameFontHighlightSmall"); r.who:SetPoint("TOPLEFT", 40, -20); r.who:SetPoint("RIGHT", -190, 0); r.who:SetWordWrap(false)
    r.to = W.Text(r, "GameFontNormalSmall", "RIGHT"); r.to:SetPoint("RIGHT", -8, 0); r.to:SetWidth(178); r.to:SetWordWrap(false)
    W.Tooltip(r, function(tip, self)
      W.ShowItem(tip, self.entry.id); tip:AddLine(" ")
      for _, h in ipairs(self.entry.holders) do local c = NS.db.characters[h.guid]; tip:AddDoubleLine(NS.Colored(c), (Items.Held(c, self.entry.id)), 1, 1, 1, 1, 1, 1) end
    end)
    return r
  end)
  return function()
    local found = Items.Scattered()
    for i, e in ipairs(found) do
      local r = rows(i)
      r.entry = e; r:ClearAllPoints(); r:SetPoint("TOPLEFT", 0, -(i - 1) * 38); r:SetPoint("RIGHT")
      local _, _, _, _, icon = C_Item.GetItemInfoInstant(e.id)
      r.icon:SetTexture(icon or "Interface\\Icons\\INV_Misc_QuestionMark")
      r.name:SetText(e.name .. GRAY .. "  " .. e.total .. " in all|r")
      local who = {}; for k, h in ipairs(e.holders) do if k <= 3 then who[k] = NS.Colored(NS.db.characters[h.guid]) .. " " .. h.n end end
      if #e.holders > 3 then who[4] = #e.holders - 3 .. " more" end
      r.who:SetText(table.concat(who, ", "))
      r.to:SetText("Collect on " .. NS.Colored(NS.db.characters[e.to]))
    end
    rows.Hide(#found); list.Fit(#found * 38); none:SetShown(#found == 0)
  end
end
