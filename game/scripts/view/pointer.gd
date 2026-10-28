class_name Pointer
extends RefCounted
## Touch coordinates on a phone can arrive in window pixels while the game is drawn
## in the 1920x1080 view. Mouse events are already in that view.

static func pos(node: CanvasItem, ev: InputEvent) -> Vector2:
	var p := Vector2.ZERO
	if ev is InputEventMouse:
		p = (ev as InputEventMouse).position
	elif ev is InputEventScreenTouch:
		p = (ev as InputEventScreenTouch).position
	elif ev is InputEventScreenDrag:
		p = (ev as InputEventScreenDrag).position
	else:
		return Vector2.ZERO
	if not (ev is InputEventScreenTouch or ev is InputEventScreenDrag):
		return p
	var vp := node.get_viewport()
	if vp == null:
		return p
	var box := vp.get_visible_rect()
	if box.has_point(p):
		return p
	var win := node.get_window()
	var win_size := Vector2.ZERO
	if win != null:
		win_size = Vector2(win.size)
	if win_size.x < 2.0 or win_size.y < 2.0:
		win_size = Vector2(DisplayServer.window_get_size())
	if win_size.x < 2.0 or win_size.y < 2.0 or box.size.x < 2.0 or box.size.y < 2.0:
		return p
	var scale := minf(win_size.x / box.size.x, win_size.y / box.size.y)
	if scale <= 0.001:
		return p
	var drawn := box.size * scale
	var origin := (win_size - drawn) * 0.5
	return (p - origin) / scale
