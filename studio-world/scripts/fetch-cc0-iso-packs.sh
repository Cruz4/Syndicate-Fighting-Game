#!/usr/bin/env bash
# Download CC0 isometric packs (OpenGameArt + Kenney). Safe to re-run.
set -euo pipefail
ROOT="$(cd "$(dirname "$0")/.." && pwd)"
DL="$ROOT/client/assets/_downloads"
mkdir -p "$DL"

fetch() {
  local url="$1" out="$2"
  if [[ -f "$out" && -s "$out" ]]; then
    echo "skip (exists) $out"
    return
  fi
  echo "GET $url"
  curl -fsSL -o "$out" "$url"
}

OGA="https://opengameart.org/sites/default/files"
fetch "$OGA/sbs_-_isometric_stone_soup.zip" "$DL/sbs_stone_soup.zip"
fetch "$OGA/sbs_-_isometric_town_pack.zip" "$DL/sbs_town.zip"
fetch "$OGA/sbs_-_isometric_object_tiles.zip" "$DL/sbs_objects.zip"
fetch "$OGA/kenney_isometricCity.zip" "$DL/kenney_isometric_city.zip" || true
fetch "$OGA/Dungeon%20Pack%20%282.3%29.zip" "$DL/kenney_dungeon_pack.zip"
fetch "$OGA/kenney_RPGurbanPack.zip" "$DL/kenney_rpg_urban.zip"
fetch "$OGA/kenney_furniturePack.zip" "$DL/kenney_furniture.zip"
fetch "https://kenney.nl/media/pages/assets/mini-characters/bfc7e272b4-1774770718/kenney_mini-characters.zip" "$DL/kenney_mini_characters.zip"
# Kenney isometric dungeon (itch mirror on OGA sometimes) — prototype tiles on kenney site
fetch "https://kenney.nl/media/pages/assets/isometric-dungeon/017468c886-1677694290/kenney_isometricDungeon.zip" "$DL/kenney_isometric_dungeon.zip" || true

echo "Downloads in $DL"
