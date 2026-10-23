extends Control

@onready var _list: VBoxContainer = $Margin/VBox/UnitList
@onready var _status: Label = $Margin/VBox/Status

var _name := "Musician"

func _ready() -> void:
	_name = GameConfig.display_name.strip_edges()
	if _name.is_empty():
		_name = "Musician"
	call_deferred("_refresh")

func _refresh() -> void:
	for c in _list.get_children():
		c.queue_free()
	var http := HTTPRequest.new()
	add_child(http)
	http.request_completed.connect(func(_r, code, _h, body):
		http.queue_free()
		if code != 200:
			_status.text = "Start game server (port 4100)"
			return
		var data = JSON.parse_string(body.get_string_from_utf8())
		if not data is Dictionary:
			return
		for u in data.get("units", []):
			if u is Dictionary:
				_add_unit_row(u)
	)
	http.request("%s/v1/building/status" % GameConfig.GAME_HTTP)

func _add_unit_row(u: Dictionary) -> void:
	var id := String(u.get("id", ""))
	var row := HBoxContainer.new()
	var light := ColorRect.new()
	light.custom_minimum_size = Vector2(12, 12)
	var mode := String(u.get("doorMode", "away"))
	light.color = _door_color(mode)
	var label := Label.new()
	var audio: Dictionary = u.get("studioAudio", {})
	var beat := " ♪" if audio.get("playing") else ""
	label.text = "%s — %s (%d in room)%s" % [id, mode, int(u.get("peers", 0)), beat]
	label.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	var enter := Button.new()
	enter.text = "Enter"
	enter.pressed.connect(func(): _enter_unit(id))
	row.add_child(light)
	row.add_child(label)
	row.add_child(enter)
	_list.add_child(row)

func _door_color(mode: String) -> Color:
	match mode:
		"open": return Color(0.2, 0.9, 0.35)
		"recording": return Color(0.95, 0.25, 0.2)
		"party": return Color(0.95, 0.85, 0.2)
		"invite": return Color(0.35, 0.55, 1.0)
		_: return Color(0.25, 0.25, 0.3)

func _enter_unit(room_id: String) -> void:
	_status.text = "Entering %s…" % room_id
	NetworkClient.welcome.connect(_on_joined_apartment, CONNECT_ONE_SHOT)
	NetworkClient.server_error.connect(_on_join_error, CONNECT_ONE_SHOT)
	NetworkClient.configure_join(room_id, _name, false)

func _on_joined_apartment(_you: Dictionary, _room: Dictionary, _peers: Array) -> void:
	get_tree().change_scene_to_file("res://scenes/apartment.tscn")

func _on_join_error(msg: String) -> void:
	_status.text = msg

func _on_back_pressed() -> void:
	get_tree().change_scene_to_file("res://scenes/lobby.tscn")

func _on_home_pressed() -> void:
	_status.text = "Opening your home studio…"
	NetworkClient.welcome.connect(_on_joined_apartment, CONNECT_ONE_SHOT)
	NetworkClient.server_error.connect(_on_join_error, CONNECT_ONE_SHOT)
	NetworkClient.configure_join("demo", _name, true)
