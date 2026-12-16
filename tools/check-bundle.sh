#!/bin/sh
# Checks that the addons built into BagsNasty are exact copies of their repositories at the
# commits named in Libs/<Addon>/SOURCE. They are never edited here: change them in their own
# repository, then run its tools/sync-to-bagsnasty.sh. (The kit, Libs/ForeverKit and
# Libs/LibStub, comes from the ForeverKit repository and is checked by tools/check-kit.sh.)
# Usage: tools/check-bundle.sh
set -eu
cd "$(dirname "$0")/.."
status=0

# check <Addon> <repository> <files...>: the .lua files and Locales, against SOURCE.
check() {
  NAME=$1
  REPO=$2
  shift 2
  SHA=$(cat "Libs/$NAME/SOURCE")
  TMP=$(mktemp -d)
  git init -q "$TMP"
  git -C "$TMP" fetch -q --depth 1 "https://github.com/setalias/$REPO.git" "$SHA"
  git -C "$TMP" checkout -q FETCH_HEAD
  for f in "$@"; do
    cmp "$TMP/$f" "Libs/$NAME/$f" || status=1
  done
  diff -r "$TMP/Locales" "Libs/$NAME/Locales" || status=1
  if [ -d "Libs/$NAME/media" ]; then
    # Only the .tga textures the built-in copy uses (no banner, no source pictures).
    for f in "Libs/$NAME"/media/*; do
      cmp "$TMP/media/$(basename "$f")" "$f" || status=1
    done
  fi
  # Nothing here that the repository does not have.
  for f in "Libs/$NAME"/*.lua; do
    [ -f "$TMP/$(basename "$f")" ] || { echo "extra file $f" >&2; status=1; }
  done
  rm -rf "$TMP"
  if [ "$status" -ne 0 ]; then
    echo "Libs/$NAME differs from $REPO $SHA: run tools/sync-to-bagsnasty.sh in $REPO" >&2
    exit 1
  fi
  echo "check-bundle: Libs/$NAME matches $REPO $SHA"
}

check PackYerBags packyerbags Core.lua Skill.lua Pawn.lua Rules.lua Loot.lua Window.lua Swap.lua Watch.lua Gamepad.lua Pages.lua Options.lua
check FullSend fullsend Core.lua Mail.lua MailBox.lua Others.lua MailPanel.lua Settings.lua
