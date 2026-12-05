# Changelog

## Unreleased

- Questie's quest lines on item tooltips (quest name and progress) are hidden by default, since Bags Nasty's lines already show them. Settings > Tooltips turns this off. Questie's NPC and object tooltips are not affected.
- Quest rewards no quest needs are no longer "Unknown quest item": the tooltip names the quest that gave it. Keep when it does something (Cozy Sleeping Bag, Night Watchman's Torch), Maybe otherwise.
- Goblin Transponder (reward from Gnomer-gooooone!) reads Keep as a travel item.
- Far fewer unknowns. Items no quest needs now get the game's own answer: keys read Keep; runes, pets and mounts read "Use it to learn", or Sell / Trash once already known; lootable items read "Open it"; conjured items and items for your own class (soulstones, totems) read Keep; items only another class can use (a Mage scroll on a Shaman) read Sell when tradable, Maybe when soulbound; holiday items read Keep.
- Darkmoon cards follow their deck to the Faire turn-in.
- Quest items QuestieDB names only in a quest's text (e.g. Shrunken Head for Headhunting) are linked to that quest.
- Forever's supply crates: a Waylaid Crate and every Sealed Crate follow the "A Sealed Crate" delivery quest.
- "Unknown quest item" is now only used for real quest items. A soulbound one-off no quest needs says so plainly: "No quest needs it.", whether a vendor buys it, and whether it has a use.

## 1.0.2

### New
- Settings panel: Game Menu > Options > AddOns > Bags Nasty, the minimap button, the AddOn Compartment or `/bn options`. Tooltips, low level quests, Sell on auction, the waypoint key, spec names and the minimap button.
- Verdict list: a table of everything Bags Nasty judged in your bags, keyring and bank, most urgent first (Trash, Sell, Maybe, Use, Keep). Click a heading to fold that section; Keep starts folded. Hover a row for the item's tooltip. Buttons for Export as text, Rescan and Settings. Right-click the minimap button or the AddOn Compartment entry, or type `/bn list`.
- Minimap button: left-click opens the settings, right-click the verdict list, drag to move. `/bn minimap` shows or hides it.
- Waypoint key: in Settings > Waypoint, pick any key, a combination, a modifier on its own, or a modifier with a mouse click (e.g. Alt + Left click). Press it while hovering a quest item to set a waypoint on its turn-in NPC or the creature it summons, through TomTom or the game's map pin. Works with any bag addon's tooltip. `/bn way` does the same for the last item hovered.

### Verdicts
- Items for a quest only the other faction can take read Sell when a vendor buys them, instead of Maybe, e.g. Troll Tribal Necklace on a Horde character. The tooltip says "Alliance-only quest:" or "Horde-only quest:".

## 1.0.1

Clearer, tidier tooltips, and a few wrong verdicts fixed.

### Tooltips
- Each verdict leads with its own icon: a check for Keep, ! for Use, ? for Maybe, a coin for Sell, a cross for Trash.
- "Your call" is now "Maybe": every verdict is a suggestion, and this one means it could go either way.
- Shorter, plainer wording, e.g. "Quest complete:", "In bank", "+ 250 Undercity rep".
- Quest names show their level in your quest log's colors, e.g. [43] Storm, Earth, and Fire.
- One fact per line, indented under the verdict: the quest, the turn-in NPC, their location, each reputation reward.
- An item's other quests are listed under "Also used for:", e.g. the finished errand that handed you a kit.
- Items Bags Nasty cannot place say "Unknown quest item" instead of repeating the game's own text.
- Every faction a Forever quest rewards is named, met or not.

### Verdicts
- "Low level quest" now means exactly what your quest log shows in grey, instead of a flat 10 levels below you.
- Items for the other faction's repeatable quests (e.g. Troll Necklace Bounty) read Maybe instead of Keep.
- Sacred Mallet: says the Mallet of Zul'Farrak it makes summons Gahz'rilla, and follows the Gahz'rilla quest.
- Quests QuestieDB lists at "your level" are never called low.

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
