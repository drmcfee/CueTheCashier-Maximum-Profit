import sys, os, glob
from lupa.lua51 import LuaRuntime

ROOT = sys.argv[1]
HERE = os.path.dirname(os.path.abspath(__file__))

def parse_toc(path):
    meta, files = {}, []
    for line in open(path, encoding="utf-8"):
        line = line.strip()
        if line.startswith("## "):
            k, _, v = line[3:].partition(":")
            meta[k.strip()] = v.strip()
        elif line and not line.startswith("#"):
            files.append(line)
    return meta, files

def new_runtime(disabled=(), legacy=None):
    lua = LuaRuntime(unpack_returned_tuples=True)
    lua.execute(open(os.path.join(HERE, "mock.lua")).read())
    M = lua.globals()._MOCK
    lua.execute("_BASE = {} for k in pairs(_G) do _BASE[k] = true end")
    names = ["CueTheCashier"] + sorted(os.path.basename(d) for d in glob.glob(os.path.join(ROOT, "CueTheCashier_*")))
    for n in names:
        meta, files = parse_toc(os.path.join(ROOT, n, n + ".toc"))
        lod = meta.get("LoadOnDemand") == "1"
        M.RegisterAddon(n, os.path.join(ROOT, n), lua.table_from(files), lua.table_from(meta), lod)
        if n in disabled:
            M.addons[n].disabled = True
    if legacy:
        lua.execute(legacy)
    return lua, M

def startup(lua, M):
    # WoW loads non-LoD addons in order, each fires ADDON_LOADED, then PLAYER_LOGIN.
    for n in list(M.addonOrder.values()):
        a = M.addons[n]
        if not a.lod and not a.disabled:
            M.LoadFiles(n)
    M.loggedIn = True
    M.FireEvent("PLAYER_LOGIN")
    M.RunTimers(2)

def slash(lua, text):
    lua.globals().SlashCmdList.CRAFTMARKET(text)

def show(lua, label):
    M = lua.globals()._MOCK
    print("=====", label)
    for i in range(1, len(M.printed) + 1):
        print("  print:", M.printed[i])
    errs = len(M.errors)
    for i in range(1, errs + 1):
        print("  ERROR:", M.errors[i])
    lua.execute("_MOCK.printed = {} _MOCK.errors = {}")
    return errs

def leaked(lua):
    return sorted(lua.eval("(function() local t = {} for k in pairs(_G) do if not _BASE[k] then t[#t+1] = k end end table.sort(t) return table.concat(t, ' ') end)()").split())

TOTAL_ERR = 0
def check(lua, label):
    global TOTAL_ERR
    TOTAL_ERR += show(lua, label)

# ---------- Scenario 1: full install, upgrade from 0.13.0 data ----------
LEGACY = """
CueTheCashierDB = { dbVersion = 3, realms = { ["EU Normal - Alliance"] = { lastScan = 1699990000, items = {
  [2318] = { minBuyout = 37, marketValue = 40, median = 41, mean = 42, maxBuyout = 60, quantity = 100, auctions = 5,
             seenInLastScan = true, week = { market = 39, min = 35, n = 3 }, month = { market = 38, min = 34, n = 9 },
             all = { min = 36, market = 41, nMin = 10, nMarket = 10, since = 1 } },
  [10940] = { minBuyout = 5000, marketValue = 5200, seenInLastScan = true } } } },
  settings = { skin = "Blizzard" }, itemInfo = {},
  ledger = { ["EU Normal - Alliance"] = { bought = { { t = 1699990000, id = 2318, name = "Light Leather", qty = 5, money = 200, source = "AH", char = "X" } }, sold = {}, mails = {} } },
  disenchants = { { 1699990000, 1234, 2, 20, 4, { [10940] = 2 } } } }
"""
lua, M = new_runtime(legacy=LEGACY)
startup(lua, M)
check(lua, "login (only core + Destroying loaded)")
print("loaded:", M.loadLog, "| Auctioning", lua.eval("C_AddOns.IsAddOnLoaded('CueTheCashier_Auctioning')"),
      "| Accounting", lua.eval("C_AddOns.IsAddOnLoaded('CueTheCashier_Accounting')"),
      "| Destroying", lua.eval("C_AddOns.IsAddOnLoaded('CueTheCashier_Destroying')"))
print("disenchants moved:", lua.eval("CueTheCashierDB.disenchants == nil and #CueTheCashierDestroyingDB.disenchants"))

slash(lua, "status"); check(lua, "/cm status")
slash(lua, "help"); check(lua, "/cm help")
slash(lua, "sources 2318"); check(lua, "/cm sources 2318")
slash(lua, "dis"); check(lua, "/cm dis")
slash(lua, "price 2318"); check(lua, "/cm price 2318")

# Minimap hover loads Accounting and adds its lines
lua.execute("CueTheCashierMinimapButton.__scripts.OnEnter(CueTheCashierMinimapButton)")
print("tooltip:", list(lua.eval("GameTooltip.lines").values()))
print("ledger moved:", lua.eval("CueTheCashierDB.ledger == nil and #CueTheCashierAccountingDB.ledger['EU Normal - Alliance'].bought"))
check(lua, "minimap hover")

# Auction house opens: Auctioning loads, gets the same AUCTION_HOUSE_SHOW, builds the window.
lua.execute("AuctionHouseFrame = _MOCK.NewWidget('Frame', 'AuctionHouseFrame'); AuctionHouseFrame.CloseButton = _MOCK.NewWidget('Button')")
M.FireEvent("AUCTION_HOUSE_SHOW")
M.RunTimers(3)
print("loaded:", M.loadLog, "| switch button:", lua.eval("CueTheCashierShowCraftTradeButton ~= nil"),
      "| Craft Trade window:", lua.eval("CueTheCashierCraftTradeFrame ~= nil and CueTheCashierCraftTradeFrame:IsShown()"))
check(lua, "AUCTION_HOUSE_SHOW")

# A buyout through the purchase flow: popup -> Accept -> PlaceBid -> message -> ledger
lua.execute("""
  local ns = _MOCK.addons.CueTheCashier_Auctioning.ns
  ns.BuyAuction({ auctionID = 77, amount = 500, itemID = 2318, name = 'Light Leather', ask = 'Buy?', buyout = true })
  local p = _MOCK.popups[#_MOCK.popups]; p.data.accept()
""")
M.FireEvent("AUCTION_HOUSE_PURCHASE_COMPLETED", 77)
print("ledger lines:", lua.eval("#CueTheCashierAccountingDB.ledger['EU Normal - Alliance'].bought"))
check(lua, "buyout recorded in ledger")

# Stack: auto-confirm sends the message before ConfirmCommoditiesPurchase
lua.execute("_MOCK.addons.CueTheCashier_Auctioning.ns.AutoConfirmStack(2318, 10, 'Light Leather', 400, 500)")
M.FireEvent("COMMODITY_PURCHASE_SUCCEEDED")
print("ledger lines:", lua.eval("#CueTheCashierAccountingDB.ledger['EU Normal - Alliance'].bought"))
check(lua, "stack recorded in ledger")

# Each tab selects without errors
for i in range(1, 9):
    lua.execute("_MOCK.addons.CueTheCashier_Auctioning.ns.CraftTrade:SelectTab(%d)" % i)
M.RunTimers(2)
check(lua, "select every tab")

slash(lua, "debug"); M.RunTimers(1); check(lua, "/cm debug (message to Auctioning)")
print("test button gone (0.42):", lua.eval("CueTheCashierTestScanButton == nil"))
slash(lua, "debug"); check(lua, "/cm debug off")
slash(lua, "fullscan"); check(lua, "/cm fullscan")
slash(lua, "button width 140"); check(lua, "/cm button")
slash(lua, "ledger"); check(lua, "/cm ledger")
print("main window shown on ledger:", lua.eval("CueTheCashierMainFrame:IsShown()"), lua.eval("CueTheCashier.MainWindow:Current()"))
slash(lua, "ledger"); print("/cm ledger again closes:", lua.eval("CueTheCashierMainFrame:IsShown()"))

# Scan results go through the API and fire CM_PRICES_UPDATED
lua.execute("""
  _GOT = nil
  CueTheCashier.API.RegisterCallback('test', 'CM_PRICES_UPDATED', function(msg, kind, n) _GOT = kind .. ':' .. n end)
  CueTheCashier.API.RecordScan({ [2318] = { prices = { 30, 10, 35, 5 }, sellers = 2 } }, 'test', 2)
""")
print("message:", lua.eval("_GOT"), "| new min:", lua.eval("CueTheCashier.API.GetPrice(2318, 'auction.min')"))
check(lua, "API.RecordScan")

M.FireEvent("AUCTION_HOUSE_CLOSED"); M.RunTimers(1)
check(lua, "AUCTION_HOUSE_CLOSED")
print("globals added:", leaked(lua))

# ---------- Scenario 2: fresh install, Accounting folder turned off ----------
lua, M = new_runtime(disabled=("CueTheCashier_Accounting",))
startup(lua, M)
check(lua, "fresh login, Accounting off")
lua.execute("CueTheCashierMinimapButton.__scripts.OnEnter(CueTheCashierMinimapButton)")
print("tooltip:", list(lua.eval("GameTooltip.lines").values()))
slash(lua, "ledger")
check(lua, "ledger with Accounting off")
slash(lua, "")
print("main window without Accounting, tabs:", lua.eval("(function() local t = {} for _, b in ipairs(CueTheCashierMainFrame.Tabs) do t[#t+1] = b:GetText() end return table.concat(t, ',') end)()"))
check(lua, "main window with Accounting off")
M.FireEvent("MERCHANT_SHOW"); M.FireEvent("MAIL_SHOW")
check(lua, "merchant + mail with Accounting off")

# ---------- Scenario 3: first event to load Accounting is MERCHANT_SHOW ----------
lua, M = new_runtime()
startup(lua, M)
lua.execute("_MOCK.money = 100000")
M.FireEvent("MERCHANT_SHOW")
print("loaded:", M.loadLog)
lua.execute("_MOCK.money = 90000")
M.FireEvent("PLAYER_MONEY"); M.RunTimers(2)
check(lua, "merchant opened first")

print("TOTAL ERRORS:", TOTAL_ERR)

# ---------- Scenario 4: professions (CueTheCashier_Crafting) ----------
PRICES = """
CueTheCashierDB = { dbVersion = 3, settings = { skin = "Blizzard" }, itemInfo = {}, realms = { ["EU Normal - Alliance"] = {
  lastScan = 1699990000, items = {
  [2318] = { minBuyout = 37, marketValue = 40, seenInLastScan = true },   -- Light Leather
  [2320] = { minBuyout = 30, marketValue = 30, seenInLastScan = true },   -- Coarse Thread: vendor 10c is cheaper
  [2304] = { minBuyout = 180, marketValue = 200, seenInLastScan = true }, -- Light Armor Kit
  [2302] = { minBuyout = 450, marketValue = 500, seenInLastScan = true }, -- Handstitched Boots
  [783]  = { minBuyout = 90, marketValue = 100, seenInLastScan = true },  -- Light Hide
  [5000] = { minBuyout = 1900, marketValue = 2000, seenInLastScan = true },
  [4444] = { minBuyout = 10, marketValue = 10, seenInLastScan = true },
} } } }
"""
PROF_MOCK = """
for id, n in pairs({ [2320] = 'Coarse Thread', [2304] = 'Light Armor Kit', [2302] = 'Handstitched Leather Boots',
  [783] = 'Light Hide', [4231] = 'Cured Light Hide', [4289] = 'Salt', [5000] = 'Test Bag' }) do
  _MOCK.items[id] = { n, 1, 10, 1 }
end
Enum.SpellBookSpellBank = { Player = 0 }
Enum.CraftingReagentType = { Modifying = 0, Finishing = 1, Basic = 2 }
local PROFS = { { 'Leatherworking', 165, 120, 150, 1, 10 }, { 'Skinning', 393, 100, 150, 2, 20 }, nil, nil, nil, { 'First Aid', 129, 50, 75, 1, 30 } }
function GetProfessions() return 1, 2, nil, nil, nil, 6 end
function GetProfessionInfo(i) local p = PROFS[i]; return p[1], 0, p[3], p[4], p[5], p[6], p[2] end
local BOOK = { [11] = { spellID = 3104, name = 'Leatherworking' }, [21] = { spellID = 1278068, name = 'Tanning' },
  [22] = { spellID = 8617, name = 'Skinning', isPassive = true }, [31] = { spellID = 3274, name = 'First Aid' } }
C_SpellBook = { GetSpellBookItemInfo = function(i) return BOOK[i] end }
C_Spell = { GetSpellName = function(id) return 'Spell' .. id end }
local function Slot(id, qty) return { reagents = { { itemID = id } }, quantityRequired = qty, required = true, reagentType = 2 } end
local R = {
  [100] = { name = 'Light Armor Kit', out = 2304, slots = { Slot(2318, 1) }, learned = true },
  [101] = { name = 'Handstitched Leather Boots', out = 2302, slots = { Slot(2318, 2), Slot(2320, 1),
            { reagents = { { itemID = 9999 } }, quantityRequired = 1, required = false, reagentType = 0 } }, learned = true },
  [102] = { name = 'Enchant Something', slots = { Slot(2318, 1) }, learned = true },
  [103] = { name = 'Cured Light Hide', out = 4231, slots = { Slot(783, 1), Slot(4289, 1) }, learned = true },
  [104] = { name = 'Test Bag', out = 5000, slots = { Slot(4231, 2), Slot(4444, 1) }, learned = true },
  [105] = { name = 'Unlearned Thing', out = 2304, slots = { Slot(2318, 9) }, learned = false },
}
_MOCK.profLine = 165
C_TradeSkillUI = {
  IsTradeSkillReady = function() return true end,
  IsTradeSkillLinked = function() return false end,
  GetBaseProfessionInfo = function() return { professionID = _MOCK.profLine, professionName = 'Leatherworking', skillLevel = 120, maxSkillLevel = 150 } end,
  GetAllRecipeIDs = function() return { 100, 101, 102, 103, 104, 105 } end,
  GetRecipeInfo = function(id) local r = R[id]; return r and { recipeID = id, name = r.name, learned = r.learned } end,
  GetRecipeSchematic = function(id) local r = R[id]; return r and { recipeID = id, outputItemID = r.out, quantityMin = 1,
    quantityMax = 1, reagentSlotSchematics = r.slots, name = r.name } end,
}
-- Blizzard's retail-style profession window
local function Row(id)
  local row = _MOCK.NewWidget('Button'); row.Label = _MOCK.NewWidget('FontString'); row.SkillUps = _MOCK.NewWidget('Frame')
  row.GetElementData = function() return { GetData = function() return { recipeInfo = R[id] and { recipeID = id } } end } end
  return row
end
local rows = { Row(100), Row(101), Row(102), Row(104) }
local sb = _MOCK.NewWidget('Frame')
sb.Update = function() end
sb.ForEachFrame = function(self, fn) for _, r in ipairs(rows) do fn(r) end end
local form = _MOCK.NewWidget('Frame'); form.Reagents = _MOCK.NewWidget('Frame')
form.Init = function(self, info) self.info = info end
form.GetRecipeInfo = function(self) return self.info end
_MOCK.rows = rows
_MOCK.LoadBlizzardProfessions = function()
  ProfessionsFrame = _MOCK.NewWidget('Frame', 'ProfessionsFrame')
  ProfessionsFrame.CraftingPage = { RecipeList = { ScrollBox = sb }, SchematicForm = form }
  _MOCK.FireEvent('ADDON_LOADED', 'Blizzard_Professions')
end
"""
lua, M = new_runtime(legacy=PRICES)
lua.execute(PROF_MOCK)
startup(lua, M)
check(lua, "login with Crafting")
print("profs:", lua.eval("(function() local t = {} for k, p in pairs(select(1, _MOCK.addons.CueTheCashier_Crafting.ns.Char()).profs) do t[#t+1] = k .. '=' .. p.name .. '/' .. #p.spells end table.sort(t) return table.concat(t, ' ') end)()"))
lua.execute("_MOCK.LoadBlizzardProfessions()")
M.FireEvent("UNIT_SPELLCAST_SUCCEEDED", "player", "guid", 3104)
M.FireEvent("TRADE_SKILL_SHOW"); M.RunTimers(3)
check(lua, "open Leatherworking")
print("known:", lua.eval("(function() local t = {} for k in pairs(select(1, _MOCK.addons.CueTheCashier_Crafting.ns.Char()).known) do t[#t+1] = k end table.sort(t) return table.concat(t, ',') end)()"),
      "| opener 165:", lua.eval("CueTheCashierCraftingDB.openers[165]"),
      "| boots reagents:", lua.eval("#CueTheCashierCraftingDB.recipes[101].reagents"))
lua.execute("ProfessionsFrame.CraftingPage.SchematicForm:Init({ recipeID = 101 })")
M.RunTimers(1)
print("details box:", lua.eval("(function() local ns = _MOCK.addons.CueTheCashier_Crafting.ns; local f = ProfessionsFrame.CraftingPage.SchematicForm; for _, w in ipairs(_MOCK.allFrames) do if w.rows and w.__parent == f then return w.rows[1]:GetText() .. ' || ' .. w.rows[2]:GetText() .. ' || ' .. w.rows[3]:GetText() end end return 'none' end)()"))
lua.execute("ProfessionsFrame.CraftingPage.RecipeList.ScrollBox:Update()")
for i in range(1, 5):
    print("row", i, lua.eval("_MOCK.rows[%d].cmProfit and _MOCK.rows[%d].cmProfit:IsShown() and _MOCK.rows[%d].cmProfit:GetText() or '-'" % (i, i, i)))
check(lua, "window decorated")
for src in ["craft.cost", "craft.value", "craft.profit"]:
    print(src, "boots", lua.eval("CueTheCashier.API.GetPrice(2302, '%s')" % src), "bag", lua.eval("CueTheCashier.API.GetPrice(5000, '%s')" % src),
          "leather", lua.eval("CueTheCashier.API.GetPrice(2318, '%s')" % src))
# Tanning window opened by its spell: the opener is learned for Skinning.
lua.execute("_MOCK.profLine = 393")
M.FireEvent("UNIT_SPELLCAST_SUCCEEDED", "player", "guid", 1278068)
M.FireEvent("TRADE_SKILL_SHOW"); M.RunTimers(3)
print("opener 393:", lua.eval("CueTheCashierCraftingDB.openers[393]"))
lua.execute("_MOCK.profLine = 165")
slash(lua, "prof"); slash(lua, "prof top"); slash(lua, "prof move 5 -10"); slash(lua, "prof move")
check(lua, "/cm prof commands")
print("LOG:\n  " + "\n  ".join(lua.eval("CueTheCashierDebugFrame and CueTheCashierDebugFrame.edit and CueTheCashierDebugFrame.edit:GetText() or 'no window'").split("\n")[-22:]))
# Tooltip line
lua.execute("GameTooltip.lines = {}; _MOCK.tooltipPost(GameTooltip, { id = 5000 })")
print("tooltip:", list(lua.eval("GameTooltip.lines").values()))
# Merchant with a reagent missing from the table
lua.execute("""
  _MOCK.items[7777] = { 'New Reagent', 1, 10, 1 }
  local gi = C_Item.GetItemInfo
  C_Item.GetItemInfo = function(id) if id == 7777 then return 'New Reagent', nil, 1, 10, 1, 'Trade', 'x', 20, '', 1, 1, 7, 0, 0, 0, 0, true end return gi(id) end
  function GetMerchantNumItems() return 1 end
  function GetMerchantItemID() return 7777 end
  function GetMerchantItemInfo() return 'New Reagent', 0, 25, 1, -1, true, false, false end
""")
M.FireEvent("MERCHANT_SHOW"); M.RunTimers(2)
print("learned vendor reagent 7777:", lua.eval("CueTheCashier.API.GetPrice(7777, 'vendor.buy')"))
# 0.54.0: limited stock (raw fish a vendor has a few of) is not a vendor item,
# and old entries saved as just true are no longer trusted.
lua.execute("""
  CueTheCashierDB.vendorSold[6303] = true
  _V1 = CueTheCashier.API.GetPrice(6303, 'vendor.buy')
  function GetMerchantNumItems() return 2 end
  function GetMerchantItemID(i) return ({ 6303, 7777 })[i] end
  function GetMerchantItemInfo(i) if i == 1 then return 'Raw Slitherskin Mackerel', 0, 20, 1, 3, true, false, false end
    return 'New Reagent', 0, 25, 1, -1, true, false, false end
""")
M.FireEvent("MERCHANT_SHOW"); M.RunTimers(2)
print("0.54 limited fish: old true ->", lua.eval("_V1"), "| after limited merchant ->",
      lua.eval("CueTheCashier.API.GetPrice(6303, 'vendor.buy')"), lua.eval("CueTheCashierDB.vendorSold[6303]"),
      "| unlimited reagent still", lua.eval("CueTheCashier.API.GetPrice(7777, 'vendor.buy')"))
check(lua, "merchant reagent")
slash(lua, "debug"); M.FireEvent("TRADE_SKILL_SHOW"); M.RunTimers(3)
lua.execute("ProfessionsFrame.CraftingPage.SchematicForm:Init({ recipeID = 104 })")
print("debug log tail:\n  " + "\n  ".join(lua.eval("CueTheCashierDebugFrame.edit:GetText()").split("\n")[-8:]))
check(lua, "debug-mode prof logging")
# Craft list
lua.execute("ProfessionsFrame.CraftingPage.CreateAllButton = _MOCK.NewWidget('Button')")
lua.execute("_MOCK.counts = { [2318] = 1 }; C_Item.GetItemCount = function(id) return _MOCK.counts[id] or 0 end")
slash(lua, "prof list open"); check(lua, "prof list open")
lua.execute("""
  local f = CueTheCashierTaskListFrame; _OUT = {}
  for _, r in ipairs(f.rows) do if r:IsShown() then _OUT[#_OUT+1] = r.left:GetText() .. ' | ' .. r.right:GetText() end end
  _OUT[#_OUT+1] = f.totals:GetText()
""")
print("craft list:\n  " + "\n  ".join(lua.eval("table.concat(_OUT, '\\n')").split("\n")))
lua.execute("IsShiftKeyDown = function() return true end; for _, r in ipairs(CueTheCashierTaskListFrame.rows) do if r.line and r.line.left and r.line.left:find('Test Bag') then r.__scripts.OnClick(r, 'LeftButton') break end end; IsShiftKeyDown = function() return false end")
lua.execute("for _, r in ipairs(CueTheCashierTaskListFrame.rows) do if r.line and r.line.left and r.line.left:find('Light Armor') then r.__scripts.OnClick(r, 'RightButton') break end end")
print("queue after click:", lua.eval("(function() local t = {} for k, v in pairs(select(1, _MOCK.addons.CueTheCashier_Crafting.ns.Char()).queue) do t[#t+1] = k .. '=' .. v end table.sort(t) return table.concat(t, ' ') end)()"))
lua.execute("C_TradeSkillUI.CraftRecipe = function(id, n) _CRAFTED = id .. 'x' .. n end; local gi = C_TradeSkillUI.GetRecipeInfo; C_TradeSkillUI.GetRecipeInfo = function(id) local i = gi(id); if i then i.numAvailable = 3 end return i end")
lua.execute("_MOCK.addons.CueTheCashier_Crafting.ns.CraftList.CraftNext()")
print("crafted:", lua.eval("_CRAFTED"))
lua.execute("C_TradeSkillUI.GetRecipeInfo = gi_orig or C_TradeSkillUI.GetRecipeInfo; _CRAFTED = nil")
lua.execute("local gi = C_TradeSkillUI.GetRecipeInfo; C_TradeSkillUI.GetRecipeInfo = function(id) local i = gi(id); if i then i.numAvailable = nil end return i end")
lua.execute("_MOCK.counts = { [2318] = 40, [4444] = 5, [2320] = 5, [783] = 9 }")
lua.execute("_MOCK.addons.CueTheCashier_Crafting.ns.CraftList.CraftNext()")
print("crafted without numAvailable (bags):", lua.eval("_CRAFTED"))
lua.execute("_MOCK.counts = {}; _CRAFTED = nil")
lua.execute("_MOCK.addons.CueTheCashier_Crafting.ns.CraftList.CraftNext()")
print("empty bags, log:", [l[:140] for l in lua.eval("CueTheCashierDebugFrame.edit:GetText()").split("\n")[-3:]])
M.FireEvent("UNIT_SPELLCAST_SUCCEEDED", "player", "g", 104)
print("queue after craft:", lua.eval("(function() local t = {} for k, v in pairs(select(1, _MOCK.addons.CueTheCashier_Crafting.ns.Char()).queue) do t[#t+1] = k .. '=' .. v end table.sort(t) return table.concat(t, ' ') end)()"))
slash(lua, "prof list all"); slash(lua, "prof button 3 4")
lua.execute("""
  local API = CueTheCashier.API
  API.CreateOperation('craft', 'Twenty')
  API.SetOperationValue('craft', 'Twenty', 'maxCraft', 20)
  API.SetOperationValue('craft', 'Twenty', 'minProfit', '1c')
  API.SetGroupOperation(0, 'craft', 'Twenty')
  local ns = _MOCK.addons.CueTheCashier_Crafting.ns
  ns.CraftList.Build(nil)
  local t = {} for k, v in pairs(ns.Char().queue) do t[#t+1] = k .. '=' .. v end table.sort(t)
  _Q1 = table.concat(t, ' ')
  API.SetOperationValue('craft', 'Twenty', 'keepInStock', 3)
  ns.CraftList.Build(nil)
  t = {} for k, v in pairs(ns.Char().queue) do t[#t+1] = k .. '=' .. v end table.sort(t)
  _Q2 = table.concat(t, ' ')
  wipe(ns.Char().queue); ns.Restock.Fill(ns.Char().queue)
  t = {} for k, v in pairs(ns.Char().queue) do t[#t+1] = k .. '=' .. v end table.sort(t)
  _Q3 = table.concat(t, ' ')
  API.SetGroupOperation(0, 'craft', nil)
""")
print("craft op max 20:", lua.eval("_Q1"), "| keep 3:", lua.eval("_Q2"), "| restock:", lua.eval("_Q3"))
check(lua, "crafting operation counts")
print("list button:", lua.eval("(function() for _, w in ipairs(_MOCK.allFrames) do if w.__text == 'Craft List' then return 'found' end end return 'none' end)()"))
lua.execute("ProfessionsFrame.CraftingPage.SchematicForm:Init({ recipeID = 101 })")
check(lua, "craft list")
# 0.42: rows keep their place, AH supply question, queue timer, saved dock spot
lua.execute("""
  local ns = _MOCK.addons.CueTheCashier_Crafting.ns
  local q = ns.Char().queue
  wipe(q)
  local ids = {}
  for id in pairs(ns.Char().known) do ids[#ids+1] = id end
  table.sort(ids)
  for i, id in ipairs(ids) do q[id] = 3 end
  local function Order() local t = {} for _, c in ipairs(ns.CraftList.Summary().crafts) do if not c.forReagent then t[#t+1] = c.id end end return table.concat(t, ',') end
  _O1 = Order()
  local first = ns.CraftList.Summary().crafts[#ns.CraftList.Summary().crafts].id
  q[first] = 1
  _O2 = Order()
  q[first] = 9
  _O3 = Order()
  -- supply: only 1 of each auction reagent for sale
  local API = CueTheCashier.API
  local real = API.GetAuctionSupply
  API.GetAuctionSupply = function() return 1, true end
  wipe(q)
  ns.Char().known[ids[1]] = true
  ns.CraftList.Add(ids[1], 5)
  local f = CueTheCashierChooseFrame
  _CH = tostring(f and f:IsShown())
  _CHB = {}
  if f then for _, b in ipairs(f.buttons) do if b:IsShown() then _CHB[#_CHB+1] = b:GetText() end end end
  _CHT = f and f.text:GetText() or ''
  _PAUSE = tostring(q[ids[1]]) .. ' wait ' .. ns.CraftList.WaitingCount()
  if f then f.buttons[2].__scripts.OnClick(f.buttons[2]) end
  _QA = tostring(q[ids[1]])
  -- 0.49.0: the reagent is gone when the Shopping tab looks: the craft comes off.
  _LIM = tostring(ns.Char().queueLimited[ids[1]]) .. ' wait ' .. ns.CraftList.WaitingCount()
  local rg = ns.db.recipes[ids[1]].reagents[1].id
  ns.CraftList.SupplySeen(rg, 0)
  _GONE = tostring(q[ids[1]])
  -- 0.50.0: "All" once, then +1 by hand does not ask again
  f:Hide()
  ns.CraftList.Add(ids[1], 2)
  local all
  for _, bb in ipairs(f.buttons) do if bb:IsShown() and (bb:GetText() or ''):find('^All') then all = bb end end
  if all then all.__scripts.OnClick(all) end
  f:Hide()
  ns.CraftList.Add(ids[1], 1)
  _ONCE = tostring(f:IsShown()) .. ' queued ' .. tostring(q[ids[1]])
  wipe(q); ns.CraftList.Refresh()
  ns.CraftList.Add(ids[1], 5)
  _ONCE = _ONCE .. ' | after clearing asks again: ' .. tostring(f:IsShown())
  f:Hide(); wipe(q); ns.CraftList.Refresh()
  -- 0.50.0: answered 'Only 1' the first time, adding more never asks
  ns.CraftList.Add(ids[1], 2)
  for _, bb in ipairs(f.buttons) do if bb:IsShown() and (bb:GetText() or ''):find('^Only') then bb.__scripts.OnClick(bb) end end
  f:Hide()
  ns.CraftList.Add(ids[1], 1)
  _MORE = tostring(f:IsShown()) .. ' queued ' .. tostring(q[ids[1]])
  f:Hide(); wipe(q); ns.CraftList.Refresh()
  -- 0.50.0: reagent top price may pass the ceiling while the craft keeps its minimum profit
  q[ids[1]] = 1
  API.SetGroupOperation(0, 'craft', 'Twenty')
  local t = {}
  for _, e in ipairs(ns.CraftList.Summary().reagents) do
    if e.each and e.how and e.how:find('^auction') then
      t[#t+1] = ('%d: each %d top %d ceiling %d'):format(e.id, e.each, e.top or -1, math.floor(e.each * ns.CraftList.MaxPercent() / 100 + 0.5))
    end
  end
  local c = ns.CraftList.Summary().crafts[1]
  _TOP = table.concat(t, '; ') .. ' | profit ' .. tostring(c and c.each)
  API.SetGroupOperation(0, 'craft', nil)
  wipe(q)
  API.GetAuctionSupply = real
  -- timer
  UnitCastingInfo = function() return 'x', nil, nil, _MOCK.now * 1000, _MOCK.now * 1000 + 3000, nil, nil, nil, 77 end
  ns.CraftTimer.Start(77, 4)
""")
M.RunTimers(1)
lua.execute("""
  local ns = _MOCK.addons.CueTheCashier_Crafting.ns
  _T1 = tostring(CueTheCashierCraftTimer:IsShown()) .. ' ' .. tostring(ns.CraftTimer.label:GetText())
  for i = 1, 4 do ns.CraftTimer.SpellDone(77) end
  _T2 = tostring(CueTheCashierCraftTimer:IsShown())
  UnitCastingInfo = nil
""")
lua.execute("""
  local ns = _MOCK.addons.CueTheCashier_Crafting.ns
  local pf = ProfessionsFrame
  pf:Show()
  pf.GetRight = function() return 500 end; pf.GetTop = function() return 700 end; pf.GetBottom = function() return 100 end
  local tab = _MOCK.NewWidget('Frame', 'ProfTabs'); tab:Show()
  tab.GetLeft = function() return 497 end; tab.GetRight = function() return 560 end
  tab.GetTop = function() return 650 end; tab.GetBottom = function() return 300 end
  pf.GetChildren = function() return tab end
  pf.GetChildren = function() return end
""")
lua.execute("""
  local ns = _MOCK.addons.CueTheCashier_Crafting.ns
  local API = CueTheCashier.API
  local g = API.CreateGroup('Kits')
  local sub = API.CreateGroup('Light', g)
  local any
  for id in pairs(ns.Char().known) do local r = ns.db.recipes[id]; if r and r.out then any = r.out; API.AddItemToGroup(sub, r.out) break end end
  wipe(ns.Char().queue)
  ns.GroupPicker.Show()
  local f = CueTheCashierQueueFrame
  _GP1 = tostring(f.go:IsEnabled()) .. ' rows ' .. #f.rows .. ' keys ' .. (function() local t = {} for _, r in ipairs(f.rows) do t[#t+1] = tostring(r.key) end return table.concat(t, ',') end)() .. ' g=' .. tostring(g)
  for _, row in ipairs(f.rows) do if row.key == g then row.check.GetChecked = function() return true end; row.check.__scripts.OnClick(row.check) end end
  _GP2 = tostring(f.go:IsEnabled()) .. ' ' .. f.info:GetText()
  f.go.__scripts.OnClick(f.go)
  local t = {} for k, v in pairs(ns.Char().queue) do local r = ns.db.recipes[k]; t[#t+1] = tostring(r and r.out == any) end
  _GP3 = table.concat(t, ',')
  wipe(ns.Char().queue)
""")
print("0.42.2 queue window: enabled before", lua.eval("_GP1"), "| after tick", lua.eval("_GP2"), "| queued only group items:", lua.eval("_GP3"))
print("0.42 order:", lua.eval("_O1"), "| after one less:", lua.eval("_O2"), "| after more:", lua.eval("_O3"))
print("0.42 supply ask:", lua.eval("_CH"), lua.eval("table.concat(_CHB, ' / ')"), "| queued after 'Only':", lua.eval("_QA"))
print("  text:", lua.eval("_CHT").replace("\n", " // "))
print("0.50 ask once (want false queued 3 | true):", lua.eval("_ONCE"))
print("0.50 only asks the first time (want false queued 2):", lua.eval("_MORE"))
print("0.50 top price, min profit 1c (want top 40+149=189 > ceiling 48):", lua.eval("_TOP"))
print("0.49 held back before answer (queued, waiting):", lua.eval("_PAUSE"), "| limited after 'Only':", lua.eval("_LIM"), "| after reagent gone:", lua.eval("_GONE"))
print("0.42 timer label:", lua.eval("_T1"), "| shown after done:", lua.eval("_T2"))
check(lua, "0.42 crafting list order, supply, timer")
# Restock + where to get materials (alt and mail)
lua.execute("""
  local ns = _MOCK.addons.CueTheCashier_Crafting.ns
  ns.db.chars['Altie - EU Normal - Alliance'] = { profs = {}, known = {}, inv = { bags = { [783] = 1 }, bank = {}, mail = { [2304] = 1 } } }
  ns.db.chars['Other - EU PvP - Horde'] = { profs = {}, known = {}, inv = { bags = { [783] = 50 }, bank = {}, mail = {} } }
  function GetInboxNumItems() return 1 end
  function GetInboxItem(i, a) if a == 1 then return 'Salt', 4289, 0, 2 end end
""")
M.FireEvent("MAIL_INBOX_UPDATE"); M.RunTimers(2)
lua.execute("ProfessionsFrame.CraftingPage.SchematicForm:Init({ recipeID = 100 })")
lua.execute("""
  local ns = _MOCK.addons.CueTheCashier_Crafting.ns
  local f = ProfessionsFrame.CraftingPage.SchematicForm
  for _, w in ipairs(_MOCK.allFrames) do if w.keep and w.__parent == f then _BOX = w end end
  _BOX.keep:SetText('5'); _BOX.keep.__scripts.OnEditFocusLost(_BOX.keep)
  ns.Restock.Set(5000, 2, 100000) -- bag: min profit 10g, too high
""")
print("rule 2304:", lua.eval("CueTheCashierCraftingDB.restock[2304].keep"), lua.eval("CueTheCashierCraftingDB.restock[2304].minProfit"))
lua.execute("_MOCK.counts = { [2304] = 1 }")
slash(lua, "prof list restock")
lua.execute("""
  local f = CueTheCashierTaskListFrame; _OUT = {}
  for _, r in ipairs(f.rows) do if r:IsShown() then _OUT[#_OUT+1] = r.left:GetText() .. ' | ' .. r.right:GetText() end end
""")
print("restock list:\n  " + "\n  ".join(lua.eval("table.concat(_OUT, '\\n')").split("\n")))
slash(lua, "prof list open"); slash(lua, "prof tasks")
lua.execute("""
  local f = CueTheCashierTaskListFrame; _OUT = {}
  for _, r in ipairs(f.rows) do if r:IsShown() then _OUT[#_OUT+1] = r.left:GetText() .. ' | ' .. r.right:GetText() end end
  _OUT[#_OUT+1] = f.totals:GetText()
  local row; for _, r in ipairs(f.rows) do if r:IsShown() and r.line and r.line.itemID == 783 then row = r end end
  GameTooltip.lines = {}
  if row then row.__scripts.OnEnter(row) end
""")
print("shopping list:\n  " + "\n  ".join(lua.eval("table.concat(_OUT, '\\n')").split("\n")))
print("hover Light Hide:", list(lua.eval("GameTooltip.lines").values()))
slash(lua, "prof restock"); slash(lua, "prof button top"); slash(lua, "prof button reset")
print("LOG tail:\n  " + "\n  ".join(lua.eval("CueTheCashierDebugFrame.edit:GetText()").split("\n")[-6:]))
check(lua, "restock and sources")
# Shopping: list published to the core, Shopping tab, merchant
slash(lua, "prof list open"); M.RunTimers(2)
print("shopping auction:", lua.eval("(function() local t = {} for id, e in pairs(CueTheCashier.API.GetShoppingList('auction')) do t[#t+1] = id .. 'x' .. e.quantity .. '<=' .. e.maxPrice end table.sort(t) return table.concat(t, ' ') end)()"))
print("shopping vendor:", lua.eval("(function() local t = {} for id, e in pairs(CueTheCashier.API.GetShoppingList('vendor')) do t[#t+1] = id .. 'x' .. e.quantity end table.sort(t) return table.concat(t, ' ') end)()"))
lua.execute("""
  AuctionHouseFrame = AuctionHouseFrame or _MOCK.NewWidget('Frame', 'AuctionHouseFrame'); AuctionHouseFrame.CloseButton = _MOCK.NewWidget('Button')
  C_AuctionHouse.GetItemKeyInfo = function(k) return { isCommodity = true, itemName = 'Item' .. k.itemID } end
""")
M.FireEvent("AUCTION_HOUSE_SHOW"); M.RunTimers(3)
lua.execute("_MOCK.addons.CueTheCashier_Auctioning.ns.CraftTrade:SelectTab(7)")
lua.execute("_MOCK.addons.CueTheCashier_Auctioning.ns.ShoppingTab:Toggle('shop')")
lua.execute("""
  local tab = _MOCK.addons.CueTheCashier_Auctioning.ns.ShoppingTab
  _SROWS = {} for _, r in ipairs(tab.state.rows) do _SROWS[#_SROWS+1] = r.itemID .. ' need ' .. r.need .. ' max ' .. r.maxPrice end
  table.sort(_SROWS)
  -- Light Leather listings: 5 at 45c, 10 at 60c (max is 48c)
  local leather; for _, r in ipairs(tab.state.rows) do if r.itemID == 2318 then leather = r end end
  C_AuctionHouse.GetNumCommoditySearchResults = function() return 2 end
  C_AuctionHouse.GetCommoditySearchResultInfo = function(id, i) return ({ { unitPrice = 45, quantity = 5 }, { unitPrice = 60, quantity = 10 } })[i] end
  tab:Select(leather)
  _MOCK.FireEvent('COMMODITY_SEARCH_RESULTS_UPDATED', 2318)
  _LEATHER = leather
""")
print("shopping rows:", list(lua.eval("_SROWS").values()))
print("leather under max:", lua.eval("_LEATHER.qty"), "| qty box:", lua.eval("CueTheCashierShoppingQuantity:GetText()"),
      "| detail:", lua.eval("_MOCK.addons.CueTheCashier_Auctioning.ns.ShoppingTab.tab.detail:GetText()"))
lua.execute("_MOCK.addons.CueTheCashier_Auctioning.ns.ShoppingTab:Buy()")
print("popup:", lua.eval("_MOCK.popups[#_MOCK.popups].text"))
check(lua, "shopping tab")
# Merchant sells Coarse Thread (needed 1) and Salt
lua.execute("""
  MerchantFrame = _MOCK.NewWidget('Frame', 'MerchantFrame')
  local items = { { 2320, 10, 1 }, { 4289, 50, 1 }, { 159, 5, 1 } }
  function GetMerchantNumItems() return #items end
  function GetMerchantItemID(i) return items[i][1] end
  function GetMerchantItemInfo(i) return 'x', 0, items[i][2], items[i][3], -1, true, false, false end
  function GetMerchantItemMaxStack() return 20 end
  _BOUGHT = {}
  function BuyMerchantItem(i, n) _BOUGHT[#_BOUGHT+1] = items[i][1] .. 'x' .. tostring(n)
    _MOCK.money = (_MOCK.money or 100000) - items[i][2] * (n or 1) end
""")
lua.execute("""
  function UnitGUID(u) if u == 'npc' then return 'Creature-0-1-2-3-3366-0000' end end
  local UnitName0 = UnitName
  function UnitName(u) if u == 'npc' then return 'Tamar' end return UnitName0(u) end
  _MOCK.map = 1453
  C_Map = { GetBestMapForUnit = function() return _MOCK.map end,
    GetPlayerMapPosition = function() return { GetXY = function() return 0.62, 0.71 end } end,
    GetWorldPosFromMapPos = function(m, v) return 0, { GetXY = function() return v.x * 1000 + m, v.y * 1000 end } end,
    GetMapInfo = function(m) return { name = 'Stormwind' } end,
    SetUserWaypoint = function(p) _PIN = p.uiMapID .. ' ' .. p.position.x .. ' ' .. p.position.y end }
  CreateVector2D = function(x, y) return { x = x, y = y } end
  UiMapPoint = { CreateFromCoordinates = function(m, x, y) return { uiMapID = m, position = { x = x, y = y } } end }
  C_SuperTrack = { SetSuperTrackedUserWaypoint = function(v) _SUPER = v end }
""")
lua.execute("CueTheCashierCraftingDB.vendors = { [999] = { name = 'Old Vendor', map = 1, x = 0.1, y = 0.1, items = {}, seen = 1 } }")
print("0.49 travel loaded before merchant:", lua.eval("_MOCK.addons.CueTheCashier_Travel.loaded and true or false"))
M.FireEvent("MERCHANT_SHOW"); M.RunTimers(2)
print("vendor saved:", lua.eval("(function() local v = CueTheCashierTravelDB.vendors[3366]; return v and (v.name .. ' map ' .. v.map .. ' sells thread ' .. tostring(v.items[2320])) end)()"))
print("0.49 old Crafting vendor adopted:", lua.eval("CueTheCashierTravelDB.vendors[999] and CueTheCashierTravelDB.vendors[999].name"), "| old list kept:", lua.eval("CueTheCashierCraftingDB.vendors[999] ~= nil"))
slash(lua, "prof buy")
print("merchant popup:", lua.eval("_MOCK.popups[#_MOCK.popups].text"))
lua.execute("_MOCK.popups[#_MOCK.popups].data.accept()")
M.RunTimers(10)
lua.execute("_MOCK.money = nil")
print("bought:", list(lua.eval("_BOUGHT").values()))
check(lua, "merchant buy")
# Click a reagent in the craft list with the AH open: Shopping tab buys it
lua.execute("MerchantFrame:Hide(); AuctionHouseFrame:Show(); _MOCK.popups = {}")
lua.execute("""
  local tab = _MOCK.addons.CueTheCashier_Auctioning.ns.ShoppingTab
  tab.state.rows = {}; tab.state.finishedAt = nil; tab.state.buying = false
  CueTheCashier:GetRealmData().lastScan = time() -- fresh data: no old-data bar (0.48.0)
  _MOCK.addons.CueTheCashier_Crafting.ns.TaskList.Refresh()
  local row; for _, r in ipairs(CueTheCashierTaskListFrame.rows) do if r:IsShown() and r.line and r.line.itemID == 2318 and r.line.onClick then row = r end end
  row.__scripts.OnClick(row, 'LeftButton')
""")
M.RunTimers(3)
lua.execute("_MOCK.FireEvent('COMMODITY_SEARCH_RESULTS_UPDATED', 2318)")
print("dbg:", lua.eval("(function() local t = _MOCK.addons.CueTheCashier_Auctioning.ns.ShoppingTab; return tostring(#t.state.rows) .. ' sel ' .. tostring(t.state.selected and t.state.selected.itemID) .. ' auto ' .. tostring(t.autoBuy) .. ' qty ' .. tostring(t.state.selected and t.state.selected.qty) .. ' buying ' .. tostring(t.state.buying) end)()"), list(lua.eval("_MOCK.printed").values()))
print("auto popup:", lua.eval("_MOCK.popups[#_MOCK.popups] and _MOCK.popups[#_MOCK.popups].text"))
check(lua, "reagent click buys")
# A CueTheCashier AH buy counts as in the mailbox until the mailbox is opened
lua.execute("_MOCK.addons.CueTheCashier_Crafting.ns.Inventory.Bought(2318, 5)")
print("leather where after buy:", lua.eval("(function() local w = _MOCK.addons.CueTheCashier_Crafting.ns.Inventory.Where(2318) return 'mail ' .. w.mail .. ' total ' .. w.total end)()"))
lua.execute("_MOCK.addons.CueTheCashier_Crafting.ns.TaskList.Hide(); AuctionHouseFrame:Hide()")
M.FireEvent("AUCTION_HOUSE_CLOSED"); M.FireEvent("MAIL_SHOW"); M.RunTimers(2)
print("shopping list auto-open at mailbox:", lua.eval("CueTheCashierTaskListFrame:IsShown()"))
M.FireEvent("MAIL_CLOSED")
print("still open after mailbox closed:", lua.eval("CueTheCashierTaskListFrame:IsShown()"))
lua.execute("function ToggleGameMenu() _MENU = true end")
M.FireEvent("ADDON_LOADED", "Blizzard_GameMenuEsc")
lua.execute("ToggleGameMenu()")
print("escape opens game menu:", lua.eval("_MENU"))
print("escape closes it:", lua.eval("not CueTheCashierTaskListFrame:IsShown()"))
lua.execute("CueTheCashierTaskListFrame:Hide(); CueTheCashierMinimapButton.__scripts.OnClick(CueTheCashierMinimapButton, 'LeftButton')")
print("minimap click opens the Control Center (0.54):", lua.eval("CueTheCashierControlCenter:IsShown()"))
lua.execute("CueTheCashierControlCenter:Hide()")
print("not in UISpecialFrames:", lua.eval("(function() for _, n in ipairs(UISpecialFrames) do if n:find('List') or n:find('CraftTrade') then return false end end return true end)()"))
lua.execute("CueTheCashierTaskListFrame:Hide()")
M.FireEvent("TRADE_SKILL_SHOW"); M.RunTimers(3)
print("0.46.0 task list opens with prof window (crafts queued):", lua.eval("CueTheCashierTaskListFrame:IsShown()"),
      "| no Crafting List window:", lua.eval("CueTheCashierCraftListFrame == nil"))
lua.execute("""
  local ns = _MOCK.addons.CueTheCashier_Crafting.ns
  CueTheCashierCraftingDB.recipes[900] = { name = 'Spiced Wolf Meat', skill = 185, out = 2680, q1 = 1, q2 = 1, reagents = { { id = 2672, qty = 1 } } }
  ns.Char().profs[185] = { name = 'Cooking', spells = { { id = 2550 } } }
  ns.Char().queue[900] = 2
  ns.CraftList.Refresh()
  -- bad saved openers get cleaned
  CueTheCashierCraftingDB.openers = { [165] = 104, [356] = 1278068, [393] = 1278068, [185] = 2550 }
  ns.Professions.CleanOpeners()
  _OP = {} for k, v in pairs(CueTheCashierCraftingDB.openers) do _OP[#_OP+1] = k .. '=' .. v end table.sort(_OP)
""")
print("openers after clean:", lua.eval("table.concat(_OP, ' ')"))
# 0.45.0 Task List: Profession crafts section
lua.execute("""
  local ns = _MOCK.addons.CueTheCashier_Crafting.ns
  C_TradeSkillUI.OpenTradeSkill = function(s) _OPENED = s end
  _MOCK.counts[2672] = 0; _OPENED = nil; _CRAFTED = nil
  ns.TaskList.Show()
  local function Row()
    for _, r in ipairs(CueTheCashierTaskListFrame.rows) do
      if r:IsShown() and r.line and r.line.left and r.line.left:find('Spiced Wolf Meat') then return r end
    end
  end
  _HDR = CueTheCashierTaskListFrame.rows[1].line.header
  local r = Row(); _R1 = r and r.line.right or 'no row'
  if r then r.__scripts.OnClick(r, 'LeftButton') end
  _O1 = tostring(_OPENED)
  _MOCK.counts[2672] = 5
  ns.CraftList.Refresh()
  r = Row(); _R2 = r and r.line.right or 'no row'
  if r then r.__scripts.OnClick(r, 'LeftButton') end
  _O2 = tostring(_OPENED); _C2 = tostring(_CRAFTED)
  _MOCK.profLine = 185
  _MOCK.FireEvent('TRADE_SKILL_SHOW')
  r = Row(); if r then r.__scripts.OnClick(r, 'LeftButton') end -- second click crafts
  _C3 = tostring(_CRAFTED)
  -- 0.65.0: the open profession's crafts come first
  local function Headers()
    local h = {}
    for _, row in ipairs(CueTheCashierTaskListFrame.rows) do
      if row:IsShown() and row.line and row.line.header then h[#h + 1] = row.line.header end
    end
    return table.concat(h, ' / ')
  end
  ns.TaskList.Refresh(); _H65 = 'cooking open: ' .. Headers()
  _MOCK.FireEvent('TRADE_SKILL_CLOSE'); ns.TaskList.Refresh(); _H65 = _H65 .. ' || closed: ' .. Headers()
  _MOCK.profLine = 165
""")
print("task list first header:", lua.eval("_HDR"), "| missing row:", lua.eval("_R1"), "| opened:", lua.eval("_O1"))
print("0.65 task order (want Cooking first while open, crafts before Auction House):", lua.eval("_H65"))
print("ready row:", lua.eval("_R2"), "| opened:", lua.eval("_O2"), "| crafted after 1st click (want nil):", lua.eval("_C2"), "| after 2nd click (want 900x2):", lua.eval("_C3"))
# 0.46.0: crafter per operation, recipe routing, elsewhere section
lua.execute("""
  local ns = _MOCK.addons.CueTheCashier_Crafting.ns
  local server = CueTheCashier.API.GetServerKey()
  CueTheCashierCraftingDB.chars['Altchar - ' .. server] = { profs = { [185] = { name = 'Cooking', rank = 200 } }, known = { [900] = true } }
  ns.Recipes.BuildIndex()
  ns.Char().known[900] = nil
  local who, note = ns.Crafters.WhoCrafts(2680, { crafter = 'altchar' })
  _W1 = (who and who.name or 'nil') .. ' / ' .. tostring(note)
  who, note = ns.Crafters.WhoCrafts(2680, { crafter = 'Nobody' })
  _W2 = (who and who.name or 'nil') .. ' / ' .. tostring(note)
  local gi = C_Item.GetItemInfo
  C_Item.GetItemInfo = function(id, ...)
    if id == 9500 then return 'Recipe: Spiced Wolf Meat', nil, 1, 10, 0, 'Recipe', 'Cooking', 1, '', 0, 0, 9 end
    return gi(id, ...)
  end
  ns.Char().profs[185].rank = 50
  local r = ns.Crafters.Route(9500)
  _R1 = r and (tostring(r.learnOn) .. ' / ' .. tostring(r.why) .. ' / known by ' .. table.concat(r.knownBy, ',')) or 'nil'
  CueTheCashierCraftingDB.chars['Altchar - ' .. server].known[900] = nil
  ns.Crafters.Route(9500)
  r = ns.Crafters.Route(9500)
  _R2 = r and (tostring(r.learnOn) .. ' / ' .. tostring(r.why)) or 'nil'
  ns.CraftList.Elsewhere()[2680] = { who = 'Altchar', count = 3, op = 'Cook' }
  ns.TaskList.Refresh()
  _E = ''
  for _, row in ipairs(CueTheCashierTaskListFrame.rows) do
    if row:IsShown() and row.line and (row.line.header == 'Crafted by other characters' or (row.line.left or ''):find('^Altchar')) then
      _E = _E .. (row.line.header or row.line.left) .. ' | '
    end
  end
  GameTooltip.lines = {}; _MOCK.tooltipPost(GameTooltip, { id = 9500 }); _TT = table.concat(GameTooltip.lines, ' / ')
  ns.CraftList.Clear()
  _EC = next(ns.CraftList.Elsewhere()) == nil
""")
print("0.46 crafter named:", lua.eval("_W1"), "| unknown name:", lua.eval("_W2"))
print("0.46 route (main alt knows it):", lua.eval("_R1"))
print("0.46 route (nobody knows it):", lua.eval("_R2"))
print("0.46 elsewhere section:", lua.eval("_E"), "| cleared:", lua.eval("_EC"))
print("0.46 recipe tooltip:", lua.eval("_TT"))
# 0.47.0: crafter up the group tree, craft order, craft finished alert
lua.execute("""
  local ns = _MOCK.addons.CueTheCashier_Crafting.ns
  local API = CueTheCashier.API
  API.CreateOperation('craft', 'Cook Main'); API.SetOperationValue('craft', 'Cook Main', 'crafter', 'Altchar')
  API.CreateOperation('craft', 'Cook Sub')
  local top = API.CreateGroup('Food')
  local sub = API.CreateGroup('Food Sub', top)
  API.AddItemToGroup(sub, 2680)
  API.SetGroupOperation(top, 'craft', 'Cook Main')
  API.SetGroupOperation(sub, 'craft', 'Cook Sub')
  local v, op = API.GetInheritedOperationValue(2680, 'craft', 'crafter')
  _I1 = tostring(v) .. ' from ' .. tostring(op)
  CueTheCashierCraftingDB.chars['Altchar - ' .. API.GetServerKey()].known[900] = true
  local _, settings = API.GetItemOperation(2680, 'craft')
  local who = ns.Crafters.WhoCrafts(2680, settings)
  _I2 = tostring(settings.crafter) .. ' -> ' .. (who and who.name or 'nil')
  API.SetGroupOperation(top, 'craft', false); API.SetGroupOperation(sub, 'craft', false)
  -- order: two professions, a reagent craft of the second prof used by the first
  local A = { id = 1, name = 'Bag', skill = 197, count = 1 }
  local B = { id = 2, name = 'Boots', skill = 165, count = 1 }
  local R = { id = 3, name = 'Bolt', skill = 197, count = 2, forReagent = true, makes = 77, needed = 4 }
  local L = { id = 4, name = 'Hide', skill = 165, count = 3, forReagent = true, makes = 78, needed = 3 }
  R.usedBy = { B }; L.usedBy = { A }
  local out = {}
  for _, blk in ipairs(ns.TaskList.CraftOrder({ A, B, R, L })) do
    local t = {} for _, row in ipairs(blk.rows) do t[#t+1] = row.c.name end
    out[#out+1] = blk.skill .. ':' .. table.concat(t, ',')
  end
  _ORD = table.concat(out, ' | ')
  -- same profession: reagent right above its user
  local C = { id = 5, name = 'Cloak', skill = 197, count = 1 }
  local K = { id = 6, name = 'Thread', skill = 197, count = 1, forReagent = true, makes = 79, needed = 1, usedBy = { C } }
  out = {}
  for _, blk in ipairs(ns.TaskList.CraftOrder({ A, C, K })) do
    for _, row in ipairs(blk.rows) do out[#out+1] = row.c.name end
  end
  _ORD2 = table.concat(out, ',')
  -- order stays when a reagent craft is done (28 Nov): 165 first because of its chain, then 197
  ns.CraftList.OrderTable().prof = nil
  local B2 = { id = 2, name = 'Boots', skill = 165, count = 1 }
  local R2 = { id = 3, name = 'Bolt', skill = 165, count = 2, forReagent = true, makes = 77, needed = 4, usedBy = { A } }
  local function Order(list) local t = {} for _, blk in ipairs(ns.TaskList.CraftOrder(list)) do t[#t+1] = blk.skill end return table.concat(t, ',') end
  _ST1 = Order({ R2, A, B2 })
  _ST2 = Order({ A, B2 }) -- Bolt crafted: 165 has no chain any more
  -- alert
  _SND, _RW = nil, nil
  PlaySound = function(id) _SND = id end
  RaidWarningFrame = _MOCK.NewWidget('Frame')
  RaidNotice_AddMessage = function(_, text) _RW = text end
  ns.CraftAlert.SetSound('alarm'); local preview = _SND
  _SND = nil
  ns.CraftTimer.Start(900, 2)
  _MOCK.FireEvent('UNIT_SPELLCAST_SUCCEEDED', 'player', 'g', 900)
  local mid = tostring(_SND) .. '/' .. tostring(_RW)
  _MOCK.FireEvent('UNIT_SPELLCAST_SUCCEEDED', 'player', 'g', 900)
  _AL = 'preview ' .. tostring(preview) .. ' | after 1 of 2: ' .. mid .. ' | after 2: ' .. tostring(_SND) .. ' / ' .. tostring(_RW)
  ns.db.settings.craftDoneSound = 'off'; ns.db.settings.craftDoneVisual = false
  _SND, _RW = nil, nil
  ns.CraftTimer.Start(900, 1)
  _MOCK.FireEvent('UNIT_SPELLCAST_SUCCEEDED', 'player', 'g', 900)
  _AL2 = tostring(_SND) .. ' / ' .. tostring(_RW)
  ns.db.settings.craftDoneSound = nil; ns.db.settings.craftDoneVisual = nil
""")
print("0.47 inherited crafter (want Altchar from Cook Main):", lua.eval("_I1"), "| WhoCrafts:", lua.eval("_I2"))
print("0.47 order (want 165:Hide... first? deeper chain first):", lua.eval("_ORD"))
print("0.47 order same prof (want Bag,Thread,Cloak):", lua.eval("_ORD2"))
print("0.47 profession order stays (want 165,197 both):", lua.eval("_ST1"), "/", lua.eval("_ST2"))
print("0.47 alert:", lua.eval("_AL"))
print("0.47 alert off (want nil / nil):", lua.eval("_AL2"))
check(lua, "0.47 crafter tree, order, alert")
# 0.48.0: deposit per duration, default 2 hours, old data bar, server choice, advertise
lua.execute("""
  local ns = _MOCK.addons.CueTheCashier_Crafting.ns
  local CM, API = CueTheCashier, CueTheCashier.API
  local gv = CM.Data.GetVendorPrice
  CM.Data.GetVendorPrice = function() return 100 end
  CM.Settings().lastAHNeutral = false
  _DEP = API.GetAuctionDeposit(2318, 1, 1) .. ',' .. API.GetAuctionDeposit(2318, 1, 'medium') .. ',' .. API.GetAuctionDeposit(2318, 1, 3) .. ' default ' .. API.GetAuctionDeposit(2318, 1)
  CM.Settings().lastAHNeutral = true
  _DEP = _DEP .. ' neutral ' .. API.GetAuctionDeposit(2318, 1, 1) .. ',' .. API.GetAuctionDeposit(2318, 1, 3)
  CM.Settings().lastAHNeutral = false
  CM.Data.GetVendorPrice = gv
  _DUR = tostring(CM.Operations.Value('post', 'Base', 'duration'))
  -- old data bar
  local q = ns.Char().queue; wipe(q)
  for id, r in pairs(ns.db.recipes) do if r.name == 'Test Bag' then q[id] = 1 end end
  CM:GetRealmData().lastScan = time() - 2 * 3600
  local sh = CM:GetSharedData(); if sh then sh.lastScan = 0 end
  ns.TaskList.Show(); ns.TaskList.Refresh()
  local bar = CueTheCashierTaskListFrame.staleBar
  _BAR1 = tostring(bar:IsShown()) .. ' scan enabled ' .. tostring(bar.scan:IsEnabled()) .. ' | ' .. bar.text:GetText()
    .. ' | list: ' .. tostring(CueTheCashierTaskListFrame.rows[1].line.left) .. ' / row2 ' .. tostring(CueTheCashierTaskListFrame.rows[2] and CueTheCashierTaskListFrame.rows[2]:IsShown())
  bar.ignore.__scripts.OnClick(bar.ignore)
  _BAR2 = tostring(bar:IsShown()) .. ' rows ' .. (function() local n = 0 for _, r in ipairs(CueTheCashierTaskListFrame.rows) do if r:IsShown() then n = n + 1 end end return n end)()
  -- Scan now clears the queue
  CueTheCashierDB.lastFullScan = 0
  CM:GetRealmData().lastScan = time() - 3 * 3600
  ns.TaskList.Refresh()
  _SC = 0
  local real = CM.SendMessage
  CM.SendMessage = function(m, ...) if m == 'CM_FULL_SCAN_REQUEST' then _SC = _SC + 1 else return real(m, ...) end end
  AuctionHouseFrame:Show()
  bar.scan.__scripts.OnClick(bar.scan)
  AuctionHouseFrame:Hide()
  CM.SendMessage = real
  _BAR2 = _BAR2 .. ' | scan now: requests ' .. _SC .. ', queue empty ' .. tostring(next(q) == nil)
  for id, r in pairs(ns.db.recipes) do if r.name == 'Test Bag' then q[id] = 1 end end
  CM:GetRealmData().lastScan = time()
  ns.TaskList.Refresh()
  _BAR3 = tostring(bar:IsShown())
  wipe(q)
  -- server choice
  CM.Settings().serverType = 'PvP'
  _SN = tostring(CM.ServerName()) .. ' | ' .. CM.ServerChoice.Report():gsub('\\n', ' / ')
  CM.Settings().serverType = nil
  _SN2 = tostring(CM.ServerName())
  -- advertise
  ns.Char().profs[197] = ns.Char().profs[197] or { name = 'Tailoring', rank = 1 }
  ns.Char().profLinks = { [197] = '|cffffd000|Htrade:x|h[Tailoring]|h|r' }
  GetChannelList = function() return 1, 'General', false, 2, 'Trade', false end
  _SENT = nil
  SendChatMessage = function(text, kind, _, ch) _SENT = kind .. '#' .. ch .. ': ' .. text end
  if C_ChatInfo then C_ChatInfo.SendChatMessage = nil end
  ns.Advertise.Send(ns.Advertise.Pick('tail'))
  local first = _SENT; _SENT = nil
  ns.Advertise.Send(197)
  _ADV = tostring(first) .. ' | again at once: ' .. tostring(_SENT)
""")
print("0.48 deposit 2h,8h,24h (want 5,20,60 default 5 neutral 25,300):", lua.eval("_DEP"))
print("0.48 default duration (want short):", lua.eval("_DUR"))
print("0.48 old data bar:", lua.eval("_BAR1"), "| after Ignore:", lua.eval("_BAR2"), "| after fresh scan:", lua.eval("_BAR3"))
print("0.48 server pick:", lua.eval("_SN"), "| back to auto:", lua.eval("_SN2"))
print("0.48 advert:", lua.eval("_ADV"))
check(lua, "0.48 deposit, duration, old data, server choice, advert")
lua.execute("MerchantFrame:Hide(); _PIN = nil")
slash(lua, "prof shop")
lua.execute("""
  for _, r in ipairs(CueTheCashierTaskListFrame.rows) do if r:IsShown() and r.line and r.line.itemID == 2320 then _VR = r end end
  if _VR then _VR.__scripts.OnClick(_VR, 'LeftButton') else CueTheCashier.API.PinVendor(2320) end
""")
print("vendor row pin:", lua.eval("_PIN"), "| super:", lua.eval("_SUPER"), "| row found:", lua.eval("_VR ~= nil"))
lua.execute("CueTheCashier.API.PinVendor(9998)")
slash(lua, "prof vendors")
print("vendors log:", lua.eval("CueTheCashierDebugFrame.edit:GetText()").split("\n")[-3:])
lua.execute("""
  local ns = _MOCK.addons.CueTheCashier_Crafting.ns
  ns.Char().known[102] = true
  ProfessionsFrame.CraftingPage.SchematicForm:Init({ recipeID = 102 })
  local f = ProfessionsFrame.CraftingPage.SchematicForm
  for _, w in ipairs(_MOCK.allFrames) do if w.add and w.__parent == f then _ADD = w.add end end
  _ADD.__scripts.OnClick(_ADD, 'LeftButton')
  _MOCK.shift = true; _ADD.__scripts.OnClick(_ADD, 'LeftButton'); _MOCK.shift = false
  _ADD.__scripts.OnClick(_ADD, 'RightButton')
""")
print("manual add 102:", lua.eval("_MOCK.addons.CueTheCashier_Crafting.ns.CraftList.Count(102)"), "| button:", lua.eval("_ADD:GetText()"))
check(lua, "split lists")
lua.execute("_MOCK.profLine = 165")
slash(lua, "prof group"); slash(lua, "prof group")
print("prof groups:", lua.eval("(function() local t = {} for _, g in ipairs(CueTheCashier.API.GetGroups()) do t[#t+1] = g.path .. ':' .. g.itemCount end return table.concat(t, ', ') end)()"))
print("make group button (gone in 0.50, want false):", lua.eval("_MOCK.addons.CueTheCashier_Crafting.ns.CraftList.groupButton ~= nil"))
check(lua, "prof make group")
# 0.50.0: Control Center and Shift-click to add
lua.execute("""
  local ns = _MOCK.addons.CueTheCashier_Crafting.ns
  _CC0 = tostring(CueTheCashierControlCenter and CueTheCashierControlCenter:IsShown())
  CueTheCashierMinimapButton.__scripts.OnClick(CueTheCashierMinimapButton, 'LeftButton')
  local f = CueTheCashierControlCenter
  _CC1 = _CC0 .. ' -> ' .. tostring(f and f:IsShown())
  local texts, btns = {}, {}
  for _, w in ipairs(_MOCK.allFrames) do
    if w.__parent == f and w:IsShown() and w.spec then btns[#btns+1] = w:GetText() .. (w:IsEnabled() and '' or '(off)') end
    if w.__parent == f and w:IsShown() and w.text and w.text.GetText and not w.spec then texts[#texts+1] = w.text:GetText() end
  end
  _CC2 = table.concat(texts, ' | ')
  _CC3 = table.concat(btns, ',')
  -- Update all groups from the Control Center
  local before = #CueTheCashier.API.GetGroups()
  for _, w in ipairs(_MOCK.allFrames) do
    if w.__parent == f and w:IsShown() and w.spec and w:GetText() == 'Update all' then w.__scripts.OnClick(w, 'LeftButton') end
  end
  _CC4 = before .. ' -> ' .. #CueTheCashier.API.GetGroups()
  -- Shift-click: chat closed, a known recipe link
  wipe(ns.Char().queue)
  local id
  for rid in pairs(ns.Char().known) do if ns.db.recipes[rid] and ns.db.recipes[rid].skill == 165 then id = rid break end end
  ns.ShiftAdd.OnLink('|cffffd000|Henchant:' .. id .. '|h[Recipe]|h|r')
  _SH1 = tostring(ns.Char().queue[id])
  ChatEdit_GetActiveWindow = function() return { IsShown = function() return true end } end
  ns.ShiftAdd.OnLink('|cffffd000|Henchant:' .. id .. '|h[Recipe]|h|r')
  ChatEdit_GetActiveWindow = nil
  _SH2 = tostring(ns.Char().queue[id])
  _MOCK.now = _MOCK.now + 1
  local out = ns.db.recipes[id].out
  ns.ShiftAdd.OnLink('|cffffffff|Hitem:' .. tostring(out) .. '::::::::|h[x]|h|r')
  _SH3 = tostring(ns.Char().queue[id])
  -- the same click seen by two hooks adds once
  _MOCK.now = _MOCK.now + 1
  ns.ShiftAdd.OnLink('|cffffd000|Henchant:' .. id .. '|h[Recipe]|h|r', 'a')
  ns.ShiftAdd.OnLink('|cffffd000|Henchant:' .. id .. '|h[Recipe]|h|r', 'b')
  _SH3 = _SH3 .. ', two hooks one click: ' .. tostring(ns.Char().queue[id])
  f:Hide()
""")
print("0.50 control center shown:", lua.eval("_CC1"))
print("  rows:", lua.eval("_CC2"))
print("  buttons:", lua.eval("_CC3"))
print("  update all groups:", lua.eval("_CC4"))
print("0.50 shift-click add (chat closed 1, chat open still 1, item link 2, then 3):", lua.eval("_SH1"), lua.eval("_SH2"), lua.eval("_SH3"))
check(lua, "0.50 control center, shift-click")
# 0.51: Guides window, profession levelling, vendor to AH
lua.execute("""
  local ns = _MOCK.addons.CueTheCashier_Crafting.ns
  local API = CueTheCashier.API
  local out = {}
  out[#out+1] = 'data ' .. tostring(ns.RecipeData[2152] and ns.RecipeData[2152][3])
  ns.Char().profs[165] = ns.Char().profs[165] or { name = 'Leatherworking' }
  ns.Char().profs[165].rank, ns.Char().profs[165].max = 1, 75
  ns.Char().known[2152] = true
  ns.settingsUnlearnedBefore = ns.db.settings.guideUnlearned
  ns.db.settings.guideUnlearned = false
  local function PlanText(plan)
    local t = {}
    for _, st in ipairs(plan.steps) do t[#t+1] = st.from .. '-' .. st.to .. ' ' .. st.count .. 'x' .. st.c.id end
    for _, g in ipairs(plan.gaps) do t[#t+1] = 'gap ' .. g.from .. '-' .. g.to end
    return table.concat(t, ',')
  end
  out[#out+1] = 'known only: ' .. PlanText(ns.GuideLevel.Plan(165, 1, 75))
  ns.db.settings.guideUnlearned = true
  out[#out+1] = 'with trainer: ' .. PlanText(ns.GuideLevel.Plan(165, 1, 75))
  -- the window, from the Control Center
  CueTheCashier.API.ShowControlCenter()
  local f = CueTheCashierControlCenter
  for _, w in ipairs(_MOCK.allFrames) do
    if w.__parent == f and w:IsShown() and w.spec and w:GetText() == 'Guides' then w.__scripts.OnClick(w, 'LeftButton') end
  end
  f:Hide()
  local g = CueTheCashierGuidesFrame
  out[#out+1] = 'window ' .. tostring(g and g:IsShown())
  ns.db.settings.guideProf = 165
  ns.Guides.Select('level')
  local rows = {}
  for _, r in ipairs(g.rows) do if r:IsShown() and r.line then rows[#rows+1] = (r.line.header or r.line.left or '') .. ' [' .. (r.line.right or '') .. ']' end end
  _G51ROWS = table.concat(rows, ' // ')
  -- click a known step: on the Task List
  wipe(ns.Char().queue)
  for _, r in ipairs(g.rows) do
    if r:IsShown() and r.line and (r.line.left or ''):find('^1%-') and not (r.line.left or ''):find('first') then r.line.onClick('LeftButton') break end
  end
  out[#out+1] = 'queued 2152: ' .. tostring(ns.Char().queue[2152])
  wipe(ns.Char().queue)
  -- vendor to AH
  local realItems = API.GetVendorItems
  API.GetVendorItems = function() return { { itemID = 2318, price = 5, vendor = 'Bob, Elwynn (40, 60)', npc = 1 }, { itemID = 2320, price = 1000000, vendor = 'Bob', npc = 1 } } end
  ns.Guides.Select('flip')
  local frows = {}
  for _, r in ipairs(g.rows) do if r:IsShown() and r.line then frows[#frows+1] = (r.line.header or r.line.left or '') .. ' [' .. (r.line.right or '') .. ']' end end
  _G51FLIP = table.concat(frows, ' // ') .. ' | ' .. tostring(g.totals:GetText())
  API.GetVendorItems = realItems
  out[#out+1] = 'api items ' .. type(API.GetVendorItems())
  g:Hide()
  ns.db.settings.guideUnlearned = nil
  ns.db.settings.guideProf = nil
  _G51 = table.concat(out, ' | ')
""")
lua.execute("""
  local ns = _MOCK.addons.CueTheCashier_Crafting.ns
  local API = CueTheCashier.API
  local out = {}
  -- 0.52: crates guide
  local g = CueTheCashierGuidesFrame
  ns.Guides.Show('crates')
  local rows = {}
  for i, r in ipairs(g.rows) do if r:IsShown() and r.line and i <= 6 then rows[#rows+1] = (r.line.header or r.line.left or '') .. ' [' .. (r.line.right or '') .. ']' end end
  out[#out+1] = table.concat(rows, ' // ')
  -- old 0.52 entries (keyed by the bundle item) are dropped
  ns.Char().crates = { [2318] = { name = 'Light Leather', count = 14 } }
  out[#out+1] = 'old entry dropped: ' .. tostring(next(ns.CraftList.Crates()) == nil)
  -- click the Apprentice Textiles crate: the crate and its bundle on the Task List
  local row
  for _, r in ipairs(g.rows) do
    if r:IsShown() and r.line and (r.line.left or ''):find('Apprentice Textiles') then row = r.line; r.line.onClick('LeftButton'); break end
  end
  out[#out+1] = 'row links ' .. tostring(row and row.itemID) .. ': ' .. tostring(row and row.left)
  local crate = ns.CraftList.Crates()[248684]
  local e, ec
  for _, r in ipairs(ns.CraftList.Summary().reagents) do
    if crate and r.id == crate.item then e = r end
    if r.id == 248684 then ec = r end
  end
  out[#out+1] = 'crate on list: ' .. tostring(crate and crate.item) .. ' x' .. tostring(crate and crate.count) .. ', need ' .. tostring(e and e.need) .. ' buy ' .. tostring(e and e.buy) .. ', crate need ' .. tostring(ec and ec.need)
  local tl = {}
  for _, r in ipairs(CueTheCashierTaskListFrame.rows) do if r:IsShown() and r.line then tl[#tl+1] = r.line.header or r.line.left end end
  out[#out+1] = 'task list: ' .. table.concat(tl, ' / ')
  ns.CraftList.RemoveCrate(248684)
  out[#out+1] = 'after remove: ' .. tostring(ns.CraftList.Crates()[248684])
  -- a crate whose item you craft: the craft goes on the list
  ns.Char().known[2149] = true
  ns.CraftList.AddCrate(248703, 'Test Crate', 2302, 4)
  local cr = {}
  for _, c in ipairs(ns.CraftList.Summary().crafts) do cr[#cr+1] = c.id .. 'x' .. c.count .. (c.forReagent and 'r' or '') end
  local tl2 = {}
  for _, r in ipairs(CueTheCashierTaskListFrame.rows) do if r:IsShown() and r.line then tl2[#tl2+1] = r.line.header or r.line.left end end
  out[#out+1] = 'boots crate crafts: ' .. table.concat(cr, ',') .. ' | ' .. table.concat(tl2, ' / ')
  ns.CraftList.RemoveCrate(248703)
  CueTheCashierTaskListFrame:Hide()
  -- 0.52: vendor recipe the character can buy
  local realItems = API.GetVendorItems
  API.GetVendorItems = function() return {
    { itemID = 7288, price = 500, vendor = 'Rep Vendor', npc = 2, recipe = true, req = { faction = 'X', standing = 'Honored', level = 6 }, canBuy = false },
    { itemID = 7288, price = 650, vendor = 'Open Vendor', npc = 3, recipe = true, canBuy = true } } end
  ns.GuideLevel.Plan(165, 1, 2) -- reads the vendors again
  local src, where, price = ns.GuideLevel.Source(9064)
  out[#out+1] = 'rugged pants source: ' .. tostring(src) .. ' ' .. tostring(where) .. ' ' .. tostring(price)
  API.GetVendorItems = function() return { { itemID = 7288, price = 500, vendor = 'Rep Vendor', npc = 2, recipe = true, canBuy = false } } end
  ns.GuideLevel.Plan(165, 1, 2) -- clears the cache
  out[#out+1] = 'when it cannot buy: ' .. tostring((ns.GuideLevel.Source(9064)))
  API.GetVendorItems = realItems
  g:Hide()
  _G52 = table.concat(out, ' | ')
""")
print("0.52 crates + vendor recipes:", lua.eval("_G52"))
lua.execute("""
  local API = CueTheCashier.API
  API.GetVendorItems() -- loads Travel
  local tns = _MOCK.addons.CueTheCashier_Travel.ns
  local saved = { GetMerchantNumItems, GetMerchantItemID, C_TooltipInfo, C_MerchantFrame, C_Reputation, UnitGUID }
  GetMerchantNumItems = function() return 2 end
  GetMerchantItemID = function(i) return ({ 7288, 2320 })[i] end
  C_MerchantFrame = { GetItemInfo = function(i) return ({ { price = 500, stackCount = 1, isPurchasable = false, isUsable = true },
    { price = 10, stackCount = 1, isPurchasable = true, isUsable = true } })[i] end }
  C_TooltipInfo = { GetMerchantItem = function(i) if i == 1 then return { lines = { { leftText = 'Pattern: Rugged Leather Pants' }, { leftText = 'Requires Thorium Brotherhood - Honored' } } } end return { lines = {} } end }
  C_Reputation = { GetNumFactions = function() return 1 end, GetFactionDataByIndex = function() return { name = 'Thorium Brotherhood', reaction = 5 } end }
  UnitGUID = function() return 'Creature-0-1-2-3-4242-0000' end
  local gii = C_Item.GetItemInfoInstant
  C_Item.GetItemInfoInstant = function(id) if id == 7288 then return id, 'Recipe', 'Leatherworking', '', 0, 9, 1 end return id, 'Trade Goods', '', '', 0, 7, 0 end
  local ok, err = pcall(tns.Vendors.Record)
  local e
  for _, x in ipairs(API.GetVendorItems()) do if x.itemID == 7288 and x.npc == 4242 then e = x end end
  _G52R = tostring(ok) .. ' ' .. tostring(err) .. ' | recipe ' .. tostring(e and e.recipe) .. ' req ' .. tostring(e and e.req and (e.req.faction .. ' ' .. e.req.standing)) .. ' canBuy ' .. tostring(e and e.canBuy)
  C_Reputation.GetFactionDataByIndex = function() return { name = 'Thorium Brotherhood', reaction = 6 } end
  for _, x in ipairs(API.GetVendorItems()) do if x.itemID == 7288 and x.npc == 4242 then e = x end end
  _G52R = _G52R .. ' | at Honored: ' .. tostring(e and e.canBuy)
  GetMerchantNumItems, GetMerchantItemID, C_TooltipInfo, C_MerchantFrame, C_Reputation, UnitGUID = unpack(saved)
  C_Item.GetItemInfoInstant = gii
""")
print("0.52 vendor recipe record (want true nil | recipe true req Thorium Brotherhood Honored canBuy false | at Honored: true):", lua.eval("_G52R"))
check(lua, "0.52 crates, vendor recipes")
lua.execute("""
  local ns = _MOCK.addons.CueTheCashier_Crafting.ns
  local API = CueTheCashier.API
  local out = {}
  -- 0.53: What to craft. One known recipe made profitable with fake prices.
  local rid, item
  for id in pairs(ns.Char().known) do local r = ns.db.recipes[id]; if r and r.out and #r.reagents > 0 then rid, item = id, r.out break end end
  local real = API.GetPrice
  local tbl = { ['auction.market'] = 100000, ['auction.market.30d'] = 80000, ['sale.rate'] = 0.6, ['sale.perday'] = 3 }
  API.GetPrice = function(id, key)
    if id == item then return tbl[key] end
    if key == 'auction.market' then return 10 end
  end
  ns.Costs.Changed()
  ns.Guides.Show('craft')
  local g = CueTheCashierGuidesFrame
  local first
  for _, r in ipairs(g.rows) do if r:IsShown() and r.line and r.line.onClick then first = r.line break end end
  out[#out+1] = 'top row item ok ' .. tostring(first and first.itemID == item) .. ': ' .. tostring(first and first.left)
  local s = ns.GuideCraft.Rate(rid)
  out[#out+1] = ('uses 30d %s, count %s, daily>0 %s'):format(tostring(s and s.sells == 80000), tostring(s and s.count), tostring(s and s.daily > 0))
  local before = ns.CraftList.Count(rid)
  first.onClick('LeftButton')
  local held = ns.CraftList.waiting and ns.CraftList.waiting.ids and ns.CraftList.waiting.ids[rid]
  out[#out+1] = 'queued +' .. tostring(ns.CraftList.Count(rid) - before) .. ' or held ' .. tostring(held)
  ns.CraftList.Add(rid, -(ns.CraftList.Count(rid) - before))
  ns.CraftList.waiting = nil
  CueTheCashierTaskListFrame:Hide()
  tbl['sale.rate'] = 0.1; ns.Costs.Changed()
  out[#out+1] = 'rarely sells: ' .. tostring(select(2, ns.GuideCraft.Rate(rid)))
  tbl['sale.rate'] = nil; tbl['sale.perday'] = nil; ns.Costs.Changed()
  local s2 = ns.GuideCraft.Rate(rid)
  out[#out+1] = 'no sales: guess ' .. tostring(s2 and s2.guess)
  API.GetPrice = real
  ns.Costs.Changed()
  g:Hide()
  -- empty Task List line fits: the left text takes the whole row
  ns.CraftList.Clear()
  ns.TaskList.Show()
  local row = CueTheCashierTaskListFrame.rows[1]
  out[#out+1] = 'empty: ' .. tostring(row.line and row.line.left)
  CueTheCashierTaskListFrame:Hide()
  _G53 = table.concat(out, ' | ')
""")
print("0.53 what to craft:", lua.eval("_G53"))
check(lua, "0.53 what to craft")
lua.execute("""
  local ns = _MOCK.addons.CueTheCashier_Accounting.ns
  local L = ns.Ledger
  local out = {}
  local realC, realMoney = C_Container, GetMoney
  local bags = { [0] = {}, [5] = {} }
  C_Container = { GetContainerNumSlots = function(b) return bags[b] and 4 or 0 end,
    GetContainerItemInfo = function(b, s) local x = bags[b] and bags[b][s]; if x then return { itemID = x[1], stackCount = x[2], hyperlink = '[' .. x[3] .. ']' } end end }
  _MONEY = 100000
  GetMoney = function() return _MONEY end
  local function Bought() local d = L.Data and L:Data() or nil; return d end
  local function Count(id)
    local n = 0
    for _, e in ipairs(L:Data().bought) do if e.id == id and e.source == 'Vendor' then n = n + e.qty end end
    return n
  end
  L.StartMerchant()
  -- items arrive first (into the reagent bag), gold a second later
  bags[5][1] = { 2321, 5, 'Fine Thread' }
  out[#out+1] = 'half wait ' .. tostring(L:MerchantChanged())
  _MONEY = 99500
  L:MerchantChanged()
  out[#out+1] = 'thread bought ' .. Count(2321)
  -- gold first, right after a buy click, then the items
  L.BuyClicked()
  _MONEY = 99000
  out[#out+1] = 'gold first waits ' .. tostring(L:MerchantChanged())
  bags[0][1] = { 2320, 2, 'Coarse Thread' }
  L:MerchantChanged()
  out[#out+1] = 'coarse bought ' .. Count(2320)
  -- two items at once share the gold
  bags[0][2] = { 4291, 1, 'Silken Thread' }; bags[0][3] = { 2324, 1, 'Bleach' }
  _MONEY = 98000
  L:MerchantChanged()
  out[#out+1] = 'two at once ' .. Count(4291) .. '+' .. Count(2324)
  C_Container, GetMoney = realC, realMoney
  L.MerchantClosed()
  _GLED = table.concat(out, ' | ')
""")
print("0.54 vendor buys in ledger:", lua.eval("_GLED"))
check(lua, "0.54 vendor buys")
lua.execute("""
  local P = CueTheCashier.Posted
  local API = CueTheCashier.API
  local out = {}
  -- two posts of the same item, different counts and prices
  local a = P.Add(2318, 10, 50, 1)
  local b = P.Add(2318, 5, 60, 2)
  local c = P.Add(4306, 1, 900, 1)
  out[#out+1] = 'open ' .. #P.Open()
  -- a sale mail for 5 at 60 each closes the second one, not the oldest
  local e = API.PostedSold(2318, 'Light Leather', 5, 300, 15)
  out[#out+1] = 'sold #' .. tostring(e and e.id == b) .. ' money ' .. tostring(e and e.money)
  -- part of the 10-stack sold (commodity): the rest stays out
  e = API.PostedSold(2318, 'Light Leather', 4, 200, 10)
  out[#out+1] = 'part sold, left ' .. tostring(CueTheCashierDB.posted[CueTheCashier:GetAuctionKey()].list[a].qty)
  -- expired mail by name only
  e = API.PostedReturned(nil, P.Open()[2].name, 1, 'expired')
  out[#out+1] = 'expired ' .. tostring(e and e.state)
  -- a sale with no post of ours: nothing closed, no error
  out[#out+1] = 'unknown sale ' .. tostring(API.PostedSold(9999, 'Nothing', 1, 10, 0))
  -- old entries: past their time + 31 days with no mail -> lost
  P.Open()[1].t = time() - 40 * 86400
  P.Tidy()
  local st = P.Stats(30)
  out[#out+1] = ('stats sold %d expired %d lost %d open %d'):format(st.sold, st.expired, st.lost, #P.Open())
  CueTheCashier.RunCommand('posted', '')
  _GPOST = table.concat(out, ' | ')
""")
print("0.54 posted auctions:", lua.eval("_GPOST"))
check(lua, "0.54 posted auctions")
lua.execute("""
  local ns = _MOCK.addons.CueTheCashier_Crafting.ns
  local out = {}
  local me, myKey = ns.Char()
  local server = CueTheCashier.API.GetServerKey()
  -- a leatherworking recipe with reagents that the main knows
  local rid
  for id in pairs(me.known) do local r = ns.db.recipes[id]; if r and r.skill == 165 and r.out and #r.reagents > 0 then rid = id break end end
  local r = ns.db.recipes[rid]
  local savedProfs, savedKnown, savedQueue = me.profs, {}, me.queue
  for k, v in pairs(me.known) do savedKnown[k] = v end
  -- the main drops Leatherworking: its recipes are set aside, not deleted
  local profs = {}
  for k, v in pairs(me.profs) do if k ~= 165 then profs[k] = v end end
  profs[1] = profs[1] or { name = 'Other' }
  me.profs = profs
  local found = {}
  for k in pairs(profs) do found[k] = true end
  local moved = ns.Professions.ParkDropped(me, found)
  out[#out+1] = 'parked ' .. tostring(moved > 0) .. ', known now ' .. tostring(me.known[rid]) .. ', kept ' .. tostring(me.parked[165] and me.parked[165][rid])
  -- an alt with Leatherworking that knows it, and one of the reagents
  local altKey = 'Crafty - ' .. server
  local p1 = r.reagents[1]
  ns.db.chars[altKey] = { profs = { [165] = { name = 'Leatherworking', rank = 150 } }, known = { [rid] = true },
    inv = { bags = { [p1.id] = 1 }, bank = {}, mail = {} } }
  ns.Recipes.BuildIndex(); ns.Costs.Changed()
  local real = CueTheCashier.API.GetPrice
  CueTheCashier.API.GetPrice = function(id, key)
    if id == r.out and key == 'auction.market' then return 1000000 end
    if key == 'auction.market' then return 10 end
  end
  ns.Costs.Changed()
  ns.CraftList.Build()
  local task = ns.AltCraft.Tasks()[1]
  out[#out+1] = 'task for ' .. tostring(task and task.crafterName) .. ' auto ' .. tostring(task and task.auto) .. ' recipe ok ' .. tostring(task and task.recipe == rid) .. ', planned elsewhere ' .. tostring(ns.CraftList.Elsewhere()[r.out] ~= nil)
  local sum = ns.CraftList.Summary()
  local e
  for _, e2 in ipairs(sum.reagents) do if e2.id == p1.id then e = e2 end end
  out[#out+1] = ('reagent 1: need %s, alt keeps %s, for alt %s, task keeps %s, to mail %s'):format(tostring(e and e.need), tostring(e and e.reserved and e.reserved.Crafty), tostring(e and e.forAlt and e.forAlt.Crafty), tostring(task.keep[p1.id]), tostring(task.mail[p1.id]))
  -- Queue... again: an unstarted task is replaced, not doubled
  ns.CraftList.Build()
  out[#out+1] = 'tasks after second Queue ' .. #ns.AltCraft.Tasks()
  task = ns.AltCraft.Tasks()[1]
  -- at the mailbox: Mail to Crafty fills a mail
  MailFrame = MailFrame or _MOCK.NewWidget('Frame', 'MailFrame'); MailFrame:Show()
  SendMailFrame = SendMailFrame or _MOCK.NewWidget('Frame', 'SendMailFrame'); SendMailFrame:Show()
  SendMailNameEditBox = SendMailNameEditBox or _MOCK.NewWidget('EditBox', 'SendMailNameEditBox')
  CueTheCashier.MailTo.FullName = function(n) return n .. ' Lastname' end
  local bag = {}
  -- stacks of exactly what the task mails (splitting is tested further down)
  for i, part in ipairs(r.reagents) do bag[i] = { itemID = part.id, stackCount = (task.mail[part.id] or 0) > 0 and task.mail[part.id] or 50 } end
  local realC, realCount = C_Container, CueTheCashier.ItemCount
  local att = {}
  C_Container = { GetContainerNumSlots = function(b) return b == 0 and #bag or 0 end,
    GetContainerItemInfo = function(b, s) return b == 0 and bag[s] or nil end,
    PickupContainerItem = function(b, s) _CURX = bag[s] end,
    SplitContainerItem = function(b, s, n) _CURX = { itemID = bag[s].itemID, stackCount = n } end }
  CueTheCashier.ItemCount = function(id) for _, b in ipairs(bag) do if b.itemID == id then return b.stackCount end end return 0 end
  ClickSendMailItemButton = function(i) att[#att+1] = { _CURX.itemID, _CURX.stackCount } end
  ClearSendMail = function() att = {} end
  GetSendMailItem = function(i) local a = att[i]; if a then return 'x', a[1], 0, a[2] end end
  ns.TaskList.Show()
  local function TL()
    ns.TaskList.Refresh()
    local tl = {}
    for _, row in ipairs(CueTheCashierTaskListFrame.rows) do if row:IsShown() and row.line then tl[#tl+1] = (row.line.header or row.line.left or '') .. (row.line.right and ('=' .. row.line.right) or '') end end
    return table.concat(tl, '/'):gsub('|c%x%x%x%x%x%x%x%x', ''):gsub('|r', '')
  end
  local view = TL()
  out[#out+1] = 'mail part: ' .. tostring(view:match('Mail: Mainchar to Crafty[^/]*/[^/]*')) .. ', old section gone ' .. tostring(view:find('Crafted by other') == nil)
  out[#out+1] = 'main task list: block ' .. tostring(view:match('Leatherworking: [^/=]*')) .. ', no extra section ' .. tostring(view:find('Crafts on your characters') == nil) .. ', mail ' .. tostring(view:find('Mail: Mainchar to Crafty') ~= nil)
  ns.AltCraft.MailTo('Crafty')
  local parts = {}
  for _, a in ipairs(att) do parts[#parts+1] = a[1] .. 'x' .. a[2] end
  out[#out+1] = 'to ' .. tostring(SendMailNameEditBox:GetText()) .. ': ' .. table.concat(parts, '+')
  -- bags were full: the first mail only takes the first reagent
  local second = {}
  for k = #att, 2, -1 do table.insert(second, 1, table.remove(att, k)) end
  ns.AltCraft.Sending('Crafty Lastname'); ns.AltCraft.MailSent()
  out[#out+1] = 'after 1st mail: sent ' .. tostring(task.sent[p1.id]) .. ', left to send ' .. ns.AltCraft.SendLeft(task) .. ', still listed ' .. #ns.AltCraft.Tasks() .. ', stage ' .. select(2, ns.AltCraft.Stage(task, ns.AltCraft.Progress()[task.id]))
  att = second
  if #att > 0 then ns.AltCraft.Sending('Crafty Lastname'); ns.AltCraft.MailSent() end
  out[#out+1] = 'after 2nd mail: left to send ' .. ns.AltCraft.SendLeft(task) .. ', stage ' .. select(2, ns.AltCraft.Stage(task)) .. ', alt incoming ' .. tostring(ns.db.chars[altKey].inv.incoming[p1.id])
  -- a mail to someone else doesn't count
  att = { { p1.id, 5 } }
  ns.AltCraft.Sending('Stranger'); ns.AltCraft.MailSent()
  out[#out+1] = 'stranger mail counted ' .. tostring(task.sent[p1.id])
  -- old 0.55.0 orders become tasks
  ns.db.altOrders = { [altKey] = { { recipe = rid, count = 2, item = r.out, from = 'Mainchar', t = 1 } } }
  ns.AltCraft.Migrate()
  out[#out+1] = 'migrated: tasks ' .. #ns.AltCraft.Tasks() .. ', old orders gone ' .. tostring(ns.db.altOrders == nil)
  for _, t in ipairs(ns.AltCraft.Tasks()) do if t ~= task then ns.AltCraft.Remove(t.id) end end
  -- log in on the alt: the same task is on its list, as a craft
  local realUnit = UnitName
  UnitName = function(u) if u == 'player' then return 'Crafty' end return realUnit(u) end
  local s2 = ns.CraftList.Summary()
  local craft
  for _, c in ipairs(s2.crafts) do if c.id == rid then craft = c end end
  out[#out+1] = 'alt craft row ' .. tostring(craft and craft.count) .. ' task ' .. tostring(craft and craft.tasks and #craft.tasks)
  view = TL()
  out[#out+1] = 'alt task list: ' .. tostring(view:match('Leatherworking: [^/=]*')) .. ' / ' .. tostring(view:match('1 x Handstitched[^/]*'))
  ns.CraftList.SpellDone(rid)
  out[#out+1] = 'made ' .. task.made .. ', stage ' .. select(2, ns.AltCraft.Stage(task))
  -- mail back to the main
  bag[#bag+1] = { itemID = r.out, stackCount = task.perCraft }
  view = TL()
  out[#out+1] = 'alt list has Mail back: ' .. tostring(view:find('Mail: Crafty to Mainchar') ~= nil)
  ns.AltCraft.MailBack('Mainchar')
  ns.AltCraft.Sending('Mainchar Lastname'); ns.AltCraft.MailSent()
  out[#out+1] = 'task done and gone ' .. tostring(#ns.AltCraft.Tasks() == 0)
  CueTheCashier.ItemCount = realCount
  UnitName = realUnit
  -- 0.57.0: a reagent the crafter makes itself: its own reagents are mailed
  local A2, B2, X2
  for id, ra in pairs(ns.db.recipes) do
    if ra.skill == 165 and ra.out and ra.reagents then
      for _, g in ipairs(ra.reagents) do
        local makers = ns.Recipes.ForOutput(g.id, false)
        for _, b in ipairs(makers) do
          local rb = ns.db.recipes[b]
          if rb and rb.skill == 165 and rb.reagents and #rb.reagents > 0 and b ~= id then A2, B2, X2 = id, b, g.id end
        end
        if A2 then break end
      end
    end
    if A2 then break end
  end
  if A2 then
    ns.db.chars[altKey].known = { [A2] = true, [B2] = true }
    ns.db.chars[altKey].inv = { bags = {}, bank = {}, mail = {} }
    for _, g in ipairs(ns.db.recipes[B2].reagents) do me.known[B2] = true end
    ns.Recipes.BuildIndex()
    CueTheCashier.API.GetPrice = function(id, key)
      if key ~= 'auction.market' then return nil end
      if id == ns.db.recipes[A2].out then return 10000000 end
      if id == X2 then return 900000 end
      return 10
    end
    ns.Costs.Changed()
    local t2 = ns.AltCraft.Add({ recipe = A2, count = 3, crafter = altKey })
    local mailsX = t2.mail[X2] ~= nil
    local bparts = {}
    for _, g in ipairs(ns.db.recipes[B2].reagents) do bparts[#bparts+1] = tostring(t2.mail[g.id]) end
    out[#out+1] = ('intermediate %s: mailed %s, makes %s, its reagents to mail %s'):format(ns.Costs.ItemName(X2), tostring(mailsX), tostring(t2.makes[X2]), table.concat(bparts, ','))
    -- an old 0.56.0 task that asked for the intermediate is planned again
    t2.plan = nil; t2.mail = { [X2] = 5 }; t2.sent = {}; t2.makes = nil
    ns.AltCraft.Migrate()
    out[#out+1] = 'old task re-planned: asks intermediate ' .. tostring(t2.mail[X2] ~= nil) .. ', plan ' .. tostring(t2.plan)
    -- a bank character holds the raw reagents: "Mail: Banky to Crafty"
    local bankKey = 'Banky - ' .. server
    local binv = { bags = {}, bank = {}, mail = {} }
    for id2, n2 in pairs(t2.mail) do binv.bags[id2] = n2 end
    ns.db.chars[bankKey] = { profs = {}, known = {}, inv = binv }
    local realIC = CueTheCashier.ItemCount
    CueTheCashier.ItemCount = function() return 0 end
    local L2 = {}
    ns.AltCraft.Lines(L2, function(h, r2) L2[#L2+1] = { header = h, right = r2 } end, nil, function(id) return ns.Costs.ItemName(id) end)
    local hs = {}
    for _, l in ipairs(L2) do if l.header then hs[#hs+1] = l.header end end
    out[#out+1] = 'holder parts: ' .. table.concat(hs, ', ')
    CueTheCashier.ItemCount = realIC
    ns.db.chars[bankKey] = nil
    -- on the alt: the intermediate is a craft first, its reagents on their way (not bought)
    UnitName = function(u) if u == 'player' then return 'Crafty' end return realUnit(u) end
    local s3 = ns.CraftList.Summary()
    local first, buyB = false, 0
    for _, c in ipairs(s3.crafts) do if c.id == B2 then first = c.forReagent end end
    for _, e in ipairs(s3.reagents) do
      for _, g in ipairs(ns.db.recipes[B2].reagents) do if e.id == g.id then buyB = buyB + e.buy end end
    end
    out[#out+1] = 'alt crafts it first ' .. tostring(first) .. ', buys its reagents ' .. buyB
    UnitName = realUnit
    -- 0.57.0: the alt queued crafts itself: their reagents are on this character's lists too
    ns.AltCraft.Remove(t2.id)
    ns.db.chars[altKey].inv = { bags = {}, bank = {}, mail = {} }
    ns.db.chars[altKey].queue = { [A2] = 2 }
    local s5 = ns.CraftList.Summary()
    local forAlt = 0
    for _, e in ipairs(s5.reagents) do forAlt = forAlt + ((e.forAlt or {}).Crafty or 0) end
    local L5 = {}
    ns.AltCraft.Lines(L5, function(h) L5[#L5+1] = { header = h } end, nil, function(id) return tostring(id) end)
    local h5 = {}
    for _, l in ipairs(L5) do if l.header then h5[#h5+1] = l.header end end
    out[#out+1] = 'alt own queue seen here: reagents for Crafty ' .. forAlt .. ', parts ' .. table.concat(h5, ', ')
    -- a mail to the alt counts in its mailbox, so the need drops
    local q5 = ns.AltCraft.QueueTasks()[1]
    local id5, n5 = next(q5.mail)
    ns.AltCraft.Counted({ to = 'crafty', items = { [id5] = n5 } })
    local q6 = ns.AltCraft.QueueTasks()[1]
    out[#out+1] = 'after mailing ' .. n5 .. ': still to mail of it ' .. tostring(q6 and q6.mail[id5])
    t2 = ns.AltCraft.Add({ recipe = A2, count = 1, crafter = altKey })
    -- 0.58.0: the supply check asks about shared tasks too
    local realSupply, realChoose = CueTheCashier.API.GetAuctionSupply, CueTheCashier.Choose
    CueTheCashier.API.GetAuctionSupply = function() return 0, true end
    local asked
    CueTheCashier.Choose = function(text, answers) asked = { text = text, answers = answers } end
    local t7 = ns.AltCraft.Add({ recipe = A2, count = 2, crafter = altKey })
    ns.CraftList.CheckSupplyAll()
    out[#out+1] = 'supply asks for task: ' .. tostring(asked ~= nil and asked.text:find('on Crafty') ~= nil) .. ', held count ' .. tostring(t7.count) .. ', waiting ' .. ns.CraftList.WaitingCount()
    if asked then asked.answers[3][2]() end
    out[#out+1] = 'All: count ' .. t7.count .. ', accepted ' .. tostring(t7.accepted)
    asked = nil
    ns.AltCraft.SetCount(t7, 2); t7.accepted = nil
    ns.CraftList.CheckSupplyAll()
    if asked then asked.answers[1][2]() end
    out[#out+1] = 'None: task gone ' .. tostring(ns.db.tasks.list[t7.id] == nil)
    CueTheCashier.API.GetAuctionSupply, CueTheCashier.Choose = realSupply, realChoose
    -- 0.57.0: Clear empties the shared list, also a started task and other characters' crafts
    t2.sent = { [next(t2.mail)] = 1 }
    ns.db.chars[altKey].queue = { [A2] = 2 }
    ns.CraftList.Clear()
    out[#out+1] = 'after Clear: tasks ' .. #ns.AltCraft.Tasks() .. ', alt queue empty ' .. tostring(next(ns.db.chars[altKey].queue) == nil)
  else
    out[#out+1] = 'no intermediate recipe in test data'
  end
  -- 0.57.0/0.58.0: parts of stacks are split into free slots one at a time
  -- (the game puts a split part on the cursor a moment later), then only
  -- exact stacks go in the mail.
  local slots = { { itemID = 2320, stackCount = 20 }, { itemID = 2318, stackCount = 20 }, { itemID = 2589, stackCount = 5 }, false, false, false }
  local cursor, att2, errors = nil, {}, 0
  C_Container = { GetContainerNumSlots = function(b) return b == 0 and #slots or 0 end,
    GetContainerItemInfo = function(b, s) return b == 0 and slots[s] or nil end,
    PickupContainerItem = function(b, s)
      if cursor and not slots[s] then slots[s] = cursor; cursor = nil
      elseif cursor and slots[s] then local x = slots[s]; slots[s] = cursor; cursor = x
      elseif not slots[s] then errors = errors + 1
      else cursor = slots[s]; slots[s] = false end
    end,
    SplitContainerItem = function(b, s, n)
      slots[s].stackCount = slots[s].stackCount - n
      local id = slots[s].itemID
      C_Timer.After(0.1, function() cursor = { itemID = id, stackCount = n } end)
    end }
  local realGCI, realClear = GetCursorInfo, ClearCursor
  GetCursorInfo = function() return cursor and 'item' or nil end
  ClearCursor = function()
    if cursor then for i, x in ipairs(slots) do if x and x.itemID == cursor.itemID then x.stackCount = x.stackCount + cursor.stackCount; cursor = nil; return end end end
    cursor = nil
  end
  ClickSendMailItemButton = function(i, clear)
    if clear then table.remove(att2, i) return end
    att2[#att2+1] = cursor; cursor = nil
  end
  ClearSendMail = function() att2 = {} end
  GetSendMailItem = function(i) local a = att2[i]; if a then return 'x', a.itemID, 0, a.stackCount end end
  local t4 = { id = 999, recipe = rid, item = r.out, count = 1, made = 0, perCraft = 1, crafter = altKey, crafterName = 'Crafty',
    owner = myKey, ownerName = 'Mainchar', t = 0, keep = {}, mail = { [2320] = 9, [2318] = 1, [2589] = 5 }, sent = {}, makes = {}, back = 0, plan = 2 }
  ns.db.tasks.list[999] = t4
  CueTheCashier.ItemCount = function(id) local n = 0 for _, x in ipairs(slots) do if x and x.itemID == id then n = n + x.stackCount end end return n end
  ns.AltCraft.MailTo('Crafty')
  _MOCK.RunTimers(40)
  local parts = {}
  table.sort(att2, function(x, y) return x.itemID < y.itemID end)
  for _, a in ipairs(att2) do parts[#parts+1] = a.itemID .. 'x' .. a.stackCount end
  out[#out+1] = 'split fill: ' .. table.concat(parts, '+') .. ', left in bags ' .. slots[1].stackCount .. '/' .. slots[2].stackCount .. ', errors ' .. errors
  -- too many attached -> taken out again
  att2 = { { itemID = 2320, stackCount = 20 } }
  local okV = ns.AltCraft.Verify({ [2320] = 9 })
  out[#out+1] = 'verify 20 for 9: ' .. tostring(okV) .. ', still attached ' .. #att2
  -- full bags, a loose 1 next to a stack of 20: the loose one goes, no split
  slots = { { itemID = 2318, stackCount = 20 }, { itemID = 2318, stackCount = 1 }, { itemID = 2320, stackCount = 20 }, { itemID = 2320, stackCount = 3 }, { itemID = 2320, stackCount = 4 } }
  att2, errors = {}, 0
  t4.mail = { [2318] = 1, [2320] = 6 }; t4.sent = {}
  ns.AltCraft.MailTo('Crafty')
  _MOCK.RunTimers(40)
  parts = {}
  table.sort(att2, function(x, y) return x.itemID < y.itemID or (x.itemID == y.itemID and x.stackCount < y.stackCount) end)
  for _, a in ipairs(att2) do parts[#parts+1] = a.itemID .. 'x' .. a.stackCount end
  out[#out+1] = 'full bags: ' .. table.concat(parts, '+')
  GetCursorInfo, ClearCursor = realGCI, realClear
  ns.db.tasks.list[999] = nil
  CueTheCashier.ItemCount = realCount
  UnitName = realUnit
  -- restore
  C_Container = realC
  CueTheCashier.API.GetPrice = real
  ns.db.chars[altKey] = nil
  ns.db.altOrders = nil
  ns.db.tasks = nil
  me.profs = savedProfs
  me.known = savedKnown
  me.parked = nil
  me.queue = savedQueue
  wipe(ns.CraftList.Elsewhere())
  ns.Recipes.BuildIndex(); ns.Costs.Changed()
  CueTheCashierTaskListFrame:Hide()
  MailFrame:Hide(); SendMailFrame:Hide()
  _GALT = table.concat(out, ' | ')
""")
print("0.58 shared craft tasks:", lua.eval("_GALT"))
check(lua, "0.58 shared craft tasks")
lua.execute("""
  local ns = _MOCK.addons.CueTheCashier_Crafting.ns
  local API = CueTheCashier.API
  local out = {}
  local me = ns.Char()
  local savedQueue = me.queue
  me.queue = {}
  -- a profitable recipe this character knows, nothing of it in stock
  local rid
  for id in pairs(me.known) do local r = ns.db.recipes[id]; if r and r.out and #r.reagents > 0 then rid = id break end end
  local r = ns.db.recipes[rid]
  local real, realOp, realWhere, realSale = API.GetPrice, API.GetItemOperation, ns.Inventory.Where, CueTheCashier.Data.GetSaleStats
  API.GetPrice = function(id, key)
    if id == r.out and (key == 'auction.market' or key == 'auction.min') then return 1000000 end
    if key == 'auction.market' then return 10 end
  end
  ns.Inventory.Where = function() return { total = 0, bags = 0, mail = 0, bank = 0, alts = {} } end
  ns.Costs.Changed()
  ns.CraftList.Build()
  out[#out+1] = 'queued before ' .. tostring(me.queue[rid])
  -- the guide lists it; one expired auction and no sale: left out
  local g = ns.GuideCraft.Rate(rid)
  CueTheCashier.Data.GetSaleStats = function(self, id) if id == r.out then return { sold = 0, expired = 1 } end end
  local g2, why2 = ns.GuideCraft.Rate(rid)
  CueTheCashier.Data.GetSaleStats = function(self, id) if id == r.out then return { sold = 3, expired = 1, rate = 0.75 } end end
  local g3 = ns.GuideCraft.Rate(rid)
  CueTheCashier.Data.GetSaleStats = realSale
  out[#out+1] = ('guide %s, mostly expired %s (%s), sells ok %s'):format(tostring(g ~= nil), tostring(g2 ~= nil), tostring(why2), tostring(g3 ~= nil))
  -- Most to craft at once 0 = never
  API.GetItemOperation = function(id, kind)
    if id == r.out and kind == 'craft' then return 'Never', { maxCraft = 0, keepInStock = 5, minProfit = '0' } end
    return realOp(id, kind)
  end
  local n0, why0 = ns.Restock.FromOperation(r.out, ns.Costs.Recipe(rid), 'Never', { maxCraft = 0 })
  ns.CraftList.Build()
  out[#out+1] = 'op 0: queued ' .. tostring(me.queue[rid]) .. ', why ' .. tostring(why0) .. ', guide ' .. tostring((select(2, ns.GuideCraft.Rate(rid))))
  API.GetItemOperation = realOp
  -- blocked
  ns.CraftList.Build()
  out[#out+1] = 'unblocked again: queued ' .. tostring(me.queue[rid])
  ns.Blocked.Command('block', ns.Costs.ItemName(r.out))
  out[#out+1] = 'block by name: blocked ' .. tostring(ns.Blocked.Is(r.out)) .. ', taken off ' .. tostring(me.queue[rid] == nil)
  ns.CraftList.Build()
  out[#out+1] = 'blocked: queued ' .. tostring(me.queue[rid]) .. ', guide ' .. tostring((select(2, ns.GuideCraft.Rate(rid))))
  ns.CraftList.Add(rid, 1)
  out[#out+1] = 'by hand ' .. tostring(me.queue[rid])
  ns.Blocked.Command('unblock', 'item:' .. r.out .. ':0')
  out[#out+1] = 'unblocked ' .. tostring(not ns.Blocked.Is(r.out))
  -- Ctrl+right-click on a Task List craft row blocks it
  me.queue = { [rid] = 2 }
  local realCtrl = IsControlKeyDown
  IsControlKeyDown = function() return true end
  ns.TaskList.Show()
  local hit
  ns.TaskList.Refresh()
  for _, row in ipairs(CueTheCashierTaskListFrame.rows) do
    local l = row:IsShown() and row.line
    if l and l.left and l.left:find(r.name, 1, true) and l.onClick then hit = l end
  end
  if hit then hit.onClick('RightButton') end
  IsControlKeyDown = realCtrl
  out[#out+1] = 'ctrl+right-click: blocked ' .. tostring(ns.Blocked.Is(r.out)) .. ', queue ' .. tostring(me.queue[rid])
  ns.Blocked.Unblock(r.out)
  CueTheCashierTaskListFrame:Hide()
  API.GetPrice, ns.Inventory.Where = real, realWhere
  me.queue = savedQueue
  ns.db.blocked = nil
  ns.Costs.Changed()
  -- Ctrl+click buy above max: the Shopping tab lifts the limit for that buy only
  local ST = _MOCK.addons.CueTheCashier_Auctioning and _MOCK.addons.CueTheCashier_Auctioning.ns.ShoppingTab
  if ST then
    local row = { limit = 100, ref = 101 }
    ST:StartAnyPrice(row)
    local up = row.limit > 1e9
    ST:EndAnyPrice(row)
    out[#out+1] = 'any price: lifted ' .. tostring(up) .. ', back ' .. row.limit .. '/' .. row.ref
  end
  _GNEVER = table.concat(out, ' | ')
""")
print("0.58 never craft:", lua.eval("_GNEVER"))
check(lua, "0.58 never craft")
lua.execute("""
  local ns = _MOCK.addons.CueTheCashier_Crafting.ns
  local API = CueTheCashier.API
  local out = {}
  local me = ns.Char()
  local savedQueue = me.queue
  -- a known recipe A with a reagent X that a known recipe B makes
  local A, B, X
  for id in pairs(me.known) do
    local ra = ns.db.recipes[id]
    for _, g in ipairs(ra and ra.reagents or {}) do
      for _, b in ipairs(ns.Recipes.ForOutput(g.id, false)) do
        if me.known[b] and b ~= id then A, B, X = id, b, g.id end
      end
      if A then break end
    end
    if A then break end
  end
  if A then
    local real, realWhere = API.GetPrice, ns.Inventory.Where
    API.GetPrice = function(id, key)
      if key ~= 'auction.market' then return nil end
      if id == ns.db.recipes[A].out then return 10000000 end
      if id == X then return 9000000 end
      return 10
    end
    ns.Inventory.Where = function() return { total = 0, bags = 0, mail = 0, bank = 0, alts = {} } end
    ns.Costs.Changed()
    me.queue = { [A] = 2, [B] = 1 }
    local s = ns.CraftList.Summary()
    local cb, ca
    for _, c in ipairs(s.crafts) do if c.id == B then cb = c end if c.id == A then ca = c end end
    local per = 0
    for _, g in ipairs(ns.db.recipes[A].reagents) do if g.id == X then per = g.qty end end
    local made = ns.Costs.Recipe(B).made or 1
    local want = 1 + math.ceil(2 * per / made)
    local first = 0
    for i, c in ipairs(s.crafts) do if c == cb then first = i end end
    local ia = 0
    for i, c in ipairs(s.crafts) do if c == ca then ia = i end end
    out[#out+1] = ('sell+use row: count %s (want %d), forUse %s, before user %s'):format(tostring(cb and cb.count), want, tostring(cb and cb.forUse), tostring(first < ia))
    ns.CraftList.SpellDone(B)
    out[#out+1] = 'after one craft: queue to sell ' .. tostring(me.queue[B])
    API.GetPrice, ns.Inventory.Where = real, realWhere
    ns.Costs.Changed()
  else
    out[#out+1] = 'no chain in test data'
  end
  me.queue = savedQueue
  _GMIX = table.concat(out, ' | ')
""")
print("0.58 sell and use:", lua.eval("_GMIX"))
check(lua, "0.58 sell and use")
lua.execute("""
  local ns = _MOCK.addons.CueTheCashier_Crafting.ns
  local out = {}
  GameMenuFrame = GameMenuFrame or _MOCK.NewWidget('Frame', 'GameMenuFrame')
  local realHide = HideUIPanel
  HideUIPanel = function(f) f:Hide() end
  local tl = (ns.TaskList.Show() or true) and CueTheCashierTaskListFrame
  -- 1) bags were open: Blizzard closed them, no menu -> Task List stays
  GameMenuFrame:Hide()
  CueTheCashier.OnEscape()
  out[#out+1] = 'other window open: list stays ' .. tostring(tl:IsShown())
  -- 2) one of our windows open: it closes, list stays, no menu
  local g = CueTheCashierControlCenter
  if CueTheCashier.ControlCenter and CueTheCashier.ControlCenter.Show then CueTheCashier.ControlCenter.Show() end
  g = CueTheCashierControlCenter
  GameMenuFrame:Show()
  CueTheCashier.OnEscape()
  out[#out+1] = 'our window open: closed ' .. tostring(g and not g:IsShown()) .. ', list stays ' .. tostring(tl:IsShown()) .. ', menu ' .. tostring(GameMenuFrame:IsShown())
  -- 3) alone: menu came up -> list closes, menu put away
  GameMenuFrame:Show()
  CueTheCashier.OnEscape()
  out[#out+1] = 'alone: list closed ' .. tostring(not tl:IsShown()) .. ', menu ' .. tostring(GameMenuFrame:IsShown())
  -- 4) nothing of ours open: menu stays (normal Escape)
  GameMenuFrame:Show()
  CueTheCashier.OnEscape()
  out[#out+1] = 'nothing open: menu ' .. tostring(GameMenuFrame:IsShown())
  GameMenuFrame:Hide()
  HideUIPanel = realHide
  _GESC = table.concat(out, ' | ')
""")
print("0.59 escape:", lua.eval("_GESC"))
check(lua, "0.59 escape")
lua.execute("""
  local ns = _MOCK.addons.CueTheCashier_Crafting.ns
  local API = CueTheCashier.API
  local out = {}
  local me = ns.Char()
  local savedQueue = me.queue
  local rid
  for id in pairs(me.known) do local r = ns.db.recipes[id]; if r and r.out and #r.reagents > 0 then rid = id break end end
  local r = ns.db.recipes[rid]
  local x = r.reagents[1].id
  local real, realWhere = API.GetPrice, ns.Inventory.Where
  API.GetPrice = function(id, key) if key == 'auction.market' then return id == r.out and 1000000 or 100 end end
  local have = 3
  ns.Inventory.Where = function(id) local n = id == x and have or 0 return { total = n, bags = n, mail = 0, bank = 0, alts = {} } end
  ns.Costs.Changed()
  me.queue = { [rid] = 10 }
  local function Row(id, list)
    for _, e in ipairs(list) do if e.id == id then return e end end
  end
  local s1 = ns.CraftList.Summary()
  local e1 = Row(x, s1.reagents)
  out[#out+1] = 'before: buy ' .. tostring(e1 and e1.buy)
  -- Shift+click the AH row in the Task List
  ns.TaskList.Show()
  local realShift = IsShiftKeyDown
  IsShiftKeyDown = function() return true end
  local hit
  for _, row in ipairs(CueTheCashierTaskListFrame.rows) do
    local l = row:IsShown() and row.line
    if l and l.itemID == x and l.onClick and l.left and l.left:find('x ') and not hit then hit = l end
  end
  if hit then hit.onClick('LeftButton') end
  IsShiftKeyDown = realShift
  local f = ns.FarmList.Get(x)
  out[#out+1] = 'shift-click: on farm list ' .. tostring(f ~= nil) .. ', goal ' .. tostring(f and f.goal) .. ' (have 3 + buy ' .. tostring(e1 and e1.buy) .. ')'
  local s2 = ns.CraftList.Summary()
  local e2 = Row(x, s2.reagents)
  local sec = ns.TaskList.Sections(s2)
  out[#out+1] = 'after: buy ' .. tostring(e2.buy) .. ', farm ' .. tostring(e2.farm) .. ', farming rows ' .. #sec.farm .. ', ah rows with it ' .. tostring(Row(x, sec.auction) ~= nil)
  -- loot learning
  GetNumLootItems = function() return 2 end
  GetLootSlotLink = function(i) return i == 1 and ('|Hitem:' .. x .. ':|h[x]|h') or '|Hitem:99999:|h[y]|h' end
  GetLootSlotInfo = function(i) return 'tex', 'x', 4 end
  GetLootSourceInfo = function(i) return 'Creature-0-1-2-3-3100-00001', 4 end
  UnitGUID = function(u) if u == 'target' then return 'Creature-0-1-2-3-3100-00001' end end
  local realUN, realUL = UnitName, UnitLevel
  UnitName = function(u) if u == 'target' then return 'Mountain Lion' end return realUN(u) end
  UnitLevel = function(u) return 12 end
  GetZoneText = function() return 'Some Hills' end
  local realSpell = C_Spell
  C_Spell = { GetSpellName = function(id) return id == 8613 and 'Skinning' or 'Other' end }
  ns.FarmList.SpellCast(8613)
  _MOCK.FireEvent('LOOT_READY')
  UnitName, UnitLevel, C_Spell = realUN, realUL, realSpell
  local p = ns.FarmList.Places(x)[1]
  out[#out+1] = 'learned: ' .. tostring(p and (p.zone .. ' / ' .. p.what .. ' / ' .. p.n .. ' / ' .. tostring(p.lo))) .. ', other item kept ' .. tostring(ns.db.farmFinds[99999] ~= nil)
  local wl = ns.FarmList.WhereLines(x)
  out[#out+1] = 'where: ' .. (type(wl[1]) == 'table' and wl[1][1] .. ' = ' .. wl[1][2] or tostring(wl[1]))
  -- unknown item text
  local wl2 = ns.FarmList.WhereLines(424242)
  out[#out+1] = 'unknown: ' .. tostring(wl2[#wl2]):sub(1, 40)
  -- window, goal clicks, done
  ns.FarmList.Show()
  local lines = ns.FarmList.Lines()
  out[#out+1] = 'farm window: ' .. tostring(lines[1].left)
  IsShiftKeyDown = function() return true end
  lines[1].onClick('LeftButton')
  IsShiftKeyDown = realShift
  out[#out+1] = 'goal +5: ' .. ns.FarmList.Get(x).goal
  have = 100
  ns.FarmList.Refresh()
  lines = ns.FarmList.Lines()
  out[#out+1] = 'done row: ' .. tostring(lines[1].right):gsub('|c%x%x%x%x%x%x%x%x', ''):gsub('|r', '')
  -- command add by name, and remove via ctrl+right-click
  ns.FarmList.Command('add ' .. ns.Costs.ItemName(x) .. ' 70')
  out[#out+1] = 'cmd add: goal ' .. tostring(ns.FarmList.Get(x) and ns.FarmList.Get(x).goal)
  local realCtrl = IsControlKeyDown
  IsControlKeyDown = function() return true end
  for _, l in ipairs(ns.FarmList.Lines()) do if l.itemID == x then l.onClick('RightButton') end end
  IsControlKeyDown = realCtrl
  out[#out+1] = 'removed ' .. tostring(not ns.FarmList.Has(x))
  -- a crafted item is farmed as what it is made of
  ns.db.farm = {}
  have = 0
  local realVB = API.GetVendorBuyPrice
  API.GetVendorBuyPrice = function() return nil end
  local A, B, X2
  for id in pairs(me.known) do
    local ra = ns.db.recipes[id]
    for _, g in ipairs(ra and ra.reagents or {}) do
      for _, b in ipairs(ns.Recipes.ForOutput(g.id, false)) do
        if me.known[b] and b ~= id then A, B, X2 = id, b, g.id end
      end
      if A then break end
    end
    if A then break end
  end
  if B then
    ns.FarmList.Add(X2, 6)
    local parts = {}
    for id, e in pairs(ns.db.farm) do parts[#parts+1] = ns.Costs.ItemName(id) .. '=' .. e.goal end
    table.sort(parts)
    out[#out+1] = 'crafted ' .. ns.Costs.ItemName(X2) .. ' -> ' .. table.concat(parts, ', ') .. ', itself listed ' .. tostring(ns.FarmList.Has(X2))
    -- the Task List then crafts it first instead of buying it
    me.queue = { [A] = 1 }
    local s3 = ns.CraftList.Summary()
    local first = false
    for _, c in ipairs(s3.crafts) do if c.id == B then first = true end end
    local farmRows = #ns.TaskList.Sections(s3).farm
    out[#out+1] = 'task list crafts it ' .. tostring(first) .. ', farming rows ' .. farmRows
  end
  -- Clear: everything off, not-done items are bought again
  ns.FarmList.Clear()
  local s4 = ns.CraftList.Summary()
  out[#out+1] = 'clear: list empty ' .. tostring(next(ns.db.farm) == nil) .. ', farming rows ' .. #ns.TaskList.Sections(s4).farm
  API.GetVendorBuyPrice = realVB
  CueTheCashierFarmListFrame:Hide()
  CueTheCashierTaskListFrame:Hide()
  API.GetPrice, ns.Inventory.Where = real, realWhere
  me.queue = savedQueue
  ns.db.farm, ns.db.farmFinds = nil, nil
  ns.Costs.Changed()
  _GFARM = table.concat(out, ' | ')
""")
print("0.60 farm list:", lua.eval("_GFARM"))
check(lua, "0.60 farm list")
lua.execute("""
  local ns = _MOCK.addons.CueTheCashier_Crafting.ns
  local out = {}
  local me, myKey = ns.Char()
  local server = CueTheCashier.API.GetServerKey()
  local altKey = 'Smithy - ' .. server
  local rid
  for id in pairs(me.known) do local r = ns.db.recipes[id]; if r and r.out and #r.reagents > 0 then rid = id break end end
  local r = ns.db.recipes[rid]
  ns.db.chars[altKey] = { profs = {}, known = { [rid] = true }, inv = { bags = {}, bank = {}, mail = {} } }
  ns.db.tasks = nil
  local t = ns.AltCraft.Add({ recipe = rid, count = 1, crafter = altKey })
  local id1, n1 = next(t.mail)
  -- bags empty, the reagent waits in the inbox (bought on the AH)
  local slots = { false, false, false }
  local inbox = { { { id = id1, n = n1 } } }
  MailFrame = MailFrame or _MOCK.NewWidget('Frame', 'MailFrame'); MailFrame:Show()
  SendMailFrame = SendMailFrame or _MOCK.NewWidget('Frame', 'SendMailFrame'); SendMailFrame:Hide()
  SendMailNameEditBox = SendMailNameEditBox or _MOCK.NewWidget('EditBox', 'SendMailNameEditBox')
  local tabClicked = false
  MailFrameTab2 = { Click = function() tabClicked = true; SendMailFrame:Show() end }
  GetInboxNumItems = function() return #inbox end
  GetInboxHeaderInfo = function(i) return nil, nil, nil, nil, 0, 0 end
  GetInboxItem = function(i, a) local x = inbox[i] and inbox[i][a]; if x then return 'x', x.id, 'tex', x.n end end
  TakeInboxItem = function(i, a)
    local x = table.remove(inbox[i], a)
    if #inbox[i] == 0 then table.remove(inbox, i) end
    for k = 1, #slots do if not slots[k] then slots[k] = { itemID = x.id, stackCount = x.n }; break end end
  end
  local realC, realCount = C_Container, CueTheCashier.ItemCount
  C_Container = { GetContainerNumSlots = function(b) return b == 0 and #slots or 0 end,
    GetContainerItemInfo = function(b, k) return b == 0 and slots[k] or nil end,
    PickupContainerItem = function(b, k) _CURX = slots[k] end,
    SplitContainerItem = function() end }
  CueTheCashier.ItemCount = function(id) local n = 0 for _, x in ipairs(slots) do if x and x.itemID == id then n = n + x.stackCount end end return n end
  CueTheCashier.MailTo.FullName = function(n) return n .. ' Lastname' end
  local att = {}
  ClickSendMailItemButton = function(i) att[#att+1] = _CURX end
  ClearSendMail = function() att = {} end
  GetSendMailItem = function(i) local a = att[i]; if a then return 'x', a.itemID, 0, a.stackCount end end
  -- click the row in the Task List, like a player
  ns.TaskList.Show(); ns.TaskList.Refresh()
  local clicked, inMail = false, false
  for _, row in ipairs(CueTheCashierTaskListFrame.rows) do
    local l = row:IsShown() and row.line
    if l and l.header then inMail = l.header:find('^Mail:') ~= nil end
    if l and inMail and l.itemID == id1 and l.onClick and not clicked then clicked = true; row.__scripts.OnClick(row, 'LeftButton') end
  end
  out[#out+1] = 'row clicked ' .. tostring(clicked)
  _MOCK.RunTimers(20)
  local a1 = att[1]
  out[#out+1] = ('inbox left %d, send tab %s, attached %s x%s (want %s x%s)'):format(#inbox, tostring(tabClicked), tostring(a1 and a1.itemID), tostring(a1 and a1.stackCount), tostring(id1), tostring(n1))
  -- items already in the bags, Send Mail tab open: filled at once
  att = {}
  ns.AltCraft.MailClick('Smithy')
  out[#out+1] = 'in bags, send tab open: attached at once ' .. #att
  -- crafts the alt queued itself (no shared task): the click mails for those too
  ns.db.tasks = nil
  ns.db.chars[altKey].queue = { [rid] = 1 }
  slots = { { itemID = id1, stackCount = n1 }, false, false }
  att = {}
  ns.AltCraft.MailClick('Smithy')
  out[#out+1] = 'own queue of the alt: attached ' .. #att
  ns.db.chars[altKey].queue = nil
  t = ns.AltCraft.Add({ recipe = rid, count = 1, crafter = altKey })
  -- full bags: warning, nothing taken
  slots = { { itemID = 1, stackCount = 1 } }
  inbox = { { { id = id1, n = n1 } } }
  att = {}
  ns.AltCraft.MailClick('Smithy')
  _MOCK.RunTimers(20)
  out[#out+1] = 'full bags: inbox kept ' .. #inbox .. ', attached ' .. #att
  C_Container, CueTheCashier.ItemCount = realC, realCount
  MailFrame:Hide(); SendMailFrame:Hide()
  ns.db.tasks = nil
  ns.db.chars[altKey] = nil
  _GMB = table.concat(out, ' | ')
""")
print("0.61 mail from mailbox:", lua.eval("_GMB"))
check(lua, "0.61 mail from mailbox")
# ---------- 0.67.0: craft from the mailbox, supply "All" holds a count ----------
lua.execute("""
  local ns = _MOCK.addons.CueTheCashier_Crafting.ns
  local CM = CueTheCashier
  local out = {}
  local me = ns.Char()
  local rid = 103 -- Cured Light Hide: 1 x 783 + 1 x 4289
  me.known[rid] = true
  local savedQueue = me.queue
  me.queue = { [rid] = 3 }
  local slots = { { itemID = 4289, stackCount = 5 }, false, false }
  local inbox = { { { id = 783, n = 2 } }, { { id = 783, n = 4 } }, { { id = 2318, n = 7 } } }
  MailFrame = MailFrame or _MOCK.NewWidget('Frame', 'MailFrame'); MailFrame:Show()
  local realN, realItem, realHead, realTake = GetInboxNumItems, GetInboxItem, GetInboxHeaderInfo, TakeInboxItem
  GetInboxNumItems = function() return #inbox end
  GetInboxHeaderInfo = function(i) return nil, nil, nil, nil, 0, 0 end
  GetInboxItem = function(i, a) local x = inbox[i] and inbox[i][a]; if x then return 'x', x.id, 'tex', x.n end end
  TakeInboxItem = function(i, a)
    local x = table.remove(inbox[i], a)
    if #inbox[i] == 0 then table.remove(inbox, i) end
    for k = 1, #slots do if not slots[k] then slots[k] = { itemID = x.id, stackCount = x.n }; break end end
  end
  local realC, realCount = C_Container, CM.ItemCount
  C_Container = { GetContainerNumSlots = function(b) return b == 0 and #slots or 0 end,
    GetContainerItemInfo = function(b, k) return b == 0 and slots[k] or nil end }
  CM.ItemCount = function(id) local n = 0 for _, x in ipairs(slots) do if x and x.itemID == id then n = n + x.stackCount end end return n end
  local crafted = {}
  local realCraft, realOpen = C_TradeSkillUI.CraftRecipe, ns.Professions.OpenProfession
  C_TradeSkillUI.CraftRecipe = function(id, n) crafted[#crafted+1] = id .. 'x' .. n end
  ns.Professions.OpenProfession = function() return ns.db.recipes[rid].skill end
  local items, can, from = ns.CraftList.MailCheck(rid, 3)
  out[#out+1] = ('check: %d items, can %d, from mail %s x%d'):format(#items, can, from[1].id, from[1].n)
  ns.TaskList.Show(); ns.TaskList.Refresh()
  local right
  for _, row in ipairs(CueTheCashierTaskListFrame.rows) do
    local l = row:IsShown() and row.line
    if l and l.left and tostring(l.left):find('Cured Light Hide') and l.right then right = l.right end
  end
  out[#out+1] = 'row says ' .. tostring(right)
  local c
  for _, x in ipairs(ns.CraftList.Summary().crafts) do if x.id == rid then c = x end end
  ns.CraftList.CraftFromTask(c)
  _MOCK.RunTimers(20)
  out[#out+1] = ('took: inbox left %d mails, bags 783=%d, crafted %s'):format(#inbox, CM.ItemCount(783), table.concat(crafted, ','))
  -- the next click crafts
  ns.CraftList.CraftFromTask(c)
  out[#out+1] = 'second click crafted ' .. table.concat(crafted, ',')
  -- mailbox closed: no mail check
  MailFrame:Hide()
  out[#out+1] = 'closed: ' .. tostring(ns.CraftList.MailCheck(rid, 3))
  MailFrame:Show()
  -- full bags: crafts with what is there
  slots = { { itemID = 4289, stackCount = 5 }, { itemID = 783, stackCount = 1 } }
  inbox = { { { id = 783, n = 4 } } }
  crafted = {}
  ns.CraftList.CraftFromTask(c)
  _MOCK.RunTimers(5)
  out[#out+1] = ('full bags: inbox kept %d, crafted %s'):format(#inbox, table.concat(crafted, ','))
  -- shared helper used by Inventory: takes want attachments
  slots = { false, false }
  inbox = { { { id = 2318, n = 7 } } }
  ns.Inventory.TakeFromMail(2318, 3)
  _MOCK.RunTimers(5)
  out[#out+1] = 'inventory take: bags 2318=' .. CM.ItemCount(2318)
  MailFrame:Hide()
  C_Container, CM.ItemCount = realC, realCount
  GetInboxNumItems, GetInboxItem, GetInboxHeaderInfo, TakeInboxItem = realN, realItem, realHead, realTake
  C_TradeSkillUI.CraftRecipe, ns.Professions.OpenProfession = realCraft, realOpen
  me.queue = savedQueue
  CueTheCashierTaskListFrame:Hide()
  _G67 = table.concat(out, ' | ')
""")
print("0.67 mailbox craft (want: can 3 from mail 783 x3; row 'from mail'; took 2 mails (2+4), nothing crafted; second click 103x3; closed nil; full bags crafted 103x1; inventory 7):", lua.eval("_G67"))
check(lua, "0.67 mailbox craft")
lua.execute("""
  local ns = _MOCK.addons.CueTheCashier_Crafting.ns
  local _, myKey = ns.Char()
  ns.db.tasks = nil
  local t = ns.AltCraft.Add({ recipe = 103, count = 2, crafter = myKey })
  local realRefresh = ns.CraftList.Refresh
  ns.CraftList.Refresh = function() end
  ns.CraftList.forUse = { [103] = 2 }
  ns.CraftList.SpellDone(103); ns.CraftList.SpellDone(103)
  local a = t.made or 0
  ns.CraftList.SpellDone(103)
  _G67B = ('task made after 2 for-use crafts %d, after 3rd %d'):format(a, t.made or 0)
  ns.CraftList.Refresh = realRefresh
  ns.CraftList.forUse = {}
  ns.db.tasks = nil
""")
print("0.67 for-use before task (want 0, 1):", lua.eval("_G67B"))
check(lua, "0.67 for-use before task")
# ---------- 0.68.0: row countdown, disenchant instead of vendor, vendor flip crafts ----------
lua.execute("""
  local ns = _MOCK.addons.CueTheCashier_Crafting.ns
  local CM = CueTheCashier
  local out = {}
  -- core row countdown
  local st = {}
  local C = CM.Countdown
  local a = C.RowLeft(st, 'x', 5, 10, 1)
  local b = C.RowLeft(st, 'x', 9, 12, 1)   -- 2 done, recount ignored
  local c = C.RowLeft(st, 'x', 9, 8, 1)    -- dropped: not counted
  local d = C.RowLeft(st, 'x', 9, 9, 1)    -- one more done
  local e = C.RowLeft(st, 'x', 9, 9, 2)    -- list changed: new number
  C.RowsDrawn(st); C.RowLeft(st, 'y', 1, 0, 2); C.RowsDrawn(st)
  out[#out+1] = ('countdown %d %d %d %d %d, forgotten %s'):format(a, b, c, d, e, tostring(st.rows.x == nil))
  -- craft row counts down per finished craft, not by a recount
  local me = ns.Char()
  local rid = 103
  me.known[rid] = true
  local savedQueue = me.queue
  me.queue = { [rid] = 3 }
  ns.ListChanged()
  local function RowText()
    ns.TaskList.Show(); ns.TaskList.Refresh()
    for _, row in ipairs(CueTheCashierTaskListFrame.rows) do
      local l = row:IsShown() and row.line
      if l and l.left and tostring(l.left):find('Cured Light Hide') then return tostring(l.left) end
    end
    return 'none'
  end
  local r1 = RowText()
  me.queue[rid] = 5 -- changed behind the list's back (no Queue press): ignored
  local r2 = RowText()
  me.queue[rid] = 3
  ns.CraftList.SpellDone(rid)
  local r3 = RowText()
  ns.CraftList.ChangeCount(rid, 2) -- a real change: new number
  local r4 = RowText()
  out[#out+1] = ('craft row: %s / %s / %s / %s'):format(r1, r2, r3, r4)
  me.queue = savedQueue
  CueTheCashierTaskListFrame:Hide()
  -- vendor flip crafts: Linen Bag style item 5000, vendor 25
  local realFor, realPrice, realDep = ns.Recipes.ForOutput, CM.API.GetPrice, CM.API.GetAuctionDeposit
  ns.Recipes.ForOutput = function(id, known) if id == 5000 then return { 1 } end return realFor(id, known) end
  CM.API.GetPrice = function(id, key) if id == 5000 and key == 'vendor.sell' then return 25 end return realPrice(id, key) end
  CM.API.GetAuctionDeposit = function(id, n) if id == 5000 then return 1 end return realDep(id, n) end
  local f1 = ns.VendorCrafts.Advice(5000, 30)  -- 30*0.95-1 = 27.5 < 25*1.3: flip
  local f2 = ns.VendorCrafts.Advice(5000, 60)  -- 56 >= 32.5: post
  local f3 = ns.VendorCrafts.Advice(2318, 30)  -- not a craft
  ns.db.settings.vendorFlipMargin = 0
  local f4 = ns.VendorCrafts.Advice(5000, 30)  -- 27.5 >= 25: post
  ns.db.settings.vendorFlipMargin = nil
  out[#out+1] = ('flip: %s | %s | %s | margin 0: %s'):format(f1 and f1.text or 'nil', tostring(f2), tostring(f3), tostring(f4))
  CM.ItemRecord.Decide(5000, 'price', { price = 30, n = 4 })
  out[#out+1] = 'vendor list flip ' .. tostring(CM.ItemRecord.Mine(5000).vendor_why == 'vendor flip')
  CM.ItemRecord.SetVendor(5000, { most = 0 })
  ns.Recipes.ForOutput, CM.API.GetPrice, CM.API.GetAuctionDeposit = realFor, realPrice, realDep
  -- disenchant instead of vendor: green armor 6000, DE value 80, vendor 50, enchanter alt
  local DE = CM.Disenchant
  local realFacts, realValue, realIsE, realWith = DE.ItemFacts, DE.Value, DE.IsEnchanter, ns.Crafters.WithProfession
  DE.ItemFacts = function(id) if id == 6000 then return 2, 18, 4 end return realFacts(id) end
  DE.Value = function(id) if id == 6000 then return 80, true end return realValue(id) end
  DE.IsEnchanter = function() return false end
  local alt = { key = 'Enchy Lastname - ' .. CM.API.GetServerKey(), name = 'Enchy Lastname' }
  ns.Crafters.WithProfession = function(skill) if skill == 333 then return { { c = alt, rank = 40 } } end return {} end
  CM.API.GetPrice = function(id, key) if id == 6000 and key == 'vendor.sell' then return 50 end return realPrice(id, key) end
  ns.db.deTasks = nil
  local realRepost = CM.VendorSell.RepostCheck
  CM.VendorSell.RepostCheck = function(id) if id == 6000 then return true, '2 failed', 2 end return realRepost(id) end
  local function Adv() return CM.ItemRecord.Decide(6000, 'repost', { max = 2 }).de end
  local adv = Adv() -- 80 - 15 postage each = 65 > 50
  local tasks = ns.EnchanterAlt.Tasks()
  local key = '6000@' .. alt.key
  out[#out+1] = ('advice %s | task n %s'):format(adv and adv.text or 'nil', tostring(tasks[key] and tasks[key].n))
  Adv() -- again: no double count
  out[#out+1] = 'again n ' .. tostring(tasks[key].n)
  CM.ProfileSettings().deInsteadMargin = 50 -- 65 < 75: vendor it
  out[#out+1] = 'margin 50: ' .. tostring(Adv())
  CM.ProfileSettings().deInsteadMargin = nil
  DE.Value = function(id) if id == 6000 then return 80, false end return realValue(id) end
  out[#out+1] = 'missing price: ' .. tostring(Adv())
  DE.Value = function(id) if id == 6000 then return 80, true end return realValue(id) end
  -- mail row, then counted when mailed
  ns.TaskList.Show(); ns.TaskList.Refresh()
  local mailRow
  for _, row in ipairs(CueTheCashierTaskListFrame.rows) do
    local l = row:IsShown() and row.line
    if l and l.header and tostring(l.header):find('to Enchy') then mailRow = l.header end
  end
  out[#out+1] = 'mail header ' .. tostring(mailRow)
  local used = ns.EnchanterAlt.Counted('enchy', 6000, 1)
  out[#out+1] = ('mailed 1: used %d sent %d'):format(used, tasks[key].sent)
  -- on the enchanter: disenchant row counts down per disenchant
  tasks[key].to = select(2, ns.Char())
  tasks[key].sent = 2
  ns.ListChanged()
  local shown
  ns.TaskList.Refresh()
  for _, row in ipairs(CueTheCashierTaskListFrame.rows) do
    local l = row:IsShown() and row.line
    if l and l.left and l.itemID == 6000 and not l.header then shown = tostring(l.left) end
  end
  out[#out+1] = 'enchanter row ' .. tostring(shown) .. ', waiting ' .. CM.ItemRecord.Ask('disenchant_waiting', 6000, 0)
  CM.SendMessage('CM_DISENCHANTED', 6000)
  CM.SendMessage('CM_DISENCHANTED', 6000)
  out[#out+1] = 'after 2 disenchants task gone ' .. tostring(tasks[key] == nil)
  CueTheCashierTaskListFrame:Hide()
  DE.ItemFacts, DE.Value, DE.IsEnchanter, ns.Crafters.WithProfession = realFacts, realValue, realIsE, realWith
  CM.API.GetPrice = realPrice
  CM.VendorSell.RepostCheck = realRepost
  ns.db.deTasks = nil
  _G68 = table.concat(out, ' | ')
""")
print("0.68 (want: countdown 5 3 3 2 9, forgotten true; craft row 3 x / 3 x / 2 x / 4 x (2+2); flip text | nil | nil | margin 0: nil; vendor list flip true; advice Disenchant on Enchy...65 vs 50, task n 2; again n 2; margin 50 nil; missing price nil; mail header Mail: .. to Enchy Lastname; mailed 1 used 1 sent 1; enchanter row 2 x, waiting 2; task gone true):", lua.eval("_G68"))
check(lua, "0.68 countdown, disenchant, vendor flip")
# ---------- 0.69.0: one record per item, vendor fields, one decider ----------
lua.execute("""
  local ns = _MOCK.addons.CueTheCashier_Crafting.ns
  local CM = CueTheCashier
  local R = CM.ItemRecord
  local out = {}
  local me = UnitName('player')
  local s = CM.Holdings.Store()
  -- old 0.68.0 list copied in once; a newer record wins; the old list is kept
  CueTheCashierDB.toVendor[me .. ' - ' .. CM:GetAuctionKey()] = { mail = {},
    items = { [7001] = { n = 3, pending = 1 }, [7002] = { n = 2, pending = 0, flip = true }, [7003] = { n = 1, pending = 0 } } }
  s.copied[me] = nil
  s.items[7003] = { chars = { [me] = { to_vendor = true, vendor_n = 5, pending = 0, vendor_why = 'bought to vendor' } } }
  local a, b, c = R.Mine(7001), R.Mine(7002), R.Mine(7003)
  out[#out+1] = ('copied %s %d %s p%d | %s %d %s | 7003 %d | old kept %s | once %s'):format(tostring(a.to_vendor), a.vendor_n, a.vendor_why, a.pending,
    tostring(b.to_vendor), b.vendor_n, b.vendor_why, c.vendor_n,
    tostring(CueTheCashierDB.toVendor[me .. ' - ' .. CM:GetAuctionKey()].items[7001].n == 3), tostring(s.copied[me]))
  R.SetVendor(7001, { minus = 3 })
  out[#out+1] = 'sold all: record gone ' .. tostring(R.Peek(7001) == nil) .. ', old list untouched ' .. tostring(CueTheCashierDB.toVendor[me .. ' - ' .. CM:GetAuctionKey()].items[7001] ~= nil)
  CM.VendorSell.AddBuy(7002, 2) -- a flip stays a flip
  out[#out+1] = ('flip + buy %d %s p%d'):format(R.Mine(7002).vendor_n, R.Mine(7002).vendor_why, R.Mine(7002).pending)
  R.SetVendor(7002, { most = 0 })
  CM.VendorSell.AddBuy(7002, 1) -- new entry: bought again
  out[#out+1] = 'readded ' .. R.Mine(7002).vendor_why
  CM.VendorSell.Clear()
  out[#out+1] = 'cleared ' .. tostring(R.AnyToVendor()) .. ' ' .. tostring(R.Mine(7003) == nil)
  -- one decider: "Vendor it", then "disenchant instead" turns it around
  local realRepost = CM.VendorSell.RepostCheck
  CM.VendorSell.RepostCheck = function(id) if id == 6000 then return true, '3 failed 2+ times (x)', 3 end return realRepost(id) end
  local res = R.Decide(6000, 'repost', { max = 2 })
  out[#out+1] = ('vendor it: %s n %d %s | %s'):format(tostring(res.to_vendor), res.n, res.vendor_why, res.text)
  local DE = CM.Disenchant
  local realFacts, realValue, realIsE, realWith, realPrice = DE.ItemFacts, DE.Value, DE.IsEnchanter, ns.Crafters.WithProfession, CM.API.GetPrice
  DE.ItemFacts = function(id) if id == 6000 then return 2, 18, 4 end return realFacts(id) end
  DE.Value = function(id) if id == 6000 then return 80, true end return realValue(id) end
  DE.IsEnchanter = function() return false end
  local alt = { key = 'Enchy Lastname - ' .. CM.API.GetServerKey(), name = 'Enchy Lastname' }
  ns.Crafters.WithProfession = function(skill) if skill == 333 then return { { c = alt, rank = 40 } } end return {} end
  CM.API.GetPrice = function(id, key) if id == 6000 and key == 'vendor.sell' then return 50 end return realPrice(id, key) end
  ns.db.deTasks = nil
  res = R.Decide(6000, 'repost', { max = 2 })
  out[#out+1] = ('disenchant: to_vendor %s why %s on %s | record %s'):format(tostring(res.to_vendor), tostring(res.vendor_why),
    tostring(res.disenchant_on == alt.key), tostring(R.Peek(6000) and R.Peek(6000).disenchant_on == alt.key))
  out[#out+1] = 'describe ' .. R.Describe(6000)
  DE.Value = function(id) if id == 6000 then return 10, true end return realValue(id) end
  res = R.Decide(6000, 'repost', { max = 2 })
  out[#out+1] = ('vendor wins again: %s, record cleared %s'):format(tostring(res.to_vendor), tostring(R.Peek(6000) == nil))
  res = R.Decide(6000, 'repost', { max = 0 })
  out[#out+1] = ('nothing may go: vendor_it %s to_vendor %s'):format(tostring(res.vendor_it), tostring(res.to_vendor))
  DE.ItemFacts, DE.Value, DE.IsEnchanter, ns.Crafters.WithProfession, CM.API.GetPrice = realFacts, realValue, realIsE, realWith, realPrice
  CM.VendorSell.RepostCheck = realRepost
  ns.db.deTasks = nil
  -- a broken rule is logged, never thrown
  R.AddRule({ name = 'Broken test rule', at = 'price', order = 99, fn = function() error('boom') end })
  local ok = pcall(R.Decide, 5000, 'price', { price = 30, n = 1 })
  for i = #R.rules, 1, -1 do if R.rules[i].name == 'Broken test rule' then table.remove(R.rules, i) end end
  out[#out+1] = 'broken rule caught ' .. tostring(ok)
  _G69 = table.concat(out, ' | ')
""")
print("0.69 (want: copied true 3 bought to vendor p1 | true 2 vendor flip | 7003 5 | old kept true | once true; sold all gone true, old untouched true; flip + buy 4 vendor flip p2; readded bought to vendor; cleared false true; vendor it true n 2 Vendor it | Vendor it: 3 failed..; disenchant false disenchant true record true; describe ..disenchant_on Enchy Lastname; vendor wins false cleared true; nothing may go true false; broken rule caught true):", lua.eval("_G69"))
check(lua, "0.69 item record")
lua.execute("""
  local ns = _MOCK.addons.CueTheCashier_Crafting.ns
  local I = ns.Inventory
  local out = {}
  local realC, realCur, realPick = C_Container, GetCursorInfo, nil
  -- bank bag -1 holds 15 Wool (2592) + 3 Wool; bag 0 has 2 slots, both free
  local bank = { { itemID = 2592, stackCount = 15 }, { itemID = 2592, stackCount = 3 } }
  local bags = {}
  local cursor
  C_Container = {
    GetContainerNumSlots = function(b) if b == -1 then return 2 elseif b == 0 then return 2 end return 0 end,
    GetContainerItemInfo = function(b, s) if b == -1 then return bank[s] elseif b == 0 then return bags[s] end end,
    UseContainerItem = function(b, s) if b == -1 and bank[s] then
      for k = 1, 2 do if not bags[k] then bags[k] = bank[s]; bank[s] = nil; return end end end end,
    SplitContainerItem = function(b, s, n) local st = b == -1 and bank[s]
      if st and st.stackCount > n then st.stackCount = st.stackCount - n; cursor = { itemID = st.itemID, stackCount = n } end end,
    PickupContainerItem = function(b, s)
      local t = b == -1 and bank or bags
      if cursor then if not t[s] then t[s] = cursor; cursor = nil end
      else cursor = t[s]; t[s] = nil end end }
  GetCursorInfo = function() return cursor and 'item' or nil end
  local realClear = ClearCursor
  ClearCursor = function() cursor = nil end
  I.bankOpen = true
  local function Bags() local t = {} for k = 1, 2 do if bags[k] then t[#t+1] = bags[k].stackCount end end return table.concat(t, '+') end
  I.TakeFromBank(2592, 4)
  _MOCK.RunTimers(20)
  out[#out+1] = 'need 4: bags ' .. Bags() .. ', bank left ' .. (bank[1] and bank[1].stackCount or 0) .. '/' .. (bank[2] and bank[2].stackCount or 0)
  bank = { { itemID = 2592, stackCount = 15 }, { itemID = 2592, stackCount = 4 } }; bags = {}
  I.TakeFromBank(2592, 4)
  _MOCK.RunTimers(20)
  out[#out+1] = 'exact stack: bags ' .. Bags() .. ', 15 kept ' .. tostring(bank[1] and bank[1].stackCount == 15)
  bank = { { itemID = 2592, stackCount = 15 } }; bags = {}
  I.TakeFromBank(2592, 15)
  _MOCK.RunTimers(20)
  out[#out+1] = 'need 15: bags ' .. Bags()
  C_Container, GetCursorInfo, ClearCursor = realC, realCur, realClear
  I.bankOpen = false
  _BANK = table.concat(out, ' | ')
""")
print("0.62 bank take:", lua.eval("_BANK"))
check(lua, "0.62 bank take")
lua.execute("""
  local S = LibStub("LibBagStacks-1.0")
  local out = {}
  local function St(...) local t = {} for i, n in ipairs({...}) do t[i] = { bag = 0, slot = i, count = n } end return t end
  local function P(stacks, want, max)
    local whole, split, short = S.Plan(stacks, want, max)
    local w = {} for _, x in ipairs(whole) do w[#w+1] = x.count end
    return table.concat(w, '+') .. (split and ('|split ' .. split.count .. ' of ' .. split.stack.count) or '') .. (short > 0 and ('|short ' .. short) or '')
  end
  out[#out+1] = 'plan 4 of 15,3: ' .. P(St(15, 3), 4)
  out[#out+1] = '4 of 15,4: ' .. P(St(15, 4), 4)
  out[#out+1] = '25 of 20,20,1: ' .. P(St(20, 20, 1), 25)
  out[#out+1] = '50 of 20,20: ' .. P(St(20, 20), 50)
  out[#out+1] = '45 of 20x3 max 2: ' .. P(St(20, 20, 20), 45, 2)
  -- Sequence runs steps in order with the stop check
  local seq = {}
  S.Sequence({ function(n) seq[#seq+1] = 'a'; n() end, function(n) seq[#seq+1] = 'b'; n() end }, 0.1,
    function(done, k) seq[#seq+1] = tostring(done) .. k end)
  _MOCK.RunTimers(5)
  out[#out+1] = 'sequence ' .. table.concat(seq, ',')
  -- a step error is reported, not thrown
  local err
  S.onError = function(t) err = t end
  S.Sequence({ function() error('boom') end }, 0, function(done) seq.done = done end)
  out[#out+1] = 'step error logged ' .. tostring(err ~= nil) .. ', ended ' .. tostring(seq.done)
  S.onError = function(t) CueTheCashier.Log(t) end
  -- Inbox: COD left out
  local realN, realItem, realHead = GetInboxNumItems, GetInboxItem, GetInboxHeaderInfo
  local mails = { { cod = 0, items = { { 2318, 5 } } }, { cod = 100, items = { { 2318, 9 } } }, { cod = 0, items = { { 2318, 3 }, { 10940, 2 } } } }
  GetInboxNumItems = function() return #mails end
  GetInboxHeaderInfo = function(i) return nil, nil, nil, nil, 0, mails[i].cod end
  GetInboxItem = function(i, a) local it = mails[i].items[a]; if it then return 'x', it[1], nil, it[2] end end
  local inbox = S.Inbox(2318)
  out[#out+1] = 'inbox 2318: ' .. #inbox .. ' (cod skipped ' .. tostring(inbox[1].n == 5 and inbox[2].n == 3) .. ')'
  local takes = S.InboxPlan({ { id = 2318, count = 6 } }, function() return 0 end)
  out[#out+1] = 'take for 6: ' .. #takes
  GetInboxNumItems, GetInboxItem, GetInboxHeaderInfo = realN, realItem, realHead
  -- Mail trim
  local realGet, realClick = GetSendMailItem, ClickSendMailItemButton
  local att = { { 2318, 20 }, { 2318, 1 } }
  GetSendMailItem = function(i) local a = att[i]; if a then return 'x', a[1], nil, a[2] end end
  ClickSendMailItemButton = function(i, clear) if clear then att[i] = nil end end
  local bad = S.MailTrim({ [2318] = 1 })
  out[#out+1] = 'trim 21 for 1: left ' .. ((att[1] and att[1][2] or 0) + (att[2] and att[2][2] or 0)) .. ', missing ' .. bad[1].missing
  GetSendMailItem, ClickSendMailItemButton = realGet, realClick
  -- item key wait: at once when known, on the event, or after the timeout
  local CM = CueTheCashier
  local known = {}
  local realKey = C_AuctionHouse.GetItemKeyInfo
  C_AuctionHouse.GetItemKeyInfo = function(k) return known[k.itemID] end
  local got = {}
  known[1] = { itemName = 'One' }
  CM.WhenItemKeyReady({ itemID = 1 }, function(l) got[#got+1] = '1:' .. tostring(l) end, 2)
  CM.WhenItemKeyReady({ itemID = 2 }, function(l) got[#got+1] = '2:' .. tostring(l) end, 2)
  CM.WhenItemKeyReady({ itemID = 3 }, function(l) got[#got+1] = '3:' .. tostring(l) end, 2)
  _MOCK.FireEvent('ITEM_KEY_ITEM_INFO_RECEIVED', 2)
  _MOCK.RunTimers(3)
  out[#out+1] = 'key waits ' .. table.concat(got, ',')
  C_AuctionHouse.GetItemKeyInfo = realKey
  -- item click: only visible frames, ctrl only where asked
  local realHMIC, realShift, realCtrl = HandleModifiedItemClick, IsShiftKeyDown, IsControlKeyDown
  local f1, f2 = _MOCK.NewWidget('Frame'), _MOCK.NewWidget('Frame')
  f1:Show(); f2:Show()
  local hits = {}
  CM.OnItemClick(f1, function(_, id) hits[#hits+1] = 'f1:' .. tostring(id) end)
  CM.OnItemClick(f2, function(_, id) hits[#hits+1] = 'f2:' .. tostring(id) end, 'shift|ctrl')
  local shift, ctrl = false, true
  IsShiftKeyDown = function() return shift end
  IsControlKeyDown = function() return ctrl end
  if HandleModifiedItemClick then
    HandleModifiedItemClick('|Hitem:2318::|h[Light Leather]|h')
    shift, ctrl = true, false
    f2:Hide()
    HandleModifiedItemClick('|Hitem:2318::|h[Light Leather]|h')
  end
  out[#out+1] = 'item clicks ' .. table.concat(hits, ',')
  IsShiftKeyDown, IsControlKeyDown = realShift, realCtrl
  _LIB = table.concat(out, ' | ')
""")
print("0.62 library:", lua.eval("_LIB"))
check(lua, "0.62 library")
lua.execute("""
  local CM = CueTheCashier
  local P = CM.Posted
  local ns = _MOCK.addons.CueTheCashier_Crafting.ns
  local out = {}
  CueTheCashierDB.posted = nil
  -- two posts by this character, one by an older version (no character)
  P.Add(2318, 5, 40, 1)
  P.Add(10940, 2, 900, 1)
  local s = CueTheCashierDB.posted[CM:GetAuctionKey()]
  s.list[s.nextId] = { id = s.nextId, item = 2318, name = 'Light Leather', qty = 3, t = 0, hours = 2, state = 'open' }
  s.nextId = s.nextId + 1
  out[#out+1] = 'char saved ' .. tostring(s.list[1].char)
  _MOCK.now = _MOCK.now + 3 * 3600
  -- an alt's mailbox read earlier: 1 Strange Dust back there
  s.mail = { Altie = { t = 1, items = { [10940] = 1 } } }
  local ex = CM.API.GetExpiredAuctions()
  local t = {}
  for _, c in ipairs(ex) do for _, it in ipairs(c.items) do t[#t+1] = c.char .. ':' .. it.n .. 'x' .. it.id .. '=' .. it.where end end
  out[#out+1] = 'expired ' .. table.concat(t, ', ')
  -- this character's mailbox now has the 5 Light Leather back (Ledger not loaded): counted once
  local realN, realItem, realHead, realKind = GetInboxNumItems, GetInboxItem, GetInboxHeaderInfo, CM.API.GetMailKind
  local mails = { { kind = 'expired', items = { { 2318, 5 } } }, { kind = 'other', items = { { 2318, 7 } } } }
  GetInboxNumItems = function() return #mails end
  GetInboxHeaderInfo = function() return nil, nil, nil, 'x', 0, 0 end
  GetInboxItem = function(i, a) local it = mails[i] and mails[i].items[a]; if it then return 'x', it[1], nil, it[2] end end
  CM.API.GetMailKind = function(i) return mails[i] and mails[i].kind end
  P.ReadExpiredMail()
  ex = CM.API.GetExpiredAuctions()
  t = {}
  for _, c in ipairs(ex) do for _, it in ipairs(c.items) do t[#t+1] = c.char .. ':' .. it.n .. 'x' .. it.id .. '=' .. it.where end end
  out[#out+1] = 'after mailbox ' .. table.concat(t, ', ')
  -- Task List rows
  ns.TaskList.Show(); ns.TaskList.Refresh()
  local rows, take = {}, nil
  for _, row in ipairs(CueTheCashierTaskListFrame.rows) do
    local l = row:IsShown() and row.line
    if l and l.header == 'Expired auctions' then rows[#rows+1] = 'HEADER' end
    if l and l.left and l.left:find(': %d+ x') then rows[#rows+1] = l.left .. '/' .. tostring(l.right):gsub('|c%x%x%x%x%x%x%x%x', ''):gsub('|r', ''); if l.left:find('^Mainchar') and tostring(l.right):find('take') then take = l end end
  end
  out[#out+1] = 'rows ' .. table.concat(rows, ' ; ')
  -- click take: only the expired mail is emptied
  MailFrame = MailFrame or _MOCK.NewWidget('Frame', 'MailFrame'); MailFrame:Show()
  local realTake = TakeInboxItem
  TakeInboxItem = function(i, a) table.remove(mails[i].items, a) end
  local realC = C_Container
  C_Container = { GetContainerNumSlots = function(b) return b == 0 and 4 or 0 end, GetContainerItemInfo = function() return nil end }
  if take then take.onClick('LeftButton') end
  _MOCK.RunTimers(10)
  out[#out+1] = 'taken: expired mail items ' .. #mails[1].items .. ', other mail kept ' .. #mails[2].items
  ex = CM.API.GetExpiredAuctions()
  t = {}
  for _, c in ipairs(ex) do for _, it in ipairs(c.items) do t[#t+1] = c.char .. ':' .. it.n .. 'x' .. it.id .. '=' .. it.where end end
  out[#out+1] = 'left ' .. table.concat(t, ', ')
  MailFrame:Hide(); CueTheCashierTaskListFrame:Hide()
  TakeInboxItem, C_Container = realTake, realC
  GetInboxNumItems, GetInboxItem, GetInboxHeaderInfo, CM.API.GetMailKind = realN, realItem, realHead, realKind
  CueTheCashierDB.posted = nil
  _EXP = table.concat(out, ' | ')
""")
print("0.62 expired auctions:", lua.eval("_EXP"))
check(lua, "0.62 expired auctions")
lua.execute("""
  -- 0.63: stuck "mail coming" rows: old posts without a character close at
  -- login; at a mailbox with no expired mail, ended posts leave; Ctrl-click
  -- dismisses one row; Clear removes the rest; a late sale mail still counts.
  local CM = CueTheCashier
  local P = CM.Posted
  local ns = _MOCK.addons.CueTheCashier_Crafting.ns
  local out = {}
  CueTheCashierDB.posted = nil
  P.Add(2318, 5, 40, 1)
  P.Add(10940, 2, 900, 1)
  P.Add(2320, 4, 50, 1)
  local s = CueTheCashierDB.posted[CM:GetAuctionKey()]
  s.list[s.nextId] = { id = s.nextId, item = 2589, name = 'Linen Cloth', qty = 3, t = 0, hours = 2, state = 'open' }
  s.nextId = s.nextId + 1
  _MOCK.now = _MOCK.now + 3 * 3600
  s.mail = { Altie = { t = 1, items = { [10940] = 1, [2318] = 2 } } }
  P.Tidy()
  local function List()
    local t = {}
    for _, c in ipairs(CM.API.GetExpiredAuctions()) do for _, it in ipairs(c.items) do t[#t+1] = c.char .. ':' .. it.n .. 'x' .. it.id .. '=' .. it.where end end
    return table.concat(t, ', ')
  end
  out[#out+1] = 'after login ' .. List()
  -- Ctrl-click the Mainchar 10940 row and the Altie 2318 row
  ns.TaskList.Show(); ns.TaskList.Refresh()
  local realCtrl = IsControlKeyDown
  IsControlKeyDown = function() return true end
  local hits = {}
  for _, row in ipairs(CueTheCashierTaskListFrame.rows) do
    local l = row:IsShown() and row.line
    if l and l.left and (l.left:find('^Mainchar: 2 x') or l.left:find('^Altie: 2 x')) then hits[#hits+1] = l end
  end
  local clicked = #hits
  for _, l in ipairs(hits) do l.onClick('LeftButton') end
  IsControlKeyDown = realCtrl
  out[#out+1] = 'ctrl-clicked ' .. clicked .. ': ' .. List()
  -- empty mailbox, fully in view: the 2318 post (ended long ago) leaves
  local realN, realKind = GetInboxNumItems, CM.API.GetMailKind
  GetInboxNumItems = function() return 0, 0 end
  MailFrame = MailFrame or _MOCK.NewWidget('Frame', 'MailFrame'); MailFrame:Show()
  P.ReadExpiredMail()
  MailFrame:Hide()
  out[#out+1] = 'empty mailbox: ' .. List()
  -- a late sale mail for 2318 still closes it as sold
  local e = CM.API.PostedSold(2318, 'Light Leather', 5, 200, 10)
  out[#out+1] = 'late sale ' .. tostring(e and e.state) .. ' #' .. tostring(e and e.id)
  -- Clear takes the rest
  P.Add(2321, 1, 10, 1)
  _MOCK.now = _MOCK.now + 3 * 3600
  s.mail = { Altie = { t = 1, items = { [10940] = 1 } } }
  out[#out+1] = 'before Clear: ' .. List()
  ns.CraftList.Clear()
  out[#out+1] = 'after Clear: [' .. List() .. '] stats gone ' .. tostring(P.Stats(30).gone)
  CueTheCashierTaskListFrame:Hide()
  GetInboxNumItems, CM.API.GetMailKind = realN, realKind
  CueTheCashierDB.posted = nil
  _EXP3 = table.concat(out, ' | ')
""")
print("0.63 stuck mail rows:", lua.eval("_EXP3"))
check(lua, "0.63 stuck mail rows")
lua.execute("""
  local H = CueTheCashier.Holdings
  local API = CueTheCashier.API
  local out = {}
  local realC, realCount, realPrice = C_Container, C_Item.GetItemCount, API.GetPrice
  local have = { [2318] = 10 }
  local ids = { 2318, 15564 }
  C_Container = { GetContainerNumSlots = function(b) return b == 0 and #ids or 0 end,
    GetContainerItemInfo = function(b, s) local id = ids[s]; if b == 0 and id and (have[id] or 0) > 0 then return { itemID = id, stackCount = have[id] } end end }
  C_Item.GetItemCount = function(id) return have[id] or 0 end
  API.GetPrice = function(id, key) if key == 'auction.market' then return 100 end end
  CueTheCashierDB.holdings = nil
  for _, ev in ipairs({ 'MAIL_CLOSED', 'AUCTION_HOUSE_CLOSED', 'MERCHANT_CLOSED' }) do _MOCK.FireEvent(ev) end
  -- login: 10 Light Leather we never saw come in -> unaccounted
  H.Check('login')
  out[#out+1] = 'login rows: ' .. H.Get(2318).count .. ' ' .. H.Get(2318).rows[1].src
  -- bought 5 more at a merchant; the Ledger says they cost 40 each
  _MOCK.FireEvent('MERCHANT_SHOW')
  have[2318] = 15; H.Check('change')
  H.Bought(2318, 5, 200)
  _MOCK.FireEvent('MERCHANT_CLOSED')
  local g = H.Get(2318)
  out[#out+1] = 'after buy: ' .. g.count .. ' in ' .. #g.rows .. ' ranges, ' .. g.known .. ' priced at ' .. tostring(g.cost)
  -- craft: 12 leather used, 1 Heavy Armor Kit (id 15564) made
  _MOCK.FireEvent('UNIT_SPELLCAST_SUCCEEDED', 'player', 'x', 101)
  have[2318] = 3; have[15564] = 1
  H.Check('change')
  _MOCK.now = _MOCK.now + 5
  H.Check('change')
  local kit = H.Get(15564)
  out[#out+1] = ('kit: %d, cost %s (10 old at 100 + 2 at 40 = 1080)'):format(kit.count, tostring(kit.cost))
  out[#out+1] = 'leather left ' .. H.Get(2318).count .. ' (oldest went first: ' .. H.Get(2318).rows[1].src .. ')'
  -- post the kit: it moves to the auction house; a sale closes it with its cost
  CueTheCashier.Posted.Add(15564, 1, 5000, 1)
  have[15564] = 0; H.Check('change')
  local pe = API.PostedSold(15564, 'Heavy Armor Kit', 1, 5000, 250)
  out[#out+1] = 'sold kit, cost ' .. tostring(pe and pe.cost)
  -- the numbers stay small: ranges
  local s = H.Store()
  out[#out+1] = 'next number ' .. s.nextId
  C_Container, C_Item.GetItemCount, API.GetPrice = realC, realCount, realPrice
  CueTheCashierDB.holdings = nil
  _GHOLD = table.concat(out, ' | ')
""")
print("0.55 item tracking:", lua.eval("_GHOLD"))
check(lua, "0.55 item tracking")
print("0.51 guides:", lua.eval("_G51"))
print("  levelling rows:", lua.eval("_G51ROWS"))
print("  vendor to AH:", lua.eval("_G51FLIP"))
check(lua, "0.51 guides")
print("globals added:", leaked(lua))

# ---------- 0.66.0: Queue updates in place, "Send finished crafts to", craft timer countdown ----------
lua.execute("""
  local ns = _MOCK.addons.CueTheCashier_Crafting.ns
  local A, L = ns.AltCraft, ns.CraftList
  local CM, API = CueTheCashier, CueTheCashier.API
  local out = {}
  local function LogHas(text)
    for _, l in ipairs(CueTheCashierDB.log or {}) do if l:find(text, 1, true) then return true end end
    return false
  end
  L.Clear()
  local me, myKey = ns.Char()
  local server = API.GetServerKey()
  local rid
  for id, r in pairs(ns.db.recipes) do if r.skill == 165 and r.out and r.reagents and #r.reagents > 0 then rid = id break end end
  local r = ns.db.recipes[rid]
  local savedProfs, savedKnown = me.profs, me.known
  local profs = {}
  for k, v in pairs(me.profs) do if k ~= 165 then profs[k] = v end end
  profs[1] = profs[1] or { name = 'Other' }
  me.profs = profs
  local known = {}
  for k, v in pairs(me.known) do local rr = ns.db.recipes[k]; if not (rr and rr.skill == 165) then known[k] = v end end
  me.known = known
  local altKey, bankKey = 'Crafty - ' .. server, 'Banky - ' .. server
  ns.db.chars[altKey] = { profs = { [165] = { name = 'Leatherworking', rank = 150 } }, known = { [rid] = true },
    inv = { bags = {}, bank = {}, mail = {} } }
  ns.db.chars[bankKey] = { profs = {}, known = {}, inv = { bags = {}, bank = {}, mail = {} } }
  ns.Recipes.BuildIndex()
  local realWhere = ns.Inventory.Where
  ns.Inventory.Where = function(id) if id == r.out then return { total = 0, bags = 0, bank = 0, mail = 0, alts = {} } end return realWhere(id) end
  local real = API.GetPrice
  local outPrice = 1000000
  API.GetPrice = function(id, key)
    if id == r.out and key == 'auction.market' then return outPrice end
    if key == 'auction.market' then return 10 end
  end
  ns.Costs.Changed()
  L.Build()
  local t = A.Tasks()[1]
  if not t then
    local res = ns.Costs.Recipe(rid)
    error(('no task: rid %s profit %s have %s blocked %s op %s crafters %d'):format(tostring(rid), tostring(res and res.profit),
      tostring(ns.Inventory.Where(r.out).total), tostring(ns.Blocked.Never(r.out)), tostring(ns.Restock.Operation(r.out)),
      #ns.Crafters.WithProfession(165)))
  end
  local id1, t1 = t and t.id, t and t.t
  out[#out+1] = 'first Queue: tasks ' .. #A.Tasks() .. ' owner ' .. tostring(t and t.ownerName) .. ' queuedBy me ' .. tostring(t and t.queuedBy == myKey)
  -- Queue again: the same task stays (same id, same time), not dropped and made again
  _MOCK.now = _MOCK.now + 100
  L.Build()
  t = A.Tasks()[1]
  out[#out+1] = ('again: tasks %d same id %s same time %s; stats new %d same %d removed %d'):format(#A.Tasks(),
    tostring(t.id == id1), tostring(t.t == t1), L.lastBuild.new, L.lastBuild.same, L.lastBuild.removed)
  -- the count changes in place
  local f = { recipe = rid, item = r.out, count = 3, crafter = altKey }
  local t2, how = A.Update(f)
  out[#out+1] = ('update to 3: %s same task %s count %d'):format(tostring(how), tostring(t2 == t), t.count)
  -- a moving task isn't changed
  t.sent = { [r.reagents[1].id] = 1 }
  f.count = 5
  local _, how2 = A.Update(f)
  out[#out+1] = ('started: %s count %d'):format(tostring(how2), t.count)
  t.sent = {}
  -- the crafter presses Queue: it doesn't queue its own copy of the task
  local realUnit = UnitName
  UnitName = function(u) if u == 'player' then return 'Crafty' end return realUnit(u) end
  L.Build()
  out[#out+1] = ('crafter Queue: own queue %s tasks %d owner still %s'):format(tostring(ns.Char().queue and ns.Char().queue[rid]),
    #A.Tasks(), tostring(A.Tasks()[1] and A.Tasks()[1].ownerName))
  UnitName = realUnit
  -- no longer worth making and nothing happened yet: taken off
  outPrice = 1
  ns.Costs.Changed()
  L.Build()
  out[#out+1] = ('not worth it: tasks %d removed %d'):format(#A.Tasks(), L.lastBuild.removed)
  outPrice = 1000000
  ns.Costs.Changed()
  -- "Send finished crafts to" the bank character
  A.SetTarget(bankKey)
  L.Build()
  t = A.Tasks()[1]
  out[#out+1] = ('target %s: new task owner %s queuedBy me %s'):format(tostring(A.TargetKey() == bankKey), tostring(t and t.ownerName), tostring(t and t.queuedBy == myKey))
  -- changed to the crafter itself: the crafts stay there, no mail back row
  A.SetTarget(altKey)
  out[#out+1] = ('to crafter: owner %s keeps %s'):format(tostring(t.ownerName), tostring(A.KeepsMade(t)))
  UnitName = function(u) if u == 'player' then return 'Crafty' end return realUnit(u) end
  t.made = 0
  A.CraftDone(rid)
  local back = 0
  for _ in pairs(A.BackWork()) do back = back + 1 end
  out[#out+1] = ('made on crafter: back rows %d task gone %s'):format(back, tostring(#A.Tasks() == 0))
  UnitName = realUnit
  -- back to "who queued": a new task goes to whoever queued, a retargeted one back to its planner
  A.SetTarget(bankKey)
  L.Build()
  t = A.Tasks()[1]
  A.SetTarget('')
  out[#out+1] = ('who queued: target %s owner back to %s'):format(tostring(A.TargetKey()), tostring(t and t.ownerName))
  -- own-profession crafts get a mail row when the setting names a character
  A.SetTarget(bankKey)
  local own
  for id in pairs(savedKnown) do local rr = ns.db.recipes[id]; if rr and rr.out and id ~= rid then own = id break end end
  local q = ns.Char().queue or {}
  ns.Char().queue = q
  q[own] = 2
  L.forUse = nil
  L.SpellDone(own)
  local row = ns.Char().sendBack and ns.Char().sendBack[ns.db.recipes[own].out]
  out[#out+1] = ('own craft made: queue %s mail row to %s count %s'):format(tostring(q[own]), tostring(row and row.to), tostring(row and row.count))
  A.SetTarget('')
  row = ns.Char().sendBack and ns.Char().sendBack[ns.db.recipes[own].out]
  out[#out+1] = 'setting cleared: row gone ' .. tostring(row == nil)
  -- Start over: the old full rebuild
  q[own] = 4
  L.Build(nil, nil, true)
  out[#out+1] = ('start over: hand row gone %s tasks %d'):format(tostring(q[own] == nil), #A.Tasks())
  out[#out+1] = 'log has update line ' .. tostring(LogHas('Craft list updated'))
  -- craft timer: a click on another recipe mid-batch doesn't replace the batch
  local T = ns.CraftTimer
  T.Stop('test')
  T.Start(900, 3)
  T.Start(901, 2)
  out[#out+1] = 'timer after refused click: ' .. tostring(T.label:GetText())
  T.SpellStopped(901)
  T.SpellDone(900)
  out[#out+1] = 'one done: ' .. tostring(T.countdown:Progress()) .. ' of ' .. select(2, T.countdown:Progress())
  T.Start(901, 2)
  T.CastStarted(901)
  out[#out+1] = 'new batch after its cast began: ' .. select(2, T.countdown:Progress()) .. ' stop logged ' .. tostring(LogHas('Craft timer: stopped (a new batch began)'))
  T.SpellDone(901); T.SpellDone(901)
  out[#out+1] = 'done: running ' .. tostring(T.countdown:IsRunning()) .. ' logged ' .. tostring(LogHas('Craft timer: stopped (done) after 2 of 2'))
  local cd = CM.Countdown.New('Test')
  cd:Start(12)
  cd:Done(2)
  out[#out+1] = 'countdown text ' .. cd:Text()
  cd:Stop('test over')
  -- tidy
  L.Clear()
  me.profs, me.known = savedProfs, savedKnown
  ns.db.chars[altKey], ns.db.chars[bankKey] = nil, nil
  API.GetPrice = real
  ns.Inventory.Where = realWhere
  ns.Recipes.BuildIndex(); ns.Costs.Changed()
  _OUT66 = table.concat(out, ' | ')
""")
print("0.66 queue in place + send crafts to + timer (want: first 1 task owner Mainchar; again same id/time, same 1; update changed; started same 3; crafter Queue own nil, tasks 1, owner Mainchar; not worth it 0 removed 1; target owner Banky; to crafter keeps true; back rows 0 gone true; who queued nil owner Mainchar; own craft queue 1 row Banky 1+; row gone; start over: hand row gone, 1 task (built again); timer keeps 900 (1/3); one done 2 of 3; new batch 2, stop logged; done false logged; text 3/12 ...):")
print("  ", lua.eval("_OUT66"))
check(lua, "0.66 queue in place")

# ---------- Scenario 5: main window (0.23.0) ----------
lua, M = new_runtime()
startup(lua, M)
lua.execute("""
  local d = { bought = { { t = _MOCK.now - 3600, id = 2318, name = 'Light Leather', qty = 10, money = 500, source = 'AH', char = 'Mainchar' } },
    sold = { { t = _MOCK.now - 60, id = 2318, name = 'Light Leather', qty = 4, money = 800, source = 'AH', char = 'Mainchar' } }, mails = {} }
  CueTheCashierAccountingDB = { ledger = { ['EU Normal - Alliance'] = d } }
  CueTheCashierDB.gold = { ['EU Normal - Alliance'] = { Altie = 50000 } }
""")
M.RunTimers(1)
slash(lua, "")  # /cm alone opens the main window
check(lua, "/cm opens main window")
print("loaded:", M.loadLog)
print("shown:", lua.eval("CueTheCashierMainFrame:IsShown()"), "| tab:", lua.eval("CueTheCashier.MainWindow:Current()"))
print("tabs:", lua.eval("(function() local t = {} for _, b in ipairs(CueTheCashierMainFrame.Tabs) do t[#t+1] = b:GetText() end return table.concat(t, ',') end)()"))
lua.execute("""
  _BOXES = {}
  local page = CueTheCashier.MainWindow.tabs.overview.page
  for _, b in ipairs(page.boxes) do
    if b:IsShown() then
      local t = { b.title:GetText() }
      for _, r in ipairs(b.rows) do if r:IsShown() then t[#t+1] = r.left:GetText() .. '=' .. r.right:GetText() end end
      _BOXES[#_BOXES+1] = table.concat(t, ' | ')
    end
  end
""")
for i in range(1, len(lua.eval("_BOXES")) + 1):
    print("  box:", lua.eval("_BOXES")[i])
for key in ["ledger", "groups", "operations", "prices", "settings", "overview"]:
    lua.execute("CueTheCashier.MainWindow:Select('%s')" % key)
check(lua, "every main tab")
print("ledger rows built:", lua.eval("CueTheCashier.MainWindow.tabs.ledger.page.summary:GetText()"))
# Settings: click toggles and type numbers
lua.execute("""
  CueTheCashier.MainWindow:Select('settings')
  local page = CueTheCashier.MainWindow.tabs.settings.page
  _LABELS = {}
  for s, w in pairs(page.widgets) do
    _LABELS[#_LABELS+1] = s.label
    if s.label == 'Minimap button' then w.GetChecked = function() return false end; w.__scripts.OnClick(w) end
    if s.label == 'Market value' then w.GetChecked = function() return false end; w.__scripts.OnClick(w) end
    if s.label == 'Craft cost' then w.GetChecked = function() return false end; w.__scripts.OnClick(w) end
    if s.label == 'Snipe: % of market value' then w:SetText('45'); w.__scripts.OnEditFocusLost(w) end
    if s.label == 'Shopping: % of the list price' then w:SetText('9'); w.__scripts.OnEditFocusLost(w) end
  end
  table.sort(_LABELS)
""")
print("settings:", lua.eval("table.concat(_LABELS, '; ')"))
print("minimap hidden:", lua.eval("CueTheCashierDB.settings.hideMinimapButton"), lua.eval("CueTheCashierMinimapButton:IsShown()"),
      "| market line shown:", lua.eval("CueTheCashier.TooltipLineShown('market')"),
      "| snipe:", lua.eval("CueTheCashierDB.settings.snipePercent"),
      "| shop max (9 refused):", lua.eval("CueTheCashierCraftingDB.settings.shopMaxPercent"),
      "| craft cost off:", lua.eval("CueTheCashierCraftingDB.settings.tooltipCraftCost"))
check(lua, "settings changes")
slash(lua, "settings"); print("/cm settings while on settings closes:", lua.eval("CueTheCashierMainFrame:IsShown()"))
lua.execute("CueTheCashierMinimapButton.__scripts.OnClick(CueTheCashierMinimapButton, 'RightButton')")
print("minimap right-click opens the Ledger (0.54):", lua.eval("CueTheCashierMainFrame:IsShown()"), lua.eval("CueTheCashier.MainWindow:Current()"))
lua.execute("ToggleGameMenu = ToggleGameMenu or function() end")
M.FireEvent("ADDON_LOADED", "Blizzard_GameMenu")
lua.execute("ToggleGameMenu()")
print("Escape closes:", not lua.eval("CueTheCashierMainFrame:IsShown()"))
check(lua, "minimap + escape")
print("globals added:", leaked(lua))

# ---------- Scenario 6: groups (0.24.0) ----------
lua, M = new_runtime()
startup(lua, M)
lua.execute("""
  local API = CueTheCashier.API
  _LW = API.CreateGroup('Leatherworking')
  _KITS = API.CreateGroup('Armor Kits', _LW)
  _MATS = API.CreateGroup('Mats')
  API.AddItemToGroup(_LW, 2318)
  API.AddItemToGroup(_MATS, 2318)
  API.AddItemToGroup(_KITS, 10940)
  API.SetItemRank(_MATS, 2318, 1)
""")
print("item groups 2318:", lua.eval("(function() local t = {} for _, e in ipairs(CueTheCashier.API.GetItemGroups(2318)) do t[#t+1] = e.path .. '=' .. e.rank end return table.concat(t, ', ') end)()"))
lua.execute("""
  local API = CueTheCashier.API
  _C = API.CreateGroup('Third')
  API.AddItemToGroup(_C, 2318)
  _R1 = select(1, API.GetItemRank(_C, 2318))
  API.SetItemRank(_C, 2318, 1)
  local t = {} for _, e in ipairs(API.GetItemGroups(2318)) do t[#t+1] = e.name .. e.rank end
  _ORDER = table.concat(t, ',')
  API.MoveItemRank(_C, 2318, 1)
  t = {} for _, e in ipairs(API.GetItemGroups(2318)) do t[#t+1] = e.name .. e.rank end
  _ORDER2 = table.concat(t, ',')
  API.DeleteGroup(_C)
  t = {} for _, e in ipairs(API.GetItemGroups(2318)) do t[#t+1] = e.name .. e.rank end
  _ORDER3 = table.concat(t, ',')
""")
print("new group starts last:", lua.eval("_R1"), "| set 1:", lua.eval("_ORDER"), "| down:", lua.eval("_ORDER2"), "| deleted:", lua.eval("_ORDER3"))
lua.execute("CueTheCashier.API.SetGroupOperation(CueTheCashier.API.BASE_GROUP, 'shop', 'Base default')")
print("base winner for shop (no real group has one):", lua.eval("(CueTheCashier.API.GetWinningGroup(2318, 'shop')) == 0"),
      "| item 999 in base only:", lua.eval("(CueTheCashier.API.GetWinningGroup(999)) == 0"),
      "| base delete refused:", lua.eval("CueTheCashier.API.DeleteGroup(0)"),
      "| base add refused:", lua.eval("CueTheCashier.API.AddItemToGroup(0, 5)"))
print("winner any is Mats:", lua.eval("(CueTheCashier.API.GetWinningGroup(2318)) == _MATS"))
lua.execute("CueTheCashier.API.SetGroupOperation(_LW, 'post', 'Default')")
print("winner post is LW (only one with post):", lua.eval("(CueTheCashier.API.GetWinningGroup(2318, 'post')) == _LW"),
      "| kits inherits post:", lua.eval("CueTheCashier.API.GetGroupOperation(_KITS, 'post')"))
print("move LW into own child refused:", lua.eval("CueTheCashier.API.MoveGroup(_LW, _KITS)"))
text = lua.eval("CueTheCashier.API.ExportGroups(nil)")
print("export:\n" + text)
lua.execute("CueTheCashier.API.DeleteGroup(_LW)")
print("after delete LW, groups:", lua.eval("#CueTheCashier.API.GetGroups()"))
lua.globals()._TXT = text
print("import:", lua.eval("table.concat({CueTheCashier.API.ImportGroups(_TXT)}, ',')"))
print("re-import merges:", lua.eval("table.concat({CueTheCashier.API.ImportGroups(_TXT)}, ',')"),
      "| groups:", lua.eval("#CueTheCashier.API.GetGroups()"))
print("bad import:", lua.eval("select(2, CueTheCashier.API.ImportGroups('hello'))"))
# tooltip
lua.execute("GameTooltip.lines = {} CueTheCashier.AddGroupLines(GameTooltip, 2318)")
print("tooltip:", list(lua.eval("GameTooltip.lines").values()))
# Groups tab
slash(lua, "")
lua.execute("CueTheCashier.MainWindow:Select('groups')")
lua.execute("""
  local MW = CueTheCashier.MainWindow
  local page = MW.tabs.groups.page
  page.addBox:SetText('10940'); page.addBox.__scripts.OnEnterPressed(page.addBox)
  page.nameBox:SetText('Renamed'); page.nameBox.__scripts.OnEditFocusLost(page.nameBox)
  page.ShowText('export', nil)
  _EXP = page.textBox.edit:GetText()
  page.ShowText('import')
  page.textBox.edit:SetText(_EXP)
  page.textBox.go.__scripts.OnClick(page.textBox.go)
  page.AskDelete(CueTheCashier.API.GetGroups()[2].id)
  CueTheCashier.MainWindow.tabs.groups.page.tree:SetDataProvider({}) -- (mock)

  local pop = _MOCK.popups[#_MOCK.popups]
  pop.data.accept()
""")
# Two lists: make a sub-group of the first real group and move items
lua.execute("""
  local API = CueTheCashier.API
  local top = API.GetGroups()[2].id
  _SUB = API.CreateGroup('Sub', top)
  local page = CueTheCashier.MainWindow.tabs.groups.page
  local function Row(list, data)
    local row = CreateFrame('Button')
    list.__view.__init(row, data)
    return row
  end
  _ROW = Row
  -- pick the sub-group with a tree row click
  for _, e in ipairs(page.tree.__dp.t) do
    if e.id == _SUB then local r = Row(page.tree, e); r.__scripts.OnClick(r, 'LeftButton') end
  end
  _L1 = page.leftTitle:GetText()
  -- pick every parent item on the left, Add
  page.addButton:GetParent()
  for _, d in ipairs(page.leftList.__dp.t) do local r = Row(page.leftList, d); r.__scripts.OnClick(r, 'LeftButton') end
  _ADDTXT = page.addButton:GetText()
  page.addButton.__scripts.OnClick(page.addButton)
  _R1 = page.rightTitle:GetText() .. ' / ' .. page.leftTitle:GetText()
  -- pick one on the right (it is in the parent too, so rank 2/2), make it 1st, then remove by double-click
  local d = page.rightList.__dp.t[1]
  local r = Row(page.rightList, d); r.__scripts.OnClick(r, 'LeftButton')
  _EXTRA = d.extra
  page.itemTop.__scripts.OnClick(page.itemTop)
  page.itemRank.__scripts.OnEnter(page.itemRank)
  page.itemDown.__scripts.OnClick(page.itemDown)
  page.itemUp.__scripts.OnClick(page.itemUp)
  page.itemRank:SetText('2'); page.itemRank.__scripts.OnEditFocusLost(page.itemRank)
  page.itemRank:SetText('1'); page.itemRank.__scripts.OnEditFocusLost(page.itemRank)
  _PRIO = _EXTRA .. ' -> ' .. tostring(API.GetItemGroups(d.itemID)[1].id == _SUB)
  r.__scripts.OnDoubleClick(r)
  _R2 = page.rightTitle:GetText()
  -- Operations view of the sub-group: inherits post from its parent
  API.SetGroupOperation(API.GetGroups()[2].id, 'post', 'Fast sell')
  API.SetGroupOperation(0, 'mail', 'Send to alt')
  page.opsTab.__scripts.OnClick(page.opsTab)
  _OPS = page.opsView.values.post:GetText() .. ' || ' .. page.opsView.values.mail:GetText() .. ' || ' .. page.opsView.values.shop:GetText()
  _SHOWN = tostring(page.opsView:IsShown()) .. '/' .. tostring(page.itemsView:IsShown())
  for _, e in ipairs(page.tree.__dp.t) do
    if e.base then local r = Row(page.tree, e); r.__scripts.OnClick(r, 'LeftButton') end
  end
  _BASEOPS = page.opsView.values.mail:GetText()
  page.itemsTab.__scripts.OnClick(page.itemsTab)
  _BASESHOWN = tostring(page.baseInfo:IsShown()) .. '/' .. tostring(page.itemsView:IsShown())
""")
print("ops view:", lua.eval("_OPS"), "| ops/items shown:", lua.eval("_SHOWN"), "| base ops:", lua.eval("_BASEOPS"), "| base items: info/lists", lua.eval("_BASESHOWN"))
print("left before:", lua.eval("_L1"), "| add button:", lua.eval("_ADDTXT"), "| after add:", lua.eval("_R1"),
      "| rank 1 here:", lua.eval("_PRIO"), "| after double-click:", lua.eval("_R2"))
print("groups after tab actions:", lua.eval("(function() local t = {} for _, g in ipairs(CueTheCashier.API.GetGroups()) do t[#t+1] = g.path .. ':' .. g.itemCount end return table.concat(t, ', ') end)()"))
check(lua, "groups tab")

# ---------- Scenario 7: price formulas and operations (0.28.0) ----------
lua, M = new_runtime()
startup(lua, M)
lua.execute("""
  local d = CueTheCashier:GetRealmData()
  d.items[2318] = { minBuyout = 30, marketValue = 40, median = 45, seenInLastScan = true }
  CueTheCashierDB.vendorPrices = CueTheCashierDB.vendorPrices or {}
""")
lua.execute("function _R(...) local a, b = ... return tostring(a) .. ' | ' .. tostring(b) end")
tests = [
  "market", "market * 90%", "min(market, 100g)", "max(1g50s, market)", "first(7d, market)",
  "avg(min, market)", "(market + min) / 2", "market * 2 - 10c", "7d", "auction.market",
  "market / 0", "unknownthing", "min(", "market * ", "1g 50s", "-market + 1g", "nonsense(1)", "30d * 3",
]
for t in tests:
    lua.globals()._T = t
    print("formula %-22s ->" % t, lua.eval("_R(CueTheCashier.API.EvaluatePrice(_T, 2318))"))
lua.execute("""
  local API = CueTheCashier.API
  _C1 = table.concat({tostring(API.SetCustomPrice('mybase', 'max(market, 35c)'))}, ',')
  _C2 = _R(API.SetCustomPrice('market', '1g'))
  _C3 = tostring(API.EvaluatePrice('mybase * 2', 2318))
  _C4 = tostring(API.GetPrice(2318, 'mybase'))
  API.SetCustomPrice('loopa', 'mybase')
  _C5 = _R(API.SetCustomPrice('selfref', 'selfref * 2'))
""")
print("custom:", lua.eval("_C1"), "|", lua.eval("_C2"), "| mybase*2:", lua.eval("_C3"), "| GetPrice custom:", lua.eval("_C4"), "| self ref:", lua.eval("_C5"))
# Operations
lua.execute("""
  local API = CueTheCashier.API
  _OP = API.CreateOperation('post', 'Cheap')
  _E1 = _R(API.SetOperationValue('post', 'Cheap', 'minPrice', 'market *'))
  API.SetOperationValue('post', 'Cheap', 'minPrice', 'mybase * 50%')
  _E2 = _R(API.SetOperationValue('post', 'Cheap', 'postCap', 0))
  API.SetOperationValue('post', 'Cheap', 'duration', 'long')
  local g = API.CreateGroup('Leather')
  API.AddItemToGroup(g, 2318)
  API.SetGroupOperation(g, 'post', 'Cheap')
  local name, settings, gid = API.GetItemOperation(2318, 'post')
  _IO = tostring(name) .. ' ' .. tostring(settings and settings.duration) .. ' ' .. tostring(gid == g)
  _IP = tostring(API.GetOperationPrice('post', 'Cheap', 'minPrice', 2318))
  API.RenameOperation('post', 'Cheap', 'Cheaper')
  _RN = tostring((API.GetGroupOperation(g, 'post')))
  API.CopyOperation('post', 'Cheaper')
  _NAMES = table.concat(API.GetOperations('post'), ',')
  API.DeleteOperation('post', 'Cheaper')
  _DEL = tostring((API.GetGroupOperation(g, 'post')))
  API.SetGroupOperation(0, 'shop', API.CreateOperation('shop', 'Default'))
  -- 0.42: Base Group shop/post/... ops only cover grouped items; craft covers all.
  _BASE = tostring((API.GetItemOperation(999, 'shop'))) .. ' / craft ' .. tostring((API.GetItemOperation(999, 'craft')))
    .. ' / grouped 2318 shop ' .. tostring((API.GetItemOperation(2318, 'shop')))
""")
for k in ["_OP","_E1","_E2","_IO","_IP","_RN","_NAMES","_DEL","_BASE"]:
    print("ops", k, lua.eval(k))
check(lua, "formulas and operations")
# UI
slash(lua, "")
lua.execute("""
  local MW = CueTheCashier.MainWindow
  MW:Select('operations')
  local page = MW.tabs.operations.page
  page.newButton.__scripts.OnClick(page.newButton)
  local form = page.forms.post
  for _, c in ipairs(form.controls) do
    if c.field.key == 'undercut' then c.control:SetText('5c'); c.control.__scripts.OnEditFocusLost(c.control) end
    if c.field.key == 'normalPrice' then c.control:SetText('bad(('); c.control.__scripts.OnEditFocusLost(c.control) end
  end
  _ERR = page.err:GetText()
  page.testBox:SetText('2318'); page.testBox.__scripts.OnEditFocusLost(page.testBox)
  _VALS = {}
  for _, c in ipairs(form.controls) do _VALS[#_VALS+1] = c.field.key .. '=' .. c.value:GetText() end
  page.nameBox:SetText('My Post'); page.nameBox.__scripts.OnEditFocusLost(page.nameBox)
  _USED = page.used:GetText()
  MW:Select('prices')
  local pp = MW.tabs.prices.page
  pp.itemBox:SetText('2318'); pp.itemBox.__scripts.OnEditFocusLost(pp.itemBox)
  pp.tryBox:SetText('market * 2'); pp.tryBox.__scripts.OnTextChanged(pp.tryBox)
  _TRY = pp.tryResult:GetText()
  pp.nameBox:SetText('double'); pp.formulaBox:SetText('market * 2')
  MW:Select('groups')
  MW:Select('prices')
""")
print("ops ui err:", lua.eval("_ERR"))
print("ops ui values:", lua.eval("table.concat(_VALS, ' ; ')"))
print("ops ui renamed:", lua.eval("table.concat(CueTheCashier.API.GetOperations('post'), ',')"), "|", lua.eval("_USED"))
print("try:", lua.eval("_TRY"))
check(lua, "operations and prices tabs")

# ---------- Scenario 8: Post / Cancel scan (0.29.0) ----------
lua, M = new_runtime()
startup(lua, M)
lua.execute("""
  local d = CueTheCashier:GetRealmData()
  d.items[2318] = { minBuyout = 30, marketValue = 100, seenInLastScan = true }
  d.items[10940] = { minBuyout = 30, marketValue = 200, seenInLastScan = true }
  Enum.ItemCommodityStatus = { Item = 1, Commodity = 2 }
  Enum.AuctionStatus = { Active = 0, Sold = 1 }
  ItemLocation = { CreateFromBagAndSlot = function(_, b, s) return { bag = b, slot = s } end }
  local bags = { [0] = { { itemID = 2318, stackCount = 15 }, { itemID = 10940, stackCount = 3 } } }
  C_Container.GetContainerNumSlots = function(b) return bags[b] and #bags[b] or 0 end
  C_Container.GetContainerItemInfo = function(b, s) return bags[b] and bags[b][s] end
  local AH = C_AuctionHouse
  AH.GetItemCommodityStatus = function(loc) return loc.slot == 1 and 2 or 1 end
  AH.GetItemKeyInfo = function(k) return { itemName = 'x', isCommodity = k.itemID == 2318 } end
  AH.GetNumCommoditySearchResults = function() return 2 end
  AH.GetCommoditySearchResultInfo = function(_, i)
    return ({ { unitPrice = 80, quantity = 5, numOwnerItems = 5 }, { unitPrice = 90, quantity = 20, numOwnerItems = 0 } })[i]
  end
  AH.GetNumItemSearchResults = function() return 1 end
  AH.GetItemSearchResultInfo = function() return { buyoutAmount = 50, containsOwnerItem = false } end
  _OWNED = { { auctionID = 5, itemKey = { itemID = 2318 }, quantity = 4, buyoutAmount = 95, status = 0 },
             { auctionID = 6, itemKey = { itemID = 2318 }, quantity = 9, buyoutAmount = 70, status = 1 } }
  AH.GetNumOwnedAuctions = function() return #_OWNED end
  AH.GetOwnedAuctionInfo = function(i) return _OWNED[i] end
  _POSTS = {}
  AH.PostCommodity = function(loc, dur, q, p) _POSTS[#_POSTS+1] = 'C ' .. dur .. ' ' .. q .. 'x' .. p end
  AH.PostItem = function(loc, dur, q, bid, p) _POSTS[#_POSTS+1] = 'I ' .. dur .. ' ' .. q .. 'x' .. p end
  AH.CancelAuction = function(id) _POSTS[#_POSTS+1] = 'cancel ' .. id end
  local API = CueTheCashier.API
  API.CreateOperation('post', 'P')
  API.SetOperationValue('post', 'P', 'minPrice', 'market * 50%')
  API.SetOperationValue('post', 'P', 'postCap', 10)
  API.SetOperationValue('post', 'P', 'keep', 1)
  API.SetOperationValue('post', 'P', 'duration', 'long')
  API.SetGroupOperation(0, 'post', 'P')
  -- 0.42: the Base Group's post op only covers items in a group.
  local g = API.CreateGroup('Sell')
  API.AddItemToGroup(g, 2318); API.AddItemToGroup(g, 10940)
""")
lua.execute("AuctionHouseFrame = _MOCK.NewWidget('Frame', 'AuctionHouseFrame'); AuctionHouseFrame.CloseButton = _MOCK.NewWidget('Button')")
M.FireEvent("AUCTION_HOUSE_SHOW")
M.RunTimers(3)
lua.execute("""
  local ns = _MOCK.addons.CueTheCashier_Auctioning.ns
  ns.CraftTrade:SelectTab(4)
  ns.PostTab:Start('post')
""")
M.FireEvent("OWNED_AUCTIONS_UPDATED")
def answer_all(lua, M):
    for _ in range(4):
        cur = lua.eval("(function() local ns = _MOCK.addons.CueTheCashier_Auctioning.ns return nil end)()")
        M.FireEvent("COMMODITY_SEARCH_RESULTS_UPDATED", 2318)
        M.FireEvent("ITEM_SEARCH_RESULTS_UPDATED", lua.eval("C_AuctionHouse.MakeItemKey(10940)"))
        M.RunTimers(1)
answer_all(lua, M)
lua.execute("""
  local tab = CueTheCashierPostTab
  _PI = tab.info:GetText()
  local ns = _MOCK.addons.CueTheCashier_Auctioning.ns
  ns.PostTab:DoNext(); _MOCK.FireEvent('AUCTION_HOUSE_AUCTION_CREATED', 1)
  ns.PostTab:DoNext(); _MOCK.FireEvent('AUCTION_HOUSE_AUCTION_CREATED', 2)
  ns.PostTab:DoNext()
""")
print("post scan:", lua.eval("_PI"), "| posts:", lua.eval("table.concat(_POSTS, ', ')"))
check(lua, "post scan")
lua.execute("""
  -- 0.62: three single bags (they don't stack) post one per press, and the
  -- row stays until all are up; the next item waits.
  local d = CueTheCashier:GetRealmData()
  _SAVEDC = { C_Container.GetContainerNumSlots, C_Container.GetContainerItemInfo, C_AuctionHouse.GetItemCommodityStatus, d.items[10940].marketValue }
  d.items[10940].marketValue = 80
  local bags = { [0] = { { itemID = 2318, stackCount = 15 }, { itemID = 10940, stackCount = 1 },
    { itemID = 10940, stackCount = 1 }, { itemID = 10940, stackCount = 1 } } }
  C_Container.GetContainerNumSlots = function(b) return bags[b] and #bags[b] or 0 end
  C_Container.GetContainerItemInfo = function(b, s) return bags[b] and bags[b][s] end
  C_AuctionHouse.GetItemCommodityStatus = function(loc) return loc.slot == 1 and 2 or 1 end
  _POSTS = {}
  _BAGROWS = bags
""")
lua.execute("_MOCK.addons.CueTheCashier_Auctioning.ns.PostTab:Start('post')")
M.FireEvent("OWNED_AUCTIONS_UPDATED")
answer_all(lua, M)
lua.execute("""
  local ns = _MOCK.addons.CueTheCashier_Auctioning.ns
  local out = {}
  -- post the single items first: skip rows until the bag row is next
  local function Press()
    ns.PostTab:DoNext()
    local p = _POSTS[#_POSTS]
    if p and p:find('^I') then
      for s = 4, 2, -1 do if _BAGROWS[0][s] then _BAGROWS[0][s] = nil; break end end
    end
    _MOCK.FireEvent('AUCTION_HOUSE_AUCTION_CREATED', #_POSTS)
  end
  for _ = 1, 4 do Press() end
  _BAGP = table.concat(_POSTS, ', ')
  C_Container.GetContainerNumSlots, C_Container.GetContainerItemInfo, C_AuctionHouse.GetItemCommodityStatus = _SAVEDC[1], _SAVEDC[2], _SAVEDC[3]
  CueTheCashier:GetRealmData().items[10940].marketValue = _SAVEDC[4]
  _POSTS = {}
""")
print("0.62 single items:", lua.eval("_BAGP"))
check(lua, "0.62 single items")
lua.execute("""
  _POSTS = {}
  _MOCK.addons.CueTheCashier_Auctioning.ns.PostTab:Start('cancel')
""")
M.FireEvent("OWNED_AUCTIONS_UPDATED")
answer_all(lua, M)
lua.execute("""
  local ns = _MOCK.addons.CueTheCashier_Auctioning.ns
  _CI = CueTheCashierPostTab.info:GetText()
  ns.PostTab:DoNext(); _MOCK.FireEvent('AUCTION_CANCELED', 5)
""")
print("cancel scan:", lua.eval("_CI"), "| calls:", lua.eval("table.concat(_POSTS, ', ')"))
check(lua, "cancel scan")
# 0.50.0 anti-bait: 1 Light Leather at 20c, the rest at 90c
def bait_run(action):
    lua.execute("""
      local AH = C_AuctionHouse
      AH.GetCommoditySearchResultInfo = function(_, i)
        return ({ { unitPrice = 20, quantity = 1, numOwnerItems = 0 }, { unitPrice = 90, quantity = 20, numOwnerItems = 0 } })[i]
      end
      local gi = C_Item.GetItemInfo
      C_Item.GetItemInfo = function(id) if id == 2318 then return 'Light Leather', nil, 1, 1, 1, 'x', 'y', 20 end return gi(id) end
      CueTheCashier.API.SetOperationValue('post', 'P', 'baitAction', '%s')
      _OWNED = {}
      _POSTS = {}
      _MOCK.addons.CueTheCashier_Auctioning.ns.PostTab:Start('post')
    """ % action)
    M.FireEvent("OWNED_AUCTIONS_UPDATED")
    answer_all(lua, M)
    lua.execute("""
      local ns = _MOCK.addons.CueTheCashier_Auctioning.ns
      ns.PostTab:DoNext(); _MOCK.FireEvent('AUCTION_HOUSE_AUCTION_CREATED', 1)
      ns.PostTab:DoNext(); _MOCK.FireEvent('AUCTION_HOUSE_AUCTION_CREATED', 2)
    """)
    return lua.eval("table.concat(_POSTS, ', ')")
print("0.50 bait, post against next price (want C 3 ..x90):", bait_run("second"))
print("0.50 bait, don't post (want no C line):", bait_run("skip"))
lua.execute("""
  CueTheCashier.API.SetOperationValue('post', 'P', 'baitAction', 'second')
  _OWNED = { { auctionID = 5, itemKey = { itemID = 2318 }, quantity = 4, buyoutAmount = 95, status = 0 },
             { auctionID = 6, itemKey = { itemID = 2318 }, quantity = 9, buyoutAmount = 70, status = 1 } }
""")
check(lua, "0.50 anti-bait")
# 0.51.0: never post (ignore list)
lua.execute("""
  _OWNED = {}
  _POSTS = {}
  local ns = _MOCK.addons.CueTheCashier_Auctioning.ns
  ns.PostTab.Ignore(2318)
  ns.PostTab:Start('post')
""")
M.FireEvent("OWNED_AUCTIONS_UPDATED")
answer_all(lua, M)
lua.execute("""
  local ns = _MOCK.addons.CueTheCashier_Auctioning.ns
  local t = {}
  for _, r in ipairs(ns.PostTab._rows and ns.PostTab._rows() or {}) do t[#t+1] = r.itemID end
  _IGN = 'button ' .. tostring(CueTheCashierPostTab.ignoredButton:GetText()) .. ' | info ' .. tostring(CueTheCashierPostTab.info:GetText())
  ns.PostTab:DoNext(); _MOCK.FireEvent('AUCTION_HOUSE_AUCTION_CREATED', 1)
  _IGN = _IGN .. ' | posts ' .. table.concat(_POSTS, ', ')
  ns.PostTab.Unignore(2318)
  _IGN = _IGN .. ' | after undo ' .. tostring(CueTheCashierPostTab.ignoredButton:GetText()) .. ' ' .. tostring(ns.PostTab.Ignored()[2318])
""")
print("0.51 never post (want no 2318 post, Ignored (1), then (0) nil):", lua.eval("_IGN"))
check(lua, "0.51 never post")
# Sold rows in the Auctions tab
lua.execute("""
  local ns = _MOCK.addons.CueTheCashier_Auctioning.ns
  ns.CraftTrade:SelectTab(3)
""")
M.FireEvent("OWNED_AUCTIONS_UPDATED")
M.RunTimers(2)
print("0.50 auctions tab sums (sold 70, still up 4x95 less 5% = 361):", lua.eval("CueTheCashierAuctionsTab.soldSum:GetText()"))
check(lua, "auctions tab with a sold row")
# 0.45.0: each sold auction is logged once; Blizzard's AH window is hidden again if it comes back
lua.execute("""
  local CM = CueTheCashier
  local old = CM.Debug
  _SOLDLOG, _BACK = 0, 0
  CM.Debug = function(msg, ...)
    if type(msg) == 'string' and msg:find('^Sold auction') then _SOLDLOG = _SOLDLOG + 1 end
    if type(msg) == 'string' and msg:find('came back') then _BACK = _BACK + 1 end
    return old(msg, ...)
  end
  Enum.AuctionStatus = Enum.AuctionStatus or { Active = 0, Sold = 1 }
""")
for _ in range(3):
    M.FireEvent("OWNED_AUCTIONS_UPDATED")
lua.execute("""
  local ns = _MOCK.addons.CueTheCashier_Auctioning.ns
  AuctionHouseFrame:Show(); if not ns.CraftTrade.showingOurs then ns.CraftTrade:ShowOurs() end
  AuctionHouseFrame.GetAlpha = function() return 1 end
  ns.CraftTrade.KeepHidden('test')
  _MOCK.FireEvent('GROUP_ROSTER_UPDATE')
""")
print("extra sold lines after 3 more refreshes (expect 0):", lua.eval("_SOLDLOG"), "| AH window re-hidden (expect 2):", lua.eval("_BACK"))
check(lua, "0.45 sold log once, AH re-hide")
# ---------- Scenario 9: vendor buys and the Sell to Vendor button (0.30.0) ----------
lua, M = new_runtime()
startup(lua, M)
lua.execute("""
  local d = CueTheCashier:GetRealmData()
  d.items[2318] = { minBuyout = 5, marketValue = 6, seenInLastScan = true }
  d.items[10940] = { minBuyout = 500, marketValue = 500, seenInLastScan = true }
  CueTheCashier.Data.GetVendorPrice = function(_, id) return ({ [2318] = 10, [10940] = 7, [4444] = 50 })[id] end
  _BAGS = { [0] = { { itemID = 2318, stackCount = 4 }, { itemID = 2318, stackCount = 10 }, { itemID = 10940, stackCount = 3 },
                    { itemID = 4444, stackCount = 2 } } }
  C_Container.GetContainerNumSlots = function(b) return _BAGS[b] and #_BAGS[b] or 0 end
  C_Container.GetContainerItemInfo = function(b, s) return _BAGS[b] and _BAGS[b][s] end
  C_Container.UseContainerItem = function(b, s) _SOLD = (_SOLD or '') .. _BAGS[b][s].itemID .. 'x' .. _BAGS[b][s].stackCount .. ' '; _BAGS[b][s] = { } end
  C_Item.GetItemCount = function(id)
    local n = 0 for _, bag in pairs(_BAGS) do for _, x in pairs(bag) do if x.itemID == id then n = n + x.stackCount end end end return n end
  MerchantFrame = _MOCK.NewWidget('Frame', 'MerchantFrame'); MerchantFrame:Show()
  local API = CueTheCashier.API
  API.AddVendorBuy(2318, 10)   -- 4 of my own + 10 bought
  API.CreateOperation('vendor', 'Junk')
  API.SetGroupOperation(0, 'vendor', 'Junk')  -- 4444 has no AH value: kept; 10940 worth 500 > 7*120%: kept
  local g = API.CreateGroup('Junk')
  for _, id in ipairs({ 2318, 10940, 4444 }) do API.AddItemToGroup(g, id) end
""")
M.FireEvent("MERCHANT_SHOW"); M.RunTimers(1)
lua.execute("""
  _PL = #CueTheCashier.API.GetVendorSellPlan()
  local p, t = CueTheCashier.API.GetVendorSellPlan(true)
  _P = {} for _, x in ipairs(p) do _P[#_P+1] = x.itemID .. 'x' .. x.count .. ' ' .. x.why end
  _BT = CueTheCashierVendorSellButton:GetText()
  CueTheCashierVendorSellButton.__scripts.OnEnter(CueTheCashierVendorSellButton)
  _MOCK.shift = true
  CueTheCashierVendorSellButton.__scripts.OnClick(CueTheCashierVendorSellButton)
  _MOCK.shift = false
""")
M.RunTimers(5)
M.FireEvent("BAG_UPDATE_DELAYED"); M.RunTimers(1)
print("vendor plan (click / shift):", lua.eval("_PL"), lua.eval("table.concat(_P, ', ')"), "| button:", lua.eval("_BT"), "| sold:", lua.eval("_SOLD"),
      "| left on list:", lua.eval("#CueTheCashier.API.GetVendorBuys()"))
lua.execute("""
  _BAGS[0] = { { itemID = 2318, stackCount = 4 }, { itemID = 2318, stackCount = 10 } }
  _SOLD = nil
  CueTheCashier.API.SetGroupOperation(0, 'vendor', nil)
  CueTheCashier.API.AddVendorBuy(2318, 10)
""")
M.FireEvent("MERCHANT_SHOW"); M.RunTimers(1)
lua.execute("CueTheCashierVendorSellButton.__scripts.OnClick(CueTheCashierVendorSellButton)")
M.RunTimers(5); M.FireEvent("BAG_UPDATE_DELAYED"); M.RunTimers(1)
print("list only: sold", lua.eval("_SOLD"), "| own left:", lua.eval("C_Item.GetItemCount(2318)"), "| list left:", lua.eval("#CueTheCashier.API.GetVendorBuys()"))
# Blizzard's window opens after our MERCHANT_SHOW handler (seen in game, 0.30.0)
lua.execute("""
  _BAGS[0] = { { itemID = 2318, stackCount = 3 } }
  MerchantFrame:Hide(); CueTheCashierVendorSellButton:Hide()
  SlashCmdList.CRAFTMARKET('tovendor add |cffffffff|Hitem:2318::::|h[Light Leather]|h|r 3')
""")
M.FireEvent("MERCHANT_SHOW")
lua.execute("MerchantFrame:Show()")
M.RunTimers(1)
slash(lua, "tovendor")
print("late merchant window: button", lua.eval("CueTheCashierVendorSellButton:IsShown()"), lua.eval("CueTheCashierVendorSellButton:GetText()"))
check(lua, "sell to vendor")
# 0.46.1: vendor it per unit (posted lots)
lua.execute("""
  local API, Lots = CueTheCashier.API, CueTheCashier.Lots
  local bags = { [10940] = 20, [2318] = 10 }
  C_Item.GetItemCount = function(id) return bags[id] or 0 end
  -- 2318: market 6, vendor 10: AH earns nothing over a vendor -> 1 failed try is enough
  Lots.Posted(2318, 5); bags[2318] = 5
  Lots.Returned(2318, 5, true); bags[2318] = 10
  local v, why, n = API.GetRepostAdvice(2318)
  _V1 = tostring(v) .. ' / ' .. tostring(n) .. ' / ' .. tostring(why)
  -- 10940 (worth 500): a tester's case: 20 made, 10 posted, 4 sold, 6 back expired, 3 times over
  API.CreateOperation('vendor', 'Repost')
  API.SetOperationValue('vendor', 'Repost', 'repostLimit', 3)
  local rg = API.CreateGroup('Repost')
  API.AddItemToGroup(rg, 10940)
  API.SetGroupOperation(rg, 'vendor', 'Repost')
  for round = 1, 3 do
    Lots.Posted(10940, 10); bags[10940] = bags[10940] - 10
    if round == 1 then Lots.Sold(10940, 4); Lots.Returned(10940, 6, true); bags[10940] = bags[10940] + 6
    else Lots.Returned(10940, 10, true); bags[10940] = bags[10940] + 10 end
  end
  v, why, n = API.GetRepostAdvice(10940)
  _V2 = tostring(v) .. ' / ' .. tostring(n) .. ' / ' .. tostring(why) .. ' / bags ' .. bags[10940]
  -- fresh crafts don't inherit: 10 new ones
  bags[10940] = bags[10940] + 10
  v, why, n = API.GetRepostAdvice(10940)
  _V3 = tostring(v) .. ' / ' .. tostring(n)
  API.SetGroupOperation(rg, 'vendor', false)
  CueTheCashierDB.lots = nil
""")
print("0.46.1 cheap item, 5 back after 1 fail (want true / 5):", lua.eval("_V1"))
print("0.46.1 limit 3 (want true / 6: the 6 that failed 3 times):", lua.eval("_V2"))
print("0.46.1 plus 10 fresh crafts (want true / 6):", lua.eval("_V3"))
check(lua, "0.46 vendor it")
# ---------- Scenario 10: profiles and mailing (0.31.0) ----------
lua, M = new_runtime(legacy="""
CueTheCashierDB = { dbVersion = 3, realms = {}, itemInfo = {}, settings = { snipePercent = 42, debug = false },
  groups = { nextID = 4, list = { [1] = { id = 1, name = 'Old Group', priority = 50, created = 1, items = { [2318] = true, [2319] = true }, operations = {} },
    [2] = { id = 2, name = 'Old High', priority = 70, created = 2, items = { [2318] = true, [2319] = 30 }, operations = {} },
    [3] = { id = 3, name = 'Old Tie', priority = 50, created = 3, items = { [2318] = true }, operations = {} } } },
  operations = { mail = { ['To Alt'] = { target = 'Altie' } } }, customPrices = { mybase = 'market * 2' } }
""")
startup(lua, M)
lua.execute("""
  local API = CueTheCashier.API
  local function Order(item) local t = {} for _, e in ipairs(API.GetItemGroups(item)) do t[#t+1] = e.name end return table.concat(t, ',') end
  _MIG = Order(2318) .. ' / ' .. Order(2319)
  _P1 = API.GetProfile() .. ' groups=' .. #API.GetGroups() .. ' snipe=' .. tostring(CueTheCashier.ProfileSettings().snipePercent)
    .. ' custom=' .. #API.GetCustomPrices() .. ' oldkeys=' .. tostring(CueTheCashierDB.groups) .. tostring(CueTheCashierDB.settings.snipePercent)
  API.NewProfile('Alt setup')
  _P2 = API.GetProfile() .. ' groups=' .. #API.GetGroups() .. ' custom=' .. #API.GetCustomPrices()
  API.CopyProfile('EU Normal - Alliance')
  _P3 = 'after copy groups=' .. #API.GetGroups()
  API.CreateGroup('Only here')
  API.UseProfile('EU Normal - Alliance')
  _P4 = API.GetProfile() .. ' groups=' .. #API.GetGroups()
  API.UseProfile('Alt setup'); API.DeleteProfile('Alt setup')
  _P5 = API.GetProfile() .. ' ' .. table.concat(API.GetProfiles(), ',')
""")
print("priority -> rank migration (want Old High,Old Group,Old Tie / Old Group,Old High):", lua.eval("_MIG"))

for k in ["_P1","_P2","_P3","_P4","_P5"]:
    print("profile", k, lua.eval(k))
slash(lua, "")
lua.execute("CueTheCashier.MainWindow:Select('settings')")
lua.execute("""
  local page = CueTheCashier.MainWindow.tabs.settings.page
  page.profileBox:SetText('Second'); page.profileNew.__scripts.OnClick(page.profileNew)
  _P6 = CueTheCashier.API.GetProfile() .. ' / ' .. page.profileChoose:GetText()
  CueTheCashier.API.UseProfile('EU Normal - Alliance')
""")
print("profile ui:", lua.eval("_P6"))
check(lua, "profiles")
# Mailing
lua.execute("""
  local API = CueTheCashier.API
  local g = API.GetGroups()[1].id
  API.SetGroupOperation(g, 'mail', 'To Alt')
  API.SetOperationValue('mail', 'To Alt', 'keep', 2)
  _BAGS = { [0] = { { itemID = 2318, stackCount = 5 }, { itemID = 2318, stackCount = 20 }, { itemID = 2318, stackCount = 1 } } }
  C_Container.GetContainerNumSlots = function(b) return _BAGS[b] and #_BAGS[b] or 0 end
  C_Container.GetContainerItemInfo = function(b, s) return _BAGS[b] and _BAGS[b][s] end
  _ATT = {}
  C_Container.PickupContainerItem = function(b, s) _CUR = _BAGS[b][s] end
  function ClickSendMailItemButton(i) _ATT[#_ATT+1] = _CUR.itemID .. 'x' .. _CUR.stackCount; _CUR = nil end
  function GetSendMailPrice() return 30 * #_ATT end
  function ClearSendMail() _ATT = {} end
  function SendMail(to, subj) _SENT = (_SENT or '') .. to .. ':' .. table.concat(_ATT, '+') .. ' ' end
  MailFrame = _MOCK.NewWidget('Frame', 'MailFrame'); MailFrame:Show()
  SendMailFrame = _MOCK.NewWidget('Frame', 'SendMailFrame'); SendMailFrame:Show()
""")
M.FireEvent("MAIL_SHOW"); M.RunTimers(1)
lua.execute("_BT = CueTheCashierMailButton:GetText(); CueTheCashierMailButton.__scripts.OnEnter(CueTheCashierMailButton); CueTheCashierMailButton.__scripts.OnClick(CueTheCashierMailButton, 'LeftButton')")
M.FireEvent("MAIL_SEND_SUCCESS"); M.RunTimers(2)
print("mail button:", lua.eval("_BT"), "| sent:", lua.eval("_SENT"))
lua.execute("""
  _INBOX = {
    { subject = 'Auction successful: Light Leather', money = 500, items = 0, inv = 'seller' },
    { subject = 'Auction expired: Camp Tent', money = 0, items = 1 },
    { subject = 'Hello', money = 0, items = 1, cod = 100 },
    { subject = 'Auction won: Strange Dust', money = 0, items = 1, inv = 'buyer' },
  }
  AUCTION_EXPIRED_MAIL_SUBJECT = 'Auction expired: %s'; AUCTION_REMOVED_MAIL_SUBJECT = 'Auction cancelled: %s'
  function GetInboxNumItems() return #_INBOX end
  function GetInboxHeaderInfo(i) local m = _INBOX[i]; return nil, nil, 'x', m.subject, m.money, m.cod or 0, 30, m.items, false, false, false, false, false end
  function GetInboxInvoiceInfo(i) return _INBOX[i].inv end
  C_Container.GetContainerNumFreeSlots = function() return 10 end
  function AutoLootMailItem(i) _OPENED = (_OPENED or '') .. _INBOX[i].subject .. '; '; table.remove(_INBOX, i) end
  _MOCK.FireEvent('MAIL_SHOW')
""")
M.RunTimers(1)
lua.execute("_SB = 'send tab: ' .. CueTheCashierMailButton:GetText()")
lua.execute("SendMailFrame:Hide(); InboxFrame = _MOCK.NewWidget('Frame', 'InboxFrame'); InboxFrame:Show(); CueTheCashier.Mailing.Refresh()")
lua.execute("_OB = CueTheCashierMailButton:GetText(); _SB = _SB .. ' | inbox tab: ' .. _OB; CueTheCashierMailButton.__scripts.OnEnter(CueTheCashierMailButton)")
lua.execute("CueTheCashierMailButton.__scripts.OnClick(CueTheCashierMailButton, 'LeftButton')")
M.RunTimers(5)
lua.execute("_OB2 = CueTheCashierMailButton:GetText(); function TakeInboxMoney(i) _OPENED = _OPENED .. 'money:' .. _INBOX[i].subject .. '; '; table.remove(_INBOX, i) end")
lua.execute("CueTheCashierMailButton.__scripts.OnClick(CueTheCashierMailButton, 'RightButton')")
M.RunTimers(5)
lua.execute("_OB = _OB .. ' -> ' .. _OB2 .. ' -> ' .. CueTheCashierMailButton:GetText()")
slash(lua, "mail")
print("open button:", lua.eval("_OB"), "|", lua.eval("_SB"), "| opened:", lua.eval("_OPENED"), "| left:", lua.eval("#_INBOX"))
print("mail log:", [l[:120] for l in lua.eval("CueTheCashierDebugFrame and CueTheCashierDebugFrame.edit:GetText() or ''").split("\n")[-4:]])
check(lua, "mailing")
# 0.34: AH fees, Group Scan, saved searches, advanced filters
lua.execute("AuctionHouseFrame = _MOCK.NewWidget('Frame', 'AuctionHouseFrame'); AuctionHouseFrame.CloseButton = _MOCK.NewWidget('Button'); C_AuctionHouse.GetItemKeyInfo = function(k) return { isCommodity = true, itemName = 'Item' .. k.itemID } end")
lua.execute("_REALENTRY = CueTheCashier.GetItemEntry; CueTheCashier.GetItemEntry = function(self, id) return ({ [2318] = { marketValue = 40 }, [10940] = { marketValue = 5200 } })[id] end")
lua.execute("_ok, _err = pcall(CueTheCashier.API.SetCustomPrice, 'mycut', 'cut + deposit')")
lua.execute("""
  local API = CueTheCashier.API
  _F1 = API.GetAuctionCutRate() .. ' ' .. API.GetAuctionDepositRate() .. ' cut=' .. tostring(API.GetPrice(2318, 'auction.cut'))
    .. ' dep=' .. tostring(API.GetPrice(2318, 'auction.deposit')) .. ' formula=' .. tostring(API.GetPrice(2318, 'mycut'))
  UnitFactionGroup = function(u) if u == 'npc' then return nil end return 'Alliance' end
  GetSubZoneText = function() return 'Booty Bay' end
""")
M.FireEvent("AUCTION_HOUSE_SHOW"); M.RunTimers(3)
lua.execute("""
  local API = CueTheCashier.API
  _F2 = API.GetAuctionCutRate() .. ' neutral=' .. tostring(API.IsNeutralAuctionHouse()) .. ' cut=' .. tostring(API.GetPrice(2318, 'auction.cut'))
  UnitFactionGroup = function() return 'Alliance' end
  GetSubZoneText = function() return 'Trade District' end
""")
M.FireEvent("AUCTION_HOUSE_SHOW"); M.RunTimers(3)
print("fees:", lua.eval("_F1"), "|", lua.eval("_F2"), "| back:", lua.eval("CueTheCashier.API.GetAuctionCutRate()"))
lua.execute("""
  local API = CueTheCashier.API
  local g = API.CreateGroup('Shop mats')
  API.AddItemToGroup(g, 2318); API.AddItemToGroup(g, 10940)
  API.CreateOperation('shop', 'Cheap mats')
  API.SetOperationValue('shop', 'Cheap mats', 'maxPrice', 'market * 120%')
  API.SetOperationValue('shop', 'Cheap mats', 'buyUpTo', 20)
  API.SetGroupOperation(g, 'shop', 'Cheap mats')
  C_Item.GetItemCount = function(id) return id == 2318 and 5 or 0 end
  local ns = _MOCK.addons.CueTheCashier_Auctioning.ns
  AuctionHouseFrame:Show(); if not ns.CraftTrade.showingOurs then ns.CraftTrade:ShowOurs() end
  ns.CraftTrade:SelectTab(8)
  local tab = ns.ShoppingTab
  tab:Toggle('groups')
  _GS = {} for _, r in ipairs(tab.state.rows) do _GS[#_GS+1] = r.itemID .. ' need ' .. tostring(r.need) .. ' max ' .. r.maxPrice end
  table.sort(_GS); _GS = table.concat(_GS, '; ')
  _GI = tab.tab.info and tab.tab.info:GetText() or ''
""")
print("group scan:", lua.eval("_GS"), "| info:", lua.eval("_GI"))
lua.execute("""
  local ns = _MOCK.addons.CueTheCashier_Auctioning.ns
  ns.CraftTrade:SelectTab(1)
  local B = ns.BuyTab
  B.searchBox:SetText('leather'); B.minLevel:SetText('10'); B.maxLevel:SetText('20')
  _Q = nil
  C_AuctionHouse.SendBrowseQuery = function(q) _Q = q end
  C_AuctionHouse.GetBrowseResults = function() return {
    { itemKey = C_AuctionHouse.MakeItemKey(2318), minPrice = 30, totalQuantity = 5 },
    { itemKey = C_AuctionHouse.MakeItemKey(10940), minPrice = 9000, totalQuantity = 1 } } end
  B:Search()
  _BQ = 'query lvl ' .. tostring(_Q and _Q.minLevel) .. '-' .. tostring(_Q and _Q.maxLevel)
  B.SetPct = function(p) end
""")
lua.execute("""
  local B = _MOCK.addons.CueTheCashier_Auctioning.ns.BuyTab
  -- choose 100% of value: 2318 (30 <= 40) stays, 10940 (9000 > 5200) hidden
  B:Load({ text = 'leather', minLevel = 10, maxLevel = 20, maxPct = 100, filters = {} })
  _MOCK.FireEvent('AUCTION_HOUSE_BROWSE_RESULTS_UPDATED')
  _BR = #B.Searches().recent .. ' recent, shown=' .. #B.resultsBox.__dp.t
""")
lua.execute("""
  local B = _MOCK.addons.CueTheCashier_Auctioning.ns.BuyTab
  B:SaveSearch('Cheap leather')
  B:SaveSearch('Cheap leather')
  local s = B.Searches()
  _SV = #s.saved .. ' saved: ' .. s.saved[1].name .. ' = ' .. B.Describe(s.saved[1])
  B:ShowSavedMenu(CueTheCashierBuySavedButton)
  B:AskName(CueTheCashierBuySavedButton)
  _SV = _SV .. ' | name box: ' .. B.namePanel.editBox:GetText()
  B:DeleteSearch('Cheap leather')
  _SV = _SV .. ' | after delete ' .. #s.saved
""")
print("buy:", lua.eval("_BQ"), "|", lua.eval("_BR"), "|", lua.eval("_SV"))
check(lua, "0.34 fees, group scan, saved searches")
# 0.35: disenchant materials on tooltips, Destroy list, bank moves
lua.execute("""
  local gi, gii = C_Item.GetItemInfo, C_Item.GetItemInfoInstant
  _BIND = 2
  C_Item.GetItemInfo = function(id)
    if id == 9001 then return 'Green Boots', '|Hitem:9001|h[Green Boots]|h', 2, 20, 15, 'Armor', 'Leather', 1, 'INVTYPE_FEET', 1, 50, 4, 2, _BIND end
    return gi(id)
  end
  C_Item.GetItemInfoInstant = function(id)
    if id == 9001 then return id, 'Armor', 'Leather', 'INVTYPE_FEET', 1, 4, 2 end
    return gii(id)
  end
  IsPlayerSpell = function() return _ENCH end
  _ENCH = false
  GameTooltip.lines = {}; local ok, e = pcall(_MOCK.tooltipPost, GameTooltip, { id = 9001 }); _ERR = tostring(e)
  _T1 = table.concat(GameTooltip.lines, ' / ')
  _BIND = 1
  GameTooltip.lines = {}; _MOCK.tooltipPost(GameTooltip, { id = 9001 })
  _T2 = table.concat(GameTooltip.lines, ' / ')
  _ENCH = true
  GameTooltip.lines = {}; _MOCK.tooltipPost(GameTooltip, { id = 9001 })
  _T3 = table.concat(GameTooltip.lines, ' / ')
""")
print("de tooltip BoE:", lua.eval("_T1"), lua.eval("_ERR"), lua.eval("(function() local DE=CueTheCashier.Disenchant; local q,l,c = DE.ItemFacts(9001); local o = DE.Outcomes(q,l,c); return tostring(q)..','..tostring(l)..','..tostring(c)..' out '..tostring(o and #o)..' lines '..#GameTooltip.lines end)()"))
print("de tooltip soulbound, not enchanter:", lua.eval("_T2"))
print("de tooltip enchanter:", lua.eval("_T3"))
lua.execute("""
  _BAGS = { [0] = { { itemID = 9001, stackCount = 1, hyperlink = 'x' }, { itemID = 2318, stackCount = 20 } } }
  C_Container.GetContainerNumSlots = function(b) return _BAGS[b] and #_BAGS[b] or 0 end
  C_Container.GetContainerItemInfo = function(b, s) return _BAGS[b] and _BAGS[b][s] end
  C_Spell = C_Spell or {}; C_Spell.GetSpellName = function() return 'Disenchant' end
  InCombatLockdown = function() return false end
""")
slash(lua, "destroy")
print("after destroy:", list(lua.eval("_MOCK.printed").values()), list(lua.eval("_MOCK.errors").values()))
lua.execute("local b = _MOCK.addons.CueTheCashier_Destroying.ns.DestroyList.button; _D = tostring(b.__attrs and b.__attrs.macrotext) .. ' | ' .. b:GetText()")
slash(lua, "destroy list")
lua.execute("""
  local K = CueTheCashier.OneKey
  local b = K.Button()
  b.__scripts.PreClick(b)
  _OK1 = tostring(b:GetAttribute('type')) .. ' ' .. tostring(b:GetAttribute('macrotext'))
  StaticPopup_FindVisible = function(w) if _POP then return _POP end end
  StaticPopup_OnClick = function(d, i) _ACCEPTED = d.data.accept() or 'yes' end
  _POP = { data = { accept = function() _ACC = true end } }
  b.__scripts.PreClick(b)
  _OK2 = tostring(b:GetAttribute('type')) .. ' accepted=' .. tostring(_ACC)
  _POP = nil
""")
slash(lua, "macro next")
lua.execute("""
  local K = CueTheCashier.OneKey
  _BINDS = {}
  SetOverrideBindingClick = function(_, _, key, name) _BINDS[#_BINDS+1] = key end
  K.SetWheelModifier('CTRL')
  _WH = K.WheelModifier() .. ' ' .. table.concat(_BINDS, ',')
  CueTheCashierDB.settings.oneKeyWheel = true
  _WH = _WH .. ' | old true -> ' .. K.WheelModifier()
  K.SetWheelModifier('off')
  _WH = _WH .. ' | ' .. K.WheelModifier()
""")
print("wheel:", lua.eval("_WH"))
print("one key:", lua.eval("_OK1"), "|", lua.eval("_OK2"))
print("destroy:", lua.eval("_D"))
lua.execute("""
  local API = CueTheCashier.API
  local g = API.CreateGroup('Bank stuff')
  API.AddItemToGroup(g, 2318); API.AddItemToGroup(g, 10940)
  API.CreateOperation('bank', 'Keep 5')
  API.SetOperationValue('bank', 'Keep 5', 'keepInBags', 5)
  API.SetOperationValue('bank', 'Keep 5', 'takeToBags', 12)
  API.SetGroupOperation(g, 'bank', 'Keep 5')
  _BANKG = g
  NUM_BAG_SLOTS = 4; NUM_TOTAL_EQUIPPED_BAG_SLOTS = 5; NUM_BANKBAGSLOTS = 7; BANK_CONTAINER = -1
  _BAGS = { [0] = { { itemID = 2318, stackCount = 20 }, false, false },
            [-1] = { { itemID = 10940, stackCount = 8 }, false, false, false } }
  C_Container.GetContainerNumSlots = function(b) return _BAGS[b] and #_BAGS[b] or 0 end
  C_Container.GetContainerItemInfo = function(b, s) return _BAGS[b] and _BAGS[b][s] or nil end
  function C_Container.PickupContainerItem(b, s)
    if _CUR then _BAGS[b][s] = _CUR; _CUR = nil else _CUR = _BAGS[b][s]; _BAGS[b][s] = false end
  end
  function C_Container.SplitContainerItem(b, s, n)
    local it = _BAGS[b][s]; it.stackCount = it.stackCount - n; _CUR = { itemID = it.itemID, stackCount = n }
  end
  function ClearCursor() _CUR = nil end
  _REALCUR = GetCursorInfo
  function GetCursorInfo() return _CUR and 'item' or nil end
  BankFrame = _MOCK.NewWidget('Frame', 'BankFrame')
  _MOCK.FireEvent('BANKFRAME_OPENED')
  CueTheCashier.BankMoves.Start('bank', 'ops')
""")
M.RunTimers(10)
lua.execute("""
  local function Dump()
    local t = {}
    for _, b in ipairs({ 0, -1 }) do for s, it in ipairs(_BAGS[b]) do if it then t[#t+1] = b .. ':' .. it.itemID .. 'x' .. it.stackCount end end end
    return table.concat(t, ' ')
  end
  _BM1 = Dump()
  CueTheCashier.BankMoves.Start('bags', 'ops')
  _DUMP = Dump
""")
M.RunTimers(10)
lua.execute("GetCursorInfo = _REALCUR; _BM2 = _DUMP(); local b = CueTheCashier.BankMoves.button; b.__scripts.OnClick(b)")
print("bank to bank:", lua.eval("_BM1"), "| to bags:", lua.eval("_BM2"))
check(lua, "0.35 disenchant tooltip, destroy, bank")
# 0.36: accounting extras, gold history, inventory tab, cooldowns
lua.execute("_MOCK.FireEvent('MAIL_SHOW')")
M.RunTimers(2)
lua.execute("""
  local ns = _MOCK.addons.CueTheCashier_Accounting.ns
  local L = ns.Ledger
  -- repairs: at a merchant, gold goes down and no item changes
  _MONEY = 100000
  GetMoney = function() return _MONEY end
  L.StartMerchant()
  _MONEY = 99000
  L:MerchantChanged()
  -- postage
  GetSendMailPrice = function() return 60 end
  L.MailSending('Altie'); L.MailSent()
  -- trade
  GetPlayerTradeMoney = function() return 0 end
  GetTargetTradeMoney = function() return 5000 end
  ERR_TRADE_COMPLETE = 'Trade complete.'
  L.TradeShown(); L.TradeChanged(); L.InfoMessage('Trade complete.')
  -- sale mail with cut, and an expired auction
  _INBOX = {
    { subject = 'Auction successful: Light Leather', inv = { 'seller', 'Light Leather', 'Bob', 1000, 0, 0, 50, 0, 0, 5 } },
    { subject = 'Auction expired: Light Leather', item = { 'Light Leather', 2318, nil, 10 } },
  }
  AUCTION_EXPIRED_MAIL_SUBJECT = 'Auction expired: %s'; AUCTION_REMOVED_MAIL_SUBJECT = 'Auction cancelled: %s'
  function GetInboxNumItems() return #_INBOX end
  function GetInboxHeaderInfo(i) return nil, nil, 'x', _INBOX[i].subject, 0, 0, 20, 1 end
  function GetInboxInvoiceInfo(i) if _INBOX[i].inv then return unpack(_INBOX[i].inv) end end
  function GetInboxItem(i, a) if a == 1 and _INBOX[i].item then return unpack(_INBOX[i].item) end end
  L:ScanMail(); L:ScanMail()
  local byKind, income, costs = L:OtherTotals()
  local t = {}
  for k, v in pairs(byKind) do t[#t+1] = k .. '=' .. v end
  table.sort(t)
  _OT = table.concat(t, ' ') .. ' | in ' .. income .. ' out ' .. costs
  -- profit per item
  L:AddBought(2318, 'Light Leather', 10, 300, 'AH')
  local list = L:Summary()
  for _, it in ipairs(list) do if it.id == 2318 then _PI = 'avgBuy ' .. tostring(it.avgBuy) .. ' avgSell ' .. tostring(it.avgSell) .. ' resale ' .. tostring(it.resale) end end
""")
print("other:", lua.eval("_OT"))
print("profit per item:", lua.eval("_PI"))
lua.execute("CueTheCashier.MainWindow:Select('ledger')")
lua.execute("""
  local page = CueTheCashier.MainWindow.tabs.ledger.page
  for i = 3, 4 do page.viewButtons[i].__scripts.OnClick(page.viewButtons[i]) end
  _LS = page.summary:GetText()
""")
print("ledger other summary:", lua.eval("_LS"))
lua.execute("""
  local H = CueTheCashier.GoldHistory
  local key = CueTheCashier:GetAuctionKey()
  local today = H.DayStart()
  H.Record(key, 'Mainchar', 100000)
  CueTheCashierDB.goldHistory[key]['Mainchar'][today - 2 * 86400] = 50000
  CueTheCashierDB.goldHistory[key]['Altie'] = { [today - 1 * 86400] = 20000 }
  local s = H.Series(4)
  local t = {} for _, p in ipairs(s) do t[#t+1] = tostring(p.copper) end
  _GS = table.concat(t, ',')
  s = H.Series(4, 'Altie')
  t = {} for _, p in ipairs(s) do t[#t+1] = tostring(p.copper) end
  _GS = _GS .. ' | Altie ' .. table.concat(t, ',')
""")
lua.execute("CueTheCashier.MainWindow:Select('gold')")
print("gold series:", lua.eval("_GS"))
lua.execute("""
  local ns = _MOCK.addons.CueTheCashier_Crafting.ns
  local server = CueTheCashier.API.GetServerKey()
  ns.db.chars['Altie - ' .. server] = { profs = {}, known = {}, inv = { bags = { [2318] = 3 }, bank = { [10940] = 7 }, mail = {}, auctions = { [2318] = 2 } },
    cooldowns = { [999] = { name = 'Transmute: Arcanite', readyAt = time() - 10 } } }
  local rows, sum = ns.InventoryTab.Rows('Altie')
  local t = {} for _, r in ipairs(rows) do t[#t+1] = r.id .. ' bags ' .. r.bags .. ' bank ' .. r.bank .. ' auc ' .. r.auctions .. ' total ' .. r.total end
  table.sort(t)
  _IV = table.concat(t, '; ') .. ' | chars ' .. #ns.InventoryTab.Characters()
  C_TradeSkillUI = C_TradeSkillUI or {}
  C_TradeSkillUI.GetAllRecipeIDs = function() return { 555 } end
  C_TradeSkillUI.GetRecipeCooldown = function(id) return 3600 * 20, true, 0, 0 end
  C_TradeSkillUI.GetRecipeInfo = function(id) return { name = 'Mooncloth' } end
  ns.Cooldowns.Scan()
  local t2 = {} for _, e in ipairs(ns.Cooldowns.All()) do t2[#t2+1] = e.name .. '@' .. e.char .. (e.readyAt <= time() and ' ready' or ' later') end
  _CD = table.concat(t2, ', ')
  ns.Cooldowns.ReportReady()
""")
lua.execute("CueTheCashier.MainWindow:Select('inventory')")
lua.execute("CueTheCashier.MainWindow:Select('overview')")
print("inventory:", lua.eval("_IV"), "| cooldowns:", lua.eval("_CD"))
check(lua, "0.36 accounting, gold, inventory, cooldowns")
# 0.37: server rules, sale rate, skins
lua.execute("""
  local CM = CueTheCashier
  Enum.GameRule = { HardcoreRuleset = 1, RPRuleset = 2, PvPRuleset = 3 }
  _RULES = {}
  C_GameRules.IsGameRuleActive = function(r) return _RULES[r] or false end
  local t = {}
  t[#t+1] = CM.ServerType()
  _RULES = { [3] = true }; t[#t+1] = CM.ServerType()
  _RULES = { [2] = true, [3] = true }; t[#t+1] = CM.ServerType()
  _RULES = { [1] = true }; t[#t+1] = CM.ServerType()
  _RULES = {}
  CM.RecordServer()
  _SR = table.concat(t, ',') .. ' | name ' .. CM.ServerName() .. ' | old ' .. CM.OldServerName()
  -- a PvP server with number 4: old name "EU Preset 4", new "EU PvP"
  C_GameRules.GetForeverExperiencePreset = function() return 4 end
  _RULES = { [3] = true }
  CueTheCashierDB.realms['EU Preset 4 - Alliance'] = { lastScan = 5, items = {} }
  CM.MoveRenamedServerData()
  CM.RecordServer()
  _SR = _SR .. ' | pvp key ' .. CM:GetAuctionKey() .. ' moved ' .. tostring(CueTheCashierDB.realms['EU PvP - Alliance'] and CueTheCashierDB.realms['EU PvP - Alliance'].lastScan)
  -- without the rule API the saved number still names it
  local f = C_GameRules.IsGameRuleActive; C_GameRules.IsGameRuleActive = nil
  _SR = _SR .. ' | learned ' .. CM.ServerName()
  C_GameRules.IsGameRuleActive = f
  C_GameRules.GetForeverExperiencePreset = function() return 1 end
  _RULES = {}
  local i = CM.API.GetServerInfo()
  _SR = _SR .. ' | info ' .. tostring(i.id) .. ' ' .. tostring(i.type)
""")
print("server rules:", lua.eval("_SR"))
lua.execute("""
  CueTheCashier.GetItemEntry = _REALENTRY
  local L = _MOCK.addons.CueTheCashier_Accounting.ns.Ledger
  L:AddSold(2318, 'Light Leather', 5, 900, 'AH')
  L:AddSold(2318, 'Light Leather', 5, 900, 'AH')
  local n = L:SaleRates()
  local rate, from = CueTheCashier.API.GetSaleRate(2318)
  _RATE = n .. ' items, 2318 = ' .. tostring(rate) .. ' (' .. tostring(from) .. ')'
  GameTooltip.lines = {}; _MOCK.tooltipPost(GameTooltip, { id = 2318 })
  for _, l in ipairs(GameTooltip.lines) do if l:find('Sale rate') then _RATE = _RATE .. ' | ' .. l end end
""")
print("sale rate:", lua.eval("_RATE"))
lua.execute("""
  local S = CueTheCashier.Skins
  S:Set('Dark')
  local tex = { SetColorTexture = function(self, r, g, b, a) self.c = r .. ',' .. g .. ',' .. b .. ',' .. a end }
  S:Paint(tex, 'highlight'); local h = tex.c
  S:Stripe(tex, 2); local st = tex.c
  S:Register('Half', { colors = { highlight = { 0, 1, 0, 0.2 } } })
  S:Set('Half'); S:Paint(tex, 'selected')
  _SK = 'dark hl ' .. h .. ' stripe ' .. st .. ' | partial skin selected ' .. tex.c .. ' button ' .. S:Get().buttonTemplate
  S:Set('Blizzard')
""")
lua.execute("CueTheCashier.MainWindow:Select('settings')")
print("skins:", lua.eval("_SK"))
slash(lua, "realm")
check(lua, "0.37 server rules, sale rate, skins")
# ---------- 0.40: placement (fake frames with rects) ----------
lua.execute("""
  local function F(name, l, b, w, h, parent, opts)
    opts = opts or {}
    local f = { name = name, l = l, b = b, w = w, h = h, parent = parent, kids = {}, shown = true, points = {} }
    function f:GetRect() return self.l, self.b, self.w, self.h end
    function f:GetEffectiveScale() return 1 end
    function f:GetEffectiveAlpha() return 1 end
    function f:IsVisible() return self.shown end
    function f:IsShown() return self.shown end
    function f:IsMouseEnabled() return opts.mouse ~= false end
    function f:IsObjectType() return false end
    function f:GetParent() return self.parent end
    function f:GetName() return self.name end
    function f:GetChildren() return unpack(self.kids) end
    function f:GetNumPoints() return #self.points end
    function f:GetPoint(i) local p = self.points[i]; return p[1], p[2] end
    function f:ClearAllPoints() self.points = {} end
    function f:SetPoint(p, rel, rp, x, y)
      self.points[#self.points + 1] = { p, rel }
      -- tiny layout: TOPRIGHT of host inside, or under it
      if rp == 'TOPRIGHT' then self.l, self.b = rel.l + rel.w + x - self.w, rel.b + rel.h + y - self.h
      elseif rp == 'BOTTOMRIGHT' then self.l, self.b = rel.l + rel.w + x - self.w, rel.b + y - self.h end
    end
    if parent then table.insert(parent.kids, f) end
    return f
  end
  local oldUI = UIParent
  local ui = F('UIParent', 0, 0, 2000, 1200)
  UIParent = ui
  local host = F('MerchantFrame', 100, 300, 400, 500, ui)
  local theirs = F('OtherAddonButton', 360, 750, 120, 22, host) -- top right, where ours wants to go
  local ours = F(nil, 0, 0, 130, 22, host)
  local i, free = CueTheCashier.Place.Check(ours, host, {
    { 'TOPRIGHT', host, 'TOPRIGHT', -12, -30 },
    { 'TOPRIGHT', host, 'BOTTOMRIGHT', -12, -2 } }, { name = 'test' })
  _PL = 'spot ' .. tostring(i) .. ' free ' .. tostring(free)
  theirs.shown = false
  i, free = CueTheCashier.Place.Check(ours, host, {
    { 'TOPRIGHT', host, 'TOPRIGHT', -12, -30 },
    { 'TOPRIGHT', host, 'BOTTOMRIGHT', -12, -2 } }, { name = 'test' })
  _PL = _PL .. ' | their button hidden: spot ' .. tostring(i) .. ' free ' .. tostring(free)
  -- a docked panel of another addon, anchored to the window (not inside it)
  theirs.shown = true; theirs.l = 0; theirs.b = 0
  local dock = F('OtherDock', 100, 180, 400, 120, ui)
  dock.points = { { 'TOP', host } }
  i, free = CueTheCashier.Place.Check(ours, host, {
    { 'TOPRIGHT', host, 'BOTTOMRIGHT', -12, -2 },
    { 'TOPRIGHT', host, 'TOPRIGHT', -12, -30 } }, { name = 'test' })
  _PL = _PL .. ' | docked panel below: spot ' .. tostring(i) .. ' free ' .. tostring(free)
  UIParent = oldUI
""")
print("placement (want spot 2 free true | spot 1 free true | spot 2 free true):", lua.eval("_PL"))
check(lua, "0.40 placement")
lua.execute("""
  local function F(name, l, b, w, h, parent)
    local f = { name = name, l = l, b = b, w = w, h = h, parent = parent, kids = {}, shown = true }
    function f:GetRect() return self.l, self.b, self.w, self.h end
    function f:GetEffectiveScale() return 1 end
    function f:GetEffectiveAlpha() return 1 end
    function f:IsVisible() return self.shown end
    function f:IsShown() return self.shown end
    function f:IsMouseEnabled() return true end
    function f:IsObjectType() return false end
    function f:GetParent() return self.parent end
    function f:GetName() return self.name end
    function f:GetChildren() return unpack(self.kids) end
    function f:ClearAllPoints() end
    function f:SetPoint(p, rel, rp, x, y)
      -- CENTER / LEFT / RIGHT / TOPLEFT / TOPRIGHT of the screen
      local W, H = 2000, 1200
      if p == 'CENTER' then self.l, self.b = W / 2 + x - self.w / 2, H / 2 + y - self.h / 2
      elseif p == 'LEFT' then self.l, self.b = x, H / 2 + y - self.h / 2
      elseif p == 'RIGHT' then self.l, self.b = W + x - self.w, H / 2 + y - self.h / 2
      elseif p == 'TOPLEFT' then self.l, self.b = x, H + y - self.h
      elseif p == 'TOPRIGHT' then self.l, self.b = W + x - self.w, H + y - self.h end
    end
    if parent then table.insert(parent.kids, f) end
    return f
  end
  local oldUI = UIParent
  local ui = F('UIParent', 0, 0, 2000, 1200)
  UIParent = ui
  local layer = F('ElvUIParent', 0, 0, 2000, 1200, ui) -- full-screen layer: its children count
  local theirs = F('ProfAddonWindow', 1150, 350, 500, 500, layer) -- where spot 1 (center +300) opens
  local ours = F('CueTheCashierTaskListFrame', 0, 0, 360, 450, ui)
  local i, free = CueTheCashier.Place.Window(ours, { name = 'Task List' })
  _PW = 'spot ' .. tostring(i) .. ' free ' .. tostring(free)
  theirs.shown = false
  i, free = CueTheCashier.Place.Window(ours, { name = 'Task List' })
  _PW = _PW .. ' | closed: spot ' .. tostring(i) .. ' free ' .. tostring(free)
  theirs.shown = true; theirs.l, theirs.b, theirs.w, theirs.h = 0, 0, 1000, 1150 -- left half
  F('OtherWindow', 1000, 0, 1000, 1150, layer) -- right half
  i, free = CueTheCashier.Place.Window(ours, { name = 'Task List' })
  _PW = _PW .. ' | no room: free ' .. tostring(free)
  UIParent = oldUI
""")
print("window placement (want spot 2 free true | spot 1 free true | no room: free false):", lua.eval("_PW"))
check(lua, "0.53 window placement")
# ---------- 0.41: old saved variable names are adopted ----------
lua, M = new_runtime(legacy="""
CraftMarketDB = { dbVersion = 3, realms = { ["EU Normal - Alliance"] = { lastScan = 1699990000, items = {
  [2318] = { minBuyout = 37, marketValue = 40, seenInLastScan = true } } } }, settings = { skin = "Blizzard" }, itemInfo = {} }
CraftMarketAccountingDB = { ledger = { x = 1 } }
""")
startup(lua, M)
lua.execute("""
  _AD = 'old core nil: ' .. tostring(CraftMarketDB == nil) .. ', price 2318: ' .. tostring(CueTheCashier:GetMinBuyout(2318))
  CueTheCashier.AdoptOldSaved('CueTheCashierAccountingDB')
  _AD = _AD .. ', ledger moved: ' .. tostring(CueTheCashierAccountingDB and CueTheCashierAccountingDB.ledger.x) .. ', old ledger nil: ' .. tostring(CraftMarketAccountingDB == nil)
  _AD = _AD .. ', fresh hint: ' .. tostring(CueTheCashier.freshDB)
  _AD = _AD .. ', old export imports: ' .. tostring((CueTheCashier.API.ImportGroups('CraftMarket groups 1\\ngroup: Old; priority 60\\nitems: 2318@70')))
""")
print("adopt old saved:", lua.eval("_AD"))
check(lua, "0.41 old saved variables")
print("TOTAL ERRORS:", TOTAL_ERR)

# ---------- Scenario 0.42: defaults, base operations, None, list order, supply, timer ----------
lua, M = new_runtime()
startup(lua, M)
lua.execute("""
  local API = CueTheCashier.API
  _B = {}
  for _, k in ipairs({ 'post', 'shop', 'craft', 'mail', 'vendor', 'bank' }) do
    _B[#_B+1] = k .. '=' .. tostring((API.GetGroupOperation(0, k)))
  end
  _UC = API.GetOperation('post', 'Base').undercut
  _MP = API.GetOperation('craft', 'Base').minProfit .. ' max ' .. API.GetOperation('craft', 'Base').maxCraft
  _VS = tostring(API.GetOperation('vendor', 'Base').sell)
  local g = API.CreateGroup('Mats')
  API.AddItemToGroup(g, 2318)
  _G0 = tostring((API.GetItemOperation(4444, 'post'))) .. '/' .. tostring((API.GetItemOperation(4444, 'mail')))
  _G1 = tostring((API.GetItemOperation(2318, 'post')))
  API.SetGroupOperation(g, 'post', false)
  _G2 = tostring((API.GetItemOperation(2318, 'post')))
  local sub = API.CreateGroup('Sub', g)
  API.AddItemToGroup(sub, 2318)
  _G3 = tostring((API.GetItemOperation(2318, 'post')))
  -- deleting Base stays deleted after a reload of the profile table
  API.DeleteOperation('mail', 'Base')
  _G4 = tostring(API.GetOperation('mail', 'Base'))
  -- supply from a scan
  CueTheCashier.Data:Record({ [2318] = { prices = { 10, 5, 11, 5, 15, 10, 40, 100 }, sellers = 1 } }, 'full', 4)
  local a, b = API.GetAuctionSupply(2318, 12)
  local c = API.GetAuctionSupply(2318, 15)
  local d = API.GetAuctionSupply(2318, 9)
  local e = API.GetAuctionSupply(2318, 1000)
  _SUP = table.concat({ tostring(a), tostring(b), tostring(c), tostring(d), tostring(e) }, ' ')
  _NAME = tostring(API.GetItemName(2318))
""")
lua.execute("""
  SendMailFrame = _MOCK.NewWidget('Frame', 'SendMailFrame'); SendMailFrame:Show()
  SendMailNameEditBox = _MOCK.NewWidget('EditBox', 'SendMailNameEditBox')
  CueTheCashierDB.gold = { [CueTheCashier:GetAuctionKey()] = { Altie = 5, Mainchar = 9 } }
  SendMail = SendMail or function() end
  CueTheCashier.MailTo.Update()
  _MT1 = tostring(CueTheCashierMailToButton ~= nil)
""")
lua.execute("if SendMail then SendMail('Bob Smith', 'hi', '') end")
M.FireEvent("MAIL_SEND_SUCCESS")
print("0.42.3 mail arrow made:", lua.eval("_MT1"), "| recent:", lua.eval("table.concat(CueTheCashierDB.recentMail and CueTheCashierDB.recentMail[CueTheCashier:GetAuctionKey()] or {}, ',')"))
print("0.42 base ops:", lua.eval("table.concat(_B, ' ')"), "| undercut", lua.eval("_UC"), "| craft", lua.eval("_MP"), "| vendor sell", lua.eval("_VS"))
print("0.42.1 ungrouped post/mail (want Base/nil):", lua.eval("_G0"))
print("0.42 none:", lua.eval("_G1"), lua.eval("_G2"), lua.eval("_G3"), "| deleted mail Base:", lua.eval("_G4"))
print("0.42 supply (<=12, exact, <=15, <=9, all):", lua.eval("_SUP"), "| name:", lua.eval("_NAME"))
check(lua, "0.42 defaults and base operations")
# ---------- 0.63.0: Buy Reagents one purchase at a time, "busy" retried ----------
lua.execute("""
  local ns = _MOCK.addons.CueTheCashier_Crafting.ns
  local out = {}
  MerchantFrame = MerchantFrame or _MOCK.NewWidget('Frame', 'MerchantFrame')
  MerchantFrame:Show()
  GetMerchantItemID = function() return 2320 end
  GetMerchantItemMaxStack = function() return 20 end
  ns.db.merchantGap = nil
  local calls, sent = 0, {}
  BuyMerchantItem = function(i, n)
    calls = calls + 1
    if calls == 2 or calls == 3 then
      _MOCK.FireEvent('UI_ERROR_MESSAGE', 51, 'That object is busy.')  -- not bought
    else
      sent[#sent + 1] = n
      _MOCK.money = (_MOCK.money or 100000) - 10 * n
    end
  end
  local plan = { { index = 1, itemID = 2320, want = 45, bundle = 1, price = 10, buys = 45, cost = 450 } }
  ns.Merchant.Buy(plan)
  out[#out + 1] = 'first sent at once ' .. #sent
  ns.Merchant.Buy(plan)
  _MOCK.RunTimers(20)
  out[#out + 1] = 'bought ' .. table.concat(sent, '+') .. ' in ' .. calls .. ' calls'
  out[#out + 1] = 'gap ' .. tostring(ns.db.merchantGap) .. ' busy now ' .. tostring(ns.Merchant.IsBuying())
  -- closing the merchant stops a run
  calls, sent = 0, {}
  ns.Merchant.Buy(plan)
  MerchantFrame:Hide()
  _MOCK.RunTimers(20)
  out[#out + 1] = 'closed after ' .. #sent .. ' running ' .. tostring(ns.Merchant.IsBuying())
  _MOCK.money = nil
  _OUT63 = table.concat(out, ' | ')
""")
print("0.63 merchant:", lua.eval("_OUT63"))
check(lua, "0.63 merchant buy busy")
# ---------- 0.64.0: measured merchant pacing, DE material price = lower of latest and average ----------
lua.execute("""
  local ns = _MOCK.addons.CueTheCashier_Crafting.ns
  local CM = CueTheCashier
  local out = {}
  MerchantFrame:Show()
  -- 0.66.0: the 0.63/0.64 saved pace is cleared once; the gap starts at 0
  ns.db.merchantGap = 0.4
  ns.db.vendorPaceCleared = nil
  ns.Char().merchantPace = { avg = 0.3, busy = 0.2, n = 3 }
  ns.Char().vendorGap = nil
  local calls, waits = 0, {}
  local after = C_Timer.After
  C_Timer.After = function(d, f) if d >= 0.01 and d < 0.2 and f ~= nil then waits[#waits + 1] = ('%.2f'):format(d) end return after(d, f) end
  local texts = {}
  BuyMerchantItem = function(i, n)
    calls = calls + 1
    local btn = ns.Merchant.Button()
    texts[#texts + 1] = btn and (btn:GetText() .. (btn.spinner and btn.spinner:IsShown() and '*' or '')) or 'no button'
    _MOCK.now = (_MOCK.now or 0) + 0.3   -- items arrive 0.3 s after the click
    if calls == 3 then
      _MOCK.FireEvent('UI_ERROR_MESSAGE', 51, 'That object is busy.')
    else
      _MOCK.money = (_MOCK.money or 100000) - 10 * n
    end
  end
  local plan = { { index = 1, itemID = 2320, want = 60, bundle = 1, price = 10, buys = 60, cost = 600 } }
  ns.Merchant.Buy(plan)
  _MOCK.RunTimers(40)
  C_Timer.After = after
  out[#out + 1] = ('calls %d gap %d ms old pace %s old gap %s'):format(calls, math.floor(ns.Merchant.Gap() * 1000 + 0.5),
    tostring(ns.Char().merchantPace), tostring(ns.db.merchantGap))
  out[#out + 1] = 'waits ' .. table.concat(waits, ',')
  local btn = ns.Merchant.Button()
  out[#out + 1] = 'button while buying ' .. table.concat(texts, ',') .. ' after ' .. tostring(btn and btn:GetText()) .. ' wheel ' .. tostring(btn and btn.spinner and btn.spinner:IsShown())
  out[#out + 1] = 'running ' .. tostring(ns.Merchant.IsBuying()) .. ' countdown ' .. tostring(ns.Merchant.countdown:IsRunning())
  -- 500 ms cap
  ns.Char().vendorGap = 2
  out[#out + 1] = 'cap ' .. ns.Merchant.Gap()
  _MOCK.money = nil
  -- Disenchant material price
  local DE = CM.Disenchant
  local ga, ge = CM.Data.GetAverage, CM.GetItemEntry
  local avg, entry
  CM.Data.GetAverage = function() return avg end
  CM.GetItemEntry = function() return entry end
  avg, entry = 30000, { minBuyout = 18400, marketValue = 25000 }; out[#out + 1] = 'fell ' .. tostring(DE.MaterialPrice(1))
  avg, entry = 15000, { minBuyout = 18400 }; out[#out + 1] = 'rose ' .. tostring(DE.MaterialPrice(1))
  avg, entry = nil, { minBuyout = 18400 }; out[#out + 1] = 'no avg ' .. tostring(DE.MaterialPrice(1))
  avg, entry = 15000, nil; out[#out + 1] = 'no scan ' .. tostring(DE.MaterialPrice(1))
  avg, entry = nil, { marketValue = 22000 }; out[#out + 1] = 'market only ' .. tostring(DE.MaterialPrice(1))
  -- rare results (under 5% by default) count as nothing
  local fo, fi = DE.Outcomes, DE.ItemFacts
  DE.ItemFacts = function() return 3, 60, 4 end
  DE.Outcomes = function() return { { 14344, 0.995, 1, 1 }, { 20725, 0.005, 1, 1 } } end
  avg = nil
  CM.GetItemEntry = function(_, id) return { minBuyout = id == 20725 and 1000000 or 18400 } end
  local ps = CM.ProfileSettings()
  ps.deMinChance = nil; out[#out + 1] = 'nexus skipped ' .. tostring(DE.Value(1))
  ps.deMinChance = 0; out[#out + 1] = 'all counted ' .. tostring(DE.Value(1))
  ps.deMinChance = nil
  DE.Outcomes = function() return { { 1, 0.75, 1, 1 }, { 2, 0.2, 1, 1 }, { 3, 0.05, 1, 1 } } end
  CM.GetItemEntry = function() return { minBuyout = 100 } end
  out[#out + 1] = 'shard at 5% kept ' .. tostring(DE.Value(1))
  DE.Outcomes, DE.ItemFacts = fo, fi
  CM.Data.GetAverage, CM.GetItemEntry = ga, ge
  _OUT64 = table.concat(out, ' | ')
""")
print("0.64/0.66 pacing + DE price (want calls 4, gap 40 ms (2 clean at 0, busy +50, clean -10), old pace nil, old gap nil; waits = 0.05 checks only plus the retry 0.05 after busy, no wait after clean buys at gap 0; not running; cap 0.5; fell 18400 rose 15000 no avg 18400 no scan 15000 market only 22000; nexus skipped 18308 all counted 23308 shard at 5% kept 100):", lua.eval("_OUT64"))
check(lua, "0.64 merchant pacing and DE price")
print("TOTAL ERRORS (all):", TOTAL_ERR)

# ---------- Scenario 0.65: deposits and gold mails in the Ledger ----------
lua, M = new_runtime()
startup(lua, M)
lua.execute("""
  local CM, API = CueTheCashier, CueTheCashier.API
  C_AddOns.LoadAddOn('CueTheCashier_Accounting')
  local ns = _MOCK.addons.CueTheCashier_Accounting.ns
  local L = ns.Ledger
  local out = {}
  -- an old expired line from before 0.65.0 stays as it is
  L:AddOther('Expired', -7, '1 x Old Thing (deposit, estimate)')
  -- two posts go up with their deposits (one only estimated)
  CM.Posted.Add(2318, 5, 100, 1, 30)
  CM.Posted.Add(2319, 2, 400, 1, 12, true)
  _MOCK.FireEvent('AUCTION_HOUSE_AUCTION_CREATED', 11)
  _MOCK.FireEvent('AUCTION_HOUSE_AUCTION_CREATED', 12)
  _MOCK.FireEvent('AUCTION_HOUSE_AUCTION_CREATED', 13) -- nothing open: nothing
  AUCTION_EXPIRED_MAIL_SUBJECT = 'Auction expired: %s'; AUCTION_REMOVED_MAIL_SUBJECT = 'Auction cancelled: %s'
  CM.API.FindItemID = function(name) return ({ ['Light Leather'] = 2318, ['Medium Leather'] = 2319, ['Rugged Leather'] = 8170 })[name] end
  _INBOX = {
    -- sale of the first post: 500 bid, 25 cut, 30 deposit back -> 505 in the mail
    { subject = 'Auction successful: Light Leather', money = 505, inv = { 'seller', 'Light Leather', 'Bob', 500, 0, 30, 25, 0, 0, 0, 5 } },
    -- a sale posted before 0.65.0; no deposit in the invoice, the mail money tells
    { subject = 'Auction successful: Rugged Leather', money = 211, inv = { 'seller', 'Rugged Leather', 'Ann', 200, 0, 0, 10, 0, 0, 0, 1 } },
    -- the second post expired: its deposit was already counted
    { subject = 'Auction expired: Medium Leather', money = 0, item = { 'Medium Leather', 2319, nil, 2 } },
    -- gold from an alt and an outbid refund
    { subject = 'Gold', sender = 'Altchar', money = 1000 },
    { subject = 'Outbid on Strange Dust', sender = 'Auction House', money = 250 },
    -- COD mail: not money in
    { subject = 'Pay me', sender = 'Bob', money = 0, cod = 50, item = { 'Light Leather', 2318, nil, 1 } },
  }
  function GetInboxNumItems() return #_INBOX end
  function GetInboxHeaderInfo(i) local m = _INBOX[i]; return nil, nil, m.sender or 'x', m.subject, m.money or 0, m.cod or 0, 20, m.item and 1 or 0 end
  function GetInboxInvoiceInfo(i) if _INBOX[i].inv then return unpack(_INBOX[i].inv) end end
  function GetInboxItem(i, a) if a == 1 and _INBOX[i].item then return unpack(_INBOX[i].item) end end
  L:ScanMail(); L:ScanMail() -- read twice: counted once
  local d = L:Data()
  local lines = {}
  for _, l in ipairs(d.other) do lines[#lines + 1] = l.kind .. ' ' .. l.money .. (l.lost and (' lost ' .. l.lost) or '') end
  out[#out + 1] = table.concat(lines, ', ')
  local all, sales, income = L:Received(L:Today())
  local mailGold = 0
  for _, m in ipairs(_INBOX) do mailGold = mailGold + (m.money or 0) end
  out[#out + 1] = ('received %d = sales %d + income %d; mail gold %d'):format(all, sales, income, mailGold)
  local _, total = L:Summary(L:Today())
  out[#out + 1] = 'profit ' .. total.profit
  local stats = L.SaleStats(d)
  out[#out + 1] = 'deposit lost 2319 ' .. tostring(stats.items[2319] and stats.items[2319][6])
  -- gold mailed to an alt is a cost
  GetSendMailPrice = function() return 30 end
  GetSendMailMoney = function() return 400 end
  L.MailSending('Altchar'); L.MailSent()
  out[#out + 1] = 'sent: ' .. d.other[#d.other - 1].kind .. ' ' .. d.other[#d.other - 1].money .. ', ' .. d.other[#d.other].kind .. ' ' .. d.other[#d.other].money
  GameTooltip.lines = {}; CM.SendMessage('CM_MINIMAP_TOOLTIP', GameTooltip)
  for _, l in ipairs(GameTooltip.lines) do if tostring(l):find('Received') then out[#out + 1] = 'tooltip ' .. tostring(l) end end
  _OUT65 = table.concat(out, ' | ')
""")
print("0.65 ledger deposits + mail gold (want old Expired -7 kept, Deposit -30, Deposit -12, AH cut -25, Deposit back 30, AH cut -10, Deposit -21, Deposit back 21, Expired 0 lost 12, Mail gold 1000, Mail gold 250; received = mail gold 1966; profit 665):", lua.eval("_OUT65"))
check(lua, "0.65 ledger deposits")
print("TOTAL ERRORS (all):", TOTAL_ERR)

# ---------- Scenario 0.43: own sale numbers on all servers, region prices ----------
lua, M = new_runtime()
startup(lua, M)
lua.execute("""
  local now = time()
  CueTheCashierDB.realms['EU PvP - Horde'] = { lastScan = now, items = {
    [2318] = { minBuyout = 50, marketValue = 60, lastSeen = now - 3600, month = { market = 58, min = 48, n = 5 } } } }
  CueTheCashierDB.realms['US Normal - Alliance'] = { lastScan = now, items = {
    [2318] = { minBuyout = 9999, marketValue = 9999, lastSeen = now } } }
  CueTheCashierDB.realms['EU Roleplay - Alliance'] = { lastScan = now, items = {
    [2318] = { minBuyout = 1, marketValue = 1, lastSeen = now - 40 * 86400 } } }
  CueTheCashier.Data:Record({ [2318] = { prices = { 40, 10, 44, 10 }, sellers = 2 } }, 'full', 2)
  C_AddOns.LoadAddOn('CueTheCashier_Accounting')
  local ns = _MOCK.addons.CueTheCashier_Accounting.ns
  local L = ns.Ledger
  L:AddSold(2318, 'Light Leather', 10, 380, 'AH')
  L:AddSold(2318, 'Light Leather', 10, 420, 'AH')
  L:AddOther('Expired', -2, '5 x Light Leather (deposit, estimate)')
  ns.db.ledger['EU PvP - Horde'] = { bought = {}, mails = {}, other = {
      { t = now - 86400 * 9, kind = 'Expired', money = 0, note = '5 x Light Leather (deposit, estimate)' } },
    sold = { { t = now - 86400 * 9, id = 2318, name = 'Light Leather', qty = 20, money = 1000, source = 'AH', char = 'Z' } } }
  ns.db.ledger['US Normal - Alliance'] = { bought = {}, mails = {}, other = {},
    sold = { { t = now, id = 2318, name = 'Light Leather', qty = 99, money = 99999, source = 'AH', char = 'Q' } } }
  _N = L:SaleRates()
  local API = CueTheCashier.API
  local out = {}
  for _, k in ipairs({ 'sale.rate', 'sale.perday', 'sale.avg', 'region.market', 'region.min', 'region.salerate', 'region.perday', 'region.saleavg' }) do
    out[#out+1] = k .. '=' .. tostring(API.GetPrice(2318, k)) .. ' [' .. tostring(API.FormatSourceValue(k, API.GetPrice(2318, k))) .. ']'
  end
  _SRC = table.concat(out, ' ')
  _F = tostring(API.EvaluatePrice('regionmarket * salerate', 2318)) .. ' / ' .. tostring(API.EvaluatePrice('first(regionsaleavg, 1g)', 2318))
  local r = API.GetRegionStats(2318)
  _R = 'servers ' .. r.servers .. ' (' .. table.concat(r.keys, ', ') .. ') other ' .. tostring(r.otherServers)
  GameTooltip.lines = {}; _MOCK.tooltipPost(GameTooltip, { id = 2318 })
  _TT = table.concat(GameTooltip.lines, ' || ')
  CueTheCashierAppData = { time = now, region = { EU = { [2318] = { market = 77, saleRate = 0.9 } } } }
  local a = API.GetRegionStats(2318)
  _APP = tostring(a.market) .. ' ' .. tostring(a.rate) .. ' ' .. tostring(a.fromApp) .. ' min ' .. tostring(a.min)
  CueTheCashierAppData = nil
  -- No sale data and no prices: nothing
  _NONE = tostring(API.GetRegionStats(123456)) .. ' ' .. tostring(API.GetPrice(123456, 'sale.rate'))
""")
print("0.43 rated items here:", lua.eval("_N"))
print("0.43 sources:", lua.eval("_SRC"))
print("0.43 formulas (regionmarket*salerate, regionsaleavg):", lua.eval("_F"))
print("0.43 region:", lua.eval("_R"))
print("0.43 tooltip:", lua.eval("_TT"))
print("0.43 app data:", lua.eval("_APP"), "| unknown item:", lua.eval("_NONE"))
slash(lua, "region 2318"); slash(lua, "price 2318"); slash(lua, "sources 2318")
check(lua, "0.43 sale and region")
print("TOTAL ERRORS (all):", TOTAL_ERR)

# ---------- Scenario 0.44: shared commodity prices across server types ----------
lua, M = new_runtime()
startup(lua, M)
lua.execute("""
  local CM, API = CueTheCashier, CueTheCashier.API
  local out = {}
  local function P(s) out[#out+1] = s end
  CueTheCashierDB.itemInfo[9999] = { name = 'Sword', stack = 1 }
  CM.Data:Record({ [2318] = { prices = { 40, 10 }, sellers = 1 }, [9999] = { prices = { 5000, 1 }, sellers = 1 } }, 'full', 2)
  local sk = CM.SharedKey()
  P('key ' .. sk)
  P('shared has 2318 ' .. tostring(CueTheCashierDB.realms[sk].items[2318] ~= nil) .. ', 9999 ' .. tostring(CueTheCashierDB.realms[sk].items[9999] ~= nil))
  P('own has both ' .. tostring(CM:GetRealmData().items[2318] ~= nil and CM:GetRealmData().items[9999] ~= nil))
  P('shared history ' .. tostring(#CM.Data:History()[sk][2318]))
  -- another server type
  local real = CM.GetAuctionKey
  CM.GetAuctionKey = function() return 'EU PvP - Horde' end
  P('PvP sees 2318 ' .. tostring(API.GetPrice(2318, 'auction.min')) .. ', sword ' .. tostring(API.GetPrice(9999, 'auction.min')))
  -- older data from before 0.44 on Roleplay, newer than the shared copy
  _MOCK.now = _MOCK.now + 100
  CueTheCashierDB.realms['EU Roleplay - Alliance'] = { lastScan = _MOCK.now, items = { [2318] = { minBuyout = 33, lastSeen = _MOCK.now } } }
  P('newest wins ' .. tostring(API.GetPrice(2318, 'auction.min')))
  _MOCK.now = _MOCK.now + 100
  CM.Data:Record({ [2318] = { prices = { 55, 10 }, sellers = 1 } }, 'test', 1)
  P('after PvP scan ' .. tostring(API.GetPrice(2318, 'auction.min')))
  CueTheCashierDB.settings.sharedCommodities = false
  P('off: PvP own ' .. tostring(API.GetPrice(2318, 'auction.min')))
  CM.GetAuctionKey = real
  P('off: Normal own ' .. tostring(API.GetPrice(2318, 'auction.min')))
  CueTheCashierDB.settings.sharedCommodities = nil
  P('on: Normal ' .. tostring(API.GetPrice(2318, 'auction.min')) .. ' 7d ' .. tostring(API.GetPrice(2318, 'auction.min.7d')))
  P('region servers ' .. tostring(API.GetRegionStats(2318).servers))
  _OUT44 = table.concat(out, ' | ')
""")
print("0.44:", lua.eval("_OUT44"))
slash(lua, "region 2318")
check(lua, "0.44 shared commodities")
print("TOTAL ERRORS (all):", TOTAL_ERR)

# ---------- 0.70.0: wallet (every gold change), new Ledger pages ----------
lua, M = new_runtime()
startup(lua, M)
lua.execute("""
  local CM = CueTheCashier
  local W = CM.Wallet
  local out = {}
  local function P(x) out[#out + 1] = x end
  local function Money(delta) _MOCK.money = (_MOCK.money or 100000) + delta; _MOCK.FireEvent('PLAYER_MONEY') end
  local function Settle() _MOCK.now = _MOCK.now + 2; _MOCK.RunTimers(2) end
  local key = CM:GetAuctionKey()
  CueTheCashierDB.gold[key].Altchar = 5000 -- an alt the Gold tab knows
  local s = W.Store()
  P('opening: ' .. s.lines[1].kind .. ' ' .. s.lines[1].money)
  -- gold from your alt in the mail
  _INBOX = {
    { sender = 'Altchar', subject = 'gold', money = 60000 },
    { sender = 'Auction House', subject = 'Auction successful: Lesser Magic Wand', money = 189,
      inv = { 'seller', 'Lesser Magic Wand', 'Bob', 199, 0, 0, 10, 0, 0, 0, 1 } },
    { sender = 'Bob', subject = 'thanks', money = 300 },
  }
  function GetInboxHeaderInfo(i) local m = _INBOX[i]; return nil, nil, m.sender, m.subject, m.money, 0, 20, 0 end
  function GetInboxInvoiceInfo(i) if _INBOX[i].inv then return unpack(_INBOX[i].inv) end end
  _MOCK.FireEvent('MAIL_SHOW')
  W.MailHint(1); Money(60000)
  W.MailHint(2); Money(189)
  W.MailHint(3); Money(300)
  -- sending gold to the alt: postage + gold, arriving in two parts
  GetSendMailPrice = function() return 30 end
  GetSendMailMoney = function() return 10000 end
  W.MailSending('Altchar'); Money(-10000); Money(-30)
  Settle()
  _MOCK.FireEvent('MAIL_CLOSED'); _MOCK.now = _MOCK.now + 10
  -- a merchant: buy, repair
  _MOCK.FireEvent('MERCHANT_SHOW')
  Money(-7400); Settle()
  W.Hint('Repairs', 'Smith', { sign = -1, before = 1, wait = 5 }); Money(-250)
  Settle()
  _MOCK.FireEvent('MERCHANT_CLOSED'); _MOCK.now = _MOCK.now + 10
  -- quest, loot twice (one line), something unknown
  _MOCK.FireEvent('QUEST_TURNED_IN', 77, 100, 500); Money(500); Settle()
  _MOCK.FireEvent('CHAT_MSG_MONEY', 'You loot 12 Copper'); Money(12); Settle()
  _MOCK.FireEvent('CHAT_MSG_MONEY', 'You loot 12 Copper'); Money(12); Settle()
  _MOCK.now = _MOCK.now + 10
  Money(-100); Settle()
  local lines, start, now = W.Lines(nil)
  local t = {}
  for i = 2, #lines do local l = lines[i]; t[#t + 1] = l.kind .. (l.note and (' (' .. l.note:gsub('|T.-|t', '') .. ')') or '') .. ' ' .. l.money end
  P(table.concat(t, ', '))
  P(('balance now %d = gold %d: %s'):format(now, GetMoney(), tostring(now == GetMoney())))
  local change, gotIn, gotOut = W.Change(nil, 'Mainchar')
  P(('change %d (in %d, out %d) = gold - opening %d'):format(change, gotIn, gotOut, GetMoney() - 100000))
  P('IsMine Altchar Lastname ' .. tostring(W.IsMine('Altchar Lastname')) .. ', Bob ' .. tostring(W.IsMine('Bob')))
  -- Ledger: crafted sale, bought sale, used up
  C_AddOns.LoadAddOn('CueTheCashier_Accounting')
  local L = _MOCK.addons.CueTheCashier_Accounting.ns.Ledger
  local H = CM.Holdings
  local log = H.Store().log
  log[#log + 1] = { item = 2318, qty = 1, how = 'crafted', cost = 226, t = time(), char = 'Mainchar', est = false,
    used = { { item = 10940, qty = 2, cost = 226 } } }
  log[#log + 1] = { item = 10940, qty = 1, how = 'used or destroyed', cost = 74, t = time(), char = 'Mainchar', est = false }
  log[#log + 1] = { item = 10940, qty = 1, how = 'used or destroyed', cost = 50, t = time(), char = 'Mainchar' } -- old line: left out
  L:AddSold(2318, 'Light Leather', 1, 189, 'AH', 226, 'crafted')
  L:AddBought(9999, 'Sword', 1, 1000, 'AH'); L:AddSold(9999, 'Sword', 1, 1500, 'AH')
  local list, total = L:Summary(L:Today())
  table.sort(list, function(a, b) return (a.name or '') < (b.name or '') end)
  local r = {}
  for _, it in ipairs(list) do r[#r + 1] = ('%s %s sold %d exp %d inc %d profit %d'):format(it.name, it.gotBy, it.soldQty, it.expenses, it.income, it.profit) end
  P(table.concat(r, '; '))
  P(('total income %d expenses %d profit %d'):format(total.income, total.expenses, total.profit))
  P('crafts ' .. #L:Crafts(L:Today()) .. ', first ' .. L:Crafts()[1].money .. ' with ' .. #L:Crafts()[1].used .. ' reagent line')
  GameTooltip.lines = {}; CM.SendMessage('CM_MINIMAP_TOOLTIP', GameTooltip)
  local tt = {}
  for _, l in ipairs(GameTooltip.lines) do tt[#tt + 1] = tostring(l):gsub('|T.-|t', '') end
  P('tooltip: ' .. table.concat(tt, ' / '))
  -- every page builds
  SlashCmdList.CRAFTMARKET('ledger')
  local page = CM.MainWindow.tabs.ledger.page
  local sums = {}
  for i = 1, 5 do _G['CueTheCashierLedgerView' .. i]:GetScript('OnClick')(); sums[#sums + 1] = page.summary:GetText():gsub('|T.-|t', ''):gsub('|c%x%x%x%x%x%x%x%x', ''):gsub('|r', '') end
  CueTheCashierLedgerWho:GetScript('OnClick')()
  sums[#sums + 1] = 'who: ' .. CueTheCashierLedgerWho:GetText()
  P(table.concat(sums, ' || '))
  _OUT70 = table.concat(out, ' ## ')
""")
print("0.70 wallet + ledger:\n ", lua.eval("_OUT70"))
check(lua, "0.70 wallet")
print("TOTAL ERRORS (all):", TOTAL_ERR)


# ---------- 0.71.0: craft cost floor, "only craft what posts", median reagents ----------
lua, M = new_runtime()
startup(lua, M)
lua.execute("""
  local CM, API = CueTheCashier, CueTheCashier.API
  local out = {}
  local function P(x) out[#out + 1] = x end
  local real = API.GetPrice
  local fake = { [2318] = { ['craft.paid'] = 1849, ['craft.cost'] = 1680, ['auction.min'] = 1750 } }
  API.GetPrice = function(id, src) local f = fake[id]; if f and f[src] ~= nil then return f[src] end return real(id, src) end
  local PP = CM.PostPrice
  local s = { belowMin = 'skip', baitGap = 50 }
  CM.Operations.Price = CM.Operations.Price -- untouched
  local realOp = API.GetOperationPrice
  API.GetOperationPrice = function(kind, op, key, id)
    if op == 'T' then return ({ minPrice = 1000, normalPrice = 2500, maxPrice = 5000, undercut = 0 })[key] end
    return realOp(kind, op, key, id)
  end
  local floor = PP.CostFloor(2318)
  P('floor ' .. tostring(floor) .. ' (want ceil((1849 + deposit 1) / 0.95) = 1948)')
  local r = PP.Decide(2318, 'T', s, 1750)
  P('cheapest 1750: ' .. tostring(r.price) .. ' / ' .. tostring(r.skip and r.skip:gsub('|T.-|t', '')))
  r = PP.Decide(2318, 'T', s, 2100)
  P('cheapest 2100: ' .. tostring(r.price) .. ' ' .. tostring(r.why))
  fake[2318]['craft.paid'] = nil
  r = PP.Decide(2318, 'T', s, 1750)
  P('never crafted, cheapest 1750: ' .. tostring(r.price) .. ' ' .. tostring(r.why))
  fake[2318]['craft.paid'] = 1849
  -- the craft decision
  API.GetItemOperation = function(id, kind) if kind == 'post' then return 'T', s end if kind == 'craft' then return 'C', {} end end
  local ns = _MOCK.addons.CueTheCashier_Crafting.ns
  ns.Inventory.Where = function() return { total = 0 } end
  CM.API.GetOperationPrice = function(kind, op, key, id)
    if kind == 'craft' then return 168 end -- crafting * 10%
    if op == 'T' then return ({ minPrice = 1000, normalPrice = 2500, maxPrice = 5000, undercut = 0 })[key] end
  end
  local res = { made = 1, perItem = 1680, profit = 2100 - 1680 }
  local n, why = ns.Restock.FromOperation(2318, res, 'C', { maxCraft = 5 })
  P('craft at cheapest 1750: ' .. n .. ' (' .. tostring(why):gsub('|T.-|t', '') .. ')')
  fake[2318]['auction.min'] = 2300
  n, why = ns.Restock.FromOperation(2318, res, 'C', { maxCraft = 5 })
  P('craft at cheapest 2300: ' .. n .. ' (' .. tostring(why):gsub('|T.-|t', '') .. ')')
  fake[2318]['auction.min'] = 2000
  n, why = ns.Restock.FromOperation(2318, res, 'C', { maxCraft = 5 })
  P('craft at cheapest 2000 (posts, profit 2000*0.95-1849 = 51 < 168): ' .. n .. ' (' .. tostring(why):gsub('|T.-|t', '') .. ')')
  -- reagents at the median (3+ auctions), else market
  local C = ns.Costs
  local realEntry = CM.GetItemEntry
  CM.GetItemEntry = function() return { median = 2200, marketValue = 1900, auctions = 7 } end
  P('reagent price, 7 auctions: ' .. tostring(C.ReagentAuction(2318)) .. ' (want median 2200)')
  CM.GetItemEntry = function() return { median = 9000, marketValue = 1900, auctions = 2 } end
  P('reagent price, 2 auctions: ' .. tostring(C.ReagentAuction(2318)) .. ' (want market 1900)')
  CM.GetItemEntry = realEntry
  -- shopping ceiling: a craft with a minimum profit bounds its reagent
  local L = ns.CraftList
  local need = { [10940] = { each = 100, how = 'auction' } }
  L.SetTopPrices({ { out = 2318, each = 50, made = 1, parts = { { id = 10940, qty = 1, each = 100 } } } }, need)
  P('reagent top with min profit 168 > profit 50: ' .. tostring(need[10940].top) .. ' (want 100, was 120)')
  _OUT71 = table.concat(out, ' ## ')
""")
print("0.71 craft floor + post check:\n ", lua.eval("_OUT71").replace(" ## ", "\n  "))
check(lua, "0.71 craft floor")
print("TOTAL ERRORS (all):", TOTAL_ERR)
