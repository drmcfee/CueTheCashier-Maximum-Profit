-- CueTheCashier Crafting: unsold greens and blues to an enchanter (0.68.0).
--
-- Only at the moment CueTheCashier would say "Vendor it" (the core's
-- repost rule on the item record, ItemRecord.lua / VendorSell.lua: the units that expired so often that their
-- lost deposits ate what the auction house earns over a vendor). For an
-- uncommon or rare armor or weapon it then checks:
--   1. an enchanter: you, when you know Enchanting and can disenchant it;
--      else the character on this server with the highest Enchanting
--      skill, when that skill is high enough for the item (the classic
--      table in Disenchant.lua, and items the game refused before).
--   2. the disenchant value (Disenchant.lua: chance x count x material
--      price) with EVERY material priced, minus postage (30c per mail,
--      shared by the items in it) when it has to be mailed,
--   3. against the vendor sell price plus the margin (Settings > Auction
--      house, "Disenchant instead of vendor: win by %", default 0: any gain
--      counts).
-- When disenchanting wins, the Post Scan says so instead of "Vendor it",
-- the Sell to Vendor button leaves those units alone, and the Task List
-- gets rows: "Mail: <you> to <enchanter>" (when that is another character)
-- and, on the enchanter, "Disenchant: N x item", which opens the Destroy
-- list with that item on top. Only the units that hit "Vendor it" go,
-- never the whole stack; epics never (like the Destroy list).
--
-- Saved (account wide): ns.db.deTasks[serverKey] = { [item .. "@" .. enchanterKey] =
--   { item, to = enchanter key, toName, from = holder key, fromName, n = units,
--     sent = mailed so far, done = disenchanted so far, t } }
-- A task ends when all its units are disenchanted (or right-clicked off).
-- Copyright (C) 2026 drmcfee. Licensed under the GNU GPL v3 or later; see LICENSE.
local _, ns = ...
local CM = CueTheCashier
local API = CM.API

local E = {}
ns.EnchanterAlt = E

E.POSTAGE = 30 -- copper per mail (2004-era postage)
E.ENCHANTING = 333
local GRAY, GREEN = "|cff808080", "|cff40ff40"

local function Server() return API.GetServerKey() end
local function MyKey() local _, k = ns.Char(); return k end
local function NameOf(key)
  local server = Server()
  return key and key:sub(1, #key - #server - 3) or "?"
end
local function FirstName(name)
  return (tostring(name or "?"):match("^(%S+)") or "?"):gsub("%-.*$", ""):lower()
end
local function Name(id) return ns.Costs.ItemName(id) end
local function Money(c) return API.FormatMoney(math.floor((c or 0) + 0.5)) end

function E.Tasks()
  ns.db.deTasks = type(ns.db.deTasks) == "table" and ns.db.deTasks or {}
  local server = Server()
  ns.db.deTasks[server] = type(ns.db.deTasks[server]) == "table" and ns.db.deTasks[server] or {}
  return ns.db.deTasks[server]
end

-- The margin disenchanting must win by, in % of the vendor price.
function E.Margin()
  local ps = CM.ProfileSettings and CM.ProfileSettings()
  return math.max(0, tonumber(ps and ps.deInsteadMargin) or 0)
end

-- Who disenchants this item: { key, name, me, skill } or nil, why.
function E.Pick(itemID)
  local DE = CM.Disenchant
  local quality, level = DE.ItemFacts(itemID)
  if quality ~= 2 and quality ~= 3 then return nil, "not green or blue" end
  if DE.NeverDisenchant(itemID) then return nil, "the game refused to disenchant it" end
  if DE.IsEnchanter() and DE.CanDisenchantNow(itemID) then
    return { key = MyKey(), name = UnitName("player") or "you", me = true, skill = DE.EnchantingSkill() }
  end
  local need = DE.SkillNeeded(quality, level) or 1
  local refused = CueTheCashierDB and type(CueTheCashierDB.noDisenchant) == "table" and CueTheCashierDB.noDisenchant[itemID]
  for _, x in ipairs(ns.Crafters.WithProfession(E.ENCHANTING)) do
    local rank = x.rank or 0
    local tooLow = type(refused) == "table" and refused.skill and rank <= refused.skill
    if rank >= need and not tooLow then
      return { key = x.c.key, name = x.c.name, me = false, skill = rank }
    end
  end
  return nil, ("no enchanter with skill %d"):format(need)
end

-- Advice for units that hit "Vendor it": nil (vendor it) or
-- { key, name, me, value, vendor, text } when disenchanting pays more.
function E.Advice(itemID, units)
  units = math.max(1, tonumber(units) or 1)
  local who, why = E.Pick(itemID)
  if not who then return nil, why end
  local value, complete = CM.Disenchant.Value(itemID)
  if type(value) ~= "number" then return nil, "no disenchant value" end
  if not complete then return nil, "a material has no price" end
  local vendor = API.GetPrice(itemID, "vendor.sell") or 0
  local post = who.me and 0 or E.POSTAGE / units
  local net = value - post
  if net <= vendor * (1 + E.Margin() / 100) then return nil, "the vendor pays as much" end
  who.value, who.vendor, who.net = value, vendor, net
  who.text = ("Disenchant on %s: about %s vs %s at a vendor"):format(who.me and "this character" or who.name,
    Money(net), Money(vendor))
  return who
end

-- Puts the units on the Task List (or raises a task's count). Called each
-- Post Scan or merchant visit: the count only grows by units not yet on it.
function E.Send(itemID, units, who)
  units = tonumber(units) or 0
  if units <= 0 or not who then return end
  local tasks = E.Tasks()
  local me = MyKey()
  local key = itemID .. "@" .. who.key
  local t = tasks[key]
  if not t then
    t = { item = itemID, to = who.key, toName = who.name, from = me, fromName = UnitName("player") or "?",
      n = 0, sent = 0, done = 0, t = time() }
    tasks[key] = t
  end
  -- units still here: on the enchanter, what isn't disenchanted yet; on
  -- another character, what isn't mailed yet.
  local base = who.me and (t.done or 0) or (t.sent or 0)
  if base + units > (t.n or 0) then
    t.n = base + units
    if who.me then t.sent = t.n end
    ns.ListChanged()
    CM.Log(("Disenchant instead of vendor: %d x %s for %s (%s)."):format(units, Name(itemID), who.name, who.text or ""))
    ns.CraftList.Refresh()
  end
end

-- One call for the core: advice, and the task when it wins.
function E.Check(itemID, units)
  local who = E.Advice(itemID, units)
  if who then E.Send(itemID, units, who) end
  return who
end

-- Units of an item this character still has to disenchant (the Post Scan
-- leaves them alone on the enchanter).
function E.Waiting(itemID)
  local me, n = MyKey(), 0
  for _, t in pairs(E.Tasks()) do
    if t.item == itemID and t.to == me then n = n + math.max(0, (t.n or 0) - (t.done or 0)) end
  end
  return n
end

local function Tidy()
  local tasks = E.Tasks()
  for k, t in pairs(tasks) do
    if type(t) ~= "table" or (t.done or 0) >= (t.n or 0) then tasks[k] = nil end
  end
end

-- A mail went out (AltCraft.Counted): items for an enchanter count as
-- sent, oldest task first. Returns how many of n it took.
function E.Counted(toFirst, itemID, n)
  local me, used = MyKey(), 0
  for _, t in pairs(E.Tasks()) do
    if used >= n then break end
    if t.item == itemID and t.from == me and t.to ~= me and FirstName(t.toName) == toFirst then
      local k = math.min(n - used, (t.n or 0) - (t.sent or 0))
      if k > 0 then
        t.sent = (t.sent or 0) + k
        used = used + k
        CM.Debug(("Disenchant task: %d x %s mailed to %s (%d of %d)."):format(k, Name(itemID), t.toName, t.sent, t.n))
      end
    end
  end
  return used
end

-- A disenchant finished on this character (Destroying module).
function E.Disenchanted(itemID)
  local me = MyKey()
  for _, t in pairs(E.Tasks()) do
    if t.item == itemID and t.to == me and (t.done or 0) < (t.n or 0) then
      t.done = (t.done or 0) + 1
      if t.done >= t.n then CM.Print(("Task done: %d x %s disenchanted."):format(t.n, Name(itemID))) end
      Tidy()
      ns.CraftList.Refresh()
      return true
    end
  end
  return false
end

function E.Remove(key)
  local t = E.Tasks()[key]
  E.Tasks()[key] = nil
  ns.ListChanged()
  if t then CM.Print(("Task List: disenchant %s taken off."):format(Name(t.item))) end
  ns.CraftList.Refresh()
end

-- What this character mails to enchanters: { [toName] = { { id, count }, ... } }.
local function MailWork()
  local me, out = MyKey(), {}
  for _, t in pairs(E.Tasks()) do
    local left = (t.n or 0) - (t.sent or 0)
    if t.from == me and t.to ~= me and left > 0 then
      out[t.toName] = out[t.toName] or {}
      table.insert(out[t.toName], { id = t.item, count = left })
    end
  end
  return out
end

function E.HasMailWork()
  for _, list in pairs(MailWork()) do
    for _, it in ipairs(list) do
      if (CM.ItemCount(it.id, false) or 0) > 0 then return true end
    end
  end
  return false
end

-- Click on a "Mail: <you> to <enchanter>" row: fills the mail with what
-- your bags have (taking it out of the inbox first when it is there).
function E.MailClick(to)
  if not (MailFrame and MailFrame:IsShown()) and not (SendMailFrame and SendMailFrame:IsShown()) then
    CM.Print("Open a mailbox first.")
    return
  end
  local items = {}
  for _, it in ipairs(MailWork()[to] or {}) do items[#items + 1] = { id = it.id, count = it.count } end
  local function FillNow()
    local fill = {}
    for _, it in ipairs(items) do
      local n = math.min(CM.ItemCount(it.id, false) or 0, it.count)
      if n > 0 then fill[#fill + 1] = { id = it.id, count = n } end
    end
    if #fill == 0 then
      CM.Print(("None of the items for %s are in your bags."):format(to))
      return
    end
    ns.AltCraft.Fill(to, fill, function(n)
      if n > 0 then CM.Print(("Mail to %s filled with %d items to disenchant. Press Send."):format(to, n)) end
    end)
  end
  local function AfterTake()
    if not (SendMailFrame and SendMailFrame:IsShown()) and MailFrameTab2 and MailFrameTab2.Click then
      MailFrameTab2:Click()
      C_Timer.After(0.3, function() ns.Safe("Mail fill", FillNow) end)
    else
      ns.Safe("Mail fill", FillNow)
    end
  end
  if ns.AltCraft.TakeForMail(items, AfterTake) == 0 then AfterTake() end
end

-- Task List rows (TaskList.lua). Counts use the core countdown: mail rows
-- go down by what was mailed, disenchant rows by each disenchant.
function E.Lines(lines, Header, NameFn)
  NameFn = NameFn or Name
  local me = MyKey()
  local myName = UnitName("player") or "you"
  local keys = {}
  for k in pairs(E.Tasks()) do keys[#keys + 1] = k end
  table.sort(keys)
  local mail, de, others = {}, {}, {}
  for _, k in ipairs(keys) do
    local t = E.Tasks()[k]
    if t.from == me and t.to ~= me then
      local left = ns.RowLeft("demail:" .. k, (t.n or 0) - (t.sent or 0), t.sent or 0)
      if left > 0 then
        mail[t.toName] = mail[t.toName] or {}
        table.insert(mail[t.toName], { k = k, t = t, left = left })
      end
    end
    if t.to == me then
      local left = ns.RowLeft("de:" .. k, (t.n or 0) - (t.done or 0), t.done or 0)
      if left > 0 then de[#de + 1] = { k = k, t = t, left = left } end
    elseif t.from ~= me then
      local left = (t.n or 0) - (t.done or 0)
      if left > 0 then others[#others + 1] = { k = k, t = t, left = left } end
    end
  end
  local names = {}
  for to in pairs(mail) do names[#names + 1] = to end
  table.sort(names)
  for _, to in ipairs(names) do
    Header(("Mail: %s to %s"):format(myName, to), GRAY .. "to disenchant|r")
    for _, x in ipairs(mail[to]) do
      local inBags = CM.ItemCount(x.t.item, false) or 0
      local note = inBags < x.left and (ns.AltCraft.InboxHas(x.t.item) and "in the mailbox" or "in the bank") or nil
      lines[#lines + 1] = { left = ("%d x %s"):format(x.left, NameFn(x.t.item)), itemID = x.t.item,
        right = note and (GRAY .. note .. "|r") or nil,
        tip = { ("Expired too often to post: %s disenchants it for more than a vendor pays."):format(to),
          ("Click at the mailbox: fills in a mail to %s with them. Press Send."):format(to),
          "Right-click: take it off the list (sell it to a vendor after all)." },
        onClick = function(button)
          if button == "RightButton" then E.Remove(x.k) else E.MailClick(to) end
        end }
    end
  end
  if #de > 0 then
    Header("Disenchant")
    for _, x in ipairs(de) do
      local inBags = CM.ItemCount(x.t.item, false) or 0
      local right = inBags > 0 and (GREEN .. "disenchant|r")
        or (GRAY .. ((x.t.from ~= me and (x.t.sent or 0) < (x.t.n or 0)) and ("on " .. tostring(x.t.fromName)) or "in the mail") .. "|r")
      lines[#lines + 1] = { left = ("%d x %s"):format(x.left, NameFn(x.t.item)), itemID = x.t.item, right = right,
        tip = { "Expired too often to post, and disenchanting pays more than a vendor.",
          "Click: opens the Destroy list with it on top (one click per item, as the game wants).",
          "Right-click: take it off the list." },
        onClick = function(button)
          if button == "RightButton" then E.Remove(x.k); return end
          CM.SendMessage("CM_DESTROY_SHOW", x.t.item)
        end }
    end
  end
  if #others > 0 then
    Header("Disenchant on other characters")
    for _, x in ipairs(others) do
      lines[#lines + 1] = { left = ("%s%d x %s|r"):format(GRAY, x.left, NameFn(x.t.item)), itemID = x.t.item,
        right = GRAY .. "on " .. tostring(x.t.toName) .. "|r",
        tip = { ("%s mails it to %s, who disenchants it."):format(tostring(x.t.fromName), tostring(x.t.toName)),
          "Right-click: take it off the list." },
        onClick = function(button) if button == "RightButton" then E.Remove(x.k) end end }
    end
  end
end

function E.Register()
  -- 0.69.0: a rule on the item record's "repost" question, right after the
  -- core's "Vendor it" (the Post tab and the Sell to Vendor button both ask).
  local R = CM.ItemRecord
  if R then
    R.AddRule({ name = "Disenchant instead", at = "repost", order = 20, fn = function(itemID, ctx, res)
      if not (res.vendor_it and res.n > 0) then return end
      local who = E.Check(itemID, res.n)
      if not who then return end
      res.to_vendor, res.vendor_why, res.text = false, "disenchant", who.text
      res.disenchant_on, res.de = who.key, who
    end })
    R.Provide("disenchant_waiting", E.Waiting)
  end
  CM.RegisterMessage(E, "CM_DISENCHANTED", function(_, itemID)
    ns.Safe("Disenchant task", E.Disenchanted, itemID)
  end)
end
