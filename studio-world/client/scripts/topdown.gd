class_name TopDown
extends RefCounted
## Stardew-style top-down grid (64px world tiles = 16px art × 4 zoom).

static func tile_to_world(t: Vector2i, display: int = GameConfig.DISPLAY_TILE) -> Vector2:
	return Vector2(t.x * display, t.y * display)

static func world_to_tile(p: Vector2, display: int = GameConfig.DISPLAY_TILE) -> Vector2i:
	return Vector2i(int(floor(p.x / display)), int(floor(p.y / display)))

static func snap_world(p: Vector2) -> Vector2:
	if GameConfig.PIXEL_SNAP:
		return Vector2(round(p.x), round(p.y))
	return p
