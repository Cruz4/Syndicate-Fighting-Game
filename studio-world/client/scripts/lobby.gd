extends Control

@onready var _name_field: LineEdit = $Center/VBox/Name
@onready var _status: Label = $Center/VBox/Status

func _ready() -> void:
	_name_field.text = "Musician"
	_status.text = "Start server: cd studio-world/server && npm install && npm start"
	NetworkClient.welcome.connect(_on_welcome)
	NetworkClient.server_error.connect(_on_error)
	NetworkClient.connected_changed.connect(_on_connected)

func _on_host_pressed() -> void:
	_join(true)

func _on_visit_pressed() -> void:
	_join(false)

func _join(as_owner: bool) -> void:
	var player_name := _name_field.text.strip_edges()
	if player_name.is_empty():
		player_name = "Guest"
	GameConfig.display_name = player_name
	_status.text = "Connecting…"
	NetworkClient.configure_join("demo", player_name, as_owner)

func _on_building_pressed() -> void:
	var player_name := _name_field.text.strip_edges()
	if player_name.is_empty():
		player_name = "Guest"
	GameConfig.display_name = player_name
	get_tree().change_scene_to_file("res://scenes/building_hall.tscn")

func _on_connected(online: bool) -> void:
	if online and _status.text == "Connecting…":
		_status.text = "Joining room…"

func _on_welcome(_you: Dictionary, _room: Dictionary, _peers: Array) -> void:
	get_tree().change_scene_to_file("res://scenes/apartment.tscn")

func _on_error(msg: String) -> void:
	_status.text = msg
