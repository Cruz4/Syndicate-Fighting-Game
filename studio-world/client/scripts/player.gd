extends Node2D

signal grid_changed(g: Vector2i)

@export var grid_pos := Vector2i(10, 8)
var _path: Array[Vector2i] = []
var _walk_speed := 220.0
var movement_enabled := true

@onready var _sprite: Sprite2D = $Sprite
@onready var _char_vis: Node = $CharacterVisual

var _run_frames: Array[Texture2D] = []
var _idle_tex: Texture2D
var _anim_t := 0.0
var _use_dungeon := false

func _ready() -> void:
	if GameConfig.is_stardew():
		_setup_stardew_avatar()
	else:
		_load_dungeon_avatar()
		var use_glb := _char_vis != null and not _use_dungeon
		if use_glb:
			_char_vis.position = Vector2(-44, -88)
			if _sprite:
				_sprite.visible = false
		elif not _use_dungeon and _sprite:
			var tex := load("res://assets/characters/host_male_a.png") as Texture2D
			if tex:
				_sprite.texture = tex
				_sprite.texture_filter = CanvasItem.TEXTURE_FILTER_NEAREST
				_sprite.scale = Vector2(2.0, 2.0)
				_sprite.offset = Vector2(0, -28)
	_snap()

func _setup_stardew_avatar() -> void:
	if _char_vis:
		_char_vis.visible = false
	if _sprite == null:
		return
	# Kenney urban atlas — small character / NPC tiles (pastel city, not dungeon)
	var at := StardewAtlas.tile_atlas(4, 14)
	if at:
		_sprite.texture = at
	_sprite.texture_filter = CanvasItem.TEXTURE_FILTER_NEAREST
	_sprite.scale = Vector2(GameConfig.PIXEL_ZOOM, GameConfig.PIXEL_ZOOM)
	_sprite.offset = Vector2(0, -8)
	_sprite.visible = true

func _load_dungeon_avatar() -> void:
	if GameConfig.is_stardew():
		return
	var idle_path := "res://assets/characters/dungeon_male/Male_0_Idle0.png"
	if not ResourceLoader.exists(idle_path):
		return
	_idle_tex = load(idle_path) as Texture2D
	for i in range(10):
		var p := "res://assets/characters/dungeon_male/Male_0_Run%d.png" % i
		if ResourceLoader.exists(p):
			_run_frames.append(load(p) as Texture2D)
	if _idle_tex == null or _run_frames.is_empty():
		return
	_use_dungeon = true
	if _char_vis:
		_char_vis.visible = false
	if _sprite:
		_sprite.visible = true
		_sprite.texture = _idle_tex
		_sprite.texture_filter = CanvasItem.TEXTURE_FILTER_LINEAR
		_sprite.scale = Vector2(0.22, 0.22)
		_sprite.offset = Vector2(0, -110)

func grid() -> Vector2i:
	return grid_pos

func set_grid(g: Vector2i) -> void:
	if grid_pos == g:
		return
	grid_pos = g
	_snap()
	grid_changed.emit(grid_pos)

func walk_to(target: Vector2i, blocked: Callable) -> void:
	if not movement_enabled:
		return
	_path = _build_path(grid_pos, target, blocked)
	if _path.is_empty() and grid_pos != target:
		return
	if _path.is_empty():
		_snap()

func _build_path(from: Vector2i, to: Vector2i, blocked: Callable) -> Array[Vector2i]:
	if from == to:
		return []
	if blocked.call(to):
		return []
	var out: Array[Vector2i] = []
	var cur := from
	while cur != to:
		var dx := clampi(to.x - cur.x, -1, 1)
		var dy := clampi(to.y - cur.y, -1, 1)
		if dx != 0 and dy != 0:
			if abs(to.x - cur.x) >= abs(to.y - cur.y):
				dy = 0
			else:
				dx = 0
		var next := Vector2i(cur.x + dx, cur.y + dy)
		if blocked.call(next):
			break
		out.append(next)
		cur = next
		if out.size() > 96:
			break
	return out

func _process(delta: float) -> void:
	var moving := not _path.is_empty()
	if _char_vis and _char_vis.visible and _char_vis.has_method("set_walking"):
		_char_vis.set_walking(moving)
	if _use_dungeon and _sprite and moving and not _run_frames.is_empty():
		_anim_t += delta * 14.0
		_sprite.texture = _run_frames[int(_anim_t) % _run_frames.size()]
	elif _use_dungeon and _sprite and _idle_tex:
		_sprite.texture = _idle_tex
	if _path.is_empty():
		return
	var target_grid: Vector2i = _path[0]
	var target_screen := _grid_to_world(target_grid)
	var dir := target_screen - position
	var dist := dir.length()
	if dist < 4.0:
		var prev := grid_pos
		grid_pos = target_grid
		_path.remove_at(0)
		_snap()
		if prev != grid_pos:
			grid_changed.emit(grid_pos)
		return
	position += dir.normalized() * _walk_speed * delta
	position = TopDown.snap_world(position) if GameConfig.is_stardew() else position
	_update_depth()
	if _sprite and abs(dir.x) > 0.1:
		_sprite.flip_h = dir.x < 0

func _grid_to_world(g: Vector2i) -> Vector2:
	if GameConfig.is_stardew():
		return TopDown.tile_to_world(g) + Vector2(GameConfig.DISPLAY_TILE * 0.5, GameConfig.DISPLAY_TILE * 0.75)
	return Iso.grid_to_screen(g)

func _update_depth() -> void:
	if GameConfig.is_stardew():
		z_index = int(position.y)
	else:
		z_index = grid_pos.x + grid_pos.y

func _draw() -> void:
	if not GameConfig.is_stardew():
		draw_ellipse(Vector2(0, -4), Vector2(18, 7), Color(0, 0, 0, 0.4))

func _snap() -> void:
	position = _grid_to_world(grid_pos)
	position = TopDown.snap_world(position) if GameConfig.is_stardew() else position
	_update_depth()
