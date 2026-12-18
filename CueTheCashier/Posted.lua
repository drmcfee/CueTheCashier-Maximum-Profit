-- CueTheCashier: every auction you post, tracked until its mail closes it
-- (0.54.0).
--
-- Each post gets a saved entry with its own number: item, name, how many,
-- the price, when and for how long. Mail closes it: a sale mail closes the
-- open entry that fits it best (same item, then the same count, then the
-- same price, oldest first) as sold; an expired or cancelled mail closes
-- it as returned. An entry past its time with no mail yet stays open
-- ("waiting for mail") until its mail comes, so no auction just vanishes.
-- The Ledger still writes the sale itself (from the mail, as before); the
-- entries say which post it was and how long it took to sell.
--
-- Saved (new table, nothing old is touched):
--   CueTheCashierDB.posted["<server key>"] = { nextId = n, list = {
--     [id] = { id, item, name, qty, unit (copper each), t (posted), hours,
--              auctionID?, state = "open" | "sold" | "expired" | "cancelled" | "lost" | "gone",
--              closed?, money? (after the cut) } } }
-- Closed entries are kept 30 days. An open entry with no mail 31 days
-- after its end (the mail would be gone by then) is closed as "lost".
-- 0.65.0: deposit (copper paid to post it), depositEst (true when only
-- estimated), depositLedger (the Ledger wrote it down as spent).
-- 0.63.0: "gone" = past its time, but no expired mail came for it (sold
-- and its sale mail missed, or dismissed); a sale mail can still close it.
-- Copyright (C) 2026 drmcfee. Licensed under the GNU GPL v3 or later; see LICENSE.
local _, CM = ...
local API = CM.API

local P = {}
CM.Posted = P

P.HOURS = { 2, 8, 24 } -- duration 1, 2, 3 on Forever (AH fees, 0.48.0)
local KEEP = 30 * 86400
local MAIL_DAYS = 31 * 86400

local function Store()
  CueTheCashierDB.posted = type(CueTheCashierDB.posted) == "table" and CueTheCashierDB.posted or {}
  local key = CM:GetAuctionKey()
  local s = CueTheCashierDB.posted[key]
  if type(s) ~= "table" then
    s = { nextId = 1, list = {} }
    CueTheCashierDB.posted[key] = s
  end
  s.list = type(s.list) == "table" and s.list or {}
  s.nextId = tonumber(s.nextId) or 1
  return s
end

-- 0.62.0: which character posted it (first name; the store is per server).
local function Me() return (UnitName and UnitName("player")) or "?" end

local function NameOf(id)
  local name = id and C_Item and C_Item.GetItemNameByID and C_Item.GetItemNameByID(id)
  return name or (id and ("item " .. id)) or "?"
end

function P.Add(itemID, qty, unit, duration, deposit, depositEst)
  if not itemID then return end
  local s = Store()
  local id = s.nextId
  s.nextId = id + 1
  s.list[id] = { id = id, item = itemID, name = NameOf(itemID), qty = math.max(tonumber(qty) or 1, 1),
    unit = tonumber(unit), t = time(), hours = P.HOURS[tonumber(duration) or 1] or 2, state = "open",
    char = Me(), deposit = tonumber(deposit), depositEst = depositEst or nil }
  CM.Debug(("Posted #%d: %d x %s at %s each."):format(id, s.list[id].qty, s.list[id].name, tostring(unit)))
  if CM.Holdings then CM.Holdings.Posting(itemID, s.list[id].qty) end -- 0.55.0
  return id
end

-- The auction house says a post went up: the oldest open entry without
-- one gets its auction ID.
function P.Created(auctionID)
  if not auctionID then return end
  local best
  for _, e in pairs(Store().list) do
    if e.state == "open" and not e.auctionID and (not best or e.id < best.id) then best = e end
  end
  if best then
    best.auctionID = auctionID
    -- 0.65.0: the post went up, so its deposit is paid (the Ledger listens).
    if best.deposit and best.deposit > 0 then CM.SendMessage("CM_AUCTION_POSTED", best) end
  end
end

local function Same(e, itemID, name)
  if itemID and e.item == itemID then return true end
  return name and e.name == name or false
end

-- The open entry that fits a mail best: same item; then the same count;
-- then the price closest to money / qty; oldest first. 0.63.0: an entry
-- closed as "gone" still fits, after every open one.
function P.Match(itemID, name, qty, each)
  local best, bestScore
  for _, e in pairs(Store().list) do
    if (e.state == "open" or e.state == "gone") and Same(e, itemID, name) then
      local score = e.state == "gone" and 10000 or 0
      if qty and e.qty ~= qty then score = score + 1000 end
      if each and e.unit and e.unit > 0 then
        score = score + math.min(math.abs(each - e.unit) / e.unit, 1) * 100
      end
      if not bestScore or score < bestScore or (score == bestScore and e.id < best.id) then
        best, bestScore = e, score
      end
    end
  end
  return best
end

local function Close(e, state, money)
  e.state, e.closed, e.money = state, time(), money
  CM.Debug(("Posted #%d (%d x %s): %s."):format(e.id, e.qty, e.name, state))
end

-- A sale mail: qty sold for bid (before the cut). Returns the entry closed.
function P.Sold(itemID, name, qty, bid, cut)
  local e = P.Match(itemID, name, qty, bid and qty and qty > 0 and bid / qty or nil)
  if not e then
    CM.Debug(("Posted: sale of %s x %s has no post of ours (posted elsewhere or before 0.54.0)."):format(tostring(qty), tostring(name)))
    return nil
  end
  if qty and qty < e.qty then
    -- Part of a stack sold (commodities): the rest stays out.
    e.qty = e.qty - qty
    local s = Store()
    local part = { id = s.nextId, item = e.item, name = e.name, qty = qty, unit = e.unit, t = e.t, hours = e.hours,
      state = "open", from = e.id, char = e.char, depositLedger = e.depositLedger }
    s.nextId = s.nextId + 1
    s.list[part.id] = part
    e = part
  end
  Close(e, "sold", bid and (bid - (cut or 0)))
  -- 0.55.0: what the sold items cost you (their own numbers).
  if CM.Holdings then e.cost, e.costEst = CM.Holdings.Sold(e.item, e.qty) end
  return e
end

-- An expired or cancelled mail.
function P.Returned(itemID, name, qty, kind)
  local e = P.Match(itemID, name, qty, nil)
  if e then
    Close(e, kind == "cancelled" and "cancelled" or "expired")
    if CM.Holdings then CM.Holdings.Returned(e.item, e.qty) end -- 0.55.0
  end
  return e
end

-- Open entries: { entry, ... } oldest first; overdue = past their time.
function P.Open()
  local out, now = {}, time()
  for _, e in pairs(Store().list) do
    if e.state == "open" then
      e.overdue = now > e.t + (e.hours or 2) * 3600
      out[#out + 1] = e
    end
  end
  table.sort(out, function(a, b) return a.id < b.id end)
  return out
end

function P.Tidy()
  local now = time()
  for id, e in pairs(Store().list) do
    if type(e) ~= "table" then
      Store().list[id] = nil
    elseif e.state ~= "open" and (e.closed or 0) < now - KEEP then
      Store().list[id] = nil
    elseif e.state == "open" and e.t + (e.hours or 2) * 3600 + MAIL_DAYS < now then
      Close(e, "lost")
    elseif e.state == "open" and not e.char and e.t + (e.hours or 2) * 3600 < now then
      -- 0.63.0: posts from before 0.62.0 don't know who posted them, so no
      -- mailbox can ever settle them (they stayed as "A character: mail
      -- coming"). Their mail, if any, still shows when its character opens
      -- a mailbox.
      Close(e, "gone")
    end
  end
end

-- Sold and returned in the last `days` days: { sold, expired, cancelled, lost, hoursToSell (average) }.
function P.Stats(days)
  local since = time() - (days or 30) * 86400
  local r = { sold = 0, expired = 0, cancelled = 0, lost = 0 }
  local hours, n = 0, 0
  for _, e in pairs(Store().list) do
    if e.state ~= "open" and (e.closed or 0) >= since then
      r[e.state] = (r[e.state] or 0) + 1
      if e.state == "sold" then hours, n = hours + (e.closed - e.t) / 3600, n + 1 end
    end
  end
  r.hoursToSell = n > 0 and hours / n or nil
  return r
end

-- ------------------------------------------------------------------
-- 0.62.0 (a tester's wish): expired auctions per character, for the Task
-- List. Two kinds: items back in a character's mailbox (read when that
-- character opens the mailbox: s.mail[char] = { t, items = { [id] = n } }),
-- and auctions past their time whose mail nobody has seen yet (open posts,
-- overdue). Posts from before 0.62.0 have no character: "?".
-- ------------------------------------------------------------------
local function IsExpiredMail(i) return API.GetMailKind and API.GetMailKind(i) == "expired" end

-- How long after its end an expired auction's mail may take to arrive.
local MAIL_GRACE = 15 * 60

function P.ReadExpiredMail()
  if not (GetInboxNumItems and GetInboxItem) then return end
  local shown, total = GetInboxNumItems()
  local items = {}
  for i = 1, shown do
    if IsExpiredMail(i) then
      for a = 1, (ATTACHMENTS_MAX_RECEIVE or 16) do
        local _, id, _, n = GetInboxItem(i, a)
        if id then items[id] = (items[id] or 0) + (n or 1) end
      end
    end
  end
  local s = Store()
  -- Our own posts whose expired mail is here are no longer "mail coming"
  -- (the Ledger closes them when it reads the mail; it may not be loaded).
  local left = {}
  for id, n in pairs(items) do left[id] = n end
  -- 0.63.0: the whole inbox is in view (not over the 50 shown), so an
  -- auction of ours that ended a while ago and has no expired mail here
  -- won't get one: it sold (or its mail was taken). It leaves "mail
  -- coming" (closed as "gone"; a late sale mail still closes it as sold).
  local whole = MailFrame and MailFrame:IsShown() and (total or shown) <= shown
  local now, changed = time(), false
  for _, e in ipairs(P.Open()) do
    if e.overdue and e.char == Me() then
      if (left[e.item] or 0) >= e.qty then
        if not e.mailSeen then e.mailSeen, changed = true, true end
        left[e.item] = left[e.item] - e.qty
      elseif whole and now > e.t + (e.hours or 2) * 3600 + MAIL_GRACE then
        -- seen in the mail before and now taken: it came back
        Close(e, e.mailSeen and "expired" or "gone")
        if e.mailSeen and CM.Holdings then CM.Holdings.Returned(e.item, e.qty) end
        changed = true
      end
    end
  end
  s.mail = type(s.mail) == "table" and s.mail or {}
  local before = s.mail[Me()]
  s.mail[Me()] = next(items) and { t = time(), items = items } or nil
  if changed or before or s.mail[Me()] then CM.SendMessage("CM_EXPIRED_CHANGED") end
end

-- 0.63.0 (a tester's wish): take rows off the Task List's Expired
-- auctions. char/id given: that row; nothing given: all of them. "due"
-- posts close as "gone"; "mail" rows are forgotten until that character
-- next opens a mailbox (the mail itself is not touched).
function P.Dismiss(char, id, where)
  local s, n = Store(), 0
  if where ~= "mail" then
    for _, e in ipairs(P.Open()) do
      if e.overdue and not e.mailSeen and (not char or (e.char or "?") == char) and (not id or e.item == id) then
        Close(e, "gone")
        n = n + 1
      end
    end
  end
  if where ~= "due" and type(s.mail) == "table" then
    for c, m in pairs(s.mail) do
      if not char or c == char then
        if not id then
          s.mail[c] = nil
          n = n + 1
        elseif type(m) == "table" and type(m.items) == "table" and m.items[id] then
          m.items[id] = nil
          n = n + 1
          if not next(m.items) then s.mail[c] = nil end
        end
      end
    end
  end
  if n > 0 then CM.SendMessage("CM_EXPIRED_CHANGED") end
  return n
end

-- { { char, mine, items = { { id, name, n, where = "mail" | "due" } } } },
-- your own character first, then by name.
function P.Expired()
  local s, by, list = Store(), {}, {}
  local function Add(char, id, n, where)
    local c = by[char]
    if not c then
      c = { char = char, mine = char == Me(), items = {} }
      by[char] = c
      list[#list + 1] = c
    end
    for _, it in ipairs(c.items) do
      if it.id == id and it.where == where then it.n = it.n + n; return end
    end
    c.items[#c.items + 1] = { id = id, name = NameOf(id), n = n, where = where }
  end
  for char, m in pairs(type(s.mail) == "table" and s.mail or {}) do
    for id, n in pairs(type(m) == "table" and m.items or {}) do Add(char, id, n, "mail") end
  end
  for _, e in ipairs(P.Open()) do
    -- mailSeen: its mail was in the mailbox (listed above, or taken).
    if e.overdue and not e.mailSeen then Add(e.char or "?", e.item, e.qty, "due") end
  end
  table.sort(list, function(a, b)
    if a.mine ~= b.mine then return a.mine end
    return a.char < b.char
  end)
  for _, c in ipairs(list) do table.sort(c.items, function(a, b) return a.name < b.name end) end
  return list
end

-- At the mailbox: takes every item out of the expired-auction mails.
function P.TakeExpired()
  if not (MailFrame and MailFrame:IsShown()) then
    CM.Print("Open a mailbox on this character to take the expired items.")
    return
  end
  local takes = {}
  for i = 1, GetInboxNumItems() do
    if IsExpiredMail(i) then
      for a = 1, (ATTACHMENTS_MAX_RECEIVE or 16) do
        local _, id, _, n = GetInboxItem(i, a)
        if id then takes[#takes + 1] = { id = id, n = n or 1, filter = IsExpiredMail } end
      end
    end
  end
  if #takes == 0 then
    P.ReadExpiredMail()
    CM.Print("No expired auctions in this mailbox.")
    return
  end
  if CM.Stacks.FreeCount("allbags") < 1 then
    CM.Print("|cffff4040Bags are full:|r free a bag slot to take the expired items.")
    return
  end
  CM.Print(("Taking %d expired items out of the mailbox..."):format(#takes))
  CM.Stacks.TakeFromInbox(takes, function(taken, why)
    P.ReadExpiredMail()
    if why == "full" then CM.Print(("|cffff4040Bags are full:|r took %d, the rest stay in the mail."):format(taken)) end
  end)
end

-- The posts themselves (Blizzard's window and ours both end in these calls).
if C_AuctionHouse and hooksecurefunc then
  local function ItemOf(loc)
    local ok, id = pcall(C_Item.GetItemID, loc)
    return ok and id or nil
  end
  -- 0.65.0: the deposit for this post, from the auction house when it
  -- tells, else our estimate (second value true).
  local function DepositOf(fn, what, duration, qty, itemID)
    if fn then
      local ok, c = pcall(fn, what, duration, qty)
      if ok and tonumber(c) and c > 0 then return c, false end
    end
    local est = itemID and API.GetAuctionDeposit and API.GetAuctionDeposit(itemID, qty, duration)
    if est and est > 0 then return est, true end
  end
  if C_AuctionHouse.PostItem then
    hooksecurefunc(C_AuctionHouse, "PostItem", function(loc, duration, qty, bid, buyout)
      qty = tonumber(qty) or 1
      local each = buyout and qty > 0 and buyout / qty or (bid and qty > 0 and bid / qty) or nil
      local id = ItemOf(loc)
      local dep, est = DepositOf(C_AuctionHouse.CalculateItemDeposit, loc, duration, qty, id)
      CM.Try("Posted", P.Add, id, qty, each, duration, dep, est)
    end)
  end
  if C_AuctionHouse.PostCommodity then
    hooksecurefunc(C_AuctionHouse, "PostCommodity", function(loc, duration, qty, unitPrice)
      local id = ItemOf(loc)
      local dep, est = DepositOf(C_AuctionHouse.CalculateCommodityDeposit, id, duration, qty, id)
      CM.Try("Posted", P.Add, id, qty, unitPrice, duration, dep, est)
    end)
  end
end
CM.RegisterEvent("Posted", "AUCTION_HOUSE_AUCTION_CREATED", function(_, auctionID) CM.Try("Posted", P.Created, auctionID) end)
CM.RegisterEvent("Posted", "PLAYER_LOGIN", function() CM.Try("Posted", P.Tidy) end)
CM.RegisterEvent("Posted", "MAIL_INBOX_UPDATE", function()
  if P.readSoon then return end
  P.readSoon = true
  C_Timer.After(0.5, function() P.readSoon = nil; CM.Try("Expired mail", P.ReadExpiredMail) end)
end)

API.PostedSold = P.Sold         -- (itemID, name, qty, bid, cut) (API minor 22)
API.PostedReturned = P.Returned -- (itemID, name, qty, "expired" | "cancelled") (API minor 22)
API.GetOpenPosts = P.Open       -- (API minor 22)
API.GetPostStats = P.Stats      -- (days) (API minor 22)
API.GetExpiredAuctions = P.Expired -- per character (API minor 24)
API.TakeExpiredAuctions = P.TakeExpired -- at the mailbox (API minor 24)
API.DismissExpiredAuctions = P.Dismiss -- ([char, itemID, "mail" | "due"]) (API minor 25)

-- Commands.lua loads later: the command is added at login.
local function Command()
  local open = P.Open()
  local overdue = 0
  for _, e in ipairs(open) do if e.overdue then overdue = overdue + 1 end end
  local st = P.Stats(30)
  CM.Print(("Your auctions: %d still out (%d past their time, waiting for mail). Last 30 days: %d sold, %d expired, %d cancelled%s.")
    :format(#open, overdue, st.sold, st.expired, st.cancelled,
      st.hoursToSell and (", sold after %.1f hours on average"):format(st.hoursToSell) or ""))
  for i, e in ipairs(open) do
    if i > 10 then CM.Print(("  ... and %d more."):format(#open - 10)) break end
    CM.Print(("  #%d %d x %s%s"):format(e.id, e.qty, e.name, e.overdue and " (waiting for mail)" or ""))
  end
end

CM.RegisterEvent("Posted command", "PLAYER_LOGIN", function()
  if CM.RegisterCommand then CM.RegisterCommand("posted", CM, Command, "/cmp posted") end
end)
