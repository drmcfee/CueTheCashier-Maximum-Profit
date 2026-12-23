-- CueTheCashier: the wallet (0.70.0). Every change in a character's gold
-- becomes one line, like a bank statement: when, which character, how
-- much, and what it was. The Ledger's Transactions page shows them with a
-- running balance, so it always ends at the gold you really have.
--
-- How a line gets its label: the gold change is written down the moment
-- it happens, as "Other gold". A moment later (LABEL_DELAY) it is labelled
-- from what was going on:
--   hints - something told us what the next change will be: a mail whose
--     money you took (its sender, or the auction it paid for), a mail you
--     sent (postage and gold), a quest reward, looted coins, a repair, a
--     flight, training, an auction buy or deposit. A hint may name the
--     exact amount, a budget the change fits in, or only the sign (+/-).
--   places - which window was open: merchant, mailbox, auction house,
--     trade, loot, flight map, trainer.
-- Anything nobody recognises stays "Other gold", so the balance is always
-- right and at worst a line asks for a better label.
--
-- Gold between your own characters is "Own gold": it shows on both sides
-- (out on the sender, in on the one who takes it), and in a total of all
-- characters the two cancel out.
--
-- Kinds: W.AddKind(name, { own = true | start = true }). A module may add
-- its own kinds and hints (W.Hint).
--
-- Saved (new table; nothing old is touched):
--   CueTheCashierDB.wallet["<server key>"] = {
--     lines = { { t, char, money (+ in, - out), kind, note, t2 (last merged) }, ... },
--     last = { [char] = copper the last time we looked },
--     base = { [char] = sum of the lines dropped when the list got too long } }
-- Copyright (C) 2026 drmcfee. Licensed under the GNU GPL v3 or later; see LICENSE.
local _, CM = ...

local W = {}
CM.Wallet = W

local MAX_LINES = 10000
local LABEL_DELAY = 1.5
-- Small changes of the same kind close together become one line.
local MERGE = { ["Looted"] = 300, ["Sold to vendor"] = 15, ["Bought from vendor"] = 15, ["AH deposit"] = 30,
  ["Postage"] = 30 }

-- ------------------------------------------------------------------
-- Kinds
-- ------------------------------------------------------------------
local kinds = {}
function W.AddKind(name, opts) kinds[name] = opts or {} end
function W.Kind(name) return kinds[name] or {} end
for _, k in ipairs({ "AH sale", "AH buy", "AH deposit", "Auction house", "Mail gold", "Postage", "Sold to vendor",
  "Bought from vendor", "Repairs", "Quest reward", "Looted", "Trade", "Flight", "Training", "While away",
  "Other gold" }) do
  W.AddKind(k)
end
W.AddKind("Opening balance", { start = true })
W.AddKind("Own gold", { own = true })

-- ------------------------------------------------------------------
-- Saved data
-- ------------------------------------------------------------------
local function Store()
  CueTheCashierDB.wallet = type(CueTheCashierDB.wallet) == "table" and CueTheCashierDB.wallet or {}
  local key = CM:GetAuctionKey()
  local s = CueTheCashierDB.wallet[key]
  if type(s) ~= "table" then
    s = {}
    CueTheCashierDB.wallet[key] = s
  end
  for _, f in ipairs({ "lines", "last", "base" }) do
    if type(s[f]) ~= "table" then s[f] = {} end
  end
  return s
end
W.Store = Store

local function Me() return UnitName("player") or "?" end
local function Now() return GetTime and GetTime() or 0 end

local listeners = {}
function W.OnChange(fn) listeners[#listeners + 1] = fn end
local function Changed() for _, fn in ipairs(listeners) do pcall(fn) end end

local function Add(s, line)
  s.lines[#s.lines + 1] = line
  while #s.lines > MAX_LINES do
    local old = table.remove(s.lines, 1)
    s.base[old.char or "?"] = (s.base[old.char or "?"] or 0) + (old.money or 0)
  end
end

-- ------------------------------------------------------------------
-- Your own characters (on this server and faction): the names the Gold
-- tab knows. Names are compared by their first word (surnames, realms).
-- ------------------------------------------------------------------
local function FirstWord(n)
  local w = type(n) == "string" and n:match("^[^%s%-]+")
  return w and w:lower() or nil
end

function W.IsMine(name)
  local w = FirstWord(name)
  if not w then return false end
  local key = CM:GetAuctionKey()
  for _, src in ipairs({ CueTheCashierDB.gold and CueTheCashierDB.gold[key],
    CueTheCashierDB.goldHistory and CueTheCashierDB.goldHistory[key], Store().last }) do
    if type(src) == "table" then
      for n in pairs(src) do if FirstWord(n) == w then return true end end
    end
  end
  return false
end

-- ------------------------------------------------------------------
-- Hints and places
-- ------------------------------------------------------------------
local hints = {}

-- opts: amount = exact copper (+ in, - out; a change that fits inside it
-- also counts, for money that arrives in parts), sign = 1 or -1,
-- before = seconds back it still counts for (default 3), wait = seconds
-- ahead (default 10).
function W.Hint(kind, note, opts)
  opts = opts or {}
  local now = Now()
  hints[#hints + 1] = { kind = kind, note = note, amount = opts.amount, left = opts.amount, sign = opts.sign,
    from = now - (opts.before or 3), to = now + (opts.wait or 10) }
end

local places = {}   -- [name] = true while open, or the time it stops counting
local placeInfo = {} -- npc / trade partner names

local function Open(name, info)
  return function()
    places[name] = true
    if info then placeInfo[name] = UnitName("npc") end
  end
end
local function Close(name)
  return function() places[name] = Now() + 3 end
end

local function Snapshot()
  local snap, now = {}, Now()
  for name, v in pairs(places) do
    if v == true or (type(v) == "number" and now <= v) then snap[name] = placeInfo[name] or true end
  end
  return snap
end

local function Sign(n) return n > 0 and 1 or -1 end

local function FromHint(line, g)
  -- 1. the exact amount
  for i, h in ipairs(hints) do
    if h.amount and h.left == h.amount and h.amount == line.money and g >= h.from and g <= h.to then
      table.remove(hints, i)
      return h.kind, h.note
    end
  end
  -- 2. only the sign, close in time (loot, repair, flight, deposit)
  for i, h in ipairs(hints) do
    if not h.amount and (not h.sign or h.sign == Sign(line.money)) and g >= h.from and g <= h.to then
      table.remove(hints, i)
      return h.kind, h.note
    end
  end
  -- 3. part of a known amount (money that comes in parts)
  for i, h in ipairs(hints) do
    if h.amount and h.left ~= 0 and Sign(h.left) == Sign(line.money) and math.abs(line.money) <= math.abs(h.left)
      and g >= h.from and g <= h.to then
      h.left = h.left - line.money
      if h.left == 0 then table.remove(hints, i) end
      return h.kind, h.note
    end
  end
end

local function FromPlace(line, snap)
  local plus = line.money > 0
  if snap.trade then
    local who = type(snap.trade) == "string" and snap.trade or nil
    return "Trade", who and ((plus and "from " or "to ") .. who)
  end
  if snap.loot and plus then return "Looted" end
  if snap.merchant then
    return plus and "Sold to vendor" or "Bought from vendor", type(snap.merchant) == "string" and snap.merchant or nil
  end
  if snap.mail then return plus and "Mail gold" or "Postage" end
  if snap.ah then return plus and "Auction house" or "AH buy" end
  if snap.taxi and not plus then return "Flight" end
  if snap.trainer and not plus then return "Training" end
  return "Other gold"
end

-- ------------------------------------------------------------------
-- Recording
-- ------------------------------------------------------------------
local pending = {}
local ready = false

local function TryMerge(s, line)
  local window = MERGE[line.kind]
  local n = #s.lines
  if not window or s.lines[n] ~= line or n < 2 then return end
  local prev = s.lines[n - 1]
  if prev.char == line.char and prev.kind == line.kind and prev.note == line.note
    and Sign(prev.money) == Sign(line.money) and line.t - (prev.t2 or prev.t) <= window then
    prev.money = prev.money + line.money
    prev.t2 = line.t
    s.lines[n] = nil
  end
end

local function LabelPending()
  if #pending == 0 then return end
  local s, now = Store(), Now()
  local keep = {}
  for _, p in ipairs(pending) do
    if now - p.g >= LABEL_DELAY - 0.01 then
      local kind, note = FromHint(p.line, p.g)
      if not kind then kind, note = FromPlace(p.line, p.snap) end
      p.line.kind, p.line.note = kind, note
      TryMerge(s, p.line)
    else
      keep[#keep + 1] = p
    end
  end
  pending = keep
  -- Old hints nobody used are dropped.
  for i = #hints, 1, -1 do if hints[i].to < now - 5 then table.remove(hints, i) end end
  Changed()
  if #pending > 0 then C_Timer.After(LABEL_DELAY, LabelPending) end
end
W.LabelPending = LabelPending

-- First look after login: a character seen for the first time starts with
-- its opening balance; gold that changed while CueTheCashier wasn't
-- running (or the game closed before saving) is one "While away" line.
function W.Init()
  if ready or not (CueTheCashierDB and GetMoney) then return end
  ready = true
  local s, me, money = Store(), Me(), GetMoney()
  local last = s.last[me]
  if last == nil then
    if money ~= 0 then Add(s, { t = time(), char = me, money = money, kind = "Opening balance", note = "first seen" }) end
  elseif last ~= money then
    Add(s, { t = time(), char = me, money = money - last, kind = "While away",
      note = "changed while CueTheCashier wasn't running" })
  end
  s.last[me] = money
  Changed()
end

function W.MoneyChanged()
  if not ready then W.Init() return end
  local s, me, money = Store(), Me(), GetMoney()
  local last = s.last[me] or money
  local diff = money - last
  s.last[me] = money
  if diff == 0 then return end
  local line = { t = time(), char = me, money = diff, kind = "Other gold" }
  Add(s, line)
  pending[#pending + 1] = { line = line, g = Now(), snap = Snapshot() }
  C_Timer.After(LABEL_DELAY, LabelPending)
  Changed()
end

-- ------------------------------------------------------------------
-- Reading
-- ------------------------------------------------------------------
-- Characters with lines (or a balance) on this server and faction.
function W.Characters()
  local list = {}
  for name in pairs(Store().last) do list[#list + 1] = name end
  table.sort(list)
  return list
end

-- Lines from `since` on (nil = all), for one character (who) or all.
-- Each comes with the balance after it. Also returns the balance before
-- the first line shown and the balance now.
function W.Lines(since, who)
  local s = Store()
  local total = 0
  for c, b in pairs(s.base) do if not who or c == who then total = total + b end end
  local out, start = {}, nil
  for _, l in ipairs(s.lines) do
    if not who or l.char == who then
      if since and (l.t2 or l.t) < since then
        total = total + (l.money or 0)
      else
        if not start then start = total end
        total = total + (l.money or 0)
        out[#out + 1] = { t = l.t, t2 = l.t2, char = l.char, kind = l.kind, note = l.note, money = l.money,
          balance = total }
      end
    end
  end
  return out, start or total, total
end

-- How much the gold changed from `since` on (opening balances left out):
-- change, in, out (out as a positive number). For all characters, gold
-- between your own characters is left out of in and out (it cancels).
function W.Change(since, who)
  local change, gotIn, gotOut = 0, 0, 0
  for _, l in ipairs(Store().lines) do
    if (not who or l.char == who) and (not since or (l.t2 or l.t) >= since) and not W.Kind(l.kind).start then
      change = change + l.money
      if not (W.Kind(l.kind).own and not who) then
        if l.money > 0 then gotIn = gotIn + l.money else gotOut = gotOut - l.money end
      end
    end
  end
  return change, gotIn, gotOut
end

-- ------------------------------------------------------------------
-- Events
-- ------------------------------------------------------------------
CM.RegisterEvent("Wallet", "PLAYER_LOGIN", function()
  -- Gold is sure to be there a moment after login.
  C_Timer.After(2, function() CM.Try("Wallet", W.Init) end)
end)
CM.RegisterEvent("Wallet", "PLAYER_MONEY", function() CM.Try("Wallet", W.MoneyChanged) end)

for _, p in ipairs({
  { "merchant", "MERCHANT_SHOW", "MERCHANT_CLOSED", true },
  { "mail", "MAIL_SHOW", "MAIL_CLOSED" },
  { "ah", "AUCTION_HOUSE_SHOW", "AUCTION_HOUSE_CLOSED" },
  { "trade", "TRADE_SHOW", "TRADE_CLOSED", true },
  { "loot", "LOOT_OPENED", "LOOT_CLOSED" },
  { "taxi", "TAXIMAP_OPENED", "TAXIMAP_CLOSED" },
  { "trainer", "TRAINER_SHOW", "TRAINER_CLOSED" },
}) do
  CM.RegisterEvent("Wallet", p[2], Open(p[1], p[4]))
  CM.RegisterEvent("Wallet", p[3], Close(p[1]))
end

CM.RegisterEvent("Wallet", "QUEST_TURNED_IN", function(_, questID, _, money)
  if not (money and money > 0) then return end
  local title
  if C_QuestLog and C_QuestLog.GetTitleForQuestID then
    local ok, t = pcall(C_QuestLog.GetTitleForQuestID, questID)
    if ok then title = t end
  end
  W.Hint("Quest reward", title, { amount = money, wait = 5 })
end)
CM.RegisterEvent("Wallet", "CHAT_MSG_MONEY", function()
  W.Hint("Looted", nil, { sign = 1, before = 2, wait = 2 })
end)

-- Auction house (messages from the core and the Auctioning module).
CM.RegisterMessage("Wallet", "CM_BUYOUT_PLACED", function(_, _, _, name, copper)
  if copper and copper > 0 then W.Hint("AH buy", name and ("1 x " .. name), { amount = -copper, wait = 60 }) end
end)
CM.RegisterMessage("Wallet", "CM_STACK_PURCHASE_CONFIRMING", function(_, _, name, qty, copper)
  if copper and copper > 0 then
    W.Hint("AH buy", name and (("%d x %s"):format(qty or 1, name)), { amount = -copper, wait = 60 })
  end
end)
CM.RegisterMessage("Wallet", "CM_AUCTION_POSTED", function(_, e)
  if type(e) == "table" then
    W.Hint("AH deposit", e.name and ("%d x %s"):format(e.qty or 1, tostring(e.name)), { sign = -1, before = 5, wait = 5 })
  end
end)

-- Mail you take money from: who sent it, or which auction it paid for.
local function MailHint(i)
  if not (i and GetInboxHeaderInfo) then return end
  local _, _, sender, subject, money = GetInboxHeaderInfo(i)
  if not (money and money > 0) then return end
  local kind, note = "Mail gold", nil
  local invoiceType, itemName, count
  if GetInboxInvoiceInfo then
    local r = { GetInboxInvoiceInfo(i) }
    invoiceType, itemName, count = r[1], r[2], r[11]
  end
  if invoiceType == "seller" then
    kind = "AH sale"
    note = itemName and (((tonumber(count) or 0) > 0 and (count .. " x ") or "") .. itemName)
  elseif sender and W.IsMine(sender) then
    kind, note = "Own gold", "from " .. sender
  else
    note = sender and ("from " .. sender) or subject
  end
  W.Hint(kind, note, { amount = money, before = 1, wait = 15 })
end
W.MailHint = MailHint

-- A mail you send: its postage and the gold in it.
function W.MailSending(to)
  local price = GetSendMailPrice and GetSendMailPrice() or 0
  local gold = GetSendMailMoney and GetSendMailMoney() or 0
  if price + gold <= 0 then return end
  local name = to and tostring(to):match("^(%S+)")
  local kind = gold > 0 and (W.IsMine(name) and "Own gold" or "Mail gold") or "Postage"
  local note = name and ("to " .. name) or nil
  if gold > 0 and price > 0 then note = (note or "") .. " (postage " .. CM.FormatMoney(price) .. ")" end
  W.Hint(kind, note, { amount = -(price + gold), before = 1, wait = 30 })
end

if hooksecurefunc then
  for _, fn in ipairs({ "TakeInboxMoney", "AutoLootMailItem" }) do
    if _G[fn] then hooksecurefunc(fn, function(i) CM.Try("Wallet mail", MailHint, i) end) end
  end
  if SendMail then
    hooksecurefunc("SendMail", function(to) CM.Try("Wallet mail", W.MailSending, to) end)
  end
  if RepairAllItems then
    hooksecurefunc("RepairAllItems", function() W.Hint("Repairs", UnitName("npc"), { sign = -1, before = 1, wait = 5 }) end)
  end
  if TakeTaxiNode then
    hooksecurefunc("TakeTaxiNode", function() W.Hint("Flight", nil, { sign = -1, before = 1, wait = 5 }) end)
  end
  if BuyTrainerService then
    hooksecurefunc("BuyTrainerService", function() W.Hint("Training", nil, { sign = -1, before = 1, wait = 5 }) end)
  end
end
