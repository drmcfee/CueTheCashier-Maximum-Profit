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
--              auctionID?, state = "open" | "sold" | "expired" | "cancelled" | "lost",
--              closed?, money? (after the cut) } } }
-- Closed entries are kept 30 days. An open entry with no mail 31 days
-- after its end (the mail would be gone by then) is closed as "lost".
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

local function NameOf(id)
  local name = id and C_Item and C_Item.GetItemNameByID and C_Item.GetItemNameByID(id)
  return name or (id and ("item " .. id)) or "?"
end

function P.Add(itemID, qty, unit, duration)
  if not itemID then return end
  local s = Store()
  local id = s.nextId
  s.nextId = id + 1
  s.list[id] = { id = id, item = itemID, name = NameOf(itemID), qty = math.max(tonumber(qty) or 1, 1),
    unit = tonumber(unit), t = time(), hours = P.HOURS[tonumber(duration) or 1] or 2, state = "open" }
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
  if best then best.auctionID = auctionID end
end

local function Same(e, itemID, name)
  if itemID and e.item == itemID then return true end
  return name and e.name == name or false
end

-- The open entry that fits a mail best: same item; then the same count;
-- then the price closest to money / qty; oldest first.
function P.Match(itemID, name, qty, each)
  local best, bestScore
  for _, e in pairs(Store().list) do
    if e.state == "open" and Same(e, itemID, name) then
      local score = 0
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
      state = "open", from = e.id }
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

-- The posts themselves (Blizzard's window and ours both end in these calls).
if C_AuctionHouse and hooksecurefunc then
  local function ItemOf(loc)
    local ok, id = pcall(C_Item.GetItemID, loc)
    return ok and id or nil
  end
  if C_AuctionHouse.PostItem then
    hooksecurefunc(C_AuctionHouse, "PostItem", function(loc, duration, qty, bid, buyout)
      qty = tonumber(qty) or 1
      local each = buyout and qty > 0 and buyout / qty or (bid and qty > 0 and bid / qty) or nil
      CM.Try("Posted", P.Add, ItemOf(loc), qty, each, duration)
    end)
  end
  if C_AuctionHouse.PostCommodity then
    hooksecurefunc(C_AuctionHouse, "PostCommodity", function(loc, duration, qty, unitPrice)
      CM.Try("Posted", P.Add, ItemOf(loc), qty, unitPrice, duration)
    end)
  end
end
CM.RegisterEvent("Posted", "AUCTION_HOUSE_AUCTION_CREATED", function(_, auctionID) CM.Try("Posted", P.Created, auctionID) end)
CM.RegisterEvent("Posted", "PLAYER_LOGIN", function() CM.Try("Posted", P.Tidy) end)

API.PostedSold = P.Sold         -- (itemID, name, qty, bid, cut) (API minor 22)
API.PostedReturned = P.Returned -- (itemID, name, qty, "expired" | "cancelled") (API minor 22)
API.GetOpenPosts = P.Open       -- (API minor 22)
API.GetPostStats = P.Stats      -- (days) (API minor 22)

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
