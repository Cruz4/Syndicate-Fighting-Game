# Drop your custom art here

The game **already ships** Kenney CC0 placeholders under `../furni_iso/` and `../characters/`. This folder is for **your** branded / final art.

## Drop zones

| Subfolder | You provide | Used for |
|-----------|-------------|----------|
| `avatars/` | `.glb` or `.fbx` + optional texture PNG | Replace host avatar (isometric 3D mini-char style) |
| `avatars/sprites/` | PNG sheets or 4–8 direction walk frames | 2D isometric avatar if no GLB |
| `furni/` | Isometric PNGs `{name}_NE.png` … `_SW.png` | New shop / room items |
| `rooms/` | Floor/wall sets, modular hallway pieces | Building hall + premium skins |
| `ui/` | Phone frame, HUD chrome | Phase 4+ polish |

## Formats we import easiest

- **3D avatar / props:** GLB (Draco OK), one rig, walk + idle clips named `walk` / `idle`
- **2D furni:** 256–512px tall isometric PNG, four rotations (NE, NW, SE, SW) matching Kenney naming
- **Tile size:** match `GameConfig` 64×32 isometric grid in `scripts/autoload/game_config.gd`

After you drop files, tell the agent (or open a PR): which SKU names map to which files. We wire `furni_catalog.json` and shop SKUs — no overwrite of Studio-4000 or AKAsheet repos.

See **`docs/ASSETS-FROM-YOU.md`** for the full checklist and optional Drive upload.
