# Changelog

## Unreleased

First release, planned as v1.0.0. Bags Nasty reads your bags, bank and quest log and tells you
what to do with your quest items.

- Verdicts for quest items and grey junk: Keep, Use, Review, Vendor or Discard, each with its
  reason and confidence. Only quest items whose quests are done or out of reach are ever told
  Discard. Quests 10 or more levels below you read Review (change with `outleveledThreshold`).
- Item tooltips show the verdict, why, whether it is in your bank, who takes it in and where,
  and the reputation it gives when known. `/bn tooltip off` hides them.
- Quest knowledge comes from QuestieDB, read at runtime through its public API (contract 4 or
  newer). Without it, or while it is still loading after login, quest items read Review.
- `/bn spec`: reads both spec slots and their talent trees, and lets you name each slot.

- `/bn` summary of bag slots, items, quests and verdicts.
- `/bn export`: every verdict, then a copyable list of every stack in your bags, keyring and bank, and every quest
  objective in your log.
- Bank: read while the bank window is open and remembered per character, shown with the time it
  was last seen. A bank never opened is reported as not seen, not as empty.
- `/bn diag`: which game functions exist, how the last scan went, profession ranks, and which
  optional addons (QuestieDB, Auctionator, Pawn, Baganator) are installed.
- Scans run after bag, quest, level and profession changes, a moment after the last change, and
  never in combat.
- Items the game has not loaded yet are shown as loading and filled in when they arrive.
