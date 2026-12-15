-- CueTheCashier Crafting: what every character owns.
--
-- For the craft list and restocking we need to know where materials are:
-- this character's bags, bank and mailbox, and the same for your other
-- characters on this server and faction. Each character's counts are
-- saved when they change:
--   bags  at login and when bags change,
--   bank  when the bank is open (the game only shows it there),
--   mail  when the mailbox is open (items attached to unread mail too),
--   incoming  auction house buys made in CueTheCashier, counted as "in the
--         mailbox" right away (they arrive by mail) until you open it.
-- Saved per character: chars[key].inv = { bags = {[itemID]=n}, bank = {...},
--   mail = {...}, bagsT, bankT, mailT }.
-- Copyright (C) 2026 drmcfee. Licensed under the GNU GPL v3 or later; see LICENSE.
local _, ns = ...
local CM = CueTheCashier

local I = {}
ns.Inventory = I

local function Inv()
  local c = ns.Char()
  c.inv = c.inv or { bags = {}, bank = {}, mail = {} }
  return c.inv
end

-- 0.62.0: bag and bank lists come from LibBagStacks-1.0 (bags include the
-- reagent bag; the bank is the character bank tabs or the classic bank,
-- its bags and the reagent bank).
function I.ScanBags()
  local inv = Inv()
  inv.bags, inv.bagsT = CM.Stacks.Counts("allbags"), time()
end

function I.ScanBank()
  local counts = CM.Stacks.Counts("bank")
  local inv = Inv()
  inv.bank, inv.bankT = counts, time()
  local n = 0
  for _ in pairs(counts) do n = n + 1 end
  CM.Debug(("Bank read: %d different items."):format(n))
end

function I.ScanMail()
  if not (GetInboxNumItems and GetInboxItem) then return end
  local counts = {}
  local max = ATTACHMENTS_MAX_RECEIVE or 16
  for i = 1, GetInboxNumItems() do
    for a = 1, max do
      local _, itemID, _, count = GetInboxItem(i, a)
      if itemID then counts[itemID] = (counts[itemID] or 0) + (count or 1) end
    end
  end
  local inv = Inv()
  inv.mail, inv.mailT = counts, time()
  inv.incoming = {} -- what was bought is now in the mail counts
end

-- A purchase made in CueTheCashier: on its way to the mailbox.
function I.Bought(itemID, n)
  if not itemID or not n or n <= 0 then return end
  local inv = Inv()
  inv.incoming = inv.incoming or {}
  inv.incoming[itemID] = (inv.incoming[itemID] or 0) + n
  CM.Debug(("Bought %d x %s: counted as in the mailbox."):format(n, ns.Costs.ItemName(itemID)))
  ns.CraftList.Refresh()
end

-- Mail you sent to one of your characters (0.55.0): counted in its
-- mailbox until it opens the mailbox.
function I.SentTo(key, itemID, n)
  local c = key and ns.db.chars[key]
  if not (c and itemID and n and n > 0) then return end
  c.inv = c.inv or { bags = {}, bank = {}, mail = {} }
  c.inv.incoming = c.inv.incoming or {}
  c.inv.incoming[itemID] = (c.inv.incoming[itemID] or 0) + n
end

-- Other characters on this server and faction: { { name, bags, bank, mail }, ... }
local function Alts()
  local _, myKey = ns.Char()
  local server = CM.API.GetServerKey()
  local out = {}
  for key, c in pairs(ns.db.chars) do
    if key ~= myKey and c.inv and key:sub(-#server - 3) == " - " .. server then
      out[#out + 1] = { name = key:sub(1, #key - #server - 3), inv = c.inv }
    end
  end
  table.sort(out, function(a, b) return a.name < b.name end)
  return out
end

-- Where you have an item: { own = bags+bank, bags, bank, mail (incl.
--   bought and on the way), alts = { { name, count }, ... }, altTotal, total }
function I.Where(itemID)
  local inv = Inv()
  local bags = (inv.bags or {})[itemID] or 0
  local bank = (inv.bank or {})[itemID] or 0
  -- The game knows bags and bags + bank even away from the bank.
  if C_Item and C_Item.GetItemCount then
    -- Not what you wear or your equipped bags (CM.ItemCount).
    local ok1, b = true, CM.ItemCount(itemID, false)
    local ok2, all = true, CM.ItemCount(itemID, true)
    if ok1 and b then bags = b end
    if ok2 and all then bank = math.max(0, all - bags) end
  end
  local own = bags + bank
  local mail = ((inv.mail or {})[itemID] or 0) + ((inv.incoming or {})[itemID] or 0)
  local auctions = (inv.auctions or {})[itemID] or 0
  local alts, altTotal = {}, 0
  for _, alt in ipairs(Alts()) do
    local i = alt.inv
    -- 0.56.0: what you mailed them counts until they open the mailbox.
    local n = ((i.bags or {})[itemID] or 0) + ((i.bank or {})[itemID] or 0) + ((i.mail or {})[itemID] or 0)
      + ((i.incoming or {})[itemID] or 0) + ((i.auctions or {})[itemID] or 0)
    if n > 0 then
      alts[#alts + 1] = { name = alt.name, count = n }
      altTotal = altTotal + n
    end
  end
  return { own = own, bags = bags, bank = bank, mail = mail, auctions = auctions, alts = alts, altTotal = altTotal,
    total = own + mail + auctions + altTotal }
end

-- Mailbox open: takes the first attachment of this item.
function I.TakeFromMail(itemID, want)
  if not (InboxFrame and InboxFrame:IsVisible() or (MailFrame and MailFrame:IsShown())) then
    CM.Print("Open your mailbox to take it.")
    return
  end
  -- 0.62.0: takes as many attachments as the Task List needs (want), one
  -- at a time (LibBagStacks-1.0); mails with cash on delivery are skipped.
  local takes = CM.Stacks.InboxPlan({ { id = itemID, count = want or 1 } }, function() return 0 end)
  if #takes > 0 then
    CM.Stacks.TakeFromInbox(takes, function(_, why)
      if why == "full" then CM.Print("|cffff4040Bags are full:|r free a bag slot and click again.") end
    end)
    return true
  end
  CM.Print("No mail with " .. ns.Costs.ItemName(itemID) .. " found.")
end

-- Bank open: moves what the Task List needs to your bags. 0.62.0 (a tester
-- needed 4 Wool Cloth and got the whole stack of 15): a stack of exactly
-- that many, else whole stacks while they fit, then one split into a free
-- bag slot (LibBagStacks-1.0 does the careful part).
function I.TakeFromBank(itemID, want)
  if not I.bankOpen then
    CM.Print("Open your bank to take it.")
    return
  end
  local S = CM.Stacks
  local name = ns.Costs.ItemName(itemID)
  local stacks = S.Stacks(itemID, "bank")
  if #stacks == 0 then
    CM.Print("No " .. name .. " found in the bank.")
    return
  end
  if not want or want <= 0 then want = stacks[1].count end
  S.Move(itemID, want, "bank", "bags", function(moved, short, why)
    if why == "full" then
      CM.Print(("|cffff4040Bags are full:|r take %d %s from the bank by hand."):format(short, name))
    elseif short > 0 and moved < want then
      CM.Log(("Bank take: %d of %d %s moved (%s)."):format(moved, want, name, tostring(why)))
    end
  end)
  return true
end

-- Your own auctions still up (not sold), read whenever the AH lists them.
function I.ScanAuctions()
  if not (C_AuctionHouse and C_AuctionHouse.GetNumOwnedAuctions) then return end
  local counts = {}
  for i = 1, C_AuctionHouse.GetNumOwnedAuctions() or 0 do
    local a = C_AuctionHouse.GetOwnedAuctionInfo(i)
    local sold = a and Enum.AuctionStatus and a.status == Enum.AuctionStatus.Sold
    if a and a.itemKey and a.itemKey.itemID and not sold then
      counts[a.itemKey.itemID] = (counts[a.itemKey.itemID] or 0) + (a.quantity or 1)
    end
  end
  Inv().auctions = counts
end

function I.Register(module)
  module:RegisterEvent("OWNED_AUCTIONS_UPDATED", function() ns.Debounce("Read auctions", 0.3, function()
    I.ScanAuctions()
    ns.CraftList.Refresh()
  end) end)
  module:RegisterEvent("BAG_UPDATE_DELAYED", function()
    ns.Debounce("Read bags", 0.5, function()
      I.ScanBags()
      if I.bankOpen then I.ScanBank() end
      ns.CraftList.Refresh()
    end)
  end)
  module:RegisterEvent("BANKFRAME_OPENED", function()
    I.bankOpen = true
    ns.Debounce("Read bank", 0.3, I.ScanBank)
  end)
  module:RegisterEvent("BANKFRAME_CLOSED", function() I.bankOpen = false end)
  module:RegisterEvent("PLAYERBANKSLOTS_CHANGED", function()
    if I.bankOpen then ns.Debounce("Read bank", 0.3, I.ScanBank) end
  end)
  module:RegisterEvent("MAIL_INBOX_UPDATE", function() ns.Debounce("Read mail", 0.3, function()
    I.ScanMail()
    ns.CraftList.Refresh()
  end) end)
  -- Purchases made in CueTheCashier (Shopping, Buy, Vendor, Snipe tabs).
  local stack, singles = nil, {}
  module:RegisterMessage("CM_STACK_PURCHASE_CONFIRMING", function(_, _, itemID, _, quantity)
    stack = { itemID = itemID, quantity = quantity }
  end)
  module:RegisterEvent("COMMODITY_PURCHASE_SUCCEEDED", function()
    if stack then I.Bought(stack.itemID, stack.quantity) end
    stack = nil
  end)
  module:RegisterEvent("COMMODITY_PURCHASE_FAILED", function() stack = nil end)
  module:RegisterMessage("CM_BUYOUT_PLACED", function(_, _, auctionID, itemID)
    if auctionID then singles[auctionID] = itemID end
  end)
  module:RegisterEvent("AUCTION_HOUSE_PURCHASE_COMPLETED", function(_, _, auctionID)
    local id = auctionID and singles[auctionID]
    if id then
      singles[auctionID] = nil
      I.Bought(id, 1)
    end
  end)
  ns.Safe("Read bags", I.ScanBags)
end
