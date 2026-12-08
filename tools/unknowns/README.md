# Unknown quest items audit

Writes `docs/unknown-quest-items.tsv`: every quest-class item in a `/bn harvest` that BagsNasty
would show as "Unknown quest item". Paste it into a sheet to review. Items found to be dead go in
`Engine.RETIRED` (in `HandData.lua`); rerun to keep the list current.

In an empty work folder:

1. Copy the account's `WTF/.../SavedVariables/BagsNasty.lua` here as `sv.lua` (it holds character
   data: never commit it) and `QuestieDB/QuestieDB_Forever.toc` from the AddOns folder.
2. `python3 <repo>/tools/unknowns/qdb.py QuestieDB_Forever.toc` (needs `pip install cbor2`)
3. `lua5.1 <repo>/tools/unknowns/dump.lua` and `lua5.1 <repo>/tools/unknowns/itemdata.lua <repo>/ItemData.lua`
4. `python3 <repo>/tools/unknowns/analyze.py`

Offline, so QuestieDB's runtime corrections and the live quest log are not read: the game can
show a few fewer unknowns.
