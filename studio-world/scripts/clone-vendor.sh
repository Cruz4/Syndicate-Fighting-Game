#!/usr/bin/env bash
# Refresh read-only clones for local reference. Does not modify upstream repos.
set -euo pipefail
ROOT="$(cd "$(dirname "$0")/.." && pwd)"
mkdir -p "$ROOT/vendor"
clone_or_pull() {
  local url="$1"
  local dir="$2"
  if [[ -d "$dir/.git" ]]; then
    git -C "$dir" pull --ff-only
  else
    git clone --depth 1 "$url" "$dir"
  fi
}
clone_or_pull "https://github.com/Cruz4/Studio-4000.git" "$ROOT/vendor/Studio-4000"
clone_or_pull "https://github.com/Cruz4/BAR-4-BAR-CURSOR-5-29-2026.git" "$ROOT/vendor/BAR-4-BAR-CURSOR-5-29-2026"
echo "Vendor trees ready under $ROOT/vendor/"
