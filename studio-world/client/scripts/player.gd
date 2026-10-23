extends Node2D

signal grid_changed(g: Vector2i)

@export var grid_pos := Vector2i(4, 4)
var _path: Array[Vector2i] = []
var _walk_speed := 240.0
var movement_enabled := true

@onready var _sprite: Sprite2D = $Sprite
@onready var _char_vis: Node = $CharacterVisual

func _ready() -> void:
	var use_glb := _char_vis != null
	if use_glb:
		_char_vis.position = Vector2(-44, -88)
		if _sprite:
			_sprite.visible = false
	else:
		var tex := load("res://assets/characters/host_male_a.png") as Texture2D
		if tex and _sprite:
			_sprite.texture = tex
			_sprite.texture_filter = CanvasItem.TEXTURE_FILTER_LINEAR
			_sprite.scale = Vector2(2.0, 2.0)
			_sprite.offset = Vector2(0, -28)
			_sprite.modulate = Color(0.95, 0.93, 1.0)
	_snap()

func _draw() -> void:
	# Contact shadow — reads more "in the room" than a floating block.
	draw_ellipse(Vector2(0, -4), Vector2(14, 6), Color(0, 0, 0, 0.35))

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
		var next := Vector2i(cur.x + dx, cur.y + dy)
		if blocked.call(next):
			break
		out.append(next)
		cur = next
		if out.size() > 64:
			break
	return out

func _process(delta: float) -> void:
	var moving := not _path.is_empty()
	if _char_vis and _char_vis.has_method("set_walking"):
		_char_vis.set_walking(moving)
	if _path.is_empty():
		return
	var target_grid: Vector2i = _path[0]
	var target_screen := Iso.grid_to_screen(target_grid)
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
	z_index = grid_pos.x + grid_pos.y
	if _sprite:
		_sprite.flip_h = dir.x < -0.1

func _snap() -> void:
	position = Iso.grid_to_screen(grid_pos)
	z_index = grid_pos.x + grid_pos.y
