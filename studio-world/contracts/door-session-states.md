# Door & session states (game server source of truth)

Game server owns `RoomSession` for each apartment or leased public unit. Studio 4000 Bridge reports media facts; AKAsheet Release Room is optional for scheduled listening parties.

## Door light (`doorMode`)

| `doorMode` | Light | Enter policy | Hall audio | In-room audio |
|------------|-------|--------------|------------|---------------|
| `away` | Off | Block / invite only | None | N/A |
| `open` | Green | Walk-in allowed (owner policy) | Low-pass bleed, bass-weighted, distance ≤ 6 tiles | Full DAW + voice |
| `recording` | Red | Knock required; owner may allow listen-only | Stronger bleed, no full mix | Full only after accept |
| `party` | Yellow | Walk-in or ticket | Medium bleed | Full + Release Room sync optional |
| `invite` | Blue | Knock / invite list | Minimal | After accept |

## Owner notifications

On `knock` or `enter_attempt`:

```json
{
  "type": "visitor_at_door",
  "visitorId": "game-user-uuid",
  "displayName": "string",
  "avatarUrl": "string",
  "micKnockClipUrl": "optional 3s upload",
  "requestedMode": "visit | listen_only",
  "at": "ISO-8601"
}
```

Owner responses: `accept`, `deny`, `accept_listen_only`, `invite_up` (teleport to unit).

## Bridge → game events

| Event | Fields | Use |
|-------|--------|-----|
| `transport` | `playing`, `recording`, `positionSec` | Red light, now-playing infostand |
| `export_complete` | `path`, `format`, `projectTitle` | Phone deep link to AKAsheet upload |
| `collab_live` | `roomCode`, `peerCount` | Optional badge “collab active” |
| `master_meter` | `rms`, `peak` | Hall bleed intensity multiplier |

## SFU tracks (per host session)

| Track ID | Publisher | Subscribers |
|----------|-----------|-------------|
| `daw_master` | Game Bridge | Visitors in room + hallway bleed bus |
| `voice` | Game client or Bridge mic | Same room |
| `webcam` | Game client | TV furni texture |
| `screen` | Bridge (Studio 4000 window) | Monitor furni |

Listen-only visitors must not subscribe to Studio 4000 Yjs collab—DAW editing stays on host.
