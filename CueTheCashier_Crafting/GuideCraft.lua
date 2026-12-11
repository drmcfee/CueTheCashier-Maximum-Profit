-- CueTheCashier Crafting: the "What to craft" guide (0.53.0).
--
-- Craft suggestions from price history and sale rate: every recipe this
-- character knows, worked out like this:
--   sells for   = today's market value, or the 30-day average when that is
--                 lower (a price that just jumped up is not trusted)
--   profit each = sells for after the auction house cut and the deposit,
--                 minus what one costs to craft (reagents at their cheapest:
--                 auction house, vendor or own craft, like the Task List)
--   sale rate   = your own (share of your auctions that sold), else your
--                 region's; items that rarely sell (under 25%) are left out
--   sold a day  = your own, else your region's; without one we guess 1 a
--                 day and the row says so
--   per day     = profit each x sold a day x sale rate
-- 0.58.0: left out too: blocked crafts and items whose Crafting operation
-- has Most to craft at once 0 (see Blocked.lua), and items whose own
-- auctions mostly came back expired (more expired than sold, even one).
-- Only crafts that make at least MIN_MARGIN over their cost are listed,
-- best per day first. How many: about two days of sales, minus what you
-- already have (bags, bank, mail, auctions, alts). Click: on the Task List.
-- Copyright (C) 2026 drmcfee. Licensed under the GNU GPL v3 or later; see LICENSE.
local _, ns = ...
local CM = CueTheCashier
local API = CM.API

local S = {}
ns.GuideCraft = S

S.SHOW = 30
S.MIN_MARGIN = 0.30 -- a tester's minimum craft profit
S.MIN_RATE = 0.25
S.GUESS_PER_DAY = 1
S.DAYS = 2 -- craft about this many days of sales
S.MAX_COUNT = 20

local function Money(c) return API.FormatMoney(math.floor((c or 0) + 0.5)) end
local function Price(id, key) return API.GetPrice(id, key) end

-- One recipe's suggestion, or nil (and why) when it doesn't make the list.
function S.Rate(recipeID)
  local res = ns.Costs.Recipe(recipeID)
  local r = res and res.recipe
  if not (r and r.out and res.complete and res.perItem and res.perItem > 0) then return nil, "no cost" end
  if ns.Blocked.Never(r.out) then return nil, "never craft" end
  local own = CM.Data and CM.Data.GetSaleStats and CM.Data:GetSaleStats(r.out)
  if own and (own.expired or 0) > (own.sold or 0) then return nil, "mostly expires" end
  local now = Price(r.out, "auction.market") or Price(r.out, "auction.min")
  if not now then return nil, "no price" end
  local avg = Price(r.out, "auction.market.30d")
  local sells = (avg and avg < now) and avg or now
  local cut = ns.Costs.Cut()
  local deposit = (API.GetAuctionDeposit and API.GetAuctionDeposit(r.out, 1)) or 0
  local profit = sells * (1 - cut) - deposit - res.perItem
  local margin = profit / res.perItem
  if margin < S.MIN_MARGIN then return nil, "low profit" end
  local rate, rateFrom = Price(r.out, "sale.rate"), "you"
  if not rate then rate, rateFrom = Price(r.out, "region.salerate"), "region" end
  if rate and rate < S.MIN_RATE then return nil, "rarely sells" end
  local perDay, dayFrom = Price(r.out, "sale.perday"), "you"
  if not perDay or perDay <= 0 then perDay, dayFrom = Price(r.out, "region.perday"), "region" end
  local guess = not perDay or perDay <= 0
  if guess then perDay, dayFrom = S.GUESS_PER_DAY, nil end
  local have = ns.Inventory.Where(r.out).total or 0
  local want = math.min(math.ceil(perDay * S.DAYS), S.MAX_COUNT)
  local count = math.max(want - have, 0)
  if count == 0 then return nil, "have enough" end
  local crafts = math.max(math.ceil(count / (res.made or 1)), 1)
  return {
    recipeID = recipeID, item = r.out, name = r.name, skill = r.skill, cost = res.perItem, now = now, avg = avg,
    sells = sells, profit = profit, margin = margin, rate = rate, rateFrom = rate and rateFrom, perDay = perDay,
    dayFrom = dayFrom, guess = guess, have = have, count = count, crafts = crafts,
    daily = profit * perDay * (rate or 1),
  }
end

-- Best per day first; one recipe per item (the cheapest to craft).
function S.List()
  local byItem = {}
  for recipeID in pairs(ns.Char().known or {}) do
    local s = S.Rate(recipeID)
    if s then
      local old = byItem[s.item]
      if not old or s.cost < old.cost then byItem[s.item] = s end
    end
  end
  local out = {}
  for _, s in pairs(byItem) do out[#out + 1] = s end
  table.sort(out, function(a, b)
    if a.guess ~= b.guess then return not a.guess end
    if a.daily ~= b.daily then return a.daily > b.daily end
    return a.recipeID < b.recipeID
  end)
  return out
end

local function Lines()
  local list = S.List()
  local lines = { { header = "Worth crafting now", right = "profit a day" } }
  if #list == 0 then
    lines[#lines + 1] = { left = "|cff808080Nothing found yet.|r" }
    lines[#lines + 1] = { left = "|cff808080Open your profession windows and scan the auction house.|r" }
    return lines, ""
  end
  local guessed = false
  for i, s in ipairs(list) do
    if i > S.SHOW then break end
    if s.guess and not guessed then
      guessed = true
      lines[#lines + 1] = { header = "No sales seen yet (guessed 1 a day)", right = "" }
    end
    local name = ns.Costs.ItemName(s.item)
    local prof = s.skill and ns.CraftList.ProfName and ns.CraftList.ProfName(s.skill)
    local tip = { name,
      { "Craft cost", Money(s.cost) .. " each" },
      { "Sells for now", Money(s.now) .. " each" } }
    if s.avg then tip[#tip + 1] = { "30-day average", Money(s.avg) .. " each" } end
    tip[#tip + 1] = { "Profit", ("%s each (%d%%)"):format(Money(s.profit), math.floor(s.margin * 100 + 0.5)) }
    if s.rate then
      tip[#tip + 1] = { "Sale rate", ("%d%% (%s)"):format(math.floor(s.rate * 100 + 0.5), s.rateFrom) }
    end
    tip[#tip + 1] = { "Sold a day", s.guess and "no data yet, guessed 1"
      or (("%.1f (%s)"):format(s.perDay, s.dayFrom)) }
    tip[#tip + 1] = { "You have", tostring(s.have) }
    if s.avg and s.now > s.avg * 1.25 then
      tip[#tip + 1] = "The price is well above its 30-day average; the average is used."
    elseif s.avg and s.now < s.avg * 0.8 then
      tip[#tip + 1] = "The price is well below its 30-day average right now."
    end
    tip[#tip + 1] = ("Click: put %d crafts on the Task List."):format(s.crafts)
    tip[#tip + 1] = "Ctrl+right-click: block it (never suggest or queue it again)."
    local left = ("%d x %s"):format(s.count, name)
    if prof then left = left .. (" |cff808080- %s|r"):format(prof) end
    lines[#lines + 1] = { left = left, right = Money(s.daily), itemID = s.item, tip = tip,
      onClick = function(button)
        if button == "RightButton" then
          if IsControlKeyDown and IsControlKeyDown() then ns.Blocked.Block(s.item) end
          return
        end
        -- The Task List opens even when the supply check holds it back.
        ns.CraftList.Add(s.recipeID, s.crafts)
        ns.TaskList.Show()
      end }
  end
  return lines, ("%d crafts with %d%%+ profit. Prices from your scans; sales from your ledger."):format(#list,
    math.floor(S.MIN_MARGIN * 100 + 0.5))
end

ns.Guides.Register("craft", { title = "What to craft", button = "What to craft", order = 5, lines = Lines })
