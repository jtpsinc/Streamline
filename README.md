# Streamline

A World of Warcraft: Forever addon (interface 16001) that cuts out the tedious clicking around questing
and inventory, tells you which loot to keep or drop, tracks items and auction prices across your
characters, alerts you to rares and missing buffs, helps you get around, and tracks your play stats. It only does things a player would click
anyway. It never moves your character, fights, or plays the game for you.

**Hold Shift** while talking to an NPC or opening a vendor to pause Streamline for that moment, for
example to read a quest's story text.

**Everything works by clicking.** Click the gear button on the edge of the minimap to open the Streamline
window. Its **Tools** page has a button for everything you can ask Streamline to do, and shows the answer
right there. Its **Switches** page turns each feature on or off. Chat commands do the same things if you
prefer typing. See [The Streamline window](#the-streamline-window).

## What it does

### Questing
| Feature | On by default | What happens |
|---|---|---|
| Accept quests | Yes | Accepts a quest as soon as its text opens. |
| Turn in quests | Yes | Completes finished quests. Stops when you must pick a reward or pay gold. |
| Pick quests from NPC dialog | Yes | Opens finished quests first, then new ones, without clicking through dialog. |
| Ignore gray quests | Yes | Leaves quests too low level to be worth much experience for you to accept yourself. |
| Quest-done alert | Yes | Message and sound the moment a quest's objectives are done. |
| Best-value reward | Yes | When you must choose a reward, says which sells for the most. You still choose. |
| Quest item button | Yes | A button appears for quest items you can use ("use the totem near the camp"), so you don't dig through bags. Bind keys in **Key Bindings > AddOns > Streamline**; move it with `/sl move`. It can't change mid-fight, so it updates after combat. |
| Group quest finder | Yes | When someone in a chat channel mentions a quest you have, shows their message with a **[Whisper]** link so you can team up. |
| Where to go | Yes | When you accept a quest, chat says where to go: zone, coordinates, distance and direction, with a **[Point the arrow]** link. When its objectives are done, it says where to turn it in. `/sl where` lists every quest, nearest first. Switch: **Say where to go for quests**. |
| Quest arrow | Yes | The arrow at the top of the screen points to each quest you accept, then to where you turn it in, then to the nearest quest you have left. It never replaces a waypoint or quest you picked yourself. Switch: **Point the arrow at quests for you**. |
| Click a quest | Yes | Click a quest in the list on your screen, in the quest log or on the map, and the arrow points to it. The round icon next to a quest moves the arrow without opening the map. Putting a pin on the map works too. Switch: **Click a quest to point the arrow at it**. |
| Quest card | Yes | A small card for 20 seconds with what to do, where to go, the quest's own written directions ("head south past the bridge", English game only) and who gave it to you. Drag it to move it. Clicking a quest's name in chat brings it back. Switch: **Quest card for new and finished quests**. |
| Quest log details | Yes | Point at a quest in your quest log to see the same. Switch: **Show where to go in the quest log**. |
| Quest list | Button or command | `/sl quests` lists your quests by zone, best experience first, with level colors, rewards and which are ready to turn in. |
| Quest time left | Yes | Times how long each step of a quest takes you, then shows a bar with about how long the rest will take. `/sl quests` shows it for every quest with an estimate. It needs a few steps of progress first, and does not include travel. Drag the bar to move it. Two switches: **Learn how long quests take** (the timing) and **Quest time-left bar**. |
| Session goals | Button or command | `/sl goal 30` (level) or `/sl goal gold 100` shows a progress bar with an estimated time at your current pace. `/sl goal clear` removes it. Drag the bar to move it. Hide it with **Session goal bar**; the goal is kept. |

### Inventory
| Feature | On by default | What happens |
|---|---|---|
| Sell junk | Yes | Sells all gray items when you open a vendor. Closing the vendor or turning this off stops a sale that's under way; one you started with `/sl sell` only stops when the vendor closes. |
| Auto-repair | Yes | Repairs everything at vendors that repair. |
| Guild repairs | Yes | Uses guild funds first when your guild allows it, then your own gold if part of the bill is still there after a second and a half. |
| Faster auto-loot | Yes | Grabs loot instantly when auto-loot is on. |
| Full-bag warning | Yes | Warns once when you're down to 3 free slots (adjustable). |
| Bag sort | Button or command | `/sl sort` uses the game's own bag sort. |
| Auto-restock | Yes, once you add items | Tops up items on your restock list whenever a vendor sells them, for example 20 water. On the **Tools** page, drag an item onto the square, pick how many and add it. The list is per character; it buys only what you can afford, and reports and counts only what reaches your bags. |
| Alt tracker | Yes | Item tooltips show how many each of your characters has in bags and bank. `/sl alts` lists every character's gold and level. Log in to each character once, and open their bank once, to record them. Two switches: **Remember your characters' gold and items** (recording) and **Show alts' item counts in tooltips**. |
| Mail helper | Yes | A **Collect all** button at the mailbox takes every attached gold and item. Cash-on-delivery mail is skipped. Something that won't come out is tried three times, then left in the mailbox. Letters with no text disappear once emptied, as with the game's own mail. Hidden if your game already has an Open All button. |
| Auction prices | Yes | Remembers the lowest price of items you see while browsing the auction house, and shows it in item tooltips and in loot advice. Two switches: **Remember auction prices** (recording) and **Show auction prices in tooltips**. |
| Profession shopping list | Command | With a profession window open, `/sl shopping` lists the recipes that can still raise your skill (orange, then yellow), the materials each needs, how many you have, and how many your other characters have. The total at the end counts materials that several recipes share. |

### Loot advice
When you loot an enemy (or a chest), Streamline says in chat what to do with each item:

| Advice | When |
|---|---|
| **EQUIP** | Gear you can use with a higher item level than what you're wearing in that slot (or the slot is empty). For rings and trinkets it compares against the weaker of your two, and for one-handers too if you can use a weapon in each hand. |
| **KEEP** | Quest items, consumables, crafting materials, recipes, ammo, bags, items vendors won't buy, and upgrades you're not high enough level for yet. |
| **AUCTION** | Uncommon (green) or better items that aren't an upgrade but are Bind on Equip, so other players may buy them. |
| **SELL** | Gear that isn't an upgrade or that you can't use, and plain vendor items. Gray junk is summed up in one line and sold automatically. |
| **DROP** | Gray junk or low-value items when your bags are nearly full. Never gear, quest items or anything on your restock list. |

If your bags are full and you've looted something worth keeping, it points out the cheapest gray or white
item in your bags that you could drop, leaving out gear, quest items and supplies. If nothing is safe to
drop, it suggests a vendor. That has its own switch, **Say what to drop when bags are full**.
**It only advises: it never deletes or moves anything.**

Upgrades are judged by item level, which is a good rule of thumb while leveling but doesn't know which
stats suit your class or spec, so check the tooltip before swapping.

### Alerts
| Feature | On by default | What happens |
|---|---|---|
| Rare alert | Yes | Big on-screen message and a sound when a rare or rare-elite enemy shows up on a nameplate, as your target or under your mouse, or when a rare or treasure appears on your minimap. Each alerts once per 5 minutes. Turn on enemy nameplates (default key **V**) to catch more. Two switches: **Rare enemy nearby** and **Treasure on your minimap**. |
| Buff and pet reminder | Yes | Out of combat, a line near the top of the screen lists long-lasting self-buffs your class knows but doesn't have up (Demon Skin, Arcane Intellect, Power Word: Fortitude...), and reminds warlocks and hunters to summon their pet. Two switches: **Missing buffs** and **Missing pet**. |
| Old spell rank warning | Yes | Tells you when a spell on your action bars is an old rank and the highest rank you know isn't on any bar, with the bar and button to replace. It checks when you log in, learn spells or change your bars, and mentions each one once per session. Keeping a low rank on purpose is fine as long as the highest is on a bar too. Bars you've hidden aren't checked for old ranks, and spells inside macros are left alone. `/sl ranks` lists them any time. It never changes your bars. |
| Trainer reminder | Yes | Remembers what your class, riding and weapon trainers teach when you visit them. When you level up, says what you can learn, from whom and what it costs, with a link that points the arrow there. It never trains anything for you. Switch: **New spells at your trainer**. |
| Gear and supplies check | Yes | Warns when your most worn item is down to 25% or something breaks, and when you have fewer than 5 food or water or fewer than 200 ammo. It says each thing once until you fix it, and reminds you when you leave an inn or city. Food, water and ammo only count once you've carried enough of them before. Two switches: **Gear close to breaking** and **Low on food, water or ammo**. |

A death recap was added in 1.3.0 and removed in 1.3.1, because it read the combat log, which WoW: Forever
blocks for addons.

### Travel
| Feature | On by default | What happens |
|---|---|---|
| Coordinates | Yes | Your map coordinates under the minimap. |
| Waypoint arrow | Yes, once you have a quest or set one | A large arrow at the top of the screen shows which way to go and how many yards are left. It turns as you turn: green and pointing up is straight ahead, yellow is to your side, red is behind you. It points to your quests, a pin you put on the map, a spot you marked with **Mark this spot**, or coordinates with `/sl way 45.2 67.8 Inn`. Places other than quests clear themselves when you arrive. Drag the arrow to move it, and right-click it to clear it. Hidden inside dungeons, where the game hides map positions. Hide it with **Waypoint arrow at the top of the screen**; the waypoint is kept. |
| Flight timer | Yes | Learns how long each flight route takes, then shows a countdown bar the next time you fly that route. |
| Arrow to your body | Yes | When you die and release your spirit, the arrow points to your body, then goes back to your quest or waypoint once you're alive. Switch: **Point the arrow at your body when you die**. |

### Social
| Feature | On by default | What happens |
|---|---|---|
| Player notes | Yes | Target a player and use the note buttons on the **Tools** page, or type `/sl note Name great tank`. The note shows in that player's tooltip and in chat when they join your group. `/sl notes` lists them; `/sl unnote Name` removes one. Notes are kept per realm: for someone from another realm, type `Name-Realm` with no spaces in the realm. Notes from before 1.9.2 didn't save the realm, so they're kept and shown as older notes. Two switches: **Show player notes in tooltips** and **Someone you've noted joins your group**. |

### Stats
Click **Stats window** on the **Tools** page (or type `/sl stats`) for a window showing **this session**
and **all time** for the character you're on:

- **Your play:** time played, experience gained, experience per hour, time to next level, levels gained,
  gold earned and spent, net gold per hour, quests completed, quests per hour, kills (those that gave
  experience), deaths, average time per quest, and about how long your current quest has left.
- **Combat:** attacks used, attacks per kill, fights, average fight length, damage done, damage per second
  and damage taken. Attacks are spells, abilities and wand, bow or gun shots; plain melee swings cannot be
  counted. Damage comes from the game's own damage meter and updates after each fight. If it says
  "meter off", type `/console damageMeterEnabled 1`.
- **Performance (right now):** frames per second and the session average, time per frame, CPU time used by
  all your addons and by Streamline (with their share of the game's time), memory used by all your addons
  and by Streamline, and your graphics card's name. The game does not share total CPU, graphics card or
  memory use with addons; for those, press Windows+G and open the Performance widget.
  A small line on screen shows the main numbers all the time: hover it for the rest, drag it to move it,
  or turn it off with **Performance line on screen** in the options.
- **What Streamline did for you:** quests it accepted and turned in, dialog clicks it skipped, junk sold
  and the gold it brought in, repair costs (your gold and guild gold), items fast-looted, loot advice
  given, upgrades spotted, items restocked and their cost, rares and treasures spotted, gold collected
  from mail, flights timed, duels declined, and an estimate of clicks saved.

Two switches in the **Stats** section of the options control the counting: **Track your play for the stats
window** and **Count attacks, fights and damage**. With tracking off, the window keeps what it has but stops
adding to it, and that time isn't counted as time played. The session goal bar and the performance line have
their own switches under **On your screen**.

A session starts when you log in or `/reload`; `/sl stats session` starts a fresh one, for example at the
start of a farming run. Stats stay on your PC (in the game's `WTF` folder) and are never sent anywhere.
All-time stats count from when you installed this version, so they start at zero.

### Other
| Feature | On by default | What happens |
|---|---|---|
| Decline duels | No | Turns down duel requests. |
| Big messages on screen | Yes | Shows alerts in large text on screen. Off, they show only in chat. |
| Alert sounds | Yes | Plays a sound with quest, rare, treasure, quest chat and goal alerts. |
| Fewer chat messages | No | Hides routine messages; warnings still show. |
| Minimap button | Yes | A gear button on the edge of the minimap. Click it to open the Streamline window (click again to close it), right-click it to show or hide the stats window, and drag it to move it around the minimap. Hide it with the **Minimap button** switch. |

## The Streamline window

Click the gear button on the minimap, or type `/sl`. It works during a fight too. The same window is under
**Esc > Options**, on the **AddOns** tab, and Streamline is in the game's own addon menu on the minimap.

The **Tools** page has a button for everything, and the box at the bottom shows the answer:

- **Show me:** where to go for each quest, your quest list, new spells at your trainer, gear and supplies, old
  spell ranks, attacks, performance, your characters, profession help, player notes, your restock list and the
  stats window. Words in [brackets] can be clicked, such as a quest's name, **Point the arrow** or **Remove**.
- **Arrow:** point it at the nearest quest or your trainer, mark the spot you're standing on, or clear it.
- **Do it now:** sort your bags, sell gray junk, move the quest item button, start a new stats session or erase
  your stats (that one takes two clicks).
- **Goal**, **Restock at vendors**, **Note about your target** and the bag warning: pick with **-** and **+**,
  drag an item onto the square, or click a ready-made note.

## Turning features on and off

Every feature has its own switch, and changes take effect right away, with no reload.

- **On the Switches page:** click a feature to turn it on or off, and hover it to see what it does. What
  Streamline does for you is on the left; what it shows you (bars, buttons, tooltips and alerts) is on the right.
  A gray name means it does nothing until another feature is on; hover it to see which. If the list is
  longer than the window, scroll it.
- **Everything at once:** **Turn everything off** (or `/sl off`) switches every feature off and remembers
  which ones you had on. Click it again (it then says **Turn everything back on**), or type `/sl on`, to
  put them back. It leaves the minimap button, **Big messages on screen**, **Alert sounds** and **Fewer
  chat messages** as they are. **Put back defaults** returns every option to how it was when you installed
  Streamline.
- **From chat:** `/sl status` lists every option with a number. `/sl toggle 3` switches option 3, and
  `/sl off 3` or `/sl on 3` turns it off or on. A word from the option's name works too, such as `/sl off coordinates`.

Turning a feature off doesn't erase anything it saved. Stats, alt data, auction prices, notes, flight
times, your goal and your waypoint are all kept for when you turn it back on. The buttons on the Tools page only do
something when you click them, so they have no switch.

## Sharing screenshots and files

Before taking a screenshot or streaming, turn off **Show player notes in tooltips** (under
**Tooltips**) and **Someone you've noted joins your group** (under **Alerts**). Check chat for earlier
notes and close any tooltips or lists showing character names, realms or gold. Turning these off keeps
your saved notes.

Keep your WoW `WTF` folder private. Its `SavedVariables` folders can contain character
names, inventory and notes about other players. When reporting a bug, share only the
relevant error text and remove account names and personal file paths first.

## Commands

You never need these: the Streamline window has a button for each. They're here if you prefer typing.

| Command | What it does |
|---|---|
| `/sl` | Open the Streamline window (or click the gear button on the minimap) |
| `/sl stats` | Show or hide the stats window |
| `/sl stats session` | Start a fresh stats session (all-time stats are kept) |
| `/sl stats reset` | Erase this character's all-time stats (asks you to confirm) |
| `/sl restock add [item] 20` | Keep 20 of an item stocked (item link, name or ID) |
| `/sl restock remove [item]` | Stop restocking an item |
| `/sl restock list` | Show your restock list |
| `/sl alts` | Gold, level and last update for each of your characters on this realm |
| `/sl alts forget Name` | Stop tracking a character |
| `/sl move` | Unlock the quest item button to drag it; type it again to lock |
| `/sl quests` | Your quests by zone with experience and gold rewards, and about how long each will take |
| `/sl where` | Where to go for every quest, nearest first |
| `/sl where wolves` | What to do and where to go for one quest (part of its name) |
| `/sl attacks` | Attacks by spell, fights and damage this session |
| `/sl perf` | Frame rate, addon CPU and memory use, and your graphics card |
| `/sl goal 30` / `/sl goal gold 100` / `/sl goal clear` | Set or clear a session goal |
| `/sl way 45.2 67.8 [note]` / `/sl way clear` | Set or clear the waypoint arrow |
| `/sl note Name text` / `/sl unnote Name` / `/sl notes` | Write, remove or list player notes (`target` works as a name; use `Name-Realm` for other realms) |
| `/sl shopping` | With a profession open: skill-up recipes and the materials you need |
| `/sl ranks` | Spells on your action bars that you know a higher rank of |
| `/sl train` | What you can learn from the trainers you've visited, and what it costs |
| `/sl check` | How worn your gear is, and how much food, water and ammo you have |
| `/sl sort` | Sort your bags |
| `/sl sell` | Sell gray junk now (a vendor must be open) |
| `/sl bagwarn 5` | Warn when you have 5 or fewer free bag slots |
| `/sl status` | Every option with its number, whether it's on, and your free bag slots |
| `/sl toggle 3` | Switch option 3 on or off (a word from its name works too: `/sl toggle coordinates`) |
| `/sl off 3` / `/sl on 3` | Turn option 3 off or on |
| `/sl off` / `/sl on` | Turn everything off, then back on the way you had it |
| `/sl reset` | Put every option back to its default |
| `/sl help` | List the commands in chat |

`/streamline` works anywhere `/sl` does.

## Installing

1. On this GitHub page, click **Code > Download ZIP** and unzip it.
2. The unzipped folder is called `Streamline-main`. **Rename it to `Streamline`**, because WoW only loads
   an addon whose folder name matches its `.toc` file.
3. Move it to `World of Warcraft\_forever_\Interface\AddOns\`, so you end up with
   `...\AddOns\Streamline\Streamline.toc`.
4. Restart the game (after an update too: `/reload` doesn't load new files), then make sure Streamline is ticked in the AddOns list on the
   character select screen.

If it shows as "out of date" after a game patch, tick **Load out of date AddOns**, or change the
`## Interface:` number in `Streamline.toc` to the new version.

## Troubleshooting

If the **minimap button** is missing, type `/sl on minimap`. If it's hidden behind another button, drag it
along the edge of the minimap.

If the game says Streamline was **blocked from an action only available to the Blizzard UI**, find out
which action: type `/console taintLog 1`, `/reload`, do whatever caused it again, then log out. The file
`World of Warcraft\_forever_\Logs\taint.log` names the blocked function. Please open an issue with it.
Type `/console taintLog 0` afterwards to stop logging.

## License

MIT. See [LICENSE](LICENSE).
