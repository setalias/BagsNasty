# Changelog

## Unreleased

First release, planned as v1.0.0. Bags Nasty reads your bags, bank and quest log and tells you
what to do with your quest items.

- Verdicts for quest items and grey junk: Keep, Use, Your call, Sell or Trash, each with its
  reason and confidence. Only quest items, and items that only existed for a quest, are ever
  Trash, once their quests are done or out of reach. Quests 10 or more levels below you read
  Your call (change with `outleveledThreshold`).
- Item tooltips show the verdict, why, whether it is in your bank, who takes it in and where,
  and the reputation it gives when known. `/bn tooltip off` hides them.
- Quest knowledge comes from QuestieDB, read at runtime through its public API (contract 4 or
  newer). Without it, or while it is still loading after login, quest items read Your call.
- Items no quest explains: if the item does something, it reads Your call with its "Use:" text
  quoted (summoning items, gongs, devices); other one-off items say "No verdict yet" rather
  than nothing.
- A quest item QuestieDB does not know reads Keep when it does something (map fragments you join
  together, say), with its "Use:" text quoted.
- Bags Nasty's own item list, used only when QuestieDB has no answer: pieces used to make another
  item (map fragments, card sets, doll pieces) follow the quest of what they make, and the
  tooltip says "Use it to make Cuergo's Treasure Map." Built from the Forever client's own data.
- Summoning items in the list follow the quest of what they summon: the Witherbark Mallet says it
  summons the Witherbark Goliath (level 35 elite) in Arathi Highlands, which drops Goliath's
  Wristguards for The Giant in the Den. Once that quest is done it reads Your call, since the
  Goliath still drops loot.
- Learns from your quest log, per account: which items each quest asked for or handed you. After
  you turn the quest in, those items can go, even for Forever quests QuestieDB does not know.
- QuestieDB is a required dependency on CurseForge, so it installs with Bags Nasty. A login
  notice says so if it is missing.
- Sell says "sell on auction" instead of "sell to vendor" when Auctionator has seen the item in the last
  3 days and it fetches well over the vendor price after the house's cut. No price is repeated,
  since Auctionator already shows its own.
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
