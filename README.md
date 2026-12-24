<p align="center">
  <img src="https://raw.githubusercontent.com/drmcfee/CueTheCashier-Maximum-Profit/HEAD/media/banner.jpg" alt="CueTheCashier: Maximum Profit" width="720">
</p>

<h1 align="center">CueTheCashier: Maximum Profit</h1>

<p align="center">
  An auction house and crafting profit addon for <b>World of Warcraft Forever</b>.<br>
  Scan the auction house, see what every craft is worth, and keep track of your gold.
</p>

<p align="center">
  <b>Public beta</b> · version 0.71.0 · GPL-3.0 · <code>/cmp</code>
</p>

---

> **This is a beta.** Most of it works and is used every day, but some parts have only been tested by
> a computer, not in the game yet. Please read [Help test the beta](https://github.com/drmcfee/CueTheCashier-Maximum-Profit#help-test-the-beta) and tell us
> what you find. Your saved data is kept from version to version.

## What it does

CueTheCashier (CMP for short) watches the auction house for you and turns what it sees into answers:
what to craft, what to buy, what to post, and at what price. It looks and feels like the game's own
windows, and you can give it your own look with a skin.

- **Auction house scanning.** One button scans the whole auction house. Prices show on every item
  tooltip, with 7-day and 30-day averages.
- **Craft profit for every profession.** Your professions are found by themselves, including gathering
  and secondary skills (on Forever, Skinning, Herbalism, Mining and Fishing have recipe windows too).
  Each recipe shows its cost, what it sells for and the profit, right in the game's profession window.
- **One Task List.** Queue up profitable crafts in one click. The Task List tells
  you what to buy and where (auction house, vendor, mailbox, bank or one of your alts), and starts each
  craft in one click once the reagents are in your bags.
- **Groups and operations.** Sort items into groups and give each group rules for posting, buying,
  crafting, mailing, selling to vendors and banking.
- **Posting and cancelling.** Post Scan lists what to post and at what price; Cancel Scan finds your
  auctions that were undercut.
- **Deals.** Search for items selling below vendor price or below their disenchant value, or let the
  Snipe tab watch for cheap new postings.
- **Ledger.** A bank statement for your gold: every change on one line, what your crafts cost, profit per item,
  and gold per day across all your characters.
- **Your own sale numbers.** Sale rate, sold per day and average sale price, worked out from your own
  auction mails, plus region-wide prices from every server type you play on.
- **One-key macro.** Bind one key and press it to post, cancel, buy or disenchant, one step at a time.
- **Mail and bank helpers.** Open all auction mail at once, send items to your alts by rule, and move
  stock between bags and bank.
- **Skins.** Change the colours and look with a tiny skin addon. A dark skin is included as an example.

## Install

1. Download the latest `CueTheCashier-x.y.z.zip` from the [Releases](https://github.com/drmcfee/CueTheCashier-Maximum-Profit/releases) page.
2. Close the game.
3. Unzip it. You get seven folders:

   | Folder | What it is |
   |---|---|
   | `CueTheCashier` | The core: prices, tooltip, main window, settings, `/cmp`. Needed by all the others. |
   | `CueTheCashier_Auctioning` | Auction house scanning, buying, posting and the deal tabs. |
   | `CueTheCashier_Crafting` | Professions, craft profit and the Task List. |
   | `CueTheCashier_Accounting` | The ledger, gold history and your own sale numbers. |
   | `CueTheCashier_Destroying` | The Destroy list and disenchant records. |
   | `CueTheCashier_History` | 30 days of daily prices (data only). |
   | `CueTheCashier_Travel` | Vendors you have visited and map pins to them (new in 0.49.0). |

4. Copy all seven into the Forever AddOns folder:

   ```
   World of Warcraft\_forever_\Interface\AddOns\
   ```

   Note the `_forever_` part. The `_retail_` or `_classic_` AddOns folders won't work.
5. Start the game. On the character screen, open **AddOns** and check that all seven are turned on.
6. Log in and type `/cmp status`. It shows the version and which modules are loaded.

To update, close the game, delete the seven old folders and copy in the new ones. Your data is kept: it
lives here, not in the AddOns folder ([ACCOUNT] is your account's folder name):

```
World of Warcraft\_forever_\WTF\Account\[ACCOUNT]\SavedVariables\CueTheCashier*.lua
```

You can turn a module off in the AddOns list if you don't want that feature. Only the core is required.

## Getting started

1. **Scan the auction house.** Open the auction house, click **Craft Trade** next to the close button,
   then **Full Scan** (bottom right). The game allows one full scan every 15 minutes. Prices now show
   on item tooltips. If the server never answers, a big red message says prices are not up to date,
   and Full Scan can be pressed again at once.
2. **Open each profession once.** That's how CMP learns your recipes. From then on, every recipe in the
   profession window shows its profit (green) or loss (red).
3. **Queue some crafts.** In a profession window, click **Craft List** and pick **All profitable
   recipes**. Then open the **Task List** (click the minimap button for the **Control Center**, then
   Task List) to see what to buy and what to craft. With the chat box closed, **Shift-click** a recipe in
   any profession window (also another addon's) to put one on the Task List.
4. **Open the main window** with `/cmp` (or Settings in the Control Center). Start with the Overview, then make a few
   groups when you are ready.

## Using it

### Auction house: the Craft Trade window

Click **Craft Trade** on the auction house to switch to CMP's own auction window; its **Auction House**
button switches back. Its tabs:

- **Buy**: search with level boxes, a "max % of value" filter, and saved searches.
- **Sell**: post one item by hand, with the current listings beside it.
- **Auctions**: your auctions that are up now. At the bottom: **Sold** (on its way in the mail) and
  **Still up** (what the rest brings if it all sells, after the auction house cut).
- **Post**: **Post Scan** lists bag items with the price and amount your Posting operations give.
  Right-click an item there and pick **Never post this** to leave it out for good (the **Ignored**
  button lists them and lets you undo it). Items that don't stack (bags, gear) post one per click; the
  row stays ("posted 1 of 3") until all are up.
  **Cancel Scan** lists your auctions that someone undercut. The button at the bottom right posts or
  cancels the top line, one click each. **Anti-bait**: when the cheapest auction is one stack or less and
  far under the next price (50% by default), the Posting operation decides: post against the next price
  (default) or don't post. **Never at a loss**: for items you crafted in the last 30 days, the lowest price
  is raised to what one cost you plus the auction house cut and the deposit. When the cheapest auction is
  under that, the row says so and follows the operation's "When others are under lowest" choice (by default
  it isn't posted).
- **Vendor**: items on the auction house priced below what a vendor pays for them.
- **Snipe**: watches for new postings priced well under market value (60% by default) or under vendor price.
- **Disenchant**: gear selling below what it disenchants into. Gear your Enchanting skill is too low
  for, or that the game refused to disenchant, is left out (`/cmp dis reset` forgets the refused ones).
  Disenchant values price each material at the lower of its latest lowest buyout and its 7-day average,
  and leave out results rarer than 5% (Settings > Auction house > "Disenchant: skip results under %").
- **Shopping**: buys what your Task List still needs, up to 120% of the price it planned for.
  **Group Scan** looks up everything in your groups that has a Shopping operation.

**Every purchase asks first.** WoW Forever doesn't let addons buy from a plain button click, only from a
confirm box. This isn't something an addon can change. Posting doesn't need a confirm box.

### Professions and the Task List

CMP keeps the game's profession window and adds to it. Under the selected recipe you get **Craft cost**,
**Sells for** (after the auction house cut) and **Profit**; hover them to see each reagent's price and
where it comes from. Reagents are priced at the cheapest of the auction house, a vendor, or crafting
them yourself with a recipe any of your characters knows. The auction house price is the scan's median
when there are 3 or more auctions, since buying a batch costs more than the cheapest few.

**Only craft what would post.** The Craft List, Task List and restock check each craft with the same rules
as the Post Scan, against the last scan. A craft that wouldn't go up is skipped ("wouldn't post: ..."), and
the others must still reach the Crafting operation's Lowest profit at the real posting price.

- **Craft List** button (next to Create All): queues all profitable recipes, only this profession's, your
  restock rules, or everything from chosen groups. The Task List's **Queue...** button does the same
  (click: from groups; right-click: the other choices). Queue **updates** the list: rows keep their
  place, stage and where their crafts go, only counts change, and new rows go at the bottom, so pressing
  it on a crafter doesn't mix up a list made on another character. **Start over** at the bottom of the
  right-click menu builds it again from nothing. **Clear** empties the list.
- **Task List** (one list since 0.46.0; it was the Shopping List and the Crafting List): what the list
  needs that you don't have, by where to get it, and the crafts, one block per
  profession titled with the characters that know its recipes (like "Tailoring: Name1, Name2"), with reagents you craft yourself as a **Craft first** step above the craft that needs them.
  The order follows what you can do right now: the crafts of the profession window you have open
  come first, then the other crafts this character can do, then everything else (Auction House,
  Vendor, farming, mailbox, bank, crafts only other characters can do), and mailing finished crafts
  back to other characters is at the very bottom.
  Click a craft to open its profession, then click it again to craft (the game needs
  that second click). It only crafts when every reagent is in your bags, otherwise it tells you what is
  missing. With the mailbox open, a craft whose reagents wait in the mail says "from mail": the first
  click takes only what it needs out of the inbox, the next one crafts. Rows stay on one line; the
  tooltip shows the whole text. Every row is given its number once and counts down by one for each one
  done (a craft, an item that came in, a mail, a disenchant), closing at 0, so numbers don't jump when
  your bags change. Shift-click: one more, right-click: one less. Reagents worth crafting yourself are added and
  made first; a craft you sell that another craft also needs gets one row for both ("1 to sell, 3 for
  Rough Dynamite"). With the auction house open, Ctrl+click an Auction House row to buy it even above
  your max price (the buy box says by how much). Escape leaves the Task List open while any other window
  is open, and closes it only when it is the last one. The list is **the same on every character**: crafts your other characters make show
  grayed in their profession's block with their stage (buy, pick up, mail, craft, mail back), their
  reagents are on every character's shopping lists, and **Mail: <has it> to <needs it>** parts say who
  mails what to whom (every mail to your own characters counts). Also a **Vendor flip** list at a
  merchant where you have a reputation discount. When a craft run is done you hear a sound and see
  "Crafting done" on screen (Settings > Crafting: pick the sound or Off). An auction house reagent that a vendor also sells says "vendor item, AH cheaper"
  when the auction house is at least 5% cheaper. It pops up at
  the auction house, a merchant, the mailbox or the bank when there is something for you there. At a
  merchant, **Buy Reagents** buys exactly what's missing, one purchase at a time: the next one goes as
  soon as the last one's items arrive, with a short pause only while the merchant keeps saying it is
  busy. The button shows a turning wheel and "Buying 3 of 12" while it works. Clicking a vendor row puts a map pin on the
  nearest vendor you have visited that sells it.
- **Control Center** (click the minimap button; right-click opens the Ledger): the Task List and Queue..., groups for every
  profession, one row per profession with Open, **Advertise** and Group, the last full scan with Scan now,
  and Destroy, Ledger, Settings and Log. **Advertise** posts your profession link to Trade chat,
  "looking for work, your mats, tip 5g". Right-click it to change the text and tip.
- **Guides** (Control Center > Guides, or `/cmp guides`): the **Profession levelling** guide shows the
  cheapest way to level a profession up to your current maximum, step by step (click a step to put it on
  the Task List). Turn on **Also suggest recipes I haven't learned** in Settings > Crafting to include
  trainer recipes and recipes sold by vendors you have visited. The **Vendor to AH** guide lists items
  from vendors you have visited that sell for more on the auction house. **What to craft** suggests crafts by profit a day, from price history and how fast they sell. The **Crates** guide lists every
  Waylaid Crate by what the crate plus its cheapest bundle cost you, cheapest first; click one to put it on the Task List, which then lists what to buy or craft for it.
- **Farm List** (Control Center > Farming, or `/cmp farm`): items you'd rather farm than buy, each with
  a goal ("Light Leather 12 / 40", counting all your characters). Shift+click a shopping row in the Task
  List to add it; a crafted item adds what it is made of (Copper Bar adds Copper Ore). The Task List
  doesn't buy what is on the Farm List and crafts things from what you farm. Hover a row for where to
  farm it: the zones and creatures (with level) your characters got it from, plus a rough tip for common
  materials. **Clear all** (also in the Control Center or `/cmp farm clear`) sends unfinished items back
  to the Task List to buy; **Remove done** takes off only the finished ones.
- **Expired auctions** (Task List): per character, what came back from the auction house ("in mail")
  and what is past its time but not seen in the mail yet ("mail coming"). On that character at a
  mailbox, click the row to take only the expired items out of the mail. Ctrl-click takes one row off,
  and Clear takes them all off (the mail itself stays).
- **Never craft something**: Ctrl+right-click a craft in the Task List or the What to craft guide (or
  `/cmp prof block <item>`) to block it on all your characters; Control Center > Blocked crafts undoes
  it. A Crafting operation with **Most to craft at once** 0 does the same for its groups. What to craft
  also leaves out items whose auctions mostly come back expired.
- **Restock**: under a recipe, set **Keep in stock** and **Min profit** to keep that many on hand
  across all your characters.
- **Craft timer**: when you craft several, the cast bar shows how many are done and the time so far and
  for the whole batch ("3/12 00:45/03:00"). Clicking another craft mid-batch doesn't reset it.
- **Crafts on other characters**: a craft your character can't make goes to one of your characters
  that can, as a shared task: the reagents are bought by whoever is at the auction house, mailed to the
  crafter (a reagent the crafter makes itself, like Bolt of Linen, is sent as its raw reagents), crafted,
  and mailed back to the character that queued it, or to the one named in **Send finished crafts to**
  (Settings > Crafting, per server), say your bank or auction character. **Crafter** (Crafting operation) names who crafts
  those items. If the crafter doesn't know the
  recipe, the next character who does takes over and the row says so.
- **Who should learn a recipe**: a recipe item's tooltip says which character should learn it (your
  main for that profession, the one with the highest skill, or another one when the main knows it) and
  who knows it already. Open each profession once per character so CMP knows their recipes.
- **Vendor it**: when an item has expired so often that the lost deposits ate what the auction house
  earns over a vendor, the Post scan skips it with "Vendor it", and the Sell to Vendor button sells it
  (with Sell to vendors on in its Vendoring operation). The Vendoring operation can set its own limit.
- **Disenchant instead of vendor**: when "Vendor it" hits uncommon or rare gear and an enchanter (you,
  or your character on this server with the highest Enchanting) would get more from disenchanting it,
  the Post scan says "Disenchant on <name>", Sell to Vendor leaves it alone, and the Task List adds a
  mail row to the enchanter and a "Disenchant" row there that opens the Destroy list with the item on
  top. Settings > Auction house: "Disenchant instead of vendor: win by %" (default 0).
- **Vendor flip crafts**: a craft a vendor pays about as much for as the auction house (Linen Bag, say)
  is not posted; the Post scan says "Vendor flip: sell to vendor" and the Sell to Vendor button sells
  it. Settings > Crafting: "Vendor flip crafts: AH must beat vendor by %" (default 30).
- **One record per item**: every "sell this to a vendor?" decision (Vendor it, disenchant instead,
  vendor flip, bought to vendor) is made in one place, from one record per item. `/cmp holdings <item>`
  and `/cmp tovendor` show that record.

### Groups

The **Groups** tab of the main window holds a tree of groups and sub-groups. An item can be in more
than one group; each item ranks its groups 1, 2, 3, and rank 1 wins when they disagree. The **Base
Group** holds every item in the game and always comes last. In the Control Center, **Group** (one
profession) or **Update all** builds a group per profession with Items and Materials sub-groups. Groups can be exported as text
and shared.

### Operations and price formulas

Operations are rule sets you make on the **Operations** tab and pick per group: **Posting**,
**Shopping**, **Crafting**, **Mailing**, **Vendoring** and **Warehousing** (bank). Every kind comes with
a **Base** operation on the Base Group as a starting point.

Price fields take formulas. Use price sources (`market`, `min`, `7d`, `30d`, `vendor`, `vendorbuy`,
`de`, `crafting`, `paid`, `salerate`, `regionmarket` ...), money (`1g 50s`), percent (`90%`), maths and `min()`,
`max()`, `avg()`, `first()`. For example:

```
max(min(market, 7d) * 90%, vendor * 2)
```

Save a formula on the **Prices** tab as a custom price and use it by name. `/cmp sources [item]` shows
every source with that item's values. `paid` is what one really cost you to craft, on average over the last
30 days. `craft.cost.7d` and `craft.cost.30d` are the craft cost with reagents at their 7-day or 30-day
average median, so `max(paid, crafting) * 120%` asks at least 20% over your cost.

Forever defaults: posting undercuts by 0 copper (Forever sells same-price auctions newest first, so
undercutting only costs you), and crafting wants at least 30% profit over the craft cost.

### Mailbox and bank

- **Open Mail** (Inbox tab): click to take items from expired, cancelled and won auctions; right-click to
  take the gold from sales.
- **Send Mail**: the small arrow right of the To: box opens a menu with your alts, recent names, friends
  and guild, and **Send by Mailing operations**, which mails group items to the characters your rules name.
- **Bank Moves** (bank window): **To Bank** and **To Bags** by your Warehousing operations, or a whole group.
  Splits wait until the split part is really there, and a Task List Bank row takes only what is
  needed (4 of a stack of 15 leaves 11 in the bank).
- **Sell to Vendor** (merchant window): sells what you bought to vendor, and with Shift also items whose
  Vendoring operation says so.

### Ledger, gold and sale numbers

The **Ledger** tab works like a bank statement. It has five pages:

- **Transactions**: every change in your gold on one line (when, which character, what it was, in, out)
  with a running balance that ends at the gold you really have. Gold mailed between your own characters
  says "Own gold"; anything CMP can't tell says "Other gold". Recording starts the first time each
  character logs in on 0.70.0 ("Opening balance").
- **Reagents**: everything you bought.
- **Crafts**: what you crafted and what its reagents cost (hover for the reagents).
- **Profit**: per item, how you got it (crafted, bought, farmed, mixed or used up), how many sold, Expenses,
  Income after the auction house cut, and Profit.
- **Sold**: every sale.

Each page shows today, 7 days or all time, for all characters or one (the button by the summary). The
minimap tooltip shows **Gold change today** for this character and for all characters, and **Earnings
today** (Income minus Expenses). Sales are read from your auction mails, so open your mailbox now and
then; each mail is counted once, even when the mailbox is read several times.

The **Gold** tab shows gold per day for all your characters; the **Inventory** tab shows
what every character has in bags, bank, mail and on the auction house.

From your ledger CMP works out each item's **sale rate** (how many of your auctions sold),
**sold per day** and **average sale price**. Every character on the same server type and faction
adds to it.

Forever has several server types (Normal, PvP, Roleplay...) in one region. CMP merges what all your
characters saw into **region** prices and numbers. Stackable items (herbs, ore, leather, cloth,
potions...) seem to share one auction house across server types, so a scan on any of your characters
counts for all of them. Turn that off under Settings > Auction house if it looks wrong.
`/cmp region [item]` shows what each server type saw.

### One-key macro and Destroy list

Type `/cmp macro` to make a macro called "CueTheCashier", then drag it to an action bar or bind it to a
key. Each press does the next useful step: accepts a CMP confirm box, posts or cancels the next line on
the Post tab, buys the selected deal, or disenchants the top item on the Destroy list. You can also set a
modifier key plus the scroll wheel to press it (Settings > Auction house > One-key scroll wheel).
`/cmp macro next` tells you what the next press will do.

`/cmp destroy` opens the **Destroy list**: gear in your bags worth disenchanting, best first.

### Tooltips

Item tooltips show market value, lowest buyout, averages, vendor price, disenchant value and materials,
craft cost, your groups, sale numbers and region prices. Every line can be turned off in
Settings > Item tooltips.

### Skins

Pick a skin under Settings > General > Skin, then `/reload`. To make your own, create a tiny addon with
one `CueTheCashier.Skins:Register(...)` call. [`CueTheCashier/SKINS.md`](https://github.com/drmcfee/CueTheCashier-Maximum-Profit/blob/HEAD/CueTheCashier/SKINS.md) walks
you through it and lists every field; `CueTheCashier/SkinDark.lua` is a full example.

## Slash commands

`/cmp help` lists everything. The ones you'll use most:

| Command | What it does |
|---|---|
| `/cmp` | Open or close the main window |
| `/cmp settings` | Open the settings |
| `/cmp status` | Version and which modules are loaded |
| `/cmp price [item]` | Prices for an item (link, ID or name) |
| `/cmp sources [item]` | Every price source, with the item's values |
| `/cmp region [item]` | What each server type in your region saw |
| `/cmp vendor [item]` | Vendor buy and sell price |
| `/cmp fullscan` | Full auction house scan (auction house must be open) |
| `/cmp ledger` | Open the ledger |
| `/cmp ledger restore` | Put back ledger lines that 0.63.0 took out as doubles |
| `/cmp guides` | Open the Guides window (profession levelling, vendor to AH) |
| `/cmp prof` | Professions report (written to the log) |
| `/cmp prof queue` | Queue crafts from chosen groups |
| `/cmp prof advert [profession]` | Advertise a profession in Trade chat (for a macro or key) |
| `/cmp prof tasks` | Open the Task List (`auto` turns pop-ups on or off; `/cmp prof shop` still works) |
| `/cmp prof top` | Your most profitable known recipes |
| `/cmp prof restock` | Show what your restock rules would do |
| `/cmp prof max [percent]` | Highest price to pay for reagents, as % of planned (default 120) |
| `/cmp prof buy` | Buy missing reagents at the open merchant |
| `/cmp farm [add <item> [goal]]` | Open the Farm List, or add an item to it |
| `/cmp farm clear` | Empty the Farm List; what isn't done goes back to the Task List |
| `/cmp prof block <item>` / `unblock <item>` | Never suggest or queue a craft / undo it (`unblock` alone lists them) |
| `/cmp vendors` (or `/cmp prof vendors`) | Vendors you have visited |
| `/cmp macro [wheel or next]` | Make the one-key macro, or see its next step |
| `/cmp destroy` | Open the Destroy list |
| `/cmp dis [reset]` | Your disenchant results compared with the expected table; `reset` forgets items the game refused to disenchant |
| `/cmp mail` | Mailing report |
| `/cmp minimap` | Show or hide the minimap button |
| `/cmp holdings [item]` | Items with a number on this character and what they cost |
| `/cmp posted` | Your auctions still out, and what sold or came back in the last 30 days |
| `/cmp skin [name]` | List skins or pick one |
| `/cmp realm` | Server type and region info |
| `/cmp debug [verbose]` | Debug mode on or off |
| `/cmp log` | Open the log (you can copy from it, unlike chat). It keeps the last 250 lines, also after `/reload` |
| `/cmp reset` | Delete saved prices for this server type and faction (careful) |

`/cm` and `/cuethecashier` work too.

## Help test the beta

Everything below is built, but hasn't been fully checked in the game yet. If you use any of it, we'd love
to hear whether it works for you, even if the answer is just "fine". Step-by-step test lists are in
[`CueTheCashier/TESTING.md`](https://github.com/drmcfee/CueTheCashier-Maximum-Profit/blob/HEAD/CueTheCashier/TESTING.md).

| Feature | Since | What to check |
|---|---|---|
| [Craft cost floor and "only craft what posts"](https://github.com/drmcfee/CueTheCashier-Maximum-Profit/blob/HEAD/CueTheCashier/TESTING.md#craft-cost-floor-and-only-craft-what-posts-0710) | 0.71.0 | Crafted items aren't posted under what they cost you, crafts that wouldn't post are left out of the Craft List and Task List with the reason, craft costs use the reagents' median price, and the `paid` price source matches the Ledger's Crafts page. |
| [New Ledger: Transactions, Reagents, Crafts, Profit](https://github.com/drmcfee/CueTheCashier-Maximum-Profit/blob/HEAD/CueTheCashier/TESTING.md#new-ledger-transactions-reagents-crafts-profit-0700) | 0.70.0 | The top Transactions line's balance is exactly the gold in your bags, lines have the right label (tell us what you did when one says "Other gold"), Profit shows what crafts cost and earned, "Gold change today" and "Earnings today" on the minimap tooltip. |
| [One item record, vendor fields](https://github.com/drmcfee/CueTheCashier-Maximum-Profit/blob/HEAD/CueTheCashier/TESTING.md#one-item-record-vendor-fields-0690) | 0.69.0 | Everything vendor-related works exactly as in 0.68.0: Vendor it, disenchant instead of vendor, vendor flip crafts and items bought to vendor; `/cmp holdings <item>` shows the record. |
| [Disenchant instead of vendor, row countdown, vendor flip crafts](https://github.com/drmcfee/CueTheCashier-Maximum-Profit/blob/HEAD/CueTheCashier/TESTING.md#disenchant-instead-of-vendor-0680) | 0.68.0 | Unsold greens and blues mailed to your enchanter and disenchanted instead of vendored, Task List rows counting down by one per thing done and closing at 0, crafts like Linen Bag sold to a vendor instead of posted. |
| [Craft from the mailbox, supply check, scan timeouts, long rows](https://github.com/drmcfee/CueTheCashier-Maximum-Profit/blob/HEAD/CueTheCashier/TESTING.md#craft-from-the-mailbox-0670) | 0.67.0 | "from mail" craft rows taking reagents out of the inbox, Queue asking again when the auction house lacks reagents, split craft rows ("20 to sell, 20 for other crafts") staying until all are made, Full Scan usable again after no answer, Task List rows on one line. |
| [Queue updates in place, finished crafts, buying, craft timer](https://github.com/drmcfee/CueTheCashier-Maximum-Profit/blob/HEAD/CueTheCashier/TESTING.md#queue-updates-in-place-finished-crafts-buying-craft-timer-0660) | 0.66.0 | Queue on a crafter keeping the list made on another character, "Start over", "Send finished crafts to", faster Buy Reagents with progress on the button, the craft timer staying through a batch. |
| [Task List order, Ledger gold](https://github.com/drmcfee/CueTheCashier-Maximum-Profit/blob/HEAD/CueTheCashier/TESTING.md#task-list-order-and-ledger-gold-0650) | 0.65.0 | The open profession's crafts at the top of the Task List and finished crafts to mail at the bottom; deposits in the Ledger, and "Received today" matching the gold from the mailbox. |
| [Merchant pacing, disenchant values](https://github.com/drmcfee/CueTheCashier-Maximum-Profit/blob/HEAD/CueTheCashier/TESTING.md#merchant-pacing-and-disenchant-values-0640) | 0.64.0 | Buy Reagents in one click with a measured pause, disenchant values priced at the lower of latest and average and without results rarer than 5%. |
| [Ledger doubles, stuck mail rows, busy merchant, disenchant](https://github.com/drmcfee/CueTheCashier-Maximum-Profit/blob/HEAD/CueTheCashier/TESTING.md#ledger-double-lines-0630) | 0.63.0 | Each auction mail once in the Ledger, no stuck "mail coming" rows, Buy Reagents in one click, the Disenchant tab leaving out gear you can't disenchant. |
| [Expired auctions, single posts, bank take](https://github.com/drmcfee/CueTheCashier-Maximum-Profit/blob/HEAD/CueTheCashier/TESTING.md#expired-auctions-0620) | 0.62.0 | Expired auctions in the Task List, posting bags and gear one per press, Bank rows taking only what is needed, everything that now uses LibBagStacks. |
| [Farm List clear, mail from the mailbox](https://github.com/drmcfee/CueTheCashier-Maximum-Profit/blob/HEAD/CueTheCashier/TESTING.md#farm-list-clear-0610) | 0.61.0 | Clear all in four places, Mail rows taking bought items out of the inbox and filling the mail. |
| [Farm List](https://github.com/drmcfee/CueTheCashier-Maximum-Profit/blob/HEAD/CueTheCashier/TESTING.md#farm-list-0600) | 0.60.0 | The Farm List: adding from the Task List, crafted items as their reagents, goals, where to farm, Clear. |
| [Escape and the Task List](https://github.com/drmcfee/CueTheCashier-Maximum-Profit/blob/HEAD/CueTheCashier/TESTING.md#escape-and-the-task-list-0590) | 0.59.0 | Escape closes other windows first and the Task List last, without opening the game menu. |
| [Buy above max, never craft, blocked crafts](https://github.com/drmcfee/CueTheCashier-Maximum-Profit/blob/HEAD/CueTheCashier/TESTING.md#buy-above-max-never-craft-blocked-crafts-0580) | 0.58.0 | Ctrl+click to buy above your max price, Most to craft at once 0, blocking crafts, sell-and-use crafts on one row, mails with exact counts. |
| [Task List blocks, shared lists](https://github.com/drmcfee/CueTheCashier-Maximum-Profit/blob/HEAD/CueTheCashier/TESTING.md#task-list-blocks-in-between-reagents-mail-filling-0570) | 0.57.0 | "Tailoring: Name1, Name2" blocks, the same shopping list on every character, "Mail: <has it> to <needs it>" parts, Clear on all characters. |
| [Shared craft tasks](https://github.com/drmcfee/CueTheCashier-Maximum-Profit/blob/HEAD/CueTheCashier/TESTING.md#shared-task-list-for-crafts-on-other-characters-0560) | 0.56.0 | One task per craft on another character, moving through buy, mail, craft and mail back; several mails for one task. |
| [Alt crafts, item tracking](https://github.com/drmcfee/CueTheCashier-Maximum-Profit/blob/HEAD/CueTheCashier/TESTING.md#alt-crafts-item-tracking-0550) | 0.55.0 | Crafts routed to the alt with the profession, reagents mailed from the main, made items mailed back; every item numbered with its real cost. |
| [Minimap clicks, vendor buys](https://github.com/drmcfee/CueTheCashier-Maximum-Profit/blob/HEAD/CueTheCashier/TESTING.md#minimap-clicks-vendor-buys-posted-auctions-0540) | 0.54.0 | Click the minimap button for the Control Center, right-click for the Ledger; every vendor buy in the Ledger; `/cmp posted` tracks each auction until its mail. |
| [What to craft, window spots](https://github.com/drmcfee/CueTheCashier-Maximum-Profit/blob/HEAD/CueTheCashier/TESTING.md#what-to-craft-window-spots-0530) | 0.53.0 | The What to craft guide (suggestions from price history and sale rate), our windows opening beside other addons' windows. |
| [Crates, vendor recipes](https://github.com/drmcfee/CueTheCashier-Maximum-Profit/blob/HEAD/CueTheCashier/TESTING.md#crates-vendor-recipes-0520) | 0.52.0 | The Crates guide (costs, click to get, map pin to the turn-in), recipes from vendors in the levelling guide only when you can buy them. |
| [Guides](https://github.com/drmcfee/CueTheCashier-Maximum-Profit/blob/HEAD/CueTheCashier/TESTING.md#guides-0510) | 0.51.0 | The Guides window: the profession levelling plan and its steps, unlearned recipes, the Vendor to AH list. |
| [Control Center, Shift-click, anti-bait, still up](https://github.com/drmcfee/CueTheCashier-Maximum-Profit/blob/HEAD/CueTheCashier/TESTING.md#control-center-shift-click-anti-bait-still-up-0500) | 0.50.0 | The Control Center on minimap right-click, Shift-click a recipe to queue it, bait rules in Posting operations, Still up on the Auctions tab. |
| [Advanced tab, log, held-back crafts, Travel](https://github.com/drmcfee/CueTheCashier-Maximum-Profit/blob/HEAD/CueTheCashier/TESTING.md#advanced-tab-log-held-back-crafts-travel-0490) | 0.49.0 | Settings and Advanced tabs, your own one-key key, tooltip question, the saved log, crafts held back until you answer, vendor pins from the new Travel folder. |
| [Old data warning, Advertise, region pick, deposit](https://github.com/drmcfee/CueTheCashier-Maximum-Profit/blob/HEAD/CueTheCashier/TESTING.md#old-data-advertise-region-deposit-0480) | 0.48.0 | The Task List bar after an hour, the Advertise button in Trade chat, Region and Server type in Settings, deposits for 2/8/24 hours. |
| [Task List order, crafting done alert](https://github.com/drmcfee/CueTheCashier-Maximum-Profit/blob/HEAD/CueTheCashier/TESTING.md#task-list-order-alert-crafter-tree-0470) | 0.47.0 | Crafts grouped by profession at the bottom, "Craft first" steps, the sound and screen message when a batch is done, Crafter taken from the parent group. |
| [One Task List, crafters, recipes, flips](https://github.com/drmcfee/CueTheCashier-Maximum-Profit/blob/HEAD/CueTheCashier/TESTING.md#one-task-list-crafters-recipes-flips-0460) | 0.46.0 | Crafter per Crafting operation, "Learn on" for recipe items, vendor flip at a merchant with a discount, "Vendor it" after too many expired auctions. |
| [Task List and Profession crafts](https://github.com/drmcfee/CueTheCashier-Maximum-Profit/blob/HEAD/CueTheCashier/TESTING.md#task-list-and-low-data-0450) | 0.45.0 | Click a craft on the Task List: does it open the right profession and start crafting? With a reagent missing, it should only tell you what's missing. |
| [Low data mark](https://github.com/drmcfee/CueTheCashier-Maximum-Profit/blob/HEAD/CueTheCashier/TESTING.md#task-list-and-low-data-0450) | 0.45.0 | Sale rate lines from only a few auctions say "(low data)". |
| [Shared commodity prices](https://github.com/drmcfee/CueTheCashier-Maximum-Profit/blob/HEAD/CueTheCashier/TESTING.md#shared-commodity-prices-0440) | 0.44.0 | Do stackable items really share one auction house across server types? Scan the same item (say Light Leather) on two server types a few minutes apart and compare with `/cmp region`. |
| [Sale rate and region numbers](https://github.com/drmcfee/CueTheCashier-Maximum-Profit/blob/HEAD/CueTheCashier/TESTING.md#sale-rate-and-region-0430) | 0.43.0 | Do sale rate, sold per day and average sale look right next to what you remember selling? |
| [Base operations and craft queue](https://github.com/drmcfee/CueTheCashier-Maximum-Profit/blob/HEAD/CueTheCashier/TESTING.md#defaults-lists-and-craft-queue-0420) | 0.42.0 | The "Not enough on the auction house?" box, the craft timer, the Crafting List remembering its place. |
| [Queue from groups](https://github.com/drmcfee/CueTheCashier-Maximum-Profit/blob/HEAD/CueTheCashier/TESTING.md#queue-from-groups-0422) | 0.42.2 | The **Queue...** button on the Task List. |
| [Send Mail arrow](https://github.com/drmcfee/CueTheCashier-Maximum-Profit/blob/HEAD/CueTheCashier/TESTING.md#send-mail-arrow-0423) | 0.42.3 | The menu next to the To: box, and mail to two-part names (first name and surname). |
| [Disenchanting](https://github.com/drmcfee/CueTheCashier-Maximum-Profit/blob/HEAD/CueTheCashier/TESTING.md#destroying-cuethecashier_destroying) | 0.12.0 | Forever may disenchant differently from the classic table. Disenchant a few items, then run `/cmp dis`. |
| Neutral auction houses | 0.34.0 | The cut at Booty Bay, Gadgetzan and Everlook is assumed to be 15%. Is it? |
| PvP, Roleplay and Hardcore servers | 0.37.0 | Does `/cmp realm` name your server type correctly? Most testing so far was on EU Normal, Alliance. |
| Other addons | 0.40.0 | Do our buttons find a free spot next to your UI addons (ElvUI, profession addons...)? |

Also very welcome: US region players, Horde players, and anyone with several characters and professions.

## Known bugs

- **Task List shows the wrong count on "finished crafts" mail rows** (0.66.0). When finished crafts go to
  another character ("Send finished crafts to", or crafts made for someone else's task), the "Mail: ... to ..."
  row can say 1 even after you made 20. Only the number shown is wrong: clicking the row at the mailbox still
  puts all the finished crafts in the mail. A fix is planned.

- **Queue... can queue more crafts than the auction house has reagents for** (0.47.0). It should ask
  "How many to queue?" when the auction house doesn't have enough, but sometimes it doesn't. Seen with Cured
  Light Hide: it queued 20, but only 6 Light Hide were for sale. Until it's fixed, check the Shopping tab
  before you craft. If it happens to you, please
  [open a bug report](https://github.com/drmcfee/CueTheCashier-Maximum-Profit/issues/new?template=bug_report.md)
  and paste the lines starting with "Supply check" from `/cmp log` (they're logged even with debug mode off,
  and since 0.49.0 the log is kept after `/reload` or logging out).

## Feedback, bugs and ideas

Everything goes through [GitHub Issues](https://github.com/drmcfee/CueTheCashier-Maximum-Profit/issues). You need a free GitHub account.

**Found a bug?** [Open a bug report](https://github.com/drmcfee/CueTheCashier-Maximum-Profit/issues/new?template=bug_report.md) and include:

1. Your CMP version (`/cmp status`).
2. What you did, what you expected, and what happened instead.
3. Any Lua error text. If errors don't show, type `/console scriptErrors 1`.
4. The debug log, if you can: type `/cmp debug`, do the thing again, then `/cmp log`, **Pause**,
   **Select All**, Ctrl+C, and paste it into the issue.
5. Other addons you use, especially UI replacements.

**Have an idea or a wish?** [Suggest a feature](https://github.com/drmcfee/CueTheCashier-Maximum-Profit/issues/new?template=feature_request.md). Tell us
what you are trying to do in the game, not just the button you want; that helps us find the best fix.

**Just want to say it works (or doesn't)?** That's useful too. Open an issue or comment on the beta
test issue for the feature.

Before opening a new issue, have a quick look whether someone already reported the same thing and add
to that one instead.

## FAQ

**Why does every purchase ask for confirmation?**
WoW Forever blocks addons from buying with a single click. A confirm box is the only way that works.

**My prices are empty after I installed.**
Run a full scan at the auction house first. Prices are saved per server type and faction.

**I don't see the Craft List button.**
Another addon may be covering it. Use the **Queue...** button on the Task List or `/cmp prof queue`,
and tell us which addon it was.

**Does it work on Classic, Season of Discovery or Retail?**
No, only on WoW Forever. It uses Forever's game data and its auction house rules.

**Does it read outside price data?**
Not yet. Everything comes from your own scans and mail. A desktop companion app is planned for later.

## For addon makers

CMP has a public API (`CueTheCashier.API`) for price sources, groups, the Task List and more, and
you can write your own modules. See the API section in
[`CueTheCashier/README.md`](https://github.com/drmcfee/CueTheCashier-Maximum-Profit/blob/HEAD/CueTheCashier/README.md#for-addon-makers-the-api) and `CueTheCashier/API.lua`.

**LibBagStacks-1.0** (in `CueTheCashier/Libs`, loaded with LibStub) finds stacks and free slots in
bags and bank, picks stacks for an exact count, splits safely, fills and trims mails and takes mail
attachments one at a time. Other addons can embed it too (GPL-3).

Pull requests are welcome. Please open an issue first for anything big, so we can talk about it.

## Changelog

See [CHANGELOG.md](https://github.com/drmcfee/CueTheCashier-Maximum-Profit/blob/HEAD/CHANGELOG.md). CueTheCashier was called **CraftMarket** before 0.38.0; the changelog
explains how to bring old saved data over.

## License

CueTheCashier: Maximum Profit is free software under the
[GNU General Public License v3.0](https://github.com/drmcfee/CueTheCashier-Maximum-Profit/blob/HEAD/LICENSE) or later. You may use, share and change it; changed versions
you share must stay open under the same license.

Not made by or affiliated with Blizzard Entertainment. World of Warcraft is a trademark of Blizzard
Entertainment, Inc.
