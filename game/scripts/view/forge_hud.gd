class_name ForgeHud
extends CanvasLayer
## Always-on factory status, bottom-left. Click opens Create Fighter.

signal open_forge(job_id: String)

const W := 320.0
const PAD := 16.0
const MIN_H := 40.0
const EXP_H := 118.0
const TOAST_H := 46.0

var http: HTTPRequest
var busy := false
var jobs: Array = []
var sd: Dictionary = {}
var avg_draw := 8.0
var minimized := false
var poll := 0.0
var seen: Dictionary = {}
var toasts: Array = []
var hover := false
var chip: Chip

class Chip extends Control:
	var hud
	func _ready() -> void:
		mouse_filter = Control.MOUSE_FILTER_STOP
	func _gui_input(ev: InputEvent) -> void:
		if hud:
			hud._on_chip_input(ev)
	func _draw() -> void:
		if hud:
			hud.paint(self)


func _ready() -> void:
	layer = 40
	process_mode = Node.PROCESS_MODE_ALWAYS
	_load_pref()
	chip = Chip.new()
	chip.hud = self
	add_child(chip)
	http = HTTPRequest.new()
	http.timeout = 4.0
	add_child(http)
	http.request_completed.connect(_on_http)
	_layout()
	if not get_viewport().size_changed.is_connected(_layout):
		get_viewport().size_changed.connect(_layout)


func _load_pref() -> void:
	var data: Dictionary = {}
	if FileAccess.file_exists("user://forge_hud.json"):
		var f := FileAccess.open("user://forge_hud.json", FileAccess.READ)
		if f:
			var parsed = JSON.parse_string(f.get_as_text())
			if parsed is Dictionary:
				data = parsed
	minimized = bool(data.get("minimized", false))


func _save_pref() -> void:
	var f := FileAccess.open("user://forge_hud.json", FileAccess.WRITE)
	if f:
		f.store_string(JSON.stringify({"minimized": minimized}))


func _layout() -> void:
	_place()
	if chip:
		chip.queue_redraw()


func _process(delta: float) -> void:
	poll += delta
	var i := 0
	while i < toasts.size():
		toasts[i]["age"] = float(toasts[i].get("age", 0.0)) + delta
		if float(toasts[i]["age"]) > 6.0:
			toasts.remove_at(i)
		else:
			i += 1
	if poll >= 0.4 and not busy and http:
		poll = 0.0
		busy = true
		http.request("http://127.0.0.1:%d/api/hud" % ForgeAccess.PORT, PackedStringArray(), HTTPClient.METHOD_GET, "")
	_place()
	if chip:
		chip.queue_redraw()


func _on_http(result: int, code: int, _headers: PackedStringArray, body: PackedByteArray) -> void:
	busy = false
	if result != HTTPRequest.RESULT_SUCCESS or code >= 400:
		return
	var data = JSON.parse_string(body.get_string_from_utf8())
	if not data is Dictionary:
		return
	sd = data.get("sd", {}) if data.get("sd", {}) is Dictionary else {}
	avg_draw = float(data.get("avg_draw_sec", avg_draw))
	var next: Array = data.get("jobs", []) if data.get("jobs", []) is Array else []
	_note_changes(next)
	jobs = next
	_place()


func _note_changes(next: Array) -> void:
	var now_ids := {}
	for row in next:
		if not row is Dictionary:
			continue
		var id := String(row.get("id", ""))
		if id == "":
			continue
		now_ids[id] = true
		var st := String(row.get("state", ""))
		var prev := String(seen.get(id, ""))
		if st == prev:
			continue
		seen[id] = st
		if prev == "":
			continue
		var name := String(row.get("display_name", id))
		if st == "awaiting_design_approval":
			_toast("%s needs approval" % name, Color(1.0, 0.86, 0.45))
		elif st == "ready" or (bool(row.get("playable", false)) and prev != "ready"):
			_toast("%s is ready" % name, Color(0.55, 0.95, 0.62))
		elif st == "failed":
			_toast("%s failed" % name, Color(1.0, 0.45, 0.4))
		elif st == "cancelled":
			_toast("%s stopped" % name, Color(1.0, 0.55, 0.45))


func _toast(text: String, col: Color) -> void:
	toasts.append({"text": text, "col": col, "age": 0.0})


func _visible_jobs() -> Array:
	var out: Array = []
	for row in jobs:
		if not row is Dictionary:
			continue
		var st := String(row.get("state", ""))
		if st == "cancelled":
			continue
		if st == "ready" and bool(row.get("complete", false)):
			var age := _job_age_sec(row)
			if age > 90.0:
				continue
		out.append(row)
	return out


func _job_age_sec(row: Dictionary) -> float:
	var raw := String(row.get("updated", ""))
	if raw == "":
		return 0.0
	var t := Time.get_unix_time_from_datetime_string(raw)
	if t <= 0:
		return 0.0
	return float(Time.get_unix_time_from_system()) - t


func _primary() -> Dictionary:
	var vis := _visible_jobs()
	if vis.is_empty():
		return {}
	for row in vis:
		if bool(row.get("running", false)):
			return row
	for row in vis:
		var st := String(row.get("state", ""))
		if st == "awaiting_design_approval":
			return row
	return vis[0]


func _toast_h() -> float:
	return TOAST_H + 8.0 if not toasts.is_empty() else 0.0


func _body_h() -> float:
	if _visible_jobs().is_empty():
		return 0.0
	return MIN_H if minimized else EXP_H


func _on_create_fighter() -> bool:
	var p := get_parent()
	return p != null and p.get("forge") != null


func _place() -> void:
	if chip == null:
		return
	var vis := _visible_jobs()
	var show := (not vis.is_empty() or not toasts.is_empty()) and not _on_create_fighter()
	chip.visible = show
	chip.mouse_filter = Control.MOUSE_FILTER_STOP if show else Control.MOUSE_FILTER_IGNORE
	var h := _body_h() + _toast_h()
	if vis.is_empty() and not toasts.is_empty():
		h = TOAST_H
	chip.size = Vector2(W, h)
	chip.position = Vector2(PAD, 1080.0 - PAD - h)


func _toggle_rect() -> Rect2:
	return Rect2(chip.size.x - 34.0, _toast_h() + 6.0, 28.0, 26.0)


func _stop_rect() -> Rect2:
	var top := _toast_h()
	if minimized:
		return Rect2(W - 92.0, top + 6.0, 30.0, 24.0)
	return Rect2(W - 88.0, top + 34.0, 72.0, 28.0)


func _cancel_all() -> void:
	ForgeAccess.stop_gens()
	for row in jobs:
		if row is Dictionary:
			var st := String(row.get("state", ""))
			if st != "ready" and st != "failed":
				row["state"] = "cancelled"
				row["running"] = false
	_toast("All gens stopped", Color(1.0, 0.5, 0.4))
	_place()
	if chip:
		chip.queue_redraw()


func _on_chip_input(ev: InputEvent) -> void:
	if not ev is InputEventMouseButton:
		if ev is InputEventMouseMotion:
			hover = chip.get_local_mouse_position().x >= 0.0
			chip.queue_redraw()
		return
	var mb := ev as InputEventMouseButton
	if not mb.pressed or mb.button_index != MOUSE_BUTTON_LEFT:
		return
	var local := chip.get_local_mouse_position()
	if not _visible_jobs().is_empty() and _stop_rect().has_point(local):
		_cancel_all()
		chip.accept_event()
		return
	if _toggle_rect().has_point(local) and not _visible_jobs().is_empty():
		minimized = not minimized
		_save_pref()
		_place()
		chip.accept_event()
		return
	var job := _primary()
	open_forge.emit(String(job.get("id", "")))
	chip.accept_event()


func _live_pct(job: Dictionary) -> float:
	var units := maxf(float(int(job.get("clip_total", 0)) + 1), 1.0)
	var st := String(job.get("state", ""))
	var drawn := int(job.get("clip_done", 0))
	var img := 0.0
	if bool(sd.get("busy", false)) and st in ["designing", "generating_clips", "repairing", "queued"]:
		img = clampf(float(sd.get("pct", 0.0)) / 100.0, 0.0, 0.98)
	else:
		var started := float(job.get("draw_started", 0))
		var avg := float(job.get("avg_draw_sec", avg_draw))
		if started > 0.0 and avg > 0.2:
			img = clampf((Time.get_unix_time_from_system() - started) / avg, 0.0, 0.95)
	if st == "ready" or bool(job.get("complete", false)):
		return 100.0
	if st == "awaiting_design_approval":
		return 8.0 if units <= 1.0 else (100.0 / units)
	if st == "failed":
		return clampf(100.0 * (1.0 + drawn) / units, 0.0, 99.0)
	if st == "designing" or (st == "queued" and bool(job.get("running", false))):
		return clampf(100.0 * img / units, 0.0, 99.0)
	return clampf(100.0 * (1.0 + drawn + img) / units, 0.0, 99.4)


func _live_eta(job: Dictionary) -> String:
	var st := String(job.get("state", ""))
	if st == "awaiting_design_approval":
		return "waiting on you"
	if st == "failed":
		return "stopped"
	if st == "ready":
		return "done"
	var avg := float(job.get("avg_draw_sec", avg_draw))
	if avg < 0.4:
		avg = avg_draw
	var units := maxf(float(int(job.get("clip_total", 0)) + 1), 1.0)
	var pct := _live_pct(job)
	var remain := maxf(0.0, units * (1.0 - pct / 100.0))
	var eta := remain * avg
	if bool(sd.get("busy", false)):
		eta = maxf(0.0, float(sd.get("eta_sec", 0.0))) + maxf(0.0, remain - 1.0) * avg
	if eta < 1.0:
		return "<1s"
	if eta < 60.0:
		return "%ds" % int(eta)
	return "%dm %ds" % [int(int(eta) / 60), int(eta) % 60]


func paint(c: Control) -> void:
	var B := UiKit.body()
	var F := UiKit.display()
	var vis := _visible_jobs()
	var job := _primary()
	var top := 0.0
	if not toasts.is_empty():
		var t: Dictionary = toasts[toasts.size() - 1]
		var a := clampf(1.0 - float(t.get("age", 0.0)) / 6.0, 0.0, 1.0)
		var tr := Rect2(0.0, 0.0, W, TOAST_H)
		var col: Color = t.get("col", UiKit.GOLD)
		UiKit.glass(c, UiKit.cut_plate(tr, 10.0), Color(0.04, 0.05, 0.08), 0.92 * a, UiKit.alpha(col, 0.85 * a), 1.4)
		UiKit.text(c, B, Vector2(16, 30), String(t.get("text", "")), 16, UiKit.alpha(col, a), 0, 3)
		top = _toast_h()
	if vis.is_empty():
		return
	var r := Rect2(0, top, W, MIN_H if minimized else EXP_H)
	UiKit.glass(c, UiKit.cut_plate(r, 10.0), Color(0.03, 0.035, 0.07), 0.88, UiKit.alpha(UiKit.GOLD, 0.55 if hover else 0.35), 1.2)
	var name := String(job.get("display_name", "Forge"))
	if name == "":
		name = "Forge"
	var pct := _live_pct(job)
	var eta := _live_eta(job)
	var n := vis.size()
	if minimized:
		UiKit.text(c, B, Vector2(14, top + 26), "FORGE  %d%%   %s" % [int(pct), eta], 15, UiKit.GOLD_HI, 0, 2)
		if n > 1:
			UiKit.text(c, B, Vector2(W - 58, top + 26), "+%d" % (n - 1), 13, Color(1, 1, 1, 0.45), 2, 2)
		UiKit.text(c, B, Vector2(W - 78, top + 26), "X", 15, Color(1.0, 0.45, 0.38), 2, 2)
		UiKit.text(c, B, Vector2(W - 12, top + 26), "+", 16, Color(1, 1, 1, 0.55), 2, 2)
		_bar(c, Rect2(12, top + 32, W - 24, 4), pct)
		return
	UiKit.text(c, B, Vector2(14, top + 22), "FORGE", 13, UiKit.GOLD_HI, 0, 2)
	UiKit.text(c, B, Vector2(W - 12, top + 22), "_", 16, Color(1, 1, 1, 0.55), 2, 2)
	UiKit.text(c, B, Vector2(W - 16, top + 54), "STOP", 16, Color(1.0, 0.42, 0.36), 2, 3)
	UiKit.text(c, F, Vector2(14, top + 48), name, 20, Color(1, 1, 1), 0, 3)
	var line := String(job.get("message", "")).strip_edges()
	if line == "":
		line = String(job.get("status_detail", "")).strip_edges()
	if line.length() > 42:
		line = line.substr(0, 40) + "…"
	if line != "":
		UiKit.text(c, B, Vector2(14, top + 70), line, 13, Color(1, 1, 1, 0.55), 0, 2)
	_bar(c, Rect2(14, top + 82, W - 28, 10), pct)
	var extra := ""
	if n > 1:
		extra = "   +%d more" % (n - 1)
	UiKit.text(c, B, Vector2(14, top + 108), "%d%%   %s%s" % [int(pct), eta, extra], 14, Color(1, 1, 1, 0.8), 0, 2)


func _bar(c: Control, box: Rect2, pct: float) -> void:
	c.draw_rect(box, Color(0.08, 0.09, 0.12, 0.95), true)
	var fill := clampf(pct / 100.0, 0.0, 1.0)
	if fill > 0.0:
		c.draw_rect(Rect2(box.position, Vector2(box.size.x * fill, box.size.y)), Color(0.93, 0.76, 0.38, 0.95), true)
	c.draw_rect(box, Color(0.93, 0.76, 0.38, 0.35), false, 1.0)
