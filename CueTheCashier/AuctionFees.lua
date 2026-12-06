-- CueTheCashier: auction house fees.
--
-- Forever (seen by a tester, 25 Nov): the auction house keeps 5% of a sale.
-- Deposit (28 Nov, 0.48.0): 5% of the item's vendor sell price for
-- every 2 hours the auction runs: 2 hours 5%, 8 hours 20%, 24 hours 60%.
-- A neutral (goblin) auction house asks 5 times that (25% per 2 hours).
-- Its cut of 15% is the classic rate and still a guess.
--
-- Which kind of auction house you use is noticed when one opens and
-- remembered, so prices away from the auction house use the last one.
--
-- Price sources: auction.cut (market value x cut) and auction.deposit
-- (vendor sell price x deposit rate), per item.
-- Copyright (C) 2026 drmcfee. Licensed under the GNU GPL v3 or later; see LICENSE.
local _, CM = ...

local Fees = {}
CM.Fees = Fees

Fees.CUT = 0.05
Fees.NEUTRAL_CUT = 0.15 -- not checked on Forever yet
Fees.DEPOSIT_PER_2H = 0.05
Fees.NEUTRAL_DEPOSIT_TIMES = 5

-- Places with a neutral auction house (English and their sub zones).
local NEUTRAL_ZONES = { ["Booty Bay"] = true, ["Gadgetzan"] = true, ["Everlook"] = true }

-- true when the auction house in front of you is a neutral one.
function Fees.DetectNeutral()
  local faction = UnitFactionGroup and UnitFactionGroup("npc")
  if faction == "Alliance" or faction == "Horde" then return false end
  local sub = GetSubZoneText and GetSubZoneText() or ""
  local zone = GetZoneText and GetZoneText() or ""
  if NEUTRAL_ZONES[sub] or NEUTRAL_ZONES[zone] then return true end
  -- A neutral NPC outside the known towns counts as neutral too.
  return faction == "Neutral"
end

function Fees.IsNeutral() return CM.Settings().lastAHNeutral == true end

function Fees.CutRate() return Fees.IsNeutral() and Fees.NEUTRAL_CUT or Fees.CUT end
-- Hours of a duration: the game's index (1, 2, 3), an operation's
-- "short"/"medium"/"long" (or the old "12"/"24"/"48"), or hours (8, 24).
local HOURS = { [1] = 2, [2] = 8, [3] = 24, short = 2, medium = 8, long = 24,
  ["1"] = 2, ["2"] = 8, ["3"] = 24, ["12"] = 2, ["24"] = 8, ["48"] = 24, [8] = 8, [24] = 24 }

-- The duration an item is posted for: its Posting operation's, else 2 hours.
function Fees.ItemHours(itemID)
  if itemID and CM.Operations and CM.Operations.ForItem then
    local ok, _, s = pcall(CM.Operations.ForItem, itemID, "post")
    if ok and s and HOURS[s.duration] then return HOURS[s.duration] end
  end
  return 2
end

function Fees.Hours(duration, itemID)
  return HOURS[duration] or HOURS[tostring(duration or "")] or Fees.ItemHours(itemID)
end

-- Share of the vendor sell price paid as deposit for one auction.
function Fees.DepositRate(duration, itemID)
  local rate = Fees.DEPOSIT_PER_2H * Fees.Hours(duration, itemID) / 2
  if Fees.IsNeutral() then rate = rate * Fees.NEUTRAL_DEPOSIT_TIMES end
  return rate
end

-- Deposit for a stack (copper). duration: see Fees.Hours; nil = the item's
-- Posting operation's duration (2 hours without one).
function Fees.Deposit(itemID, count, duration)
  local sell = CM.Data:GetVendorPrice(itemID)
  if not sell then return nil end
  return math.floor(sell * (count or 1) * Fees.DepositRate(duration, itemID) + 0.5)
end

CM.RegisterEvent(Fees, "AUCTION_HOUSE_SHOW", function()
  local neutral = Fees.DetectNeutral()
  CM.Settings().lastAHNeutral = neutral
  CM.Debug(("Auction house: %s (cut %d%%)"):format(neutral and "neutral" or "faction", Fees.CutRate() * 100))
end)

local API = CM.API
API.GetAuctionCutRate = Fees.CutRate         -- () -> 0.05 or 0.15 (minor 8)
API.GetAuctionDepositRate = Fees.DepositRate -- ([duration], [itemID]) -> share of vendor price (minor 8; duration minor 17)
API.IsNeutralAuctionHouse = Fees.IsNeutral   -- () -> bool, last auction house opened (minor 8)
API.GetAuctionDeposit = Fees.Deposit         -- (itemID, [count], [duration]) -> copper (minor 8; duration minor 17)

API.RegisterPriceSource("auction.cut", { label = "Auction house cut",
  get = function(id)
    local v = API.GetPrice(id, "auction.market")
    return v and math.floor(v * Fees.CutRate() + 0.5)
  end,
  description = "What the auction house keeps when one sells at market value (5%, 15% at a neutral auction house)." })
API.RegisterPriceSource("auction.deposit", { label = "Auction deposit",
  get = function(id) return Fees.Deposit(id, 1) end,
  description = "Deposit to post one for its Posting operation's duration, lost if it doesn't sell: 5% of the vendor sell price per 2 hours (5 times that at a neutral auction house)." })
