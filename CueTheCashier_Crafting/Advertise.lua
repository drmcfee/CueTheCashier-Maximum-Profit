-- CueTheCashier Crafting: advertise a profession in Trade chat (0.48.0, Kim).
--
-- An "Advertise" button in the profession window (left of Make Group)
-- posts the open profession to the Trade channel, for example:
--   [Tailoring] looking for work, your mats, tip 5g
-- The [Tailoring] part is the game's profession link (people click it to
-- see your recipes). It is saved whenever that profession's window opens,
-- so /cmp prof advert <profession> works later without the window open.
-- Text and tip are per profession: right-click the button to change them.
-- {link} and {tip} in the text are filled in.
--
-- Rules of the game: chat in a channel must come from a key press or a
-- click, so it works from the button, a macro (/cmp prof advert) or a key
-- bound to that macro, not by itself. Trade chat is only joined in cities.
-- To keep it from spamming (a scroll-wheel macro), one advert per
-- profession per 60 seconds.
-- Copyright (C) 2026 Kim. Licensed under the GNU GPL v3 or later; see LICENSE.
local _, ns = ...
local CM = CueTheCashier

local A = {}
ns.Advertise = A

A.DEFAULT_TEXT = "{link} looking for work, your mats, tip {tip}"
A.DEFAULT_TIP = "5g"
A.MIN_GAP = 60

local lastSent = {}

local function Saved(skill)
  ns.db.adverts = type(ns.db.adverts) == "table" and ns.db.adverts or {}
  local a = ns.db.adverts[skill]
  if not a then
    a = {}
    ns.db.adverts[skill] = a
  end
  return a
end

local function Links()
  local c = ns.Char()
  c.profLinks = type(c.profLinks) == "table" and c.profLinks or {}
  return c.profLinks
end

-- Called when a profession window opens: keep its link.
function A.SaveLink()
  local skill = ns.Professions.OpenProfession()
  if not (skill and C_TradeSkillUI and C_TradeSkillUI.GetTradeSkillListLink) then return end
  local ok, link = pcall(C_TradeSkillUI.GetTradeSkillListLink)
  if ok and type(link) == "string" and link ~= "" then Links()[skill] = link end
end

local function ProfName(skill)
  local p = ns.Char().profs and ns.Char().profs[skill]
  return p and p.name or ("profession " .. tostring(skill))
end

function A.Text(skill)
  local a = Saved(skill)
  local link = Links()[skill] or ("[" .. ProfName(skill) .. "]")
  local text = (a.text and a.text ~= "") and a.text or A.DEFAULT_TEXT
  local tip = (a.tip and a.tip ~= "") and a.tip or A.DEFAULT_TIP
  text = text:gsub("{link}", function() return link end):gsub("{tip}", function() return tip end)
  return text
end

-- The Trade channel's number, or nil when you are not in it.
function A.TradeChannel()
  if not GetChannelList then return nil end
  local list = { GetChannelList() }
  for i = 1, #list, 3 do
    local id, name, disabled = list[i], list[i + 1], list[i + 2]
    if type(name) == "string" and name:find("^Trade") and not disabled then return id end
  end
  -- Older clients: the channel name with the city part.
  local id = GetChannelName and GetChannelName("Trade - City")
  if id and id > 0 then return id end
end

-- Which profession: the open window's, else one named (start of the name
-- is enough), else the only one with a saved link.
function A.Pick(typed)
  local open = ns.Professions.OpenProfession()
  if (not typed or typed == "") and open then return open end
  local profs = ns.Char().profs or {}
  typed = (typed or ""):lower()
  if typed ~= "" then
    for skill, p in pairs(profs) do
      if p.name and p.name:lower():sub(1, #typed) == typed then return skill end
    end
    return nil
  end
  local only
  for skill in pairs(Links()) do
    if only then return nil end
    only = skill
  end
  return only
end

-- Posts the advert. Must run from a click or key press.
function A.Send(skill)
  if not skill then
    CM.Print("Advertise: open a profession window, or type /cmp prof advert <profession>.")
    return
  end
  local now = GetTime()
  if lastSent[skill] and now - lastSent[skill] < A.MIN_GAP then
    CM.Print(("Advertise: %s was posted %d seconds ago. Wait a minute between adverts."):format(
      ProfName(skill), math.floor(now - lastSent[skill])))
    return
  end
  local channel = A.TradeChannel()
  if not channel then
    CM.Print("Advertise: you are not in Trade chat. It only works in a city.")
    return
  end
  local text = A.Text(skill)
  local send = (C_ChatInfo and C_ChatInfo.SendChatMessage) or SendChatMessage
  local ok, err = pcall(send, text, "CHANNEL", nil, channel)
  if ok then
    lastSent[skill] = now
  else
    CM.Print("Advertise failed: " .. tostring(err))
  end
end

-- ------------------------------------------------------------------
-- Editing text and tip
-- ------------------------------------------------------------------
local editor

local function Box(parent, label, y, width)
  local skin = CM.Skins:Get()
  local l = parent:CreateFontString(nil, "OVERLAY", "GameFontNormal")
  l:SetPoint("TOPLEFT", 16, y)
  l:SetText(label)
  local e = CreateFrame("EditBox", nil, parent, skin.inputTemplate)
  e:SetSize(width, 22)
  e:SetPoint("TOPLEFT", 20, y - 16)
  e:SetAutoFocus(false)
  e:SetScript("OnEscapePressed", function(self) self:ClearFocus() end)
  if CM.Skins.StyleInput then CM.Skins:StyleInput(e) end
  return e
end

function A.Edit(skill)
  if not skill then return end
  local skin = CM.Skins:Get()
  if not editor then
    local f = CreateFrame("Frame", "CueTheCashierAdvertFrame", UIParent, skin.windowTemplate)
    CM.Skins:ApplyWindow(f)
    f:SetFrameStrata("DIALOG")
    f:SetToplevel(true)
    f:SetSize(440, 230)
    f:SetPoint("TOP", 0, -160)
    f:EnableMouse(true)
    f:SetMovable(true)
    f:RegisterForDrag("LeftButton")
    f:SetScript("OnDragStart", f.StartMoving)
    f:SetScript("OnDragStop", f.StopMovingOrSizing)
    local top = CM.Skins:SetupWindow(f, "Advertise")
    f.text = Box(f, "Text ({link} = profession link, {tip} = tip)", -(top + 6), 396)
    f.tip = Box(f, "Tip", -(top + 56), 100)
    f.preview = f:CreateFontString(nil, "OVERLAY", "GameFontHighlightSmall")
    f.preview:SetPoint("TOPLEFT", 16, -(top + 104))
    f.preview:SetPoint("TOPRIGHT", -16, -(top + 104))
    f.preview:SetJustifyH("LEFT")
    local function Preview()
      local a = Saved(f.skill)
      local keepText, keepTip = a.text, a.tip
      a.text, a.tip = f.text:GetText(), f.tip:GetText()
      f.preview:SetText("Posts: " .. A.Text(f.skill))
      a.text, a.tip = keepText, keepTip
    end
    f.text:SetScript("OnTextChanged", Preview)
    f.tip:SetScript("OnTextChanged", Preview)
    local save = CreateFrame("Button", nil, f, skin.buttonTemplate)
    save:SetSize(90, 22)
    save:SetPoint("BOTTOMRIGHT", -110, 12)
    save:SetText(SAVE or "Save")
    save:SetScript("OnClick", function()
      local a = Saved(f.skill)
      a.text, a.tip = f.text:GetText(), f.tip:GetText()
      f:Hide()
    end)
    local reset = CreateFrame("Button", nil, f, skin.buttonTemplate)
    reset:SetSize(90, 22)
    reset:SetPoint("BOTTOMLEFT", 14, 12)
    reset:SetText("Default")
    reset:SetScript("OnClick", function() f.text:SetText(A.DEFAULT_TEXT); f.tip:SetText(A.DEFAULT_TIP) end)
    local cancel = CreateFrame("Button", nil, f, skin.buttonTemplate)
    cancel:SetSize(90, 22)
    cancel:SetPoint("BOTTOMRIGHT", -14, 12)
    cancel:SetText(CANCEL or "Cancel")
    cancel:SetScript("OnClick", function() f:Hide() end)
    CM.CloseOnEscape(f)
    editor = f
  end
  local f = editor
  f.skill = skill
  local a = Saved(skill)
  f.title = ProfName(skill)
  f.text:SetText((a.text and a.text ~= "") and a.text or A.DEFAULT_TEXT)
  f.tip:SetText((a.tip and a.tip ~= "") and a.tip or A.DEFAULT_TIP)
  f.preview:SetText("Posts: " .. A.Text(skill))
  f:Show()
  f:Raise()
end

-- ------------------------------------------------------------------
-- The button in the profession window
-- ------------------------------------------------------------------
function A.HookButton(page, rightOf)
  if A.button or not page then return end
  local skin = CM.Skins:Get()
  local b = CreateFrame("Button", nil, page, skin.buttonTemplate)
  b:SetSize(90, 22)
  b:SetText("Advertise")
  b:RegisterForClicks("LeftButtonUp", "RightButtonUp")
  if rightOf then b:SetPoint("RIGHT", rightOf, "LEFT", -4, 0) end
  b:SetScript("OnClick", function(_, button)
    local skill = ns.Professions.OpenProfession()
    if button == "RightButton" then A.Edit(skill) else A.Send(skill) end
  end)
  b:SetScript("OnEnter", function(self)
    local skill = ns.Professions.OpenProfession()
    GameTooltip:SetOwner(self, "ANCHOR_RIGHT")
    GameTooltip:AddLine("Advertise in Trade chat", 1, 1, 1)
    if skill then GameTooltip:AddLine(A.Text(skill), 1, 0.82, 0, true) end
    GameTooltip:AddLine("Click: post it (in a city, once a minute). Right-click: change the text and tip. For a macro or key: /cmp prof advert <profession>.", nil, nil, nil, true)
    GameTooltip:Show()
  end)
  b:SetScript("OnLeave", GameTooltip_Hide)
  if page.GetFrameLevel then
    b:SetFrameStrata(page:GetFrameStrata() or "MEDIUM")
    b:SetFrameLevel((page:GetFrameLevel() or 1) + 20)
  end
  A.button = b
end
