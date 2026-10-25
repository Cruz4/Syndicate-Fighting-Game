class_name IsoDepth
extends RefCounted
## Stardew-style depth: sort by screen Y at the character's feet (south corner of iso tile).

static func feet_world(g: Vector2i) -> Vector2:
	return Iso.grid_to_screen(g) + Vector2(0, GameConfig.TILE_H * 0.5)

static func apply_feet(node: Node2D, g: Vector2i) -> void:
	node.position = feet_world(g)

static func sort_from_y(world_y: float) -> int:
	return int(world_y)
