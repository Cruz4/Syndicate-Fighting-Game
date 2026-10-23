extends Node2D

const DOOR_MODES := ["away", "open", "recording", "party", "invite"]
const DOOR_COLORS := {
	"away": Color(0.2, 0.2, 0.25),
	"open": Color(0.2, 0.9, 0.35),
	"recording": Color(0.95, 0.25, 0.2),
	"party": Color(0.95, 0.85, 0.2),
	"invite": Color(0.35, 0.55, 1.0),
}
const RemotePeerScene := preload("res://scenes/remote_peer.tscn")
const RoomBackdrop := preload("res://scripts/room_backdrop.gd")

@onready var player: Node2D = $Player
@onready var furni_root: Node2D = $Furni
@onready var peers_root: Node2D = $Peers
@onready var hud: CanvasLayer = $HUD

var _grid_w := 10
var _grid_h := 6
var _blocked: Dictionary = {}
var _door_i := 1
var _door_mode := "open"
var _furni: Array = []
var _remotes: Dictionary = {}
var _catalog: Dictionary = {}
var _floor_tex: Texture2D
var _wall_tex: Texture2D

func _ready() -> void:
	add_child(RoomBackdrop.new())
	_floor_tex = IsoAssets.load_iso("floorFull")
	_wall_tex = IsoAssets.load_iso("wallHalf")
	_load_room()
	_draw_floor()
	_spawn_furni()
	if hud.has_method("setup"):
		hud.setup(self)
	BridgeClient.bridge_status.connect(_on_bridge_status)
	player.grid_changed.connect(_on_player_grid_changed)
	_bind_network()
	_sync_from_network()

func door_mode() -> String:
	return _door_mode

func cycle_door() -> void:
	if NetworkClient.online and not NetworkClient.is_owner():
		if hud.has_method("toast"):
			hud.toast("Only the host can change the door.")
		return
	_door_i = (_door_i + 1) % DOOR_MODES.size()
	_apply_door(DOOR_MODES[_door_i])
	if NetworkClient.online and NetworkClient.is_owner():
		NetworkClient.send_door(_door_mode)

func _apply_door(mode: String) -> void:
	_door_mode = mode
	_door_i = DOOR_MODES.find(mode)
	if _door_i < 0:
		_door_i = 0
	queue_redraw()
	if hud.has_method("set_door"):
		hud.set_door(_door_mode)

func _bind_network() -> void:
	NetworkClient.peer_join.connect(_on_peer_join)
	NetworkClient.peer_leave.connect(_on_peer_leave)
	NetworkClient.peer_move.connect(_on_peer_move)
	NetworkClient.door_changed.connect(_apply_door)
	NetworkClient.admitted.connect(_on_admitted)
	NetworkClient.denied.connect(_on_denied)
	NetworkClient.chat_line.connect(_on_chat)
	NetworkClient.system_line.connect(_on_system)
	NetworkClient.knock_request.connect(_on_knock)
	NetworkClient.server_error.connect(_on_bridge_status)

func _sync_from_network() -> void:
	if NetworkClient.you.is_empty():
		return
	_apply_door(String(NetworkClient.room.get("doorMode", _door_mode)))
	player.set_grid(Vector2i(int(NetworkClient.you.get("x", 4)), int(NetworkClient.you.get("y", 4))))
	_update_movement_lock()
	_bind_studio_audio()
	for id in NetworkClient.peers:
		if id == NetworkClient.you.get("id", ""):
			continue
		_spawn_remote(NetworkClient.peers[id])

func _update_movement_lock() -> void:
	player.movement_enabled = NetworkClient.is_admitted() or NetworkClient.is_owner()

func _bind_studio_audio() -> void:
	StudioAudio.bind_avatar(
		player.grid() if player.has_method("grid") else Vector2i(4, 4),
		NetworkClient.is_admitted(),
		NetworkClient.is_owner(),
	)

func _spawn_remote(peer: Dictionary) -> void:
	var id := String(peer.get("id", ""))
	if id.is_empty() or _remotes.has(id):
		return
	var node: Node2D = RemotePeerScene.instantiate()
	peers_root.add_child(node)
	if node.has_method("setup"):
		node.setup(peer)
	_remotes[id] = node

func _on_peer_join(peer: Dictionary) -> void:
	_spawn_remote(peer)

func _on_peer_leave(id: String) -> void:
	if _remotes.has(id):
		_remotes[id].queue_free()
		_remotes.erase(id)

func _on_peer_move(id: String, x: int, y: int) -> void:
	if _remotes.has(id) and _remotes[id].has_method("set_grid"):
		_remotes[id].set_grid(x, y)

func _on_player_grid_changed(g: Vector2i) -> void:
	NetworkClient.send_move(g.x, g.y)
	StudioAudio.update_grid(g)

func _on_admitted(x: int, y: int) -> void:
	NetworkClient.you.admitted = true
	player.set_grid(Vector2i(x, y))
	_update_movement_lock()
	_bind_studio_audio()
	if hud.has_method("toast"):
		hud.toast("You're in — say hi in chat (T).")

func _on_denied() -> void:
	if hud.has_method("toast"):
		hud.toast("Knock denied — try again later.")

func _on_chat(from_name: String, text: String) -> void:
	if hud.has_method("add_chat"):
		hud.add_chat(from_name, text)

func _on_system(text: String) -> void:
	if hud.has_method("add_system"):
		hud.add_system(text)

func _on_knock(knock_id: String, from_name: String) -> void:
	if hud.has_method("show_knock"):
		hud.show_knock(knock_id, from_name)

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
	_catalog = root.get("items", {})
	for p in root.get("starter_placements", []):
		if p is Dictionary:
			_add_furni(p)

func _add_furni(p: Dictionary) -> void:
	var id := String(p.get("id", "box"))
	var g := Vector2i(int(p.get("x", 0)), int(p.get("y", 0)))
	_blocked[g] = true
	var node := Node2D.new()
	node.position = Iso.grid_to_screen(g)
	var item: Dictionary = _catalog.get(id, {})
	var iso_base := String(item.get("iso_base", ""))
	if iso_base.is_empty() and id == "studio_pc":
		iso_base = "cabinetTelevision"
	var spr := IsoAssets.sprite_for(iso_base)
	if spr.texture:
		node.add_child(spr)
		node.z_index = g.x + g.y
	furni_root.add_child(node)
	_furni.append({"node": node, "id": id, "grid": g})
	if id == "studio_pc" or String(item.get("interact", "")) == "studio4000":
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
	if event.is_action_pressed("toggle_shop"):
		if hud.has_method("toggle_shop"):
			hud.toggle_shop()
		get_viewport().set_input_as_handled()
	if event.is_action_pressed("toggle_chat"):
		if hud.has_method("toggle_chat"):
			hud.toggle_chat()
		get_viewport().set_input_as_handled()
	if event.is_action_pressed("cycle_door"):
		cycle_door()
		get_viewport().set_input_as_handled()
	if event.is_action_pressed("toggle_studio_sim"):
		if NetworkClient.is_owner():
			BridgeClient.set_sim_playback(true, _door_mode == "recording")
			if hud.has_method("toast"):
				hud.toast("Simulated studio playback ON (Bridge) — guests hear bleed")
		get_viewport().set_input_as_handled()
	if event.is_action_pressed("knock"):
		if NetworkClient.online and not NetworkClient.is_admitted() and not NetworkClient.is_owner():
			NetworkClient.send_knock()
			if hud.has_method("toast"):
				hud.toast("Knocked on the door…")
		get_viewport().set_input_as_handled()
	if event is InputEventMouseButton and event.pressed and event.button_index == MOUSE_BUTTON_LEFT:
		if hud.has_method("is_chat_focused") and hud.is_chat_focused():
			return
		var mp := get_global_mouse_position()
		var g := Iso.screen_to_grid(mp - global_position)
		if g.x < 0 or g.y < 0 or g.x >= _grid_w or g.y >= _grid_h:
			return
		if player.has_method("walk_to"):
			player.walk_to(g, Callable(self, "_is_blocked"))
		get_viewport().set_input_as_handled()

func _is_blocked(g: Vector2i) -> bool:
	if _blocked.has(g):
		return true
	if NetworkClient.online and not NetworkClient.is_admitted() and not NetworkClient.is_owner():
		return g.x < 7
	return false

func _draw() -> void:
	var tw := GameConfig.TILE_W
	var th := GameConfig.TILE_H
	for x in _grid_w:
		for y in _grid_h:
			var c := Vector2i(x, y)
			var center := Iso.grid_to_screen(c)
			var tex := _wall_tex if _blocked.has(c) else _floor_tex
			if tex:
				var sz := tex.get_size()
				draw_texture(tex, center - Vector2(sz.x * 0.5, sz.y * 0.72))
				if not _blocked.has(c):
					draw_ellipse(center + Vector2(0, 2), Vector2(tw * 0.22, th * 0.12), Color(0, 0, 0, 0.12))
			else:
				var pts := PackedVector2Array([
					center + Vector2(0, -th * 0.5),
					center + Vector2(tw * 0.5, 0),
					center + Vector2(0, th * 0.5),
					center + Vector2(-tw * 0.5, 0),
				])
				draw_colored_polygon(pts, Color(0.14, 0.13, 0.18))
	var door_g := Vector2i(_grid_w - 1, int(_grid_h / 2))
	draw_circle(Iso.grid_to_screen(door_g) + Vector2(0, -24), 6.0, DOOR_COLORS.get(_door_mode, Color.WHITE))
