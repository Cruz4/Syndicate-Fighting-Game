#!/usr/bin/env bash
# Promote this folder to its own Git repo (Cruz4/Studio-World) without touching
# Studio-4000, BAR/AKAsheet, or deleting the copy under Syndicate-Fighting-Game.
set -euo pipefail

ROOT="$(cd "$(dirname "$0")/.." && pwd)"
TARGET="${1:-Studio-World}"
REMOTE="${2:-git@github.com:Cruz4/Studio-World.git}"

WORKDIR="$(mktemp -d)"
trap 'rm -rf "$WORKDIR"' EXIT

echo "Copying $ROOT -> $WORKDIR (excluding node_modules, vendor)..."
mkdir -p "$WORKDIR/repo"
(
  cd "$ROOT"
  tar cf - . \
    --exclude=node_modules \
    --exclude=vendor \
    --exclude='client/assets/kenney/*.zip' \
    --exclude='client/assets/kenney/furniture_unpack' \
    --exclude='client/assets/kenney/chars_unpack'
) | (cd "$WORKDIR/repo" && tar xf -)

cd "$WORKDIR/repo"
git init -b main
git add -A
git commit -m "Initial import: Studio World MVP (from Syndicate-Fighting-Game/studio-world/)"

if gh repo view "Cruz4/$TARGET" >/dev/null 2>&1; then
  echo "Remote Cruz4/$TARGET exists — pushing main..."
  git remote add origin "$REMOTE"
  git push -u origin main
else
  echo "Creating Cruz4/$TARGET and pushing..."
  gh repo create "Cruz4/$TARGET" --private \
    --description "Isometric social studio MMO — Studio 4000 + AKAsheet (Godot)" \
    --source=. --remote=origin --push
fi

echo ""
echo "Done. Canonical game repo: https://github.com/Cruz4/$TARGET"
echo "Syndicate-Fighting-Game/studio-world/ is unchanged — remove later if you want a lean fighter checkout."
