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
const WorldCameraScript := preload("res://scripts/world_camera.gd")
const IsoCameraScript := preload("res://scripts/iso_camera.gd")

@onready var player: Node2D = $Player
var _camera: Camera2D
var _ysort: Node2D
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
var _door_tex: Texture2D

func _ready() -> void:
	position = Vector2.ZERO
	_load_room()
	if GameConfig.is_stardew():
		_setup_stardew_world()
	else:
		add_child(RoomBackdrop.new())
		_floor_tex = IsoAssets.load_iso("floorFull")
		_wall_tex = IsoAssets.load_iso("wallHalf")
		_door_tex = IsoAssets.load_iso("doorwayOpen")
		if _floor_tex == null:
			_floor_tex = _load_tex("res://assets/sbs_curated/floor_marble.png", null)
		if _wall_tex == null:
			_wall_tex = _load_tex("res://assets/sbs_curated/wall_brick.png", null)
		_setup_iso_ysort()
		_setup_iso_camera()
	_draw_floor()
	_spawn_furni()
	if hud.has_method("setup"):
		hud.setup(self)
	BridgeClient.bridge_status.connect(_on_bridge_status)
	player.grid_changed.connect(_on_player_grid_changed)
	_bind_network()
	_sync_from_network()

func _setup_iso_ysort() -> void:
	_ysort = Node2D.new()
	_ysort.name = "YSort"
	_ysort.y_sort_enabled = true
	add_child(_ysort)
	for n in [furni_root, peers_root, player]:
		n.reparent(_ysort)

func _setup_iso_camera() -> void:
	_camera = Camera2D.new()
	_camera.set_script(IsoCameraScript)
	add_child(_camera)
	if _camera.has_method("bind_room"):
		_camera.bind_room(_grid_w, _grid_h)

func _setup_stardew_world() -> void:
	_camera = Camera2D.new()
	_camera.set_script(WorldCameraScript)
	_camera.map_size_pixels = Vector2(_grid_w * GameConfig.DISPLAY_TILE, _grid_h * GameConfig.DISPLAY_TILE)
	add_child(_camera)
	if _camera.has_method("bind_target"):
		_camera.bind_target(player)
	if hud:
		hud.set_meta("stardew", true)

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

func _load_tex(path: String, fallback: Texture2D) -> Texture2D:
	if ResourceLoader.exists(path):
		return load(path) as Texture2D
	return fallback

func _spawn_cityscape() -> void:
	# Screaming Brain town slices — depth behind the walkable grid.
	var backs := [
		"res://assets/sbs_curated/building_0_2.png",
		"res://assets/sbs_curated/building_1_1.png",
		"res://assets/sbs_curated/building_0_3.png",
	]
	var xs := [2, 5, 8]
	for i in range(mini(backs.size(), xs.size())):
		if not ResourceLoader.exists(backs[i]):
			continue
		var spr := Sprite2D.new()
		spr.texture = load(backs[i]) as Texture2D
		spr.texture_filter = CanvasItem.TEXTURE_FILTER_LINEAR
		spr.position = Iso.grid_to_screen(Vector2i(xs[i], 0)) + Vector2(0, -48)
		spr.z_index = -5
		spr.modulate = Color(0.85, 0.88, 1.0, 0.95)
		add_child(spr)
		move_child(spr, 1)

func _load_room() -> void:
	var f := FileAccess.open("res://data/room_template_60.json", FileAccess.READ)
	if f == null:
		return
	var data = JSON.parse_string(f.get_as_text())
	if data is Dictionary:
		_grid_w = int(data.get("width", _grid_w))
		_grid_h = int(data.get("height", _grid_h))
	if GameConfig.use_coke_depth():
		CokeStudiosEngine.build_depth_map(_grid_w, _grid_h)
	if player.has_method("set_room_bounds"):
		player.set_room_bounds(_grid_w, _grid_h)
	if _camera:
		_camera.map_size_pixels = Vector2(_grid_w * GameConfig.DISPLAY_TILE, _grid_h * GameConfig.DISPLAY_TILE)

func _draw_floor() -> void:
	_blocked.clear()
	for x in _grid_w:
		for y in _grid_h:
			var c := Vector2i(x, y)
			if IsoRoomDraw.is_walk_blocked(c, _grid_w, _grid_h):
				_blocked[c] = true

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
	var item: Dictionary = _catalog.get(id, {})
	_block_footprint(g, item)
	var node := Node2D.new()
	node.position = _tile_feet(g)
	if GameConfig.is_stardew() and item.get("stardew_atlas") is Array:
		var cr: Array = item.stardew_atlas
		if cr.size() >= 2:
			var spr0 := Sprite2D.new()
			spr0.texture = StardewAtlas.tile_atlas(int(cr[0]), int(cr[1]))
			spr0.texture_filter = CanvasItem.TEXTURE_FILTER_NEAREST
			spr0.scale = Vector2(GameConfig.PIXEL_ZOOM, GameConfig.PIXEL_ZOOM)
			spr0.offset = Vector2(0, -4)
			node.add_child(spr0)
			node.z_index = g.y * GameConfig.DISPLAY_TILE + g.x
			furni_root.add_child(node)
			_furni.append({"node": node, "id": id, "grid": g})
			_wire_pc(node, id, item)
			return
	var tex_path := String(item.get("texture", ""))
	if not tex_path.is_empty() and ResourceLoader.exists(tex_path):
		var spr := Sprite2D.new()
		spr.texture = load(tex_path) as Texture2D
		spr.texture_filter = CanvasItem.TEXTURE_FILTER_LINEAR
		var sc := float(item.get("scale", 0.2))
		spr.scale = Vector2(sc, sc)
		spr.offset = Vector2(0, -spr.texture.get_height() * sc * 0.45)
		spr.centered = true
		node.add_child(spr)
		IsoDepth.apply_sort(node, g, String(item.get("coke_layer", "Base")))
	elif true:
		var iso_base := String(item.get("iso_base", ""))
		if iso_base.is_empty() and id == "studio_pc":
			iso_base = "cabinetTelevision"
		var suf := IsoAssets.suffix_for_grid(g)
		var spr2 := IsoAssets.sprite_for(iso_base, suf)
		if spr2.texture:
			node.add_child(spr2)
	furni_root.add_child(node)
	_furni.append({"node": node, "id": id, "grid": g})
	_wire_pc(node, id, item)

func _tile_feet(g: Vector2i) -> Vector2:
	if GameConfig.is_stardew():
		return TopDown.tile_to_world(g) + Vector2(GameConfig.DISPLAY_TILE * 0.5, GameConfig.DISPLAY_TILE * 0.75)
	return IsoDepth.feet_world(g)

func _block_footprint(origin: Vector2i, item: Dictionary) -> void:
	var fp: Array = item.get("footprint", [1, 1])
	var w := int(fp[0]) if fp.size() > 0 else 1
	var h := int(fp[1]) if fp.size() > 1 else 1
	for dx in range(w):
		for dy in range(h):
			_blocked[Vector2i(origin.x + dx, origin.y + dy)] = true

func _wire_pc(node: Node2D, id: String, item: Dictionary) -> void:
	if id == "studio_pc" or String(item.get("interact", "")) == "studio4000":
		var area := Area2D.new()
		var col := CollisionShape2D.new()
		var shape := RectangleShape2D.new()
		shape.size = Vector2(56, 56)
		col.shape = shape
		area.add_child(col)
		area.input_pickable = true
		area.position = Vector2(-28, -48)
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
		var g := TopDown.world_to_tile(mp) if GameConfig.is_stardew() else Iso.screen_to_grid(mp - global_position)
		if g.x < 0 or g.y < 0 or g.x >= _grid_w or g.y >= _grid_h:
			return
		if player.has_method("walk_to"):
			player.walk_to(g, Callable(self, "_is_blocked"))
		get_viewport().set_input_as_handled()

func _is_blocked(g: Vector2i) -> bool:
	if _blocked.has(g):
		return true
	if NetworkClient.online and not NetworkClient.is_admitted() and not NetworkClient.is_owner():
		return g.x < int(_grid_w * 0.55)
	return false

func _draw() -> void:
	if GameConfig.is_stardew():
		_draw_stardew()
		return
	var tw := GameConfig.TILE_W
	var th := GameConfig.TILE_H
	var door_g := Vector2i(_grid_w - 1, int(_grid_h / 2))
	for x in _grid_w:
		for y in _grid_h:
			var c := Vector2i(x, y)
			var top := IsoRoomDraw.tile_top(c)
			if _floor_tex:
				draw_texture(_floor_tex, IsoRoomDraw.floor_sprite_origin(top, _floor_tex))
			else:
				var pts := PackedVector2Array([
					top + Vector2(0, -th * 0.5),
					top + Vector2(tw * 0.5, 0),
					top + Vector2(0, th * 0.5),
					top + Vector2(-tw * 0.5, 0),
				])
				draw_colored_polygon(pts, Color(0.22, 0.20, 0.28))
	for x in _grid_w:
		for y in _grid_h:
			var c := Vector2i(x, y)
			if not IsoRoomDraw.needs_back_wall(c):
				continue
			if c == door_g:
				continue
			var top := IsoRoomDraw.tile_top(c)
			if _wall_tex:
				draw_texture(_wall_tex, IsoRoomDraw.wall_sprite_origin(top, _wall_tex))
	if _door_tex:
		var dtop := IsoRoomDraw.tile_top(door_g)
		draw_texture(_door_tex, IsoRoomDraw.doorway_sprite_origin(dtop, _door_tex))
	else:
		draw_circle(IsoRoomDraw.tile_top(door_g) + Vector2(0, th * 0.15), 6.0, DOOR_COLORS.get(_door_mode, Color.WHITE))

func _draw_stardew() -> void:
	var z := GameConfig.PIXEL_ZOOM
	var mid_x := int(floor(float(_grid_w) * 0.5))
	var mid_y := int(floor(float(_grid_h) * 0.5))
	for x in _grid_w:
		for y in _grid_h:
			var c := Vector2i(x, y)
			var origin := TopDown.tile_to_world(c)
			var is_edge := x == 0 or y == 0 or x == _grid_w - 1 or y == _grid_h - 1
			var is_path := (x == mid_x or y == mid_y) and not is_edge
			var col := 1 if (x + y) % 2 == 0 else 5
			var row := 1 if (x + y) % 2 == 0 else 0
			if is_edge:
				col = 18
				row = 8
			elif is_path:
				col = 6
				row = 1
			StardewAtlas.draw_tile(self, col, row, origin, z)
	var door_g := Vector2i(_grid_w - 1, mid_y)
	var door_p: Vector2 = TopDown.tile_to_world(door_g) + Vector2(GameConfig.DISPLAY_TILE * 0.5, GameConfig.DISPLAY_TILE * 0.5)
	draw_circle(door_p + Vector2(0, -20), 8.0, DOOR_COLORS.get(_door_mode, Color.WHITE))
