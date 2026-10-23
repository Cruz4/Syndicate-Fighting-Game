# Assets — what exists today vs what you need

## Honest status (Phase 1–3 code)

**No production art is being generated in this agent work.** The playable client uses:

- **Isometric floor** — colored diamond tiles drawn in code (`apartment.gd` `_draw`)
- **Avatars** — simple `Polygon2D` bodies + name labels (`player.gd`, `remote_peer.tscn`)
- **Furniture** — colored rectangles (“PC”, couch, lamp) from `furni_catalog.json`, not sprites
- **Animations** — none (no walk cycles, sit poses, or emotes yet)
- **Character modules / paper doll clothes** — not implemented; only a data shape in the GDD

That is intentional for **systems first** (multiplayer, door, knock, audio bleed stub). Art is a **parallel track** you or an artist (or a dedicated art agent + pipeline) must feed in.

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
