-- CueTheCashier: what a Posting operation would post an item at (0.71.0).
--
-- One decision, used everywhere: the Post Scan asks it with the cheapest
-- auction it just looked up; the Crafting module asks it with the cheapest
-- price of the last scan, so a craft is only suggested when it would really
-- go up, and at what price ("don't craft what you can't post").
--
-- Lowest price: the operation's own, and for items you craft (you made
-- some in the last 30 days) never under what one cost you plus the AH cut
-- and the deposit: the higher of what your crafts really cost (craft.paid)
-- and today's estimate (craft.cost). So a craft is never sold at a loss.
-- Copyright (C) 2026 drmcfee. Licensed under the GNU GPL v3 or later; see LICENSE.
local _, CM = ...
local API = CM.API

local PP = {}
CM.PostPrice = PP

local function Money(c) return c and CM.FormatMoney(c) or "?" end

-- Is the cheapest other auction bait? (0.50.0) true when it is at most one
-- stack (1 for gear) and baitGap % or more under the next price.
function PP.IsBait(itemID, s, lowest, second, lowestQty)
  local gap = tonumber(s and s.baitGap) or 50
  if gap <= 0 or not (lowest and second and lowestQty) then return false end
  local stack = select(8, C_Item.GetItemInfo(itemID)) or 1
  stack = math.max(1, tonumber(stack) or 1)
  return lowestQty <= stack and lowest <= second * (100 - gap) / 100
end

-- The least one item you craft may sell for so it doesn't lose money: its
-- cost (the higher of craft.paid and craft.cost), the cut and the deposit.
-- nil when you haven't crafted it lately. Also returns the cost.
function PP.CostFloor(itemID, duration)
  local paid = API.GetPrice(itemID, "craft.paid")
  if not paid then return nil end
  local cost = math.max(paid, API.GetPrice(itemID, "craft.cost") or 0)
  local deposit = CM.Fees.Deposit(itemID, 1, duration) or 0
  return math.ceil((cost + deposit) / (1 - CM.Fees.CutRate())), cost
end

-- The operation's prices for an item, with the lowest raised to the cost
-- floor: minP, normal, maxP, undercut, floorCost (when the floor raised it).
function PP.Prices(itemID, op, s)
  local function P(key) return API.GetOperationPrice("post", op, key, itemID) end
  local minP, normal, maxP = P("minPrice"), P("normalPrice"), P("maxPrice")
  local floor, cost = PP.CostFloor(itemID, s and s.duration)
  local raised
  if minP and floor and floor > minP then minP, raised = floor, cost end
  if minP and maxP and maxP < minP then maxP = minP end
  return minP, normal, maxP, P("undercut") or 0, raised
end

-- What the operation does with this item when the cheapest other auction
-- is `lowest` (nil = nobody else sells it). Returns a table:
--   { price, why, bait }                 it posts at price
--   { skip = note, under = target }      it doesn't (target: the price it
--                                        would have matched)
--   { skip = note, noValue = true }      a price has no value for the item
function PP.Decide(itemID, op, s, lowest, second, lowestQty)
  s = s or {}
  local minP, normal, maxP, undercut, raised = PP.Prices(itemID, op, s)
  if not (minP and normal and maxP) then
    return { skip = "a price in \"" .. tostring(op) .. "\" has no value for this item", noValue = true }
  end
  local bait = false
  if PP.IsBait(itemID, s, lowest, second, lowestQty) then
    if s.baitAction == "skip" then
      return { skip = ("cheapest looks like bait (%d at %s, next %s)"):format(lowestQty or 0, Money(lowest), Money(second)) }
    end
    lowest, bait = second, true
  end
  if not lowest then
    if s.alone == "max" then return { price = maxP, why = "nobody else: highest" } end
    return { price = normal, why = "nobody else: normal" }
  end
  local target = lowest - undercut
  if target > maxP then return { price = maxP, why = "cheapest is above highest", bait = bait } end
  if target >= minP then return { price = target, why = "undercut", bait = bait } end
  local rule = s.belowMin
  if rule == "min" then return { price = minP, why = "under lowest: at lowest", bait = bait } end
  if rule == "normal" then return { price = normal, why = "under lowest: at normal", bait = bait } end
  if rule == "max" then return { price = maxP, why = "under lowest: at highest", bait = bait } end
  local note = "cheapest is under your lowest price"
  if raised then
    note = ("cheapest %s is under what your crafts cost (%s each; %s after cut and deposit)"):format(Money(lowest),
      Money(raised), Money(minP))
  end
  return { skip = note, under = target }
end

-- For the Crafting module: would the item go up now (cheapest price of the
-- last scan), and at what price? Returns price or nil, note. Without a
-- Posting operation: nil, nil (nothing to check).
function PP.FromScan(itemID)
  if not (API.GetItemOperation and itemID) then return nil, nil end
  local op, s = API.GetItemOperation(itemID, "post")
  if not op then return nil, nil end
  local res = PP.Decide(itemID, op, s, API.GetPrice(itemID, "auction.min"))
  if res.skip then return nil, res.skip end
  return res.price, res.why
end
