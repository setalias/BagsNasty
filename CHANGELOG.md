# Changelog

## Unreleased

First release, planned as v1.0.0. The foundation: Bags Nasty reads your bags and quest log and
reports what the game gives it. No recommendations yet.

- `/bn` summary of bag slots, items and quests.
- `/bn export`: copyable list of every stack in your bags, keyring and bank, and every quest
  objective in your log.
- Bank: read while the bank window is open and remembered per character, shown with the time it
  was last seen. A bank never opened is reported as not seen, not as empty.
- `/bn diag`: which game functions exist, how the last scan went, profession ranks, and which
  optional addons (QuestieDB, Auctionator, Pawn, Baganator) are installed.
- Scans run after bag, quest, level and profession changes, a moment after the last change, and
  never in combat.
- Items the game has not loaded yet are shown as loading and filled in when they arrive.
