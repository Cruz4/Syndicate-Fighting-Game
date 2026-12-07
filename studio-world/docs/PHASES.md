# Implementation phases

Each phase ends with **demo recording + checklist**. Do not start the next phase until the current one passes.

## Phase 0 — Design lock

- [ ] Art bible: tile size, avatar height, palette (grunge/neon studio)
- [ ] Sign off [GAME-INTEGRATION.md](./GAME-INTEGRATION.md) and contracts
- [ ] Choose SFU vendor (LiveKit recommended)

**Exit:** Written sign-off in repo.

## Phase 1 — Apartment slice (offline)

- [x] New Godot project: one 60-tile room, walk + sit (`studio-world/client/`)
- [x] Place furni from JSON catalog (starter placements; expand to 10+ SKUs later)
- [x] PC interact → Bridge focuses Studio 4000 (Windows) (`studio-world/bridge/`)
- [ ] Phone WebView loads akasheet.com (browser fallback today; embed Phase 4)

**Exit:** Video: walk room, click PC, S4K opens.

## Phase 2 — Game server + presence

- [x] Demo room WebSocket (`studio-world/server`, `/ws`)
- [x] Two clients see each other; movement sync
- [x] Text chat + knock/accept + owner door modes
- [ ] Persisted auth / apartment save (still demo-only)

**Exit:** Two clients; guest knocks on recording door; host accepts; guest enters and chats.

## Phase 3 — Audio MVP

- [x] Host studio state + simulated meter via Bridge (`studio-world/bridge`, event `meter`)
- [x] Server relays `studio_audio` to guests
- [x] Client procedural sub bleed by distance to door; louder inside when admitted
- [ ] Real WASAPI / SFU stream of Studio 4000 master (replace simulation)

**Exit:** Host **B** (sim playback) or launch PC; guest hears throb in hall, louder inside after knock.

## Phase 4 — AKAsheet link

- [ ] Firebase custom token from game server
- [ ] postMessage auth in WebView ([contract](../contracts/postmessage-game-akasheet.md))
- [ ] Export handoff → `drop_audio` ticket flow (manual OK)

**Exit:** Record → export → upload appears in vault.

## Phase 5 — Video & screen

- [ ] Webcam on avatar TV furni
- [ ] Bridge screen track of Studio 4000 window
- [ ] Owner visitor notifications with thumbnail

**Exit:** Visitor sees DAW screen on in-world monitor.

## Phase 6 — World scale

- [ ] Shop + inventory + soft currency
- [ ] Studio building hallway (4+ units)
- [ ] Sponsor catalog placeholders
- [ ] Release Room party mode hooks AKAsheet API

**Exit:** 8+ users in building stress test.

## Phase 7 — Labels & HQ

- [ ] Label entity, roster, leased HQ unit
- [ ] Navigator discovery for live sessions

**Exit:** Label hosts listening party in HQ.

---

## Upstream PRs (parallel tracks)

| Repo | Phase | Change |
|------|-------|--------|
| Studio-4000 | 1+ | Bridge docs, optional export event |
| BAR-4-BAR | 4+ | embed=game, custom token API, TRUSTED_APP_ORIGINS |
| Studio World | all | New codebase |

None of these PRs are required to **read** this planning package.
