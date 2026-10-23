# Game integration specification

Connects **Studio World** (new isometric MMO client) with existing products without merging their codebases.

| Product | Repository | Role in game |
|---------|------------|--------------|
| Studio 4000 | https://github.com/Cruz4/Studio-4000 | Host recording/mixing (Windows exe) |
| AKAsheet | https://github.com/Cruz4/BAR-4-BAR-CURSOR-5-29-2026 | Phone UI: social, vault, messages, releases |
| Studio World | *future repo* | Godot isometric world + game server |

---

## 1. Non-negotiable constraints

### Studio 4000 is native, not embeddable HTML

- Stack: JUCE + Tracktion Engine, UI in WebView2 + React (`ui/`).
- `native.openUrl` opens AKAsheet in the **system browser** today (`ui/src/support.ts`).
- **In-game PC** must **launch or focus** `Studio 4000.exe` via **Game Bridge** ([contracts/game-bridge-protocol.md](../contracts/game-bridge-protocol.md)).
- In-world monitors show **WebRTC video** of the DAW window (screen track), not an embedded exe texture.

### AKAsheet is a Next.js web app

- Stack: Next.js 15, Firebase Auth, Firestore, Storage, Stripe Connect.
- **In-game phone** = WebView → `https://akasheet.com/?ref=studioworld&embed=game`.
- Auth via Firebase custom token from game server ([contracts/postmessage-game-akasheet.md](../contracts/postmessage-game-akasheet.md)).

### Do not conflate collab models

| Studio 4000 collab | Studio World visit |
|--------------------|--------------------|
| `ui/src/collab.ts`, Yjs project sync, ~12 peers | Listen-only + voice/video for many visitors |
| Guest may edit via RPC override | Visitors do not get DAW RPC |
| Screen share in Collab panel | Same media, routed to SFU + TV furni |

Use Studio 4000 collab for **co-production**. Use **Game Bridge + SFU** for **open door / hallway / audience**.

---

## 2. User journeys

### Host at home studio

1. Enter isometric apartment (game client).
2. Set door mode (green / red / etc.) — [door-session-states.md](../contracts/door-session-states.md).
3. Click **PC** → Bridge focuses Studio 4000; host records as today.
4. Bridge publishes `daw_master` (+ optional `screen`) to SFU tied to `gameRoomId`.
5. Open **phone** → AKAsheet vault / Scene / messages without leaving world.
6. On export, Bridge → `export_complete` → phone handoff to `drop_audio` upload.

### Visitor in hallway

1. Walk isometric hallway; per-door **light** reflects owner `doorMode`.
2. Audio: **distance-attenuated**, **low-pass** bus fed from room’s bleed send (bass-heavy).
3. Approaching door increases bleed; **no full mix** until inside (except `party` policy).

### Visitor knocks

1. `enter_attempt` → owner notification (text + optional mic knock clip).
2. Owner accepts → visitor teleports to unit spawn tile; audio crossfade bleed → full `daw_master`.
3. Text chat in game; voice via SFU; optional webcam on wall TV.

### Public building unit (leased)

- Same session model; optional tie to AKAsheet **Release Room** for scheduled listening ([release-room.ts](https://github.com/Cruz4/BAR-4-BAR-CURSOR-5-29-2026) server module).
- Rent pays for **visibility / foot traffic**, not a substitute for owning a home rig.

---

## 3. AKAsheet touchpoints (verified in BAR repo)

| Feature | Path / module | Game use |
|---------|---------------|----------|
| Scene (feed) | `/feed` | Navigator “Plaza” link on phone |
| Vault | `/vault` | Post-export upload |
| Friends | `/friends` | Phone default social |
| Messages | `/msgs`, `/msgs/[foldId]` | DMs |
| Artist Home | `/profile/[slug]` | Infostand link from avatar |
| Upload ticket | `src/lib/upload-ticket-client.ts`, `/api/uploads/ticket` | `drop_audio` after Studio 4000 export |
| Release Room | `/room/[roomId]`, `src/lib/server/release-room.ts` | Listening parties |
| Trusted origins | `src/lib/server/trusted-origin.ts` | Add game WebView origins |

Protected routes (middleware): `/vault`, `/albums`, `/usage`, etc. require Firebase sign-in — game must link accounts.

---

## 4. Studio 4000 touchpoints (verified)

| Feature | Location | Game use |
|---------|----------|----------|
| Live collab | `ui/src/collab.ts`, `server/index.mjs`, `SessionRelay.cpp` | Co-producer invites only |
| RPC / engine | `ui/src/bridge.ts` | Bridge reads transport via Agent link (future) |
| Export | `src/api/ApiExport.cpp` | Handoff to AKAsheet |
| Session server | `server/index.mjs` | Reference signaling; game uses separate SFU |
| AKAsheet link | `AKASHEET_URL` in `ui/src/support.ts` | Keep `?ref=` attribution; add `studioworld` |

---

## 5. Account linking

1. Player signs up on **game server** (email/OAuth).
2. Player signs into AKAsheet in phone WebView OR links existing Firebase user.
3. Game server stores `gameUserId` ↔ `firebaseUid`.
4. Game server admin SDK (new BAR route): `POST /api/integrations/studioworld/custom-token` → returns Firebase custom token for WebView.

Firebase remains source of truth for AKAsheet data; game server source of truth for apartments, furni, presence.

---

## 6. Audio graph (visitor client)

```
SFU subscribe daw_master ──► Bus: InRoom (full band)
                         └──► Bus: HallBleed (HPF/LPF, gain = f(distance))

SFU subscribe voice ──► Bus: VoiceChat

Local avatar footstep / UI ──► Bus: SFX
```

Host Bridge captures master via WASAPI loopback (implementation in Bridge, not in Godot).

---

## 7. Upstream work split (do not block game MVP)

Changes land in **product repos** via separate PRs; this package only specifies them.

### Studio-4000 (optional milestones)

- Document WASAPI loopback capture for Bridge.
- Emit `export.finished` on native event bus for Bridge.
- `studioworld://` protocol handler.

### BAR-4-BAR-CURSOR-5-29-2026

- `embed=game` shell route or query flag.
- `TRUSTED_APP_ORIGINS` + postMessage handlers.
- Custom token endpoint for game linker.
- `?ref=studioworld` analytics bucket.

### Studio World (new)

- Godot client, game server, Bridge installer.

---

## 8. Reference UX (Coke Music patterns)

Acceptance criteria for “feel” (no Coca-Cola assets):

- Navigator for rooms / public venues
- Click-to-walk tile hiliter
- Infostand: avatar, motto, now playing
- Owner kick / mute in own room
- Furni grid with rotation and sit poses

See [GDD.md](./GDD.md).

---

## 9. Related documents

- [ARCHITECTURE.md](./ARCHITECTURE.md)
- [PHASES.md](./PHASES.md)
- [MASTER-PROMPT.md](./MASTER-PROMPT.md)
