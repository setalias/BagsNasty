# Bags Nasty

A WoW: Forever addon that tells you which quest items to keep and which to dump. Hover an item and it says Keep, Use, Maybe, Sell or Trash, and why.

Bags Nasty only advises. It never sells, deletes, equips, uses or mails anything.

## The five verdicts

| Verdict | When you see it |
| --- | --- |
| **Keep** | A quest in your log needs it, a quest you have not done yet needs it, it belongs to a repeatable or holiday quest, or it still opens something. |
| **Use** | It starts a quest you can still take. |
| **Maybe** | It could go either way: gear near your level, a quest that is grey in your quest log, a quest your race or class cannot take, or an item that does something no quest explains. Unknown is never treated as safe to toss. |
| **Sell** | Grey junk, or an item whose quests are all done and that a vendor buys. With Auctionator, it says "Sell on auction" when the auction house pays clearly more. |
| **Trash** | Quest items, and items that only mattered for a quest, once their quests are done or out of reach for good. |

## Features

### Catches what the game misses
Soulbound leftovers like the Pendant of Myzrael, outgrown quest gear and quest-giving letters are judged by their quests, not by their item type.

### Says where to go
Who takes it in and where, such as "Owen Thadd (Librarian), Undercity 73.2, 33.6", plus the reputation the quest gives ("+ 250 Undercity rep").

### Knows what pieces make
Map fragments, card sets and doll pieces follow the quest of what they make. Summoning items say what they summon: the Witherbark Mallet names the Witherbark Goliath, its level and where to find it.

### Safe with class quests
Class quest items are never Trash, since many cannot be replaced.

### Learns as you play
Bags Nasty remembers, per account, which items each quest asked for or handed you, so Forever's own quests are covered once you have done them.

### Remembers your bank
Seen each time you open it, per character. A bank you have never opened is "not seen", never "empty".

### Settings in one place
Game Menu > Options > AddOns > Bags Nasty, or click the minimap button. Turn tooltips, low level quests and auction suggestions on or off, and name your spec slots.

### Waypoint to the turn-in
Pick a key, or a modifier + mouse click like Alt + Left click, in the settings, then press it while hovering a quest item to set a waypoint on the NPC who takes it (or the creature it summons). Uses TomTom when installed, otherwise the game's own map pin.

### Stays out of the way
Reads nothing in combat, and its tooltip lines sit at the bottom of the tooltip.

## Getting started

1. Install Bags Nasty with the CurseForge app. It installs QuestieDB with it.
2. Log in and hover any quest item.
3. Open your bank once on each character so Bags Nasty can see it.

Type `/bn` for a summary, or `/bn export` for the full list.

## Commands

| Command | What it does |
| --- | --- |
| `/bn` | Summary of your bags, quest log and verdicts |
| `/bn options` | Open the settings panel |
| `/bn minimap` | Show or hide the minimap button |
| `/bn list` | Table of every verdict, most urgent first (or right-click the minimap button) |
| `/bn way` | Waypoint for the last item you hovered |
| `/bn export` | Every verdict, then a copyable list of your bags, bank and quests |
| `/bn tooltip on` / `off` | Verdict lines on item tooltips |
| `/bn spec 1 resto` | Name a spec slot (`/bn spec 2 clear` forgets it) |
| `/bn diag` | What the game and your other addons report, for bug reports |
| `/bn debug on` / `off` | Extra chat messages for troubleshooting |
| `/bn help` | List of commands |

`/bagsnasty` works everywhere `/bn` does.

## FAQ

**Does it delete or sell anything?**
No. It only advises.

**Does it need other addons?**
[QuestieDB](https://github.com/Questie/QuestieDB), which the CurseForge app installs for you. Installed by hand without it, Bags Nasty still works from your quest log, and quest items it cannot place read Maybe instead of being guessed at.

**Why does a quest item say Maybe?**
Usually because its quest is grey in your quest log, too low to be worth much. Turn it in if you pass by, or let it go. Hover the item to see why.

**Why do my cloth and herbs have no verdict?**
This version judges quest items and grey junk. Materials only get a note while a quest in your log asks for them. Gear, consumables and materials come in a later version.

**Does the export include my character's name?**
No. It includes your level, race, class and faction, plus the client version, so a bug report has what it needs.

**Found a bug or have an idea?**
Open an issue on [GitHub](https://github.com/setalias/BagsNasty/issues). `/bn diag` and `/bn export` give you text to paste.

## License

MIT. See [LICENSE](LICENSE) and [THIRD_PARTY_NOTICES.md](THIRD_PARTY_NOTICES.md).
