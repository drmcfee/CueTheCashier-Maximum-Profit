-- CueTheCashier: full auction house scan.
-- Uses C_AuctionHouse.ReplicateItems, which asks the server for a snapshot of
-- every auction at once. Blizzard allows this about once per 15 minutes per
-- account, so we track the cooldown ourselves.
-- 0.67.0: a scan the server never answered does not use up our timer (the
-- Scan button works again at once), results that come after our 60 second
-- note are still read, and an unfinished scan shows a raid-warning style
-- message so nobody trusts old prices by mistake.
-- Copyright (C) 2026 drmcfee. Licensed under the GNU GPL v3 or later; see LICENSE.
local _, ns = ...
local CM = CueTheCashier
local API = CM.API

local Scanner = {
  state = "idle",       -- idle | waiting | processing
  progress = 0,         -- 0..1 while processing
  callbacks = {},
}
ns.Scanner = Scanner

-- How many auctions to read per frame. Keeps the game from freezing on big
-- auction houses. Lower it if scanning stutters.
local ROWS_PER_FRAME = 1000
-- After this long without data we say so and free the Scan button.
local WAIT_TIMEOUT = 60
-- ...but keep listening this long after the request (or until the auction
-- house closes), in case the server is only slow.
local LATE_LISTEN = 5 * 60

function Scanner:OnChange(fn)
  self.callbacks[#self.callbacks + 1] = fn
end

local function Notify(self)
  for _, fn in ipairs(self.callbacks) do fn(self.state, self.progress) end
end

-- The cooldown is account-wide saved data, so the core keeps it.
function Scanner:CooldownRemaining()
  return API.GetFullScanCooldown()
end

function Scanner:CooldownText()
  return CM.FullScanCooldownText()
end

-- Big text in the middle of the screen with the raid warning sound, plus a
-- chat line so it can be read again later.
local function Warn(text)
  CM.Print("|cffff4040" .. text .. "|r")
  if RaidNotice_AddMessage and RaidWarningFrame then
    RaidNotice_AddMessage(RaidWarningFrame, text, { r = 1, g = 0.25, b = 0.25 })
  elseif UIErrorsFrame then
    UIErrorsFrame:AddMessage(text, 1, 0.25, 0.25)
  end
  local sound = (SOUNDKIT and SOUNDKIT.RAID_WARNING) or 8959
  pcall(PlaySound, sound, "Master")
end
Scanner.Warn = Warn

local function StopListening(self)
  self.listening = nil
  ns.module:UnregisterEvent("REPLICATE_ITEM_LIST_UPDATE")
end

-- The server sent nothing: give our timer back and say the data is old.
function Scanner:NoAnswer(why)
  CueTheCashierDB.lastFullScan = self.prevMark or 0
  self.timeouts = (self.timeouts or 0) + 1
  self.firstTimeoutAt = self.firstTimeoutAt or self.markedAt
  CM.Debug(("Full scan: no answer (%s), try %d in a row. Our timer was given back."):format(why, self.timeouts))
  Warn("Full scan did not finish: prices are NOT up to date.")
  if self.timeouts >= 2 then
    local left = (self.firstTimeoutAt or 0) + CM.FULL_SCAN_COOLDOWN - time()
    local hint = left > 0 and ("%d:%02d"):format(math.floor(left / 60), left % 60) or "now"
    CM.Print(("No answer %d times in a row. The server may still be holding back full scans; "
      .. "15 minutes after your first try would be in %s. You can still try again."):format(self.timeouts, hint))
  else
    CM.Print("You can press Full Scan again now.")
  end
end

function Scanner:CanScan(force)
  if self.state ~= "idle" then return false, "A scan is already running." end
  if not (AuctionHouseFrame and AuctionHouseFrame:IsShown()) then
    return false, "Open the auction house first."
  end
  if not (C_AuctionHouse and C_AuctionHouse.ReplicateItems) then
    return false, "This client has no full-scan API (C_AuctionHouse.ReplicateItems)."
  end
  if self:CooldownRemaining() > 0 and not force then
    return false, "Full scan is on cooldown for " .. self:CooldownText() .. "."
  end
  return true
end

-- Must be called from a player click (Blizzard rule for AH actions).
-- (0.49.0: the debug-only "force" that skipped our 15 minute timer is gone.)
function Scanner:Start()
  local force = false
  -- The log no longer opens by itself (0.42.0): /cmp log shows it.
  CM.Debug("--- Full scan" .. (force and " (forced, our timer skipped)" or "") .. " ---")
  local ok, why = self:CanScan(force)
  if not ok then CM.Print(why); return false end

  self.state = "waiting"
  self.progress = 0
  self.startedAt = GetTime()
  self.prevMark = CueTheCashierDB.lastFullScan or 0
  CM.MarkFullScan()
  self.markedAt = CueTheCashierDB.lastFullScan
  self.listening = self.startedAt
  ns.module:RegisterEvent("REPLICATE_ITEM_LIST_UPDATE", Scanner.OnReplicateUpdate)
  CM.Debug("Calling C_AuctionHouse.ReplicateItems()")
  C_AuctionHouse.ReplicateItems()
  CM.Print("Full scan requested. This can take a few seconds.")
  Notify(self)

  local startedAt = self.startedAt
  C_Timer.After(WAIT_TIMEOUT, function()
    if self.state ~= "waiting" or self.startedAt ~= startedAt then return end
    -- No usable answer event. Read the list directly in case the data is
    -- there anyway.
    local _, n = CM.Try("GetNumReplicateItems() after timeout", C_AuctionHouse.GetNumReplicateItems)
    if (tonumber(n) or 0) > 0 then
      self:Process()
    else
      -- Free the button but keep the event: late data is still read.
      self.state = "idle"
      self.progress = 0
      self:NoAnswer("no data after " .. WAIT_TIMEOUT .. " s")
      Notify(self)
    end
  end)
  C_Timer.After(LATE_LISTEN, function()
    if self.listening == startedAt and self.state == "idle" then
      CM.Debug("Full scan: stopped listening for late results.")
      StopListening(self)
    end
  end)
  return true
end

function Scanner:Stop()
  StopListening(self)
  self.state = "idle"
  self.progress = 0
  self.results = nil
  Notify(self)
end

-- Reads auctions in chunks, keeping the lowest buyout per single item.
local ProcessUnsafe
function Scanner:Process()
  local ok, err = pcall(ProcessUnsafe, self)
  if not ok then
    CM.Print("Full scan crashed while reading results: " .. tostring(err))
    self:Stop()
    Warn("Full scan did not finish: prices are NOT up to date.")
  end
end

function ProcessUnsafe(self)
  StopListening(self)
  self.state = "processing"
  local total = C_AuctionHouse.GetNumReplicateItems() or 0
  CM.Debug("Reading replicate list, GetNumReplicateItems() = " .. tostring(total))
  if total > 0 then
    CM.Debug("First row:", { C_AuctionHouse.GetReplicateItemInfo(0) })
    CM.Debug("First row link: " .. tostring(C_AuctionHouse.GetReplicateItemLink
      and C_AuctionHouse.GetReplicateItemLink(0)))
  end
  local stats = { noID = 0, idFromLink = 0, notAllInfo = 0, bidOnly = 0 }
  self.stats = stats
  local results = {}
  self.results = results
  local index = 0 -- replicate indexes start at 0

  local Step
  local function StepUnsafe()
    local last = math.min(index + ROWS_PER_FRAME, total) - 1
    for i = index, last do
      -- Returns: name, texture, count, qualityID, usable, level, levelType,
      -- minBid, minIncrement, buyoutPrice, bidAmount, highBidder, bidderName,
      -- owner, ownerFullName, saleStatus, itemID, hasAllInfo
      local name, _, count, quality, _, level, _, _, _, buyout, _, _, _, owner, _, _, itemID, hasAllInfo =
        C_AuctionHouse.GetReplicateItemInfo(i)
      if not hasAllInfo then stats.notAllInfo = stats.notAllInfo + 1 end
      if not itemID then
        -- Item data not loaded yet: the link may still carry the ID.
        local link = C_AuctionHouse.GetReplicateItemLink and C_AuctionHouse.GetReplicateItemLink(i)
        itemID = link and tonumber(link:match("item:(%d+)"))
        if itemID then stats.idFromLink = stats.idFromLink + 1
        else stats.noID = stats.noID + 1 end
      end
      if not buyout or buyout <= 0 then stats.bidOnly = stats.bidOnly + 1 end
      -- Bid-only auctions have buyout 0 and are skipped.
      -- GUESS: buyoutPrice is for the whole stack, as on retail.
      if itemID and buyout and buyout > 0 then
        count = (count and count > 0) and count or 1
        local r = results[itemID]
        if not r then
          r = { prices = {}, owners = {}, sellers = 0 }
          results[itemID] = r
        end
        local p = r.prices
        p[#p + 1] = math.floor(buyout / count)
        p[#p + 1] = count
        if owner and owner ~= "" and not r.owners[owner] then
          r.owners[owner] = true
          r.sellers = r.sellers + 1
        end
        if hasAllInfo and not r.info and name then
          r.info = { name = name, quality = quality, level = level }
        end
      end
    end
    index = last + 1
    self.progress = total > 0 and index / total or 1
    Notify(self)
    if index < total then
      C_Timer.After(0, Step)
    else
      self:Finish(results, total)
    end
  end
  Step = function()
    if self.results ~= results then return end -- stopped or restarted
    local ok, err = pcall(StepUnsafe)
    if not ok then
      CM.Print("Full scan crashed while reading row " .. index .. ": " .. tostring(err))
      self:Stop()
      Warn("Full scan did not finish: prices are NOT up to date.")
    end
  end
  Step()
end

function Scanner:Finish(results, total)
  for _, r in pairs(results) do r.owners = nil end -- not saved
  local count = API.RecordScan(results, "full", total)
  CM.Print(("Scan done: %d auctions, %d different items."):format(total, count))
  self.timeouts = 0
  self.firstTimeoutAt = nil
  if self.stats then
    CM.Debug(("Rows without full item info: %d. IDs taken from link: %d. Rows with no ID at all (skipped): %d. Bid-only rows (skipped): %d.")
      :format(self.stats.notAllInfo, self.stats.idFromLink, self.stats.noID, self.stats.bidOnly))
  end
  self.results = nil
  self.state = "idle"
  self.progress = 1
  Notify(self)
end

-- Events (registered through the module, see Module.lua).
function Scanner.OnReplicateUpdate()
  local n = C_AuctionHouse.GetNumReplicateItems() or 0
  CM.Debug("REPLICATE_ITEM_LIST_UPDATE, GetNumReplicateItems() = " .. n)
  local late = Scanner.state == "idle" and Scanner.listening ~= nil
  if Scanner.state ~= "waiting" and not late then return end
  if n > 0 then
    if late then
      -- The server answered after all, so it did use up the 15 minutes.
      CueTheCashierDB.lastFullScan = Scanner.markedAt or time()
      Scanner.timeouts = 0
      Scanner.firstTimeoutAt = nil
      CM.Print("Full scan results came in late, reading them now.")
    end
    Scanner:Process()
  else
    -- GUESS: an empty first answer can come before the real data.
    CM.Debug("List is empty, waiting for another update.")
  end
end

function Scanner.OnAuctionHouseClosed()
  local state = Scanner.state
  if state ~= "idle" then
    Scanner:Stop()
    if state == "waiting" then
      Scanner:NoAnswer("auction house closed")
    else
      Warn("Full scan did not finish (auction house closed): prices are NOT up to date.")
    end
  elseif Scanner.listening then
    StopListening(Scanner)
  end
end
