-- CueTheCashier Crafting: the "Cheapest crates" guide (0.52.0, Kim).
--
-- Waylaid Crates: you buy an empty "Waylaid Crate: ..." on the auction
-- house, fill it with one bundle from its list (for example 20 Thorium Ore)
-- and turn it in for gold, profession tokens and Supply Officer standing.
-- This guide lists every crate per tier with what it costs you now: the
-- empty crate plus its cheapest bundle (what you still need, bags and bank
-- of this character count, at the cheapest way to get it: auction house,
-- vendor or your own craft, like the Task List), cheapest first, next to
-- the gold the crate pays (about; from players, not from the game data).
-- Click a crate: the crate and its bundle go on the Task List, which then
-- lists what to buy or craft (Kim). Right-click: map pin to the turn-in.
--
-- The crates and bundles come from the game data (crate item -> its Use
-- spell's text). Fixed 4 Dec: the first build used an older per-item list.
-- Copyright (C) 2026 Kim. Licensed under the GNU GPL v3 or later; see LICENSE.
local _, ns = ...
local CM = CueTheCashier
local API = CM.API

local K = {}
ns.GuideCrates = K

-- The Waylaid Crate items (from the game data, build 1.60.1.71037): you
-- buy the empty crate on the auction house and fill it with ONE bundle from
-- its list. bundles = { { itemID, count }, ... }. Tiers: Apprentice 1,
-- Journeyman 2, Expert 3, Artisan 4.
K.CRATES = {
  { id = 248682, tier = 1, name = "Apprentice Herbs", bundles = { { 2447, 20 }, { 765, 20 }, { 2449, 10 }, { 785, 10 }, { 2450, 10 } } }, -- 20 Peacebloom, 20 Silverleaf, 10 Earthroot, 10 Mageroyal, 10 Briarthorn
  { id = 248683, tier = 1, name = "Apprentice Ore", bundles = { { 2770, 20 }, { 2771, 20 } } }, -- 20 Copper Ore, 20 Tin Ore
  { id = 248684, tier = 1, name = "Apprentice Textiles", bundles = { { 2589, 40 }, { 2318, 20 } } }, -- 40 Linen Cloth, 20 Light Leather
  { id = 248685, tier = 1, name = "Apprentice Curiosities", bundles = { { 10940, 20 }, { 10939, 4 }, { 10978, 6 }, { 11084, 2 } } }, -- 20 Strange Dust, 4 Greater Magic Essence, 6 Small Glimmering Shard, 2 Large Glimmering Shard
  { id = 248702, tier = 1, name = "Apprentice Fabrics", bundles = { { 4231, 2 }, { 2996, 20 } } }, -- 2 Cured Light Hide, 20 Bolt of Linen Cloth
  { id = 248703, tier = 1, name = "Apprentice Ingots", bundles = { { 2840, 20 }, { 3576, 20 }, { 2841, 10 } } }, -- 20 Copper Bar, 20 Tin Bar, 10 Bronze Bar
  { id = 248704, tier = 1, name = "Apprentice Parts", bundles = { { 4359, 16 }, { 4361, 16 }, { 4363, 4 } } }, -- 16 Handful of Copper Bolts, 16 Copper Tube, 4 Copper Modulator
  { id = 248686, tier = 2, name = "Journeyman Herbs", bundles = { { 3820, 10 }, { 2453, 10 }, { 3355, 10 }, { 3369, 10 }, { 3356, 10 } } }, -- 10 Stranglekelp, 10 Bruiseweed, 10 Wild Steelbloom, 10 Grave Moss, 10 Kingsblood
  { id = 248687, tier = 2, name = "Journeyman Ore", bundles = { { 2775, 10 }, { 2772, 20 } } }, -- 10 Silver Ore, 20 Iron Ore
  { id = 248688, tier = 2, name = "Journeyman Textiles", bundles = { { 2592, 20 }, { 4306, 40 }, { 2319, 20 } } }, -- 20 Wool Cloth, 40 Silk Cloth, 20 Medium Leather
  { id = 248689, tier = 2, name = "Journeyman Curiosities", bundles = { { 11083, 20 }, { 11082, 4 }, { 11138, 6 }, { 11139, 2 } } }, -- 20 Soul Dust, 4 Greater Astral Essence, 6 Small Glowing Shard, 2 Large Glowing Shard
  { id = 248705, tier = 2, name = "Journeyman Fabrics", bundles = { { 2997, 6 }, { 4305, 10 }, { 4233, 2 } } }, -- 6 Bolt of Woolen Cloth, 10 Bolt of Silk Cloth, 2 Cured Medium Hide
  { id = 248706, tier = 2, name = "Journeyman Ingots", bundles = { { 2842, 10 }, { 3575, 20 } } }, -- 10 Silver Bar, 20 Iron Bar
  { id = 248707, tier = 2, name = "Journeyman Parts", bundles = { { 4371, 8 }, { 4375, 7 }, { 4382, 4 }, { 10558, 45 } } }, -- 8 Bronze Tube, 7 Whirring Bronze Gizmo, 4 Bronze Framework, 45 Gold Power Core
  { id = 248690, tier = 3, name = "Earthly Expert Herbs", bundles = { { 3357, 20 }, { 3818, 10 }, { 3821, 10 }, { 3358, 10 } } }, -- 20 Liferoot, 10 Fadeleaf, 10 Goldthorn, 10 Khadgar's Whisker
  { id = 248691, tier = 3, name = "Flowering Expert Herbs", bundles = { { 3819, 10 }, { 4625, 10 }, { 8831, 20 }, { 8836, 10 } } }, -- 10 Wintersbite, 10 Firebloom, 20 Purple Lotus, 10 Arthas' Tears
  { id = 248692, tier = 3, name = "Expert Ore", bundles = { { 2776, 10 }, { 3858, 20 } } }, -- 10 Gold Ore, 20 Mithril Ore
  { id = 248693, tier = 3, name = "Expert Textiles", bundles = { { 4338, 40 }, { 4234, 20 } } }, -- 40 Mageweave Cloth, 20 Heavy Leather
  { id = 248694, tier = 3, name = "Expert Curiosities", bundles = { { 11137, 20 }, { 11135, 4 }, { 11177, 6 }, { 11178, 2 } } }, -- 20 Vision Dust, 4 Greater Mystic Essence, 6 Small Radiant Shard, 2 Large Radiant Shard
  { id = 248708, tier = 3, name = "Expert Fabrics", bundles = { { 4339, 8 }, { 4236, 2 } } }, -- 8 Bolt of Mageweave, 2 Cured Heavy Hide
  { id = 248709, tier = 3, name = "Expert Ingots", bundles = { { 3860, 20 }, { 3859, 15 }, { 3577, 10 } } }, -- 20 Mithril Bar, 15 Steel Bar, 10 Gold Bar
  { id = 248710, tier = 3, name = "Expert Parts", bundles = { { 4387, 8 }, { 10559, 5 }, { 10560, 12 }, { 10561, 5 } } }, -- 8 Iron Strut, 5 Mithril Tube, 12 Unstable Trigger, 5 Mithril Casing
  { id = 248695, tier = 4, name = "Earthly Artisan Herbs", bundles = { { 13464, 10 }, { 8838, 20 }, { 8839, 10 }, { 8845, 10 }, { 8846, 10 } } }, -- 10 Golden Sansam, 20 Sungrass, 10 Blindweed, 10 Ghost Mushroom, 10 Gromsblood
  { id = 248696, tier = 4, name = "Flowering Artisan Herbs", bundles = { { 13463, 20 }, { 13465, 20 }, { 13466, 20 }, { 13467, 20 } } }, -- 20 Dreamfoil, 20 Mountain Silversage, 20 Plaguebloom, 20 Icecap
  { id = 248697, tier = 4, name = "Artisan Ore", bundles = { { 7911, 10 }, { 10620, 20 }, { 11099, 20 } } }, -- 10 Truesilver Ore, 20 Thorium Ore, 20 Dark Iron Ore
  { id = 248698, tier = 4, name = "Artisan Textiles", bundles = { { 14047, 40 }, { 4304, 20 }, { 8170, 20 } } }, -- 40 Runecloth, 20 Thick Leather, 20 Rugged Leather
  { id = 248699, tier = 4, name = "Artisan Curiosities", bundles = { { 11176, 20 }, { 11175, 4 }, { 14343, 6 }, { 14344, 2 } } }, -- 20 Dream Dust, 4 Greater Nether Essence, 6 Small Brilliant Shard, 2 Large Brilliant Shard
  { id = 248711, tier = 4, name = "Artisan Fabrics", bundles = { { 14048, 8 }, { 8172, 2 } } }, -- 8 Bolt of Runecloth, 2 Cured Thick Hide
  { id = 248712, tier = 4, name = "Artisan Ingots", bundles = { { 11371, 2 }, { 6037, 10 }, { 12359, 20 } } }, -- 2 Dark Iron Bar, 10 Truesilver Bar, 20 Thorium Bar
  { id = 248713, tier = 4, name = "Artisan Parts", bundles = { { 15994, 5 }, { 18631, 5 }, { 16000, 2 } } }, -- 5 Thorium Widget, 5 Truesilver Transformer, 2 Thorium Tube
}

-- Gold a filled crate pays per tier (about; Kim's list, from players).
K.TIERS = {
  { name = "Apprentice", level = "10-19", payout = { 10000, 20000 } },
  { name = "Journeyman", level = "20-29", payout = { 20000, 35000 } },
  { name = "Expert", level = "30-39", payout = { 35000, 50000 } },
  { name = "Artisan", level = "40-49", payout = { 50000, 80000 } },
}

-- Who takes the crates (Kim's list; GUESS until seen in game).
K.TURN_IN = {
  Alliance = { name = "Marcy Baker", where = "Redridge Mountains, Three Corners", map = 1433, x = 0.095, y = 0.710 },
  Horde = { name = "Dokimi", where = "The Barrens, near the Crossroads", map = 1413, x = 0.500, y = 0.292 },
}

local function Money(c) return API.FormatMoney(math.floor((c or 0) + 0.5)) end

local function Count(id) return CM.ItemCount and CM.ItemCount(id, true) or 0 end

-- One bundle now: { item, count, have, need, each, how, cost }.
local function Bundle(b)
  local have = Count(b[1])
  local need = math.max(b[2] - have, 0)
  local each, how = ns.Costs.ReagentPrice(b[1])
  return { item = b[1], count = b[2], have = have, need = need, each = each, how = how,
    cost = need == 0 and 0 or (each and each * need) or nil }
end

-- One crate now: { crate, id, name, tier, haveCrate, crateEach, crateCost,
-- bundles (cheapest first), best, cost }. cost = the empty crate (unless
-- you have one) plus the cheapest bundle; nil while either has no price.
function K.Fill(c)
  local bundles = {}
  for _, b in ipairs(c.bundles) do bundles[#bundles + 1] = Bundle(b) end
  table.sort(bundles, function(a, b)
    if (a.cost ~= nil) ~= (b.cost ~= nil) then return a.cost ~= nil end
    if a.cost and b.cost and a.cost ~= b.cost then return a.cost < b.cost end
    return a.item < b.item
  end)
  local best = bundles[1]
  local haveCrate = Count(c.id)
  local crateEach = ns.Costs.ReagentPrice(c.id)
  local crateCost = haveCrate > 0 and 0 or crateEach
  local cost = best and best.cost and crateCost and (best.cost + crateCost) or nil
  return { crate = c, id = c.id, name = c.name, tier = c.tier, haveCrate = haveCrate, crateEach = crateEach,
    crateCost = crateCost, bundles = bundles, best = best, cost = cost }
end

local function HowText(how)
  if not how then return "no price yet" end
  if how == "craft" then return "craft it" end
  if how == "vendor" then return "vendor" end
  return "auction house"
end

-- Puts the crate on the Task List (0.52.0, Kim): the empty crate and the
-- cheapest bundle count like a craft's reagents, so the Task List buys
-- them (auction house, vendor) or puts the crafts on the list, minus what
-- you have.
function K.Get(f)
  local b = f.best
  if not b then return end
  ns.CraftList.AddCrate(f.id, f.name, b.item, b.count)
  ns.TaskList.Show()
end

function K.PinTurnIn()
  local t = K.TURN_IN[UnitFactionGroup("player") or ""]
  if not t then return end
  if C_Map and C_Map.SetUserWaypoint and UiMapPoint and UiMapPoint.CreateFromCoordinates then
    local ok = pcall(function()
      C_Map.SetUserWaypoint(UiMapPoint.CreateFromCoordinates(t.map, t.x, t.y))
      if C_SuperTrack and C_SuperTrack.SetSuperTrackedUserWaypoint then C_SuperTrack.SetSuperTrackedUserWaypoint(true) end
    end)
    if ok then
      CM.Print(("Map pin set: %s, %s (%.1f, %.1f) takes the crates."):format(t.name, t.where, t.x * 100, t.y * 100))
      return
    end
  end
  CM.Print(("%s, %s (%.1f, %.1f) takes the crates."):format(t.name, t.where, t.x * 100, t.y * 100))
end

local function Lines()
  local lines = {}
  local t = K.TURN_IN[UnitFactionGroup("player") or ""]
  if t then
    lines[#lines + 1] = { left = ("|cffb0b0b0Turn in at %s, %s (right-click any crate for a map pin).|r"):format(t.name, t.where) }
  end
  for i, tier in ipairs(K.TIERS) do
    local rows = {}
    for _, c in ipairs(K.CRATES) do if c.tier == i then rows[#rows + 1] = K.Fill(c) end end
    table.sort(rows, function(a, b)
      if (a.cost ~= nil) ~= (b.cost ~= nil) then return a.cost ~= nil end
      if a.cost and b.cost and a.cost ~= b.cost then return a.cost < b.cost end
      return a.name < b.name
    end)
    local pay = (tier.payout[1] + tier.payout[2]) / 2
    lines[#lines + 1] = { header = ("%s crates (level %s)"):format(tier.name, tier.level),
      right = "pays about " .. Money(tier.payout[1]) .. "-" .. Money(tier.payout[2]) }
    for _, f in ipairs(rows) do
      local b = f.best
      local net = f.cost and (pay - f.cost)
      local left = f.name
      if b then
        left = left .. (" |cff808080- %d %s|r"):format(b.count, ns.Costs.ItemName(b.item))
        if b.need == 0 and f.haveCrate > 0 then left = left .. " |cff00ff00ready|r" end
      end
      local tip = { "Waylaid Crate: " .. f.name,
        { "Empty crate", f.haveCrate > 0 and ("you have " .. f.haveCrate)
          or (f.crateEach and (Money(f.crateEach) .. " (auction house)") or "no price yet") } }
      tip[#tip + 1] = "Fill it with one bundle (cheapest first):"
      for _, x in ipairs(f.bundles) do
        local what = ("%d %s"):format(x.count, ns.Costs.ItemName(x.item))
        if x.have > 0 then what = what .. (" (have %d)"):format(math.min(x.have, x.count)) end
        local price
        if x.need == 0 then price = "ready"
        elseif x.cost then price = Money(x.cost) .. " (" .. HowText(x.how) .. ")"
        else price = "?" end
        tip[#tip + 1] = { what, price }
      end
      tip[#tip + 1] = { "Cost to fill", f.cost and Money(f.cost) or "?" }
      tip[#tip + 1] = { "Pays (about)", Money(tier.payout[1]) .. " - " .. Money(tier.payout[2]) }
      if net then tip[#tip + 1] = { "Gold left over (about)", (net >= 0 and "" or "-") .. Money(math.abs(net)) } end
      tip[#tip + 1] = "Plus profession tokens and Supply Officer standing."
      tip[#tip + 1] = "Click: put the crate and the cheapest bundle on the Task List. Right-click: map pin to the turn-in."
      lines[#lines + 1] = { left = left, right = f.cost and Money(f.cost) or "|cff808080?|r", itemID = f.id, tip = tip,
        onClick = function(button)
          if button == "RightButton" then K.PinTurnIn() else K.Get(f) end
        end }
    end
  end
  return lines, "Cost to fill: the empty crate plus the cheapest bundle at today's prices. Payouts are about, from players."
end

ns.Guides.Register("crates", { title = "Cheapest crates", button = "Crates", order = 30, lines = Lines })
