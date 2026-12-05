# Bags Nasty

A WoW: Forever addon that tells you which quest items to keep and which to dump. Hover an item and it says Keep, Use, Your call, Sell or Trash, and why.

Bags Nasty only advises. It never sells, deletes, equips, uses or mails anything.

## Features

- **A verdict on every quest item.** Your bags, keyring and bank each get Keep, Use, Your call, Sell or Trash, with the reason:
  - **Keep**: a quest in your log needs it, a quest you have not done yet needs it, it belongs to a repeatable or holiday quest, or it still opens something.
  - **Use**: it starts a quest you can still take.
  - **Your call**: Bags Nasty will not decide for you. For gear near your level, a quest far below your level (10 levels by default), a quest your race or class cannot take, or an item that does something no quest explains (its "Use:" text is quoted). Unknown is never treated as safe to toss.
  - **Sell**: grey junk, or an item whose quests are all done and that a vendor buys. With Auctionator, it says "Sell on auction" when the auction house pays clearly more.
  - **Trash**: quest items, and items that only mattered for a quest (a pendant that started it, a letter you were handed), once their quests are done or out of reach for good.
- **Catches the items the game does not call quest items.** Soulbound leftovers like the Pendant of Myzrael, outgrown quest gear and quest-giving letters are judged by their quests, not by their item type.
- **Says where to go.** "Deliver to Owen Thadd (Librarian), Undercity 73.2, 33.6", plus the reputation a quest gives.
- **Knows what pieces make.** Map fragments, card sets and doll pieces follow the quest of what they make. Summoning items say what they summon: the Witherbark Mallet names the Witherbark Goliath, its level and where it is.
- **Safe with class quests.** Class quest items are never Trash, since many cannot be replaced.
- **Learns as you play.** It remembers, per account, which items each quest asked for or handed you, so Forever's own quests are covered once you have done them.
- **Remembers your bank.** Seen each time you open it, per character. A bank you have never opened is "not seen", never "empty".
- **Stays out of the way.** Reads nothing in combat. Tooltip lines go at the bottom of the tooltip.

## Getting started

1. Install Bags Nasty with the CurseForge app. It installs QuestieDB with it.
2. Log in and hover any quest item.
3. Open your bank once on each character so Bags Nasty can see it.

Type `/bn` for a summary, or `/bn export` for the full list.

## Commands

| Command | What it does |
| --- | --- |
| `/bn` | Summary of your bags, quest log and verdicts |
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
[QuestieDB](https://github.com/Questie/QuestieDB), which the CurseForge app installs for you. Installed by hand without it, Bags Nasty still works from your quest log, and quest items it cannot place read Your call instead of being guessed at.

**Why does a quest item say Your call?**
Usually because its quest is far below your level. Turn it in if you pass by, or let it go. Hover the item to see why.

**Why do my cloth and herbs have no verdict?**
This version judges quest items and grey junk. Materials only get a note while a quest in your log asks for them. Gear, consumables and materials come in a later version.

**Does the export include my character's name?**
No. It includes your level, race, class and faction, plus the client version, so a bug report has what it needs.

**Found a bug or have an idea?**
Open an issue on [GitHub](https://github.com/setalias/BagsNasty/issues). `/bn diag` and `/bn export` give you text to paste.

## License

MIT. See [LICENSE](LICENSE) and [THIRD_PARTY_NOTICES.md](THIRD_PARTY_NOTICES.md).
