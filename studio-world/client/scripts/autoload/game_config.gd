extends Node
## Paths and URLs — override in user://studio_world.cfg later.

const AKASHEET_URL := "https://akasheet.com/?ref=studioworld"
const BRIDGE_WS := "ws://127.0.0.1:39200/bridge"
const GAME_WS := "ws://127.0.0.1:4100/ws"
const GAME_HTTP := "http://127.0.0.1:4100"
const TILE_W := 64
const TILE_H := 32

## Last display name from lobby / building hall (demo auth = name as wallet key).
var display_name := "Musician"
