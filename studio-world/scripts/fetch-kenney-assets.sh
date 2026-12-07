#!/usr/bin/env bash
# Re-download Kenney CC0 zips and refresh curated copies (does not touch other repos).
set -euo pipefail
ROOT="$(cd "$(dirname "$0")/.." && pwd)"
K="$ROOT/client/assets/kenney"
mkdir -p "$K"
curl -fsSL -o "$K/furniture.zip" "https://opengameart.org/sites/default/files/kenney_furniturePack.zip"
curl -fsSL -o "$K/mini-characters.zip" \
  "https://kenney.nl/media/pages/assets/mini-characters/bfc7e272b4-1774770718/kenney_mini-characters.zip"
echo "Extract and copy with: (see scripts/import-kenney-curated.sh)"
