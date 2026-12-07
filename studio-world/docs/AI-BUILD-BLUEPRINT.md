# Studio World — Full AI Build Blueprint

**Audience:** Any AI engineer / agent implementing or extending Studio World.  
**Use:** Paste this entire document as the primary system prompt / product bible. Prefer this over inferring from chat history.  
**Canonical home:** [`Cruz4/Studio-World`](https://github.com/Cruz4/Studio-World) (dedicated repo).  
**Seed / mirror:** `studio-world/` inside `Cruz4/Syndicate-Fighting-Game` on branch `cursor/studio-world-integration-1759` (PR #2) until the split is pushed. Use `scripts/split-into-studio-world-repo.sh` or agent push after the empty GitHub repo exists.

---

## 0. One-sentence product

**Studio World** is an isometric social music MMO (Coke Music / Habbo *interaction patterns only*) where every player has a grid apartment/studio, the in-room **PC** launches the real **Studio 4000** DAW on Windows, and the in-game **phone** opens real **AKAsheet** — so creators and listeners coexist in a shared world without rebuilding either product inside Godot.

---

## 1. Vision (what the player feels)

1. You spawn into a **small, dense isometric studio apartment** — satellite / ¾ bird’s-eye view, diamond tile grid, furniture you walk behind and in front of.
2. You decorate with grid-snapped furni (sofa, desk, bed, TV/PC, gear). You sit. You click-to-walk.
3. You click the **Studio PC** → **Studio 4000** focuses on your Windows desktop. You record for real.
4. Guests in the hallway see your **door light** (away / open / recording / party / invite). Near your door they hear **muffled bass bleed**; inside (after knock/accept) they hear the full mix.
5. You open the **phone** → **AKAsheet** (friends, DMs, vault, feed, release rooms) without leaving the world.
6. Later: clothes/furni shops, sponsor studio gear, public multi-unit buildings, listening parties, record labels / HQ.

This is **not** a fighting game feature. The Syndicate Fighting Game repo currently *hosts* the package; the product is independent.

---

## 2. Non-negotiable constraints (fail the task if violated)

| Rule | Detail |
|------|--------|
| **No Coca-Cola / Coke Music IP** | No logos, sprites, sounds, names, or assets from Coke Studios / MyCoke. Interaction *patterns* only. Reference repo `jtieri/Coke-Studios-Source` for **engine math** (depth, layers, pathfinding) — never ship their art. |
| **Do not overwrite Studio 4000** | `https://github.com/Cruz4/Studio-4000` stays its own product. Integrate via Bridge / launch / optional upstream PRs. |
| **Do not overwrite AKAsheet (BAR)** | `https://github.com/Cruz4/BAR-4-BAR-CURSOR-5-29-2026` stays its own product. Integrate via WebView + APIs + postMessage. |
| **Do not fake the DAW or social app** | No toy sequencer that pretends to be Studio 4000. No mock social UI that replaces AKAsheet. |
| **Do not merge vendor code into Godot** | Clone under `vendor/` (gitignored) for reference only. |
| **Camera = isometric satellite** | Habbo / Coke Music style. **Not** Zelda top-down, **not** Stardew farm cam as default. `WORLD_STYLE := "iso"`. |
| **Tight grid rooms** | Small footprints (MVP 8×6 walkable-ish with back walls). Y-sort / Coke depth so avatars occlude correctly. |
| **Windows-first for recording** | Studio 4000 is Windows + JUCE. macOS host recording is out of scope for v1. |
| **PC play path stays simple** | Ideal: `git pull` → `studio-world/PLAY.bat` → Godot F5. No Firebase secrets required for offline/MVP play. |
| **Art bar** | Placeholder Kenney is temporary. Ship goal is dense Habbo-like studios, not dungeon packs or colored blocks. |

---

## 3. Three-product coexistence model

```text
┌─────────────────────┐     loopback WS      ┌──────────────────┐
│  Godot Studio World │◄────────────────────►│  Game Bridge     │
│  (world + presence) │                      │  (Windows)       │
└─────────┬───────────┘                      └────────┬─────────┘
          │ HTTPS/WS game server                       │ launch / focus
          │ WebRTC SFU (future)                        ▼
          │                              ┌──────────────────────┐
          │                              │  Studio 4000.exe     │
          │                              │  (real DAW)          │
          │                              └──────────────────────┘
          │ WebView / browser
          ▼
┌─────────────────────┐
│  AKAsheet.com       │
│  (Next.js + Firebase)│
└─────────────────────┘
```

### Responsibility split

| Product | Owns | Does **not** own |
|---------|------|------------------|
| **Studio World (Godot + game server)** | Apartments, buildings, avatars, doors, knock, chat, soft economy shell, spatial presence, SFU room IDs | Audio engine, social graph, Stripe vault |
| **Studio 4000** | Recording, mixing, projects, co-production collab (Yjs) | MMO visitors, hallway bleed |
| **AKAsheet** | Auth identity, friends, DMs, vault uploads, feed, release rooms | Iso world simulation |

### Collab model distinction (critical)

| Mode | Who | Tech |
|------|-----|------|
| **Studio 4000 collab** | ~12 co-producers editing the project | Existing `collab.ts` / Yjs / SessionRelay — **do not** dump MMO crowd into this |
| **Studio World visit** | Many listeners + voice | Game Bridge + SFU (`daw_master`, voice, screen, webcam). Visitors **do not** get DAW RPC |

---

## 4. Repositories & paths

| Repo / path | Role |
|-------------|------|
| `Cruz4/Syndicate-Fighting-Game` → `studio-world/` | Current implementation home |
| Branch `cursor/studio-world-integration-1759` | Active Studio World work / PR #2 |
| `Cruz4/Studio-4000` | DAW |
| `Cruz4/BAR-4-BAR-CURSOR-5-29-2026` | AKAsheet |
| `jtieri/Coke-Studios-Source` | **Reference only** — Lingo isoengine |
| Future `Cruz4/Studio-World` | Split target |

### Package layout (do not invent a parallel tree)

```text
studio-world/
  PLAY.bat / PLAY.md / START-HERE.md
  client/                 # Godot 4.7 project
    project.godot
    scenes/               # lobby, apartment, building_hall, main
    scripts/              # iso engine, apartment, player, HUD, autoloads
    data/                 # room_template_*.json, furni_catalog.json
    assets/               # CC0 / Kenney placeholders + incoming/
  server/                 # Node HTTP + WS (rooms, door, chat, shop stubs)
  bridge/                 # Node localhost WS → focus Studio 4000 + sim audio
  contracts/              # bridge protocol, door states, postMessage AKAsheet
  docs/                   # GDD, architecture, phases, this blueprint
  scripts/                # play-windows.ps1, asset fetch, split-repo
  vendor/                 # gitignored clones
```

---

## 5. User journeys (acceptance stories)

### A. Host at home studio

1. Launch client → Lobby → **Host studio**.
2. Walk apartment; door mode cycles (default **open**).
3. Click **Studio PC** → Bridge `focus_studio4000` → Studio 4000 raises.
4. Press **B** (MVP) or real publish (later) so guests hear session energy.
5. Press **P** → phone / AKAsheet.
6. Export track (later) → Bridge `export_complete` → AKAsheet `drop_audio` vault upload.

### B. Visitor hallway → knock → enter

1. **Explore studio building** → see unit doors + lights + headcounts.
2. Approach door → muffled bleed louder near tile.
3. **K** knock → host notification → accept → teleport to spawn → full mix + chat (**T**).

### C. Second client multiplayer

1. Two Godot instances → Host + Visit.
2. See peer move; chat; door sync.

---

## 6. Camera, grid, and room rules (visual engine)

### Required look

- Fixed isometric diamond tiles (`TILE_W=64`, `TILE_H=32` for Kenney iso art).
- Camera frames the **whole small room** (Stardew-*interior* framing idea, iso angle) — not free roam Zelda cam.
- Floor on **every** walkable cell (`floorFull`).
- Walls **only** on back edges (`x==0` or `y==0`) — L-shaped back corner. **Never** wallHalf on all four borders (that creates a picket fence and puts the avatar “outside”).
- Door on front-east edge (`doorwayOpen`).
- Feet-anchored sprites; Y-sort + Coke `doDepthCalcs` depth when `USE_COKE_DEPTH`.
- Click-to-walk with A* (`USE_COKE_ASTAR`).

### Coke engine ports (behavior only)

Documented in `docs/COKE-STUDIOS-ENGINE.md`:

- `IsoConstants` metrics → `coke_studios_engine.gd`
- `IsoGrid.doDepthCalcs` → `build_depth_map`
- `calcGridToViewPoint` → projection helpers
- `AStarBU` → `iso_astar.gd`
- Layer map (`Base`, `av`, `avsd`, …) → `z_index` channels
- Furni `TYPE_*` → `coke_type` in catalog (Chair, Sofa, Desk, Tv, …)

### Room data

- `client/data/room_template_60.json` — MVP **8×6**, style isometric.
- Design reference sizes from Coke: 36 / 60 / 72 / 84 tiles; large layout constants 15×15 @ sq 51 (engine reference only).

### Furni catalog

- `client/data/furni_catalog.json` — `iso_base`, `footprint`, `coke_type`, `coke_layer`, `blocks_path`, `seatable`, `interact: studio4000`.
- Starter: bed, couch, chair, desk, studio_pc.

---

## 7. Systems already in MVP (build on these)

Treat as **working shell**, not finished product.

| Area | Status | Location |
|------|--------|----------|
| Godot lobby / host / visit / explore | Done | `scenes/`, `lobby.gd` |
| Iso apartment render + walk | Done (art weak) | `apartment.gd`, iso_* scripts |
| Multiplayer move + chat + knock/door | Done (demo auth) | `server/`, `network_client.gd` |
| Building hall doors | Done (stub) | `building_hall.gd` |
| Bridge focus Studio 4000 + sim meter | Done (sim) | `bridge/`, `bridge_client.gd` |
| Spatial bleed (procedural) | Done (sim) | `studio_audio.gd` |
| Soft wallet / shop / labels stubs | Partial | `server/catalog.mjs`, HUD |
| Phone → AKAsheet URL | Browser open, not WebView SSO | `GameConfig.AKASHEET_URL` |
| Real WASAPI / LiveKit SFU | **Not done** | Phase 3–5 |
| Firebase custom token + postMessage | **Not done** | Phase 4 |
| Webcam / screen on TV | **Not done** | Phase 5 |
| Ship-quality art | **Not done** | See ART-QUALITY / ASSETS-FROM-YOU |

### Local ports (MVP)

| Service | URL |
|---------|-----|
| Game HTTP/WS | `http://127.0.0.1:4100` / `ws://127.0.0.1:4100/ws` |
| Bridge WS | `ws://127.0.0.1:39200/bridge` |

### Controls (MVP)

| Key | Action |
|-----|--------|
| Click | Walk to tile |
| L | Cycle door mode (host) |
| K | Knock |
| T | Chat |
| P | Phone / AKAsheet |
| S | Shop |
| B | Sim studio playback (host) |

---

## 8. Target architecture (full product)

See also `docs/ARCHITECTURE.md`.

```mermaid
flowchart TB
  subgraph clients [Clients]
    GD[Godot isometric client]
    BR[Game Bridge Windows]
    S4K[Studio 4000.exe]
  end
  subgraph akasheet [AKAsheet]
    WEB[Next.js akasheet.com]
    FB[(Firebase)]
    STR[Stripe]
  end
  subgraph realtime [Realtime]
    SFU[LiveKit or mediasoup]
  end
  subgraph gamecloud [Game backend]
    GS[Game API + WebSocket]
    PG[(PostgreSQL)]
    RD[(Redis presence)]
  end
  GD -->|HTTPS WS| GS
  GD -->|WebView| WEB
  GD -->|loopback WS| BR
  GD -->|WebRTC| SFU
  BR --> S4K
  BR -->|capture| SFU
  WEB --> FB
  WEB --> STR
  GS --> PG
  GS --> RD
  GS -->|custom token| FB
```

### Core entities (target DB)

```text
users(id, firebase_uid, display_name, ...)
avatars(user_id, body_json, outfit_json)
apartments(id, owner_id, template_id, grid_json, door_mode)
building_units(id, building_id, lease_owner_id, ...)
room_sessions(id, apartment_id, sfu_room, bridge_session_id, ...)
visitors(session_id, user_id, role listen_only|guest|collab)
catalog_items(sku, kind furni|gear|clothes|sponsor, ...)
inventory(user_id, sku, qty)
labels(id, name, hq_unit_id nullable)
```

---

## 9. Integration contracts (implement exactly)

### 9.1 Game Bridge — `contracts/game-bridge-protocol.md`

- Loopback only: `ws://127.0.0.1:39200/bridge`
- Ops: `ping`, `focus_studio4000`, `start_publish`, `stop_publish`, `get_status`
- Events: `status`, `meter` (MVP sim), `export_complete`, `error`
- Security: loopback bind; later `bridgeToken` from game server

### 9.2 Door / session — `contracts/door-session-states.md`

Modes: `away` | `open` | `recording` | `party` | `invite`  
Hall = attenuated bleed; inside = full mix (policy exceptions for `party`).

### 9.3 AKAsheet postMessage — `contracts/postmessage-game-akasheet.md`

- Phone WebView: `https://akasheet.com/?ref=studioworld&embed=game`
- Firebase custom token from game server after account link
- Trusted origins must include game WebView origins (upstream BAR PR)

### 9.4 Studio 4000 touchpoints (upstream, separate PRs)

| Area | Files (in Studio-4000) |
|------|------------------------|
| Collab (do not reuse for MMO) | `ui/src/collab.ts`, `server/index.mjs`, `SessionRelay.cpp` |
| Engine RPC | `ui/src/bridge.ts` |
| Export | `src/api/ApiExport.cpp` |
| AKAsheet link | `ui/src/support.ts` (`AKASHEET_URL`) |
| Optional Agent | `mcp/index.mjs` |

### 9.5 AKAsheet touchpoints

| Feature | Path |
|---------|------|
| Feed | `/feed` |
| Vault | `/vault` |
| Friends / msgs | `/friends`, `/msgs` |
| Profile | `/profile/[slug]` |
| Upload ticket | `upload-ticket-client.ts`, `/api/uploads/ticket` |
| Release Room | `/room/[roomId]`, `release-room.ts` |
| Trusted origins | `trusted-origin.ts` |

---

## 10. Phased delivery (do not skip exits)

Full checklist: `docs/PHASES.md`.

| Phase | Goal | Exit demo |
|-------|------|-----------|
| **0** | Design lock, art bible, SFU choice | Written sign-off |
| **1** | Offline apartment + PC → Bridge | Walk, click PC, S4K opens |
| **2** | Server presence, knock, chat | Two clients; knock → accept |
| **3** | Real audio path (replace sim) | Guest hears real master bleed |
| **4** | AKAsheet WebView + SSO + export upload | Record → vault |
| **5** | Webcam + DAW screen on TV | Visitor sees monitor |
| **6** | Shop, building scale, sponsor SKUs, parties | 8+ users stress |
| **7** | Labels + HQ + navigator discovery | Label listening party |

**Upstream PRs run in parallel** — never silently edit vendor trees; document in `docs/UPSTREAM-PATCHES.md`.

---

## 11. Art & brand direction

### Feel

- Cool music / grunge–punk–neon **studio** interiors.
- Habbo / Coke Music *density and social UX*, **original** brand (Studio World).
- Avatar fashion + sponsor gear as status.

### Rejected looks

- Medieval Kenney dungeon as “the game.”
- Flat top-down Stardew as default camera.
- Purple-on-white AI-slop landing pages if/when web marketing exists (not the game client).
- Avatar standing outside a picket-fence of wall slices.

### Asset pipeline

- Ship CC0 placeholders under `client/assets/` (Kenney iso furni, SBS floors).
- Creator drops custom packs in `client/assets/incoming/` — see `docs/ASSETS-FROM-YOU.md`.
- Credits: `client/assets/CREDITS.md`.
- Quality bar notes: `docs/ART-QUALITY.md`.

---

## 12. Economy (defaults)

| Item | Default |
|------|---------|
| Soft currency | Visits, parties, daily login |
| Premium | Stripe (align with AKAsheet ops experience) |
| Public unit rent | Soft currency for discovery / parties |
| Sponsor SKUs | Catalog slots for real brands |
| Crypto | Deferred |
| Recording | Always requires host PC + Studio 4000 |

---

## 13. Success metrics

- Enter apartment → Studio 4000 focused: **&lt; 5 s**
- Hallway bleed audible within **~200 ms** of entering range
- Host export → AKAsheet vault without leaving game (Phase 4+)
- Guest understands door lights without a tutorial wall of text

---

## 14. Explicit out of scope (v1)

- Full Studio 4000 collab for the entire MMO crowd
- macOS host recording path
- User-uploaded 3D meshes as furni
- Replacing AKAsheet or Studio 4000 UIs inside Godot
- Shipping Coca-Cola IP
- Treating Syndicate Fighting Game content as Studio World art

---

## 15. How an implementing AI should work

### Always

1. Read this blueprint + `GAME-INTEGRATION.md` + relevant `contracts/*` before coding.
2. Prefer extending `studio-world/` over creating parallel folders.
3. Keep changes on a feature branch; do not destroy fighting-game local WIP on user PCs (advise fresh clone if dirty).
4. For Windows launcher: keep `scripts/play-windows.ps1` **ASCII-only** (PS 5.1 UTF-8 BOM issues).
5. Match Godot **4.7** APIs (`draw_ellipse(pos, major, minor, color)`, deferred scene changes, TextureRect for gradients, no SubViewport.size when stretch=true).
6. Never commit secrets; MVP must run without Firebase.

### When adding features

1. Map the feature to a **phase** and write acceptance steps.
2. If it needs Studio 4000 or AKAsheet changes → open **separate** upstream PR notes; do not vendor-merge.
3. Preserve iso camera and room wall rules.
4. Update `PHASES.md` checkboxes and `PLAY.md` if controls change.

### Verification

- Cloud: cannot run Godot GUI — use offline preview scripts / static checks.
- User PC: `PLAY.bat` → F5 → Host / Explore; two-instance multiplayer for presence.
- Prefer screenshots of **game view**, not only debugger logs.

### Prompt starter for a new agent

```text
You are implementing Studio World per studio-world/docs/AI-BUILD-BLUEPRINT.md.
Repos: Cruz4/Syndicate-Fighting-Game, work under studio-world/ on branch
cursor/studio-world-integration-1759 unless instructed otherwise.
Do not modify Studio-4000 or BAR codebases except documented upstream PR drafts.
Do not use Coca-Cola IP. Keep isometric satellite camera. Task: <TASK>
```

---

## 16. Related docs (read in this order)

1. **This file** — `AI-BUILD-BLUEPRINT.md`
2. `START-HERE.md` / `PLAY.md` — human run instructions
3. `GDD.md` — design pillars
4. `GAME-INTEGRATION.md` — product linkage
5. `ARCHITECTURE.md` — systems diagram
6. `PHASES.md` — delivery gates
7. `COKE-STUDIOS-ENGINE.md` — iso depth / A*
8. `contracts/*` — wire protocols
9. `ART-QUALITY.md` / `ASSETS-FROM-YOU.md` — art path
10. `SPLIT-REPO.md` / `REPO-STRATEGY.md` — repo endgame

---

## 17. Current known gaps to prioritize (as of last agent pass)

1. Visual quality still placeholder (Kenney) — user dissatisfaction is expected until art pass.
2. Real DAW audio capture + SFU not wired (sim only).
3. Phone is browser open, not authenticated WebView embed.
4. Persistence / real auth still demo-grade.
5. Separate Studio-World GitHub repo not created from cloud (permissions).
6. User PC path: dirty fighting-game tree + Git LFS 404s — use clean clone with `GIT_LFS_SKIP_SMUDGE=1` on Studio World branch.

---

*End of blueprint. If instructions conflict with chat memory, this document wins unless the user explicitly supersedes it.*
