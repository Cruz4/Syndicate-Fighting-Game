extends Node
## Paths and URLs — override in user://studio_world.cfg later.

const AKASHEET_URL := "https://akasheet.com/?ref=studioworld"
const BRIDGE_WS := "ws://127.0.0.1:39200/bridge"
const GAME_WS := "ws://127.0.0.1:4100/ws"
const GAME_HTTP := "http://127.0.0.1:4100"

## Isometric diamond grid (Habbo / Coke Music style) — default.
const TILE_W := 64
const TILE_H := 32
## Coke Studios used 34px squares @ 760×520; we keep 64×32 diamonds for CC0 art scale.
const COKE_SQ_SIZE_REF := 34

## IsoGrid.doDepthCalcs + layer map (jtieri/Coke-Studios-Source).
const USE_COKE_DEPTH := true
const USE_COKE_ASTAR := true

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


func use_coke_depth() -> bool:
	return not is_stardew() and USE_COKE_DEPTH


func use_coke_astar() -> bool:
	return not is_stardew() and USE_COKE_ASTAR
