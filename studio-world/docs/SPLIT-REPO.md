# Split into `Cruz4/Studio-World` (no overwrites)

This keeps **Studio-4000**, **BAR/AKAsheet**, and **Syndicate-Fighting-Game** intact. You add a **new** repo; nothing is force-pushed into upstream product trees.

**Preferred:** create an **empty** private repo on GitHub, then let the cloud agent push (or run the script below).

## Create the empty repo (required once)

1. Open [github.com/new](https://github.com/new?owner=Cruz4&name=Studio-World&visibility=private)
2. Owner **Cruz4**, name **`Studio-World`**, **Private**
3. **Do not** check README / .gitignore / license
4. Create repository

Then either reply in the agent chat (“created”) so it can push, or run the one-command split on your PC.

## One command (your PC, logged into `gh` as Cruz4)

From the **Syndicate** repo on branch `cursor/studio-world-integration-1759`:

```bash
chmod +x studio-world/scripts/split-into-studio-world-repo.sh
./studio-world/scripts/split-into-studio-world-repo.sh
```

That creates **`Cruz4/Studio-World`** if missing (needs `gh` with create permission), copies `studio-world/` to the repo **root**, and pushes `main`.

## Manual push (if empty repo already exists)

```bash
cd studio-world
git init -b main
git add -A
git commit -m "Initial Studio World MVP"
git remote add origin https://github.com/Cruz4/Studio-World.git
git push -u origin main
```

Open **`client/`** in Godot from the new clone going forward.

## After split

| Repo | Role |
|------|------|
| **Cruz4/Studio-World** | Godot MMO + server + bridge + docs |
| **Cruz4/Syndicate-Fighting-Game** | Fighter only; optional delete `studio-world/` later |
| **Cruz4/Studio-4000** | DAW (unchanged) |
| **Cruz4/BAR-4-BAR-CURSOR-5-29-2026** | AKAsheet (unchanged) |

Optional: add a one-line pointer in Syndicate `README.md` to Studio-World — do **not** remove fighter code.
