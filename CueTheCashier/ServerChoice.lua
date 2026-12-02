-- CueTheCashier: region and server type by hand, the first-run check, and
-- a report to copy when the game told us something else (0.48.0, Kim).
--
-- The region and server type are read from the game (Core.lua). In case
-- that is ever wrong, Settings > Advanced has Region and Server type, both
-- "Auto" by default. Picking something else than what was read shows a
-- report you can copy and paste on GitHub or CurseForge, so the reading
-- can be fixed. A pick takes effect after /reload: prices, ledger and
-- profiles are saved per server, so the picked server's data is used from
-- then on. Nothing is moved or deleted; Auto brings the old data back.
--
-- First run: once per account, a small window says what was read and
-- where to change it.
-- Copyright (C) 2026 Kim. Licensed under the GNU GPL v3 or later; see LICENSE.
local _, CM = ...
local API = CM.API

local SC = {}
CM.ServerChoice = SC

local function S() return CM.Settings() end

function SC.Detected()
  return CM.DetectedRegion() or "?", CM.ServerType() or "?"
end

-- Raw values, for the report.
local function Raw()
  local out = {}
  local function Add(label, fn, ...)
    local ok, v = pcall(fn, ...)
    out[#out + 1] = ("%s = %s"):format(label, ok and tostring(v) or "error")
  end
  Add("GetCurrentRegionName()", function() return GetCurrentRegionName and GetCurrentRegionName() end)
  Add("GetCurrentRegion()", function() return GetCurrentRegion and GetCurrentRegion() end)
  Add("GetForeverExperiencePreset()", function() return CM.ServerID() end)
  local enum = Enum and Enum.GameRule
  for _, rule in ipairs({ "HardcoreRuleset", "RPRuleset", "PvPRuleset" }) do
    Add(rule, function()
      if not (C_GameRules and C_GameRules.IsGameRuleActive and enum and enum[rule] ~= nil) then return "n/a" end
      return C_GameRules.IsGameRuleActive(enum[rule])
    end)
  end
  Add("IsSelfFoundAllowed()", function() return C_GameRules and C_GameRules.IsSelfFoundAllowed and C_GameRules.IsSelfFoundAllowed() end)
  return table.concat(out, "\n")
end

function SC.Report()
  local region, kind = SC.Detected()
  local s = S()
  local pickRegion = (s.serverRegion and s.serverRegion ~= "auto") and s.serverRegion or region
  local pickType = (s.serverType and s.serverType ~= "auto") and s.serverType or kind
  return ("CueTheCashier %s: the addon detected %s / %s but the player selected %s / %s.\n%s"):format(
    CM.version, region, kind, pickRegion, pickType, Raw())
end

-- A window with text you can select and copy (Ctrl+C).
local copyFrame
function SC.ShowCopy(intro, text)
  local skin = CM.Skins:Get()
  if not copyFrame then
    local f = CreateFrame("Frame", "CueTheCashierReportFrame", UIParent, skin.windowTemplate)
    CM.Skins:ApplyWindow(f)
    f:SetFrameStrata("DIALOG")
    f:SetToplevel(true)
    f:SetSize(460, 250)
    f:SetPoint("TOP", 0, -140)
    f:EnableMouse(true)
    f:SetMovable(true)
    f:RegisterForDrag("LeftButton")
    f:SetScript("OnDragStart", f.StartMoving)
    f:SetScript("OnDragStop", f.StopMovingOrSizing)
    local top = CM.Skins:SetupWindow(f, "CueTheCashier")
    f.intro = f:CreateFontString(nil, "OVERLAY", "GameFontHighlight")
    f.intro:SetPoint("TOPLEFT", 16, -(top + 4))
    f.intro:SetPoint("TOPRIGHT", -16, -(top + 4))
    f.intro:SetJustifyH("LEFT")
    local scroll = CreateFrame("ScrollFrame", nil, f, "UIPanelScrollFrameTemplate")
    scroll:SetPoint("TOPLEFT", 16, -(top + 46))
    scroll:SetPoint("BOTTOMRIGHT", -34, 44)
    local edit = CreateFrame("EditBox", nil, scroll)
    edit:SetMultiLine(true)
    edit:SetAutoFocus(false)
    edit:SetFontObject(skin.fontLog or "ChatFontSmall")
    edit:SetWidth(400)
    edit:SetScript("OnEscapePressed", function(self) self:ClearFocus(); f:Hide() end)
    -- Read only: typing puts the report back.
    edit:SetScript("OnTextChanged", function(self, user) if user then self:SetText(f.report or "") self:HighlightText() end end)
    scroll:SetScrollChild(edit)
    f.edit = edit
    local close = CreateFrame("Button", nil, f, skin.buttonTemplate)
    close:SetSize(90, 22)
    close:SetPoint("BOTTOMRIGHT", -14, 12)
    close:SetText(CLOSE or "Close")
    close:SetScript("OnClick", function() f:Hide() end)
    CM.CloseOnEscape(f)
    copyFrame = f
  end
  local f = copyFrame
  f.report = text
  f.intro:SetText(intro)
  f.edit:SetText(text)
  f:Show()
  f:Raise()
  f.edit:SetFocus()
  f.edit:HighlightText()
end

local function Changed()
  local region, kind = SC.Detected()
  local s = S()
  local differs = (s.serverRegion and s.serverRegion ~= "auto" and s.serverRegion ~= region)
    or (s.serverType and s.serverType ~= "auto" and s.serverType ~= kind)
  CM.Print("Region / server type changed. Type /reload to use that server's prices.")
  if differs then
    SC.ShowCopy("Thanks! The game told us something else. Please copy this (Ctrl+C) and paste it in a bug report on GitHub or CurseForge, so we can fix the detection:",
      SC.Report())
  end
end

local function Options(list)
  local out = { { "auto", "Auto" } }
  for _, v in ipairs(list) do out[#out + 1] = { v, v } end
  return out
end

API.RegisterSettings("general", { settings = {
  { type = "choice", label = "Region (after /reload)", advanced = true,
    tooltip = "Auto = what the game says. Only change it if CueTheCashier got it wrong; prices are saved per region and server type.",
    options = function() return Options(CM.REGIONS) end,
    get = function() return S().serverRegion or "auto" end,
    set = function(v) S().serverRegion = v ~= "auto" and v or nil; Changed() end },
  { type = "choice", label = "Server type (after /reload)", advanced = true,
    tooltip = "Auto = read from the server's rules (Normal, PvP, Roleplay, Roleplay PvP, Hardcore). Only change it if CueTheCashier got it wrong.",
    options = function() return Options(CM.SERVER_TYPES) end,
    get = function() return S().serverType or "auto" end,
    set = function(v) S().serverType = v ~= "auto" and v or nil; Changed() end },
} })

-- First run, part 2 (0.49.0, Kim): how much item tooltips show. Asked
-- once per account, also to players who saw part 1 in an older version.
local function TooltipQuestion()
  local s = S()
  if s.tooltipSetupShown then return end
  s.tooltipSetupShown = 1
  local function Pick(level)
    CM.SetTooltipDetail(level)
    CM.Print("Item tooltips: " .. level .. ". Settings > Item tooltips turns single lines on or off.")
  end
  CM.Choose("How much should CueTheCashier add to item tooltips?\n\n|cffffd100Short|r: lowest price and market value.\n|cffffd100Normal|r: also the 30-day average, how well it sells and disenchant value.\n|cffffd100Full|r: everything, also 7-day average, region prices and disenchant materials.\n\nYou can change single lines later in Settings > Item tooltips.", {
    { "Short", function() Pick("short") end },
    { "Normal", function() Pick("normal") end },
    { "Full", function() Pick("full") end },
  })
end

-- First run: say what was detected, once per account.
local function Guide()
  local s = S()
  if s.serverGuideShown then TooltipQuestion() return end
  s.serverGuideShown = 1
  local region, kind = SC.Detected()
  CM.Choose(("Welcome to CueTheCashier!\n\nWe detected that you play in |cffffd100%s|r on a |cffffd100%s|r server. Prices are saved for that server.\n\nIf that's wrong, change Region and Server type in Settings > Advanced, and please report it on CurseForge or GitHub.")
    :format(region, kind), {
      { "That's right", function() TooltipQuestion() end },
      { "Open settings", function()
        if CM.MainWindow then CM.MainWindow:Show("settings") end
        TooltipQuestion()
      end },
    })
end

CM.RegisterEvent(SC, "PLAYER_LOGIN", function()
  if C_Timer and C_Timer.After then
    C_Timer.After(6, function() CM.Try("Server guide", Guide) end)
  end
end)

API.GetServerChoice = function() return S().serverRegion or "auto", S().serverType or "auto" end -- (minor 17)
API.SetServerChoice = function(region, kind) -- (minor 17) nil or "auto" = detect
  S().serverRegion = (region and region ~= "auto") and region or nil
  S().serverType = (kind and kind ~= "auto") and kind or nil
end
