# Studio World — MVP (branch deliverable)

This document describes what ships on **`cursor/studio-world-integration-1759`** inside `studio-world/` of Syndicate-Fighting-Game. Upstream **Studio-4000** and **BAR-4-BAR-CURSOR-5-29-2026** are not modified.

## Shipped (playable vertical slice)

| Area | What works |
|------|------------|
| **Godot client** | Isometric walk (click tiles), Kenney CC0 furni/sprites, optional Kenney GLB avatar in SubViewport |
| **Lobby** | Host / Visit demo unit, **Explore studio building** → building hall |
| **Building hall** | Live `/v1/building/status` (door mode, headcount, audio flag), enter any of 4 units |
| **Multiplayer** | WebSocket rooms, move/chat, door modes, knock / accept, visitor spawn gate |
| **Studio 4000 bridge** | Local WS on 39200, launch/focus PC, simulated meter → room bleed (Phase 3 stub) |
| **Shop / wallet** | Server catalog, demo coins (500 default), buy SKUs, HUD shop (**S**) |
| **Labels** | `POST /v1/label/create`, `GET /v1/labels` (JSON file persistence) |
| **AKAsheet** | **P** opens browser to akasheet.com; auth/embed stub `501` on server |
| **Docs + contracts** | GDD, phases, integration spec, bridge/door/postMessage contracts |

## Run locally (Windows PC recommended)

```bash
# Terminal 1 — game server (required for MP + building + shop)
cd studio-world/server && npm install && npm start

# Terminal 2 — Studio bridge (optional; Windows + Studio 4000.exe)
cd studio-world/bridge && npm install && npm start

# Godot 4.7 — open studio-world/client, F5
```

**Smoke test:** two Godot instances → one Host, one Visit → host sets door **Recording** (L) → guest **K** knock → host **Let in**. Open building hall from lobby with server running; enter `unit-2`. Press **S** in apartment to buy a demo item.

## Explicitly not in this MVP (production backlog)

- Real **WASAPI / SFU** stream from Studio 4000 into the game
- **Firebase** SSO and in-game **WebView** AKAsheet embed + upload ticket flow
- **LiveKit** (or similar) for TV/screen share in-world
- Persistent apartment layout / owned furni placement from shop purchases
- Proper auth (tokens), anti-cheat, scaling, ops
- Custom AAA art pipeline (Kenney placeholders only)

See [UPSTREAM-PATCHES.md](./UPSTREAM-PATCHES.md) for where those belong in product repos.

## Phase map (honest)

| Phase | MVP status |
|-------|------------|
| 1 Apartment + Bridge | Done (sim audio) |
| 2 Multiplayer | Done (display-name auth) |
| 3 Audio bleed | Sim only |
| 4 AKAsheet | Browser + server stub |
| 5 Video on TV | WS message type only |
| 6 Economy / building | Hall + shop + wallet file |
| 7 Labels HQ | Create/list API |

## Next repo step

When ready to split from the fighting-game repo, follow [REPO-STRATEGY.md](./REPO-STRATEGY.md) and push `studio-world/` to a dedicated **Studio-World** repository without touching Studio-4000 or BAR trees.
