-- CueTheCashier Crafting: the Task List (called the Shopping List before
-- 0.45.0; it now holds more than things to buy).
--
-- Order since 0.65.0: crafts of the profession whose window is open, then
-- this character's other crafts, then everything else (places to get
-- reagents, mail between characters, crafts only other characters can do),
-- and finished crafts to mail to other characters at the very bottom.
-- (0.47.0 to 0.64.0: reagents first, crafts last.)
-- Profession crafts  what to craft (0.45.0; the Crafting List window is part
--                    of this since 0.46.0). Click: opens the right
--                    profession; with it open, a click crafts (the game
--                    needs that second click). Only when every reagent is
--                    in your bags; otherwise it says what is missing.
--                    Shift-click one more, right-click one less.
--                    0.57.0: headed "Tailoring: Name1, Name2"; each block
--                    also holds the other characters' crafts of that
--                    profession (shared tasks at their stage, and their own
--                    queues), gray, so every character shows the same list.
-- Then where to get every reagent the crafts still need:
--   Auction House  to buy there (click: Shopping tab, buy box)
--   Vendor         to buy from a merchant (click at a merchant: buy it)
--   Mailbox        already yours, waiting in the mail, including what you
--                  just bought on the auction house (click: take it)
--   Bank           in your bank (click with the bank open: take a stack)
--   Alts           on your other characters on this server and faction
-- What is in your bags already is not listed. The window opens by itself
-- at the auction house, a mailbox, the bank or a merchant when it has
-- something for that place, and with a profession window when crafts are
-- queued; the Craft List button's menu, the minimap button (right-click)
-- or /cmp prof tasks opens it any time. Saved settings keep their old names (shopPos,
-- shopAuto) so nothing is lost.
-- Copyright (C) 2026 drmcfee. Licensed under the GNU GPL v3 or later; see LICENSE.
local _, ns = ...
local CM = CueTheCashier
local API = CM.API

local SL = {}
ns.TaskList = SL
ns.ShoppingList = SL -- old name, kept so older callers still work

local window
local GRAY = "|cff808080"

local function Money(c) return API.FormatMoney(math.floor((c or 0) + 0.5)) end
local function Name(id) return ns.Costs.ItemName(id) end

local function Build()
  local f = ns.ListWindow.New("CueTheCashierTaskListFrame", "Task List", 360, 420, 56)
  -- 0.59.0: Escape closes it only when no other window is open (Core.lua).
  CM.CloseOnEscape(f, true)
  -- Opens where you last dragged it (0.42.0).
  f:LoadPosition(ns.db.settings, "shopPos")
  f.OnMoved = function(self) self:SavePosition(ns.db.settings, "shopPos") end
  -- The Crafting List's buttons (0.46.0, a tester: one list).
  f:AddButton("Clear", 60, function() ns.CraftList.Clear() end, "Takes every craft off the list, on all your characters (also crafts already mailed or made), and the Expired auctions rows.")
  local queue = f:AddButton("Queue...", 90, function(self, button)
    if button == "RightButton" then ns.CraftList.QueueMenu(self) else ns.GroupPicker.Show() end
  end, "Click: pick groups and queue their profitable recipes.\nRight-click: all profitable recipes, only the open profession, restock items, or Start over.\nQueue updates the list: rows keep their place and only their counts change.")
  queue:RegisterForClicks("LeftButtonUp", "RightButtonUp")
  SL.BuildStaleBar(f)
  return f
end

-- ------------------------------------------------------------------
-- Old auction data (0.48.0): with crafts queued and the last scan
-- older than an hour, a bar over the list says so, with "Scan now" (a full
-- scan; only with the auction house open) and "Ignore" (hidden until the
-- next scan).
-- ------------------------------------------------------------------
SL.STALE_AFTER = 3600
local BAR_HEIGHT = 48

local function AHOpen() return AuctionHouseFrame and AuctionHouseFrame:IsShown() and true or false end

-- Seconds old, or nil when the warning shouldn't show.
function SL.StaleAge(summary)
  if not (summary and #summary.crafts > 0) then return nil end
  local age, t = nil, nil
  if API.GetAuctionDataAge then age, t = API.GetAuctionDataAge() end
  if age == nil then return math.huge end -- never scanned
  if age < SL.STALE_AFTER then return nil end
  if ns.db.settings.staleIgnoredScan == t then return nil end
  return age
end

local function AgeText(age)
  if age == math.huge then return "never" end
  local h = math.floor(age / 3600)
  if h >= 48 then return ("%d days"):format(math.floor(h / 24)) end
  if h >= 1 then return ("%d h %02d min"):format(h, math.floor(age / 60) % 60) end
  return ("%d min"):format(math.floor(age / 60))
end

function SL.BuildStaleBar(f)
  local skin = CM.Skins:Get()
  local bar = CreateFrame("Frame", nil, f)
  bar:SetPoint("TOPLEFT", 12, -(f.listTop + 2))
  bar:SetPoint("TOPRIGHT", -12, -(f.listTop + 2))
  bar:SetHeight(BAR_HEIGHT)
  bar.text = bar:CreateFontString(nil, "OVERLAY", "GameFontNormalSmall")
  bar.text:SetPoint("TOPLEFT", 2, -2)
  bar.text:SetPoint("TOPRIGHT", -2, -2)
  bar.text:SetJustifyH("LEFT")
  bar.text:SetTextColor(1, 0.5, 0.25)
  local scan = CreateFrame("Button", nil, bar, skin.buttonTemplate)
  scan:SetSize(90, 20)
  scan:SetPoint("BOTTOMLEFT", 0, 2)
  scan:SetText("Scan now")
  -- A test (29 Nov): the list waits for this choice. Scan now clears the queued
  -- crafts (they were worked out with old prices) and scans; queue again
  -- afterwards. Ignore shows the queued crafts as they are.
  scan:SetScript("OnClick", function()
    if not AHOpen() then return end
    if CM.FullScanCooldown() > 0 then
      CM.Print("Full scan ready in " .. CM.FullScanCooldownText() .. ". Your queued crafts are kept until then.")
      return
    end
    ns.CraftList.Clear()
    CM.Print("Queued crafts cleared. Queue them again when the scan is done, with the new prices.")
    CM.SendMessage("CM_FULL_SCAN_REQUEST")
  end)
  -- A disabled button gets no OnEnter; the motion script on the bar covers it.
  scan:SetMotionScriptsWhileDisabled(true)
  scan:SetScript("OnEnter", function(self)
    GameTooltip:SetOwner(self, "ANCHOR_RIGHT")
    GameTooltip:AddLine("Scan now", 1, 1, 1)
    if AHOpen() then
      GameTooltip:AddLine("Clears the queued crafts and starts a full auction house scan. Queue again after it, with up to date prices and supply. " ..
        (CM.FullScanCooldown() > 0 and ("Ready in " .. CM.FullScanCooldownText() .. ".") or ""), nil, nil, nil, true)
    else
      GameTooltip:AddLine("Open the auction house to scan.", 1, 0.3, 0.3, true)
    end
    GameTooltip:Show()
  end)
  scan:SetScript("OnLeave", GameTooltip_Hide)
  local ignore = CreateFrame("Button", nil, bar, skin.buttonTemplate)
  ignore:SetSize(80, 20)
  ignore:SetPoint("LEFT", scan, "RIGHT", 6, 0)
  ignore:SetText("Ignore")
  ignore:SetScript("OnClick", function()
    local _, t = API.GetAuctionDataAge()
    ns.db.settings.staleIgnoredScan = t or 0
    SL.Refresh()
  end)
  ignore:SetScript("OnEnter", function(self)
    GameTooltip:SetOwner(self, "ANCHOR_RIGHT")
    GameTooltip:AddLine("Ignore", 1, 1, 1)
    GameTooltip:AddLine("Keep the queued crafts and use the prices you have. The warning comes back after your next scan gets old.", nil, nil, nil, true)
    GameTooltip:Show()
  end)
  ignore:SetScript("OnLeave", GameTooltip_Hide)
  bar.scan, bar.ignore = scan, ignore
  bar:Hide()
  f.staleBar = bar
end

local function UpdateStaleBar(summary)
  local bar = window and window.staleBar
  if not bar then return false end
  local age = SL.StaleAge(summary)
  local scroll = window.scroll
  scroll:ClearAllPoints()
  scroll:SetPoint("BOTTOMRIGHT", -30, 56)
  if age then
    bar.text:SetText(("Auction data is old (last scan: %s%s). Prices and how much is for sale may have changed.")
      :format(AgeText(age), age == math.huge and "" or " ago"))
    bar.scan:SetEnabled(AHOpen())
    bar:Show()
    scroll:SetPoint("TOPLEFT", 10, -(window.listTop + 2 + BAR_HEIGHT + 4))
    return true
  else
    bar:Hide()
    scroll:SetPoint("TOPLEFT", 10, -(window.listTop + 2))
    return false
  end
end

-- What each place has to do. sections = { auction, vendor, noPrice, mail, bank, alts }
function SL.Sections(summary)
  local out = { auction = {}, vendor = {}, noPrice = {}, mail = {}, bank = {}, alts = {}, farm = {}, costAH = 0, costVendor = 0 }
  for _, e0 in ipairs(summary.reagents) do
    -- 0.68.0: each row is given its count once and goes down by what comes
    -- in (bought, farmed, taken out of the mail or bank), not by a recount.
    -- A copy for the rows, so the summary itself stays as it was worked out.
    local e = setmetatable({}, { __index = e0 })
    local where = ns.Inventory.Where(e0.id)
    local total, bags = where.total or 0, where.bags or 0
    e.buy = e0.buy > 0 and ns.RowLeft("buy:" .. e0.id, e0.buy, total) or 0
    e.farm = (e0.farm or 0) > 0 and ns.RowLeft("farm:" .. e0.id, e0.farm, total) or 0
    e.cost = e0.each and e0.each * e.buy
    local a = setmetatable({}, { __index = e0.alloc })
    a.mail = (e0.alloc.mail or 0) > 0 and ns.RowLeft("mail:" .. e0.id, e0.alloc.mail, bags) or 0
    a.bank = (e0.alloc.bank or 0) > 0 and ns.RowLeft("bank:" .. e0.id, e0.alloc.bank, bags) or 0
    e.alloc = a
    if (e.farm or 0) > 0 then table.insert(out.farm, e) end
    if e.buy > 0 then
      if not e.each or not e.how or e.how == "craft" then
        table.insert(out.noPrice, e)
      elseif e.how == "vendor" then
        table.insert(out.vendor, e)
        out.costVendor = out.costVendor + e.cost
      else
        table.insert(out.auction, e)
        out.costAH = out.costAH + e.cost
      end
    end
    if a.mail > 0 then table.insert(out.mail, e) end
    if a.bank > 0 then table.insert(out.bank, e) end
    for _, alt in ipairs(a.alts) do
      out.alts[alt.name] = out.alts[alt.name] or {}
      table.insert(out.alts[alt.name], { e = e, count = alt.count })
    end
  end
  return out
end

local RED, GREEN = "|cffff4040", "|cff40ff40"

-- 0.60.0: Shift+left-click on a shopping row puts the item on the Farm
-- List, with a goal of what you have plus what the list still needs.
local FARM_TIP = "Shift-click: farm it instead (puts it on the Farm List)."
local function FarmClick(e, button)
  if button == "LeftButton" and IsShiftKeyDown and IsShiftKeyDown() and ns.FarmList then
    ns.FarmList.Add(e.id, (ns.Inventory.Where(e.id).total or 0) + math.max(e.buy or 0, 0))
    return true
  end
end

-- Crafts in the order to make them (0.47.0): one block per
-- profession, so working top to bottom opens each profession window once.
-- Inside a block the crafts keep the list's own order (rows keep their
-- spots, a tester's rule), and a reagent craft ("craft first") sits right above
-- the craft that uses it. A block whose crafts are reagents for another
-- profession's crafts comes before that profession's block.
-- Returns { { skill, rows = { { c = craft, first = parent or nil, depth }, ... } }, ... }.
function SL.CraftOrder(crafts)
  local index = {}
  for i, c in ipairs(crafts) do index[c] = i end
  -- level: 0 for crafts you queued, one more for each "craft first" step
  local level = {}
  local function Level(c, seen)
    if level[c] then return level[c] end
    if not (c.forReagent and c.usedBy and #c.usedBy > 0) then level[c] = 0; return 0 end
    seen = seen or {}
    if seen[c] then return 0 end
    seen[c] = true
    local l = 0
    for _, p in ipairs(c.usedBy) do l = math.max(l, Level(p, seen) + 1) end
    level[c] = l
    return l
  end
  local blocks, byProf = {}, {}
  for _, c in ipairs(crafts) do
    local k = c.skill or 0
    local blk = byProf[k]
    if not blk then
      blk = { skill = c.skill, crafts = {}, rank = 0, first = index[c] }
      byProf[k] = blk
      blocks[#blocks + 1] = blk
    end
    blk.crafts[#blk.crafts + 1] = c
    blk.rank = math.max(blk.rank, Level(c))
    if not c.forReagent then blk.first = math.min(blk.first, index[c]) end
  end
  -- deeper reagent chains first, then where the profession's first craft is
  table.sort(blocks, function(x, y)
    if x.rank ~= y.rank then return x.rank > y.rank end
    return x.first < y.first
  end)
  -- 0.47.0: once a profession has its place it keeps it, so crafting
  -- (which takes reagent crafts off the list) never moves the blocks. New
  -- professions go after the ones already there; places of professions no
  -- longer on the list are forgotten.
  local o = ns.CraftList.OrderTable and ns.CraftList.OrderTable()
  if o then
    o.prof = type(o.prof) == "table" and o.prof or {}
    o.profNext = tonumber(o.profNext) or 0
    local present = {}
    for _, blk in ipairs(blocks) do
      local k = blk.skill or 0
      present[k] = true
      if not o.prof[k] then o.profNext = o.profNext + 1; o.prof[k] = o.profNext end
    end
    for k in pairs(o.prof) do if not present[k] then o.prof[k] = nil end end
    if not next(o.prof) then o.profNext = 0 end
    table.sort(blocks, function(x, y) return o.prof[x.skill or 0] < o.prof[y.skill or 0] end)
  end
  for _, blk in ipairs(blocks) do
    local rows, done, mine = {}, {}, {}
    for _, c in ipairs(blk.crafts) do mine[c] = true end
    local function Emit(c, depth, parent)
      if done[c] then return end
      done[c] = true
      -- this craft's own "craft first" steps in the same profession go above it
      local kids = {}
      for _, k in ipairs(blk.crafts) do
        if k.forReagent and k.usedBy then
          for _, p in ipairs(k.usedBy) do if p == c then kids[#kids + 1] = k; break end end
        end
      end
      table.sort(kids, function(x, y) return index[x] < index[y] end)
      for _, k in ipairs(kids) do Emit(k, depth + 1, c) end
      rows[#rows + 1] = { c = c, first = parent, depth = depth }
    end
    -- reagents for another profession's crafts come first in the block
    local outside = {}
    for _, c in ipairs(blk.crafts) do
      if c.forReagent and c.usedBy then
        local inBlock = false
        for _, p in ipairs(c.usedBy) do if mine[p] then inBlock = true; break end end
        if not inBlock then outside[#outside + 1] = c end
      end
    end
    table.sort(outside, function(x, y)
      if Level(x) ~= Level(y) then return Level(x) > Level(y) end
      return index[x] < index[y]
    end)
    for _, c in ipairs(outside) do Emit(c, 0, c.usedBy[1]) end
    for _, c in ipairs(blk.crafts) do if not c.forReagent then Emit(c, 0) end end
    for _, c in ipairs(blk.crafts) do Emit(c, 0, c.usedBy and c.usedBy[1]) end -- anything left
    blk.rows = rows
  end
  return blocks
end

local function CraftRow(c, parent, depth, profs)
  -- 0.68.0: given its count once, one less per finished craft, gone at 0.
  local n = ns.RowLeft("craft:" .. c.id, c.count, ns.MadeCount(c.id))
  if n <= 0 then return nil end
  local missing, can = ns.CraftList.BagCheck(c.id, 1)
  local prof = profs[c.skill]
  local right, tip
  -- 0.67.0: mailbox open and the inbox has what the bags lack.
  local mailItems, mailCan, fromMail = ns.CraftList.MailCheck(c.id, c.count)
  if mailItems and mailCan > 0 then
    right = GREEN .. "from mail|r"
    local parts = {}
    for _, x in ipairs(fromMail) do parts[#parts + 1] = ("%d x %s"):format(x.n, ns.Costs.ItemName(x.id)) end
    local pname = prof and prof.name or "the profession"
    if c.skill and c.skill == ns.Professions.OpenProfession() then
      tip = { ("Click: takes %s out of the mailbox. Click again to craft %d."):format(table.concat(parts, ", "), mailCan) }
    else
      tip = { ("Click: opens %s and takes %s out of the mailbox. Click again to craft %d."):format(pname, table.concat(parts, ", "), mailCan) }
    end
    tip[#tip + 1] = "Mail attachments come out whole (a stack of 20 for 1 needed)."
    if mailCan < c.count then tip[#tip + 1] = ("Bags and mail have reagents for %d of %d."):format(mailCan, c.count) end
  elseif not missing then
    right = GRAY .. "open it once|r"
    tip = { "CueTheCashier hasn't read this recipe's reagents yet. Open its profession window once." }
  elseif #missing > 0 then
    right = RED .. "missing|r"
    tip = { "Missing in your bags (click does nothing else):" }
    for _, m in ipairs(missing) do
      tip[#tip + 1] = { ns.Costs.ItemName(m.id), ("%d of %d"):format(m.have, m.need) }
    end
  else
    right = GREEN .. "craft|r"
    local pname = prof and prof.name or "the profession"
    if c.skill and c.skill == ns.Professions.OpenProfession() then
      tip = { ("Click: crafts %d."):format(math.min(c.count, can)) }
    else
      tip = { ("Click: opens %s. Click again to craft %d (the game needs a second click)."):format(pname, math.min(c.count, can)) }
    end
    if can < c.count then tip[#tip + 1] = ("Your bags have reagents for %d of %d."):format(can, c.count) end
  end
  local left
  local crate
  if c.forReagent and c.makes then
    for _, x in pairs(ns.CraftList.Crates()) do if x.item == c.makes then crate = x end end
  end
  if crate and (c.needed or 0) == 0 then
    -- Made only for a crate (0.52.0).
    table.insert(tip, 1, ("For the crate %s (%d)."):format(tostring(crate.name), crate.count or 0))
    left = ("%s%d x %s %s(for a crate)|r"):format(("  "):rep(depth), n, c.name, GRAY)
  elseif c.forReagent then
    local item = c.makes and Name(c.makes) or c.name
    local users = {}
    for _, p in ipairs(c.usedBy or {}) do users[#users + 1] = p.name end
    table.insert(tip, 1, ("Craft first: %s needs %d %s."):format(
      #users > 0 and table.concat(users, ", ") or "another craft on the list", c.needed or 0, item))
    left = ("%s%sCraft first:|r %d x %s %s(%d needed)|r"):format(("  "):rep(depth), GRAY, n, c.name, GRAY, c.needed or 0)
  elseif c.forUse then
    -- 0.58.0: some to sell, some for other crafts on the list.
    local users = {}
    for _, p in ipairs(c.usedBy or {}) do users[#users + 1] = p.name end
    local forWhat = #users > 0 and table.concat(users, ", ") or "other crafts"
    if c.profit then table.insert(tip, 1, { "Profit (the ones to sell)", ns.ProfitText(c.profit) }) end
    table.insert(tip, 1, ("%d to sell, %d for %s (made first)."):format(c.count - c.forUse, c.forUse, forWhat))
    -- Short on the row (0.67.0 fix: a long list ran over other rows); the
    -- tooltip names them all.
    local short = #users > 2 and ("%d other crafts"):format(#users) or forWhat
    -- the ones for other crafts are made first
    local use = math.min(c.forUse, n)
    left = ("%s%d x %s %s(%d to sell, %d for %s)|r"):format(("  "):rep(depth), n, c.name, GRAY,
      n - use, use, short)
  else
    if c.profit then table.insert(tip, 1, { "Profit", ns.ProfitText(c.profit) }) end
    left = ("%s%d x %s"):format(("  "):rep(depth), n, c.name)
  end
  if c.tasks then
    -- 0.56.0: made here for another character (a shared task).
    local who = {}
    for _, t in ipairs(c.tasks) do who[#who + 1] = ("%d for %s"):format((t.count or 0) - (t.made or 0), tostring(t.ownerName)) end
    table.insert(tip, 1, "Shared task: " .. table.concat(who, ", ") .. ". The made items go back by mail.")
  end
  tip[#tip + 1] = "Shift-click: one more. Right-click: one less."
  tip[#tip + 1] = "Ctrl+right-click: block it (never suggest or queue it again)."
  local id = c.id
  local r0 = ns.db.recipes[id]
  local out = c.makes or (r0 and r0.out)
  return {
    left = left, right = right, tip = tip,
    onClick = function(button)
      if button == "RightButton" and IsControlKeyDown and IsControlKeyDown() and out then
        ns.Blocked.Block(out)
      elseif button == "RightButton" then
        ns.CraftList.ChangeCount(id, -1)
      elseif IsShiftKeyDown and IsShiftKeyDown() then
        ns.CraftList.ChangeCount(id, 1)
      else
        ns.CraftList.CraftFromTask(c)
      end
    end }
end

-- Crafts on your other characters (0.57.0, in the profession blocks):
-- shared tasks another character crafts, and what other characters
-- queued themselves. { [skill] = { rows } }, gray, with the stage on the
-- right; the same rows on every character.
local function OtherRows()
  local _, myKey = ns.Char()
  local out = {}
  local function Add(skill, row)
    skill = skill or 0
    out[skill] = out[skill] or {}
    table.insert(out[skill], row)
  end
  local tasks = ns.AltCraft.Tasks()
  local prog = ns.AltCraft.Progress(tasks)
  for _, t in ipairs(tasks) do
    if t.crafter ~= myKey and not t.held then
      local key, short, stages = ns.AltCraft.Stage(t, prog[t.id])
      local mine = key == "buy" or key == "mail" or key == "bank" or key == "send"
      local col = mine and "" or GRAY
      local r = ns.db.recipes[t.recipe]
      -- 0.68.0: counts down by what the crafter made.
      local left = ns.RowLeft("task:" .. t.id, (t.count or 0) - (t.made or 0), t.made or 0)
      local tip = { ("Made on %s, for %s."):format(t.crafterName, tostring(t.ownerName)) }
      for _, line in ipairs(stages) do tip[#tip + 1] = line end
      local ids = {}
      for itemID in pairs(t.mail or {}) do ids[#ids + 1] = itemID end
      table.sort(ids)
      for _, itemID in ipairs(ids) do
        tip[#tip + 1] = { "  " .. Name(itemID), ("%d of %d sent"):format((t.sent or {})[itemID] or 0, t.mail[itemID]) }
      end
      for itemID, n in pairs(t.makes or {}) do
        tip[#tip + 1] = { "  " .. Name(itemID), ("%d, %s makes it first"):format(n, t.crafterName) }
      end
      tip[#tip + 1] = "Right-click: take the task off the list (on every character)."
      tip[#tip + 1] = "Ctrl+right-click: block it (never suggest or queue it again)."
      -- (a task with every craft made still shows its mail-back stage)
      if left > 0 or (t.count or 0) - (t.made or 0) <= 0 then Add(r and r.skill, { name = t.crafterName,
        line = { left = ("%s%d x %s|r"):format(col, left, r and r.name or Name(t.item)),
          right = col .. short .. "|r", itemID = t.item, tip = tip,
          onClick = function(button)
            if button ~= "RightButton" then return end
            if IsControlKeyDown and IsControlKeyDown() then
              -- Block only takes off unstarted tasks; this one goes too.
              ns.Blocked.Block(t.item)
              if ns.AltCraft.Started(t) then ns.AltCraft.Remove(t.id) end
            else
              ns.AltCraft.Remove(t.id)
            end
          end } }) end
    end
  end
  -- Crafts a Crafting operation (or a restock rule) gives to another
  -- character that doesn't know the recipe here yet (0.46.0): a reminder.
  for itemID, x in pairs(ns.CraftList.Elsewhere()) do
    local rid = ns.Recipes.ForOutput(itemID, false)[1]
    local r = rid and ns.db.recipes[rid]
    local tip = { ("Log in on %s to craft it%s."):format(tostring(x.who),
      x.op and (": the Crafting operation \"%s\" names them"):format(tostring(x.op)) or "") }
    if x.note then tip[#tip + 1] = x.note end
    Add(r and r.skill, { name = x.who,
      line = { left = ("%s%d x %s|r"):format(GRAY, x.count or 0, Name(itemID)), right = GRAY .. "on " .. tostring(x.who) .. "|r",
        itemID = itemID, tip = tip } })
  end
  for _, c in ipairs(ns.Crafters.Here()) do
    if not c.me and type(c.char.queue) == "table" then
      local ids = {}
      for rid, n in pairs(c.char.queue) do if (n or 0) > 0 then ids[#ids + 1] = rid end end
      table.sort(ids)
      for _, rid in ipairs(ids) do
        local r = ns.db.recipes[rid]
        Add(r and r.skill, { name = c.name,
          line = { left = ("%s%d x %s|r"):format(GRAY, c.char.queue[rid], r and r.name or ("recipe " .. rid)),
            right = GRAY .. "on " .. c.name .. "|r", itemID = r and r.out,
            tip = { ("Queued on %s itself. Log in on %s to buy for it and craft it."):format(c.name, c.name),
              "Ctrl+right-click: block it (never suggest or queue it again)." },
            onClick = function(button)
              if button == "RightButton" and IsControlKeyDown and IsControlKeyDown() and r and r.out then ns.Blocked.Block(r.out) end
            end } })
      end
    end
  end
  return out
end

-- "Tailoring: Name1, Name2" (0.57.0, a tester's wish): the profession, then
-- the characters that make the crafts in the block: you for your own rows,
-- and the crafter of each other row. 0.58.0: not everyone who knows some
-- recipe of the profession (a tester: every character with Cooking was
-- listed, though only one knows these recipes).
local function BlockTitle(skill, mine, extra)
  local name
  for _, c in ipairs(ns.Crafters.Here()) do
    local p = c.char.profs and c.char.profs[skill]
    if p and p.name then name = p.name; if c.me then break end end
  end
  local who, seen = {}, {}
  if mine then
    local me = UnitName("player")
    if me then seen[me] = true; who[#who + 1] = me end
  end
  for _, n in ipairs(extra or {}) do
    if n and not seen[n] then seen[n] = true; who[#who + 1] = n end
  end
  table.sort(who)
  name = name or "Other crafts"
  return #who > 0 and (name .. ": " .. table.concat(who, ", ")) or name
end

-- Profession crafts (0.45.0; 0.47.0: one block per profession, "craft
-- first" steps above the craft that needs them; 0.57.0: every character's
-- crafts of that profession in one block). 0.65.0: the list is drawn in
-- parts, see Lines: which = "open" (the profession whose window is open),
-- "mine" (other professions this character has crafts in) or "others"
-- (professions only other characters have crafts in).
local function CraftPrep(crafts)
  return { blocks = #crafts > 0 and SL.CraftOrder(crafts) or {}, others = OtherRows(),
    open = ns.Professions.ShownProfession and ns.Professions.ShownProfession() }
end

local function CraftLines(lines, Header, prep, which)
  local profs = ns.Char().profs
  local others = prep.others
  local function OtherLines(skill)
    for _, x in ipairs(others[skill or 0] or {}) do lines[#lines + 1] = x.line end
  end
  local function Names(skill)
    local n = {}
    for _, x in ipairs(others[skill or 0] or {}) do n[#n + 1] = x.name end
    return n
  end
  local mineSkill = {}
  for _, blk in ipairs(prep.blocks) do
    mineSkill[blk.skill or 0] = true
    local isOpen = prep.open ~= nil and blk.skill == prep.open
    if (which == "open" and isOpen) or (which == "mine" and not isOpen) then
      local profit = 0
      for _, row in ipairs(blk.rows) do
        if not row.c.forReagent then profit = profit + (row.c.profit or 0) end
      end
      Header(BlockTitle(blk.skill, #blk.rows > 0, Names(blk.skill)), profit ~= 0 and ns.ProfitText(profit) or nil)
      for _, row in ipairs(blk.rows) do
        local line = CraftRow(row.c, row.first, row.depth, profs)
        if line then lines[#lines + 1] = line end
      end
      OtherLines(blk.skill)
    end
  end
  if which ~= "others" then return end
  -- professions only other characters have crafts in
  local rest = {}
  for skill in pairs(others) do if not mineSkill[skill] then rest[#rest + 1] = skill end end
  table.sort(rest)
  for _, skill in ipairs(rest) do
    Header(BlockTitle(skill, false, Names(skill)))
    OtherLines(skill)
  end
end

local function Lines(sec, crafts)
  local lines = {}
  local function Header(text, right)
    if #lines > 0 then lines[#lines + 1] = { left = " " } end
    lines[#lines + 1] = { header = text, right = right }
  end
  -- 0.65.0 order (a tester's wish): 1) crafts of the profession whose
  -- window is open, 2) other crafts this character can do, 3) everything
  -- else (buy, farm, mailbox, bank, mail between characters, other
  -- characters' crafts), 4) finished crafts to mail to other characters.
  local prep = CraftPrep(crafts or {})
  CraftLines(lines, Header, prep, "open")
  CraftLines(lines, Header, prep, "mine")
  -- Crates (0.52.0): what they ask for is bought or crafted below.
  local crates = {}
  for crateID, c in pairs(ns.CraftList.Crates()) do crates[#crates + 1] = { id = crateID, c = c } end
  table.sort(crates, function(a, b) return tostring(a.c.name) < tostring(b.c.name) end)
  if #crates > 0 then
    Header("Crates")
    for _, x in ipairs(crates) do
      local have = ns.Inventory.Where(x.c.item).total or 0
      local haveCrate = ns.Inventory.Where(x.id).total or 0
      local ready = have >= (x.c.count or 0) and haveCrate > 0
      lines[#lines + 1] = { left = ("%s: %d x %s %s"):format(tostring(x.c.name), x.c.count or 0, Name(x.c.item),
          ready and (GREEN .. "ready|r") or (GRAY .. ("(have %d%s)"):format(math.min(have, x.c.count or 0),
            haveCrate > 0 and ", crate" or ", no crate yet") .. "|r")),
        itemID = x.id,
        tip = { "Waylaid Crate: buy the empty crate, fill it with the bundle, turn it in. What it still needs is in the lists below.",
          "Click: map pin to the turn-in. Right-click: take the crate off the list (after you turn it in)." },
        onClick = function(button)
          if button == "RightButton" then ns.CraftList.RemoveCrate(x.id)
          elseif ns.GuideCrates then ns.GuideCrates.PinTurnIn() end
        end }
    end
  end
  -- Vendor flip at this merchant (0.46.0).
  local flips = ns.Merchant.Flips and ns.Merchant.Flips() or {}
  if #flips > 0 then
    Header(("Vendor flip (%d%% discount)"):format(math.floor(flips[1].discount * 100 + 0.5)))
    for _, f in ipairs(flips) do
      lines[#lines + 1] = { left = Name(f.itemID), right = ns.ProfitText(f.profit), itemID = f.itemID,
        tip = { { "You pay", Money(f.paid) }, { "Post at", Money(f.post) },
          { "Profit each", Money(f.profit) }, { ("Profit per stack of %d"):format(f.stack), Money(f.profit * f.stack) },
          "After the auction house cut and deposit. A small profit on purpose: the post price stays under the full vendor price and at or under the cheapest auction now.",
          "Click: buy one stack." },
        onClick = function(button) if button == "LeftButton" then ns.Merchant.BuyFlip(f) end end }
    end
  end
  if #sec.auction > 0 then
    Header("Auction House", Money(sec.costAH))
    for _, e in ipairs(sec.auction) do
      -- "Vendor item, AH cheaper" (0.46.0): a vendor sells it too, but the
      -- auction house is cheaper now. Hidden when the saving is under 5%.
      local vendor = API.GetVendorBuyPrice and API.GetVendorBuyPrice(e.id)
      local cheaper = vendor and e.each and e.each < vendor * 0.95
      local tip = { { "To buy", e.buy }, { "Price each", Money(e.each) } }
      if cheaper then
        tip[#tip + 1] = { "Vendor price", Money(vendor) }
        tip[#tip + 1] = "A vendor sells it too, but the auction house is cheaper right now."
      end
      tip[#tip + 1] = "Click with the auction house open: the Shopping tab looks it up and asks to buy it."
      tip[#tip + 1] = "Ctrl-click: buy it even above your max price (the buy box says by how much)."
      tip[#tip + 1] = FARM_TIP
      lines[#lines + 1] = { left = ("%d x %s%s"):format(e.buy, Name(e.id), cheaper and (GRAY .. " (vendor item, AH cheaper)|r") or ""),
        right = Money(e.cost), itemID = e.id,
        tip = tip,
        onClick = function(button)
          if FarmClick(e, button) then return end
          if button == "LeftButton" then ns.CraftList.BuyReagent(e, IsControlKeyDown and IsControlKeyDown()) end
        end }
    end
  end
  if #sec.vendor > 0 then
    Header("Vendor", Money(sec.costVendor))
    for _, e in ipairs(sec.vendor) do
      local where = API.GetNearestVendor and API.GetNearestVendor(e.id)
      lines[#lines + 1] = { left = ("%d x %s"):format(e.buy, Name(e.id)), right = Money(e.cost), itemID = e.id,
        tip = { { "To buy", e.buy }, { "Price each", Money(e.each) },
          { "Nearest vendor", where or "none seen yet" },
          "Click: map pin on the nearest vendor that sells it. At that merchant, click buys it. Right-click: always the map pin.", FARM_TIP },
        onClick = function(button)
          if FarmClick(e, button) then return end
          if button == "LeftButton" and MerchantFrame and MerchantFrame:IsShown() then
            ns.CraftList.BuyReagent(e)
          else
            if API.PinVendor then API.PinVendor(e.id) end
          end
        end }
    end
  end
  if #sec.noPrice > 0 then
    Header("No price yet")
    for _, e in ipairs(sec.noPrice) do
      lines[#lines + 1] = { left = ("%d x %s"):format(e.buy, Name(e.id)), itemID = e.id,
        tip = { "Not on the auction house in your last scan and not sold by a vendor CueTheCashier knows.", FARM_TIP },
        onClick = function(button) FarmClick(e, button) end }
    end
  end
  -- 0.60.0: on the Farm List: farmed, not bought.
  if #sec.farm > 0 then
    Header("Farming")
    lines[#lines + 1] = { left = GRAY .. "Clear the Farm List (buy these instead)|r", right = GRAY .. "clear|r",
      tip = { "Empties the whole Farm List. What isn't done comes back here as rows to buy." },
      onClick = function(button) if button == "LeftButton" then ns.FarmList.Clear() end end }
    for _, e in ipairs(sec.farm) do
      local f = ns.FarmList.Get(e.id) or {}
      local have = ns.Inventory.Where(e.id).total or 0
      local tip = { { "Still needed here", e.farm }, { "Farm List", ("%d of %d"):format(have, f.goal or 0) } }
      for _, l in ipairs(ns.FarmList.WhereLines(e.id)) do tip[#tip + 1] = l end
      tip[#tip + 1] = "Click: open the Farm List. Ctrl-click: buy it after all (takes it off the Farm List)."
      local id = e.id
      lines[#lines + 1] = { left = ("%s%d x %s|r"):format(GRAY, e.farm, Name(id)),
        right = GRAY .. ("farming, %d of %d|r"):format(have, f.goal or 0), itemID = id, tip = tip,
        onClick = function(button)
          if button ~= "LeftButton" then return end
          if IsControlKeyDown and IsControlKeyDown() then ns.FarmList.Remove(id) else ns.FarmList.Show() end
        end }
    end
  end
  if #sec.mail > 0 then
    Header("Mailbox")
    for _, e in ipairs(sec.mail) do
      local id = e.id
      lines[#lines + 1] = { left = ("%d x %s"):format(e.alloc.mail, Name(id)), right = GRAY .. "take|r", itemID = id,
        tip = { "In your mailbox (bought items count here until you open it). Click with the mailbox open to take it." },
        onClick = function() ns.Inventory.TakeFromMail(id, e.alloc.mail) end }
    end
  end
  if #sec.bank > 0 then
    Header("Bank")
    for _, e in ipairs(sec.bank) do
      local id = e.id
      lines[#lines + 1] = { left = ("%d x %s"):format(e.alloc.bank, Name(id)), right = GRAY .. "take|r", itemID = id,
        tip = { "In your bank. Click with the bank open to move what is needed to your bags." },
        onClick = function() ns.Inventory.TakeFromBank(id, e.alloc.bank) end }
    end
  end
  -- Expired auctions per character (0.62.0, a tester's wish).
  local expired = CM.API.GetExpiredAuctions and CM.API.GetExpiredAuctions() or {}
  if #expired > 0 then
    Header("Expired auctions")
    -- 0.63.0: Ctrl-click takes a row off (a tester's wish); Clear takes all.
    local dismiss = CM.API.DismissExpiredAuctions
    for _, c in ipairs(expired) do
      local who = c.char == "?" and "Unknown character" or c.char
      for _, it in ipairs(c.items) do
        local inMail = it.where == "mail"
        local char, id, where = c.char, it.id, it.where
        lines[#lines + 1] = { left = ("%s: %d x %s"):format(who, it.n, Name(it.id)),
          right = GRAY .. (inMail and (c.mine and "take" or "in mail") or "mail coming") .. "|r", itemID = it.id,
          tip = { inMail and ("Back in %s's mailbox."):format(who) or "Past its time; the mail with it comes back to the character who posted it.",
            c.mine and "Click at a mailbox to take every expired item out." or ("Log in on %s to take it."):format(who),
            dismiss and "Ctrl-click: take this row off the list (the mail itself is not touched)." or nil },
          onClick = function(button)
            if button ~= "LeftButton" then return end
            if dismiss and IsControlKeyDown and IsControlKeyDown() then dismiss(char, id, where); return end
            if c.mine then CM.API.TakeExpiredAuctions()
            else CM.Print(("Log in on %s and open a mailbox to take it."):format(who)) end
          end }
      end
    end
  end
  -- What to mail between your characters (0.57.0, a tester's wish): one
  -- part per sender and receiver, "Mail: <has it> to <needs it>". Shared
  -- tasks first (AltCraft.Lines), then what your own crafts want from
  -- other characters.
  local shown = ns.AltCraft.Lines(lines, Header, SL.lastSummary, Name, "supply") or {}
  local me = UnitName("player") or "you"
  local alts = {}
  for name in pairs(sec.alts) do alts[#alts + 1] = name end
  table.sort(alts)
  for _, name in ipairs(alts) do
    local rows = {}
    for _, x in ipairs(sec.alts[name]) do
      -- what a shared task already shows under "Mail: <name> to <crafter>"
      local n = x.count - ((shown[name] or {})[x.e.id] or 0)
      if n > 0 then rows[#rows + 1] = { e = x.e, count = n } end
    end
    if #rows > 0 then
      Header(("Mail: %s to %s"):format(name, me))
      for _, x in ipairs(rows) do
        lines[#lines + 1] = { left = ("%s%d x %s|r"):format(GRAY, x.count, Name(x.e.id)), itemID = x.e.id,
          tip = { ("On %s. Log in on %s and mail it to %s."):format(name, name, me) } }
      end
    end
  end
  -- 0.68.0: unsold greens and blues for an enchanter (EnchanterAlt.lua).
  if ns.EnchanterAlt then ns.EnchanterAlt.Lines(lines, Header, Name) end
  -- Crafts only other characters can do, then finished crafts to mail.
  CraftLines(lines, Header, prep, "others")
  ns.AltCraft.Lines(lines, Header, SL.lastSummary, Name, "back")
  if #lines == 0 then
    lines[1] = { left = GRAY .. "Nothing to do. Queue... adds crafts.|r" }
  end
  return lines
end

function SL.Refresh(summary)
  if not (window and window:IsShown()) then return end
  summary = summary or ns.CraftList.Summary()
  local sec = SL.Sections(summary)
  if UpdateStaleBar(summary) then
    -- The queued crafts wait until you pick Scan now or Ignore.
    local n = 0
    for _, c in ipairs(summary.crafts) do if not c.forReagent then n = n + c.count end end
    window:SetLines({ { left = GRAY .. ("%d crafts queued. Pick Scan now or Ignore first.|r"):format(n) } })
    window.totals:SetText("")
    return
  end
  SL.lastSummary = summary
  local lines = Lines(sec, summary.crafts)
  ns.RowsDrawn() -- 0.68.0: rows no longer drawn forget their count
  -- Crafts held back by the "not enough on the auction house" question
  -- (0.49.0): not queued until you answer it.
  local held = ns.CraftList.WaitingCount and ns.CraftList.WaitingCount() or 0
  if held > 0 then
    if #lines == 1 and not lines[1].onClick and not lines[1].itemID then table.remove(lines, 1) end
    table.insert(lines, 1, { left = ("|cffff8040%d crafts wait for your answer (not enough on the auction house). Click to answer.|r"):format(held),
      tip = { "These crafts are not on the list until you choose how many to queue." },
      onClick = function() ns.CraftList.AskAgain() end })
  end
  window:SetLines(lines)
  window.totals:SetText(("Profit: %s     To buy: %s"):format(ns.ProfitText(summary.profit or 0),
    Money(sec.costAH + sec.costVendor)))
end

function SL.Show()
  window = window or Build()
  window:Show()
  -- Already open behind another window: bring it to the front (0.51.0).
  window:Raise()
  SL.Refresh()
end

function SL.Hide()
  if window then window:Hide() end
end

-- Opens by itself at a place where the list has something to do, and
-- stays open after you leave (0.19.1); close it yourself.
local PLACES = {
  AUCTION_HOUSE_SHOW = "auction",
  MERCHANT_SHOW = "vendor",
  MAIL_SHOW = "mail",
  BANKFRAME_OPENED = "bank",
}

local function Opened(event)
  if ns.db.settings.shopAuto == false then return end
  if window and window:IsShown() then return end
  local summary = ns.CraftList.Summary()
  local sec = SL.Sections(summary)
  local altMail = event == "MAIL_SHOW" and ((ns.AltCraft and ns.AltCraft.HasMailWork())
    or (ns.EnchanterAlt and ns.EnchanterAlt.HasMailWork()))
  if #sec[PLACES[event]] > 0 or altMail then SL.Show() end
end

function SL.Register()
  -- "Scan now" works only with the auction house open (0.48.0).
  CM.RegisterEvent("TaskListAH", "AUCTION_HOUSE_CLOSED", function() ns.Debounce("Task list AH", 0.3, SL.Refresh) end)
  CM.RegisterEvent("TaskListAH", "AUCTION_HOUSE_SHOW", function() ns.Debounce("Task list AH", 0.3, SL.Refresh) end)
  -- 0.67.0: craft rows say "from mail" while the mailbox is open.
  CM.RegisterEvent("TaskListMail", "MAIL_SHOW", function() ns.Debounce("Task list mail", 0.3, SL.Refresh) end)
  CM.RegisterEvent("TaskListMail", "MAIL_CLOSED", function() ns.Debounce("Task list mail", 0.3, SL.Refresh) end)
  for event in pairs(PLACES) do
    CM.RegisterEvent(SL, event, function() ns.Debounce("Task list " .. event, 0.5, function() Opened(event) end) end)
  end
end
