-- Hovering a pattern, plan, formula, schematic or recipe says which of your characters knows it or can learn it.
local _, NS = ...
local Safe = NS.Safe

-- RecipeData.lua holds what each recipe item teaches, from the game's own tables. It's unpacked the first time it's needed.
local byItem, bySpell
local function unpackRecipes()
  byItem, bySpell = {}, {}
  for skill, text in pairs(NS.RecipeText) do
    for entry in text:gmatch("%S+") do
      local item, rank, spell, special = entry:match("^(%d+):(%d+):(%d+):?(%d*)$")
      local r = { skill = skill, rank = tonumber(rank), spell = tonumber(spell), special = tonumber(special) }
      byItem[tonumber(item)], bySpell[r.spell] = r, bySpell[r.spell] or r
    end
  end
  NS.RecipeText = nil
end
function NS.RecipeByItem(id) if not byItem then unpackRecipes() end return byItem[id] end
function NS.RecipeBySpell(id) if not byItem then unpackRecipes() end return bySpell[id] end

-- A recipe newer than our tables: read "Requires Tailoring (225)" from the tooltip and match by name instead.
local minSkill
local function fromTooltip(data, itemID)
  minSkill = minSkill or "^" .. (ITEM_MIN_SKILL or "Requires %s (%d)"):gsub("%%%d?%$?s", "\1"):gsub("%%%d?%$?d", "\2")
    :gsub("[%(%)%.%-%+%[%]]", "%%%0"):gsub("\1", "(.+)"):gsub("\2", "(%%d+)")
  for _, line in ipairs(data.lines or {}) do
    local text, profession, rank = Safe(line.leftText), nil, nil
    if type(text) == "string" then profession, rank = text:match(minSkill) end
    if rank then
      local name = C_Item.GetItemInfo(itemID)
      return { profession = profession, rank = tonumber(rank), name = name and name:match("[:：]%s*(.+)$") }
    end
  end
end

local function knows(p, r)
  if r.spell then return p.recipes[r.spell] ~= nil end
  for _, name in pairs(p.recipes) do if name == r.name then return true end end
  return false
end
-- One { name, status, r, g, b } per character with the profession.
function NS.RecipeLines(r)
  local lines, profession = {}, r.profession
  for _, guid in ipairs(NS.Characters(function(c) return NS.Visible(c) and NS.SameGroup(c, NS.me) end)) do
    local c = NS.db.characters[guid]
    for skill, p in pairs(c.professions or {}) do
      if skill == r.skill or (r.profession and p.name == r.profession) then
        profession = p.name
        local line = { NS.Colored(c) .. (guid == NS.guid and " (you)" or "") }
        if not p.scanned then line[2], line[3], line[4], line[5] = "Not scanned", 1, 0.5, 0.25
        elseif knows(p, r) then line[2], line[3], line[4], line[5] = "Known", 0.6, 0.6, 0.6
        elseif not r.spell and not r.name then line[2], line[3], line[4], line[5] = "Not sure", 1, 0.5, 0.25
        elseif p.rank < r.rank then line[2], line[3], line[4], line[5] = ("Needs %d (has %d)"):format(r.rank, p.rank), 1, 0.82, 0
        else
          local special = r.special and C_Spell.GetSpellName(r.special)
          line[2], line[3], line[4], line[5] = special and "Can learn, if " .. special or "Can learn", 0.25, 1, 0.25
        end
        lines[#lines + 1] = line
      end
    end
  end
  if #lines == 0 then
    profession = profession or (C_TradeSkillUI and C_TradeSkillUI.GetTradeSkillDisplayName and C_TradeSkillUI.GetTradeSkillDisplayName(r.skill)) or "this profession"
    lines[1] = { "No alt has " .. profession, "", 0.6, 0.6, 0.6 }
  end
  return lines
end
function NS.AddRecipeLines(tooltip, data)
  if not NS.me or not NS.db.settings.recipeTooltip or type(data) ~= "table" then return end
  local id = Safe(data.id); if not id then return end
  local _, _, _, _, _, class = C_Item.GetItemInfoInstant(id)
  if class ~= Enum.ItemClass.Recipe then return end
  local r = NS.RecipeByItem(id) or fromTooltip(data, id)
  if not r then return end -- a class book, not a profession recipe
  for _, l in ipairs(NS.RecipeLines(r)) do
    if l[2] == "" then tooltip:AddLine(l[1], l[3], l[4], l[5]) else tooltip:AddDoubleLine(l[1], l[2], 1, 1, 1, l[3], l[4], l[5]) end
  end
end
NS.Listen("READY", function()
  TooltipDataProcessor.AddTooltipPostCall(Enum.TooltipDataType.Item, function(tooltip, data)
    if tooltip == GameTooltip or tooltip == ItemRefTooltip then NS.AddRecipeLines(tooltip, data) end
  end)
end)
