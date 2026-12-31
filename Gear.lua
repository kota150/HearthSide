-- What this character is wearing, and its item level.
local _, NS = ...
local Safe = NS.Safe
local Gear = {}
NS.Gear = Gear
-- Laid out like the character window. false = an empty slot nobody minds (shirt, tabard, ammo).
Gear.LEFT = { 1, 2, 3, 15, 5, 4, 19, 9 }
Gear.RIGHT = { 10, 6, 7, 8, 11, 12, 13, 14 }
Gear.BOTTOM = { 16, 17, 18 }
Gear.OPTIONAL = { [4] = true, [19] = true }
Gear.NAMES = { "HEADSLOT", "NECKSLOT", "SHOULDERSLOT", "SHIRTSLOT", "CHESTSLOT", "WAISTSLOT", "LEGSSLOT", "FEETSLOT", "WRISTSLOT", "HANDSSLOT",
  "FINGER0SLOT", "FINGER1SLOT", "TRINKET0SLOT", "TRINKET1SLOT", "BACKSLOT", "MAINHANDSLOT", "SECONDARYHANDSLOT", "RANGEDSLOT", "TABARDSLOT" }

-- A two-handed weapon leaves the off hand empty on purpose.
function Gear.TwoHanded(c)
  local weapon = c.gear and c.gear[16]; if not weapon then return false end
  local _, _, _, where = C_Item.GetItemInfoInstant(weapon)
  return where == "INVTYPE_2HWEAPON"
end

function Gear.Scan()
  local c = NS.me; if not c then return end
  local gear, waiting = {}, false
  for slot = 1, 19 do
    local id, link = Safe(GetInventoryItemID("player", slot)), Safe(GetInventoryItemLink("player", slot))
    if link or id then gear[slot] = link or "item:" .. id; waiting = waiting or not link end
  end
  c.gear, c.gearSeen = gear, NS.Now()
  -- The same number, rounded the same way, as the game's own character window.
  local _, equipped = GetAverageItemLevel()
  equipped = Safe(equipped)
  if equipped then
    local least = C_PaperDollInfo and C_PaperDollInfo.GetMinItemLevel and Safe(C_PaperDollInfo.GetMinItemLevel())
    local level = math.floor(math.max(least or 0, equipped))
    -- Just after logging in the game can say 0 while you're fully dressed. Keep what we knew and ask again.
    if level > 0 then c.itemLevel = level elseif next(gear) then waiting = true end
  end
  -- It may also know an item's number but not its full link yet.
  if waiting and (Gear.tries or 0) < 5 then Gear.tries = (Gear.tries or 0) + 1; NS.Schedule("gear", 2, Gear.Scan) end
  NS.Changed()
end
local function soon() Gear.tries = 0; NS.Schedule("gear", 0.3, Gear.Scan) end
NS.On("PLAYER_EQUIPMENT_CHANGED", soon)
NS.On("PLAYER_AVG_ITEM_LEVEL_UPDATE", soon)
NS.Listen("READY", soon)
