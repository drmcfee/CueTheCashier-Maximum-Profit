-- CueTheCashier Crafting: crafts you never want suggested (0.58.0).
--
-- Two ways to say "don't craft this":
--   * Block it: Ctrl+right-click a craft row in the Task List or the What
--     to craft guide, or /cmp prof block <item>. Blocked items are kept
--     per output item for all your characters on this account.
--   * A Crafting operation with Most to craft at once = 0.
-- Queue..., restock, groups, alt routing, "craft first" steps and the What
-- to craft guide skip them. Adding one by hand still works (with a note).
-- Undo: Control Center "Blocked crafts" (click the item), or
-- /cmp prof unblock <item>.
--
-- Saved: CueTheCashierCraftingDB.blocked[itemID] = time blocked.
-- Copyright (C) 2026 drmcfee. Licensed under the GNU GPL v3 or later; see LICENSE.
local _, ns = ...
local CM = CueTheCashier

local B = {}
ns.Blocked = B

local function List()
  if type(ns.db.blocked) ~= "table" then ns.db.blocked = {} end
  return ns.db.blocked
end

function B.Is(itemID) return itemID and List()[itemID] ~= nil or false end

-- Why an item is never crafted, or nil: blocked, or its Crafting
-- operation says Most to craft at once = 0.
function B.Never(itemID)
  if not itemID then return nil end
  if List()[itemID] then return "blocked (Control Center > Blocked crafts)" end
  local opName, s = ns.Restock.Operation(itemID)
  if opName and s and tonumber(s.maxCraft) == 0 then
    return ("Most to craft at once is 0 in \"%s\""):format(opName)
  end
  return nil
end

local function Refresh()
  if ns.CraftList and ns.CraftList.Refresh then ns.CraftList.Refresh() end
  if CM.API.RefreshControlCenter then CM.API.RefreshControlCenter() end
  if ns.Guides and ns.Guides.Refresh then ns.Safe("Guides", ns.Guides.Refresh) end
end

-- Blocks an item and takes it off the list: my own queue, every shared
-- task for it that hasn't started yet and the other characters' queues.
function B.Block(itemID)
  if not itemID then return end
  List()[itemID] = time()
  local name = ns.Costs.ItemName(itemID)
  local removed = 0
  for _, c in ipairs(ns.Crafters.Here()) do
    local q = c.char.queue
    if type(q) == "table" then
      for rid in pairs(q) do
        local r = ns.db.recipes[rid]
        if r and r.out == itemID then q[rid] = nil; removed = removed + 1 end
      end
    end
    if type(c.char.elsewhere) == "table" then c.char.elsewhere[itemID] = nil end
  end
  for id, t in pairs(ns.AltCraft.Tasks()) do
    if t.item == itemID and not ns.AltCraft.Started(t) then ns.AltCraft.Remove(id, true); removed = removed + 1 end
  end
  CM.Print(("%s is blocked: it won't be suggested or queued any more%s. Undo: Control Center > Blocked crafts, or /cmp prof unblock."):format(
    name, removed > 0 and " (taken off the Task List)" or ""))
  Refresh()
end

function B.Unblock(itemID)
  if not (itemID and List()[itemID]) then return end
  List()[itemID] = nil
  CM.Print(("%s is no longer blocked."):format(ns.Costs.ItemName(itemID)))
  Refresh()
end

-- Sorted { { id, name, t }, ... }.
function B.All()
  local out = {}
  for id, t in pairs(List()) do out[#out + 1] = { id = id, name = ns.Costs.ItemName(id), t = t } end
  table.sort(out, function(a, b) return tostring(a.name) < tostring(b.name) end)
  return out
end

-- An item from what the player typed: a link, an item ID or (part of) the
-- name of something a saved recipe makes, or a blocked item.
function B.Find(text)
  text = text and text:gsub("^%s+", ""):gsub("%s+$", "") or ""
  if text == "" then return nil end
  local id = tonumber(text:match("item:(%d+)") or text:match("^(%d+)$"))
  if id then return id end
  local want = text:lower()
  local exact, part
  local function Try(itemID)
    local n = tostring(ns.Costs.ItemName(itemID) or ""):lower()
    if n == want then exact = exact or itemID
    elseif n:find(want, 1, true) then part = part or itemID end
  end
  for itemID in pairs(List()) do Try(itemID) end
  for _, r in pairs(ns.db.recipes or {}) do if r.out then Try(r.out) end end
  return exact or part
end

-- /cmp prof block|unblock <item>
function B.Command(cmd, text)
  local itemID = B.Find(text)
  if not itemID then
    if cmd == "unblock" and #B.All() > 0 then
      local names = {}
      for _, e in ipairs(B.All()) do names[#names + 1] = e.name end
      CM.Print("Blocked crafts: " .. table.concat(names, ", ") .. ". /cmp prof unblock <item> unblocks one.")
    else
      CM.Print(("Usage: /cmp prof %s <item name or link>."):format(cmd))
    end
    return
  end
  if cmd == "block" then B.Block(itemID) else B.Unblock(itemID) end
end

-- Control Center section.
function B.Register()
  local API = CM.API
  if not API.RegisterControlSection then return end
  API.RegisterControlSection("blocked", { title = "Blocked crafts", order = 15, rows = function()
    local rows = {}
    for _, e in ipairs(B.All()) do
      local id = e.id
      rows[#rows + 1] = { text = tostring(e.name), buttons = {
        { text = "Unblock", width = 80, tip = "Lets Queue..., restock and the guides suggest this craft again.",
          onClick = function() B.Unblock(id) end },
      } }
    end
    if #rows == 0 then
      rows[1] = { text = "|cff808080None. Ctrl+right-click a craft in the Task List to block it.|r",
        tip = "Blocked crafts are never queued or suggested. A Crafting operation with Most to craft at once 0 does the same for a group." }
    end
    return rows
  end })
end
B.Register()
