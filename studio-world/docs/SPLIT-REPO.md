# Split into `Cruz4/Studio-World` (no overwrites)

This keeps **Studio-4000**, **BAR/AKAsheet**, and **Syndicate-Fighting-Game** intact. You add a **new** repo; nothing is force-pushed into upstream product trees.

## One command (your PC, logged into `gh`)

From the **Syndicate** repo after merging PR #2 (or on branch `cursor/studio-world-integration-1759`):

```bash
chmod +x studio-world/scripts/split-into-studio-world-repo.sh
./studio-world/scripts/split-into-studio-world-repo.sh
```

That creates **`Cruz4/Studio-World`** (private), copies `studio-world/` to the repo **root**, and pushes `main`.

## Manual (GitHub website)

1. GitHub → **New repository** → name **`Studio-World`** → private → **no** README/license.
2. On your machine:

```bash
cd studio-world
git init -b main
git add -A
git commit -m "Initial Studio World MVP"
git remote add origin https://github.com/Cruz4/Studio-World.git
git push -u origin main
```

Open **`client/`** in Godot from this new clone going forward.

## After split

| Repo | Role |
|------|------|
| **Cruz4/Studio-World** | Godot MMO + server + bridge + docs |
| **Cruz4/Syndicate-Fighting-Game** | Fighter only; optional delete `studio-world/` later |
| **Cruz4/Studio-4000** | DAW (unchanged) |
| **Cruz4/BAR-4-BAR-CURSOR-5-29-2026** | AKAsheet (unchanged) |

Optional: add a one-line pointer in Syndicate `README.md` to Studio-World — do **not** remove fighter code.
