# Coke Studios isoengine (reference port)

Studio World borrows **layout and rendering rules** from the decompiled [Coke-Studios-Source](https://github.com/jtieri/Coke-Studios-Source) (Director/Lingo). We do **not** ship Coca-Cola branding or original Coke art.

## What we ported (Godot)

| Lingo source | Godot |
|--------------|--------|
| `IsoConstants.ls` | `coke_studios_engine.gd` — scene 760×520, sq 34, Y/X rot 45°/30°, layer map |
| `IsoGrid.doDepthCalcs` | `CokeStudiosEngine.build_depth_map()` |
| `IsoScene.calcGridToViewPoint` | `CokeStudiosEngine.calc_grid_to_view()` / `calc_view_point()` |
| `AStarBU.findPath` | `iso_astar.gd` — 8-way grid A* with diagonal corner checks |
| Avatar draw channel `av` / shadow `avsd` | `IsoDepth.sort_key(g, layer)` |
| `TYPE_*` furni scripts | `coke_type` in `furni_catalog.json` + `FurniType` enum |

Toggle flags in `game_config.gd`:

- `USE_COKE_DEPTH` — per-tile base depth + layer offset for `z_index`
- `USE_COKE_ASTAR` — pathfinding instead of greedy step walk

## Coordinate mapping

Coke uses **1-based** `(iRow, iCol)` on the floor map. Studio World uses **0-based** `Vector2i(x, y)`:

- `x` ↔ `iCol`
- `y` ↔ `iRow`

Feet position stays on our **64×32** diamond grid (Kenney iso art). Coke’s **34px** square size is kept as `COKE_SQ_SIZE_REF` for projection math and docs only.

## Room walls (Kenney + Coke layout)

- **Floor:** `floorFull` on **every** grid cell.
- **Walls:** `wallHalf` only on the **two back edges** (`x == 0` or `y == 0`) — not on all four borders. Painting `wallHalf` on the camera-facing edges creates a “picket fence” and makes avatars look like they stand outside the room.
- **Walk block:** same back edges only; front/side tiles stay walkable toward the camera.
- **Door:** `doorwayOpen` on the front-east edge tile (see `apartment.gd`).

Helpers: `iso_room_draw.gd`.

## Depth sweep (why it matters)

Classic isometric rooms need a **consistent draw order** so avatars walk in front of or behind furni on neighboring tiles. Coke assigns each floor square a **base depth** by sweeping diagonals (`doDepthCalcs`), then adds **stack layers** (`Base`, `av`, …) from `aLayerMap`.

We combine base depth + layer id into `z_index` while `YSort` still uses foot Y for fine overlap.

## Furni types

Original client resolves behavior with `script("TYPE_" & sType)` (chair sit, sofa, desk, TV, etc.). Our catalog maps items with `"coke_type": "Chair"` (etc.) for future interaction; visuals remain CC0 Kenney iso bases.

## Large vs small layouts

Coke constants define a **large** studio grid (15×15 @ sq 51) and a **full** 30×30 map for other scenes. The MVP apartment uses **8×6** (`room_template_60.json`) — same engine rules, smaller footprint.

## Further reading in the archive

- `Recycler/FurniFactory/Cast isoengine ParentScript 2 - IsoConstants.ls`
- `Recycler/FurniFactory/Cast isoengine ParentScript 5 - IsoGrid.ls` — `doDepthCalcs`
- `Recycler/FurniFactory/Cast isoengine ParentScript 1 - IsoScene.ls` — projection
- `Clients/.../Cast External ParentScript 37 - AStarBU.ls` — pathfinding
