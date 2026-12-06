-- CueTheCashier Travel: vendors you have visited, and map pins to them.
-- (Moved here from CueTheCashier_Crafting in 0.49.0.)
--
-- Every time a merchant window opens, the vendor is remembered: its name,
-- NPC ID, where you stood (map and position, close enough for a pin) and
-- what it sells. Shared by all your characters (CueTheCashierTravelDB.vendors).
-- The Task List then pins the nearest known vendor that sells a reagent,
-- with Blizzard's own map pin (C_Map.SetUserWaypoint + super tracking).
-- GUESS: Forever has retail's map pin API (a tester sees map pins in game).
-- Until an outside vendor list is added, only vendors you have visited
-- are known.
-- Copyright (C) 2026 drmcfee. Licensed under the GNU GPL v3 or later; see LICENSE.
local _, ns = ...
local CM = CueTheCashier

local V = {}
ns.Vendors = V

local function DB()
  return ns.DB().vendors
end

local function NpcID(guid)
  if type(guid) ~= "string" then return nil end
  local kind, _, _, _, _, id = strsplit("-", guid)
  if kind == "Creature" or kind == "Vehicle" then return tonumber(id) end
end

-- Where the player stands: map, x, y (0-1), continent and world position.
local function Here()
  if not (C_Map and C_Map.GetBestMapForUnit) then return nil end
  local map = C_Map.GetBestMapForUnit("player")
  if not map then return nil end
  local pos = C_Map.GetPlayerMapPosition and C_Map.GetPlayerMapPosition(map, "player")
  if not pos then return { map = map } end
  local x, y = pos:GetXY()
  local here = { map = map, x = x, y = y }
  if C_Map.GetWorldPosFromMapPos and CreateVector2D then
    local ok, cont, world = pcall(C_Map.GetWorldPosFromMapPos, map, CreateVector2D(x, y))
    if ok and cont and world then here.cont, here.wx, here.wy = cont, world:GetXY() end
  end
  return here
end

local function MapName(map)
  local info = map and C_Map.GetMapInfo and C_Map.GetMapInfo(map)
  return info and info.name or ("map " .. tostring(map))
end

-- Price of merchant slot i: copper, bundle size, extended cost (tokens),
-- limited stock (0.54.0: the vendor has only a few, then runs out).
local function MerchantPrice(i)
  if C_MerchantFrame and C_MerchantFrame.GetItemInfo then
    local ok, info = pcall(C_MerchantFrame.GetItemInfo, i)
    if ok and type(info) == "table" then
      return info.price, info.stackCount, info.hasExtendedCost, type(info.numAvailable) == "number" and info.numAvailable >= 0
    end
  end
  if GetMerchantItemInfo then
    local _, _, price, bundle, available, _, _, extended = GetMerchantItemInfo(i)
    return price, bundle, extended, type(available) == "number" and available >= 0
  end
end

-- ------------------------------------------------------------------
-- Vendor recipes (0.52.0): what a vendor needs before it sells you a
-- recipe (a reputation standing), saved with the vendor; that part could
-- be shared later. What this character has (its reputation, and whether
-- the game let it buy the recipe) is saved per character and stays on
-- your computer (CueTheCashierTravelDB.chars, never shared).
-- ------------------------------------------------------------------
local STANDINGS = { Hated = 1, Hostile = 2, Unfriendly = 3, Neutral = 4, Friendly = 5, Honored = 6, Revered = 7, Exalted = 8 }
-- The game's own (translated) names too.
for i = 1, 8 do
  local label = _G["FACTION_STANDING_LABEL" .. i]
  if type(label) == "string" then STANDINGS[label] = i end
end
V.STANDINGS = STANDINGS

local function CharKey()
  local key = CM.API.GetServerKey and CM.API.GetServerKey() or "?"
  return (UnitName("player") or "?") .. " - " .. key
end

function V.Char()
  local db = ns.DB()
  db.chars = type(db.chars) == "table" and db.chars or {}
  local c = db.chars[CharKey()] or {}
  c.rep = type(c.rep) == "table" and c.rep or {}
  c.canBuy = type(c.canBuy) == "table" and c.canBuy or {}
  db.chars[CharKey()] = c
  return c
end

-- This character's standing with every faction it can see: { [name] = 1-8 }.
function V.ReadReputation()
  local rep = {}
  local R = C_Reputation
  if R and R.GetNumFactions and R.GetFactionDataByIndex then
    for i = 1, R.GetNumFactions() or 0 do
      local f = R.GetFactionDataByIndex(i)
      if type(f) == "table" and f.name and f.reaction and not f.isHeader then rep[f.name] = f.reaction end
    end
  elseif GetNumFactions and GetFactionInfo then
    for i = 1, GetNumFactions() or 0 do
      local name, _, standing, _, _, _, _, _, isHeader = GetFactionInfo(i)
      if name and standing and not isHeader then rep[name] = standing end
    end
  end
  if next(rep) then
    local c = V.Char()
    for name, s in pairs(rep) do c.rep[name] = s end
    c.repRead = time()
  end
  return rep
end

-- Is merchant slot i a recipe? And its reputation requirement, from the
-- item's tooltip ("Requires Thorium Brotherhood - Honored").
local function IsRecipe(item)
  if C_Item and C_Item.GetItemInfoInstant then
    local classID = select(6, C_Item.GetItemInfoInstant(item))
    return classID == 9
  end
  return false
end

local function Requirement(i)
  if not (C_TooltipInfo and C_TooltipInfo.GetMerchantItem) then return nil end
  local ok, data = pcall(C_TooltipInfo.GetMerchantItem, i)
  if not (ok and type(data) == "table" and data.lines) then return nil end
  for _, line in ipairs(data.lines) do
    local text = line.leftText
    if type(text) == "string" then
      local faction, standing = text:match("^%a+ (.+) %- (%a+)$")
      if faction and STANDINGS[standing] and text:find("^Requires") then
        return { faction = faction, standing = standing, level = STANDINGS[standing] }
      end
    end
  end
end

local function CanBuy(i)
  if C_MerchantFrame and C_MerchantFrame.GetItemInfo then
    local ok, info = pcall(C_MerchantFrame.GetItemInfo, i)
    if ok and type(info) == "table" and info.isPurchasable ~= nil then return info.isPurchasable and info.isUsable ~= false end
  end
  if GetMerchantItemInfo then
    local _, _, _, _, _, isPurchasable, isUsable = GetMerchantItemInfo(i)
    if isPurchasable ~= nil then return isPurchasable and isUsable ~= false end
  end
  return nil
end

-- MERCHANT_SHOW: remember this vendor and what it sells.
function V.Record()
  local id = NpcID(UnitGUID and UnitGUID("npc"))
  if not id then return end
  local here = Here()
  if not (here and here.x) then return end -- instances: no position
  local v = DB()[id] or {}
  v.name = UnitName("npc") or v.name
  v.map, v.x, v.y, v.cont, v.wx, v.wy = here.map, here.x, here.y, here.cont, here.wx, here.wy
  v.factions = v.factions or {}
  v.factions[UnitFactionGroup("player") or "?"] = true
  v.seen = time()
  v.items = {}
  local n, recipes = 0, 0
  local c = V.Char()
  V.ReadReputation()
  for i = 1, GetMerchantNumItems() or 0 do
    local item = GetMerchantItemID and GetMerchantItemID(i)
    if item then
      -- 0.51.0: what one costs here (copper per item, gold only; items that
      -- cost tokens or honor stay `true`). For the Guides window's vendor flips.
      local price, bundle, extended, limited = MerchantPrice(i)
      local recipe = IsRecipe(item)
      -- 0.54.0: limited stock is not a place to buy from (no pin, no flip),
      -- except recipes, which are often limited.
      if not limited or recipe then
        v.items[item] = (price and price > 0 and not extended) and (price / math.max(bundle or 1, 1)) or true
        n = n + 1
      end
      if recipe then
        v.reqs = v.reqs or {}
        v.reqs[item] = Requirement(i) or false
        local can = CanBuy(i)
        if can ~= nil then c.canBuy[item] = can end
        recipes = recipes + 1
      end
    end
  end
  DB()[id] = v
  CM.Debug(("Vendor %s (%d) at %s %.1f, %.1f: %d items, %d recipes."):format(tostring(v.name), id, MapName(v.map),
    v.x * 100, v.y * 100, n, recipes))
end

-- The nearest known vendor selling itemID: same continent first (by
-- distance), then any. Your faction's vendors are preferred.
function V.Nearest(itemID)
  local here = Here() or {}
  local faction = UnitFactionGroup("player")
  local best, bestScore
  for id, v in pairs(DB()) do
    if v.items and v.items[itemID] then
      local score = 1e12
      if here.cont and v.cont == here.cont and here.wx and v.wx then
        score = math.sqrt((here.wx - v.wx) ^ 2 + (here.wy - v.wy) ^ 2)
      elseif here.map and v.map == here.map then
        score = 0
      end
      if not (v.factions and v.factions[faction]) then score = score + 1e13 end
      if not bestScore or score < bestScore then best, bestScore = v, score; best.npc = id end
    end
  end
  return best
end

function V.Describe(v)
  return ("%s, %s (%.0f, %.0f)"):format(tostring(v.name), MapName(v.map), (v.x or 0) * 100, (v.y or 0) * 100)
end

-- Puts Blizzard's map pin on the nearest vendor selling itemID.
function V.Pin(itemID)
  local name = (C_Item and C_Item.GetItemInfo and C_Item.GetItemInfo(itemID)) or ("item " .. tostring(itemID))
  local v = V.Nearest(itemID)
  if not v then
    CM.Print(("No vendor selling %s is known yet. Open a merchant that sells it once and CueTheCashier remembers it."):format(name))
    return
  end
  if not (C_Map and C_Map.SetUserWaypoint and UiMapPoint and UiMapPoint.CreateFromCoordinates) then
    CM.Print(("%s: %s. (This client has no map pins.)"):format(name, V.Describe(v)))
    return
  end
  local ok, err = pcall(function()
    C_Map.SetUserWaypoint(UiMapPoint.CreateFromCoordinates(v.map, v.x, v.y))
    if C_SuperTrack and C_SuperTrack.SetSuperTrackedUserWaypoint then C_SuperTrack.SetSuperTrackedUserWaypoint(true) end
  end)
  if ok then
    CM.Print(("Map pin set: %s sells %s."):format(V.Describe(v), name))
  else
    CM.Print(("%s: %s. (The map pin failed, see /cmp log.)"):format(name, V.Describe(v)))
    CM.Log("SetUserWaypoint ERROR: " .. tostring(err))
  end
end

-- /cmp prof vendors: every known vendor into the log.
function V.Report()
  local n = 0
  for id, v in pairs(DB()) do
    local count = 0
    for _ in pairs(v.items or {}) do count = count + 1 end
    CM.Log(("Vendor %d: %s, %d items."):format(id, V.Describe(v), count))
    n = n + 1
  end
  CM.Log(("%d vendors known."):format(n))
end

function V.ShowReport()
  V.Report()
  CM.ShowDebugWindow()
  CM.Print("Known vendors written to the log (/cmp log).")
end

-- For the other parts of CueTheCashier (they never call this module
-- directly; the core passes the calls on).
CM.API.RegisterTravel({
  NearestVendorText = function(itemID)
    local v = V.Nearest(itemID)
    return v and V.Describe(v) or nil
  end,
  PinVendor = V.Pin,
  VendorItems = function()
    local out = {}
    pcall(V.ReadReputation)
    local c = V.Char()
    for id, v in pairs(DB()) do
      local text = V.Describe(v)
      for item, price in pairs(v.items or {}) do
        local e = { itemID = item, price = type(price) == "number" and price or nil, vendor = text, npc = id }
        -- 0.52.0: recipes say what they need and if this character can buy them.
        local req = v.reqs and v.reqs[item]
        if req ~= nil then
          e.recipe = true
          e.req = req or nil
          -- Reputation now wins (it may have gone up since the visit).
          if req and c.rep[req.faction] then
            e.canBuy = c.rep[req.faction] >= (req.level or 9)
          elseif c.canBuy[item] ~= nil then
            e.canBuy = c.canBuy[item]
          elseif not req then
            e.canBuy = true
          end
        end
        out[#out + 1] = e
      end
    end
    return out
  end,
  ReportVendors = V.ShowReport,
})
