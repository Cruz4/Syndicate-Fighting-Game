# Optional later — your custom art (NOT required to play)

**Stop:** if you are trying to get the game running on your PC, close this file and read **[START-HERE.md](../START-HERE.md)** instead. You do **not** need to send any files to play.

This page is only for when **you** have **replacement** branded 3D/furni (not Kenney). Kenney CC0 is already in the repo (see [PLAY.md](../PLAY.md)).

---

## Already in git (no upload needed)

| Asset | Path |
|-------|------|
| Isometric furniture & tiles (2D) | `client/assets/furni_iso/` (40+ PNGs, 4 rotations each for core set) |
| Host 2D sprite | `client/assets/characters/host_male_a.png` |
| Host **3D** GLB (Kenney mini character) | `client/assets/characters/character-male-a.glb` |
| Sample 3D desk OBJ | `client/assets/models/desk.obj` |
| Catalog / starter room | `client/data/furni_catalog.json`, `room_template_60.json` |

Godot shows **2D isometric room + furni**; your avatar uses the **GLB in a SubViewport** when import succeeds (first open may reimport ~10s).

Optional local re-download of full Kenney packs (not in git): `scripts/fetch-kenney-assets.sh` + `scripts/import-kenney-curated.sh`.

---

## Please send when you have them (reply in chat or drop in repo)

Answer these so we can wire art without guessing:

### 1. Avatars (pick one track)

- [ ] **Track A — 3D mini characters** (Habbo/Coke Music–style, not side-view fighters)  
  - Files: `.glb` per outfit OR one rig + texture swaps  
  - Animations: at least **idle** + **walk** (8-dir optional; we mirror on X today)  
  - Drop in: `client/assets/incoming/avatars/`

- [ ] **Track B — 2D isometric sprites**  
  - Files: walk cycle PNGs, 4 or 8 directions, ~32–64px “foot” on tile  
  - Drop in: `client/assets/incoming/avatars/sprites/`

**Question for you:** Male/female base count? Paper-doll layers (hair, top, pants, shoes)?

### 2. Furniture & studio props

- [ ] Isometric PNGs with **NE, NW, SE, SW** suffixes (same convention as `furni_iso/`)  
- [ ] Sponsor-branded items (mic, soda machine, poster) as separate SKUs  
- Drop in: `client/assets/incoming/furni/`

**Question for you:** List of must-have room items for v1 (desk, couch, TV, vocal booth, etc.)?

### 3. Public building / hallway

- [ ] Modular hallway tiles, elevator, directory sign, unit doors  
- Drop in: `client/assets/incoming/rooms/`

Today the **building hall is UI-only** (list of units). Your modules replace that with a walkable iso floor in a later pass once files exist.

### 4. UI / phone chrome

- [ ] AKAsheet phone frame, chat bubbles, shop panel skin  
- Drop in: `client/assets/incoming/ui/`

---

## How to deliver (phone-friendly)

1. **Google Drive / Dropbox link** in Cursor chat with folder names matching the table above.  
2. Or **git**: copy into `client/assets/incoming/` on your PC and push to `Studio-World` after split.  
3. **Do not** replace files inside `Studio-4000` or `BAR` repos — only this game tree.

---

## What we are *not* waiting on to play

| Item | MVP |
|------|-----|
| Firebase / AKAsheet secrets | Browser link only (**P**) |
| Studio 4000 real audio stream | Sim meter (**B**) + bridge |
| Your custom 3D | Kenney GLB + iso PNGs already committed |
| LiveKit / video | Not in MVP |

---

## Reference specs (for your artist or AI cleanup)

- Grid: **64×32** isometric diamonds (`GameConfig.TILE_W/H`)  
- Camera: fixed iso, click-to-walk (not FPS)  
- Mood: social studio MMO — grunge/neon studio, not Coca-Cola branding  

When files arrive, we update `furni_catalog.json`, shop SKUs in `server/catalog.mjs`, and avatar scene paths — on branch only until you approve.
