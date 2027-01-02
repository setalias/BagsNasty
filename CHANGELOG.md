# Changelog

## Unreleased

### Changed
- Loot rolls: drag the popup to move it whenever it is up, in a fight too. No need to unlock it first, and it stays where you put it.

### Fixed
- FullSend: you can now favorite as many alts as you like. Before, starring one alt took the star off the other. All of them show on the Favorites tab, and the one you used last is picked when you open a mailbox.

## 2.21.2

### Added
- A verdict of its own for profession tools: Tool. Fishing poles, mining picks, blacksmith hammers, skinning knives, engineering tools, enchanting rods, the Philosopher's Stone, the Salt Shaker, Flint and Tinder and Simple Wood read Tool, and so do their rare versions such as Nat Pagle's Extreme Angler FC-5000 and Finkle's Skinner, with a line on which profession needs them. They have their own section in the verdict list, wear no bag mark and are not treated as quest items.

### Fixed
- Profession tools are never sold, thrown away or offered for a swap by BagsNasty. They used to have no verdict at all. Mark one Always sell if you really want it gone.
- PackYerBags: when your bags are full, the swap window no longer offers your profession tools. They are worth a few copper, so they used to come up first.

## 2.21.1

### Changed
- Settings: while you are on a PackYerBags, FullSend or LootScooper page, the rest of the menu is greyed, so it is plain which addon's pages you are in.
- Settings: the open page's icon in the menu is as bright as its name.
- Settings: the menu lists pages only. The sections of the open page are no longer repeated under its name.

### Fixed
- Verdict list: the Turn in tab and heading no longer glow for an item that is in your bank. They glow only when you carry something you can hand in where you are.
- PackYerBags: What can be offered, opened in a fight, now says its strip of items shows after the fight, and fills in when the fight ends.
- FullSend: the tiles for the kinds of items no longer flicker under the mouse. A name that is cut off shows whole in a tooltip.

## 2.21.0

### Added
- FullSend: send gold, silver and copper to anyone, not only your alts. The Gold line is first in the list. For friends and guild members the amount goes once and is not saved.

### Changed
- The verdict list has a new layout. The top line says what clearing up gives you, and under it is a tab for each verdict with its icon and count. Click a tab to see only that verdict.
- Verdict list: Sell rows show what the stack sells for. Quest items wear the same ? as on your bag slot in every section: glowing green when you can hand the item in where you are, light green elsewhere, yellow when the quest isn't done, grey when you don't have it.
- Verdict list: Maybe no longer has a yellow ? of its own, so a yellow ? always means a quest that isn't done.
- Verdict list: item icons are larger and wear the color of the item's quality.
- Settings: icons for pages, and each section sits in a box.
- Settings: the loot roll popup is turned on and off with a checkbox on the Loot rolls page.
- Settings: the preview on the Display page shows six of your bag slots with their marks. Click one to see its tooltip.
- PackYerBags: What can be offered shows what your bags would give up right now, and follows every setting as you change it.
- FullSend: the kinds of items on the Mail list page are small tiles with pictures.
- FullSend: the tips for the mail list moved to the Help page.

### Fixed
- Verdict list: the counts and the money at the top no longer run into each other.

## 2.20.9

### Changed
- LootScooper: a holiday's marker now shows for 5 corpses instead of 10, then your own marker is back.

## 2.20.8

### Fixed
- The Arathi, Swamp, Theramore and Graveyard Echoes now read Keep: they are for the Scarlet Banner puzzle. The tooltip says at which statue in Scarlet Monastery Library to use each one, and in which order.
- Rune of Opening now says what it opens instead of "Unknown quest item".
- Rusted Cage Key now says what it opens, and reads Throw away when you aren't a Mage.

### Changed
- LootScooper: a holiday's marker now shows for the first 10 corpses you loot that day, then your own marker is back. Before, it stayed all day.
- LootScooper: the choice of popup is now on the Popup page instead of the Loot key page.

## 2.20.7

### Added
- A slider for the opacity of the ? marks on your bag slots, from 50 to 100%, on the Turn-ins page.

### Changed
- The ? for items you can hand in in another zone is a light green instead of mint, and so is its text in the tooltip.

## 2.20.6

### Added
- Loot key: it can be a side mouse button, the middle button or the mouse wheel.
- Loot key: "Quest objects and chests" on the Loot key page, off by default. The same key uses them out of combat.

### Changed
- The ? on quest items is bright green with a glow when you can hand the item in where you are, and mint green when you can hand it in in another zone. As before, it is yellow while the quest in your log isn't done yet and grey when you don't have the quest. The tooltip shows the same ? in the same color.
- New painted icons for the ? marks, bolder and cleaner at bag size.
- The Autoloot Popup page is now called LootScooper. It has its own heading and icon in the menu, beside PackYerBags and FullSend, with pages for the key, the marker, the popup and the sounds.
- Loot key: when F is still the game's Assist Target and Shift+F is free, Assist Target moves to Shift+F after your first loot, so F only loots. A small card says so, with an Undo. If you have something else on your loot key, it asks once whether to move that, and it never replaces a keybind you have.

## 2.20.5

### Added
- Loot key: a "Range" slider, from 30 down to 10 yards.
- Loot key: a size slider for "Target last".

### Changed
- Loot key: one press loots in combat too, also with a living enemy targeted. "Press twice in combat" on the Autoloot Popup page (it was "Living enemy targeted: press twice") makes it two presses for every corpse in combat, and says that this includes the moment after a kill.
- Unlock at the bottom of the settings window shows every popup you can place, the loot popup, "Target last" and the loot rolls, so you can drag them. Lock, or a right-click on one, puts them away. It replaces the separate Unlock buttons.
- Loot key: "Target last" has a new look, stands over your character and stays for 2.5 seconds.
- Loot key: a new painted key in "Target last" and the loot popup.

### Fixed
- Loot key: out of combat, one press runs to the body and loots it even when another enemy is targeted. Before, the key did nothing then. Afterwards "Target last" offers your enemy back. Turn it off with "Loot with another enemy targeted" on the Autoloot Popup page.
- Loot key: your last kill behind you or off the screen now takes one press instead of two.
- Loot key: point at a body with the mouse and one press loots it, whatever you have targeted.

## 2.20.4

### Fixed
- Loot key: it finds bodies anywhere on your screen, up to 30 yards away, and runs to them. Before, only straight ahead or very near.
- Loot key: when the game can't see your last kill, because it is behind you for example, press twice: once to target it, once to run there and loot it. Out of combat only.
- Loot key: it no longer turns itself off until the next login because another addon used the game's Interact key once beside a body.

## 2.20.3

### Changed
- Loot key: it now loots in combat too, by default. Not if the key already casts something. Turn it off with "Works in combat" on the Autoloot Popup page.

### Fixed
- Loot key: with "Keep the keybind ready in combat" on, the keybind near a corpse also does nothing while a living enemy is targeted. Before, F could still swap your target there (the game's Assist Target).

## 2.20.2

### Changed
- Loot key: holiday markers show on the holiday itself, all day by your own clock, and no longer for days around it.
- Loot key: new players see snow for 5 corpses, some time after the first card, to show that there are other markers. Not if you changed anything.
- Loot key: the one-time card after 50 corpses is about all the markers you can select, not the holiday one. It only comes if you never changed anything on the page.

## 2.20.1

### Fixed
- Loot key: "Target last" no longer shows when you press the key quickly to loot. It needs a living enemy that you had targeted before the first press and that is still in sight.

### Changed
- Loot key: "Living enemy targeted: press twice" is now off until you turn it on.

## 2.20.0

### Added
- Loot key: walk up to a corpse and press F to loot it. In combat the key waits, ready for the moment the fight ends, or turn on looting in combat. The popup stands over the corpse for the first three, then only the marker stays. On from the start, unless HarvestMate or another addon already does this. With a living enemy targeted, press F twice: the first press targets the corpse, the second loots it, and for a moment a third brings your last target back. If the key already has a spell, item or macro on it, it stays yours in combat and while a living enemy is targeted, until you turn those on. Pick the keybind or turn it off under Autoloot Popup in the settings, which also sets the marker on the corpse (32 of them, from butterflies, northern lights, fel fire, a D20 and a snail to a plain line, each in up to three colors, team colors or none) and the plaque above it: colors, opacity, sizes, font and look.
- Loot key extras, each with its own switch: holiday markers (Hallow's End, Winter Veil, New Year's, Love is in the Air, St. Patrick's, Easter, July 4th, Thanksgiving; they start once you've looted about ten corpses), a crown over rares and elites, and, off at first, a gold ! over corpses that can drop an item your quests still need, a short sparkle the moment something dies, rarity colors, kill streak flames and sounds.
- Hide Questie's nameplate icons (under Autoloot Popup; on at first only with EllesmereUI's nameplates, which mark quest creatures too): leaves out its small bags and swords over quest creatures. They stay on the target frame, and Questie's own settings don't change.

### Changed
- `/bn` opens the settings. The chat summary it used to print is now `/bn summary`.

### Fixed
- Student Fodder no longer says "Turn in" or shows a ? while Wet Job is in your log. No quest takes it.
- The same goes for the Evergreen Pouch, Dartol's Rod of Transformation and the Dalaran Sewer Key: their quests hand them out, but you keep them.
- Alterac Valley insignias name the quest when you can turn them in for the next rank.
- Quest rewards are no longer mistaken for items that belong to the quest you accept right after.

## 2.19.1

### Fixed
- The wand, dagger and shield for Weapons of Choice all read Sell once the quest is done. The wand and shield used to say "Wear it or sell it" until you were well past their level.

### Changed
- Student Fodder says how much it heals and restores, for your class.

## 2.19.0

### Changed
- The ? on quest items now says how far the quest is: green when you can hand it in, yellow when the quest is in your log but not done, grey when you don't have the quest. The tooltip shows the same ? in the same color, and says who takes it and where.
- A ? in the tooltip now always means a quest, so Maybe no longer has one.
- Quest names in the tooltip are no longer colored by level, since that looked like progress. A quest that is low level for you says so, along with what it still gives.

## 2.18.3

### Changed
- Student Fodder reads Keep instead of Trash once its quests are done: it heals you mid-fight, so save it for an elite or an ambush.

## 2.18.2

### Added
- The first time you hover a quest item you can turn in right where you are, a small card shows how to mark the spot on your map (Alt + Right click). It shows once per account.
- PackYerBags takes auction prices from Auctioneer and Auction House DataBase (AHDB) too.

## 2.18.1

### Changed
- EllesmereUI Bags: every item with a quest ? now goes to its Quest Items category instead of Miscellaneous (or to your own category named Quest Items, if you turned the built-in one off). Items you filed in a category yourself stay there. To turn it off: Settings > Turn-ins.

## 2.18.0

### Changed
- The settings menu and windows have a new look, in the style of the game's own: metal frame, worn brown panels, red buttons, and your other addons from this family as tabs down the right side. Prefer the old look? Click Menu look at the bottom of any settings page. It changes all of them at once.
- Left click on the minimap button now opens the settings menu, and right click opens the verdict list. To turn that around: Settings > Display > Swap the minimap button's clicks.

## 2.17.1

### Fixed
- FullSend: setting how many of an item to send now selects it too. It stayed gray until you clicked it.

## 2.17.0

### Added
- Herbs, cloth and other crafting reagents list which of your recipes use them, on any of your characters: open a profession window once on each character so BagsNasty learns its recipes. Settings > Tooltips turns it off.
- A small what's-new card says so once after this update. `/bn notes` shows it again.

### Fixed
- FullSend: clicking Clear over the items list no longer collapses the list: the Collapse all button covered part of it.

## 2.16.1

### Fixed
- Loot rolls: clicking an item no longer causes errors about the game's loot history window. A click now only brings back the Need, Greed or Pass window of an item you have not picked on yet.
- Loot rolls: the list now also shows who picked what in dungeons, where the game hides player names from addons and the list stayed empty.

### Changed
- Quest items for a quest in your log now name that quest right after the verdict, instead of "A quest in your log asks for it". Weekly and daily quests say so.
- The drops for Pix Xizzix's rotating In Demand weeklies (Blackrock Legal Records, Ancient Elven Curiosities, Plague Records, Titan Relics) list which bosses you still need, where they are, and who to bring everything to.

## 2.16.0

### Added
- Loot rolls: click an item on the list to bring its rolls back up. If you have not picked yet, its Need, Greed or Pass window opens again. If you have, the game's loot history opens at that fight.

## 2.15.0

### Added
- Loot rolls: when your group rolls for an item, a small list shows who picked Need, Greed or Pass, who has not picked yet, and everyone's roll once it is over. It fades out 10 seconds after the roll, or right away with its X. Clicks pass through it, so it is never in the way in a fight. Settings > Loot rolls turns it off, changes how long it stays, and unlocks it to move or resize it.

## 2.14.1

### Changed
- The Night Watchman's Torch no longer says "Keep it if you use it": it says some Forever secrets need it, so look them up before you get rid of it.
- The Burning Steppes librams (Rumination, Constitution, Tenacity, Resilience, Voracity) now say what their Lesser Arcanum does, like "A head or leg enchant: +20 fire resistance."

### Fixed
- Right-clicking a hand-in for a quest in your log, like Gorilla Fangs for Stranglethorn Fever, now opens that quest too.

## 2.14.0

### Added
- Right-click a quest item in your bags and its quest opens in your quest log, when that quest is in your log: a quest starter you already used, a piece a quest asks for, or a turn-in for a repeatable quest you have taken. A starter you have not used yet still offers its quest, items with a Use: still get used, and at a vendor, bank or mailbox right-click works as always.
- Quests done inside a dungeon or raid name it after the quest, "[58] A Taste of Flame - Blackrock Depths", so you know the item only needs to come along when you go there.

## 2.13.1

### Changed
- The grey ? now shows on every quest item you still need, not only those for quests in your log: items for repeatable quests (Dadanga's Bloodpetal Sprouts, Timbermaw feathers), seasonal quests and quests you have not started yet. Gear, bars, herbs, gems and other goods are only marked for a quest in your log, never for a writ or supply crate turn-in you have not taken.
- Quest rewards that do something (a sleeping bag, the Attuned Dampener) read Maybe instead of Keep: no quest needs them, so keep them only if you use them. Rewards never get a ?.
- The Cenarion Beacon reads Maybe instead of Keep, and says why you might keep it: Felwood's salve items only drop while you carry it, and Maybess Riverbreeze gives a new one.

### Fixed
- The grey ? now also shows on items that a quest in your log asks for by name, for the newer Forever quests the quest database does not know yet.

## 2.13.0

### Changed
- The ? on quest items in your bags now shows their progress: green when you can hand it in here, yellow when you can hand it in but the NPC is elsewhere, and grey while a quest in your log still needs more. Before, only ready items got a ?, and yellow meant here.

## 2.12.0

### Added
- FullSend: a search box over the items list: type part of a name to see only those items. What is selected to send does not change.

## 2.11.2

### Fixed
- FullSend: a keep or send number that splits a stack now sends exactly that many. The game put the whole stack on the letter (keep 10 of 11 potions sent a stack of 5); the part that goes is now set down in a free bag slot first.

## 2.11.1

### Changed
- FullSend: click a line in the "What's being sent" window to take it out: the item is set to "don't send" and money stops going.

### Fixed
- The other addons' icons at the foot of the settings menu no longer run past its edge when you have many of them: they wrap into rows, with the version on its own line.

## 2.11.0

### Changed
- FullSend: a letter with only gold in it now has the amount as its subject ("125g 30s 0c").

### Added
- Option to sell grey junk by itself when a vendor opens (Settings > Verdict list, off to start). Only greys that read Sell, never an Always keep item. Hold Shift as you open the vendor to skip it, and Buyback undoes it.

## 2.10.4

### Changed
- FullSend: someone you have never mailed from this character now starts with nothing selected, so nothing goes until you choose it.
- FullSend: new "Clear" over the list: nothing goes to the picked person (every category and item unselected, no money). Your keep and send numbers stay for next time.

## 2.10.3

### Changed
- FullSend: what you send is now remembered per character AND per recipient: how many to send or keep, and the gold, can differ for each person a character mails. Each recipient starts from the numbers you had before, so nothing is lost.
- FullSend: each character remembers up to 50 recipients. Past that, the one you mailed longest ago is forgotten first; mailing someone again keeps them.

## 2.10.2

### Changed
- Code comments tidied up. Nothing changes in game.

## 2.10.1

### Changed
- FullSend: where things always go (right-click a category, or Shift + right-click an item) is now remembered per character, like the rest of what each character sends. Each character starts from the routes it had before, so nothing is lost.

## 2.10.0

### Changed
- New look for the settings window, the one TransmuteReminder has: night violet and gold, the banner at the top left with no box around it, and each page's title over its settings.
- The menu lists BagsNasty's own pages first. PackYerBags and FullSend sit under them, each with its power button.
- The verdict list, the Send Mail list and BagsNasty's other windows wear the same colors.

### Fixed
- The built-in PackYerBags swap window was missing its banner.

## 2.9.3

### Changed
- FullSend: the first time you open the Send Mail tab, a small card says FullSend is included with BagsNasty. "Turn off" on the card turns it off right there, and it can also be turned off later in the menu. The card shows once per account.
- FullSend: the mail list window is titled "Send Mail" instead of "Mail".
- FullSend: right-click the mail list window's header to set the text size of the lists, by its number (9 to 18).

## 2.9.2

### Changed
- FullSend: right-click an item in the mail list and the number you type is now an amount to send, unless the item already has a keep number. The two words beside the box read "send" then "keep". Right-click the item again while the box is open to switch between them.

## 2.9.1

### Fixed
- FullSend: an item you carry as separate copies (two bags of one kind, for example) with "send 1" set: one goes, and only that one is lit in the list. Before, each copy was marked "send 1" and each would have gone.

### Changed
- FullSend settings: the section "Kinds in the list" is now called "Categories".
- Verdict list: the "Can't be undone / Yes, destroy" step of a row's menu opens on top of the list. It was behind it.
- Verdict list: the row menu says "Destroy" for one item and "Destroy all x5" for a stack, instead of "Destroy 1".
- Verdict list: the hint about marking a location is smaller and dim, and rides beside the mouse instead of sitting over the row. It follows the row the mouse is on.

## 2.9.0

### Changed
- PackYerBags and FullSend are built in. The full-bags loot swap and the bank alt mail list come with BagsNasty, each under its own name in the menu, with a power button to turn it off. They add no minimap buttons of their own. `/pyb` and `/fs` work as before.
- If you also have the PackYerBags or FullSend addon installed, that addon runs with your settings and the built-in one stays quiet. Its pages still sit in BagsNasty's menu.
- A one-time card says so after the update (`/bn notes` shows it again). The older card about PackYerBags and FullSend being separate addons is gone.
- Verdict list: hovering a row that has a place shows a small hint, and Alt + Right click on the row (your waypoint click) marks the location. It no longer opens the row's menu.
- Verdict list: in the Turn in rows the place name (Thunder Bluff, Undercity) reads brighter than the rest of the line.
- "Delete & Loot" has a key binding again (Key Bindings > AddOns > BagsNasty).

## 2.8.1

- Clearer wording on the one-time card about PackYerBags and FullSend, now their own addons.
- The card's PackYerBags and FullSend lines are set in a light italic (Alegreya Sans, an open-license font now included).

## 2.8.0

- PackYerBags is no longer built in. BagsNasty now does bags only. The full-bags loot swap lives on as its own addon, PackYerBags, on CurseForge. Install it and it picks up your settings and Never list the first time it starts, and still uses BagsNasty's verdicts and Always keep list.
- The `/bn pack` command and the "PackYerBags: Delete & Loot" key under BagsNasty are gone. PackYerBags has its own key binding and `/pyb`.
- A one-time card tells players who had BagsNasty before about PackYerBags and FullSend, each with its CurseForge address to copy. It leaves off any you already have, and new players never see it. `/bn notes` shows it again.
- Always sell: a list like Always keep, for items you always want gone. Those items read Sell, get the coin on their bag slot and are sold with the rest at vendors. Shift + right-click a row in the verdict list, or hover an item and type `/bn sell`. Manage the list on its own settings page. PackYerBags offers these items first when your bags are full.
- PackYerBags no longer has to wait on BagsNasty after every bag change. Items BagsNasty already judged stay judged while you loot; only a quest taken or dropped, a level or a settings change makes it look again first.
- Quest items read Trash once every quest that uses them is done, even when they have a Use: line or a cooldown. Beacon Torch used to say "It has a use. Keep it if you want that." long after All Along the Watchtowers. Summoning items and keys still read Maybe, and anything on your Always keep list stays Keep.
- A quest item with something inside (a lockbox, a pack of supplies) now reads "Open it." after its quest, never Trash.
- Repeatable libram turn-ins (Libram of Resilience and the other Arcanum librams) now get the turn-in "?" on their bag slot once you carry everything the quest asks for, gold included.
- The verdict list now opens beside every vendor, not only when something reads Sell. Turn on "Only when there's something to sell" on the Display page for the old way, or click "Don't show this again" on the list to stop it opening at vendors.
- The verdict list's text size can be changed: right-click the list's header, or use Font size on the Display page.
- After a /reload in combat, the verdict list says your bags are checked when combat ends, instead of asking you to open them.
- New icon: painted art (an open backpack and a coin) replaces the lettered badge on the minimap button, in the AddOns list and in the settings menu.

## 2.7.0

- New icon: a dark round badge with the addon's initials in gold (BN, PYB, PP, TR). It is the minimap button, the AddOns list and compartment icon, and the button for each addon at the foot of the settings menu, so you can tell them apart without hovering.
- The mail list from the 2.7.0 beta has moved out into its own addon, FullSend. BagsNasty is about your bags only. FullSend picks up your bank alt and saved picks the first time it runs.
- PackYerBags (built in): a new, resizable swap window with the loot on the left and your picks on the right, plus selling at vendors, best loot first, bag space at quest givers and more.
- Each character's saved bank and settings are now kept under its first name and surname. Two characters with the same first name used to share one record.
- For a quest in your log, the tooltip now says what the game pays for it: reward items, coin and experience, one line each. Before, only rewards listed in the quest data were named.
- Severed Legashi Horn still had no verdict in 2.6.2, because the game files it as a trade good. It now reads "Keep: Used by repeatable quest: Legashi Horns".

## 2.6.2

- PackYerBags swap order: after Trash and grey junk, Sell items, materials, consumables and gear are offered together, cheapest first. A 25c Cave Moss or Truffle now comes before Sell scrap worth far more.
- Severed Legashi Horn (Azshara satyrs) reads "Used by repeatable quest: Legashi Horns" with Ekkal as the one who takes it, not "Unknown quest item".

## 2.6.1

- PackYerBags: the swap window now offers 7 items from your bags by default (was 3). If yours was still on the old default of 3, it moves to 7 once.

## 2.6.0

- Settings: a search box finds any setting on any page, and a long page lists its sections in the menu. The waypoint key, the ? marks and the map pins now sit together on a new Turn-ins page. The Display page shows a live preview: an item from your bags with its mark and tooltip lines, following every switch.
- Settings: the Overview page is gone. "Open verdict list" and "Welcome tour" sit at the top of Display, and Status is under Help.
- Settings: "Reset page" at the bottom of the window puts the settings on the open page back to their defaults. The button then reads "Undo" until you leave the page.
- Now in German, French and Spanish. Verdicts, tooltips, windows, settings and chat replies follow your game language. English stays the fallback.
- License: from this version on, the addon is all rights reserved. Earlier versions keep their MIT license.
- A repeatable quest that is only a step of another quest (a Gorilla Fang for Witch Doctor Unbagwa, to call Mokk for Stranglethorn Fever) reads "Needed until you finish" with that quest, not "Used by repeatable quest". Once that quest is done its items are no longer a Keep. 34 quests.
- Tooltips name what a quest hands out ("Reward: Gadgetzan Water Co. Care Package"), above its reputation, so you can tell if a repeatable is worth doing. Shown when the quest data lists a reward item.

## 2.5.1

One of a kind items are tracked and kept.

### Changed
- About 55 one of a kind items are always a Keep, each with one line saying why: one-time quest rewards with a unique use (Luffa, Carrot on a Stick, Linken's Boomerang, Barov Peasant Caller), rare drops (Tidal Charm, Orb of Deception, Piccolo of the Flaming Fire), fishing prizes, PvP and Alterac Valley insignias, profession tools you can't buy (Philosopher's Stone, Salt Shaker), dungeon keys, the Evergreen Pouch and Dartol's Rod of Transformation.
- A small what's-new card shows once after this update. `/bn notes` shows it again.

### Fixed
- A library book or other item an NPC takes on the spot reads "Turn in: Hand it in now for" and its quest, not "Needed for unstarted quest", and the quest's name is no longer colored by difficulty.
- Evergreen Pouch and Dartol's Rod of Transformation no longer read Trash once their quests are done.

## 2.5.0

Turn-ins on the map and in the bank.

### Added
- The world map shows a ? where an NPC takes something you carry right now. Hover it for who and what, click it for a waypoint. Settings > Display turns it off; it stays off while Questie is loaded, which draws its own.

### Changed
- An item in your bank gets the ? too when taking it out is all its quest still needs. Its tooltip says to take it out of your bank.

## 2.4.0

Know what you can hand in.

### Changed
- Items you can hand in now get their ? on the bag slot in every zone: yellow when the NPC who takes them is in your zone, grey when they are elsewhere. Before, the ? only showed in the NPC's zone.
- The tooltip of an item you can hand in now reads "Turn in" with the ?, not "Keep".
- A small what's-new card shows once after this update. `/bn notes` shows it again.

## 2.3.1

### Removed
- `/bn report`, the "Report a wrong verdict" menu item and the Report an item button. Found a wrong verdict? Leave a comment on the CurseForge page.
- `/bn diag` and the Diagnostics button.

## 2.3.0

A cleaner list, faster selling.

### Changed
- The minimap button's clicks swapped: left-click opens the verdict list, right-click opens settings. Settings > Display has "Swap the minimap button's clicks" to turn them back. The same click again closes what it opened.
- The verdict list leads with a Turn in section: what an NPC takes right now, this zone first. Left-click a row for a waypoint to who takes it.
- At a vendor, right-click a Sell row to sell it at once (Shift + right-click for the menu), or use Sell all (two clicks). Sell rows are listed most valuable first.
- The verdict list, welcome tour and text windows share the settings window's look.
- Settings pages regrouped: Display (tooltips, bag marks, minimap button) and Help (tools and commands).
- PackYerBags' swap window is redesigned: junk is offered first, each item says what it is (Trash, Junk, Sell, Material, Consumable, Gear), < > arrows step through the loot, and it matches the settings window's look.
- Right-click in the swap window adds to the Always keep list, so there is one list.

## 2.2.1

### Fixed
- The Sell coin no longer doubles up on bag slots when the game or another addon (Scrap, EllesmereUI Bags' Junk Marker, Baganator's junk plugins) already shows a junk coin there. The red X and turn-in "?" still show.

## 2.2.0

### Fixed
- Right-clicking an item in the verdict list opens its menu in front of the list, not behind it. Same for PackYerBags' Never offer menu and the settings lists.

## 2.1.9

### Added
- PackYerBags "Darkmoon Faire turn-ins" setting (off by default): turn it on to let paws, tails, plumes and crafted ticket goods be offered. Tickets, decks and cards are never offered.

## 2.1.8

Darkmoon Faire items, accounted for.

### Fixed
- Darkmoon Faire items say so: paws, tails, plumes, bat eyes, scorpid blood, tickets, decks and cards read "Darkmoon Faire turn-in" with the NPC to hand them to. Crafted turn-ins (weightstones, grinding stones, armor kits, gizmos, widgets, fireworks) and the Dark Iron Ale Mug read Keep too.
- Sayge's fortunes that start no quest read Throw away. The four that start "Your Fortune Awaits You..." read Keep, and the Darkmoon Faire Fortune reads Use.
- The Unhatched Jubling Egg reads Keep: it hatches into a pet.
- Holiday quests name their holiday (Lunar Festival, Midsummer, Children's Week) instead of "holiday / event".
- The turn-in line always belongs to the quest the tooltip names.

## 2.1.7

Bag marks in more bag addons.

### Changed
- Sell, Trash and turn-in marks now also show in Bagnon, Combuctor, BetterBags and ArkInventory, on top of the game's bags, Baganator and EllesmereUI Bags.

## 2.1.6

Fewer wrong answers.

### Fixed
- Summoning items and quest keys you may use again read Maybe after their quest, not Trash.
- Finished quest items a vendor pays for say Sell, not Throw away.
- Usable goods (weightstones, bombs, scopes) and items an open quest still asks for are never Sell just because another side's or class's quest also uses them.
- Items the game says begin a quest, and readable items no quest uses, get a verdict on hover too.
- "Horde-only" and "Alliance-only" only show for the other side. Race and class quests say so.
- Turn-in lines never point to an NPC of the other side, and quests handed in at an object show where.
- Children's Week items are kept for the holiday.
- Selling at a vendor stops if an item's verdict changes partway through.
- PackYerBags checks again before it deletes, and never offers an item BagsNasty has not checked yet.
- A damaged settings file loads with sane settings instead of breaking.

## 2.1.5

Clearer logo, more swap choices.

### Changed
- Settings logo shows more clearly: its background starts at 70% on the left.
- PackYerBags swap window offers 1 to 10 items (default 3), set on its Swap window page.
- The welcome tour shows only on your very first login, never after an update.

## 2.1.4

Windows open on top of settings.

### Fixed
- Every window opened from the settings window (verdict list, welcome tour, export, diagnostics, completed quests, item report, PackYerBags' swap preview and log) now opens on top of it instead of behind it.

## 2.1.3

Fewer unknown quest items.

### Fixed
- Fewer "Unknown quest item" verdicts: letters and books no quest uses say "Something to read. No known quest uses it.", and 8 more quest items got a hand-checked verdict (keepsakes like Faded Photograph and Words of the High Chief, items of quests that never shipped, Yeh'kinya's Scroll for the Avatar of Hakkar).

## 2.1.2

Fixes and a shorter welcome tour.

### Changed
- Shorter welcome tour.

### Fixed
- Belamoore's Research Journal no longer reads "Unknown quest item". It is a journal to read whose quest never made it into the game, so it says Throw away.
- Fishing bait and lures (Nightcrawlers, Shiny Bauble) and other stackable things vendors sell no longer count as quest items when a quest happens to use them, even another faction's quest. They get no verdict.
- Windows opened from the settings window (export, diagnostics, reports, the verdict list) now open on top of it instead of behind it.

## 2.1.1

Waypoints on by default.

### Changed
- Waypoints work out of the box: hover a quest item and Alt + right-click it for a waypoint to whoever takes it in (or the creature it summons). Change the key or turn it off in Settings > Waypoint & minimap. A key you already picked stays.

## 2.1.0

One icon for BagsNasty and PackYerBags, and an Always keep shortcut.

### Changed
- Installed the standalone PackYerBags too? Its pages show in BagsNasty's window and BagsNasty's minimap button covers both, so there is only one icon.
- PackYerBags' What can be offered page: "Always keep" is a link to the Always keep page.

## 2.0.1

Settings get their own window, PackYerBags gets a power button, and a swap window fix.

### Changed
- Settings have their own window, laid out like EllesmereUI: the BagsNasty banner and a menu on the left (BagsNasty and PackYerBags pages), the page you picked on the right. Short one-line notes, clean checkboxes, dropdowns, and sliders you can type a value into. Drag it by the top, resize it from the corner, Escape closes it. It opens where you left it, on the page you last used. Left-click the minimap button, type `/bn options`, or use Options > AddOns > BagsNasty > Open settings.
- PackYerBags has a power button on its menu heading. Off turns it off completely (no swap window, no loot window dragging) and greys out its pages. `/bn pack on|off` still works.
- Pack Yer Bags is now called PackYerBags. It is its own project now and stays bundled in BagsNasty, with the same window and your settings.
- Preview the swap window from the Swap window page in settings.
- Setting the waypoint key no longer posts a chat line. The button shows the key.

### Fixed
- Swap window: the values under the two icons no longer overlap (totals only, the rows show the price each).

## 2.0.0

Pack Yer Bags: full bags while looting? Swap your cheapest junk for the loot. Plus selling from the verdict list at a vendor, and a cleaner, resizable verdict list.

BagsNasty can now delete one item, only when you press Delete & Loot in the Pack Yer Bags window. Turn Pack Yer Bags off and it never deletes.

### Added
- Pack Yer Bags: bags full while looting? A small window shows the loot and the three cheapest items in your bags you allow it to offer, with their values. The cheapest is picked when it is worth less than the loot; when everything is worth more, the window says so and picks nothing. The item you picked (in red) and the loot show side by side with an arrow. Press Delete & Loot, or Cancel (which closes the loot window too).
- Pack Yer Bags lets you choose what can be offered: gear by quality (grey and white on, green and blue off, never epic or better), optionally gear only in dungeons and raids, trade goods and cooking, white consumables, and junk plus Sell and Trash items. Never Pawn upgrades, equipment set pieces, looks you haven't collected, or materials that still give skill points.
- Pack Yer Bags also: click the loot to switch to the next item on the corpse, right-click an item to never offer it again, loot a quest needs or a Pawn upgrade always gets a pick (choose one or two Pawn scales, custom ones included), it opens to free a slot when a quest reward, mail or purchase won't fit, and there is a Delete & Loot key binding. Settings: Options > AddOns > BagsNasty > PackYerBags, with a window size slider and a preview (the window's corner grip resizes it too), or `/bn pack on|off`.
- The game's loot window can be dragged by its title and opens where you left it, also with loot at mouse on. Settings > PackYerBags turns it off.
- Sell from the verdict list: at a vendor, right-click a Sell row and pick Sell to sell every stack of it you carry. Never from the bank, never Sell on auction rows. The vendor's Buyback tab undoes it.

### Changed
- The name is spelled BagsNasty everywhere: chat lines, windows, settings, the AddOns list, the README and the CurseForge page.
- The verdict list is a compact panel like Pack Yer Bags: counts and payoff on top, one line per item (name, count, where if not your bags, why), Export and Close. It updates itself as your bags change. Items you marked to always keep leave the list. At a vendor it shows only what you carry, not your bank, with Sell open and Keep and Maybe folded. It opens where you last dragged it, at a vendor too, and the corner grip sizes it (the reason starts right after the longest name and wraps only when it runs out of room; size remembered).
- When you can hand an item in now, the turn-in NPC and location lines on its tooltip turn green. Otherwise they stay grey.
- Settings: an Open verdict list button at the top, the commands as a tidy table, and the Status block (version, QuestieDB, Auctionator, your bags) at the bottom.
- Quiet chat: swaps, sales, always-keep changes and errors go to a log instead of chat. `/bn log` (or Settings > Tools > Log) shows the last 500 lines as text you can copy. Chat only answers commands you type.
- Tidier code under the hood, with no change to verdicts, and a smaller download: the release no longer includes a development-only tool.

### Fixed
- Quest items Blizzard took out of their quest (like Undamaged Hippogryph Feather) now read "No quest uses it anymore. Sell to vendor." instead of "Unknown quest item".
- Fewer "Unknown quest item" lines: Season of Discovery mission papers point to their mission quest, the Crests, Signets and Scepters of Beckoning follow the Abyssal Council quests, Zul'Gurub summon and trinket pieces say what they are for, and about 200 old, unused or placeholder quest items read "No quest uses it anymore."
- The turn-in ? on bag slots now also needs every objective in your quest log to read done, not only the quest to say complete.
- The settings pages (BagsNasty and PackYerBags) no longer open blank or with empty checkboxes the first time in a session.
- Turn-in and summon locations no longer trust a single map point when QuestieDB knows better:
  - NPCs who walk a path (21 turn-in NPCs, like the Centaur Pariah in Desolace) point at the middle of the path and say "(walks around)".
  - NPCs who stand in several spots (like Night Watch Guards in Duskwood) show no coordinates until you are in that zone, then the nearest spot.
  - NPCs in several zones (festival NPCs, the Darkmoon Faire) use the zone you are in, otherwise say where else they are.

## 1.0.4

Your bags at a glance: marks on bag slots, a turn-in alert, always keep, and a welcome tour.

### New
- New icons for every verdict, made to read at a glance on tooltips and bag slots.
- Sell and Trash items get a coin or a red X on their bag slot. Keep, Use and Maybe get none. Works in the game's bags, EllesmereUI Bags (bags and bank) and Baganator. Settings > Bags turns it off.
- A yellow ? on the bag slot when you can hand the item in right now to an NPC in the zone you are in: its quest is complete in your log, or it is a delivery like a library book. Only when certain. The turn-in line on the tooltip says "(you are here)". Updates as you travel. Settings > Bags turns it off.
- Always keep: right-click an item in the verdict list, or hover it and type `/bn keep`. Again to undo. The tooltip says what Bags Nasty said before. Settings > Always keep lists every marked item, carried or not, with Remove and Clear all.
- The verdict list and the minimap tooltip say what clearing gives you, e.g. "8 slots to free, 1g 20s from vendors".
- At a vendor with something to sell, the verdict list opens beside the vendor and closes with it. Settings > Bags turns it off. Bags Nasty still never sells for you.
- A welcome tour on first login. `/bn welcome` or Settings > Tools shows it again.
- `/bn report`: a short report on the last item you hovered (or right-click it in the list), with your always-keep marks, to paste into a bug report.

## 1.0.3

Far fewer unknown items, and a plain answer for the rest.

### Tooltips
- Questie's quest lines on item tooltips are hidden by default, since Bags Nasty already shows the quest. Settings > Tooltips turns this off. Questie's NPC and object tooltips are not affected.
- "Unknown quest item" is now only used for real quest items. A soulbound one-off no quest needs says so plainly: "No quest needs it.", whether a vendor buys it, and whether it has a use.

### Verdicts
- Quest rewards no quest needs name the quest that gave them. Keep when they do something (Cozy Sleeping Bag, Night Watchman's Torch), Maybe otherwise.
- Goblin Transponder (reward from Gnomer-gooooone!) reads Keep as a travel item.
- Keys read Keep.
- Runes, pets and mounts read "Use it to learn", or Sell / Trash once already known.
- Items that hold loot read "Open it".
- Conjured items and items for your class (soulstones, totems) read Keep. Items only another class can use (a Mage scroll on a Shaman) read Sell, or Maybe when soulbound.
- Holiday items read Keep.
- Darkmoon cards follow their deck to the Faire turn-in.
- Quest items QuestieDB names only in a quest's text (e.g. Shrunken Head for Headhunting) are linked to that quest.
- Forever's supply crates: a Waylaid Crate and every Sealed Crate follow the "A Sealed Crate" delivery quest.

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
