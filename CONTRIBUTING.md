# Contributing

## Layout

| File | Job |
| --- | --- |
| `BagsNasty.toc` | Addon metadata and load order. A new file here needs a full game restart. |
| `Core.lua` | Shared namespace, saved settings, events, scan scheduling. |
| `Compat.lua` | The only place that calls the game's bag, item, quest and character APIs. |
| `Scanner.lua` | Builds a snapshot (a plain table) from what `Compat` returns. |
| `Export.lua` | Plain-text reports from a snapshot. Pure. |
| `Diagnostics.lua` | `/bn diag`. |
| `Window.lua` | The copyable text window. |
| `Commands.lua` | Slash commands. |
| `tests/mock.lua` | A stand-in for the game client. |
| `tests/run.lua` | The test suite. |
| `tools/` | Development checks. Not shipped. |

Rules the code keeps:

- Nothing reads the game at file scope. Setup waits for `PLAYER_LOGIN`.
- Nothing reads bags or quests in combat.
- Every value from the game passes through `ns.Known` / `ns.Number` / `ns.String`, which turn
  secret values into `nil`. Unknown stays unknown: never fill in a guessed default.
- Only `Compat.lua` calls bag, item and quest APIs, and it records which path it used for
  `/bn diag`.
- Bags Nasty never bundles QuestieDB data. It reads QuestieDB through its public API at runtime.

## Checks

```
luacheck .
lua5.1 tests/run.lua
node tools/forever-api/api-lint.js .
node tools/check-events.js .
```

On Debian or Ubuntu: `sudo apt-get install lua5.1 lua-check nodejs`. CI runs all four on every
push.

When the addon starts using a new game function, add it to `tests/mock.lua`, and write a test for
every bug found in the game.

`tools/forever-api/forever-api.json` lists every function, event and enum in Forever's generated
API docs. Rebuild it after a client patch with `tools/forever-api/build-allowlist.js` (instructions
at the top of that file).

## Testing in the game

Copy the addon files into `World of Warcraft\_forever_\Interface\AddOns\BagsNasty\` (the TOC at
the top of that folder). Edits to existing files load with `/reload`; new files need a restart.
If the CurseForge app offers to "repair" the addon during testing, decline.

## Releasing

1. CI passes on `main`.
2. Move the CHANGELOG "Unreleased" notes under the new version.
3. Publish a GitHub release with a new tag `vX.Y.Z` on `main`. The release workflow runs the
   checks, then BigWigs packager builds `BagsNasty-vX.Y.Z-forever.zip` and attaches it to the
   release (and uploads to CurseForge once the project exists and `CF_API_KEY` is set).
