-- CueTheCashier Crafting: the Farm List (0.60.0).
--
-- Items you'd rather farm than buy, each with a goal: "Light Leather 12 / 40"
-- (what all your characters have, bags, bank and mail). Open it from the
-- Control Center or with /cmp farm. Add items with Shift+left-click on a
-- shopping row of the Task List, or /cmp farm add <item> [goal]. The list is
-- the same on every character. An item on it isn't bought by the Task List:
-- its row there says "farming" instead.
--
-- Where to farm: every item your characters loot or gather is noted with the
-- zone and the creature (and its level) or the gathering it came from, for
-- trade goods and anything on the list. The tip lists the places seen most,
-- then a rough starting tip (FarmHints.lua) for common materials.
--
-- Saved (CueTheCashierCraftingDB, account-wide):
--   farm[itemID] = { goal = n, t = time added }
--   farmFinds[itemID][zone .. "|" .. what] = { n, zone, what, lo, hi, t }
-- Copyright (C) 2026 drmcfee. Licensed under the GNU GPL v3 or later; see LICENSE.
local _, ns = ...
local CM = CueTheCashier
local API = CM.API

local F = {}
ns.FarmList = F

local GRAY, GREEN = "|cff808080", "|cff40ff40"
local STEP = 5
local MAX_SOURCES = 25

local function List()
  if type(ns.db.farm) ~= "table" then ns.db.farm = {} end
  return ns.db.farm
end

local function Finds()
  if type(ns.db.farmFinds) ~= "table" then ns.db.farmFinds = {} end
  return ns.db.farmFinds
end

local function Name(id) return ns.Costs.ItemName(id) end
local function Money(c) return API.FormatMoney(math.floor((c or 0) + 0.5)) end
local function Have(id) return ns.Inventory.Where(id).total or 0 end

function F.Has(itemID) return itemID and List()[itemID] ~= nil or false end
function F.Get(itemID) return itemID and List()[itemID] end

local window

local function Refresh()
  if window and window:IsShown() then F.Refresh() end
  if ns.CraftList and ns.CraftList.Refresh then ns.CraftList.Refresh() end
  if API.RefreshControlCenter then API.RefreshControlCenter() end
end

-- 0.60.0 (a tester added Copper Bar, but bars aren't farmed, ore is):
-- an item a recipe makes is farmed as its reagents. The cheapest recipe
-- (yours first, else any your characters know); reagents a vendor sells
-- are left out (bought as usual). nil when it is farmed as it is.
function F.Recipe(itemID)
  local best, bestRes, mine
  local known = ns.Char().known or {}
  for _, rid in ipairs(ns.Recipes.ForOutput(itemID, false)) do
    local res = ns.Costs.Recipe(rid)
    local r = ns.db.recipes[rid]
    if r and r.reagents and #r.reagents > 0 then
      local isMine = known[rid] and true or false
      local better = not best or (isMine and not mine)
        or (isMine == mine and res and res.perItem and bestRes and bestRes.perItem and res.perItem < bestRes.perItem)
      if better then best, bestRes, mine = rid, res, isMine end
    end
  end
  return best, bestRes
end

local function VendorSold(itemID)
  return API.GetVendorBuyPrice and API.GetVendorBuyPrice(itemID) and true or false
end

-- What to farm for `missing` more of an item: { [itemID] = n } of things
-- not made by a recipe (a few levels down: Bronze Bar -> Copper and Tin Ore).
function F.RawNeeds(itemID, missing, out, depth)
  out, depth = out or {}, depth or 0
  local rid, res = nil, nil
  if depth < 4 then rid, res = F.Recipe(itemID) end
  if not rid then
    out[itemID] = (out[itemID] or 0) + missing
    return out
  end
  local made = (res and res.made) or 1
  local crafts = math.ceil(missing / made)
  for _, g in ipairs(ns.db.recipes[rid].reagents) do
    if not VendorSold(g.id) then F.RawNeeds(g.id, (g.qty or 1) * crafts, out, depth + 1) end
  end
  return out
end

-- Adds an item (or raises its goal). goal nil = what you have + 20.
-- A crafted item adds what it is made of instead (see F.RawNeeds).
function F.Add(itemID, goal, forItem)
  ns.ListChanged()
  if not itemID then return end
  if not forItem and F.Recipe(itemID) then
    local missing = math.max(1, math.floor(tonumber(goal) or (Have(itemID) + 20)) - Have(itemID))
    local raw = F.RawNeeds(itemID, missing)
    if not raw[itemID] then
      local names = {}
      for id, n in pairs(raw) do names[#names + 1] = n .. " x " .. Name(id) end
      CM.Print(("Farm List: %s is crafted, so you farm what it is made of: %s."):format(Name(itemID), table.concat(names, ", ")))
      for id, n in pairs(raw) do F.Add(id, Have(id) + n, itemID) end
      return
    end
  end
  local have = Have(itemID)
  goal = math.max(1, math.floor(tonumber(goal) or (have + 20)))
  local e = List()[itemID]
  if e then
    e.goal = math.max(e.goal or 0, goal)
  else
    e = { goal = goal, t = time() }
    List()[itemID] = e
  end
  if forItem then e.forItem = forItem end
  CM.Print(("Farm List: %s, goal %d (you have %d). The Task List won't buy it while it is on the Farm List."):format(
    Name(itemID), e.goal, have))
  Refresh()
end

function F.Remove(itemID, quiet)
  ns.ListChanged()
  if not (itemID and List()[itemID]) then return end
  List()[itemID] = nil
  if not quiet then CM.Print(("Farm List: %s taken off."):format(Name(itemID))) end
  Refresh()
end

-- Empties the list. Items not done go back to the Task List (it buys
-- whatever isn't on the Farm List).
function F.Clear()
  ns.ListChanged()
  local open, n = 0, 0
  for _, r in ipairs(F.Rows()) do
    n = n + 1
    if not r.done then open = open + 1 end
  end
  wipe(List())
  CM.Print(n > 0 and ("Farm List cleared (%d items). %s"):format(n, open > 0
    and ("%d not done yet are back on the Task List to buy."):format(open) or "All were done.")
    or "Farm List: already empty.")
  Refresh()
end

function F.ChangeGoal(itemID, delta)
  local e = List()[itemID]
  if not e then return end
  e.goal = math.max(1, (e.goal or 0) + delta)
  Refresh()
end

-- Sorted rows: { id, name, goal, have, done, missing, value }.
function F.Rows()
  local out = {}
  for id, e in pairs(List()) do
    local have = Have(id)
    local missing = math.max(0, (e.goal or 0) - have)
    local each = API.GetPrice(id, "auction.market") or API.GetPrice(id, "auction.min")
    out[#out + 1] = { id = id, name = Name(id), goal = e.goal or 0, have = have, done = missing == 0,
      missing = missing, each = each, value = each and each * missing }
  end
  table.sort(out, function(a, b)
    if a.done ~= b.done then return not a.done end
    return tostring(a.name) < tostring(b.name)
  end)
  return out
end

-- ------------------------------------------------------------------
-- Where to farm
-- ------------------------------------------------------------------
-- The places seen most for an item: { { zone, what, n, lo, hi }, ... }.
function F.Places(itemID, max)
  local out = {}
  for _, s in pairs(Finds()[itemID] or {}) do out[#out + 1] = s end
  table.sort(out, function(a, b) return (a.n or 0) > (b.n or 0) end)
  while #out > (max or 4) do table.remove(out) end
  return out
end

function F.Hint(itemID)
  local n = tostring(Name(itemID) or ""):lower()
  return ns.FarmHints and ns.FarmHints[n]
end

-- Tooltip lines about where to get an item.
function F.WhereLines(itemID)
  local lines = {}
  local places = F.Places(itemID, 4)
  for _, p in ipairs(places) do
    local lvl = ""
    if p.lo and p.hi then lvl = p.lo == p.hi and (" (level %d)"):format(p.lo) or (" (level %d to %d)"):format(p.lo, p.hi) end
    lines[#lines + 1] = { ("%s: %s%s"):format(tostring(p.zone), tostring(p.what), lvl), ("%d seen"):format(p.n or 0) }
  end
  local hint = F.Hint(itemID)
  if hint then lines[#lines + 1] = (#places > 0 and "Rough tip: " or "Where to farm (rough tip): ") .. hint end
  if #places == 0 and not hint then
    lines[#lines + 1] = "Where to farm: no data yet. It learns when one of your characters loots or gathers one."
  elseif #places == 0 then
    lines[#lines + 1] = "Your own finds show here once you loot or gather one."
  end
  return lines
end

-- What the player just did to open the loot: a gathering spell's name.
local lastGather, lastGatherAt
F.GATHER = { Mining = true, ["Herb Gathering"] = true, Herbalism = true, Skinning = true, Fishing = true,
  Disenchanting = true, Prospecting = true, Milling = true }

function F.SpellCast(spellID)
  local name = C_Spell and C_Spell.GetSpellName and C_Spell.GetSpellName(spellID)
    or (GetSpellInfo and GetSpellInfo(spellID))
  if name and F.GATHER[name] then lastGather, lastGatherAt = name, GetTime() end
end

local function Worth(itemID)
  if List()[itemID] then return true end
  local classID = C_Item and C_Item.GetItemInfoInstant and select(6, C_Item.GetItemInfoInstant(itemID))
  return classID == 7 -- trade goods
end

-- The creature or gathering a loot slot came from: what, level.
local function Source(guid)
  local kind = guid and guid:match("^(%a+)")
  local gather = lastGatherAt and GetTime() - lastGatherAt < 8 and lastGather or nil
  for _, unit in ipairs({ "target", "mouseover", "focus" }) do
    if guid and UnitGUID(unit) == guid then
      local name, level = UnitName(unit), UnitLevel(unit)
      if gather == "Skinning" then name = "Skinning " .. tostring(name) end
      return name, level and level > 0 and level or nil
    end
  end
  if gather then return gather, nil end
  if kind == "GameObject" then return "a node or chest", nil end
  if kind == "Item" then return "opening an item", nil end
  if kind == "Creature" or kind == "Vehicle" then return "creatures", nil end
  return nil
end

function F.Note(itemID, count, what, level, zone)
  if not (itemID and what and zone and zone ~= "") then return end
  local item = Finds()[itemID] or {}
  Finds()[itemID] = item
  local key = zone .. "|" .. what
  local s = item[key]
  if not s then
    s = { n = 0, zone = zone, what = what }
    item[key] = s
    -- Keep the places seen most.
    local list = {}
    for k, v in pairs(item) do list[#list + 1] = { k = k, n = v.n or 0 } end
    if #list > MAX_SOURCES then
      table.sort(list, function(a, b) return a.n < b.n end)
      for i = 1, #list - MAX_SOURCES do if list[i].k ~= key then item[list[i].k] = nil end end
    end
  end
  s.n = (s.n or 0) + (count or 1)
  s.t = time()
  if level then
    s.lo = math.min(s.lo or level, level)
    s.hi = math.max(s.hi or level, level)
  end
end

local function LootReady()
  if not (GetNumLootItems and GetLootSlotLink) then return end
  local zone = GetZoneText and GetZoneText() or ""
  local any = false
  for slot = 1, GetNumLootItems() do
    local link = GetLootSlotLink(slot)
    local itemID = link and tonumber(link:match("item:(%d+)"))
    if itemID and Worth(itemID) then
      local _, _, qty = GetLootSlotInfo(slot)
      local guid = GetLootSourceInfo and GetLootSourceInfo(slot)
      local what, level = Source(guid)
      F.Note(itemID, tonumber(qty) or 1, what, level, zone)
      any = true
    end
  end
  if any and window and window:IsShown() then ns.Debounce("Farm list", 1, F.Refresh) end
end

-- ------------------------------------------------------------------
-- The window
-- ------------------------------------------------------------------
local function Build()
  local f = ns.ListWindow.New("CueTheCashierFarmListFrame", "Farm List", 340, 360, 56)
  CM.CloseOnEscape(f)
  f:LoadPosition(ns.db.settings, "farmPos")
  f.OnMoved = function(self) self:SavePosition(ns.db.settings, "farmPos") end
  -- 0.61.0 (a tester mixed the two up): plain names.
  f:AddButton("Clear all", 80, function() F.Clear() end,
    "Empties the whole Farm List. What you haven't farmed yet goes back to the Task List, to buy.")
  f:AddButton("Remove done", 100, function()
    for _, r in ipairs(F.Rows()) do if r.done then F.Remove(r.id, true) end end
    Refresh()
  end, "Takes the items you have enough of off the list.")
  return f
end

function F.Lines()
  local rows = F.Rows()
  local lines = {}
  if #rows == 0 then
    lines[1] = { left = GRAY .. "Nothing to farm yet. Shift+click a shopping row in the Task List to add it.|r" }
    return lines, 0
  end
  local total = 0
  for _, r in ipairs(rows) do
    local tip = { { "Goal", r.goal }, { "You have", ("%d (all characters)"):format(r.have) } }
    local fe = List()[r.id]
    if fe and fe.forItem then tip[#tip + 1] = { "For", Name(fe.forItem) } end
    if r.missing > 0 and r.each then
      tip[#tip + 1] = { "Missing on the AH", Money(r.value) }
      total = total + r.value
    end
    for _, l in ipairs(F.WhereLines(r.id)) do tip[#tip + 1] = l end
    tip[#tip + 1] = "Shift-click: goal +" .. STEP .. ". Right-click: goal -" .. STEP .. ". Ctrl+right-click: take it off."
    local id = r.id
    lines[#lines + 1] = {
      left = r.done and ("%s%s %d / %d|r"):format(GREEN, r.name, r.have, r.goal) or ("%s %d / %d"):format(r.name, r.have, r.goal),
      right = r.done and (GREEN .. "done|r") or (r.value and Money(r.value) or ""),
      itemID = id, tip = tip,
      onClick = function(button)
        if button == "RightButton" then
          if IsControlKeyDown and IsControlKeyDown() then F.Remove(id) else F.ChangeGoal(id, -STEP) end
        elseif IsShiftKeyDown and IsShiftKeyDown() then
          F.ChangeGoal(id, STEP)
        end
      end }
  end
  return lines, total
end

function F.Refresh()
  if not (window and window:IsShown()) then return end
  local lines, total = F.Lines()
  window:SetLines(lines)
  if window.totals then window.totals:SetText(total > 0 and ("Saves about %s"):format(Money(total)) or "") end
end

function F.Show()
  window = window or Build()
  window:Show()
  window:Raise()
  F.Refresh()
end

function F.Toggle()
  if window and window:IsShown() then window:Hide() else F.Show() end
end

-- An item from what was typed: a link, an ID, or (part of) the name of an
-- item on the list, a recipe's output or reagent, or one the game knows.
function F.Find(text)
  text = (text or ""):gsub("^%s+", ""):gsub("%s+$", "")
  if text == "" then return nil end
  local id = tonumber(text:match("item:(%d+)") or text:match("^(%d+)$"))
  if id then return id end
  local want, exact, part = text:lower(), nil, nil
  local function Try(itemID)
    local n = tostring(Name(itemID) or ""):lower()
    if n == want then exact = exact or itemID elseif n:find(want, 1, true) then part = part or itemID end
  end
  for itemID in pairs(List()) do Try(itemID) end
  for _, r in pairs(ns.db.recipes or {}) do
    if r.out then Try(r.out) end
    for _, g in ipairs(r.reagents or {}) do Try(g.id) end
  end
  if exact or part then return exact or part end
  local gid = C_Item and C_Item.GetItemInfoInstant and C_Item.GetItemInfoInstant(text)
  return tonumber(gid)
end

-- /cmp farm [add <item> [goal] | remove <item>]
function F.Command(rest)
  rest = rest or ""
  local cmd, more = rest:match("^(%S*)%s*(.-)%s*$")
  cmd = (cmd or ""):lower()
  if cmd == "clear" then F.Clear(); return end
  if cmd == "add" or cmd == "remove" then
    local goal = tonumber(more:match("%s(%d+)$") or "")
    local text = goal and more:gsub("%s%d+$", "") or more
    local itemID = F.Find(text)
    if not itemID then CM.Print(("Usage: /cmp farm %s <item name or link>%s"):format(cmd, cmd == "add" and " [goal]" or "")); return end
    if cmd == "add" then F.Add(itemID, goal) else F.Remove(itemID) end
  else
    F.Toggle()
  end
end

-- Control Center row.
function F.Register(module)
  CM.RegisterEvent("FarmList", "LOOT_READY", function() ns.Safe("Farm loot", LootReady) end)
  CM.RegisterEvent("FarmList", "UNIT_SPELLCAST_SUCCEEDED", function(_, unit, _, spellID)
    if unit == "player" then ns.Safe("Farm gather", function() F.SpellCast(spellID) end) end
  end)
  CM.RegisterEvent("FarmList", "BAG_UPDATE_DELAYED", function()
    if window and window:IsShown() then ns.Debounce("Farm list", 1, F.Refresh) end
  end)
  if module then module:RegisterCommand("farm", function(_, rest) F.Command(rest) end, "/cmp farm [add <item> [goal]|remove <item>|clear]") end
  if not API.RegisterControlSection then return end
  API.RegisterControlSection("farm", { title = "Farming", order = 12, rows = function()
    local n, done = 0, 0
    for _, r in ipairs(F.Rows()) do n = n + 1; if r.done then done = done + 1 end end
    local text = n > 0 and ("Farm List: %d items (%d done)"):format(n, done) or "Farm List: empty"
    return { { text = text, tip = "Items you farm instead of buying, with a goal and where to find them.",
      buttons = { { text = "Farm List", width = 90, tip = "Opens the Farm List (/cmp farm).", onClick = function() F.Show() end },
        { text = "Clear all", width = 80, enabled = n > 0,
          tip = "Empties the whole Farm List (/cmp farm clear). What isn't done goes back to the Task List, to buy.",
          onClick = function() F.Clear() end } } } }
  end })
end

-- 0.60.0: is this item made (by a recipe this character knows) from
-- something on the Farm List? Then the Task List crafts it rather than
-- buying it.
function F.MadeFromFarm(itemID)
  if not next(List()) then return false end
  local known = ns.Char().known or {}
  for _, rid in ipairs(ns.Recipes.ForOutput(itemID, false)) do
    local r = ns.db.recipes[rid]
    if known[rid] and r and r.reagents then
      for _, g in ipairs(r.reagents) do if List()[g.id] then return true end end
    end
  end
  return false
end
