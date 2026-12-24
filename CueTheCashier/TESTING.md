# CueTheCashier in-game test lists

One list per module. Run a module's list when it is new or changed, tick each line, and send
anything odd together with the debug log: `/cmp debug` first, then `/cmp log`, Pause, Select All,
Ctrl+C. Chat can't be copied, the log can.

Before every list: install all seven folders, log in, `/cmp status` shows version 0.71.0 and every
module, and there is no Lua error box.

## Craft cost floor and "only craft what posts" (0.71.0)
Needs: a craft you made in the last 30 days (e.g. Viridian Dye) with a Posting operation, and a scan.
1. `/cmp price <item>` (or the Prices tab): "Craft cost you paid (craft.paid)" shows about what the
   Ledger's Crafts page says one cost; "Craft cost" is now a bit higher than before (reagents at the
   median).
2. Post Scan with the cheapest auction under your crafts' cost: the row says "cheapest X is under what
   your crafts cost (Y each; Z after cut and deposit)" and isn't posted (with "Don't post").
3. Cheapest above that: it posts as before.
4. Craft List / Task List: the same craft is left out with "wouldn't post: ..." while the cheapest is
   too low, and comes back when the cheapest is above your cost plus the Lowest profit.
5. A formula like `max(paid, crafting) * 120%` in an operation works (Operations tab shows a value).
6. Shopping list for a craft with a small profit room: the reagent's top price is no longer 120% of its
   price.
7. Ledger > Profit: old sales say "Not tracked" (hover explains).

## New Ledger: Transactions, Reagents, Crafts, Profit (0.70.0)
The wallet starts recording when you log in on 0.70.0; older days have no Transactions lines.
1. Log in: Ledger > Transactions, All Time: the first line is "Opening balance: first seen" with your
   gold. Its Balance is your gold.
2. Take gold from an alt's mail: "Own gold: from <alt>". On the alt, the mail that sent it says "Own
   gold: to <you>" (postage may be its own line). Take an auction sale: "AH sale: 1 x <item>". Gold
   from someone else: "Mail gold: from <name>".
3. At a merchant: buy something ("Bought from vendor"), sell something ("Sold to vendor"), repair
   ("Repairs").
4. Hand in a quest with a gold reward ("Quest reward: <quest>"), loot coins from a few mobs (one
   "Looted" line that grows), take a flight ("Flight"), post an auction ("AH deposit"), buy on the AH
   ("AH buy").
5. After all that: the top line's Balance is exactly the gold in your bags. Anything without a good
   label says "Other gold": tell us what you did then.
6. Click "All characters" next to the summary: it goes through your characters one at a time, and back.
   The summary says "started X, in Y, out Z, now W"; for all characters gold between your own
   characters is left out of in and out.
7. Minimap tooltip: "Gold change today (<you>)", "Gold change today, all characters", "Earnings today".
   Gold change today matches what your bags really gained or lost today (from the first login on 0.70.0).
8. Craft something: Ledger > Crafts lists it with its reagent cost; hover for the reagents (a * means
   partly estimated: farmed reagents count at today's price).
9. Sell a craft on the AH: Ledger > Profit shows it as "Crafted", Expenses = its reagent cost, Income =
   what came in after the cut, Profit = Income - Expenses. A bought-and-resold item says "Bought".
10. Use up a bought item with nothing to sell (a campfire kit, food you bought): Profit lists it as
   "Used up" with its cost as Expenses (only for items used after the update).
11. Reagents and Sold pages: as the old Bought and Sold pages; right-click still deletes a line.
12. No Lua error box, and no "Wallet ERROR" lines in `/cmp log`.

## One item record, vendor fields (0.69.0)
Nothing should look different from 0.68.0: the vendor decisions moved onto one record per item.
1. Before you update: note what the Sell to Vendor button's tooltip lists at a merchant (or `/cmp
   tovendor`, then `/cmp log`). After the update and logging in, the same items and counts are listed.
   `/cmp log` has "Item records: copied N items from the old vendor list" once per character that had
   a list.
2. Buy something on the Vendor tab: it is on the button's list ("bought to vendor"). Sell it: it goes.
3. `/cmp holdings <item>` for an item on the list: the last line says "Record: to_vendor true, vendor_n
   N, vendor_why bought to vendor".
4. Post Scan with a craft like Linen Bag: still "Vendor flip: sell to vendor", and the button sells it
   with a plain click; its record line says "vendor_why vendor flip".
5. An item that says "Vendor it": Post Scan note as before; Shift-click on the button sells it (with a
   Vendoring operation that sells), a plain click doesn't.
6. A green or blue that goes to your enchanter instead: Post Scan says "Disenchant on <enchanter>", the
   Task List rows come as in 0.68.0, and `/cmp holdings <item>` says "disenchant_on <enchanter>".
7. No Lua error box, and no "ERROR" lines in `/cmp log` about "Vendor it", "Disenchant instead" or
   "Vendor flip".

## Disenchant instead of vendor (0.68.0)
Needs: a green or blue armor or weapon that CueTheCashier says "Vendor it" for (expired a few times;
a Vendoring operation with "Vendor after failed posts" 1 makes it quick), and an enchanter alt whose
Enchanting is high enough (log in on it once after 0.68.0 so its skill is known).
1. Post Scan on the holder: the item's line says "Disenchant on <enchanter>: about X vs Y at a vendor"
   instead of "Vendor it". With only some units tired: "N to disenchant on <enchanter>" after the note.
2. Task List: "Mail: <you> to <enchanter>" header with "N x item", right side "to disenchant".
3. At the mailbox, click the row: the Send Mail tab opens and the mail is filled. Send it: the row goes
   down by what went (gone at 0).
4. Sell to Vendor button (Shift-click with a Vendoring operation that sells): those units are not in its
   tooltip or sold.
5. On the enchanter: a "Disenchant" header, "N x item", right side "disenchant" once it is in the bags
   ("in the mail" before). Click: the Destroy list opens with that item on top. Each disenchant takes the
   row down by one; at 0 chat says "Task done" and the row goes.
6. Settings > Auction house > "Disenchant instead of vendor: win by %" set high (say 500): the Post Scan
   says "Vendor it" again. Back to 0.
7. Right-click a mail or disenchant row: it is taken off.
8. Already on the enchanter when "Vendor it" comes: no mail row, only the Disenchant row.

## Task List rows count down (0.68.0)
1. Queue 3 of a craft. The row says 3. Craft one: 2. Craft the rest: the row goes at 0.
2. Shift-click a craft row (one more): the number goes up by one (a change to the list gives new numbers).
3. A reagent row "5 x Linen Cloth" under Auction House: buy 2 on the auction house: 3. Moving the
   Linen Cloth between bags and bank does not change it.
4. A "Mail: <you> to <crafter>" row: send part of it, the row goes down by what was sent.
5. Split row "40 x Rough Blasting Powder (20 to sell, 20 for other crafts)": counts 40, 39, ... down to 0
   and only then goes.
6. Anything odd: `/cmp log` and a screenshot of the list.

## Vendor flip crafts (0.68.0)
1. Craft a few Linen Bags (or another craft that sells to a vendor for about its auction price). Post
   Scan: the line says "Vendor flip: sell to vendor (vendor pays X, auction house about Y after cut and
   deposit)" and nothing is posted for it.
2. At a merchant: Sell to Vendor counts them; a plain click sells them; the tooltip lists them.
3. Settings > Crafting > "Vendor flip crafts: AH must beat vendor by %" to 0: only crafts the vendor pays
   more for are flagged. Back to 30.
4. A craft that sells well above the vendor price still posts as before.

## Craft from the mailbox (0.67.0)

1. Buy the reagents for a queued craft on the auction house (they wait in the mail). Open the mailbox
   and the craft's profession window: the craft row on the Task List says "from mail", and its tooltip
   names what comes out of the mailbox.
2. Click the row: chat says "Taking N mail attachments out of the mailbox for <craft>...", only that
   craft's reagents come out (other mail stays), then "The reagents are in your bags. Click <craft> on
   the Task List again". No "blocked" message or error box.
3. Click the row again: it crafts.
4. Profession window closed: the first click opens it and takes the mail; the next click crafts.
5. Full bags: chat says bags are full and it crafts with what you have (or lists what is missing).
6. Mail rows ("Mail: <you> to <crafter>"), "take from mail" rows and Open Mail's expired auctions still
   take from the mailbox as before.

## Split craft rows (0.67.0)

1. Queue a craft that is both sold and used by another queued craft (Rough Blasting Powder with Rough
   Dynamite): the row says "40 x ... (20 to sell, 20 for ...)".
2. Craft them all: the row counts down from 40 and only goes away at 0. If it vanishes early, send
   `/cmp log`.

## Long rows (0.67.0)

1. Queue a craft that is also a reagent for three or more other queued crafts (Bolt of Linen Cloth
   with several linen crafts): the row says "91 x Bolt of Linen Cloth (20 to sell, 71 for 9 other
   crafts)" on one line, and no text runs over the rows above or below.
2. Hover it: the tooltip names every craft it is for.
3. Make the Task List narrow or find any row too long for it: it ends in "...", the rows below don't
   move, and the tooltip shows the full text.

## Supply check (0.67.0)

1. Queue a craft the auction house lacks reagents for (Cured Light Hide with little Light Hide): the
   "not enough" question comes. Answer All.
2. Queue again with more of it (or press Queue after raising the count): the question comes again.
3. `/cmp log`: one "Supply check: <recipe>: N queued, reagents for M" line per queued recipe, and a line
   per reagent with what was for sale. Send the log if Queue still queues more than is for sale.
4. A reagent never scanned: chat names it ("no auction house scan data for ...").

## Full scan timeouts (0.67.0)

1. Press Full Scan. If it finishes, chat says "Scan done", no warning shows, and the button waits 15
   minutes as before.
2. If the server does not answer within a minute: a big red warning mid-screen with the raid warning
   sound says the scan did not finish, chat has the same line plus "You can press Full Scan again now",
   and the button works at once.
3. No answer again: chat also says "No answer 2 times in a row" and when 15 minutes after the first try
   would be. The button still works.
4. Results arriving after the warning (AH still open): chat says "Full scan results came in late,
   reading them now", then "Scan done"; the 15 minute timer runs from that press.
5. Press Full Scan and close the AH before results come: the warning shows and the button is free next
   time.
6. `/cmp log` has a "no answer" line for each try.

## Queue updates in place, finished crafts, buying, craft timer (0.66.0)

1. On your bank (or auction) character, Queue all profitable recipes, with some crafts for other
   characters. Write down the order of the Task List.
2. Log in on a crafter and press Queue (All profitable recipes) again. The list keeps its order: rows
   only change their counts ("craft 1" can become "craft 2"), new rows are at the bottom, and the chat
   line says "N new, N changed, N taken off". The crafter's own copy of a craft the bank already gave it
   is not added (no row twice, reagents not asked for twice). Its finished crafts still go to the bank.
3. Right-click Queue: "Start over" at the bottom builds the list again from nothing (the old way).
4. Settings > Crafting > "Send finished crafts to": pick the bank character. Every "Mail: <crafter> to
   <someone>" row with finished crafts now goes to the bank, and the chat says how many rows changed.
5. Still set to the bank: on a crafter, craft something in its own profession from the Task List. After
   it is made, a "Mail: <crafter> to <bank>" row with "finished crafts" shows; at the mailbox, click it,
   Send: the row goes away.
6. Set it to the crafter itself: its crafts for shared tasks show "Keep on <crafter>" in the row
   tooltip, and the task ends when the last one is made (no mail row). Set it back to "Who queued":
   crafts go to whoever pressed Queue again.
7. At a merchant, need 40+ of a vendor reagent, click Buy Reagents once: the button shows a turning
   wheel and "Buying 3 of 12" counting up (and "Waiting..." for a moment after a busy answer). It is
   clearly faster than 0.65.0. Chat ends with "Bought ...". `/cmp log`: "Merchant: N of N purchases done
   in X s, B busy answers (P%); items arrived after A ms on average; gap now G ms".
8. Craft timer: Create 10 of something (the timer reads "1/10 00:03/00:30" by the cast bar). Mid-batch,
   click another craft row on the Task List (the game refuses it): the timer stays and keeps counting.
   Let it finish: it goes away at 10/10. `/cmp log` always has "Craft timer: stopped (...)" with the
   reason (done, cast interrupted, no cast for 3 s, a new batch began).

## Task List order and Ledger gold (0.65.0)

1. Queue crafts in two professions, some with reagents to buy. Open one profession window: its crafts
   are at the top of the Task List, then the other profession's crafts, then Auction House / Vendor /
   Mailbox and the rest.
2. Close the profession window and open the other one: that one moves to the top.
3. With a craft for another character done: "Mail: <you> to <them>" with "finished crafts" on the
   right is the last part of the list.
4. Post a few cheap auctions. Ledger > Other: one "Deposit" line per auction, with the money taken.
5. When some sell, write down your gold, open the mailbox and take every mail (Open all). The game's
   gold gained, the "Opened N mails" chat line and the minimap tooltip's "Received today" (gained since
   the start of today) go up by the same amount. Ledger > Other shows a "Deposit back" line per sale.
6. Mail gold to another character: Other shows "Mail gold" as a cost here and as income there.
7. An auction posted today that expires: its Expired line shows 0 (the deposit was already counted).

## Merchant pacing and disenchant values (0.64.0)

1. `/cmp debug`, then at a merchant click Buy Reagents once for 40 or more of a reagent: everything
   arrives with one click. `/cmp log` shows "average A s per buy, busy B%, wait W s".
2. Buy again: the average stays close to the first run, and the wait gets shorter when there were no
   busy answers.
3. Scan a disenchant material whose price fell below its average, then hover gear that disenchants
   into it: the Disenchant value uses the lower price.
4. Hover a level 56-65 blue item: the value is about one Large Brilliant Shard (the 0.5% Nexus
   Crystal is left out). Set Settings > Auction house > "Disenchant: skip results under %" to 0: the
   value goes up. Set it back to 5.
5. The Disenchant tab lists only gear that costs less than its value.

## Stuck "mail coming" rows (0.63.0)

1. Log in: the old "A character: ... mail coming" rows are gone.
2. Post something cheap with the shortest time on this character; when it sells, open the mailbox
   and take the sale mail. Its row doesn't stay as "mail coming".
3. Ctrl-click an Expired auctions row: only that row goes. Clear: all of them go (with the crafts).

## Ledger double lines (0.63.0)

Back up `WTF/Account/<account>/SavedVariables/CueTheCashier_Accounting.lua` first.

1. Log in on the character whose sales showed twice. Chat says "Ledger: took out n lines that one
   auction mail had added twice". The Ledger's Sold page shows each of those sales once; real equal
   sales (two buyers) still show twice. With no doubles, there is no message.
2. `/cmp ledger restore` puts the taken-out lines back (only to check; the doubles come back too).
3. Sell a few items, then open the mailbox and let all the sale mails show: each sale is one line,
   also after closing and opening the mailbox again.
4. Sell two of the same item at the same price: two lines. Take one mail, sell one more of the same,
   open the mailbox again: three lines.
5. A stack sold through Blizzard's window shows the right count, not 1.
6. An expired auction mail adds one Expired line, also after reopening the mailbox.

## Expired auctions (0.62.0)

1. Post something at a price that won't sell, with the shortest time. Once it is past its time the
   Task List shows "Expired auctions" with "<you>: n x Item" and "mail coming" (also on other characters).
2. Open the mailbox: the row says "take". Click it: only the expired items come out of the mail.
3. On another character the row says "in mail"; clicking it says to log in on that character.

## Posting single items (0.62.0)

1. Put 3 bags of the same kind in your bags with a Posting operation, Post Scan.
2. Ctrl + mouse wheel (or Post): each press posts one bag; the row says "posted 1 of 3" and stays
   until all are up. Only then does the next item come.
3. Scroll fast: nothing new starts while the last post is still busy; no item stays stuck.

## Shared library (0.62.0)

Everything below used its own code before and now uses LibBagStacks-1.0. Check each still works:

1. `/cmp status`: no Lua error at login (the library loads first).
2. Mail filling for another character: exact counts, a split from a bigger stack, full bags warning.
3. Mail row at a mailbox with the reagents still in the inbox: taken out, then the mail is filled.
4. Task List Mailbox row: takes as many attachments as the row says (several mails), skips cash on
   delivery mails.
5. Bank Moves: To Bank and To Bags, including a split (Keep in bags 5 of a stack of 20).
6. The Mail button (Send Mail and Open Mail), vendor selling, Post scan, the Destroy list.
7. Shift-click an item into the Groups, Operations and Prices tabs; Shift- or Ctrl-click into the Buy
   and Sell tabs.
8. Auction house: Sell tab, Post scan, Deals page and item page with an item not seen this session
   (the search waits until the game knows the item).

## Bank take (0.62.0)

1. Have a craft that needs 4 of an item, with a stack of 15 of it in the bank. Open the bank, click the
   Bank row in the Task List: 4 go to your bags, 11 stay in the bank.
2. With a stack of exactly 4 in the bank too: that stack is taken, the 15 stay.
3. With full bags: chat says to take the rest by hand.

## Farm List clear (0.61.0)

1. Farm List window: Clear all empties it; chat says how many went back to the Task List. Remove done
   takes off only the green rows.
2. Control Center > Farming: Clear all does the same (gray when the list is empty).
3. Task List > Farming: the top row "Clear the Farm List" does the same; the items come back as rows to buy.
4. `/cmp farm clear`.
5. Buy reagents for another character's craft on the auction house, go to a mailbox (Inbox tab open),
   click a row under "Mail: <you> to <crafter>": chat says it takes attachments first, the items move to
   your bags, the Send Mail tab opens and the mail is filled. With full bags: a warning, nothing taken.
6. Queue a craft on the crafter itself (not through a task), log in on the buyer, open the Send Mail
   tab, click the Mail row: name, subject and reagents are filled in.

## Farm List (0.60.0)

1. Control Center: a "Farming" section with a Farm List button; `/cmp farm` opens and closes the list.
2. Task List with an Auction House row (Light Leather): Shift+click it. Chat says it is on the Farm List;
   the row moves to a gray "Farming" part ("farming, 3 of 20"), and the auction house no longer buys it.
   Ctrl-click the farming row: it comes back as an Auction House row.
3. Farm List: "Light Leather 3 / 20"; Shift-click raises the goal by 5, right-click lowers it,
   Ctrl+right-click takes it off. Reach the goal: green "done"; Clear done removes it.
4. Skin a few beasts, gather an herb, loot cloth: the item's tip on the Farm List names the zone and the
   creature (with level) or "Mining" / "Herb Gathering", with how many were seen.
5. An item with no finds yet: a rough tip for common materials (Light Leather: skinning beasts, level 1
   to 15), otherwise "no data yet".
6. `/cmp farm add Linen Cloth 40`, `/cmp farm remove Linen Cloth`.
6b. Shift+click a Copper Bar row: Copper Ore goes on the Farm List (as many as the bars need), not the
   bars; on a miner the Task List shows "Craft first: Copper Bar" instead of buying bars.
6c. Clear: the Farm List empties, chat says how many go back; those items are Auction House rows again.
7. Log in on another character: the same Farm List.

## Escape and the Task List (0.59.0)

1. Task List and bags open, Escape: the bags close, the Task List stays. Same with the profession
   window, the character sheet or the map.
2. Task List and the Guides (or the Control Center) open, Escape: the Guides close, the Task List stays,
   no game menu.
3. Only the Task List open, Escape: it closes and the game menu does not open. Escape again: the game
   menu opens as usual.
4. In combat, step 3: the Task List closes; the game menu may open (it is left alone in combat).

## Buy above max, never craft, blocked crafts (0.58.0)

1. Auction house open, Task List: Ctrl+click an Auction House row whose cheapest auction is above your
   highest price. The buy box opens and says how much it is above your max; buying works. A plain click
   still stops at your max. Cancel, then a plain click: the normal limit is back.
2. A Crafting operation with Most to craft at once = 0 on a group with crafted Light Shot: Queue...
   doesn't queue it, restock doesn't, other characters don't get it, What to craft doesn't list it.
3. Ctrl+right-click a craft row in the Task List: chat says it is blocked, the row goes (on every
   character). Queue... and What to craft don't bring it back. The Control Center shows it under
   "Blocked crafts"; Unblock there brings it back.
4. `/cmp prof block Light Shot` and `/cmp prof unblock Light Shot` (also with a shift-clicked link);
   `/cmp prof unblock` alone lists what is blocked.
5. Add a blocked craft by hand (Queue in the profession window): it is added, with a gray chat note.
6. What to craft: an item you posted that only came back expired is not listed.
7. Mail to <crafter> asking for parts of stacks (1 Light Leather from a stack of 20, 6 Coarse Thread, 1
   Simple Wood) with free bag slots: the parts are split off one after another (a short moment), and the
   mail holds exactly the counts asked. No "The item was not found" errors. With full bags: chat says
   which parts to add by hand, and nothing too big goes in.
7c. Queue Rough Blasting Powder (to sell) and Rough Dynamite: one row "N x Rough Blasting Powder (1 to
   sell, M for Rough Dynamite)" above the dynamite; reagents cover all N. Crafting it counts down the M
   first, then the one to sell.
7b. Full bags with 1 loose Light Leather and a stack of 20: the loose one goes in the mail, no split.

## Supply question for shared tasks, block titles, crafts first (0.58.0)

1. Queue... with a craft that goes to another character and whose reagents aren't all on the auction
   house: the "not enough" question lists it as "<recipe> on <character>". None takes it off, What's for
   sale makes it smaller, All keeps it.
2. Cooking on every character, recipes known by one: the block title names only that one (and you, if
   you have crafts in the block).
3. A blacksmith craft needing Copper Bar, with only a miner who smelts: the blacksmith's list has no
   "Craft first: Copper Bar" and doesn't ask for Copper Ore; mails don't go back and forth.

## Task List blocks, in-between reagents, mail filling (0.57.0)

1. Profession crafts headers read "Tailoring: Name1, Name2" (characters that know a recipe in it, no
   brackets). The "Crafts on your characters" and "Crafted by other characters" parts are gone; a
   craft for a character that doesn't know the recipe yet is a gray row "on <name>" in its block.
1b. Mail parts read "Mail: <has it> to <needs it>". Reagents a bank character holds show under
   "Mail: <bank> to <crafter>" (gray) instead of "0 in bags". Your own part comes first; at the mailbox a
   click fills the mail. Made items going back are under "Mail: <crafter> to <owner>".
2. On a character that doesn't craft it, a shared task shows grayed in its profession block with the
   stage on the right; hover shows all five stages and what each reagent has been sent.
3. Queue a craft for the tailor that uses Bolt of Linen: "Mail to <tailor>" asks for Linen Cloth (and
   thread), not Bolt of Linen; the buying character has no "Craft first: Bolt of Linen" row.
4. On the tailor: "Craft first: Bolt of Linen" above the craft, and Linen Cloth still on its way is not on
   the Auction House list.
5. A task from 0.56.0 that still waited for Bolt of Linen asks for Linen Cloth after login, minus what the
   tailor already has.
5a. Queue 10 Linen Bags on the tailor, log in on the bank character: the same Auction House / Vendor rows
   show there, plus "Mail: <bank> to <tailor>" once bought. After mailing, the rows go down.
5b. Clear: the list is empty on every character, also tasks already mailed or made; chat says how many
   went.
6. Mail to <crafter> with part of a stack (9 of 20 thread) and a free bag slot: the 9 are split off into
   the free slot and go in a moment later; the mail has exactly 9. With too many attached, chat warns.

## Shared Task List for crafts on other characters (0.56.0)

Needs: one character that queues (the "owner"), one that buys (can be the same, or a bank character),
and one that crafts (has the profession and knows the recipe). Log in on the crafter once first.
1. On the owner, Queue...: a "Crafts on your characters" part shows "<crafter>: N x <item>" with its
   stage on the right ("buy on AH"). Hover: five stage lines (Buy, Pick up, Mail to, Craft, Mail back).
2. Log in on the buyer: the SAME task shows, and its reagents are on the Auction House list. Buy them.
   The stage goes to "pick up from mail".
3. At the mailbox, "Mail to <crafter>" shows "0 of N sent". With full bags, send only part (or fill a
   mail by hand). After Send the task stays, header shows "X of N sent", stage "mail, X of N sent".
4. Send the rest in more mails: only when everything was sent does the stage move to "craft".
5. A mail to someone else with the same items doesn't count.
6. Log in on the crafter: the task is there (white, "craft, 0 of N made") and the craft is under
   Profession crafts with "Shared task: N for <owner>" in its tooltip. Craft them: "made" counts up.
7. At the mailbox on the crafter: "Mail back to <owner>". Click, Send. Chat: "Task done: ...", and the
   task is gone on every character.
8. Queue... again on the owner before anything was mailed: the task is replaced, not doubled. After a
   mail went out, Queue... leaves it alone. Right-click a task: it is taken off on every character.
9. Every other character's own queued crafts show grey ("its own list") on all characters.
10. Crafts sent with 0.55.0 (if any were waiting) show up as tasks at the "craft" stage.

## Alt crafts, item tracking (0.55.0)

Alt crafts (needs a main without a profession and an alt that has it; log in on the alt once first
and open its profession window):
1. On the main, Queue... (or a Crafting operation): the alt's crafts show under "Crafted by other
   characters", and the reagents the alt is missing are on the main's Auction House / Vendor lists.
2. Buy them, take them from the mailbox. A "Mail to <alt>" part shows: click a line, the mail is filled
   in (alt's full name, the right counts). Press Send.
3. Log in on the alt: chat "Task List: N crafts sent by your other characters are on your list."
4. Craft them. At the mailbox, "Mail back to <main>" shows the made items: click, Send.
5. A character that dropped a profession no longer lists its crafts (`/cmp debug`: "recipes of dropped
   professions set aside").

Item tracking:
6. `/cmp holdings`: how many items have a number. The first login says they are "unaccounted" (from
   before tracking).
7. Buy something at a vendor: `/cmp holdings <item>` shows a "bought" range with its price.
8. Craft something from bought reagents: `/cmp holdings <made item>` shows "crafted" at their cost.
9. Post it and sell it: the Ledger's Profit page uses that cost for the sale.
10. Mail items to an alt: on the alt, after taking the mail, they keep their cost.

## Minimap clicks, vendor buys, posted auctions (0.54.0)

1. Click the minimap button: the Control Center opens (click again closes it). Right-click: the Ledger.
   Hover: the tooltip says "Click: Control Center. Right-click: Ledger."
2. At a vendor, buy one thing that goes into your reagent bag (thread, dye): it shows in the Ledger as
   bought from Vendor.
3. Buy a normal item, then quickly buy a few different items: each one is in the Ledger, nothing listed
   as a repair.
4. Repair your gear: shows as Repairs, as before.
5. If a buy is still missing: `/cmp debug`, buy again, and send `/cmp log` (look for "Ledger:").
6. Post a few auctions (one item, a stack of a commodity). `/cmp posted`: they are listed as still out.
7. When a sale mail comes, open the mailbox: `/cmp posted` has one less out, "1 sold" in the last 30
   days, and the sale is in the Ledger as before. Part of a commodity stack sold: the rest stays out.
8. An expired auction's mail: counted as expired. An auction past its time with no mail yet says
   "(waiting for mail)".
9. With `/cmp debug` on, the log shows "Posted #N ..." for each post and what closed it.
10. Fished or gathered reagents (raw fish) are no longer listed under Vendor in the Task List: they
    show under Auction House, or as "no price" when the auction house has none. Thread, dye and flux
    move under Auction House until you visit a vendor that sells them once; after that visit they are
    back under Vendor. `/cmp vendor <item>` says "not sold by vendors as far as we know" for raw fish.

## What to craft, window spots (0.53.0)

1. Scan the auction house, then Guides window (Control Center > Guides): a **What to craft** button,
   first in the row. Rows: "6 x Item - Profession" and a profit a day, best first.
2. Hover: craft cost, sells for now, 30-day average, profit (and %), sale rate, sold a day, you have.
   Do the numbers look sane? Items you have plenty of should not be there.
3. A part "No sales seen yet (guessed 1 a day)" lists items you never sold, last.
4. Click a row: chat "Task List: N x ..." (or the not-enough-reagents question) and the Task List opens.
5. Window spots: open your profession addon's window (or bags, or any big window), then open the Task
   List from the Control Center. It should open beside it, not on top. Same for the Guides window.
6. Drag the Task List somewhere, close and open it: it stays where you put it.
7. Fill the screen with windows: one gray chat line "Task List: no free spot ..." once, no popup.
8. Empty Task List: "Nothing to do. Queue... adds crafts." on one line, not cut off.

## Crates, vendor recipes (0.52.0)

1. Guides window (Control Center > Guides): a **Crates** button. The top line names your Supply Officer.
2. Four tiers (Apprentice, Journeyman, Expert, Artisan), each with "pays about ...". Each crate:
   "Artisan Ore - 20 Thorium Ore" (its cheapest bundle) and what crate + bundle cost now, cheapest first;
   crates without a price yet at the bottom with "?". Scan the auction house first so the crates have a
   price. Hovering a crate row shows the real Waylaid Crate item.
3. Hover: the empty crate's price, every bundle it takes (cheapest first, "(have N)", "ready"), cost to
   fill, pays, gold left over. Does the bundle list match the crate's own tooltip?
4. Click a crate: chat "Task List: crate ..., filled with ...", the Task List opens with a "Crates" part
   at the top ("(have N, no crate yet)" or "ready"). The empty crate and the bundle are in the Auction
   House / Vendor lists (and the Shopping tab), or the bundle as a craft "(for a crate)" if you craft it. Click the crate there: map pin. Right-click: off.
5. Right-click a crate: map pin on Marcy Baker (Alliance) or Dokimi (Horde). Is the spot right?
6. **Vendor recipes**: visit a vendor that sells recipes (one with a reputation requirement if you can).
   `/cmp log` (debug on): "Vendor ...: N items, M recipes."
7. Settings > Crafting: "Guides: also suggest recipes I haven't learned" on. Levelling: a recipe from that
   vendor shows "(buy the recipe first, price)" only if this character can buy it. One that needs more
   reputation than you have must not show up. Its price is in the step's cost and the total.

## Guides (0.51.0)

1. Control Center: the Crafting part has a **Guides** row; the button opens the Guides window (so does
   `/cmp guides`). Drag it, /reload, it opens there. Escape closes it.
2. **Levelling** (button at the bottom): your professions at the top with skill / max; the first one
   that isn't maxed is picked. Click another profession: the plan changes.
3. The plan: "From-To: N x Recipe" with a cost, and the total in the header. Hover a step: skill range,
   crafts, cost per craft, orange / yellow / gray levels, reagents. Do the levels match what you see in
   the profession window (colour of the recipe at your skill)? Please tell me if one is off.
4. Click a step of a recipe you know: chat "Task List: N x ...", it is on the Task List.
5. Settings > Crafting: turn on **Guides: also suggest recipes I haven't learned**. The plan now also has
   trainer recipes ("learn at the trainer first") and recipes from vendors you have visited ("buy the
   recipe first"; click puts a map pin on that vendor). Is each trainer recipe really at your trainer, at
   about the skill the step starts at?
6. Gaps: "no recipe found" where nothing gives skill (or reagents have no price yet).
7. Level up a point while the window is open: it starts from the new skill.
8. **Vendor to AH**: open a few vendors first (they now remember their prices), then a full scan. The
   list shows item, vendor and profit per stack. Click: map pin to the vendor and a chat line with what
   to buy and the post price. Do the numbers look right?
9. **Never post**: Post tab, Post Scan, right-click an item: menu "Never post this". It disappears and chat
   says so; the button next to Post Scan says "Ignored (1)". Post Scan again: it isn't listed. Click
   Ignored (1), click the item: it can be posted again.

## Control Center, Shift-click, anti-bait, still up (0.50.0)

1. Right-click the minimap button: the **Control Center** opens (right-click again closes it, so does
   Escape). Drag it somewhere, /reload, right-click: it opens there.
2. Crafting row: "Task List: N crafts queued", **Task List** opens it, **Queue...** opens the group picker,
   right-click **Queue...** shows the menu. **Update all** makes or fills the group of every profession
   (chat lines; a profession you never opened says so).
3. Professions: one row per profession with rank. **Open** opens that profession. **Advertise** (in a city)
   posts to Trade, hover shows the text; right-click changes it. **Group** makes that one group.
4. Auction house row: last full scan and when the next is ready. **Scan now** is grey away from the
   auction house; at the auction house (no cooldown) it starts a full scan.
5. Tools: Destroy, Ledger, Settings and Log each open.
6. Profession window (Blizzard's): no Make Group and no Advertise button any more; Craft List still there.
7. **Shift-click**, chat box closed, on a recipe in Blizzard's profession window: chat says
   "Task List: 1 x ...". Again: 2. With the chat box open: the link goes into chat, nothing is added.
   Now the same in your other profession addon's window. Then `/cmp log`: lines "Shift-click: ..."
   (please send them if it didn't add). Shift-click a stack in your bags with a profession open: it
   splits the stack, nothing is added.
8. **Anti-bait**: Operations tab, a Posting operation shows "Bait: % under the next price" (50) and "When
   the cheapest is bait". With 1 or a small stack far under the rest, Post Scan says "past the bait" and
   posts against the next price; set "Don't post": the line says "cheapest looks like bait". Cancel Scan
   doesn't cancel your auction because of bait.
9. **Still up**: Auctions tab, bottom: "Sold: X   Still up: Y". Check Y against your auctions: their
   buyouts times how many, minus 5%. If it is far off (for stacks), please tell me (the game may give
   the buyout for the whole stack there).

## Advanced tab, log, held-back crafts, Travel (0.49.0)

1. Delete the old `CueTheCashier_Crafting` folder before copying, so the old Vendors.lua is gone, and
   copy the new `CueTheCashier_Travel` folder too. `/cmp status` lists CueTheCashier_Travel (loads when needed).
2. Settings tab: two tabs, **Settings** and **Advanced**. Advanced has Debug mode, Verbose debug log,
   Region, Server type, Share commodity prices, One-key scroll wheel and **One-key: your own key**.
   Settings has the rest. Switching tabs leaves no widgets behind.
3. One-key: your own key: click, press Ctrl+F (or any free key): the button shows it and chat confirms.
   With a Post tab line ready, the key posts it. Right-click the button: cleared, the key works as before.
   Also after /reload.
4. Tooltip question: once per account (also if you saw the welcome window before). Short = only lowest
   price and market value (plus groups). Normal adds 30-day average, sale numbers and disenchant value.
   Full = everything. Settings > Item tooltips shows the matching ticks.
5. Log: debug mode off, do a scan and buy something: `/cmp log` has "Full scan requested", "Scan done:
   N auctions", the buy line. /reload: the lines are still there after a "--- Login" line. It never holds
   more than 250 lines. With debug on at the auction house, repeated events show as one line "... xN".
6. Queue something the auction house lacks reagents for (Cured Light Hide with little Light Hide):
   the question opens and the crafts are NOT on the Task List yet. Close it with Escape: the Task List says
   "N crafts wait for your answer"; click that line: the question comes back. "What's for sale" queues
   what is there.
7. Then let someone buy the reagents (or buy them on another character) and click Search on the Shopping
   tab: the craft gets smaller or comes off the Task List, and chat says why.
8. Deal tab (Vendor): try buying something that costs more than you have: "Not bought: you don't have
   enough gold (costs X, you have Y)". Same for a stack.
9. Equip a Light Leather Reagent Bag as reagent bag, queue 5: the Task List plans 5, not 4.
10. Open a merchant: the vendor is remembered (`/cmp vendors`), and your vendors from before 0.49.0
    are all there. Task List vendor reagent: right-click puts the map pin on the nearest vendor.
11. `/cmp test` is gone ("unknown command"), `/cmp fullscan force` scans like `/cmp fullscan`.

## Old data, Advertise, region, deposit (0.48.0)

1. Queue crafts with a scan older than an hour: the Task List shows only the orange bar and "N crafts
   queued. Pick Scan now or Ignore first." Away from the auction house **Scan now** is grey and its tooltip
   says to open the auction house; at the auction house it clears the queue and starts a full scan (on
   cooldown it keeps the queue and says when). **Ignore** shows the queued crafts.
2. Profession window: **Advertise** (left of Make Group). In a city it posts the profession link to Trade
   chat. Right-click: change text and tip, see the preview. A second click within a minute only prints a
   note. Macro `/cmp prof advert tailoring` works with the window closed (after opening it once).
3. First login on 0.48.0: a window says "We detected that you play in EU on a Normal server". Settings >
   General: Region and Server type say Auto. Pick another server type: the report window opens (copy with
   Ctrl+C). /reload: the other server type's prices. Back to Auto + /reload: your prices are back.
4. Post something for 2, 8 and 24 hours and compare the deposit with 5% / 20% / 60% of its vendor sell
   price. A neutral auction house should be 5 times that.
5. New Posting operation and the Sell tab start at 2 hours; an operation set to 24 hours stays 24 hours.

## Task List order, alert, crafter tree (0.47.0)

1. Queue crafts from two professions, one needing a reagent you craft (say Bolt of Linen Cloth for a bag).
   Open the Task List: reagents to get first, then **Profession crafts: <profession>** blocks at the bottom.
   The bolt shows as "Craft first: N x Bolt of Linen Cloth (M needed)" right above the bag. Working top to
   bottom should open each profession window once.
2. Settings > Crafting: **Crafting done: sound**. Pick a few; each plays when picked. Craft a batch of 3:
   nothing after 1 and 2, sound and "Crafting done: 3 x ..." in the middle of the screen after the last.
   Stop a batch early (move): no alert. Sound Off and the message off: nothing. With the game in the
   background, the taskbar icon blinks.
3. Group "Food" with a Crafting operation whose Crafter is an alt; sub-group "Food > Fish" with its own
   Crafting operation, Crafter empty. Items in Fish should show under "Crafted by other characters" for
   that alt.
4. Overview: after a full scan, "Full scan ready" counts down every second and ends at "now".
5. Ledger: Today/7 days/All time profit = received minus spent on the summary line and the Overview box.
6. Empty Task List: "Nothing to do. Queue... adds crafts." fits on one line (0.53.0).

## One Task List, crafters, recipes, flips (0.46.0)

One list
- [ ] Open a profession window with crafts queued: no Crafting List window; the Task List opens instead.
- [ ] Task List buttons: **Queue...** (click: groups window; right-click: All profitable, Only <profession>,
      Restock items, From groups) and **Clear** (empties Profession crafts). Profit total at the bottom.
- [ ] Shift-click a craft row: one more. Right-click: one less. The list doesn't jump.
- [ ] Profession closed, click a green **craft** row: the profession opens and chat says to click again. Click
      again: it crafts.
- [ ] "Add to Task List" under a recipe in the profession window still adds it.

Crafter per Crafting operation
- [ ] Operations tab > a Crafting operation: set **Crafter** to another character's first name. Queue on this
      character: those items are not queued; **Crafted by other characters** lists "Name: 3 x Item".
- [ ] Log in on that character, queue: they are queued there.
- [ ] Crafter set to someone who doesn't know the recipe: the next character who does is used (hover the row).

Who should learn a recipe (needs each character to have opened its profession windows once)
- [ ] Hover a recipe item (Pattern:/Recipe:/Plans:): "Learn on <name> (your main ...)" and "Known by ...".
- [ ] One the main already knows: names another character with that profession.
- [ ] A recipe for a profession nobody has: "None of your characters has this profession: sell it".
- [ ] A recipe never seen in a profession window: grey "open the profession window once".

AH cheaper and vendor flip
- [ ] A reagent a vendor sells but the AH has 5% or more cheaper: its Auction House row says "(vendor item, AH cheaper)".
- [ ] At a merchant where you are Honored or better: the Task List shows **Vendor flip (10% discount)** with
      items that pay after cut and deposit. Hover: you pay, post at, profit each and per stack. Click: buys one stack.
- [ ] Settings > Crafting > "Vendor flip: markup %" at 0: the section is gone.

Vendor it after too many reposts
- [ ] 0.46.1: post a cheap item, let it expire, open the mailbox, post the same ones again... After enough
      fails the Post scan says "Vendor it: N failed ..." for just those units and still posts the others.
- [ ] Craft fresh ones of an item that has "Vendor it" units: the fresh ones are posted, not counted as failed.
- [ ] Some of a post sell, some expire: only the expired ones gain a failed try.
- [ ] With Sell to vendors on in its Vendoring operation, the merchant's Sell to Vendor button sells it.
- [ ] Vendoring operation "Vendor after failed posts" = 2: says Vendor it after 2 expired auctions in a row.

## Task List and low data (0.45.0)

Task List (was Shopping List)
- [ ] Right-click the minimap button, the Craft List menu (**Task List**), right-click **Queue...** on the
      Crafting List, `/cmp prof tasks` and the old `/cmp prof shop` all open a window titled **Task List**.
- [ ] It opens where the Shopping List was last dragged to (same saved spot), and still pops up by itself at
      the auction house, mailbox, bank and merchants (Settings > Crafting > "Open the Task List by itself").
- [ ] Queue a few crafts. The first section is **Profession crafts**: one row per craft, "2 x Name (Profession)",
      in the same order as the Crafting List. Clicking rows doesn't move the list.
- [ ] A craft with every reagent in your bags says **craft** (green). Close the profession window, click the
      row: the right profession opens; click it again and it crafts (0.46.0: two clicks, the game's rule).
- [ ] Gathering profs too: queue a Tanning (Skinning) recipe, close everything, click its row.
- [ ] Bank a reagent: the row turns **missing** (red), its tooltip lists what is missing (have / need). Click it:
      nothing opens, chat says what is missing.
- [ ] Bags only cover 1 of 3 queued: the row says craft; clicking crafts 1 and chat says so.

Low data mark
- [ ] An item you sold only a few times (under 10 sold + expired): the tooltip says "Sale rate (2 of your 3
      auctions sold) (low data)" in orange, and "Sold per day ... (low data)".
- [ ] An item with 10 or more: no mark.
- [ ] Settings > Item tooltips: "Low data mark" off hides it; "Low data below" set to 3 moves the line.

Bug fixes
- [ ] Craft Trade open, accept a party invite: Blizzard's auction house window does NOT appear over ours. Leave
      the party: still not there. Craft Trade buttons can all be clicked (nothing invisible on top). With
      `/cmp debug` on, the log says "Blizzard AH window came back (...), hidden again." when it happened.
- [ ] Auctions tab with sold auctions, refresh a few times: each "Sold auction" line is in the log once.
- [ ] Open the main window, Task List, `/cmp log` and Craft Trade so they overlap. Click each: it comes to the
      front. Blizzard's bags or character window over ours: click ours, it comes to the front. Nothing gets stuck behind.

## Shared commodity prices (0.44.0)

- [ ] `/cmp status` shows 0.44.0. Full scan on Mainchar.
- [ ] `/cmp region Light Leather` has a line "EU Commodities (all server types)" with today's price.
- [ ] Log in a character on another server type. Hover Light Leather before scanning there: it shows
      Mainchar's price (not "(old)" from an older scan there). A sword or other gear shows nothing new.
- [ ] Settings > Auction house: untick "Share commodity prices across server types". Light Leather now
      shows that server's own price (or none). Tick it again: the shared price is back.
- [ ] Shared AH check still wanted: scan Light Leather on two server types a few minutes apart and send me
      both `/cmp region Light Leather` outputs. If prices differ, untick the setting and tell me.

## Sale rate and region (0.43.0)

- [ ] `/cmp status` shows 0.43.0. Open the mailbox once (this works the sale numbers out).
- [ ] Hover an item you sold or that expired at least twice: "Sale rate (x of your y auctions sold)".
      Items you sold in the last 30 days also show "Sold per day (you, 30 days)".
- [ ] `/cmp price <item>` adds "Your sales here: N sold, N expired, N per day, X each on average".
- [ ] Prices tab: type an item you sold in Item. `salerate` shows as a percent, `soldperday` as a
      number, `saleavg` as money. Try `market * salerate` in Try: a price, no error.
- [ ] Log in a character on another server type (PvP, Roleplay, ...), full scan there, open its mailbox.
      Back on Mainchar: hovering an item both scanned shows "Region market value (2 servers)".
- [ ] `/cmp region Light Leather` lists both servers with lowest, market and how long ago.
- [ ] Shared AH check: scan Light Leather on two server types within a few minutes. Send me both
      `/cmp region Light Leather` lines: the same lowest/market on both = one shared commodity AH.
- [ ] Settings > Item tooltips: turning "Sold per day" and "Region" off hides those lines.

## Core (CueTheCashier)

- [ ] Login prints "N prices loaded for EU Normal - Alliance" (or "No saved prices yet").
- [ ] Log out fully, restart the game, log in: the same number of prices is still there.
- [ ] Hover an item you have scanned: min buyout, market value (and 7/30-day lines once there is data).
- [ ] `/cmp price <item>`, `/cmp sources <item>`, `/cmp vendor <item>` answer without errors.
- [ ] `/cmp sources` lists `craft.cost`, `craft.value` and `craft.profit` (Crafting installed).
- [ ] Open a merchant that sells thread or vials: with `/cmp debug` on, the log shows no error;
      `/cmp vendor Coarse Thread` gives a buy price.
- [ ] `/cmp debug` then `/cmp log`: the window opens, Pause, Select All, Ctrl+C copies.
- [ ] Minimap button: hover shows today's spent/received/profit, click opens the CueTheCashier window, drag moves it.

## Main window (new in 0.23.0)

- [ ] `/cmp` alone opens the CueTheCashier window; `/cmp help` still lists the commands.
- [ ] Tabs along the bottom: Overview, Ledger, Groups, Operations, Prices, Settings. No Lua error.
- [ ] The window looks like Blizzard's own (portrait, title "CueTheCashier", gold tabs) and can be dragged.
- [ ] Overview: Gold shows this character's gold. Log in on an alt and back: "All characters" adds them up.
- [ ] Overview: Auction data (server, prices saved, last scan, full scan ready), Profit (today / 7 days / all time),
      Recent sales and Best items. Hover an item line: item tooltip.
- [ ] Ledger tab: Bought / Sold / Profit buttons top left, Today / 7 Days / All Time top right, all switch.
      Right-click a Bought line still asks, then deletes it.
- [ ] `/cmp ledger` opens the window on the Ledger tab; typing it again closes it.
- [ ] Prices lists every price source (incl. `craft.*`).
- [ ] Settings: two columns (General, Item tooltips, Auction house, Crafting). Hover a setting: help text.
- [ ] Untick Minimap button: the button goes; tick it: it comes back.
- [ ] Untick Market value (and Craft cost): those tooltip lines go away at once; tick to get them back.
- [ ] Debug mode tick = same as `/cmp debug` (log window opens).
- [ ] Snipe %: type 50, Enter, open the Snipe tab at the AH: it shows 50. Type 500 in Shopping %: refused,
      600 goes back to the old number.
- [ ] Untick "Open Craft Trade at the auction house": Blizzard's AH window opens next visit.
- [ ] `/cmp settings` opens the Settings tab. Escape closes the window, and opens the game menu like before
      (no "action blocked" error).
- [ ] Close the window on a tab, click the minimap button: it opens on that same tab.

## Groups (new in 0.24.0, main window Groups tab)

- [ ] Groups tab: **Base Group** at the top (gold, count "all"); clicking it shows what it is. Sub-group,
      Delete, rename and the right-click menu do nothing for it; it never shows in item tooltips.
- [ ] Groups tab: "No groups of your own yet". **New Group** makes one and puts the cursor in Name: type "Leatherworking", Enter.
- [ ] Pick it, **Sub-group**: "New Group" appears under it, indented, with a -/+ to fold it. Rename it "Armor Kits".
- [ ] Under a group's name: **Items** and **Operations** tabs (Items open first), with a line under them. Operations lists Posting, Shopping,
      Crafting and restock, Mailing, Vendoring, all "none" for now. The Base Group has them too; its
      Items view shows what the Base Group is.
- [ ] Two lists: left "In your bags, not here" (for a top-level group) or "In <parent>, not here" (for a
      sub-group), right "In this group". Click picks (gold), click again unpicks, shift-click picks a range,
      Select All picks all (again: none). **Add N** / **Remove N** move the picked items. Double-click or
      right-click moves one at once.
- [ ] Add item box: type `2318` (Light Leather), Enter: it shows on the right with its icon; the tree shows the count.
- [ ] Type an item name you have seen (e.g. Light Leather) in Add item: works too.
- [ ] Shift-click an item in your bags while the tab is open: it is added. Drag an item onto the list: added.
- [ ] (0.39) Make a group "Mats" and add Light Leather to it too. Mats got it last, so in Mats it shows
      orange "2/2"; in Leatherworking green "1/2".
- [ ] Hover Light Leather anywhere: tooltip lines "Groups  1. Leatherworking" (green) and "2. Mats".
- [ ] Pick Light Leather on the right in Mats, click **Make 1st** (or **Up**, or type 1 in the box): now Mats
      is green 1/2 and Leatherworking orange 2/2; tooltip too. Hover the box: both groups in rank order.
- [ ] A third group with Light Leather starts at 3/3. Type 1 in its box: it becomes 1, the old 1 and 2 move to 2 and 3.
- [ ] Your groups from 0.38 kept their order: the group with the higher old priority is now rank 1.
- [ ] Right-click a group: menu with New sub-group, Move into (pick another group / Top level), Export, Delete.
      Moving a group into its own sub-group isn't offered.
- [ ] **Export**: text box with the group text, already selected; Ctrl+C. **Import**: paste it back: nothing is
      doubled ("0 new groups"). Delete a group, import again: it comes back with its items and ranks.
- [ ] Delete asks first and says how many sub-groups go with it.
- [ ] Settings > Item tooltips > Groups unticked: the group lines leave the tooltip.
- [ ] /reload: groups, priorities and folded groups are still there.
- [ ] Open Leatherworking (or any profession): a **Make Group** button sits left of Craft List. Click it:
      chat says how many items and materials; the Groups tab shows Leatherworking > Items and > Materials.
- [ ] Click Make Group again: "0 new". Learn a recipe, click again: only the new ones are added.
- [ ] `/cmp prof group` does the same with a profession window open.

## Price formulas and operations (new in 0.28.0)

- [ ] Prices tab: type `min(market, 7d) * 90%` in Try, an item you scanned in Item (or shift-click one):
      "= <money>". Try `market *`: a red error. Try `max(1g 50s, market)`: works (1g 50s is one amount).
- [ ] Price sources list shows the short names in gold (market, 7d, vendor, crafting ...) and the item's values.
- [ ] Custom price: Name `mybase`, Formula `max(market, vendor * 2)`, Save: it is listed with its value.
      Then `mybase * 90%` works in Try. Click it, change the name, Save: renamed. Delete asks first.
- [ ] Naming a custom price `market` is refused.
- [ ] Operations tab: Posting, Shopping, Crafting, Mailing, Vendoring in gold on the left.
      Click a kind, **New Posting**: "Posting" appears and is opened; rename it.
- [ ] Posting fields: Lowest / Normal / Highest price, Undercut by, the two choice buttons (menu with options),
      Most to have posted, Keep in bags, Duration, Cancel when undercut. Hover a label: help text.
- [ ] Type `market *` in a price field, Enter: red error at the bottom, the old value comes back.
- [ ] Test item (or shift-click an item): each price field shows its value for that item.
- [ ] **Copy** makes "Posting 2"; **Delete** asks and says how many groups use it.
- [ ] Groups > a group > Operations: **Choose** next to Posting: menu with None, your operations, New, Edit.
      Pick one: the line shows it; a sub-group shows it in grey "(from <parent>)".
- [ ] Give the Base Group a Shopping operation: a group without one shows "Base Group default: <name>".
- [ ] Rename the operation on the Operations tab: the group view shows the new name. Delete it: "none".
- [ ] /reload: custom prices, operations and group choices are still there.

## Post and Cancel scan (new in 0.29.0, Craft Trade > Post tab)

Set up first: an operation under Posting (Operations tab), put it on a group (or the Base Group) holding
a few items you have in your bags. Leave Cancel when undercut on.
- [ ] Formulas: `crafting` works in Try (craft cost); an old formula using `cost` still works but `cost` is
      not listed. The New button on the Operations tab fits "New Crafting".
- [ ] Craft Trade has a **Post** tab after Auctions. **Post Scan**: each bag item with a Posting operation
      gets a line; "looking up" turns into Post (green) or Skip (grey) with the reason in What.
- [ ] Check a Post line: price = cheapest other auction minus Undercut by, never under Lowest or over
      Highest; Qty = Most to have posted minus what you already have up, minus Keep in bags.
- [ ] An item nobody else sells posts at Normal price (or Highest if you chose that).
- [ ] Click **Post** (bottom right): it posts the top line and goes on to the next. Say if Blizzard blocks it
      (then a confirm box comes up for each one: tell me how that feels). Check the auctions in Blizzard's tab:
      right duration, price, stack/qty.
- [ ] **Skip** jumps over a line. **Stop** during a scan stops it.
- [ ] Get undercut on something (or post one high), then **Cancel Scan**: it is listed as Cancel. Click Cancel:
      it is taken back (and Blizzard's cancel fee, if any).
- [ ] Send me the /cmp debug log if a line says "no answer from the auction house".
- [ ] Auctions tab: a sold auction reads "Sold: <item>" with Sold: in green, the money in the buyout
      column, and the time until the mail comes (like "20m") on the right, as in Blizzard's window.

## Skins, server rules, sale rate (0.37.0)
- [ ] Login: still "prices loaded for EU Normal - Alliance" (nothing moved on a Normal server).
- [ ] `/cmp realm`: "Server number 1, type from rules: Normal" and "Known server EU-1 = Normal".
      On another server type later: it should name it (PvP, Roleplay, ...), and tell me its number.
- [ ] Settings > General > **Skin**: pick Dark, /reload. Lists get blue highlights and windows a darker
      background. Pick Blizzard and /reload to go back.
- [ ] Sale rate: after 2+ of your auctions of one item have sold or expired (and you opened the mail),
      its tooltip says "Sale rate (3 of your 4 auctions sold) 75%".

## Accounting extras (0.36.0)
- [ ] `/cmp` > **Inventory** tab: your items in bags, bank, mail and auctions with value. Open the bank and
      mailbox once first. The character button switches between all characters and one; the search box filters.
- [ ] **Gold** tab: one bar per day (only today until more days pass). Hover a bar for the date and gold.
- [ ] Ledger > **Other**: repair at a vendor (a "Repairs" line), send a mail ("Postage"), sell on the AH
      ("AH cut" from the sale mail), let an auction expire ("Expired", deposit estimate), trade gold ("Trade").
- [ ] Ledger > **Profit**: Avg Buy, Avg Sell and Resale per item.
- [ ] Craft cooldowns (when you have one, e.g. a transmute): open the profession, then the Overview lists it
      with the time left; at login a chat line says which are ready.

## Destroy list, bank moves, one-key macro, tooltip (0.35.0)
- [ ] Tooltip on green/blue gear: "Disenchants into:" with each material, amount and chance. The
      Disenchant value line shows on items that bind when equipped, and on everything for an enchanter.
- [ ] `/cmp destroy`: lists your uncommon and rare gear, best value first. Disenchant (n) disenchants the
      top item, one per click; the list updates after each. Right-click a row to ignore an item.
      It closes when combat starts. Send me the log if a click does nothing.
- [ ] Bank: a **Bank Moves** button on the bank window (tell me if it sits in a bad spot). Give a group a
      Warehousing operation (Keep in bags 5): To Bank leaves 5 in your bags. Take to bags 12: To Bags
      brings it back up to 12. "A whole group" moves everything in that group.
- [ ] `/cmp macro` makes the "CueTheCashier" macro; bind it to a key. With the Post tab after a Post Scan,
      each press posts the next line (a second press accepts the confirm box if Blizzard asks).
      On Vendor/Snipe/Shopping: select an item, press = Buy, press again = Accept. With /cmp destroy open:
      press = disenchant the top item.
- [ ] 0.35.1: Settings > Auction house > **One-key scroll wheel**: pick Ctrl (or Alt/Shift). Hold it and scroll:
      each scroll does the next step, like the macro. Off gives the wheel back. Survives /reload.
- [ ] Operations > Posting > Duration offers 2 / 8 / 24 hours. An operation saved with the old 12/24/48
      shows 2/8/24 (same game choice as before). Tell me which duration the 20% deposit was for.

## Fees, Group Scan, saved searches, filters (0.34.0)
- [ ] Open a faction auction house with `/cmp debug` on: the log says "Auction house: faction (cut 5%)".
      At Booty Bay, Gadgetzan or Everlook it should say "neutral (cut 15%)". Tell me what the real neutral
      cut and deposit are if you post there.
- [ ] `/cmp sources <item>`: Auction house cut = 5% of market value, Auction deposit = 20% of vendor sell price.
      A custom price like `cut + deposit` works too.
- [ ] Profession window tooltip says "After the 5% auction cut" (15% after you used a neutral one).
- [ ] Shopping tab > **Group Scan**: give a group a Shopping operation (max price, Buy up to). Only items
      on sale at or under the max price stay in the list; Need = Buy up to minus what you have (empty = no limit).
      Buying works like Search.
- [ ] Buy tab: type 10 and 20 in the **Level** boxes and search: only items for levels 10-20.
- [ ] Buy tab: Filter > Max % of value > 80%: only results at or under 80% of their market value
      (items you never scanned are hidden too). "No results found. N were over 80%..." when all are hidden.
- [ ] Buy tab: **Saved** > Recent lists your searches; click one to run it again with its filters.
      **Save this search...** asks for a name; the saved one comes back after /reload. Delete removes it.

## Per-server profiles (0.33.0)
- [ ] Settings > Profile now shows your server's name ("EU Normal - Alliance"), with everything you had.
      Every character on that server shares it unless it picks another. A character on another server
      (or the other faction) starts with an empty profile of its own; Copy from brings yours over.
- [ ] Operations > Mailing: **This character** next to Send to character fills in the name of the
      character you are on.

## Mailbox buttons (0.32.0, changed in 0.32.1)
- [ ] 0.32.2: ONE button, top right (0.32.1 drew two on top of each other). Inbox tab: **Open Mail (n)**. Send Mail tab: **Send Mail (n)**. Switching
      tabs swaps them. Left-click Open Mail: expired, cancelled and bought auction items. Right-click: money
      from sales only. The number goes down as mails are opened (and is right a second after it finishes).
- [ ] At any mailbox two buttons at the top right: **Open All (n)** and **Send Mail (n)**. Send Mail is greyed
      out when nothing goes; hover says why. Tell me if they cover something.
- [ ] Open All: click takes money and items from every mail (not cash on delivery, not Blizzard mail).
      Right-click (or Shift-click): menu All / Sales / Auction buys / Expired / Cancelled with counts.
      Stops when bags are full. The ledger still records sales and buys (check the Ledger tab).
- [ ] `/cmp mail` writes your Mailing operations, their groups and what would be sent to the log.

## Profiles and Mailing (new in 0.31.0)
- [ ] After updating, everything you had (groups, operations, custom prices, tooltip lines, Snipe %) is still
      there: it moved into the profile "Default".
- [ ] Settings tab, top: Profile [Default (change)]. Type a name, **New Profile**: this character now uses an
      empty profile (no groups or operations). The profile button menu: Use profile, Copy from, Reset, Delete.
- [ ] Log in on another character: it still uses Default. Pick the new profile there too: both share it.
- [ ] Copy from Default into the new profile: the groups and operations come back. Delete it: back to Default.
- [ ] Mailing: make a Mailing operation (Send to character = your alt's first name), put it on a group with
      items in your bags. At a mailbox a **Send Mail (n)** button shows (top right of the mail window; tell
      me if it covers something). Hover: what goes to whom. Click: one mail per 12 stacks, sent one after
      the other. Keep in bags and Send at most are respected (whole stacks only).
- [ ] A wrong name: "A mail could not be sent" and it stops.

## Sold sum and selling to vendors (new in 0.30.0, button fixed in 0.30.1)
- [ ] 0.30.2: a plain click sells only what you bought to vendor; Shift-click also sells the Vendoring
      operation items. The hover lists the two parts separately.
- [ ] 0.30.1: at a vendor the button now shows whenever the to-vendor list has something (greyed out when
      none of it is in your bags). `/cmp tovendor` writes the list and what it would sell to the log;
      `/cmp tovendor add <shift-click item> 5` adds 5 by hand; `/cmp tovendor clear` empties it.
- [ ] Auctions tab: left of Cancel Auction, "Sold: <money>" = the sum of the green Sold rows. Compare with
      what arrives in the mail (is the 5% cut already taken off?).
- [ ] Buy something on the Vendor tab (or Vendor Snipe). /reload is fine. Go to any vendor: a
      **Sell to Vendor (n)** button at the top of the merchant window (tell me if it covers something).
      Hover: what it will sell and why, the total, and how many are still in the mail or bank.
- [ ] Have some of the same item of your own in your bags: the button sells only the bought ones. Whole
      stacks only; if only part of a stack should go, it says to split it by hand.
- [ ] Click: sells up to 12 stacks, then prints what it got. The vendor's Buyback tab can undo it.
- [ ] Selling them by hand at a vendor counts the list down too. Posting them on the AH instead shrinks it.
- [ ] Vendoring operation: give a group a Vendoring operation (Sell to vendors on). Items of that group in
      your bags worth less on the AH than "When auction value is under" are listed too, keeping "Keep in
      bags". Items never seen on the AH are never sold this way.

## Fixes in 0.29.1
- [ ] Give a group (or the Base Group) a Crafting operation with Most to craft at once 5 (or 20). Craft List >
      All profitable: each item in that group is queued 5 (20) times, not once. Only items earning at least
      Lowest profit each are listed.
- [ ] Set Keep in stock 3 in that operation: the list queues only what is missing (bags, bank, mail, alts and
      your auctions), at most Most to craft at once. Craft List > Restock items does the same.
- [ ] Items without a Crafting operation still work as before (profitable ones, once each).
- [ ] Auctions tab: sold auctions show the money again (with Sold: and the time). With /cmp debug on, the log
      has a "Sold auction ..." line per sold auction: send me one so I can check the numbers.
- [ ] /cmp debug during a full scan no longer floods the log with REPLICATE_ITEM_LIST_UPDATE.

## Auctioning (CueTheCashier_Auctioning)

- [ ] Open the auction house: the **Craft Trade** button sits next to the X; `/cmp status` shows the module loaded.
- [ ] Craft Trade: every tab (Buy, Sell, Auctions, Vendor, Snipe, Disenchant, Shopping) opens without errors.
- [ ] **Full Scan** finishes and prints how many items were saved; tooltips update.
- [ ] Buy tab: search an item, open it, buy one cheap single item (confirm box, then bought).
- [ ] Buy a small stack (one confirm box, bought; or a second box if the price moved).
- [ ] Sell tab: post one item; it shows on the Auctions tab; cancel it.
- [ ] Vendor and Snipe tabs: Search/Snipe run and can be stopped.
- [ ] **Auction House** button switches back to Blizzard's window; closing the AH stops any search.

## Accounting (CueTheCashier_Accounting)

- [ ] A buy made in Craft Trade shows on the Ledger tab's Bought view at once.
- [ ] A buy made in Blizzard's window shows after you open the mailbox (once, not twice).
- [ ] A sale shows on Sold after the "Auction successful" mail is opened.
- [ ] Sell something to a vendor and buy something from one: both show.
- [ ] Profit view: today / 7 days / all time switch. Right-click a Bought line asks, then deletes it.

## Destroying (CueTheCashier_Destroying)

- [ ] Disenchant a green item: with `/cmp debug` on, the log says "Disenchant recorded".
- [ ] `/cmp dis` lists what you got next to what the table expects.
- [ ] Do 10+ disenchants of the same kind and compare: note anything "not expected".

## History (CueTheCashier_History)

- [ ] After two scans on different days, `/cmp price <item>` shows a 7-day average.
- [ ] Restart the game: the averages are still there.

## Crafting (CueTheCashier_Crafting)

Start with `/cmp debug` on, and have a full scan from today, so most reagents have prices.

Finding professions
- [ ] `/cmp prof`: the log lists every profession you have, each with skill line, level and spells
      (Skinning should show Tanning 1278068, Fishing Bait and Tackle 1278067). Copy it to me.
- [ ] Learn or drop a profession (or train a level): `/cmp prof` again shows the change.

Reading recipes (do this once per profession, including Tanning, Gardening, Smelting and
Bait and Tackle, opened from your spellbook)
- [ ] Open the window: the log says "Recipes read: <name> (<skill line>), N recipes, M known".
- [ ] The log also has one "Recipe info example" and "Recipe schematic example" per profession
      per session. Copy them to me: they show what Forever really returns.
- [ ] `/cmp prof` now says "Recipe window: <spell> (seen opening it)" and "M known of N" for it.
- [ ] Learn a new recipe from a trainer or a recipe item: it gets a profit in the list without /reload.
- [ ] Shift-click someone's profession link (or open the guild's list): prices show, but `/cmp prof`
      does not count those recipes as yours.

Profit in Blizzard's window
- [ ] Recipe list: recipes with prices show the profit at the right of the row, the whole number green
      for a profit, red for a loss, white for none.
      Long recipe names don't run into it. Orange, yellow and green recipes (skill-up arrow) show it too.
- [ ] Scroll and filter the list: the numbers stay on the right recipes.
- [ ] Select a recipe: Craft cost / Sells for / Profit show under the reagents, in Blizzard's font.
      If they overlap something, try `/cmp prof move 0 -20` (x y) and tell me what looks right.
- [ ] Hover those lines: every reagent with its price and "(auction)", "(vendor)" or "(craft)".
- [ ] Check one by hand: e.g. a recipe with thread or vials uses the vendor price when it is cheaper
      than the auction house.
- [ ] A recipe whose reagent you can make yourself (e.g. a bar or a cured hide) shows "(craft)"
      when making it is cheaper.
- [ ] An enchant shows a craft cost and "no auction price", and no number in the list.
- [ ] A recipe with a reagent nobody has scanned shows "(some prices missing)" and "?" profit.
- [ ] Do a scan (or Test Scan) with the window open: the numbers update.

Craft list
- [ ] The **Craft List** button sits left of Create All. If you can't see it, `/cmp prof` writes where it
      is to the log; `/cmp prof button top` moves it to the top right, `/cmp prof button x y` nudges it,
      `/cmp prof button reset` puts it back. `/cmp prof list all` opens the list without the button.
- [ ] Click it: a menu offers "All profitable recipes", "Only <profession>", "Restock items" and "Show the current list".
- [ ] "Only <profession>" lists only that profession's profitable recipes; "All" lists every profession's.
- [ ] The **Crafting List** window opens docked to the right of the profession window and closes with it.
      If you close it by hand it stays closed until the next time you open a profession.
- [ ] Each craft shows a green profit. Left-click a craft: one more. Right-click: one less (0 removes it).
      There are no + and - buttons any more.
- [ ] Crafts are grouped under gold profession titles (open profession first) with the group's profit (0.20.0).
- [ ] Click the title of the open profession: crafts the first recipe of that group you have reagents for.
- [ ] Click another profession's title: exactly that profession's window opens (Cooking opens Cooking,
      Fishing opens Fishing, Skinning opens Skinning; 0.20.0 opened the wrong ones). Click its title again
      to craft; clicking twice never closes the window.
- [ ] `/cmp prof` log: "opened by spell" lines only name the profession's own spells, never a recipe.
- [ ] Manual add (0.22.0): select any recipe you know, also one with a loss. On the Keep in stock line an
      **Add to list** button: click adds 1, Shift-click 5, right-click takes 1 off (Shift: 5). The button
      then reads "On list: N +", and the Crafting List shows it under its profession.
- [ ] At the bottom: total profit and how many reagents you still have to get. **Shopping List** opens the
      second window.
- [ ] A reagent that is cheaper to craft (e.g. a cured hide or a bar) shows as "for reagents" at the top
      of the crafts, and its own reagents are on the Shopping List.
- [ ] With materials in your bags, **Craft** crafts the top recipe the open window can make. Tell me if
      Blizzard blocks it ("Interface action failed") or nothing happens.
- [ ] After a craft finishes, its count goes down by one; the reagent counts follow your bags.
- [ ] The X closes the Crafting List; it is back the next time you open a profession. `/cmp prof list` opens it
      with the same list (also after /reload).

Shopping List (0.19.0)
- [ ] `/cmp prof shop` (or the Shopping List button) opens it. Sections: **Auction House**, **Vendor**,
      **No price yet**, **Mailbox**, **Bank**, **Alts**. Each section only shows when it has something.
- [ ] Auction House and Vendor rows show how many to buy and the cost; "To buy" at the bottom adds up.
- [ ] Hover a row: the item tooltip, plus how many and what to do.
- [ ] Buy Light Leather (or any reagent) on the AH through the Shopping tab: right after the buy it moves
      from Auction House to **Mailbox**. (Buys in Blizzard's own AH window only show once you open the mailbox.)
- [ ] Opens by itself at the auction house, a merchant, the mailbox or the bank when it has something for
      that place, and stays open when you leave. `/cmp prof shop auto` turns that off and on.
- [ ] Ways to open it: right-click the minimap button, Craft List button > **Shopping List**, the
      Shopping List button on the Crafting List, or `/cmp prof shop`. The X closes it.
- [ ] One press of Escape closes everything together, with no "blocked" warning (0.19.4; also with the
      debug log or the ledger open, which close on the same press): at the auction house, Craft Trade, the
      auction house and the Shopping List all close at once; at the mailbox, bank or a merchant the
      Blizzard window and the Shopping List close together.
- [ ] Escape on the profession window closes it and the Crafting List with it, with no "blocked" warning
      (0.19.3 gave SpellStopCasting / SpellStopTargeting blocked).
      `/cmp blocked` then says nothing was blocked.
- [ ] Mailbox open: click a Mailbox row, the mail with that item is taken. Bank open: click a Bank row,
      a stack moves to your bags.
- [ ] Vendor map pins (0.21.0): open a few merchants (general goods, trade suppliers). `/cmp prof vendors`
      lists them in the log with zone and position.
- [ ] Away from merchants, click a Vendor row (e.g. thread or wood): Blizzard's map pin is set on the
      nearest vendor you've seen selling it, and chat says who and where. Right-click always pins.
- [ ] Hover a Vendor row: "Nearest vendor" shows name and zone, or "none seen yet".
- [ ] An item no visited vendor sells says "No vendor selling ... is known yet".
- [ ] At a merchant that sells it, left-click still buys it.
- [ ] Alts rows say which character has it ("Log in on Altname and mail it").

Where materials are (needs a second character on the same server and faction)
- [ ] On the alt, open the bank and the mailbox once, then log back to your crafter: the alt's items
      show under Alts on the Shopping List and are not counted as needed to buy.
- [ ] Mail an item to yourself: once you open the mailbox it shows under Mailbox.
- [ ] A character on another server type or faction is not counted.

Restock
- [ ] Select a recipe: under Craft cost / Sells for / Profit are **Keep in stock** and **Min profit**.
      Enchants (no item) don't show them.
- [ ] Type 5 in Keep in stock (Enter), set Min profit, pick another recipe and come back: the values stayed.
- [ ] Craft List > **Restock items**: lists enough crafts to reach 5, counting all your characters' bags,
      bank and mail. Items you have up for auction are not counted yet.
- [ ] Set Min profit above the recipe's profit: Restock skips it; `/cmp prof restock` says why.
- [ ] Clear Keep in stock (empty or 0): the rule is gone from `/cmp prof restock`.

Shopping (make a Craft List first, with some reagents missing)
- [ ] Auction house > Craft Trade > **Shopping** tab, **Search**: it lists only the reagents the craft list
      marks "auction", with Need (the missing amount), List Price and Max Price (120% of list price).
- [ ] Each row fills in Lowest Buyout, Under Max and Available ("loading" while it looks them up).
- [ ] Click a row: Quantity starts at what you still need (or what your gold pays for). Buy asks first,
      showing your max price and how much under it you pay. Accept: the items arrive.
- [ ] After buying, Need goes down (or the row goes away) without searching again.
- [ ] A reagent with nothing under the max says so and keeps its row.
- [ ] `/cmp prof max 150` raises the max to 150%; Search again shows the new Max Price.
- [ ] With the auction house open, click an Auction House row on the Shopping List: Craft Trade switches to
      the Shopping tab, looks the item up and the buy box pops up for the missing amount. Cancel works.
- [ ] Without the auction house open, the same click says to open it. With a merchant open, clicking a
      vendor reagent asks to buy just that one.
- [ ] Merchant: open a trade supplier that sells a reagent the list marks "vendor" (thread, vials,
      salt...). A **Buy Reagents (N)** button shows at the top right of the merchant window; hover lists
      what and the cost. Click: a box asks; Accept buys exactly the missing amount.
- [ ] Items sold in bundles (e.g. 5 vials for one price) are bought as whole bundles.
- [ ] A merchant with nothing from the list shows no button. `/cmp prof buy` does the same as the button.

Price sources and tooltips
- [ ] Hover an item you can craft (in bags or in the window): the tooltip has a "Craft cost" line.
- [ ] `/cmp sources <that item>` shows craft.cost, craft.value and craft.profit.
- [ ] `/cmp prof top`: the log lists your most profitable known recipes with each reagent's source.

Vendors
- [ ] Visit a trade supplier: with debug on, any reagent whose price differs from the table is
      logged ("Vendor price check"), and `/cmp vendor <item>` gives a buy price for each reagent sold there.

Other characters
- [ ] Log in on a second character with other professions, open their windows, then go back:
      `craft.cost` uses recipes from both characters (crafting a reagent on one for the other).

# Known bugs

Found in game, to look at later (a tester decides when).

- BUILT in 0.71.0, needs testing (bug 20 Dec): Viridian Dye was crafted and posted at a loss every
  time (posting floor didn't know the craft cost; reagents priced at the cheapest few). Test: see
  "Craft cost floor and "only craft what posts" (0.71.0)".

- BUILT in 0.70.0, needs testing (bug 20 Dec): the Ledger's "Profit today" didn't match the gold you
  lost (it mixed all characters, counted sale mails as profit, left out costs and gold between your own
  characters). Now every gold change is a Transactions line with a running balance, and Profit is
  Income minus Expenses per item. Test: see "New Ledger: Transactions, Reagents, Crafts, Profit (0.70.0)".

- BUILT in 0.69.0, needs testing (wish): one record per item; the vendor decisions are made in one
  place (to_vendor field). Must behave exactly like 0.68.0. Test: see "One item record, vendor fields
  (0.69.0)".
- BUILT in 0.68.0, tested in game 20 Dec (wish): unsold greens and blues to the enchanter at "Vendor it".
  Test: see "Disenchant instead of vendor (0.68.0)".
- BUILT in 0.68.0, tested in game 20 Dec (wish): every Task List row counts down (given once, one done, gone at
  0). Test: see "Task List rows count down (0.68.0)".
- BUILT in 0.68.0, tested in game 20 Dec (19 Dec, bug): crafted vendor flips (Linen Bag) were posted and lost
  copper. Test: see "Vendor flip crafts (0.68.0)".
- BUILT in 0.66.0, tested in game 18 Dec (17 Dec, bug): a list made on the bank character got mixed up when Queue
  was pressed on a crafter (rebuilt, rows twice, finished crafts sent to the crafter). Queue now updates
  in place; "Start over" in Queue's right-click menu is the old rebuild; "Send finished crafts to"
  setting. Test: see "Queue updates in place ... (0.66.0)" steps 1-6.
- BUILT in 0.66.0, tested in game 18 Dec (17 Dec, wish): Buy Reagents faster (no wait after items arrive, +50 ms
  per busy, -10 ms per clean buy, max 500 ms; the 0.64.0 saved pace is cleared once) with a turning wheel
  and "Buying 3 of 12" on the button. Test: step 7 of the same list.
- BUILT in 0.66.0, tested in game 18 Dec (17 Dec, bug): the craft timer vanished mid-batch on "a to sell, b for Y"
  rows. The timer is now the core's shared countdown; a refused click no longer replaces the batch, a
  stopped cast is re-checked for about a second, and the stop reason is always in `/cmp log`. Test: step 8.
- BUILT in 0.67.0, needs testing (bug): Queue sometimes queued more crafts than the auction house had
  reagents for (Cured Light Hide). Found: an "All" answer held forever, so later Queues never asked.
  Now it holds only for that count; reagents without scan data are named in chat; `/cmp log` has a
  "Supply check" line per recipe. Test: see "Supply check (0.67.0)".
- BUILT in 0.67.0, needs testing (bug, 18 Dec): a "20 to sell, 20 for other crafts" row vanished after
  20 crafts. Test: see "Split craft rows (0.67.0)".
- BUILT in 0.67.0, needs testing (wish): craft from the mailbox. Test: see "Craft from the mailbox (0.67.0)".
- BUILT in 0.67.0, needs testing (bug): a full scan with no answer blocked Full Scan for 15 minutes.
  Test: see "Full scan timeouts (0.67.0)".
- BUILT in 0.65.0, needs testing (16 Dec, bug): minimap "Received today" was a little short of the gold
  gained from the mailbox (the deposit back in sale mails and other gold mails were not counted). Now
  deposits are recorded when posting and when they come back, other gold mails count as "Mail gold",
  and Received today = sales + all Other income. Test: see "Task List order and Ledger gold (0.65.0)"
  steps 4-7.
- BUILT in 0.65.0, needs testing (15 Dec, wish): Task List order: open profession's crafts, other crafts
  this character can do, everything else, finished crafts to mail at the very bottom. Test: steps 1-3
  of the same list.
- REPLACED in 0.66.0 (15 Dec, wish): Buy Reagents pause measured instead of stepped (0.64.0). It made
  buying about twice as slow; 0.66.0 goes at once after items arrive (see above).
- BUILT in 0.64.0, needs testing (15 Dec, wish): disenchant values price each material at the lower of
  its latest lowest buyout and its 7-day average. Test: scan a material whose price fell (a Large
  Brilliant Shard below its average), hover a disenchantable item: the Disenchant value uses the lower
  price; the Disenchant tab no longer lists gear that costs more than that value.
- BUILT in 0.64.0, needs testing (15 Dec, wish): disenchant values skip results under 5% chance (Settings >
  Auction house, "Disenchant: skip results under %"). Test: hover a level 56-65 blue item: the value is
  about one Large Brilliant Shard, not raised by the Nexus Crystal; set the option to 0: the value rises.

- FIXED in 0.63.0, tested in game 15 Dec (14 Dec, bug): the Disenchant tab suggested a wand that couldn't be
  disenchanted. Now checks Enchanting skill against the item level (classic table, a guess for Forever)
  and remembers items the game refuses ("cannot be disenchanted" or "skill too low"). Test: try to
  disenchant the item once; with `/cmp debug` the log says "Disenchant: item N can't be disenchanted"
  (or "Enchanting X is too low"); search the Disenchant tab again: the item is gone. `/cmp dis reset`
  brings it back.
- FIXED in 0.63.0, tested in game 15 Dec (14 Dec, bug): Buy Reagents had to be clicked several times ("object
  is busy"). Purchases now go one at a time and a busy one is tried again with a slightly longer pause.
  Test: need 40+ of a vendor reagent, click Buy Reagents once: everything arrives with one click. With
  `/cmp debug` the log shows "Merchant: N of N purchases done, X busy answers, gap Y s".
- FIXED in 0.58.0, needs testing (10 Dec, bug): mail fill put whole stacks in (20 Light Leather for 1, 40
  Linen Cloth for 30) with "The item was not found" errors. Likely cause: the split part reaches the
  cursor a moment later, so placing it at once failed and later clicks mixed up stacks. Splits now wait
  for the cursor and go one at a time; over-filled attachments are taken out again.
- BUILT in 0.58.0, needs testing (9 Dec, wishes): Ctrl+click buy above max price; Most to craft at once
  0 = never craft; block a craft (Ctrl+right-click, /cmp prof block, Control Center); What to craft
  leaves out items that mostly expire (a crafted ammo kept being suggested though it didn't sell).
- BUILT in 0.58.0, needs testing (9 Dec, bugs): no supply question for shared tasks; every Cooking
  character named in the block title; Copper Ore mailed back and forth (craft first used another
  character's recipe).
- FIXED in 0.57.0, tested in game 8 Dec (8 Dec, bug): shared task asked to mail 15 Bolt of Linen after Linen
  Cloth was mailed (task listed the in-between reagent, not its reagents); 20 Coarse Thread mailed where 9
  were asked (cause not confirmed; fill now splits into a free slot and checks the mail).
- FIXED in 0.56.0, tested in game 8 Dec (7 Dec, bug): alt crafts in 0.55.0: the task vanished after the
  first mail even when not all reagents went (full bags), and the crafter's Task List was empty. Cause:
  the first mail handed over every craft, the queue was per character with a one-time hand-off at
  login that only our own filled-in mail triggered. Fix: shared account-wide tasks with stages, every
  mail to the crafter counted, the same list on every character, made items back to who queued it.
- BUILT in 0.49.0, needs testing (1 Dec, bug): an equipped bag (Light Leather Reagent Bag in the reagent bag slot) counted as stock, so "craft 5" queued 4. The game's item count includes worn items and equipped bags; all stock counts now go through CM.ItemCount (Core.lua), which takes those off. Test: equip the bag as reagent bag, restock/queue 5, expect 5; one in your bags still counts.
- BUILT in 0.49.0, needs testing (1 Dec, bug): Vendor search (any deal tab), buying an auction you can't afford says
  "Not bought: that auction is no longer a good price." Cause: DealPage.lua Buy checks price and GetMoney() in
  one condition. Fix: separate message "Not bought: you don't have enough gold (costs X, you have Y)."; the
  stack (commodity) path returns silently when cost > GetMoney(), give it the same message.
- LATER BUILD (28 Nov, Monday or Tuesday): our own dotted route line to the vendor map pin (feature).
  The dotted lines in a tester's 28 Nov screenshot came from another addon of a tester's, not CMP.
- BUILT in 0.47.0, needs testing (27 Nov, 0.46.x): Overview tab "Full scan ready" timer doesn't count down; it keeps showing
  the time from when the window opened. It needs to update while the tab is shown.
- BUILT in 0.47.0, needs testing (27 Nov, Task List): 1) sort the normal queued craft rows (not only Profession crafts) by profession, so going top to
  bottom opens each profession window once (fewer two-click opens); 2) move the Profession crafts section to the
  bottom of the Task List; 3) crafts that another queued recipe needs (reagents you craft yourself) get their own
  "craft first" step, listed above the recipe that uses them in the same profession block, with the amount needed.
- BUILT in 0.47.0, needs testing (27 Nov, feature): Crafter inherits. When the Crafting operation that applies to an item has
  no Crafter, use the Crafter of the nearest parent group's Crafting operation (then the Base Group's).
  a tester's case: a general Crafting operation on a parent group, a sub-group "Leatherworking" whose operation
  names the leatherworker. (Operations themselves have no parents; the group tree gives the order.)
- BUILT in 0.47.0, needs testing (27 Nov): Ledger "Today" line shows profit = received (spent 88s 88c, received 1g 52s 52c,
  profit 1g 52s 52c). Profit must be received minus spent (here 63s 64c).
- BUILT in 0.47.0, needs testing (28 Nov, feature): craft finished alert. Settings: a sound picked from a list (with a
  preview button, and Off) and a visual alert (native raid-warning style text), each can be turned off on
  its own. Fires when the craft run you started (the whole batch) finishes, not per unit (reading to confirm
  with a tester).
- BUILT in 0.47.0, needs testing (27 Nov, 0.46.0): empty Task List message reads "Not to do. Queue..." (probably cut off in
  the narrow window); shorten it to fit one line.

- LESSON (25 Nov, 0.40/0.41 rename): a tester's settings, groups, operations and ledger were lost; prices came back
      only from a new scan, history survived. Rules for any future rename or data move: it must be automatic
      (no file steps for the player), and a new empty database must never win over old data. Before shipping,
      test it with a copy of real saved files in every order (old files only, new empty file present, both).
      The in-addon move (CM.AdoptOldSaved) still has the flaw that it won't replace a non-empty fresh DB.
- NEEDS TESTING (a tester has one character, 25 Nov): sending mail to a two-part name. "This character" fills in
  the full name ("Mainchar Lastname"); check that Send Mail reaches that character, and whether a
  first name alone also works.

- Probably fixed by the Escape taint fix in 0.19.6 (25 Nov): Shift-click search from a profession
  left the AH item unclickable and X not closing the AH (0.16.0).
- Fixed in 0.17.1, check: recipes with a skill-up arrow (orange, yellow, green) showed no profit in the
  recipe list, only in the details (25 Nov, 0.17.0).
- Craft List button not visible on Forever's profession window (25 Nov, 0.16.0). 0.17.0 raises it above
  the window's art and adds `/cmp prof button top`; check whether that fixes it.

## Name and icons (new in 0.38.0)

- [ ] AddOns list (character select): the suite shows as "CueTheCashier: Maximum Profit" and "CueTheCashier - Accounting" etc., each with the cash register icon.
- [ ] Old saved data is still there: same price count at login, ledger and groups unchanged.
- [ ] Minimap button shows the round cash register icon inside the gold ring, not a question mark.
- [ ] `/cmp` opens the window; the portrait top left is the cash register and the title says CueTheCashier.
- [ ] `/cm` and `/cuethecashier` still work too.
- [ ] Chat lines start with "CueTheCashier:".
- [ ] `/cmp macro`: your old "CraftMarket" macro is renamed to "CueTheCashier" (not a second macro), and it still works with the scroll wheel.

## Crafting List counts what you have (fixed in 0.39.0)

- [ ] Open the Crafting List for a profession, craft everything on it, then open the list again: the items you just made
      are not queued again (bags, bank, mail, your auctions and alts all count).
- [ ] Item with a Crafting operation without Keep in stock: once you have one batch (Most to craft at once), it isn't queued.
- [ ] Sell or mail away the crafted items to someone else, open the list again: they are queued again.

## New folder names (0.40.0)

- [ ] Follow the README steps (delete old CraftMarket folders, rename the five WTF SavedVariables files).
      Log in: same price count as before, ledger, groups and settings all there.
- [ ] Leave an old CraftMarket folder in AddOns on purpose: a red chat line says to delete it.
- [ ] `/cmp status` lists the modules as CueTheCashier_Accounting etc.; modules still load (open the AH, mailbox, a profession).

## Out of the way of other addons (0.40.0)

- [ ] Merchant: Buy Reagents and Sell to Vendor buttons sit at the top right; if another addon (ElvUI, ...) has
      something there, they move just under the merchant window instead. With `/cmp debug` the log says "moved to spot 2".
- [ ] Mailbox and bank buttons: same.
- [ ] Profession window: the Craft List and Make Group buttons don't cover anything (MasterCraft, ElvUI skin).
- [ ] Crafting List: docks right of the profession window; if another addon docks there (e.g. MasterCraft), it docks on the left.
- [ ] `/cmp prof button top` (or x y) still overrides the Craft List button spot by hand.

## Clean names inside (0.41.0)

- [ ] Log in with your data from 0.39/0.40 (WTF files renamed as in the README): prices, ledger, groups, Crafting
      List and disenchant records are all there.
- [ ] Log out and back in: still there (now saved as CueTheCashierDB etc.; open a WTF file and the old
      CraftMarketDB name is gone).
- [ ] Your one-key macro still works with the scroll wheel; chat said "Updated N macro(s)" once.
- [ ] Group text exported from an older version still imports.

## Defaults, lists and craft queue (0.42.0)

Back up your SavedVariables folder first (this version adds Base operations to your profile).

Defaults and Base operations
- [ ] `/cmp` > Operations: every kind has an operation called "Base". Groups > Base Group > Operations shows "Base" for all six.
- [ ] Posting "Base": Undercut by is 0c. Crafting "Base": Lowest profit is `crafting * 30%`, Most to craft at once 1. Vendoring "Base": Sell to vendors is off.
- [ ] An operation you made before 0.42 keeps the values you typed; a field you never touched shows the new default.
- [ ] Delete one Base operation, `/reload`: it doesn't come back.
- [ ] Post Scan with a group that has no Posting operation: its bag items are listed with "Base". Items in no group at all are not listed.
- [ ] Set your Materials group's Posting to "None, not even the Base Group's": Post Scan leaves those items out.
- [ ] Craft List > All profitable: only recipes with profit of at least 30% of the craft cost are queued, one each.

Post Scan
- [ ] Log in fresh, open the AH, run Post Scan once: it lists everything a second scan would (compare the "N to post" of two scans in a row without posting).
- [ ] With `/cmp debug`, the log says "waiting for bag items" on the first scan, and lists items Blizzard says can't be sold (soulbound etc.).
- [ ] Commodity stacks still post as commodities (one price for the stack, "PostCommodity" in the log).

Debug clean-up
- [ ] No Test Scan button next to Full Scan, also with `/cmp debug` on.
- [ ] Full Scan with debug on: the debug log does not open. `/cmp log` opens it.

Crafting List and Shopping List
- [ ] Queue a few recipes, right-click one row a few times, left-click another: no rows change place.
- [ ] Drag the Crafting List somewhere, close and open the profession window (and another profession): it opens at the same spot next to the window. `/cmp prof dock` puts it back.
- [ ] Without a saved spot: with your profession tab bar showing, the list opens right of the tab bar, not over it.
      With `/cmp debug` the log says "Crafting List moved to spot 2" (or 3).
- [ ] Drag the Shopping List, close it, open it again: same spot.
- [ ] Shopping List shows names for all reagents (not "item 1234"). An unknown one turns into a name within a second.

Not enough on the auction house (needs a full scan made with 0.42.0)
- [ ] Shift-click Add to list a few times on a recipe whose reagent is scarce on the AH: a box asks "None / Only N / All M".
      None = back to what it was, Only N = N on the list, All = as asked (and no more asking for it until Clear).
- [ ] Craft List > All profitable with a scarce reagent: one box for all short recipes: "None of them / What's for sale / All".
- [ ] The numbers look right compared to what the Buy tab shows under your top price (rounded down to price steps of 10%, 20%, 35%, 50%, 100%, 200% over the cheapest).

Craft timer
- [ ] Create All (or our Craft button) for 5+ of something: the cast bar shows `00:03/00:15` style text at its right, counting up; the total is right after the first cast.
- [ ] Move to interrupt: the timer goes away. Finish the batch: it goes away.
- [ ] With another addon's cast bar (Blizzard's hidden), the text shows alone above the bottom middle of the screen as "Crafting 2/5 00:03/00:15".

Groups and bank
- [ ] Groups tab, a long item list: scroll down, click an item (or Add/Remove): the list stays where it was. Picking another group starts at the top.
- [ ] Bank: Bank Moves sits bottom right, right of Purchase and above the gold, not over the search box.

## Fixes after a tester's 0.42.0 test (0.42.1)

- [ ] Post Scan lists every sellable item in your bags (Earthroot, skinning knife...), grouped or not, with "Base".
      A group set to Posting "None, not even the Base Group's" keeps its items out. Soulbound items stay out.
- [ ] Drag the Crafting List, close the profession window, open it (and another profession), `/reload`: it opens at your spot.
      The log (`/cmp log`) says "Crafting List spot saved: x, y". `/cmp prof dock` puts it back next to the window.
- [ ] After `/cmp prof dock`: the list starts right of the profession tab buttons, not over them. With `/cmp debug`
      the log says "Crafting List docked N right of the profession window (... things on its right edge)".
- [ ] Groups: make Leatherworking > Armor and put an item in Armor. In Leatherworking's list that item is grey with
      "in Armor" on the right. In another sub-group's left list it shows "in Armor" too.
- [ ] Crafting List, Shopping List, `/cmp log`, `/cmp destroy` and the "how many to queue" box look like the auction
      house window: same border, title and background, list on a dark inset, striped rows. No portrait circle
      (if one shows with our icon, the content should start below it).
- [ ] Settings > Skin > Dark, `/reload`: those windows follow the skin too.

## Queue from groups (0.42.2)

- [ ] Crafting List: the third button says "Queue...". Right-click it: Shopping List opens.
- [ ] Click it: a window lists your groups (sub-groups indented) with tick boxes, and "Everything" on top.
- [ ] Tick Cooking only, Queue: the list holds only profitable Cooking recipes (whose result is in Cooking or its sub-groups).
- [ ] Tick Everything: the groups grey out; Queue queues every profitable recipe you know.
- [ ] Close and open the window: your ticks are still there (also after `/reload`).
- [ ] If a reagent is short on the AH, the "None of them / What's for sale / All" box follows.

## Send Mail arrow (0.42.3)

- [ ] Mailbox > Send Mail: no big Send Mail button; a small down arrow sits right of the To: box (left of Postage).
- [ ] Click it: Send by Mailing operations (n), then Alts, Recently mailed, Friends, Guild. Hover the first line: what goes to whom.
- [ ] Pick an alt: To: gets the full name (log that alt in once with 0.42.3 so its surname is known), the cursor moves to Subject.
- [ ] (0.54.0 fix) Log in on each alt once, then on another character open Send Mail > arrow > Alts: every alt shows first name and surname, and picking one puts the full name in To:. An alt not logged in since this version shows grey "(log in once)" and can't be picked.
- [ ] (0.54.0 fix) A Mailing operation with only a first name in "Send to character": Send by Mailing operations mails that alt's full name.
- [ ] Send a mail by hand to someone, open the menu again: they are first under Recently mailed.
- [ ] Send by Mailing operations sends like the old button did. The Inbox tab still shows Open Mail.

## Lists keep their place (0.42.4)

- [ ] Operations tab: scroll the list down, click an operation: the list stays put.
- [ ] Same in Prices (custom prices and sources), Ledger, Inventory, Groups (tree and both item lists).
- [ ] AH: Buy results, Auctions, Post, Shopping, Snipe and the item page keep their spot when they refresh.

