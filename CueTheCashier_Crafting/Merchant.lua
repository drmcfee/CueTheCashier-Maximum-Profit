-- CueTheCashier Crafting: buying the craft list's vendor reagents.
--
-- When a merchant sells reagents the craft list still needs (its "vendor"
-- items), a **Buy Reagents** button shows on the merchant window. It asks
-- first (the box lists what and the total cost), then buys exactly the
-- missing amounts. /cmp prof buy does the same.
-- Copyright (C) 2026 drmcfee. Licensed under the GNU GPL v3 or later; see LICENSE.
local _, ns = ...
local CM = CueTheCashier
local API = CM.API

local M = {}
ns.Merchant = M

local button
local Update -- set further down

local function Info(i)
  if C_MerchantFrame and C_MerchantFrame.GetItemInfo then
    local info = C_MerchantFrame.GetItemInfo(i)
    if not info then return nil end
    return info.price, info.stackCount, info.numAvailable, info.hasExtendedCost
  elseif GetMerchantItemInfo then
    local _, _, price, stack, available, _, _, extended = GetMerchantItemInfo(i)
    return price, stack, available, extended
  end
end

-- What this merchant can sell from the list:
-- { { index, itemID, want, bundle, price (per bundle), buys, cost }, ... }, total cost
function M.Plan(onlyItem)
  local list = API.GetShoppingList("vendor")
  if onlyItem then list = { [onlyItem] = list[onlyItem] } end
  local plan, total = {}, 0
  if not (GetMerchantNumItems and GetMerchantItemID and next(list)) then return plan, 0 end
  for i = 1, GetMerchantNumItems() do
    local id = GetMerchantItemID(i)
    local want = id and list[id] and list[id].quantity
    if want and want > 0 then
      local price, bundle, available, extended = Info(i)
      if price and price > 0 and not extended then
        bundle = math.max(bundle or 1, 1)
        local buys = math.ceil(want / bundle) -- whole bundles
        if available and available >= 0 then buys = math.min(buys, available) end
        if buys > 0 then
          plan[#plan + 1] = { index = i, itemID = id, want = want, bundle = bundle, price = price,
            buys = buys, cost = buys * price }
          total = total + buys * price
          list[id] = nil -- a merchant may list an item twice
        end
      end
    end
  end
  return plan, total
end

function M.BuyItem(itemID) M.BuyAll(itemID) end

-- ------------------------------------------------------------------
-- Vendor flip (0.46.0): with a reputation discount at this merchant
-- (Honored 10%, Revered 15%, Exalted 20%), buy cheap and post on the
-- auction house a little higher. Only shown when it really pays after the
-- AH cut and the deposit, and the post price stays under the full vendor
-- price (above that, everyone would buy from a vendor instead) and at or
-- under the cheapest auction now. The profit is small on purpose; the list
-- says so in gold per item and per stack.
-- Defaults for the open questions: markup 8% over what you pay (Settings >
-- Crafting, 0 turns it off); items with your sale rate under 25% are skipped.
-- ------------------------------------------------------------------
local DISCOUNT = { [6] = 0.10, [7] = 0.15, [8] = 0.20 }
M.FLIP_MIN_SALE_RATE = 0.25

function M.FlipMarkup()
  local v = tonumber(ns.db.settings.flipMarkup)
  if v == nil then return 8 end
  return v
end

-- { { index, itemID, paid, base, post, profit, stack, discount }, ... } at the open merchant.
function M.Flips()
  local out = {}
  local markup = M.FlipMarkup() / 100
  if markup <= 0 or not (MerchantFrame and MerchantFrame:IsShown() and GetMerchantNumItems and GetMerchantItemID) then
    return out
  end
  local reaction = UnitReaction and UnitReaction("npc", "player") or 4
  local discount = DISCOUNT[reaction]
  if not discount then return out end
  local cut = API.GetAuctionCutRate and API.GetAuctionCutRate() or 0.05
  for i = 1, GetMerchantNumItems() do
    local id = GetMerchantItemID(i)
    local price, bundle, available, extended = Info(i)
    if id and price and price > 0 and not extended and available ~= 0 then
      bundle = math.max(bundle or 1, 1)
      local paid = price / bundle
      local base = (API.GetVendorBuyPrice and API.GetVendorBuyPrice(id)) or paid / (1 - discount)
      local lowest = API.GetPrice(id, "auction.min")
      local deposit = (API.GetAuctionDeposit and API.GetAuctionDeposit(id, 1)) or 0
      local rate = CM.Data and CM.Data.GetSaleRate and CM.Data:GetSaleRate(id)
      if lowest and lowest > 0 and not (rate and rate < M.FLIP_MIN_SALE_RATE) then
        local need = (paid * (1 + markup) + deposit) / (1 - cut)
        local post = math.min(lowest, math.floor(base) - 1)
        if post >= need then
          local profit = post * (1 - cut) - deposit - paid
          local stack = select(8, C_Item.GetItemInfo(id)) or bundle
          out[#out + 1] = { index = i, itemID = id, paid = paid, base = base, post = post, profit = profit,
            stack = math.max(stack or 1, 1), bundle = bundle, discount = discount }
        end
      end
    end
  end
  table.sort(out, function(a, b) return a.profit * a.stack > b.profit * b.stack end)
  return out
end

-- Buys one stack of a flip (whole bundles).
function M.BuyFlip(f)
  if not (f and MerchantFrame and MerchantFrame:IsShown()) then return end
  if GetMerchantItemID(f.index) ~= f.itemID then return end
  local buys = math.max(1, math.floor(f.stack / f.bundle))
  CM.Try("BuyMerchantItem", BuyMerchantItem, f.index, buys * f.bundle)
  CM.Print(("Bought %d %s to flip: post at %s each."):format(buys * f.bundle, ns.Costs.ItemName(f.itemID),
    API.FormatMoney(f.post)))
end

local function Describe(plan)
  local parts = {}
  for _, p in ipairs(plan) do parts[#parts + 1] = ("%d %s"):format(p.buys * p.bundle, ns.Costs.ItemName(p.itemID)) end
  return table.concat(parts, ", ")
end

-- ------------------------------------------------------------------
-- Buying one purchase at a time (0.63.0). Several BuyMerchantItem calls
-- in one go make the game answer "object is busy" and drop some of them,
-- so each purchase waits until its items (or the gold drop) arrive.
--
-- 0.66.0 (0.64.0's measured pause roughly doubled the time: it waited for
-- the items, then waited that long again): after a purchase's items
-- arrive, the next one goes at once. Each "busy" answer adds 50 ms to the
-- gap, each clean purchase takes 10 ms off, never more than 500 ms. The
-- gap is kept per character. How long items took to arrive and how often
-- the merchant was busy are only written to /cmp log.
-- While buying, the button shows a turning wheel and "Buying 3 of 12"
-- (CM.Countdown, shared with the craft timer).
-- ------------------------------------------------------------------
local GAP_BUSY = 0.05      -- seconds added to the gap per "busy"
local GAP_CLEAN = 0.01     -- seconds taken off per clean purchase
local GAP_MAX = 0.5        -- never wait longer than this between buys
local TICK = 0.05          -- how often a purchase is checked
local WAIT_MAX = 5         -- seconds to wait for a purchase's items or gold
local TRIES_MAX = 8        -- tries per purchase before giving up

local run          -- the purchases being made, or nil
local busySeen     -- "busy" (or a stopping error) arrived for the current purchase
local ShowBuying   -- set further down (button text and wheel)

local countdown = CM.Countdown.New("Vendor buying", {
  onTick = function() if ShowBuying then ShowBuying() end end,
  onStop = function() if ShowBuying then ShowBuying() end end,
})
M.countdown = countdown

-- The 0.63.0/0.64.0 saved pace goes, once (it made buying slow).
local function ClearOldPace()
  if ns.db.vendorPaceCleared then return end
  ns.db.vendorPaceCleared = true
  ns.db.merchantGap = nil
  for _, c in pairs(ns.db.chars or {}) do
    if type(c) == "table" then c.merchantPace = nil end
  end
end
M.ClearOldPace = ClearOldPace

-- This character's gap in seconds after a purchase arrives (0 to 0.5).
local function Gap()
  local c = ns.Char()
  local g = tonumber(c.vendorGap) or 0
  return math.max(0, math.min(GAP_MAX, g))
end
M.Gap = Gap

local function SetGap(g)
  ns.Char().vendorGap = math.max(0, math.min(GAP_MAX, g))
end

local function IsMsg(msg, ...)
  for i = 1, select("#", ...) do
    local g = select(i, ...)
    if g and msg == g then return true end
  end
end

-- UI_ERROR_MESSAGE(errorType, message) while a purchase waits.
local function OnError(_, _, a, b)
  local msg = type(b) == "string" and b or a
  if not (run and run.waiting) or type(msg) ~= "string" then return end
  if IsMsg(msg, ERR_INV_FULL, ERR_NOT_ENOUGH_MONEY, ERR_BAG_FULL) then
    busySeen = "stop"
    run.stopMsg = msg
  elseif IsMsg(msg, ERR_OBJECT_IS_BUSY, ERR_ITEM_BUSY) or msg:lower():find("busy", 1, true) then
    busySeen = "busy"
  end
end

-- One step per BuyMerchantItem call: { index, itemID, qty (nil = one bundle), gets }.
local function Steps(plan)
  local steps = {}
  for _, p in ipairs(plan) do
    if p.bundle > 1 then
      -- Bundles (e.g. 5 vials): one purchase per bundle.
      for _ = 1, p.buys do steps[#steps + 1] = { p = p, gets = p.bundle } end
    else
      local max = (GetMerchantItemMaxStack and GetMerchantItemMaxStack(p.index)) or 20
      local left = p.buys
      while left > 0 do
        local n = math.min(left, math.max(max, 1))
        steps[#steps + 1] = { p = p, qty = n, gets = n }
        left = left - n
      end
    end
  end
  return steps
end

local function Finish(text, why)
  local r = run
  run, busySeen = nil, nil
  if not r then return end
  for _, p in ipairs(r.plan) do
    if (r.got[p] or 0) > 0 then
      CM.Debug(("Merchant: bought %d x %s (%d each purchase of %d)."):format(r.got[p],
        ns.Costs.ItemName(p.itemID), p.price, p.bundle))
    end
  end
  local tries = r.done + r.busy
  CM.Log(("Merchant: %d of %d purchases done in %.2f s, %d busy answers (%d%%); items arrived after %d ms on average; gap now %d ms."):format(
    r.done, #r.steps, GetTime() - r.started, r.busy, tries > 0 and math.floor(r.busy * 100 / tries + 0.5) or 0,
    r.done > 0 and math.floor(r.took / r.done * 1000 + 0.5) or 0, math.floor(Gap() * 1000 + 0.5)))
  countdown:Stop(why or (r.done >= #r.steps and "done" or "stopped"))
  if text then CM.Print(text) end
  if ShowBuying then ShowBuying() end
  if Update then ns.Debounce("Merchant button", 0.3, Update) end
end

local Send

-- Looks at the current purchase until it has arrived, was refused or timed out.
local function Check()
  local r = run
  if not r then return end
  local s = r.steps[r.i]
  local p = s.p
  local arrived = CM.ItemCount(p.itemID, false) > r.count or GetMoney() < r.money
  if arrived then
    r.waiting, r.wasBusy = false, false
    r.done, r.got[p] = r.done + 1, (r.got[p] or 0) + s.gets
    r.took = r.took + math.min(GetTime() - r.sent, WAIT_MAX)
    SetGap(Gap() - GAP_CLEAN)
    countdown:Done()
    r.i, r.tries = r.i + 1, 0
    local gap = Gap()
    if gap <= 0 then
      Send() -- 0.66.0: at once
    else
      C_Timer.After(gap, function() ns.Safe("Merchant buy", Send) end)
    end
  elseif busySeen == "stop" then
    Finish("Buying stopped: " .. tostring(r.stopMsg), "stopped: " .. tostring(r.stopMsg))
  elseif busySeen == "busy" or GetTime() - r.sent > WAIT_MAX then
    -- Not bought: the gap grows by 50 ms, and the same purchase again.
    r.waiting, r.wasBusy = false, true
    r.busy = r.busy + 1
    SetGap(Gap() + GAP_BUSY)
    CM.Debug(("Merchant: %s %s, trying again in %d ms."):format(ns.Costs.ItemName(p.itemID),
      busySeen == "busy" and "was busy" or "didn't arrive", math.floor(math.max(Gap(), TICK) * 1000 + 0.5)))
    if ShowBuying then ShowBuying() end
    C_Timer.After(math.max(Gap(), TICK), function() ns.Safe("Merchant buy", Send) end)
  else
    C_Timer.After(TICK, function() ns.Safe("Merchant check", Check) end)
  end
end

-- Sends the current purchase.
function Send()
  local r = run
  if not r then return end
  if not (MerchantFrame and MerchantFrame:IsShown()) then
    Finish(("Merchant closed: %d of %d purchases done. Click Buy Reagents again for the rest."):format(r.done, #r.steps),
      "merchant closed")
    return
  end
  local s = r.steps[r.i]
  if not s then
    -- All bought: one chat line says what.
    local parts = {}
    for _, p in ipairs(r.plan) do
      if (r.got[p] or 0) > 0 then parts[#parts + 1] = ("%d %s"):format(r.got[p], ns.Costs.ItemName(p.itemID)) end
    end
    Finish(#parts > 0 and ("Bought " .. table.concat(parts, ", ") .. ".") or nil, "done")
    return
  end
  local p = s.p
  -- The item list may have changed since the plan was made.
  if GetMerchantItemID(p.index) ~= p.itemID then
    r.i, r.tries = r.i + 1, 0
    return Send()
  end
  r.tries = r.tries + 1
  if r.tries > TRIES_MAX then
    Finish(("The merchant stayed busy: %d of %d purchases done. Click Buy Reagents again for the rest."):format(r.done, #r.steps),
      "merchant stayed busy")
    return
  end
  r.count, r.money, r.sent = CM.ItemCount(p.itemID, false), GetMoney(), GetTime()
  busySeen, r.waiting, r.wasBusy = nil, true, false
  if ShowBuying then ShowBuying() end
  if s.qty then BuyMerchantItem(p.index, s.qty) else BuyMerchantItem(p.index) end
  C_Timer.After(TICK, function() ns.Safe("Merchant check", Check) end)
end

-- Buys the plan. The first purchase must run from a click or a confirm box.
function M.Buy(plan)
  if run then CM.Print("Still buying the last reagents, one moment."); return end
  local steps = Steps(plan)
  if #steps == 0 then return end
  ClearOldPace()
  run = { plan = plan, steps = steps, i = 1, tries = 0, done = 0, busy = 0, got = {}, took = 0, started = GetTime() }
  countdown:Start(#steps)
  Send()
end

function M.IsBuying() return run ~= nil end
function M.Button() return button end

-- itemID: only that item (a click on a reagent in the craft list).
function M.BuyAll(itemID)
  if not (MerchantFrame and MerchantFrame:IsShown()) then
    CM.Print("Open a merchant first.")
    return
  end
  local plan, total = M.Plan(itemID)
  if #plan == 0 then
    CM.Print(itemID and ("This merchant doesn't sell " .. ns.Costs.ItemName(itemID) .. ".")
      or "This merchant sells nothing the craft list still needs.")
    return
  end
  if total > GetMoney() then
    CM.Print(("Not enough gold: the reagents cost %s."):format(API.FormatMoney(total)))
    return
  end
  CM.Confirm(("Buy for the craft list: %s?\nTotal %s."):format(Describe(plan), API.FormatMoney(total)),
    function() ns.Safe("Merchant buy", M.Buy, plan) end)
end

-- 0.66.0: while buying, the button shows a turning wheel and how far it
-- got ("Buying 3 of 12"; "Waiting..." for a moment after a busy answer).
function ShowBuying()
  if not button then return end
  if run then
    if not button.spinner then
      button.spinner = CM.Countdown.Spinner(button, 14)
      button.spinner:SetPoint("LEFT", button, "LEFT", 6, 0)
    end
    button.spinner:Show()
    local cur, count = countdown:Progress()
    button:SetText(run.wasBusy and "Waiting..." or ("Buying %d of %d"):format(cur, count))
    button:Show()
  else
    if button.spinner then button.spinner:Hide() end
    Update()
  end
end

function Update()
  if not (MerchantFrame and MerchantFrame:IsShown()) then
    if button then button:Hide() end
    return
  end
  if run and button then return ShowBuying() end
  local plan, total = M.Plan()
  if not button then
    local skin = CM.Skins:Get()
    button = CreateFrame("Button", nil, MerchantFrame, skin.buttonTemplate)
    button:SetSize(130, 22)
    -- GUESS: free space at the top right of the merchant window.
    CM.Place.Attach(button, MerchantFrame, {
      { "TOPRIGHT", MerchantFrame, "TOPRIGHT", -12, -30 },
      { "TOPRIGHT", MerchantFrame, "BOTTOMRIGHT", -12, -2 },
      { "BOTTOMRIGHT", MerchantFrame, "TOPRIGHT", -12, 2 },
    }, { name = "Buy Reagents button" })
    button:SetFrameLevel((MerchantFrame:GetFrameLevel() or 1) + 20)
    button:SetScript("OnClick", function() M.BuyAll() end)
    button:SetScript("OnEnter", function(self)
      local p, t = M.Plan()
      GameTooltip:SetOwner(self, "ANCHOR_RIGHT")
      GameTooltip:AddLine("Craft list reagents", 1, 1, 1)
      for _, x in ipairs(p) do
        GameTooltip:AddDoubleLine(("%d x %s"):format(x.buys * x.bundle, ns.Costs.ItemName(x.itemID)),
          API.FormatMoney(x.cost), 1, 1, 1, 1, 1, 1)
      end
      GameTooltip:AddDoubleLine("Total", API.FormatMoney(t), 1, 0.82, 0, 1, 1, 1)
      GameTooltip:Show()
    end)
    button:SetScript("OnLeave", function() GameTooltip:Hide() end)
  end
  button:SetText(("Buy Reagents (%d)"):format(#plan))
  button:SetShown(#plan > 0)
end

function M.Register(module)
  ns.Safe("Vendor pace", ClearOldPace)
  module:RegisterEvent("MERCHANT_SHOW", function()
    ns.Debounce("Merchant button", 0.3, Update)
    ns.Debounce("Task list flips", 0.5, function() if ns.TaskList then ns.TaskList.Refresh() end end)
  end)
  module:RegisterEvent("MERCHANT_UPDATE", function()
    ns.Debounce("Merchant button", 0.3, Update)
    ns.Debounce("Task list flips", 0.5, function() if ns.TaskList then ns.TaskList.Refresh() end end)
  end)
  module:RegisterEvent("UI_ERROR_MESSAGE", OnError)
  module:RegisterEvent("MERCHANT_CLOSED", function()
    if button then button:Hide() end
    ns.Costs.Changed() -- vendor prices may have been learned there
  end)
  module:RegisterMessage("CM_SHOPPING_LIST_CHANGED", function()
    if MerchantFrame and MerchantFrame:IsShown() then ns.Debounce("Merchant button", 0.3, Update) end
  end)
end
