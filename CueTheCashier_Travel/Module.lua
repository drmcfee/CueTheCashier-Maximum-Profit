-- CueTheCashier Travel: the module object (0.49.0, Kim).
--
-- Finding the way: vendors you have visited and map pins to them. It was
-- part of CueTheCashier_Crafting (Vendors.lua) up to 0.48.0 and got its own
-- load-on-demand folder because it will grow: vendor routes, vendors that
-- sell rare recipes, crate turn-in points.
-- It loads the first time a merchant window opens, or when another part of
-- CueTheCashier asks for a vendor (CueTheCashier.API.GetNearestVendor,
-- PinVendor, ReportVendors).
--
-- Saved: CueTheCashierTravelDB = { vendors = { [npcID] = vendor } }.
-- The vendors CueTheCashier_Crafting saved before (CueTheCashierCraftingDB
-- .vendors) are copied in once; the old copy is left where it was.
-- Copyright (C) 2026 Kim. Licensed under the GNU GPL v3 or later; see LICENSE.
local ADDON_NAME, ns = ...
local CM = CueTheCashier

local Module = CM:NewModule("Travel", { addon = ADDON_NAME, api = 1 })
ns.module = Module

-- Merges the old Crafting list in: a vendor we don't have, or saw longer
-- ago, comes from there. Nothing is ever replaced by an empty list.
local function AdoptCraftingVendors(db)
  if db.vendorsAdopted then return end
  local old = type(CueTheCashierCraftingDB) == "table" and CueTheCashierCraftingDB.vendors
  if type(old) ~= "table" then return end
  local n = 0
  for id, v in pairs(old) do
    local mine = db.vendors[id]
    if type(v) == "table" and (not mine or (v.seen or 0) > (mine.seen or 0)) then
      db.vendors[id] = v
      n = n + 1
    end
  end
  db.vendorsAdopted = time()
  if n > 0 then CM.Log(("Travel: %d vendors copied from the Crafting module's saved list."):format(n)) end
end

function ns.DB()
  if type(CueTheCashierTravelDB) ~= "table" then CueTheCashierTravelDB = {} end
  local db = CueTheCashierTravelDB
  db.vendors = type(db.vendors) == "table" and db.vendors or {}
  AdoptCraftingVendors(db)
  ns.db = db
  return db
end

function Module:OnInitialize()
  ns.DB()
end

function Module:OnEnable()
  -- Remember every merchant you open (shortly after, so its item list is in).
  self:RegisterEvent("MERCHANT_SHOW", function()
    C_Timer.After(0.5, function() CM.Try("Record vendor", ns.Vendors.Record) end)
  end)
  self:RegisterCommand("vendors", function() ns.Vendors.ShowReport() end, "/cmp vendors")
end
