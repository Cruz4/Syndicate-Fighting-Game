extends Camera2D
## Small isometric room: fixed framing + zoom (Stardew interior feel), not Zelda top-down.

func bind_room(grid_w: int, grid_h: int) -> void:
	var p0 := Iso.grid_to_screen(Vector2i(0, 0))
	var p1 := Iso.grid_to_screen(Vector2i(grid_w - 1, grid_h - 1))
	var p2 := Iso.grid_to_screen(Vector2i(0, grid_h - 1))
	var p3 := Iso.grid_to_screen(Vector2i(grid_w - 1, 0))
	var min_x := minf(minf(p0.x, p1.x), minf(p2.x, p3.x)) - 48.0
	var max_x := maxf(maxf(p0.x, p1.x), maxf(p2.x, p3.x)) + 48.0
	var min_y := minf(minf(p0.y, p1.y), minf(p2.y, p3.y)) - 100.0
	var max_y := maxf(maxf(p0.y, p1.y), maxf(p2.y, p3.y)) + 48.0
	var center := Vector2((min_x + max_x) * 0.5, (min_y + max_y) * 0.5)
	var room_size := Vector2(max_x - min_x, max_y - min_y)
	global_position = center
	position_smoothing_enabled = false
	var vp := get_viewport_rect().size
	var zx := vp.x / room_size.x
	var zy := vp.y / room_size.y
	var z := clampf(minf(zx, zy) * 1.15, 1.4, 2.8)
	zoom = Vector2(z, z)
	make_current()
