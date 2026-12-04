# Bags Nasty | Quest & Item Cleanup

**Know what to keep. Dump the rest.**

Bags Nasty is a World of Warcraft: Forever addon that looks at everything your character carries
and works out what each item is still good for: an active quest, a quest you have not done yet, a
profession, a reserve you set, or nothing at all. Every answer comes with its reasons and how sure
it is, and you can override any of it.

Bags Nasty only advises. It never sells, deletes, equips, uses or mails anything.

## What this version does

Version 1.0.0 is the foundation release. It reads your bags and quest log and checks what the
game client and your other addons report, so the recommendations that come next are built on
tested ground. It does not make recommendations yet.

- `/bn` gives a short summary: slots used and free, different items, quests in your log.
- `/bn export` opens a window with every stack in your bags (item, count, quality, type, bound or
  not, quest it starts, vendor price) and your quest log with each objective. The text is selected,
  so Ctrl+C copies it.
- `/bn diag` lists which game functions exist on your client, how the last scan went, your
  profession ranks, and whether QuestieDB, Auctionator, Pawn and Baganator are installed.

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
| `/bn export` | Copyable list of your bags and quests |
| `/bn diag` | What the game and your other addons report, for bug reports |
| `/bn debug on` / `off` | Extra chat messages for troubleshooting |
| `/bn help` | List of commands |

`/bagsnasty` works everywhere `/bn` does.

## Coming next

- Quest item assessment: which quest items you still need, which belong to quests you have
  finished or can no longer take, and which belong to quests far below your level (flagged for
  review, never for deletion). Uses QuestieDB when it is installed.
- Keep, Review, Vendor and Discard verdicts with a reason and a confidence for each item.
- Item protection and your own rules.

## FAQ

**Does it delete or sell anything?** No. This version only reads.

**Does it need other addons?** No. QuestieDB will be needed for quest assessment in a later
version; without it, quest items will be marked for review instead of guessed at.

**Does the export include my character's name?** No. It includes your level, race, class and
faction, plus the client version, so a bug report has what it needs.

## License

MIT. See [LICENSE](LICENSE) and [THIRD_PARTY_NOTICES.md](THIRD_PARTY_NOTICES.md).
