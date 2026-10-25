#!/usr/bin/env bash
set -euo pipefail
ROOT="$(cd "$(dirname "$0")/.." && pwd)"
DL="$ROOT/client/assets/_downloads"
mkdir -p "$DL" "$ROOT/client/assets/stardew"
ZIP="$DL/kenney_rpg_urban.zip"
[[ -s "$ZIP" ]] || curl -fsSL -o "$ZIP" "https://opengameart.org/sites/default/files/kenney_RPGurbanPack.zip"
unzip -q -o "$ZIP" "Tilemap/tilemap_packed.png" "Sample.png" -d "$DL/urban_unpack"
cp "$DL/urban_unpack/Tilemap/tilemap_packed.png" "$ROOT/client/assets/stardew/tilemap_packed.png"
echo "OK: client/assets/stardew/tilemap_packed.png"
