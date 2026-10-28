extends Control

const StageCat := preload("res://scripts/sim/stage_catalog.gd")
const StageScript := preload("res://scripts/view/stage.gd")
## Pick arena after fighters are locked in. Each card shows a live render of the real stage.

signal picked(stage_id: String)
signal cancelled()
signal rotate_toggled(on: bool)

## Header buttons. The cursor sits on a stage card (0..n-1) or on one of these.
const BTN_RANDOM := -1
const BTN_ROTATE := -2
## Rotate (Versus only): each rematch rolls a NEW arena. Kept for the whole app session
## until it is switched off, so it survives rematches and trips back to character select.
static var rotate_on := false

const W := 1920.0
const H := 1080.0
const PREVIEW_W := 500
const PREVIEW_H := 400
const PREVIEW_WORLD_W := 1500.0   # world units across the card: tight enough to read the set

var cursor := 0
var t := 0.0
var sfx: Sfx
var banner := ""
var ids: Array = []
var play_mode := "versus"
var _previews: Dictionary = {}     # id -> SubViewport
var _preview_stages: Dictionary = {}
var scroll_y := 0.0
var _scroll_to := 0.0
var _last_card := 0                # card the cursor left when it went up to the buttons
var _rolling := -1.0               # >= 0 while the RANDOM roulette is spinning
var _roll_step := 0.0
var _roll_pick := ""
var _toggle_cd := 0.0
var _rng := RandomNumberGenerator.new()

## Rotate is a Versus-only option (local Versus and Remote Play on this PC).
static func rotate_allowed(mode: String) -> bool:
	return mode == "versus" or mode == "remote"

## Pick a stage id from the full catalog, avoiding `avoid` (and any id in `also_avoid`) when possible.
static func roll_stage(avoid: String = "", also_avoid: Array = []) -> String:
	var all: Array = StageCat.ids()
	if all.is_empty():
		return StageCat.DEFAULT_ID
	var pool: Array = []
	for sid in all:
		if String(sid) != avoid and not also_avoid.has(String(sid)):
			pool.append(String(sid))
	if pool.is_empty():
		for sid in all:
			if String(sid) != avoid:
				pool.append(String(sid))
	if pool.is_empty():
		pool = all
	return String(pool[randi() % pool.size()])

func setup(sound: Sfx, start_id: String = "", mode: String = "versus") -> void:
	sfx = sound
	play_mode = mode
	ids = StageCat.ids()
	var want := start_id if start_id != "" else StageCat.DEFAULT_ID
	cursor = 0
	for i in range(ids.size()):
		if String(ids[i]) == want:
			cursor = i
			break
	set_anchors_preset(Control.PRESET_FULL_RECT)
	mouse_filter = Control.MOUSE_FILTER_STOP
	process_mode = Node.PROCESS_MODE_ALWAYS
	banner = "CHOOSE YOUR STAGE"
	_rng.randomize()
	_last_card = cursor
	for sid in ids:
		_make_preview(String(sid))
	_sync_life()
	_ensure_cursor_visible()
	scroll_y = _scroll_to

func _make_preview(sid: String) -> void:
	var vp := SubViewport.new()
	vp.size = Vector2i(PREVIEW_W, PREVIEW_H)
	vp.disable_3d = true
	vp.msaa_2d = Viewport.MSAA_DISABLED
	vp.gui_disable_input = true
	vp.handle_input_locally = false
	vp.render_target_update_mode = SubViewport.UPDATE_ALWAYS
	add_child(vp)
	var env := WorldEnvironment.new()
	var e := Environment.new()
	e.background_mode = Environment.BG_CANVAS
	e.glow_enabled = true
	e.glow_intensity = 0.5
	e.glow_strength = 0.8
	e.glow_bloom = 0.03
	e.glow_hdr_threshold = 0.95
	e.glow_blend_mode = Environment.GLOW_BLEND_MODE_SCREEN
	Gfx.tune_environment(e)
	env.environment = e
	vp.add_child(env)
	var st = StageScript.new()
	st.stage_id = sid
	st.life_stride = 2
	vp.add_child(st)
	var cam := Camera2D.new()
	var zoom := float(PREVIEW_W) / PREVIEW_WORLD_W
	cam.position = StageScript.REST
	cam.zoom = Vector2(zoom, zoom)
	vp.add_child(cam)
	cam.make_current()
	st.update_camera(cam.position, zoom)
	_previews[sid] = vp
	_preview_stages[sid] = st

func _grid_cols() -> int:
	var n := ids.size()
	if n <= 4:
		return maxi(n, 1)
	if n <= 8:
		return 4
	return 5


func _rotate_ok() -> bool:
	return rotate_allowed(play_mode)

func _on_button() -> bool:
	return cursor < 0

func handle_menu(act: String, _player: int) -> void:
	if _rolling >= 0.0:
		return   # roulette is spinning; it confirms itself
	var cols := _grid_cols()
	if _on_button():
		if act == "left" or act == "right":
			if _rotate_ok():
				cursor = BTN_ROTATE if cursor == BTN_RANDOM else BTN_RANDOM
				_blip()
		elif act == "down":
			cursor = clampi(_last_card, 0, ids.size() - 1)
			_blip()
		elif act == "up":
			pass
		elif act == "confirm" or act == "start":
			_confirm()
		elif act == "back":
			cancelled.emit()
		elif act == "alt_down" or act == "alt_up":
			_start_random()
		elif act == "tab":
			_toggle_rotate()
		_sync_life()
		queue_redraw()
		return
	if act == "left":
		cursor = posmod(cursor - 1, ids.size())
		_blip()
	elif act == "right":
		cursor = posmod(cursor + 1, ids.size())
		_blip()
	elif act == "up":
		if cursor < cols:
			# top row: climb into the RANDOM / ROTATE header buttons
			_last_card = cursor
			cursor = BTN_ROTATE if (_rotate_ok() and float(cursor % cols) >= float(cols) * 0.5) else BTN_RANDOM
		else:
			cursor = posmod(cursor - cols, ids.size())
		_blip()
	elif act == "down":
		cursor = posmod(cursor + cols, ids.size())
		_blip()
	elif act == "confirm" or act == "start":
		_confirm()
	elif act == "back":
		cancelled.emit()
	elif act == "alt_down" or act == "alt_up":
		_start_random()
	elif act == "tab":
		_toggle_rotate()
	if cursor >= 0:
		_last_card = cursor
		_ensure_cursor_visible()
	_sync_life()
	queue_redraw()

func _unhandled_input(ev: InputEvent) -> void:
	if not (ev is InputEventKey) or not ev.pressed or ev.echo:
		return
	if ev.keycode == KEY_R:
		handle_menu("alt_down", 0)
		get_viewport().set_input_as_handled()
	elif ev.keycode == KEY_T:
		handle_menu("tab", 0)
		get_viewport().set_input_as_handled()

func _toggle_rotate() -> void:
	if not _rotate_ok():
		if sfx:
			sfx.play("blip", -2.0)
		banner = "ROTATE IS FOR VERSUS ONLY"
		return
	if _toggle_cd > 0.0:
		return
	_toggle_cd = 0.18
	rotate_on = not rotate_on
	rotate_toggled.emit(rotate_on)
	banner = "ROTATE ON  ·  EVERY REMATCH ROLLS A NEW STAGE" if rotate_on else "CHOOSE YOUR STAGE"
	if sfx:
		sfx.play("confirm" if rotate_on else "blip", -6.0)

## RANDOM: spin a short roulette over the cards, land on a stage from the full catalog, then fight there.
func _start_random() -> void:
	if ids.is_empty() or _rolling >= 0.0:
		return
	_roll_pick = String(ids[_rng.randi() % ids.size()])
	_rolling = 0.0
	_roll_step = 0.0
	banner = "RANDOM STAGE"
	if cursor < 0:
		cursor = clampi(_last_card, 0, ids.size() - 1)
	if sfx:
		sfx.play("confirm", -6.0)

func _tick_roll(delta: float) -> void:
	if _rolling < 0.0:
		return
	_rolling += delta
	_roll_step -= delta
	const SPIN := 0.75
	if _rolling < SPIN:
		if _roll_step <= 0.0:
			_roll_step = 0.045 + 0.09 * (_rolling / SPIN)
			var nxt := _rng.randi() % ids.size()
			if nxt == cursor and ids.size() > 1:
				nxt = posmod(nxt + 1, ids.size())
			cursor = nxt
			_blip()
			_ensure_cursor_visible()
			_sync_life()
		return
	var land := maxi(ids.find(_roll_pick), 0)
	if cursor != land:
		cursor = land
		_last_card = land
		_ensure_cursor_visible()
		_sync_life()
		banner = "RANDOM  ·  " + String(StageCat.get_def(_roll_pick).get("name", _roll_pick)).to_upper()
	if _rolling >= SPIN + 0.55:
		_rolling = -1.0
		_confirm()

## Only the highlighted card's crowd and ambient life animate; the rest hold their pose.
func _sync_life() -> void:
	for i in range(ids.size()):
		var st = _preview_stages.get(String(ids[i]))
		if st != null:
			st.life_on = (i == cursor)


func _layout() -> Dictionary:
	var n := ids.size()
	var cols := _grid_cols()
	var rows := int(ceil(float(n) / float(cols)))
	var gap_x := 22.0 if n > 8 else 28.0
	var gap_y := 18.0 if n > 8 else 22.0
	var y0 := 168.0 if n > 4 else 250.0
	var bottom := 1020.0
	var view_h := bottom - y0
	# Prefer readable cards; scroll when the grid is taller than the view.
	var card_h := 360.0 if n <= 4 else (300.0 if n <= 8 else 280.0)
	var fit_h := (view_h - float(maxi(rows - 1, 0)) * gap_y) / float(maxi(rows, 1))
	if rows <= 2:
		card_h = minf(card_h, fit_h - 8.0)
	else:
		# Keep a solid card size and let the list scroll.
		card_h = minf(card_h, maxf(240.0, fit_h))
	var card_w := minf(400.0 if n > 4 else 420.0, (W - 64.0 - float(maxi(cols - 1, 0)) * gap_x) / float(maxi(cols, 1)))
	var total_w := float(mini(n, cols)) * card_w + float(maxi(mini(n, cols) - 1, 0)) * gap_x
	var x0 := W * 0.5 - total_w * 0.5
	var content_h := float(rows) * card_h + float(maxi(rows - 1, 0)) * gap_y
	return {
		"n": n, "cols": cols, "rows": rows, "gap_x": gap_x, "gap_y": gap_y,
		"y0": y0, "bottom": bottom, "view_h": view_h, "card_h": card_h, "card_w": card_w,
		"x0": x0, "content_h": content_h,
	}


func _ensure_cursor_visible() -> void:
	if cursor < 0:
		return
	var L := _layout()
	var row := int(cursor / int(L["cols"]))
	var card_h: float = L["card_h"]
	var gap_y: float = L["gap_y"]
	var view_h: float = L["view_h"]
	var content_h: float = L["content_h"]
	var row_top := float(row) * (card_h + gap_y)
	var row_bot := row_top + card_h
	var max_scroll := maxf(0.0, content_h - view_h)
	if row_top < _scroll_to:
		_scroll_to = row_top
	elif row_bot > _scroll_to + view_h:
		_scroll_to = row_bot - view_h
	_scroll_to = clampf(_scroll_to, 0.0, max_scroll)



func _gui_input(ev: InputEvent) -> void:
	if ev is InputEventMouseButton and ev.pressed and ev.button_index == MOUSE_BUTTON_LEFT:
		if _rolling >= 0.0:
			accept_event()
			return
		if _btn_rect(BTN_RANDOM).has_point(ev.position):
			cursor = BTN_RANDOM
			_start_random()
			accept_event()
			queue_redraw()
			return
		if _rotate_ok() and _btn_rect(BTN_ROTATE).has_point(ev.position):
			cursor = BTN_ROTATE
			_toggle_rotate()
			accept_event()
			queue_redraw()
			return
		var Lc := _layout()
		for i in range(int(Lc["n"])):
			if _card_rect(Lc, i).has_point(ev.position) and ev.position.y >= float(Lc["y0"]) and ev.position.y <= float(Lc["bottom"]):
				if cursor == i:
					_confirm()
				else:
					cursor = i
					_last_card = i
					_blip()
					_sync_life()
				accept_event()
				queue_redraw()
				return
	if ev is InputEventMouseButton and ev.pressed:
		var L := _layout()
		var max_scroll := maxf(0.0, float(L["content_h"]) - float(L["view_h"]))
		if ev.button_index == MOUSE_BUTTON_WHEEL_DOWN:
			_scroll_to = minf(_scroll_to + 80.0, max_scroll)
			accept_event()
			queue_redraw()
		elif ev.button_index == MOUSE_BUTTON_WHEEL_UP:
			_scroll_to = maxf(_scroll_to - 80.0, 0.0)
			accept_event()
			queue_redraw()


func _confirm() -> void:
	if cursor == BTN_RANDOM:
		_start_random()
		return
	if cursor == BTN_ROTATE:
		_toggle_rotate()
		return
	if ids.is_empty():
		return
	if sfx:
		sfx.play("confirm")
	picked.emit(String(ids[clampi(cursor, 0, ids.size() - 1)]))

func _card_rect(L: Dictionary, i: int) -> Rect2:
	var cols: int = L["cols"]
	var col := i % cols
	var row := int(i / cols)
	var ry: float = float(L["y0"]) + float(row) * (float(L["card_h"]) + float(L["gap_y"])) - scroll_y
	return Rect2(float(L["x0"]) + float(col) * (float(L["card_w"]) + float(L["gap_x"])), ry, float(L["card_w"]), float(L["card_h"]))

## Header buttons flank the title: RANDOM on the left, ROTATE (Versus only) on the right.
func _btn_rect(which: int) -> Rect2:
	var bw := 300.0
	var bh := 64.0
	if which == BTN_RANDOM:
		return Rect2(70.0, 62.0, bw, bh)
	return Rect2(W - 70.0 - bw, 62.0, bw, bh)

func _pad_key(kind: String) -> String:
	var p = BindLabels.pad_for(0)
	if p == null or p.family == PadProfile.FAMILY_KEY:
		return "R" if kind == "random" else "T"
	if kind == "random":
		return p.button_name(p.alt_down_button)
	return BindLabels.select_name(0)

func _paint_button(which: int) -> void:
	var F := UiKit.display()
	var B := UiKit.body()
	var r := _btn_rect(which)
	var hot := cursor == which
	var is_rot := which == BTN_ROTATE
	var on := is_rot and rotate_on
	var edge := UiKit.GOLD if hot else (UiKit.CYAN if on else Color(1, 1, 1, 0.22))
	if hot:
		UiKit.hline_glow(self, r.position.x, r.end.x, r.position.y - 6.0, UiKit.GOLD, 2.5)
	var fill := Color(0.06, 0.07, 0.12) if hot else Color(0.03, 0.04, 0.08)
	if on:
		fill = Color(0.03, 0.10, 0.13)
	UiKit.glass(self, UiKit.cut_plate(r, 12.0), fill, 0.96 if hot else 0.82, edge, 3.0 if hot else 1.6)
	# icon box on the left: "?" for random, circular arrows for rotate
	var ib := Rect2(r.position.x + 10.0, r.position.y + 10.0, r.size.y - 20.0, r.size.y - 20.0)
	UiKit.glass(self, UiKit.cut_plate(ib, 6.0), Color(0.02, 0.02, 0.05), 0.95, UiKit.alpha(edge, 0.9), 1.4)
	var ic := ib.get_center()
	if is_rot:
		var col := UiKit.CYAN if on else Color(1, 1, 1, 0.75)
		var spin := t * 3.0 if on else 0.0
		draw_arc(ic, 13.0, spin + 0.3, spin + PI - 0.3, 18, col, 3.0, true)
		draw_arc(ic, 13.0, spin + PI + 0.3, spin + TAU - 0.3, 18, col, 3.0, true)
		for k in range(2):
			var a := spin + PI * float(k) - 0.3
			var tip := ic + Vector2(cos(a), sin(a)) * 13.0
			var along := Vector2(-sin(a), cos(a))
			var rad := Vector2(cos(a), sin(a))
			draw_colored_polygon(PackedVector2Array([tip - along * 6.0, tip + rad * 5.0, tip - rad * 5.0]), col)
	else:
		var qa := 0.75 + 0.25 * sin(t * 5.0)
		UiKit.text(self, F, ic + Vector2(0, 12), "?", 34, Color(1.0, 0.86, 0.4, qa), 1, 4)
	var tx := ib.end.x + 14.0
	var label := "RANDOM" if not is_rot else ("ROTATE  ON" if on else "ROTATE  OFF")
	UiKit.text(self, F, Vector2(tx, r.position.y + 30.0), label, 22, Color(1, 1, 1) if (hot or on) else Color(1, 1, 1, 0.75), 0, 4)
	var sub := ("%s  pick any stage" % _pad_key("random")) if not is_rot else ("%s  new stage every rematch" % _pad_key("rotate"))
	UiKit.text(self, B, Vector2(tx, r.position.y + 52.0), sub, 13, UiKit.CYAN if on else Color(1, 1, 1, 0.45), 0, 2)

func _blip() -> void:
	if sfx:
		sfx.play("blip", -8.0)

func _process(delta: float) -> void:
	t += delta
	_toggle_cd = maxf(0.0, _toggle_cd - delta)
	_tick_roll(delta)
	scroll_y = lerpf(scroll_y, _scroll_to, minf(1.0, delta * 12.0))
	var zoom := float(PREVIEW_W) / PREVIEW_WORLD_W
	for sid in _preview_stages:
		var st = _preview_stages[sid]
		if st != null:
			st.update_camera(StageScript.REST, zoom)
	queue_redraw()

func _draw() -> void:
	var F := UiKit.display()
	var B := UiKit.body()
	draw_rect(Rect2(0, 0, W, H), Color(0.02, 0.03, 0.06, 0.92))
	var title := banner
	UiKit.text(self, F, Vector2(W * 0.5, 92), title, 48, UiKit.GOLD, 1, 6)
	var hint := "ARROWS  move     ENTER  fight here     B  back     %s  random" % _pad_key("random")
	if _rotate_ok():
		hint += "     %s  rotate" % _pad_key("rotate")
	UiKit.text(self, B, Vector2(W * 0.5, 138), hint, 20, Color(1, 1, 1, 0.42), 1, 3)
	_paint_button(BTN_RANDOM)
	if _rotate_ok():
		_paint_button(BTN_ROTATE)
	var L := _layout()
	var n: int = L["n"]
	var cols: int = L["cols"]
	var gap_x: float = L["gap_x"]
	var gap_y: float = L["gap_y"]
	var y0: float = L["y0"]
	var bottom: float = L["bottom"]
	var card_h: float = L["card_h"]
	var card_w: float = L["card_w"]
	var x0: float = L["x0"]
	var content_h: float = L["content_h"]
	var view_h: float = L["view_h"]
	var max_scroll := maxf(0.0, content_h - view_h)
	for i in range(n):
		var sid := String(ids[i])
		var def: Dictionary = StageCat.get_def(sid)
		var hot := i == cursor
		var col := i % cols
		var row := int(i / cols)
		var ry := y0 + float(row) * (card_h + gap_y) - scroll_y
		var r := Rect2(x0 + float(col) * (card_w + gap_x), ry, card_w, card_h)
		if r.end.y < y0 - 8.0 or r.position.y > bottom + 8.0:
			continue
		if hot:
			UiKit.hline_glow(self, r.position.x, r.end.x, maxf(y0, r.position.y - 6.0), UiKit.GOLD, 2.5)
		UiKit.glass(self, UiKit.cut_plate(r, 14.0), Color(0.06, 0.07, 0.12) if hot else Color(0.03, 0.04, 0.08),
			0.96 if hot else 0.78, UiKit.GOLD if hot else Color(1, 1, 1, 0.15), 3.0 if hot else 1.4)
		var label_room := 78.0
		var prev_h := maxf(110.0, r.size.y - label_room - 20.0)
		var prev := Rect2(r.position.x + 12.0, r.position.y + 12.0, r.size.x - 24.0, prev_h)
		draw_rect(prev, Color(0.05, 0.06, 0.1))
		_paint_preview(prev, sid, hot)
		var name_y := prev.end.y + 26.0
		var tag_y := name_y + 24.0
		var name_sz := 22 if hot else 18
		UiKit.text(self, F, Vector2(r.get_center().x, name_y), String(def.get("name", sid)), name_sz, Color(1, 1, 1) if hot else Color(1, 1, 1, 0.7), 1, 5)
		UiKit.text(self, B, Vector2(r.get_center().x, tag_y), String(def.get("tag", "")), 14, Color(1, 1, 1, 0.45), 1, 3)
	if max_scroll > 4.0 and scroll_y < max_scroll - 2.0:
		UiKit.text(self, B, Vector2(W * 0.5, bottom + 28.0), "▼  MORE STAGES  ▼", 16, Color(1, 1, 1, 0.35 + 0.2 * sin(t * 4.0)), 1, 3)
	if max_scroll > 4.0 and scroll_y > 2.0:
		UiKit.text(self, B, Vector2(W * 0.5, y0 - 14.0), "▲", 16, Color(1, 1, 1, 0.4), 1, 3)


func _paint_preview(rect: Rect2, sid: String, hot: bool) -> void:
	var vp: SubViewport = _previews.get(sid)
	if vp == null:
		return
	var tex := vp.get_texture()
	if tex == null:
		return
	# the preview viewport is 4:3 and the card is wider; crop to fit
	var tw := float(PREVIEW_W)
	var th := float(PREVIEW_H)
	var sc := maxf(rect.size.x / tw, rect.size.y / th)
	var dw := tw * sc
	var dh := th * sc
	var src := Rect2((dw - rect.size.x) * 0.5 / sc, (dh - rect.size.y) * 0.5 / sc, rect.size.x / sc, rect.size.y / sc)
	draw_texture_rect_region(tex, rect, src, Color(1, 1, 1) if hot else Color(0.72, 0.74, 0.8))
	draw_rect(rect, Color(0, 0, 0, 0.25), false, 2.0)
