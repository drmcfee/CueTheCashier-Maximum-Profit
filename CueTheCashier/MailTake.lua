-- CueTheCashier: take what is needed out of the mailbox (0.67.0).
--
-- One shared way to get items out of the inbox: work out which mail
-- attachments cover what your bags lack, check there is room, take them
-- one at a time (LibBagStacks-1.0, the game wants a pause between takes)
-- and then do something with them. Used by the Task List's mail rows
-- (mailing reagents to a crafter), "take from mail" rows, expired
-- auctions and crafting at the mailbox.
--
--   CM.MailTake.IsOpen()            the mailbox is open
--   CM.MailTake.InMail(itemID)      how many wait in the inbox (no cash on delivery)
--   CM.MailTake.Take(items, opts)   items = { { id = itemID, count = n } } wanted in the bags
--     opts.have(id)  how many count as there already (default: your bags)
--     opts.takes     a ready list of attachments to take instead ({ { id, n, filter } })
--     opts.say       chat line when it starts; %d = number of attachments
--     opts.done(taken, why)  once the takes are over ("full", "closed" or nil)
--   Returns how many attachments it takes. 0 and a reason ("closed",
--   "none", "full") when nothing starts; then done is not called.
--
-- A mail attachment only comes out whole: if 1 is needed and the mail
-- holds a stack of 20, all 20 come out.
-- Copyright (C) 2026 drmcfee. Licensed under the GNU GPL v3 or later; see LICENSE.
local _, CM = ...
local S = CM.Stacks

local T = {}
CM.MailTake = T

function T.IsOpen()
  if MailFrame and MailFrame:IsShown() then return true end
  return (InboxFrame and InboxFrame:IsVisible()) and true or false
end

function T.InMail(itemID)
  local n = 0
  for _, m in ipairs(S.Inbox(itemID)) do n = n + (m.n or 1) end
  return n
end

local function BagsFull()
  CM.Print("|cffff4040Bags are full:|r can't take anything out of the mailbox. Free a bag slot and click again.")
  if UIErrorsFrame and UIErrorsFrame.AddMessage then
    UIErrorsFrame:AddMessage("CueTheCashier: bags are full, can't take mail.", 1, 0.25, 0.25)
  end
end

function T.Take(items, opts)
  opts = opts or {}
  if not T.IsOpen() then return 0, "closed" end
  local have = opts.have or function(id) return CM.ItemCount(id, false) end
  local takes = opts.takes or S.InboxPlan(items or {}, have)
  if #takes == 0 then return 0, "none" end
  if S.FreeCount("allbags") < 1 then
    BagsFull()
    return 0, "full"
  end
  if opts.say then CM.Print(opts.say:format(#takes)) end
  local parts = {}
  for _, x in ipairs(takes) do parts[#parts + 1] = tostring(x.id) .. "x" .. tostring(x.n) end
  CM.Log("Mailbox: taking " .. #takes .. " attachments: " .. table.concat(parts, ", "))
  S.TakeFromInbox(takes, function(taken, why)
    CM.Log(("Mailbox: took %d of %d%s."):format(taken, #takes, why and (" (" .. why .. ")") or ""))
    if why == "full" then
      CM.Print(("|cffff4040Bags are full:|r took %d, the rest stay in the mail."):format(taken))
    end
    if opts.done then opts.done(taken, why) end
  end)
  return #takes
end
