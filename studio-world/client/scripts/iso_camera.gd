extends Camera2D
## Habbo / Coke Music style: fixed isometric art, camera pans in screen space (not top-down).

var _target: Node2D
var _bounds: Rect2 = Rect2()

func bind_target(node: Node2D, grid_w: int, grid_h: int) -> void:
	_target = node
	var p0 := Iso.grid_to_screen(Vector2i(0, 0))
	var p1 := Iso.grid_to_screen(Vector2i(grid_w - 1, grid_h - 1))
	var min_x := minf(p0.x, p1.x) - 80.0
	var max_x := maxf(p0.x, p1.x) + 80.0
	var min_y := minf(p0.y, p1.y) - 120.0
	var max_y := maxf(p0.y, p1.y) + 40.0
	_bounds = Rect2(min_x, min_y, max_x - min_x, max_y - min_y)
	position_smoothing_enabled = true
	position_smoothing_speed = 6.0
	make_current()
	if _target:
		global_position = _target.global_position

func _process(_delta: float) -> void:
	if _target == null:
		return
	var want := _target.global_position
	global_position = global_position.lerp(want, 0.12)
	_clamp()

func _clamp() -> void:
	var vp := get_viewport_rect().size / zoom
	var half := vp * 0.5
	var pos := global_position
	pos.x = clampf(pos.x, _bounds.position.x + half.x, _bounds.end.x - half.x)
	pos.y = clampf(pos.y, _bounds.position.y + half.y, _bounds.end.y - half.y)
	global_position = pos
