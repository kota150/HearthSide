-- Quick mail: what's selected, splitting it into letters, filling in the game's Send Mail page, and noting what was sent.
-- Nothing is ever sent without a click on Send.
local _, NS = ...
local Safe = NS.Safe
local Mail = { selected = {}, status = "" }
NS.Mail = Mail
local C = C_Container
local PER_LETTER, POSTAGE = ATTACHMENTS_MAX_SEND or 12, 30
local WAIT, TRIES = 0.1, 40 -- how often, and how many times, to check that the server moved an item

local function say(text) Mail.status = text or ""; NS.Fire("MAIL") end
local function slotKey(bag, slot) return bag * 1000 + slot end
local function look(bag, slot)
  local i = C.GetContainerItemInfo(bag, slot)
  local id = i and Safe(i.itemID)
  if id then return id, Safe(i.stackCount) or 1, Safe(i.isLocked), i end
end

-- What can be mailed ----------------------------------------------------------------------------------------------------
-- Bound items are marked by the game. Quest and conjured items only say so in their tooltip.
local cannotMail = {}
local function mailable(bag, slot, id, info)
  if Safe(info.isBound) then return false end
  if cannotMail[id] == nil then
    local data = C_TooltipInfo and C_TooltipInfo.GetBagItem(bag, slot)
    if not data or not data.lines then return true end
    cannotMail[id] = false
    for _, line in ipairs(data.lines) do
      local text = Safe(line.leftText)
      if text and (text == ITEM_CONJURED or text == ITEM_BIND_QUEST or text == ITEM_SOULBOUND) then cannotMail[id] = true end
    end
  end
  return not cannotMail[id]
end
-- Every stack in the bags that could go in a letter, in bag order.
function Mail.Stacks()
  local list = {}
  for _, bag in ipairs(NS.Scan.BAGS) do
    for slot = 1, Safe(C.GetContainerNumSlots(bag)) or 0 do
      local id, count, locked, info = look(bag, slot)
      if id and mailable(bag, slot, id, info) then
        list[#list + 1] = { key = slotKey(bag, slot), bag = bag, slot = slot, id = id, count = count, locked = locked,
          icon = info.iconFileID, quality = info.quality, link = info.hyperlink }
      end
    end
  end
  return list
end

-- Selecting -------------------------------------------------------------------------------------------------------------
-- Changing anything after Fill means the open letter no longer matches, so it has to be filled again.
local function edited() Mail.filled = nil; say(""); end
function Mail.Select(stack, n)
  if Mail.busy then return end
  n = math.max(1, math.min(n or stack.count, stack.count))
  Mail.selected[stack.key] = { key = stack.key, bag = stack.bag, slot = stack.slot, id = stack.id, n = n }
  edited()
end
function Mail.Toggle(stack)
  if Mail.busy then return end
  if Mail.selected[stack.key] then Mail.selected[stack.key] = nil; edited() else Mail.Select(stack) end
end
-- Selects everything in your bags that the chosen character needs for the To Craft list.
function Mail.SelectCrafts()
  if Mail.busy or Mail.sending then return end
  local c = Mail.target and NS.db.characters[Mail.target]
  if not c then say("Click a character first."); return end
  local picks, more = NS.Crafts.ToSend(Mail.target)
  if #picks == 0 then
    say(more and "What " .. c.name .. " needs is in your bank." or "Nothing in your bags is needed for " .. c.name .. "'s crafts.")
    return
  end
  -- Start those items over, so pressing it twice changes nothing. Anything else you selected stays.
  local ours = {}
  for _, p in ipairs(picks) do ours[p.stack.id] = true end
  for key, s in pairs(Mail.selected) do if ours[s.id] then Mail.selected[key] = nil end end
  for _, p in ipairs(picks) do Mail.selected[p.stack.key] = { key = p.stack.key, bag = p.stack.bag, slot = p.stack.slot, id = p.stack.id, n = p.n } end
  edited()
  say("Selected what " .. c.name .. " needs. Press Fill." .. (more and " Your bank has more." or ""))
end
-- Selects what the mail rules have for the chosen character, or moves on to the next one they have something for.
function Mail.SelectRules()
  if Mail.busy or Mail.sending then return end
  local plan, stacks = NS.Rules.Plan()
  local all = NS.Rules.Recipients(plan)
  if #all == 0 then say("Your rules have nothing to send from your bags."); return end
  if not Mail.target or not plan[Mail.target] then Mail.SetTarget(all[1]) end
  Mail.selected = {} -- only what's meant for this character
  for _, p in ipairs(NS.Rules.ToSend(Mail.target, plan, stacks)) do Mail.selected[p.stack.key] = { key = p.stack.key, bag = p.stack.bag, slot = p.stack.slot, id = p.stack.id, n = p.n } end
  edited()
  say("For " .. NS.db.characters[Mail.target].name .. ". Press Fill." .. (#all > 1 and " Then Mail rules again: " .. #all - 1 .. " more to write to." or ""))
  NS.Changed()
end
-- Selects what belongs with the chosen character, so scattered materials end up in one place.
function Mail.SelectSweep()
  if Mail.busy or Mail.sending then return end
  local c = Mail.target and NS.db.characters[Mail.target]
  if not c then say("Click a character first."); return end
  local picks = NS.Items.ToSweep(Mail.target)
  if #picks == 0 then say("Nothing in your bags belongs with " .. c.name .. "."); return end
  for _, p in ipairs(picks) do if not Mail.selected[p.stack.key] then Mail.selected[p.stack.key] = { key = p.stack.key, bag = p.stack.bag, slot = p.stack.slot, id = p.stack.id, n = p.n } end end
  edited(); say("Selected what belongs with " .. c.name .. ". Press Fill.")
end
function Mail.SetTarget(guid)
  if Mail.busy then return end
  if guid and (guid == NS.guid or not NS.db.characters[guid] or not NS.SameGroup(NS.db.characters[guid], NS.me)) then return end
  if Mail.target ~= guid then Mail.target = guid; edited() end
end
-- Drops whatever isn't in that bag slot any more. A stack that shrank below the chosen amount is dropped too.
local function prune()
  if Mail.busy then return end
  for key, s in pairs(Mail.selected) do
    local id, count = look(s.bag, s.slot)
    if id ~= s.id or count < s.n then Mail.selected[key] = nil end
  end
end
-- The selection as letters of up to 12 items, in bag order.
function Mail.Letters()
  local all, letters = {}, {}
  for _, s in pairs(Mail.selected) do all[#all + 1] = s end
  table.sort(all, function(a, b) return a.key < b.key end)
  for i, s in ipairs(all) do
    local n = math.floor((i - 1) / PER_LETTER) + 1
    letters[n] = letters[n] or {}
    table.insert(letters[n], s)
  end
  return letters, #all
end
function Mail.Postage(items) return items * POSTAGE end
function Mail.Subject(letter)
  if #letter == 1 then
    local name = C_Item.GetItemInfo(letter[1].id)
    if name then return (name .. (letter[1].n > 1 and " (" .. letter[1].n .. ")" or "")):sub(1, 64) end
  end
  return NS.Plural(#letter, "item")
end

-- Filling ---------------------------------------------------------------------------------------------------------------
-- Moving items takes a moment on the server, so each step waits until it can see the last one happened.
local function wait(run, ready, done, failed)
  local tries = 0
  local function check()
    if Mail.busy ~= run then return end -- the mailbox closed
    tries = tries + 1
    if ready() then done() elseif tries >= TRIES then failed() else C_Timer.After(WAIT, check) end
  end
  check()
end
local function emptySlots()
  local list = {}
  for _, bag in ipairs(NS.Scan.BAGS) do
    local _, kind = C.GetContainerNumFreeSlots(bag)
    if bag ~= Enum.BagIndex.ReagentBag and (kind or 0) == 0 then
      for slot = 1, Safe(C.GetContainerNumSlots(bag)) or 0 do if not C.GetContainerItemInfo(bag, slot) then list[#list + 1] = { bag, slot } end end
    end
  end
  return list
end
local function detach() for i = 1, PER_LETTER do if HasSendMailItem(i) then ClickSendMailItemButton(i, true) end end end
local function letterIsEmpty() for i = 1, PER_LETTER do if HasSendMailItem(i) then return false end end return true end

function Mail.Fill()
  if Mail.busy then return end
  if not Mail.open then say("Open a mailbox first."); return end
  local to = Mail.target and NS.db.characters[Mail.target]
  if not to then say("Click a character first."); return end
  prune()
  local letter = Mail.Letters()[1]
  if not letter then say("Click items in your bags first."); return end
  if (Safe(GetMoney()) or 0) < Mail.Postage(#letter) then say("You can't afford the postage."); return end
  -- Splitting a stack needs somewhere to put the smaller half. Check before touching anything.
  local splits, room = {}, emptySlots()
  for _, s in ipairs(letter) do local _, count = look(s.bag, s.slot); if s.n < count then splits[#splits + 1] = s end end
  if #splits > #room then
    say("Free up " .. NS.Plural(#splits - #room, "bag slot") .. " so the stack can be split. Nothing was attached.")
    return
  end

  local run = {}
  Mail.busy, Mail.filled = run, nil
  say("Filling in the letter...")
  local function stop(why)
    ClearCursor(); detach()
    Mail.busy = nil
    say(why)
  end
  local function attach()
    for i, s in ipairs(letter) do
      C.PickupContainerItem(s.bag, s.slot)
      ClickSendMailItemButton(i)
      if CursorHasItem() then
        local name = C_Item.GetItemInfo(s.id)
        stop((name or "One of the items") .. " can't be mailed. Click it to leave it out, then press Fill again.")
        return
      end
    end
    wait(run, function() for i = 1, #letter do if not HasSendMailItem(i) then return false end end return true end, function()
      SendMailNameEditBox:SetText(to.name)
      SendMailSubjectEditBox:SetText(Mail.Subject(letter))
      Mail.filled = { guid = Mail.target, letter = letter }
      Mail.busy = nil
      say("Check the letter, then press Send.")
    end, function() stop("Not every item could be attached. Press Fill to try again.") end)
  end
  local function split(i)
    local s, spot = splits[i], room[i]
    if not s then attach(); return end
    C.SplitContainerItem(s.bag, s.slot, s.n)
    C.PickupContainerItem(spot[1], spot[2])
    wait(run, function()
      local id, count, locked = look(spot[1], spot[2])
      local _, _, sourceLocked = look(s.bag, s.slot)
      return id == s.id and count == s.n and not locked and not sourceLocked
    end, function()
      -- From here on the split-off stack is what's selected, so pressing Fill again won't split it twice.
      Mail.selected[s.key] = nil
      s.bag, s.slot, s.key = spot[1], spot[2], slotKey(spot[1], spot[2])
      Mail.selected[s.key] = s
      split(i + 1)
    end, function() stop("The stack didn't split in time. Press Fill to try again.") end)
  end
  ClearCursor()
  MailFrameTab_OnClick(nil, 2)
  detach() -- anything left over from an earlier letter goes back first
  wait(run, function()
    if not letterIsEmpty() then return false end
    for _, s in ipairs(letter) do local _, _, locked = look(s.bag, s.slot); if locked then return false end end
    return true
  end, function() split(1) end, function() stop("Some of those items are in use. Put them down, then press Fill again.") end)
end

-- Sending ---------------------------------------------------------------------------------------------------------------
function Mail.Send()
  if Mail.busy or Mail.sending then return end
  if not Mail.filled then say("Press Fill first, then check the letter."); return end
  SendMailMailButton:Click()
end
local function attached()
  local items, any = {}, false
  for i = 1, PER_LETTER do
    if HasSendMailItem(i) then
      local _, id, _, count = GetSendMailItem(i)
      id = Safe(id)
      if id then items[id] = (items[id] or 0) + (Safe(count) or 1); any = true end
    end
  end
  return any and items or nil
end
-- Runs for every letter, HearthSide's or not, with the name it's really going to.
local function sending(to) Mail.sending = { to = Safe(to), items = attached(), filled = Mail.filled } end

NS.On("MAIL_SEND_SUCCESS", function()
  local sent = Mail.sending; Mail.sending = nil
  if not sent then return end
  local guid, c = NS.FindRecipient(sent.to)
  local items = sent.items
  if not items and sent.filled then
    items = {}; for _, s in ipairs(sent.filled.letter) do items[s.id] = (items[s.id] or 0) + s.n end
  end
  if c then
    local m = c.inMail or { items = {}, letters = {} }
    for id, n in pairs(items or {}) do m.items[id] = (m.items[id] or 0) + n end
    m.sent = NS.Now()
    table.insert(m.letters, m.sent + 30 * NS.DAY)
    c.inMail, c.lastMailed = m, m.sent
  end
  if sent.filled then for _, s in ipairs(sent.filled.letter) do Mail.selected[s.key] = nil end end
  Mail.filled = nil
  local letters = Mail.Letters()
  say(#letters > 0 and "Sent. Press Fill for the next letter." or c and "Sent to " .. c.name .. "." or "Sent.")
  if guid then NS.Fire("SENT", guid) end
  NS.Changed()
end)
NS.On("MAIL_FAILED", function()
  if not Mail.sending then return end
  Mail.sending = nil
  say("The letter didn't send. Your items are still selected.")
end)

NS.On("MAIL_SHOW", function()
  Mail.open = true; Mail.selected, Mail.filled, Mail.sending = {}, nil, nil
  say(""); NS.Fire("MAIL_OPEN")
end)
local function closed()
  if not Mail.open then return end
  if Mail.busy then ClearCursor() end
  Mail.open, Mail.busy, Mail.filled, Mail.sending, Mail.target = false, nil, nil, nil, nil
  Mail.selected = {}
  NS.Fire("MAIL_CLOSE")
end
NS.On("MAIL_CLOSED", closed)
NS.On("BAG_UPDATE_DELAYED", function() if Mail.open then prune(); NS.Fire("MAIL") end end)
NS.On("ITEM_LOCK_CHANGED", function() if Mail.open then NS.Schedule("maillocks", 0.05, function() NS.Fire("MAIL") end) end end)
NS.Listen("FORGOT", function(guid) if Mail.target == guid then Mail.target = nil; edited() end end)
NS.Listen("READY", function() hooksecurefunc("SendMail", sending) end)
