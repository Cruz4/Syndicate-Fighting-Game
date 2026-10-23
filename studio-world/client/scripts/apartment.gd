extends Node2D

const DOOR_MODES := ["away", "open", "recording", "party", "invite"]
const DOOR_COLORS := {
	"away": Color(0.2, 0.2, 0.25),
	"open": Color(0.2, 0.9, 0.35),
	"recording": Color(0.95, 0.25, 0.2),
	"party": Color(0.95, 0.85, 0.2),
	"invite": Color(0.35, 0.55, 1.0),
}

@onready var player: Node2D = $Player
@onready var furni_root: Node2D = $Furni
@onready var hud: CanvasLayer = $HUD

var _grid_w := 10
var _grid_h := 6
var _blocked: Dictionary = {}
var _door_i := 1
var _door_mode := "open"
var _furni: Array = []

func _ready() -> void:
	_load_room()
	_draw_floor()
	_spawn_furni()
	if hud.has_method("setup"):
		hud.setup(self)
	BridgeClient.bridge_status.connect(_on_bridge_status)

func door_mode() -> String:
	return _door_mode

func cycle_door() -> void:
	_door_i = (_door_i + 1) % DOOR_MODES.size()
	_door_mode = DOOR_MODES[_door_i]
	queue_redraw()
	if hud.has_method("set_door"):
		hud.set_door(_door_mode)

func _load_room() -> void:
	var f := FileAccess.open("res://data/room_template_60.json", FileAccess.READ)
	if f == null:
		return
	var data = JSON.parse_string(f.get_as_text())
	if data is Dictionary:
		_grid_w = int(data.get("width", _grid_w))
		_grid_h = int(data.get("height", _grid_h))

func _draw_floor() -> void:
	for x in _grid_w:
		for y in _grid_h:
			if x == 0 or y == 0 or x == _grid_w - 1 or y == _grid_h - 1:
				_blocked[Vector2i(x, y)] = true

func _spawn_furni() -> void:
	var f := FileAccess.open("res://data/furni_catalog.json", FileAccess.READ)
	if f == null:
		return
	var root = JSON.parse_string(f.get_as_text())
	if not root is Dictionary:
		return
	var placements: Array = root.get("starter_placements", [])
	for p in placements:
		if not p is Dictionary:
			continue
		_add_furni(p)

func _add_furni(p: Dictionary) -> void:
	var id := String(p.get("id", "box"))
	var g := Vector2i(int(p.get("x", 0)), int(p.get("y", 0)))
	_blocked[g] = true
	var node := Node2D.new()
	node.position = Iso.grid_to_screen(g)
	node.set_meta("furni_id", id)
	node.set_meta("grid", g)
	furni_root.add_child(node)
	_furni.append({"node": node, "id": id, "grid": g})
	if id == "studio_pc":
		var area := Area2D.new()
		var col := CollisionShape2D.new()
		var shape := RectangleShape2D.new()
		shape.size = Vector2(48, 48)
		col.shape = shape
		area.add_child(col)
		area.input_pickable = true
		area.position = Vector2(-24, -40)
		area.input_event.connect(_on_pc_input_event)
		node.add_child(area)

func _on_pc_input_event(_viewport: Node, event: InputEvent, _shape: int) -> void:
	if event is InputEventMouseButton and event.pressed and event.button_index == MOUSE_BUTTON_LEFT:
		BridgeClient.focus_studio_4000()

func _on_bridge_status(msg: String) -> void:
	if hud.has_method("toast"):
		hud.toast(msg)

func _unhandled_input(event: InputEvent) -> void:
	if event.is_action_pressed("toggle_phone"):
		if hud.has_method("toggle_phone"):
			hud.toggle_phone()
		get_viewport().set_input_as_handled()
	if event.is_action_pressed("cycle_door"):
		cycle_door()
		get_viewport().set_input_as_handled()
	if event is InputEventMouseButton and event.pressed and event.button_index == MOUSE_BUTTON_LEFT:
		var mp := get_global_mouse_position()
		var g := Iso.screen_to_grid(mp - global_position)
		if g.x < 0 or g.y < 0 or g.x >= _grid_w or g.y >= _grid_h:
			return
		if player.has_method("walk_to"):
			player.walk_to(g, Callable(self, "_is_blocked"))
		get_viewport().set_input_as_handled()

func _is_blocked(g: Vector2i) -> bool:
	return _blocked.has(g)

func _draw() -> void:
	for x in _grid_w:
		for y in _grid_h:
			var c := Vector2i(x, y)
			var center := Iso.grid_to_screen(c)
			var tw := GameConfig.TILE_W
			var th := GameConfig.TILE_H
			var pts := PackedVector2Array([
				center + Vector2(0, -th * 0.5),
				center + Vector2(tw * 0.5, 0),
				center + Vector2(0, th * 0.5),
				center + Vector2(-tw * 0.5, 0),
			])
			var col := Color(0.12, 0.11, 0.16) if (x + y) % 2 == 0 else Color(0.16, 0.14, 0.2)
			if _blocked.has(c):
				col = col.darkened(0.15)
			draw_colored_polygon(pts, col)
			draw_polyline(pts + PackedVector2Array([pts[0]]), Color(0.05, 0.05, 0.08), 1.0)
	# Door light by entry tile
	var door_g := Vector2i(_grid_w - 1, int(_grid_h / 2))
	var door_p := Iso.grid_to_screen(door_g)
	draw_circle(door_p + Vector2(0, -24), 6.0, DOOR_COLORS.get(_door_mode, Color.WHITE))
	# Furni markers
	for item in _furni:
		var node: Node2D = item.node
		var fid: String = item.id
		var label_pos := node.position + Vector2(-20, -36)
		if fid == "studio_pc":
			draw_string(ThemeDB.fallback_font, label_pos, "PC", HORIZONTAL_ALIGNMENT_LEFT, -1, 12, Color(0.4, 0.9, 1.0))
			draw_rect(Rect2(node.position + Vector2(-22, -52), Vector2(44, 32)), Color(0.08, 0.08, 0.12))
			draw_rect(Rect2(node.position + Vector2(-18, -48), Vector2(36, 24)), Color(0.15, 0.55, 0.95, 0.9))
		elif fid == "couch":
			draw_rect(Rect2(node.position + Vector2(-28, -20), Vector2(56, 24)), Color(0.45, 0.22, 0.55))
		else:
			draw_rect(Rect2(node.position + Vector2(-16, -16), Vector2(32, 32)), Color(0.35, 0.35, 0.4))
