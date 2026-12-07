# Game Bridge (Windows) — localhost protocol

Small companion process installed with the game (or Studio 4000 bundle later). Talks to **Studio 4000** via optional Agent link and to **game client** via WebSocket on `127.0.0.1`.

## Launch Studio 4000

Game sends:

```json
{ "op": "focus_studio4000", "raise": true }
```

Bridge executes `%LOCALAPPDATA%\Programs\Studio 4000\Studio 4000.exe` or custom path from registry `HKCU\Software\CommodiousWorks\StudioWorld\ExePath`.

Custom URL handler (future installer): `studioworld://focus-daw`

## WebSocket API (v1)

**Connect:** `ws://127.0.0.1:39200/bridge` (port configurable)

| Op (client → bridge) | Description |
|----------------------|-------------|
| `ping` | Health |
| `start_publish` | Begin master + optional screen capture |
| `stop_publish` | Tear down |
| `get_status` | `{ recording, playing, projectName, collabLive }` |

| Event (bridge → client) | Description |
|-------------------------|-------------|
| `status` | Response / periodic heartbeat |
| `export_complete` | After watching export folder or S4K Agent event |
| `error` | Capture failures |

## Studio 4000 integration paths (upstream changes later)

Reference files in [Studio-4000](https://github.com/Cruz4/Studio-4000):

- `ui/src/bridge.ts` — RPC to engine
- `mcp/index.mjs` + Settings → Agent link — HTTP on localhost with bearer token
- `ui/src/collab.ts` — do not reuse for MMO visitors; separate `daw_master` publish

Recommended upstream additions (separate PRs to Studio-4000):

1. `app.gameBridgePort` setting
2. Native event `export.finished` → already partially available via export API
3. Optional WASAPI loopback tap for master bus (Windows)

## Security

- Bind WebSocket to loopback only.
- Game client passes one-time `bridgeToken` from game server after login (future).
