-- CueTheCashier Crafting: craft finished alert (0.47.0, Kim).
--
-- When a craft run you started is done (the whole batch: Create All, our
-- Task List click, Create with a count; a single craft counts as a batch
-- of one), CueTheCashier can play a sound and show a message in the middle
-- of the screen, in the game's own raid warning style. Both are set on the
-- Settings tab (Crafting) and each can be turned off on its own. Picking a
-- sound plays it, so you hear what you chose. A batch that stops early
-- (moving, Escape, out of reagents) gives no alert.
-- The finish itself is seen by CraftTimer.lua (it counts the casts of the
-- batch's recipe).
-- GUESS: the sound kit numbers below are the game's own (SOUNDKIT names are
-- used when the client has them); needs a listen on Forever.
-- Copyright (C) 2026 Kim. Licensed under the GNU GPL v3 or later; see LICENSE.
local _, ns = ...
local CM = CueTheCashier

local A = {}
ns.CraftAlert = A

-- { key, name shown in the menu, SOUNDKIT name, fallback number }
A.SOUNDS = {
  { "readycheck", "Ready check", "READY_CHECK", 8960 },
  { "raidwarning", "Raid warning", "RAID_WARNING", 8959 },
  { "levelup", "Level up", "LEVELUPSOUND", 888 },
  { "quest", "Quest complete", "IG_QUEST_LIST_COMPLETE", 878 },
  { "coins", "Coins", "LOOT_WINDOW_COIN_SOUND", 120 },
  { "alarm", "Alarm clock", "ALARM_CLOCK_WARNING_3", 12889 },
  { "auction", "Auction house bell", "AUCTION_WINDOW_OPEN", 5274 },
}
local DEFAULT_SOUND = "readycheck"

local function S() return ns.db.settings end

-- Saved choice: a key from A.SOUNDS or "off".
function A.Sound()
  local v = S().craftDoneSound
  if v == "off" then return "off" end
  for _, s in ipairs(A.SOUNDS) do if s[1] == v then return v end end
  return DEFAULT_SOUND
end

function A.Visual() return S().craftDoneVisual ~= false end

function A.Options()
  local out = { { "off", "Off" } }
  for _, s in ipairs(A.SOUNDS) do out[#out + 1] = { s[1], s[2] } end
  return out
end

function A.Play(key)
  key = key or A.Sound()
  if key == "off" or not PlaySound then return end
  for _, s in ipairs(A.SOUNDS) do
    if s[1] == key then
      local id = (SOUNDKIT and SOUNDKIT[s[3]]) or s[4]
      -- "Master" so it is heard with game sounds turned down.
      pcall(PlaySound, id, "Master")
      return
    end
  end
end

function A.SetSound(key)
  S().craftDoneSound = key
  A.Play(key) -- the preview
end

local function Show(text)
  local color = ChatTypeInfo and ChatTypeInfo["RAID_WARNING"]
  if RaidNotice_AddMessage and RaidWarningFrame then
    RaidNotice_AddMessage(RaidWarningFrame, text, color or { r = 1, g = 0.82, b = 0 })
  elseif UIErrorsFrame then
    UIErrorsFrame:AddMessage(text, 1, 0.82, 0)
  end
  -- Blinks the game's taskbar icon when the game is in the background.
  if FlashClientIcon then pcall(FlashClientIcon) end
end

-- From CraftTimer: the batch of count x recipeID is done.
function A.Finished(recipeID, count)
  local r = ns.db.recipes and ns.db.recipes[recipeID]
  local name = r and r.name or ("recipe " .. tostring(recipeID))
  CM.Debug(("Craft alert: %d x %s done."):format(count or 1, name))
  A.Play()
  if A.Visual() then
    Show(("Crafting done: %d x %s"):format(count or 1, name))
  end
end
