# Changelog

All notable changes to CueTheCashier: Maximum Profit. Newest first.
Versions below 1.0 are beta: saved data is kept between versions, but settings and commands can still change.

## 0.71.0

- **Crafts are never posted at a loss.** For items you crafted in the last 30 days, the Posting
  operation's lowest price is raised to what one cost you plus the AH cut and the deposit. When the
  cheapest auction is under that, the Post Scan says "cheapest X is under what your crafts cost" and
  follows your "When others are under lowest" choice (by default it doesn't post).
- **Only craft what would post.** The Craft List, Task List and restock ask the same posting decision
  the Post Scan uses, against the last scan's cheapest price. A craft that wouldn't go up is skipped
  ("wouldn't post: ..."); otherwise its profit is that real posting price after the cut and deposit
  minus what one costs, and it must still reach the Crafting operation's Lowest profit.
- **Reagents are priced at the scan's median** (with 3 or more auctions; else market value). The
  market value is only the average of the cheapest few, so buying a batch cost more than the estimate.
- **New price sources** for operations (with min(), max() and avg()): `craft.paid` (short `paid`):
  what one really cost you to craft, on average over your crafts of the last 30 days; `craft.cost.7d`
  and `craft.cost.30d`: craft cost with reagents at their 7-day / 30-day average median; and
  `auction.median.7d`, `auction.median.30d`. Example: `max(paid, crafting) * 120%`.
- The shopping list no longer pays more for a reagent than the crafts using it can afford (before,
  up to 120% of its price was always allowed, even when a craft had only 10% room).
- One posting decision for everyone (core PostPrice.lua): the Post Scan, the cancel check and the
  craft check can't disagree.
- Ledger > Profit: sales from before 0.70.0 say "Not tracked" instead of "Unknown".

## 0.70.0

- **A new Ledger, built like a bank statement.** The gold numbers didn't add up: "Profit today" counted
  auction sale mails as profit, mixed every character together and left out costs like the AH cut,
  deposits, repairs and gold mailed between your own characters. The Ledger now has five pages:
  - **Transactions**: every change in your gold is one line (when, which character, what it was, in,
    out) with a running balance that always ends at the gold you really have. Lines are labelled from
    what was going on: AH sale, AH buy, AH deposit, mail gold, postage, sold to or bought from a vendor,
    repairs, quest rewards, looted coins (one growing line), trades, flights, training. Gold mailed
    between your own characters is "Own gold" on both sides. Anything we can't tell is "Other gold", so
    nothing hides. Recording starts the first time each character logs in on 0.70.0 ("Opening balance").
  - **Reagents**: everything you bought (the old Bought page).
  - **Crafts**: what you crafted and what its reagents cost (hover for the reagents).
  - **Profit**: per item, how you got it (Crafted, Bought, Farmed, Mixed, Used up), how many sold,
    Expenses (what those units cost to make or buy), Income (what came in after the cut) and Profit.
    Items you used up with nothing to sell count as an expense.
  - **Sold**: every sale, as before.
  Each page shows today, 7 days or all time, for all characters or one (the new button by the summary).
  The old Other page is gone: Transactions shows every copper. Old lines are kept.
- Minimap tooltip: "Gold change today" for this character and for all characters, and "Earnings today"
  (Income minus Expenses). The Overview's Profit box shows earnings and the gold change too.
- Item tracking now remembers crafts (with the reagents used), which character did what, whether a cost
  is partly estimated, and how you got each item you sell.

## 0.69.0

- **One record per item, starting with the vendor fields.** Each item now has one record in the item
  tracker, and every "sell this to a vendor?" decision is made in one place. The record holds
  `to_vendor` (does the Sell to Vendor button sell it with a plain click; false by default), how many,
  why ("bought to vendor" or "vendor flip"), and which enchanter gets it when disenchanting pays more
  than a vendor. "Vendor it", "disenchant instead" and "vendor flip" are rules that plug into one core
  decider in a fixed order, and the Post Scan and the Sell to Vendor button only read its answer
  (before, four files each made part of the decision). Everything works as in 0.68.0.
- Your vendor list is copied onto the records once per character, the first time that character logs
  in. The old list is kept, never wiped.
- `/cmp holdings <item>` and `/cmp tovendor` show the item's record line.
- For addon makers: nothing in the public API changed (minor stays 27).

## 0.68.0

- **Unsold greens and blues go to your enchanter.** Only when CueTheCashier would say "Vendor it" (the
  units that expired so often that the lost deposits ate what the auction house earns over a vendor):
  for uncommon and rare armor and weapons it looks for an enchanter (you, or the character on this server
  with the highest Enchanting skill, if it is high enough for the item) and compares the disenchant value
  with the vendor price. Every material must have a price, and 30c postage counts when it has to be
  mailed. When disenchanting pays more, the Post Scan says "Disenchant on <name>: about X vs Y at a
  vendor", the Sell to Vendor button leaves those units alone, and the Task List gets "Mail: <you> to
  <enchanter>" (a click at the mailbox fills the mail) and, on the enchanter, a "Disenchant" row that
  opens the Destroy list with that item on top and counts down with every disenchant. Only the units
  that hit "Vendor it" go, never epics. New setting in Settings > Auction house: "Disenchant instead of
  vendor: win by %", default 0 (any gain counts).
- **Task List rows count down.** Every row (crafts, reagents to buy or farm, mailbox and bank, mail to
  your other characters, disenchants) is given its number once, goes down by one for each one done
  (a finished craft, an item that came in, an item mailed, a disenchant) and closes at 0. Bags changing
  or the list being worked out again no longer make a number jump; only changing the list itself
  (Queue, one more or less, a task added or taken off, Clear) gives the rows new numbers.
- **Vendor flip crafts.** A craft that a vendor pays about as much for as the auction house (Linen Bag,
  say) is no longer posted: the Post Scan marks it "Vendor flip: sell to vendor", with what the vendor
  pays and what the auction house would bring after the cut and deposit, and puts it on the vendor
  list, which the merchant window's Sell to Vendor button sells with a plain click. New setting in
  Settings > Crafting: "Vendor flip crafts: AH must beat vendor by %", default 30 (0 = only when the
  vendor pays more).

## 0.67.0

- **Craft from the mailbox.** With the mailbox open, a craft on the Task List whose reagents wait in the
  mail says "from mail". A click takes only what that craft still needs out of the inbox (mails with
  cash on delivery are skipped), so your bags hold less; the next click crafts (the game only starts a
  craft from a click). If the profession window is closed, the first click also opens it. Full bags or
  nothing useful in the mail: it crafts with what you have. Mail attachments only come out whole, so a
  stack of 20 comes out even if 1 is needed.
- One shared way to take items out of the mailbox, now used by the Task List's mail rows, "take from
  mail" rows, expired auctions and crafting at the mailbox, so they all behave the same way.
- **Supply check fix** (Queue could queue more crafts than the auction house had reagents for): an
  "All" answer to "not enough on the auction house" used to hold forever, so later Queue presses with
  more crafts never asked again. It now holds only for the number you said yes to, and is forgotten
  once the recipe leaves the list (old answers ask once more). Reagents with no scan data are named in
  chat, because they can't be checked. `/cmp log` has a "Supply check" line for every queued recipe:
  how many are queued, how many the auction house has reagents for, and whether it asked.
- **Split craft rows fix** ("40 x Rough Blasting Powder (20 to sell, 20 for other crafts)"): when the
  crafts to sell were a shared task, the first crafts counted for the task, so the row vanished after 20
  with 20 still to make. The ones for other crafts now always come first, as the row says.
- **Full scan timeouts.** A full scan the server never answers no longer blocks the next one for 15
  minutes: our timer is given back and Full Scan works again at once. Results that come after the 60
  second "no answer" note are still read while the auction house stays open (up to 5 minutes); the 15
  minutes then count from that press. A scan that did not finish (no answer, auction house closed, or a
  read error) shows a big red raid-warning style message with the raid warning sound, "Full scan did
  not finish: prices are NOT up to date", plus the same line in chat. After two unanswered scans in a
  row, chat says the server may still be holding back scans and when 15 minutes after the first try
  would be, but the button still works.
- **Long Task List rows fix**: a row with a long text (like "91 x Bolt of Linen Cloth (20 to sell, 71
  for Linen Bag, Linen Reagent Bag, ...)") wrapped onto several lines and ran over the rows around it.
  Every row in the Task List, Farm List and the other small list windows now stays on one line and ends
  in "..." when it doesn't fit; the tooltip shows the whole text. A craft used by more than two other
  crafts says "for N other crafts" on the row, and the tooltip names them.

## 0.66.0

- **Queue updates the Task List** instead of building it again. Rows keep their place, their stage and
  where their crafts go; only the counts change ("craft 1" can become "craft 2"). New rows go at the
  bottom. A row the Queue choice covers that is no longer worth making is taken off, but only if
  nothing happened to it yet (nothing mailed or made). A character never queues its own copy of a craft
  that another character already gave it as a shared task, so nothing is listed or bought twice. The
  chat line says how many rows are new, changed and taken off. Fixes a list made on one character
  getting mixed up when Queue was pressed on a crafter.
- **Start over** at the bottom of Queue's right-click menu is the old full rebuild.
- **Send finished crafts to** (Settings > Crafting, per server): the character finished crafts go to.
  "Who queued" works as before (the character that pressed Queue). Naming a character, say your bank
  or auction character, sends shared tasks' crafts there, and crafts a character makes in its own
  profession from the Task List get a "Mail: <crafter> to <them>" row too. Changing it moves every craft
  not mailed yet to the new character. Naming the crafter itself keeps its crafts there (no mail row).
- **Buy Reagents is faster.** After a purchase's items arrive, the next one goes at once. Each "object is
  busy" answer adds 50 ms to the pause, each clean purchase takes 10 ms off, up to 500 ms; the pause is
  kept per character. The 0.64.0 measured pause (which waited about as long again as the items took) is
  cleared once. How long items took and how often the merchant was busy are written to `/cmp log`.
- **Buy Reagents shows progress**: a turning wheel and "Buying 3 of 12" on the button ("Waiting..." for
  a moment after a busy answer), and one chat line with what was bought.
- **Craft timer** fixes: a craft click the game refuses mid-batch (another row on the Task List) no
  longer replaces the running batch; a new batch only counts once its first cast begins. A stopped cast
  is checked again for about a second before the timer gives up (the gap between two casts looked like
  a stop). The timer reads "3/12 00:45/03:00", and why it stopped is always in `/cmp log`.
- New in the core: a simple shared countdown (start N, one done, stop) that the craft timer and vendor
  buying use, and later mailing and posting can.

## 0.65.0

- **Task List order**: the crafts of the profession whose window is open now come first, then the
  other crafts this character can do, then everything else (Auction House, Vendor, farming, mailbox,
  bank, expired auctions, mail between your characters, crafts only other characters can do). Mailing
  finished crafts back to other characters is at the very bottom. Opening or closing a profession
  window redraws the list.
- **Ledger, "Received today"** on the minimap tooltip now matches the gold the game says you got from
  the mailbox. It was a little short because the deposit that comes back with every sale was left out.
  Received now counts every copper that came in: sales after the cut plus all income in Other.
- **Ledger, deposits**: the deposit is written down as spent when an auction goes up ("Deposit", the
  auction house's own number when it gives one, else our estimate), and the sale mail pays it back
  ("Deposit back"). An expired or cancelled auction no longer estimates its lost deposit, because it
  was already counted when posted; the line shows 0 and the sale numbers still count the deposit as
  lost. Auctions posted before 0.65.0 work as before on expiry, and on a sale the deposit paid then
  and paid back now are both written, so they cancel out.
- **Ledger, mail gold**: gold in other mails (from your characters, outbid refunds, NPCs) is income
  ("Mail gold"), and gold you mail is a cost. COD mails don't count.
- Profit is unchanged (sales minus purchases), and nothing already in the ledger is changed.
- API minor 27: message `CM_AUCTION_POSTED (entry)` when one of your auctions goes up.

## 0.64.0

- **Buy Reagents** at a merchant: the pause between purchases is now measured instead of guessed.
  Each purchase is timed from the click until its items arrive, and every "object is busy" answer is
  counted. Both go into an average kept for each character, where recent buys count more than old
  ones. After a purchase arrives, the next one waits that average time plus a small margin, and the
  margin grows while "busy" answers are common and shrinks when they stop. This replaces the 0.63.0
  pause that only grew or shrank in fixed steps. With debug on, `/cmp log` shows the average, the
  busy share and the wait after each run.
- **Disenchant values** now price each material at the lower of its latest seen lowest buyout and
  its 7-day average. Material prices often fall, and an older, higher average made gear look worth
  disenchanting when it wasn't. The Disenchant tab only suggests an item when it costs less than its
  disenchant value at these prices; the tooltip and the Destroy list use the same value.
- **Disenchant values** leave out results with a small chance: under 5% by default, changed in
  Settings > Auction house ("Disenchant: skip results under %", 0 counts everything). A 0.5% Nexus
  Crystal from a blue item takes about 200 disenchants to get, so its share made every such item look
  worth far more than one disenchant usually gives. Results at exactly the limit (the 5% shard from
  green items) still count.

## 0.63.0

- Fix: the **Disenchant** tab could suggest buying gear you can't disenchant (a wand was reported).
  Two causes are now handled. Your Enchanting skill must be high enough for the item's level (the
  classic skill table; a character without Enchanting is not checked, so you can still buy for an
  enchanter alt). And some items are flagged by the game as not disenchantable, which nothing in the
  item info shows: when the game refuses a disenchant, the item is remembered for the whole account
  and left out of the Disenchant tab, the Destroy list and the disenchant tooltip lines. If the
  refusal was "skill too low", the item comes back once your Enchanting is higher.
  `/cmp dis reset` forgets the remembered items.
- Fix: **Buy Reagents** at a merchant had to be clicked several times because the game answered
  "object is busy" and dropped some purchases. Purchases now go one at a time: each waits until it
  has arrived, and a "busy" answer tries the same purchase again with a slightly longer pause. The
  pause starts at nothing, grows in small steps only when the merchant is busy, and shrinks again
  after a run of smooth buys, so buying stays as fast as the server allows. The pause is remembered
  between sessions.
- Fix: the Task List's **Expired auctions** kept "mail coming" rows after the mail was taken, and
  Clear didn't remove them. Posts from before 0.62.0 (shown as "A character") are closed at login,
  since no mailbox can tell whose they are. At a mailbox, an auction that ended over 15 minutes ago
  with no expired mail there has sold (or its mail was taken) and leaves the list; a sale mail that
  comes later still counts it as sold.
- Task List: **Clear** also takes away the Expired auctions rows, and **Ctrl-click** takes one row
  off. The mail itself is not touched; items still in a mailbox show again when that character
  opens it.
- Fix: the **Ledger** could list one auction sale (or buy, or expired auction) twice. A mail has no
  id, so it was recognised by its contents, and some of them (like the buyer's name) can arrive a
  moment after the first read, so the same mail looked new. Now a mail is recognised by its item,
  money and expiry time, a value missing in one read matches any value, and equal mails are counted
  (two equal sales in the mailbox are two lines, never more). Taking or deleting a mail is noted, so
  an equal sale that comes later is still counted.
- Ledger: lines added twice before this version are taken out once, when the Ledger first loads
  (at a mailbox, merchant, the auction house or the main window), using the list of mails the
  ledger kept (the last 31 days). This includes doubles recorded within the same second. Two equal
  sales to two different buyers stay. Nothing is lost:
  the lines taken out are kept, and `/cmp ledger restore` puts them back.
- Fix: the Ledger read the wrong invoice value as the count of a sale or buy from mail, so a stack
  sold or bought through Blizzard's window could be recorded as 1.

## 0.62.0

- Task List: **Expired auctions**, per character. Items back in a character's mailbox ("in mail"),
  and auctions past their time whose mail hasn't been seen yet ("mail coming"). On the character
  itself at a mailbox, click a row to take every expired item out of the mail (other mail stays).
  Each post now remembers which character made it; older posts show as "A character".
- Fix: posting several items that don't stack (bags, gear) from the Post tab or the one-key wheel
  went on to the next item after the first one, and the rest could stay stuck until a relog. Now
  each one is posted on its own press, the row stays until all of them are up ("posted 1 of 3"), and
  no new post starts while the game still holds the last one.
- New shared library **LibBagStacks-1.0** (in `CueTheCashier/Libs`, loaded with LibStub, GPL-3). It
  finds stacks and free slots in bags and bank, picks the stacks that make an exact count, splits
  stacks safely (waits until the split part is on the cursor, then until the new stack is there),
  attaches and trims mails, and takes mail attachments one at a time. Other addons can use it too.
- Mail filling for other characters, the Task List's Bank and Mailbox rows, Bank Moves, the Mail
  button, posting, vendor selling, the Ledger, Holdings, the Destroy list and the Groups tab now all
  use it instead of their own copies, so a fix in one place fixes all of them.
- Bank Moves now waits for a split part before placing it (the same timing problem the mail filler
  had).
- The Task List's Mailbox row takes as many attachments as are needed, not just one.
- Shift-click (and Ctrl-click) on items for the Groups, Operations, Prices, Buy and Sell tabs goes
  through one shared hook; waiting until the auction house knows an item before searching is one
  shared helper for the Sell, Post, Deal and item pages.
- Fix: a Bank row in the Task List took a whole stack (15 Wool Cloth when 4 were needed). It now
  takes whole stacks only while they fit and splits off the rest into a free bag slot.

## 0.61.0

- Farm List: **Clear all** empties the whole list (also from the Control Center's Farming row, the top
  row of the Task List's Farming part, or `/cmp farm clear`). What isn't done goes back to the Task
  List, to buy. The button for finished items is now called **Remove done**, so the two aren't mixed up.
- Fix: clicking a "Mail: <you> to <crafter>" row did nothing when the reagents were still in your
  mailbox (what you buy on the auction house arrives there). At a mailbox the click now takes what is
  needed out of the inbox first, opens the Send Mail tab and fills the mail. With full bags it says so;
  when nothing could go in, chat says why.
- Fix: Mail rows also did nothing (no name, subject or items) for crafts the other character had
  queued on its own. Those now count as mail work too.

## 0.60.0

- **Farm List.** A second list for items you'd rather farm than buy, with a goal each: "Light Leather
  12 / 40" counts what all your characters have, and turns green when you reach it. Open it from the
  Control Center (Farming) or with `/cmp farm`. Add an item with Shift+click on a shopping row of the
  Task List (the goal is what you have plus what the list needs), or `/cmp farm add <item> [goal]`.
  Shift-click a row: goal +5, right-click: -5, Ctrl+right-click: take it off. The list is the same on
  every character. **Clear** empties it (what isn't done goes back to the Task List, to buy); **Clear
  done** removes only the finished items.
- A crafted item put on the Farm List adds what it is made of instead (Copper Bar adds the Copper Ore
  needed; Bronze Bar adds Copper Ore and Tin Ore; reagents a vendor sells are left out). The Task List
  then crafts the item from what you farm instead of buying it.
- An item on the Farm List isn't bought by the Task List: it shows under "Farming" there in gray.
  Ctrl-click that row to buy it after all.
- **Where to farm:** the Farm List's tips list the zones and creatures (with their level) or the
  gathering your characters got each item from, most first. CueTheCashier notes this for trade goods
  you loot or gather. Common materials also have a rough starting tip, like "Light Leather: skinning
  beasts, level 1 to 15"; your own finds show above it.

## 0.59.0

- **Escape keeps the Task List open while other windows are open.** Escape first closes everything
  else (bags, the profession window, the Guides, the Control Center, ...); the Task List only closes
  when it is the only window left. Closing one of our windows with Escape no longer opens the game
  menu either (outside combat).

## 0.58.0

- **Buy above your max price:** Ctrl+click an Auction House row in the Task List (with the auction house
  open) to buy it even when it costs more than your highest price. The buy box still asks first and says
  by how much it is above your max. A plain click works as before.
- **Never craft an item:** set "Most to craft at once" to 0 in a Crafting operation. Queue..., restock,
  routing to other characters, "Craft first" steps and the What to craft guide skip the items in its
  groups.
- **Block a craft:** Ctrl+right-click a craft in the Task List or the What to craft guide, or type
  `/cmp prof block <item>`. A blocked item is never suggested or queued again, on any of your characters,
  and is taken off the list. Adding it by hand still works (chat says it is blocked). Undo it under
  "Blocked crafts" in the Control Center, or with `/cmp prof unblock <item>` (without an item it lists
  what is blocked).
- What to craft leaves out items whose own auctions mostly came back expired (more expired than sold),
  instead of guessing they sell once a day.
- Fix: a craft you sell that another craft on the list also needs (Rough Blasting Powder to sell, and
  for Rough Dynamite) was only listed for selling, so the rest was missing. The row now has both, like
  "4 x Rough Blasting Powder (1 to sell, 3 for Rough Dynamite)", comes before the crafts that use it,
  and counts the reagents for all of them. The ones for other crafts are made first.
- Fix: filling a mail for another character could put in whole stacks (20 Light Leather where 1 was
  asked). Parts of stacks are now split off one at a time, waiting for the game each time, into free bag
  slots, and only stacks of the right size go into the mail. If a mail still ends up with too much, the
  extra is taken out again and chat says what to add by hand. With full bags (no slot to split into)
  a warning at the top of the screen and in chat says what is missing; send the mail and click again. Loose items are used first: a single Light Leather in your bags goes in before
  any stack of 20 is touched.
- Fix: crafts planned for another character weren't part of the "not enough on the auction house"
  question, so reagents were put on the list without asking. Queue... now asks about them too (None /
  What's for sale / All), like your own crafts.
- Fix: a profession block's title listed every character with that profession. It now names only the
  characters that make the crafts in it.
- Fix: a reagent only another character can make (a Copper Bar that only your miner smelts) was planned
  as a "Craft first" step on the character you were on, which then asked for its raw reagents (Copper
  Ore) and could keep asking to mail them back and forth. Crafts first use only recipes this character
  knows; otherwise the reagent itself is bought or fetched.

## 0.57.0

- **Task List: one block per profession, for all your characters.** The block's title is the
  profession and the characters that know its recipes, like "Tailoring: Name1, Name2". Crafts on other
  characters (shared tasks and what they queued themselves) are in the same block, grayed out, with
  their stage on the right ("mail, 8 of 20 sent", "craft, 0 of 5 made"); hover for every stage. The
  separate "Crafts on your characters" and "Crafted by other characters" parts are gone (reminders for a
  character that doesn't know the recipe yet are gray rows in the block too).
- **Mail parts say who has it**: "Mail: <has it> to <needs it>", one part per sender and receiver, for
  reagents of shared tasks, made items going back, and what your crafts need from another character
  (this replaces "Mail to <alt>", "Mail back to <main>" and "Alts"). Parts you send come first; a click at
  the mailbox fills the mail. Parts other characters send are gray.
- **Same shopping list on every character**: crafts a character queued itself now put their missing
  reagents on the Auction House / Vendor lists of your other characters too, with a "Mail: <buyer> to
  <crafter>" part. Any mail to one of your characters counts in its mailbox until it opens it, so the
  list goes down as you send.
- **Clear empties the whole shared list**, on all your characters: every shared task (also ones already
  mailed or made) and the other characters' own crafts, with a chat line saying what went.
- Fix: a shared task asked to mail a reagent the crafter makes itself (Bolt of Linen) instead of what it
  is made from (Linen Cloth), and the character that bought planned to craft it. Now the crafter gets
  the raw reagents and makes the in-between item first. Tasks still waiting for mail are planned again
  at login; what was already mailed counts.
- Fix: filling a mail with part of a stack could put more in than asked (20 Coarse Thread for 9). The
  part is now split into a free bag slot first and put in a moment later, and the filled mail is
  checked: more than asked gives a warning in chat before you press Send.

## 0.56.0

- **One shared Task List for crafts on your other characters** (fixes 0.55.0 alt crafts). A craft made on
  another character is now one task, saved for the whole account, so every character shows the same
  list under "Crafts on your characters". Each task moves through its stages: Buy on AH, Pick up from
  mail, Mail to <crafter>, Craft on <crafter>, Mail back to the character that queued it. Any character
  can buy the reagents, not only the main.
- Fix: the task disappeared after the first mail to the crafter even when not all reagents went (full
  bags). Every mail to the crafter now counts, also mails you fill in yourself, and the mail step is only
  done when all of it was sent ("8 of 20 sent").
- Fix: the crafter's Task List was empty. It now shows the task at its stage, and the craft under
  Profession crafts. Other characters' own queued crafts show greyed out on every character.
- Queue... and Clear only replace tasks nothing happened to yet; right-click a task to take it off.
  Crafts handed over with 0.55.0 become tasks at the next login.

## 0.55.0

- **Crafts on your alts, bought on your main**: when this character doesn't have a profession, its
  crafts go to the alt that has it (best skill first) and knows the recipe, with the same rules as your
  own (Crafting operation, or one profitable craft you don't have yet). A Crafter named in the Crafting
  operation still wins. The reagents the alt doesn't already have (bags, bank, mail, auctions) are bought
  on your main with the rest of the Task List. At the mailbox, "Mail to <alt>" fills in a mail with
  exactly those reagents; press Send and the crafts are on the alt's Task List at its next login. Once
  the alt has made them, its Task List shows "Mail back to <main>" at the mailbox, for selling.
- Fix: a character that dropped a profession still planned its crafts. Its recipes are now set aside
  (not deleted) and come back if it learns the profession again.
- **Item tracking**: every item you get has a number of its own (bought, looted, crafted, from mail),
  kept while it moves between bags, bank, mail to your alts and the auction house, until it leaves. The
  oldest go first. Alike items are stored as ranges (#1001-#1020) that split when some go another way, so
  the saved file stays small. A crafted item costs what its very reagents cost, so the Ledger's Profit
  page shows what a sale really made (other sales still use the average price paid). What changed while
  the addon wasn't running is booked as "unaccounted for" at login. `/cmp holdings [item]` shows what has
  a number and what it cost. New saved table; nothing old is touched. API minor 23: GetHoldings,
  HoldingsBought, HoldingsSold.
- Fix: items in the reagent bag now count in the Task List's bag counts.

## 0.54.0

- **Minimap button swapped**: click opens the Control Center, right-click opens the Ledger. The main
  window is still `/cmp`, or Settings in the Control Center.
- **Every auction tracked until its mail comes**: each post you make gets its own saved entry (number,
  item, count, price, when, how long). A sale mail closes the open entry that fits it best (same item,
  then the same count, then the closest price, oldest first) as sold, and the sale goes into the Ledger
  as before; an expired or cancelled mail closes it as returned. An auction past its time with no mail
  yet stays open ("waiting for mail") until the mail comes, so nothing just vanishes. `/cmp posted` shows
  what is still out, and the last 30 days: sold, expired, cancelled and how long things took to sell.
  New saved table; the Ledger's old data is not touched. API minor 22: PostedSold, PostedReturned,
  GetOpenPosts, GetPostStats.
- Fix: vendor purchases were sometimes missing from the Ledger. Three causes: items that went into the
  reagent bag weren't seen; when the gold and the items arrived more than a moment apart, the buy was
  lost (and the gold could even show up as a repair); and buying several different items quickly
  recorded none of them. Now every bag counts, a buy waits up to a few seconds for its other half, and
  several items bought together share the gold by their vendor prices.
- Fix: the Task List could send you to a vendor for things no vendor really sells, such as raw fish.
  Any item once seen in a merchant's window counted as sold by vendors for good, even when that
  merchant only had a few in limited stock. Now limited-stock items don't count (no Vendor row, no map
  pin, no vendor flip; vendor recipes still do), and the addon remembers which vendor sells each item.
  Items learned by older versions are checked again: they count once you see a vendor that always
  sells them. Until then, items not on the built-in list (thread, dye and the like are on it) show
  under the auction house.
- Fix: picking an alt from the Send Mail arrow put only the first name in the To: box. The surname was
  never saved (a coding slip kept only the first part of the character's name). Now the full name is
  saved, and alts saved with only a first name get their surname the next time you log in on them.
  Until then they show grey ("log in once") and can't be picked, since a first name alone can reach
  someone else. A first name typed in a Mailing operation's "Send to character" is also sent as that
  alt's full name when it is known.

## 0.53.0

- **What to craft**: a new guide in the Guides window, first in the row. Craft suggestions from
  price history and sale rate: every recipe you know that makes at least 30% over its cost, best profit
  a day first. The price is today's market value, or the 30-day average when that is lower, so a price
  that just jumped up is not trusted. Profit a day = profit each x how many sell a day (yours, else your
  region's) x the sale rate. Items that rarely sell (under 25%) are left out; items with no sales seen
  yet come last, guessed at 1 a day. It suggests about two days of sales, minus what you already have.
  Hover for cost, price now and the 30-day average, profit, sale rate and sold a day. Click: on the Task List.
- **Out of other addons' way**: the Task List and the Guides window now open where they cover no
  other open window, another addon's or ours (a profession addon's window, bags, side panels; ElvUI's
  full-screen layer is looked into). Once you drag one, your spot always wins. When no spot is free it
  takes the one that covers the least and says so once, quietly in chat. Our buttons on Blizzard windows
  already moved out of the way since 0.40.
- Fix: one-line messages in the Task List and Guides windows use the whole row, and the empty Task List
  says "Nothing to do. Queue... adds crafts." (it was cut off since 0.46.0).

## 0.52.0

- **Cheapest crates**: a new guide in the Guides window (**Crates** button). All 30 Waylaid Crates
  (Apprentice, Journeyman, Expert, Artisan) with what one costs you now: the empty crate from the auction
  house plus the cheapest bundle to fill it (what you still need, bags and bank count, at the cheapest way
  to get it: auction house, vendor or your own craft), cheapest first, next to about what the crate pays.
  Hover a crate for every bundle it takes and what each costs. Click a crate: the crate and its cheapest
  bundle go on the Task List (a "Crates" part at the top), and the Task List lists what to buy or craft,
  like a craft's reagents. Right-click a crate (in the guide, or click it on the Task List): map pin to the
  Supply Officer (Marcy Baker or Dokimi). Right-click it on the Task List after you turn it in to take it off.
- **Vendor recipes**: at a merchant, CueTheCashier now remembers which recipes it sells, their gold
  price and the reputation they need ("Requires Thorium Brotherhood - Honored"). Your own reputation and
  what the game lets each character buy stay on your computer only. The levelling guide (with "Also suggest
  recipes I haven't learned") only suggests a vendor recipe this character can buy now, shows its price
  ("buy the recipe first, 6s 50c") and counts it in the total. Visit the vendors again once so they are
  read the new way.

## 0.51.0

- **Guides**: a new window with step-by-step help, opened from the Control Center (Crafting >
  **Guides**) or `/cmp guides`. New guides can be added later without changing the window.
- **Profession levelling guide**: pick a profession and it shows the cheapest way from your skill to
  your current maximum, in steps like "54-74: 21 x Embossed Leather Gloves", with the cost. It picks, for
  every skill point, the recipe with the lowest cost per point: reagents at their cheapest (auction house,
  vendor or your own craft), less what a vendor pays for the made item, divided by the chance of a
  skill-up (always while orange, falling from yellow to gray). Click a step to put those crafts on the
  Task List, where you buy everything. Skill levels come from the game data (new file
  `RecipeData.lua`, 2,489 recipes).
- **Also suggest recipes I haven't learned** (Settings > Crafting, off by default): the levelling guide
  then also uses every trainer recipe, and recipes whose recipe item is sold by a vendor you have visited.
  Those steps say "learn at the trainer first" or "buy the recipe first" (click: map pin to the vendor).
- **Vendor to AH guide**: items sold by vendors you have visited that sell for more on the auction
  house, after the cut, the deposit and your flip markup; slow sellers are left out. Best per stack first.
  Click a row: map pin to the vendor and the plan in chat. Vendors now remember what they charge you
  (from your next visit), so this works away from the vendor too.

- **Never post**: right-click an item in the Post Scan list and pick **Never post this**. It is left
  out of every Post Scan from then on, on all your characters. The **Ignored (N)** button on the Post tab
  lists them; click one there to post it again.
- **Fix: Control Center buttons needed two or three clicks**: the window redrew itself every second
  by hiding and showing all its buttons, which dropped a click that fell on a redraw. Buttons now stay
  put, and it never redraws while a mouse button is held.
- **Quieter log**: with debug on, the merchant and bag watchers no longer write "-> nothing" every
  few seconds, and the profession window's recipe lines are only written when they change.

## 0.50.0

- **Control Center**: right-click the minimap button (it used to open the Task List). One small
  window with the Task List and Queue..., **Update all** (a group for every profession, from the recipes
  CueTheCashier has read, no profession window needed), one row per profession with **Open**,
  **Advertise** and **Group**, the last full scan with **Scan now** (at the auction house), and Destroy,
  Ledger, Settings and Log.
- **Make Group and Advertise left the profession window** (other profession addons replace that
  window). They are in the Control Center now. The Craft List button stays.
- **Shift-click to add**: with the chat box closed, Shift-click a recipe in any profession window,
  also another addon's, and one goes on the Task List (chat says so). With the chat box open it links
  as always. Each Shift-click is written to `/cmp log` for now, so we can see what other addons send.
- **Anti-bait**: Posting operations have **Bait: % under the next price** (50 by default, 0 = off)
  and **When the cheapest is bait**: post against the next price (default) or don't post. The cheapest
  auction counts as bait when it is one stack or less (1 for gear) and that far under the next price.
  Cancel Scan doesn't cancel your auctions because of bait.
- **Asked once**: "not enough on the auction house" is only asked when a recipe first goes on the Task List. Adding more of a recipe already on it never asks again, whatever you answered.
- **Minimum profit decides**: reagents may cost more than the usual top price (list price x /cmp prof max) as long as every craft using them still makes its minimum profit (the Crafting operation's Lowest profit). The Shopping tab buys up to that price too, and you're only warned when the crafts would fall below their minimum profit.
- **Still up**: the Auctions tab shows, next to Sold, what your auctions still up bring if they all
  sell at their buyout, after the auction house cut.

## 0.49.0

Clean-up and bug fixes.

- **Settings has two tabs**: **Settings** for everyday choices and **Advanced** for debug mode,
  Region and Server type, shared commodity prices and the one-key keys.
- **One-key: your own key** (Advanced): click it and press any key (with Ctrl, Alt or Shift if you
  like). That key then does the next one-key step, like the macro or the scroll wheel. Right-click clears it.
- **Tooltip question** in the first-run setup: Short, Normal or Full item tooltips. Players who already
  saw the welcome window get it once too. Single lines can still be changed in Settings > Item tooltips.
- **The log is always on and saved**: `/cmp log` now keeps every CueTheCashier chat message
  (scan started, scan done with how many items, bought, crafts queued ...) even with debug mode off,
  keeps the last 250 lines, and keeps them after `/reload`. The same line many times in a row is
  written once with a count, like "... x312".
- **Crafts wait for your answer**: when the auction house doesn't have enough reagents for what
  you queue, those crafts are not on the Task List until you choose None, What's for sale or All. If
  you close the question, the Task List shows a line to answer it.
- **Gone before you buy**: crafts you queued with "What's for sale" (or "Only N") get smaller or
  come off the Task List when the Shopping tab finds the reagents are gone, with a chat line saying so.
- **New folder CueTheCashier_Travel**: the vendors you have visited and the map pins to them moved
  out of Crafting into their own folder, which loads only when needed. Install all seven folders. Your
  saved vendors are copied over by themselves. `/cmp vendors` lists them.
- The Profile button on the Settings tab shows just the profile name (no "(change)"), so it fits.
- **Removed**: the debug test scan (`/cmp test`) and `/cmp fullscan force`. They were for development.
- **Fix**: a bag you have equipped (for example a Light Leather Reagent Bag in the reagent bag slot)
  no longer counts as one you own, so crafting 5 makes 5, not 4. Only bags and bank count as stock.
- **Fix**: the deal tabs said "no longer a good price" when you didn't have enough gold. They now
  say "you don't have enough gold (costs X, you have Y)", also when buying a stack.

## 0.48.0

- **Old auction data warning**: with crafts on the Task List and your last scan more than an hour
  old, the Task List shows only a bar first, with **Scan now** and **Ignore**. Scan now clears the queued
  crafts (they were worked out with old prices) and starts a full scan, so you queue again with fresh
  prices; it is greyed out until the auction house is open, and its tooltip says so. Ignore keeps the
  queue and shows the list (the bar comes back once your next scan is an hour old).
- **Region and server type by hand**: Settings > General has **Region** and **Server type**, both
  "Auto" (what the game says). Pick something else only if CueTheCashier got it wrong; it takes effect after
  /reload. Each server type keeps its own prices, and nothing is moved or deleted, so Auto brings the old
  ones back. When your pick differs from what the game said, a window shows a ready-made report to copy
  into a bug report. The first time you log in, a small window says what was detected and where to change it.
- **Advertise in Trade chat**: an **Advertise** button in the profession window posts
  "[Profession] looking for work, your mats, tip 5g" to Trade chat, with the game's clickable profession
  link. Right-click it to change the text and tip (per profession). For a macro or key binding:
  `/cmp prof advert <profession>`. Works in cities (Trade chat), at most once a minute per profession.
- **Deposit fix**: the deposit is 5% of the vendor sell price per 2 hours (2 hours 5%, 8 hours 20%,
  24 hours 60%), 5 times that at a neutral auction house, following the item's Posting operation duration.
  It was a flat 20%. Profit, "Vendor it", vendor flips and the ledger's lost deposits use it.
- **Default duration 2 hours** for Posting operations and the Sell tab (was 8 hours). Durations you
  set yourself in an operation are kept.
- Fix: the craft timer next to the cast bar was hidden under the cast bar. It now draws on top, with an
  outline.
- API minor 17: GetAuctionDeposit / GetAuctionDepositRate take a duration, GetAuctionDataAge,
  GetServerChoice / SetServerChoice.

## 0.47.0

- **Task List in working order**: the Profession crafts come last, after the places to get reagents
  (first get everything, then craft). They are grouped by profession, one block each, so going top to bottom
  opens each profession window once. A reagent you craft yourself is a **Craft first** step right above the
  craft that uses it, with how many are needed ("Craft first: 2 x Bolt of Linen Cloth (4 needed)"). A
  profession whose crafts are reagents for another profession's crafts comes first. The order is set when crafts are queued and stays put while you craft.
- **Crafting done alert**: when a craft run you started is finished (the whole batch, not each
  item), CueTheCashier plays a sound and shows "Crafting done" in the middle of the screen, raid warning
  style. Settings > Crafting: pick the sound (picking one plays it) or Off, and turn the screen message on
  or off. A run that stops early gives no alert.
- **Crafter follows the group tree**: a sub-group's Crafting operation with an empty Crafter uses the
  Crafter of its parent group's operation, and so on up to the Base Group. API minor 16:
  `API.GetInheritedOperationValue(itemID, kind, key)`.
- Fix: the Overview's "Full scan ready" countdown now ticks while the window is open.
- Fix: the Ledger's profit for Today, 7 days and All time is now received minus spent, so the line adds up.
  The per-item Profit column still compares each sale with what you paid for that item.
- Fix: the Settings tab scrolls (mouse wheel or the scroll bar); the last settings ran off the window.
- Fix: the empty Task List text fits ("Nothing to do. Click Queue... to add crafts.").
- Known bug: Queue... can sometimes queue more crafts than the auction house has reagents for, without
  asking. The supply check now writes "Supply check" lines to `/cmp log`; please send them in a bug report.
- `/cmp help` no longer lists the removed `/cmp prof list` and `/cmp prof dock` (they still work).

## 0.46.1

- Fix: "Vendor it" counted every expired auction since the last sale for the whole item, so freshly
  crafted Kaldorei Spider Kabobs got "3 failed posts, vendor it" although some had sold. Now every post is
  tracked as a lot: when it went up, how many came back expired and how many sold. Units that come back carry
  their failed tries with them; fresh crafts start at 0 and sales never count as fails. "Vendor it" names only
  the units that failed that often, and the Post scan still posts the rest ("12 posted (6 to vendor)").
- Counting starts with your first post on 0.46.1, so nothing old is held against your items.
- Saved data: new table `CueTheCashierDB.lots` (per server and faction). API minor 15.

## 0.46.0

- **One list: the Crafting List window is gone.** Its crafts are the Task List's "Profession crafts", and the
  Task List got its **Queue...** (click: from groups; right-click: all profitable, only this profession,
  restock) and **Clear** buttons, plus a profit total. Shift-click a craft for one more, right-click for one
  less. Your queued crafts carry over. The Task List opens with a profession window when crafts are queued.
- **Crafting from the list takes two clicks** when the profession window is closed: the first opens it, the
  second crafts. The game only starts a craft from a click made while its window is open (seen in game).
  Chat and the row's tooltip say so.
- **Crafter per Crafting operation.** A new "Crafter" field names the character who crafts the items. Other
  characters show them under "Crafted by other characters" on the Task List instead of queuing them. If the
  crafter doesn't know the recipe, the next character who does crafts it and the row says why.
- **Who should learn a recipe.** Recipe items (Pattern:, Recipe:, Plans: ...) say on the tooltip which of
  your characters should learn it and who knows it already. Settings > Item tooltips can turn it off.
- **"Vendor item, AH cheaper"** on Task List auction rows when a vendor sells the reagent too but the auction
  house is at least 5% cheaper; the tooltip shows both prices.
- **Vendor flip.** At a merchant where you have a reputation discount (Honored or better), the Task List lists
  items you can buy there and post on the auction house for a small, honest profit after the cut and deposit,
  priced under the full vendor price and at or under the cheapest auction. Click buys one stack. Markup 8% by
  default (Settings > Crafting, 0 = off); items with your sale rate under 25% are skipped.
- **Vendor it after too many reposts.** When the deposits lost on expired auctions since your last sale reach
  what the auction house earns over a vendor, the Post scan skips the item with "Vendor it" and the Sell to
  Vendor button sells it (when its Vendoring operation has Sell to vendors on). Vendoring operations can set
  their own limit: failed posts, or deposits as a % of the vendor price.
- Saved data: nothing moves. The ledger's sale numbers gain two fields (deposits lost, expired since last
  sale), rebuilt the next time you open a mailbox. New operation fields have empty/0 defaults. API minor 14
  (`API.GetRepostAdvice`).

## 0.45.0

- **Shopping List is now the Task List.** It holds more than things to buy, so the window, menus, minimap
  tooltip and help all say Task List. `/cmp prof tasks` opens it (`/cmp prof shop` still works). It keeps
  its saved spot and the "open by itself" setting.
- **New: Profession crafts** at the top of the Task List: every craft on the Crafting List, in the list's
  own order. A row says **craft** (green) when every reagent is in your bags: click it and the right
  profession window opens and the craft starts (as many as your bags allow, up to the queued count). A
  **missing** row (red) opens nothing; its tooltip and a chat line say what is missing.
- **"(low data)" mark** on the tooltip's sale rate and sold per day lines (yours and the region's) when they
  rest on fewer than 10 sold + expired auctions, so a rate from 2 auctions isn't trusted like one from 200.
  Settings > Item tooltips: "Low data mark" turns it off, "Low data below" changes the number. The desktop
  app's data can say how many player reports it has (`reports`) and gets the same mark.
- Fix: accepting a party invite while Craft Trade was open brought Blizzard's auction house window back on
  top of ours, and it stayed after the party ended. It is now hidden again whenever it comes back.
- **Windows come to the front when you click them.** The main window, Crafting List, Task List, debug log
  and Destroy window now share the game's normal window layer, so the one you click is drawn on top of the
  others (ours and Blizzard's). Before, some always stayed behind. Yes/no and "how many" questions still
  stay on top.
- Fix: each sold auction is written to the debug log once, not 2 to 4 times per Auctions tab refresh.
- Saved data: nothing moves or is renamed. Two new optional settings (`lowDataAt`, tooltip "lowData").

## 0.44.0

- **Commodity prices are shared across server types.** Stackable items (leather, herbs, ore, cloth, potions
  ...) look like they share one auction house over Normal, PvP, Roleplay and the other server types of a
  region. A scan on any of your characters now counts for all of them: commodities are also saved under
  "EU Commodities (all server types)", and prices come from the newest scan on any server type. Gear and
  other single items stay per server type and faction.
- Safe to switch: every scan still saves the server's own copy too, nothing is moved or deleted. Settings >
  Auction house > "Share commodity prices across server types" off goes back to only this server's scans.
- `/cmp region <item>` now also shows the shared line.

## 0.43.0

- **Your own sale numbers, on every character and server.** From your auction mails (the ledger) the
  addon now works out, per item: your **sale rate** (share of your auctions that sold; cancelled ones
  don't count, 2 needed), how many you **sold per day** over the last 30 days, and your **average sale
  price** (what you got each, after the cut). Every character on the same server and faction adds to it.
- **Region numbers.** Forever's server types (Normal, PvP, Roleplay, ...) all live in one region (EU).
  Everything your characters scanned or sold on any of them is merged: **region market value** and
  **region lowest buyout** (each server's 30-day average, averaged; servers not scanned for 30 days are
  left out), plus region sale rate, sold per day and average sale price.
- **New price sources** for formulas and operations (Prices tab, `/cmp sources`): `salerate`,
  `soldperday`, `saleavg`, `regionmarket`, `regionmin`, `regionsalerate`, `regionsoldperday`,
  `regionsaleavg` (long names `sale.*` and `region.*`). Sale rates are 0 to 1, so
  `market * salerate` works. The Prices tab shows them as 60% or 1.5, not as money.
- **Tooltip:** "Sold per day" and, once a character on another server type saw the item, "Region market
  value", "Region sale rate" and "Region sold per day". Each can be turned off in Settings > Item tooltips.
- **`/cmp region <item>`** lists what every server type in your region saw (lowest, market, 30-day,
  how long ago). Scan the same commodity (e.g. Light Leather) on two server types within a few minutes:
  identical listings mean they share one commodity auction house.
- Saved data: nothing moves. Prices stay per server type and faction as before. Sale numbers are kept in a
  new small table (`CueTheCashierDB.sales`) that is rebuilt from the ledger every time the mailbox opens,
  so it can't lose anything. Region numbers are worked out when asked and not saved.
- Ready for the desktop app: if an addon file sets `CueTheCashierAppData` (format in Data.lua), its
  region numbers are used first and the tooltip says "(app)".
- API minor 13: `API.GetSaleStats`, `API.SetSaleStats`, `API.GetRegionStats`, `API.FormatSourceValue`;
  price sources can be `format = "percent"` or `"number"`.

## 0.42.5

- Fix: "DealPage.lua:173: attempt to call a nil value" when the auction house closed (0.42.4). The
  modules now cope when the core `CueTheCashier` folder is older than they are, and say so in red in chat.

## 0.42.4

- **No list jumps to the top when you click in it** any more: Operations, Prices, Ledger, Inventory,
  Groups and every auction house list keep their scroll spot when they redraw (one shared helper,
  `CM.SetRows`). Only picking another group in the Groups tab starts its item lists at the top.

## 0.42.3

- **Send Mail:** the big "Send Mail (n)" button is gone. A small down arrow right of the To: box opens a
  menu: "Send by Mailing operations (n)" (your group items, as the old button did; hover for what goes
  where), Alts, Recently mailed (the last 15), Friends and Guild (online first). Picking a name fills in
  To:. The Inbox tab keeps Open Mail.

## 0.42.2

- **Queue... button on the Crafting List** (where Shopping List was; right-click it for the Shopping
  List). It opens a small window with your groups and tick boxes. Queue fills the Crafting List with the
  profitable recipes (by each item's Crafting operation) that make an item in a ticked group or its
  sub-groups; "Everything" ignores groups. Your ticks are remembered. Handy when another addon hides the
  Craft List button in the profession window. Also in the Craft List button's menu ("From groups...")
  and `/cmp prof queue`.

## 0.42.1

- **Post Scan lists everything sellable in your bags again** (Earthroot, a skinning knife...). The Base
  Group's Posting operation covers every item; only a group set to "None, not even the Base Group's"
  keeps its items out. Shopping, Mailing, Vendoring and Warehousing Base operations still only cover
  items in your groups.
- **Crafting List remembers where you drag it.** 0.42.0 had a bug that saved nothing. It now also
  starts right of anything on the profession window's right edge (Forever's profession tab buttons),
  measured each time the window opens.
- **Groups:** an item that also sits in a sub-group is greyed with "in <sub-group>" in the list, so
  it doesn't look forgotten (in the parent's list, and in a sister group's left list).
- **One look everywhere:** the Crafting List, Shopping List, debug log, Destroy window and question
  box now use the same frame as the auction house and main window (no portrait), with their lists on
  a dark inset and the same row stripes and highlight. A skin changes them all at once.

## 0.42.0

- **Defaults for Forever.** Posting operations undercut by 0c (Forever sells same-price auctions newest
  first, so undercutting only costs you). Crafting operations want a lowest profit of `crafting * 30%`
  (30% over the craft cost). Operations you made keep any value you typed yourself; fields you left at
  the default take the new one.
- **Base operations.** Every operation kind now has one called "Base", set on the Base Group (made once
  per profile; your own operations and Base Group choices are never changed, and a Base you delete
  stays deleted). Base Vendoring starts with selling off, Base Crafting queues one at a time. The Base
  Group's Posting, Shopping, Mailing, Vendoring and Warehousing operations only cover items that are in
  one of your groups; items in no group are never posted, mailed, sold or moved. Its Crafting operation
  covers every recipe (0.42.1: Posting too). In a group's Operations view, "None, not even the Base Group's" keeps the Base
  operation off that group's items (e.g. your Materials group for posting).
- **Crafting List** rows keep their place: one more or one less no longer moves them around. It
  remembers where you drag it next to the profession window (`/cmp prof dock` puts it back), and when
  another addon has something right of the profession window (a bar of profession tabs) it moves
  further right. The Shopping List also opens where you left it.
- **Not enough on the auction house?** When a recipe goes on the Crafting List N times but the
  auction reagents aren't all for sale under your top price (list price x `/cmp prof max`, 120%), a
  small box asks: none, what's for sale, or all. Counts come from the last full scan (scans from
  0.42.0 on save how many are for sale per price step).
- **Craft timer.** Crafting several at once (our Craft button, Blizzard's Create or Create All) shows
  `01:00/02:00` (time so far / time for the whole batch) next to the cast bar.
- **Shopping List** shows item names instead of numbers (names come from the last scan, or the game is
  asked for them and the list redraws).
- **Groups tab** lists stay where you scrolled when you click an item.
- **Post Scan** waits for the game to load your bag items first, so the first scan of a session finds
  everything (0.41 found 4 items, the next scan 10).
- **Bank Moves** button moved to the bottom right of the bank window, off the search box.
- **Debug clean-up.** The Test Scan button is gone (`/cmp test` still works) and Full Scan no longer
  opens the debug log (`/cmp log` does).

**Upgrading from CraftMarket (0.39 or older)?** Do this once, with the game closed:
1. Delete the old `CraftMarket` and `CraftMarket_*` folders from `Interface\AddOns\` and copy in the new
   `CueTheCashier` folders.
2. In `World of Warcraft\_forever_\WTF\Account\<your account>\SavedVariables\` rename these files
   (skip any you don't have): `CraftMarket.lua` to `CueTheCashier.lua`, `CraftMarket_Accounting.lua` to
   `CueTheCashier_Accounting.lua`, `CraftMarket_Crafting.lua` to `CueTheCashier_Crafting.lua`,
   `CraftMarket_Destroying.lua` to `CueTheCashier_Destroying.lua`, `CraftMarket_History.lua` to
   `CueTheCashier_History.lua`. On Linux, `tools/rename-saved-data.sh` can do it for you.
3. Start the game. If you forgot step 2, log out, close the game, rename, and start again.

## 0.41.0

- Every name inside the addon renamed to CueTheCashier: saved variables (`CueTheCashierDB` and friends), the
  `CueTheCashier` Lua table, frame names. Data saved under the old names is taken over once; macros that
  `/click` the old button names are fixed at login.

## 0.40.0

- Folders renamed to `CueTheCashier` and `CueTheCashier_*`. The core warns in chat if old `CraftMarket` folders
  are still installed.
- Our buttons and the Crafting List move to the first free spot when another addon has something where they
  would go.

## 0.39.0

- Group ranks (1, 2, 3...) replace the old 1-100 priorities; rank 1 wins where groups disagree.
- The Crafting List skips items you already have.

## 0.38.0

- New name: **CueTheCashier: Maximum Profit** (was CraftMarket), with the cash register icon. New command `/cmp`
  (`/cm` still works).

## 0.10 to 0.37 (CraftMarket)

Short version of the early betas:

- 0.37: skins as tiny add-on addons (`SKINS.md`), server type from the server's rules, sale rate from your own mails.
- 0.36: Gold and Inventory tabs, ledger Profit and Other views, craft cooldowns on the Overview.
- 0.35: one-key macro, Destroy list, Bank Moves, disenchant materials on the tooltip.
- 0.34: auction house fees in craft profit, Group Scan, saved searches and Buy filters.
- 0.31 to 0.33: profiles (per server and faction), Open Mail and Send Mail buttons.
- 0.29 to 0.30: Post Scan and Cancel Scan, selling to vendors.
- 0.23 to 0.28: the main window, groups, price formulas and operations.
- 0.15 to 0.22: the Crafting module: profit in the profession window, Crafting List, Shopping List, restock
  rules, remembered vendors with map pins.
- 0.14: split into a core and load-on-demand modules, with a public API.
- 0.13: vendor buy prices for profession reagents from the game's data.
- 0.11 to 0.12: price history moved to its own file, disenchant values.
- 0.10: the ledger and the minimap button. Every purchase goes through a confirm box (WoW Forever blocks addon
  purchases made straight from a button).
