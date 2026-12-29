#!/usr/bin/env bash
# Rebuild the Steam Workshop staging folder for Vehicle Repair Overhaul ++.
set -euo pipefail

REPO_ROOT="$(cd "$(dirname "${BASH_SOURCE[0]}")/.." && pwd)"
ZOMBOID_DIR="${ZOMBOID_DIR:-$HOME/Zomboid}"
MOD_ID="VehicleRepairOverhaulPP"
STAGE="$ZOMBOID_DIR/Workshop/$MOD_ID"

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
find "$STAGE" -maxdepth 4 -type f -printf '%P\n' | sort
