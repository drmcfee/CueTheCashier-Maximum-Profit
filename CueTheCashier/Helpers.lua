-- CueTheCashier: small shared helpers (0.62.0), so each window doesn't
-- carry its own copy.
--   CM.WhenItemKeyReady(itemKey, fn, timeout): the auction house drops a
--     search for an item it hasn't loaded yet (seen on Forever). This calls
--     fn(loaded) once the item key's info is there, or after timeout
--     seconds anyway (loaded = false). Returns a function that cancels it.
--   CM.OnItemClick(frame, fn, mods): Shift-click (or Ctrl-click with
--     mods = "shift|ctrl") an item link anywhere while frame is visible:
--     fn(link, itemID, location). One hook for every window.
-- Copyright (C) 2026 drmcfee. Licensed under the GNU GPL v3 or later; see LICENSE.
local _, CM = ...

-- ------------------------------------------------------------------
-- Waiting for the auction house to know an item
-- ------------------------------------------------------------------
local keyWaits = {}

local function RunKeyWait(w, loaded)
  if w.done then return end
  w.done = true
  for i = #keyWaits, 1, -1 do if keyWaits[i] == w then table.remove(keyWaits, i) end end
  local ok, err = pcall(w.fn, loaded)
  if not ok and CM.Log then CM.Log("Item key wait ERROR: " .. tostring(err)) end
end

function CM.WhenItemKeyReady(itemKey, fn, timeout)
  local info = itemKey and C_AuctionHouse and C_AuctionHouse.GetItemKeyInfo
    and C_AuctionHouse.GetItemKeyInfo(itemKey)
  local w = { itemID = itemKey and itemKey.itemID, fn = fn }
  if info then
    RunKeyWait(w, true)
    return function() end
  end
  keyWaits[#keyWaits + 1] = w
  C_Timer.After(timeout or 2, function() RunKeyWait(w, false) end)
  return function()
    w.done = true
    for i = #keyWaits, 1, -1 do if keyWaits[i] == w then table.remove(keyWaits, i) end end
  end
end

CM.RegisterEvent("ItemKeyWait", "ITEM_KEY_ITEM_INFO_RECEIVED", function(_, itemID)
  for i = #keyWaits, 1, -1 do
    local w = keyWaits[i]
    if w and w.itemID == itemID then RunKeyWait(w, true) end
  end
end)

-- ------------------------------------------------------------------
-- Shift-/Ctrl-click an item anywhere
-- ------------------------------------------------------------------
local clickers, hooked = {}, false

local function OnModifiedClick(link, location)
  if type(link) ~= "string" then return end
  local shift, ctrl = IsShiftKeyDown and IsShiftKeyDown(), IsControlKeyDown and IsControlKeyDown()
  if not (shift or ctrl) then return end
  local itemID = CM.ParseItemID and CM.ParseItemID(link)
  for _, c in ipairs(clickers) do
    if c.frame:IsVisible() and (shift or (ctrl and c.ctrl)) then
      local ok, err = pcall(c.fn, link, itemID, location)
      if not ok and CM.Log then CM.Log("Item click ERROR: " .. tostring(err)) end
    end
  end
end

function CM.OnItemClick(frame, fn, mods)
  clickers[#clickers + 1] = { frame = frame, fn = fn, ctrl = mods and mods:find("ctrl") ~= nil }
  if not hooked and HandleModifiedItemClick and hooksecurefunc then
    hooked = true
    hooksecurefunc("HandleModifiedItemClick", OnModifiedClick)
  end
end
