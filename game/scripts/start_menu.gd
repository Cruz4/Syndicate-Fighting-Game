class_name StartMenu
extends Control
## Title screen: Arcade, Versus, Online (Host / Join), Controls, Settings, Quit.

signal picked(mode: String, extra: Dictionary)

const VERSION := "v0.0.2"
const W := 1920.0
const H := 1080.0
const ITEMS := ["ARCADE", "VERSUS", "ONLINE  HOST", "ONLINE  JOIN", "CONTROLS", "SETTINGS", "SPRITE STUDIO", "QUIT"]
const MODES := ["arcade", "versus", "host", "join", "controls", "settings", "studio", "quit"]

var cursor := 0
var t := 0.0
var join_ip := "127.0.0.1"
var typing := false
var toast := ""
var toast_t := 0.0
var sfx: Sfx
var page := "root"

func setup(sound: Sfx) -> void:
	sfx = sound
	set_anchors_preset(Control.PRESET_FULL_RECT)
	mouse_filter = Control.MOUSE_FILTER_STOP
	process_mode = Node.PROCESS_MODE_ALWAYS

func handle_menu(act: String, _player: int) -> void:
	if page == "settings":
		if act in ["left", "right", "confirm", "start"]:
			BindLabels.cycle_mode()
			if sfx:
				sfx.play("blip", -8.0)
		elif act == "back":
			page = "root"
			if sfx:
				sfx.play("blip", -10.0)
		queue_redraw()
		return
	if typing:
		if act == "confirm" or act == "start":
			_confirm()
		elif act == "back":
			typing = false
			queue_redraw()
		return
	match act:
		"up":
			cursor = (cursor + ITEMS.size() - 1) % ITEMS.size()
			if sfx:
				sfx.play("blip", -8.0)
		"down":
			cursor = (cursor + 1) % ITEMS.size()
			if sfx:
				sfx.play("blip", -8.0)
		"confirm", "start":
			_confirm()
		"back":
			cursor = ITEMS.size() - 1
			queue_redraw()
	queue_redraw()

func _confirm() -> void:
	var m: String = MODES[cursor]
	if m == "settings":
		page = "settings"
		if sfx:
			sfx.play("confirm", -4.0)
		queue_redraw()
		return
	if m == "join" and not typing:
		typing = true
		queue_redraw()
		return
	if sfx:
		sfx.play("confirm", -4.0)
	if m == "join":
		typing = false
		picked.emit("join", {"ip": join_ip.strip_edges()})
	else:
		picked.emit(m, {})

func _process(delta: float) -> void:
	t += delta
	if toast_t > 0.0:
		toast_t = maxf(0.0, toast_t - delta)
	queue_redraw()

func flash(msg: String) -> void:
	toast = msg
	toast_t = 3.2
	queue_redraw()

func _unhandled_input(ev: InputEvent) -> void:
	if typing and ev is InputEventKey and ev.pressed and not ev.echo:
		if ev.keycode == KEY_BACKSPACE:
			join_ip = join_ip.substr(0, maxi(join_ip.length() - 1, 0))
			get_viewport().set_input_as_handled()
		elif ev.keycode == KEY_ENTER:
			_confirm()
			get_viewport().set_input_as_handled()
		elif ev.keycode == KEY_ESCAPE:
			typing = false
			get_viewport().set_input_as_handled()
		else:
			var ch := char(ev.unicode)
			if ch.length() == 1 and ("0123456789.".contains(ch) or ch.to_lower() != ch.to_upper()):
				if join_ip.length() < 40:
					join_ip += ch
			get_viewport().set_input_as_handled()
		queue_redraw()
	elif ev is InputEventKey and ev.pressed and not ev.echo:
		match ev.keycode:
			KEY_ENTER, KEY_KP_ENTER, KEY_SPACE:
				handle_menu("confirm", 0)
				get_viewport().set_input_as_handled()
			KEY_LEFT:
				handle_menu("left", 0)
				get_viewport().set_input_as_handled()
			KEY_RIGHT:
				handle_menu("right", 0)
				get_viewport().set_input_as_handled()
			KEY_ESCAPE:
				if page == "settings":
					page = "root"
					queue_redraw()
				elif typing:
					typing = false
					queue_redraw()
				else:
					cursor = ITEMS.size() - 1
					queue_redraw()
				get_viewport().set_input_as_handled()
	elif ev is InputEventMouseButton and ev.pressed and ev.button_index == MOUSE_BUTTON_LEFT:
		if page == "settings":
			if Rect2(W * 0.5 - 420, 500, 840, 120).has_point(ev.position):
				handle_menu("confirm", 0)
				accept_event()
			return
		var y0 := 360.0
		for i in range(ITEMS.size()):
			if Rect2(W * 0.5 - 280, y0 + i * 62.0 - 26, 560, 56).has_point(ev.position):
				cursor = i
				_confirm()
				accept_event()
				return
	elif ev is InputEventScreenTouch and ev.pressed:
		if page == "settings":
			if Rect2(W * 0.5 - 420, 500, 840, 120).has_point(ev.position):
				handle_menu("confirm", 0)
				accept_event()
			return
		var y1 := 360.0
		for i in range(ITEMS.size()):
			if Rect2(W * 0.5 - 280, y1 + i * 62.0 - 26, 560, 56).has_point(ev.position):
				cursor = i
				_confirm()
				accept_event()
				return

func _draw() -> void:
	draw_rect(Rect2(0, 0, W, H), Color(0.02, 0.025, 0.05))
	for i in range(12):
		var y := fmod(t * 18.0 + i * 110.0, H)
		draw_line(Vector2(0, y), Vector2(W, y), Color(0.3, 0.45, 1.0, 0.04), 2.0)
	var F := UiKit.display()
	var B := UiKit.body()
	UiKit.gold_text(self, F, Vector2(W * 0.5, 168), "SYNDICATE FIGHTING", 88, 1, 0.7)
	UiKit.hline_glow(self, 520, 1400, 214, UiKit.GOLD, 2.2)
	UiKit.text(self, B, Vector2(72, H - 36), VERSION, 20, Color(1, 1, 1, 0.38), 0, 3)
	if page == "settings":
		UiKit.text(self, F, Vector2(W * 0.5, 400), "SETTINGS", 48, Color(1, 1, 1), 1, 7)
		var box := Rect2(W * 0.5 - 420, 500, 840, 120)
		UiKit.glass(self, UiKit.cut_plate(box, 14.0), Color(0.04, 0.05, 0.1), 0.94, UiKit.GOLD, 2.0)
		UiKit.text(self, B, Vector2(W * 0.5, 548), "COMBO  /  MOVE  LIST  PROMPTS", 22, UiKit.STEEL, 1, 4)
		UiKit.text(self, F, Vector2(W * 0.5, 598), BindLabels.mode_name(), 40, UiKit.GOLD_HI, 1, 6)
		UiKit.text(self, B, Vector2(W * 0.5, 680), "Controller shows Xbox / pad faces (A X Y B).  Keyboard shows your keys (J K L ;).", 20, Color(1, 1, 1, 0.55), 1, 4)
		UiKit.text(self, B, Vector2(W * 0.5, 712), "Auto follows whether a pad is plugged in.", 20, Color(1, 1, 1, 0.45), 1, 4)
		UiKit.text(self, B, Vector2(W * 0.5, 1028), "LEFT / RIGHT / A  cycle     B  back", 20, Color(1, 1, 1, 0.4), 1, 3)
		return
	var y0 := 360.0
	for i in range(ITEMS.size()):
		var hot := i == cursor
		var r := Rect2(W * 0.5 - 280, y0 + i * 62.0 - 26, 560, 56)
		var edge := UiKit.GOLD if hot else Color(1, 1, 1, 0.12)
		UiKit.glass(self, UiKit.cut_plate(r, 12.0), Color(0.04, 0.05, 0.1), 0.92 if hot else 0.72, edge, 2.0 if hot else 1.2)
		var col := Color(1, 1, 1) if hot else Color(1, 1, 1, 0.55)
		UiKit.text(self, F, r.get_center() + Vector2(0, 14), ITEMS[i], 34 if hot else 30, col, 1, 6)
	if typing:
		var box := Rect2(W * 0.5 - 340, 880, 680, 70)
		UiKit.glass(self, UiKit.cut_plate(box, 12.0), Color(0.03, 0.04, 0.08), 0.95, UiKit.GOLD, 2.0)
		UiKit.text(self, B, Vector2(W * 0.5, 906), "HOST IP    " + join_ip + ("▌" if int(t * 2.0) % 2 == 0 else ""), 26, Color(1, 1, 1), 1, 4)
		UiKit.text(self, B, Vector2(W * 0.5, 938), "type address  ·  ENTER connect  ·  ESC cancel", 18, Color(1, 1, 1, 0.45), 1, 3)
	if toast_t > 0.0:
		UiKit.text(self, B, Vector2(W * 0.5, 1028), toast, 22, Color(1, 1, 1, clampf(toast_t, 0.0, 1.0)), 1, 4)
	else:
		UiKit.text(self, B, Vector2(W * 0.5, 1028), "UP / DOWN  move     A / ENTER  confirm     START  pick     F8  remap pad", 20, Color(1, 1, 1, 0.4), 1, 3)
