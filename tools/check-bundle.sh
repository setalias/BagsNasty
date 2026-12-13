#!/bin/sh
# Checks that Libs/PackYerBags is an exact copy of setalias/packyerbags at the commit named in
# Libs/PackYerBags/SOURCE. It is never edited here: change it in packyerbags, then run its
# tools/sync-to-bagsnasty.sh. (The kit, Libs/ForeverKit and Libs/LibStub, comes from
# setalias/ForeverKit and is checked by tools/check-kit.sh.)
# Usage: tools/check-bundle.sh
set -eu
cd "$(dirname "$0")/.."
SHA=$(cat Libs/PackYerBags/SOURCE)
TMP=$(mktemp -d)
trap 'rm -rf "$TMP"' EXIT
git init -q "$TMP"
git -C "$TMP" fetch -q --depth 1 https://github.com/setalias/packyerbags.git "$SHA"
git -C "$TMP" checkout -q FETCH_HEAD
status=0
for f in Core.lua Skill.lua Pawn.lua Rules.lua Loot.lua Window.lua Swap.lua Watch.lua Gamepad.lua Pages.lua Options.lua; do
  cmp "$TMP/$f" "Libs/PackYerBags/$f" || status=1
done
# Only the .tga textures are bundled (source pictures like banner.png stay in packyerbags).
rm -f "$TMP"/media/*.png
diff -r "$TMP/media" Libs/PackYerBags/media || status=1
diff -r "$TMP/Locales" Libs/PackYerBags/Locales || status=1
if [ "$status" -ne 0 ]; then
  echo "Libs/PackYerBags differs from packyerbags $SHA: run tools/sync-to-bagsnasty.sh in packyerbags" >&2
  exit 1
fi
echo "check-bundle: Libs/PackYerBags matches packyerbags ${SHA}"
