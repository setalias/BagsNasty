#!/bin/sh
# Copies BagsNasty's decision engine into a PackYerBags checkout, where it runs unseen when
# BagsNasty is not installed (PackYerBags' Brain.lua hosts it):
#   Libs/BagsNastyEngine/   Compat, Scanner, ItemData, QuestData, Learn, HandData, Engine, Assess, Marks
# and records this commit in Libs/BagsNastyEngine/SOURCE, which PackYerBags' CI checks the copy
# against. The engine is never edited in PackYerBags: change it here, commit, then run this.
# Usage: tools/sync-to-packyerbags.sh ../packyerbags
set -eu
PYB=${1:?usage: tools/sync-to-packyerbags.sh <packyerbags checkout>}
PYB=$(cd "$PYB" && pwd)
cd "$(dirname "$0")/.."
if [ "$PYB" = "$(pwd)" ]; then
  echo "give the PackYerBags checkout, not this one" >&2
  exit 1
fi
FILES="Compat.lua Scanner.lua ItemData.lua QuestData.lua Learn.lua HandData.lua Engine.lua Assess.lua Marks.lua"
# shellcheck disable=SC2086
if [ -n "$(git status --porcelain -- $FILES)" ]; then
  echo "commit BagsNasty first: SOURCE must name a commit" >&2
  exit 1
fi
rm -rf "$PYB/Libs/BagsNastyEngine"
mkdir -p "$PYB/Libs/BagsNastyEngine"
# shellcheck disable=SC2086
cp $FILES "$PYB/Libs/BagsNastyEngine/"
git rev-parse HEAD > "$PYB/Libs/BagsNastyEngine/SOURCE"
echo "synced the BagsNasty engine $(git rev-parse --short HEAD) into $PYB"
