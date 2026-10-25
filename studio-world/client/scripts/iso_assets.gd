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

static func sprite_for(base: String, suffix: String = DEFAULT_SUFFIX) -> Sprite2D:
	var s := Sprite2D.new()
	s.texture = load_iso(base, suffix)
	if s.texture:
		s.offset = Vector2(0, -s.texture.get_height() * 0.35)
		s.texture_filter = CanvasItem.TEXTURE_FILTER_NEAREST if GameConfig.is_stardew() else CanvasItem.TEXTURE_FILTER_LINEAR
		# Slightly unify Kenney saturation so the room feels less like toy blocks.
		s.modulate = Color(0.92, 0.88, 0.96, 1.0)
	s.centered = true
	return s
