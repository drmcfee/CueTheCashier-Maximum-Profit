-- CueTheCashier Crafting: crafts made on another of your characters
-- (0.55.0; one shared task per craft since 0.56.0).
--
-- When this character doesn't have a profession, its crafts go to the
-- character that has it (CraftList.RouteToAlts; a Crafter in the Crafting
-- operation still wins). Each such craft is ONE task, saved for the whole
-- account, so every character shows the same list. A task moves through
-- these stages:
--   1. Buy on AH         the reagents nobody has yet (any character can buy)
--   2. Pick up from mail what was bought waits in the buyer's mailbox
--   3. Mail to <crafter> done only when ALL its reagents were sent, in as
--                        many mails as it takes; every mail to the crafter
--                        counts, the one we fill in and ones you make yourself
--   4. Craft on <crafter>
--   5. Mail back to <owner>  the made items go to the character that queued
--                        the task, for selling
-- After step 5 the task is done and goes away.
--
-- Saved (account-wide):
--   db.tasks = { nextId, list = { [id] = task } }
--   task = { id, recipe, item, count, made, perCraft, crafter (key),
--     crafterName, owner (key), ownerName, t, op, auto, note,
--     keep = { [itemID] = n }   what the crafter already had for it
--     mail = { [itemID] = n }   what has to be mailed to the crafter
--     sent = { [itemID] = n }   what was mailed so far
--     back = n }                made items mailed back so far
-- Older saved data (0.55.0): db.altOrders and chars[key].sendBack. Orders
-- become tasks at login; old sendBack rows still show until mailed.
-- Copyright (C) 2026 drmcfee. Licensed under the GNU GPL v3 or later; see LICENSE.
local _, ns = ...
local CM = CueTheCashier

local A = {}
ns.AltCraft = A

local MAX_ATTACH = ATTACHMENTS_MAX_SEND or 12
local GRAY, GREEN = "|cff808080", "|cff40ff40"

-- ------------------------------------------------------------------
-- The task store
-- ------------------------------------------------------------------
local function Store()
  local s = ns.db.tasks
  if type(s) ~= "table" then s = {} ns.db.tasks = s end
  s.nextId = tonumber(s.nextId) or 0
  s.list = type(s.list) == "table" and s.list or {}
  return s
end

local function Server() return CM.API.GetServerKey() end
local function OnServer(key)
  local server = Server()
  return type(key) == "string" and key:sub(-#server - 3) == " - " .. server
end
local function NameOf(key)
  local server = Server()
  return key and key:sub(1, #key - #server - 3) or "?"
end
local function KeyOf(name) return name .. " - " .. Server() end
local function MyKey() local _, k = ns.Char(); return k end

-- Open tasks on this server, oldest first.
function A.Tasks()
  local out = {}
  for _, t in pairs(Store().list) do
    if type(t) == "table" and OnServer(t.crafter) then out[#out + 1] = t end
  end
  table.sort(out, function(a, b)
    if (a.t or 0) ~= (b.t or 0) then return (a.t or 0) < (b.t or 0) end
    return a.id < b.id
  end)
  return out
end

local function Sum(t) local n = 0 for _, v in pairs(t or {}) do n = n + v end return n end
local function ToSend(t, itemID) return math.max(0, ((t.mail or {})[itemID] or 0) - ((t.sent or {})[itemID] or 0)) end
A.ToSend = ToSend
local function SendLeft(t)
  local n = 0
  for id in pairs(t.mail or {}) do n = n + ToSend(t, id) end
  return n
end
A.SendLeft = SendLeft
local function BackTotal(t) return (t.count or 0) * (t.perCraft or 1) end
local function BackDue(t) return math.max(0, (t.made or 0) * (t.perCraft or 1) - (t.back or 0)) end

-- Anything happened to it yet (mailed, made, sent back)?
function A.Started(t) return Sum(t.sent) > 0 or (t.made or 0) > 0 or (t.back or 0) > 0 end

local function Done(t) return (t.made or 0) >= (t.count or 0) and (t.back or 0) >= BackTotal(t) end

local function Tidy()
  local list = Store().list
  for id, t in pairs(list) do
    if type(t) ~= "table" or Done(t) then list[id] = nil end
  end
end

-- What the crafter has of an item (bags, bank, mail, on its way).
local function CrafterHas(crafterKey, itemID)
  local c = ns.db.chars[crafterKey]
  local i = c and c.inv
  if not i then return 0 end
  return ((i.bags or {})[itemID] or 0) + ((i.bank or {})[itemID] or 0) + ((i.mail or {})[itemID] or 0)
    + ((i.incoming or {})[itemID] or 0)
end

-- A new task. f: recipe, item, count, crafter (key), op, auto, note.
-- What the crafter already has (and isn't kept for its other tasks) is
-- used; the rest is to mail.
function A.Add(f)
  local res = ns.Costs.Recipe(f.recipe)
  local r = ns.db.recipes[f.recipe]
  if not (res and r and (f.count or 0) > 0 and f.crafter) then return nil end
  local s = Store()
  local kept = {}
  for _, o in ipairs(A.Tasks()) do
    if o.crafter == f.crafter then
      for id, n in pairs(o.keep or {}) do kept[id] = (kept[id] or 0) + n end
      for id, n in pairs(o.sent or {}) do kept[id] = (kept[id] or 0) + n end
    end
  end
  s.nextId = s.nextId + 1
  local t = { id = s.nextId, recipe = f.recipe, item = f.item or r.out, count = f.count, made = 0,
    perCraft = res.made or r.q1 or 1, crafter = f.crafter, crafterName = NameOf(f.crafter),
    owner = f.owner or MyKey(), ownerName = f.ownerName or UnitName("player"), t = time(),
    op = f.op, auto = f.auto, note = f.note, keep = {}, mail = {}, sent = {}, back = 0 }
  for _, p in ipairs(res.parts) do
    local want = p.qty * f.count
    local free = math.max(0, CrafterHas(t.crafter, p.id) - (kept[p.id] or 0))
    local keep = math.min(want, free)
    kept[p.id] = (kept[p.id] or 0) + keep
    if keep > 0 then t.keep[p.id] = (t.keep[p.id] or 0) + keep end
    if want - keep > 0 then t.mail[p.id] = (t.mail[p.id] or 0) + want - keep end
  end
  s.list[t.id] = t
  CM.Debug(("Task %d: %d x %s on %s for %s, %d reagents to mail."):format(t.id, t.count, tostring(r.name),
    t.crafterName, tostring(t.ownerName), Sum(t.mail)))
  return t
end

-- Is this item on a task (any stage), for that crafter (nil = any)?
function A.Ordered(crafterKey, itemID)
  for _, t in ipairs(A.Tasks()) do
    if t.item == itemID and (not crafterKey or t.crafter == crafterKey) then return true end
  end
  return false
end

-- Queue... starts over: tasks this character planned that nothing happened
-- to yet go; the ones already moving stay. Returns how many went.
function A.DropUnstarted()
  local me, n = MyKey(), 0
  local list = Store().list
  for id, t in pairs(list) do
    if type(t) == "table" and t.owner == me and not A.Started(t) then list[id] = nil; n = n + 1 end
  end
  return n
end

function A.Remove(id)
  local t = Store().list[id]
  Store().list[id] = nil
  if t then
    local r = ns.db.recipes[t.recipe]
    CM.Print(("Task List: %d x %s on %s taken off."):format(t.count or 0, r and r.name or "?", tostring(t.crafterName)))
  end
  ns.CraftList.Refresh()
end

-- Every open task this character crafts.
function A.MyCraftsAll()
  local me, out = MyKey(), {}
  for _, t in ipairs(A.Tasks()) do if t.crafter == me then out[#out + 1] = t end end
  return out
end

-- Tasks this character still has to craft: { { task, left }, ... }.
function A.MyCrafts()
  local out = {}
  for _, t in ipairs(A.MyCraftsAll()) do
    local left = (t.count or 0) - (t.made or 0)
    if left > 0 then out[#out + 1] = { task = t, left = left } end
  end
  return out
end

-- A craft finished on this character: one made for the oldest task that
-- wants this recipe. True when a task took it.
function A.CraftDone(recipeID)
  for _, x in ipairs(A.MyCrafts()) do
    if x.task.recipe == recipeID then
      x.task.made = (x.task.made or 0) + 1
      return true
    end
  end
  return false
end

-- ------------------------------------------------------------------
-- Stages, as seen from the character you are on.
-- ------------------------------------------------------------------
-- For every task, per reagent still to mail, where it is now:
-- { [taskId] = { [itemID] = { left, bags, mail, bank, other = { [name] = n }, buy } } }.
-- The oldest task takes what there is first.
function A.Progress(tasks)
  tasks = tasks or A.Tasks()
  local me = MyKey()
  local pool = {}
  local function Pool(itemID)
    local p = pool[itemID]
    if p then return p end
    local w = ns.Inventory.Where(itemID)
    p = { bags = w.bags or 0, mail = w.mail or 0, bank = w.bank or 0, other = {} }
    for key, c in pairs(ns.db.chars) do
      if key ~= me and OnServer(key) and c.inv then
        local n = CrafterHas(key, itemID)
        if n > 0 then p.other[key] = n end
      end
    end
    -- What a crafter keeps or was already sent is its own.
    for _, t in ipairs(tasks) do
      if p.other[t.crafter] then
        local held = ((t.keep or {})[itemID] or 0) + ((t.sent or {})[itemID] or 0)
        p.other[t.crafter] = math.max(0, p.other[t.crafter] - held)
      end
    end
    pool[itemID] = p
    return p
  end
  local out = {}
  for _, t in ipairs(tasks) do
    local per = {}
    out[t.id] = per
    for itemID in pairs(t.mail or {}) do
      local left = ToSend(t, itemID)
      if left > 0 then
        local x = { left = left, bags = 0, mail = 0, bank = 0, other = {}, buy = 0 }
        local rest = left
        local p = Pool(itemID)
        local function Take(n) local k = math.max(0, math.min(rest, n or 0)); rest = rest - k; return k end
        if t.crafter ~= me then
          -- Ready to mail from here: bags first, then mailbox, then bank.
          x.bags = Take(p.bags); p.bags = p.bags - x.bags
          x.mail = Take(p.mail); p.mail = p.mail - x.mail
          x.bank = Take(p.bank); p.bank = p.bank - x.bank
        end
        local keys = {}
        for key in pairs(p.other) do if key ~= t.crafter then keys[#keys + 1] = key end end
        table.sort(keys)
        for _, key in ipairs(keys) do
          local k = Take(p.other[key])
          if k > 0 then
            p.other[key] = p.other[key] - k
            x.other[NameOf(key)] = k
          end
        end
        x.buy = rest
        per[itemID] = x
      end
    end
  end
  return out
end

-- The stage a task is at: key, short text, and one line per stage for the
-- tooltip. prog = A.Progress()[t.id].
function A.Stage(t, prog)
  prog = prog or {}
  local me = MyKey()
  local buy, mail, bank, bags, other = 0, 0, 0, 0, {}
  for _, x in pairs(prog) do
    buy, mail, bank, bags = buy + x.buy, mail + x.mail, bank + x.bank, bags + x.bags
    for name, n in pairs(x.other) do other[name] = (other[name] or 0) + n end
  end
  local toMail, sent = Sum(t.mail), Sum(t.sent)
  local left = SendLeft(t)
  local stages = {}
  local function Line(done, text) stages[#stages + 1] = (done and (GREEN .. "Done:|r ") or "") .. text end
  Line(buy == 0, buy > 0 and ("Buy on AH: %d still to buy"):format(buy) or "Buy on AH")
  local parts = {}
  if mail > 0 then parts[#parts + 1] = ("%d in the mailbox"):format(mail) end
  if bank > 0 then parts[#parts + 1] = ("%d in the bank"):format(bank) end
  for name, n in pairs(other) do parts[#parts + 1] = ("%d on %s"):format(n, name) end
  Line(#parts == 0, #parts > 0 and ("Pick up: " .. table.concat(parts, ", ")) or "Pick up from mail")
  Line(left == 0, ("Mail to %s: %d of %d sent"):format(t.crafterName, sent, toMail))
  Line((t.made or 0) >= t.count, ("Craft on %s: %d of %d made"):format(t.crafterName, t.made or 0, t.count))
  Line((t.back or 0) >= BackTotal(t), ("Mail back to %s: %d of %d"):format(tostring(t.ownerName), t.back or 0, BackTotal(t)))
  local key, short
  if left > 0 then
    if t.crafter == me then key, short = "wait", ("waiting for %d reagents"):format(left)
    elseif buy > 0 then key, short = "buy", "buy on AH"
    elseif mail > 0 then key, short = "mail", "pick up from mail"
    elseif bank > 0 then key, short = "bank", "take from bank"
    elseif bags > 0 then key, short = "send", ("mail, %d of %d sent"):format(sent, toMail)
    else key, short = "other", ("on %s"):format(tostring(next(other)))
    end
  elseif (t.made or 0) < t.count then
    key, short = "craft", ("craft, %d of %d made"):format(t.made or 0, t.count)
  else
    key, short = "back", ("mail back, %d of %d"):format(t.back or 0, BackTotal(t))
  end
  return key, short, stages
end

-- ------------------------------------------------------------------
-- Filling in mails
-- ------------------------------------------------------------------
local function BagSlots(itemID)
  local list = {}
  local last = math.max(NUM_TOTAL_EQUIPPED_BAG_SLOTS or 0, NUM_BAG_SLOTS or 4, 5)
  for bag = 0, last do
    for slot = 1, C_Container.GetContainerNumSlots(bag) or 0 do
      local info = C_Container.GetContainerItemInfo(bag, slot)
      if info and info.itemID == itemID and not info.isLocked then
        list[#list + 1] = { bag = bag, slot = slot, count = info.stackCount or 1 }
      end
    end
  end
  table.sort(list, function(a, b) return a.count > b.count end)
  return list
end

-- Fills the open Send Mail window: to = the character's name,
-- items = { { id, count }, ... }. Whole stacks first, the rest split off.
-- You press Send. Returns how many stacks went in.
local function Fill(to, items)
  if not (SendMailFrame and SendMailFrame:IsShown()) then
    CM.Print("Open the Send Mail tab of the mailbox first.")
    return 0
  end
  local full = CM.MailTo and CM.MailTo.FullName and CM.MailTo.FullName(to) or nil
  if not full then
    CM.Print(("Log in once on %s so the addon knows the full name, then try again."):format(to))
    return 0
  end
  if ClearSendMail then ClearSendMail() end
  SendMailNameEditBox:SetText(full)
  local slot = 0
  for _, it in ipairs(items) do
    local left = it.count
    for _, s in ipairs(BagSlots(it.id)) do
      if left <= 0 or slot >= MAX_ATTACH then break end
      if s.count <= left then
        C_Container.PickupContainerItem(s.bag, s.slot)
        left = left - s.count
      else
        C_Container.SplitContainerItem(s.bag, s.slot, left)
        left = 0
      end
      slot = slot + 1
      ClickSendMailItemButton(slot)
    end
  end
  if GetCursorInfo and GetCursorInfo() then ClearCursor() end
  if SendMailSubjectEditBox then SendMailSubjectEditBox:SetText("CueTheCashier: crafting") end
  return slot
end

-- What to mail to each crafter from here:
-- { [name] = { items = { { id, count }, ... }, sent, toMail } }.
function A.MailWork()
  local me, out = MyKey(), {}
  for _, t in ipairs(A.Tasks()) do
    if t.crafter ~= me then
      local a = out[t.crafterName] or { items = {}, byID = {}, sent = 0, toMail = 0 }
      out[t.crafterName] = a
      a.sent, a.toMail = a.sent + Sum(t.sent), a.toMail + Sum(t.mail)
      for itemID in pairs(t.mail or {}) do
        local n = ToSend(t, itemID)
        if n > 0 then
          local it = a.byID[itemID]
          if not it then it = { id = itemID, count = 0 }; a.byID[itemID] = it; a.items[#a.items + 1] = it end
          it.count = it.count + n
        end
      end
    end
  end
  for name, a in pairs(out) do
    if #a.items == 0 then out[name] = nil else table.sort(a.items, function(x, y) return x.id < y.id end) end
  end
  return out
end

-- Made items to mail back from here: { [ownerName] = { { id, count }, ... } }.
function A.BackWork()
  local out = {}
  for _, t in ipairs(A.MyCraftsAll()) do
    local due = BackDue(t)
    if due > 0 then
      local list = out[t.ownerName] or {}
      out[t.ownerName] = list
      local found
      for _, it in ipairs(list) do if it.id == t.item then found = it end end
      if not found then found = { id = t.item, count = 0 }; list[#list + 1] = found end
      found.count = found.count + due
    end
  end
  return out
end

-- 0.55.0 rows: made items to mail back, per character.
function A.OldSendBack()
  local c = ns.Char()
  if type(c.sendBack) ~= "table" then return {} end
  return c.sendBack
end

-- Something to mail from here (the Task List opens at the mailbox)?
function A.HasMailWork()
  local function InBags(list)
    for _, it in ipairs(list) do
      if (CM.ItemCount and CM.ItemCount(it.id, false) or 0) > 0 then return true end
    end
  end
  for _, a in pairs(A.MailWork()) do if InBags(a.items) then return true end end
  for _, list in pairs(A.BackWork()) do if InBags(list) then return true end end
  for itemID in pairs(A.OldSendBack()) do if InBags({ { id = itemID } }) then return true end end
  return false
end

-- "Mail to <crafter>": what your bags have of its reagents.
function A.MailTo(who)
  local a = A.MailWork()[who]
  if not a then return end
  local items = {}
  for _, it in ipairs(a.items) do
    local have = CM.ItemCount and CM.ItemCount(it.id, false) or 0
    local n = math.min(have, it.count)
    if n > 0 then items[#items + 1] = { id = it.id, count = n } end
  end
  if #items == 0 then
    CM.Print(("None of %s's reagents are in your bags yet."):format(who))
    return
  end
  local n = Fill(who, items)
  if n > 0 then
    CM.Print(("Mail to %s filled with %d stacks. Press Send. More mails are fine: the task counts all of them."):format(who, n))
  end
end

-- "Mail back to <owner>": the made items in your bags.
function A.MailBack(to)
  local items, seen = {}, {}
  local function AddItem(id, want)
    local have = (CM.ItemCount and CM.ItemCount(id, false) or 0) - (seen[id] or 0)
    local n = math.min(have, want or 0)
    if n > 0 then
      seen[id] = (seen[id] or 0) + n
      items[#items + 1] = { id = id, count = n }
    end
  end
  for _, it in ipairs(A.BackWork()[to] or {}) do AddItem(it.id, it.count) end
  for itemID, b in pairs(A.OldSendBack()) do if b.to == to then AddItem(itemID, b.count) end end
  if #items == 0 then return end
  local n = Fill(to, items)
  if n > 0 then CM.Print(("Mail to %s filled with %d stacks to sell. Press Send."):format(to, n)) end
end

-- ------------------------------------------------------------------
-- Every mail you send counts: reagents that went to a crafter go on its
-- tasks, made items that went back close theirs. Mails you fill in
-- yourself count too.
-- ------------------------------------------------------------------
local sending = {} -- in send order: { to = first name, lower case, items = { [itemID] = n } }

local function Attachments()
  local items = {}
  if not GetSendMailItem then return items end
  for i = 1, MAX_ATTACH do
    local _, itemID, _, count = GetSendMailItem(i)
    if itemID then items[itemID] = (items[itemID] or 0) + (count or 1) end
  end
  return items
end

function A.Sending(to)
  local first = to and tostring(to):match("^(%S+)")
  if not first then return end
  first = first:gsub("%-.*$", ""):lower()
  sending[#sending + 1] = { to = first, items = Attachments() }
end

-- Counts a mail that went out. m = { to = lower-case first name, items }.
function A.Counted(m)
  if not (m and m.items and next(m.items)) then return end
  local me = MyKey()
  local changed = false
  for itemID, n in pairs(m.items) do
    local left = n
    -- reagents to a crafter, oldest task first
    for _, t in ipairs(A.Tasks()) do
      if left <= 0 then break end
      if t.crafter ~= me and tostring(t.crafterName):lower() == m.to then
        local k = math.min(left, ToSend(t, itemID))
        if k > 0 then
          t.sent = t.sent or {}
          t.sent[itemID] = (t.sent[itemID] or 0) + k
          left = left - k
          changed = true
          ns.Inventory.SentTo(t.crafter, itemID, k)
          CM.Debug(("Task %d: %d x %s sent to %s (%d of %d)."):format(t.id, k, ns.Costs.ItemName(itemID),
            t.crafterName, Sum(t.sent), Sum(t.mail)))
        end
      end
    end
    -- made items back to the owner
    for _, t in ipairs(A.Tasks()) do
      if left <= 0 then break end
      if t.crafter == me and t.item == itemID and tostring(t.ownerName):lower() == m.to then
        local k = math.min(left, BackDue(t))
        if k > 0 then
          t.back = (t.back or 0) + k
          left = left - k
          changed = true
          if t.owner then ns.Inventory.SentTo(t.owner, itemID, k) end
        end
      end
    end
    -- 0.55.0 rows
    local b = A.OldSendBack()[itemID]
    if left > 0 and b and tostring(b.to):lower() == m.to then
      b.count = (b.count or 0) - left
      if b.count <= 0 then A.OldSendBack()[itemID] = nil end
      changed = true
    end
  end
  for _, t in ipairs(A.Tasks()) do
    if Done(t) then
      local r = ns.db.recipes[t.recipe]
      CM.Print(("Task done: %d x %s, made on %s, mailed to %s."):format(t.count, r and r.name or "?",
        tostring(t.crafterName), tostring(t.ownerName)))
    end
  end
  Tidy()
  if changed then ns.CraftList.Refresh() end
end

function A.MailSent() A.Counted(table.remove(sending, 1)) end
function A.MailFailed() table.remove(sending, 1) end

-- ------------------------------------------------------------------
-- 0.55.0 data: orders and planned alt crafts become tasks (at login, on
-- any character: the saved data is shared).
-- ------------------------------------------------------------------
function A.Migrate()
  local orders = ns.db.altOrders
  local n = 0
  if type(orders) == "table" then
    for key, list in pairs(orders) do
      if OnServer(key) and type(list) == "table" then
        for _, x in ipairs(list) do
          local r = x.recipe and ns.db.recipes[x.recipe]
          if r and (x.count or 0) > 0 then
            local s = Store()
            s.nextId = s.nextId + 1
            local res = ns.Costs.Recipe(x.recipe)
            -- Its 0.55.0 mail went out already: nothing left to mail.
            s.list[s.nextId] = { id = s.nextId, recipe = x.recipe, item = x.item or r.out, count = x.count, made = 0,
              perCraft = (res and res.made) or r.q1 or 1, crafter = key, crafterName = NameOf(key),
              owner = x.from and KeyOf(x.from) or nil, ownerName = x.from or "?", t = x.t or time(),
              keep = {}, mail = {}, sent = {}, back = 0 }
            n = n + 1
          end
        end
        orders[key] = nil
      end
    end
    if not next(orders) then ns.db.altOrders = nil end
  end
  local me = MyKey()
  local planned = ns.CraftList.Elsewhere()
  for itemID, x in pairs(planned) do
    if x.recipe and x.key and x.key ~= me and not A.Ordered(x.key, itemID) then
      if A.Add({ recipe = x.recipe, item = itemID, count = x.count, crafter = x.key, op = x.op, auto = x.auto, note = x.note }) then
        planned[itemID] = nil
        n = n + 1
      end
    end
  end
  Tidy()
  if n > 0 then CM.Debug(("Alt crafts: %d crafts from 0.55.0 are shared tasks now."):format(n)) end
  return n
end
A.TakeOrders = A.Migrate -- old name

-- ------------------------------------------------------------------
-- Task List lines
-- ------------------------------------------------------------------
-- "Crafts on your characters": every task, and what the other
-- characters have queued themselves. The same on every character.
function A.TaskLines(lines, Header, Name)
  local tasks = A.Tasks()
  local others = {}
  for _, c in ipairs(ns.Crafters.Here()) do
    if not c.me and type(c.char.queue) == "table" then
      for rid, n in pairs(c.char.queue) do
        if (n or 0) > 0 then others[#others + 1] = { name = c.name, rid = rid, n = n } end
      end
    end
  end
  if #tasks == 0 and #others == 0 then return end
  table.sort(others, function(a, b)
    if a.name ~= b.name then return a.name < b.name end
    return a.rid < b.rid
  end)
  local me = MyKey()
  Header("Crafts on your characters")
  local prog = A.Progress(tasks)
  for _, t in ipairs(tasks) do
    local key, short, stages = A.Stage(t, prog[t.id])
    -- White when the next step is yours on this character, gray when
    -- it waits for another one.
    local here
    if t.crafter == me then here = key == "craft" or key == "back"
    else here = key == "buy" or key == "mail" or key == "bank" or key == "send" end
    local col = here and "" or GRAY
    local r = ns.db.recipes[t.recipe]
    local tip = { ("Made on %s, for %s."):format(t.crafterName, tostring(t.ownerName)) }
    for _, s in ipairs(stages) do tip[#tip + 1] = s end
    local ids = {}
    for itemID in pairs(t.mail or {}) do ids[#ids + 1] = itemID end
    table.sort(ids)
    for _, itemID in ipairs(ids) do
      tip[#tip + 1] = { "  " .. Name(itemID), ("%d of %d sent"):format((t.sent or {})[itemID] or 0, t.mail[itemID]) }
    end
    tip[#tip + 1] = "Right-click: take the task off the list (on every character)."
    lines[#lines + 1] = { left = ("%s%s: %d x %s|r"):format(col, t.crafterName, t.count, r and r.name or Name(t.item)),
      right = col .. short .. "|r", itemID = t.item, tip = tip,
      onClick = function(button) if button == "RightButton" then A.Remove(t.id) end end }
  end
  for _, o in ipairs(others) do
    local r = ns.db.recipes[o.rid]
    lines[#lines + 1] = { left = ("%s%s: %d x %s|r"):format(GRAY, o.name, o.n, r and r.name or ("recipe " .. o.rid)),
      right = GRAY .. "its own list|r",
      tip = { ("Queued on %s itself. Log in on %s to buy for it and craft it."):format(o.name, o.name) } }
  end
end

-- At the mailbox: "Mail to <crafter>" and "Mail back to <owner>".
function A.Lines(lines, Header, _, Name)
  if not (MailFrame and MailFrame:IsShown()) then return end
  local work = A.MailWork()
  local names = {}
  for who in pairs(work) do names[#names + 1] = who end
  table.sort(names)
  for _, who in ipairs(names) do
    local a = work[who]
    Header("Mail to " .. who, ("%d of %d sent"):format(a.sent, a.toMail))
    local tip = { ("Click: fills in a mail to %s with what your bags have of these. Press Send."):format(who),
      ("Every mail to %s counts, also ones you fill in yourself. The step is done when all of it was sent."):format(who) }
    for _, it in ipairs(a.items) do
      local have = CM.ItemCount and CM.ItemCount(it.id, false) or 0
      lines[#lines + 1] = { left = ("%d x %s %s"):format(it.count, Name(it.id),
          have >= it.count and "" or (GRAY .. ("(%d in bags)|r"):format(have))),
        itemID = it.id, tip = tip, onClick = function() A.MailTo(who) end }
    end
  end
  local back = A.BackWork()
  for itemID, b in pairs(A.OldSendBack()) do
    back[b.to] = back[b.to] or {}
    table.insert(back[b.to], { id = itemID, count = b.count or 0 })
  end
  local owners = {}
  for to in pairs(back) do owners[#owners + 1] = to end
  table.sort(owners)
  for _, to in ipairs(owners) do
    local rows = {}
    for _, it in ipairs(back[to]) do
      local have = CM.ItemCount and CM.ItemCount(it.id, false) or 0
      if have > 0 then rows[#rows + 1] = { id = it.id, count = math.min(have, it.count) } end
    end
    if #rows > 0 then
      Header("Mail back to " .. to, "to sell")
      for _, it in ipairs(rows) do
        lines[#lines + 1] = { left = ("%d x %s"):format(it.count, Name(it.id)), itemID = it.id,
          tip = { ("Made for %s. Click: fills in a mail to %s with them. Press Send."):format(to, to) },
          onClick = function() A.MailBack(to) end }
      end
    end
  end
end

function A.Register()
  if SendMail and hooksecurefunc then
    hooksecurefunc("SendMail", function(to) ns.Safe("Alt crafts mail", A.Sending, to) end)
  end
  CM.RegisterEvent("AltCraft", "MAIL_SEND_SUCCESS", function() ns.Safe("Alt crafts mail", A.MailSent) end)
  CM.RegisterEvent("AltCraft", "MAIL_FAILED", function() A.MailFailed() end)
  CM.RegisterEvent("AltCraft", "MAIL_CLOSED", function() wipe(sending) end)
end
