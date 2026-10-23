extends CanvasLayer

var _apartment: Node = null
var _phone_open := false
@onready var _door_label: Label = $Margin/VBox/DoorRow/DoorLabel
@onready var _toast_label: Label = $Margin/VBox/Toast
@onready var _phone_panel: PanelContainer = $PhonePanel

func setup(apartment: Node) -> void:
	_apartment = apartment
	_toast_label.text = ""
	_phone_panel.visible = false
	set_door(apartment.door_mode() if apartment.has_method("door_mode") else "open")

func set_door(mode: String) -> void:
	_door_label.text = "Door: %s (L to cycle)" % mode.capitalize()

func toast(msg: String) -> void:
	_toast_label.text = msg

func toggle_phone() -> void:
	_phone_open = not _phone_open
	_phone_panel.visible = _phone_open

func _on_open_akasheet_pressed() -> void:
	OS.shell_open(GameConfig.AKASHEET_URL)
	toast("Opened AKAsheet in browser (WebView embed: Phase 4)")

func _on_close_phone_pressed() -> void:
	toggle_phone()
