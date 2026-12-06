-- CueTheCashier Crafting: the Guides window (0.51.0).
--
-- Step-by-step help for one goal at a time. A guide is a small table:
--   ns.Guides.Register(key, { title = "...", order = 10,
--     lines = function(window) return { line, ... }, "totals text" end })
-- where a line is a ListWindow line ({ left, right, header, tip, itemID,
-- onClick }). lines() runs when the window opens, when you pick the guide
-- and when prices or your skill change, so a guide is always worked out
-- from what you have now. New guides only need a Register call.
--
-- Guides: "What to craft" (GuideCraft.lua, 0.53.0), "Profession levelling"
-- (GuideLevel.lua), "Vendor to AH" (GuideFlip.lua), "Cheapest crates"
-- (GuideCrates.lua, 0.52.0). Opened from the Control Center
-- (Crafting > Guides) or /cmp guides.
-- Copyright (C) 2026 drmcfee. Licensed under the GNU GPL v3 or later; see LICENSE.
local _, ns = ...
local CM = CueTheCashier

local G = {}
ns.Guides = G

local guides = {}
local window

function G.Register(key, info)
  assert(type(key) == "string" and type(info) == "table" and type(info.lines) == "function",
    "Guides.Register(key, { title, order, lines = function })")
  guides[key] = { key = key, title = info.title or key, order = info.order or 50, lines = info.lines,
    button = info.button }
end

local function Sorted()
  local list = {}
  for _, g in pairs(guides) do list[#list + 1] = g end
  table.sort(list, function(a, b)
    if a.order ~= b.order then return a.order < b.order end
    return a.key < b.key
  end)
  return list
end

-- The guide you looked at last (saved), else the first one.
function G.Current()
  local key = ns.db.settings.guide
  if key and guides[key] then return guides[key] end
  return Sorted()[1]
end

function G.Select(key)
  if not guides[key] then return end
  ns.db.settings.guide = key
  G.Refresh()
end

local function Build()
  local f = ns.ListWindow.New("CueTheCashierGuidesFrame", "Guides", 440, 440)
  f.guideButtons = {}
  -- One button per guide, right to left in reverse so the first is leftmost.
  local list = Sorted()
  for i = #list, 1, -1 do
    local g = list[i]
    local b = f:AddButton(g.button or g.title, 100, function() G.Select(g.key) end, "Show the " .. g.title .. " guide.")
    f.guideButtons[g.key] = b
  end
  local t = ns.db.settings
  f.OnMoved = function(self) self:SavePosition(t, "guidesPos") end
  f:LoadPosition(t, "guidesPos")
  if CM.CloseOnEscape then CM.CloseOnEscape(f) end
  return f
end

function G.Refresh()
  if not (window and window:IsShown()) then return end
  local g = G.Current()
  if not g then
    window:SetLines({ { left = "|cff808080No guides.|r" } })
    window.totals:SetText("")
    return
  end
  for key, b in pairs(window.guideButtons) do b:SetEnabled(key ~= g.key) end
  local ok, lines, totals = pcall(g.lines, window)
  if not ok then
    CM.Log("Guide " .. g.key .. " ERROR: " .. tostring(lines))
    lines, totals = { { left = "|cffff4040Something went wrong, see /cmp log.|r" } }, ""
  end
  window:SetLines(lines or {})
  window.totals:SetText(totals or "")
end

function G.Show(key)
  window = window or Build()
  if key and guides[key] then ns.db.settings.guide = key end
  window:Show()
  window:Raise()
  G.Refresh()
end

function G.Toggle()
  if window and window:IsShown() then window:Hide() else G.Show() end
end

function G.IsShown() return window and window:IsShown() or false end

-- Prices, skill and recipes change while the window is open.
function G.Changed()
  if G.IsShown() then ns.Debounce("Guides refresh", 0.5, G.Refresh) end
end
