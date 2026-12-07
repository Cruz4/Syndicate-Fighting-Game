class_name IsoAssets
extends RefCounted

const ISO_DIR := "res://assets/furni_iso/"
const DEFAULT_SUFFIX := "SW"

static func load_iso(base: String, suffix: String = DEFAULT_SUFFIX) -> Texture2D:
	var path := ISO_DIR + base + "_" + suffix + ".png"
	if ResourceLoader.exists(path):
		return load(path) as Texture2D
	var fall := ISO_DIR + base + "_SW.png"
	if ResourceLoader.exists(fall):
		return load(fall) as Texture2D
	return null

static func suffix_for_grid(g: Vector2i) -> String:
	# One consistent light dir; pick facing from tile quadrant (Coke/Habbo-style).
	if g.x + g.y >= 8:
		return "SE"
	if g.x >= g.y:
		return "SW"
	return "NW"

static func sprite_for(base: String, suffix: String = DEFAULT_SUFFIX) -> Sprite2D:
	var s := Sprite2D.new()
	s.texture = load_iso(base, suffix)
	if s.texture:
		# Anchor: feet on tile origin (parent at IsoDepth.feet_world).
		s.offset = Vector2(0, -s.texture.get_height() * 0.88)
		s.texture_filter = CanvasItem.TEXTURE_FILTER_NEAREST
		s.modulate = Color(0.95, 0.94, 0.98, 1.0)
	s.centered = true
	return s
