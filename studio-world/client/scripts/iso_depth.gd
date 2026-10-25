class_name IsoDepth
extends RefCounted
## Feet anchor + Coke isoengine depth (IsoGrid.doDepthCalcs + layer map) when enabled.

static func feet_world(g: Vector2i) -> Vector2:
	return Iso.grid_to_screen(g) + Vector2(0, GameConfig.TILE_H * 0.5)

static func apply_feet(node: Node2D, g: Vector2i) -> void:
	node.position = feet_world(g)

static func sort_from_y(world_y: float) -> int:
	return int(world_y)


static func sort_key(g: Vector2i, layer: String = "av") -> int:
	if GameConfig.use_coke_depth():
		return CokeStudiosEngine.depth_sort_key(g, layer)
	return sort_from_y(feet_world(g).y)


static func apply_sort(node: CanvasItem, g: Vector2i, layer: String = "av") -> void:
	node.z_index = sort_key(g, layer)
