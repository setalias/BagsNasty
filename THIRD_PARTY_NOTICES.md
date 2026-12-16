# Third-party notices

BagsNasty's own code is all rights reserved (see `LICENSE`). It contains or adapts the following.

## LibStub

- What: `Libs/LibStub/LibStub.lua`, the library version stub, unchanged.
- Source: https://www.wowace.com/projects/libstub
- License: public domain

## ForeverKit

- What: `Libs/ForeverKit/`, the shared kit for these addons, by the same author (all rights
  reserved, same as this addon).

## PackYerBags and FullSend

- What: `Libs/PackYerBags/` and `Libs/FullSend/`, the PackYerBags and FullSend addons by the same
  author, built in (all rights reserved, same as this addon).

## Krool World Forever

- What: `tools/forever-api/` (the Forever API allowlist, its builder and the API lint script),
  used only during development and not shipped in the addon. The quest rules in `Engine.lua`
  and `QuestData.lua` (quest states, when a quest counts as closed, the quest-log fallback for
  quests QuestieDB does not know, discarding only quest-class items) are adapted from KW Quest
  Trash. The code is BagsNasty's own.
- Source: https://github.com/Krool/KroolWorldForever
- License: MIT

```
MIT License

Copyright (c) 2026 Krool

Permission is hereby granted, free of charge, to any person obtaining a copy
of this software and associated documentation files (the "Software"), to deal
in the Software without restriction, including without limitation the rights
to use, copy, modify, merge, publish, distribute, sublicense, and/or sell
copies of the Software, and to permit persons to whom the Software is
furnished to do so, subject to the following conditions:

The above copyright notice and this permission notice shall be included in all
copies or substantial portions of the Software.

THE SOFTWARE IS PROVIDED "AS IS", WITHOUT WARRANTY OF ANY KIND, EXPRESS OR
IMPLIED, INCLUDING BUT NOT LIMITED TO THE WARRANTIES OF MERCHANTABILITY,
FITNESS FOR A PARTICULAR PURPOSE AND NONINFRINGEMENT. IN NO EVENT SHALL THE
AUTHORS OR COPYRIGHT HOLDERS BE LIABLE FOR ANY CLAIM, DAMAGES OR OTHER
LIABILITY, WHETHER IN AN ACTION OF CONTRACT, TORT OR OTHERWISE, ARISING FROM,
OUT OF OR IN CONNECTION WITH THE SOFTWARE OR THE USE OR OTHER DEALINGS IN THE
SOFTWARE.
```

The allowlist itself is generated from Blizzard's API documentation in
https://github.com/Gethe/wow-ui-source (branch `forever`).

## Font

- **Alegreya Sans Medium Italic** (`media/fonts/AlegreyaSans-MediumItalic.ttf`), used for the detail
  lines on the what's-new card. Copyright 2013 The Alegreya Sans Project Authors
  (https://github.com/huertatipografica/Alegreya-Sans). Licensed under the SIL Open Font License,
  Version 1.1; the full license is in `media/fonts/OFL.txt`. It is not covered by BagsNasty's own license.

## Data read at runtime, not bundled

- **QuestieDB** (https://github.com/Questie/QuestieDB) is read through its public API (LibQuestieDB, QuestDB, ItemDB, NpcDB). It is
  a separate addon, installed alongside as a dependency; BagsNasty does not include any of its data.
- **Auctionator** (auction prices), **Pawn** (gear upgrades), **TomTom** (waypoints),
  **Baganator** and **EllesmereUI Bags** (bag slot marks) are optional. BagsNasty reads them
  through their public APIs when they are installed and includes none of their code or data.
