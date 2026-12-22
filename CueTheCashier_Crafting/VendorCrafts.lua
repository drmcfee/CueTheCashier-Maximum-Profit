-- CueTheCashier Crafting: crafts that are worth more at a vendor (0.68.0).
--
-- Some crafts, often made for skill points (Linen Bag is one), sell to a
-- vendor for about what the auction house pays, and posting them only loses
-- the deposit when they expire. The Post Scan asks the item record's
-- "price" question for every item it would post (ItemRecord.lua; this
-- file adds the "Vendor flip" rule, 0.69.0): an item one of your
-- characters can craft is a "Vendor flip" when what the auction house pays
-- at the price it would post, after the cut and the deposit, is not at
-- least the margin over the vendor price (Settings > Crafting, "Vendor flip
-- crafts: AH must beat vendor by %", default 30%, like the lowest craft
-- profit; 0 = only when the vendor pays more). The Post tab then marks it
-- "Vendor flip: sell to vendor", skips it and puts it on the vendor list,
-- which the Sell to Vendor button at a merchant sells with a plain click.
-- Copyright (C) 2026 drmcfee. Licensed under the GNU GPL v3 or later; see LICENSE.
local _, ns = ...
local CM = CueTheCashier
local API = CM.API

local F = {}
ns.VendorCrafts = F

F.DEFAULT_MARGIN = 30

function F.Margin()
  local v = tonumber(ns.db.settings.vendorFlipMargin)
  if not v then v = F.DEFAULT_MARGIN end
  return math.max(0, v)
end

-- nil, or { vendor, net, text } when the vendor is the better place.
function F.Advice(itemID, price)
  if not (itemID and price and price > 0) then return nil end
  if #ns.Recipes.ForOutput(itemID, true) == 0 then return nil end
  local vendor = API.GetPrice(itemID, "vendor.sell")
  if not vendor or vendor <= 0 then return nil end
  local cut = ns.Costs.Cut()
  local deposit = (API.GetAuctionDeposit and API.GetAuctionDeposit(itemID, 1)) or 0
  local net = price * (1 - cut) - deposit
  if net >= vendor * (1 + F.Margin() / 100) then return nil end
  return { vendor = vendor, net = net,
    text = ("vendor pays %s, auction house about %s after cut and deposit"):format(
      API.FormatMoney(vendor), API.FormatMoney(math.max(0, math.floor(net + 0.5)))) }
end

function F.Register()
  if not CM.ItemRecord then return end
  CM.ItemRecord.AddRule({ name = "Vendor flip", at = "price", order = 10, fn = function(itemID, ctx, res)
    local flip = F.Advice(itemID, ctx.price)
    if not flip then return end
    res.to_vendor, res.vendor_why, res.n = (ctx.n or 0) > 0, CM.ItemRecord.WHY_FLIP, math.max(0, ctx.n or 0)
    res.text, res.flip = flip.text, flip
  end })
end
