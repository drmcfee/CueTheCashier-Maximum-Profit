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
--                        the task, for selling; since 0.66.0 to the one
--                        named in "Send finished crafts to" when set. When
--                        that is the crafter itself, nothing is mailed back.
-- After step 5 the task is done and goes away.
--
-- Saved (account-wide):
--   db.tasks = { nextId, list = { [id] = task } }
--   task = { id, recipe, item, count, made, perCraft, crafter (key),
--     crafterName, owner (key), ownerName, t, op, auto, note,
--     queuedBy (key, 0.66.0: who pressed Queue; owner = where made items go),
--     keep = { [itemID] = n }   what the crafter already had for it
--     mail = { [itemID] = n }   what has to be mailed to the crafter
--     sent = { [itemID] = n }   what was mailed so far
--     makes = { [itemID] = n }  reagents the crafter makes first (0.57.0)
--     back = n, plan = 2 }      made items mailed back so far
-- Older saved data (0.55.0): db.altOrders and chars[key].sendBack. Orders
-- become tasks at login; old sendBack rows still show until mailed.
-- Copyright (C) 2026 drmcfee. Licensed under the GNU GPL v3 or later; see LICENSE.
local _, ns = ...
local CM = CueTheCashier

local A = {}
ns.AltCraft = A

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
-- 0.66.0: finished crafts stay on the crafter (it is where they should go).
local function KeepsMade(t) return t.owner ~= nil and t.owner == t.crafter end
A.KeepsMade = KeepsMade
local function BackDue(t)
  if KeepsMade(t) then return 0 end
  return math.max(0, (t.made or 0) * (t.perCraft or 1) - (t.back or 0))
end
local function BackOpen(t) return not KeepsMade(t) and (t.back or 0) < BackTotal(t) end

-- Anything happened to it yet (mailed, made, sent back)?
function A.Started(t) return Sum(t.sent) > 0 or (t.made or 0) > 0 or (t.back or 0) > 0 end

local function Done(t)
  if t.held then return false end -- waits for the supply answer
  return (t.made or 0) >= (t.count or 0) and not BackOpen(t)
end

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

-- What a crafter's other tasks already hold: { [itemID] = n } (kept + sent).
local function KeptFor(crafterKey, skip)
  local kept = {}
  for _, o in ipairs(A.Tasks()) do
    if o.crafter == crafterKey and o ~= skip then
      for id, n in pairs(o.keep or {}) do kept[id] = (kept[id] or 0) + n end
      for id, n in pairs(o.sent or {}) do kept[id] = (kept[id] or 0) + n end
    end
  end
  return kept
end

-- 0.57.0: a reagent the crafter makes itself (cheapest made, and it knows
-- the recipe) isn't mailed: its own reagents are, and the crafter makes it
-- first (a tester's Bolt of Linen: Linen Cloth goes to the tailor).
local function CrafterMakes(crafterKey, itemID)
  local c = ns.db.chars[crafterKey]
  if not c or ns.Blocked.Never(itemID) then return nil end
  local _, how = ns.Costs.ReagentPrice(itemID)
  if how ~= "craft" then return nil end
  return ns.Crafters.RecipeOf(c, itemID)
end

-- Fills t.keep / t.mail / t.makes for `qty` of an item the crafter needs.
local function Need(t, kept, itemID, qty, depth)
  local free = math.max(0, CrafterHas(t.crafter, itemID) - (kept[itemID] or 0))
  local keep = math.min(qty, free)
  if keep > 0 then
    kept[itemID] = (kept[itemID] or 0) + keep
    t.keep[itemID] = (t.keep[itemID] or 0) + keep
  end
  local rest = qty - keep
  if rest <= 0 then return end
  local rid = depth < 4 and CrafterMakes(t.crafter, itemID)
  local res = rid and ns.Costs.Recipe(rid)
  if res and res.parts and #res.parts > 0 then
    local n = math.ceil(rest / math.max(1, res.made or 1))
    t.makes[itemID] = (t.makes[itemID] or 0) + n * math.max(1, res.made or 1)
    for _, p in ipairs(res.parts) do Need(t, kept, p.id, p.qty * n, depth + 1) end
  else
    t.mail[itemID] = (t.mail[itemID] or 0) + rest
  end
end

-- (Re)plans what a task needs for its crafts still to make: what the
-- crafter has (and isn't held for its other tasks) is used; the rest is to
-- mail. Already sent items are in the crafter's stock, so they count.
local function Plan(t, left)
  local res = ns.Costs.Recipe(t.recipe)
  if not res then return false end
  local kept = KeptFor(t.crafter, t)
  t.keep, t.mail, t.sent, t.makes = {}, {}, {}, {}
  for _, p in ipairs(res.parts) do Need(t, kept, p.id, p.qty * left, 0) end
  t.plan = 2
  return true
end

-- 0.57.0: what other characters queued themselves, as plans like tasks
-- (not saved, worked out again each time from their stock): one per
-- character, { queue = true, id = "q:<key>", crafter, crafterName,
-- keep, mail, makes, sent = {} }. Their reagents are bought on any
-- character and mailed to them, so the shopping list is the same everywhere.
function A.QueueTasks()
  local me, out = MyKey(), {}
  for _, c in ipairs(ns.Crafters.Here()) do
    if c.key ~= me and type(c.char.queue) == "table" and next(c.char.queue) then
      local t = { queue = true, id = "q:" .. c.key, crafter = c.key, crafterName = c.name,
        keep = {}, mail = {}, sent = {}, makes = {}, t = 0 }
      local kept = KeptFor(c.key)
      local ids = {}
      for rid, n in pairs(c.char.queue) do if (n or 0) > 0 then ids[#ids + 1] = rid end end
      table.sort(ids)
      for _, rid in ipairs(ids) do
        local res = ns.Costs.Recipe(rid)
        for _, p in ipairs(res and res.parts or {}) do Need(t, kept, p.id, p.qty * c.char.queue[rid], 0) end
      end
      if next(t.mail) then out[#out + 1] = t end
    end
  end
  return out
end

-- A new task. f: recipe, item, count, crafter (key), op, auto, note.
function A.Add(f)
  local res = ns.Costs.Recipe(f.recipe)
  local r = ns.db.recipes[f.recipe]
  if not (res and r and (f.count or 0) > 0 and f.crafter) then return nil end
  local s = Store()
  s.nextId = s.nextId + 1
  -- 0.66.0: made items go to the "Send finished crafts to" character, else
  -- to the one that pressed Queue (as before).
  local owner = f.owner or A.TargetKey() or MyKey()
  local t = { id = s.nextId, recipe = f.recipe, item = f.item or r.out, count = f.count, made = 0,
    perCraft = res.made or r.q1 or 1, crafter = f.crafter, crafterName = NameOf(f.crafter),
    owner = owner, ownerName = NameOf(owner), queuedBy = MyKey(), t = time(),
    op = f.op, auto = f.auto, note = f.note, back = 0 }
  Plan(t, f.count)
  s.list[t.id] = t
  ns.ListChanged()
  CM.Debug(("Task %d: %d x %s on %s for %s, %d reagents to mail."):format(t.id, t.count, tostring(r.name),
    t.crafterName, tostring(t.ownerName), Sum(t.mail)))
  return t
end

-- Is this item on a task (any stage), for that crafter (nil = any)?
-- Returns the task (the oldest) or false.
function A.Ordered(crafterKey, itemID)
  for _, t in ipairs(A.Tasks()) do
    if t.item == itemID and (not crafterKey or t.crafter == crafterKey) then return t end
  end
  return false
end

-- Who planned a task (pressed Queue). Tasks from before 0.66.0: the owner.
function A.PlannedBy(t) return t.queuedBy or t.owner end

-- Start over: tasks this character planned that nothing happened to yet
-- go; the ones already moving stay. Returns how many went.
function A.DropUnstarted()
  local me, n = MyKey(), 0
  local list = Store().list
  for id, t in pairs(list) do
    if type(t) == "table" and A.PlannedBy(t) == me and not A.Started(t) then list[id] = nil; n = n + 1 end
  end
  return n
end

-- 0.66.0, Queue updates the list in place. f as for A.Add. A task for the
-- same item on the same crafter (whoever planned it) keeps its place, its
-- stage and where its crafts go: only the count changes, and only while
-- nothing happened to it yet (a moving task stays as it is). Otherwise a
-- new task, at the bottom. Returns the task and "new" | "changed" | "same".
function A.Update(f)
  local t = A.Ordered(f.crafter, f.item)
  if not t then
    t = A.Add(f)
    return t, t and "new" or nil
  end
  if A.Started(t) or t.held or (t.count or 0) == f.count then return t, "same" end
  local was = t.count
  t.count = f.count
  ns.ListChanged()
  Plan(t, t.count)
  CM.Debug(("Task %d: %s on %s, %d -> %d (Queue updates in place)."):format(t.id, ns.Costs.ItemName(t.item),
    tostring(t.crafterName), was or 0, t.count))
  return t, "changed"
end

-- 0.66.0: tasks this character planned that weren't asked for again and
-- nothing happened to yet. keep = { [taskId] = true } for the ones that
-- were; inScope(t) = the Queue choice covers it. Returns how many went.
function A.DropUnwanted(keep, inScope)
  local me, n = MyKey(), 0
  local list = Store().list
  for id, t in pairs(list) do
    if type(t) == "table" and OnServer(t.crafter) and A.PlannedBy(t) == me and not keep[id]
      and not A.Started(t) and not t.held and inScope(t) then
      list[id] = nil
      n = n + 1
      ns.ListChanged()
      CM.Debug(("Task %d: %s on %s taken off (no longer worth making)."):format(id, ns.Costs.ItemName(t.item),
        tostring(t.crafterName)))
    end
  end
  return n
end

-- ------------------------------------------------------------------
-- "Send finished crafts to" (0.66.0, Settings > Crafting). Saved per
-- server: ns.db.settings.sendCraftsTo[serverKey] = character key. nil =
-- the character that pressed Queue (as before 0.66.0).
-- ------------------------------------------------------------------
function A.TargetKey()
  local s = ns.db.settings.sendCraftsTo
  local key = type(s) == "table" and s[Server()]
  if type(key) == "string" and OnServer(key) and ns.db.chars[key] then return key end
  return nil
end

function A.TargetOptions()
  local out = { { "", "Who queued" } }
  for _, c in ipairs(ns.Crafters.Here()) do out[#out + 1] = { c.key, c.name } end
  return out
end

function A.SetTarget(key)
  local s = ns.db.settings
  if type(s.sendCraftsTo) ~= "table" then s.sendCraftsTo = {} end
  if key == "" then key = nil end
  if s.sendCraftsTo[Server()] == key then return end
  s.sendCraftsTo[Server()] = key
  local n = A.Retarget()
  CM.Print(("Finished crafts now go to %s%s."):format(key and NameOf(key) or "the character that pressed Queue",
    n > 0 and (" (%d %s on the Task List changed)"):format(n, n == 1 and "row" or "rows") or ""))
end

-- Everything not mailed back yet goes to the current target: shared tasks
-- and the made-item rows of crafts in a character's own profession.
-- Returns how many changed.
function A.Retarget()
  ns.ListChanged()
  local target, n = A.TargetKey(), 0
  for _, t in ipairs(A.Tasks()) do
    t.queuedBy = t.queuedBy or t.owner
    local open = KeepsMade(t) or (t.back or 0) < BackTotal(t)
    local to = target or A.PlannedBy(t)
    if open and to and to ~= t.owner then
      -- What already went back stays counted; the rest goes to the new one.
      if KeepsMade(t) then t.back = 0 end
      CM.Debug(("Task %d: finished crafts now go to %s (was %s)."):format(t.id, NameOf(to), tostring(t.ownerName)))
      t.owner, t.ownerName = to, NameOf(to)
      n = n + 1
    end
  end
  for _, c in ipairs(ns.Crafters.Here()) do
    local sb = c.char.sendBack
    if type(sb) == "table" then
      for itemID, b in pairs(sb) do
        if type(b) == "table" and b.setting then
          if not target or target == c.key then
            sb[itemID] = nil -- it stays where it was made
            n = n + 1
          elseif b.to ~= NameOf(target) then
            b.to = NameOf(target)
            n = n + 1
          end
        end
      end
    end
  end
  Tidy()
  CM.Log(("Send finished crafts to: %s, %d rows changed."):format(target and NameOf(target) or "who pressed Queue", n))
  if ns.CraftList and ns.CraftList.Refresh then ns.CraftList.Refresh() end
  return n
end

-- A craft in this character's own profession was made (not for a shared
-- task, not as a reagent for another craft on the list). When "Send
-- finished crafts to" names another character, the made items get a
-- "mail to" row on the Task List, like shared tasks' mail back.
function A.OwnCraftMade(itemID, n)
  local target = A.TargetKey()
  if not (target and itemID and (n or 0) > 0) or target == MyKey() then return end
  local c = ns.Char()
  if type(c.sendBack) ~= "table" then c.sendBack = {} end
  local name = NameOf(target)
  local b = c.sendBack[itemID]
  if type(b) == "table" and b.to == name then
    b.count = (b.count or 0) + n
    b.setting = true
  else
    if type(b) == "table" then
      CM.Log(("Mail row for %s was to %s; now %s."):format(ns.Costs.ItemName(itemID), tostring(b.to), name))
    end
    c.sendBack[itemID] = { to = name, count = n, setting = true }
  end
  CM.Debug(("Made %d x %s: mail to %s."):format(n, ns.Costs.ItemName(itemID), name))
end

-- Clear (0.57.0): every task on this server goes. Returns how many.
function A.ClearAll()
  ns.ListChanged()
  local list, n = Store().list, 0
  for id, t in pairs(list) do
    if type(t) ~= "table" or OnServer(t.crafter) then list[id] = nil; n = n + 1 end
  end
  return n
end

-- The supply check (0.58.0) holds a task back with 0 and sets what the
-- auction house has. Only for tasks nothing happened to yet.
function A.SetCount(t, n)
  ns.ListChanged()
  t.count = math.max(0, n or 0)
  t.held = t.count == 0 or nil
  Plan(t, t.count)
end

function A.Remove(id, quiet)
  ns.ListChanged()
  local t = Store().list[id]
  Store().list[id] = nil
  if t and not quiet then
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
      local t = x.task
      t.made = (t.made or 0) + 1
      if Done(t) then
        -- 0.66.0: crafts that stay on the crafter end here (no mail back).
        local r = ns.db.recipes[t.recipe]
        CM.Print(("Task done: %d x %s, made on %s, kept there."):format(t.count, r and r.name or "?", tostring(t.crafterName)))
        Tidy()
      end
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
  if KeepsMade(t) then
    Line((t.made or 0) >= t.count, ("Keep on %s (Send finished crafts to)"):format(tostring(t.crafterName)))
  else
    Line((t.back or 0) >= BackTotal(t), ("Mail back to %s: %d of %d"):format(tostring(t.ownerName), t.back or 0, BackTotal(t)))
  end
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
-- 0.62.0: finding stacks, splitting, attaching and trimming the mail are
-- LibBagStacks-1.0's job (shared with the bank and Bank Moves).
local S = LibStub("LibBagStacks-1.0")


-- What the open mail has attached: { [itemID] = n }.
local function Attached() return (S.MailAttached()) end
A.Attached = Attached

-- 0.57.0 (a tester sent 20 Coarse Thread where 9 were asked): after
-- filling, compare what is attached with what was asked. 0.58.0 (it
-- happened again: 20 Light Leather for 1): an attachment with more than
-- asked is taken out of the mail again and chat says what to add by hand,
-- so a mail never goes out with too much.
local function Verify(want)
  local parts = {}
  for id, n in pairs(Attached()) do parts[#parts + 1] = n .. " x " .. ns.Costs.ItemName(id) end
  CM.Log("Mail filled: " .. (#parts > 0 and table.concat(parts, ", ") or "nothing"))
  local bad = {}
  for _, b in ipairs(S.MailTrim(want)) do
    bad[#bad + 1] = ("%d x %s"):format(b.missing, ns.Costs.ItemName(b.id))
  end
  if #bad > 0 then
    CM.Print("|cffff8040The mail got more than needed, so that was taken out again.|r Add by hand: "
      .. table.concat(bad, ", ") .. ".")
  end
  return #bad == 0
end
A.Verify = Verify

-- Fills the open Send Mail window: to = the character's name,
-- items = { { id, count }, ... }. You press Send. done(n) is called with
-- how many stacks went in.
-- Stacks with exactly the count asked go in: a stack of exactly what is
-- left, else the biggest stacks that fit, then one split from the
-- smallest stack big enough, each split into its own free bag slot and
-- only attached once the game has made the new stack. Without a free bag
-- slot a part isn't put in; chat says to add it by hand.
local function Fill(to, items, done)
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
  if GetCursorInfo and GetCursorInfo() then ClearCursor() end
  SendMailNameEditBox:SetText(full)
  if SendMailSubjectEditBox then SendMailSubjectEditBox:SetText("CueTheCashier: crafting") end
  local want = {}
  for _, it in ipairs(items) do want[it.id] = (want[it.id] or 0) + it.count end
  S.Prepare(items, S.MailMax(), function(parts, missing)
    if not SendMailFrame:IsShown() then return end
    local manual = {}
    for _, m in ipairs(missing) do
      local name = ns.Costs.ItemName(m.id)
      if m.why == "full" then
        manual[#manual + 1] = ("%d x %s"):format(m.count, name)
      elseif m.why == "slow" then
        CM.Print(("Splitting %s took too long. Add %d by hand."):format(name, m.count))
      else
        CM.Log(("Mail fill: %d %s not put in (%s)."):format(m.count, name, tostring(m.why)))
      end
    end
    if #manual > 0 then
      -- 0.58.0 (a tester): say it clearly, also in the red text at the top
      -- of the screen, not only in chat.
      local what = table.concat(manual, ", ")
      CM.Print(("|cffff4040Bags are full:|r no free slot to split stacks, so this mail is missing %s. Send it, then click again (or free a bag slot first)."):format(what))
      if UIErrorsFrame and UIErrorsFrame.AddMessage then
        UIErrorsFrame:AddMessage("CueTheCashier: bags are full, can't split stacks. Missing: " .. what, 1, 0.25, 0.25)
      end
    end
    local n, skipped = S.MailAttach(parts)
    for _, x in ipairs(skipped) do
      CM.Log(("Mail fill: bag %d slot %d changed, %s left out."):format(x.bag, x.slot, ns.Costs.ItemName(x.id)))
    end
    Verify(want)
    if done then done(n) end
  end)
  return 0
end
A.Fill = Fill

-- 0.68.0: items mailed from one of your characters to another, for the
-- Task List's row counts (account wide; only growth counts).
-- ns.db.mailed["from\0to"][itemID] = n, names in lower case.
local function FirstName(name)
  return (tostring(name or "?"):match("^(%S+)") or "?"):gsub("%-.*$", ""):lower()
end

function A.MailedCount(from, to, itemID)
  local m = type(ns.db.mailed) == "table" and ns.db.mailed[FirstName(from) .. "\0" .. FirstName(to)]
  return m and m[itemID] or 0
end

local function CountMailed(to, items)
  ns.db.mailed = type(ns.db.mailed) == "table" and ns.db.mailed or {}
  local k = FirstName(UnitName("player")) .. "\0" .. FirstName(to)
  local m = ns.db.mailed[k] or {}
  ns.db.mailed[k] = m
  for itemID, n in pairs(items) do m[itemID] = (m[itemID] or 0) + n end
end

-- What to mail to each crafter from here:
-- { [name] = { items = { { id, count }, ... }, sent, toMail } }.
function A.MailWork()
  local me, out = MyKey(), {}
  -- 0.61.0 (a tester's click did nothing): also crafts the other
  -- character queued itself, like the "Mail: <you> to <them>" rows show.
  local all = A.Tasks()
  for _, q in ipairs(A.QueueTasks()) do all[#all + 1] = q end
  for _, t in ipairs(all) do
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
  if not a then
    CM.Print(("Nothing to mail to %s right now."):format(tostring(who)))
    return
  end
  local items = {}
  for _, it in ipairs(a.items) do
    local have = CM.ItemCount and CM.ItemCount(it.id, false) or 0
    local n = math.min(have, it.count)
    if n > 0 then items[#items + 1] = { id = it.id, count = n } end
  end
  if #items == 0 then
    CM.Print(("None of %s's reagents are in your bags yet (bought ones wait in your mailbox until you take them)."):format(who))
    return
  end
  Fill(who, items, function(n)
    if n > 0 then
      CM.Print(("Mail to %s filled with %d stacks. Press Send. More mails are fine: the task counts all of them."):format(who, n))
    else
      CM.Print(("|cffff8040Nothing went into the mail to %s.|r The log (/cmp log) says what was tried."):format(who))
    end
  end)
end

-- ------------------------------------------------------------------
-- 0.61.0 (a tester bought reagents on a bank character, then clicked
-- "Mail: <bank> to <crafter>" and nothing happened): what you buy on the
-- auction house waits in your mailbox, and mails are filled from your
-- bags. A click at the mailbox now first takes what is needed out of the
-- inbox (one attachment at a time, like the game wants), then opens the
-- Send Mail tab and fills the mail.
-- ------------------------------------------------------------------
A.InboxHas = function(itemID) return S.Inbox(itemID) end

-- items = { { id, count }, ... } wanted in the bags. Returns how many
-- attachments it takes; when more than 0, done() is called once they are
-- in the bags.
function A.TakeForMail(items, done)
  -- 0.67.0: the core's shared mailbox take (CM.MailTake).
  local n = CM.MailTake.Take(items, { say = "Taking %d mail attachments out of the mailbox first...",
    done = function() ns.Safe("Mail fill", done) end })
  return n
end

-- The click on a "Mail: <you> to <them>" row.
function A.MailClick(to, back)
  ns.Safe("Mail click", A.DoMailClick, to, back)
end

function A.DoMailClick(to, back)
  local sendOpen = SendMailFrame and SendMailFrame:IsShown()
  CM.Log(("Mail click: %s to %s (mailbox %s, send tab %s)."):format(back and "made items" or "reagents", tostring(to),
    tostring(MailFrame and MailFrame:IsShown() or false), tostring(sendOpen or false)))
  if not (MailFrame and MailFrame:IsShown()) and not sendOpen then
    CM.Print("Open a mailbox first.")
    return
  end
  local items = {}
  if back then
    for _, it in ipairs(A.BackWork()[to] or {}) do items[#items + 1] = { id = it.id, count = it.count } end
  else
    local a = A.MailWork()[to]
    for _, it in ipairs(a and a.items or {}) do items[#items + 1] = { id = it.id, count = it.count } end
  end
  local function FillNow() if back then A.MailBack(to) else A.MailTo(to) end end
  local function AfterTake()
    if not (SendMailFrame and SendMailFrame:IsShown()) and MailFrameTab2 and MailFrameTab2.Click then
      MailFrameTab2:Click()
      C_Timer.After(0.3, function() ns.Safe("Mail fill", FillNow) end)
    else
      ns.Safe("Mail fill", FillNow)
    end
  end
  -- Nothing to take: fill right away (on the Send Mail tab), as before.
  if A.TakeForMail(items, AfterTake) == 0 then AfterTake() end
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
  Fill(to, items, function(n)
    if n > 0 then CM.Print(("Mail to %s filled with %d stacks to sell. Press Send."):format(to, n)) end
  end)
end

-- ------------------------------------------------------------------
-- Every mail you send counts: reagents that went to a crafter go on its
-- tasks, made items that went back close theirs. Mails you fill in
-- yourself count too.
-- ------------------------------------------------------------------
local sending = {} -- in send order: { to = first name, lower case, items = { [itemID] = n } }

function A.Sending(to)
  local first = to and tostring(to):match("^(%S+)")
  if not first then return end
  first = first:gsub("%-.*$", ""):lower()
  sending[#sending + 1] = { to = first, items = Attached() }
end

-- Counts a mail that went out. m = { to = lower-case first name, items }.
function A.Counted(m)
  if not (m and m.items and next(m.items)) then return end
  local me = MyKey()
  local changed = false
  CountMailed(m.to, m.items)
  for itemID, n in pairs(m.items) do
    local left = n
    -- 0.68.0: items for an enchanter to disenchant (EnchanterAlt.lua)
    if ns.EnchanterAlt then
      local k = ns.EnchanterAlt.Counted(m.to, itemID, left)
      if k > 0 then left, changed = left - k, true end
    end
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
    -- 0.57.0: anything else mailed to one of your characters counts in its
    -- mailbox until it opens it (crafts it queued itself need it).
    if left > 0 then
      for _, c in ipairs(ns.Crafters.Here()) do
        if not c.me and c.name:lower() == m.to then
          ns.Inventory.SentTo(c.key, itemID, left)
          changed = true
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
  -- 0.66.0: who planned a task is kept apart from where its crafts go.
  for _, t in pairs(Store().list) do
    if type(t) == "table" and not t.queuedBy then t.queuedBy = t.owner end
  end
  -- 0.58.0: tasks still held back by an unanswered supply question when
  -- the game closed go, like your own held-back crafts.
  for id, t in pairs(Store().list) do
    if type(t) == "table" and t.held then Store().list[id] = nil end
  end
  -- 0.57.0: 0.56.0 tasks asked for reagents the crafter makes itself
  -- (Bolt of Linen). Those still waiting for mail are planned again; what
  -- was sent is in the crafter's stock, so it counts.
  for _, t in ipairs(A.Tasks()) do
    local left = (t.count or 0) - (t.made or 0)
    if t.plan ~= 2 and left > 0 and SendLeft(t) > 0 then
      local mailed = Sum(t.sent)
      if Plan(t, left) then
        n = n + 1
        CM.Debug(("Task %d planned again (0.57.0): %d mailed before, %d still to mail."):format(t.id, mailed, SendLeft(t)))
      end
    end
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
  if n > 0 then CM.Debug(("Alt crafts: %d tasks made or planned again from older versions."):format(n)) end
  return n
end
A.TakeOrders = A.Migrate -- old name

-- ------------------------------------------------------------------
-- Task List lines
-- ------------------------------------------------------------------
-- Task List parts "Mail: <has it> to <needs it>" (0.57.0, a tester's
-- wish: say which character has the item, not "0 in bags"). Reagents
-- for shared tasks, and made items going back. Parts this character sends
-- first (click at the mailbox fills the mail), then the ones other
-- characters send (gray). Returns { [holder name] = { [itemID] = n } } of
-- what other characters were shown sending.
-- part (0.65.0): "supply" = reagents on their way to a crafter, "back" =
-- finished crafts to mail to who queued them (the Task List shows these at
-- the very bottom); nil = both, as before.
function A.Lines(lines, Header, _, Name, part)
  local me = UnitName("player") or "you"
  local myKey = MyKey()
  local groups, order = {}, {}
  local function Group(from, to, back)
    if part then back = back and true or false else back = nil end
    local k = from .. "\0" .. to .. "\0" .. tostring(back)
    local g = groups[k]
    if not g then
      g = { from = from, to = to, mine = from == me, items = {}, byID = {}, back = back }
      groups[k] = g
      order[#order + 1] = g
    end
    return g
  end
  local function Item(g, id, n, where)
    local it = g.byID[id]
    if not it then it = { id = id, count = 0, where = {} }; g.byID[id] = it; g.items[#g.items + 1] = it end
    it.count = it.count + n
    if where then it.where[where] = (it.where[where] or 0) + n end
  end
  local tasks = A.Tasks()
  for _, q in ipairs(A.QueueTasks()) do tasks[#tasks + 1] = q end
  local prog = A.Progress(tasks)
  local shown = {}
  local sent, toMail = {}, {}
  for _, t in ipairs(tasks) do
    sent[t.crafterName] = (sent[t.crafterName] or 0) + Sum(t.sent)
    toMail[t.crafterName] = (toMail[t.crafterName] or 0) + Sum(t.mail)
    for itemID, x in pairs(prog[t.id] or {}) do
      if t.crafter ~= myKey then
        local g
        if x.bags > 0 then g = g or Group(me, t.crafterName); Item(g, itemID, x.bags, "bags") end
        if x.mail > 0 then g = g or Group(me, t.crafterName); Item(g, itemID, x.mail, "mail") end
        if x.bank > 0 then g = g or Group(me, t.crafterName); Item(g, itemID, x.bank, "bank") end
      end
      for name, n in pairs(x.other) do
        Item(Group(name, t.crafterName), itemID, n)
        shown[name] = shown[name] or {}
        shown[name][itemID] = (shown[name][itemID] or 0) + n
      end
    end
  end
  -- made items back to who queued them
  for to, list in pairs(A.BackWork()) do
    for _, it in ipairs(list) do Item(Group(me, to, true), it.id, it.count, "back") end
  end
  for itemID, b in pairs(A.OldSendBack()) do
    if b.to then Item(Group(me, b.to, true), itemID, b.count or 0, "back") end
  end
  table.sort(order, function(a, b)
    if a.mine ~= b.mine then return a.mine end
    if a.from ~= b.from then return a.from < b.from end
    return a.to < b.to
  end)
  for _, g in ipairs(order) do
   if not part or (part == "back") == g.back then
    table.sort(g.items, function(x, y) return x.id < y.id end)
    -- 0.68.0: each row counts down by what was mailed (core countdown).
    local open = {}
    for _, it in ipairs(g.items) do
      it.left = ns.RowLeft(("mail:%s>%s:%d%s"):format(g.from, g.to, it.id, g.back and ":b" or ""), it.count,
        A.MailedCount(g.from, g.to, it.id))
      if it.left > 0 then open[#open + 1] = it end
    end
    g.items = open
   if #open > 0 then
    local right = not g.back and toMail[g.to] and toMail[g.to] > 0 and ("%d of %d sent"):format(sent[g.to] or 0, toMail[g.to]) or nil
    if g.back then right = GRAY .. "finished crafts|r" end
    Header(("Mail: %s to %s"):format(g.from, g.to), right)
    for _, it in ipairs(g.items) do
      local tip, click, note
      if g.mine then
        local back = it.where.back
        tip = { back and ("Made for %s, to sell. Click at the mailbox: fills in a mail to %s with them. Press Send."):format(g.to, g.to)
          or ("Click at the mailbox: fills in a mail to %s with what your bags have of these. Press Send."):format(g.to),
          ("Every mail to %s counts, also ones you fill in yourself."):format(g.to) }
        if (it.where.mail or 0) > 0 then note = "in the mailbox"
        elseif (it.where.bank or 0) > 0 then note = "in the bank" end
        if note == "in the bank" then tip[#tip + 1] = "Take it out of the bank first."
        elseif note then tip[#tip + 1] = "A click takes it out of the mailbox first." end
        local to = g.to
        click = function() A.MailClick(to, back) end
      else
        tip = { ("On %s. Log in on %s and mail it to %s."):format(g.from, g.from, g.to) }
      end
      lines[#lines + 1] = { left = ("%s%d x %s|r"):format(g.mine and "" or GRAY, it.left, Name(it.id)),
        right = note and (GRAY .. note .. "|r") or nil, itemID = it.id, tip = tip, onClick = click }
    end
   end
   end
  end
  return shown
end

function A.Register()
  if SendMail and hooksecurefunc then
    hooksecurefunc("SendMail", function(to) ns.Safe("Alt crafts mail", A.Sending, to) end)
  end
  CM.RegisterEvent("AltCraft", "MAIL_SEND_SUCCESS", function() ns.Safe("Alt crafts mail", A.MailSent) end)
  CM.RegisterEvent("AltCraft", "MAIL_FAILED", function() A.MailFailed() end)
  CM.RegisterEvent("AltCraft", "MAIL_CLOSED", function() wipe(sending) end)
end
