extends Node
## Paths and URLs — override in user://studio_world.cfg later.

const AKASHEET_URL := "https://akasheet.com/?ref=studioworld"
const BRIDGE_WS := "ws://127.0.0.1:39200/bridge"
const GAME_WS := "ws://127.0.0.1:4100/ws"
const GAME_HTTP := "http://127.0.0.1:4100"

## Legacy isometric (Habbo-style) — off by default.
const TILE_W := 64
const TILE_H := 32

## Stardew-style (reference Game1: 16px art × 4 zoom = 64px world tiles).
const WORLD_STYLE := "stardew" # "stardew" | "iso"
const SRC_TILE := 16
const PIXEL_ZOOM := 4
const DISPLAY_TILE := 64
const PIXEL_SNAP := true

## Last display name from lobby / building hall (demo auth = name as wallet key).
var display_name := "Musician"

func is_stardew() -> bool:
	return WORLD_STYLE == "stardew"
