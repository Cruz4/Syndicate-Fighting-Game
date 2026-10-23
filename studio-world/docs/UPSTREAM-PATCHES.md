# Upstream patch guide (do not apply from this branch)

Studio World MVP stays in **Syndicate-Fighting-Game** / future **Studio-World** repo. These notes are for **separate PRs** into product repositories.

## BAR-4-BAR-CURSOR-5-29-2026 (AKAsheet)

**Goal:** In-game phone with authenticated embed and upload handoff.

1. **Embed mode** — Accept `?embed=game&ref=studioworld` (or similar) and render a chromeless layout safe for Godot WebView / external shell.
2. **Custom token endpoint** — Replace game-server stub `POST /v1/auth/akasheet-link-stub` with a BAR API route that mints Firebase custom tokens from a game-issued signed assertion (shared secret or OAuth).
3. **postMessage contract** — Implement [contracts/postmessage-game-akasheet.md](../contracts/postmessage-game-akasheet.md): `STUDIOWORLD_READY`, `AKASHEET_AUTH`, `DROP_AUDIO_TICKET`.
4. **Upload ticket** — Ensure `/api/uploads/ticket` accepts tickets created from embed sessions initiated by the game bridge.

## Studio-4000

**Goal:** Real session audio/video metadata into the game bridge.

1. **Bridge events** — From JUCE/WebView collab layer, push to localhost WS (see [contracts/game-bridge-protocol.md](../contracts/game-bridge-protocol.md)):
   - `meter` (RMS/peak), `transport` (playing/recording), `project_title`
2. **Launch args** — Document stable CLI flags for `--bridge-port` and session room id matching game `roomId`.
3. **Future:** Optional loopback or encoded stream endpoint for guests (not required for MVP sim path).

## Optional infrastructure (new repos)

- **TURN/SFU** config for guest listen-only when DAW streams
- **Firebase Admin** service for production wallet/identity (game server should not hold long-lived admin keys in client)

No files in this list are committed to upstream repos by the Studio World integration branch.
