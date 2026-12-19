-- CueTheCashier Crafting: queue timer on the cast bar (0.42.0).
--
-- When you craft several at once (our Craft button, Blizzard's Create or
-- Create All: anything that calls C_TradeSkillUI.CraftRecipe with a
-- count), a small label next to the cast bar shows how long the whole
-- batch takes: "01:00/02:00" = time spent so far / time for all of them.
-- The total is worked out from the cast time of the craft in progress, so
-- it corrects itself as it goes. It goes away when the batch is done or
-- stops (moving, Escape, out of reagents).
--
-- 0.66.0: the counting is the core's shared countdown (CM.Countdown); this
-- file only feeds it. The label reads "3/12 00:45/03:00". A craft click
-- while a batch runs (the game refuses it, e.g. clicking another row on
-- the Task List mid-batch) no longer replaces the batch: the new one only
-- counts once its first cast really begins. A stopped cast is checked a
-- few times for about a second before the timer gives up, and why it
-- stopped is always in /cmp log.
--
-- The label sits on Blizzard's player cast bar. When that bar isn't
-- shown (another addon draws its own), the label stands alone just above
-- the middle of the screen's bottom instead. No rules per addon.
-- Copyright (C) 2026 drmcfee. Licensed under the GNU GPL v3 or later; see LICENSE.
local _, ns = ...
local CM = CueTheCashier

local T = {}
ns.CraftTimer = T

local frame, label
local batch   -- { recipeID, count } the countdown is counting
local pending -- { recipeID, count, at } a craft click while a batch runs
local Update

local PENDING_MAX = 2   -- seconds a click waits for its cast to begin
local STOP_CHECKS = 5   -- re-checks after a stopped cast, 0.2 s apart (~1 s)

local cd = CM.Countdown.New("Craft timer", {
  onTick = function() Update() end,
  onStop = function(_, why, done, count)
    local b = batch
    batch = nil
    if frame then frame:Hide() end
    -- The whole batch is made: sound and/or screen message (0.47.0).
    if why == "done" and b and ns.CraftAlert then ns.Safe("Craft alert", ns.CraftAlert.Finished, b.recipeID, b.count) end
  end,
})
T.countdown = cd

local function CastBar()
  local bar = _G.PlayerCastingBarFrame or _G.CastingBarFrame
  if bar and bar.IsVisible and bar:IsVisible() then return bar end
end

local function Place()
  local bar = CastBar()
  label:ClearAllPoints()
  if bar then
    -- On the line of the bar's spell name when it has one, at the right.
    local dy = -2
    local text = bar.Text
    if text and text.GetCenter and bar.GetCenter then
      local _, ty = text:GetCenter()
      local _, by = bar:GetCenter()
      if ty and by then dy = ty - by end
    end
    if dy == -2 then
      label:SetPoint("TOPRIGHT", bar, "BOTTOMRIGHT", 0, dy)
    else
      label:SetPoint("RIGHT", bar, "RIGHT", -4, dy)
    end
  else
    label:SetPoint("BOTTOM", UIParent, "BOTTOM", 0, 190)
  end
  T.onBar = bar and true or false
end

-- The current cast: seconds left, cast length, spellID.
local function Cast()
  if not UnitCastingInfo then return nil end
  local _, _, _, startMS, endMS, _, _, _, spellID = UnitCastingInfo("player")
  if not (startMS and endMS) then return nil end
  return math.max(0, endMS / 1000 - GetTime()), (endMS - startMS) / 1000, spellID
end

-- The current cast, if it is our batch's recipe: seconds left, cast length.
local function CurrentCast()
  local left, length, spellID = Cast()
  if not left then return nil end
  if batch and spellID and spellID ~= batch.recipeID then return nil end
  return left, length
end

function Update()
  if not batch then return end
  local now = GetTime()
  if pending and now - pending.at > PENDING_MAX then
    CM.Log(("Craft timer: %d x recipe %s ignored (no cast began; the game refused the click)."):format(
      pending.count, tostring(pending.recipeID)))
    pending = nil
  end
  local left, length = CurrentCast()
  cd:SetStep(length, left)
  -- Nothing cast for a while: the batch has ended some other way.
  if left then batch.idle = nil
  else
    batch.idle = batch.idle or now
    if now - batch.idle > 3 then cd:Stop("no cast for 3 s") return end
  end
  if batch.count < 2 then label:SetText(""); return end
  local text = cd:Text()
  if not T.onBar then text = "Crafting " .. text end
  label:SetText(text)
end

local function Build()
  frame = CreateFrame("Frame", "CueTheCashierCraftTimer", UIParent)
  -- 0.48.0: HIGH drew under some cast bars (other addons draw their
  -- own, often at HIGH with a higher level), so the label was hidden. It
  -- draws above them now, with an outline so it reads on any bar.
  frame:SetFrameStrata("DIALOG")
  frame:SetFrameLevel(50)
  frame:SetSize(1, 1)
  frame:SetPoint("CENTER")
  label = frame:CreateFontString(nil, "OVERLAY", "GameFontHighlightSmall")
  local font, size = label:GetFont()
  if font then label:SetFont(font, size or 10, "OUTLINE") end
  T.label = label
  local placed = 0
  -- The countdown ticks the text; this only follows the cast bar.
  frame:SetScript("OnUpdate", function(_, dt)
    placed = placed + dt
    if placed > 1 then placed = 0; Place() end -- the cast bar can come and go
  end)
  frame:Hide()
end

function T.Stop(why)
  pending = nil
  cd:Stop(why)
end

local function Begin(recipeID, count)
  if not frame then Build() end
  batch = { recipeID = recipeID, count = count }
  cd:Start(count)
  if count < 2 then
    label:SetText("")
    frame:Show() -- still followed, so the done alert knows when it ends
    return
  end
  Place()
  Update()
  frame:Show()
  CM.Debug(("Craft timer: %d x recipe %d."):format(count, recipeID))
end

-- A batch was started (a craft click). Only batches of 2 or more get a
-- timer label; a single craft is still followed so the craft finished
-- alert (0.47.0, CraftAlert.lua) knows when it is done.
function T.Start(recipeID, count)
  count = math.max(1, math.floor(tonumber(count) or 1))
  if not recipeID then return end
  if batch and batch.recipeID == recipeID then
    -- 0.66.0: the same recipe again. While its cast runs the game refuses
    -- the click: the batch goes on. Between casts it is a new start.
    if CurrentCast() then
      CM.Debug(("Craft timer: recipe %d clicked again while casting; ignored."):format(recipeID))
      return
    end
    cd:Stop("started again")
  elseif batch then
    -- 0.66.0: a click while a batch runs waits until its cast begins.
    pending = { recipeID = recipeID, count = count, at = GetTime() }
    CM.Debug(("Craft timer: %d x recipe %d clicked while a batch runs; counted once its cast begins."):format(
      count, recipeID))
    return
  end
  Begin(recipeID, count)
end

-- UNIT_SPELLCAST_START for the player: a waiting click's cast really began.
function T.CastStarted(spellID)
  if not (pending and spellID == pending.recipeID) then return end
  local p = pending
  pending = nil
  if batch then cd:Stop("a new batch began") end
  Begin(p.recipeID, p.count)
end

function T.SpellDone(spellID)
  if not (batch and spellID == batch.recipeID) then return end
  cd:Done()
end

-- Interrupted or failed. A refused click (another recipe) is ignored;
-- for our recipe, the cast is looked for a few times for about a second
-- (the gap between two casts looks like a stop) before giving up.
function T.SpellStopped(spellID)
  if pending and spellID == pending.recipeID then
    CM.Debug(("Craft timer: recipe %d was refused; the batch goes on."):format(spellID))
    pending = nil
    return
  end
  if not (batch and spellID == batch.recipeID) then return end
  local b, tries = batch, 0
  local function Check()
    if batch ~= b then return end
    if CurrentCast() then return end -- casting again: still going
    tries = tries + 1
    if tries >= STOP_CHECKS then cd:Stop("cast interrupted") return end
    C_Timer.After(0.2, Check)
  end
  C_Timer.After(0.2, Check)
end

function T.Hook()
  if T.hooked or not (C_TradeSkillUI and C_TradeSkillUI.CraftRecipe) then return end
  T.hooked = true
  -- A post-hook: runs after Blizzard's function, changes nothing in it.
  hooksecurefunc(C_TradeSkillUI, "CraftRecipe", function(recipeID, count)
    ns.Safe("Craft timer", T.Start, recipeID, count)
  end)
end
