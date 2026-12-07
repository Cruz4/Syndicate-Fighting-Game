# postMessage: Godot WebView ↔ AKAsheet

AKAsheet runs at `https://akasheet.com` (or staging). Game phone WebView loads:

```
https://akasheet.com/?ref=studioworld&embed=game
```

Upstream BAR changes (future, in BAR repo only):

- `embed=game` layout: minimal chrome, safe-area padding (reuse patterns from `ui/src/phone.css` web shell)
- `TRUSTED_APP_ORIGINS` includes game custom scheme or `null` origin policy documented for WebView

## Parent → iframe (game → AKAsheet)

```typescript
type GameToAkasheet =
  | { type: 'STUDIOWORLD_AUTH', firebaseCustomToken: string }
  | { type: 'STUDIOWORLD_NAV', path: '/vault' | '/friends' | '/msgs' | `/room/${string}` }
  | { type: 'STUDIOWORLD_EXPORT_HANDOFF', localPath: string, suggestedTitle: string }
  | { type: 'STUDIOWORLD_PING' };
```

Auth: game server mints Firebase **custom token** after linking `gameAccountId` ↔ Firebase `uid` (new BAR API route).

## iframe → parent (AKAsheet → game)

```typescript
type AkasheetToGame =
  | { type: 'AKASHEET_READY' }
  | { type: 'AKASHEET_AUTH_STATE', signedIn: boolean, uid?: string }
  | { type: 'AKASHEET_NAV', path: string }
  | { type: 'AKASHEET_UPLOAD_STARTED', kind: 'drop_audio' }
  | { type: 'AKASHEET_UPLOAD_COMPLETE', trackId?: string, shareId?: string }
  | { type: 'AKASHEET_OPEN_RELEASE_ROOM', roomId: string };
```

Validate `event.origin` against allowlist (mirror `src/lib/server/trusted-origin.ts` in BAR).

## Upload handoff (Studio 4000 → AKAsheet)

1. Bridge fires `export_complete` with path to WAV/MP3.
2. Game phone sends `STUDIOWORLD_EXPORT_HANDOFF` (path is **local to host PC**—upload runs in WebView on host machine only).
3. AKAsheet embed opens vault flow; client uses existing ticket API:

- `src/lib/upload-ticket-client.ts` → `POST /api/uploads/ticket` with `kind: 'drop_audio'`
- `Authorization: Bearer <Firebase ID token>`

## Release Room bridge

AKAsheet Release Room (`app/room/[roomId]`, `src/lib/server/release-room.ts`) handles **synced listening**. In-game **listening party** mode can:

- Create room via existing API when owner starts party
- Game navigates phone WebView to `/room/{roomId}`
- Spatial in-world audio still uses SFU `daw_master` for “live tracking” sessions
