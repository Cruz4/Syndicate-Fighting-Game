# Godot agent skills (external)

Official collection: [awesome-gamedev-agent-skills — skills/godot](https://github.com/gamedev-skills/awesome-gamedev-agent-skills/tree/main/skills/godot)

**15 skills**, all pinned to **Godot 4.7** — same version as `studio-world/client/project.godot`.

## Install on your machine (Cursor)

From any folder (or this repo root):

```bash
npx skills add gamedev-skills/awesome-gamedev-agent-skills -a cursor
```

Preview only:

```bash
npx skills add gamedev-skills/awesome-gamedev-agent-skills --list
```

Godot-only subset (if the CLI supports `--skill` per bundle):

```bash
npx skills add gamedev-skills/awesome-gamedev-agent-skills --skill godot-gdscript --skill godot-tilemap --skill godot-multiplayer
```

Also install the **router** skill from the same repo so the agent picks the right file automatically.

Docs: [INSTALLATION.md](https://github.com/gamedev-skills/awesome-gamedev-agent-skills/blob/main/docs/INSTALLATION.md)

## Map: skills → Studio World

| Skill | Use for Studio World |
|-------|----------------------|
| **godot-gdscript** | Typing, `@rpc`, autoload patterns — general client code |
| **godot-nodes-scenes** | Scene tree, instancing avatars/furni from catalog |
| **godot-tilemap** | **Replace** hand-drawn `_draw()` floor with `TileMapLayer` + isometric tileset |
| **godot-2d-movement** | **Upgrade** click-to-walk to `CharacterBody2D` or smoother grid locomotion |
| **godot-ui-control** | Phone frame, navigator, chat, knock banner layout |
| **godot-animation** | Avatar walk/sit/emote when you have sprite sheets |
| **godot-audio** | **Replace** procedural bleed with buses: `HallBleed`, `InRoom`, `Voice` |
| **godot-multiplayer** | Optional **Phase 2b**: migrate presence from custom WebSocket to ENet + `@rpc` (or keep Node server for AKAsheet tokens) |
| **godot-signals-groups** | Furni interact, door events, groups for "room owner" |
| **godot-resources** | `FurniCatalog`, `AvatarOutfit` as `.tres` / JSON resources |
| **godot-gdscript-headless-testing** | CI for grid/nav and API client logic |
| **godot-export** | Windows export for Steam/itch |
| **godot-shaders** | Wall grime, neon studio look, TV screen for stream texture |
| **godot-physics** | If you add click-ray pick for furni |
| **godot-3d-essentials** | Not needed unless you add 3D public plaza |
| **godot-csharp** | Not used (this client is GDScript) |

## What these skills do **not** cover

- **Art production** — sprites, furni, avatar modules → see [ASSETS.md](./ASSETS.md) and the repo’s cross-engine **asset workflow** skills (art direction), not only `skills/godot`.
- **Studio 4000 / AKAsheet** — stay in [GAME-INTEGRATION.md](./GAME-INTEGRATION.md).
- **Live DAW streaming** — WebRTC/SFU; `godot-audio` helps mix buses once a stream exists.

## Suggested next implementation order (with skills loaded)

1. `godot-tilemap` — real floor/wall tiles + custom data (`blocked`, `sit`).
2. `godot-animation` + assets — avatar modules/clothes layers.
3. `godot-audio` — bus layout for Phase 3 real stream.
4. `godot-multiplayer` — evaluate ENet vs keeping `studio-world/server` for auth/SFU.

When you open **Studio World** in Cursor on your PC, install the skills once; then prompts like “convert apartment floor to TileMapLayer” will follow Godot 4.7 primary docs instead of ad-hoc code.
