# Play Studio World — one task on your PC

**No Firebase, no API keys, no AKAsheet login** required to play the MVP. Secrets come later for production embed/auth.

## The one thing you do

1. **Install [Godot 4.7](https://godotengine.org/download)** (Standard, 64-bit) if you do not have it yet.
2. **Double-click `PLAY.bat`** in this folder (`studio-world`).

That script installs Node deps, starts the game server, tries to open the Godot project, and leaves a small window running the server.

3. In Godot, press **F5** (Play). In the game: **Host studio** or **Explore studio building**.

To test with a friend or a second window: run Godot again (Project → Run, or duplicate instance) and choose **Visit studio**.

---

## Where the art already lives (you do not need to hunt files)

| What you see in-game | Folder (committed in git) |
|----------------------|---------------------------|
| Isometric floor, walls, couch, desk, TV/PC, bed | `client/assets/furni_iso/*.png` |
| 2D avatar fallback sprite | `client/assets/characters/host_male_a.png` |
| **3D avatar** (SubViewport, walk/idle when Godot imports GLB) | `client/assets/characters/character-male-a.glb` |
| Extra 3D prop sample | `client/assets/models/desk.obj` |
| Room layout + furni IDs | `client/data/furni_catalog.json`, `room_template_60.json` |

Full Kenney source zips are **not** in git (size/license housekeeping). Re-download anytime:

```powershell
# optional — only if you deleted curated PNGs/GLB
bash scripts/fetch-kenney-assets.sh
bash scripts/import-kenney-curated.sh
```

(Git Bash from Git for Windows, or WSL.)

---

## Optional same session (not required to “play”)

| Want | Do once |
|------|---------|
| Godot not auto-found | Put full path in `tools/godot_path.txt` (see `tools/godot_path.txt.example`) |
| Launch **Studio 4000** from the in-game PC | Install DAW; if not default path, set `tools/studio4000_path.txt` |
| Split to **`Cruz4/Studio-World`** repo | Run `scripts/split-into-studio-world-repo.sh` (see `docs/SPLIT-REPO.md`) |

---

## Your custom 3D / branded art (when you have it)

We **did not** block you from playing — Kenney CC0 is the placeholder. For **your** Coke/Habbo-style look, read **`docs/ASSETS-FROM-YOU.md`** and drop files in **`client/assets/incoming/`** (or send a Drive link in chat). That doc is the explicit ask list.

---

## Controls (in apartment)

- Click tiles — walk  
- **T** chat · **K** knock · **L** door · **P** phone (browser AKAsheet) · **S** shop · **B** sim studio audio (host)

Server must stay running (`PLAY.bat` window). Close that window to stop multiplayer.
