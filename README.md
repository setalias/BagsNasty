# BagsNasty

Bags get nasty when you don't know what to keep and what to dump. Hover any quest leftover and BagsNasty tells you straight: Keep, Use, Maybe, Sell or Trash, and why.

Built for WoW: Forever.

Languages: English, Deutsch, Français, Español.

## Features

* **A verdict on every quest item.** Hover any item for Keep, Use, Maybe, Sell or Trash, with the reason: the quest, who takes it in, where, and any reputation reward.
* **Catches what the game misses.** Soulbound leftovers like the Pendant of Myzrael, outgrown quest gear and quest-giving letters are judged by their quests, not their item type.
* **Knows what pieces make.** Map fragments, card sets and doll pieces follow the quest of what they make. Summoning items say what they summon and where.
* **Never guesses.** An item it can't place reads "Unknown quest item", never Trash. Class quest items are never Trash, since many can't be replaced.
* **Marks on your bag slots.** A coin on Sell items, a red X on Trash, and a ? on quest items (bright green when you can hand it in here, pale green when you can hand it in elsewhere, grey when the quest isn't done yet), or a grey ! when you don't have the quest. Works in the game's bags and the popular bag addons: Bagnon, Baganator, BetterBags, ArkInventory, Combuctor and EllesmereUI Bags.
* **Loot with one key.** Press F and you run to the corpse and loot it, even in combat.
* **Keeps your target.** Loot with an enemy targeted, then press F again to get it back.
* **A marker on the body.** 32 looks, from fireflies to northern lights, or none.
* **Waypoint to the turn-in.** Alt + right-click a quest item for a waypoint to whoever takes it in (change the key in the settings). Uses TomTom when installed, otherwise the game's map pin.
* **Verdict list.** Everything in your bags, keyring and bank, most urgent first, with what clearing it gives you ("8 slots to free, 1g 20s from vendors"). Drag it, size it, fold sections.
* **Sell at a vendor.** The list opens beside the vendor when you have something to sell. Right-click a Sell row to sell every stack you carry. Never from the bank, and Buyback undoes it.
* **PackYerBags and FullSend built in.** The full-bags loot swap and the bank alt mailer come with BagsNasty, each under its own name in the menu with a power button to turn it off.
* **Always keep.** Disagree with a verdict? Right-click it in the list, or type `/bn keep`.
* **Learns as you play.** Remembers which items each quest asked for or handed you, so Forever's own quests are covered once you've done them.
* **Remembers your bank.** Seen each time you open it, per character.
* **Stays out of the way.** Never reads your bags in combat. Tooltip lines sit at the bottom. Chat stays quiet: sales and errors go to a log (`/bn log`).
* **Minimap button and AddOn Compartment entry.**

## Getting started

1. Install with the CurseForge app. It installs QuestieDB with it.
2. Log in and hover any quest item. Alt + right-click it for a waypoint to the turn-in.
3. Open your bank once on each character so BagsNasty can see it.

Settings: click the minimap button, or type `/bn`.

## Commands

* `/bn` opens the settings
* `/bn summary` shows a summary of your bags, quest log and verdicts
* `/bn list` opens the verdict list
* `/bn way` sets a waypoint for the last item you hovered (for macros)
* `/bn keep` always keeps the last item you hovered (again to undo)
* `/bn tooltip on` / `off` turns verdict tooltips on or off
* `/bn export` copies every verdict, your bags, bank and quests as text
* `/bn log` shows sales and errors (last 500 lines)
* `/bn welcome` shows the welcome tour again
* `/bn help` lists every command

## FAQ

**Does it delete or sell anything?** Only when you say so. It sells only when you pick Sell on a row at a vendor, and it never deletes anything.

**Does it need other addons?** QuestieDB, which the CurseForge app installs for you. Without it, BagsNasty still works from your quest log, and items it can't place read Maybe. TomTom, Auctionator and Pawn are optional.

**Why does a quest item say Maybe?** Usually its quest is grey in your quest log, too low to be worth much. Hover it to see why.

**Why do my cloth and herbs have no verdict?** BagsNasty judges quest items and junk. Materials only get a note while a quest in your log asks for them.

**Does the export include my character's name?** No. Just your level, race, class, faction and the client version.

## License

All rights reserved. See [LICENSE](LICENSE) and [THIRD_PARTY_NOTICES.md](THIRD_PARTY_NOTICES.md).
