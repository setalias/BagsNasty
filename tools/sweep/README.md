# Sweep: every item, many players

Runs every harvested item through BagsNasty with real QuestieDB Forever data, for several player
profiles (side, race, class, level, quests done) and quest states (in the log, ready, completed), and
writes one row per verdict to `sweep.tsv` (about 56,000 rows). Use it before a release to see what
changed: diff two runs and check that nothing safe turned into Sell or Trash.

In a work folder outside the repo (its data is never committed):

1. `QuestieDB_Forever.toc` decoded into `/tmp/qdb.pkl` (see the decode notes in tools/unknowns), and
   QuestieDB's `src/meta/*Meta.lua` next to `export.py`; then `python3 export.py` writes `qdb_data.lua`.
2. `sv.lua`: SavedVariables from a `/bn harvest` (debug build). It holds character data: keep it local.
3. `zones.lua`: QuestieDB's `src/corrections/enum/zones.lua` (zone names).
4. From the repo root: `lua5.1 tools/sweep/sweep.lua <work folder>` (about a minute).
