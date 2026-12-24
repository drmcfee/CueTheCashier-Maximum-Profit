-- CueTheCashier: every item you own, with our own number (0.55.0).
--
-- The game gives items an item ID, but no ID per copy you own. So we make
-- one: every item that comes in (bought, looted, crafted, from mail) gets
-- a number of its own, like a row in a database, and keeps it while it
-- moves between bags, bank, mail to your alts and the auction house, until
-- it leaves (sold, sold to a vendor, used in a craft, destroyed). When
-- some leave, the oldest go first. Alike items that came in together are
-- stored as one range (#1001-#1020, same source and cost), split when
-- some of them go another way, so the saved file stays small.
--
-- Why: an item knows what it really cost. A crafted item costs what its
-- reagents cost (the very ones used, at what you paid), so the Ledger's
-- Profit shows what a sale really made.
--
-- How we know what happened: bags and bank are counted after each change
-- (bags + bank together, so moving to the bank changes nothing). What is
-- going on at that moment says why:
--   at a merchant: in = bought, out = sold to the vendor
--   at the mailbox: in = from mail (your alts' mail, returned auctions,
--     auction buys), out = mailed (to your alt: the numbers travel along)
--   posting: out = on the auction house (a sale mail closes them)
--   crafting: out = used, in = crafted (cost = the used ones' cost)
--   anything else: in = looted, out = used or destroyed
-- At login what doesn't add up (changed while the addon wasn't running)
-- is booked as "unaccounted for". We don't own the input; this is the
-- best we can do with what the game tells us.
--
-- Saved (new table, nothing old is touched):
--   CueTheCashierDB.holdings["<server key>"] = {
--     nextId, chars = { [name] = { [itemID] = { row, ... } } },
--     ah = { [itemID] = { row, ... } }, transit = { [name] = { [itemID] = { row, ... } } },
--     back = { [name] = { [itemID] = { row, ... } } } (auctions on their way back),
--     costs = { [itemID] = { { qty, each, t }, ... } } (bought, waiting for the items),
--     log = { last 1000: { item, qty, how, cost, t, char, est (0.70.0: cost partly guessed),
--             used = { { item, qty, cost }, ... } (0.70.0, on "crafted": the reagents) } },
--     items = { [itemID] = the item's record (ItemRecord.lua, 0.69.0) },
--     copied = { [name] = true once that character's old vendor list was copied in } }
--   row = { a, b (first and last number), src, each (copper, may be nil), est, t }
-- Copyright (C) 2026 drmcfee. Licensed under the GNU GPL v3 or later; see LICENSE.
local _, CM = ...
local API = CM.API

local H = {}
CM.Holdings = H

local LOG_MAX = 1000
local COST_DAYS = 31 * 86400

-- ------------------------------------------------------------------
-- Saved data
-- ------------------------------------------------------------------
local function Store()
  CueTheCashierDB.holdings = type(CueTheCashierDB.holdings) == "table" and CueTheCashierDB.holdings or {}
  local key = CM:GetAuctionKey()
  local s = CueTheCashierDB.holdings[key]
  if type(s) ~= "table" then
    s = {}
    CueTheCashierDB.holdings[key] = s
  end
  s.nextId = tonumber(s.nextId) or 1
  for _, f in ipairs({ "chars", "ah", "transit", "back", "costs", "log", "items", "copied" }) do
    if type(s[f]) ~= "table" then s[f] = {} end
  end
  return s
end
H.Store = Store

local function Me() return UnitName("player") or "?" end

local function Rows(t, itemID)
  t[itemID] = t[itemID] or {}
  return t[itemID]
end

local function Mine(name)
  local s = Store()
  local n = name or Me()
  s.chars[n] = s.chars[n] or {}
  return s.chars[n]
end

local function Size(r) return r.b - r.a + 1 end

local function Count(rows)
  local n = 0
  for _, r in ipairs(rows or {}) do n = n + Size(r) end
  return n
end
H.Count = Count

-- New numbers: one range.
local function NewRow(qty, src, each, est)
  local s = Store()
  local r = { a = s.nextId, b = s.nextId + qty - 1, src = src, each = each, est = est or nil, t = time() }
  s.nextId = s.nextId + qty
  return r
end

-- Takes qty off the front of a list of ranges (oldest first): returns the
-- taken ranges (split where needed) and how many were missing.
local function Take(rows, qty)
  local taken = {}
  while qty > 0 and rows[1] do
    local r = rows[1]
    local n = Size(r)
    if n <= qty then
      table.remove(rows, 1)
      taken[#taken + 1] = r
      qty = qty - n
    else
      local part = { a = r.a, b = r.a + qty - 1, src = r.src, each = r.each, est = r.est, t = r.t }
      r.a = r.a + qty
      taken[#taken + 1] = part
      qty = 0
    end
  end
  return taken, qty
end

-- Appends ranges, joining a range to the last one when they are alike.
local function Put(rows, list)
  for _, r in ipairs(list) do
    local last = rows[#rows]
    if last and last.b + 1 == r.a and last.src == r.src and last.each == r.each and last.est == r.est then
      last.b = r.b
    else
      rows[#rows + 1] = r
    end
  end
end

local function Value(itemID)
  return API.GetPrice(itemID, "auction.market") or API.GetPrice(itemID, "vendor.buy")
    or API.GetPrice(itemID, "auction.min")
end

-- Total cost of ranges: known costs, else today's value (marked estimate).
local function CostOf(itemID, list)
  local sum, est = 0, false
  for _, r in ipairs(list) do
    local each = r.each
    if not each then each, est = Value(itemID), true end
    if r.est then est = true end
    sum = sum + (each or 0) * Size(r)
  end
  return sum, est
end
H.CostOf = CostOf

-- 0.70.0: also which character and whether the cost is partly guessed
-- (est), for the Ledger's Crafts and Profit pages.
local function Log(itemID, qty, how, cost, est, used)
  local log = Store().log
  local e = { item = itemID, qty = qty, how = how, cost = cost and math.floor(cost + 0.5), t = time(),
    char = UnitName("player"), est = est and true or false, used = used }
  log[#log + 1] = e
  while #log > LOG_MAX do table.remove(log, 1) end
  return e
end

-- Where ranges came from: one source ("crafted", "bought", "looted"...)
-- or "mixed".
local function SourceOf(list)
  local src
  for _, r in ipairs(list) do
    if src and r.src ~= src then return "mixed" end
    src = r.src
  end
  return src
end

-- ------------------------------------------------------------------
-- What is going on right now
-- ------------------------------------------------------------------
local ctx = { merchant = false, mail = false, ah = false, trade = false }
local craftUntil, craftCost = 0, nil
local posting = {}   -- [itemID] = units being posted
local mailTo = nil   -- name the open mail goes to

local function Now() return GetTime and GetTime() or 0 end

-- ------------------------------------------------------------------
-- In and out
-- ------------------------------------------------------------------
-- Cost of bought items that arrive later (AH buys by mail) or earlier.
local function TakeCost(itemID, qty)
  local list = Store().costs[itemID]
  if not list or #list == 0 then return nil end
  local first = list[1]
  local each = first.each
  first.qty = first.qty - qty
  if first.qty <= 0 then table.remove(list, 1) end
  if #list == 0 then Store().costs[itemID] = nil end
  return each
end

local function In(itemID, qty)
  local mine = Rows(Mine(), itemID)
  local s = Store()
  if ctx.mail then
    -- Your alt's mail first, then auctions coming back, then auction buys.
    local from = s.transit[Me()] and s.transit[Me()][itemID]
    if from and #from > 0 then
      local taken, left = Take(from, qty)
      Put(mine, taken)
      qty = left
    end
    local back = s.back[Me()] and s.back[Me()][itemID]
    if qty > 0 and back and #back > 0 then
      local taken, left = Take(back, qty)
      Put(mine, taken)
      qty = left
    end
    if qty > 0 then
      local each = TakeCost(itemID, qty)
      Put(mine, { NewRow(qty, each and "bought" or "mail", each) })
    end
    return
  end
  if Now() < craftUntil and craftCost then
    -- Crafted: the reagents used carry their cost over.
    craftCost.made[itemID] = (craftCost.made[itemID] or 0) + qty
    craftCost.rows[#craftCost.rows + 1] = { item = itemID, qty = qty }
    return
  end
  if ctx.merchant or ctx.ah then
    Put(mine, { NewRow(qty, "bought", TakeCost(itemID, qty)) })
    return
  end
  Put(mine, { NewRow(qty, ctx.trade and "trade" or "looted") })
end

local function Out(itemID, qty)
  local mine = Rows(Mine(), itemID)
  local s = Store()
  local taken, missing = Take(mine, qty)
  if missing > 0 then
    -- More left than we had numbers for: those had none yet.
    taken[#taken + 1] = NewRow(missing, "unknown", nil, true)
  end
  if (posting[itemID] or 0) > 0 then
    posting[itemID] = math.max(0, posting[itemID] - qty)
    Put(Rows(s.ah, itemID), taken)
    return
  end
  local function MyChar(name)
    local g = type(CueTheCashierDB.gold) == "table" and CueTheCashierDB.gold[CM:GetAuctionKey()]
    return type(g) == "table" and g[name] ~= nil
  end
  if ctx.mail and mailTo and not MyChar(mailTo) then
    local cost, est = CostOf(itemID, taken)
    Log(itemID, qty, "mailed to " .. mailTo, cost, est)
    return
  end
  if ctx.mail and mailTo then
    s.transit[mailTo] = s.transit[mailTo] or {}
    Put(Rows(s.transit[mailTo], itemID), taken)
    return
  end
  if Now() < craftUntil and craftCost then
    local cost, est = CostOf(itemID, taken)
    craftCost.cost = craftCost.cost + cost
    craftCost.est = craftCost.est or est
    Log(itemID, qty, "used in a craft", cost, est)
    craftCost.used = craftCost.used or {}
    craftCost.used[#craftCost.used + 1] = { item = itemID, qty = qty, cost = math.floor(cost + 0.5), est = est or nil }
    return
  end
  local how = ctx.merchant and "sold to a vendor" or ctx.trade and "traded" or "used or destroyed"
  local cost, est = CostOf(itemID, taken)
  Log(itemID, qty, how, cost, est)
end

-- Finishes a craft: what was made takes the reagents' cost.
local function CraftDone()
  local c = craftCost
  craftCost = nil
  if not c then return end
  local total = 0
  for _, n in pairs(c.made) do total = total + n end
  for itemID, n in pairs(c.made) do
    local each = total > 0 and c.cost > 0 and c.cost / total or nil
    Put(Rows(Mine(), itemID), { NewRow(n, "crafted", each and math.floor(each + 0.5), c.est) })
    -- 0.70.0: the craft itself, for the Ledger's Crafts page.
    Log(itemID, n, "crafted", each and each * n or 0, c.est, c.used)
  end
end

-- ------------------------------------------------------------------
-- Counting
-- ------------------------------------------------------------------
local function BagItems(list)
  local last = math.max(NUM_TOTAL_EQUIPPED_BAG_SLOTS or 0, NUM_BAG_SLOTS or 4, 5)
  CM.Stacks.ForEachSlot("allbags", function(bag, slot, info)
    if info and info.itemID then list[info.itemID] = true end
  end)
end

local bankItems = {}

-- Compares what we have numbers for with bags + bank. why: "login" books
-- differences as unaccounted for.
function H.Check(why)
  if not CueTheCashierDB then return end
  if craftCost and Now() >= craftUntil then CraftDone() end
  local items = {}
  BagItems(items)
  for id in pairs(bankItems) do items[id] = true end
  for id, rows in pairs(Mine()) do if #rows > 0 then items[id] = true end end
  local login = why == "login"
  local outs, ins = {}, {}
  for id in pairs(items) do
    local now = CM.ItemCount(id, true)
    local known = Count(Mine()[id]) + (craftCost and craftCost.made[id] or 0)
    if now > known then ins[#ins + 1] = { id, now - known }
    elseif now < known then outs[#outs + 1] = { id, known - now } end
  end
  if login then
    for _, x in ipairs(ins) do Put(Rows(Mine(), x[1]), { NewRow(x[2], "unaccounted", nil, true) }) end
    for _, x in ipairs(outs) do
      local taken = Take(Rows(Mine(), x[1]), x[2])
      Log(x[1], x[2], "unaccounted for", (CostOf(x[1], taken)))
    end
    if #ins + #outs > 0 then CM.Debug(("Holdings at login: %d items more, %d less than saved (unaccounted for)."):format(#ins, #outs)) end
  else
    -- Out first: a craft's reagents leave before its item comes in.
    for _, x in ipairs(outs) do Out(x[1], x[2]) end
    for _, x in ipairs(ins) do In(x[1], x[2]) end
  end
  if craftCost and Now() >= craftUntil then CraftDone() end
  for id, rows in pairs(Mine()) do if #rows == 0 then Mine()[id] = nil end end
end

local checkSoon = false
local function CheckSoon()
  if checkSoon then return end
  checkSoon = true
  C_Timer.After(0.4, function()
    checkSoon = false
    local ok, err = pcall(H.Check, "change")
    if not ok then CM.Debug("Holdings: " .. tostring(err)) end
  end)
end

-- ------------------------------------------------------------------
-- From other parts of the addon (and the API)
-- ------------------------------------------------------------------
-- A buy with a known price (Ledger): its items get that cost. Items that
-- already came in unpriced in the last minutes take it now; the rest waits.
function H.Bought(itemID, qty, money)
  if not (itemID and qty and qty > 0 and money) then return end
  local each = math.floor(money / qty + 0.5)
  local left = qty
  local rows = Mine()[itemID] or {}
  for i = #rows, 1, -1 do
    local r = rows[i]
    if left <= 0 then break end
    if r.src == "bought" and not r.each and time() - r.t < 600 then
      if Size(r) <= left then
        r.each = each
        left = left - Size(r)
      else
        -- Only part of this range: split off the newest part.
        local part = { a = r.b - left + 1, b = r.b, src = r.src, each = each, t = r.t }
        r.b = r.b - left
        table.insert(rows, i + 1, part)
        left = 0
      end
    end
  end
  if left > 0 then
    local list = Rows(Store().costs, itemID)
    list[#list + 1] = { qty = left, each = each, t = time() }
  end
end

-- Posting: the next units of this item that leave go to the auction house.
function H.Posting(itemID, qty)
  if itemID and qty then posting[itemID] = (posting[itemID] or 0) + qty end
end

-- A sale mail: closes the oldest numbers of this item on the auction
-- house. Returns their cost (and whether it is partly an estimate).
function H.Sold(itemID, qty)
  if not (itemID and qty) then return nil end
  local taken, missing = Take(Rows(Store().ah, itemID), qty)
  if #taken == 0 then return nil end
  local cost, est = CostOf(itemID, taken)
  if missing > 0 then est = true end
  Log(itemID, qty, "sold on the auction house", cost, est)
  -- 0.70.0: and how you got them (crafted, bought, looted... or mixed).
  return cost, est, missing > 0 and "mixed" or SourceOf(taken)
end

-- An expired or cancelled auction: its numbers come back with the mail.
function H.Returned(itemID, qty)
  if not (itemID and qty) then return end
  local s = Store()
  local taken = Take(Rows(s.ah, itemID), qty)
  s.back[Me()] = s.back[Me()] or {}
  Put(Rows(s.back[Me()], itemID), taken)
end

-- What this character has numbers for: { count, cost (each, average of the
-- known ones), known (how many have a cost), rows }.
function H.Get(itemID, name)
  local rows = Mine(name)[itemID] or {}
  local n, known, sum = 0, 0, 0
  for _, r in ipairs(rows) do
    n = n + Size(r)
    if r.each then known, sum = known + Size(r), sum + r.each * Size(r) end
  end
  return { count = n, known = known, cost = known > 0 and math.floor(sum / known + 0.5) or nil, rows = rows }
end

-- 0.71.0: what one item really cost you to craft, on average over your
-- crafts of the last 30 days (all characters on this server; reagents at
-- what you paid, farmed ones at their value). nil when you haven't made it.
local PAID_DAYS = 30 * 86400
function H.CraftPaid(itemID)
  local qty, cost, cutoff = 0, 0, time() - PAID_DAYS
  for _, e in ipairs(Store().log) do
    if e.how == "crafted" and e.item == itemID and (e.t or 0) >= cutoff and (e.cost or 0) > 0 then
      qty, cost = qty + (e.qty or 0), cost + e.cost
    end
  end
  if qty > 0 then return math.floor(cost / qty + 0.5) end
end
API.RegisterPriceSource("craft.paid", { label = "Craft cost you paid", get = H.CraftPaid,
  description = "What one really cost you to craft, on average over your crafts of the last 30 days (reagents at what you paid for them)." })

API.GetHoldings = H.Get           -- (itemID [, character]) (API minor 23)
API.HoldingsBought = H.Bought     -- (itemID, qty, money) (API minor 23)
API.HoldingsSold = H.Sold         -- (itemID, qty) -> cost, estimate (API minor 23)

-- ------------------------------------------------------------------
-- Events
-- ------------------------------------------------------------------
local function Set(key, v) return function() ctx[key] = v; CheckSoon() end end
CM.RegisterEvent("Holdings", "MERCHANT_SHOW", Set("merchant", true))
CM.RegisterEvent("Holdings", "MERCHANT_CLOSED", Set("merchant", false))
CM.RegisterEvent("Holdings", "MAIL_SHOW", Set("mail", true))
CM.RegisterEvent("Holdings", "MAIL_CLOSED", function() ctx.mail = false; mailTo = nil; CheckSoon() end)
CM.RegisterEvent("Holdings", "AUCTION_HOUSE_SHOW", Set("ah", true))
CM.RegisterEvent("Holdings", "AUCTION_HOUSE_CLOSED", function() ctx.ah = false; wipe(posting); CheckSoon() end)
CM.RegisterEvent("Holdings", "TRADE_SHOW", Set("trade", true))
CM.RegisterEvent("Holdings", "TRADE_CLOSED", function() C_Timer.After(1, function() ctx.trade = false end) end)
CM.RegisterEvent("Holdings", "BAG_UPDATE_DELAYED", CheckSoon)
CM.RegisterEvent("Holdings", "BANKFRAME_OPENED", function()
  -- Items only in the bank show up here.
  for id in pairs(CM.Stacks.Counts("bank")) do bankItems[id] = true end
  CheckSoon()
end)
CM.RegisterEvent("Holdings", "UNIT_SPELLCAST_SUCCEEDED", function(_, unit, _, spellID)
  if unit ~= "player" or not spellID then return end
  local T = C_TradeSkillUI
  local ok, s = false, nil
  if T and T.GetRecipeSchematic then ok, s = pcall(T.GetRecipeSchematic, spellID, false) end
  if ok and type(s) == "table" and (s.outputItemID or s.recipeID) then
    if craftCost and Now() >= craftUntil then CraftDone() end
    craftCost = craftCost or { cost = 0, made = {}, rows = {} }
    craftUntil = Now() + 1.5
    CheckSoon()
  end
end)
CM.RegisterEvent("Holdings", "PLAYER_LOGIN", function()
  -- Bags are ready a moment after login.
  C_Timer.After(3, function()
    local ok, err = pcall(H.Check, "login")
    if not ok then CM.Debug("Holdings: " .. tostring(err)) end
  end)
end)
if hooksecurefunc and SendMail then
  hooksecurefunc("SendMail", function(to)
    -- To one of your characters: the numbers travel with the items.
    local name = to and tostring(to):match("^(%S+)")
    mailTo = name
  end)
end
CM.RegisterEvent("Holdings", "MAIL_SEND_SUCCESS", function() CheckSoon() end)

-- Old costs nobody claimed are dropped after 31 days.
function H.Tidy()
  local cutoff = time() - COST_DAYS
  for id, list in pairs(Store().costs) do
    for i = #list, 1, -1 do if list[i].t < cutoff then table.remove(list, i) end end
    if #list == 0 then Store().costs[id] = nil end
  end
end
CM.RegisterEvent("Holdings tidy", "PLAYER_LOGIN", function() pcall(H.Tidy) end)

-- /cmp holdings <item>
local function Command(rest)
  local id = tonumber(tostring(rest or ""):match("item:(%d+)") or tostring(rest or ""):match("^%s*(%d+)"))
  if not id and rest and rest ~= "" and CM.Data and CM.Data.FindItemID then id = CM.Data:FindItemID(rest) end
  if not id then
    local n, ranges = 0, 0
    for _, rows in pairs(Mine()) do n, ranges = n + Count(rows), ranges + #rows end
    CM.Print(("Holdings: %d items with a number on this character, in %d ranges. /cmp holdings <item> for one item."):format(n, ranges))
    return
  end
  local h = H.Get(id)
  CM.Print(("Holdings of %s: %d, %d with a known cost%s."):format(C_Item.GetItemNameByID and C_Item.GetItemNameByID(id) or id,
    h.count, h.known, h.cost and (", " .. CM.FormatMoney(h.cost) .. " each on average") or ""))
  for i, r in ipairs(h.rows) do
    if i > 8 then break end
    CM.Print(("  #%d-#%d %s%s"):format(r.a, r.b, r.src, r.each and (" at " .. CM.FormatMoney(r.each)) or ""))
  end
  if CM.ItemRecord then CM.Print("  Record: " .. CM.ItemRecord.Describe(id)) end
end
CM.RegisterEvent("Holdings command", "PLAYER_LOGIN", function()
  if CM.RegisterCommand then CM.RegisterCommand("holdings", CM, Command, "/cmp holdings [item]") end
end)
