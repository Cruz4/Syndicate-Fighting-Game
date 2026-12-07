# START HERE — agent work is done; you only run it on your PC

## Current state (read this once)

| Who | Status |
|-----|--------|
| **Cloud agent** | **Finished** for “get on PC and play.” Code, server, bridge, Kenney 2D+3D art, docs, and `PLAY.bat` are on branch **`cursor/studio-world-integration-1759`** ([PR #2](https://github.com/Cruz4/Syndicate-Fighting-Game/pull/2)). |
| **You** | **Not started** until you use a Windows PC with Godot 4.7. Nothing else is blocking. |
| **Custom branded art** | **Optional later.** Not required to play. Ignore `docs/ASSETS-FROM-YOU.md` until you want your own look. |
| **Firebase / API secrets** | **Not required** for MVP. Ignore until production AKAsheet embed. |

There is **no** “send files first” step. All play assets are **already inside the repo** under `client/assets/`.

**Look:** default **isometric** room (Habbo/Coke-style camera, not top-down). Art is CC0 **Kenney iso furni** + **Screaming Brain** walls/floors — not original Coke/Habbo sprites. Engine behavior is ported from [Coke-Studios-Source](https://github.com/jtieri/Coke-Studios-Source); see [docs/COKE-STUDIOS-ENGINE.md](./docs/COKE-STUDIOS-ENGINE.md) and [docs/ART-QUALITY.md](./docs/ART-QUALITY.md).

**Full product bible (hand to any AI):** [docs/AI-BUILD-BLUEPRINT.md](./docs/AI-BUILD-BLUEPRINT.md) — vision, coexistence with Studio 4000 + AKAsheet, constraints, phases, engine rules.

---

## What you do on the computer (only this)

### Step A — Get the folder on your PC (pick one)

- **Merge [PR #2](https://github.com/Cruz4/Syndicate-Fighting-Game/pull/2)** on GitHub, then `git pull` on `main`, **or**
- On the PC: `git fetch && git checkout cursor/studio-world-integration-1759`

You need the folder: **`Syndicate-Fighting-Game/studio-world/`** (or the same tree after you split to `Studio-World`).

### Step B — Play (one action + one key)

1. Install **[Godot 4.7](https://godotengine.org/download)** if you do not have it (one-time).
2. **Double-click `studio-world/PLAY.bat`**
3. When Godot opens, press **F5**

You should see the **Studio World lobby** → click **Host studio** or **Explore studio building**.

That is the full task. Server and bridge start automatically in the background.

### If Godot does not open automatically

- Open Godot yourself → **Import** → select **`studio-world/client/project.godot`** → **F5**  
- Or put your Godot.exe path in **`studio-world/tools/godot_path.txt`** (copy from `godot_path.txt.example`) and run **`PLAY.bat`** again.

---

## What is already in the repo (you do not upload anything)

- Game code: `client/`, `server/`, `bridge/`
- **2D isometric furni:** `client/assets/furni_iso/`
- **3D avatar GLB:** `client/assets/characters/character-male-a.glb`
- **2D avatar sprite:** `client/assets/characters/host_male_a.png`

---

## Optional (same day, not required to “be up and running”)

| Optional | When |
|----------|------|
| Second Godot window → **Visit studio** | Test multiplayer |
| Install **Studio 4000** + click in-game PC | Real DAW launch |
| Run **`scripts/split-into-studio-world-repo.sh`** | Own repo `Cruz4/Studio-World` |
| Drop art in **`client/assets/incoming/`** | When you have **custom** art (not Kenney) |

---

## Controls in the apartment

Click to walk · **T** chat · **K** knock · **L** door · **P** phone (browser) · **S** shop · **B** sim studio audio (host)

More detail: [PLAY.md](./PLAY.md)
