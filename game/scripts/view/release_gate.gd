extends CanvasLayer
## Startup check. Beta builds stop when the hosted status file says so.
## A later full-game export uses channel "release" and reads a different block.

signal finished

var info := {}
var blocked := false
var leaving := false
var status: Label
var detail: Label
var quit_btn: Button
var http: HTTPRequest

func _ready() -> void:
	layer = 120
	process_mode = Node.PROCESS_MODE_ALWAYS
	info = _load_info()
	var root := Control.new()
	root.name = "GateRoot"
	root.set_anchors_preset(Control.PRESET_FULL_RECT)
	root.mouse_filter = Control.MOUSE_FILTER_STOP
	add_child(root)
	var bg := ColorRect.new()
	bg.color = Color(0.02, 0.02, 0.045)
	bg.set_anchors_preset(Control.PRESET_FULL_RECT)
	bg.mouse_filter = Control.MOUSE_FILTER_IGNORE
	root.add_child(bg)
	status = Label.new()
	status.set_anchors_preset(Control.PRESET_CENTER)
	status.offset_left = -700
	status.offset_top = -80
	status.offset_right = 700
	status.offset_bottom = -10
	status.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	status.vertical_alignment = VERTICAL_ALIGNMENT_CENTER
	status.add_theme_font_size_override("font_size", 42)
	status.add_theme_color_override("font_color", Color(0.96, 0.92, 0.78))
	status.text = "Checking for updates..."
	root.add_child(status)
	detail = Label.new()
	detail.set_anchors_preset(Control.PRESET_CENTER)
	detail.offset_left = -760
	detail.offset_top = 0
	detail.offset_right = 760
	detail.offset_bottom = 160
	detail.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	detail.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	detail.add_theme_font_size_override("font_size", 22)
	detail.add_theme_color_override("font_color", Color(0.78, 0.8, 0.86))
	root.add_child(detail)
	var tag := Label.new()
	tag.set_anchors_preset(Control.PRESET_CENTER_BOTTOM)
	tag.offset_left = -400
	tag.offset_top = -64
	tag.offset_right = 400
	tag.offset_bottom = -28
	tag.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	tag.add_theme_font_size_override("font_size", 16)
	tag.add_theme_color_override("font_color", Color(0.55, 0.56, 0.62))
	tag.text = "%s  %s" % [str(info.get("channel", "beta")), str(info.get("version", ""))]
	root.add_child(tag)
	quit_btn = Button.new()
	quit_btn.text = "Quit"
	quit_btn.visible = false
	quit_btn.set_anchors_preset(Control.PRESET_CENTER)
	quit_btn.offset_left = -160
	quit_btn.offset_top = 180
	quit_btn.offset_right = 160
	quit_btn.offset_bottom = 250
	quit_btn.pressed.connect(_quit)
	root.add_child(quit_btn)
	var url := str(info.get("status_url", "")).strip_edges()
	if url == "":
		call_deferred("_pass_now")
		return
	http = HTTPRequest.new()
	http.timeout = 8.0
	http.accept_gzip = false
	add_child(http)
	http.request_completed.connect(_on_http)
	var join := "&" if url.contains("?") else "?"
	var err := http.request(url + join + "t=%d" % int(Time.get_unix_time_from_system()))
	if err != OK:
		_fail("Could not reach the update server.")

func _load_info() -> Dictionary:
	var f := FileAccess.open("res://data/release.json", FileAccess.READ)
	if f == null:
		return {"channel": "beta", "version": "", "status_url": ""}
	var parsed = JSON.parse_string(f.get_as_text())
	f.close()
	if typeof(parsed) != TYPE_DICTIONARY:
		return {"channel": "beta", "version": "", "status_url": ""}
	return parsed

func _is_release() -> bool:
	return str(info.get("channel", "beta")) == "release"

func _pass_now() -> void:
	if leaving or blocked:
		return
	leaving = true
	finished.emit()

func _pass(line: String) -> void:
	if leaving or blocked:
		return
	status.text = line if line != "" else "Up to date."
	var tw := create_tween()
	tw.tween_interval(0.85)
	tw.tween_callback(_pass_now)

func _fail(msg: String) -> void:
	if _is_release():
		_pass("Up to date.")
		return
	_block(msg)

func _block(msg: String) -> void:
	if blocked:
		return
	blocked = true
	status.text = "Unavailable"
	detail.text = msg
	quit_btn.visible = true

func _quit() -> void:
	get_tree().quit()

func _unhandled_input(ev: InputEvent) -> void:
	if not blocked:
		return
	var tap := false
	var click := false
	var key := false
	if ev is InputEventScreenTouch:
		tap = ev.pressed
	elif ev is InputEventMouseButton:
		click = ev.pressed and ev.button_index == MOUSE_BUTTON_LEFT
	elif ev is InputEventKey:
		key = ev.pressed and not ev.echo and (ev.keycode == KEY_ENTER or ev.keycode == KEY_ESCAPE)
	if tap or click or key:
		_quit()

func _on_http(result: int, code: int, _headers: PackedStringArray, body: PackedByteArray) -> void:
	if leaving or blocked:
		return
	if result != HTTPRequest.RESULT_SUCCESS or code != 200:
		_fail("Could not reach the update server. Connect and open the game again.")
		return
	var parsed = JSON.parse_string(body.get_string_from_utf8())
	if typeof(parsed) != TYPE_DICTIONARY:
		_fail("The update server sent a file this build cannot read.")
		return
	var channel := str(info.get("channel", "beta"))
	var row = parsed.get(channel, null)
	if typeof(row) != TYPE_DICTIONARY:
		_fail("This build is not listed on the update server.")
		return
	var message := str(row.get("message", "")).strip_edges()
	var latest := str(row.get("latest", "")).strip_edges()
	var download := str(row.get("download", "")).strip_edges()
	if _flag(row, "retired", false):
		_block(message if message != "" else "This beta has ended.")
		return
	if not _flag(row, "online", true):
		_block(message if message != "" else "This beta is offline.")
		return
	var current := str(info.get("version", "")).strip_edges()
	if latest != "" and current != "" and _newer(latest, current):
		var note := "Update %s is available." % latest
		if message != "":
			note += "\n" + message
		if download != "":
			note += "\n" + download
		detail.text = note
		_pass("Update available")
		return
	_pass("Up to date.")

static func _flag(row: Dictionary, key: String, fallback: bool) -> bool:
	if not row.has(key):
		return fallback
	var v = row[key]
	if v is bool:
		return v
	if v is float or v is int:
		return int(v) != 0
	var s := str(v).strip_edges().to_lower()
	if s in ["1", "true", "yes", "on"]:
		return true
	if s in ["0", "false", "no", "off"]:
		return false
	return fallback

static func _newer(latest: String, current: String) -> bool:
	var a := latest.split(".")
	var b := current.split(".")
	var n := maxi(a.size(), b.size())
	for i in n:
		var av := int(a[i]) if i < a.size() and str(a[i]).is_valid_int() else 0
		var bv := int(b[i]) if i < b.size() and str(b[i]).is_valid_int() else 0
		if av != bv:
			return av > bv
	return false
