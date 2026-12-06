-- CueTheCashier Crafting: Shift-click a recipe to put it on the Task List
-- (0.50.0).
--
-- a tester's profession addon draws its own window without our Add to list
-- button. Every profession window, Blizzard's or another addon's, links a
-- recipe when you Shift-click it: it hands the link to the game's chat
-- link code (ChatEdit_InsertLink). We watch that code (a post-hook; the
-- click itself is untouched):
--   * chat box open: nothing changes, the link goes into chat as always;
--   * chat box closed, a profession window open: the game had nowhere to
--     put the link, so we add 1 of that recipe to the Task List and say so
--     in chat.
-- Recipe links ("enchant:" / "spell:" with the recipe ID) and item links
-- of what a known recipe makes both work. Shift-clicks on your bags are
-- skipped (that splits a stack).
-- First build: every link seen while a profession window is open is
-- written to the log (/cmp log), to see what other addons send.
-- Copyright (C) 2026 drmcfee. Licensed under the GNU GPL v3 or later; see LICENSE.
local _, ns = ...
local CM = CueTheCashier

local S = {}
ns.ShiftAdd = S

-- Known recipe for a link, or nil. line: the open profession, preferred.
function S.RecipeFor(link, line)
  if type(link) ~= "string" then return nil end
  local known = ns.Char().known or {}
  local id = tonumber(link:match("enchant:(%d+)")) or tonumber(link:match("spell:(%d+)"))
    or tonumber(link:match("recipe:(%d+)"))
  if id and known[id] then return id end
  local item = tonumber(link:match("item:(%d+)"))
  if not item then return nil end
  local any
  for recipeID in pairs(known) do
    local r = ns.db.recipes[recipeID]
    if r and r.out == item then
      if not line or r.skill == line then return recipeID end
      any = any or recipeID
    end
  end
  return any
end

local function ChatOpen()
  local box = ChatEdit_GetActiveWindow and ChatEdit_GetActiveWindow()
  return box and box.IsShown and box:IsShown() and true or false
end

-- A Shift-click on a bag slot: splitting a stack, not linking a recipe.
local function OverBags()
  local focus
  if GetMouseFoci then
    local list = GetMouseFoci()
    focus = type(list) == "table" and list[1] or nil
  elseif GetMouseFocus then
    focus = GetMouseFocus()
  end
  for _ = 1, 3 do
    if not focus then return false end
    if focus.GetBagID or focus.bagID then return true end
    local name = focus.GetName and focus:GetName() or ""
    if name:find("ContainerFrame") or name:find("Bag") or name:find("Bank") then return true end
    focus = focus.GetParent and focus:GetParent() or nil
  end
  return false
end

-- One add per Shift-click, however many hooks see it.
local lastAdd = { id = nil, t = 0 }

-- A recipe was Shift-clicked (from a link, or from Blizzard's recipe list).
function S.OnRecipe(recipeID, from)
  if not recipeID or ChatOpen() or OverBags() then return end
  local now = GetTime and GetTime() or 0
  if lastAdd.id == recipeID and now - lastAdd.t < 0.4 then return end
  lastAdd.id, lastAdd.t = recipeID, now
  CM.Log(("Shift-click: recipe %s added (%s)."):format(tostring(recipeID), tostring(from)))
  ns.CraftList.Add(recipeID, 1) -- prints "Task List: N x Name."
  if CM.API.RefreshControlCenter then CM.API.RefreshControlCenter() end
end

function S.OnLink(link, from)
  if type(link) ~= "string" then return end
  local line = ns.Professions.OpenProfession()
  if not line then return end -- no profession window: not ours to handle
  local recipeID = S.RecipeFor(link, line)
  CM.Log(("Shift-click: %s via %s, chat %s, bags %s, recipe %s."):format((link:gsub("|", "||")), tostring(from),
    ChatOpen() and "open" or "closed", tostring(OverBags()), tostring(recipeID)))
  S.OnRecipe(recipeID, from)
end

-- 0.50.0 fix (a tester's first test: nothing was logged): newer clients send links
-- through ChatFrameUtil.InsertLink and HandleModifiedItemClick, not only
-- ChatEdit_InsertLink, so all three are watched.
function S.Hook()
  if S.hooked or not hooksecurefunc then return end
  S.hooked = true
  local done = {}
  local function Watch(owner, name, label)
    local fn = owner and owner[name]
    if type(fn) ~= "function" then return end
    if owner == _G then
      hooksecurefunc(name, function(link) ns.Safe("Shift-click", S.OnLink, link, label) end)
    else
      hooksecurefunc(owner, name, function(link) ns.Safe("Shift-click", S.OnLink, link, label) end)
    end
    done[#done + 1] = label
  end
  Watch(_G, "ChatEdit_InsertLink", "ChatEdit_InsertLink")
  Watch(_G, "HandleModifiedItemClick", "HandleModifiedItemClick")
  Watch(_G.ChatFrameUtil, "InsertLink", "ChatFrameUtil.InsertLink")
  CM.Log("Shift-click to add watches: " .. (#done > 0 and table.concat(done, ", ") or "nothing (no link functions found)"))
end

S.Hook()
