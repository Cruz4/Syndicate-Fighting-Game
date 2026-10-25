extends Node
## Paths and URLs — override in user://studio_world.cfg later.

const AKASHEET_URL := "https://akasheet.com/?ref=studioworld"
const BRIDGE_WS := "ws://127.0.0.1:39200/bridge"
const GAME_WS := "ws://127.0.0.1:4100/ws"
const GAME_HTTP := "http://127.0.0.1:4100"

## Isometric diamond grid (Habbo / Coke Music style) — default.
const TILE_W := 64
const TILE_H := 32

## Optional top-down dev mode only — not Coke/Habbo camera.
const WORLD_STYLE := "iso" # "iso" | "stardew"
const SRC_TILE := 16
const PIXEL_ZOOM := 4
const DISPLAY_TILE := 64
const PIXEL_SNAP := true

## Last display name from lobby / building hall (demo auth = name as wallet key).
var display_name := "Musician"

func is_stardew() -> bool:
	return WORLD_STYLE == "stardew"
