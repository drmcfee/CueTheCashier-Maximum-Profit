-- CueTheCashier Crafting: the craft list.
--
-- A **Craft List** button in Blizzard's profession window (left of Create
-- All) offers two lists:
--   * All profitable recipes: every recipe this character knows, in every
--     profession, that makes a profit at today's prices;
--   * Only <open profession>: the same for the window that is open;
--   * Restock items: what your restock rules ask for (Restock.lua).
-- What to craft is shown on the Task List (TaskList.lua), in its
-- "Profession crafts" section; since 0.46.0 there is no separate Crafting
-- List window (one list). A reagent that is cheapest to craft
-- yourself becomes a craft of its own ("for reagents", made first). Each
-- finished craft is taken off the list. The list is saved per character.
--
-- Seen in game (0.45.0): C_TradeSkillUI.CraftRecipe works from a click on
-- our list while the profession window is open.
-- Copyright (C) 2026 drmcfee. Licensed under the GNU GPL v3 or later; see LICENSE.
local _, ns = ...
local CM = CueTheCashier
local API = CM.API

local L = {}
ns.CraftList = L

local listButton

local function Queue()
  local c = ns.Char()
  c.queue = c.queue or {}
  return c.queue
end

-- Crates on the Task List (0.52.0): the empty Waylaid Crate and the
-- bundle it is filled with go on the list like a craft's reagents, so the
-- Task List buys (or crafts) them.
-- ns.Char().crates[crateItemID] = { name, item = bundle itemID, count }.
local function Crates()
  local c = ns.Char()
  c.crates = type(c.crates) == "table" and c.crates or {}
  -- The first 0.52.0 build keyed them by the bundle item, with no item.
  for id, crate in pairs(c.crates) do
    if type(crate) ~= "table" or not crate.item then c.crates[id] = nil end
  end
  return c.crates
end
L.Crates = Crates

function L.AddCrate(crateID, name, item, count)
  Crates()[crateID] = { name = name, item = item, count = count }
  ns.ListChanged()
  CM.Print(("Task List: crate %s, filled with %d x %s."):format(tostring(name), count, ns.Costs.ItemName(item)))
  L.Refresh()
end

function L.RemoveCrate(crateID)
  local c = Crates()[crateID]
  Crates()[crateID] = nil
  ns.ListChanged()
  if c then CM.Print(("Task List: crate %s taken off."):format(tostring(c.name))) end
  L.Refresh()
end

local function Money(c) return API.FormatMoney(math.floor((c or 0) + 0.5)) end

local function ProfName(skill)
  local p = ns.Char().profs[skill]
  return p and p.name or ("Profession " .. tostring(skill))
end
L.ProfName = ProfName

local probing -- true while the supply check tries counts (Summary leaves the row spots alone)

-- Where each recipe sits on the Crafting List: { next = n, spot = { [recipeID] = n } }.
local function OrderTable()
  local c = ns.Char()
  if type(c.queueOrder) ~= "table" then c.queueOrder = {} end
  local o = c.queueOrder
  o.next = tonumber(o.next) or 0
  o.spot = o.spot or {}
  return o
end
L.OrderTable = OrderTable -- the Task List keeps its profession order here too (0.47.0)

-- Where a reagent comes from, in this order: your bags, the mailbox, the
-- bank, your other characters; what is still missing after that (and
-- after what you craft yourself) is bought.
-- alloc = { bags, mail, bank, alts = { { name, count }, ... } }
local function Allocate(e)
  -- 0.56.0: reagents other characters still mail here for shared tasks
  -- are on their way; they aren't fetched or bought here.
  local w, left = e.where, math.max(0, e.need - (e.coming or 0))
  local function Take(n)
    local t = math.min(left, n or 0)
    left = left - t
    return t
  end
  local a = { bags = Take(w.bags), mail = Take(w.mail), bank = Take(w.bank), alts = {} }
  for _, alt in ipairs(w.alts) do
    -- 0.55.0: what an alt keeps for its own crafts isn't sent back to you.
    local t = Take(alt.count - (e.reserved and e.reserved[alt.name] or 0))
    if t > 0 then a.alts[#a.alts + 1] = { name = alt.name, count = t } end
  end
  e.alloc = a
  e.buy = math.max(0, left - e.crafted)
end

-- ------------------------------------------------------------------
-- Building the list
-- ------------------------------------------------------------------

-- skillLine: only that profession; nil = all of this character's.
-- onlyItems: { [itemID] = true } to queue only recipes that make one of
-- these (the groups picked in the Queue window); nil = any.
-- Crafts a Crafting operation gives to another character (0.46.0):
-- ns.Char().elsewhere[itemID] = { who = name, count, note }.
local function Elsewhere()
  local c = ns.Char()
  if type(c.elsewhere) ~= "table" then c.elsewhere = {} end
  return c.elsewhere
end
L.Elsewhere = Elsewhere

-- Alt crafting (0.55.0): recipes of a profession this character
-- doesn't have go to the alt that has it (best skill first) and knows the
-- recipe, with the same rules as your own crafts (Crafting operation, or
-- one profitable craft you don't have yet). A Crafter named in the
-- operation still wins (handled above). Returns how many were routed.
-- task(f): makes or updates the shared task (0.66.0: A.Update, in place).
function L.RouteToAlts(skillLine, onlyItems, done, task)
  task = task or ns.AltCraft.Add
  local mine = ns.Char().profs or {}
  local n = 0
  local seen = {}
  for id, r in pairs(ns.db.recipes) do
    if r.out and r.skill and not mine[r.skill] and not done[r.out] and not seen[r.out]
      and (not skillLine or r.skill == skillLine) and (not onlyItems or onlyItems[r.out])
      and not ns.Blocked.Never(r.out) then
      for _, w in ipairs(ns.Crafters.WithProfession(r.skill)) do
        local rid = w.c.char.known and w.c.char.known[id] and ns.Crafters.RecipeOf(w.c.char, r.out)
        -- On its own queue: it decides that one itself. (0.66.0: a task
        -- it already has is updated in place below, not skipped.)
        local busy = rid and w.c.char.queue and w.c.char.queue[rid]
        if busy then
          seen[r.out] = true
          break
        end
        if rid then
          seen[r.out] = true
          local res = ns.Costs.Recipe(rid)
          local opName, settings = ns.Restock.Operation(r.out)
          local count = 0
          if opName then
            local who = ns.Crafters.WhoCrafts(r.out, settings)
            if not who or who.key == w.c.key or who.me then
              count = ns.Restock.FromOperation(r.out, res, opName, settings)
            end
          elseif res and res.profit and res.profit > 0 and (ns.Inventory.Where(r.out).total or 0) == 0 then
            count = 1
          end
          if count > 0 then
            done[r.out] = true
            -- 0.56.0: one shared task, the same on every character.
            if task({ recipe = rid, item = r.out, count = count, crafter = w.c.key, op = opName, auto = true,
              note = ("you don't have %s, %s does"):format(tostring(ns.db.recipes[rid] and ns.db.recipes[rid].name or "it"), w.c.name) }) then
              n = n + 1
            end
          end
          break
        end
      end
    end
  end
  return n
end

-- 0.66.0: Queue UPDATES the list in place (a tester's list, made on the
-- bank character, was turned upside down when Queue was pressed again on a
-- crafter). What is worked out here only changes counts: rows keep their
-- place, stage and where their crafts go; new rows go at the bottom; rows
-- the choice covers that are no longer worth making go, unless something
-- happened to them already. A crafter never queues its own copy of a
-- craft that is already a shared task for it. fresh = "Start over" (the
-- old full rebuild): this character's crafts and the shared tasks it
-- planned that nothing happened to yet go first.
function L.Build(skillLine, onlyItems, fresh)
  ns.ListChanged()
  local q = Queue()
  local _, myKey = ns.Char()
  local function InScope(skill, item)
    return (not skillLine or skill == skillLine) and (not onlyItems or (item and onlyItems[item])) and true or false
  end
  if fresh then
    wipe(q)
    wipe(Elsewhere())
    ns.AltCraft.DropUnstarted()
    local o = OrderTable()
    wipe(o.spot)
    o.next = 0
  else
    -- Reminders the choice covers are worked out again.
    local el = Elsewhere()
    for item, e in pairs(el) do
      if type(e) ~= "table" or not e.skill or InScope(e.skill, item) then el[item] = nil end
    end
  end
  local want = {}      -- this character's own crafts: [recipeID] = count
  local keepTasks = {} -- shared tasks asked for again: [taskId] = true
  local stats = { new = 0, changed = 0, same = 0, removed = 0 }
  local function Task(f)
    local t, how = ns.AltCraft.Update(f)
    if t then
      keepTasks[t.id] = true
      stats[how] = (stats[how] or 0) + 1
    end
    return t
  end
  local n = 0
  local done = {} -- output items already queued (one recipe each)
  for id in pairs(ns.Char().known) do
    local r = ns.db.recipes[id]
    local never = r and r.out and not done[r.out] and ns.Blocked.Never(r.out)
    if never then
      -- 0.58.0: blocked, or its Crafting operation says never craft.
      done[r.out] = true
      if (not skillLine or r.skill == skillLine) and (not onlyItems or onlyItems[r.out]) then
        CM.Debug(("Craft list: %s skipped: %s."):format(tostring(r.name), never))
      end
    elseif r and r.out and done[r.out] then
      -- already decided for this item
    elseif r and (not skillLine or r.skill == skillLine) and (not onlyItems or (r.out and onlyItems[r.out])) then
      local res = ns.Costs.Recipe(id)
      local opName, settings = ns.Restock.Operation(r.out)
      if opName then
        -- The item's Crafting operation decides: Lowest profit, Keep in
        -- stock and Most to craft at once. Use the cheapest recipe.
        local who, note = ns.Crafters.WhoCrafts(r.out, settings)
        if who and not who.me then
          -- Another character crafts it (operation's Crafter).
          if not done[r.out] then
            done[r.out] = true
            local count = ns.Restock.FromOperation(r.out, res, opName, settings)
            local rid = who.char and ns.Crafters.RecipeOf(who.char, r.out)
            local existing = who.key and ns.AltCraft.Ordered(who.key, r.out)
            if count > 0 and rid and who.key then
              -- 0.56.0: a shared task (reagents bought here, mailed to them);
              -- 0.66.0: one they already have only gets the new count.
              Task({ recipe = rid, item = r.out, count = count, crafter = who.key, op = opName, note = note })
            elseif count > 0 and existing then
              keepTasks[existing.id] = true
              CM.Debug(("Craft list: %s already on a task for %s."):format(tostring(r.name), tostring(who.name)))
            elseif count > 0 then
              -- They don't know the recipe (yet): a reminder only.
              Elsewhere()[r.out] = { who = who.name, key = who.key, count = count, note = note, op = opName, skill = r.skill }
            end
          end
        elseif not done[r.out] and ns.Restock.MyRecipe(r.out) == id and ns.AltCraft.Ordered(myKey, r.out) then
          -- 0.66.0: already a shared task for this character (another one
          -- planned it): not queued twice.
          done[r.out] = true
          CM.Debug(("Craft list: %s is already a task for you."):format(tostring(r.name)))
        elseif not done[r.out] and ns.Restock.MyRecipe(r.out) == id then
          done[r.out] = true
          local count, why = ns.Restock.FromOperation(r.out, res, opName, settings)
          if count > 0 then
            want[id] = count
            n = n + 1
            if note then CM.Debug(("Craft list: %s: %s."):format(tostring(r.name), note)) end
          else
            CM.Debug(("Craft list: %s skipped: %s."):format(tostring(r.name), why))
          end
        end
      elseif res and res.profit and res.profit > 0 and not done[r.out] then
        -- No Crafting operation: one craft, unless you already have the
        -- item (bags, bank, mail, auctions or an alt), e.g. just made it.
        done[r.out] = true
        local have = r.out and ns.Inventory.Where(r.out).total or 0
        if have > 0 then
          CM.Debug(("Craft list: %s skipped: you have %d."):format(tostring(r.name), have))
        elseif ns.AltCraft.Ordered(myKey, r.out) then
          CM.Debug(("Craft list: %s is already a task for you."):format(tostring(r.name)))
        else
          want[id] = 1
          n = n + 1
        end
      end
    end
  end
  n = n + L.RouteToAlts(skillLine, onlyItems, done, Task)
  -- This character's own crafts: new counts in place, new ones at the
  -- bottom (Summary gives them the next spot), the rest the choice covers go.
  for id, count in pairs(want) do
    if not q[id] then stats.new = stats.new + 1
    elseif q[id] ~= count then stats.changed = stats.changed + 1
    else stats.same = stats.same + 1 end
    q[id] = count
  end
  for id in pairs(q) do
    local r = ns.db.recipes[id]
    if not want[id] and r and InScope(r.skill, r.out) then
      q[id] = nil
      stats.removed = stats.removed + 1
    end
  end
  stats.removed = stats.removed + ns.AltCraft.DropUnwanted(keepTasks, function(t)
    local r = ns.db.recipes[t.recipe]
    return InScope(r and r.skill, t.item)
  end)
  L.lastBuild = stats
  CM.Log(("Craft list %s (%s): %d profitable; %d new, %d changed, %d the same, %d taken off."):format(
    fresh and "started over" or "updated", skillLine and ("skill line " .. skillLine) or "all professions", n,
    stats.new, stats.changed, stats.same, stats.removed))
  return n
end

-- { crafts = { { id, name, count, profit (all), each, forReagent }, ... },
--   reagents = { { id, need, have, where, alloc, crafted, buy, each, how, cost }, ... },
-- have counts every place you have it: bags and bank, the mailbox, and
-- your other characters on this server (see Inventory.lua).
--   cost, profit }
-- A reagent that is cheapest to craft yourself is added as a craft of its
-- own ("for reagents", made first), and its reagents join the list.
function L.Summary()
  local crafts, byID, need = {}, {}, {}
  local totalProfit, totalCost = 0, 0

  local function AddCraft(id, count, forReagent, makes)
    local res = ns.Costs.Recipe(id)
    if not (res and count > 0) then return end
    local c = byID[id]
    if not c then
      c = { id = id, name = res.recipe.name or ("recipe " .. id), count = 0, each = res.profit,
        skill = res.recipe.skill, forReagent = forReagent, parts = res.parts, made = res.made or 1,
        out = res.recipe.out }
      byID[id] = c
      crafts[#crafts + 1] = c
    end
    c.makes = c.makes or makes
    c.count = c.count + count
    if not forReagent then totalProfit = totalProfit + (res.profit or 0) * count end
    for _, p in ipairs(res.parts) do
      local e = need[p.id]
      if not e then
        local where = ns.Inventory.Where(p.id)
        e = { id = p.id, need = 0, crafted = 0, each = p.each, how = p.how, have = where.total, where = where }
        need[p.id] = e
      end
      e.need = e.need + p.qty * count
    end
  end

  for id, count in pairs(Queue()) do AddCraft(id, count, false) end
  -- Crates (0.52.0): the empty crate and its bundle like reagents, at
  -- their cheapest way.
  local function CrateNeed(itemID, count, name)
    local e = need[itemID]
    if not e then
      local each, how = ns.Costs.ReagentPrice(itemID)
      local where = ns.Inventory.Where(itemID)
      e = { id = itemID, need = 0, crafted = 0, each = each, how = how, have = where.total, where = where }
      need[itemID] = e
    end
    e.need = e.need + count
    e.crate = name
  end
  for crateID, crate in pairs(Crates()) do
    CrateNeed(crateID, 1, crate.name)
    CrateNeed(crate.item, crate.count or 0, crate.name)
  end
  -- Shared tasks (0.56.0). On the crafter: the craft, with what other
  -- characters still mail for it counted as on its way. Elsewhere: what is
  -- still to mail to the crafter is got here (bought, or from the mailbox,
  -- bank or other characters); the crafter's own stock is kept for it.
  local _, myKey = ns.Char()
  local coming = {} -- [itemID] = n other characters still mail here (applied after the reagent crafts)
  -- 0.57.0 (a tester's Linen Bags): crafts another character queued
  -- itself count here too, so every character shows the same shopping
  -- list; what that character lacks is bought here and mailed to it.
  local all = ns.AltCraft.Tasks()
  for _, q in ipairs(ns.AltCraft.QueueTasks()) do all[#all + 1] = q end
  for _, t in ipairs(all) do
    local res = not t.queue and ns.Costs.Recipe(t.recipe)
    local left = (t.count or 0) - (t.made or 0)
    if t.queue or (res and left > 0) then
      if t.crafter == myKey and not t.queue then
        AddCraft(t.recipe, left, false)
        local c = byID[t.recipe]
        if c then
          c.tasks = c.tasks or {}
          c.tasks[#c.tasks + 1] = t
          c.taskCount = (c.taskCount or 0) + left
        end
        for itemID in pairs(t.mail or {}) do
          local n = ns.AltCraft.ToSend(t, itemID)
          if n > 0 then coming[itemID] = (coming[itemID] or 0) + n end
        end
      else
        for itemID in pairs(t.mail or {}) do
          local short = ns.AltCraft.ToSend(t, itemID)
          if short > 0 then
            local where = ns.Inventory.Where(itemID)
            local e = need[itemID]
            if not e then
              local each, how = ns.Costs.ReagentPrice(itemID)
              e = { id = itemID, need = 0, crafted = 0, each = each, how = how, have = where.total, where = where }
              need[itemID] = e
            end
            e.reserved = e.reserved or {}
            if not e.reserved[t.crafterName] then
              local altHas = 0
              for _, alt in ipairs(where.alts) do if alt.name == t.crafterName then altHas = alt.count end end
              e.reserved[t.crafterName] = altHas
              e.have = e.have - altHas
            end
            e.need = e.need + short
            e.forAlt = e.forAlt or {}
            e.forAlt[t.crafterName] = (e.forAlt[t.crafterName] or 0) + short
            e.altCraft = true
          end
        end
      end
    end
  end
  -- Reagents to craft yourself (a few rounds: a crafted reagent can need one too).
  for _ = 1, 4 do
    local changed = false
    for itemID, e in pairs(need) do
      local short = e.need - e.have - e.crafted
      -- 0.60.0: what you farm the reagents for (Copper Ore on the Farm
      -- List for Copper Bar) is crafted, not bought.
      local farmed = e.how ~= "craft" and short > 0 and ns.FarmList and ns.FarmList.MadeFromFarm(itemID)
      if (e.how == "craft" or farmed) and short > 0 then
        -- 0.58.0: only a recipe this character knows. A reagent only
        -- another character can make is bought here instead (a tester's
        -- Cooking: every character showed as its crafter).
        local rid, res
        local known = ns.Char().known or {}
        local never = ns.Blocked.Never(itemID)
        for _, id in ipairs(never and {} or ns.Recipes.ForOutput(itemID, false)) do
          local r2 = known[id] and ns.Costs.Recipe(id)
          if r2 and r2.perItem and (not res or r2.perItem < res.perItem) then rid, res = id, r2 end
        end
        if not rid then
          local each, how = ns.Costs.AuctionValue(itemID)
          local vendor = API.GetPrice(itemID, "vendor.buy")
          if vendor and (not each or vendor < each) then each, how = vendor, "vendor" end
          e.each, e.how = each, how
        end
        if rid then
          -- 0.58.0 (a tester's Rough Blasting Powder: one queued to sell,
          -- and more needed for Rough Dynamite): a craft that is also on
          -- the list to sell gets the extra crafts on the same row
          -- (forUse), and its reagents are counted for them too.
          local n = math.ceil(short / (res.made or 1))
          e.crafted = e.crafted + n * (res.made or 1)
          local sold = byID[rid] and not byID[rid].forReagent and byID[rid]
          AddCraft(rid, n, true, itemID)
          if sold then sold.forUse = (sold.forUse or 0) + n end
          changed = true
        end
      end
    end
    if not changed then break end
  end
  -- 0.57.0: after the reagent crafts, so what a shared task mails for
  -- them (Linen Cloth for Bolt of Linen) counts as on its way too.
  for itemID, n in pairs(coming) do
    local e = need[itemID]
    if e then e.coming = (e.coming or 0) + n end
  end
  for _, c in ipairs(crafts) do
    c.profit = (not c.forReagent and c.each) and c.each * (c.count - (c.forUse or 0)) or nil
  end
  if not probing then
    L.forUse = {}
    for _, c in ipairs(crafts) do if c.forUse then L.forUse[c.id] = c.forUse end end
  end
  -- 0.47.0: which crafts on the list use each reagent craft, and how many
  -- of its item they need (the Task List's "craft first" steps).
  for _, c in ipairs(crafts) do
    if (c.forReagent or c.forUse) and c.makes then
      c.usedBy, c.needed = {}, 0
      for _, p in ipairs(crafts) do
        for _, part in ipairs(p.parts or {}) do
          if p ~= c and part.id == c.makes then
            c.usedBy[#c.usedBy + 1] = p
            c.needed = c.needed + part.qty * p.count
          end
        end
      end
    end
  end
  -- Reagent crafts first (they are made first), then each keeps the spot
  -- it got when it came on the list (0.42.0): one more or one less
  -- doesn't move rows around. New ones go last, most profitable first.
  local order = probing and { next = 0, spot = {} } or OrderTable() -- trial counts don't touch the spots
  local fresh = {}
  for _, c in ipairs(crafts) do if not order.spot[c.id] then fresh[#fresh + 1] = c end end
  table.sort(fresh, function(a, b)
    if (a.profit or 0) ~= (b.profit or 0) then return (a.profit or 0) > (b.profit or 0) end
    return a.name < b.name
  end)
  for _, c in ipairs(fresh) do
    order.next = order.next + 1
    order.spot[c.id] = order.next
  end
  -- Spots of recipes no longer on the list go.
  for id in pairs(order.spot) do if not byID[id] then order.spot[id] = nil end end
  if not next(order.spot) then order.next = 0 end
  table.sort(crafts, function(a, b)
    if (a.forReagent or false) ~= (b.forReagent or false) then return a.forReagent and true or false end
    -- A craft to sell that other crafts also use comes before them.
    if (a.forUse ~= nil) ~= (b.forUse ~= nil) then return a.forUse ~= nil end
    return order.spot[a.id] < order.spot[b.id]
  end)

  local reagents = {}
  for _, e in pairs(need) do
    Allocate(e)
    -- 0.60.0: on the Farm List: farmed, not bought.
    if e.buy > 0 and ns.FarmList and ns.FarmList.Has(e.id) then e.farm, e.buy = e.buy, 0 end
    e.cost = e.each and e.each * e.buy
    totalCost = totalCost + (e.cost or 0)
    reagents[#reagents + 1] = e
  end
  table.sort(reagents, function(a, b)
    if (a.buy > 0) ~= (b.buy > 0) then return a.buy > 0 end
    return (a.cost or 0) > (b.cost or 0)
  end)
  L.SetTopPrices(crafts, need)
  return { crafts = crafts, reagents = reagents, cost = totalCost, profit = totalProfit }
end

-- ------------------------------------------------------------------
-- Crafting
-- ------------------------------------------------------------------

-- The first recipe on the list the open window can make now.
-- How many of a recipe your bags can make now. In game (0.19.4) Forever's
-- recipe info has no numAvailable, so: C_TradeSkillUI.GetCraftableCount if
-- the client has it, else count the saved reagents in your bags.
local function CanMake(id, info)
  local T = C_TradeSkillUI
  if info and info.numAvailable then return info.numAvailable, "numAvailable" end
  if T.GetCraftableCount then
    local ok, n = pcall(T.GetCraftableCount, id)
    if ok and type(n) == "number" then return n, "GetCraftableCount" end
  end
  local r = ns.db.recipes[id]
  if not (r and r.reagents and #r.reagents > 0) then return 0, "no reagents saved" end
  local n = math.huge
  for _, g in ipairs(r.reagents) do
    local have = CM.ItemCount(g.id, false)
    n = math.min(n, math.floor(have / math.max(1, g.qty or 1)))
  end
  return n, "bags"
end

local function NextCraftable()
  local T = C_TradeSkillUI
  if not (T and T.GetRecipeInfo) then return nil end
  local line = ns.Professions.OpenProfession()
  local why = {}
  for _, c in ipairs(L.Summary().crafts) do
    if not line or c.skill == line then
      local info = T.GetRecipeInfo(c.id)
      local n, how = CanMake(c.id, info)
      why[#why + 1] = ("%s: learned %s, can make %s (%s)"):format(c.name, tostring(info and info.learned), tostring(n), how)
      if info and info.learned and n > 0 then
        return c.id, math.min(c.count, n), c.name
      end
    else
      why[#why + 1] = ("%s: skill line %s, open window is %s"):format(c.name, tostring(c.skill), tostring(line))
    end
  end
  CM.Log("Craft: nothing to make. " .. (#why > 0 and table.concat(why, "; ") or "the list is empty"))
end

function L.CraftNext()
  local id, count, name = NextCraftable()
  if not id then
    CM.Print("Nothing on the craft list can be made in this window right now (missing reagents, or another profession).")
    return
  end
  if not (C_TradeSkillUI and C_TradeSkillUI.CraftRecipe) then
    CM.Print("This client has no C_TradeSkillUI.CraftRecipe; craft it from Blizzard's window.")
    return
  end
  CM.Debug(("Craft list: crafting %s x%d (recipe %d)."):format(tostring(name), count, id))
  local ok, err = pcall(C_TradeSkillUI.CraftRecipe, id, count)
  if not ok then CM.Debug("CraftRecipe ERROR: " .. tostring(err)) end
end

-- ------------------------------------------------------------------
-- Crafting from the Task List (0.45.0)
-- A craft row on the Task List: one click opens the right profession and
-- starts the craft, but only when every reagent is in your bags; otherwise
-- nothing opens and the missing reagents are listed.
-- ------------------------------------------------------------------

-- Reagents your bags lack for `count` crafts of a recipe, from the saved
-- recipe: { { id, need, have }, ... } (empty = all there), and how many
-- crafts your bags can make. nil when the recipe's reagents aren't known yet.
function L.BagCheck(id, count)
  local r = ns.db.recipes[id]
  if not (r and r.reagents and #r.reagents > 0) then return nil end
  count = math.max(1, count or 1)
  local missing, can = {}, math.huge
  for _, g in ipairs(r.reagents) do
    local qty = math.max(1, g.qty or 1)
    local have = CM.ItemCount(g.id, false)
    can = math.min(can, math.floor(have / qty))
    if have < qty * count then missing[#missing + 1] = { id = g.id, need = qty * count, have = have } end
  end
  return missing, can
end

local function StartCraft(id, count, name)
  if not (C_TradeSkillUI and C_TradeSkillUI.CraftRecipe) then
    CM.Print("This client has no C_TradeSkillUI.CraftRecipe; craft it from Blizzard's window.")
    return
  end
  CM.Debug(("Task List: crafting %s x%d (recipe %d)."):format(tostring(name), count, id))
  local ok, err = pcall(C_TradeSkillUI.CraftRecipe, id, count)
  if not ok then CM.Debug("CraftRecipe ERROR: " .. tostring(err)) end
end

-- Opens the craft's profession window (the game only crafts from a click
-- made while it is open, so the next click crafts). True when asked.
local function OpenFor(c)
  local T = C_TradeSkillUI
  if not (c.skill and T and T.OpenTradeSkill) then
    CM.Print("This client can't open a profession from an addon; open it from your spellbook.")
    return false
  end
  local ok, err = pcall(T.OpenTradeSkill, c.skill)
  CM.Log(("Task List: open %s (%s) for %s: %s"):format(ProfName(c.skill), tostring(c.skill), tostring(c.name),
    ok and "asked" or tostring(err)))
  return ok
end

-- 0.67.0: with the mailbox open, reagents for `count` crafts that your
-- bags lack and the inbox has (mails with cash on delivery left out).
-- Returns items for CM.MailTake.Take ({ { id, count } }), how many crafts
-- bags + mail can make, and { { id, n } } of what comes out of the mail.
-- nil when the mailbox is closed, nothing is missing or the mail has none.
function L.MailCheck(id, count)
  local MT = CM.MailTake
  if not (MT and MT.IsOpen()) then return nil end
  local r = ns.db.recipes[id]
  if not (r and r.reagents and #r.reagents > 0) then return nil end
  count = math.max(1, count or 1)
  local items, from, can = {}, {}, math.huge
  for _, g in ipairs(r.reagents) do
    local qty = math.max(1, g.qty or 1)
    local have = CM.ItemCount(g.id, false)
    local want = qty * count
    local inMail = have < want and MT.InMail(g.id) or 0
    if inMail > 0 then
      items[#items + 1] = { id = g.id, count = want }
      from[#from + 1] = { id = g.id, n = math.min(inMail, want - have) }
    end
    can = math.min(can, math.floor((have + inMail) / qty))
  end
  if #items == 0 then return nil end
  return items, math.min(can, count), from
end

local function MissingText(missing)
  local parts = {}
  for _, m in ipairs(missing) do
    parts[#parts + 1] = ("%d x %s"):format(m.need - m.have, ns.Costs.ItemName(m.id))
  end
  return table.concat(parts, ", ")
end

-- After the mailbox take: say what to click. Seen in game (0.67.0 test):
-- a craft started when the take is over (not from your click) is blocked
-- by the game, so the next click on the row crafts.
function L.AfterMailTake(c)
  local missing, can = L.BagCheck(c.id, 1)
  if not missing then return end
  if #missing > 0 then
    CM.Print(("Not crafting %s: still missing in your bags: %s."):format(tostring(c.name), MissingText(missing)))
  else
    CM.Print(("The reagents are in your bags. Click %s on the Task List again to craft %d."):format(
      tostring(c.name), math.min(c.count or 1, can)))
  end
  L.Refresh()
end

-- c = a craft from L.Summary().crafts.
function L.CraftFromTask(c)
  if not (c and c.id) then return end
  -- 0.67.0: mailbox open and the inbox has what the bags lack: take just
  -- that (saves bag space); the next click crafts. Full bags: crafts with
  -- what is there.
  local items, mailCan = L.MailCheck(c.id, c.count or 1)
  if items and mailCan > 0 then
    if not (c.skill and c.skill == ns.Professions.OpenProfession()) then OpenFor(c) end
    local n = CM.MailTake.Take(items, {
      say = "Taking %d mail attachments out of the mailbox for " .. tostring(c.name) .. "...",
      done = function() ns.Safe("Mailbox craft", L.AfterMailTake, c) end })
    if n > 0 then return end
  end
  local missing, can = L.BagCheck(c.id, 1)
  if not missing then
    CM.Print(("CueTheCashier doesn't know the reagents for %s yet. Open its profession window once."):format(tostring(c.name)))
    return
  end
  if #missing > 0 then
    CM.Print(("Not crafting %s: missing in your bags: %s."):format(tostring(c.name), MissingText(missing)))
    return
  end
  local count = math.min(c.count or 1, can)
  if count < (c.count or 1) then
    CM.Print(("Your bags have reagents for %d of %d %s; crafting %d."):format(can, c.count, tostring(c.name), count))
  end
  if c.skill and c.skill == ns.Professions.OpenProfession() then
    StartCraft(c.id, count, c.name)
    return
  end
  -- Seen in game (0.45.0): the game only starts a craft from a click
  -- made while its profession window is open, so the first click opens the
  -- window and the second one crafts.
  if OpenFor(c) then
    CM.Print(("%s is open. Click %s on the Task List again to craft it (the game needs a second click)."):format(
      ProfName(c.skill), tostring(c.name)))
  end
end

-- Kept so older calls (Module.lua) do nothing harmful.
function L.PendingCraft() end

-- A craft finished: one off the list. Retail recipe IDs are spell IDs.
function L.SpellDone(spellID)
  -- 0.68.0: every finished craft counts down its Task List row.
  local made = ns.MadeCount()
  made[spellID] = (made[spellID] or 0) + 1
  -- 0.58.0: a craft to sell that other crafts on the list need too: the
  -- ones for those crafts come first (the made item counts in your bags),
  -- so the count to sell only goes down once they are done. 0.67.0 (a
  -- tester's 40 Rough Blasting Powder, 20 to sell and 20 for other crafts,
  -- vanished after 20): this now comes before a shared task, which used to
  -- count the first crafts as its own, so the task was done after 20.
  if L.forUse and (L.forUse[spellID] or 0) > 0 then
    L.forUse[spellID] = L.forUse[spellID] - 1
    L.Refresh()
    return
  end
  -- 0.56.0: a shared task this character crafts.
  if ns.AltCraft.CraftDone(spellID) then
    L.Refresh()
    return
  end
  local q = Queue()
  if q[spellID] then
    q[spellID] = q[spellID] - 1
    if q[spellID] <= 0 then q[spellID] = nil end
    -- 0.66.0: "Send finished crafts to" another character: a mail row.
    local r = ns.db.recipes[spellID]
    if r and r.out then
      local res = ns.Costs.Recipe(spellID)
      ns.AltCraft.OwnCraftMade(r.out, (res and res.made) or r.q1 or 1)
    end
    L.Refresh()
  end
end

-- ------------------------------------------------------------------
-- Shopping: the reagents to get go on CueTheCashier's shopping list, where
-- the Shopping tab at the auction house and the merchant button find them.
-- ------------------------------------------------------------------
local lastPublished
function L.MaxPercent() return tonumber(ns.db.settings.shopMaxPercent) or 120 end

-- The most to pay for one auction reagent, e.top (0.50.0): the
-- usual ceiling (list price x /cmp prof max), or more when every queued
-- craft using it still makes its minimum profit (the Crafting operation's
-- Lowest profit) at that price. A craft's room above its minimum profit is
-- shared over its auction reagents by what they cost, so even if all of
-- them cost their top price, the craft still makes its minimum profit.
-- Crafts without an operation or a minimum profit only get the ceiling.
-- 0.71.0: a reagent used by a craft with a minimum profit is never bought
-- over what that craft can afford (before, the 120% ceiling always
-- applied, so a craft with 10% room could be bought into a loss).
local function MinProfit(c)
  if not (c.out and API.GetItemOperation and API.GetOperationPrice) then return nil end
  local op = API.GetItemOperation(c.out, "craft")
  if not op then return nil end
  local minP = API.GetOperationPrice("craft", op, "minProfit", c.out)
  return minP and minP * (c.made or 1)
end

function L.SetTopPrices(crafts, need)
  local extra = {} -- [itemID] = most extra per item, the lowest of all crafts using it
  local bounded = {} -- [itemID] = true when a craft with a minimum profit uses it
  for _, c in ipairs(crafts) do
    local minP = not c.forReagent and c.each and MinProfit(c)
    local room = minP and (c.each - minP) or 0
    local spend = 0
    for _, p in ipairs(c.parts or {}) do
      local e = need[p.id]
      if e and e.each and e.how and e.how:find("^auction") then spend = spend + p.each * p.qty end
    end
    for _, p in ipairs(c.parts or {}) do
      local e = need[p.id]
      if e and e.each and e.how and e.how:find("^auction") then
        local x = 0
        if room > 0 and spend > 0 and p.qty > 0 then x = room * (p.each * p.qty / spend) / p.qty end
        extra[p.id] = math.min(extra[p.id] or x, x)
        if minP then bounded[p.id] = true end
      end
    end
  end
  for id, e in pairs(need) do
    if e.each then
      local ceiling = e.each * L.MaxPercent() / 100
      if bounded[id] then
        e.top = math.floor(e.each + (extra[id] or 0) + 0.5)
      else
        e.top = math.floor(math.max(ceiling, e.each + (extra[id] or 0)) + 0.5)
      end
      e.overCeiling = e.top > math.floor(ceiling + 0.5) or nil
    end
  end
end

function L.Publish(summary)
  local items, parts = {}, {}
  for _, e in ipairs(summary.reagents) do
    local from = e.how == "vendor" and "vendor" or (e.how and e.how:find("^auction") and "auction") or nil
    if e.buy > 0 and from and e.each then
      items[e.id] = { quantity = e.buy, from = from, price = math.floor(e.each + 0.5),
        maxPrice = from == "auction" and e.top or nil }
      parts[#parts + 1] = e.id .. ":" .. e.buy .. ":" .. from .. ":" .. tostring(items[e.id].maxPrice)
    end
  end
  table.sort(parts)
  local key = table.concat(parts, ",")
  if key == lastPublished then return end
  lastPublished = key
  CM.API.SetShoppingList("CueTheCashier_Crafting", items)
end

-- Clicking a reagent to buy it: auction items go to the Shopping tab
-- (message to the Auctioning module), vendor items to the open merchant.
-- anyPrice (0.58.0, Ctrl-click): buy even above the max price.
function L.BuyReagent(e, anyPrice)
  if not e or e.buy <= 0 then return end
  local fromAH = e.how and e.how:find("^auction")
  if fromAH and AuctionHouseFrame and AuctionHouseFrame:IsShown() then
    CM.SendMessage("CM_SHOP_ITEM", e.id, anyPrice and true or nil)
  elseif e.how == "vendor" and MerchantFrame and MerchantFrame:IsShown() then
    ns.Merchant.BuyItem(e.id)
  elseif fromAH then
    CM.Print("Open the auction house to buy " .. ns.Costs.ItemName(e.id) .. ".")
  elseif e.how == "vendor" then
    CM.Print("Open a merchant that sells " .. ns.Costs.ItemName(e.id) .. " to buy it.")
  end
end

-- ------------------------------------------------------------------
-- Enough on the auction house? (0.42.0) When a recipe goes on the
-- list N times but the reagents to buy aren't all for sale at or under the
-- Shopping tab's top price (list price x /cmp prof max), ask: none, what is
-- for sale, or all N. Counts come from the last full scan (0.42.0 or newer
-- saves how many are for sale per price step); without them nobody asks.
-- ------------------------------------------------------------------

-- Reagents short on the auction house: total missing, { { id, buy, forSale } }.
-- liveSupply[itemID]: what the Shopping tab just found for sale under the
-- top price (0.49.0); it wins over the last full scan's count.
local liveSupply = {}
local function Shortage(summary)
  local total, list = 0, {}
  if not API.GetAuctionSupply then return 0, list end
  for _, e in ipairs(summary.reagents) do
    if e.buy > 0 and e.each and e.how and e.how:find("^auction") then
      local forSale = liveSupply[e.id] or API.GetAuctionSupply(e.id, e.top)
      if forSale and forSale < e.buy then
        total = total + (e.buy - forSale)
        list[#list + 1] = { id = e.id, buy = e.buy, forSale = forSale }
      end
    end
  end
  return total, list
end

-- Most crafts of one recipe (up to want) that add no shortage, the rest of
-- the list as it is.
local function Affordable(id, want)
  local q = Queue()
  local keep = q[id]
  local was = probing
  probing = true
  q[id] = nil
  local ok, lo = pcall(function()
    local base = Shortage(L.Summary())
    local lo, hi = 0, want
    while lo < hi do
      local mid = math.ceil((lo + hi) / 2)
      q[id] = mid
      if Shortage(L.Summary()) <= base then lo = mid else hi = mid - 1 end
    end
    return lo
  end)
  q[id] = keep
  probing = was
  if not ok then error(lo) end
  return lo
end

local function RecipeName(id)
  local r = ns.db.recipes[id]
  return r and r.name or ("recipe " .. id)
end

local function ShortText(list)
  local parts = {}
  for i, x in ipairs(list) do
    if i > 4 then parts[#parts + 1] = "..." break end
    parts[#parts + 1] = ("%s: %d for sale, %d needed"):format(ns.Costs.ItemName(x.id), x.forSale, x.buy)
  end
  return table.concat(parts, "\n")
end

local function Set(id, n)
  Queue()[id] = n > 0 and n or nil
end

-- Recipes queued with "Only N" / "What's for sale" (0.49.0): if the
-- reagents are gone when you buy, they come off the list (L.SupplySeen).
local function Limited()
  local c = ns.Char()
  c.queueLimited = type(c.queueLimited) == "table" and c.queueLimited or {}
  return c.queueLimited
end

-- 0.49.0: while the "not enough on the auction house" question is
-- open, the short recipes are NOT on the list (nothing gets bought or
-- crafted for them). L.waiting = { ask = function, ids = { [id] = n } }
-- until you answer; the Task List shows a line to ask again.
L.waiting = nil
local function Wait(ids, ask)
  L.waiting = { ids = ids, ask = ask }
end
local function Answered()
  L.waiting = nil
end

-- Crafts waiting for that answer, or 0.
function L.WaitingCount()
  local n = 0
  for _, c in pairs(L.waiting and L.waiting.ids or {}) do n = n + c end
  return n
end

function L.AskAgain()
  if L.waiting and L.waiting.ask then L.waiting.ask() end
end

-- One recipe went from `before` to its count now (Add to list, +1 clicks).
-- [recipeID] = true: you said "All" for it, so adding more doesn't ask
-- again (0.50.0, a tester: one warning is enough) until it is made or taken off
-- the list. Saved per character, so a /reload doesn't ask again.
-- 0.67.0 (the open Cured Light Hide bug): an "All" answer held for
-- good, so later Queue presses with more crafts never asked again. Now it
-- holds the count you said yes to: [recipeID] = n. More than n asks again,
-- and it is forgotten once the recipe leaves the list. Old answers saved
-- as true are dropped (asked once more).
local function Accepted()
  local c = ns.Char()
  c.queueAccepted = type(c.queueAccepted) == "table" and c.queueAccepted or {}
  for id, v in pairs(c.queueAccepted) do if type(v) ~= "number" then c.queueAccepted[id] = nil end end
  return c.queueAccepted
end
local function IsAccepted(id, n)
  local v = Accepted()[id]
  return v ~= nil and n <= v
end
-- 0.50.0: only when a recipe first goes on the list. Adding more to
-- one already queued never asks, whatever the first answer was.
function L.CheckSupply(id, before)
  local want = Queue()[id] or 0
  if (before or 0) > 0 or want <= 0 or IsAccepted(id, want) then return end
  local can = Affordable(id, want)
  if can >= want then return end
  local _, list = Shortage(L.Summary())
  before = before or 0
  local text = ("%d x %s: the auction house only has reagents for %d at prices that keep your minimum profit (or up to %d%% of the list price).\n\n%s\n\nHow many to queue?")
    :format(want, RecipeName(id), can, L.MaxPercent(), ShortText(list))
  -- Not queued until you answer (0.49.0).
  Set(id, before)
  local function Ask()
    local answers = {}
    answers[#answers + 1] = { before == 0 and "None" or ("Keep " .. before), function()
      Answered(); Set(id, before); L.Refresh() end }
    if can ~= before then answers[#answers + 1] = { "Only " .. can, function()
      Answered(); Set(id, can); Limited()[id] = true; L.Refresh() end } end
    answers[#answers + 1] = { "All " .. want, function()
      Answered(); Set(id, want); Accepted()[id] = want; Limited()[id] = nil; L.Refresh() end }
    CM.Choose(text, answers)
  end
  Wait({ [id] = want - before }, Ask)
  CM.Log(("Supply check: %s held back (%d wanted, reagents for %d) until you answer."):format(RecipeName(id), want, can))
  L.Refresh()
  Ask()
end

-- A whole list was made (Craft List button): one question for all the
-- recipes that are short, most profitable first.
-- What the supply check saw, into the log (0.47.0, a tester's Cured Light Hide
-- case: 20 queued, 6 Light Hide for sale, no question asked).
-- 0.67.0: also reagents with no price or no scan data (those can't be
-- checked, so nobody was asked: one chat line says so) and, per recipe,
-- what the check decided.
local function LogSupply(summary)
  local noData = {}
  for _, e in ipairs(summary.reagents) do
    if e.buy > 0 and not e.each then
      CM.Log(("Supply check: %s: need to buy %d, no price known (%s): not checked."):format(
        ns.Costs.ItemName(e.id), e.buy, tostring(e.how)))
    end
    if e.buy > 0 and e.each and e.how and e.how:find("^auction") then
      local top = e.top
      local forSale, exact = API.GetAuctionSupply(e.id, top)
      CM.Log(("Supply check: %s: need to buy %d (need %d, have %d), for sale up to %s%s: %s%s."):format(
        ns.Costs.ItemName(e.id), e.buy, e.need or 0, e.have or 0, API.FormatMoney(top),
        e.overCeiling and " (over the ceiling, crafts keep their minimum profit)" or "",
        forSale and tostring(forSale) or "no scan data", forSale and not exact and " (estimate)" or ""))
      if not forSale and not liveSupply[e.id] then noData[#noData + 1] = ns.Costs.ItemName(e.id) end
    end
  end
  if #noData > 0 then
    CM.Print(("Supply check: no auction house scan data for %s, so CueTheCashier can't tell if there are enough. A full scan fixes that."):format(
      table.concat(noData, ", ")))
  end
end

function L.CheckSupplyAll()
  local q = Queue()
  if API.GetAuctionSupply then ns.Safe("Supply log", LogSupply, L.Summary()) end
  for id in pairs(Accepted()) do if not q[id] then Accepted()[id] = nil end end
  local total = Shortage(L.Summary())
  CM.Log(("Supply check: %d recipes queued, %d reagents short on the auction house in all."):format(
    (function() local n = 0 for _ in pairs(q) do n = n + 1 end return n end)(), total))
  if total <= 0 then return end
  -- What can be held back: your own queued recipes, and (0.58.0, a
  -- tester wasn't asked) shared tasks you planned for another character
  -- that nothing happened to yet. { key, name, full, each, set(n) }
  local entries = {}
  for _, c in ipairs(L.Summary().crafts) do
    if not c.forReagent and q[c.id] then
      local id = c.id
      entries[#entries + 1] = { key = id, name = RecipeName(id), full = q[id], each = c.each or 0,
        accepted = IsAccepted(id, q[id]), set = function(n) q[id] = n > 0 and n or nil end,
        limit = function(on) Limited()[id] = on or nil end }
    end
  end
  local _, myKey = ns.Char()
  for _, t in ipairs(ns.AltCraft.Tasks()) do
    if ns.AltCraft.PlannedBy(t) == myKey and not ns.AltCraft.Started(t) and (t.count or 0) > 0 then
      local res = ns.Costs.Recipe(t.recipe)
      entries[#entries + 1] = { key = "task" .. t.id, name = RecipeName(t.recipe) .. " on " .. tostring(t.crafterName),
        full = t.count, each = res and res.profit or 0,
        accepted = type(t.accepted) == "number" and t.count <= t.accepted,
        set = function(n) ns.AltCraft.SetCount(t, n) end,
        accept = function() t.accepted = t.count end, drop = function() ns.AltCraft.Remove(t.id, true) end }
    end
  end
  table.sort(entries, function(a, b) return a.each > b.each end)
  local function Afford(x)
    x.set(0)
    local base = Shortage(L.Summary())
    local lo, hi = 0, x.full
    while lo < hi do
      local mid = math.ceil((lo + hi) / 2)
      x.set(mid)
      if Shortage(L.Summary()) <= base then lo = mid else hi = mid - 1 end
    end
    return lo
  end
  -- Plan: each in turn takes what is left on the auction house.
  probing = true
  for _, x in ipairs(entries) do x.set(0) end
  local short = {}
  local ok, err = pcall(function()
    for _, x in ipairs(entries) do
      x.plan = Afford(x)
      x.set(x.plan)
      if x.plan < x.full and not x.accepted then short[#short + 1] = x end
    end
  end)
  for _, x in ipairs(entries) do x.set(x.full) end
  probing = false
  if not ok then error(err) end
  for _, x in ipairs(entries) do
    CM.Log(("Supply check: %s: %d queued, reagents for %d%s."):format(x.name, x.full, x.plan or 0,
      (x.plan or 0) >= x.full and "" or (x.accepted and " (you said All for this many before: not asked)" or " (asked)")))
  end
  if #short == 0 then return end
  local _, list = Shortage(L.Summary())
  local lines = {}
  for i, x in ipairs(short) do
    if i > 6 then lines[#lines + 1] = "..." break end
    lines[#lines + 1] = ("%s: %d of %d"):format(x.name, x.plan, x.full)
  end
  local text = ("%d recipes on the list need more reagents than the auction house has at prices that keep your minimum profit (or up to %d%% of the list price):\n\n%s\n\n%s\n\nQueue them?")
    :format(#short, L.MaxPercent(), table.concat(lines, "\n"), ShortText(list))
  -- Not queued until you answer (0.49.0).
  local held = {}
  for _, x in ipairs(short) do x.set(0); held[x.key] = x.full end
  local function Ask()
    CM.Choose(text, {
      { "None of them", function()
        Answered()
        for _, x in ipairs(short) do x.set(0); if x.drop then x.drop() end end
        L.Refresh()
      end },
      { "What's for sale", function()
        Answered()
        for _, x in ipairs(short) do
          x.set(x.plan)
          if x.plan > 0 and x.limit then x.limit(true) end
          if x.plan == 0 and x.drop then x.drop() end
        end
        L.Refresh()
      end },
      { "All", function()
        Answered()
        for _, x in ipairs(short) do
          x.set(x.full)
          if x.accept then x.accept() else Accepted()[x.key] = x.full end
          if x.limit then x.limit(false) end
        end
        L.Refresh()
      end },
    })
  end
  Wait(held, Ask)
  CM.Log(("Supply check: %d recipes held back until you answer."):format(#short))
  L.Refresh()
  Ask()
end

-- The Shopping tab looked an item up (0.49.0): forSale under the top
-- price. Recipes queued with "What's for sale" / "Only N" that now lack it
-- (someone bought it first) are made smaller or taken off, with a chat line.
function L.SupplySeen(itemID, forSale)
  if not itemID or not forSale then return end
  local lim = Limited()
  if not next(lim) then return end
  liveSupply[itemID] = forSale
  local q = Queue()
  local ok, err = pcall(function()
    for id in pairs(lim) do
      local want = q[id]
      if not want then
        lim[id] = nil
      elseif Shortage(L.Summary()) > 0 then
        local can = Affordable(id, want)
        if can < want then
          Set(id, can)
          if can == 0 then
            lim[id] = nil
            CM.Print(("Task List: %s removed: the %s for it is gone from the auction house (%d left under your top price).")
              :format(RecipeName(id), ns.Costs.ItemName(itemID), forSale))
          else
            CM.Print(("Task List: %s down to %d: the %s for the rest is gone from the auction house (%d left under your top price).")
              :format(RecipeName(id), can, ns.Costs.ItemName(itemID), forSale))
          end
        end
      end
    end
  end)
  liveSupply[itemID] = nil
  if not ok then error(err) end
  L.Refresh()
end

-- ------------------------------------------------------------------
-- Changing how many of a recipe are queued.
-- ------------------------------------------------------------------
local function Change(recipeID, delta)
  ns.ListChanged()
  local q = Queue()
  q[recipeID] = math.max(0, (q[recipeID] or 0) + delta)
  if q[recipeID] == 0 then q[recipeID] = nil end
  L.Refresh()
end

-- Adds n of a recipe to the list by hand (any recipe you know, profitable
-- or not); a negative n takes some off. Returns the new count.
function L.Add(recipeID, n)
  if not ns.Char().known[recipeID] then
    CM.Print("You don't know that recipe on this character.")
    return 0
  end
  local before = Queue()[recipeID] or 0
  local r0 = ns.db.recipes[recipeID]
  local never = n > 0 and r0 and r0.out and ns.Blocked.Never(r0.out)
  if never then CM.Print(("|cff808080Added by hand, though it is %s.|r"):format(never)) end
  Change(recipeID, n)
  if n > 0 then ns.Safe("Supply check", function() L.CheckSupply(recipeID, before) end) end
  local q = Queue()[recipeID] or 0
  local r = ns.db.recipes[recipeID]
  local held = L.waiting and L.waiting.ids and L.waiting.ids[recipeID]
  if held then
    -- 0.50.0 (a tester's log said "0 x" here): it waits for your answer.
    CM.Print(("Task List: %s waits for your answer (not enough on the auction house)."):format(r and r.name or ("recipe " .. recipeID)))
  else
    CM.Print(("Task List: %d x %s."):format(q, r and r.name or ("recipe " .. recipeID)))
  end
  return q
end

function L.Count(recipeID) return Queue()[recipeID] or 0 end

-- ------------------------------------------------------------------
-- One list (0.46.0): the Crafting List window is gone. Its crafts are
-- the Task List's "Profession crafts" section, and the Task List has its
-- Queue... and Clear buttons. The queue itself (ns.Char().queue) is the
-- same saved table as before, so nothing queued is lost.
-- ------------------------------------------------------------------
-- Task List row: one more / one less (shift-click / right-click).
function L.ChangeCount(id, delta)
  local before = Queue()[id] or 0
  Change(id, delta)
  if delta > 0 then ns.Safe("Supply check", function() L.CheckSupply(id, before) end) end
end

-- Task List buttons.
function L.Clear()
  ns.ListChanged()
  wipe(Queue())
  -- 0.57.0 (a tester couldn't clear the list): the list is shared, so Clear
  -- empties it on every character of this server: all shared tasks (also
  -- ones already mailed or made) and the other characters' own crafts.
  local tasks, crafts = ns.AltCraft.ClearAll(), 0
  for _, c in ipairs(ns.Crafters.Here()) do
    if not c.me then
      for _, field in ipairs({ "queue", "elsewhere", "queueAccepted", "queueLimited", "sendBack" }) do
        if type(c.char[field]) == "table" then
          if field == "queue" then for _ in pairs(c.char.queue) do crafts = crafts + 1 end end
          wipe(c.char[field])
        end
      end
    end
  end
  if tasks + crafts > 0 then
    CM.Print(("Task List cleared on all your characters (%d shared tasks, %d crafts of other characters)."):format(tasks, crafts))
  end
  if type(ns.Char().sendBack) == "table" then wipe(ns.Char().sendBack) end
  wipe(Crates())
  wipe(Elsewhere())
  wipe(Accepted())
  wipe(Limited())
  Answered()
  -- 0.63.0: also the Expired auctions rows (they stayed after Clear).
  if CM.API.DismissExpiredAuctions then CM.Try("Clear expired", CM.API.DismissExpiredAuctions) end
  L.Refresh()
end

function L.QueueMenu(owner)
  local _, name = ns.Professions.OpenProfession()
  if not (MenuUtil and MenuUtil.CreateContextMenu) then
    L.Open("all")
    return
  end
  MenuUtil.CreateContextMenu(owner, function(_, root)
    root:CreateTitle("Queue")
    root:CreateButton("All profitable recipes", function() L.Open("all") end)
    if name then root:CreateButton("Only " .. tostring(name), function() L.Open("open") end) end
    root:CreateButton("Restock items", function() L.Open("restock") end)
    root:CreateButton("From groups...", function() ns.GroupPicker.Show() end)
    -- 0.66.0: Queue updates the list; this is the old full rebuild.
    root:CreateDivider()
    local over = root:CreateButton("Start over", function() L.Open("all", true) end)
    if over and over.SetTooltip then
      over:SetTooltip(function(tip)
        GameTooltip_SetTitle(tip, "Start over")
        GameTooltip_AddNormalLine(tip, "Builds the list again from nothing (all profitable recipes): this character's crafts and the shared tasks it planned that nothing happened to yet are taken off first. Queue only updates the list.")
      end)
    end
  end)
end

function L.Refresh()
  -- Made or taken off the list: the next time asks again.
  local q, acc = Queue(), Accepted()
  for id in pairs(acc) do if not q[id] then acc[id] = nil end end
  if ns.UI and ns.UI.UpdateAddButton then ns.UI.UpdateAddButton() end
  local s = L.Summary()
  L.Publish(s)
  if ns.TaskList then ns.TaskList.Refresh(s) end
end

function L.Show()
  ns.TaskList.Show()
  L.Refresh() -- also puts the reagents on the AH/vendor shopping list
end

-- Profession window opened: the Task List opens too when it has crafts
-- (unless "Open the Task List by itself" is off). It stays open when the
-- profession window closes, like at the other places.
function L.WindowOpened()
  L.Refresh()
  -- 0.65.0: recipes may load a moment later; draw the order again then
  if ns.TaskList then ns.Debounce("Task list profession", 0.6, function() ns.TaskList.Refresh() end) end
  if ns.db.settings.shopAuto == false or not (next(Queue()) or #ns.AltCraft.MyCrafts() > 0) then return end
  ns.TaskList.Show()
  ns.TaskList.Refresh()
end

-- 0.65.0: that profession's crafts leave the top of the Task List.
function L.WindowClosed()
  if ns.TaskList then ns.Debounce("Task list profession", 0.2, function() ns.TaskList.Refresh() end) end
end

function L.ForgetDock()
  CM.Print("The Crafting List is part of the Task List now (0.46.0): drag the Task List where you like it.")
end

-- What changed, for the chat line (0.66.0).
local function Changes(st)
  if not st then return "" end
  return (" (%d new, %d changed, %d taken off)"):format(st.new or 0, st.changed or 0, st.removed or 0)
end

-- fresh = "Start over" (0.66.0); otherwise the list is updated in place.
function L.Open(which, fresh)
  local line, name = ns.Professions.OpenProfession()
  local n
  if which == "restock" then
    wipe(Limited())
    local skipped
    local q = Queue()
    if fresh then
      wipe(q)
      wipe(Elsewhere())
      n, skipped = ns.Restock.Fill(q)
      L.lastBuild = nil
    else
      -- 0.66.0: in place. Counts change, new rows go at the bottom.
      local want = {}
      n, skipped = ns.Restock.Fill(want)
      local st = { new = 0, changed = 0, removed = 0 }
      for id, c in pairs(want) do
        if not q[id] then st.new = st.new + 1 elseif q[id] ~= c then st.changed = st.changed + 1 end
        q[id] = c
      end
      for id in pairs(q) do if not want[id] then q[id] = nil; st.removed = st.removed + 1 end end
      L.lastBuild = st
    end
    CM.Print(("Craft list: %d items to restock%s%s."):format(n, fresh and "" or Changes(L.lastBuild),
      skipped > 0 and (", %d rules skipped (see /cmp prof restock)"):format(skipped) or ""))
  elseif which == "open" then
    if not line then CM.Print("Open a profession window first."); return end
    n = L.Build(line, nil, fresh)
    CM.Print(("Craft list: %d profitable recipes in %s%s."):format(n, tostring(name), fresh and "" or Changes(L.lastBuild)))
  else
    n = L.Build(nil, nil, fresh)
    CM.Print(("Craft list%s: %d profitable recipes in all your professions%s."):format(fresh and " started over" or "",
      n, fresh and "" or Changes(L.lastBuild)))
  end
  L.Show()
  ns.Safe("Supply check", L.CheckSupplyAll)
end

-- ------------------------------------------------------------------
-- The button in Blizzard's profession window
-- ------------------------------------------------------------------
local function ShowChoices(owner)
  local _, name = ns.Professions.OpenProfession()
  local onlyText = "Only " .. tostring(name or "this profession")
  if MenuUtil and MenuUtil.CreateContextMenu then
    MenuUtil.CreateContextMenu(owner, function(_, root)
      root:CreateTitle("Craft List")
      root:CreateButton("All profitable recipes", function() L.Open("all") end)
      root:CreateButton(onlyText, function() L.Open("open") end)
      root:CreateButton("Restock items", function() L.Open("restock") end)
      root:CreateButton("From groups...", function() ns.GroupPicker.Show() end)
      root:CreateButton("Task List", function() ns.TaskList.Show() end)
    end)
  else
    -- No menu API: left-click = only this profession, right-click = all.
    L.Open(owner.lastButton == "RightButton" and "all" or "open")
  end
end

-- Makes (or fills up) a group for a profession (the open one when line
-- is nil), with two sub-groups: Items (what its known recipes make) and
-- Materials (their reagents). Running it again only adds what is new.
-- 0.50.0: works from the saved recipes, so no window needs to be open
-- (the Control Center's Group and Update all buttons).
function L.MakeGroup(line, name)
  local API = CM.API
  if not API.AddItemsToGroup then return end -- core older than 0.25.0
  if not line then line, name = ns.Professions.OpenProfession() end
  if line and not name then
    local p = ns.Char().profs[line]
    name = p and p.name
  end
  if not (line and name) then
    CM.Print("Open a profession window first.")
    return
  end
  local items, mats, seenI, seenM = {}, {}, {}, {}
  local recipes = 0
  for recipeID in pairs(ns.Char().known or {}) do
    local r = ns.db.recipes[recipeID]
    if r and r.skill == line then
      recipes = recipes + 1
      if r.out and not seenI[r.out] then seenI[r.out] = true; items[#items + 1] = r.out end
      for _, e in ipairs(r.reagents or {}) do
        for _, id in ipairs({ e.id, unpack(e.alt or {}) }) do
          if not seenM[id] then seenM[id] = true; mats[#mats + 1] = id end
        end
      end
    end
  end
  if recipes == 0 then
    CM.Print(("No %s recipes read yet. Open its profession window once so CueTheCashier can read them."):format(name))
    return
  end
  local function Find(n, parent) return API.FindGroup(n, parent) or API.CreateGroup(n, parent) end
  local top = Find(name, nil)
  local newI = API.AddItemsToGroup(Find("Items", top), items)
  local newM = API.AddItemsToGroup(Find("Materials", top), mats)
  CM.Print(("Group %s: %d new items (of %d), %d new materials (of %d), from %d recipes. See /cmp > Groups."):format(
    name, newI, #items, newM, #mats, recipes))
end

-- Every profession of this character (Control Center "Update all").
function L.MakeAllGroups()
  local n = 0
  for line, p in pairs(ns.Char().profs or {}) do
    L.MakeGroup(line, p.name)
    n = n + 1
  end
  if n == 0 then CM.Print("No professions found on this character yet.") end
end

function L.HookButton(page)
  if listButton or not page then return end
  local skin = CM.Skins:Get()
  listButton = CreateFrame("Button", nil, page, skin.buttonTemplate)
  listButton:SetSize(100, 22)
  listButton:SetText("Craft List")
  listButton:RegisterForClicks("LeftButtonUp", "RightButtonUp")
  L.PlaceButton(page)
  listButton:SetScript("OnClick", function(self, button)
    self.lastButton = button
    ShowChoices(self)
  end)
  listButton:SetScript("OnEnter", function(self)
    GameTooltip:SetOwner(self, "ANCHOR_RIGHT")
    GameTooltip:AddLine("Craft List", 1, 1, 1)
    GameTooltip:AddLine("Queues the profitable recipes you know on the Task List, with the reagents to get for them.", nil, nil, nil, true)
    GameTooltip:Show()
  end)
  listButton:SetScript("OnLeave", function() GameTooltip:Hide() end)

  -- Make Group and Advertise moved to the Control Center in 0.50.0 (a tester:
  -- other addons replace this window and hid them).
  -- Above the page's own art, so it can't hide behind it.
  if page.GetFrameLevel then
    listButton:SetFrameStrata(page:GetFrameStrata() or "MEDIUM")
    listButton:SetFrameLevel((page:GetFrameLevel() or 1) + 20)
  end
  listButton:Show()
end

-- For /cmp prof: where the button is, so a missing button can be found.
function L.ButtonStatus()
  if not listButton then return "not made (no ProfessionsFrame.CraftingPage yet)" end
  local p, rel, rp, x, y = listButton:GetPoint(1)
  return ("shown %s, visible %s, level %s, anchored %s to %s %s (%s, %s), left %s bottom %s"):format(
    tostring(listButton:IsShown()), tostring(listButton:IsVisible()), tostring(listButton:GetFrameLevel()),
    tostring(p), rel and (rel.GetName and rel:GetName() or "a frame without a name") or "?",
    tostring(rp), tostring(x), tostring(y), tostring(listButton:GetLeft()), tostring(listButton:GetBottom()))
end

function L.PlaceButton(page)
  if not (listButton and page) then return end
  local s = ns.db.settings
  local x, y = s.listX or 0, s.listY or 0
  listButton:ClearAllPoints()
  local createAll = type(page.CreateAllButton) == "table" and page.CreateAllButton or nil
  local host = _G.ProfessionsFrame or page
  if not s.listAnchor and x == 0 and y == 0 and CM.Place then
    -- No spot set by hand (/cmp prof button): the first free one of these.
    local spots = {}
    if createAll then spots[#spots + 1] = { "RIGHT", createAll, "LEFT", -8, 0 } end
    spots[#spots + 1] = { "BOTTOMLEFT", page, "BOTTOMLEFT", 10, 8 }
    spots[#spots + 1] = { "TOPRIGHT", page, "TOPRIGHT", -40, -30 }
    spots[#spots + 1] = { "TOPRIGHT", host, "BOTTOMRIGHT", -12, -2 }
    CM.Place.Fit(listButton, host, spots, { name = "Craft List button" })
  elseif s.listAnchor == "top" then
    -- Fallback spot (/cmp prof button top): top right of the window.
    listButton:SetPoint("TOPRIGHT", page, "TOPRIGHT", -40 + x, -30 + y)
  elseif createAll then
    listButton:SetPoint("RIGHT", createAll, "LEFT", -8 + x, y)
  else
    listButton:SetPoint("BOTTOMLEFT", page, "BOTTOMLEFT", 10 + x, 8 + y)
  end
end
