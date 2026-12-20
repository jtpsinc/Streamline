# Streamline

A World of Warcraft: Forever addon (interface 16001) that cuts out the tedious clicking around questing
and inventory, tells you which loot to keep or drop, tracks items across your characters, alerts you to
rares, and tracks your play stats. It only does things a player would click
anyway. It never moves your character, fights, or plays the game for you.

**Hold Shift** while talking to an NPC or opening a vendor to pause Streamline for that moment, for
example to read a quest's story text.

## What it does

### Questing
| Feature | On by default | What happens |
|---|---|---|
| Accept quests | Yes | Accepts a quest as soon as its text opens. |
| Turn in quests | Yes | Completes finished quests. Stops when you must pick a reward or pay gold. |
| Pick quests from NPC dialog | Yes | Opens finished quests first, then new ones, without clicking through dialog. |
| Ignore gray quests | Yes | Skips quests too low level to be worth much experience. |
| Quest-done alert | Yes | Message and sound the moment a quest's objectives are done. |
| Best-value reward | Yes | When you must choose a reward, says which sells for the most. You still choose. |
| Quest item button | Yes | A button appears for quest items you can use ("use the totem near the camp"), so you don't dig through bags. Bind keys in **Key Bindings > AddOns > Streamline**; move it with `/sl move`. It can't change mid-fight, so it updates after combat. |

### Inventory
| Feature | On by default | What happens |
|---|---|---|
| Sell junk | Yes | Sells all gray items when you open a vendor. |
| Auto-repair | Yes | Repairs everything at vendors that repair. |
| Guild repairs | Yes | Uses guild funds first when your guild allows it, then your own gold. |
| Faster auto-loot | Yes | Grabs loot instantly when auto-loot is on. |
| Full-bag warning | Yes | Warns once when you're down to 3 free slots (adjustable). |
| Bag sort | Command | `/sl sort` uses the game's own bag sort. |
| Auto-restock | Yes, once you add items | Tops up items on your restock list whenever a vendor sells them, for example `/sl restock add [Refreshing Spring Water] 20`. Shift-click an item to put its link in chat. The list is per character; it buys only what you can afford. |
| Alt tracker | Yes | Item tooltips show how many each of your characters has in bags and bank. `/sl alts` lists every character's gold and level. Log in to each character once, and open their bank once, to record them. |

### Loot advice
When you loot an enemy (or a chest), Streamline says in chat what to do with each item:

| Advice | When |
|---|---|
| **EQUIP** | Gear you can use with a higher item level than what you're wearing in that slot (or the slot is empty). For rings, trinkets and one-handers it compares against the weaker of your two. |
| **KEEP** | Quest items, consumables, crafting materials, recipes, ammo, bags, items vendors won't buy, and upgrades you're not high enough level for yet. |
| **AUCTION** | Uncommon (green) or better items that aren't an upgrade but are Bind on Equip, so other players may buy them. |
| **SELL** | Gear that isn't an upgrade or that you can't use, and plain vendor items. Gray junk is summed up in one line and sold automatically. |
| **DROP** | Gray junk or low-value items when your bags are nearly full. |

If your bags are full and you've looted something worth keeping, it points out the cheapest gray or white
item in your bags that you could drop. **It only advises: it never deletes or moves anything.**

Upgrades are judged by item level, which is a good rule of thumb while leveling but doesn't know which
stats suit your class or spec, so check the tooltip before swapping.

### Alerts
| Feature | On by default | What happens |
|---|---|---|
| Rare alert | Yes | Big on-screen message and a sound when a rare or rare-elite enemy shows up on a nameplate, as your target or under your mouse, or when a rare or treasure appears on your minimap. Each alerts once per 5 minutes. Turn on enemy nameplates (default key **V**) to catch more. |

A death recap was added in 1.3.0 and removed in 1.3.1: WoW: Forever blocks addons from reading the
combat log, which a death recap needs.

### Stats
Type `/sl stats` (or click **Open stats window** in the options) for a window showing **this session**
and **all time** for the character you're on:

- **Your play:** time played, experience gained, experience per hour, time to next level, levels gained,
  gold earned and spent, net gold per hour, quests completed, quests per hour, kills (those that gave
  experience) and deaths.
- **What Streamline did for you:** quests it accepted and turned in, dialog clicks it skipped, junk sold
  and the gold it brought in, repair costs (your gold and guild gold), items fast-looted, loot advice
  given, upgrades spotted, items restocked and their cost, rares and treasures spotted, duels declined,
  and an estimate of clicks saved.

A session starts when you log in or `/reload`; `/sl stats session` starts a fresh one, for example at the
start of a farming run. Stats stay on your PC (in the game's `WTF` folder) and are never sent anywhere.
All-time stats count from when you installed this version, so they start at zero.

### Other
| Feature | On by default | What happens |
|---|---|---|
| Decline duels | No | Turns down duel requests. |
| Fewer chat messages | No | Hides routine messages; warnings still show. |

## Settings

Open **Esc > Options > AddOns > Streamline**, or type `/sl`. Every feature has a checkbox; hover one to
see what it does.

## Commands

| Command | What it does |
|---|---|
| `/sl` | Open the options panel |
| `/sl stats` | Show or hide the stats window |
| `/sl stats session` | Start a fresh stats session (all-time stats are kept) |
| `/sl stats reset` | Erase this character's all-time stats (asks you to confirm) |
| `/sl restock add [item] 20` | Keep 20 of an item stocked (item link, name or ID) |
| `/sl restock remove [item]` | Stop restocking an item |
| `/sl restock list` | Show your restock list |
| `/sl alts` | Gold, level and last update for each of your characters on this realm |
| `/sl alts forget Name` | Stop tracking a character |
| `/sl move` | Unlock the quest item button to drag it; type it again to lock |
| `/sl sort` | Sort your bags |
| `/sl sell` | Sell gray junk now (a vendor must be open) |
| `/sl bagwarn 5` | Warn when you have 5 or fewer free bag slots |
| `/sl toggle autoAccept` | Turn one option on or off (`/sl status` lists the names) |
| `/sl status` | Show every option and your free bag slots |
| `/sl reset` | Put every option back to its default |
| `/sl help` | List the commands in chat |

`/streamline` works anywhere `/sl` does.

## Installing

1. On this GitHub page, click **Code > Download ZIP** and unzip it.
2. The unzipped folder is called `Streamline-main`. **Rename it to `Streamline`**, because WoW only loads
   an addon whose folder name matches its `.toc` file.
3. Move it to `World of Warcraft\_forever_\Interface\AddOns\`, so you end up with
   `...\AddOns\Streamline\Streamline.toc`.
4. Restart the game or type `/reload`, then make sure Streamline is ticked in the AddOns list on the
   character select screen.

If it shows as "out of date" after a game patch, tick **Load out of date AddOns**, or change the
`## Interface:` number in `Streamline.toc` to the new version.

## Troubleshooting

If the game says Streamline was **blocked from an action only available to the Blizzard UI**, find out
which action: type `/console taintLog 1`, `/reload`, do whatever caused it again, then log out. The file
`World of Warcraft\_forever_\Logs\taint.log` names the blocked function. Please open an issue with it.
Type `/console taintLog 0` afterwards to stop logging.

## License

MIT. See [LICENSE](LICENSE).
