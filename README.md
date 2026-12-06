# BagsNasty

A WoW: Forever addon that tells you which quest items to keep and which to dump. Hover an item and it says Keep, Use, Maybe, Sell or Trash, and why.

BagsNasty never moves your items. It sells only what you pick at a vendor, and deletes one only when you press Delete & Loot in Pack Yer Bags.

## The five verdicts

| Verdict | When you see it |
| --- | --- |
| **Keep** | A quest in your log needs it, a quest you have not done yet needs it, it belongs to a repeatable or holiday quest, it is a key, an item for your class (soulstones, totems) or a holiday item, or it is a quest reward that still does something (a sleeping bag, a torch). |
| **Use** | It starts a quest you can still take, teaches something you have not learned (a rune, a pet, a mount), or holds loot to open. |
| **Maybe** | It could go either way: gear near your level, a quest that is grey in your quest log, a summon you might want again, a soulbound one-off no quest needs (it says so, whether a vendor buys it and whether it has a use), or a quest item BagsNasty cannot place ("Unknown quest item"). Unknown is never treated as safe to toss. |
| **Sell** | Grey junk, an item whose quests are all done, one only the other faction can turn in, one only another class can use, or one that teaches something you already know, when a vendor buys it. With Auctionator, it says "Sell on auction" when the auction house pays clearly more. |
| **Trash** | Quest items, and items that only mattered for a quest, once their quests are done or out of reach for good, and things you already learned that no vendor buys. |

## Features

### Tooltips that add, never repeat
Each verdict leads with its own icon, then the reason. Quests show as [level] Name in your quest log's colors. One fact per line: the quest, who takes it in, where, and each reputation reward ("+ 250 Undercity rep"). Other quests that use the item are listed under "Also used for:". When BagsNasty has nothing to add, it says "Unknown quest item" instead of repeating the game's text.

### Catches what the game misses
Soulbound leftovers like the Pendant of Myzrael, outgrown quest gear and quest-giving letters are judged by their quests, not by their item type.

### Knows what pieces make
Map fragments, card sets and doll pieces follow the quest of what they make. Summoning items say what they summon and where: the Witherbark Mallet names the Witherbark Goliath, and the Sacred Mallet says its Mallet of Zul'Farrak summons Gahz'rilla.

### Marks on your bag slots
Sell items get a small coin and Trash items a red X, right on their bag slot, so you can spot them without hovering. Keep, Use and Maybe get no mark, except a yellow ? when you can hand the item in right now to an NPC in the zone you are in: its quest is complete in your log, or it is a delivery like a library book. Only when that is certain, never a guess. Works in the game's bags, EllesmereUI Bags (bags and bank) and Baganator.

### Waypoint to the turn-in
Pick a key in Settings > Waypoint: any key, a combination like Alt + W, a modifier on its own, or a modifier with a mouse click like Alt + Left click. Press it while hovering a quest item to set a waypoint on the NPC who takes it in, or the creature it summons. Uses TomTom when installed, otherwise the game's map pin. The key only does this while an item tooltip is up, out of combat; the rest of the time it does its normal job.

### Verdict list
A compact list of everything BagsNasty judged in your bags, keyring and bank, most urgent first: Trash, Sell, Maybe, Use, Keep. The top shows the counts and what clearing it gives you, e.g. "8 slots to free, 1g 20s from vendors" (the minimap tooltip says it too). Each row is the item, its count and where it is when not in your bags, and why. Click a heading to fold that section (Keep starts folded). Hover a row for the item's tooltip, right-click it to always keep it or report it. Items you marked to always keep leave the list. The list stays current as your bags change. Export copies it as text; Close or Esc closes it. Drag it anywhere and size it with the corner grip (text wraps to fit); it keeps that place and size, at a vendor too. Right-click the minimap button or the AddOn Compartment entry, or type `/bn list`.

When you talk to a vendor and have something to sell, the list opens beside the vendor's window and closes with it. While a vendor is open it shows only what you carry, leaving out your bank. Right-click a Sell row to sell every stack of it you carry (never from the bank). Sell on auction rows get no Sell option.

### Always keep
Disagree with a verdict? Right-click the item in the verdict list, or hover it and type `/bn keep`, to always keep it; it then leaves the verdict list. To undo, hover it and type `/bn keep` again, or remove it from the list in Settings > Always keep, which shows every marked item (even ones you no longer carry) with Remove and Clear all. BagsNasty remembers what it said before, so a report shows where it was wrong.

### Pack Yer Bags
Bags full and something good on the corpse? A small window shows what you are trying to loot and the three cheapest junk items in your bags, with their values (vendor price or a recent Auctionator price, whichever is higher). The cheapest is picked for you when it is worth less than the loot. When everything is worth more, the window says so in red and picks nothing, so you decide. Above the buttons, the item you picked (in red) and the loot sit side by side with an arrow between them, each with its value. Press Delete & Loot to delete it and pick up the loot, pick another one first, or press Cancel to leave the loot (it closes the loot window too). Several items on the corpse? Click the loot at the top of the window to switch to the next one. The game's loot window can be dragged by its title too, and opens where you left it. Drag the window anywhere, in or out of combat.

You choose what can be offered: weapons and armor by quality (grey and white by default, green and blue if you turn them on, never epic or better), optionally only inside dungeons and raids; white trade goods and cooking materials; white food, drink, potions and scrolls; and grey junk plus items BagsNasty says to Sell or Trash. Never Pawn upgrades, equipment set pieces, looks you haven't collected, bags, gems, recipes, keys, pets, mounts, or anything BagsNasty says to Keep, Use or Maybe, or that you marked to always keep. Right-click an item in the window to never offer it again; the next one takes its place. Herb and other profession bags are understood: only slots the loot can actually use are offered. Its settings have their own page, PackYerBags under BagsNasty in Options > AddOns, with a window size slider and a preview (or drag the window's corner grip). Turn it off there or with `/bn pack off`.

Loot a quest needs, or a gear upgrade on your Pawn scales (pick one or two in its settings, custom scales included), always gets a choice picked for it. Materials that still give skill points in your professions are never offered. The same window opens when a quest reward, mail or purchase won't fit, to free one slot. Set a key for Delete & Loot in Key Bindings > AddOns > BagsNasty.

### Easy bug reports
`/bn report` (or right-click an item in the list, Report a wrong verdict) gives a short report on one item: what BagsNasty read and why it decided, plus your always-keep marks. Paste it into a [GitHub issue](https://github.com/setalias/BagsNasty/issues/new). Addons can't send anything from the game, so this is how your fixes reach everyone.

### Settings and minimap button
Game Menu > Options > AddOns > BagsNasty, the minimap button (left-click) or the AddOn Compartment. Turn tooltips, bag slot marks, turn-in marks, the list at vendors, low level quests and auction suggestions on or off, hide Questie's quest lines on item tooltips (on by default, since ours cover them), set the waypoint key, name your spec slots, and show or hide the minimap button.

### Safe with class quests
Class quest items are never Trash, since many cannot be replaced.

### Learns as you play
BagsNasty remembers, per account, which items each quest asked for or handed you, so Forever's own quests are covered once you have done them.

### Remembers your bank
Seen each time you open it, per character. A bank you have never opened is "not seen", never "empty".

### A quick welcome
A short tour pops up the first time you log in. `/bn welcome` shows it again.

### Stays out of the way
Reads nothing in combat, and its tooltip lines sit at the bottom of the tooltip. Chat stays quiet: swaps, sales and errors go to a log you can open with `/bn log`.

## Getting started

1. Install BagsNasty with the CurseForge app. It installs QuestieDB with it.
2. Log in and hover any quest item.
3. Open your bank once on each character so BagsNasty can see it.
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
| `/bn keep` | Always keep the last item you hovered (again to undo) |
| `/bn report` | A short report on the last item you hovered, to paste into a bug report |
| `/bn welcome` | The welcome tour again |
| `/bn pack on` / `off` | Pack Yer Bags, the full-bags swap window |
| `/bn tooltip on` / `off` | Verdict lines on item tooltips |
| `/bn spec 1 resto` | Name a spec slot (`/bn spec 2 clear` forgets it) |
| `/bn minimap` | Show or hide the minimap button |
| `/bn diag` | What the game and your other addons report, for bug reports |
| `/bn log` | Swaps, sales and errors (the last 500 lines), as text you can copy |
| `/bn debug on` / `off` | Extra chat messages for troubleshooting |
| `/bn help` | List of commands |

`/bagsnasty` works everywhere `/bn` does.

## FAQ

**Does it delete or sell anything?**
It never moves anything. It sells only when you pick Sell on a row of the verdict list at a vendor, and only that item (the vendor's Buyback tab undoes it). It deletes one item only when your bags are full and you press Delete & Loot (or Delete) in the Pack Yer Bags window, and only the item you picked. Turn Pack Yer Bags off and it never deletes at all.

**Does it need other addons?**
[QuestieDB](https://github.com/Questie/QuestieDB), which the CurseForge app installs for you. Installed by hand without it, BagsNasty still works from your quest log, and quest items it cannot place read Maybe instead of being guessed at. TomTom and Auctionator are optional.

**Why does a quest item say Maybe?**
Usually because its quest is grey in your quest log, too low to be worth much. Turn it in if you pass by, or let it go. Hover the item to see why.

**Why do my cloth and herbs have no verdict?**
BagsNasty judges quest items and grey junk. Materials only get a note while a quest in your log asks for them.

**Does the export include my character's name?**
No. It includes your level, race, class and faction, plus the client version, so a bug report has what it needs.

**Found a bug or have an idea?**
Open an issue on [GitHub](https://github.com/setalias/BagsNasty/issues). For a wrong verdict, hover the item and type `/bn report`; `/bn diag` and `/bn export` give the bigger picture.

## License

MIT. See [LICENSE](LICENSE) and [THIRD_PARTY_NOTICES.md](THIRD_PARTY_NOTICES.md).
