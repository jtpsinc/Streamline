# Streamline

A World of Warcraft: Forever addon (interface 16001) that cuts out the tedious clicking around questing
and inventory. It only does things a player would click anyway. It never moves your character, fights,
or plays the game for you.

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

### Inventory
| Feature | On by default | What happens |
|---|---|---|
| Sell junk | Yes | Sells all gray items when you open a vendor. |
| Auto-repair | Yes | Repairs everything at vendors that repair. |
| Guild repairs | Yes | Uses guild funds first when your guild allows it, then your own gold. |
| Faster auto-loot | Yes | Grabs loot instantly when auto-loot is on. |
| Full-bag warning | Yes | Warns once when you're down to 3 free slots (adjustable). |
| Bag sort | Command | `/sl sort` uses the game's own bag sort. |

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

## License

MIT. See [LICENSE](LICENSE).
