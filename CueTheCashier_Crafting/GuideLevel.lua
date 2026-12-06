-- CueTheCashier Crafting: the profession levelling guide (0.51.0).
--
-- For each skill point from where you are to your current maximum, the
-- recipe with the lowest cost per skill point:
--   cost per craft = reagents at their cheapest (auction house, vendor or
--                    own craft, like the Task List) minus what the made
--                    item brings at a vendor
--   skill-up chance = always while the recipe is orange; from yellow to
--                    gray it falls evenly from 100% to 0%
--   cost per point  = cost per craft / chance
-- Points in a row that use the same recipe become one step: "75-90:
-- about 18 x Embossed Leather Gloves". Click a step to put those crafts on
-- the Task List, where you buy everything.
--
-- Skill levels (yellow, gray) come from the game data (RecipeData.lua).
-- Recipes you know are always used. With the setting "Also suggest
-- recipes I haven't learned", trainer recipes are used too, and recipes
-- from a recipe item when a vendor you have visited sells that item;
-- those steps say where to learn them first. A trainer recipe's required
-- skill is not in the game data: it is guessed as yellow minus the
-- yellow-to-gray span (right for most 2004-era recipes, a few may be off).
-- Copyright (C) 2026 drmcfee. Licensed under the GNU GPL v3 or later; see LICENSE.
local _, ns = ...
local CM = CueTheCashier
local API = CM.API

local V = {}
ns.GuideLevel = V

-- Fields of a RecipeData entry.
local SKILL, YELLOW, GRAY, OUT, MADE, REAGENTS, SOURCE, ITEM, REQ = 1, 2, 3, 4, 5, 6, 7, 8, 9

function V.Unlearned() return ns.db.settings.guideUnlearned == true end

local function Data() return ns.RecipeData or {} end

local parsed = {}
local function Reagents(id)
  if parsed[id] then return parsed[id] end
  local list = {}
  local d = Data()[id]
  for item, qty in tostring(d and d[REAGENTS] or ""):gmatch("(%d+):(%d+)") do
    list[#list + 1] = { id = tonumber(item), qty = tonumber(qty) }
  end
  parsed[id] = list
  return list
end
V.Reagents = Reagents

function V.RecipeName(id)
  local r = ns.db.recipes[id]
  if r and r.name then return r.name end
  local name = C_Spell and C_Spell.GetSpellName and C_Spell.GetSpellName(id)
  if name then return name end
  local d = Data()[id]
  if d and d[OUT] and d[OUT] > 0 then return ns.Costs.ItemName(d[OUT]) end
  return "recipe " .. tostring(id)
end

-- Skill-up chance at skill s (0 to 1).
function V.Chance(d, s)
  local yellow, gray = d[YELLOW], d[GRAY]
  if s >= gray then return 0 end
  if s < yellow or gray <= yellow then return 1 end
  return (gray - s) / (gray - yellow)
end

-- The skill an unlearned recipe needs (guessed for trainer recipes).
function V.Required(d)
  if d[REQ] and d[REQ] > 0 then return d[REQ] end
  return math.max(1, d[YELLOW] - (d[GRAY] - d[YELLOW]))
end

-- One craft: cost, what the made items bring at a vendor, complete.
function V.CraftCost(id)
  local d = Data()[id]
  local known = ns.Char().known[id]
  local cost, complete = 0, true
  local res = known and ns.Costs.Recipe(id)
  if res and res.complete then
    cost = res.cost
  else
    for _, p in ipairs(Reagents(id)) do
      local each = ns.Costs.ReagentPrice(p.id)
      if each then cost = cost + each * p.qty else complete = false end
    end
  end
  local back = 0
  if d and d[OUT] and d[OUT] > 0 then
    back = (API.GetPrice(d[OUT], "vendor.sell") or 0) * (d[MADE] or 1)
  end
  return cost, back, complete
end

-- Recipe items for sale at vendors you visited that this character can
-- buy (0.52.0, a tester: gold price, and its reputation requirement met).
-- { [recipe item] = { vendor, price } }, read once per plan.
local vendorRecipes
function V.VendorRecipes()
  local out = {}
  for _, e in ipairs(API.GetVendorItems and API.GetVendorItems() or {}) do
    if e.recipe and e.canBuy == true and e.price then
      local old = out[e.itemID]
      if not old or e.price < old.price then out[e.itemID] = { vendor = e.vendor, price = e.price } end
    end
  end
  return out
end

-- How you get a recipe you don't know: "trainer", "vendor" (and the
-- vendor text and price) or nil when it can't be suggested.
function V.Source(id)
  local d = Data()[id]
  if not d then return nil end
  local src = d[SOURCE]
  if src == "t" or src == "a" then return "trainer" end
  if src == "i" and d[ITEM] and d[ITEM] > 0 then
    vendorRecipes = vendorRecipes or V.VendorRecipes()
    local v = vendorRecipes[d[ITEM]]
    if v then return "vendor", v.vendor, v.price end
  end
  return nil
end

-- Recipes to choose from for one skill line.
local function Candidates(line)
  local list = {}
  local known = ns.Char().known
  local unlearned = V.Unlearned()
  vendorRecipes = nil -- read again: prices, standings
  for id, d in pairs(Data()) do
    if d[SKILL] == line then
      local c
      if known[id] then
        c = { id = id, d = d, known = true, req = 0 }
      elseif unlearned then
        local how, where, price = V.Source(id)
        if how then c = { id = id, d = d, how = how, where = where, recipePrice = price, req = V.Required(d) } end
      end
      if c then
        c.cost, c.back, c.complete = V.CraftCost(id)
        c.net = math.max(c.cost - c.back, 0)
        if c.complete then list[#list + 1] = c end
      end
    end
  end
  return list
end

-- The plan from skill `from` up to `to`: { steps = { { c, from, to, crafts,
-- cost } }, gaps = { { from, to } }, total }.
function V.Plan(line, from, to)
  local cands = Candidates(line)
  local steps, gaps, total = {}, {}, 0
  local cur
  for s = from, to - 1 do
    local best, bestPer
    for _, c in ipairs(cands) do
      if s >= c.req then
        local chance = V.Chance(c.d, s)
        if chance > 0 then
          local per = c.net / chance
          -- Ties: the recipe already in use, then the one that stays useful longest.
          if not bestPer or per < bestPer - 0.01
            or (math.abs(per - bestPer) <= 0.01 and (c == (cur and cur.c) or (best ~= (cur and cur.c) and c.d[GRAY] > best.d[GRAY]))) then
            best, bestPer = c, per
          end
        end
      end
    end
    if best then
      local crafts = 1 / V.Chance(best.d, s)
      if cur and cur.c == best then
        cur.to, cur.crafts = s + 1, cur.crafts + crafts
      else
        cur = { c = best, from = s, to = s + 1, crafts = crafts }
        steps[#steps + 1] = cur
      end
      total = total + best.net * crafts
    else
      cur = nil
      local last = gaps[#gaps]
      if last and last.to == s then last.to = s + 1 else gaps[#gaps + 1] = { from = s, to = s + 1 } end
    end
  end
  local bought = {}
  for _, st in ipairs(steps) do
    st.count = math.ceil(st.crafts - 0.05)
    st.cost = st.c.net * st.crafts
    -- A recipe to buy first counts once (0.52.0).
    if st.c.recipePrice and not bought[st.c.id] then
      bought[st.c.id] = true
      st.cost = st.cost + st.c.recipePrice
      total = total + st.c.recipePrice
    end
  end
  return { steps = steps, gaps = gaps, total = total }
end

-- ------------------------------------------------------------------
-- The guide's lines
-- ------------------------------------------------------------------
local function Money(c) return API.FormatMoney(math.floor((c or 0) + 0.5)) end

local function Lines()
  local lines = {}
  local profs = {}
  for line, p in pairs(ns.Char().profs or {}) do
    local has = false
    for _, d in pairs(Data()) do if d[SKILL] == line then has = true break end end
    if has then profs[#profs + 1] = { line = line, p = p } end
  end
  table.sort(profs, function(a, b) return tostring(a.p.name) < tostring(b.p.name) end)
  if #profs == 0 then
    return { { left = "|cff808080No profession with recipes found on this character.|r" },
      { left = "|cff808080Open a profession window once so CueTheCashier can read it.|r" } }, ""
  end
  local pick = ns.db.settings.guideProf
  local chosen
  for _, e in ipairs(profs) do if e.line == pick then chosen = e end end
  -- None picked yet: the first one that still has skill to gain.
  if not chosen then
    for _, e in ipairs(profs) do if (e.p.rank or 0) < (e.p.max or 0) then chosen = e break end end
  end
  chosen = chosen or profs[1]
  for _, e in ipairs(profs) do
    local me = e == chosen
    lines[#lines + 1] = { left = (me and "|cffffd100> " or "|cffb0b0b0   ") .. tostring(e.p.name) .. "|r",
      right = ("%d / %d"):format(e.p.rank or 0, e.p.max or 0),
      tip = { tostring(e.p.name), "Click to see how to level it." },
      onClick = function() ns.db.settings.guideProf = e.line; ns.Guides.Refresh() end }
  end
  local p = chosen.p
  local from, to = p.rank or 1, p.max or 0
  lines[#lines + 1] = { left = " " }
  if to <= from then
    lines[#lines + 1] = { header = tostring(p.name) }
    lines[#lines + 1] = { left = ("You are at your maximum (%d). Learn the next rank at a trainer."):format(from) }
    return lines, ""
  end
  local plan = V.Plan(chosen.line, from, to)
  lines[#lines + 1] = { header = ("%s %d to %d"):format(tostring(p.name), from, to), right = Money(plan.total) }
  local rows = {}
  for _, st in ipairs(plan.steps) do rows[#rows + 1] = { from = st.from, st = st } end
  for _, gp in ipairs(plan.gaps) do rows[#rows + 1] = { from = gp.from, gap = gp } end
  table.sort(rows, function(a, b) return a.from < b.from end)
  for _, row in ipairs(rows) do
    if row.gap then
      lines[#lines + 1] = { left = ("|cffff8040%d-%d: no recipe found|r"):format(row.gap.from, row.gap.to),
        tip = { "No recipe found", "None of the recipes CueTheCashier can use still gives skill here, or their reagents have no price yet. "
          .. (V.Unlearned() and "Visit vendors that sell recipes, or scan the auction house." or "Turn on \"Also suggest recipes I haven't learned\" in the Guides settings.") } }
    else
      local st = row.st
      local c = st.c
      local name = V.RecipeName(c.id)
      local learn = ""
      if not c.known then
        learn = c.how == "vendor" and (" |cff40c0ff(buy the recipe first, %s)|r"):format(Money(c.recipePrice))
          or " |cff40c0ff(learn at the trainer first)|r"
      end
      local tip = { name,
        { "Skill", ("%d to %d"):format(st.from, st.to) },
        { "Crafts (about)", tostring(st.count) },
        { "Cost per craft", Money(c.cost) },
      }
      if c.back > 0 then tip[#tip + 1] = { "Vendor sells it back for", Money(c.back) } end
      tip[#tip + 1] = { "Orange / yellow / gray", ("< %d / %d / %d"):format(c.d[YELLOW], c.d[YELLOW], c.d[GRAY]) }
      for _, r in ipairs(Reagents(c.id)) do tip[#tip + 1] = { ("%d x %s"):format(r.qty * st.count, ns.Costs.ItemName(r.id)), " " } end
      if c.known then
        tip[#tip + 1] = "Click: put " .. st.count .. " on the Task List."
      elseif c.how == "vendor" then
        tip[#tip + 1] = ("The recipe is sold by %s for %s. Click: map pin to the vendor."):format(tostring(c.where), Money(c.recipePrice))
      else
        tip[#tip + 1] = ("Learned at your trainer (needs about %d skill). Learn it, then click again to put it on the Task List."):format(c.req)
      end
      lines[#lines + 1] = { left = ("%d-%d: %d x %s%s"):format(st.from, st.to, st.count, name, learn), right = Money(st.cost),
        tip = tip, itemID = (c.d[OUT] and c.d[OUT] > 0) and c.d[OUT] or nil,
        onClick = function()
          if ns.Char().known[c.id] then
            ns.CraftList.Add(c.id, st.count)
          elseif c.how == "vendor" then
            if API.PinVendor then API.PinVendor(c.d[ITEM]) end
          else
            CM.Print(("%s: learn it at your %s trainer first."):format(name, tostring(p.name)))
          end
        end }
    end
  end
  return lines, ("About %s to reach %d (reagents, less what vendors pay for the crafts)."):format(Money(plan.total), to)
end
V.Lines = Lines

ns.Guides.Register("level", { title = "Profession levelling", button = "Levelling", order = 10, lines = Lines })
