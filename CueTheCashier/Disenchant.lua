-- CueTheCashier: disenchant table and values (a price source).
--
-- Blizzard doesn't say what an item disenchants into, but in the 2004-era
-- game it follows fixed rules: item quality, item level, and armor or
-- weapon. The table below is the classic one (the same idea TSM uses).
-- WoW Forever may have changed it, so the CueTheCashier_Destroying module
-- records every disenchant you do and /cmp dis compares what you got with
-- the table. The numbers need real testing before you trust them.
--
-- Value of an item = sum over materials of chance x average count x the
-- material's price: the LOWER of its latest seen lowest buyout and its
-- 7-day market average (0.64.0), because material prices often fall and
-- an old average would make gear look worth buying when it isn't.
-- Results with a small chance (under 5% by default, a setting) count as
-- nothing: a 0.5% Nexus Crystal is a gamble you only win after about 200
-- disenchants, so its share must not make every item look worth more.
-- Copyright (C) 2026 drmcfee. Licensed under the GNU GPL v3 or later; see LICENSE.
local _, CM = ...

local DE = {}
CM.Disenchant = DE

DE.SPELL = 13262 -- Disenchant

-- Materials
local M = {
  STRANGE_DUST = 10940, SOUL_DUST = 11083, VISION_DUST = 11137, DREAM_DUST = 11176, ILLUSION_DUST = 16204,
  LESSER_MAGIC = 10938, GREATER_MAGIC = 10939, LESSER_ASTRAL = 10998, GREATER_ASTRAL = 11082,
  LESSER_MYSTIC = 11134, GREATER_MYSTIC = 11135, LESSER_NETHER = 11174, GREATER_NETHER = 11175,
  LESSER_ETERNAL = 16202, GREATER_ETERNAL = 16203,
  SMALL_GLIMMERING = 10978, LARGE_GLIMMERING = 11084, SMALL_GLOWING = 11138, LARGE_GLOWING = 11139,
  SMALL_RADIANT = 11177, LARGE_RADIANT = 11178, SMALL_BRILLIANT = 14343, LARGE_BRILLIANT = 14344,
  NEXUS = 20725,
}
DE.Materials = M

-- Uncommon (green): { maxLevel, dust, dustMin, dustMax, essence, essMin, essMax, shard }
-- Armor: 75% dust / 20% essence / 5% shard (first tier: 80/20, no shard).
-- Weapons: 20% dust / 75% essence / 5% shard.
local UNCOMMON = {
  { 15, M.STRANGE_DUST, 1, 2, M.LESSER_MAGIC, 1, 2, nil },
  { 20, M.STRANGE_DUST, 2, 3, M.GREATER_MAGIC, 1, 2, M.SMALL_GLIMMERING },
  { 25, M.STRANGE_DUST, 4, 6, M.LESSER_ASTRAL, 1, 2, M.SMALL_GLIMMERING },
  { 30, M.SOUL_DUST, 1, 2, M.GREATER_ASTRAL, 1, 2, M.LARGE_GLIMMERING },
  { 35, M.SOUL_DUST, 2, 5, M.LESSER_MYSTIC, 1, 2, M.SMALL_GLOWING },
  { 40, M.VISION_DUST, 1, 2, M.GREATER_MYSTIC, 1, 2, M.LARGE_GLOWING },
  { 45, M.VISION_DUST, 2, 5, M.LESSER_NETHER, 1, 2, M.SMALL_RADIANT },
  { 50, M.DREAM_DUST, 1, 2, M.GREATER_NETHER, 1, 2, M.LARGE_RADIANT },
  { 55, M.DREAM_DUST, 2, 5, M.LESSER_ETERNAL, 1, 2, M.SMALL_BRILLIANT },
  { 60, M.ILLUSION_DUST, 1, 2, M.GREATER_ETERNAL, 1, 2, M.LARGE_BRILLIANT },
  { 65, M.ILLUSION_DUST, 2, 5, M.GREATER_ETERNAL, 2, 3, M.LARGE_BRILLIANT },
}
-- Rare (blue): one shard; the top tier has a small Nexus Crystal chance.
local RARE = {
  { 25, M.SMALL_GLIMMERING }, { 30, M.LARGE_GLIMMERING }, { 35, M.SMALL_GLOWING },
  { 40, M.LARGE_GLOWING }, { 45, M.SMALL_RADIANT }, { 50, M.LARGE_RADIANT },
  { 55, M.SMALL_BRILLIANT }, { 65, M.LARGE_BRILLIANT },
}
-- Epic (purple): { maxLevel, material, min, max }
local EPIC = {
  { 45, M.SMALL_RADIANT, 2, 4 }, { 50, M.LARGE_RADIANT, 2, 4 }, { 55, M.SMALL_BRILLIANT, 2, 4 },
  { 60, M.NEXUS, 1, 1 }, { 80, M.NEXUS, 1, 2 },
}

local ARMOR, WEAPON = 4, 2
DE.ARMOR, DE.WEAPON = ARMOR, WEAPON
-- Equipped items that can't be disenchanted.
local NOT_DISENCHANTABLE_SLOT = { INVTYPE_BODY = true, INVTYPE_TABARD = true, INVTYPE_AMMO = true }

local function Tier(list, level)
  for _, t in ipairs(list) do
    if level <= t[1] then return t end
  end
end

-- What one disenchant gives: { { itemID, chance, min, max }, ... }, or nil.
function DE.Outcomes(quality, level, classID)
  if not (quality and level and level > 0) then return nil end
  if classID ~= ARMOR and classID ~= WEAPON then return nil end
  if quality == 2 then
    local t = Tier(UNCOMMON, level)
    if not t then return nil end
    local weapon = classID == WEAPON
    local out = {}
    local dust, ess, shard
    if not t[8] then
      dust, ess, shard = weapon and 0.2 or 0.8, weapon and 0.8 or 0.2, 0
    else
      dust, ess, shard = weapon and 0.2 or 0.75, weapon and 0.75 or 0.2, 0.05
    end
    out[#out + 1] = { t[2], dust, t[3], t[4] }
    out[#out + 1] = { t[5], ess, t[6], t[7] }
    if t[8] then out[#out + 1] = { t[8], shard, 1, 1 } end
    return out
  elseif quality == 3 then
    if level < 11 then return nil end
    local t = Tier(RARE, level)
    if not t then return nil end
    if t[2] == M.LARGE_BRILLIANT then
      return { { t[2], 0.995, 1, 1 }, { M.NEXUS, 0.005, 1, 1 } }
    end
    return { { t[2], 1, 1, 1 } }
  elseif quality == 4 then
    if level < 40 then return nil end
    local t = Tier(EPIC, level)
    if not t then return nil end
    return { { t[2], 1, t[3], t[4] } }
  end
end

-- Item facts. Returns quality, level, classID, or "wait" when the game
-- hasn't loaded the item yet (GET_ITEM_INFO_RECEIVED follows).
-- level: pass the auction's itemKey.itemLevel when you have it.
function DE.ItemFacts(itemID, level)
  if not (itemID and C_Item.GetItemInfoInstant and C_Item.GetItemInfo) then return nil end
  local _, _, _, equipLoc, _, classID = C_Item.GetItemInfoInstant(itemID)
  if classID ~= ARMOR and classID ~= WEAPON then return nil end
  if NOT_DISENCHANTABLE_SLOT[equipLoc] or equipLoc == "" then return nil end
  if DE.NeverDisenchant(itemID) then return nil end
  local name, _, quality, itemLevel = C_Item.GetItemInfo(itemID)
  if not name then return "wait" end
  if not level or level <= 0 then level = itemLevel end
  return quality, level, classID
end

-- ------------------------------------------------------------------
-- Items the game refused to disenchant. Some gear (several wands among
-- them) is flagged as not disenchantable, and nothing in the item info
-- says so. When a disenchant fails, the item is remembered (account wide,
-- CueTheCashierDB.noDisenchant):
--   [itemID] = true        the game said it can't be disenchanted at all
--   [itemID] = { skill = n } Enchanting skill n was too low for it
-- ------------------------------------------------------------------
local function NoDE()
  if not CueTheCashierDB then return nil end
  CueTheCashierDB.noDisenchant = CueTheCashierDB.noDisenchant or {}
  return CueTheCashierDB.noDisenchant
end

function DE.NeverDisenchant(itemID)
  local t = NoDE()
  return t and t[itemID] == true or false
end

-- This character's Enchanting skill, or nil when it doesn't know Enchanting.
function DE.EnchantingSkill()
  if not (GetProfessions and GetProfessionInfo) then return nil end
  local p1, p2 = GetProfessions()
  for _, i in ipairs({ p1, p2 }) do
    local _, _, rank, _, _, _, skillLine = GetProfessionInfo(i)
    if skillLine == 333 then return rank end
  end
end

-- Enchanting skill needed to disenchant, by item level (the classic rule;
-- a guess for Forever until tested). { maxLevel, skill }
local SKILL_NEEDED = {
  { 20, 1 }, { 25, 25 }, { 30, 50 }, { 35, 75 }, { 40, 100 }, { 45, 125 },
  { 50, 150 }, { 55, 175 }, { 60, 200 }, { 65, 225 }, { 1000, 300 },
}
function DE.SkillNeeded(quality, level)
  if not level then return nil end
  if quality == 4 then return level <= 60 and 225 or 300 end
  for _, t in ipairs(SKILL_NEEDED) do
    if level <= t[1] then return t[2] end
  end
end

-- true when this character can disenchant the item now (false when its
-- Enchanting is too low, by the table or by an earlier refusal). A
-- character without Enchanting (buying for an alt) is not checked.
function DE.CanDisenchantNow(itemID, level)
  local quality, lvl = DE.ItemFacts(itemID, level)
  if not quality then return false end
  if quality == "wait" then return true end
  local skill = DE.EnchantingSkill()
  if not skill then return true end
  local need = DE.SkillNeeded(quality, lvl)
  if need and skill < need then return false end
  local t = NoDE()
  local e = t and t[itemID]
  if type(e) == "table" and e.skill and skill <= e.skill then return false end
  return true
end

-- Which item the Disenchant spell was used on: the last bag item used
-- while a spell waited for a target (bag click or the Destroy macro).
local lastTarget -- { id, t }
local function NoteTarget(bag, slot)
  if not (SpellIsTargeting and SpellIsTargeting()) then return end
  local info = C_Container and C_Container.GetContainerItemInfo and C_Container.GetContainerItemInfo(bag, slot)
  if info and info.itemID then lastTarget = { id = info.itemID, t = GetTime() } end
end
if C_Container and C_Container.UseContainerItem and hooksecurefunc then
  hooksecurefunc(C_Container, "UseContainerItem", NoteTarget)
end

function DE.OnError(_, a, b)
  local msg = type(b) == "string" and b or a
  if type(msg) ~= "string" or not lastTarget or GetTime() - lastTarget.t > 2 then return end
  local t = NoDE()
  if not t then return end
  local id = lastTarget.id
  if msg == ERR_CANT_BE_DISENCHANTED then
    t[id] = true
    lastTarget = nil
    CM.Debug(("Disenchant: item %d can't be disenchanted; it is left out from now on."):format(id))
  elseif msg == ERR_CANT_BE_DISENCHANTED_SKILL then
    local skill = DE.EnchantingSkill()
    if skill and t[id] ~= true then t[id] = { skill = skill } end
    lastTarget = nil
    CM.Debug(("Disenchant: Enchanting %s is too low for item %d."):format(tostring(skill), id))
  end
end
CM.RegisterEvent(DE, "UI_ERROR_MESSAGE", function(...) CM.Try("Disenchant error", DE.OnError, ...) end)

-- /cmp dis reset: forget the refused items.
function DE.ForgetRefused()
  if CueTheCashierDB then CueTheCashierDB.noDisenchant = {} end
end

-- A material's price for disenchant values: the lower of the latest seen
-- lowest buyout and the 7-day market average (whichever exists if only one).
function DE.MaterialPrice(itemID)
  local avg = CM.Data:GetAverage(itemID, "market", 7)
  local e = CM:GetItemEntry(itemID)
  local latest = e and e.minBuyout
  if latest and latest <= 0 then latest = nil end
  if avg and avg <= 0 then avg = nil end
  if avg and latest then return math.min(avg, latest) end
  return avg or latest or (e and e.marketValue)
end

-- Results below this chance (0..1) are left out of disenchant values.
function DE.MinChance()
  local ps = CM.ProfileSettings and CM.ProfileSettings()
  local pct = ps and tonumber(ps.deMinChance)
  if not pct then pct = 5 end
  return math.max(0, math.min(100, pct)) / 100
end

-- Expected copper from disenchanting one item. Returns value, complete
-- (false when a material has no saved price; it then counts as 0), or
-- "wait", or nil when the item can't be disenchanted.
function DE.Value(itemID, level)
  local quality, lvl, classID = DE.ItemFacts(itemID, level)
  if quality == "wait" then return "wait" end
  local outcomes = DE.Outcomes(quality, lvl, classID)
  if not outcomes then return nil end
  local value, complete = 0, true
  local minChance = DE.MinChance()
  for _, o in ipairs(outcomes) do
    -- Too rare to count on (see the top of this file).
    if o[2] >= minChance - 1e-9 then
      local price = DE.MaterialPrice(o[1])
      if price then
        value = value + o[2] * (o[3] + o[4]) / 2 * price
      else
        complete = false
      end
    end
  end
  return math.floor(value + 0.5), complete
end

-- true when this character can disenchant (knows Enchanting).
function DE.IsEnchanter()
  local spell = DE.SPELL
  if spell and IsPlayerSpell and IsPlayerSpell(spell) then return true end
  if GetProfessions and GetProfessionInfo then
    local p1, p2 = GetProfessions()
    for _, i in ipairs({ p1, p2 }) do
      local skillLine = select(7, GetProfessionInfo(i))
      if skillLine == 333 then return true end
    end
  end
  return false
end

-- true when the item binds when equipped (so it can be sold before you
-- disenchant it). bindType 2 = on equip.
function DE.IsBoE(itemID)
  local bindType = select(14, C_Item.GetItemInfo(itemID))
  return bindType == 2
end
