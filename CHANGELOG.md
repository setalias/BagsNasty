# Changelog

## Unreleased

- "Your call" is now "Maybe": every verdict is a suggestion, and this one means it could go either way.
- Shorter, plainer tooltip wording throughout: "Quest complete: "Old Trophies". Vendor.", "In bank", "+ 250 Undercity rep", and the turn-in NPC and place on their own line.
- Items Bags Nasty cannot place just say "Unknown quest item" instead of repeating the game's own tooltip text.
- Each tooltip verdict leads with its own icon: check for Keep, ! for Use, ? for Maybe, coin for Sell, cross for Trash.
- An item's other quests are listed under "Also used for:", e.g. a finished errand that handed you the kit.
- Turn-in NPCs are shown by name only, without their title.
- Lines under the verdict are indented, and short ones (NPC, place, reward) never wrap mid-line.
- "Low level quest" now means exactly what your quest log shows in grey (classic level ranges), instead of a flat 10 levels. Quests QuestieDB lists at "your level" (-1) are never low and show no level.
- Quest names show their level in the quest log's colors, e.g. [43] Storm, Earth, and Fire.
- Sacred Mallet: says the Mallet of Zul'Farrak it makes summons Gahz'rilla, and follows the Gahz'rilla quest.
- Tooltip details one per line: the quest name under its reason, the turn-in NPC, their location, each reputation reward, and what a summon calls up and where.
- Every faction a Forever quest rewards is named, met or not.
- An item for the other faction's repeatable quest (e.g. Troll Necklace Bounty) reads as not for you, instead of Keep.

## 1.0.0

First release for WoW: Forever.

- Verdicts for quest items and grey junk in your bags, keyring and bank: Keep, Use, Your call, Sell or Trash, each with its reason.
- Items the game does not file as quest items (soulbound leftovers, quest-giving letters, outgrown quest gear) are judged by their quests.
- Only quest items, and items that only mattered for a quest, are ever Trash, once their quests are done or out of reach. Class quest items are never Trash.
- Quests 10 or more levels below you read Your call.
- Item tooltips show the verdict and why, whether the item is in your bank, who takes it in and where, and the reputation it gives. Lines go at the bottom of the tooltip. `/bn tooltip off` hides them.
- "Sell on auction" or "Sell to vendor", using Auctionator's recent prices when installed.
- Quest knowledge from QuestieDB, a required dependency the CurseForge app installs with Bags Nasty.
- Bags Nasty's own item list, built from the Forever client, used only when QuestieDB has no answer: pieces follow the quest of what they make, and summoning items (the Witherbark Mallet) say what they summon and which quest that leads to.
- Learns from your quest log, per account, which items each quest asked for or handed you.
- Items no quest explains: if one does something, its "Use:" text is quoted; other one-off items say "No verdict yet".
- The bank is remembered per character each time you open it. A bank never opened is "not seen", never "empty".
- `/bn` summary, `/bn export` copyable list, `/bn diag` diagnostics, `/bn spec` to name your spec slots.
- Reads nothing in combat.
