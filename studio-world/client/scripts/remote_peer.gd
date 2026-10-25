extends Node2D

var peer_id := ""
var display_name := "Guest"

@onready var _sprite: Sprite2D = $Sprite
@onready var _label: Label = $Label

func setup(peer: Dictionary) -> void:
	peer_id = String(peer.get("id", ""))
	display_name = String(peer.get("name", "Guest"))
	_label.text = display_name
	if GameConfig.is_stardew():
		var at := StardewAtlas.tile_atlas(5, 14)
		if at:
			_sprite.texture = at
		_sprite.texture_filter = CanvasItem.TEXTURE_FILTER_NEAREST
		_sprite.scale = Vector2(GameConfig.PIXEL_ZOOM, GameConfig.PIXEL_ZOOM)
		_sprite.offset = Vector2(0, -8)
	else:
		var tex := load("res://assets/characters/dungeon_male/Male_0_Idle0.png") as Texture2D
		if tex == null:
			tex = load("res://assets/characters/host_male_a.png") as Texture2D
		if tex:
			_sprite.texture = tex
			_sprite.texture_filter = CanvasItem.TEXTURE_FILTER_LINEAR
			if tex.resource_path.contains("dungeon_male"):
				_sprite.scale = Vector2(0.2, 0.2)
				_sprite.offset = Vector2(0, -100)
			else:
				_sprite.scale = Vector2(1.6, 1.6)
				_sprite.offset = Vector2(0, -22)
		_sprite.modulate = Color.from_hsv(hash(peer_id) % 100 / 100.0, 0.35, 1.0)
	set_grid(int(peer.get("x", 0)), int(peer.get("y", 0)))

func set_grid(x: int, y: int) -> void:
	var g := Vector2i(x, y)
	if GameConfig.is_stardew():
		position = TopDown.tile_to_world(g) + Vector2(GameConfig.DISPLAY_TILE * 0.5, GameConfig.DISPLAY_TILE * 0.75)
		z_index = int(position.y)
	else:
		position = Iso.grid_to_screen(g)
		z_index = x + y
