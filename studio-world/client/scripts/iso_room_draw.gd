class_name IsoRoomDraw
extends RefCounted
## Kenney/Coke-style room: floor on every tile; walls only on the two back edges (x=0, y=0).
## Do NOT paint wallHalf on all four borders — that reads as a vertical picket fence.

static func tile_top(g: Vector2i) -> Vector2:
	return Iso.grid_to_screen(g)


static func floor_sprite_origin(top: Vector2, tex: Texture2D) -> Vector2:
	var sz := tex.get_size()
	return top - Vector2(sz.x * 0.5, sz.y * 0.72)


static func wall_sprite_origin(top: Vector2, tex: Texture2D) -> Vector2:
	var sz := tex.get_size()
	# wallHalf anchor: base meets back (north-west) edge of the floor diamond.
	return top - Vector2(sz.x * 0.5, sz.y * 0.92)


static func doorway_sprite_origin(top: Vector2, tex: Texture2D) -> Vector2:
	var sz := tex.get_size()
	return top - Vector2(sz.x * 0.5, sz.y * 0.88)


static func needs_back_wall(g: Vector2i) -> bool:
	return g.x == 0 or g.y == 0


static func is_walk_blocked(g: Vector2i, _grid_w: int, _grid_h: int) -> bool:
	# Back two edges only — front/right stay open toward the camera (Habbo/Coke).
	return g.x == 0 or g.y == 0
