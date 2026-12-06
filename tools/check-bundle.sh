#!/bin/sh
# Checks that Libs/ (LibStub, ForeverKit, PackYerBags) is an exact copy of setalias/packyerbags at
# the commit named in Libs/PackYerBags/SOURCE. Libs/ is never edited here: change it in
# packyerbags, then run its tools/sync-to-bagsnasty.sh.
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
diff -r "$TMP/Libs/LibStub" Libs/LibStub || status=1
diff -r "$TMP/Libs/ForeverKit" Libs/ForeverKit || status=1
for f in Core.lua Rules.lua Swap.lua Pages.lua Options.lua; do
  cmp "$TMP/$f" "Libs/PackYerBags/$f" || status=1
done
# Only the .tga textures are bundled (source pictures like banner.png stay in packyerbags).
rm -f "$TMP"/media/*.png
diff -r "$TMP/media" Libs/PackYerBags/media || status=1
if [ "$status" -ne 0 ]; then
  echo "Libs/ differs from packyerbags $SHA: run tools/sync-to-bagsnasty.sh in packyerbags" >&2
  exit 1
fi
echo "check-bundle: Libs/ matches packyerbags ${SHA}"
