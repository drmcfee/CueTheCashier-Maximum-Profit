-- CueTheCashier: the Ledger tab of the CueTheCashier main window (since 0.23.0;
-- before that its own window). Opened with /cmp ledger or the Ledger tab.
-- Right-click a Reagents or Sold line to delete it.
-- 0.70.0: five views, picked with the buttons at the top left:
--   Transactions - every change in your gold, like a bank statement, with
--                  the running balance (CM.Wallet, core Wallet.lua)
--   Reagents     - every purchase, newest first (was "Bought")
--   Crafts       - what you crafted and what its reagents cost
--   Profit       - per item: how you got it, sold, Expenses, Income, Profit
--   Sold         - every sale (auction house and vendor), newest first
-- Each for today, 7 days or all time, and all characters or one.
-- (The 0.36 Other page is gone: Transactions shows every copper.)
-- Copyright (C) 2026 drmcfee. Licensed under the GNU GPL v3 or later; see LICENSE.
local _, ns = ...
local CM = CueTheCashier
local API = CM.API

local LedgerUI = {}
ns.LedgerUI = LedgerUI

local ROW_HEIGHT = 20
local LIST_TOP = -90

local function Money(c) return c and CM.FormatMoney(c) or "" end

local function ItemText(id, name)
  local quality = id and select(3, C_Item.GetItemInfo(id))
  local color = ITEM_QUALITY_COLORS and ITEM_QUALITY_COLORS[quality or 1]
  local text = name or (id and ("item " .. id)) or "?"
  if color and color.hex then return color.hex .. text .. "|r" end
  return text
end

local function ProfitText(c)
  if not c then return "" end
  if c < 0 then return "|cffff2020-" .. Money(-c) .. "|r" end
  return "|cff00ff00" .. Money(c) .. "|r"
end

-- Column sets. get(line) returns the cell text.
local LINE_COLUMNS = function(moneyTitle)
  return {
    { title = "Time", width = 100, get = function(l) return date("%d %b %H:%M", l.t) end },
    { title = "Item", width = 230, left = true, get = function(l) return ItemText(l.id, l.name) end },
    { title = "Qty", width = 50, get = function(l) return l.qty end },
    { title = moneyTitle, width = 110, get = function(l) return Money(l.money) end },
    { title = "Each", width = 100, get = function(l) return Money(math.floor(l.money / math.max(l.qty, 1))) end },
    { title = "Where", width = 60, get = function(l) return l.source == "Vendor" and "Vendor" or "AH" end },
    { title = "Character", width = 86, left = true, get = function(l) return l.char or "" end },
  }
end

local function Signed(c)
  if not c or c == 0 then return "" end
  return ProfitText(c)
end

local function MoneyHover(label, c) GameTooltip:AddDoubleLine(label, Money(c or 0), 1, 0.82, 0, 1, 1, 1) end

local PAGES = {
  { name = "Transactions", columns = {
    { title = "Time", width = 100, get = function(l) return date("%d %b %H:%M", l.t) end },
    { title = "Character", width = 90, left = true, get = function(l) return l.char or "" end },
    { title = "What", width = 250, left = true, get = function(l)
      return (l.kind or "") .. (l.note and l.note ~= "" and (": " .. l.note) or "")
    end },
    { title = "In", width = 95, get = function(l) return l.money > 0 and Signed(l.money) or "" end },
    { title = "Out", width = 95, get = function(l) return l.money < 0 and Signed(l.money) or "" end },
    { title = "Balance", width = 110, get = function(l) return Money(l.balance) end },
  } },
  { name = "Reagents", list = "bought", columns = LINE_COLUMNS("Paid") },
  { name = "Crafts", columns = {
    { title = "Time", width = 100, get = function(l) return date("%d %b %H:%M", l.t) end },
    { title = "Item", width = 230, left = true, get = function(l) return ItemText(l.id, l.name) end },
    { title = "Qty", width = 50, get = function(l) return l.qty end },
    { title = "Reagent cost", width = 120, get = function(l) return Money(l.money) .. (l.est and "*" or "") end },
    { title = "Each", width = 100, get = function(l) return Money(math.floor(l.money / math.max(l.qty, 1) + 0.5)) end },
    { title = "Character", width = 100, left = true, get = function(l) return l.char or "" end },
  }, hover = function(l)
    GameTooltip:AddLine(" ")
    GameTooltip:AddLine("Reagents used:", 1, 0.82, 0)
    for _, u in ipairs(l.used or {}) do
      local name = C_Item.GetItemInfo(u.item) or ("item " .. tostring(u.item))
      MoneyHover(("%d x %s%s"):format(u.qty or 0, name, u.est and "*" or ""), u.cost)
    end
    if not l.used then GameTooltip:AddLine("(not known for this craft)", 0.6, 0.6, 0.6) end
    if l.est then GameTooltip:AddLine("* partly estimated: reagents you farmed count at today's price.", 0.6, 0.6, 0.6, true) end
  end },
  { name = "Profit", columns = {
    { title = "Item", width = 220, left = true, get = function(it) return ItemText(it.id, it.name) end },
    { title = "Got by", width = 80, left = true, get = function(it) return it.gotBy or "" end },
    { title = "Sold", width = 50, get = function(it) return it.soldQty end },
    { title = "Expenses", width = 120, get = function(it) return Money(it.expenses) .. (it.costEst and "*" or "") end },
    { title = "Income", width = 120, get = function(it) return Money(it.income) end },
    { title = "Profit", width = 120, get = function(it) return ProfitText(it.profit) end },
  }, hover = function(it)
    GameTooltip:AddLine(" ")
    if it.soldQty > 0 then
      MoneyHover(("Sold %d, each"):format(it.soldQty), it.avgSell)
      MoneyHover("They cost you, each", math.floor(it.cost / it.soldQty + 0.5))
    end
    if it.usedQty > 0 then MoneyHover(("Used up %d, cost"):format(it.usedQty), it.usedCost) end
    if it.avgBuy then MoneyHover("Average price you paid (all time)", it.avgBuy) end
    if it.gotBy == "Not tracked" then
      GameTooltip:AddLine("Not tracked: sold before 0.70.0, or how you got it wasn't seen.", 0.6, 0.6, 0.6, true)
    end
    if it.costEst then GameTooltip:AddLine("* partly estimated: reagents you farmed count at today's price.", 0.6, 0.6, 0.6, true) end
  end },
  { name = "Sold", list = "sold", columns = LINE_COLUMNS("Received") },
}

local PERIODS = {
  { label = "Today", since = function() return ns.Ledger:Today() end },
  { label = "7 Days", since = function() return ns.Ledger:Today() - 6 * 86400 end },
  { label = "All Time", since = function() return nil end },
}

local frame -- the Ledger page inside the main window
local current = { page = 1, period = 1, who = nil }

local function InitRow(row, data)
  local cols = PAGES[current.page].columns
  row.cells = row.cells or {}
  if not row.bg then
    row.bg = row:CreateTexture(nil, "BACKGROUND")
    row.bg:SetAllPoints()
    local hl = row:CreateTexture(nil, "HIGHLIGHT")
    hl:SetAllPoints()
    CM.Skins:Paint(hl, "highlight")
    row:SetScript("OnEnter", function(rw)
      local hover = PAGES[current.page].hover
      if rw.data and rw.data.id then CM.ShowItemTooltip(rw, { itemID = rw.data.id })
      elseif hover then GameTooltip:SetOwner(rw, "ANCHOR_RIGHT") end
      if hover and rw.data then
        if not (rw.data.id) then GameTooltip:AddLine(rw.data.name or "", 1, 1, 1) end
        hover(rw.data)
        GameTooltip:Show()
      end
    end)
    row:SetScript("OnLeave", GameTooltip_Hide)
    -- Right-click a Reagents or Sold line to delete it (for lines recorded
    -- wrong, like the double-counted mails in 0.10.10).
    if row.RegisterForClicks then row:RegisterForClicks("LeftButtonUp", "RightButtonUp") end
    row:SetScript("OnClick", function(rw, button)
      if button == "RightButton" then LedgerUI:AskDelete(rw.data) end
    end)
  end
  for _, fs in pairs(row.cells) do fs:Hide() end
  local x = 4
  for i, col in ipairs(cols) do
    local fs = row.cells[i]
    if not fs then
      fs = row:CreateFontString(nil, "OVERLAY", "GameFontHighlight")
      fs:SetWordWrap(false)
      row.cells[i] = fs
    end
    fs:ClearAllPoints()
    fs:SetPoint("LEFT", x, 0)
    fs:SetWidth(col.width - 10)
    fs:SetJustifyH(col.left and "LEFT" or "RIGHT")
    fs:SetText(col.get(data))
    fs:Show()
    x = x + col.width
  end
  row.data = data
  CM.Skins:Stripe(row.bg, data.index)
end

local function BuildHeaders()
  for _, h in ipairs(frame.headers) do h:Hide() end
  local x = 16
  for i, col in ipairs(PAGES[current.page].columns) do
    local h = frame.headers[i]
    if not h then
      h = CreateFrame("Frame", nil, frame)
      h:SetHeight(ROW_HEIGHT)
      local bg = h:CreateTexture(nil, "BACKGROUND")
      bg:SetAllPoints()
      if not pcall(bg.SetAtlas, bg, "auctionhouse-tableheader") then bg:SetColorTexture(0.15, 0.15, 0.15, 0.9) end
      h.label = h:CreateFontString(nil, "OVERLAY", "GameFontHighlight")
      h.label:SetPoint("LEFT", 8, 0)
      frame.headers[i] = h
    end
    h:ClearAllPoints()
    h:SetPoint("TOPLEFT", x, LIST_TOP)
    h:SetWidth(col.width - 2)
    h.label:SetText(col.title)
    h:Show()
    x = x + col.width
  end
end

function LedgerUI:Refresh()
  if not frame then return end
  local page = PAGES[current.page]
  local data = {}
  local d = ns.Ledger:Data()
  local since = PERIODS[current.period].since()
  local who = current.who
  local label = PERIODS[current.period].label .. (who and (" (" .. who .. ")") or "")
  if page.name == "Transactions" then
    local lines, start, now = CM.Wallet.Lines(since, who)
    local _, gotIn, gotOut = CM.Wallet.Change(since, who)
    for i = #lines, 1, -1 do data[#data + 1] = lines[i] end
    frame.summary:SetText(("%s: started %s, in %s, out %s, now %s"):format(label, Money(start),
      Money(gotIn), Money(gotOut), Money(now)))
  elseif page.name == "Profit" then
    local list, total = ns.Ledger:Summary(since, who)
    table.sort(list, function(a, b)
      if a.profit ~= b.profit then return a.profit > b.profit end
      return (a.name or "") < (b.name or "")
    end)
    data = list
    frame.summary:SetText(("%s: income %s, expenses %s, profit %s"):format(label, Money(total.income),
      Money(total.expenses), ProfitText(total.profit)))
  elseif page.name == "Crafts" then
    data = ns.Ledger:Crafts(since, who)
    local sum = 0
    for _, l in ipairs(data) do sum = sum + l.money end
    frame.summary:SetText(("%s: %d crafts, reagents %s"):format(label, #data, Money(sum)))
  else
    local list = d[page.list]
    local sum = 0
    for i = #list, 1, -1 do
      local l = list[i]
      if (not since or l.t >= since) and (not who or l.char == who) then
        data[#data + 1] = l
        sum = sum + l.money
      end
    end
    frame.summary:SetText(("%s: %d lines, %s %s"):format(label, #data,
      page.list == "bought" and "spent" or "received", Money(sum)))
  end
  frame.whoButton:SetText(who or "All characters")
  for i, row in ipairs(data) do row.index = i end
  BuildHeaders()
  CM.SetRows(frame.list, data)
  frame.empty:SetShown(#data == 0)
  for i, b in ipairs(frame.periodButtons) do
    if i == current.period then b:LockHighlight() else b:UnlockHighlight() end
  end
  for i, b in ipairs(frame.viewButtons) do
    if i == current.page then b:LockHighlight() else b:UnlockHighlight() end
  end
end

-- Builds the Ledger page (called by the main window the first time the
-- Ledger tab is shown). page covers the whole window.
function LedgerUI.Build(page)
  local skin = CM.Skins:Get()
  frame = page
  local f = frame

  -- The page buttons, top left (right of the portrait).
  f.viewButtons = {}
  for i, p in ipairs(PAGES) do
    local b = CreateFrame("Button", "CueTheCashierLedgerView" .. i, f, skin.buttonTemplate)
    b:SetSize(i == 1 and 100 or 80, 22)
    if i == 1 then b:SetPoint("TOPLEFT", 70, -34) else b:SetPoint("LEFT", f.viewButtons[i - 1], "RIGHT", 4, 0) end
    b:SetText(p.name)
    b:SetScript("OnClick", function() current.page = i; LedgerUI:Refresh() end)
    f.viewButtons[i] = b
  end

  f.summary = f:CreateFontString(nil, "OVERLAY", "GameFontNormal")
  f.summary:SetPoint("TOPLEFT", 70, -66)
  f.summary:SetPoint("RIGHT", f, "RIGHT", -160, 0)

  -- 0.70.0: all characters, or one (click to go through them).
  f.whoButton = CreateFrame("Button", "CueTheCashierLedgerWho", f, skin.buttonTemplate)
  f.whoButton:SetSize(140, 22)
  f.whoButton:SetPoint("TOPRIGHT", -12, -60)
  f.whoButton:SetScript("OnClick", function()
    local names = CM.Wallet.Characters()
    local nextWho
    if not current.who then nextWho = names[1]
    else
      for i, n in ipairs(names) do if n == current.who then nextWho = names[i + 1] end end
    end
    current.who = nextWho
    LedgerUI:Refresh()
  end)
  f.summary:SetJustifyH("LEFT")
  f.summary:SetWordWrap(false)

  -- Period buttons, top right.
  f.periodButtons = {}
  local anchor
  for i = #PERIODS, 1, -1 do
    local b = CreateFrame("Button", "CueTheCashierLedgerPeriod" .. i, f, skin.buttonTemplate)
    b:SetSize(80, 22)
    if anchor then b:SetPoint("RIGHT", anchor, "LEFT", -4, 0) else b:SetPoint("TOPRIGHT", -12, -34) end
    b:SetText(PERIODS[i].label)
    b:SetScript("OnClick", function() current.period = i; LedgerUI:Refresh() end)
    f.periodButtons[i] = b
    anchor = b
  end

  f.headers = {}
  local inset = CreateFrame("Frame", nil, f, "InsetFrameTemplate")
  inset:SetPoint("TOPLEFT", 12, LIST_TOP - ROW_HEIGHT)
  inset:SetPoint("BOTTOMRIGHT", -30, 12)
  local box = CreateFrame("Frame", nil, f, "WowScrollBoxList")
  local bar = CreateFrame("EventFrame", nil, f, "MinimalScrollBar")
  local view = CreateScrollBoxListLinearView()
  view:SetElementInitializer("CueTheCashierResultRowTemplate", InitRow)
  if view.SetElementExtent then view:SetElementExtent(ROW_HEIGHT) end
  ScrollUtil.InitScrollBoxListWithScrollBar(box, bar, view)
  box:SetPoint("TOPLEFT", inset, "TOPLEFT", 4, -4)
  box:SetPoint("BOTTOMRIGHT", inset, "BOTTOMRIGHT", -4, 4)
  bar:SetPoint("TOPLEFT", inset, "TOPRIGHT", 6, 0)
  bar:SetPoint("BOTTOMLEFT", inset, "BOTTOMRIGHT", 6, 0)
  f.list = box

  f.empty = f:CreateFontString(nil, "OVERLAY", "GameFontNormalMed1")
  f.empty:SetPoint("TOP", inset, "TOP", 0, -100)
  f.empty:SetText("Nothing recorded for this period yet.")

  ns.Ledger:OnChange(function() if f:IsVisible() then LedgerUI:Refresh() end end)
  CM.Wallet.OnChange(function() if f:IsVisible() and PAGES[current.page].name == "Transactions" then LedgerUI:Refresh() end end)
end

function LedgerUI:AskDelete(line)
  local page = PAGES[current.page]
  if not line or not page.list then return end
  local list = ns.Ledger:Data()[page.list]
  local text = ("%s: %d %s for %s"):format(page.name, line.qty or 0, line.name or "?", Money(line.money))
  CM.Confirm("Delete this line from the ledger?\n" .. text,
    function()
      for i, l in ipairs(list) do
        if l == line then table.remove(list, i); break end
      end
      LedgerUI:Refresh()
    end)
end

-- /cmp ledger: the main window on the Ledger tab (or closes it).
function LedgerUI:Toggle()
  API.ToggleMainWindow("ledger")
end
