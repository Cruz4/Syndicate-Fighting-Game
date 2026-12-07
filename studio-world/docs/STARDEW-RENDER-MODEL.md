# Stardew-style render model (optional dev mode)

**Default game view is isometric (Coke Music / Habbo), not this.** Set `GameConfig.WORLD_STYLE = "stardew"` only for top-down experiments.

# Stardew-style render model (reverse-engineered from reference)

Reference: [WeDias/StardewValley](https://github.com/WeDias/StardewValley) decompiled `Game1.cs` (techniques only — **do not** ship Stardew copyrighted art).

## Core constants (`Game1.cs`)

| Constant | Value | Meaning |
|----------|-------|---------|
| `smallestTileSize` | **16** | Source art tile (px) |
| `pixelZoom` | **4** | Scale factor |
| `tileSize` | **64** | World tile on screen (= 16 × 4) |
| `defaultResolutionX/Y` | 1280 × 720 | Base window |

Studio World maps this in `GameConfig`: `SRC_TILE=16`, `PIXEL_ZOOM=4`, `DISPLAY_TILE=64`.

## Camera (`UpdateViewPort`)

- Viewport is a **world-pixel rectangle** (not UI space).
- Target centers on farmer **`getStandingX()` / `getStandingY()`** (feet / standing point).
- Clamps so the view never shows void outside the map (unless map smaller than screen).
- Smooth follow: moves viewport toward target at **`getMovementSpeed()`** per frame until aligned; snap when player moves **> 64px** from last target.
- Optional **`viewportFreeze`**, **`viewportTarget`** for events.

Godot equivalent: `world_camera.gd` on `Camera2D` — smooth follow, integer snap, map bounds.

## World space

- **Top-down orthographic** (not isometric diamond grid).
- Maps via **xTile** layers: Back, Buildings, Front, AlwaysFront.
- Collision / “Buildings” layer uses tile picks at standing point.
- Farmer draw / hitbox uses **64×64** footprint; Y-sort by **`Position.Y`**.

Godot equivalent: tile grid + `z_index = int(position.y)` on characters and tall props.

## Pixels

- Art is **16×16**; rendered **nearest-neighbor** at 4× (crisp pixels, no blur).
- `project.godot`: `textures/canvas_textures/default_texture_filter=0` (Nearest).

## Assets for Studio World (legal)

- **Tiles / props:** Kenney [RPG Urban Pack](https://opengameart.org/content/rpg-urban-pack) (CC0) — `client/assets/stardew/tilemap_packed.png`
- **Not used:** Stardew `Content/` from the reference repo (copyright).

Toggle: `GameConfig.WORLD_STYLE` → `"stardew"` (default) vs `"iso"` (legacy).
