# System architecture

## Diagram

```mermaid
flowchart TB
  subgraph clients [Clients]
    GD[Godot isometric client]
    BR[Game Bridge Windows]
    S4K[Studio 4000.exe]
  end

  subgraph akasheet [AKAsheet hosted]
    WEB[Next.js akasheet.com]
    FB[(Firebase Auth Firestore Storage)]
    STR[Stripe Connect]
  end

  subgraph realtime [Realtime]
    SFU[LiveKit or mediasoup SFU]
    TURN[TURN servers]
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
  SFU --> TURN
```

## Components

| Component | Tech | Responsibility |
|-----------|------|----------------|
| **Godot client** | Godot 4.7, 2D isometric | World, avatars, grid furni, spatial audio, WebView phone, UI |
| **Game server** | Node or Go | Accounts, apartments, economy, door state, knock/accept, SFU token mint |
| **Game Bridge** | C# or Rust small exe | Launch S4K, WASAPI master tap, screen capture, localhost WS |
| **SFU** | LiveKit Cloud or self-host | `daw_master`, voice, webcam, screen |
| **Studio 4000** | Existing | DAW; unchanged core path for recording |
| **AKAsheet** | Existing | Social, vault, uploads, release rooms |

## Core entities (game DB)

```text
users(id, firebase_uid nullable, display_name, ...)
avatars(user_id, body_json, outfit_json)
apartments(id, owner_id, template_id, grid_json, door_mode)
building_units(id, building_id, lease_owner_id, ...)
room_sessions(id, apartment_id, sfu_room, bridge_session_id, started_at)
visitors(session_id, user_id, role listen_only|guest|collab)
catalog_items(sku, kind furni|gear|clothes|sponsor, ...)
inventory(user_id, sku, qty)
labels(id, name, hq_unit_id nullable)
```

## SFU token flow

1. Visitor knocks; owner accepts.
2. Game server creates `participant` record, calls SFU API `MintToken(room, identity, subscribe/publish grants)`.
3. Client connects with token; subscribes to `daw_master` if listen or in-room.

Host Bridge receives **publish** token for `daw_master` + `screen` only on host machine.

## Scaling notes

- Hallway bleed can be **client-side** gain on shared room bus (one SFU room per apartment).
- Cap simultaneous visitors per apartment (e.g. 8 voice, 32 listen-only).
- Studio 4000 collab remains peer-limited; do not route all visitors through Yjs.

## Security

- All AKAsheet uploads require Firebase bearer (existing gate).
- Game Bridge loopback-only; optional `bridgeToken` from game server.
- Report/kick/ban on game server; AKAsheet moderation unchanged for phone content.

## Monorepo recommendation (future)

```text
studio-world/                 # this planning repo (or expand)
studio-world-client/          # Godot project
studio-world-server/          # API
game-bridge-win/              # Bridge
vendor/                       # gitignored clones of Studio-4000 + BAR
```

Keep **Studio-4000** and **BAR-4-BAR-CURSOR-5-29-2026** as independent remotes.
