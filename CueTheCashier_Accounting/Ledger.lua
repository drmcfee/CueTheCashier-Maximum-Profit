-- CueTheCashier: ledger. Records what you buy and sell, so the Ledger window
-- can show your spending, income and profit per item.
--
-- What is recorded, and where it comes from:
--   Bought on the AH  - buys made in CueTheCashier are recorded the moment
--                       Blizzard says they completed (exact price). Buys
--                       made in Blizzard's window come from the "Auction
--                       won" mails when you open the mailbox. A mail for a
--                       buy that is already recorded is not counted again.
--   Sold on the AH    - from the "Auction successful" mails; they hold the
--                       exact money after the cut.
--   Vendor            - at a merchant, by comparing your bags and gold
--                       before and after (sold items, and items bought).
--   Other (0.36)      - money that isn't an item bought or sold: repairs
--                       (gold gone at a merchant with no item), postage
--                       (each mail you send), the auction house cut (from
--                       the sale mails), deposits and gold traded.
--   Deposits (0.65.0)  - paid when an auction goes up ("Deposit", the
--                       auction house's own number when it gives one);
--                       the sale mail pays it back ("Deposit back"). An
--                       expired or cancelled auction keeps it (the line
--                       shows 0, it was already counted when posted).
--                       Auctions posted before 0.65.0 (or elsewhere): on
--                       expiry the lost deposit is estimated as before (5%
--                       of the vendor price per 2 hours), and on a sale the
--                       deposit paid then and paid back now are both
--                       written, so the two cancel out.
--   Mail gold (0.65.0) - gold in any other mail (your characters, outbid
--                       refunds, NPCs) as income, and gold you mail as cost.
-- "Received" on the minimap tooltip (0.65.0) is every copper that came in:
-- sales plus all Other income, so it matches the gold the game says you
-- got. Profit stays sales minus purchases.
-- The ledger never hooks Blizzard's functions: in 0.10.x hooks on the
-- auction house buy functions came just before stack buys got blocked.
-- The ledger is shared by all your characters on the same realm and
-- faction; each line remembers which character did it.
--
-- Saved in CueTheCashierAccountingDB.ledger["<server> - <faction>"] = {
--   bought = { {t, id, name, qty, money, source, char}, ... },
--   sold   = { {t, id, name, qty, money, source, char}, ... },
--   seen   = { ["kind|item|money"] = { {h, t, buyer, count}, ... } } -- mails already counted (0.63.0)
--   mails  = { [signature] = time } -- the same up to 0.62.0; read once, then left to age out
--   removedDoubles = { {list, line}, ... } -- lines 0.63.0 took out as recorded twice
--   doublesRun = 2 -- which run of that clean-up was done
--   other  = { {t, kind, money (+ income, - cost), note, char}, ... }
-- }
-- (Before 0.14.0 this was CueTheCashierDB.ledger; Module.lua moves it once.)
-- Copyright (C) 2026 drmcfee. Licensed under the GNU GPL v3 or later; see LICENSE.
local _, ns = ...
local CM = CueTheCashier
local API = CM.API

local Ledger = {}
ns.Ledger = Ledger

local MAX_LINES = 5000 -- per list; the oldest lines are dropped after that

function Ledger:Data()
  local ledger = ns.db.ledger
  local key = API.GetServerKey()
  local d = ledger[key]
  if not d then
    d = { bought = {}, sold = {}, mails = {} }
    ledger[key] = d
  end
  d.other = d.other or {}
  d.mails = d.mails or {}
  -- 0.63.0: one sale recorded twice up to 0.62.0 is taken out once, and
  -- the mails already counted move to d.seen.
  if not d.seen or (d.doublesRun or 1) < 2 then
    local again = d.seen ~= nil
    local ok, n = CM.Try("Ledger doubles", Ledger.RemoveDoubles, d, again)
    -- Should that fail, every old entry still counts as a mail seen.
    if not d.seen then CM.Try("Ledger old mails", Ledger.KeepOldMails, d) end
    d.seen = d.seen or {}
    d.doublesRun = 2
    if ok and n and n > 0 then
      CM.Print(("Ledger: took out %d line%s that one auction mail had added twice (kept: /cmp ledger restore puts them back).")
        :format(n, n == 1 and "" or "s"))
    end
  end
  if not d.qtyFixed then
    d.qtyFixed = true
    Ledger.FixZeroQty(d)
  end
  return d
end

-- 0.10.10: lines recorded from mails with count 0 (before MailCount).
-- Use the quantity of a sale of the same item, else 1.
function Ledger.FixZeroQty(d)
  for _, list in ipairs({ d.bought, d.sold }) do
    for _, l in ipairs(list) do
      if not l.qty or l.qty <= 0 then
        local guess
        local other = list == d.bought and d.sold or d.bought
        for _, o in ipairs(other) do
          if o.name == l.name and o.qty and o.qty > 0 then guess = o.qty end
        end
        l.qty = guess or 1
      end
    end
  end
end

local function ItemNameOf(id)
  local name = id and C_Item.GetItemInfo(id)
  return name
end

local listeners = {}
function Ledger:OnChange(fn) listeners[#listeners + 1] = fn end

local function Add(list, line)
  line.t = line.t or time()
  line.char = line.char or UnitName("player")
  table.insert(list, line)
  while #list > MAX_LINES do table.remove(list, 1) end
  for _, fn in ipairs(listeners) do pcall(fn) end
end

function Ledger:AddBought(id, name, qty, money, source)
  CM.Debug(("Ledger: bought %d x %s for %d (%s)."):format(qty, tostring(name), money, source))
  -- 0.55.0: the items bought get this price (item tracking).
  if id and API.HoldingsBought then CM.Try("Holdings bought", API.HoldingsBought, id, qty, money) end
  Add(self:Data().bought, { id = id, name = name, qty = qty, money = money, source = source })
end

-- kind: "Repairs", "Postage", "AH cut", "Expired", "Cancelled", "Trade",
-- "Deposit", "Deposit back", "Mail gold" (0.65.0).
-- money: + income, - cost.
function Ledger:AddOther(kind, money, note)
  if not money or money == 0 then return end
  CM.Debug(("Ledger: %s %d (%s)."):format(kind, money, tostring(note)))
  Add(self:Data().other, { kind = kind, money = money, note = note })
end

-- Totals of the other lines: { [kind] = money }, income, costs.
function Ledger:OtherTotals(since)
  local byKind, income, costs = {}, 0, 0
  for _, l in ipairs(self:Data().other) do
    if not since or l.t >= since then
      byKind[l.kind] = (byKind[l.kind] or 0) + l.money
      if l.money > 0 then income = income + l.money else costs = costs - l.money end
    end
  end
  return byKind, income, costs
end

-- cost (0.55.0): what those very items cost you (item tracking), when known.
-- got (0.70.0): how you got them: crafted, bought, looted... or mixed.
function Ledger:AddSold(id, name, qty, money, source, cost, got, costEst)
  CM.Debug(("Ledger: sold %d x %s for %d (%s)%s."):format(qty, tostring(name), money, source,
    cost and (", they cost " .. math.floor(cost + 0.5)) or ""))
  Add(self:Data().sold, { id = id, name = name, qty = qty, money = money, source = source,
    cost = cost and math.floor(cost + 0.5) or nil, got = got, costEst = costEst and true or nil })
end

-- ------------------------------------------------------------------
-- Buys made in CueTheCashier. The buying code says what it is about to buy;
-- the line is added when Blizzard reports the purchase completed
-- (AUCTION_HOUSE_PURCHASE_COMPLETED for one auction,
-- COMMODITY_PURCHASE_SUCCEEDED for a stack). The line waits for its mails
-- (mailLeft) so they aren't counted twice.
-- ------------------------------------------------------------------
local expectAuction, expectStack = {}, nil

function Ledger:ExpectAuction(auctionID, id, name, money)
  if auctionID then expectAuction[auctionID] = { id = id, name = name, qty = 1, money = money } end
end

function Ledger:ExpectStack(id, name, qty, money)
  expectStack = { id = id, name = name, qty = qty, money = money }
end

local function AddExpected(e)
  Ledger:AddBought(e.id, e.name, e.qty, e.money, "AH")
  local d = Ledger:Data()
  local line = d.bought[#d.bought]
  line.mailQty, line.mailMoney = e.qty, e.money
end

function Ledger:PurchaseCompleted(auctionID)
  local e = auctionID and expectAuction[auctionID]
  if e then
    expectAuction[auctionID] = nil
    AddExpected(e)
  end
end

function Ledger:StackSucceeded()
  if expectStack then
    local e = expectStack
    expectStack = nil
    AddExpected(e)
  end
end

function Ledger:StackFailed() expectStack = nil end

-- A "buyer" mail for a buy already recorded: use it up and return true.
-- A stack can come in several mails (one per seller), so the line counts
-- down what it still waits for.
local function SameName(a, b)
  if not (a and b) then return false end
  return a == b or a:sub(1, #b) == b or b:sub(1, #a) == a
end

function Ledger:MatchRecordedBuy(itemName, count, money)
  local d = self:Data()
  local cutoff = time() - 31 * 86400
  for i = #d.bought, 1, -1 do
    local l = d.bought[i]
    if l.t < cutoff then break end
    if l.mailQty and l.mailQty >= count and l.mailMoney >= money and SameName(l.name, itemName) then
      l.mailQty, l.mailMoney = l.mailQty - count, l.mailMoney - money
      if l.mailQty <= 0 or l.mailMoney <= 0 then l.mailQty, l.mailMoney = nil, nil end
      return true
    end
  end
  return false
end

-- ------------------------------------------------------------------
-- Profit (0.70.0): per item, Income (what its sales brought in, after the
-- cut) minus Expenses (what those very units cost you: the reagents if you
-- crafted them, what you paid if you bought them). Items you used up with
-- nothing to sell (a campfire kit, food) are an expense of their own.
-- Units without a tracked cost use the average you paid for that item;
-- items you never bought (farmed) cost nothing.
-- since: only lines at or after this time (nil = all time).
-- who: one character's lines (nil = all characters).
-- ------------------------------------------------------------------
local GOT_LABEL = { crafted = "Crafted", bought = "Bought", looted = "Farmed", mail = "Mail", trade = "Trade",
  unaccounted = "Unknown", unknown = "Unknown", mixed = "Mixed" }

function Ledger:Summary(since, who)
  local d = self:Data()
  local items = {}
  local function In(l) return (not since or l.t >= since) and (not who or l.char == who) end
  -- Mail sales only know the item's name: match them to the ID other lines
  -- have for the same name.
  local idByName = {}
  for _, list in ipairs({ d.bought, d.sold }) do
    for _, l in ipairs(list) do if l.id and l.name then idByName[l.name] = l.id end end
  end
  local function Item(line)
    local k = line.id or idByName[line.name or ""] or line.name or "?"
    local it = items[k]
    if not it then
      it = { id = line.id or idByName[line.name or ""], name = line.name, boughtQty = 0, spent = 0, soldQty = 0,
        received = 0, avgQty = 0, avgSpent = 0, usedQty = 0, usedCost = 0, got = {} }
      items[k] = it
    end
    it.name = it.name or line.name
    return it
  end
  -- Average cost uses every purchase ever made, so selling today what you
  -- bought last week still has its cost.
  for _, l in ipairs(d.bought) do
    local it = Item(l)
    it.avgQty, it.avgSpent = it.avgQty + l.qty, it.avgSpent + l.money
    if In(l) then it.boughtQty, it.spent = it.boughtQty + l.qty, it.spent + l.money end
  end
  for _, l in ipairs(d.sold) do
    if In(l) then
      local it = Item(l)
      it.soldQty, it.received = it.soldQty + l.qty, it.received + l.money
      if l.cost then
        it.trackedQty, it.trackedCost = (it.trackedQty or 0) + l.qty, (it.trackedCost or 0) + l.cost
        if l.costEst then it.costEst = true end
      end
      if l.got then it.got[l.got] = true end
    end
  end
  -- Used up with nothing to sell (Holdings log, 0.70.0 lines with a known
  -- cost; older lines have no est and are left out).
  local H = CM.Holdings
  local log = H and H.Store and H.Store().log or {}
  for _, e in ipairs(log) do
    if e.how == "used or destroyed" and e.est == false and (e.cost or 0) > 0 and In(e) then
      local it = Item({ id = e.item, name = ItemNameOf(e.item) or ("item " .. tostring(e.item)) })
      it.usedQty, it.usedCost = it.usedQty + e.qty, it.usedCost + e.cost
    end
  end
  local list = {}
  local total = { spent = 0, received = 0, income = 0, expenses = 0, profit = 0 }
  for _, it in pairs(items) do
    local avg = it.avgQty > 0 and it.avgSpent / it.avgQty or 0
    -- 0.55.0: sales whose items were tracked use what those items really
    -- cost (crafted ones: their reagents); the rest the average paid.
    local tq = math.min(it.trackedQty or 0, it.soldQty)
    it.cost = math.floor((it.trackedCost or 0) + avg * (it.soldQty - tq) + 0.5)
    it.income = it.received
    it.expenses = it.cost + it.usedCost
    it.profit = it.income - it.expenses
    -- How you got what you sold.
    local srcs = {}
    for g in pairs(it.got) do srcs[#srcs + 1] = g end
    if it.soldQty == 0 and it.usedQty > 0 then it.gotBy = "Used up"
    elseif #srcs == 1 then it.gotBy = GOT_LABEL[srcs[1]] or srcs[1]
    elseif #srcs > 1 then it.gotBy = "Mixed"
    elseif it.avgQty > 0 then it.gotBy = "Bought"
    -- 0.71.0: sales from before 0.70.0 (or never tracked) don't know.
    else it.gotBy = "Not tracked" end
    -- Per item: average price paid (all time) and received (this period).
    it.avgBuy = it.avgQty > 0 and math.floor(avg + 0.5) or nil
    it.avgSell = it.soldQty > 0 and math.floor(it.received / it.soldQty + 0.5) or nil
    it.resale = (it.avgBuy and it.avgSell) and (it.avgSell - it.avgBuy) or nil
    total.spent = total.spent + it.spent
    total.received = total.received + it.received
    if it.soldQty > 0 or it.usedQty > 0 then
      list[#list + 1] = it
      total.income = total.income + it.income
      total.expenses = total.expenses + it.expenses
    end
  end
  -- Earnings: income minus expenses of what you sold or used up, so the
  -- page adds up row by row. (Up to 0.69.0 profit was received - spent.)
  total.profit = total.income - total.expenses
  total.itemProfit = total.profit
  return list, total
end

-- 0.70.0: the crafts you made (Holdings log): newest first.
function Ledger:Crafts(since, who)
  local H = CM.Holdings
  local log = H and H.Store and H.Store().log or {}
  local out = {}
  for i = #log, 1, -1 do
    local e = log[i]
    if e.how == "crafted" and (not since or e.t >= since) and (not who or e.char == who) then
      out[#out + 1] = { t = e.t, id = e.item, name = ItemNameOf(e.item), qty = e.qty, money = e.cost or 0,
        est = e.est, used = e.used, char = e.char }
    end
  end
  return out
end

-- Start of today (local time) and of 7 days ago.
function Ledger:Today()
  local d = date("*t")
  return time({ year = d.year, month = d.month, day = d.day, hour = 0 })
end

-- 0.65.0: all money that came in since then: sales (after the cut) plus
-- every Other line that is income (deposits back, mail gold, trades).
function Ledger:Received(since)
  local _, total = self:Summary(since)
  local _, income = self:OtherTotals(since)
  return total.received + income, total.received, income
end


-- ------------------------------------------------------------------
-- Recording: auction house mails (purchases and sales)
-- ------------------------------------------------------------------
-- A mail has no id. 0.63.0: a mail is known by its kind, its item, its
-- money and the hour it expires (that hour doesn't change while it sits in
-- the mailbox), plus the buyer's name and the count when the game has them.
-- Up to 0.62.0 all of these had to be the same, but the buyer's name (and
-- other invoice values) can come in a moment after the first read, so one
-- mail could look new on the second read and be recorded twice. Now a value
-- that is missing in one read matches any value. Mails that look the same
-- are counted: two of them in the mailbox mean two lines, never more.
--
-- d.seen[key] = { { h = expires hour, t = time recorded, buyer, count }, ... }
local function MailKey(kind, itemName, money)
  return ("%s|%s|%d"):format(kind, itemName or "", money or 0)
end

local function ExpiresHour(daysLeft)
  return math.floor((time() + (daysLeft or 0) * 86400) / 3600)
end

local function Known(v) return v ~= nil and v ~= "" and v ~= 0 end

-- How well a mail fits a remembered one: nil when it can't be that mail,
-- else a cost (hours off, plus one for each value only one of them knows).
local function Fit(s, m)
  local off = math.abs(s.h - m.h)
  if off > 1 then return nil end
  local cost = off * 4
  for _, f in ipairs({ "buyer", "count" }) do
    if Known(s[f]) and Known(m[f]) then
      if s[f] ~= m[f] then return nil end
    elseif Known(s[f]) or Known(m[f]) then
      cost = cost + 1
    end
  end
  return cost
end

-- The invoice's count can be 0 on Forever. Then count what's attached.
-- (Up to 0.62.0 the 10th invoice value was read as the count; it is the
-- minute the money arrives. The count is the 11th.)
local function MailCount(i, count)
  if count and count > 0 then return count end
  local n = 0
  if GetInboxItem then
    for a = 1, (ATTACHMENTS_MAX_RECEIVE or 16) do
      local name, _, _, c = GetInboxItem(i, a)
      if name then n = n + ((c and c > 0) and c or 1) end
    end
  end
  return n > 0 and n or 1
end

-- Matches the mails in the mailbox now (list of { key, h, buyer, count })
-- with the ones already recorded, best fits first; each recorded mail
-- matches one mail at most. Returns the mails not seen before and
-- remembers them.
local scanNo = 0
local function NewMails(d, found)
  local byKey = {}
  for _, m in ipairs(found) do
    byKey[m.key] = byKey[m.key] or {}
    table.insert(byKey[m.key], m)
  end
  local new = {}
  for key, mails in pairs(byKey) do
    local seen = d.seen[key] or {}
    local pairsList = {}
    for mi, m in ipairs(mails) do
      for si, s in ipairs(seen) do
        local cost = Fit(s, m)
        if cost then pairsList[#pairsList + 1] = { cost = cost, mi = mi, si = si } end
      end
    end
    table.sort(pairsList, function(a, b)
      if a.cost ~= b.cost then return a.cost < b.cost end
      if a.mi ~= b.mi then return a.mi < b.mi end
      return a.si < b.si
    end)
    local usedS, usedM = {}, {}
    for _, p in ipairs(pairsList) do
      if not usedS[p.si] and not usedM[p.mi] then
        usedS[p.si], usedM[p.mi] = true, true
        local s, m = seen[p.si], mails[p.mi]
        s.scan = scanNo
        -- What this read knows that the first one didn't.
        if not Known(s.buyer) and Known(m.buyer) then s.buyer = m.buyer end
        if not Known(s.count) and Known(m.count) then s.count = m.count end
      end
    end
    for mi, m in ipairs(mails) do
      if not usedM[mi] then
        seen[#seen + 1] = { h = m.h, t = time(), buyer = Known(m.buyer) and m.buyer or nil,
          count = Known(m.count) and m.count or nil }
        new[#new + 1] = m
      end
    end
    d.seen[key] = seen
  end
  table.sort(new, function(a, b) return a.i < b.i end)
  return new
end

-- What the mail at inbox index i is, for the ledger: an auction invoice
-- (sale or buy), a returned auction (expired or cancelled), or nil.
local function ReadMail(i)
  local invoiceType, itemName, other, bid, _, deposit, consignment, _, _, _, count = GetInboxInvoiceInfo(i)
  if (invoiceType == "seller" or invoiceType == "buyer") and itemName and bid then
    local _, _, _, _, money, _, daysLeft = GetInboxHeaderInfo(i)
    return { i = i, key = MailKey(invoiceType, itemName, bid), h = ExpiresHour(daysLeft),
      kind = invoiceType, itemName = itemName, bid = bid, consignment = consignment,
      count = count, buyer = other, deposit = deposit, money = money }
  elseif API.GetMailKind then
    local kind = API.GetMailKind(i)
    if kind == "expired" or kind == "cancelled" then
      local daysLeft = select(7, GetInboxHeaderInfo(i))
      local name, itemID, _, count = GetInboxItem(i, 1)
      if name then
        return { i = i, key = MailKey(kind, name, 0), h = ExpiresHour(daysLeft),
          kind = kind, name = name, itemID = itemID, count = count, returned = true }
      end
    elseif kind == "other" and not invoiceType then
      -- 0.65.0: gold from your characters, outbid refunds, NPCs.
      local _, _, sender, subject, money, cod, daysLeft = GetInboxHeaderInfo(i)
      if (money or 0) > 0 and (cod or 0) == 0 then
        return { i = i, key = MailKey("gold", sender or subject, money), h = ExpiresHour(daysLeft),
          kind = "gold", money = money, sender = sender, subject = subject, gold = true }
      end
    end
  end
end

-- 0.63.0: a mail being taken or deleted (by anyone: Blizzard's mail
-- window, us or another addon). Its entry in d.seen is marked; the next
-- mailbox read that no longer finds the mail forgets it, so an equal mail
-- that comes later counts as new. If the mail stays (bags full), the mark
-- goes away again after 30 seconds.
function Ledger:MailTaken(i)
  if not (i and GetInboxNumItems and i <= GetInboxNumItems()) then return end
  local m = ReadMail(i)
  local list = m and self:Data().seen[m.key]
  if not list then return end
  local best, bestCost
  for _, s in ipairs(list) do
    local cost = not s.taken and Fit(s, m)
    if cost and (not bestCost or cost < bestCost) then best, bestCost = s, cost end
  end
  if best then best.taken = time() end
end

function Ledger:ScanMail()
  if not (GetInboxNumItems and GetInboxInvoiceInfo) then return end
  local d = self:Data()
  scanNo = scanNo + 1
  local invoices, returned, gold = {}, {}, {}
  for i = 1, GetInboxNumItems() do
    local m = ReadMail(i)
    if m and m.returned then
      returned[#returned + 1] = m
    elseif m and m.gold then
      gold[#gold + 1] = m
    elseif m then
      invoices[#invoices + 1] = m
    end
  end

  for _, m in ipairs(NewMails(d, invoices)) do
    local itemName, bid, consignment = m.itemName, m.bid, m.consignment
    local count = MailCount(m.i, m.count)
    CM.Debug(("Ledger: new %s mail %d: %d x %s, %d, expires hour %d, buyer %s."):format(m.kind, m.i, count,
      itemName, bid, m.h, Known(m.buyer) and "known" or "not known yet"))
    local id = API.FindItemID(itemName)
    if m.kind == "seller" then
      -- 0.55.0: which post it was, and what those very items cost you.
      local pe = API.PostedSold and select(2, CM.Try("Posted sold", API.PostedSold, id, itemName, count, bid, consignment))
      local p = type(pe) == "table" and pe or {}
      self:AddSold(id, itemName, count, bid - (consignment or 0), "AH", p.cost, p.got, p.costEst)
      if API.LotSold then CM.Try("Lot sold", API.LotSold, id, count) end -- 0.46.1
      if consignment and consignment > 0 then
        self:AddOther("AH cut", -consignment, ("%d x %s"):format(count, itemName))
      end
      -- 0.65.0: the deposit comes back with the sale. The invoice says how
      -- much; else it is what the mail holds over the sale's money.
      local back = tonumber(m.deposit) or 0
      if back <= 0 and m.money and m.money > bid - (consignment or 0) then back = m.money - (bid - (consignment or 0)) end
      if back > 0 then
        local what = ("%d x %s"):format(count, itemName)
        if not (type(pe) == "table" and pe.depositLedger) then
          -- paid when it went up, but not written down then
          self:AddOther("Deposit", -back, what .. " (paid when posted)")
        end
        self:AddOther("Deposit back", back, what)
      end
    elseif self:MatchRecordedBuy(itemName, count, bid) then
      CM.Debug(("Ledger: mail for %d x %s already recorded."):format(count, itemName))
    else
      self:AddBought(id, itemName, count, bid, "AH")
    end
  end

  -- Expired and cancelled auctions: the deposit stays with the auction
  -- house. The mail doesn't say how much, so it is estimated.
  for _, m in ipairs(NewMails(d, returned)) do
    local name, itemID, kind = m.name, m.itemID, m.kind
    local n = (m.count and m.count > 0) and m.count or 1
    -- 0.54.0: which post it was (0.65.0: before the line, for its deposit).
    local pe
    if API.PostedReturned then pe = select(2, CM.Try("Posted returned", API.PostedReturned, itemID, name, n, kind)) end
    local line
    if type(pe) == "table" and pe.depositLedger then
      -- 0.65.0: already written down as spent when it was posted.
      line = { kind = kind == "expired" and "Expired" or "Cancelled", money = 0, id = itemID, lost = pe.deposit,
        note = ("%d x %s (deposit paid when posted)"):format(n, name) }
    else
      local deposit = itemID and API.GetAuctionDeposit and API.GetAuctionDeposit(itemID, n) or 0
      line = { kind = kind == "expired" and "Expired" or "Cancelled", money = -deposit, id = itemID,
        note = ("%d x %s (deposit, estimate)"):format(n, name) }
    end
    -- Listed even when the deposit is unknown (0), so you see it expired.
    Add(d.other, line)
    -- 0.46.1: those units are back, one more failed try when expired.
    if API.LotReturned and itemID then CM.Try("Lot returned", API.LotReturned, itemID, n, kind == "expired") end
  end

  -- 0.65.0: gold mails that aren't from the auction house.
  for _, m in ipairs(NewMails(d, gold)) do
    local from = m.sender and m.sender ~= "" and ("from " .. m.sender) or nil
    local note = from and m.subject and m.subject ~= "" and (from .. ": " .. m.subject) or from or m.subject
    self:AddOther("Mail gold", m.money, note)
  end

  CM.Try("Sale rates", Ledger.SaleRates, Ledger)
  -- Forget mails that can no longer be in the mailbox (expired a day ago,
  -- or recorded more than 31 days ago).
  -- Mails marked as taken are forgotten once this read doesn't find them.
  local nowHour, cutoff = math.floor(time() / 3600), time() - 31 * 86400
  for key, list in pairs(d.seen) do
    for k = #list, 1, -1 do
      local s = list[k]
      if s.taken and s.scan ~= scanNo then
        table.remove(list, k)
      elseif s.h < nowHour - 24 or s.t < cutoff then
        table.remove(list, k)
      elseif s.taken and time() - s.taken > 30 then
        s.taken = nil
      end
    end
    if #list == 0 then d.seen[key] = nil end
  end
  for k, t in pairs(d.mails) do if t < cutoff then d.mails[k] = nil end end
end

-- ------------------------------------------------------------------
-- 0.63.0: lines recorded twice from one mail (up to 0.62.0) are taken out
-- once, using the old mail list (d.mails, the last 31 days). Two old
-- entries are one mail read twice when they have the same kind, item,
-- money and expiry hour (one hour off at most), came from two different
-- mailbox reads, and differ only in a value that one read didn't have yet
-- (an empty buyer name, a 0). Two sales to two different named buyers are
-- two real mails and stay. Lines taken out are kept in d.removedDoubles;
-- /cmp ledger restore puts them back.
-- ------------------------------------------------------------------
local function ParseOldSignature(sig, t)
  local p = {}
  for part in (sig .. "|"):gmatch("(.-)|") do p[#p + 1] = part end
  if #p ~= 6 then return nil end
  local kind, h = p[1], tonumber(p[6])
  if not h then return nil end
  if kind == "seller" or kind == "buyer" then
    local bid = tonumber(p[4])
    if not bid then return nil end
    -- kind|item|buyer|money|10th invoice value|hour
    return { kind = kind, item = p[2], buyer = p[3], extra = tonumber(p[5]) or 0, money = bid, h = h, t = t,
      key = MailKey(kind, p[2], bid) }
  elseif kind == "expired" or kind == "cancelled" then
    -- kind|subject|item|0|attachment count|hour
    return { kind = kind, item = p[3], buyer = "", extra = tonumber(p[5]) or 0, money = 0, h = h, t = t,
      key = MailKey(kind, p[3], 0) }
  end
end

local function SoftSame(a, b) return not Known(a) or not Known(b) or a == b end

-- Groups the old entries into real mails. Returns the mails and the
-- entries that were a second read of a mail already recorded.
local function GroupOldMails(mails)
  local sigs = {}
  for sig, t in pairs(mails) do
    local s = type(t) == "number" and ParseOldSignature(sig, t)
    if s then sigs[#sigs + 1] = s end
  end
  table.sort(sigs, function(a, b)
    if a.t ~= b.t then return a.t < b.t end
    if a.key ~= b.key then return a.key < b.key end
    if a.h ~= b.h then return a.h < b.h end
    return a.buyer < b.buyer
  end)
  local groups, real, doubles = {}, {}, {}
  for _, s in ipairs(sigs) do
    local group = groups[s.key] or {}
    groups[s.key] = group
    local joined
    for _, m in ipairs(group) do
      -- (The two reads can be in the same second: the mailbox is read
      -- several times when it opens, and the name came in between.)
      if not joined and math.abs(m.h - s.h) <= 1
          and SoftSame(m.buyer, s.buyer) and SoftSame(m.extra, s.extra) then
        joined = m
      end
    end
    if joined then
      if Known(s.buyer) then joined.buyer = s.buyer end
      if Known(s.extra) then joined.extra = s.extra end
      doubles[#doubles + 1] = s
    else
      local m = { kind = s.kind, key = s.key, h = s.h, firstT = s.t, buyer = s.buyer, extra = s.extra }
      table.insert(group, m)
      real[#real + 1] = m
    end
  end
  return real, doubles
end

-- again (0.63.0 second build): the first build only took out doubles
-- from two different seconds; this run finds the rest. A double already
-- taken out (in d.removedDoubles) is not taken out again, and the mails
-- seen since are kept.
function Ledger.RemoveDoubles(d, again)
  local real, doubles = GroupOldMails(d.mails or {})
  d.removedDoubles = d.removedDoubles or {}
  local removed = 0
  local done = {}
  local function Keep(listName, line)
    if line then
      table.insert(d.removedDoubles, { list = listName, line = line })
      done[line] = true
      removed = removed + 1
    end
    return line
  end
  -- A line already taken out by the first run counts as this double.
  local function TakeLine(list, match)
    local listName = list == d.sold and "sold" or list == d.bought and "bought" or "other"
    for _, r in ipairs(d.removedDoubles) do
      if r.list == listName and not done[r.line] and match(r.line) then
        done[r.line] = true
        return nil, r.line
      end
    end
    for k = #list, 1, -1 do
      if match(list[k]) then return table.remove(list, k) end
    end
  end
  for _, s in ipairs(doubles) do
    if s.kind == "seller" then
      local taken, before = TakeLine(d.sold, function(l)
        return l.source == "AH" and l.t == s.t and l.name == s.item and l.money and l.money <= s.money
          and l.money >= s.money * 0.8
      end)
      local line = Keep("sold", taken) or before
      if line then
        local cut = s.money - line.money
        Keep("other", TakeLine(d.other, function(l)
          return l.kind == "AH cut" and l.t == s.t and l.money == -cut and type(l.note) == "string"
            and l.note:sub(-(#s.item + 3)) == " x " .. s.item
        end))
      end
    elseif s.kind == "buyer" then
      Keep("bought", TakeLine(d.bought, function(l)
        return l.source == "AH" and l.t == s.t and l.name == s.item and l.money == s.money
      end))
    else
      local kind = s.kind == "expired" and "Expired" or "Cancelled"
      Keep("other", TakeLine(d.other, function(l)
        return l.kind == kind and l.t == s.t and type(l.note) == "string"
          and l.note:find(" x " .. s.item .. " (deposit", 1, true) ~= nil
      end))
    end
  end
  if again then
    -- d.seen came from the first run: forget an entry without a buyer when
    -- the same mail is there with its buyer (same item, money, second).
    for _, list in pairs(d.seen or {}) do
      for k = #list, 1, -1 do
        local e = list[k]
        if not Known(e.buyer) then
          for _, o in ipairs(list) do
            if o ~= e and Known(o.buyer) and o.t == e.t and math.abs(o.h - e.h) <= 1 then
              table.remove(list, k)
              break
            end
          end
        end
      end
    end
    return removed
  end
  -- The mails already counted, in the new form (one entry per real mail),
  -- so nothing in the mailbox now is counted again.
  local seen = {}
  for _, m in ipairs(real) do
    seen[m.key] = seen[m.key] or {}
    -- (The old 10th invoice value was not the count; for returned
    -- auctions it was the attachment count.)
    local isReturn = m.kind == "expired" or m.kind == "cancelled"
    table.insert(seen[m.key], { h = m.h, t = m.firstT, buyer = Known(m.buyer) and m.buyer or nil,
      count = isReturn and Known(m.extra) and m.extra or nil })
  end
  d.seen = seen
  return removed
end

-- Fallback: every old entry becomes a mail seen (nothing taken out).
function Ledger.KeepOldMails(d)
  local seen = {}
  for sig, t in pairs(d.mails or {}) do
    local s = type(t) == "number" and ParseOldSignature(sig, t)
    if s then
      seen[s.key] = seen[s.key] or {}
      table.insert(seen[s.key], { h = s.h, t = s.t, buyer = Known(s.buyer) and s.buyer or nil })
    end
  end
  d.seen = seen
end

-- /cmp ledger restore: puts the lines RemoveDoubles took out back.
function Ledger:RestoreDoubles()
  local d = self:Data()
  local list, n = d.removedDoubles or {}, 0
  for _, r in ipairs(list) do
    local into = d[r.list]
    if type(into) == "table" and type(r.line) == "table" then
      table.insert(into, r.line)
      n = n + 1
    end
  end
  for _, name in ipairs({ "sold", "bought", "other" }) do
    table.sort(d[name], function(a, b) return (a.t or 0) < (b.t or 0) end)
  end
  d.removedDoubles = {}
  CM.Print(("Ledger: put back %d line%s."):format(n, n == 1 and "" or "s"))
  for _, fn in ipairs(listeners) do pcall(fn) end
end

-- ------------------------------------------------------------------
-- Recording: at a merchant. Bags and gold are compared after each change:
-- items gone + more gold = sold, items added + less gold = bought.
-- ------------------------------------------------------------------
local atMerchant, lastBags, lastMoney = false, nil, 0
-- 0.54.0: a buy whose gold and items haven't both arrived yet waits a bit
-- (Forever sends them apart, sometimes over a second); BuyMerchantItem
-- tells us a buy is on its way, so a gold drop alone is not a repair.
local waits, lastBuyAt = 0, 0
local MAX_WAITS = 6

-- Every bag the character carries, the reagent bag too (0.54.0: buys that
-- went into the reagent bag were not seen when the client has no
-- NUM_TOTAL_EQUIPPED_BAG_SLOTS).
local function BagCounts()
  local counts, names = {}, {}
  CM.Stacks.ForEachSlot("allbags", function(bag, slot, info)
    if info and info.itemID then
      counts[info.itemID] = (counts[info.itemID] or 0) + (info.stackCount or 1)
      names[info.itemID] = info.hyperlink and info.hyperlink:match("%[(.-)%]")
    end
  end)
  return counts, names
end

function Ledger.BuyClicked()
  lastBuyAt = GetTime and GetTime() or 0
end

local function BuyRecent()
  return GetTime and (GetTime() - lastBuyAt) < 5 or false
end

-- Returns true when it should look again a moment later (half a change).
function Ledger:MerchantChanged()
  if not lastBags then return false end
  local counts, names = BagCounts()
  local money = GetMoney()
  local diff = money - lastMoney
  local gone, added = {}, {}
  for id, n in pairs(lastBags.counts) do
    local now = counts[id] or 0
    if now < n then gone[#gone + 1] = { id = id, qty = n - now, name = lastBags.names[id] } end
  end
  for id, n in pairs(counts) do
    local before = lastBags.counts[id] or 0
    if n > before then added[#added + 1] = { id = id, qty = n - before, name = names[id] } end
  end
  if diff == 0 and #gone == 0 and #added == 0 then return false end
  -- Half a change: items in but no gold yet, or gold gone right after a buy
  -- but no items yet. Wait for the other half (up to about 6 seconds).
  local half = (diff == 0 and #added > 0 and #gone == 0)
    or (diff < 0 and #added == 0 and #gone == 0 and BuyRecent())
  if half and atMerchant and waits < MAX_WAITS then
    waits = waits + 1
    return true
  end
  if half then
    CM.Debug(("Ledger: merchant change left half done (gold %d, %d items in)."):format(diff, #added))
  end
  waits = 0
  if diff > 0 and #gone > 0 then
    -- Sold. One item: the gold change is its exact price; several (Sell
    -- All Junk): each at its vendor price.
    for _, g in ipairs(gone) do
      local money = #gone == 1 and diff or (API.GetVendorSellPrice(g.id) or 0) * g.qty
      self:AddSold(g.id, g.name or ItemNameOf(g.id), g.qty, money, "Vendor")
    end
  elseif diff < 0 and #added > 0 then
    -- Bought. Several items at once (quick clicks): the gold is shared by
    -- their vendor prices (0.54.0; before, those were not recorded).
    local weights, total = {}, 0
    for i, x in ipairs(added) do
      local w = (API.GetVendorBuyPrice and API.GetVendorBuyPrice(x.id) or 0) * x.qty
      weights[i] = w
      total = total + w
    end
    local left = -diff
    for i, x in ipairs(added) do
      local share = i == #added and left
        or math.floor((total > 0 and weights[i] / total or 1 / #added) * -diff + 0.5)
      left = left - share
      self:AddBought(x.id, x.name or ItemNameOf(x.id), x.qty, share, "Vendor")
    end
  elseif diff < 0 and #added == 0 and #gone == 0 then
    -- Gold gone and no item changed: a repair.
    self:AddOther("Repairs", diff, UnitName("npc"))
  end
  lastBags, lastMoney = { counts = counts, names = names }, money
  return false
end

function Ledger.StartMerchant()
  atMerchant, waits = true, 0
  local counts, names = BagCounts()
  lastBags, lastMoney = { counts = counts, names = names }, GetMoney()
end

function Ledger.MerchantClosed()
  -- What is still on its way is counted as it stands.
  waits = MAX_WAITS
  Ledger:MerchantChanged()
  atMerchant = false
end

-- Bags and gold update in separate events: look once both settled.
local pending = false
local function Look()
  pending = false
  local ok, again = pcall(Ledger.MerchantChanged, Ledger)
  if not ok then CM.Debug("Ledger merchant: " .. tostring(again)) return end
  if again and not pending then
    pending = true
    C_Timer.After(1, Look)
  end
end
function Ledger.BagsOrMoneyChanged()
  if not atMerchant or pending then return end
  pending = true
  C_Timer.After(0.3, Look)
end
-- (The events are registered in Module.lua.)

-- ------------------------------------------------------------------
-- Recording: postage and trades
-- ------------------------------------------------------------------
-- What the mail you are sending costs (read when you click Send; Blizzard
-- clears the form after). Counted when the game says it was sent.
local postage
function Ledger.MailSending(recipient)
  local price = GetSendMailPrice and GetSendMailPrice() or 0
  -- 0.65.0: gold put in the mail (not COD, which is asked of them)
  local gold = GetSendMailMoney and GetSendMailMoney() or 0
  postage = { price = price, to = recipient, gold = gold }
end

function Ledger.MailSent()
  if postage and postage.price > 0 then
    Ledger:AddOther("Postage", -postage.price, postage.to and ("to " .. postage.to) or nil)
  end
  if postage and (postage.gold or 0) > 0 then
    Ledger:AddOther("Mail gold", -postage.gold, postage.to and ("to " .. postage.to) or nil)
  end
  postage = nil
end

-- 0.65.0: an auction went up (core Posted.lua): its deposit is spent.
function Ledger.AuctionPosted(e)
  if type(e) ~= "table" or e.depositLedger or not (e.deposit and e.deposit > 0) then return end
  e.depositLedger = true
  Ledger:AddOther("Deposit", -e.deposit, ("%d x %s%s"):format(e.qty or 1, tostring(e.name), e.depositEst and " (estimate)" or ""))
end

function Ledger.MailFailed() postage = nil end

-- Trades: the gold on both sides is read whenever someone accepts, and
-- counted when the game says the trade is complete.
local trade
function Ledger.TradeChanged()
  trade = {
    give = GetPlayerTradeMoney and GetPlayerTradeMoney() or 0,
    get = GetTargetTradeMoney and GetTargetTradeMoney() or 0,
    who = UnitName("npc") or trade and trade.who,
  }
end

function Ledger.TradeShown()
  trade = { give = 0, get = 0, who = UnitName("npc") }
end

function Ledger.InfoMessage(message)
  if not (trade and ERR_TRADE_COMPLETE and message == ERR_TRADE_COMPLETE) then return end
  if trade.get > 0 then Ledger:AddOther("Trade", trade.get, trade.who and ("from " .. trade.who)) end
  if trade.give > 0 then Ledger:AddOther("Trade", -trade.give, trade.who and ("to " .. trade.who)) end
  trade = nil
end

-- ------------------------------------------------------------------
-- Sale numbers (0.37, all servers since 0.43): of your auctions that ran
-- out, the share that sold. Every "Auction successful" mail is one auction
-- sold, every "Auction expired" mail one that didn't. Cancelled auctions
-- don't count (you took them back). Also items sold per day (last 30 days)
-- and the average money per item. Worked out for every server and faction
-- in the ledger and handed to the core (API.SetSaleStats), which keeps
-- them for tooltips, price sources and the region numbers.
-- ------------------------------------------------------------------
local DAY = 86400

-- One ledger's numbers: { t, days, items = { [id] = { sold, expired,
-- sold30, itemsSold, money, depositsLost, expiredSinceSale } } }, and the
-- item count. 0.46.0: depositsLost = deposits lost on expired auctions
-- (copper), expiredSinceSale = expired auctions after the last sale (the
-- "failed posts in a row" for "Vendor it").
function Ledger.SaleStats(d)
  local now = time()
  local idByName = {}
  for _, list in ipairs({ d.bought, d.sold }) do
    for _, l in ipairs(list) do if l.id and l.name then idByName[l.name] = l.id end end
  end
  local items, n = {}, 0
  local function Get(id)
    local c = items[id]
    if not c then c = { 0, 0, 0, 0, 0, 0, 0 }; items[id] = c; n = n + 1 end
    return c
  end
  -- The ledger covers the days since its oldest line (at most 30 count).
  local oldest = now
  for _, list in ipairs({ d.bought or {}, d.sold or {}, d.other or {} }) do
    for _, l in ipairs(list) do if l.t and l.t < oldest then oldest = l.t end end
  end
  local days = math.min(30, math.max(1, math.ceil((now - oldest) / DAY)))
  local lastSale = {}
  for _, l in ipairs(d.sold or {}) do
    local id = l.source == "AH" and (l.id or idByName[l.name or ""])
    if id then
      local c, qty = Get(id), (l.qty and l.qty > 0) and l.qty or 1
      c[1] = c[1] + 1
      if (l.t or 0) > (lastSale[id] or 0) then lastSale[id] = l.t or 0 end
      if (l.t or 0) >= now - 30 * DAY then c[3] = c[3] + qty end
      if (l.money or 0) > 0 then c[4], c[5] = c[4] + qty, c[5] + l.money end
    end
  end
  for _, l in ipairs(d.other or {}) do
    if l.kind == "Expired" then
      local name = l.note and l.note:match("^%d+ x (.-) %(")
      local id = l.id or (name and idByName[name]) or (name and API.FindItemID(name))
      if id then
        local c = Get(id)
        c[2] = c[2] + 1
        if (l.money or 0) < 0 then c[6] = c[6] - l.money
        elseif (l.lost or 0) > 0 then c[6] = c[6] + l.lost end -- 0.65.0
        if (l.t or 0) > (lastSale[id] or 0) then c[7] = c[7] + 1 end
      end
    end
  end
  return { t = now, days = days, items = items }, n
end

-- Works the numbers out for every server and faction in the ledger.
-- Returns how many items on this server have a sale rate.
function Ledger:SaleRates()
  self:Data() -- makes sure this server's ledger exists and is tidy
  local here, rated = API.GetServerKey(), 0
  for key, d in pairs(ns.db.ledger) do
    if type(d) == "table" and type(d.sold) == "table" then
      local stats = Ledger.SaleStats(d)
      if API.SetSaleStats then
        API.SetSaleStats(key, stats)
      elseif key == here and API.SetSaleRate then -- core older than 0.43
        for id, c in pairs(stats.items) do
          if c[1] + c[2] >= 2 then API.SetSaleRate(id, c[1] / (c[1] + c[2]), ("%d of your %d auctions sold"):format(c[1], c[1] + c[2])) end
        end
      end
      if key == here then
        for _, c in pairs(stats.items) do if c[1] + c[2] >= 2 then rated = rated + 1 end end
      end
    end
  end
  return rated
end
