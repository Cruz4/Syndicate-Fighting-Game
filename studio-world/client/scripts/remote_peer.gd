extends Node2D

var peer_id := ""
var display_name := "Guest"

@onready var _label: Label = $Label
@onready var _body: Polygon2D = $Body

func setup(peer: Dictionary) -> void:
	peer_id = String(peer.get("id", ""))
	display_name = String(peer.get("name", "Guest"))
	_label.text = display_name
	set_grid(int(peer.get("x", 0)), int(peer.get("y", 0)))
	_body.color = Color.from_hsv(hash(peer_id) % 100 / 100.0, 0.55, 0.95)

func set_grid(x: int, y: int) -> void:
	position = Iso.grid_to_screen(Vector2i(x, y))
	z_index = x + y
