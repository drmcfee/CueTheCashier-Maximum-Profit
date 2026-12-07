-- CueTheCashier Crafting: crafts made on an alt, bought on your main
-- (0.55.0).
--
-- When this character doesn't have a profession, its crafts go to the alt
-- that has it (CraftList.RouteToAlts; a Crafter in the Crafting operation
-- still wins). The reagents the alt doesn't have yet are bought here, like
-- your own. At the mailbox the Task List shows "Mail to <alt>": a click
-- fills in a mail to the alt with exactly those reagents (you press Send).
-- When it is sent, the crafts are saved for the whole account, and the
-- alt finds them on its Task List when it logs in. After the alt has made
-- them, its Task List shows "Mail back to <main>" at the mailbox: a click
-- fills in a mail with the made items, for selling on the main.
--
-- Saved (account-wide, new tables):
--   db.altOrders["<alt> - <server>"] = { { recipe, count, from, item, t }, ... }
--     crafts sent to the alt, taken onto its queue at its next login
--   chars[key].sendBack = { [itemID] = { to = main name, count } }
--     made items the alt should mail back
-- Copyright (C) 2026 drmcfee. Licensed under the GNU GPL v3 or later; see LICENSE.
local _, ns = ...
local CM = CueTheCashier

local A = {}
ns.AltCraft = A

local MAX_ATTACH = ATTACHMENTS_MAX_SEND or 12

local function Orders()
  ns.db.altOrders = type(ns.db.altOrders) == "table" and ns.db.altOrders or {}
  return ns.db.altOrders
end

local function SendBack()
  local c = ns.Char()
  c.sendBack = type(c.sendBack) == "table" and c.sendBack or {}
  return c.sendBack
end
A.SendBack = SendBack

-- What to mail to each alt: { [who] = { key, items = { { id, count }, ... }, crafts = { [itemID] = x } } }.
function A.ForAlts(summary)
  local out = {}
  for itemID, x in pairs(ns.CraftList.Elsewhere()) do
    if x.recipe and x.key then
      out[x.who] = out[x.who] or { key = x.key, items = {}, crafts = {} }
      out[x.who].crafts[itemID] = x
    end
  end
  for _, e in ipairs(summary and summary.reagents or {}) do
    for who, n in pairs(e.forAlt or {}) do
      if out[who] and n > 0 then table.insert(out[who].items, { id = e.id, count = n }) end
    end
  end
  for _, a in pairs(out) do table.sort(a.items, function(x, y) return x.id < y.id end) end
  return out
end

local function BagSlots(itemID)
  local list = {}
  local last = math.max(NUM_TOTAL_EQUIPPED_BAG_SLOTS or 0, NUM_BAG_SLOTS or 4, 5)
  for bag = 0, last do
    for slot = 1, C_Container.GetContainerNumSlots(bag) or 0 do
      local info = C_Container.GetContainerItemInfo(bag, slot)
      if info and info.itemID == itemID and not info.isLocked then
        list[#list + 1] = { bag = bag, slot = slot, count = info.stackCount or 1 }
      end
    end
  end
  table.sort(list, function(a, b) return a.count > b.count end)
  return list
end

local pending -- the mail we filled: { to, key, sent = { [itemID] = n }, orders, back }

-- Fills the open Send Mail window: to = the character's full name,
-- items = { { id, count }, ... }. Whole stacks first, the rest split off.
-- You press Send. Returns how many stacks went in.
local function Fill(to, items)
  if not (SendMailFrame and SendMailFrame:IsShown()) then
    CM.Print("Open the Send Mail tab of the mailbox first.")
    return 0
  end
  local full = CM.MailTo and CM.MailTo.FullName and CM.MailTo.FullName(to) or nil
  if not full then
    CM.Print(("Log in once on %s so the addon knows the full name, then try again."):format(to))
    return 0
  end
  if ClearSendMail then ClearSendMail() end
  SendMailNameEditBox:SetText(full)
  local slot, sent = 0, {}
  for _, it in ipairs(items) do
    local left = it.count
    for _, s in ipairs(BagSlots(it.id)) do
      if left <= 0 or slot >= MAX_ATTACH then break end
      if s.count <= left then
        C_Container.PickupContainerItem(s.bag, s.slot)
        left = left - s.count
      else
        C_Container.SplitContainerItem(s.bag, s.slot, left)
        left = 0
      end
      slot = slot + 1
      ClickSendMailItemButton(slot)
    end
    sent[it.id] = it.count - left
  end
  if GetCursorInfo and GetCursorInfo() then ClearCursor() end
  if SendMailSubjectEditBox then SendMailSubjectEditBox:SetText("CueTheCashier: crafting") end
  return slot, sent, full
end

-- "Mail to <alt>": the reagents; when sent, the crafts go on its list.
function A.MailTo(who)
  local a = A.ForAlts(ns.CraftList.Summary())[who]
  if not a then return end
  local n, sent, full = 0, {}, nil
  if #a.items > 0 then
    n, sent, full = Fill(who, a.items)
    if n == 0 then return end
    CM.Print(("Mail to %s filled with %d stacks. Press Send; the crafts then go on %s's Task List."):format(who, n, who))
  end
  local orders = {}
  for itemID, x in pairs(a.crafts) do
    orders[#orders + 1] = { recipe = x.recipe, count = x.count, item = itemID, from = UnitName("player"), t = time() }
  end
  if #a.items == 0 then
    -- Nothing to send: the alt has it all. The crafts go on its list now.
    A.SaveOrders(a.key, orders)
    CM.Print(("%s has every reagent: the crafts are on %s's Task List."):format(who, who))
    return
  end
  pending = { to = full, key = a.key, sent = sent, orders = orders }
end

-- "Mail back to <main>": the made items.
function A.MailBack(to)
  local items = {}
  for itemID, b in pairs(SendBack()) do
    if b.to == to then
      local have = CM.ItemCount and CM.ItemCount(itemID, false) or 0
      local n = math.min(have, b.count or 0)
      if n > 0 then items[#items + 1] = { id = itemID, count = n } end
    end
  end
  if #items == 0 then return end
  local n, sent, full = Fill(to, items)
  if n > 0 then
    CM.Print(("Mail to %s filled with %d stacks to sell. Press Send."):format(to, n))
    pending = { to = full, back = true, sent = sent }
  end
end

function A.Ordered(key, itemID)
  for _, x in ipairs(Orders()[key] or {}) do if x.item == itemID then return true end end
  return false
end

function A.SaveOrders(key, orders)
  local o = Orders()
  o[key] = o[key] or {}
  for _, x in ipairs(orders) do table.insert(o[key], x) end
end

-- Send Mail went through: what we filled is on its way.
function A.MailSent()
  local p = pending
  pending = nil
  if not p then return end
  if p.back then
    for itemID, n in pairs(p.sent or {}) do
      local b = SendBack()[itemID]
      if b then
        b.count = (b.count or 0) - n
        if b.count <= 0 then SendBack()[itemID] = nil end
      end
    end
  else
    for itemID, n in pairs(p.sent or {}) do ns.Inventory.SentTo(p.key, itemID, n) end
    A.SaveOrders(p.key, p.orders)
    -- The main no longer plans these crafts (they are the alt's now).
    for _, x in ipairs(p.orders) do ns.CraftList.Elsewhere()[x.item] = nil end
  end
  ns.CraftList.Refresh()
end

function A.MailFailed() pending = nil end

-- At login on the alt: crafts sent to it go on its queue.
function A.TakeOrders()
  local _, key = ns.Char()
  local o = Orders()[key]
  if not o or #o == 0 then return 0 end
  local n = 0
  for _, x in ipairs(o) do
    if x.recipe and ns.Char().known[x.recipe] and (x.count or 0) > 0 then
      local q = ns.Char().queue or {}
      ns.Char().queue = q
      q[x.recipe] = (q[x.recipe] or 0) + x.count
      if x.item and x.from then
        local r = ns.db.recipes[x.recipe]
        local made = r and r.q1 or 1
        local b = SendBack()[x.item] or { to = x.from, count = 0 }
        b.to, b.count = x.from, (b.count or 0) + x.count * made
        SendBack()[x.item] = b
      end
      n = n + 1
    else
      CM.Debug(("Alt crafts: recipe %s isn't known here, left out."):format(tostring(x.recipe)))
    end
  end
  Orders()[key] = nil
  if n > 0 then
    CM.Print(("Task List: %d crafts sent by your other characters are on your list."):format(n))
    ns.CraftList.Refresh()
  end
  return n
end

-- Task List lines at the mailbox.
function A.Lines(lines, Header, summary, Name)
  if not (MailFrame and MailFrame:IsShown()) then return end
  local GRAY = "|cff808080"
  local list = A.ForAlts(summary)
  local names = {}
  for who in pairs(list) do names[#names + 1] = who end
  table.sort(names)
  for _, who in ipairs(names) do
    local a = list[who]
    Header("Mail to " .. who, "fill mail")
    local tip = { ("Click: fills in a mail to %s with these reagents. Press Send; the crafts then go on %s's Task List."):format(who, who) }
    if #a.items == 0 then
      lines[#lines + 1] = { left = ("%s has every reagent. Click to give %s the crafts."):format(who, who),
        tip = tip, onClick = function() A.MailTo(who) end }
    end
    for _, it in ipairs(a.items) do
      local have = CM.ItemCount and CM.ItemCount(it.id, false) or 0
      lines[#lines + 1] = { left = ("%d x %s %s"):format(it.count, Name(it.id),
          have >= it.count and "" or (GRAY .. ("(%d in bags)|r"):format(have))),
        itemID = it.id, tip = tip, onClick = function() A.MailTo(who) end }
    end
  end
  local back = {}
  for itemID, b in pairs(SendBack()) do
    local have = CM.ItemCount and CM.ItemCount(itemID, false) or 0
    if have > 0 then
      back[b.to] = back[b.to] or {}
      table.insert(back[b.to], { id = itemID, count = math.min(have, b.count or 0) })
    end
  end
  for to, items in pairs(back) do
    Header("Mail back to " .. to, "to sell")
    for _, it in ipairs(items) do
      lines[#lines + 1] = { left = ("%d x %s"):format(it.count, Name(it.id)), itemID = it.id,
        tip = { ("Made for %s. Click: fills in a mail to %s with them. Press Send."):format(to, to) },
        onClick = function() A.MailBack(to) end }
    end
  end
end

function A.Register()
  if SendMail and hooksecurefunc then
    hooksecurefunc("SendMail", function(to)
      if pending and to and pending.to and tostring(to):lower() ~= pending.to:lower() then pending = nil end
    end)
  end
  CM.RegisterEvent("AltCraft", "MAIL_SEND_SUCCESS", function() ns.Safe("Alt crafts mail", A.MailSent) end)
  CM.RegisterEvent("AltCraft", "MAIL_FAILED", function() A.MailFailed() end)
  CM.RegisterEvent("AltCraft", "MAIL_CLOSED", function() pending = nil end)
end
