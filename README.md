# Bags Nasty

A WoW: Forever addon that tells you which quest items to keep and which to dump. Hover an item and it says Keep, Use, Maybe, Sell or Trash, and why.

Bags Nasty only suggests: it never sells, deletes, or moves.

## The five verdicts

| Verdict | When you see it |
| --- | --- |
| **Keep** | A quest in your log needs it, a quest you have not done yet needs it, it belongs to a repeatable or holiday quest, it is a key, an item for your class (soulstones, totems) or a holiday item, or it is a quest reward that still does something (a sleeping bag, a torch). |
| **Use** | It starts a quest you can still take, teaches something you have not learned (a rune, a pet, a mount), or holds loot to open. |
| **Maybe** | It could go either way: gear near your level, a quest that is grey in your quest log, a summon you might want again, a soulbound one-off no quest needs (it says so, whether a vendor buys it and whether it has a use), or a quest item Bags Nasty cannot place ("Unknown quest item"). Unknown is never treated as safe to toss. |
| **Sell** | Grey junk, an item whose quests are all done, one only the other faction can turn in, one only another class can use, or one that teaches something you already know, when a vendor buys it. With Auctionator, it says "Sell on auction" when the auction house pays clearly more. |
| **Trash** | Quest items, and items that only mattered for a quest, once their quests are done or out of reach for good, and things you already learned that no vendor buys. |

## Features

### Tooltips that add, never repeat
Each verdict leads with its own icon, then the reason. Quests show as [level] Name in your quest log's colors. One fact per line: the quest, who takes it in, where, and each reputation reward ("+ 250 Undercity rep"). Other quests that use the item are listed under "Also used for:". When Bags Nasty has nothing to add, it says "Unknown quest item" instead of repeating the game's text.

### Catches what the game misses
Soulbound leftovers like the Pendant of Myzrael, outgrown quest gear and quest-giving letters are judged by their quests, not by their item type.

### Knows what pieces make
Map fragments, card sets and doll pieces follow the quest of what they make. Summoning items say what they summon and where: the Witherbark Mallet names the Witherbark Goliath, and the Sacred Mallet says its Mallet of Zul'Farrak summons Gahz'rilla.

### Waypoint to the turn-in
Pick a key in Settings > Waypoint: any key, a combination like Alt + W, a modifier on its own, or a modifier with a mouse click like Alt + Left click. Press it while hovering a quest item to set a waypoint on the NPC who takes it in, or the creature it summons. Uses TomTom when installed, otherwise the game's map pin. The key only does this while an item tooltip is up, out of combat; the rest of the time it does its normal job.

### Verdict list
A table of everything Bags Nasty judged in your bags, keyring and bank, most urgent first: Trash, Sell, Maybe, Use, Keep. Click a heading to fold that section (Keep starts folded). Hover a row for the item's tooltip. Buttons for Export as text, Rescan and Settings. Right-click the minimap button or the AddOn Compartment entry, or type `/bn list`.

### Settings and minimap button
Game Menu > Options > AddOns > Bags Nasty, the minimap button (left-click) or the AddOn Compartment. Turn tooltips, low level quests and auction suggestions on or off, hide Questie's quest lines on item tooltips (on by default, since ours cover them), set the waypoint key, name your spec slots, and show or hide the minimap button.

### Safe with class quests
Class quest items are never Trash, since many cannot be replaced.

### Learns as you play
Bags Nasty remembers, per account, which items each quest asked for or handed you, so Forever's own quests are covered once you have done them.

### Remembers your bank
Seen each time you open it, per character. A bank you have never opened is "not seen", never "empty".

### Stays out of the way
Reads nothing in combat, and its tooltip lines sit at the bottom of the tooltip.

## Getting started

1. Install Bags Nasty with the CurseForge app. It installs QuestieDB with it.
2. Log in and hover any quest item.
3. Open your bank once on each character so Bags Nasty can see it.
4. Optional: pick a waypoint key in Settings > Waypoint.

Type `/bn` for a summary, or `/bn list` for the verdict list.

## Commands

| Command | What it does |
| --- | --- |
| `/bn` | Summary of your bags, quest log and verdicts |
| `/bn options` | Open the settings |
| `/bn list` | The verdict list (or right-click the minimap button) |
| `/bn export` | Every verdict, then your bags, bank and quests, as text you can copy |
| `/bn way` | Waypoint for the last item you hovered (for macros) |
| `/bn tooltip on` / `off` | Verdict lines on item tooltips |
| `/bn spec 1 resto` | Name a spec slot (`/bn spec 2 clear` forgets it) |
| `/bn minimap` | Show or hide the minimap button |
| `/bn diag` | What the game and your other addons report, for bug reports |
| `/bn debug on` / `off` | Extra chat messages for troubleshooting |
| `/bn help` | List of commands |

`/bagsnasty` works everywhere `/bn` does.

## FAQ

**Does it delete or sell anything?**
No. It only suggests: it never sells, deletes, or moves.

**Does it need other addons?**
[QuestieDB](https://github.com/Questie/QuestieDB), which the CurseForge app installs for you. Installed by hand without it, Bags Nasty still works from your quest log, and quest items it cannot place read Maybe instead of being guessed at. TomTom and Auctionator are optional.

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
