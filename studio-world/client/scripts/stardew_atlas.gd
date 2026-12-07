class_name StardewAtlas
extends RefCounted

const ATLAS_PATH := "res://assets/stardew/tilemap_packed.png"
const TW := 16
const TH := 16
const SP := 1

static var _tex: Texture2D
static var _cache: Dictionary = {}

static func texture() -> Texture2D:
	if _tex == null and ResourceLoader.exists(ATLAS_PATH):
		_tex = load(ATLAS_PATH) as Texture2D
	return _tex

static func tile_atlas(col: int, row: int) -> AtlasTexture:
	var key := "%d,%d" % [col, row]
	if _cache.has(key):
		return _cache[key]
	var base := texture()
	if base == null:
		return null
	var at := AtlasTexture.new()
	at.atlas = base
	at.region = Rect2(col * (TW + SP), row * (TH + SP), TW, TH)
	at.filter_clip = true
	_cache[key] = at
	return at

# Picked from Kenney RPG Urban packed atlas (grass / path / water / wall-ish)
static func grass() -> AtlasTexture:
	return tile_atlas(1, 1)

static func grass_alt() -> AtlasTexture:
	return tile_atlas(5, 0)

static func path() -> AtlasTexture:
	return tile_atlas(6, 1)

static func water() -> AtlasTexture:
	return tile_atlas(0, 4)

static func building() -> AtlasTexture:
	return tile_atlas(18, 8)

static func draw_tile(canvas: CanvasItem, col: int, row: int, world_pos: Vector2, scale: float = float(GameConfig.PIXEL_ZOOM)) -> void:
	var at := tile_atlas(col, row)
	if at == null:
		return
	var sz := Vector2(TW, TH) * scale
	canvas.draw_texture_rect(at, Rect2(world_pos, sz), false)
