#!/usr/bin/env bash
# Rebuild the Steam Workshop staging folder for Vehicle Repair Overhaul ++.
set -euo pipefail

REPO_ROOT="$(cd "$(dirname "${BASH_SOURCE[0]}")/.." && pwd)"
ZOMBOID_DIR="${ZOMBOID_DIR:-$HOME/Zomboid}"
MOD_ID="VehicleRepairOverhaulPP"
STAGE="$ZOMBOID_DIR/Workshop/$MOD_ID"
WORKSHOP_CONTENT_DIR="${WORKSHOP_CONTENT_DIR:-$HOME/.local/share/Steam/steamapps/workshop/content/108600}"

if [[ ! -d "$REPO_ROOT/42" ]]; then
    echo "Mod source not found: $REPO_ROOT/42" >&2
    exit 1
fi

# Contents/ may only contain mods, maps, buildings or creative folders.
rm -rf "$STAGE/Contents"
mkdir -p "$STAGE/Contents/mods/$MOD_ID"
cp -a "$REPO_ROOT/42" "$STAGE/Contents/mods/$MOD_ID/42"
cp "$REPO_ROOT/README.md" "$STAGE/Contents/mods/$MOD_ID/README.md"
cp "$REPO_ROOT/publish/workshop.txt" "$STAGE/workshop.txt"
cp "$REPO_ROOT/publish/preview.png" "$STAGE/preview.png"

echo "Synced Workshop item to $STAGE"

# The game prefers Steam Workshop copies over ~/Zomboid/mods.  Refresh any
# installed subscribed copy of this mod as well so local testing does not load
# stale files.  This only updates local files; it does not upload anything.
if [[ -d "$WORKSHOP_CONTENT_DIR" ]]; then
    for installed in "$WORKSHOP_CONTENT_DIR"/*/mods/"$MOD_ID"; do
        [[ -d "$installed" ]] || continue
        rm -rf "$installed/42"
        cp -a "$STAGE/Contents/mods/$MOD_ID/42" "$installed/42"
        cp "$STAGE/Contents/mods/$MOD_ID/README.md" "$installed/README.md"
        echo "Refreshed installed Workshop copy: $installed"
    done
fi

find "$STAGE" -maxdepth 4 -type f -printf '%P\n' | sort
