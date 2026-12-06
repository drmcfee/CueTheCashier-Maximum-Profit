-- CueTheCashier: the Control Center (0.50.0).
--
-- Click the minimap button (right-click before 0.54.0): one small window with the everyday
-- tools, so nothing has to live in the profession window (other addons
-- replace or hide that window). It is a list of sections; each section is
-- a list of rows, and a row is a line of text with buttons on the right.
--
-- The core adds "Auction house" (last scan, Scan now) and "Tools" (Destroy,
-- Ledger, Settings, Log). Modules add their own sections through
--   CueTheCashier.API.RegisterControlSection(key, { title, order,
--     rows = function() return { row, ... } end })
--   row = { text = "...", tip = "...", buttons = { { text, tip, onClick = function(mouseButton, button) end,
--           enabled = true, width = 80, rightClick = true }, ... } }
-- rows() is called every time the window is drawn (on show, once a second,
-- and on API.RefreshControlCenter()), so it always shows the current state.
-- Rows keep their place: the window only grows or shrinks at the bottom.
-- Copyright (C) 2026 drmcfee. Licensed under the GNU GPL v3 or later; see LICENSE.
local _, CM = ...
local API = CM.API

local C = {}
CM.ControlCenter = C

local sections = {}
local WIDTH = 440
local ROW = 24
local HEADER = 22

function API.RegisterControlSection(key, info) -- (minor 19)
  assert(type(key) == "string" and type(info) == "table" and type(info.rows) == "function",
    "RegisterControlSection(key, { title, order, rows = function })")
  sections[key] = { key = key, title = info.title or key, order = info.order or 50, rows = info.rows }
  if C.frame and C.frame:IsShown() then C.Refresh() end
end

function API.RefreshControlCenter() -- (minor 19)
  if C.frame and C.frame:IsShown() then C.Refresh() end
end

local frame
local pool = { headers = {}, labels = {}, buttons = {} }

local function Build()
  local skin = CM.Skins:Get()
  local f = CreateFrame("Frame", "CueTheCashierControlCenter", UIParent, skin.windowTemplate)
  CM.Skins:ApplyWindow(f)
  f:SetSize(WIDTH, 200)
  f:SetPoint("TOPRIGHT", UIParent, "TOPRIGHT", -220, -200)
  CM.Raisable(f)
  f:SetMovable(true)
  f:EnableMouse(true)
  f:SetClampedToScreen(true)
  f:RegisterForDrag("LeftButton")
  f:SetScript("OnDragStart", f.StartMoving)
  f:SetScript("OnDragStop", function(self)
    self:StopMovingOrSizing()
    local p, _, rp, x, y = self:GetPoint(1)
    CM.Settings().controlPos = { p, rp, x, y }
  end)
  local pos = CM.Settings().controlPos
  if type(pos) == "table" and pos[1] then
    f:ClearAllPoints()
    f:SetPoint(pos[1], UIParent, pos[2], pos[3], pos[4])
  end
  CM.CloseOnEscape(f)
  f.top = CM.Skins:SetupWindow(f, "Control Center")
  local elapsed = 0
  f:SetScript("OnUpdate", function(_, dt)
    elapsed = elapsed + dt
    -- 0.51.0 (buttons needed two or three clicks): never redraw while
    -- a mouse button is held, a click in progress would be lost.
    if elapsed >= 1 and not (IsMouseButtonDown and IsMouseButtonDown()) then elapsed = 0; C.Refresh() end
  end)
  f:SetScript("OnShow", function() C.Refresh() end)
  f:Hide()
  return f
end

local function Header(i)
  local h = pool.headers[i]
  if not h then
    h = frame:CreateFontString(nil, "OVERLAY", "GameFontNormal")
    pool.headers[i] = h
  end
  return h
end

local function Label(i)
  local l = pool.labels[i]
  if not l then
    l = CreateFrame("Frame", nil, frame)
    l:SetHeight(ROW - 2)
    l.text = l:CreateFontString(nil, "OVERLAY", "GameFontHighlightSmall")
    l.text:SetAllPoints()
    l.text:SetJustifyH("LEFT")
    l.text:SetWordWrap(false)
    l:EnableMouse(true)
    l:SetScript("OnEnter", function(self)
      if not self.tip then return end
      GameTooltip:SetOwner(self, "ANCHOR_RIGHT")
      GameTooltip:AddLine(self.text:GetText() or "", 1, 1, 1)
      GameTooltip:AddLine(self.tip, nil, nil, nil, true)
      GameTooltip:Show()
    end)
    l:SetScript("OnLeave", GameTooltip_Hide)
    pool.labels[i] = l
  end
  return l
end

local function Button(i)
  local b = pool.buttons[i]
  if not b then
    b = CreateFrame("Button", nil, frame, CM.Skins:Get().buttonTemplate)
    b:SetHeight(20)
    b:RegisterForClicks("LeftButtonUp", "RightButtonUp")
    b:SetMotionScriptsWhileDisabled(true)
    b:SetScript("OnClick", function(self, mouse)
      local spec = self.spec
      if not spec or not spec.onClick then return end
      if mouse == "RightButton" and not spec.rightClick then return end
      -- Called straight from the click: chat, purchases and scans need that.
      local ok, err = pcall(spec.onClick, mouse, self)
      if not ok then CM.Log("Control Center " .. tostring(spec.text) .. " ERROR: " .. tostring(err)) end
      C.Refresh()
    end)
    b:SetScript("OnEnter", function(self)
      local spec = self.spec
      if not (spec and spec.tip) then return end
      GameTooltip:SetOwner(self, "ANCHOR_RIGHT")
      GameTooltip:AddLine(spec.text, 1, 1, 1)
      GameTooltip:AddLine(spec.tip, nil, nil, nil, true)
      GameTooltip:Show()
    end)
    b:SetScript("OnLeave", GameTooltip_Hide)
    pool.buttons[i] = b
  end
  return b
end

local function Sorted()
  local list = {}
  for _, s in pairs(sections) do list[#list + 1] = s end
  table.sort(list, function(a, b)
    if a.order ~= b.order then return a.order < b.order end
    return a.key < b.key
  end)
  return list
end

function C.Refresh()
  if not (frame and frame:IsShown()) then return end
  -- Widgets in use stay shown (0.51.0): hiding and showing a button every
  -- second dropped clicks that fell on the redraw. Only spare ones hide.
  local y = -(frame.top + 6)
  local nh, nl, nb = 0, 0, 0
  for _, s in ipairs(Sorted()) do
    local ok, rows = pcall(s.rows)
    if not ok then
      CM.Log("Control Center " .. s.key .. " ERROR: " .. tostring(rows))
      rows = { { text = "|cffff4040Error, see /cmp log.|r" } }
    end
    if type(rows) == "table" and #rows > 0 then
      nh = nh + 1
      local h = Header(nh)
      h:ClearAllPoints()
      h:SetPoint("TOPLEFT", 16, y - 4)
      h:SetText(s.title)
      h:Show()
      y = y - HEADER
      for _, row in ipairs(rows) do
        local right = -14
        for bi = #(row.buttons or {}), 1, -1 do
          local spec = row.buttons[bi]
          nb = nb + 1
          local b = Button(nb)
          b.spec = spec
          if b:GetText() ~= spec.text then b:SetText(spec.text) end
          b:SetWidth(spec.width or 80)
          if b.atRight ~= right or b.atY ~= y then
            b:ClearAllPoints()
            b:SetPoint("TOPRIGHT", right, y)
            b.atRight, b.atY = right, y
          end
          local on = spec.enabled ~= false
          if b:IsEnabled() ~= on then b:SetEnabled(on) end
          if not b:IsShown() then b:Show() end
          right = right - (spec.width or 80) - 4
        end
        nl = nl + 1
        local l = Label(nl)
        l:ClearAllPoints()
        l:SetPoint("TOPLEFT", 20, y - 1)
        l:SetPoint("RIGHT", frame, "RIGHT", right - 4, 0)
        l.text:SetText(row.text or "")
        l.tip = row.tip
        l:Show()
        y = y - ROW
      end
      y = y - 6
    end
  end
  for i = nh + 1, #pool.headers do pool.headers[i]:Hide() end
  for i = nl + 1, #pool.labels do pool.labels[i]:Hide() end
  for i = nb + 1, #pool.buttons do pool.buttons[i]:Hide() end
  frame:SetHeight(-y + 10)
end

function C.Show()
  frame = frame or Build()
  C.frame = frame
  frame:Show()
  frame:Raise()
end

function C.Toggle()
  if frame and frame:IsShown() then frame:Hide() else C.Show() end
end

API.ShowControlCenter = function() C.Show() end -- (minor 19)
API.ToggleControlCenter = function() C.Toggle() end -- (minor 19)

-- ------------------------------------------------------------------
-- The core's own sections
-- ------------------------------------------------------------------
local function AHOpen() return AuctionHouseFrame and AuctionHouseFrame:IsShown() and true or false end

API.RegisterControlSection("auction", { title = "Auction house", order = 30, rows = function()
  local last = API.GetLastScanTime()
  local cd = CM.FullScanCooldown()
  local text = "Last full scan: " .. (last > 0 and date("%H:%M", last) or "never")
  if last > 0 then
    local age = time() - last
    text = text .. (age >= 3600 and (" (%d h ago)"):format(math.floor(age / 3600)) or (" (%d min ago)"):format(math.floor(age / 60)))
  end
  if cd > 0 then text = text .. ", next in " .. CM.FullScanCooldownText() end
  return { { text = text, buttons = { { text = "Scan now", width = 90,
    enabled = AHOpen() and cd <= 0,
    tip = AHOpen() and "Full auction house scan." or "Open the auction house to scan.",
    onClick = function() CM.SendMessage("CM_FULL_SCAN_REQUEST") end } } } }
end })

API.RegisterControlSection("tools", { title = "Tools", order = 90, rows = function()
  return { { text = "", buttons = {
    { text = "Destroy", width = 80, tip = "The Destroy list (/cmp destroy).", onClick = function() CM.RunCommand("destroy", "") end },
    { text = "Ledger", width = 80, tip = "What you bought, sold and earned (/cmp ledger).", onClick = function() CM.RunCommand("ledger", "") end },
    { text = "Settings", width = 80, tip = "CueTheCashier's settings.", onClick = function() CM.MainWindow:Show("settings") end },
    { text = "Log", width = 60, tip = "The log you can copy for bug reports (/cmp log).", onClick = function() CM.ToggleDebugWindow() end },
  } } }
end })
