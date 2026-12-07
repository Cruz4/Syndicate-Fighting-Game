#!/usr/bin/env bash
set -euo pipefail
ROOT="$(cd "$(dirname "$0")/.." && pwd)"
K="$ROOT/client/assets/kenney"
ISO="$K/furniture_unpack/Isometric"
DEST="$ROOT/client/assets/furni_iso"
mkdir -p "$DEST" "$ROOT/client/assets/characters" "$ROOT/client/assets/models"
unzip -q -o "$K/furniture.zip" -d "$K/furniture_unpack"
unzip -q -o "$K/mini-characters.zip" -d "$K/chars_unpack"
for base in floorFull floorHalf wallHalf doorwayOpen desk chairDesk loungeSofa cabinetTelevision computerScreen bedSingle table sideTable; do
  for suf in SW SE NW NE; do
    src="$ISO/${base}_${suf}.png"
    [[ -f "$src" ]] && cp "$src" "$DEST/${base}_${suf}.png"
  done
done
cp "$K/chars_unpack/Previews/character-male-a.png" "$ROOT/client/assets/characters/host_male_a.png"
cp "$K/chars_unpack/Models/GLB format/character-male-a.glb" "$ROOT/client/assets/characters/character-male-a.glb"
cp "$K/furniture_unpack/Models/desk.obj" "$ROOT/client/assets/models/desk.obj"
cp "$K/furniture_unpack/Models/desk.mtl" "$ROOT/client/assets/models/"
echo "Curated Kenney assets updated under client/assets/"
