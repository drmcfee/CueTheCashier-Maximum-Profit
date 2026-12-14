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
--     makes = { [itemID] = n }  reagents the crafter makes first (0.57.0)
--     back = n, plan = 2 }      made items mailed back so far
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

local function Done(t)
  if t.held then return false end -- waits for the supply answer
  return (t.made or 0) >= (t.count or 0) and (t.back or 0) >= BackTotal(t)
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
  local t = { id = s.nextId, recipe = f.recipe, item = f.item or r.out, count = f.count, made = 0,
    perCraft = res.made or r.q1 or 1, crafter = f.crafter, crafterName = NameOf(f.crafter),
    owner = f.owner or MyKey(), ownerName = f.ownerName or UnitName("player"), t = time(),
    op = f.op, auto = f.auto, note = f.note, back = 0 }
  Plan(t, f.count)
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

-- Clear (0.57.0): every task on this server goes. Returns how many.
function A.ClearAll()
  local list, n = Store().list, 0
  for id, t in pairs(list) do
    if type(t) ~= "table" or OnServer(t.crafter) then list[id] = nil; n = n + 1 end
  end
  return n
end

-- The supply check (0.58.0) holds a task back with 0 and sets what the
-- auction house has. Only for tasks nothing happened to yet.
function A.SetCount(t, n)
  t.count = math.max(0, n or 0)
  t.held = t.count == 0 or nil
  Plan(t, t.count)
end

function A.Remove(id, quiet)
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

local function FreeSlots()
  local list = {}
  local last = math.max(NUM_TOTAL_EQUIPPED_BAG_SLOTS or 0, NUM_BAG_SLOTS or 4)
  for bag = 0, last do
    for slot = 1, C_Container.GetContainerNumSlots(bag) or 0 do
      if not C_Container.GetContainerItemInfo(bag, slot) then list[#list + 1] = { bag = bag, slot = slot } end
    end
  end
  return list
end

-- What the open mail has attached: { [itemID] = n }.
local function Attached()
  local items = {}
  if not GetSendMailItem then return items end
  for i = 1, MAX_ATTACH do
    local _, itemID, _, count = GetSendMailItem(i)
    if itemID then items[itemID] = (items[itemID] or 0) + (count or 1) end
  end
  return items
end
A.Attached = Attached

-- 0.57.0 (a tester sent 20 Coarse Thread where 9 were asked): after
-- filling, compare what is attached with what was asked. 0.58.0 (it
-- happened again: 20 Light Leather for 1): an attachment with more than
-- asked is taken out of the mail again and chat says what to add by hand,
-- so a mail never goes out with too much.
local function Verify(want)
  local got, where = {}, {}
  if GetSendMailItem then
    for i = 1, MAX_ATTACH do
      local _, itemID, _, count = GetSendMailItem(i)
      if itemID then
        got[itemID] = (got[itemID] or 0) + (count or 1)
        where[itemID] = where[itemID] or {}
        table.insert(where[itemID], { i = i, n = count or 1 })
      end
    end
  end
  local parts = {}
  for id, n in pairs(got) do parts[#parts + 1] = n .. " x " .. ns.Costs.ItemName(id) end
  CM.Log("Mail filled: " .. (#parts > 0 and table.concat(parts, ", ") or "nothing"))
  local bad = {}
  for id, n in pairs(got) do
    local over = n - (want[id] or 0)
    if over > 0 then
      -- Take out the stacks that make it too many (biggest first).
      table.sort(where[id], function(x, y) return x.n > y.n end)
      local removed = 0
      for _, w in ipairs(where[id]) do
        if over <= 0 then break end
        if ClickSendMailItemButton then
          ClickSendMailItemButton(w.i, true)
          if GetCursorInfo and GetCursorInfo() then ClearCursor() end
          over, removed = over - w.n, removed + w.n
        end
      end
      local stillIn = n - removed
      bad[#bad + 1] = ("%d x %s"):format((want[id] or 0) - stillIn, ns.Costs.ItemName(id))
    end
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
-- 0.58.0: parts of stacks are split off first, one at a time, each into its
-- own free bag slot, waiting until the game has made the new stack. Only
-- then do stacks go into the mail, and only stacks with exactly the count
-- asked (or whole stacks that fit in it). Without a free bag slot a part
-- isn't put in; chat says to add it by hand. (Putting a split part straight
-- from the cursor into the mail attached the whole stack in game.)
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
  local want, plan, splits, manual = {}, {}, {}, {}
  local free = FreeSlots()
  local stacks = 0
  -- Plan: whole stacks to attach, and parts to split off.
  for _, it in ipairs(items) do
    want[it.id] = (want[it.id] or 0) + it.count
    local left = it.count
    -- 0.58.0 (a tester had 1 loose Light Leather but a stack of 20 was
    -- picked): a stack of exactly what is left first, then the biggest
    -- stacks that fit whole, and only then a split, from the smallest
    -- stack that is big enough.
    local pool = BagSlots(it.id) -- biggest first
    local function Take(k)
      local sl = table.remove(pool, k)
      plan[#plan + 1] = { bag = sl.bag, slot = sl.slot, id = it.id, count = sl.count }
      left, stacks = left - sl.count, stacks + 1
    end
    while left > 0 and stacks < MAX_ATTACH and #pool > 0 do
      local exact, fits
      for k, sl in ipairs(pool) do
        if sl.count == left then exact = exact or k end
        if sl.count < left then fits = fits or k end
      end
      if exact then Take(exact)
      elseif fits then Take(fits)
      else
        local sl = pool[#pool] -- smallest, and bigger than what is left
        local spot = table.remove(free, 1)
        if spot then
          splits[#splits + 1] = { from = sl, to = spot, id = it.id, count = left }
          stacks = stacks + 1
        else
          manual[#manual + 1] = ("%d x %s"):format(left, ns.Costs.ItemName(it.id))
        end
        left = 0
      end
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
  local slot = 0
  local function Attach()
    for _, x in ipairs(plan) do
      if slot >= MAX_ATTACH then break end
      local info = C_Container.GetContainerItemInfo(x.bag, x.slot)
      if info and info.itemID == x.id and (info.stackCount or 1) == x.count then
        C_Container.PickupContainerItem(x.bag, x.slot)
        slot = slot + 1
        ClickSendMailItemButton(slot)
        if GetCursorInfo and GetCursorInfo() then ClearCursor() end
      else
        CM.Log(("Mail fill: bag %d slot %d changed, %s left out."):format(x.bag, x.slot, ns.Costs.ItemName(x.id)))
      end
    end
    Verify(want)
    if done then done(slot) end
  end
  -- One split at a time; the next starts once the last one is in its slot.
  local i, tries = 0, 0
  local function NextSplit()
    if not SendMailFrame:IsShown() then return end
    local cur = splits[i]
    if cur then
      local info = C_Container.GetContainerItemInfo(cur.to.bag, cur.to.slot)
      local src = C_Container.GetContainerItemInfo(cur.from.bag, cur.from.slot)
      if not cur.placed then
        -- The split part comes to the cursor when the game answers
        -- (placing it at once gave "The item was not found" in game).
        if not GetCursorInfo or GetCursorInfo() == "item" then
          C_Container.PickupContainerItem(cur.to.bag, cur.to.slot)
          cur.placed, tries = true, 0
        else
          tries = tries + 1
        end
        if cur.placed or tries < 15 then
          C_Timer.After(0.2, function() ns.Safe("Fill mail", NextSplit) end)
          return
        end
        if GetCursorInfo and GetCursorInfo() then ClearCursor() end
        CM.Print(("Splitting %s took too long. Add %d by hand."):format(ns.Costs.ItemName(cur.id), cur.count))
      elseif info and info.itemID == cur.id and (info.stackCount or 1) == cur.count and not info.isLocked
        and not (src and src.isLocked) then
        plan[#plan + 1] = { bag = cur.to.bag, slot = cur.to.slot, id = cur.id, count = cur.count }
      else
        tries = tries + 1
        if tries < 15 then
          C_Timer.After(0.2, function() ns.Safe("Fill mail", NextSplit) end)
          return
        end
        if GetCursorInfo and GetCursorInfo() then ClearCursor() end
        CM.Print(("Splitting %s took too long. Add %d by hand."):format(ns.Costs.ItemName(cur.id), cur.count))
      end
    end
    i, tries = i + 1, 0
    cur = splits[i]
    if not cur then
      Attach()
      return
    end
    if GetCursorInfo and GetCursorInfo() then ClearCursor() end
    C_Container.SplitContainerItem(cur.from.bag, cur.from.slot, cur.count)
    C_Timer.After(0.2, function() ns.Safe("Fill mail", NextSplit) end)
  end
  if #splits == 0 then Attach() else NextSplit() end
  return slot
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
local function InboxHas(itemID)
  local list = {}
  if not (GetInboxNumItems and GetInboxItem) then return list end
  for i = 1, GetInboxNumItems() do
    local cod = GetInboxHeaderInfo and select(6, GetInboxHeaderInfo(i)) or 0
    if (cod or 0) == 0 then
      for a = 1, (ATTACHMENTS_MAX_RECEIVE or 16) do
        local _, id, _, count = GetInboxItem(i, a)
        if id == itemID then list[#list + 1] = { i = i, a = a, n = count or 1 } end
      end
    end
  end
  return list
end
A.InboxHas = InboxHas

-- items = { { id, count }, ... } wanted in the bags. Returns how many
-- attachments it takes; when more than 0, done() is called once they are
-- in the bags (or after a few seconds).
function A.TakeForMail(items, done)
  local takes, missing = {}, 0
  for _, it in ipairs(items) do
    local short = it.count - (CM.ItemCount and CM.ItemCount(it.id, false) or 0)
    if short > 0 then
      for _, m in ipairs(InboxHas(it.id)) do
        if short <= 0 then break end
        takes[#takes + 1] = { id = it.id, n = m.n }
        short = short - m.n
      end
    end
  end
  if #takes == 0 then return 0 end
  if #FreeSlots() < 1 then
    CM.Print("|cffff4040Bags are full:|r can't take the reagents out of the mailbox. Free a bag slot and click again.")
    if UIErrorsFrame and UIErrorsFrame.AddMessage then
      UIErrorsFrame:AddMessage("CueTheCashier: bags are full, can't take mail.", 1, 0.25, 0.25)
    end
    return 0
  end
  CM.Print(("Taking %d mail attachments out of the mailbox first..."):format(#takes))
  local k, tries = 0, 0
  local function Next()
    k, tries = k + 1, 0
    local x = takes[k]
    if not x or not (MailFrame and MailFrame:IsShown()) then
      C_Timer.After(0.5, function() ns.Safe("Mail fill", done) end)
      return
    end
    -- The inbox moves up when a mail empties: look the item up again.
    local m = InboxHas(x.id)[1]
    if m and #FreeSlots() > 0 then TakeInboxItem(m.i, m.a) end
    C_Timer.After(0.7, function() ns.Safe("Mail take", Next) end)
  end
  Next()
  return #takes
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
function A.Lines(lines, Header, _, Name)
  local me = UnitName("player") or "you"
  local myKey = MyKey()
  local groups, order = {}, {}
  local function Group(from, to)
    local k = from .. "\0" .. to
    local g = groups[k]
    if not g then
      g = { from = from, to = to, mine = from == me, items = {}, byID = {} }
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
    for _, it in ipairs(list) do Item(Group(me, to), it.id, it.count, "back") end
  end
  for itemID, b in pairs(A.OldSendBack()) do
    if b.to then Item(Group(me, b.to), itemID, b.count or 0, "back") end
  end
  table.sort(order, function(a, b)
    if a.mine ~= b.mine then return a.mine end
    if a.from ~= b.from then return a.from < b.from end
    return a.to < b.to
  end)
  for _, g in ipairs(order) do
    table.sort(g.items, function(x, y) return x.id < y.id end)
    local right = toMail[g.to] and toMail[g.to] > 0 and ("%d of %d sent"):format(sent[g.to] or 0, toMail[g.to]) or nil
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
      lines[#lines + 1] = { left = ("%s%d x %s|r"):format(g.mine and "" or GRAY, it.count, Name(it.id)),
        right = note and (GRAY .. note .. "|r") or nil, itemID = it.id, tip = tip, onClick = click }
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
