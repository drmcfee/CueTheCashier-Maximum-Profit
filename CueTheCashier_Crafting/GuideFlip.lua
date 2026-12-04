-- CueTheCashier Crafting: the "Vendor to AH" guide (0.51.0, Kim).
--
-- Items sold by vendors you have visited that sell for more on the
-- auction house: buy at the vendor, post on the auction house. The same
-- rules as the Task List's vendor flips (0.46.0): you must make at least
-- the flip markup (Crafting settings) over what you pay, after the cut and
-- the deposit, and items that rarely sell are left out.
-- The price paid is what the vendor asked when you last visited it
-- (recorded since 0.51.0), else the item's base vendor price. Click a row:
-- map pin to the vendor and the plan in chat.
-- Copyright (C) 2026 Kim. Licensed under the GNU GPL v3 or later; see LICENSE.
local _, ns = ...
local CM = CueTheCashier
local API = CM.API

local F = {}
ns.GuideFlip = F

local SHOW = 40

local function Money(c) return API.FormatMoney(math.floor((c or 0) + 0.5)) end

-- { { itemID, paid, post, profit, stack, vendor, rate }, ... } best first.
function F.List()
  local items = API.GetVendorItems and API.GetVendorItems() or {}
  local markup = math.max(ns.Merchant.FlipMarkup(), 0) / 100
  local cut = API.GetAuctionCutRate and API.GetAuctionCutRate() or 0.05
  local best = {}
  for _, e in ipairs(items) do
    local id = e.itemID
    local paid = e.price or (API.GetVendorBuyPrice and API.GetVendorBuyPrice(id))
    local lowest = paid and paid > 0 and API.GetPrice(id, "auction.min")
    if lowest and lowest > 0 then
      local rate = CM.Data and CM.Data.GetSaleRate and CM.Data:GetSaleRate(id)
      if not (rate and rate < (ns.Merchant.FLIP_MIN_SALE_RATE or 0.25)) then
        local deposit = (API.GetAuctionDeposit and API.GetAuctionDeposit(id, 1)) or 0
        local need = (paid * (1 + markup) + deposit) / (1 - cut)
        if lowest >= need then
          local profit = lowest * (1 - cut) - deposit - paid
          local stack = math.max(select(8, C_Item.GetItemInfo(id)) or 1, 1)
          local old = best[id]
          if not old or profit > old.profit then
            best[id] = { itemID = id, paid = paid, post = lowest, profit = profit, stack = stack,
              vendor = e.vendor, rate = rate }
          end
        end
      end
    end
  end
  local out = {}
  for _, f in pairs(best) do out[#out + 1] = f end
  table.sort(out, function(a, b) return a.profit * a.stack > b.profit * b.stack end)
  return out
end

local function Lines()
  local list = F.List()
  local lines = { { header = "Buy at a vendor, sell on the auction house", right = "per stack" } }
  if #list == 0 then
    lines[#lines + 1] = { left = "|cff808080Nothing found yet.|r" }
    lines[#lines + 1] = { left = "|cff808080Visit vendors (open their window once) and scan the auction house.|r" }
    return lines, ""
  end
  for i, f in ipairs(list) do
    if i > SHOW then break end
    local name = ns.Costs.ItemName(f.itemID)
    local tip = { name,
      { "Vendor", tostring(f.vendor) },
      { "Buy for", Money(f.paid) .. " each" },
      { "Post at", Money(f.post) .. " each" },
      { "Profit", Money(f.profit) .. " each" } }
    if f.rate then tip[#tip + 1] = { "Sale rate", ("%d%%"):format(math.floor(f.rate * 100 + 0.5)) } end
    tip[#tip + 1] = "Click: map pin to the vendor and the plan in chat."
    lines[#lines + 1] = { left = ("%s |cff808080- %s|r"):format(name, tostring(f.vendor)),
      right = Money(f.profit * f.stack), itemID = f.itemID,
      tip = tip,
      onClick = function()
        if API.PinVendor then API.PinVendor(f.itemID) end
        CM.Print(("Vendor to AH: buy %d %s at %s for %s each, post at %s each (%s profit)."):format(f.stack, name,
          tostring(f.vendor), Money(f.paid), Money(f.post), Money(f.profit * f.stack)))
      end }
  end
  return lines, ("%d items found. Prices from your last scan; check before you buy a lot."):format(#list)
end

ns.Guides.Register("flip", { title = "Vendor to AH", button = "Vendor to AH", order = 20, lines = Lines })
