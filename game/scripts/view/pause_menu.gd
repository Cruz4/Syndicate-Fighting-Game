class_name PauseMenu
extends CanvasLayer
## In-fight Start menu: resume, sound, binds, move list, select, rematch, title.

signal resume
signal character_select
signal rematch
signal main_menu

const Mix := preload("res://scripts/view/audio_mix.gd")

const W := 1920.0
const H := 1080.0
const ROOT := ["RESUME", "SETTINGS", "MOVE LIST", "CHARACTER SELECT", "REMATCH", "MAIN MENU"]
const SOUND := ["MASTER", "MUSIC", "VOICES", "FX"]
const SOUND_KEY := ["master", "music", "voices", "fx"]

var open := false
var page := "root"
var cursor := 0
var bind_player := 0
var bind_row := 0
var capturing := false
var t := 0.0
var hub: InputHub
var fight
var sfx: Sfx
var canvas: Control
var gfx_scroll := 0
const GFX_VIS := 9

class Paint extends Control:
	var m: PauseMenu
	func _draw() -> void:
		if m != null:
			m.paint(self)
	func _gui_input(ev: InputEvent) -> void:
		if m == null or not m.open:
			return
		if ev is InputEventMouseButton and ev.pressed and ev.button_index == MOUSE_BUTTON_LEFT:
			m._click(ev.position)
			accept_event()
		elif ev is InputEventMouseButton and ev.pressed and m.page == "graphics":
			if ev.button_index == MOUSE_BUTTON_WHEEL_UP:
				m.handle_menu("up", 0)
				accept_event()
			elif ev.button_index == MOUSE_BUTTON_WHEEL_DOWN:
				m.handle_menu("down", 0)
				accept_event()

func _ready() -> void:
	layer = 70
	process_mode = Node.PROCESS_MODE_ALWAYS
	visible = false
	canvas = Paint.new()
	canvas.m = self
	canvas.set_anchors_preset(Control.PRESET_FULL_RECT)
	canvas.mouse_filter = Control.MOUSE_FILTER_STOP
	add_child(canvas)
	Mix.ensure()

func setup(f, sound: Sfx, h: InputHub) -> void:
	fight = f
	sfx = sound
	hub = h

func show_menu() -> void:
	open = true
	visible = true
	page = "root"
	cursor = 0
	capturing = false
	_moves_off()
	get_tree().paused = true
	if hub:
		hub.hold_pause = true
	_blip()
	canvas.queue_redraw()

func hide_menu() -> void:
	open = false
	visible = false
	capturing = false
	_moves_off()
	if hub:
		hub.hold_pause = false
	get_tree().paused = false
	resume.emit()

func toggle() -> void:
	if open:
		hide_menu()
	else:
		show_menu()

func handle_menu(act: String, _player: int) -> void:
	if capturing:
		if act == "back":
			capturing = false
			canvas.queue_redraw()
		return
	match page:
		"root":
			_root(act)
		"settings":
			_settings(act)
		"dev":
			_dev(act)
		"graphics":
			_graphics(act)
		"sound":
			_sound(act)
		"binds":
			_binds(act)
		"moves":
			if act == "back" or act == "start" or act == "tab":
				_moves_off()
				page = "root"
				cursor = 2
			elif act == "up" and fight and fight.hud:
				fight.hud.scroll_moves(-1)
			elif act == "down" and fight and fight.hud:
				fight.hud.scroll_moves(1)
			elif act == "left" and fight and fight.hud:
				fight.hud.move_focus = 0
				fight.hud.move_scroll = 0
			elif act == "right" and fight and fight.hud:
				fight.hud.move_focus = 1
				fight.hud.move_scroll = 0
	canvas.queue_redraw()

func _root(act: String) -> void:
	if act == "up":
		cursor = posmod(cursor - 1, ROOT.size())
		_blip()
	elif act == "down":
		cursor = posmod(cursor + 1, ROOT.size())
		_blip()
	elif act == "back":
		hide_menu()
	elif act == "confirm" or act == "start":
		match cursor:
			0:
				hide_menu()
			1:
				page = "settings"
				cursor = 0
			2:
				_show_moves()
			3:
				_leave(func(): character_select.emit())
			4:
				_leave(func(): rematch.emit())
			5:
				_leave(func(): main_menu.emit())

func _settings(act: String) -> void:
	var n := 9
	if act == "up":
		cursor = posmod(cursor - 1, n)
		_blip()
	elif act == "down":
		cursor = posmod(cursor + 1, n)
		_blip()
	elif act == "back":
		page = "root"
		cursor = 1
	elif act == "left" or act == "right":
		if cursor == 3:
			BindLabels.cycle_mode()
			_blip()
		elif cursor == 4:
			BindLabels.toggle_overhead()
			_blip()
		elif cursor == 5:
			BloodFx.cycle()
			_blip()
		elif cursor == 6:
			DevTune.cycle_speed(-1 if act == "left" else 1)
			_blip()
		elif cursor == 7:
			DevTune.cycle_gravity(-1 if act == "left" else 1)
			_blip()
	elif act == "confirm" or act == "start":
		if cursor == 0:
			page = "sound"
			cursor = 0
		elif cursor == 1:
			page = "graphics"
			cursor = 0
			gfx_scroll = 0
			Gfx.ensure()
		elif cursor == 2:
			page = "binds"
			cursor = 0
			bind_row = 0
		elif cursor == 3:
			BindLabels.cycle_mode()
			_blip()
		elif cursor == 4:
			BindLabels.toggle_overhead()
			_blip()
		elif cursor == 5:
			BloodFx.cycle()
			_blip()
		elif cursor == 6:
			DevTune.cycle_speed(1)
			_blip()
		elif cursor == 7:
			DevTune.cycle_gravity(1)
			_blip()
		else:
			page = "root"
			cursor = 1


func _dev(act: String) -> void:
	var n := 3
	if act == "up":
		cursor = posmod(cursor - 1, n)
		_blip()
	elif act == "down":
		cursor = posmod(cursor + 1, n)
		_blip()
	elif act == "back":
		page = "settings"
		cursor = 6
	elif act == "left" or act == "right":
		var step := -1 if act == "left" else 1
		if cursor == 0:
			DevTune.cycle_speed(step)
			_blip()
		elif cursor == 1:
			DevTune.cycle_gravity(step)
			_blip()
	elif act == "confirm" or act == "start":
		if cursor == 0:
			DevTune.cycle_speed(1)
			_blip()
		elif cursor == 1:
			DevTune.cycle_gravity(1)
			_blip()
		else:
			page = "settings"
			cursor = 6


func _graphics(act: String) -> void:
	var n := Gfx.menu_len()
	if act == "up":
		cursor = posmod(cursor - 1, n)
		_blip()
	elif act == "down":
		cursor = posmod(cursor + 1, n)
		_blip()
	elif act == "left" or act == "right":
		if cursor < Gfx.SETTING_ROWS and cursor != Gfx.R_RESET:
			Gfx.cycle(cursor, -1 if act == "left" else 1)
			_blip()
	elif act == "back":
		page = "settings"
		cursor = 1
	elif act == "confirm" or act == "start":
		if cursor == Gfx.SETTING_ROWS:
			page = "settings"
			cursor = 1
		elif cursor == Gfx.R_RESET:
			Gfx.reset()
			_blip()
		else:
			Gfx.cycle(cursor, 1)
			_blip()
	gfx_scroll = Gfx.clamp_scroll(cursor, gfx_scroll, GFX_VIS)

func _sound(act: String) -> void:
	var n := SOUND.size() + 1
	if act == "up":
		cursor = posmod(cursor - 1, n)
		_blip()
	elif act == "down":
		cursor = posmod(cursor + 1, n)
		_blip()
	elif act == "back":
		page = "settings"
		cursor = 0
	elif act == "left" or act == "right":
		if cursor < SOUND.size():
			var k := String(SOUND_KEY[cursor])
			var cur := _mix_val(k)
			Mix.set_bus(k, clampf(cur + (-0.1 if act == "left" else 0.1), 0.0, 1.0))
			if sfx:
				sfx.apply_music_mix()
			_apply_voice_mix()
			if k == "voices" and Mix.voices_on():
				_preview_voice()
			else:
				_blip()
	elif act == "confirm" or act == "start":
		if cursor >= SOUND.size():
			page = "settings"
			cursor = 0
		elif String(SOUND_KEY[cursor]) == "voices":
			var on := Mix.toggle_voices()
			_apply_voice_mix()
			if on:
				_preview_voice()
			else:
				_blip()

func _binds(act: String) -> void:
	var rows := 6 + Inp.COUNT
	if act == "up":
		bind_row = posmod(bind_row - 1, rows)
		_blip()
	elif act == "down":
		bind_row = posmod(bind_row + 1, rows)
		_blip()
	elif act == "left" or act == "right":
		var dir := 1 if act == "right" else -1
		if bind_row == 0 and hub:
			hub.cycle_device(0, dir)
			_blip()
		elif bind_row == 1 and hub:
			hub.cycle_device(1, dir)
			_blip()
		elif bind_row == 2 and hub:
			hub.pad_enabled = not hub.pad_enabled
			hub.apply_pad_enabled()
			_blip()
		elif bind_row == 3:
			BindLabels.cycle_mode()
			_blip()
		elif bind_row >= 6:
			bind_player = 1 - bind_player
			_blip()
	elif act == "back":
		page = "settings"
		cursor = 2
	elif act == "confirm" or act == "start":
		if bind_row == 2 and hub:
			hub.pad_enabled = not hub.pad_enabled
			hub.apply_pad_enabled()
		elif bind_row == 3:
			BindLabels.cycle_mode()
		elif bind_row == 4:
			if hub:
				hub.open_remap(0)
		elif bind_row == 5:
			if hub:
				hub.open_remap(1)
		elif bind_row >= 6:
			capturing = true

func feed_capture(ev: InputEvent) -> bool:
	if not capturing:
		return false
	if ev is InputEventKey and ev.pressed and not ev.echo:
		if ev.keycode == KEY_ESCAPE:
			capturing = false
			canvas.queue_redraw()
			return true
		if hub:
			hub.bind_key(bind_player, bind_row - 6, ev)
		capturing = false
		_blip()
		canvas.queue_redraw()
		return true
	if ev is InputEventJoypadButton and ev.pressed and hub:
		if ev.button_index == JOY_BUTTON_START:
			return true
		hub.bind_action(bind_player, bind_row - 6, ev)
		capturing = false
		_blip()
		canvas.queue_redraw()
		return true
	return false

func _show_moves() -> void:
	page = "moves"
	if fight and fight.hud:
		fight.hud.show_moves = true
		fight.hud.layer = 75
	visible = true
	canvas.queue_redraw()

func _moves_off() -> void:
	if fight and fight.hud:
		fight.hud.show_moves = false
		fight.hud.layer = 10

func _leave(cb: Callable) -> void:
	open = false
	visible = false
	capturing = false
	_moves_off()
	if hub:
		hub.hold_pause = false
	get_tree().paused = false
	DevTune.apply()
	cb.call()

func _mix_val(k: String) -> float:
	Mix.ensure()
	match k:
		"master":
			return Mix.master
		"music":
			return Mix.music
		"voices":
			return Mix.voices
		_:
			return Mix.fx

func _apply_voice_mix() -> void:
	if fight != null and fight.voice != null and fight.voice.has_method("apply_mix"):
		fight.voice.apply_mix()

func _preview_voice() -> void:
	if fight != null and fight.voice != null and fight.sim != null:
		var fid := String(fight.sim.fighters[0].def.id)
		fight.voice._play_fid(fid, "heavy0", -1.0, 1.0)
		return
	if sfx:
		sfx.play("hit_heavy", -2.0)

func _open_studio() -> void:
	var scene := get_tree().current_scene
	if scene != null and scene.has_method("open_studio"):
		scene.open_studio()
		return
	var gate := scene.get_node_or_null("StudioGate") if scene else null
	if gate != null and gate.has_method("show_gate"):
		gate.show_gate()

func _click(pos: Vector2) -> void:
	if page == "root":
		for i in range(ROOT.size()):
			if Rect2(W * 0.5 - 340.0, 280.0 + float(i) * 70.0, 680.0, 58.0).has_point(pos):
				cursor = i
				handle_menu("confirm", 0)
				return
	elif page == "settings":
		for i in range(9):
			if Rect2(W * 0.5 - 340.0, 214.0 + float(i) * 50.0, 680.0, 42.0).has_point(pos):
				cursor = i
				handle_menu("confirm", 0)
				return
	elif page == "dev":
		for i in range(3):
			if Rect2(W * 0.5 - 340.0, 280.0 + float(i) * 70.0, 680.0, 58.0).has_point(pos):
				cursor = i
				handle_menu("confirm", 0)
				return
	elif page == "graphics":
		var vis := mini(GFX_VIS, Gfx.menu_len())
		for i in range(vis):
			if Rect2(W * 0.5 - 520.0, 220.0 + float(i) * 52.0, 1040.0, 40.0).has_point(pos):
				cursor = gfx_scroll + i
				handle_menu("confirm", 0)
				return
	elif page == "sound":
		for i in range(SOUND.size() + 1):
			if Rect2(W * 0.5 - 340.0, 280.0 + float(i) * 70.0, 680.0, 58.0).has_point(pos):
				cursor = i
				handle_menu("confirm", 0)
				return


func _blip() -> void:
	if sfx:
		sfx.play("blip", -10.0)

func _process(delta: float) -> void:
	if open:
		t += delta
		canvas.queue_redraw()

func _input(ev: InputEvent) -> void:
	if not open:
		return
	if feed_capture(ev):
		get_viewport().set_input_as_handled()
		return
	if page == "graphics" and ev is InputEventMouseButton and ev.pressed:
		if ev.button_index == MOUSE_BUTTON_WHEEL_UP:
			handle_menu("up", 0)
			get_viewport().set_input_as_handled()
		elif ev.button_index == MOUSE_BUTTON_WHEEL_DOWN:
			handle_menu("down", 0)
			get_viewport().set_input_as_handled()

func paint(c: Control) -> void:
	if page == "moves":
		var B := UiKit.body()
		UiKit.text(c, B, Vector2(W * 0.5, 1056),
			"%s  /  ESC  /  %s   back to pause" % [BindLabels.back_name(0), BindLabels.start_name(0)],
			20, Color(1, 1, 1, 0.5), 1, 3)
		return
	var F := UiKit.display()
	var B2 := UiKit.body()
	c.draw_rect(Rect2(0, 0, W, H), Color(0.01, 0.012, 0.03, 0.72))
	UiKit.gold_text(c, F, Vector2(W * 0.5, 150), "PAUSED", 88, 1, 0.45)
	UiKit.hline_glow(c, 700, 1220, 178, UiKit.GOLD, 1.8)
	UiKit.text(c, B2, Vector2(W * 0.5, H - 22), StartMenu.CREDIT, 16, Color(1, 1, 1, 0.32), 1, 3)
	match page:
		"root":
			_list(c, F, B2, ROOT, cursor, "%s  /  ENTER  confirm     %s  /  ESC  resume" % [
				BindLabels.confirm_name(0), BindLabels.back_name(0)])
		"settings":
			_list(c, F, B2, [
				"AUDIO",
				"GRAPHICS",
				"CONTROLS",
				"PROMPTS    " + BindLabels.mode_name(),
				"BUTTON OVERHEAD    " + ("ON" if BindLabels.show_overhead else "OFF"),
				"BLOOD    " + BloodFx.level_name(),
				"GAME SPEED    " + DevTune.speed_label(),
				"GRAVITY    " + DevTune.gravity_label(),
				"BACK",
			], cursor, "%s confirm     LEFT / RIGHT toggle     %s back" % [
				BindLabels.confirm_name(0), BindLabels.back_name(0)], 680.0, 50.0, 214.0)
			_paint_overhead_card(c, F, B2, 700.0)
		"dev":
			_list(c, F, B2, [
				"GAME SPEED    " + DevTune.speed_label(),
				"GRAVITY    " + DevTune.gravity_label(),
				"BACK",
			], cursor, "LEFT / RIGHT  change     %s back" % BindLabels.back_name(0))
		"graphics":
			var gfx_rows: Array = []
			gfx_scroll = Gfx.clamp_scroll(cursor, gfx_scroll, GFX_VIS)
			var vis := mini(GFX_VIS, Gfx.menu_len())
			for i in range(vis):
				gfx_rows.append(Gfx.row_label(gfx_scroll + i))
			_list(c, F, B2, gfx_rows, cursor - gfx_scroll, "LEFT / RIGHT  change     %s  cycle     %s  back" % [
				BindLabels.confirm_name(0), BindLabels.back_name(0)], 1040.0, 52.0, 220.0)
		"sound":
			var rows: Array = []
			for i in range(SOUND.size()):
				rows.append("%s    %s" % [SOUND[i], Mix.shown(_mix_val(String(SOUND_KEY[i])))])
			rows.append("BACK")
			var voice_enter := "voices on" if not Mix.voices_on() else "voices off"
			_list(c, F, B2, rows, cursor, "LEFT quieter   RIGHT louder   %s  %s     %s back" % [
				BindLabels.confirm_name(0), voice_enter, BindLabels.back_name(0)])
			if cursor < SOUND.size():
				_bar(c, _mix_val(String(SOUND_KEY[cursor])))
		"binds":
			_paint_binds(c, F, B2)

func _paint_overhead_card(c: Control, F: Font, B: Font, y0: float) -> void:
	var rows: Array = BindLabels.overhead_rows(0)
	var prof := PadProfile.of_device(int(hub.assigned[0]) if hub else -1)
	if prof.family == PadProfile.FAMILY_KEY and not Input.get_connected_joypads().is_empty():
		prof = PadProfile.of_device(int(Input.get_connected_joypads()[0]))
	var r := Rect2(W * 0.5 - 420, y0, 840, 250)
	UiKit.glass(c, UiKit.cut_plate(r, 14.0), Color(0.035, 0.04, 0.08), 0.9, UiKit.GOLD, 1.6)
	UiKit.text(c, F, Vector2(W * 0.5, y0 + 36), "P1  ·  %s" % prof.title, 22, UiKit.GOLD_HI, 1, 4)
	var cols := 3
	var cw := 250.0
	var x0 := r.position.x + 40.0
	for i in range(rows.size()):
		var col := i % cols
		var row := int(i / cols)
		var x := x0 + col * cw
		var y := y0 + 78.0 + row * 48.0
		var pair: Array = rows[i]
		UiKit.text(c, B, Vector2(x, y), String(pair[0]), 18, UiKit.STEEL, 0, 3)
		UiKit.text(c, F, Vector2(x + 170, y), String(pair[1]), 22, Color(1, 1, 1), 2, 4)

func _list(c: Control, F: Font, B: Font, items: Array, hot: int, foot: String, row_w: float = 680.0, row_h: float = 70.0, y0: float = 280.0) -> void:
	for i in range(items.size()):
		var on: bool = i == hot
		var r := Rect2(W * 0.5 - row_w * 0.5, y0 + float(i) * row_h, row_w, row_h - 12.0)
		var edge := UiKit.HOT if on else Color(1, 1, 1, 0.12)
		var fill := Color(UiKit.HOT.r, UiKit.HOT.g, UiKit.HOT.b, 0.92) if on else Color(0.04, 0.04, 0.07, 0.72)
		UiKit.glass(c, UiKit.cut_plate(r, 12.0), fill, 0.96 if on else 0.72, edge, 2.0 if on else 1.2)
		UiKit.text(c, F, r.get_center() + Vector2(0, 12), String(items[i]), 28 if on else 24,
			Color(0.04, 0.04, 0.07) if on else Color(1, 1, 1, 0.72), 1, 5)
	UiKit.text(c, B, Vector2(W * 0.5, 1028), foot, 20, Color(1, 1, 1, 0.45), 1, 3)

func _bar(c: Control, v: float) -> void:
	var r := Rect2(W * 0.5 - 280, 900, 560, 16)
	UiKit.glass(c, UiKit.cut_plate(r.grow(6), 8.0), Color(0.03, 0.04, 0.08), 0.9, UiKit.GOLD, 1.4)
	c.draw_rect(Rect2(r.position.x, r.position.y, r.size.x * v, r.size.y), UiKit.GOLD_HI)

func _paint_binds(c: Control, F: Font, B: Font) -> void:
	var pad_on := true if hub == null else hub.pad_enabled
	var p1 := hub.pad_line(0) if hub else "Keyboard"
	var p2 := hub.pad_line(1) if hub else "Keyboard"
	var head := [
		"P1 DEVICE    " + p1,
		"P2 DEVICE    " + p2,
		"CONTROLLER    " + ("ON" if pad_on else "OFF"),
		"PROMPTS    " + BindLabels.mode_name(),
		"REMAP PAD  P1",
		"REMAP PAD  P2",
	]
	var y0 := 200.0
	for i in range(head.size()):
		var on: bool = bind_row == i
		var r := Rect2(W * 0.5 - 420, y0 + i * 48.0, 840, 42)
		UiKit.glass(c, UiKit.cut_plate(r, 10.0), Color(0.04, 0.05, 0.1), 0.92 if on else 0.7,
			UiKit.GOLD if on else Color(1, 1, 1, 0.1), 1.6)
		UiKit.text(c, F, r.get_center() + Vector2(0, 12), String(head[i]), 24,
			Color(1, 1, 1) if on else Color(1, 1, 1, 0.55), 1, 4)
	var dev := -1
	if hub != null:
		dev = int(hub.assigned[bind_player])
	var prof: PadProfile = PadProfile.of_device(dev)
	UiKit.text(c, B, Vector2(W * 0.5, 488), prof.note(), 16, UiKit.STEEL, 1, 3)
	for i in range(Inp.COUNT):
		var on2: bool = bind_row == 6 + i
		var y := 500.0 + i * 40.0
		var r2 := Rect2(220, y, 1480, 36)
		if on2:
			UiKit.glass(c, UiKit.cut_plate(r2, 8.0), Color(0.08, 0.07, 0.04), 0.9, UiKit.GOLD, 1.5)
		var key := BindLabels.action_label(bind_player, Inp.NAMES[i])
		var lab := String(InputHub.LABELS[i])
		UiKit.text(c, B, Vector2(260, y + 26), lab.to_upper(), 20, UiKit.GOLD_HI if on2 else UiKit.STEEL, 0, 3)
		var val := "PRESS KEY OR BUTTON…" if (capturing and on2) else key
		UiKit.text(c, F, Vector2(W - 280, y + 26), val, 22, Color(1, 1, 1) if on2 else Color(1, 1, 1, 0.7), 2, 4)
	var foot := "%s  remap     LEFT / RIGHT  device or P1/P2     %s back" % [
		BindLabels.confirm_name(0), BindLabels.back_name(0)]
	if capturing:
		foot = "PRESS A KEY OR CONTROLLER BUTTON     ESC cancel"
	UiKit.text(c, B, Vector2(W * 0.5, 1050), foot, 20, Color(1, 1, 1, 0.45), 1, 3)
