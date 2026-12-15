-- LibBagStacks-1.0: find, split and move item stacks between bags, bank
-- and mail, one safe step at a time.
--
-- Why a library: moving "exactly N of item X" looks easy but the game is
-- picky. A split part reaches the cursor a moment after you ask for it, a
-- slot stays locked while the server moves an item, and a mail takes only
-- what is already a stack of its own. These functions do it the careful
-- way, so every addon (and every window of ours) does it the same way.
--
-- Use:  local Stacks = LibStub("LibBagStacks-1.0")
--
-- Places ("where"): "bags" (backpack + bags), "allbags" (also the reagent
-- bag), "bank" (character bank tabs, or the classic bank + bank bags +
-- reagent bank), or your own list of bag ids.
--
-- Copyright (C) 2026 drmcfee. Licensed under the GNU GPL v3 or later.
local MAJOR, MINOR = "LibBagStacks-1.0", 1
local L = LibStub:NewLibrary(MAJOR, MINOR)
if not L then return end

-- Set this to see errors from steps (else they are silent): fn(text).
L.onError = L.onError or nil

-- Game globals are read at call time (never cached), so a newer client
-- or a test can swap them.
local function Slots(bag)
  local ok, n = pcall(C_Container.GetContainerNumSlots, bag)
  return ok and tonumber(n) or 0
end

local function Info(bag, slot) return C_Container.GetContainerItemInfo(bag, slot) end

local function Cursor() return GetCursorInfo and GetCursorInfo() end

local function ClearIfHeld() if Cursor() and ClearCursor then ClearCursor() end end

local function After(sec, fn)
  if C_Timer and C_Timer.After then C_Timer.After(sec, fn) else fn() end
end

local function Report(err)
  if L.onError then pcall(L.onError, MAJOR .. ": " .. tostring(err)) end
end

-- ------------------------------------------------------------------
-- Places
-- ------------------------------------------------------------------

-- Backpack and bags; with reagent = true also the reagent bag.
function L.Bags(reagent)
  local list = {}
  local last = NUM_BAG_SLOTS or 4
  for bag = 0, last do list[#list + 1] = bag end
  if reagent then
    local rb = Enum and Enum.BagIndex and Enum.BagIndex.ReagentBag
    for bag = last + 1, math.max(NUM_TOTAL_EQUIPPED_BAG_SLOTS or 0, rb or 0, last + 1) do list[#list + 1] = bag end
  end
  return list
end

-- The bank: character bank tabs when the game has them, else the classic
-- bank, its bags and the reagent bank (not with noReagent). Only places
-- with slots count.
function L.Bank(noReagent)
  local list = {}
  local idx = Enum and Enum.BagIndex or {}
  for i = 1, 6 do
    local id = idx["CharacterBankTab_" .. i]
    if id and Slots(id) > 0 then list[#list + 1] = id end
  end
  if #list == 0 then
    list[#list + 1] = idx.Bank or BANK_CONTAINER or -1
    local first = (NUM_TOTAL_EQUIPPED_BAG_SLOTS or NUM_BAG_SLOTS or 4) + 1
    for bag = first, first + (NUM_BANKBAGSLOTS or 7) - 1 do
      if Slots(bag) > 0 then list[#list + 1] = bag end
    end
    local reagent = idx.Reagentbank or idx.ReagentBank or REAGENTBANK_CONTAINER
    if reagent and not noReagent and Slots(reagent) > 0 then list[#list + 1] = reagent end
  end
  return list
end

-- A place name (see the top) or a list of bag ids -> a list of bag ids.
function L.Where(where)
  if type(where) == "table" then return where end
  if where == "bank" then return L.Bank() end
  if where == "bags" then return L.Bags(false) end
  return L.Bags(true)
end

-- Calls fn(bag, slot, info) for every slot (info nil = empty). When fn
-- returns true, stops and returns that bag, slot, info.
function L.ForEachSlot(where, fn)
  for _, bag in ipairs(L.Where(where)) do
    for slot = 1, Slots(bag) do
      local info = Info(bag, slot)
      if fn(bag, slot, info) then return bag, slot, info end
    end
  end
end

-- Stacks of one item: { { bag, slot, count, locked }, ... }, biggest first.
-- Locked stacks (the game is moving them) are left out unless withLocked.
function L.Stacks(itemID, where, withLocked)
  local list = {}
  L.ForEachSlot(where, function(bag, slot, info)
    if info and info.itemID == itemID and (withLocked or not info.isLocked) then
      list[#list + 1] = { bag = bag, slot = slot, count = info.stackCount or 1, locked = info.isLocked }
    end
  end)
  table.sort(list, function(a, b) return a.count > b.count end)
  return list
end

-- Everything in a place: { [itemID] = { count, slots = { stacks } } }.
function L.Contents(where)
  local out = {}
  L.ForEachSlot(where, function(bag, slot, info)
    if info and info.itemID then
      local e = out[info.itemID] or { count = 0, slots = {} }
      out[info.itemID] = e
      e.count = e.count + (info.stackCount or 1)
      e.slots[#e.slots + 1] = { bag = bag, slot = slot, count = info.stackCount or 1, locked = info.isLocked }
    end
  end)
  return out
end

-- Counts per item: { [itemID] = n }. keep(info) can leave stacks out.
function L.Counts(where, keep)
  local out = {}
  L.ForEachSlot(where, function(_, _, info)
    if info and info.itemID and (not keep or keep(info)) then
      out[info.itemID] = (out[info.itemID] or 0) + (info.stackCount or 1)
    end
  end)
  return out
end

-- How many of an item a place holds.
function L.Count(itemID, where)
  local n = 0
  L.ForEachSlot(where, function(_, _, info)
    if info and info.itemID == itemID then n = n + (info.stackCount or 1) end
  end)
  return n
end

-- Empty slots: { { bag, slot }, ... } in bag order.
function L.FreeSlots(where)
  local list = {}
  L.ForEachSlot(where, function(bag, slot, info)
    if not info then list[#list + 1] = { bag = bag, slot = slot } end
  end)
  return list
end

-- How many empty slots a place has (the game's own count when it has one).
function L.FreeCount(where)
  local n = 0
  for _, bag in ipairs(L.Where(where)) do
    local ok, free = false, nil
    if C_Container.GetContainerNumFreeSlots then ok, free = pcall(C_Container.GetContainerNumFreeSlots, bag) end
    if ok and tonumber(free) then
      n = n + tonumber(free)
    else
      for slot = 1, Slots(bag) do if not Info(bag, slot) then n = n + 1 end end
    end
  end
  return n
end

-- The first empty slot (bag, slot), skipping the slots in the set
-- skip["bag:slot"].
function L.FreeSlot(where, skip)
  local bag, slot = L.ForEachSlot(where, function(b, s, info)
    return not info and not (skip and skip[b .. ":" .. s])
  end)
  return bag, slot
end

-- ------------------------------------------------------------------
-- Planning: which stacks make exactly N
-- ------------------------------------------------------------------

-- stacks = list of { count, ... }; want = how many. Picks a stack of
-- exactly what is left first, else the biggest stack that fits whole,
-- and only when no stack fits, one split from the smallest stack that is
-- big enough. maxParts caps how many stacks (a mail holds 12).
-- Returns whole (stacks to use as they are), split ({ stack, count } or
-- nil) and short (how many it couldn't cover).
function L.Plan(stacks, want, maxParts)
  local pool = {}
  for _, s in ipairs(stacks or {}) do pool[#pool + 1] = s end
  table.sort(pool, function(a, b) return a.count > b.count end)
  local whole, split, left = {}, nil, want or 0
  maxParts = maxParts or math.huge
  while left > 0 and #whole < maxParts and #pool > 0 do
    local exact, fits
    for k, s in ipairs(pool) do
      if s.count == left then exact = exact or k end
      if s.count < left then fits = fits or k end
    end
    local k = exact or fits
    if k then
      local s = table.remove(pool, k)
      whole[#whole + 1] = s
      left = left - s.count
    else
      split = { stack = pool[#pool], count = left }
      left = 0
    end
  end
  return whole, split, left
end

-- ------------------------------------------------------------------
-- Steps: one thing at a time, with a pause between
-- ------------------------------------------------------------------

-- Calls fn every `every` seconds until it returns true (done) or false
-- (give up), at most `tries` times. onEnd(ok) at the end.
function L.Poll(fn, every, tries, onEnd)
  local n = 0
  local function Tick()
    n = n + 1
    local ok, r = pcall(fn)
    if not ok then
      Report(r)
      if onEnd then onEnd(false, r) end
    elseif r == true then
      if onEnd then onEnd(true) end
    elseif r == false or n >= (tries or 15) then
      if onEnd then onEnd(false) end
    else
      After(every or 0.2, Tick)
    end
  end
  Tick()
end

-- Runs steps one after another. A step is fn(nextStep): it calls
-- nextStep() when it is done (at once or later). `gap` seconds pass
-- between steps. stopIf() is asked before each step. onEnd(finished,
-- stepsDone) at the end.
function L.Sequence(steps, gap, onEnd, stopIf)
  local i = 0
  local function Next()
    i = i + 1
    if stopIf and stopIf() then
      if onEnd then onEnd(false, i - 1) end
      return
    end
    local step = steps[i]
    if not step then
      if onEnd then onEnd(true, i - 1) end
      return
    end
    local called
    local ok, err = pcall(step, function()
      if called then return end
      called = true
      After(gap or 0, Next)
    end)
    if not ok then
      Report(err)
      if onEnd then onEnd(false, i - 1) end
    end
  end
  Next()
end

-- ------------------------------------------------------------------
-- Moves
-- ------------------------------------------------------------------

-- Splits count off the stack at from {bag, slot} into the empty slot to
-- {bag, slot}. Waits until the part is on the cursor, places it, then
-- waits until the new stack is there. onEnd(ok, why) ("slow" = gave up).
function L.SplitTo(from, count, to, onEnd)
  ClearIfHeld()
  C_Container.SplitContainerItem(from.bag, from.slot, count)
  local placed
  L.Poll(function()
    if not placed then
      if not GetCursorInfo or Cursor() == "item" then
        C_Container.PickupContainerItem(to.bag, to.slot)
        placed = true
      end
      return nil
    end
    local info, src = Info(to.bag, to.slot), Info(from.bag, from.slot)
    if info and (info.stackCount or 1) == count and not info.isLocked and not (src and src.isLocked) then
      return true
    end
  end, 0.2, 15, function(ok)
    if not ok then ClearIfHeld() end
    if onEnd then onEnd(ok, not ok and "slow" or nil) end
  end)
end

-- Moves a whole stack into an empty slot (same tick).
function L.MoveStack(from, to)
  ClearIfHeld()
  C_Container.PickupContainerItem(from.bag, from.slot)
  C_Container.PickupContainerItem(to.bag, to.slot)
  ClearIfHeld()
end

-- Moves `want` of an item from one place to empty slots of another (bank
-- to bags or bags to bank): whole stacks that fit, then one split.
-- onEnd(moved, short, why): why = "full" (no empty slot), "slow" or nil.
-- opts.gap = seconds between steps (0.15), opts.stopIf = fn.
function L.Move(itemID, want, from, to, onEnd, opts)
  opts = opts or {}
  local whole, split, short = L.Plan(L.Stacks(itemID, from), want)
  local moved, why, used = 0, nil, {}
  local function Spot()
    local bag, slot = L.FreeSlot(to, used)
    if bag then used[bag .. ":" .. slot] = true; return { bag = bag, slot = slot } end
    why = "full"
  end
  local steps = {}
  for _, s in ipairs(whole) do
    steps[#steps + 1] = function(nextStep)
      local spot = Spot()
      if not spot then return nextStep() end
      L.MoveStack(s, spot)
      moved = moved + s.count
      nextStep()
    end
  end
  if split then
    steps[#steps + 1] = function(nextStep)
      local spot = Spot()
      if not spot then return nextStep() end
      L.SplitTo(split.stack, split.count, spot, function(ok, w)
        if ok then moved = moved + split.count else why = why or w end
        nextStep()
      end)
    end
  end
  L.Sequence(steps, opts.gap or 0.15, function()
    if onEnd then onEnd(moved, (want or 0) - moved, why) end
  end, function() return why == "full" or (opts.stopIf and opts.stopIf()) end)
  return short
end

-- Gets stacks in your bags that add up to exactly the counts asked,
-- splitting where needed (each split into its own empty slot, one at a
-- time). items = { { id, count }, ... }; maxParts caps the stacks in all
-- (a mail holds 12). onEnd(parts, missing): parts = { { bag, slot, id,
-- count } }, missing = { { id, count, why } } (why "full" or "slow").
-- Nothing moves into the mail or bank: use the parts for that.
function L.Prepare(items, maxParts, onEnd, where)
  where = where or "allbags"
  local parts, missing, splits = {}, {}, {}
  local free = L.FreeSlots(where)
  local count = 0
  maxParts = maxParts or math.huge
  for _, it in ipairs(items) do
    if count >= maxParts then
      missing[#missing + 1] = { id = it.id, count = it.count, why = "max" }
    else
      local whole, split, short = L.Plan(L.Stacks(it.id, where), it.count, maxParts - count)
      for _, s in ipairs(whole) do
        parts[#parts + 1] = { bag = s.bag, slot = s.slot, id = it.id, count = s.count }
        count = count + 1
      end
      if split and count < maxParts then
        local spot = table.remove(free, 1)
        if spot then
          splits[#splits + 1] = { from = split.stack, to = spot, id = it.id, count = split.count }
          count = count + 1
        else
          missing[#missing + 1] = { id = it.id, count = split.count, why = "full" }
        end
      elseif split then
        short = short + split.count
      end
      if short > 0 then missing[#missing + 1] = { id = it.id, count = short, why = "short" } end
    end
  end
  local steps = {}
  for _, sp in ipairs(splits) do
    steps[#steps + 1] = function(nextStep)
      L.SplitTo(sp.from, sp.count, sp.to, function(ok, why)
        if ok then
          parts[#parts + 1] = { bag = sp.to.bag, slot = sp.to.slot, id = sp.id, count = sp.count }
        else
          missing[#missing + 1] = { id = sp.id, count = sp.count, why = why }
        end
        nextStep()
      end)
    end
  end
  L.Sequence(steps, 0, function() if onEnd then onEnd(parts, missing) end end)
end

-- ------------------------------------------------------------------
-- Mail out (the Send Mail tab)
-- ------------------------------------------------------------------

function L.MailMax() return ATTACHMENTS_MAX_SEND or 12 end

-- What the open mail has attached: got { [itemID] = n }, where
-- { [itemID] = { { i, n }, ... } }.
function L.MailAttached()
  local got, where = {}, {}
  if not GetSendMailItem then return got, where end
  for i = 1, L.MailMax() do
    local _, itemID, _, count = GetSendMailItem(i)
    if itemID then
      got[itemID] = (got[itemID] or 0) + (count or 1)
      where[itemID] = where[itemID] or {}
      table.insert(where[itemID], { i = i, n = count or 1 })
    end
  end
  return got, where
end

-- Attaches parts (from L.Prepare) to the open mail. A slot that no longer
-- holds exactly that stack is left out. Returns attached, skipped (list of
-- parts).
function L.MailAttach(parts)
  local slot, skipped = 0, {}
  for i = 1, L.MailMax() do
    if GetSendMailItem and GetSendMailItem(i) then slot = i end
  end
  local n = 0
  for _, x in ipairs(parts) do
    if slot >= L.MailMax() then skipped[#skipped + 1] = x
    else
      local info = Info(x.bag, x.slot)
      if info and info.itemID == x.id and (info.stackCount or 1) == x.count then
        ClearIfHeld()
        C_Container.PickupContainerItem(x.bag, x.slot)
        slot, n = slot + 1, n + 1
        ClickSendMailItemButton(slot)
        ClearIfHeld()
      else
        skipped[#skipped + 1] = x
      end
    end
  end
  return n, skipped
end

-- Takes out attachments that make an item more than want[itemID] (biggest
-- first). Returns { { id, missing } } for items now short (add by hand).
function L.MailTrim(want)
  local got, where = L.MailAttached()
  local bad = {}
  for id, n in pairs(got) do
    local over = n - (want[id] or 0)
    if over > 0 then
      table.sort(where[id], function(x, y) return x.n > y.n end)
      local removed = 0
      for _, w in ipairs(where[id]) do
        if over <= 0 then break end
        if ClickSendMailItemButton then
          ClickSendMailItemButton(w.i, true)
          ClearIfHeld()
          over, removed = over - w.n, removed + w.n
        end
      end
      bad[#bad + 1] = { id = id, missing = (want[id] or 0) - (n - removed) }
    end
  end
  return bad
end

-- ------------------------------------------------------------------
-- Mail in (the inbox)
-- ------------------------------------------------------------------

-- Attachments in the inbox: { { i, a, id, n, cod }, ... }. Only itemID
-- when given; mails with cash on delivery are left out unless withCOD.
function L.Inbox(itemID, withCOD)
  local list = {}
  if not (GetInboxNumItems and GetInboxItem) then return list end
  for i = 1, GetInboxNumItems() do
    local cod = GetInboxHeaderInfo and select(6, GetInboxHeaderInfo(i)) or 0
    if withCOD or (cod or 0) == 0 then
      for a = 1, (ATTACHMENTS_MAX_RECEIVE or 16) do
        local _, id, _, count = GetInboxItem(i, a)
        if id and (not itemID or id == itemID) then
          list[#list + 1] = { i = i, a = a, id = id, n = count or 1, cod = cod }
        end
      end
    end
  end
  return list
end

-- Which attachments to take so your bags reach the counts asked.
-- items = { { id, count } }, have(id) = how many you have now.
-- Returns { { id, n } } (n = that attachment's size).
function L.InboxPlan(items, have)
  local takes = {}
  for _, it in ipairs(items) do
    local short = it.count - (have and have(it.id) or 0)
    if short > 0 then
      for _, m in ipairs(L.Inbox(it.id)) do
        if short <= 0 then break end
        takes[#takes + 1] = { id = it.id, n = m.n }
        short = short - m.n
      end
    end
  end
  return takes
end

-- Takes attachments one at a time, `gap` seconds apart (0.7; the game
-- wants time between takes). The inbox moves up when a mail empties, so
-- each item is looked up again before it is taken (a take may carry
-- filter(mailIndex) to only take from some mails). Stops when the
-- mailbox closes or the bags are full. onEnd(taken, why) ("full",
-- "closed" or nil).
function L.TakeFromInbox(takes, onEnd, gap)
  local taken, why = 0, nil
  local steps = {}
  for _, x in ipairs(takes) do
    steps[#steps + 1] = function(nextStep)
      if MailFrame and not MailFrame:IsShown() then why = "closed"; return nextStep() end
      if not L.FreeSlot("allbags") then why = "full"; return nextStep() end
      local m
      for _, c in ipairs(L.Inbox(x.id, x.withCOD)) do
        if not x.filter or x.filter(c.i) then m = c; break end
      end
      if m then TakeInboxItem(m.i, m.a); taken = taken + 1 end
      nextStep()
    end
  end
  L.Sequence(steps, gap or 0.7, function()
    After(0.5, function() if onEnd then onEnd(taken, why) end end)
  end, function() return why ~= nil end)
end
