class_name ForgeCommission
extends Control
## Commission mold. Writes an order for another image model, then takes the zip back.
## Pictures stay in a staging bay until each move has been watched.

signal back_to_molds

var sfx: Sfx
var http: HTTPRequest
var http_quiet: HTTPRequest
var busy := false
var quiet_busy := false
var seen_queue: Array = []
var inflight_seen := ""
var stage := "ask"
var note := ""
var cast_id := ""
var cast := {}
var name_text := ""
var concept := ""
var fight := ""
var style_i := 0
var preset_i := 0
var styles: Array = []
var cursor := 0
var prompt_edit: TextEdit
var name_edit: LineEdit
var concept_edit: TextEdit
var fight_edit: TextEdit
var dialog: FileDialog
var hits: Array = []
var move_i := 0
var move_scroll := 0
var shown_sig := ""
var cels: Array = []
var cel_i := 0
var cel_wait := 0.0
var continue_id := ""
var continue_name := ""
var prefer_brief := false
var drop_mode := false
var pending_paths: Array = []
var pending_kind := ""
var saved_name := ""

const CONCEPT_MAX := 1000
const FIGHT_MAX := 600
const LAST_PATH := "user://forge_commission_last.json"
const PRESETS := [
	["#1B2430", "#E6B35A", "#F2EFE9", "#7A2E2E", "#3D6B8C"],
	["#12151C", "#F3EEE4", "#C4512A", "#2F6B4F", "#D9C7A2"],
	["#1A1030", "#E8D5FF", "#7C4DFF", "#F2F2F2", "#FF4D6D"],
	["#1C140E", "#EFE6D6", "#8C6A3D", "#B42318", "#2B2B2B"],
	["#0E1A24", "#D7E6F2", "#3E8E9A", "#F2C14E", "#E7EEF2"],
]
const ASK_FIELDS := 6
const MOVE_ROW := 64.0
const MOVE_VIEW := 9


func _ready() -> void:
	set_anchors_preset(Control.PRESET_FULL_RECT)
	mouse_filter = Control.MOUSE_FILTER_STOP
	http = HTTPRequest.new()
	http.timeout = 60.0
	add_child(http)
	http.request_completed.connect(_on_http)
	http_quiet = HTTPRequest.new()
	http_quiet.timeout = 20.0
	add_child(http_quiet)
	http_quiet.request_completed.connect(_on_quiet)
	_build_edits()
	_load_last()
	visible = false


func begin(rows: Array) -> void:
	styles = rows
	if style_i >= styles.size():
		style_i = 0
	var leaving_drop := drop_mode or String(cast.get("mold", "")) == "drop" or stage == "intake"
	drop_mode = false
	pending_paths = []
	pending_kind = ""
	if leaving_drop:
		cast = {}
		cast_id = ""
		name_text = ""
		saved_name = ""
		concept = ""
		fight = ""
		stage = "ask"
		note = ""
	set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	visible = true
	if stage == "":
		stage = "ask"
	_place_edits()
	_sync_edits()
	if stage == "ask":
		cursor = 0
		call_deferred("_focus_ask")
	queue_redraw()


func begin_drop(rows: Array) -> void:
	styles = rows
	if style_i >= styles.size():
		style_i = 0
	if not drop_mode or String(cast.get("mold", "")) != "drop":
		cast = {}
		cast_id = ""
		name_text = ""
		saved_name = ""
		note = ""
	drop_mode = true
	pending_paths = []
	pending_kind = ""
	stage = "review" if int(cast.get("staged_moves", 0)) > 0 else "intake"
	set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	visible = true
	_place_edits()
	_sync_edits()
	if stage == "review":
		_sync_play()
	queue_redraw()


func hide_mold() -> void:
	if drop_mode:
		_save_name()
	visible = false
	if name_edit != null and name_edit.has_focus():
		name_edit.release_focus()
	if concept_edit != null and concept_edit.has_focus():
		concept_edit.release_focus()
	if fight_edit != null and fight_edit.has_focus():
		fight_edit.release_focus()
	if prompt_edit != null and prompt_edit.has_focus():
		prompt_edit.release_focus()


func handle_menu(act: String) -> void:
	if not visible:
		return
	if dialog != null and dialog.visible:
		return
	if _typing() and act in ["up", "down", "left", "right"]:
		return
	if drop_mode and _typing() and act in ["confirm", "start"]:
		_save_name()
		queue_redraw()
		return
	if stage == "ask":
		_ask_act(act)
	elif stage == "intake":
		_intake_act(act)
	elif stage == "brief":
		_brief_act(act)
	elif stage == "review":
		_review_act(act)
	queue_redraw()


func _ask_act(act: String) -> void:
	match act:
		"up":
			cursor = posmod(cursor - 1, ASK_FIELDS)
			_focus_ask()
			_blip()
		"down":
			cursor = posmod(cursor + 1, ASK_FIELDS)
			_focus_ask()
			_blip()
		"left", "right":
			if cursor == 3 and not styles.is_empty():
				style_i = posmod(style_i + (1 if act == "right" else -1), styles.size())
				_blip()
			elif cursor == 4:
				preset_i = posmod(preset_i + (1 if act == "right" else -1), PRESETS.size())
				_blip()
		"confirm", "start":
			if cursor < ASK_FIELDS - 1:
				cursor += 1
				_focus_ask()
				_blip()
			else:
				_write_brief(false)
		"back":
			hide_mold()
			back_to_molds.emit()


func _brief_act(act: String) -> void:
	match act:
		"confirm", "start":
			_pick("zip")
		"left":
			_copy_prompt()
		"right":
			_pick("images")
		"up":
			_pick("folder")
		"down":
			stage = "ask"
			cursor = 0
			_sync_edits()
			_blip()
		"back":
			stage = "ask"
			cursor = 0
			_sync_edits()


func _intake_act(act: String) -> void:
	match act:
		"confirm", "start":
			_pick("zip")
		"right":
			_pick("images")
		"up":
			_pick("folder")
		"left":
			if name_edit != null:
				name_edit.grab_focus()
		"down":
			if _staged_moves().is_empty():
				note = "Upload a zip or the PNGs first."
			else:
				stage = "review"
				_sync_edits()
				_sync_play()
		"back":
			hide_mold()
			back_to_molds.emit()


func _review_act(act: String) -> void:
	var rows := _staged_moves()
	match act:
		"up":
			if not rows.is_empty():
				move_i = posmod(move_i - 1, rows.size())
				_follow_move()
				_sync_play()
				_blip()
		"down":
			if not rows.is_empty():
				move_i = posmod(move_i + 1, rows.size())
				_follow_move()
				_sync_play()
				_blip()
		"left":
			_keep_current(false)
		"right":
			_keep_current(true)
		"confirm", "start":
			_add_current()
		"back":
			stage = "intake" if drop_mode else "brief"
			_sync_edits()


func _process(delta: float) -> void:
	if not visible:
		return
	if stage == "review" and cels.size() > 1:
		cel_wait += delta
		if cel_wait >= 0.09:
			cel_wait = 0.0
			cel_i = (cel_i + 1) % cels.size()
			queue_redraw()
	elif stage == "review":
		queue_redraw()


func _input(ev: InputEvent) -> void:
	if not visible:
		return
	if ev is InputEventKey and (ev as InputEventKey).pressed and not (ev as InputEventKey).echo:
		var key := ev as InputEventKey
		if _typing() and (key.keycode == KEY_ESCAPE or key.physical_keycode == KEY_ESCAPE):
			_release_ask_focus()
			get_viewport().set_input_as_handled()
			queue_redraw()
			return
	if ev is InputEventMouseButton:
		var mb := ev as InputEventMouseButton
		if not mb.pressed:
			return
		if mb.button_index == MOUSE_BUTTON_WHEEL_UP or mb.button_index == MOUSE_BUTTON_WHEEL_DOWN:
			if stage == "ask":
				return
			if stage == "review":
				var dir := 1 if mb.button_index == MOUSE_BUTTON_WHEEL_DOWN else -1
				var rows := _staged_moves()
				if not rows.is_empty():
					move_i = posmod(move_i + dir, rows.size())
					_follow_move()
					_sync_play()
			get_viewport().set_input_as_handled()
			queue_redraw()
			return
		if mb.button_index != MOUSE_BUTTON_LEFT:
			return
		var local := get_global_transform_with_canvas().affine_inverse() * mb.global_position
		if _drop_name_open() and _drop_name_rect().has_point(local):
			name_edit.grab_focus()
			queue_redraw()
			return
		var field := _ask_field_at(local)
		if field >= 0:
			cursor = field
			_focus_ask()
			queue_redraw()
			return
		_click(local)
		get_viewport().set_input_as_handled()


func _click(pos: Vector2) -> void:
	for row in hits:
		var r: Rect2 = row["rect"]
		if r.has_point(pos):
			_press(String(row["id"]))
			return


func _press(id: String) -> void:
	if id == "back_molds":
		hide_mold()
		back_to_molds.emit()
	elif id == "continue":
		_continue_last()
	elif id == "style":
		if not styles.is_empty():
			style_i = posmod(style_i + 1, styles.size())
	elif id == "color":
		preset_i = posmod(preset_i + 1, PRESETS.size())
	elif id == "write":
		_write_brief(false)
	elif id == "rewrite":
		_write_brief(true)
	elif id == "copy":
		_copy_prompt()
	elif id == "zip":
		_pick("zip")
	elif id == "images":
		_pick("images")
	elif id == "folder":
		_pick("folder")
	elif id == "to_review":
		if _staged_moves().is_empty():
			note = "Upload a zip or the PNGs first."
		else:
			stage = "review"
			_sync_play()
	elif id == "to_brief":
		stage = "intake" if drop_mode else "brief"
		_sync_edits()
	elif id == "to_ask":
		stage = "ask"
		_sync_edits()
	elif id.begins_with("move:"):
		var key := id.substr(5)
		var rows := _staged_moves()
		for i in range(rows.size()):
			if String(rows[i].get("key", "")) == key:
				move_i = i
				_follow_move()
				_sync_play()
				break
	elif id == "keep":
		_keep_current(true)
	elif id == "skip":
		_keep_current(false)
	elif id == "add_one":
		_add_current()
	elif id == "add_all":
		_add_all()
	_blip()
	queue_redraw()


func _draw() -> void:
	if not visible:
		return
	draw_rect(Rect2(Vector2.ZERO, size), Color(0.015, 0.016, 0.02, 0.96))
	hits = []
	var F := UiKit.display()
	var B := UiKit.body()
	if stage == "ask":
		_draw_ask(F, B)
	elif stage == "intake":
		_draw_intake(F, B)
	elif stage == "brief":
		_draw_brief(F, B)
	else:
		_draw_review(F, B)


func _draw_ask(F: Font, B: Font) -> void:
	UiKit.gold_text(self, F, Vector2(960, 78), "COMMISSION", 64, 1, 0.8)
	UiKit.text(self, B, Vector2(960, 118), "This mold does not draw. It writes the order. You bring the pictures back.", 18, Color(1, 1, 1, 0.55), 1, 3)
	var rects := _ask_rects()
	_plate(B, rects[0], 0, "NAME", "")
	_plate(B, rects[1], 1, "WHO THEY ARE", "")
	UiKit.text(self, B, Vector2(rects[1].end.x - 28, rects[1].position.y + 24), "%d / %d" % [concept.length(), CONCEPT_MAX], 16, Color(1, 1, 1, 0.45), 2, 2)
	_plate(B, rects[2], 2, "HOW THEY FIGHT", "")
	UiKit.text(self, B, Vector2(rects[2].end.x - 28, rects[2].position.y + 24), "%d / %d" % [fight.length(), FIGHT_MAX], 16, Color(1, 1, 1, 0.45), 2, 2)
	var style := _style_line()
	_plate(B, rects[3], 3, "FIGHTING STYLE", style)
	_plate(B, rects[4], 4, "COLOR HINTS", "")
	var plate4: Rect2 = rects[4]
	var sw := Vector2(plate4.position.x + 280.0, plate4.position.y + 36.0)
	var colors: Array = PRESETS[preset_i]
	for i in range(colors.size()):
		draw_rect(Rect2(sw.x + i * 48.0, sw.y, 36, 28), Color.html(String(colors[i])))
	_plate(B, rects[5], 5, "WRITE THE ORDER", "")
	if continue_id != "" and cast_id == "":
		var cont := Rect2(160, rects[5].end.y + 16, 760, 56)
		_hit("continue", cont, true)
		UiKit.glass(self, UiKit.cut_plate(cont, 10), Color(0.05, 0.05, 0.09), 0.8, Color(1, 1, 1, 0.18), 1.2)
		UiKit.text(self, B, Vector2(cont.position.x + 24, cont.position.y + 36), "CONTINUE  " + continue_name, 22, Color(1, 1, 1, 0.85), 0, 2)
	if note != "":
		UiKit.text(self, B, Vector2(960, 1010), note, 18, Color(1.0, 0.75, 0.4), 1, 3)
	UiKit.text(self, B, Vector2(960, 1048), "ENTER  next     the last row writes the order     BACK  choose a mold", 18, Color(1, 1, 1, 0.45), 1, 3)


func _draw_intake(F: Font, B: Font) -> void:
	UiKit.gold_text(self, F, Vector2(960, 78), "ADD FROM FILES", 56, 1, 0.75)
	UiKit.text(self, B, Vector2(960, 122), "Upload the zip, the folder, or the PNGs. Name the fighter whenever you want.", 18, Color(1, 1, 1, 0.6), 1, 3)
	var plate := Rect2(160, 150, 1600, 100)
	UiKit.glass(self, UiKit.cut_plate(plate, 12), Color(0.05, 0.05, 0.09), 0.94, UiKit.GOLD if _typing() else Color(1, 1, 1, 0.14), 2.0 if _typing() else 1.2)
	UiKit.text(self, B, Vector2(plate.position.x + 28, plate.position.y + 28), "NAME", 16, UiKit.GOLD, 0, 2)
	var y := 290.0
	_button(B, Rect2(160, y, 1600, 72), "zip", "UPLOAD ZIP")
	y += 88
	_button(B, Rect2(160, y, 1600, 72), "images", "UPLOAD PNGS")
	y += 88
	_button(B, Rect2(160, y, 1600, 72), "folder", "UPLOAD A FOLDER")
	y += 100
	if not _staged_moves().is_empty():
		_button(B, Rect2(160, y, 760, 64), "to_review", "PREVIEW WHAT IS STAGED")
	if note != "":
		UiKit.text(self, B, Vector2(960, 1004), note, 18, Color(1.0, 0.75, 0.4), 1, 3)
	UiKit.text(self, B, Vector2(960, 1048),
		"ENTER  zip     RIGHT  pngs     UP  folder     LEFT  name     DOWN  preview     BACK  molds",
		16, Color(1, 1, 1, 0.45), 1, 3)


func _draw_brief(F: Font, B: Font) -> void:
	UiKit.gold_text(self, F, Vector2(700, 78), "THE ORDER", 56, 1, 0.7)
	UiKit.text(self, B, Vector2(700, 118), String(cast.get("display_name", name_text)), 20, Color(1, 1, 1, 0.7), 1, 2)
	var prompt_r := Rect2(48, 150, 1180, 760)
	var side := Rect2(1260, 150, 612, 760)
	UiKit.glass(self, UiKit.cut_plate(prompt_r, 12), Color(0.05, 0.05, 0.09), 0.92, Color(1, 1, 1, 0.12), 1.2)
	UiKit.glass(self, UiKit.cut_plate(side, 12), Color(0.05, 0.05, 0.09), 0.94, UiKit.GOLD, 1.6)
	var x := side.position.x + 28
	var y := side.position.y + 36
	UiKit.text(self, B, Vector2(x, y), "SEND THIS", 16, UiKit.GOLD, 0, 2)
	y += 36
	UiKit.text(self, B, Vector2(x, y), String(cast.get("zip_name", "fighter_sprites.zip")), 22, Color(1, 1, 1), 0, 2)
	y += 40
	var counts := _counts()
	UiKit.text(self, B, Vector2(x, y), "%d moves    %d drawings" % [counts.x, counts.y], 18, Color(1, 1, 1, 0.75), 0, 2)
	y += 36
	_wrap(B, x, y, side.size.x - 56, "Ask the other model for that zip. Folders are the move names the game looks up. One pose per PNG.", 16, Color(1, 1, 1, 0.62), 6)
	y += 150
	_button(B, Rect2(x, y, side.size.x - 56, 64), "copy", "COPY THE ORDER")
	y += 80
	_button(B, Rect2(x, y, side.size.x - 56, 64), "zip", "UPLOAD ZIP")
	y += 80
	_button(B, Rect2(x, y, side.size.x - 56, 64), "images", "UPLOAD PNGS")
	y += 80
	_button(B, Rect2(x, y, side.size.x - 56, 64), "folder", "UPLOAD A FOLDER")
	y += 88
	if not _staged_moves().is_empty():
		_button(B, Rect2(x, y, side.size.x - 56, 56), "to_review", "PREVIEW WHAT IS STAGED")
	if note != "":
		UiKit.text(self, B, Vector2(960, 980), note, 18, Color(1.0, 0.75, 0.4), 1, 3)
	UiKit.text(self, B, Vector2(960, 1048),
		"ENTER  upload zip     LEFT  copy     RIGHT  pngs     UP  folder     DOWN  edit the write-up     BACK  questions",
		16, Color(1, 1, 1, 0.45), 1, 3)


func _draw_review(F: Font, B: Font) -> void:
	UiKit.gold_text(self, F, Vector2(960, 72), "PREVIEW EVERY MOVE", 48, 1, 0.65)
	var rows := _staged_moves()
	var seen_n := 0
	for row in rows:
		if bool(row.get("seen", false)):
			seen_n += 1
	UiKit.text(self, B, Vector2(960, 112), "Watched %d / %d. Nothing here is in the game until you add it." % [seen_n, rows.size()], 18, Color(1, 1, 1, 0.6), 1, 2)
	var list_r := Rect2(36, 146, 440, 740)
	var stage_r := Rect2(496, 146, 900, 740)
	var info_r := Rect2(1416, 146, 468, 740)
	UiKit.glass(self, UiKit.cut_plate(list_r, 12), Color(0.04, 0.05, 0.08), 0.92, Color(1, 1, 1, 0.12), 1.2)
	UiKit.glass(self, UiKit.cut_plate(stage_r, 12), Color(0.04, 0.05, 0.08), 0.94, UiKit.alpha(UiKit.GOLD, 0.45), 1.4)
	UiKit.glass(self, UiKit.cut_plate(info_r, 12), Color(0.04, 0.05, 0.08), 0.92, Color(1, 1, 1, 0.12), 1.2)
	var scroll := _move_scroll(rows.size())
	for vis in range(MOVE_VIEW):
		var i := scroll + vis
		if i >= rows.size():
			break
		var row: Dictionary = rows[i]
		var on := i == move_i
		var rr := Rect2(list_r.position.x + 16, list_r.position.y + 16 + vis * MOVE_ROW, list_r.size.x - 32, MOVE_ROW - 8)
		_hit("move:" + String(row.get("key", "")), rr, true)
		var edge := UiKit.GOLD if on else Color(1, 1, 1, 0.1)
		UiKit.glass(self, UiKit.cut_plate(rr, 8), Color(0.08, 0.08, 0.12), 0.95 if on else 0.55, edge, 2.0 if on else 1.0)
		var mark := "NEW"
		var col := Color(1, 1, 1, 0.45)
		if bool(row.get("in_game", false)):
			mark = "IN GAME"
			col = Color(0.55, 0.95, 0.7)
		elif not bool(row.get("kept", true)):
			mark = "SKIP"
			col = Color(1.0, 0.55, 0.45)
		elif bool(row.get("seen", false)):
			mark = "SEEN"
			col = Color(1.0, 0.86, 0.5)
		UiKit.text(self, B, Vector2(rr.position.x + 16, rr.position.y + 24), String(row.get("label", "")), 20, Color(1, 1, 1) if on else Color(1, 1, 1, 0.8), 0, 2)
		UiKit.text(self, B, Vector2(rr.position.x + 16, rr.position.y + 46), "%s    %d cels    %s" % [String(row.get("key", "")), int(row.get("staged", 0)), mark], 14, col, 0, 2)
	var current := _current_staged()
	var preview := Rect2(stage_r.position.x + 24, stage_r.position.y + 20, stage_r.size.x - 48, 520)
	if cels.is_empty():
		UiKit.text(self, B, preview.position + preview.size * 0.5, "No drawing", 22, Color(1, 1, 1, 0.4), 1, 2)
	else:
		var tex: Texture2D = cels[cel_i]
		var sz := tex.get_size()
		var fit := minf((preview.size.x - 20) / maxf(sz.x, 1), (preview.size.y - 20) / maxf(sz.y, 1))
		var drawn := sz * fit
		var dest := Rect2(preview.position + (preview.size - drawn) * 0.5, drawn)
		draw_texture_rect(tex, dest, false)
		var gy := dest.position.y + dest.size.y * (430.0 / 512.0)
		draw_line(Vector2(dest.position.x, gy), Vector2(dest.end.x, gy), Color(1, 0.86, 0.4, 0.35), 1.0)
		UiKit.text(self, B, Vector2(preview.position.x, preview.end.y - 8), "Cel %d / %d" % [cel_i + 1, cels.size()], 16, Color(1, 1, 1, 0.7), 0, 2)
	var film := Rect2(stage_r.position.x + 24, stage_r.position.y + 560, stage_r.size.x - 48, 150)
	_draw_film(film)
	var ix := info_r.position.x + 24
	var iy := info_r.position.y + (118.0 if drop_mode else 36.0)
	if drop_mode:
		UiKit.text(self, B, Vector2(ix, info_r.position.y + 28), "NAME", 16, UiKit.GOLD, 0, 2)
	UiKit.text(self, B, Vector2(ix, iy), String(current.get("label", "Move")), 28, Color(1, 1, 1), 0, 2)
	iy += 28
	var folder := "%s/00.png" % String(current.get("key", ""))
	UiKit.text(self, B, Vector2(ix, iy + 8), folder, 16, UiKit.GOLD, 0, 2)
	iy += 36
	var cmd := String(current.get("command", ""))
	if cmd != "":
		UiKit.text(self, B, Vector2(ix, iy), cmd, 18, Color(1, 1, 1, 0.8), 0, 2)
		iy += 28
	iy = _wrap(B, ix, iy, info_r.size.x - 48, String(current.get("action", "")), 16, Color(1, 1, 1, 0.78), 10)
	iy += 18
	var warns: Array = cast.get("warnings", []) if cast.get("warnings", []) is Array else []
	if not warns.is_empty():
		UiKit.text(self, B, Vector2(ix, iy), "CHECK", 14, Color(1.0, 0.75, 0.4), 0, 2)
		iy += 8
		for i in range(mini(4, warns.size())):
			iy = _wrap(B, ix, iy, info_r.size.x - 48, String(warns[i]), 14, Color(1.0, 0.75, 0.4, 0.9), 2)
			iy += 6
	var unmatched: Array = cast.get("unmatched", []) if cast.get("unmatched", []) is Array else []
	if not unmatched.is_empty():
		iy += 8
		UiKit.text(self, B, Vector2(ix, iy), "NOT A MOVE", 14, Color(1.0, 0.5, 0.4), 0, 2)
		iy += 8
		for i in range(mini(3, unmatched.size())):
			iy = _wrap(B, ix, iy, info_r.size.x - 48, String(unmatched[i]), 14, Color(1, 1, 1, 0.55), 1)
			iy += 4
	var bar_y := 906.0
	_button(B, Rect2(36, bar_y, 280, 58), "skip", "SKIP THIS")
	_button(B, Rect2(332, bar_y, 280, 58), "keep", "KEEP THIS")
	_button(B, Rect2(628, bar_y, 420, 58), "add_one", "ADD THIS MOVE")
	var all_r := Rect2(1064, bar_y, 820, 58)
	var ready := _all_seen()
	_hit("add_all", all_r, true)
	UiKit.glass(self, UiKit.cut_plate(all_r, 10), Color(0.08, 0.07, 0.04), 0.95 if ready else 0.55, UiKit.GOLD if ready else Color(1, 1, 1, 0.15), 2.0 if ready else 1.0)
	UiKit.text(self, B, Vector2(all_r.position.x + 24, all_r.position.y + 38), "ADD EVERY KEPT MOVE", 22, Color(1, 1, 1) if ready else Color(1, 1, 1, 0.4), 0, 2)
	if note != "":
		UiKit.text(self, B, Vector2(960, 1004), note, 16, Color(1.0, 0.75, 0.4), 1, 3)
	UiKit.text(self, B, Vector2(960, 1048),
		"UP DOWN  next move     LEFT  skip     RIGHT  keep     ENTER  add this one     BACK  %s" % ("upload" if drop_mode else "the order"),
		16, Color(1, 1, 1, 0.45), 1, 3)


func _draw_film(film: Rect2) -> void:
	if cels.is_empty():
		return
	var gap := 8.0
	var n := cels.size()
	var tw := minf(72.0, (film.size.x - gap * float(n - 1)) / float(n))
	var total := tw * n + gap * float(n - 1)
	var x := film.position.x + maxf(0.0, (film.size.x - total) * 0.5)
	for i in range(n):
		var tex: Texture2D = cels[i]
		var r := Rect2(x, film.position.y + 8, tw, tw)
		if i == cel_i:
			draw_rect(r.grow(2), UiKit.GOLD)
		var sz := tex.get_size()
		var fit := minf(r.size.x / maxf(sz.x, 1), r.size.y / maxf(sz.y, 1))
		var d := sz * fit
		draw_texture_rect(tex, Rect2(r.position + (r.size - d) * 0.5, d), false)
		x += tw + gap


func _plate(B: Font, r: Rect2, index: int, label: String, value: String) -> void:
	var on := cursor == index
	UiKit.glass(self, UiKit.cut_plate(r, 12), Color(0.05, 0.05, 0.09), 0.94 if on else 0.72, UiKit.GOLD if on else Color(1, 1, 1, 0.12), 2.0 if on else 1.0)
	UiKit.text(self, B, Vector2(r.position.x + 28, r.position.y + 28), label, 16, UiKit.GOLD if on else Color(1, 1, 1, 0.45), 0, 2)
	if value != "":
		UiKit.text(self, B, Vector2(r.position.x + 28, r.position.y + 58), value, 22, Color(1, 1, 1, 0.9), 0, 2)
	if index == 5:
		_hit("write", r, true)
	elif index == 3:
		_hit("style", r, true)
	elif index == 4:
		_hit("color", r, true)


func _button(B: Font, r: Rect2, id: String, label: String) -> void:
	_hit(id, r, true)
	UiKit.glass(self, UiKit.cut_plate(r, 10), Color(0.07, 0.07, 0.1), 0.94, Color(1, 1, 1, 0.2), 1.4)
	UiKit.text(self, B, Vector2(r.position.x + 22, r.position.y + r.size.y * 0.62), label, 22, Color(1, 1, 1), 0, 2)


func _hit(id: String, r: Rect2, active: bool) -> void:
	if active:
		hits.append({"id": id, "rect": r})


func _ask_rects() -> Array:
	var y := 150.0
	var name_r := Rect2(160, y, 1600, 100)
	y = name_r.end.y + 16.0
	var concept_r := Rect2(160, y, 1600, 168)
	y = concept_r.end.y + 16.0
	var fight_r := Rect2(160, y, 1600, 116)
	y = fight_r.end.y + 16.0
	var style_r := Rect2(160, y, 1600, 84)
	y = style_r.end.y + 16.0
	var color_r := Rect2(160, y, 1600, 76)
	y = color_r.end.y + 16.0
	var write_r := Rect2(160, y, 1600, 72)
	return [name_r, concept_r, fight_r, style_r, color_r, write_r]


func _ask_field_at(pos: Vector2) -> int:
	if stage != "ask":
		return -1
	var rects := _ask_rects()
	for i in range(mini(3, rects.size())):
		var r: Rect2 = rects[i]
		if r.has_point(pos):
			return i
	return -1


func _style_line() -> String:
	if styles.is_empty():
		return "No styles loaded."
	var row: Dictionary = styles[style_i]
	var blurb := String(row.get("blurb", ""))
	if blurb.length() > 72:
		blurb = blurb.substr(0, 72) + "…"
	return "%s    %s" % [String(row.get("class", "")).to_upper(), blurb]


func _counts() -> Vector2i:
	var moves: Array = cast.get("moves", []) if cast.get("moves", []) is Array else []
	var cels_n := 0
	for row in moves:
		if row is Dictionary:
			cels_n += int(row.get("cels", 0))
	return Vector2i(moves.size(), cels_n)


func _staged_moves() -> Array:
	var out: Array = []
	var moves: Array = cast.get("moves", []) if cast.get("moves", []) is Array else []
	for row in moves:
		if row is Dictionary and int(row.get("staged", 0)) > 0:
			out.append(row)
	return out


func _current_staged() -> Dictionary:
	var rows := _staged_moves()
	if rows.is_empty():
		return {}
	move_i = clampi(move_i, 0, rows.size() - 1)
	return rows[move_i]


func _all_seen() -> bool:
	var rows := _staged_moves()
	if rows.is_empty():
		return false
	for row in rows:
		if not bool(row.get("seen", false)):
			return false
	return true


func _move_scroll(n: int) -> int:
	if n <= MOVE_VIEW:
		move_scroll = 0
		return 0
	move_scroll = clampi(move_i - 3, 0, n - MOVE_VIEW)
	return move_scroll


func _follow_move() -> void:
	var n := _staged_moves().size()
	if n > MOVE_VIEW:
		move_scroll = clampi(move_i - 3, 0, n - MOVE_VIEW)


func _wrap(B: Font, x: float, y: float, w: float, text: String, size: int, col: Color, max_lines: int) -> float:
	var lines := UiKit.wrap_words(B, text, size, w)
	var n := mini(max_lines, lines.size())
	for i in range(n):
		UiKit.text(self, B, Vector2(x, y + float(size + 6)), String(lines[i]), size, col, 0, 2)
		y += float(size + 6)
	return y


func _build_edits() -> void:
	name_edit = LineEdit.new()
	name_edit.placeholder_text = "Fighter name"
	name_edit.max_length = 48
	name_edit.caret_blink = true
	name_edit.context_menu_enabled = true
	name_edit.middle_mouse_paste_enabled = true
	name_edit.mouse_filter = Control.MOUSE_FILTER_STOP
	name_edit.z_index = 4
	_style_edit(name_edit)
	name_edit.focus_entered.connect(func() -> void: cursor = 0)
	name_edit.text_changed.connect(func(t: String) -> void: name_text = t)
	name_edit.text_submitted.connect(func(_t: String) -> void:
		if drop_mode:
			_save_name()
		else:
			cursor = 1
			concept_edit.grab_focus()
	)
	name_edit.focus_exited.connect(func() -> void:
		if drop_mode and visible:
			_save_name()
	)
	add_child(name_edit)
	concept_edit = TextEdit.new()
	concept_edit.placeholder_text = "Body, face, costume, weapon. What must stay the same in every drawing."
	concept_edit.wrap_mode = TextEdit.LINE_WRAPPING_BOUNDARY
	concept_edit.mouse_filter = Control.MOUSE_FILTER_STOP
	concept_edit.z_index = 4
	_style_edit(concept_edit)
	concept_edit.focus_entered.connect(func() -> void: cursor = 1)
	concept_edit.text_changed.connect(func() -> void:
		var t := concept_edit.text
		if t.length() > CONCEPT_MAX:
			t = t.substr(0, CONCEPT_MAX)
			concept_edit.text = t
		concept = t
	)
	add_child(concept_edit)
	fight_edit = TextEdit.new()
	fight_edit.placeholder_text = "Optional. Signature motion, how a punch should look like them."
	fight_edit.wrap_mode = TextEdit.LINE_WRAPPING_BOUNDARY
	fight_edit.mouse_filter = Control.MOUSE_FILTER_STOP
	fight_edit.z_index = 4
	_style_edit(fight_edit)
	fight_edit.focus_entered.connect(func() -> void: cursor = 2)
	fight_edit.text_changed.connect(func() -> void:
		var t := fight_edit.text
		if t.length() > FIGHT_MAX:
			t = t.substr(0, FIGHT_MAX)
			fight_edit.text = t
		fight = t
	)
	add_child(fight_edit)
	prompt_edit = TextEdit.new()
	prompt_edit.editable = false
	prompt_edit.wrap_mode = TextEdit.LINE_WRAPPING_BOUNDARY
	prompt_edit.context_menu_enabled = true
	prompt_edit.scroll_smooth = true
	prompt_edit.mouse_filter = Control.MOUSE_FILTER_STOP
	_style_edit(prompt_edit)
	add_child(prompt_edit)
	_sync_edits()


func _style_edit(ctrl: Control) -> void:
	var normal := StyleBoxFlat.new()
	normal.bg_color = Color(0.03, 0.04, 0.07, 0.94)
	normal.border_width_left = 1
	normal.border_width_top = 1
	normal.border_width_right = 1
	normal.border_width_bottom = 1
	normal.border_color = Color(1, 1, 1, 0.16)
	normal.content_margin_left = 10
	normal.content_margin_right = 10
	normal.content_margin_top = 4
	normal.content_margin_bottom = 4
	var focus: StyleBoxFlat = normal.duplicate()
	focus.border_color = UiKit.GOLD
	focus.bg_color = Color(0.05, 0.05, 0.08, 0.96)
	if ctrl is LineEdit:
		ctrl.add_theme_stylebox_override("normal", normal)
		ctrl.add_theme_stylebox_override("focus", focus)
		ctrl.add_theme_color_override("font_color", Color.WHITE)
		ctrl.add_theme_color_override("font_placeholder_color", Color(1, 1, 1, 0.35))
		ctrl.add_theme_font_size_override("font_size", 22)
	elif ctrl is TextEdit:
		ctrl.add_theme_stylebox_override("normal", normal)
		ctrl.add_theme_stylebox_override("focus", focus)
		ctrl.add_theme_color_override("font_color", Color.WHITE)
		ctrl.add_theme_color_override("font_placeholder_color", Color(1, 1, 1, 0.35))
		ctrl.add_theme_font_size_override("font_size", 18)


func _place_edits() -> void:
	if name_edit == null:
		return
	var rects := _ask_rects()
	var show_ask := visible and stage == "ask"
	var show_name := show_ask or _drop_name_open()
	name_edit.visible = show_name
	concept_edit.visible = show_ask
	fight_edit.visible = show_ask
	prompt_edit.visible = visible and stage == "brief"
	if show_ask:
		var name_r: Rect2 = rects[0]
		name_edit.position = name_r.position + Vector2(24, 44)
		name_edit.size = Vector2(name_r.size.x - 48, 40)
		var concept_r: Rect2 = rects[1]
		concept_edit.position = concept_r.position + Vector2(24, 44)
		concept_edit.size = Vector2(concept_r.size.x - 48, concept_r.size.y - 58)
		var fight_r: Rect2 = rects[2]
		fight_edit.position = fight_r.position + Vector2(24, 44)
		fight_edit.size = Vector2(fight_r.size.x - 48, fight_r.size.y - 58)
	elif show_name:
		var drop_r := _drop_name_rect()
		name_edit.position = drop_r.position
		name_edit.size = drop_r.size
	if prompt_edit.visible:
		prompt_edit.position = Vector2(68, 176)
		prompt_edit.size = Vector2(1140, 710)


func _sync_edits() -> void:
	_place_edits()
	if name_edit == null:
		return
	if name_edit.text != name_text:
		name_edit.text = name_text
	if concept_edit.text != concept:
		concept_edit.text = concept
	if fight_edit.text != fight:
		fight_edit.text = fight
	var prompt := String(cast.get("prompt", ""))
	if prompt_edit.text != prompt:
		prompt_edit.text = prompt
	var keep_name := visible and (stage == "ask" or _drop_name_open())
	if not keep_name and name_edit.has_focus():
		name_edit.release_focus()
	if not visible or stage != "ask":
		if concept_edit.has_focus():
			concept_edit.release_focus()
		if fight_edit.has_focus():
			fight_edit.release_focus()


func _focus_ask() -> void:
	if name_edit == null:
		return
	match cursor:
		0:
			name_edit.grab_focus()
		1:
			concept_edit.grab_focus()
		2:
			fight_edit.grab_focus()
		_:
			_release_ask_focus()


func _release_ask_focus() -> void:
	if name_edit != null and name_edit.has_focus():
		name_edit.release_focus()
	if concept_edit != null and concept_edit.has_focus():
		concept_edit.release_focus()
	if fight_edit != null and fight_edit.has_focus():
		fight_edit.release_focus()


func _typing() -> bool:
	return (name_edit != null and name_edit.has_focus()) or (concept_edit != null and concept_edit.has_focus()) or (fight_edit != null and fight_edit.has_focus()) or (prompt_edit != null and prompt_edit.has_focus())


func _palette() -> Array:
	return (PRESETS[preset_i] as Array).duplicate()


func _style_id() -> String:
	if styles.is_empty():
		return ""
	return String(styles[style_i].get("id", ""))


func _body() -> Dictionary:
	return {
		"display_name": name_text.strip_edges(),
		"concept": concept.strip_edges(),
		"fight": fight.strip_edges(),
		"template_id": _style_id(),
		"palette": _palette(),
	}


func _write_brief(update: bool) -> void:
	if busy:
		return
	if name_text.strip_edges() == "":
		note = "Give them a name."
		cursor = 0
		return
	if concept.strip_edges().length() < 10:
		note = "Say who they are. Ten characters at least."
		cursor = 1
		return
	if _style_id() == "":
		note = "Pick a fighting style."
		return
	note = "Writing the order…"
	prefer_brief = true
	if update or cast_id != "":
		_post("/api/commission/%s/brief" % cast_id, _body())
	else:
		_post("/api/commission", _body())


func _copy_prompt() -> void:
	var text := String(cast.get("prompt", ""))
	if text == "":
		note = "Write the order first."
		return
	DisplayServer.clipboard_set(text)
	note = "Copied. Paste it to the other model and ask for the zip."


func _drop_name_open() -> bool:
	return visible and drop_mode and stage in ["intake", "review"]


func _drop_name_rect() -> Rect2:
	if stage == "review":
		return Rect2(1440, 178, 420, 40)
	return Rect2(184, 194, 1552, 40)


func _save_name() -> void:
	var next := name_text.strip_edges()
	if next == "" or next == saved_name:
		return
	if cast_id == "":
		saved_name = next
		return
	if busy:
		return
	_post("/api/commission/%s/name" % cast_id, {"display_name": next})


func _pick(kind: String) -> void:
	if cast_id == "" and not drop_mode:
		note = "Write the order first."
		return
	if dialog == null:
		dialog = FileDialog.new()
		dialog.access = FileDialog.ACCESS_FILESYSTEM
		dialog.file_selected.connect(_on_one_file)
		dialog.files_selected.connect(_on_many_files)
		dialog.dir_selected.connect(_on_dir)
		add_child(dialog)
	dialog.set_meta("kind", kind)
	if kind == "zip":
		dialog.file_mode = FileDialog.FILE_MODE_OPEN_FILE
		dialog.filters = PackedStringArray(["*.zip ; Sprite zip"])
		dialog.title = "Upload the sprite zip"
	elif kind == "images":
		dialog.file_mode = FileDialog.FILE_MODE_OPEN_FILES
		dialog.filters = PackedStringArray(["*.png ; Sprite PNGs"])
		dialog.title = "Upload PNGs named idle_00.png and so on"
	else:
		dialog.file_mode = FileDialog.FILE_MODE_OPEN_DIR
		dialog.filters = PackedStringArray([])
		dialog.title = "Upload the folder of move folders"
	dialog.popup_centered(Vector2i(1100, 680))


func _on_one_file(path: String) -> void:
	if dialog == null or String(dialog.get_meta("kind", "")) != "zip":
		return
	_ingest([path], "zip")


func _on_many_files(paths: PackedStringArray) -> void:
	if dialog == null or String(dialog.get_meta("kind", "")) != "images":
		return
	var list: Array = []
	for p in paths:
		list.append(String(p))
	_ingest(list, "images")


func _on_dir(path: String) -> void:
	if dialog == null or String(dialog.get_meta("kind", "")) != "folder":
		return
	_ingest([path], "folder")


func _ingest(paths: Array, kind: String) -> void:
	if busy or paths.is_empty():
		return
	if drop_mode and cast_id == "":
		pending_paths = paths.duplicate()
		pending_kind = kind
		note = "Opening a slot for these pictures…"
		_post("/api/commission/drop", {"display_name": name_text.strip_edges(), "template_id": _style_id()})
		return
	note = "Reading the pictures…"
	_post("/api/commission/%s/ingest" % cast_id, {"paths": paths, "kind": kind})


func _sync_play() -> void:
	var row := _current_staged()
	var key := String(row.get("key", ""))
	var frames: Array = row.get("frames", []) if row.get("frames", []) is Array else []
	var sig := key + ":" + str(frames.size())
	if sig == shown_sig:
		_mark_seen(key)
		return
	shown_sig = sig
	cels = []
	cel_i = 0
	cel_wait = 0.0
	for fr in frames:
		var img := _load_png(String(fr))
		if img != null:
			cels.append(ImageTexture.create_from_image(img))
	if key != "":
		_mark_seen(key)


func _mark_seen(key: String) -> void:
	if key == "" or cast_id == "":
		return
	var rows: Array = cast.get("moves", []) if cast.get("moves", []) is Array else []
	var already := false
	for row in rows:
		if row is Dictionary and String(row.get("key", "")) == key:
			already = bool(row.get("seen", false))
			row["seen"] = true
			break
	if already or seen_queue.has(key):
		return
	seen_queue.append(key)
	_pump_seen()


func _pump_seen() -> void:
	if quiet_busy or seen_queue.is_empty() or cast_id == "":
		return
	quiet_busy = true
	var key := String(seen_queue.pop_front())
	inflight_seen = key
	var headers := PackedStringArray(["Content-Type: application/json"])
	http_quiet.request(
		"http://127.0.0.1:%d/api/commission/%s/seen" % [ForgeAccess.PORT, cast_id],
		headers,
		HTTPClient.METHOD_POST,
		JSON.stringify({"clip": key})
	)


func _on_quiet(result: int, code: int, _headers: PackedStringArray, body: PackedByteArray) -> void:
	quiet_busy = false
	if result != HTTPRequest.RESULT_SUCCESS or code >= 400:
		var rows: Array = cast.get("moves", []) if cast.get("moves", []) is Array else []
		for row in rows:
			if row is Dictionary and String(row.get("key", "")) == inflight_seen:
				row["seen"] = false
				break
		var parsed = JSON.parse_string(body.get_string_from_utf8())
		if parsed is Dictionary and String(parsed.get("error", "")) != "":
			note = String(parsed.get("error", ""))
		else:
			note = "Could not record that you watched this move."
	inflight_seen = ""
	_pump_seen()
	queue_redraw()


func _keep_current(keep: bool) -> void:
	var row := _current_staged()
	var key := String(row.get("key", ""))
	if key == "" or busy:
		return
	row["kept"] = keep
	note = "Kept." if keep else "Skipped. It stays out of the game."
	_post("/api/commission/%s/keep" % cast_id, {"clip": key, "keep": keep})


func _add_current() -> void:
	var row := _current_staged()
	var key := String(row.get("key", ""))
	if key == "":
		note = "Nothing staged on this move."
		return
	if not bool(row.get("seen", false)):
		note = "Let it play once, then add it."
		return
	if not bool(row.get("kept", true)):
		note = "This move is skipped. Keep it first."
		return
	note = "Adding this move…"
	_post("/api/commission/%s/commit" % cast_id, {"clips": [key]})


func _add_all() -> void:
	if not _all_seen():
		note = "Open every move in the list first. Each one plays before the set can go in."
		return
	note = "Adding the kept moves…"
	_post("/api/commission/%s/commit-kept" % cast_id, {})


func _continue_last() -> void:
	if continue_id == "":
		return
	note = "Opening the last order…"
	_post_get("/api/commission/" + continue_id)


func _post(path: String, body: Dictionary) -> void:
	if busy:
		return
	busy = true
	var headers := PackedStringArray(["Content-Type: application/json"])
	var raw := JSON.stringify(body)
	http.request("http://127.0.0.1:%d%s" % [ForgeAccess.PORT, path], headers, HTTPClient.METHOD_POST, raw)


func _post_get(path: String) -> void:
	if busy:
		return
	busy = true
	http.request("http://127.0.0.1:%d%s" % [ForgeAccess.PORT, path], PackedStringArray(), HTTPClient.METHOD_GET, "")


func _on_http(result: int, code: int, _headers: PackedStringArray, body: PackedByteArray) -> void:
	busy = false
	var parsed = JSON.parse_string(body.get_string_from_utf8())
	if result != HTTPRequest.RESULT_SUCCESS or code >= 400 or not parsed is Dictionary:
		prefer_brief = false
		pending_paths = []
		pending_kind = ""
		var err := "Forge did not answer. Run tools\\start_forge_local.bat and leave it open."
		if parsed is Dictionary and String(parsed.get("error", "")) != "":
			err = String(parsed.get("error", ""))
		elif code >= 400:
			err = "Forge returned error %d." % code
		note = err
		queue_redraw()
		return
	_apply_cast(parsed)
	queue_redraw()


func _apply_cast(parsed: Dictionary) -> void:
	cast = parsed
	cast_id = String(parsed.get("id", cast_id))
	var mold := String(parsed.get("mold", ""))
	if mold != "":
		drop_mode = mold == "drop"
	var typed_name := name_text.strip_edges()
	var incoming_name := String(parsed.get("display_name", ""))
	if incoming_name != "":
		name_text = incoming_name
		saved_name = incoming_name
	elif drop_mode:
		name_text = typed_name
	if not drop_mode:
		if String(parsed.get("concept", "")) != "":
			concept = String(parsed.get("concept", ""))
		fight = String(parsed.get("fight", fight))
	var tid := String(parsed.get("template_id", ""))
	for i in range(styles.size()):
		if String(styles[i].get("id", "")) == tid:
			style_i = i
			break
	_remember()
	if drop_mode and not pending_paths.is_empty():
		var paths := pending_paths.duplicate()
		var kind := pending_kind
		pending_paths = []
		pending_kind = ""
		note = String(parsed.get("message", ""))
		if typed_name != "" and typed_name != incoming_name:
			name_text = typed_name
		_sync_edits()
		_ingest(paths, kind)
		return
	var state := String(parsed.get("state", ""))
	var staged_n := int(parsed.get("staged_moves", 0))
	if drop_mode:
		if staged_n > 0 and (stage != "intake" or state == "review" or state == "in_game"):
			stage = "review"
			_sync_play()
		elif staged_n == 0 and stage != "review":
			stage = "intake"
		prefer_brief = false
		note = String(parsed.get("message", ""))
		if typed_name != "" and typed_name != incoming_name:
			name_text = typed_name
		_sync_edits()
		if typed_name != "" and typed_name != incoming_name:
			_save_name()
		return
	if prefer_brief and String(parsed.get("prompt", "")) != "":
		stage = "brief"
	elif staged_n > 0 and (state == "review" or state == "in_game"):
		stage = "review"
		_sync_play()
	elif String(parsed.get("prompt", "")) != "":
		stage = "brief"
	prefer_brief = false
	note = String(parsed.get("message", ""))
	_sync_edits()


func _remember() -> void:
	var f := FileAccess.open(LAST_PATH, FileAccess.WRITE)
	if f == null:
		return
	f.store_string(JSON.stringify({"id": cast_id, "name": name_text}))
	continue_id = cast_id
	continue_name = name_text if name_text.strip_edges() != "" else "Last upload"


func _load_last() -> void:
	if not FileAccess.file_exists(LAST_PATH):
		return
	var f := FileAccess.open(LAST_PATH, FileAccess.READ)
	if f == null:
		return
	var parsed = JSON.parse_string(f.get_as_text())
	if parsed is Dictionary:
		continue_id = String(parsed.get("id", ""))
		continue_name = String(parsed.get("name", "Last fighter"))


func _load_png(path: String) -> Image:
	var user := path if path.begins_with("user://") else "user://" + path
	var f := FileAccess.open(user, FileAccess.READ)
	if f:
		var buf := f.get_buffer(int(f.get_length()))
		f.close()
		var img := Image.new()
		if img.load_png_from_buffer(buf) == OK:
			return img
	return Image.load_from_file(ProjectSettings.globalize_path(user))


func _blip() -> void:
	if sfx:
		sfx.play("blip", -8.0)
