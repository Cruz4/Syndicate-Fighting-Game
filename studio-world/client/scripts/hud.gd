extends CanvasLayer

var _apartment: Node = null
var _phone_open := false
var _chat_open := true
var _pending_knock_id := ""

@onready var _door_label: Label = $Margin/VBox/DoorRow/DoorLabel
@onready var _toast_label: Label = $Margin/VBox/Toast
@onready var _phone_panel: PanelContainer = $PhonePanel
@onready var _chat_panel: PanelContainer = $ChatPanel
@onready var _chat_log: RichTextLabel = $ChatPanel/VBox/ChatLog
@onready var _chat_input: LineEdit = $ChatPanel/VBox/ChatInput
@onready var _knock_banner: PanelContainer = $KnockBanner
@onready var _knock_label: Label = $KnockBanner/VBox/KnockLabel

func setup(apartment: Node) -> void:
	_apartment = apartment
	_toast_label.text = ""
	_phone_panel.visible = false
	_knock_banner.visible = false
	_chat_input.text_submitted.connect(_on_chat_submitted)
	set_door(apartment.door_mode() if apartment.has_method("door_mode") else "open")
	add_system("T chat · K knock · L door · P phone")

func set_door(mode: String) -> void:
	_door_label.text = "Door: %s (L to cycle)" % mode.capitalize()

func toast(msg: String) -> void:
	_toast_label.text = msg

func toggle_phone() -> void:
	_phone_open = not _phone_open
	_phone_panel.visible = _phone_open

func toggle_chat() -> void:
	_chat_open = not _chat_open
	_chat_panel.visible = _chat_open

func is_chat_focused() -> bool:
	return _chat_input.has_focus()

func add_chat(from_name: String, text: String) -> void:
	_chat_log.append_text("[color=#9fd4ff]%s:[/color] %s\n" % [from_name, text])

func add_system(text: String) -> void:
	_chat_log.append_text("[color=#888]%s[/color]\n" % text)

func show_knock(knock_id: String, from_name: String) -> void:
	_pending_knock_id = knock_id
	_knock_label.text = "%s is at the door" % from_name
	_knock_banner.visible = true
	toast("Visitor knock — accept or deny")

func _on_chat_submitted(text: String) -> void:
	var msg := text.strip_edges()
	_chat_input.clear()
	if msg.is_empty():
		return
	if NetworkClient.online:
		NetworkClient.send_chat(msg)
	else:
		add_chat("You", msg)

func _on_open_akasheet_pressed() -> void:
	OS.shell_open(GameConfig.AKASHEET_URL)
	toast("Opened AKAsheet in browser (WebView embed: Phase 4)")

func _on_close_phone_pressed() -> void:
	toggle_phone()

func _on_knock_accept_pressed() -> void:
	if _pending_knock_id.is_empty():
		return
	NetworkClient.respond_knock(_pending_knock_id, true)
	_pending_knock_id = ""
	_knock_banner.visible = false

func _on_knock_deny_pressed() -> void:
	if _pending_knock_id.is_empty():
		return
	NetworkClient.respond_knock(_pending_knock_id, false)
	_pending_knock_id = ""
	_knock_banner.visible = false
