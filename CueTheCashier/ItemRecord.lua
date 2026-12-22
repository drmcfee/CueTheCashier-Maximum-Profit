-- CueTheCashier: one record per item (0.69.0).
--
-- Build things once: every per-item decision lives on one record in the
-- item tracker (Holdings.lua), and one core function decides it. Modules
-- add their own rules to that function; the vendor button, the Post Scan,
-- the Task List and the commands only read the answer. Every later shared
-- piece (counts, prices, failed tries, ...) goes on the same record.
--
-- 0.69.0 holds the vendor fields:
--   to_vendor     true when this character's Sell to Vendor button sells it
--                 with a plain click (default false)
--   vendor_n      how many it sells
--   vendor_why    "bought to vendor" (bought on the auction house to sell
--                 to a vendor) or "vendor flip" (a craft a vendor pays about
--                 as much for as the auction house)
--   pending       bought, not seen in the mailbox yet
-- and, for the whole server,
--   disenchant_on the enchanter (character key) that gets the units
--                 "Vendor it" hits when disenchanting pays more; nil when
--                 the vendor wins.
-- "Vendor it" itself is worked out when asked (it hangs on prices and
-- failed tries, which change), and comes back from R.Decide as vendor_why
-- "Vendor it"; it is sold with Shift-click, as before.
--
-- Saved: CueTheCashierDB.holdings["<server key>"].items[itemID] = {
--   chars = { [name] = { to_vendor, vendor_n, vendor_why, pending } },
--   disenchant_on, disenchant_name }
-- Each character's old vendor list (CueTheCashierDB.toVendor["Name - <server
-- key>"].items) is copied in once (holdings[...].copied[name] = true) and
-- never wiped (it stays as it was on the day of the copy).
--
-- Rules: R.AddRule{ name, at = "repost" | "price", order, fn(itemID, ctx, res) }.
--   "repost": asked by the Post Scan and the Sell to Vendor button for units
--             that may have failed too often. ctx = { max = units that may go }.
--   "price":  asked by the Post Scan at the price it would post.
--             ctx = { price, n = units it would post }.
-- res = { item, to_vendor, n, vendor_why, text, vendor_it, rule, disenchant_on, de }.
-- Copyright (C) 2026 drmcfee. Licensed under the GNU GPL v3 or later; see LICENSE.
local _, CM = ...

local R = {}
CM.ItemRecord = R

local WHY_BOUGHT, WHY_FLIP = "bought to vendor", "vendor flip"
R.WHY_BOUGHT, R.WHY_FLIP = WHY_BOUGHT, WHY_FLIP

local function Me() return UnitName("player") or "?" end
local function Store() return CM.Holdings.Store() end

-- ------------------------------------------------------------------
-- Copying the old vendor list in (once per character, never wiped)
-- ------------------------------------------------------------------
local function CopyOld(s, name)
  if s.copied[name] then return end
  local old = type(CueTheCashierDB.toVendor) == "table" and CueTheCashierDB.toVendor[name .. " - " .. CM:GetAuctionKey()]
  local n = 0
  if type(old) == "table" and type(old.items) == "table" then
    for id, e in pairs(old.items) do
      id = tonumber(id)
      local count = type(e) == "table" and tonumber(e.n) or 0
      if id and count > 0 then
        local rec = s.items[id] or { chars = {} }
        rec.chars = type(rec.chars) == "table" and rec.chars or {}
        s.items[id] = rec
        local m = rec.chars[name]
        -- Something already on the new record wins over the old copy.
        if not (type(m) == "table" and (tonumber(m.vendor_n) or 0) > 0) then
          rec.chars[name] = { to_vendor = true, vendor_n = count, pending = tonumber(e.pending) or 0,
            vendor_why = e.flip and WHY_FLIP or WHY_BOUGHT }
          n = n + 1
        end
      end
    end
  end
  s.copied[name] = true
  if n > 0 then CM.Log(("Item records: copied %d items from the old vendor list of %s (the old list is kept)."):format(n, name)) end
end

-- ------------------------------------------------------------------
-- Reading
-- ------------------------------------------------------------------
local function Items()
  local s = Store()
  CopyOld(s, Me())
  return s.items
end

-- The record of an item, or nil (reading never makes one).
function R.Peek(itemID)
  local rec = Items()[tonumber(itemID)]
  return type(rec) == "table" and rec or nil
end

function R.Get(itemID)
  itemID = tonumber(itemID)
  local items = Items()
  local rec = items[itemID]
  if type(rec) ~= "table" then
    rec = {}
    items[itemID] = rec
  end
  rec.chars = type(rec.chars) == "table" and rec.chars or {}
  return rec
end

-- This character's part of an item's record; nil when there is none and
-- create is not set.
function R.Mine(itemID, create)
  local rec = create and R.Get(itemID) or R.Peek(itemID)
  if not rec then return nil end
  rec.chars = type(rec.chars) == "table" and rec.chars or {}
  local m = rec.chars[Me()]
  if type(m) ~= "table" then
    if not create then return nil end
    m = { to_vendor = false, vendor_n = 0, pending = 0 }
    rec.chars[Me()] = m
  end
  return m
end

-- Calls fn(itemID, mine) for every item this character's button sells.
function R.EachToVendor(fn)
  local me = Me()
  local list = {}
  for id, rec in pairs(Items()) do
    local m = type(rec) == "table" and type(rec.chars) == "table" and rec.chars[me]
    if type(m) == "table" and m.to_vendor and (tonumber(m.vendor_n) or 0) > 0 then list[#list + 1] = id end
  end
  for _, id in ipairs(list) do fn(id, Items()[id].chars[me]) end
end

function R.AnyToVendor()
  local any = false
  R.EachToVendor(function() any = true end)
  return any
end

-- ------------------------------------------------------------------
-- Writing the vendor fields: the only place that changes them
-- ------------------------------------------------------------------
-- Drops empty parts so the saved file stays small.
local function Tidy(itemID)
  local items = Items()
  local rec = items[itemID]
  if type(rec) ~= "table" then return end
  local m = rec.chars and rec.chars[Me()]
  if type(m) == "table" and (tonumber(m.vendor_n) or 0) <= 0 then
    m.to_vendor, m.vendor_n, m.vendor_why, m.pending = false, 0, nil, 0
    rec.chars[Me()] = nil
  end
  if not next(rec.chars or {}) and not rec.disenchant_on then items[itemID] = nil end
end

-- change = { add = n, pending = n } (bought), { atLeast = n, why = WHY_FLIP }
-- (vendor flip), { minus = n } (sold), { most = n } (you have no more than
-- that), { pending0 = true } (the mailbox was read).
function R.SetVendor(itemID, change)
  itemID = tonumber(itemID)
  if not itemID then return end
  local m = R.Mine(itemID, true)
  local n = tonumber(m.vendor_n) or 0
  if change.add then
    if n <= 0 then m.vendor_why = nil end
    n = n + change.add
    m.pending = (tonumber(m.pending) or 0) + (change.pending or 0)
    m.vendor_why = m.vendor_why or change.why or WHY_BOUGHT
  end
  if change.atLeast then
    if n <= 0 then m.pending = 0 end
    if change.atLeast > n then n = change.atLeast end
    m.vendor_why = change.why or m.vendor_why
  end
  if change.minus then n = n - change.minus end
  if change.most then n = math.min(n, change.most) end
  if change.pending0 then m.pending = 0 end
  m.vendor_n = n
  m.to_vendor = n > 0
  Tidy(itemID)
  return n
end

function R.ClearToVendor()
  local ids = {}
  R.EachToVendor(function(id) ids[#ids + 1] = id end)
  for _, id in ipairs(ids) do R.SetVendor(id, { most = 0 }) end
end

-- ------------------------------------------------------------------
-- The decider
-- ------------------------------------------------------------------
R.rules = {}

function R.AddRule(rule)
  for i = #R.rules, 1, -1 do
    if R.rules[i].name == rule.name then table.remove(R.rules, i) end
  end
  R.rules[#R.rules + 1] = rule
  table.sort(R.rules, function(a, b) return (a.order or 50) < (b.order or 50) end)
end

-- Asks every rule of one kind, in order, and writes the answer on the
-- item's record. Returns res (see the top of this file).
function R.Decide(itemID, at, ctx)
  ctx = ctx or {}
  local res = { item = itemID, to_vendor = false, n = 0 }
  for _, rule in ipairs(R.rules) do
    if rule.at == at then
      local ok, err = pcall(rule.fn, itemID, ctx, res)
      if not ok then CM.Log(("%s ERROR: %s"):format(rule.name or "Item rule", tostring(err))) end
      if res.stop then break end
    end
  end
  if at == "repost" and res.vendor_it and res.n > 0 then
    local rec = (res.disenchant_on or R.Peek(itemID)) and R.Get(itemID)
    if rec then
      rec.disenchant_on = res.disenchant_on
      rec.disenchant_name = res.disenchant_on and res.de and res.de.name or nil
      Tidy(itemID)
    end
  elseif at == "price" and res.vendor_why == WHY_FLIP and res.n > 0 then
    local m = R.Mine(itemID)
    local was = m and tonumber(m.vendor_n) or 0
    R.SetVendor(itemID, { atLeast = res.n, why = WHY_FLIP })
    if res.n > was then
      CM.Debug(("To vendor: %s is a vendor flip (%d)."):format((C_Item.GetItemInfo(itemID)) or ("item " .. itemID), res.n))
    end
    CM.SendMessage("CM_VENDOR_LIST_CHANGED")
  end
  return res
end

-- Things the record asks a module for, worked out when asked:
-- R.Provide("disenchant_waiting", fn(itemID) -> units this character still
-- has to disenchant).
local providers = {}
function R.Provide(what, fn) providers[what] = fn end

function R.Ask(what, itemID, default)
  local fn = providers[what]
  if not fn then return default end
  local ok, v = pcall(fn, itemID)
  if not ok then CM.Log(("Item record %s ERROR: %s"):format(what, tostring(v))) return default end
  if v == nil then return default end
  return v
end

-- One line for /cmp holdings and /cmp tovendor.
function R.Describe(itemID)
  local rec = R.Peek(itemID)
  local m = R.Mine(itemID)
  local parts = { ("to_vendor %s"):format(tostring(m and m.to_vendor or false)) }
  if m and (m.vendor_n or 0) > 0 then
    parts[#parts + 1] = ("vendor_n %d"):format(m.vendor_n)
    parts[#parts + 1] = ("vendor_why %s"):format(tostring(m.vendor_why))
    if (m.pending or 0) > 0 then parts[#parts + 1] = ("pending %d"):format(m.pending) end
  end
  if rec and rec.disenchant_on then parts[#parts + 1] = ("disenchant_on %s"):format(tostring(rec.disenchant_name or rec.disenchant_on)) end
  local waiting = R.Ask("disenchant_waiting", itemID, 0)
  if waiting > 0 then parts[#parts + 1] = ("%d to disenchant here"):format(waiting) end
  return table.concat(parts, ", ")
end
