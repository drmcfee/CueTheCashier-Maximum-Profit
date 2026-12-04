-- CueTheCashier Crafting: its parts of the Control Center (0.50.0, Kim).
--
-- "Crafting": the Task List and Queue..., and Update all groups (a group
-- per profession from the saved recipes, no profession window needed).
-- "Professions": one row per profession of this character with Open,
-- Advertise (Trade chat; right-click to change the text) and Group.
-- The Control Center itself is in the core (ControlCenter.lua).
-- Copyright (C) 2026 Kim. Licensed under the GNU GPL v3 or later; see LICENSE.
local _, ns = ...
local CM = CueTheCashier
local API = CM.API

local R = {}
ns.ControlRows = R

local function Queued()
  local n = 0
  for _, c in pairs(ns.Char().queue or {}) do n = n + (tonumber(c) or 0) end
  return n
end

local function Open(line)
  local T = C_TradeSkillUI
  if not (T and T.OpenTradeSkill) then
    CM.Print("This client can't open a profession from an addon; open it from your spellbook.")
    return
  end
  local ok, err = pcall(T.OpenTradeSkill, line)
  if not ok then CM.Log("Control Center: open profession " .. tostring(line) .. " ERROR: " .. tostring(err)) end
end

function R.Register()
  if not API.RegisterControlSection then return end -- core older than 0.50.0
  API.RegisterControlSection("crafting", { title = "Crafting", order = 10, rows = function()
    local n = Queued()
    local held = ns.CraftList.WaitingCount and ns.CraftList.WaitingCount() or 0
    local text = n > 0 and ("Task List: %d crafts queued"):format(n) or "Task List: nothing queued"
    if held > 0 then text = text .. (" |cffff8040(%d wait for your answer)|r"):format(held) end
    return {
      { text = text, buttons = {
        { text = "Task List", width = 80, tip = "Opens the Task List: what to buy, get and craft.",
          onClick = function() ns.TaskList.Show() end },
        { text = "Queue...", width = 80, rightClick = true,
          tip = "Click: pick groups and queue their profitable recipes.\nRight-click: all profitable recipes, only the open profession, or restock items.",
          onClick = function(mouse, button)
            if mouse == "RightButton" then ns.CraftList.QueueMenu(button) else ns.GroupPicker.Show() end
          end },
      } },
      { text = "Guides: profession levelling, vendor to AH",
        tip = "Step-by-step help: the cheapest way to level a profession, and items to buy at vendors and sell on the auction house.",
        buttons = {
          { text = "Guides", width = 90, tip = "Opens the Guides window (/cmp guides).",
            onClick = function() ns.Guides.Toggle() end },
        } },
      { text = "Groups for every profession", tip = "A group per profession with Items (what your recipes make) and Materials (their reagents), from the recipes CueTheCashier has read. Click again after learning recipes to add the new ones.",
        buttons = {
          { text = "Update all", width = 90, tip = "Makes or fills up the group of every profession of this character.",
            onClick = function() ns.Safe("Make all groups", ns.CraftList.MakeAllGroups) end },
        } },
    }
  end })

  API.RegisterControlSection("professions", { title = "Professions", order = 20, rows = function()
    local list = {}
    for line, p in pairs(ns.Char().profs or {}) do list[#list + 1] = { line = line, p = p } end
    table.sort(list, function(a, b) return tostring(a.p.name) < tostring(b.p.name) end)
    local rows = {}
    for _, e in ipairs(list) do
      local line, p = e.line, e.p
      rows[#rows + 1] = { text = ("%s |cff808080%d/%d|r"):format(tostring(p.name), p.rank or 0, p.max or 0),
        buttons = {
          { text = "Open", width = 60, tip = "Opens this profession's window.", onClick = function() Open(line) end },
          { text = "Advertise", width = 80, rightClick = true,
            tip = "Click: post it in Trade chat (in a city, once a minute):\n" .. ns.Advertise.Text(line) ..
              "\nRight-click: change the text and tip.",
            onClick = function(mouse)
              if mouse == "RightButton" then ns.Advertise.Edit(line) else ns.Advertise.Send(line) end
            end },
          { text = "Group", width = 60, tip = "Makes or fills up this profession's group (Items and Materials).",
            onClick = function() ns.Safe("Make group", function() ns.CraftList.MakeGroup(line, p.name) end) end },
        } }
    end
    if #rows == 0 then rows[1] = { text = "|cff808080No professions found on this character.|r" } end
    return rows
  end })
end
R.Register()
