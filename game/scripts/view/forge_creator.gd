class_name ForgeCreator
extends Control
## Create Fighter. Same title drawing as the menu. The factory runs off to the side.

const ForgeCommissionScript := preload("res://scripts/view/forge_commission.gd")

signal closed

var sfx: Sfx
var http_poll: HTTPRequest
var http_user: HTTPRequest
var poll_busy := false
var user_busy := false
var cursor := 0
var name_text := ""
var concept := ""
var palette := ["#1B2430", "#E6B35A", "#F2EFE9", "#7A2E2E", "#3D6B8C"]
var preset_i := 0
var templates: Array = []
var template_i := 0
var job_id := ""
var job := {}
var preview: Texture2D
var preview_rel := ""
var status := {}
var note := ""
var t := 0.0
var poll := 0.0
var poll_n := 0
var want := ""
var start_err := ""
var stat_cache := {}
var jobs: Array = []
var job_pick := 0
var page := "boot"
var mold_pick := 1
var commission
var _advance_at := 0
var _click_at := 0
var _form_layer: Control
var _name_edit: LineEdit
var _concept_edit: TextEdit
var edit_job_id := ""
var plan_scroll := 0
var job_focus := "status"
var clip_pick := 0
var clip_act := 0
var clip_tex: Array = []
var clip_ticks: Array = []
var clip_cel := 0
var clip_wait := 0.0
var clip_key_loaded := ""
var clip_frames_sig := ""
var clip_prompt := ""
var _clip_edit: TextEdit

const FIELDS := 4
const CONCEPT_MAX := 1000
const JOB_ROW_H := 88.0
const JOB_TOP := 250.0
const JOB_VIEW := 7
const JOB_LEFT := 280.0
const JOB_COL_W := 860.0
const JOB_WRAP_SIZE := 22
const JOB_WRAP_LINE := 26.0
const MOLD_FACTORY := Rect2(48, 220, 592, 640)
const MOLD_COMMISSION := Rect2(664, 220, 592, 640)
const MOLD_DROP := Rect2(1280, 220, 592, 640)

const PRESETS := [
	["#1B2430", "#E6B35A", "#F2EFE9", "#7A2E2E", "#3D6B8C"],
	["#12151C", "#F3EEE4", "#C4512A", "#2F6B4F", "#D9C7A2"],
	["#1A1030", "#E8D5FF", "#7C4DFF", "#F2F2F2", "#FF4D6D"],
	["#1C140E", "#EFE6D6", "#8C6A3D", "#B42318", "#2B2B2B"],
	["#0E1A24", "#D7E6F2", "#3E8E9A", "#F2C14E", "#E7EEF2"],
]


func setup(sound: Sfx) -> void:
	sfx = sound
	set_anchors_preset(Control.PRESET_TOP_LEFT)
	mouse_filter = Control.MOUSE_FILTER_STOP
	focus_mode = Control.FOCUS_ALL
	process_mode = Node.PROCESS_MODE_ALWAYS
	_fit_screen()
	if not get_viewport().size_changed.is_connected(_fit_screen):
		get_viewport().size_changed.connect(_fit_screen)
	call_deferred("grab_focus")
	http_poll = HTTPRequest.new()
	http_poll.timeout = 14.0
	add_child(http_poll)
	http_poll.request_completed.connect(_on_poll_http)
	http_user = HTTPRequest.new()
	http_user.timeout = 45.0
	add_child(http_user)
	http_user.request_completed.connect(_on_user_http)
	_build_form_controls()
	_build_clip_edit()
	_load_templates()
	start_err = ForgeAccess.ensure()
	if start_err != "":
		note = start_err
	jobs = _jobs_from_disk()
	page = "molds"
	mold_pick = 1
	note = ""
	_request_list()


func _load_templates() -> void:
	templates = []
	var f := FileAccess.open("res://data/play_templates.json", FileAccess.READ)
	if f == null:
		return
	var data = JSON.parse_string(f.get_as_text())
	if not data is Dictionary:
		return
	for row in data.get("templates", []):
		if row is Dictionary:
			templates.append(row)


func handle_menu(act: String, _player: int) -> void:
	if page == "commission":
		if commission != null:
			commission.handle_menu(act)
		queue_redraw()
		return
	if act == "tab" and page != "boot" and page != "molds":
		_cancel_all_jobs()
		queue_redraw()
		return
	if page == "molds":
		_molds_act(act)
	elif page == "boot":
		if act == "back":
			closed.emit()
			return
		if act == "confirm" or act == "start":
			page = "jobs"
			_request_list()
	elif page == "jobs":
		_jobs_act(act)
	elif page == "form":
		_form_act(act)
	elif page == "job":
		_job_act(act)
	queue_redraw()


func _list_len() -> int:
	return jobs.size() + 2


func _stop_row() -> int:
	return jobs.size() + 1


func _jobs_act(act: String) -> void:
	var n := _list_len()
	match act:
		"up":
			job_pick = posmod(job_pick - 1, n)
			_blip()
		"down":
			job_pick = posmod(job_pick + 1, n)
			_blip()
		"confirm", "start":
			if job_pick == 0:
				edit_job_id = ""
				name_text = ""
				concept = ""
				page = "form"
				note = ""
				_sync_form_controls()
				call_deferred("_focus_field", 0)
			elif job_pick == _stop_row():
				_cancel_all_jobs()
			else:
				_open_listed(job_pick - 1)
		"left":
			if job_pick == _stop_row():
				_cancel_all_jobs()
			elif job_pick > 0:
				var row: Dictionary = jobs[job_pick - 1]
				var id := String(row.get("id", ""))
				if _job_state_cancellable(String(row.get("state", ""))):
					_cancel_job(id)
				else:
					_drop_job(id)
		"back":
			page = "molds"
			note = ""


func open_job(id: String) -> void:
	if id == "":
		page = "jobs"
		_request_list()
		queue_redraw()
		return
	job_id = id
	job = _merge_job_fields(_job_from_disk_id(id), {})
	page = "job"
	if commission != null:
		commission.hide_mold()
	plan_scroll = 0
	job_focus = "status"
	clip_pick = 0
	clip_act = 0
	clip_tex = []
	clip_ticks = []
	clip_cel = 0
	clip_wait = 0.0
	clip_key_loaded = ""
	clip_frames_sig = ""
	clip_prompt = ""
	_hide_clip_edit()
	preview = null
	preview_rel = ""
	note = _plain_note(String(job.get("message", "")))
	_write_active(id)
	want = "get"
	_user_request(HTTPClient.METHOD_GET, "/api/character-jobs/" + id)
	_load_preview()
	queue_redraw()


func _open_listed(i: int) -> void:
	var row: Dictionary = jobs[i]
	open_job(String(row.get("id", "")))


func _form_act(act: String) -> void:
	if _text_field_focused() and act in ["up", "down", "left", "right"]:
		return
	if cursor <= 1 and _letter_key_is_nav(act):
		return
	match act:
		"up":
			cursor = posmod(cursor - 1, FIELDS)
			_focus_field(cursor)
			_blip()
		"down":
			cursor = posmod(cursor + 1, FIELDS)
			_focus_field(cursor)
			_blip()
		"left", "right":
			if cursor == 2:
				preset_i = posmod(preset_i + (1 if act == "right" else -1), PRESETS.size())
				palette = (PRESETS[preset_i] as Array).duplicate()
				_blip()
		"confirm", "start":
			_advance()
		"back":
			if edit_job_id != "":
				job_id = edit_job_id
				edit_job_id = ""
				page = "job"
				note = ""
			else:
				page = "jobs"
				note = ""


func _letter_key_is_nav(act: String) -> bool:
	if act != "up" and act != "down" and act != "left" and act != "right":
		return false
	var action := "p1_" + act
	if not InputMap.has_action(action):
		return false
	for ev in InputMap.action_get_events(action):
		if not ev is InputEventKey:
			continue
		var key := ev as InputEventKey
		var code: int = key.keycode
		if key.physical_keycode != 0:
			code = key.physical_keycode
		if not Input.is_physical_key_pressed(code):
			continue
		if (code >= KEY_A and code <= KEY_Z) or (code >= KEY_0 and code <= KEY_9):
			return true
	return false


func _advance() -> void:
	var now := Time.get_ticks_msec()
	if now - _advance_at < 80:
		return
	_advance_at = now
	if cursor < FIELDS - 1:
		cursor += 1
		_focus_field(cursor)
		_blip()
	else:
		_submit()


func _pull_form_text() -> void:
	if _name_edit != null:
		name_text = _name_edit.text
	if _concept_edit != null:
		concept = _concept_edit.text


func _fit_screen() -> void:
	var sz := get_viewport_rect().size
	if sz.x < 100.0 or sz.y < 100.0:
		sz = Vector2(1920, 1080)
	set_anchors_preset(Control.PRESET_TOP_LEFT)
	position = Vector2.ZERO
	size = sz
	_layout_form_controls()


func _form_layout() -> Dictionary:
	const L := 160.0
	const W := 1600.0
	var y := 200.0
	var name_r := Rect2(L, y, W, 88.0)
	y += name_r.size.y + 18.0
	var concept_r := Rect2(L, y, W, 232.0)
	y += concept_r.size.y + 18.0
	var color_r := Rect2(L, y, W, 148.0)
	y += color_r.size.y + 16.0
	var stats_y := y
	y += 82.0
	var create_r := Rect2(L, y, W, 76.0)
	return {
		"rects": [name_r, concept_r, color_r, create_r],
		"stats_y": stats_y,
		"note_y": create_r.end.y + 28.0,
		"key_y": create_r.end.y + 96.0,
		"foot_y": minf(create_r.end.y + 168.0, size.y - 36.0),
	}


func _form_rects() -> Array:
	return (_form_layout()["rects"] as Array)


func _field_at(pos: Vector2) -> int:
	var rects := _form_rects()
	for i in range(rects.size()):
		var r: Rect2 = rects[i]
		if r.has_point(pos):
			return i
	return -1


func _build_form_controls() -> void:
	_form_layer = Control.new()
	_form_layer.name = "FormFields"
	_form_layer.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_form_layer.set_anchors_preset(Control.PRESET_FULL_RECT)
	_form_layer.z_index = 20
	add_child(_form_layer)

	_name_edit = LineEdit.new()
	_name_edit.name = "NameEdit"
	_name_edit.max_length = 48
	_name_edit.caret_blink = true
	_name_edit.context_menu_enabled = true
	_name_edit.middle_mouse_paste_enabled = true
	_name_edit.placeholder_text = "Fighter name"
	_name_edit.mouse_filter = Control.MOUSE_FILTER_STOP
	_style_text_field(_name_edit)
	_name_edit.focus_entered.connect(func() -> void:
		cursor = 0
		queue_redraw()
	)
	_name_edit.text_changed.connect(func(t: String) -> void:
		name_text = t
		note = ""
	)
	_name_edit.text_submitted.connect(func(_t: String) -> void:
		cursor = 1
		_concept_edit.grab_focus()
		queue_redraw()
	)
	_form_layer.add_child(_name_edit)

	_concept_edit = TextEdit.new()
	_concept_edit.name = "ConceptEdit"
	_concept_edit.wrap_mode = TextEdit.LINE_WRAPPING_BOUNDARY
	_concept_edit.context_menu_enabled = true
	_concept_edit.middle_mouse_paste_enabled = true
	_concept_edit.scroll_smooth = true
	_concept_edit.placeholder_text = "Who they are, costume, gear, how they fight…"
	_concept_edit.mouse_filter = Control.MOUSE_FILTER_STOP
	_style_text_field(_concept_edit)
	_concept_edit.focus_entered.connect(func() -> void:
		cursor = 1
		queue_redraw()
	)
	_concept_edit.text_changed.connect(func() -> void:
		var t := _concept_edit.text
		if t.length() > CONCEPT_MAX:
			var line := _concept_edit.get_caret_line()
			var col := _concept_edit.get_caret_column()
			t = t.substr(0, CONCEPT_MAX)
			_concept_edit.text = t
			_concept_edit.set_caret_line(line)
			_concept_edit.set_caret_column(col)
		concept = t
		note = ""
		queue_redraw()
	)
	_form_layer.add_child(_concept_edit)
	_sync_form_controls()


func _style_text_field(ctrl: Control) -> void:
	var normal := StyleBoxFlat.new()
	normal.bg_color = Color(0.02, 0.03, 0.06, 0.55)
	normal.border_width_left = 1
	normal.border_width_top = 1
	normal.border_width_right = 1
	normal.border_width_bottom = 1
	normal.border_color = Color(1, 1, 1, 0.14)
	normal.corner_radius_top_left = 6
	normal.corner_radius_top_right = 6
	normal.corner_radius_bottom_left = 6
	normal.corner_radius_bottom_right = 6
	normal.content_margin_left = 10
	normal.content_margin_right = 10
	normal.content_margin_top = 8
	normal.content_margin_bottom = 8
	var focus := normal.duplicate()
	focus.border_color = UiKit.GOLD
	focus.bg_color = Color(0.05, 0.05, 0.08, 0.72)
	if ctrl is LineEdit:
		ctrl.add_theme_stylebox_override("normal", normal)
		ctrl.add_theme_stylebox_override("focus", focus)
		ctrl.add_theme_color_override("font_color", Color(1, 1, 1))
		ctrl.add_theme_color_override("font_placeholder_color", Color(1, 1, 1, 0.35))
		ctrl.add_theme_font_size_override("font_size", 22)
	elif ctrl is TextEdit:
		ctrl.add_theme_stylebox_override("normal", normal)
		ctrl.add_theme_stylebox_override("focus", focus)
		ctrl.add_theme_color_override("font_color", Color(1, 1, 1))
		ctrl.add_theme_color_override("font_placeholder_color", Color(1, 1, 1, 0.35))
		ctrl.add_theme_font_size_override("font_size", 22)


func _layout_form_controls() -> void:
	if _name_edit == null:
		return
	var rects := _form_rects()
	var name_r: Rect2 = rects[0]
	_name_edit.position = name_r.position + Vector2(24, 46)
	_name_edit.size = Vector2(name_r.size.x - 48, 36)
	var concept_r: Rect2 = rects[1]
	_concept_edit.position = concept_r.position + Vector2(24, 42)
	_concept_edit.size = Vector2(concept_r.size.x - 48, concept_r.size.y - 50)


func _sync_form_controls() -> void:
	if _form_layer == null:
		return
	var show := page == "form"
	_form_layer.visible = show
	if not show:
		if _name_edit.has_focus():
			_name_edit.release_focus()
		if _concept_edit.has_focus():
			_concept_edit.release_focus()
		return
	_layout_form_controls()
	if _name_edit.text != name_text:
		_name_edit.text = name_text
	if _concept_edit.text != concept:
		_concept_edit.text = concept


func _text_field_focused() -> bool:
	if _clip_edit != null and _clip_edit.visible and _clip_edit.has_focus():
		return true
	return _name_edit != null and (_name_edit.has_focus() or _concept_edit.has_focus())


func _focus_field(index: int) -> void:
	if _name_edit == null:
		return
	match index:
		0:
			_name_edit.grab_focus()
		1:
			_concept_edit.grab_focus()
		_:
			if _text_field_focused():
				_name_edit.release_focus()
				_concept_edit.release_focus()


func _job_act(act: String) -> void:
	if job_focus == "clip_edit":
		_clip_edit_act(act)
		return
	if job_focus == "moves":
		_moves_act(act)
		return
	var state := String(job.get("state", ""))
	match act:
		"up":
			_edit_current_job()
		"confirm", "start":
			if state == "failed" or state == "cancelled":
				_retry_job()
			elif state == "awaiting_design_approval":
				_post("/approve-design", {})
			elif not _ready_moves().is_empty():
				job_focus = "moves"
				_ensure_clip_pick()
				_sync_clip_preview(true)
				_blip()
			elif bool(job.get("playable", false)):
				closed.emit()
		"left":
			if state == "awaiting_design_approval":
				preview = null
				preview_rel = ""
				_post("/retry-design", {})
			elif _job_state_cancellable(state):
				_cancel_job(job_id)
			elif state == "failed" or state == "cancelled" or state == "ready":
				_drop_job(job_id)
		"right":
			if state == "failed" or state == "cancelled":
				_retry_job()
			elif int(job.get("queue_ahead", 0)) > 0 and _job_state_cancellable(state):
				_post("/prioritize", {})
			elif int(job.get("missing_art", 0)) > 0 and state != "generating_clips" and state != "repairing" and state != "designing":
				_post("/resume", {})
		"down":
			if not _ready_moves().is_empty():
				job_focus = "moves"
				_ensure_clip_pick()
				_sync_clip_preview(true)
				_blip()
			else:
				plan_scroll += 2
				_blip()
		"back":
			page = "jobs"
			job_focus = "status"
			_hide_clip_edit()
			note = ""
			if jobs.is_empty():
				jobs = _jobs_from_disk()
			_request_list()


func _moves_of() -> Array:
	var raw = job.get("moves", [])
	if raw is Array and not raw.is_empty():
		return raw
	return _moves_from_disk(job_id)


func _ready_moves() -> Array:
	var out: Array = []
	for row in _moves_of():
		if not row is Dictionary:
			continue
		var frames: Array = row.get("frames", []) if row.get("frames", []) is Array else []
		var key := String(row.get("key", ""))
		if frames.size() < 2 and job_id != "" and key != "":
			var extra := _pngs_in_clip_dir(job_id, key)
			if extra.size() > frames.size():
				frames = extra
				row = row.duplicate()
				row["frames"] = frames
		if frames.size() > 1:
			out.append(row)
	return out


func _ensure_clip_pick() -> void:
	var ready := _ready_moves()
	if ready.is_empty():
		clip_pick = 0
		return
	if clip_pick >= ready.size():
		clip_pick = ready.size() - 1
	if clip_pick < 0:
		clip_pick = 0


func _selected_move() -> Dictionary:
	var ready := _ready_moves()
	_ensure_clip_pick()
	if ready.is_empty() or clip_pick < 0 or clip_pick >= ready.size():
		return {}
	return ready[clip_pick]


func _move_prompt(row: Dictionary) -> String:
	var spoken := String(row.get("spoken", "")).strip_edges()
	if spoken != "":
		return spoken
	return String(row.get("action", "")).strip_edges()


func _is_drawing_clip() -> bool:
	var live_key := String(job.get("clip_key", "")).strip_edges()
	if live_key == "":
		return false
	var st := String(job.get("state", ""))
	return st == "generating_clips" or st == "repairing"


func _move_by_key(key: String) -> Dictionary:
	var moves: Array = job.get("moves", []) if job.get("moves", []) is Array else []
	for row in moves:
		if row is Dictionary and String(row.get("key", "")) == key:
			return row
	return {}


func _live_factory_prompt(selected: Dictionary) -> String:
	if _is_drawing_clip():
		var live_key := String(job.get("clip_key", ""))
		var n := int(job.get("clip_cel", 0))
		var total := int(job.get("clip_count", 0))
		var beat := String(job.get("clip_beat", "")).strip_edges()
		var spoken := String(job.get("clip_spoken", "")).strip_edges()
		if spoken == "":
			spoken = _move_prompt(_move_by_key(live_key))
		var head := "NOW DRAWING  %s" % _clip_label(live_key)
		if n > 0 and total > 0:
			head += "    cel %d / %d" % [n, total]
		head += " — sprite %s of this clip, must progress from the last pose." % (str(n) if n > 0 else "?")
		if beat != "":
			head += "\n%s" % beat
		if spoken != "":
			head += "\n%s" % spoken
		return head.strip_edges()
	return _move_prompt(selected)


func _moves_act(act: String) -> void:
	var ready := _ready_moves()
	if ready.is_empty():
		job_focus = "status"
		return
	match act:
		"left":
			clip_pick = posmod(clip_pick - 1, ready.size())
			_sync_clip_preview(true)
			_blip()
		"right":
			clip_pick = posmod(clip_pick + 1, ready.size())
			_sync_clip_preview(true)
			_blip()
		"up", "down":
			clip_act = 1 if clip_act == 0 else 0
			_blip()
		"confirm", "start":
			if clip_act == 1:
				_begin_clip_edit()
			else:
				_request_redraw_clip()
		"back":
			job_focus = "status"
			_blip()


func _clip_edit_act(act: String) -> void:
	match act:
		"confirm", "start":
			_save_clip_prompt(false)
		"back":
			_hide_clip_edit()
			job_focus = "moves"
			note = ""
			_blip()


func _begin_clip_edit() -> void:
	var row := _selected_move()
	if row.is_empty():
		return
	clip_prompt = _move_prompt(row)
	job_focus = "clip_edit"
	if _clip_edit:
		_clip_edit.visible = true
		_layout_clip_edit()
		_clip_edit.text = clip_prompt
		_clip_edit.grab_focus()
	note = "This is the write-up the factory used for this move."


func _hide_clip_edit() -> void:
	if _clip_edit:
		if _clip_edit.has_focus():
			_clip_edit.release_focus()
		_clip_edit.visible = false


func _save_clip_prompt(and_redraw: bool) -> void:
	if job_focus != "clip_edit":
		return
	if _clip_edit:
		clip_prompt = _clip_edit.text.strip_edges()
	var row := _selected_move()
	if row.is_empty():
		return
	if clip_prompt.length() < 8:
		note = "Write at least a sentence for this move."
		return
	_hide_clip_edit()
	job_focus = "moves"
	if and_redraw:
		note = "Saving the prompt and redrawing this move."
		_post("/redraw-clip", {"clip": String(row.get("key", "")), "action": clip_prompt})
	else:
		note = "Saving the prompt for this move."
		_post("/clip-action", {"clip": String(row.get("key", "")), "action": clip_prompt})


func _request_redraw_clip() -> void:
	var row := _selected_move()
	if row.is_empty():
		return
	note = "Redrawing the %s." % _clip_label(String(row.get("key", "")))
	_post("/redraw-clip", {"clip": String(row.get("key", ""))})


func _clip_preview_rect() -> Rect2:
	return Rect2(1180, 268, 520, 268)


func _clip_list_rect() -> Rect2:
	return Rect2(1180, 716, 520, 100)


func _clip_chip_rects(ready: Array) -> Array:
	var out: Array = []
	var box := _clip_list_rect()
	var x := box.position.x
	var y := box.position.y + 22.0
	for row in ready:
		var label := _clip_label(String(row.get("key", "")))
		if label == "":
			label = String(row.get("name", "move"))
		var w := clampf(20.0 + label.length() * 9.5, 56.0, 160.0)
		if x + w > box.end.x:
			x = box.position.x
			y += 28.0
			if y + 24.0 > box.end.y:
				break
		out.append(Rect2(x, y, w, 24))
		x += w + 6.0
	return out


func _clip_btn_rects() -> Array:
	if job_focus == "clip_edit":
		return [
			{"id": 2, "r": Rect2(1180, 824, 248, 36), "label": "SAVE"},
			{"id": 3, "r": Rect2(1452, 824, 248, 36), "label": "SAVE + REDRAW"},
		]
	return [
		{"id": 0, "r": Rect2(1180, 824, 248, 36), "label": "REDRAW"},
		{"id": 1, "r": Rect2(1452, 824, 248, 36), "label": "EDIT PROMPT"},
	]


func _layout_clip_edit() -> void:
	if _clip_edit == null:
		return
	_clip_edit.position = Vector2(1188, 604)
	_clip_edit.size = Vector2(504, 136)


func _build_clip_edit() -> void:
	_clip_edit = TextEdit.new()
	_clip_edit.name = "ClipPromptEdit"
	_clip_edit.wrap_mode = TextEdit.LINE_WRAPPING_BOUNDARY
	_clip_edit.scroll_fit_content_height = false
	_clip_edit.placeholder_text = "How this move should look"
	_clip_edit.mouse_filter = Control.MOUSE_FILTER_STOP
	_clip_edit.visible = false
	_style_text_field(_clip_edit)
	_clip_edit.text_changed.connect(func() -> void:
		clip_prompt = _clip_edit.text
		note = ""
		queue_redraw()
	)
	_clip_edit.gui_input.connect(func(ev: InputEvent) -> void:
		if not ev is InputEventKey:
			return
		var key := ev as InputEventKey
		if not key.pressed or key.echo:
			return
		if key.keycode == KEY_ESCAPE:
			_clip_edit_act("back")
			_clip_edit.accept_event()
	)
	add_child(_clip_edit)
	_layout_clip_edit()


func _user_path(rel: String) -> String:
	var s := rel.strip_edges()
	if s.begins_with("user://"):
		return s
	return "user://" + s


func _pngs_in_clip_dir(id: String, key: String) -> Array:
	var out: Array = []
	var dir := DirAccess.open("user://forge/fighters/%s/v1/%s" % [id, key])
	if dir == null:
		return out
	var names: Array = []
	dir.list_dir_begin()
	var fn := dir.get_next()
	while fn != "":
		if not dir.current_is_dir() and fn.ends_with(".png"):
			names.append(fn)
		fn = dir.get_next()
	dir.list_dir_end()
	names.sort()
	for n in names:
		out.append("user://forge/fighters/%s/v1/%s/%s" % [id, key, n])
	return out


func _load_png(path: String) -> Image:
	var f := FileAccess.open(path, FileAccess.READ)
	if f:
		var buf := f.get_buffer(int(f.get_length()))
		f.close()
		var img := Image.new()
		if img.load_png_from_buffer(buf) == OK:
			return img
	return Image.load_from_file(ProjectSettings.globalize_path(path))


func _sync_clip_preview(force: bool = false) -> void:
	var row := _selected_move()
	var key := String(row.get("key", ""))
	var frames: Array = row.get("frames", []) if row.get("frames", []) is Array else []
	if frames.size() < 2 and job_id != "" and key != "":
		var extra := _pngs_in_clip_dir(job_id, key)
		if extra.size() > frames.size():
			frames = extra
	if frames.size() < 2 and job_id != "":
		var live_key := String(job.get("clip_key", ""))
		if live_key != "":
			var live := _pngs_in_clip_dir(job_id, live_key)
			if live.size() > frames.size():
				key = live_key
				frames = live
	if frames.is_empty():
		clip_tex = []
		clip_ticks = []
		clip_key_loaded = ""
		clip_frames_sig = ""
		return
	var sig := key + ":" + str(frames.size()) + ":" + (String(frames.back()) if not frames.is_empty() else "")
	if not force and sig == clip_frames_sig and key == clip_key_loaded:
		return
	clip_tex = []
	clip_ticks = []
	clip_cel = 0
	clip_wait = 0.0
	clip_key_loaded = key
	clip_frames_sig = sig
	var ticks: Array = row.get("ticks", []) if row.get("ticks", []) is Array else []
	for i in range(frames.size()):
		var path := _user_path(String(frames[i]))
		if not FileAccess.file_exists(path):
			continue
		var img := _load_png(path)
		if img == null:
			continue
		clip_tex.append(ImageTexture.create_from_image(img))
		clip_ticks.append(int(ticks[i]) if i < ticks.size() else 6)
	if clip_tex.is_empty() and preview != null:
		clip_tex.append(preview)
		clip_ticks.append(12)


func _advance_clip(delta: float) -> void:
	if clip_tex.size() <= 1:
		return
	clip_wait += delta
	var hold := 0.11
	if clip_cel >= 0 and clip_cel < clip_ticks.size():
		hold = clampf(float(clip_ticks[clip_cel]) / 48.0, 0.07, 0.22)
	if clip_wait < hold:
		return
	clip_wait = 0.0
	clip_cel = (clip_cel + 1) % clip_tex.size()


func _submit() -> void:
	_pull_form_text()
	if start_err != "":
		note = start_err
		return
	if name_text.strip_edges() == "":
		note = "Give the fighter a name."
		return
	if concept.strip_edges().length() < 10:
		note = "Describe them in at least a sentence."
		return
	if status.has("key_set") and not bool(status.get("key_set", true)) and ForgeAccess.key_state() != "set" and ForgeAccess.key_state() != "example":
		note = _key_line()
		return
	var body := {
		"display_name": name_text.strip_edges(),
		"concept": concept.strip_edges(),
		"palette": palette,
		"gameplay_template_id": "auto",
		"body_template_id": "approved_biped_standard",
	}
	if edit_job_id != "":
		job_id = edit_job_id
		page = "job"
		note = "Saving the write-up."
		_write_active(job_id)
		_post("/brief", body)
		if sfx:
			sfx.play("confirm", -4.0)
		return
	job_id = _slug(name_text) + "_" + str(Time.get_unix_time_from_system()).sha256_text().substr(0, 6)
	if not ForgeSlots.try_reserve(ForgeSession.admin, job_id):
		note = "No creation slots left."
		return
	body["job_id"] = job_id
	page = "job"
	note = "Sending the request."
	_write_active(job_id)
	_post("", body)
	if sfx:
		sfx.play("confirm", -4.0)


func _retry_job() -> void:
	if job_id == "":
		note = "No fighter selected."
		queue_redraw()
		return
	note = "Sending retry to the factory…"
	preview = null
	preview_rel = ""
	queue_redraw()
	_post("/restart", {})


func _post(suffix: String, body: Dictionary) -> void:
	want = "post"
	var path := "/api/character-jobs"
	if job_id != "" and suffix != "":
		path = "/api/character-jobs/%s%s" % [job_id, suffix]
	_user_request(HTTPClient.METHOD_POST, path, JSON.stringify(body))


func _poll_request(method: int, path: String, body: String = "") -> void:
	if poll_busy:
		return
	poll_busy = true
	var headers := PackedStringArray(["Content-Type: application/json"])
	http_poll.request("http://127.0.0.1:%d%s" % [ForgeAccess.PORT, path], headers, method, body)


func _user_request(method: int, path: String, body: String = "") -> void:
	if user_busy:
		note = "Still waiting on the forge — try again in a second."
		queue_redraw()
		return
	user_busy = true
	var headers := PackedStringArray(["Content-Type: application/json"])
	if path == "/api/character-jobs" and method == HTTPClient.METHOD_POST:
		headers.append("Idempotency-Key: " + job_id)
	http_user.request("http://127.0.0.1:%d%s" % [ForgeAccess.PORT, path], headers, method, body)


func _on_poll_http(result: int, code: int, _headers: PackedStringArray, body: PackedByteArray) -> void:
	poll_busy = false
	_handle_http(result, code, body)


func _on_user_http(result: int, code: int, _headers: PackedStringArray, body: PackedByteArray) -> void:
	user_busy = false
	_handle_http(result, code, body)


func _http_error_text(result: int, code: int, parsed: Variant) -> String:
	if parsed is Dictionary and String(parsed.get("error", "")) != "":
		return String(parsed["error"])
	match result:
		HTTPRequest.RESULT_CANT_CONNECT, HTTPRequest.RESULT_CONNECTION_ERROR:
			return "Cannot reach Forge on port %d. Run tools\\start_forge_local.bat and leave it open." % ForgeAccess.PORT
		HTTPRequest.RESULT_TIMEOUT:
			return "Timed out talking to Forge. It may still be working — check the status line, wait, then retry."
		HTTPRequest.RESULT_NO_RESPONSE:
			return "Forge closed the connection. Restart tools\\start_forge_local.bat."
	if code >= 400:
		return "Forge returned error %d." % code
	return "The forge did not answer (network result %d)." % result


func _handle_http(result: int, code: int, body: PackedByteArray) -> void:
	var parsed = JSON.parse_string(body.get_string_from_utf8())
	if result != HTTPRequest.RESULT_SUCCESS or code >= 400 or not parsed is Dictionary:
		if want == "cancel" or want == "cancel_all":
			page = "jobs"
			job = {}
			job_id = ""
			preview = null
			preview_rel = ""
			note = "Stopped. Drawing is off."
			jobs = _jobs_from_disk()
			_land_on_jobs()
			queue_redraw()
			return
		if want == "list":
			jobs = _jobs_from_disk()
			_land_on_jobs()
			if note == "" or note.begins_with("Looking for"):
				note = ""
		else:
			var err := _http_error_text(result, code, parsed)
			if want != "status":
				note = err
		if want == "get" and String(job.get("concept", "")).strip_edges() == "" and job_id != "":
			job = _merge_job_fields(job, _job_from_disk_id(job_id))
		if want == "post" and page == "job" and job.is_empty():
			ForgeSlots.release(job_id)
			_write_active("")
			page = "form"
			_sync_form_controls()
		queue_redraw()
		return
	if want == "status":
		status = parsed
		queue_redraw()
		return
	if want == "list":
		var remote: Array = parsed.get("jobs", []) if parsed.get("jobs", []) is Array else []
		jobs = _merge_job_lists(remote, _jobs_from_disk())
		if page == "job" and job_id != "":
			for row in jobs:
				if row is Dictionary and String(row.get("id", "")) == job_id:
					job = _merge_job_fields(job, row)
					_sync_job_note_from_server()
					break
		else:
			_land_on_jobs()
		queue_redraw()
		return
	if want == "drop":
		page = "jobs"
		job = {}
		job_id = ""
		preview = null
		preview_rel = ""
		note = "Removed."
		jobs = _jobs_from_disk()
		_request_list()
		queue_redraw()
		return
	if want == "cancel" or want == "cancel_all":
		page = "jobs"
		job = {}
		job_id = ""
		preview = null
		preview_rel = ""
		note = "Stopped. Drawing is off. Fighters stay in YOUR FIGHTERS — open one and press ENTER only if you want to start gens again."
		jobs = _jobs_from_disk()
		_request_list()
		queue_redraw()
		return
	if want == "get":
		job = _merge_job_fields(job, parsed)
		_remember_job(job)
		_sync_job_note_from_server()
		want = ""
		_load_preview()
		queue_redraw()
		return
	job = _merge_job_fields(job, parsed)
	_remember_job(job)
	_sync_job_note_from_server()
	if want == "post":
		edit_job_id = ""
		var msg := _plain_note(String(job.get("message", "")))
		if String(job.get("state", "")) == "failed":
			note = msg
		elif note.begins_with("Sending retry") or note.begins_with("Saving the write-up"):
			note = "Saved. " + msg
		else:
			note = msg
		want = ""
	_load_preview()
	queue_redraw()


func _sync_job_note_from_server() -> void:
	if page != "job" or job_id == "":
		return
	var st := String(job.get("state", ""))
	if st == "failed" or st == "cancelled":
		return
	var msg := String(job.get("message", "")).strip_edges()
	if msg != "":
		note = _plain_note(msg)


func _plain_note(raw: String) -> String:
	var low := raw.to_lower()
	if low.contains("credit_balance_exhausted") or low.contains("insufficient_quota") or low.contains("no credits remaining"):
		if String(status.get("image_backend", "")) != "local_http":
			return (
				"Forge is still using OpenAI for images (credits used up). "
				+ "Close the old Forge window, run tools\\start_forge_local.bat "
				+ "(Forge 8766 + local SD 8767), then create or resume a fighter. "
				+ "FORGE RESOURCES should say IMAGES · Your PC (local SD)."
			)
		if String(status.get("image_backend", "")) == "local_http":
			return "Stopped (often OpenAI text credits). Images are local — press ENTER or RIGHT to retry. Restart Forge if you changed config."
		return "OpenAI text credits are used up (move planning / review). Add a little billing, or retry after enabling local Forge."
	if low.contains("design rejected") or low.contains("multiple poses") or low.contains("pose sheet"):
		return "That preview was rejected (multi-pose or messy cutout). The factory is redrawing automatically. LEFT redraws on the approval screen."
	if raw.begins_with("cel ") or low.contains("anatomy") or low.contains("identity:") or low.contains("hard_ok"):
		return "Fixing this move, then moving on."
	if low.contains("content_policy") or low.contains("content policy") or low.contains("contentfilter") or low.contains("docs.fal.ai/errors"):
		return "fal refused that write-up (content filter). Edit the concept, drop self-harm / 'end it' lines, then press ENTER."
	if low.contains("crouch is not shorter") or low.contains("crouch anchor"):
		return "Crouch was blocked because quills/tails counted as height. Close the Forge window, run tools\\start_forge_local.bat, then press ENTER to retry — it will keep going."
	if low.contains("could not pass qa") or low.contains("could not keep"):
		return "That move was drawn, then thrown away by a too-strict check. Close the Forge window, run tools\\start_forge_local.bat, press ENTER — billed cels are kept and playable."
	if low.contains("error code: 429"):
		return "OpenAI rate or quota limit. Wait a minute or add credits, then resume from your fighters list."
	if low.contains("queued") and low.contains("factory will start"):
		return "Waiting for the factory worker — should move to Drawing in a few seconds. If this stays more than 2 minutes, restart tools\\start_forge_local.bat."
	if low.contains("timed out") or low.contains("stopped answering"):
		return (
			"Local SD (port 8767) did not finish a picture in time. "
			+ "Close the Forge window, run tools\\start_forge_local.bat again, then open this fighter and press ENTER. "
			+ "Only run one fighter at a time while the GPU is drawing."
		)
	return raw


func _load_preview() -> void:
	var st := String(job.get("state", ""))
	var rel := String(job.get("preview_rel", "")).strip_edges()
	if rel == "" or st == "designing" or st == "queued":
		if preview != null or preview_rel != "":
			preview = null
			preview_rel = ""
		return
	var token := rel + ":" + String(job.get("identity_sha256", ""))
	if token == preview_rel and preview != null:
		return
	var path := ProjectSettings.globalize_path("user://" + rel)
	var img: Image = null
	var f := FileAccess.open(path, FileAccess.READ)
	if f:
		var buf := f.get_buffer(int(f.get_length()))
		f.close()
		img = Image.new()
		if img.load_png_from_buffer(buf) != OK:
			img = null
	if img == null:
		img = Image.load_from_file(path)
	if img == null:
		return
	preview = ImageTexture.create_from_image(img)
	preview_rel = token


func _job_state_cancellable(state: String) -> bool:
	match state:
		"queued", "designing", "generating_clips", "repairing", "locking_references", "needs_review", "reviewing_clips", "assembling", "validating_import":
			return true
		_:
			return false


func _clear_active_if(id: String) -> void:
	if id == "":
		return
	var active: Dictionary = ForgeSlots._read("user://forge_active.json")
	if String(active.get("id", "")) == id:
		_write_active("")


func _patch_job_cancelled(id: String, message: String) -> void:
	if id == "":
		return
	var path := "user://forge/jobs/%s/job.json" % id
	var f := FileAccess.open(path, FileAccess.READ)
	if f == null:
		return
	var data = JSON.parse_string(f.get_as_text())
	f.close()
	if not data is Dictionary:
		return
	data["state"] = "cancelled"
	data["running"] = false
	data["draw_started"] = 0
	data["message"] = message
	var w := FileAccess.open(path, FileAccess.WRITE)
	if w:
		w.store_string(JSON.stringify(data))


func _cancel_job(id: String) -> void:
	if id == "":
		return
	_patch_job_cancelled(id, "Cancelled. No more pictures will be drawn for this fighter.")
	want = "cancel"
	ForgeSlots.release(id)
	_clear_active_if(id)
	_user_request(HTTPClient.METHOD_POST, "/api/character-jobs/%s/cancel" % id, "{}")


func _cancel_all_jobs() -> void:
	ForgeAccess.stop_gens()
	var disk := _jobs_from_disk()
	for row in disk:
		if not row is Dictionary:
			continue
		var st := String(row.get("state", ""))
		if st == "ready" or st == "failed" or st == "cancelled":
			continue
		_patch_job_cancelled(String(row.get("id", "")), "Cancelled. Every gen was stopped.")
	for row in jobs:
		if row is Dictionary:
			var st2 := String(row.get("state", ""))
			if st2 != "ready" and st2 != "failed":
				row["state"] = "cancelled"
				row["running"] = false
	if page == "job":
		page = "jobs"
		job = {}
		job_id = ""
		preview = null
		preview_rel = ""
	note = "Stopped every gen. Drawing is off. Nothing will resume on its own."
	jobs = _jobs_from_disk()
	want = "cancel_all"
	if user_busy:
		queue_redraw()
		return
	_user_request(HTTPClient.METHOD_POST, "/api/character-jobs/cancel-all", "{}")


func _drop_job(id: String) -> void:
	if id == "":
		return
	want = "drop"
	ForgeSlots.release(id)
	_clear_active_if(id)
	_user_request(HTTPClient.METHOD_POST, "/api/character-jobs/%s/delete" % id, "{}")


func _request_list() -> void:
	want = "list"
	_poll_request(HTTPClient.METHOD_GET, "/api/character-jobs")


func _land_on_jobs() -> void:
	if page == "jobs":
		var n := _list_len()
		if job_pick >= n:
			job_pick = 0
		return
	if page != "boot":
		return
	if jobs.is_empty():
		page = "form"
		if start_err == "":
			note = ""
		_sync_form_controls()
		call_deferred("_focus_field", 0)
		return
	page = "jobs"
	job_pick = 1
	note = ""


func _write_active(id: String) -> void:
	if id == "":
		DirAccess.remove_absolute(ProjectSettings.globalize_path("user://forge_active.json"))
		return
	ForgeSlots._write("user://forge_active.json", {"id": id})


func _process(delta: float) -> void:
	t += delta
	if page == "job":
		_sync_clip_preview(false)
		_advance_clip(delta)
	if _form_layer != null and _form_layer.visible != (page == "form"):
		_sync_form_controls()
	if _clip_edit != null and _clip_edit.visible != (job_focus == "clip_edit"):
		if job_focus != "clip_edit":
			_hide_clip_edit()
	poll += delta
	if poll < 0.85 or poll_busy:
		queue_redraw()
		return
	poll = 0.0
	poll_n += 1
	if poll_n % 2 == 1:
		want = "status"
		_poll_request(HTTPClient.METHOD_GET, "/api/status")
	elif page == "boot" or page == "jobs":
		_request_list()
	elif job_id != "" and not user_busy:
		if poll_n % 3 == 0:
			want = "list"
			_poll_request(HTTPClient.METHOD_GET, "/api/character-jobs")
		else:
			want = "get"
			_poll_request(HTTPClient.METHOD_GET, "/api/character-jobs/" + job_id)
	queue_redraw()


func _input(ev: InputEvent) -> void:
	if page == "commission":
		return
	if page == "molds":
		var mold_at := _take_click(ev)
		if mold_at.x >= 0.0:
			_click_molds(mold_at)
			get_viewport().set_input_as_handled()
		return
	if ev is InputEventKey and (ev as InputEventKey).pressed and not (ev as InputEventKey).echo:
		var key := ev as InputEventKey
		if page != "boot" and page != "form" and (key.keycode == KEY_TAB or key.physical_keycode == KEY_TAB):
			_cancel_all_jobs()
			queue_redraw()
			get_viewport().set_input_as_handled()
			return
	if page == "job" and ev is InputEventMouseButton:
		var wheel := ev as InputEventMouseButton
		if wheel.pressed and (wheel.button_index == MOUSE_BUTTON_WHEEL_UP or wheel.button_index == MOUSE_BUTTON_WHEEL_DOWN):
			var dir := 1 if wheel.button_index == MOUSE_BUTTON_WHEEL_DOWN else -1
			var local := get_global_transform_with_canvas().affine_inverse() * wheel.position
			if _clip_preview_rect().has_point(local) or _clip_list_rect().has_point(local):
				var ready := _ready_moves()
				if not ready.is_empty():
					job_focus = "moves"
					clip_pick = posmod(clip_pick + dir, ready.size())
					_sync_clip_preview(true)
			else:
				plan_scroll = maxi(0, plan_scroll + (3 if dir > 0 else -3))
			queue_redraw()
			get_viewport().set_input_as_handled()
			return
	var pos := _take_click(ev)
	if pos.x >= 0.0:
		if page == "form":
			var hit := _field_at(pos)
			if hit == 0 or hit == 1:
				cursor = hit
				queue_redraw()
				return
			_click_form(pos)
			get_viewport().set_input_as_handled()
			return
		if page == "jobs":
			_click_jobs(pos)
			get_viewport().set_input_as_handled()
			return
		if page == "job":
			_click_job(pos)
			get_viewport().set_input_as_handled()
			return
	if page == "form" and _text_field_focused():
		if ev is InputEventKey and (ev as InputEventKey).pressed and not (ev as InputEventKey).echo:
			var key := ev as InputEventKey
			if key.keycode == KEY_ESCAPE or key.physical_keycode == KEY_ESCAPE:
				_name_edit.release_focus()
				_concept_edit.release_focus()
				queue_redraw()
				get_viewport().set_input_as_handled()
				return
		return
	if page == "form" and _form_key(ev):
		get_viewport().set_input_as_handled()


func _take_click(ev: InputEvent) -> Vector2:
	var ok := false
	if ev is InputEventMouseButton:
		var mb := ev as InputEventMouseButton
		ok = mb.pressed and mb.button_index == MOUSE_BUTTON_LEFT
	elif ev is InputEventScreenTouch:
		ok = (ev as InputEventScreenTouch).pressed
	if not ok:
		return Vector2(-1, -1)
	var now := Time.get_ticks_msec()
	if now - _click_at < 50:
		return Vector2(-1, -1)
	_click_at = now
	var click_global := Vector2.ZERO
	if ev is InputEventMouseButton:
		click_global = (ev as InputEventMouseButton).global_position
	elif ev is InputEventScreenTouch:
		click_global = (ev as InputEventScreenTouch).position
	return get_global_transform_with_canvas().affine_inverse() * click_global


func _click_form(pos: Vector2) -> void:
	var hit := _field_at(pos)
	if hit < 0:
		return
	cursor = hit
	_blip()
	if hit == FIELDS - 1:
		_advance()
	else:
		_focus_field(hit)
	queue_redraw()


func _jobs_scroll() -> int:
	var n := _list_len()
	if n <= JOB_VIEW:
		return 0
	return clampi(job_pick - JOB_VIEW + 1, 0, n - JOB_VIEW)


func _click_jobs(pos: Vector2) -> void:
	var n := _list_len()
	var scroll := _jobs_scroll()
	for vis in range(JOB_VIEW):
		var i := scroll + vis
		if i >= n:
			break
		if Rect2(160, JOB_TOP + vis * JOB_ROW_H, 1600, 76).has_point(pos):
			job_pick = i
			_jobs_act("confirm")
			queue_redraw()
			return


func _click_job(pos: Vector2) -> void:
	if Rect2(260, 296, 880, 176).has_point(pos) and job_focus != "clip_edit":
		_edit_current_job()
		return
	for btn in _clip_btn_rects():
		if (btn["r"] as Rect2).has_point(pos) and not _ready_moves().is_empty():
			var bid := int(btn["id"])
			if bid == 2:
				_save_clip_prompt(false)
			elif bid == 3:
				_save_clip_prompt(true)
			elif bid == 1:
				job_focus = "moves"
				clip_act = 1
				_begin_clip_edit()
			else:
				job_focus = "moves"
				clip_act = 0
				_request_redraw_clip()
			queue_redraw()
			return
	var ready := _ready_moves()
	if not ready.is_empty():
		var chips := _clip_chip_rects(ready)
		for i in range(chips.size()):
			if (chips[i] as Rect2).has_point(pos):
				job_focus = "moves"
				clip_pick = i
				_sync_clip_preview(true)
				_blip()
				queue_redraw()
				return
		if _clip_preview_rect().has_point(pos):
			job_focus = "moves"
			_blip()
			queue_redraw()
			return
	for chip in _other_chip_rects():
		if chip["r"].has_point(pos):
			var row: Dictionary = chip["row"]
			for i in range(jobs.size()):
				if String(jobs[i].get("id", "")) == String(row.get("id", "")):
					_open_listed(i)
					queue_redraw()
					return


func _form_key(ev: InputEvent) -> bool:
	if _text_field_focused():
		return false
	if not ev is InputEventKey:
		return false
	var key := ev as InputEventKey
	if not key.pressed or key.echo:
		return false
	if key.keycode == KEY_ENTER or key.keycode == KEY_KP_ENTER or key.physical_keycode == KEY_ENTER or key.physical_keycode == KEY_KP_ENTER:
		_advance()
		queue_redraw()
		return true
	if cursor > 1:
		return false
	return false


func _molds_act(act: String) -> void:
	match act:
		"left", "up":
			mold_pick = posmod(mold_pick - 1, 3)
			_blip()
		"right", "down":
			mold_pick = posmod(mold_pick + 1, 3)
			_blip()
		"confirm", "start":
			_open_mold()
		"back":
			closed.emit()


func _click_molds(pos: Vector2) -> void:
	if MOLD_FACTORY.has_point(pos):
		mold_pick = 0
		_open_mold()
	elif MOLD_COMMISSION.has_point(pos):
		mold_pick = 1
		_open_mold()
	elif MOLD_DROP.has_point(pos):
		mold_pick = 2
		_open_mold()


func _open_mold() -> void:
	if mold_pick == 0:
		page = "jobs"
		note = ""
		_request_list()
		_blip()
		queue_redraw()
		return
	if commission == null:
		commission = ForgeCommissionScript.new()
		commission.name = "Commission"
		commission.sfx = sfx
		add_child(commission)
		commission.back_to_molds.connect(_close_commission)
	page = "commission"
	if mold_pick == 2:
		commission.begin_drop(_style_rows())
	else:
		commission.begin(_style_rows())
	_blip()
	queue_redraw()


func _close_commission() -> void:
	page = "molds"
	if commission != null:
		commission.hide_mold()
	note = ""
	queue_redraw()


func _style_rows() -> Array:
	var out: Array = []
	for row in templates:
		if not row is Dictionary:
			continue
		var id := String(row.get("id", ""))
		if id == "commodious_spells" or id == "ill_mask":
			continue
		out.append(row)
	return out


func _draw_molds(F: Font, B: Font) -> void:
	UiKit.text(self, B, Vector2(960, 176), "Which mold are you on?", 22, Color(1, 1, 1, 0.62), 1, 2)
	var cards := [
		[MOLD_FACTORY, "FACTORY", "The forge draws the fighter.",
			"Jobs, design approval, and the clip queue stay on this mold. It keeps running until you retire it."],
		[MOLD_COMMISSION, "COMMISSION", "Another model draws. You bring the zip back.",
			"Answer who they are. Forge writes an order that names every move. Upload the zip or the PNGs, watch each move, then add the ones you keep."],
		[MOLD_DROP, "UPLOAD", "Pictures you already have.",
			"Skip the name and the write-up. Drop the zip, the folder, or the PNGs. Name the fighter after the moves are on screen."],
	]
	for i in range(cards.size()):
		var card := cards[i][0] as Rect2
		var on := mold_pick == i
		UiKit.glass(self, UiKit.cut_plate(card, 14), Color(0.05, 0.05, 0.09), 0.94 if on else 0.72,
			UiKit.GOLD if on else Color(1, 1, 1, 0.14), 2.2 if on else 1.0)
		UiKit.text(self, B, Vector2(card.position.x + 28, card.position.y + 64), String(cards[i][1]), 36, Color(1, 1, 1), 0, 3)
		_draw_wrapped_block(B, card.position.x + 28, card.position.y + 88, card.size.x - 56, String(cards[i][2]), false, 3, false)
		_draw_wrapped_block(B, card.position.x + 28, card.position.y + 168, card.size.x - 56, String(cards[i][3]), false, 8, false)
	if start_err != "":
		UiKit.text(self, B, Vector2(960, 980), start_err, 18, Color(1.0, 0.55, 0.45), 1, 3)
	UiKit.text(self, B, Vector2(960, 1040), "LEFT / RIGHT  choose     ENTER  this mold     BACK  menu", 18, Color(1, 1, 1, 0.45), 1, 3)


func _draw() -> void:
	if page == "commission":
		return
	var F := UiKit.display()
	var B := UiKit.body()
	if page != "molds":
		_draw_resource_hud(B)
	UiKit.gold_text(self, F, Vector2(960, 120), "CREATE FIGHTER", 64, 1, 0.8)
	if page == "molds":
		_draw_molds(F, B)
		return
	UiKit.text(self, B, Vector2(960, 168), _slot_line(), 18, Color(1, 1, 1, 0.55), 1, 3)
	if page == "form":
		_draw_form(F, B)
	elif page == "jobs":
		_draw_jobs(B)
	elif page == "job":
		_draw_job(F, B)
	elif note != "":
		_draw_wrapped(B, Rect2(160, 860, 1600, 140), note, false)
	if page == "boot":
		UiKit.text(self, B, Vector2(960, 1040), "A  continue     B  menu", 18, Color(1, 1, 1, 0.45), 1, 3)


func _draw_jobs(B: Font) -> void:
	UiKit.text(self, B, Vector2(180, 220), "YOUR FIGHTERS    %d" % jobs.size(), 22, Color(1, 1, 1, 0.55), 0, 3)
	var n := _list_len()
	var scroll := _jobs_scroll()
	for vis in range(JOB_VIEW):
		var i := scroll + vis
		if i >= n:
			break
		var on := i == job_pick
		var r := Rect2(160, JOB_TOP + vis * JOB_ROW_H, 1600, 76)
		var stop_row := i == _stop_row()
		UiKit.glass(self, UiKit.cut_plate(r, 12.0), Color(0.05, 0.05, 0.09), 0.94 if on else 0.7,
			Color(1.0, 0.38, 0.32) if stop_row and on else (UiKit.GOLD if on else Color(1, 1, 1, 0.12)),
			2.0 if on else 1.0)
		if i == 0:
			UiKit.text(self, B, Vector2(188, r.position.y + 46), "NEW FIGHTER", 26, Color(1, 1, 1) if on else Color(1, 1, 1, 0.6), 0, 3)
			continue
		if stop_row:
			UiKit.text(self, B, Vector2(188, r.position.y + 32), "STOP ALL GENS", 26, Color(1.0, 0.45, 0.38) if on else Color(1.0, 0.4, 0.35, 0.8), 0, 3)
			UiKit.text(self, B, Vector2(188, r.position.y + 58), "Cancel every fighter and kill leftover draws. No more billing.", 16, Color(1.0, 0.7, 0.62, 0.85), 0, 2)
			continue
		var row: Dictionary = jobs[i - 1]
		var fname := String(row.get("display_name", "Fighter"))
		var st := _state_label(String(row.get("state", "")))
		var clip := _clip_label(String(row.get("clip_key", "")))
		var line := "%s    %d / %d" % [fname, int(row.get("clip_done", 0)), int(row.get("clip_total", 0))]
		if clip != "":
			line += "    " + clip
		if String(row.get("play_class", "")) != "":
			st = String(row.get("play_class", "")).to_upper() + "    " + st
		UiKit.text(self, B, Vector2(188, r.position.y + 32), line, 24, Color(1, 1, 1) if on else Color(1, 1, 1, 0.75), 0, 3)
		var failed := String(row.get("state", "")) == "failed" or String(row.get("state", "")) == "cancelled"
		var sub := String(row.get("status_detail", "")).strip_edges()
		if sub == "":
			sub = st
		var c := _concept_of(row)
		if sub == st and c != "" and not failed:
			sub = c.substr(0, mini(c.length(), 86)) + ("…" if c.length() > 86 else "")
		sub = sub.substr(0, mini(sub.length(), 88)) + ("…" if sub.length() > 88 else "")
		UiKit.text(self, B, Vector2(188, r.position.y + 58), sub, 16, Color(1.0, 0.55, 0.45) if failed else Color(1.0, 0.86, 0.5), 0, 2)
	UiKit.text(self, B, Vector2(960, 1040),
		"ENTER  open or start     LEFT  cancel this one     TAB or SELECT  stop all gens     BACK  molds",
		18, Color(1, 1, 1, 0.45), 1, 3)


func _state_title(st: String) -> String:
	match st:
		"queued":
			return "QUEUED"
		"needs_review":
			return "NEEDS YOU"
		"generating_clips", "designing":
			return "DRAWING"
		"repairing":
			return "REDRAWING"
		"awaiting_design_approval":
			return "APPROVE THE DESIGN"
		"locking_references":
			return "LOCKING THE BODY"
		"ready":
			return "DONE"
		"failed":
			return "FAILED"
		"cancelled":
			return "STOPPED"
		_:
			return st.replace("_", " ").to_upper()


func _state_label(st: String) -> String:
	match st:
		"queued":
			return "Queued — waiting for the factory (see status line below)."
		"needs_review":
			return "The factory is fixing this move itself."
		"generating_clips":
			return "Drawing"
		"designing":
			return "Drawing the design"
		"awaiting_design_approval":
			return "Waiting for you to approve the design"
		"locking_references":
			return "Locking the body"
		"repairing":
			return "Redrawing this clip"
		"ready":
			return "Ready. He is on the select screen."
		"failed":
			return "Stopped before it finished."
		"cancelled":
			return "Stopped. Open to check, update, or retry."
		_:
			return st.replace("_", " ")


func _clip_label(key: String) -> String:
	match key:
		"light_quick": return "Jab"
		"light_b": return "Cross"
		"light_c": return "Hook"
		"heavy_b": return "Kick"
		"heavy_normal": return "Heavy"
		"low_sweep": return "Sweep"
		"uppercut": return "Uppercut"
		"idle": return "Idle"
		"crouch": return "Crouch"
		"walk_forward": return "Walk"
		"walk_backward": return "Walk back"
		"jump": return "Jump"
		"throw": return "Throw"
		"stand_block": return "Stand block"
		"crouch_block": return "Crouch block"
		"knockout": return "Knockout"
		"air_hit_light": return "Air hit"
		"air_hit_heavy": return "Air launch"
		"air_tumble": return "Air tumble"
		_:
			return key.replace("_", " ")


func _slot_line() -> String:
	if ForgeSession.admin:
		return "ADMIN    NO SLOT CAP"
	return "SLOTS LEFT    %d" % ForgeSlots.remaining(false)


func _draw_form(_F: Font, B: Font) -> void:
	var layout := _form_layout()
	var rects: Array = layout["rects"]
	var name_r: Rect2 = rects[0]
	var concept_r: Rect2 = rects[1]
	var color_r: Rect2 = rects[2]
	var create_r: Rect2 = rects[3]
	var stats_y: float = layout["stats_y"]
	_field(B, name_r, 0, "NAME", "")
	_field(B, concept_r, 1, "CONCEPT", "")
	UiKit.text(self, B, Vector2(concept_r.end.x - 28.0, concept_r.position.y + 26.0),
		"%d / %d" % [concept.length(), CONCEPT_MAX], 16, Color(1, 1, 1, 0.45), 2, 2)
	_field(B, color_r, 2, "COLOR HINTS  (OPTIONAL)", "")
	var sw_y := color_r.position.y + 54.0
	var sx := color_r.position.x + 172.0
	for i in range(palette.size()):
		var col := Color.html(String(palette[i]))
		draw_rect(Rect2(sx + i * 54.0, sw_y, 40, 36), col)
	UiKit.text(self, B, Vector2(color_r.position.x + 28.0, sw_y + 52.0),
		"Soft mood colors for the first sketch. Your concept can name any colors — these do not lock the outfit.",
		16, Color(1, 1, 1, 0.42), 0, 0)
	UiKit.text(self, B, Vector2(color_r.position.x + 28.0, stats_y), "FIGHTING STYLE AND STATS", 16, Color(1, 1, 1, 0.45), 0, 2)
	UiKit.text(self, B, Vector2(color_r.position.x + 28.0, stats_y + 30.0),
		"Worked out for you from the description. You see them once the fighter starts.", 22, Color(1, 1, 1, 0.8), 0, 2)
	UiKit.text(self, B, Vector2(color_r.position.x + 28.0, stats_y + 58.0),
		"Two fighters of the same style still get different numbers.", 18, Color(1, 1, 1, 0.45), 0, 2)
	_field(B, create_r, 3, "UPDATE" if edit_job_id != "" else "CREATE",
		"Save this write-up back onto the fighter" if edit_job_id != "" else "Start when the name and concept are filled")
	if note != "":
		UiKit.text(self, B, Vector2(960, layout["note_y"]), note, 18, Color(1.0, 0.72, 0.4), 1, 3)
	UiKit.text(self, B, Vector2(960, layout["key_y"]), _key_line(), 18,
		Color(1, 0.9, 0.55) if ForgeAccess.key_state() != "set" and ForgeAccess.key_state() != "example" else Color(0.7, 0.95, 0.7), 1, 3)
	UiKit.text(self, B, Vector2(960, layout["foot_y"]),
		"Click name or concept to type. ENTER on name jumps to concept. BACK keeps this fighter on the list." if edit_job_id != ""
		else "Click name or concept to type. Copy and paste work like normal. ENTER on name jumps to concept. UP / DOWN moves between rows.",
		18, Color(1, 1, 1, 0.45), 1, 3)


func _field(B: Font, r: Rect2, index: int, label: String, value: String) -> void:
	var on := cursor == index
	UiKit.glass(self, UiKit.cut_plate(r, 12.0), Color(0.05, 0.05, 0.09), 0.94 if on else 0.72,
		UiKit.GOLD if on else Color(1, 1, 1, 0.12), 2.0 if on else 1.0)
	UiKit.text(self, B, Vector2(r.position.x + 28, r.position.y + 28), label, 16, UiKit.GOLD if on else Color(1, 1, 1, 0.45), 0, 2)
	if value != "":
		UiKit.text(self, B, Vector2(r.position.x + 28, r.position.y + 52), value, 22, Color(1, 1, 1), 0, 2)


func _wrap_text_lines(B: Font, text: String, max_w: float, size: int = JOB_WRAP_SIZE) -> Array:
	var lines: Array = []
	for para in text.split("\n"):
		var words := para.split(" ")
		var line := ""
		for w in words:
			var trial := w if line == "" else line + " " + w
			if B.get_string_size(trial, HORIZONTAL_ALIGNMENT_LEFT, -1, size).x > max_w and line != "":
				lines.append(line)
				line = w
			else:
				line = trial
		if line != "" or words.is_empty():
			lines.append(line)
	return lines


func _draw_wrapped_block(B: Font, x: float, y: float, max_w: float, text: String, faded: bool,
		max_lines: int = 99, tail: bool = false) -> float:
	if text.strip_edges() == "":
		return 0.0
	var lines: Array = _wrap_text_lines(B, text, max_w)
	if lines.is_empty():
		return 0.0
	var show := mini(max_lines, lines.size())
	var start := maxi(0, lines.size() - show) if tail else 0
	var col := Color(1, 1, 1, 0.35) if faded else Color(1, 1, 1)
	for i in range(show):
		UiKit.text(self, B, Vector2(x, y + 22.0 + i * JOB_WRAP_LINE), String(lines[start + i]), JOB_WRAP_SIZE, col, 0, 2)
	return 22.0 + show * JOB_WRAP_LINE


func _draw_wrapped(B: Font, box: Rect2, text: String, faded: bool, show := 7, from_start := false) -> void:
	_draw_wrapped_block(B, box.position.x, box.position.y, box.size.x, text, faded, show, not from_start)


func _draw_resource_hud(B: Font) -> void:
	if status.is_empty():
		return
	var panel := Rect2(1920.0 - 372.0, 108.0, 340.0, 268.0)
	UiKit.glass(self, UiKit.cut_plate(panel, 12.0), Color(0.04, 0.05, 0.09), 0.88, UiKit.alpha(UiKit.GOLD, 0.45), 1.4)
	var backend := String(status.get("image_backend", "openai_cloud"))
	var img_label := "IMAGES  OpenAI cloud  (start start_forge_local.bat)"
	var img_col := Color(1.0, 0.55, 0.45, 0.95) if backend != "local_http" else Color(1, 1, 1, 0.85)
	if backend == "local_http":
		var sd: Variant = status.get("local_sd")
		if sd is Dictionary and not bool(sd.get("ok", false)):
			img_label = "IMAGES  Local SD OFF — run start_forge_local.bat"
			img_col = Color(1.0, 0.45, 0.4, 0.95)
		elif sd is Dictionary and not bool(sd.get("ready", false)):
			img_label = "IMAGES  Local SD loading model…"
			img_col = Color(1.0, 0.86, 0.5, 0.95)
		else:
			var dev := String(sd.get("device", "")).to_lower() if sd is Dictionary else ""
			if dev == "cpu":
				img_label = "IMAGES  Local SD on CPU (very slow)"
				img_col = Color(1.0, 0.75, 0.35, 0.95)
			elif bool(sd.get("busy", false)):
				img_label = "IMAGES  GPU drawing…"
				img_col = Color(1.0, 0.86, 0.5, 0.95)
			else:
				img_label = "IMAGES  Your PC (local SD · %s)" % (dev if dev != "" else "gpu")
				img_col = Color(0.55, 0.95, 0.7, 0.95)
	UiKit.text(self, B, Vector2(panel.position.x + 18.0, panel.position.y + 28.0), "FORGE RESOURCES", 14, UiKit.GOLD_HI, 0, 2)
	UiKit.text(self, B, Vector2(panel.position.x + 18.0, panel.position.y + 52.0), img_label, 15, img_col, 0, 2)
	if bool(status.get("director_offline", false)):
		UiKit.text(self, B, Vector2(panel.position.x + 18.0, panel.position.y + 74.0),
			"TEXT  Offline (built-in plans)", 13, Color(0.55, 0.95, 0.7, 0.85), 0, 2)
	else:
		var director := String(status.get("director_model", ""))
		if director != "":
			UiKit.text(self, B, Vector2(panel.position.x + 18.0, panel.position.y + 74.0),
				"TEXT  OpenAI  " + director, 13, Color(1, 1, 1, 0.5), 0, 2)
	var res: Dictionary = status.get("resources", {}) if status.get("resources", {}) is Dictionary else {}
	var cpu := clampf(float(res.get("cpu_percent", 0.0)), 0.0, 100.0)
	var ram: Dictionary = res.get("ram", {}) if res.get("ram", {}) is Dictionary else {}
	var ram_pct := clampf(float(ram.get("percent", 0.0)), 0.0, 100.0)
	_draw_meter(panel.position.x + 18.0, panel.position.y + 98.0, panel.size.x - 36.0, "CPU", cpu, Color(0.45, 0.75, 1.0))
	_draw_meter(panel.position.x + 18.0, panel.position.y + 132.0, panel.size.x - 36.0, "RAM", ram_pct, Color(0.55, 0.9, 0.65))
	var gpu: Variant = res.get("gpu")
	if gpu is Dictionary:
		var g: Dictionary = gpu
		var vram := 0.0
		if int(g.get("mem_total_mb", 0)) > 0:
			vram = 100.0 * float(g.get("mem_used_mb", 0)) / float(g.get("mem_total_mb", 1))
		_draw_meter(panel.position.x + 18.0, panel.position.y + 166.0, panel.size.x - 36.0, "GPU VRAM", clampf(vram, 0.0, 100.0), Color(1.0, 0.72, 0.35))
		UiKit.text(self, B, Vector2(panel.position.x + 18.0, panel.position.y + 202.0),
			String(g.get("name", "GPU")) + "  " + str(int(g.get("util_percent", 0))) + "% util", 12, Color(1, 1, 1, 0.45), 0, 2)
	var fq: Variant = status.get("factory_queue")
	if fq is Array and fq.size() > 0:
		var line := "QUEUE  %d waiting" % fq.size()
		var aj0: Dictionary = fq[0]
		if bool(aj0.get("running", false)):
			line += "  ·  NOW  " + String(aj0.get("display_name", ""))
		UiKit.text(self, B, Vector2(panel.position.x + 18.0, panel.end.y - 36.0), line, 11, Color(1.0, 0.86, 0.5, 0.9), 0, 2)
	var active: Variant = status.get("active_job")
	if active is Dictionary and String(active.get("id", "")) != "":
		var aj: Dictionary = active
		var tail := String(aj.get("clip_key", ""))
		if tail != "":
			tail = "  ·  " + tail
		UiKit.text(self, B, Vector2(panel.position.x + 18.0, panel.end.y - 18.0),
			String(aj.get("state", "")).to_upper() + tail,
			11, Color(1.0, 0.86, 0.5, 0.9), 0, 2)


func _draw_meter(x: float, y: float, w: float, label: String, pct: float, col: Color) -> void:
	UiKit.text(self, UiKit.body(), Vector2(x, y + 10.0), label + "  " + str(int(round(pct))) + "%", 12, Color(1, 1, 1, 0.55), 0, 2)
	draw_rect(Rect2(x, y + 14.0, w, 8.0), Color(0.08, 0.1, 0.14))
	draw_rect(Rect2(x, y + 14.0, w * pct / 100.0, 8.0), col)


func _draw_progress_bar(x: float, y: float, w: float, pct: float, eta: String) -> float:
	var B := UiKit.body()
	var label := "%d%%" % int(pct)
	if eta != "":
		label += "   " + eta
	var lw := B.get_string_size(label, HORIZONTAL_ALIGNMENT_LEFT, -1, 16).x + 14.0
	var bar_w := maxf(160.0, w - lw)
	var fill := clampf(pct / 100.0, 0.0, 1.0)
	draw_rect(Rect2(x, y + 6.0, bar_w, 12.0), Color(0.08, 0.09, 0.12))
	if fill > 0.0:
		draw_rect(Rect2(x, y + 6.0, bar_w * fill, 12.0), Color(0.93, 0.76, 0.38, 0.95))
	UiKit.text(self, B, Vector2(x + bar_w + 10.0, y + 18.0), label, 16, Color(1, 1, 1, 0.75), 0, 2)
	return 32.0


func _plan_of() -> Dictionary:
	var p = job.get("plan", {})
	return p if p is Dictionary else {}


func _draw_plan(B: Font, F: Font, box: Rect2) -> void:
	UiKit.glass(self, UiKit.cut_plate(box, 10.0), Color(0.05, 0.05, 0.09), 0.9, Color(0.95, 0.82, 0.38, 0.28), 1.2)
	var plan := _plan_of()
	var x := box.position.x + 20.0
	var w := box.size.x - 40.0
	var y := box.position.y + 22.0
	var y_max := box.position.y + box.size.y - 12.0
	UiKit.text(self, B, Vector2(x, y), "CHARACTER PLAN    mouse wheel or DOWN to read", 14, Color(0.95, 0.82, 0.38, 0.9), 0, 2)
	y += 20.0
	var lines: Array = _plan_lines(plan)
	var skip := plan_scroll
	if skip > maxi(0, lines.size() - 8):
		skip = maxi(0, lines.size() - 8)
		plan_scroll = skip
	for i in range(lines.size()):
		if i < skip:
			continue
		if y + 18.0 > y_max:
			UiKit.text(self, B, Vector2(x, y_max), "…", 16, Color(1, 1, 1, 0.35), 0, 2)
			break
		var row: Dictionary = lines[i]
		var size := int(row.get("size", 16))
		var col: Color = row.get("color", Color(1, 1, 1, 0.85))
		var text := String(row.get("text", ""))
		if text == "":
			y += 10.0
			continue
		var wrapped: Array = _wrap_text_lines(B, text, w)
		var shown := mini(wrapped.size(), int(row.get("wrap", 6)))
		for k in range(shown):
			if y + 18.0 > y_max:
				break
			UiKit.text(self, B, Vector2(x, y), String(wrapped[k]), size, col, 0, 2)
			y += size + 6.0
		y += 4.0


func _plan_lines(plan: Dictionary) -> Array:
	var out: Array = []
	var gold := Color(0.95, 0.82, 0.38, 0.95)
	var dim := Color(1, 1, 1, 0.55)
	var body := Color(1, 1, 1, 0.88)
	if plan.is_empty():
		out.append({"text": "Factory is writing the generation guide from your concept, the animation bible, and this class's move families.", "size": 18, "color": body, "wrap": 4})
		return out
	var accepted := int(plan.get("accepted", 0))
	var clip_total := int(plan.get("clip_total", 0))
	var cel_total := int(plan.get("cel_total", 0))
	out.append({"text": "%d / %d clips accepted    %d planned unique cels    one clip per generation" % [accepted, clip_total, cel_total], "size": 16, "color": dim, "wrap": 2})
	out.append({"text": "STYLE  " + String(job.get("play_class", "")).to_upper(), "size": 22, "color": Color.WHITE, "wrap": 1})
	var st: Dictionary = job.get("stats", {}) if job.get("stats", {}) is Dictionary else {}
	if not st.is_empty():
		out.append({"text": "STR %s     SPD %s     DEF %s     TECH %s" % [str(st.get("STR", "-")), str(st.get("SPD", "-")), str(st.get("DEF", "-")), str(st.get("TECH", "-"))], "size": 18, "color": gold, "wrap": 1})
	out.append({"text": "IDENTITY LOCK", "size": 14, "color": gold, "wrap": 1})
	for row in plan.get("lock", []):
		out.append({"text": String(row), "size": 16, "color": body, "wrap": 3})
	out.append({"text": "RULES APPLIED", "size": 14, "color": gold, "wrap": 1})
	for row in plan.get("rules", []):
		out.append({"text": "•  " + String(row), "size": 15, "color": dim, "wrap": 3})
	var cur: Dictionary = plan.get("current", {}) if plan.get("current", {}) is Dictionary else {}
	if not cur.is_empty():
		out.append({"text": "", "size": 12, "color": dim, "wrap": 1})
		out.append({"text": "NOW DRAWING  %02d / %d    %s" % [int(cur.get("n", 0)), clip_total, String(cur.get("clip", ""))], "size": 20, "color": Color(0.55, 0.95, 1.0), "wrap": 1})
		out.append({"text": "%s    %s    %s cels    timing %s" % [String(cur.get("name", "")), String(cur.get("input", "—")), str(cur.get("cels", "")), String(cur.get("timing", "—"))], "size": 16, "color": gold, "wrap": 2})
		out.append({"text": String(cur.get("action", "")), "size": 16, "color": body, "wrap": 8})
		var spoken := String(cur.get("spoken", "")).strip_edges()
		if spoken != "" and spoken != String(cur.get("action", "")).strip_edges():
			out.append({"text": spoken, "size": 14, "color": dim, "wrap": 12})
	out.append({"text": "NUMBERED QUEUE", "size": 14, "color": gold, "wrap": 1})
	for row in plan.get("queue", []):
		if not row is Dictionary:
			continue
		var r: Dictionary = row
		out.append({"text": "%02d  %s  %s  %s cels  %s    %s" % [
			int(r.get("n", 0)),
			String(r.get("clip", "")),
			String(r.get("input", "—")),
			str(r.get("cels", "")),
			String(r.get("status", "pending")),
			String(r.get("action", "")),
		], "size": 14, "color": body if String(r.get("status", "")) != "accepted" else dim, "wrap": 3})
	var notes: Array = plan.get("notes", []) if plan.get("notes", []) is Array else []
	if not notes.is_empty():
		out.append({"text": "OBSERVED FROM THE GENS", "size": 14, "color": gold, "wrap": 1})
		for n in notes:
			out.append({"text": "•  " + String(n), "size": 15, "color": dim, "wrap": 3})
	return out


func _key_line() -> String:
	if not status.is_empty() and String(status.get("image_backend", "")) == "local_http":
		if bool(status.get("director_offline", false)):
			return "LOCAL MODE  ·  GPU images + offline plans (no OpenAI required)"
		return "LOCAL IMAGES  ·  optional OpenAI key for director text in secrets.env"
	match ForgeAccess.key_state():
		"set":
			return "KEY SET    tools/forge/secrets.env"
		"example":
			return "KEY SET from secrets.env.example. Move it to tools/forge/secrets.env when you can."
		"empty":
			return "tools/forge/secrets.env is empty. Add IMAGE_API_KEY=your key on one line and save."
		_:
			return "No tools/forge/secrets.env yet. The example file is not the key. Save a new file named secrets.env with IMAGE_API_KEY=your key"


func _draw_job(F: Font, B: Font) -> void:
	var disp := String(job.get("display_name", "")).strip_edges()
	if disp == "":
		disp = String(job.get("id", "Fighter"))
	UiKit.text(self, F, Vector2(280, 214), disp, 36, UiKit.GOLD_HI, 0, 4)
	UiKit.text(self, F, Vector2(280, 252), _state_title(String(job.get("state", ""))), 26, Color(1, 1, 1), 0, 5)
	var concept_txt := _concept_of(job)
	var plate := Rect2(260, 296, 880, 176)
	UiKit.glass(self, UiKit.cut_plate(plate, 10.0), Color(0.05, 0.05, 0.09), 0.88, Color(0.95, 0.82, 0.38, 0.35), 1.2)
	UiKit.text(self, B, Vector2(280, 318), "YOUR CONCEPT    click or UP to edit", 14, Color(0.95, 0.82, 0.38, 0.85), 0, 2)
	if concept_txt != "":
		_draw_wrapped(B, Rect2(280, 336, 840, 120), concept_txt, false, 4, true)
	else:
		UiKit.text(self, B, Vector2(280, 360), "Nothing stored on this card. Press UP and type the write-up again.", 18, Color(1, 1, 1, 0.55), 0, 2)
	const OTHER_TOP := 938.0
	var x := JOB_LEFT
	var w := JOB_COL_W
	var y := plate.end.y + 16.0
	var state_raw := String(job.get("state", ""))
	if state_raw == "failed" or state_raw == "cancelled":
		var raw := String(job.get("message", "")).strip_edges()
		if raw != "":
			UiKit.text(self, B, Vector2(x, y), "WHY IT STOPPED", 14, Color(1.0, 0.55, 0.45), 0, 2)
			y += 22.0
			y += _draw_wrapped_block(B, x, y, w, _plain_note(raw), false, 6, false)
			y += 10.0
	else:
		var live := String(job.get("message", "")).strip_edges()
		if live == "":
			live = note
		else:
			live = _plain_note(live)
		if live != "":
			y += _draw_wrapped_block(B, x, y, w, live, false, 4, false)
			y += 10.0
	var done := int(job.get("clip_done", 0))
	var total := int(job.get("clip_total", 0))
	var clip := _clip_label(String(job.get("clip_key", "")))
	var clip_line := "CLIPS  %d / %d" % [done, total]
	if clip != "":
		clip_line += "    " + clip
	UiKit.text(self, B, Vector2(x, y), clip_line, 22, Color(1, 1, 1, 0.7), 0, 3)
	y += 28.0
	var pct := float(job.get("progress_pct", 0.0))
	var eta := String(job.get("eta_label", "")).strip_edges()
	y += _draw_progress_bar(x, y, w, pct, eta)
	y += 8.0
	var gap := int(job.get("missing_art", 0))
	var plan_box := Rect2(x - 20.0, y, w + 40.0, OTHER_TOP - y - 8.0)
	if plan_box.size.y > 80.0:
		_draw_plan(B, F, plan_box)
	if bool(job.get("playable", false)):
		UiKit.text(self, B, Vector2(x, OTHER_TOP - 18.0), "ON THE SELECT SCREEN — remaining clips keep drawing.", 16, UiKit.GOLD, 0, 2)
	_draw_clip_panel(B, F)
	_draw_other_fighters(B)
	var foot := "DOWN  read plan     UP  edit concept     BACK  your fighters"
	if state_raw == "awaiting_design_approval":
		foot = "ENTER  approve     LEFT  redraw     DOWN  plan     UP  edit     BACK  your fighters"
	elif job_focus == "clip_edit":
		foot = "ENTER  save this prompt     BACK  cancel     then REDRAW to apply it"
	elif job_focus == "moves":
		foot = "LEFT/RIGHT  pick move     ENTER  redraw or edit     BACK  status"
	elif not _ready_moves().is_empty():
		foot = "ENTER or DOWN  view finished moves     UP  edit concept     BACK  your fighters"
	elif _job_state_cancellable(state_raw):
		foot = "LEFT  cancel this fighter     TAB  stop all gens     DOWN  plan     UP  edit     BACK  your fighters"
	elif state_raw == "failed" or state_raw == "cancelled":
		foot = "ENTER or RIGHT  retry     UP  edit concept     LEFT  delete     BACK  your fighters"
	elif bool(job.get("playable", false)):
		foot = "UP  edit concept     ENTER or BACK  menu"
	if job_focus == "status" and int(job.get("queue_ahead", 0)) > 0 and _job_state_cancellable(state_raw):
		foot = "RIGHT  move to front of factory queue     " + foot
	elif job_focus == "status" and gap > 0 and state_busy_free():
		foot = "RIGHT  draw the missing moves     " + foot
	UiKit.text(self, B, Vector2(960, 1040), foot, 18, Color(1, 1, 1, 0.45), 1, 3)


func state_busy_free() -> bool:
	var s := String(job.get("state", ""))
	return s != "generating_clips" and s != "repairing" and s != "designing" and s != "queued" and s != "locking_references" and s != "awaiting_design_approval"


func _slug(text: String) -> String:
	var out := ""
	for i in range(text.length()):
		var c := text.substr(i, 1).to_lower()
		var ok := (c >= "a" and c <= "z") or (c >= "0" and c <= "9")
		if ok:
			out += c
		elif out.length() > 0 and not out.ends_with("_"):
			out += "_"
	out = out.trim_suffix("_")
	if out == "":
		return "fighter"
	return out.substr(0, mini(24, out.length()))


func _blip() -> void:
	if sfx:
		sfx.play("blip", -8.0)


func _concept_of(row: Dictionary) -> String:
	var t := String(row.get("concept", "")).strip_edges()
	if t != "":
		return t
	var id := String(row.get("id", ""))
	if id == "":
		return ""
	return String(_job_from_disk_id(id).get("concept", "")).strip_edges()


func _job_from_disk_id(id: String) -> Dictionary:
	if id == "":
		return {}
	var f := FileAccess.open("user://forge/jobs/%s/job.json" % id, FileAccess.READ)
	if f == null:
		return {}
	var data = JSON.parse_string(f.get_as_text())
	f.close()
	if data is Dictionary:
		return _public_from_disk(data)
	return {}


func _jobs_from_disk() -> Array:
	var out: Array = []
	var root := DirAccess.open("user://forge/jobs")
	if root == null:
		return out
	root.list_dir_begin()
	var name := root.get_next()
	while name != "":
		if root.current_is_dir() and not name.begins_with("."):
			var disk := _job_from_disk_id(name)
			if not disk.is_empty():
				out.append(disk)
		name = root.get_next()
	root.list_dir_end()
	out.sort_custom(func(a, b): return String(a.get("created", "")) > String(b.get("created", "")))
	return out


func _public_from_disk(data: Dictionary) -> Dictionary:
	var q: Array = data.get("queue", []) if data.get("queue", []) is Array else []
	var acc: Array = data.get("accepted", []) if data.get("accepted", []) is Array else []
	return {
		"id": String(data.get("id", "")),
		"state": String(data.get("state", "")),
		"message": String(data.get("message", "")),
		"display_name": String(data.get("display_name", "")),
		"concept": String(data.get("concept", "")),
		"play_class": String(data.get("play_class", "")),
		"class_blurb": String(data.get("class_blurb", "")),
		"stats": data.get("stats", {}),
		"clip_done": acc.size(),
		"clip_total": q.size(),
		"clip_key": String(data.get("clip_key", "")),
		"clip_cel": int(data.get("clip_cel", 0)),
		"clip_count": int(data.get("clip_count", 0)),
		"clip_beat": String(data.get("clip_beat", "")),
		"clip_spoken": String(data.get("clip_spoken", "")),
		"preview_rel": String(data.get("preview_rel", "")),
		"identity_sha256": String(data.get("identity_sha256", "")),
		"playable": bool(data.get("playable", false)),
		"complete": bool(data.get("complete", false)),
		"created": String(data.get("created", "")),
		"design_attempts": int(data.get("design_attempts", 0)),
		"max_design_attempts": int(data.get("max_design_attempts", 6 if String(data.get("preset", "")) == "http" else 2)),
		"design_repair": String(data.get("design_repair", "")),
		"running": bool(data.get("running", false)),
		"missing_art": maxi(0, q.size() - acc.size()),
		"updated": String(data.get("updated", data.get("created", ""))),
		"status_detail": String(data.get("status_detail", "")),
		"queue_position": int(data.get("queue_position", -1)),
		"queue_ahead": int(data.get("queue_ahead", 0)),
		"plan": _plan_from_disk(String(data.get("id", "")), String(data.get("clip_key", ""))),
		"moves": _moves_from_disk(String(data.get("id", ""))),
	}


func _moves_from_disk(id: String) -> Array:
	if id == "":
		return []
	var plan := _plan_from_disk(id, "")
	var doc := {}
	var f := FileAccess.open("user://forge/jobs/%s/fighter.json" % id, FileAccess.READ)
	if f == null:
		f = FileAccess.open("user://forge/fighters/%s/fighter.json" % id, FileAccess.READ)
	if f != null:
		var parsed = JSON.parse_string(f.get_as_text())
		f.close()
		if parsed is Dictionary:
			doc = parsed
	var out: Array = []
	var queue: Array = plan.get("queue", []) if plan.get("queue", []) is Array else []
	if queue.is_empty():
		var qf := FileAccess.open("user://forge/jobs/%s/job.json" % id, FileAccess.READ)
		if qf != null:
			var jobd = JSON.parse_string(qf.get_as_text())
			qf.close()
			if jobd is Dictionary and jobd.get("queue", []) is Array:
				for key in jobd.get("queue", []):
					queue.append({"clip": String(key), "name": _clip_label(String(key)), "action": "", "status": "pending", "n": out.size() + 1})
	for row in queue:
		if not row is Dictionary:
			continue
		var key := String(row.get("clip", ""))
		if key == "":
			continue
		var clip: Dictionary = ((doc.get("clips", {}) as Dictionary).get(key, {}) as Dictionary) if doc.get("clips", {}) is Dictionary else {}
		var frames: Array = []
		for fr in clip.get("frames", []) if clip.get("frames", []) is Array else []:
			var s := String(fr)
			if s.contains("forge/fighters/%s/v1/%s/" % [id, key]):
				frames.append(s)
		if frames.is_empty():
			var dir := DirAccess.open("user://forge/fighters/%s/v1/%s" % [id, key])
			if dir != null:
				var names: Array = []
				dir.list_dir_begin()
				var fn := dir.get_next()
				while fn != "":
					if not dir.current_is_dir() and fn.ends_with(".png"):
						names.append(fn)
					fn = dir.get_next()
				dir.list_dir_end()
				names.sort()
				for fn2 in names:
					frames.append("user://forge/fighters/%s/v1/%s/%s" % [id, key, fn2])
		var ticks: Array = []
		for tck in clip.get("ticks", []) if clip.get("ticks", []) is Array else []:
			ticks.append(int(tck))
		out.append({
			"n": int(row.get("n", out.size() + 1)),
			"key": key,
			"name": String(row.get("name", _clip_label(key))),
			"input": String(row.get("input", "—")),
			"cels": int(row.get("cels", frames.size())),
			"timing": String(row.get("timing", "—")),
			"action": String(row.get("action", "")),
			"spoken": String(row.get("spoken", "")),
			"note": String(row.get("note", "")),
			"edited": bool(row.get("edited", false)),
			"status": String(row.get("status", "pending")),
			"ready": not frames.is_empty(),
			"frames": frames,
			"ticks": ticks,
		})
	return out


func _plan_from_disk(id: String, clip_key: String) -> Dictionary:
	if id == "":
		return {}
	var f := FileAccess.open("user://forge/jobs/%s/guide.json" % id, FileAccess.READ)
	if f == null:
		return {}
	var data = JSON.parse_string(f.get_as_text())
	if not data is Dictionary:
		return {}
	var g: Dictionary = data
	var order: Array = g.get("order", []) if g.get("order", []) is Array else []
	var clips: Dictionary = g.get("clips", {}) if g.get("clips", {}) is Dictionary else {}
	var queue: Array = []
	var accepted := 0
	var cel_total := 0
	for i in range(order.size()):
		var key := String(order[i])
		var row: Dictionary = clips.get(key, {}) if clips.get(key, {}) is Dictionary else {}
		cel_total += int(row.get("cels", 0))
		if String(row.get("status", "")) == "accepted":
			accepted += 1
		queue.append({
			"n": i + 1,
			"clip": key,
			"input": String(row.get("input", "—")),
			"cels": int(row.get("cels", 0)),
			"timing": String(row.get("timing", "—")),
			"name": String(row.get("name", key)),
			"action": String(row.get("action", "")),
			"spoken": String(row.get("spoken", "")),
			"note": String(row.get("note", "")),
			"edited": bool(row.get("edited", false)),
			"status": String(row.get("status", "pending")),
		})
	var current := {}
	var want := clip_key
	if want == "" or not clips.has(want):
		for i in range(order.size()):
			var key2 := String(order[i])
			var st := String((clips.get(key2, {}) as Dictionary).get("status", "pending")) if clips.get(key2, {}) is Dictionary else "pending"
			if st != "accepted":
				want = key2
				break
	if want != "" and clips.get(want, {}) is Dictionary:
		current = (clips[want] as Dictionary).duplicate(true)
		current["n"] = order.find(want) + 1
	return {
		"lock": g.get("lock", []),
		"rules": g.get("rules", []),
		"current": current,
		"queue": queue,
		"notes": g.get("notes", []),
		"clip_total": order.size(),
		"cel_total": cel_total,
		"accepted": accepted,
		"bible": String(g.get("bible", "")),
	}


func _merge_job_fields(keep: Dictionary, incoming: Dictionary) -> Dictionary:
	var out := incoming.duplicate(true)
	if String(out.get("concept", "")).strip_edges() == "":
		out["concept"] = String(keep.get("concept", ""))
	if String(out.get("display_name", "")).strip_edges() == "":
		out["display_name"] = String(keep.get("display_name", ""))
	if not (out.get("plan", {}) is Dictionary and not (out.get("plan", {}) as Dictionary).is_empty()):
		if keep.get("plan", {}) is Dictionary and not (keep.get("plan", {}) as Dictionary).is_empty():
			out["plan"] = keep.get("plan", {})
		elif String(out.get("id", "")) != "":
			out["plan"] = _plan_from_disk(String(out.get("id", "")), String(out.get("clip_key", keep.get("clip_key", ""))))
	if not (out.get("moves", []) is Array and not (out.get("moves", []) as Array).is_empty()):
		if keep.get("moves", []) is Array and not (keep.get("moves", []) as Array).is_empty():
			out["moves"] = keep.get("moves", [])
		elif String(out.get("id", "")) != "":
			out["moves"] = _moves_from_disk(String(out.get("id", "")))
	if String(out.get("concept", "")).strip_edges() == "" and String(out.get("id", "")) != "":
		var disk := _job_from_disk_id(String(out.get("id", "")))
		if String(out.get("concept", "")).strip_edges() == "":
			out["concept"] = String(disk.get("concept", ""))
		if String(out.get("display_name", "")).strip_edges() == "":
			out["display_name"] = String(disk.get("display_name", ""))
	return out


func _merge_job_lists(remote: Array, local: Array) -> Array:
	var by_id := {}
	for row in local:
		if row is Dictionary and String(row.get("id", "")) != "":
			by_id[String(row.get("id", ""))] = row
	for row in remote:
		if not row is Dictionary:
			continue
		var id := String(row.get("id", ""))
		if id == "":
			continue
		var keep := {}
		if by_id.has(id) and by_id[id] is Dictionary:
			keep = by_id[id]
		by_id[id] = _merge_job_fields(keep, row)
	var out: Array = []
	for id in by_id.keys():
		out.append(by_id[id])
	out.sort_custom(func(a, b): return String(a.get("created", "")) > String(b.get("created", "")))
	return out


func _remember_job(row: Dictionary) -> void:
	var id := String(row.get("id", ""))
	if id == "":
		return
	for i in range(jobs.size()):
		if String(jobs[i].get("id", "")) == id:
			jobs[i] = _merge_job_fields(jobs[i], row)
			return
	jobs.insert(0, row)


func _edit_current_job() -> void:
	if job_id == "":
		return
	edit_job_id = job_id
	name_text = String(job.get("display_name", ""))
	concept = _concept_of(job)
	page = "form"
	cursor = 1
	note = "Change the name or the write-up, then press UPDATE. This fighter stays in the list."
	_sync_form_controls()
	call_deferred("_focus_field", 1)


func _other_chip_rects() -> Array:
	var rows: Array = []
	for row in jobs:
		if row is Dictionary and String(row.get("id", "")) != job_id:
			rows.append(row)
	var rects: Array = []
	var x := 280.0
	var y := 968.0
	for row in rows:
		var label := String(row.get("display_name", "Fighter"))
		if label == "":
			label = String(row.get("id", "Fighter"))
		var w := clampf(28.0 + label.length() * 11.0, 72.0, 220.0)
		if x + w > 1500.0:
			break
		rects.append({"r": Rect2(x, y, w, 28), "row": row, "label": label})
		x += w + 10.0
	return rects


func _draw_clip_panel(B: Font, F: Font) -> void:
	var ready := _ready_moves()
	var box := Rect2(1164, 230, 552, 694)
	UiKit.glass(self, UiKit.cut_plate(box, 10.0), Color(0.05, 0.05, 0.09), 0.9, Color(0.95, 0.82, 0.38, 0.28), 1.2)
	var title := "PREVIEW"
	if not ready.is_empty():
		title = "FINISHED MOVES    %d done" % ready.size()
	elif String(job.get("clip_key", "")) != "":
		title = "DRAWING    " + _clip_label(String(job.get("clip_key", "")))
	UiKit.text(self, B, Vector2(1180, 246), title, 14, Color(0.95, 0.82, 0.38, 0.9), 0, 2)
	var stage := _clip_preview_rect()
	UiKit.glass(self, UiKit.cut_plate(stage, 8.0), Color(0.02, 0.02, 0.04), 0.92, Color(1, 1, 1, 0.08), 1.0)
	_sync_clip_preview(false)
	var tex: Texture2D = null
	if clip_tex.size() > 0:
		tex = clip_tex[clampi(clip_cel, 0, clip_tex.size() - 1)]
	elif preview != null:
		tex = preview
	if tex != null:
		var tw := float(tex.get_width())
		var th := float(tex.get_height())
		var scale := minf((stage.size.x - 16.0) / maxf(tw, 1.0), (stage.size.y - 16.0) / maxf(th, 1.0))
		var dw := tw * scale
		var dh := th * scale
		draw_texture_rect(tex, Rect2(stage.position.x + (stage.size.x - dw) * 0.5, stage.position.y + (stage.size.y - dh) * 0.5, dw, dh), false)
	if ready.is_empty() and clip_tex.size() < 2:
		var live_n := clip_tex.size()
		if live_n == 1:
			UiKit.text(self, B, Vector2(1440, stage.end.y + 28.0), "First cel is in — loop plays at 2+.", 16, Color(1, 1, 1, 0.5), 1, 2)
		else:
			UiKit.text(self, B, Vector2(1440, stage.end.y + 28.0), "Moves appear here as each one finishes.", 16, Color(1, 1, 1, 0.5), 1, 2)
		return
	if ready.is_empty() and clip_tex.size() >= 2:
		var live_key := String(job.get("clip_key", ""))
		UiKit.text(self, F, Vector2(1180, stage.end.y + 18.0), "%s    %d cels in    playing" % [_clip_label(live_key), clip_tex.size()], 22, Color.WHITE, 0, 3)
		UiKit.text(self, B, Vector2(1700, stage.end.y + 18.0), "cel %d / %d  playing" % [clip_cel + 1, clip_tex.size()], 14, Color(1, 1, 1, 0.45), 2, 2)
		return
	var row := _selected_move()
	var key := String(row.get("key", ""))
	var name := String(row.get("name", _clip_label(key)))
	var n := clip_tex.size()
	var name_y := stage.end.y + 18.0
	UiKit.text(self, F, Vector2(1180, name_y), "%s    %s    %d cels" % [name, String(row.get("input", "—")), maxi(n, int(row.get("cels", 0)))], 22, Color.WHITE, 0, 3)
	if n > 1:
		UiKit.text(self, B, Vector2(1700, name_y), "cel %d / %d  playing" % [clip_cel + 1, n], 14, Color(1, 1, 1, 0.45), 2, 2)
	else:
		UiKit.text(self, B, Vector2(1700, name_y), "still — loop not drawn yet", 14, Color(1.0, 0.7, 0.4, 0.8), 2, 2)
	if job_focus != "clip_edit":
		var prompt := _live_factory_prompt(row)
		if prompt == "":
			prompt = "Factory has not written a prompt for this move yet."
		var edited := "    edited" if bool(row.get("edited", false)) else ""
		var drawing_now := _is_drawing_clip()
		var prompt_label := "FACTORY PROMPT    drawing now" if drawing_now else "FACTORY PROMPT"
		UiKit.text(self, B, Vector2(1180, name_y + 22.0), prompt_label + edited, 12, Color(0.95, 0.82, 0.38, 0.8), 0, 2)
		_draw_wrapped(B, Rect2(1180, name_y + 36.0, 520, 92), prompt, false, 4, true)
	var chips := _clip_chip_rects(ready)
	UiKit.text(self, B, Vector2(1180, _clip_list_rect().position.y + 2.0), "SELECT A FINISHED MOVE", 12, Color(1, 1, 1, 0.45), 0, 2)
	for i in range(chips.size()):
		var r: Rect2 = chips[i]
		var on := i == clip_pick
		var edge := UiKit.GOLD if on else Color(1, 1, 1, 0.16)
		UiKit.glass(self, UiKit.cut_plate(r, 6.0), Color(0.08, 0.07, 0.04) if on else Color(0.05, 0.05, 0.09), 0.92, edge, 1.0)
		UiKit.text(self, B, Vector2(r.position.x + r.size.x * 0.5, r.position.y + 17.0), _clip_label(String(ready[i].get("key", ""))), 13, Color.WHITE if on else Color(1, 1, 1, 0.7), 1, 2)
	for btn in _clip_btn_rects():
		var br: Rect2 = btn["r"]
		var bid := int(btn["id"])
		var on_btn := job_focus == "clip_edit" or (job_focus == "moves" and clip_act == bid)
		UiKit.glass(self, UiKit.cut_plate(br, 6.0), Color(0.12, 0.1, 0.04) if on_btn else Color(0.05, 0.05, 0.09), 0.92, UiKit.GOLD if on_btn else Color(1, 1, 1, 0.18), 1.1)
		UiKit.text(self, B, Vector2(br.position.x + br.size.x * 0.5, br.position.y + 24.0), String(btn["label"]), 16, UiKit.GOLD_HI if on_btn else Color(1, 1, 1, 0.85), 1, 2)


func _draw_other_fighters(B: Font) -> void:
	var chips := _other_chip_rects()
	if chips.is_empty():
		return
	UiKit.text(self, B, Vector2(280, 958), "YOUR OTHER FIGHTERS    click one to open", 14, Color(1, 1, 1, 0.45), 0, 2)
	for chip in chips:
		var r: Rect2 = chip["r"]
		UiKit.glass(self, UiKit.cut_plate(r, 6.0), Color(0.05, 0.05, 0.09), 0.88, Color(1, 1, 1, 0.18), 1.0)
		UiKit.text(self, B, Vector2(r.position.x + r.size.x * 0.5, r.position.y + 20.0), String(chip["label"]), 14, Color(1, 1, 1, 0.85), 1, 2)
