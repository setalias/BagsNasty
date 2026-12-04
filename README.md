# Bags Nasty | Quest & Item Cleanup

**Know what to keep. Dump the rest.**

Bags Nasty is a World of Warcraft: Forever addon that looks at everything your character carries
and works out what each item is still good for: an active quest, a quest you have not done yet, a
profession, a reserve you set, or nothing at all. Every answer comes with its reasons and how sure
it is, and you can override any of it.

Bags Nasty only advises. It never sells, deletes, equips, uses or mails anything.

## What this version does

Version 1.0.0 judges quest items and grey junk. Gear, consumables and materials get no verdict
yet; they come in later versions.

- **Verdicts.** Each quest item in your bags, keyring and bank gets Keep, Use, Your call, Sell or
  Trash, with the reason and how sure Bags Nasty is:
  - **Keep**: a quest in your log needs it, a quest you have not done yet needs it, it belongs to
    a repeatable or holiday quest, or it still opens something (keys, attunements).
  - **Use**: it starts a quest you can still take.
  - **Your call**: Bags Nasty will not decide for you. For gear near your level, a quest far
    below your level (10 levels by default), a quest your race or class cannot take, an item no
    quest explains but that does something (its "Use:" text is quoted), or when Bags Nasty
    cannot be sure. Unknown is never treated as safe to toss.
  - **Sell**: grey junk, or a soulbound item whose quests are all done and that a vendor buys.
    With Auctionator's recent prices, it says when the auction house pays clearly more.
  - **Trash**: quest items, and items that only existed for a quest (a pendant that started it,
    a letter you were handed), once their quests are done or out of reach for good. Quest gear
    counts once it is soulbound and 10 or more levels below you. Crafting materials never do.
- **No verdict yet.** One-off items that no quest explains and that do nothing obvious say so
  on the tooltip and in the export, instead of staying silent.
- **Tooltips.** Hover an item to see the verdict, why, whether it is in your bank, who takes it in
  (for example "Deliver to Owen Thadd (Librarian), Undercity 73.2, 33.6") and the reputation it
  gives, when known.
- `/bn` gives a short summary with the verdict counts.
- `/bn export` opens a window with every verdict, then every stack in your bags, keyring and bank
  and your quest log. The text is selected, so Ctrl+C copies it.
- The game only shows an addon your bank while the bank window is open. Bags Nasty remembers
  what it saw each time you open it, per character, and says when it was seen. Until you open
  your bank once, it says so rather than treating the bank as empty.
- `/bn diag` lists which game functions exist on your client, how the last scan went, the quest
  data state, your spec slots, and whether QuestieDB, Auctionator, Pawn and Baganator are
  installed.

Quest knowledge comes from [QuestieDB](https://github.com/Questie/QuestieDB), read through its
public API while you play. The CurseForge app installs it with Bags Nasty. Bags Nasty also learns
from your own quest log: it remembers, per account, which items each quest asked for or handed
you, so Forever's own quests (and players without QuestieDB) are covered once you have done them.
Without QuestieDB, quest items you are not questing for read Your call.

Where QuestieDB has no answer, Bags Nasty falls back on its own item list, built from what the
Forever client itself says about each item. For now it knows which pieces make which item (map
fragments joined into a treasure map, card sets, doll pieces), so a piece follows the quest of
what it makes.

It reads nothing while you are in combat. A scan waits until combat ends.

## Getting started

1. Download the latest zip from the [Releases](../../releases) page.
2. Unzip it into `World of Warcraft\_forever_\Interface\AddOns\`, so you have
   `Interface\AddOns\BagsNasty\BagsNasty.toc`.
3. Restart the game (a new addon folder needs a full restart, not `/reload`).
4. Type `/bn` in chat.

## Commands

| Command | What it does |
| --- | --- |
| `/bn` | Summary of your bags and quest log |
| `/bn export` | Verdicts, then a copyable list of your bags, bank and quests |
| `/bn tooltip on` / `off` | Verdict lines on item tooltips |
| `/bn spec 1 resto` | Name a spec slot (`/bn spec 2 clear` forgets it) |
| `/bn diag` | What the game and your other addons report, for bug reports |
| `/bn debug on` / `off` | Extra chat messages for troubleshooting |
| `/bn help` | List of commands |

`/bagsnasty` works everywhere `/bn` does.

## Coming next

- Verdicts for gear, consumables and profession materials, using your spec slots.
- Item protection and your own rules.
- A window that lists everything by verdict.

## FAQ

**Does it delete or sell anything?** No. It only advises.

**Does it need other addons?** QuestieDB, which the CurseForge app installs for you. Installed by
hand without it, Bags Nasty still works from your quest log, and quest items it cannot place
are marked Your call instead of guessed at.

**Why does a quest item say Your call?** Usually because its quest is far below your level. Turn it
in if you pass by, or let it go. Hover the item to see why.

**Does the export include my character's name?** No. It includes your level, race, class and
faction, plus the client version, so a bug report has what it needs.

## License

MIT. See [LICENSE](LICENSE) and [THIRD_PARTY_NOTICES.md](THIRD_PARTY_NOTICES.md).
