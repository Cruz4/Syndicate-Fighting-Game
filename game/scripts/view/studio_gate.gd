class_name StudioGate
extends CanvasLayer
## Admin overlay: set a password, start Sprite Studio, open it on this PC or a phone.

signal closed

var open := false
var toast := ""
var toast_t := 0.0
var pw := LineEdit.new()
var new_pw := LineEdit.new()
var status_l := Label.new()
var url_l := Label.new()
var phone_l := Label.new()
var root_box := VBoxContainer.new()

func _ready() -> void:
	layer = 90
	process_mode = Node.PROCESS_MODE_ALWAYS
	visible = false
	var dim := ColorRect.new()
	dim.color = Color(0.02, 0.025, 0.05, 0.92)
	dim.set_anchors_preset(Control.PRESET_FULL_RECT)
	dim.mouse_filter = Control.MOUSE_FILTER_STOP
	add_child(dim)
	var center := CenterContainer.new()
	center.set_anchors_preset(Control.PRESET_FULL_RECT)
	add_child(center)
	var panel := PanelContainer.new()
	panel.custom_minimum_size = Vector2(760, 0)
	var style := StyleBoxFlat.new()
	style.bg_color = Color(0.055, 0.07, 0.11, 0.98)
	style.border_color = Color(0.93, 0.76, 0.38, 0.45)
	style.set_border_width_all(2)
	style.set_corner_radius_all(16)
	style.content_margin_left = 8
	style.content_margin_right = 8
	panel.add_theme_stylebox_override("panel", style)
	center.add_child(panel)
	root_box.add_theme_constant_override("separation", 10)
	root_box.add_theme_constant_override("margin_left", 28)
	var margin := MarginContainer.new()
	margin.add_theme_constant_override("margin_left", 28)
	margin.add_theme_constant_override("margin_right", 28)
	margin.add_theme_constant_override("margin_top", 24)
	margin.add_theme_constant_override("margin_bottom", 24)
	panel.add_child(margin)
	margin.add_child(root_box)
	_title("SPRITE STUDIO")
	status_l.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	root_box.add_child(status_l)
	url_l.autowrap_mode = TextServer.AUTOWRAP_OFF
	phone_l.autowrap_mode = TextServer.AUTOWRAP_OFF
	root_box.add_child(url_l)
	root_box.add_child(phone_l)
	_label("Studio password (phones use this)")
	pw.secret = true
	pw.placeholder_text = "Current password"
	pw.custom_minimum_size = Vector2(0, 44)
	root_box.add_child(pw)
	new_pw.secret = true
	new_pw.placeholder_text = "New password (min 4 characters)"
	new_pw.custom_minimum_size = Vector2(0, 44)
	root_box.add_child(new_pw)
	var row := HBoxContainer.new()
	row.add_theme_constant_override("separation", 10)
	root_box.add_child(row)
	_btn(row, "Save password", _save_password)
	_btn(row, "Start studio", _start)
	var row2 := HBoxContainer.new()
	row2.add_theme_constant_override("separation", 10)
	root_box.add_child(row2)
	_btn(row2, "Open on this PC", _open_local)
	_btn(row2, "Copy phone URL", _copy_phone)
	_btn(row2, "Close", hide_gate)
	var hint := Label.new()
	hint.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	hint.text = "Copy the whole Syndicate folder. On the other PC run the game from this folder, open Sprite Studio here, then on your Android (same wifi) paste the phone URL and the password. Push clip / Push fighter writes into this folder's game files."
	root_box.add_child(hint)

func _title(t: String) -> void:
	var l := Label.new()
	l.text = t
	l.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	l.add_theme_font_size_override("font_size", 36)
	root_box.add_child(l)

func _label(t: String) -> void:
	var l := Label.new()
	l.text = t
	root_box.add_child(l)

func _btn(parent: Node, t: String, cb: Callable) -> void:
	var b := Button.new()
	b.text = t
	b.custom_minimum_size = Vector2(0, 48)
	b.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	b.pressed.connect(cb)
	parent.add_child(b)

func show_gate() -> void:
	open = true
	visible = true
	toast = ""
	_refresh()
	pw.grab_focus()

func hide_gate() -> void:
	open = false
	visible = false
	closed.emit()

func _refresh() -> void:
	var acc: Node = get_node_or_null("/root/StudioAccess")
	if acc == null:
		status_l.text = "StudioAccess missing."
		return
	if not acc.available():
		status_l.text = "This copy of the game does not include Sprite Studio. Run Syndicate from the full project folder."
		url_l.text = ""
		phone_l.text = ""
		return
	var live: Dictionary = acc.probe()
	var on := not live.is_empty()
	var pw_set: bool = acc.has_password()
	status_l.text = "Server  " + ("RUNNING" if on else "OFF") + "     Password  " + ("SET" if pw_set else "NOT SET")
	if toast != "":
		status_l.text += "\n" + toast
	url_l.text = "This PC    " + String(acc.local_url())
	phone_l.text = "Android    " + String(acc.phone_url())

func _save_password() -> void:
	var acc := _acc()
	if acc == null:
		return
	var nxt := new_pw.text.strip_edges()
	if nxt == "":
		nxt = pw.text.strip_edges()
	if acc.has_password() and not acc.password_ok(pw.text):
		toast = "Current password is wrong."
		_refresh()
		return
	var err: String = acc.set_password(nxt)
	toast = "Password saved." if err == "" else err
	if err == "":
		new_pw.text = ""
	_refresh()

func _start() -> void:
	var acc := _acc()
	if acc == null:
		return
	if not acc.has_password():
		toast = "Set a password first so phones cannot walk in."
		_refresh()
		return
	toast = acc.start_server()
	if toast == "":
		toast = "Studio is live. Open on this PC, or paste the Android URL on your phone."
	_refresh()

func _open_local() -> void:
	var acc := _acc()
	if acc == null:
		return
	if not acc.running():
		var err: String = acc.start_server()
		if err != "":
			toast = err
			_refresh()
			return
	acc.open_browser("local")
	toast = "Opened Sprite Studio in your browser."
	_refresh()

func _copy_phone() -> void:
	var acc := _acc()
	if acc == null:
		return
	acc.copy_phone_url()
	toast = "Phone URL copied. Open it in Chrome on Android, same wifi, then enter the password."
	_refresh()

func _acc() -> Node:
	return get_node_or_null("/root/StudioAccess")

func _unhandled_input(ev: InputEvent) -> void:
	if not open:
		return
	if ev.is_action_pressed("ui_cancel"):
		hide_gate()
		get_viewport().set_input_as_handled()
