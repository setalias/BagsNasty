# Pressure run: a hand list of items, worst case

Runs a list of item IDs through BagsNasty with real QuestieDB Forever data, carried in the bags,
soulbound and tradable, for three players: two at level 60 with every quest done (the state where
a quest item is most likely to read Sell or Trash) and one new character. One row per verdict.
Use it when adding items to `Data.KEPT_FOR` or `Data.PROTECTED` in `HandData.lua`: run it before
and after, and check that nothing safe turned into Sell or Trash.

Item facts are made up from QuestieDB's class (no client data), so it shows what the quest rules
say, not what the game's own tooltip adds.

    lua5.1 tools/pressure/press.lua <work folder> <list.txt> <out.tsv>

The work folder holds `qdb_data.lua`, as for tools/sweep. The list has one item ID per line.
