# Assets — what exists today vs what you need

**Play now:** art is already in `client/assets/` — see [PLAY.md](../PLAY.md).  
**Your custom 3D/furni:** explicit checklist in [ASSETS-FROM-YOU.md](./ASSETS-FROM-YOU.md) and drop folder `client/assets/incoming/`.

## Honest status (updated)

**v1 visual pass (Kenney CC0)** is in the repo under `client/assets/furni_iso/` and `client/assets/characters/`:

- **Isometric floor/walls** — Kenney Furniture Kit isometric PNGs
- **Furniture** — isometric sprites (desk, sofa, TV/PC, bed, chair) from the same pack
- **Avatars** — Kenney Mini Characters preview sprites (+ `character-male-a.glb` for future 3D viewport)
- **Animations** — not wired yet (GLB includes walk/sit in Godot after import)

See `client/assets/CREDITS.md`. Re-fetch zips with `scripts/fetch-kenney-assets.sh` (not committed).

Custom branded art, paper-doll clothes, and sponsor SKUs are still **your** art track.

## What Coke-style games need (target)

| Category | Spec (typical) | Source options |
|----------|----------------|----------------|
| **Avatar** | 8-dir or 4-dir isometric walk, sit, wave; layered shirt/pants/hair | Commission; SpriteForge / Aseprite; AI-assisted with human cleanup |
| **Furniture** | Isometric sprites per item, rotation variants (1–4) | Same; sponsor brands as separate SKU sheets |
| **Room** | Wall/floor texture sets, door frames | Tileable PNG; palette swaps for premium skins |
| **UI** | Navigator, phone frame, infostand | AKAsheet-adjacent brand; grunge/neon studio vibe |
| **Public buildings** | Hallway modules, elevator, signage | Modular kitbash |

Reference **interaction** from Coke Music / Habbo docs in `docs/GDD.md` — **do not** rip their copyrighted sprites.

## Recommended pipeline (when you start art)

1. Fix **tile size** in `GameConfig.TILE_W / TILE_H` (currently 64×32).
2. Add `client/assets/avatars/`, `client/assets/furni/` with Godot `.import` settings (filter off for pixel look).
3. Extend `furni_catalog.json`:

   ```json
   { "sku": "studio_pc", "texture": "res://assets/furni/studio_pc.png", "footprint": [1, 1], "rotations": 1 }
   ```

4. Replace `_draw()` furni blocks with `Sprite2D` spawned from catalog.
5. **AnimationPlayer** or sprite sheets for avatar states; sync facing from movement vector.

## Can Syndicate Fighting Game assets be reused?

**Mostly no for visuals.**

| Fighting game (`game/`) | Studio World |
|-------------------------|--------------|
| **Side-view** fighter sprites, hitboxes, huge move sets | **Isometric** walk/sit scale (~32px tall V-ego style) |
| `Characters/Extracted/*` action packs | Wrong angle and pose count for room navigation |
| Stages as 2D parallax | Room grid interiors |

**Possible reuse (optional):**

- **`game/assets/music/*.ogg`** — ambient/plaza BGM (not legally “automatic”; same project owner OK).
- **Voice barks** — easter eggs in apartments, not avatar lip-sync.
- **Godot patterns** — autoloads, input hub ideas; not sprites.
- **Brand vibe** — COMMODIOUS / Syndicate aesthetic in UI skin only.

Do **not** expect to drop fighter PNGs into the isometric client without new art.

## Who makes assets?

- **You / your team** — primary for branded look and sponsor furni.
- **This repo** — code + JSON catalog + placeholders until you drop PNGs in.
- **Separate art brief** — use `docs/GDD.md` + Coke wiki links as mood board; deliver sheets to `client/assets/`.

Phase 4+ can add a `tools/import_furni.py` similar to `tools/import_packs.py` in the fighting game, but for isometric catalog metadata — only when real art exists.
