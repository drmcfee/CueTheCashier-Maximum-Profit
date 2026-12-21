-- CueTheCashier: a simple shared countdown (0.66.0).
--
-- Something that does N things in a row (a craft batch, buying reagents,
-- later mails or posts) starts a countdown with N, says "one done" after
-- each, and stops it. The countdown knows nothing about what it counts: it
-- keeps the time, guesses the total and gives the text, for example
-- "3/12 00:45/03:00" = working on the 3rd of 12, 45 seconds so far, about
-- 3 minutes for all of them. Who uses it decides where the text shows.
--
--   local cd = CM.Countdown.New("Craft timer", { onTick = fn(cd), onStop = fn(cd, why) })
--   cd:Start(count)       begins (a running count is stopped first)
--   cd:Done(n)            n (default 1) more are done; at count it stops ("done")
--   cd:SetStep(sec, left) optional: known time per item, and what is left of the current one
--   cd:Stop(why)          ends it; the reason is always written to /cmp log
--   cd:IsRunning(), cd:Text(), cd:Progress() -> current, count
-- onTick runs about five times a second while it runs.
--
--   CM.Countdown.Spinner(parent, size) -> a small turning wheel (a frame);
--   Show/Hide it.
-- Copyright (C) 2026 drmcfee. Licensed under the GNU GPL v3 or later; see LICENSE.
local _, CM = ...

local C = {}
CM.Countdown = C

local TICK = 0.2
local running = {} -- [countdown] = true
local ticker

local function Clock(sec)
  sec = math.max(0, math.floor((sec or 0) + 0.5))
  local h, m, s = math.floor(sec / 3600), math.floor(sec / 60) % 60, sec % 60
  if h > 0 then return ("%d:%02d:%02d"):format(h, m, s) end
  return ("%02d:%02d"):format(m, s)
end
C.Clock = Clock

local function Call(cd, fn, ...)
  if not fn then return end
  local ok, err = pcall(fn, cd, ...)
  if not ok and CM.Log then CM.Log(("%s ERROR: %s"):format(cd.name, tostring(err))) end
end

local function Ticker()
  if ticker then return ticker end
  ticker = CreateFrame("Frame")
  local acc = 0
  ticker:SetScript("OnUpdate", function(_, dt)
    acc = acc + (dt or 0)
    if acc < TICK then return end
    acc = 0
    local list = {}
    for cd in pairs(running) do list[#list + 1] = cd end
    for _, cd in ipairs(list) do
      if running[cd] then Call(cd, cd.onTick) end
    end
    if not next(running) then ticker:Hide() end
  end)
  ticker:Hide()
  return ticker
end

local Proto = {}
Proto.__index = Proto

function C.New(name, opts)
  opts = opts or {}
  return setmetatable({ name = name or "Countdown", onTick = opts.onTick, onStop = opts.onStop }, Proto)
end

function Proto:IsRunning() return self.count ~= nil end

function Proto:Start(count)
  if self.count then self:Stop("started again") end
  count = math.max(1, math.floor(tonumber(count) or 1))
  local now = GetTime()
  self.count, self.done, self.started, self.lastDone = count, 0, now, now
  self.step, self.left = nil, nil
  running[self] = true
  Ticker():Show()
  if CM.Log then CM.Log(("%s: started, %d to do."):format(self.name, count)) end
end

function Proto:Done(n)
  if not self.count then return end
  self.done = self.done + (n or 1)
  self.lastDone = GetTime()
  self.left = nil
  if self.done >= self.count then self:Stop("done") end
end

-- Known time per item (a cast's length) and what is left of the one now.
function Proto:SetStep(sec, left)
  self.step = (sec and sec > 0) and sec or self.step
  self.left = left
end

function Proto:Stop(why)
  if not self.count then return end
  why = why or "stopped"
  local done, count = self.done, self.count
  if CM.Log then
    CM.Log(("%s: stopped (%s) after %d of %d, %s."):format(self.name, why, done, count,
      Clock(GetTime() - self.started)))
  end
  self.count = nil
  running[self] = nil
  Call(self, self.onStop, why, done, count)
end

function Proto:Elapsed() return self.count and (GetTime() - self.started) or 0 end

-- Guessed seconds for all of them, or nil while there is nothing to go by.
function Proto:Total()
  if not self.count then return nil end
  local elapsed = GetTime() - self.started
  local remaining = math.max(0, self.count - self.done)
  if self.step and self.left and remaining > 0 then
    return elapsed + self.left + (remaining - 1) * self.step
  elseif self.step then
    return elapsed + remaining * self.step
  elseif self.done > 0 then
    return elapsed + remaining * ((self.lastDone - self.started) / self.done)
  end
  return nil
end

-- current (the one being done now), count
function Proto:Progress()
  if not self.count then return 0, 0 end
  return math.min(self.done + 1, self.count), self.count
end

-- "3/12 00:45/03:00"
function Proto:Text()
  if not self.count then return "" end
  local cur, count = self:Progress()
  local total = self:Total()
  return ("%d/%d %s/%s"):format(cur, count, Clock(self:Elapsed()), total and Clock(total) or "--:--")
end

-- ------------------------------------------------------------------
-- A small turning wheel for "busy" (the buying button uses it).
-- ------------------------------------------------------------------
function C.Spinner(parent, size)
  local f = CreateFrame("Frame", nil, parent)
  size = size or 16
  f:SetSize(size, size)
  local tex = f:CreateTexture(nil, "OVERLAY")
  tex:SetAllPoints()
  -- GUESS: the auction house's own loading wheel; a plain ring otherwise.
  local atlas = "auctionhouse-ui-loadingspinner"
  if C_Texture and C_Texture.GetAtlasInfo and C_Texture.GetAtlasInfo(atlas) then
    tex:SetAtlas(atlas)
  else
    tex:SetTexture("Interface\\COMMON\\StreamCircle")
  end
  f.texture = tex
  local spin = f:CreateAnimationGroup()
  local rot = spin:CreateAnimation("Rotation")
  rot:SetDegrees(-360)
  rot:SetDuration(1)
  spin:SetLooping("REPEAT")
  f:SetScript("OnShow", function() spin:Play() end)
  f:SetScript("OnHide", function() spin:Stop() end)
  f:Hide()
  return f
end

-- ------------------------------------------------------------------
-- Row counts (0.68.0, a tester's rule for every Task List row): a row is
-- given a number once, goes down by one for each one done, and closes at
-- 0. It never goes up again because bags changed or the list was worked
-- out again; only a change to the list itself (Queue, one more or less,
-- a new task) gives it a new number.
--
--   left = CM.Countdown.RowLeft(store, key, given, progress, gen)
--     store     a saved table for the rows (one per character)
--     key       which row
--     given     the count the list works out now; used only the first
--               time the row is seen, or when gen changed
--     progress  a number that grows by one for each one done (crafts
--               made, items mailed, items that came in); only growth counts
--     gen       the list's change counter
--   CM.Countdown.RowsDrawn(store)  after a full draw: rows that were not
--     drawn are forgotten (they get a fresh number if they come back).
-- ------------------------------------------------------------------
function C.RowLeft(store, key, given, progress, gen)
  given = math.max(0, math.floor(tonumber(given) or 0))
  progress = tonumber(progress) or 0
  store.rows = type(store.rows) == "table" and store.rows or {}
  store.seen = type(store.seen) == "table" and store.seen or {}
  local e = store.rows[key]
  if type(e) ~= "table" or e.gen ~= gen then
    e = { n = given, done = 0, last = progress, gen = gen }
    store.rows[key] = e
  end
  if progress > (e.last or 0) then e.done = (e.done or 0) + (progress - (e.last or 0)) end
  e.last = progress
  store.seen[key] = true
  return math.max(0, (e.n or 0) - (e.done or 0))
end

function C.RowsDrawn(store)
  if type(store.rows) ~= "table" then return end
  local seen = type(store.seen) == "table" and store.seen or {}
  for k in pairs(store.rows) do
    if not seen[k] then store.rows[k] = nil end
  end
  store.seen = {}
end
