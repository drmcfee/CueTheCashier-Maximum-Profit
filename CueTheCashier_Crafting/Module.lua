-- CueTheCashier Crafting: the module object.
--
-- "Prof" in CueTheCashier means every trade skill: crafting professions,
-- gathering skills (on Forever, Skinning, Herbalism, Mining and Fishing
-- have recipe windows too) and secondary skills (First Aid, Cooking,
-- Fishing). This module
--   * finds your professions at login (Professions.lua),
--   * reads the recipes of a profession window when you open it
--     (Recipes.lua),
--   * works out what a craft costs and earns (Costs.lua, also the price
--     sources craft.cost, craft.value and craft.profit), and
--   * adds that to Blizzard's own profession window (ProfessionsUI.lua).
-- It talks to the core only through CueTheCashier.API, the event bus and
-- the debug log.
--
-- Saved: CueTheCashierCraftingDB = {
--   recipes = { [recipeID] = recipe facts, shared by all characters },
--   chars = { ["Name - EU Normal - Alliance"] = { profs = {...}, known = {...} } },
--   openers = { [skillLine] = spellID that opened its recipe window },
--   settings = { detailsX, detailsY },
-- }
-- Copyright (C) 2026 drmcfee. Licensed under the GNU GPL v3 or later; see LICENSE.
local ADDON_NAME, ns = ...
local CM = CueTheCashier
-- 0.42.5: lists keep their scroll spot through CM.SetRows (core Widgets.lua,
-- 0.42.4). If the core folder is older than this module (not every folder
-- copied), stand in for it so lists still work, and say so once.
if not CM.SetRows then
  CM.SetRows = function(box, rows)
    local retain = ScrollBoxConstants and ScrollBoxConstants.RetainScrollPosition
    if retain then box:SetDataProvider(CreateDataProvider(rows), retain)
    else box:SetDataProvider(CreateDataProvider(rows)) end
  end
  if not CM.warnedOldCore then
    CM.warnedOldCore = true
    print("|cffff4444CueTheCashier: the CueTheCashier (core) folder is older than CueTheCashier_Crafting. Copy all six folders from the zip.|r")
  end
end

local Module = CM:NewModule("Crafting", { addon = ADDON_NAME, api = 1 })
ns.module = Module

local DB_VERSION = 1

function Module:OnInitialize()
  CueTheCashier.AdoptOldSaved("CueTheCashierCraftingDB")
  if type(CueTheCashierCraftingDB) ~= "table" or (CueTheCashierCraftingDB.dbVersion or 1) > DB_VERSION then
    CueTheCashierCraftingDB = {}
  end
  local db = CueTheCashierCraftingDB
  db.dbVersion = DB_VERSION
  db.recipes = db.recipes or {}
  db.chars = db.chars or {}
  db.openers = db.openers or {}
  db.settings = db.settings or {}
  ns.db = db
  ns.Recipes.BuildIndex()
end

-- This character's saved table (made at login, when the server key is known).
function ns.Char()
  local key = (UnitName("player") or "?") .. " - " .. CM.API.GetServerKey()
  local c = ns.db.chars[key]
  if not c then
    c = { profs = {}, known = {} }
    ns.db.chars[key] = c
  end
  return c, key
end

-- 0.68.0: the Task List itself changed (Queue, one more or less, a task
-- added or taken off, Clear). Every row then gets a new number (core
-- CM.Countdown.RowLeft); between changes rows only count down.
function ns.ListChanged()
  ns.db.rowGen = (tonumber(ns.db.rowGen) or 0) + 1
end

-- Task List row counts of this character (CM.Countdown.RowLeft).
function ns.RowLeft(key, given, progress)
  local c = ns.Char()
  c.rowCounts = type(c.rowCounts) == "table" and c.rowCounts or {}
  return CM.Countdown.RowLeft(c.rowCounts, key, given, progress, tonumber(ns.db.rowGen) or 0)
end

function ns.RowsDrawn()
  local c = ns.Char()
  if type(c.rowCounts) == "table" then CM.Countdown.RowsDrawn(c.rowCounts) end
end

-- Crafts finished on this character, per recipe (0.68.0, row counts).
function ns.MadeCount(recipeID)
  local c = ns.Char()
  c.made = type(c.made) == "table" and c.made or {}
  if recipeID == nil then return c.made end
  return c.made[recipeID] or 0
end

-- Runs fn; an error goes to the debug log instead of stopping CueTheCashier.
function ns.Safe(label, fn, ...)
  local ok, err = pcall(fn, ...)
  -- 0.61.0: always in the log (/cmp log), not only with debug on, so a
  -- click that seems to do nothing leaves a trace.
  if not ok then CM.Log(label .. " ERROR: " .. tostring(err)) end
end

-- Runs fn a moment later, once, however often it is asked for meanwhile.
function ns.Debounce(key, delay, fn)
  ns.pending = ns.pending or {}
  if ns.pending[key] then return end
  ns.pending[key] = true
  C_Timer.After(delay, function()
    ns.pending[key] = nil
    ns.Safe(key, fn)
  end)
end

function Module:OnEnable()
  local P, R, UI = ns.Professions, ns.Recipes, ns.UI
  ns.Char()
  P.Discover("login")
  P.CleanOpeners()
  ns.Inventory.Register(self)

  -- 0.51.0: the levelling guide then starts from the new skill.
  self:RegisterEvent("SKILL_LINES_CHANGED", function() ns.Debounce("Find professions", 1, function() P.Discover("skills changed"); ns.Guides.Changed() end) end)
  self:RegisterEvent("UNIT_SPELLCAST_SUCCEEDED", function(_, _, unit, _, spellID)
    if unit == "player" then
      P.SpellCast(spellID)
      ns.CraftList.SpellDone(spellID)
      ns.Cooldowns.SpellDone(spellID)
      ns.CraftTimer.SpellDone(spellID)
    end
  end)
  for _, ev in ipairs({ "UNIT_SPELLCAST_INTERRUPTED", "UNIT_SPELLCAST_FAILED" }) do
    self:RegisterEvent(ev, function(_, _, unit, _, spellID)
      if unit == "player" then ns.CraftTimer.SpellStopped(spellID) end
    end)
  end
  ns.CraftTimer.Hook()
  -- 0.66.0: a craft clicked mid-batch counts once its cast really begins.
  self:RegisterEvent("UNIT_SPELLCAST_START", function(_, _, unit, _, spellID)
    if unit == "player" then ns.CraftTimer.CastStarted(spellID) end
  end)
  self:RegisterEvent("UNIT_SPELLCAST_SENT", function(_, _, unit, _, _, spellID)
    if unit == "player" then P.SpellCast(spellID) end
  end)

  self:RegisterEvent("TRADE_SKILL_SHOW", function()
    P.WindowOpened()
    UI.Hook()
    ns.CraftList.WindowOpened()
    ns.CraftList.PendingCraft() -- a craft clicked on the Task List (0.45.0)
    -- Blizzard may load its profession window on this same event.
    ns.Debounce("Hook profession window", 0.1, UI.Hook)
    ns.Debounce("Read recipes", 0.5, R.Scan)
    -- The profession's link for Advertise (0.48.0); read once the window is set up.
    ns.Debounce("Profession link", 0.6, function() ns.Safe("Profession link", ns.Advertise.SaveLink) end)
  end)
  self:RegisterEvent("TRADE_SKILL_CLOSE", function() P.WindowClosed(); ns.CraftList.WindowClosed() end)
  -- Names the lists showed as "item 1234" have arrived: draw them again.
  self:RegisterEvent("GET_ITEM_INFO_RECEIVED", function()
    if not ns.namesWanted then return end
    ns.Debounce("Item names", 0.5, function()
      ns.namesWanted = false
      ns.CraftList.Refresh()
      if ns.TaskList then ns.TaskList.Refresh() end
    end)
  end)
  self:RegisterEvent("TRADE_SKILL_LIST_UPDATE", function()
    ns.CraftList.PendingCraft()
    ns.Debounce("Read recipes", 0.5, R.Scan)
    ns.Debounce("Read cooldowns", 0.6, ns.Cooldowns.Scan)
  end)
  self:RegisterEvent("TRADE_SKILL_DATA_SOURCE_CHANGED", function() ns.Debounce("Read recipes", 0.5, R.Scan) end)
  self:RegisterEvent("NEW_RECIPE_LEARNED", function(_, _, recipeID) R.Learned(recipeID); ns.Guides.Changed() end)
  self:RegisterEvent("ADDON_LOADED", function(_, _, addon)
    if addon == "Blizzard_Professions" then UI.Hook() end
  end)
  UI.Hook() -- in case Blizzard's profession window is already loaded
  ns.Merchant.Register(self)
  ns.TaskList.Register()
  ns.AltCraft.Register()
  ns.EnchanterAlt.Register() -- 0.68.0
  ns.VendorCrafts.Register() -- 0.68.0
  -- 0.56.0: 0.55.0 alt crafts become shared tasks.
  ns.Safe("Alt crafts", ns.AltCraft.Migrate)
  -- The saved craft list's shopping list, once bags are read.
  ns.Debounce("Craft list refresh", 2, ns.CraftList.Refresh)

  -- New prices (a scan, or vendor prices learned at a merchant).
  self:RegisterMessage("CM_PRICES_UPDATED", function() ns.Costs.Changed(); ns.Guides.Changed() end)
  self:RegisterMessage("CM_EXPIRED_CHANGED", function() ns.CraftList.Refresh() end) -- 0.62.0
  self:RegisterMessage("CM_SHOP_SUPPLY_SEEN", function(_, _, itemID, forSale)
    ns.Safe("Supply seen", function() ns.CraftList.SupplySeen(itemID, forSale) end)
  end)

  self:RegisterCommand("guides", function() ns.Guides.Toggle() end, "/cmp guides")
  ns.FarmList.Register(self)
  self:RegisterCommand("prof", function(_, rest) ns.Command(rest) end, "/cmp prof [tasks [auto]|queue|advert [profession]|restock|top|max %|buy|group|vendors|block|unblock <item>|move x y|button x y]")
  ns.AddSettings()
  ns.InventoryTab.Register()
  ns.Cooldowns.Register(self)
end

-- Crafting settings on the main window's Settings tab (API minor 2).
function ns.AddSettings()
  local API = CM.API
  if not API.RegisterSettings then return end -- core older than 0.23.0
  local function S() return ns.db.settings end
  API.RegisterSettings("crafting", { title = "Crafting", order = 40, settings = {
    { type = "number", label = "Shopping: % of the list price", min = 50, max = 500,
      tooltip = "The Shopping tab buys auction reagents up to this share of the price the Task List counted with (/cmp prof max).",
      get = function() return ns.CraftList.MaxPercent() end,
      set = function(v) S().shopMaxPercent = v; ns.CraftList.Refresh() end },
    { type = "choice", label = "Send finished crafts to",
      tooltip = "Where crafts go once they are made, on this server. \"Who queued\" (the character that pressed Queue) is how it worked before 0.66.0. Naming a character (say your bank or auction character) sends every craft there: shared tasks mail their crafts back to it, and crafts a character makes in its own profession get a mail row to it too. Changing this moves every craft not mailed yet to the new character.",
      options = function() return ns.AltCraft.TargetOptions() end,
      get = function() return ns.AltCraft.TargetKey() or "" end,
      set = function(v) ns.AltCraft.SetTarget(v) end },
    { type = "toggle", label = "Open the Task List by itself",
      tooltip = "At the auction house, a mailbox, the bank or a merchant, when there is something to get there (/cmp prof tasks auto).",
      get = function() return S().shopAuto ~= false end,
      set = function(v) S().shopAuto = v end },
    { type = "number", label = "Vendor flip: markup % (0 = off)", min = 0, max = 100,
      tooltip = "At a merchant that gives you a reputation discount, the Task List lists items you can buy there and post on the auction house for at least this much over what you pay, after the cut and deposit.",
      get = function() return ns.Merchant.FlipMarkup() end,
      set = function(v) S().flipMarkup = v; if ns.TaskList then ns.TaskList.Refresh() end end },
    -- 0.68.0 (VendorCrafts.lua)
    { type = "number", label = "Vendor flip crafts: AH must beat vendor by %", min = 0, max = 1000,
      tooltip = "The Post Scan skips a craft (Linen Bag, say) when the auction house, after the cut and deposit, pays less than this much over what a vendor pays. It says \"Vendor flip: sell to vendor\" and puts it on the vendor list, which the Sell to Vendor button sells. 0 = only when the vendor pays more.",
      get = function() return ns.VendorCrafts.Margin() end,
      set = function(v) S().vendorFlipMargin = v end },
    { type = "toggle", label = "Guides: also suggest recipes I haven't learned",
      tooltip = "The profession levelling guide also uses trainer recipes, and recipes sold by vendors you have visited. Those steps say where to learn them first.",
      get = function() return S().guideUnlearned == true end,
      set = function(v) S().guideUnlearned = v and true or false; if ns.Guides then ns.Guides.Changed() end end },
    { type = "choice", label = "Crafting done: sound",
      tooltip = "Plays when a craft run you started is finished (the whole batch). Picking one plays it. Off = no sound.",
      options = function() return ns.CraftAlert.Options() end,
      get = function() return ns.CraftAlert.Sound() end,
      set = function(v) ns.CraftAlert.SetSound(v) end },
    { type = "toggle", label = "Crafting done: message on screen",
      tooltip = "Shows \"Crafting done\" in the middle of the screen, like a raid warning, when a craft run you started is finished.",
      get = function() return ns.CraftAlert.Visual() end,
      set = function(v) S().craftDoneVisual = v end },
  } })
  -- Added to the core's Item tooltips group.
  API.RegisterSettings("tooltip", { settings = {
    { type = "toggle", label = "Craft cost",
      tooltip = "What making the item costs, for items one of your characters can craft.",
      get = function() return S().tooltipCraftCost ~= false end,
      set = function(v) S().tooltipCraftCost = v end },
    { type = "toggle", label = "Who should learn a recipe",
      tooltip = "On recipe items (Pattern:, Recipe:, Plans: ...): which of your characters should learn it, and who knows it already.",
      get = function() return S().tooltipRecipeRoute ~= false end,
      set = function(v) S().tooltipRecipeRoute = v end },
  } })
end

-- /cmp prof            what CueTheCashier knows about your professions (log)
-- /cmp prof top        the most profitable recipes you know (log)
-- /cmp prof move x y   moves the craft cost box in the profession window
-- /cmp prof restock    every restock rule and what it would do (log)
-- /cmp prof max <percent>  highest auction price the Shopping tab pays (% of list price)
-- /cmp prof buy        at a merchant: buy the vendor reagents the craft list needs
-- /cmp prof tasks [auto] the Task List (auto: turn opening by itself on/off); "shop" still works
-- /cmp prof group     group for the open profession (Items, Materials)
-- /cmp prof button x y  moves the Craft List button (top / reset: other spot / default)
-- /cmp prof block <item>    never suggest or queue this craft (0.58.0)
-- /cmp prof unblock <item>  undoes it; without an item it lists blocked crafts
function ns.Command(rest)
  local cmd, a, b = (rest or ""):lower():match("^(%S*)%s*(%S*)%s*(%S*)")
  if cmd == "block" or cmd == "unblock" then
    -- 0.58.0: the item as typed (a name keeps its case, a link its text).
    ns.Blocked.Command(cmd, (rest or ""):match("^%S*%s*(.*)$"))
  elseif cmd == "max" then
    local pct = tonumber(a)
    if pct and pct >= 50 and pct <= 500 then
      ns.db.settings.shopMaxPercent = pct
      ns.CraftList.Refresh()
    end
    CM.Print(("Shopping buys auction reagents up to %d%% of the price the craft list used. /cmp prof max <percent> changes it."):format(ns.CraftList.MaxPercent()))
    return
  elseif cmd == "tasks" or cmd == "task" or cmd == "shop" then
    if a == "auto" then
      ns.db.settings.shopAuto = ns.db.settings.shopAuto == false
      CM.Print("Task List opens by itself at the auction house, mailbox, bank and merchants: "
        .. (ns.db.settings.shopAuto and "on" or "off") .. ".")
    else
      ns.TaskList.Show()
    end
    return
  elseif cmd == "group" then
    ns.CraftList.MakeGroup() -- the open profession (Control Center: Group, Update all)
    return
  elseif cmd == "queue" then
    ns.GroupPicker.Show()
  elseif cmd == "dock" then
    ns.CraftList.ForgetDock()
  elseif cmd == "advert" or cmd == "advertise" then
    -- For a macro or key binding: /cmp prof advert [profession] (0.48.0).
    ns.Advertise.Send(ns.Advertise.Pick(a))
    return
  elseif cmd == "vendors" then
    CM.API.ReportVendors() -- CueTheCashier_Travel since 0.49.0 (also /cmp vendors)
    return
  elseif cmd == "buy" then
    ns.Merchant.BuyAll()
    return
  elseif cmd == "restock" then
    ns.Restock.Report()
    CM.ShowDebugWindow()
    CM.Print("Restock rules written to the log (/cmp log).")
    return
  elseif cmd == "list" then
    if a == "all" or a == "open" or a == "restock" then ns.CraftList.Open(a) else ns.CraftList.Show() end
    return
  elseif cmd == "button" then
    if a == "top" or a == "bottom" or a == "reset" then
      ns.db.settings.listAnchor = a == "top" and "top" or nil
      if a == "reset" then ns.db.settings.listX, ns.db.settings.listY = 0, 0 end
      local pf = _G.ProfessionsFrame
      ns.CraftList.PlaceButton(pf and pf.CraftingPage)
      CM.Print("Craft List button: " .. ns.CraftList.ButtonStatus())
      return
    end
    local x, y = tonumber(a), tonumber(b)
    if not (x and y) then CM.Print("Usage: /cmp prof button <x> <y> moves the Craft List button (0 0 = default)."); return end
    ns.db.settings.listX, ns.db.settings.listY = x, y
    local pf = _G.ProfessionsFrame
    ns.CraftList.PlaceButton(pf and pf.CraftingPage)
    CM.Print(("Craft List button moved by %d, %d."):format(x, y))
    return
  elseif cmd == "move" then
    local x, y = tonumber(a), tonumber(b)
    if not (x and y) then
      CM.Print(("The craft cost box is moved by %d, %d. Usage: /cmp prof move <x> <y> (0 0 = default)."):format(
        ns.db.settings.detailsX or 0, ns.db.settings.detailsY or 0))
      return
    end
    ns.db.settings.detailsX, ns.db.settings.detailsY = x, y
    ns.UI.Refresh()
    CM.Print(("Craft cost box moved by %d, %d."):format(x, y))
  elseif cmd == "top" then
    ns.Costs.ReportTop(tonumber(a) or 20)
    CM.ShowDebugWindow()
    CM.Print("Most profitable recipes written to the log (/cmp log).")
  else
    ns.Professions.Report()
    CM.ShowDebugWindow()
    CM.Print("Profession report written to the log (/cmp log). /cmp prof top lists your best crafts.")
  end
end
