class_name Iso
extends RefCounted

static func grid_to_screen(g: Vector2i, tw: int = GameConfig.TILE_W, th: int = GameConfig.TILE_H) -> Vector2:
	return Vector2((g.x - g.y) * tw * 0.5, (g.x + g.y) * th * 0.5)

static func screen_to_grid(p: Vector2, tw: int = GameConfig.TILE_W, th: int = GameConfig.TILE_H) -> Vector2i:
	var gx := (p.x / (tw * 0.5) + p.y / (th * 0.5)) * 0.5
	var gy := (p.y / (th * 0.5) - p.x / (tw * 0.5)) * 0.5
	return Vector2i(int(floor(gx + 0.5)), int(floor(gy + 0.5)))
