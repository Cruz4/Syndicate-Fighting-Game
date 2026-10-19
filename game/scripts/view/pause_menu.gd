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
const ROOT := ["RESUME", "SETTINGS", "KEY BINDING", "MOVE LIST", "CHARACTER SELECT", "REMATCH", "MAIN MENU"]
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

class Paint extends Control:
	var m: PauseMenu
	func _draw() -> void:
		if m != null:
			m.paint(self)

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
		"sound":
			_sound(act)
		"binds":
			_binds(act)
		"moves":
			if act == "back" or act == "start":
				_moves_off()
				page = "root"
				cursor = 3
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
				page = "binds"
				cursor = 0
				bind_row = 0
			3:
				_show_moves()
			4:
				_leave(func(): character_select.emit())
			5:
				_leave(func(): rematch.emit())
			6:
				_leave(func(): main_menu.emit())

func _settings(act: String) -> void:
	var n := 4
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
		if cursor == 1:
			BindLabels.cycle_mode()
			_blip()
	elif act == "confirm" or act == "start":
		if cursor == 0:
			page = "sound"
			cursor = 0
		elif cursor == 1:
			BindLabels.cycle_mode()
			_blip()
		elif cursor == 2:
			_open_studio()
		else:
			page = "root"
			cursor = 1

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
			Mix.set_bus(k, clampf(cur + (-0.05 if act == "left" else 0.05), 0.0, 1.0))
			if sfx:
				sfx.apply_music_mix()
			if k == "voices":
				_preview_voice()
			else:
				_blip()
	elif act == "confirm" or act == "start":
		if cursor >= SOUND.size():
			page = "settings"
			cursor = 0
		elif String(SOUND_KEY[cursor]) == "voices":
			_preview_voice()

func _binds(act: String) -> void:
	var rows := 3 + Inp.COUNT
	if act == "up":
		bind_row = posmod(bind_row - 1, rows)
		_blip()
	elif act == "down":
		bind_row = posmod(bind_row + 1, rows)
		_blip()
	elif act == "left" or act == "right":
		if bind_row == 0 and hub:
			hub.pad_enabled = not hub.pad_enabled
			hub.apply_pad_enabled()
			_blip()
		elif bind_row == 1:
			BindLabels.cycle_mode()
			_blip()
		elif bind_row >= 3:
			bind_player = 1 - bind_player
			_blip()
	elif act == "back":
		page = "root"
		cursor = 2
	elif act == "confirm" or act == "start":
		if bind_row == 0 and hub:
			hub.pad_enabled = not hub.pad_enabled
			hub.apply_pad_enabled()
		elif bind_row == 1:
			BindLabels.cycle_mode()
		elif bind_row == 2:
			if hub:
				hub.open_remap(bind_player)
		else:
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
			hub.bind_key(bind_player, bind_row - 3, ev)
		capturing = false
		_blip()
		canvas.queue_redraw()
		return true
	if ev is InputEventJoypadButton and ev.pressed and hub:
		if ev.button_index == JOY_BUTTON_START:
			return true
		hub.bind_action(bind_player, bind_row - 3, ev)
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
	Engine.time_scale = 1.0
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

func paint(c: Control) -> void:
	if page == "moves":
		var B := UiKit.body()
		UiKit.text(c, B, Vector2(W * 0.5, 1056), "B  /  ESC  /  START   back to pause", 20, Color(1, 1, 1, 0.5), 1, 3)
		return
	var F := UiKit.display()
	var B2 := UiKit.body()
	c.draw_rect(Rect2(0, 0, W, H), Color(0.01, 0.012, 0.03, 0.72))
	UiKit.gold_text(c, F, Vector2(W * 0.5, 150), "PAUSED", 88, 1, 0.45)
	UiKit.hline_glow(c, 700, 1220, 178, UiKit.GOLD, 1.8)
	match page:
		"root":
			_list(c, F, B2, ROOT, cursor, "A  /  ENTER  confirm     B  /  ESC  resume")
		"settings":
			_list(c, F, B2, ["SOUND", "PROMPTS    " + BindLabels.mode_name(), "SPRITE STUDIO", "BACK"], cursor,
				"A confirm     LEFT / RIGHT prompts     B back")
		"sound":
			var rows: Array = []
			for i in range(SOUND.size()):
				var v := _mix_val(String(SOUND_KEY[i]))
				rows.append("%s    %d%%" % [SOUND[i], int(round(v * 100.0))])
			rows.append("BACK")
			_list(c, F, B2, rows, cursor, "LEFT / RIGHT  volume     A  test voices     B back")
			if cursor < SOUND.size():
				_bar(c, _mix_val(String(SOUND_KEY[cursor])))
		"binds":
			_paint_binds(c, F, B2)

func _list(c: Control, F: Font, B: Font, items: Array, hot: int, foot: String) -> void:
	var y0 := 280.0
	for i in range(items.size()):
		var on: bool = i == hot
		var r := Rect2(W * 0.5 - 340, y0 + i * 70.0, 680, 58)
		var edge := UiKit.GOLD if on else Color(1, 1, 1, 0.12)
		UiKit.glass(c, UiKit.cut_plate(r, 12.0), Color(0.04, 0.05, 0.1), 0.94 if on else 0.72, edge, 2.0 if on else 1.2)
		UiKit.text(c, F, r.get_center() + Vector2(0, 14), String(items[i]), 32 if on else 28,
			Color(1, 1, 1) if on else Color(1, 1, 1, 0.55), 1, 5)
	UiKit.text(c, B, Vector2(W * 0.5, 1028), foot, 20, Color(1, 1, 1, 0.45), 1, 3)

func _bar(c: Control, v: float) -> void:
	var r := Rect2(W * 0.5 - 280, 900, 560, 16)
	UiKit.glass(c, UiKit.cut_plate(r.grow(6), 8.0), Color(0.03, 0.04, 0.08), 0.9, UiKit.GOLD, 1.4)
	c.draw_rect(Rect2(r.position.x, r.position.y, r.size.x * v, r.size.y), UiKit.GOLD_HI)

func _paint_binds(c: Control, F: Font, B: Font) -> void:
	var pad_on := true if hub == null else hub.pad_enabled
	var head := [
		"CONTROLLER    " + ("ON" if pad_on else "OFF"),
		"PROMPTS    " + BindLabels.mode_name(),
		"REMAP PAD  P%d" % (bind_player + 1),
	]
	var y0 := 220.0
	for i in range(head.size()):
		var on: bool = bind_row == i
		var r := Rect2(W * 0.5 - 420, y0 + i * 56.0, 840, 48)
		UiKit.glass(c, UiKit.cut_plate(r, 10.0), Color(0.04, 0.05, 0.1), 0.92 if on else 0.7,
			UiKit.GOLD if on else Color(1, 1, 1, 0.1), 1.6)
		UiKit.text(c, F, r.get_center() + Vector2(0, 12), String(head[i]), 26,
			Color(1, 1, 1) if on else Color(1, 1, 1, 0.55), 1, 4)
	for i in range(Inp.COUNT):
		var on2: bool = bind_row == 3 + i
		var y := 400.0 + i * 44.0
		var r2 := Rect2(220, y, 1480, 40)
		if on2:
			UiKit.glass(c, UiKit.cut_plate(r2, 8.0), Color(0.08, 0.07, 0.04), 0.9, UiKit.GOLD, 1.5)
		var key := BindLabels.action_label(bind_player, Inp.NAMES[i])
		var lab := String(InputHub.LABELS[i])
		UiKit.text(c, B, Vector2(260, y + 28), lab.to_upper(), 20, UiKit.GOLD_HI if on2 else UiKit.STEEL, 0, 3)
		var val := "PRESS KEY OR BUTTON…" if (capturing and on2) else key
		UiKit.text(c, F, Vector2(W - 280, y + 28), val, 22, Color(1, 1, 1) if on2 else Color(1, 1, 1, 0.7), 2, 4)
	var foot := "A  remap highlighted     LEFT / RIGHT  P1/P2     B back"
	if capturing:
		foot = "PRESS A KEY OR CONTROLLER BUTTON     ESC cancel"
	UiKit.text(c, B, Vector2(W * 0.5, 1050), foot, 20, Color(1, 1, 1, 0.45), 1, 3)
