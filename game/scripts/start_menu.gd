class_name StartMenu
extends Control
## Title screen: Arcade, Versus, Online, Settings (sound / devices / binds / move list).
## Sprite Studio stays off the list; type STUDIO or press Ctrl+Alt+S.
## Create Fighter stays off the list; type FORGE, then the same password.
## Sealed fighters: type UNLOCK. Session or kept, from that page.

const Mix := preload("res://scripts/view/audio_mix.gd")
const Stats := preload("res://scripts/stats_book.gd")
const MoveSheet := preload("res://scripts/view/move_sheet.gd")
const PlayAccess := preload("res://scripts/play_access.gd")

const TITLE := "SLOPBOXERS SYNDICATE"
const CREDIT := "Cruz  ·  COMMODIOUS WORKS LLC"
const VERSION := "v0.0.2"
const W := 1920.0
const H := 1080.0
const MENU_ROW := 56.0
const ITEMS := ["ARCADE", "VERSUS", "TRAINING", "CHALLENGE", "SURVIVAL", "ONLINE", "MOVE LIST", "SETTINGS", "QUIT"]
const TAGS := ["SOLO", "LOCAL", "LAB", "CLOCK", "ENDLESS", "NET", "KIT", "SYSTEM", "EXIT"]
const ROW_X := 96.0
const ROW_Y := 436.0
const ROW_W := 820.0
const ROW_H := 48.0
const ROW_GAP := 50.0
const SHEAR := -0.16
const MODES := ["arcade", "versus", "training", "challenge", "survival", "online", "moves", "settings", "quit"]
const CHALLENGE_I := 3
const ONLINE_I := 5
const MOVES_I := 6
const SETTINGS_I := 7
const ON_ITEMS := ["HOST PUBLIC MATCH", "HOST LAN MATCH", "COPY JOIN LINK", "REMOTE PLAY  (STREAM)", "JOIN WITH LINK", "STOP HOST", "BACK"]
const SET_ITEMS := ["AUDIO", "GRAPHICS", "CONTROLS", "MOVE LIST", "PROMPTS", "BUTTON OVERHEAD", "ONLINE", "FORGED FIGHTERS", "HUD", "GAME SPEED", "GRAVITY", "RECORDS", "BACK"]
const GFX_VIS := 9
const SOUND := ["MASTER", "MUSIC", "VOICES", "FX"]
const SOUND_KEY := ["master", "music", "voices", "fx"]

signal picked(mode: String, extra: Dictionary)

var cursor := 0
var _click_frame := -1
var t := 0.0
var join_ip := ""
var typing := false
var toast := ""
var toast_t := 0.0
var sfx: Sfx
var hub: InputHub
var page := "root"
var bind_player := 0
var bind_row := 0
var capturing := false
var silent := ""
var forge_pw := ""
var forge_sent := false
var move_i := 0
var move_form := 0
var move_scroll := 0
var move_scroll_max := 0
var roster: Array = []
var unlock_i := 0
var fx
var attract := false
var reveal := 1.0
var _redraw_acc := 0.0
var gfx_scroll := 0
func setup(sound: Sfx, input_hub: InputHub = null) -> void:
	sfx = sound
	hub = input_hub
	roster = RosterLock.open_roster()
	position = Vector2.ZERO
	size = Vector2(W, H)
	mouse_filter = Control.MOUSE_FILTER_STOP
	process_mode = Node.PROCESS_MODE_ALWAYS
	Mix.ensure()
	ForgeSession.load_disk()
	RosterLock.load_disk()
	FighterDef.load_forge_show()
	if fx == null:
		var fx_script: Script = load("res://scripts/view/title_fx.gd")
		if fx_script != null:
			fx = fx_script.new()
			add_child(fx)

func begin_attract() -> void:
	attract = true
	reveal = 0.0
	page = "root"
	queue_redraw()

func _start_reveal() -> void:
	if not attract:
		return
	attract = false
	reveal = 0.0
	_blip()
	queue_redraw()

func handle_menu(act: String, player: int) -> void:
	if attract:
		_start_reveal()
		return
	if page == "root" and reveal < 0.98:
		return
	if capturing:
		if act == "back":
			capturing = false
			queue_redraw()
		return
	if page == "unlock":
		var seals := RosterLock.menu_list()
		if act == "up":
			unlock_i = posmod(unlock_i - 1, maxi(seals.size(), 1))
			_blip()
		elif act == "down":
			unlock_i = posmod(unlock_i + 1, maxi(seals.size(), 1))
			_blip()
		elif act == "left" or act == "right":
			if not seals.is_empty():
				RosterLock.toggle_hidden(String(seals[clampi(unlock_i, 0, seals.size() - 1)]))
				_blip()
		elif act == "confirm" or act == "start":
			if not seals.is_empty():
				RosterLock.cycle(String(seals[clampi(unlock_i, 0, seals.size() - 1)]))
				_blip()
		elif act == "back":
			page = "root"
			cursor = 0
			_blip()
		queue_redraw()
		return
	if page == "forge_pw":
		if act == "back":
			page = "root"
			forge_pw = ""
			forge_sent = false
			_blip()
		elif act == "confirm" or act == "start":
			_submit_forge_pw()
		queue_redraw()
		return
	if page == "online":
		if typing:
			if act == "confirm" or act == "start":
				_confirm()
			elif act == "back":
				typing = false
				queue_redraw()
			return
		_nav_list(act, ON_ITEMS.size(), func(): _pick_online())
		if act == "back":
			page = "root"
			cursor = ONLINE_I
			_blip()
		queue_redraw()
		return
	if page == "settings":
		_nav_list(act, SET_ITEMS.size(), func(): _pick_settings())
		if act == "back":
			page = "root"
			cursor = SETTINGS_I
			_blip()
		elif act == "left" or act == "right":
			if cursor == 4:
				BindLabels.cycle_mode()
				_blip()
			elif cursor == 5:
				BindLabels.toggle_overhead()
				_blip()
			elif cursor == 6:
				_cycle_play_link()
			elif cursor == 7:
				var on := FighterDef.toggle_show_forged()
				flash("Forged fighters  " + ("ON" if on else "OFF"))
				_blip()
				return
			elif cursor == 8:
				var hud_on := Hud.toggle()
				flash("HUD  " + ("ON" if hud_on else "OFF"))
				_blip()
				return
			elif cursor == 9:
				DevTune.cycle_speed(-1 if act == "left" else 1)
				_blip()
			elif cursor == 10:
				DevTune.cycle_gravity(-1 if act == "left" else 1)
				_blip()
		queue_redraw()
		return
	if page == "challenge":
		_nav_list(act, 4, func(): _pick_challenge())
		if act == "back":
			page = "root"
			cursor = CHALLENGE_I
			_blip()
		queue_redraw()
		return
	if page == "records":
		_nav_list(act, Stats.page_lines().size() + 1, func():
			page = "settings"
			cursor = 11
			_blip()
		)
		if act == "back":
			page = "settings"
			cursor = 11
			_blip()
		queue_redraw()
		return
	if page == "dev":
		_nav_list(act, 3, func():
			if cursor == 2:
				page = "settings"
				cursor = 9
				_blip()
		)
		if act == "left" or act == "right":
			var step := -1 if act == "left" else 1
			if cursor == 0:
				DevTune.cycle_speed(step)
				_blip()
			elif cursor == 1:
				DevTune.cycle_gravity(step)
				_blip()
		elif act == "back":
			page = "settings"
			cursor = 9
			_blip()
		queue_redraw()
		return
	if page == "graphics":
		_nav_list(act, Gfx.menu_len(), func(): _pick_gfx())
		if act == "left" or act == "right":
			_nudge_gfx(-1 if act == "left" else 1)
		elif act == "back":
			page = "settings"
			cursor = 1
			_blip()
		gfx_scroll = Gfx.clamp_scroll(cursor, gfx_scroll, GFX_VIS)
		queue_redraw()
		return
	if page == "sound":
		_nav_list(act, SOUND.size() + 1)
		if act == "left" or act == "right":
			if cursor < SOUND.size():
				var k := String(SOUND_KEY[cursor])
				Mix.set_bus(k, clampf(_mix_val(k) + (-0.1 if act == "left" else 0.1), 0.0, 1.0))
				if sfx:
					sfx.apply_music_mix()
				_blip()
		elif act == "confirm" or act == "start":
			if cursor >= SOUND.size():
				page = "settings"
				cursor = 0
			elif String(SOUND_KEY[cursor]) == "voices":
				var on := Mix.toggle_voices()
				flash("Voices  " + ("ON" if on else "OFF"))
				_blip()
		elif act == "back":
			page = "settings"
			cursor = 0
		queue_redraw()
		return
	if page == "controls":
		_controls(act, player)
		queue_redraw()
		return
	if page == "moves":
		roster = _move_roster()
		if act == "left" or act == "right":
			if not roster.is_empty():
				move_i = posmod(move_i + (1 if act == "right" else -1), roster.size())
				move_form = 0
				move_scroll = 0
				_blip()
		elif act == "up":
			move_scroll = maxi(move_scroll - 1, 0)
			_blip()
		elif act == "down":
			move_scroll = mini(move_scroll + 1, move_scroll_max)
			_blip()
		elif act == "alt_up" or act == "alt_down":
			if _move_fid() == "ill_mask":
				move_form = 1 - move_form
				move_scroll = 0
				_blip()
		elif act == "back" or act == "start" or act == "tab":
			page = "root"
			cursor = MOVES_I
			_blip()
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
			_blip()
		"down":
			cursor = (cursor + 1) % ITEMS.size()
			_blip()
		"confirm", "start":
			_confirm()
		"back":
			cursor = ITEMS.size() - 1
		"tab":
			page = "moves"
			move_scroll = 0
			roster = _move_roster()
			_blip()
	queue_redraw()

func _nav_list(act: String, n: int, on_ok: Callable = Callable()) -> void:
	if act == "up":
		cursor = posmod(cursor - 1, n)
		_blip()
	elif act == "down":
		cursor = posmod(cursor + 1, n)
		_blip()
	elif (act == "confirm" or act == "start") and on_ok.is_valid():
		on_ok.call()

func _pick_settings() -> void:
	match cursor:
		0:
			page = "sound"
			cursor = 0
		1:
			_open_graphics()
			return
		2:
			page = "controls"
			cursor = 0
			bind_row = 0
			bind_player = 0
		3:
			page = "moves"
			roster = _move_roster()
		4:
			BindLabels.cycle_mode()
		5:
			BindLabels.toggle_overhead()
		6:
			_open_online()
			return
		7:
			var forged_on := FighterDef.toggle_show_forged()
			flash("Forged fighters  " + ("ON" if forged_on else "OFF"))
			_blip()
			return
		8:
			var hud_on := Hud.toggle()
			flash("HUD  " + ("ON" if hud_on else "OFF"))
			_blip()
			queue_redraw()
			return
		9:
			DevTune.cycle_speed(1)
		10:
			DevTune.cycle_gravity(1)
		11:
			page = "records"
			cursor = 0
		12:
			page = "root"
			cursor = SETTINGS_I
	_blip()

func _controls(act: String, _player: int) -> void:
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
		_blip()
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

func _confirm() -> void:
	if typing:
		var ip := join_ip.strip_edges()
		if ip == "":
			flash("Paste a link, room code, or IP  (Ctrl+V)")
			queue_redraw()
			return
		typing = false
		if sfx:
			sfx.play("confirm", -4.0)
		picked.emit("join", {"ip": ip})
		return
	if page == "online":
		_pick_online()
		return
	var m: String = MODES[cursor]
	if m == "moves":
		page = "moves"
		move_scroll = 0
		roster = _move_roster()
		if sfx:
			sfx.play("confirm", -4.0)
		queue_redraw()
		return
	if m == "settings":
		page = "settings"
		cursor = 0
		PlayAccess.kick_status()
		if sfx:
			sfx.play("confirm", -4.0)
		queue_redraw()
		return
	if m == "online":
		_open_online()
		return
	if m == "challenge":
		page = "challenge"
		cursor = 0
		if sfx:
			sfx.play("confirm", -4.0)
		queue_redraw()
		return
	if sfx:
		sfx.play("confirm", -4.0)
	picked.emit(m, {})

func _process(delta: float) -> void:
	t += delta
	var busy := attract or reveal < 1.0 or toast_t > 0.0
	if not attract and reveal < 1.0:
		reveal = minf(1.0, reveal + delta / 1.15)
	if toast_t > 0.0:
		toast_t = maxf(0.0, toast_t - delta)
	if page == "settings" or page == "online":
		var was := PlayAccess.cached_status
		PlayAccess.pump_status()
		if PlayAccess._status_step == "" and PlayAccess.cached_status != was:
			queue_redraw()
	# The backdrop animates on its own. Redrawing the type every frame was stalling input.
	_redraw_acc += delta
	var step := 0.033 if busy else 0.1
	if _redraw_acc >= step:
		_redraw_acc = 0.0
		queue_redraw()

func flash(msg: String) -> void:
	toast = msg
	toast_t = 3.2
	queue_redraw()


func _open_graphics() -> void:
	page = "graphics"
	cursor = 0
	gfx_scroll = 0
	Gfx.ensure()
	if sfx:
		sfx.play("confirm", -4.0)
	queue_redraw()


func _nudge_gfx(dir: int) -> void:
	if cursor >= Gfx.SETTING_ROWS or cursor == Gfx.R_RESET:
		return
	Gfx.cycle(cursor, dir)
	_blip()


func _pick_gfx() -> void:
	if cursor == Gfx.SETTING_ROWS:
		page = "settings"
		cursor = 1
		_blip()
		return
	if cursor == Gfx.R_RESET:
		Gfx.reset()
		flash("Graphics defaults restored")
		_blip()
		return
	Gfx.cycle(cursor, 1)
	_blip()


func _pick_challenge() -> void:
	if cursor == 3:
		page = "root"
		cursor = CHALLENGE_I
		_blip()
		return
	var kind: String = ["time", "damage", "super"][cursor]
	flash(Stats.line(kind))
	_blip()
	picked.emit("challenge", {"kind": kind})

func _open_online() -> void:
	page = "online"
	cursor = 0
	typing = false
	PlayAccess.kick_status()
	if sfx:
		sfx.play("confirm", -4.0)
	queue_redraw()


func _pick_online() -> void:
	match cursor:
		0:
			flash("Starting public host...")
			_blip()
			_emit_host.call_deferred(true)
			return
		1:
			flash("Starting LAN host...")
			_blip()
			_emit_host.call_deferred(false)
			return
		2:
			flash(PlayAccess.copy_join_link())
			_blip()
			return
		3:
			_blip()
			_emit_remote.call_deferred()
			return
		4:
			typing = true
			flash("Paste the link (Ctrl+V), then Enter")
			_blip()
			queue_redraw()
			return
		5:
			var err := PlayAccess.stop_server()
			PlayAccess.last_url = ""
			PlayAccess.last_room = ""
			PlayAccess.cached_status = "OFF"
			PlayAccess.kick_status()
			flash(err if err != "" else "Host is offline")
			_blip()
			return
		6:
			page = "root"
			cursor = ONLINE_I
	_blip()


func _emit_host(want_public: bool) -> void:
	if not is_inside_tree():
		return
	picked.emit("host", {"public": want_public})


func _emit_remote() -> void:
	if not is_inside_tree():
		return
	picked.emit("remote", {})


func _join_box() -> Rect2:
	return Rect2(ROW_X, 740, 820, 80)


func _cycle_play_link() -> void:
	var result := PlayAccess.cycle_mode()
	if result != "OFF" and result != "LAN" and result != "PUBLIC" and result != "HOSTED" and result != "WEB":
		flash(result)
	else:
		flash("Play link  " + PlayAccess.status_label())
	_blip()
	queue_redraw()

func _unlock_studio() -> void:
	silent = ""
	if sfx:
		sfx.play("confirm", -4.0)
	picked.emit("studio", {})

func _feed_silent(ch: String) -> void:
	if page != "root" or typing or capturing:
		return
	silent += ch.to_upper()
	if silent.length() > 12:
		silent = silent.substr(silent.length() - 12, 12)
	if silent.ends_with("FORGE"):
		_unlock_forge()
	elif silent.ends_with("STUDIO"):
		_unlock_studio()
	elif silent.ends_with("UNLOCK"):
		_open_unlock()


func _open_unlock() -> void:
	silent = ""
	page = "unlock"
	unlock_i = 0
	if sfx:
		sfx.play("confirm", -4.0)
	queue_redraw()


func _unlock_forge() -> void:
	silent = ""
	if ForgeSession.admin:
		if sfx:
			sfx.play("confirm", -4.0)
		picked.emit("forge", {})
		return
	page = "forge_pw"
	forge_pw = ""
	forge_sent = false
	queue_redraw()


func _submit_forge_pw() -> void:
	if forge_sent:
		return
	var pw := forge_pw.strip_edges()
	if not StudioAccess.has_password():
		var err := StudioAccess.set_password(pw)
		if err != "":
			flash(err)
			return
	elif not StudioAccess.password_ok(pw):
		flash("Wrong password")
		forge_pw = ""
		return
	forge_sent = true
	ForgeSession.grant()
	forge_pw = ""
	page = "root"
	if sfx:
		sfx.play("confirm", -4.0)
	picked.emit("forge", {})

func feed_capture(ev: InputEvent) -> bool:
	if not capturing:
		return false
	if ev is InputEventKey and ev.pressed and not ev.echo:
		if ev.keycode == KEY_ESCAPE:
			capturing = false
			queue_redraw()
			return true
		if hub:
			hub.bind_key(bind_player, bind_row - 6, ev)
		capturing = false
		_blip()
		queue_redraw()
		return true
	if ev is InputEventJoypadButton and ev.pressed and hub:
		if ev.button_index == JOY_BUTTON_START:
			return true
		hub.bind_action(bind_player, bind_row - 6, ev)
		capturing = false
		_blip()
		queue_redraw()
		return true
	return false

func _unhandled_input(ev: InputEvent) -> void:
	if attract and ev is InputEvent and ev.is_pressed() and not ev.is_echo():
		_start_reveal()
		get_viewport().set_input_as_handled()
		return
	if feed_capture(ev):
		get_viewport().set_input_as_handled()
		return
	if page == "forge_pw" and ev is InputEventKey and ev.pressed and not ev.echo:
		if ev.keycode == KEY_ENTER or ev.keycode == KEY_KP_ENTER:
			_submit_forge_pw()
		elif ev.keycode == KEY_ESCAPE:
			page = "root"
			forge_pw = ""
			forge_sent = false
		elif ev.keycode == KEY_BACKSPACE:
			forge_pw = forge_pw.substr(0, maxi(forge_pw.length() - 1, 0))
		elif ev.unicode >= 32 and ev.unicode < 127 and forge_pw.length() < 64:
			forge_pw += char(ev.unicode)
		queue_redraw()
		get_viewport().set_input_as_handled()
		return
	if ev is InputEventKey and ev.pressed and not ev.echo:
		if ev.ctrl_pressed and ev.alt_pressed and ev.keycode == KEY_S:
			_unlock_studio()
			get_viewport().set_input_as_handled()
			return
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
		elif ev.ctrl_pressed and ev.keycode == KEY_V:
			join_ip = DisplayServer.clipboard_get().strip_edges()
			if join_ip.length() > 240:
				join_ip = join_ip.substr(0, 240)
			get_viewport().set_input_as_handled()
		else:
			var ch := char(ev.unicode)
			if ch.length() == 1 and ch >= " " and ch <= "~" and ch != " ":
				if join_ip.length() < 240:
					join_ip += ch
			get_viewport().set_input_as_handled()
		queue_redraw()
		return
	if ev is InputEventKey and ev.pressed and not ev.echo:
		var letter := char(ev.unicode)
		if page == "root" and not typing and letter.length() == 1 and letter.to_lower() != letter.to_upper():
			_feed_silent(letter)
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
			KEY_TAB:
				if page == "moves":
					handle_menu("tab", 0)
				elif page == "root":
					handle_menu("tab", 0)
				get_viewport().set_input_as_handled()
			KEY_ESCAPE:
				if page != "root":
					handle_menu("back", 0)
				elif typing:
					typing = false
					queue_redraw()
				else:
					cursor = ITEMS.size() - 1
					queue_redraw()
				get_viewport().set_input_as_handled()
	elif ev is InputEventMouseButton and ev.pressed and ev.button_index == MOUSE_BUTTON_WHEEL_UP and (page == "moves" or page == "graphics"):
		handle_menu("up", 0)
	elif ev is InputEventMouseButton and ev.pressed and ev.button_index == MOUSE_BUTTON_WHEEL_DOWN and (page == "moves" or page == "graphics"):
		handle_menu("down", 0)
	elif ev is InputEventMouseButton and ev.pressed and ev.button_index == MOUSE_BUTTON_LEFT:
		_click(ev.position)
	elif ev is InputEventScreenTouch and ev.pressed:
		_click(Pointer.pos(self, ev))

func _gui_input(ev: InputEvent) -> void:
	if ev is InputEventMouseButton and ev.pressed and ev.button_index == MOUSE_BUTTON_LEFT:
		_click(ev.position)
		accept_event()
	elif ev is InputEventScreenTouch and ev.pressed:
		_click(Pointer.pos(self, ev))
		accept_event()
	elif ev is InputEventMouseButton and ev.pressed and page == "graphics":
		if ev.button_index == MOUSE_BUTTON_WHEEL_UP:
			handle_menu("up", 0)
			accept_event()
		elif ev.button_index == MOUSE_BUTTON_WHEEL_DOWN:
			handle_menu("down", 0)
			accept_event()


func _root_item_rect(i: int) -> Rect2:
	return Rect2(ROW_X, ROW_Y + float(i) * ROW_GAP, ROW_W, ROW_H)

func _root_slab_rect() -> Rect2:
	var a := _root_item_rect(0)
	var b := _root_item_rect(ITEMS.size() - 1)
	return Rect2(a.position.x - 24.0, a.position.y - 20.0, a.size.x + 48.0, b.end.y - a.position.y + 40.0)

func _click(pos: Vector2) -> void:
	var frame := Engine.get_process_frames()
	if frame == _click_frame:
		return
	_click_frame = frame
	if attract:
		_start_reveal()
		accept_event()
		return
	if page == "root" and reveal < 0.98:
		accept_event()
		return
	if page == "root":
		for i in range(ITEMS.size()):
			if _root_item_rect(i).has_point(pos):
				cursor = i
				_confirm()
				accept_event()
				return
	elif page == "settings":
		for i in range(SET_ITEMS.size()):
			if _list_rect(i).has_point(pos):
				cursor = i
				_pick_settings()
				accept_event()
				return
	elif page == "challenge":
		for i in range(4):
			if _list_rect(i).has_point(pos):
				cursor = i
				_pick_challenge()
				accept_event()
				return
	elif page == "records":
		if _list_rect(Stats.page_lines().size()).has_point(pos):
			page = "settings"
			cursor = 11
			_blip()
			accept_event()
			return
	elif page == "dev":
		for i in range(3):
			if _list_rect(i).has_point(pos):
				cursor = i
				if i == 0:
					DevTune.cycle_speed(1)
				elif i == 1:
					DevTune.cycle_gravity(1)
				else:
					page = "settings"
					cursor = 9
				_blip()
				accept_event()
				return
	elif page == "graphics":
		var vis := mini(GFX_VIS, Gfx.menu_len())
		for i in range(vis):
			if _list_rect(i).has_point(pos):
				cursor = gfx_scroll + i
				_pick_gfx()
				accept_event()
				return
	elif page == "online":
		for i in range(ON_ITEMS.size()):
			if _list_rect(i).has_point(pos):
				cursor = i
				_pick_online()
				accept_event()
				return
		if typing and _join_box().has_point(pos):
			join_ip = DisplayServer.clipboard_get().strip_edges()
			if join_ip.length() > 240:
				join_ip = join_ip.substr(0, 240)
			flash("Pasted. Press Enter to connect.")
			queue_redraw()
			accept_event()
			return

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

func _blip() -> void:
	if sfx:
		sfx.play("blip", -8.0)
	if fx:
		fx.bump()

func _move_roster() -> Array:
	var out: Array = RosterLock.open_roster()
	FighterDef.load_forge_show()
	if not FighterDef.show_forged:
		return out
	for raw in FighterDef.playable_ids(true):
		var fid := String(raw)
		if FileAccess.file_exists("res://data/fighters/%s.json" % fid):
			continue
		if FighterDef.forge_is_playable(fid) and not RosterLock.is_hidden(fid) and not out.has(fid):
			out.append(fid)
	return out


func _move_fid() -> String:
	if roster.is_empty():
		return ""
	return String(roster[clampi(move_i, 0, roster.size() - 1)])

func _sheared(r: Rect2) -> PackedVector2Array:
	var pts := PackedVector2Array()
	var corners := [r.position, Vector2(r.end.x, r.position.y), r.end, Vector2(r.position.x, r.end.y)]
	for p in corners:
		pts.append(Vector2(p.x + (p.y - r.position.y) * SHEAR, p.y))
	return pts

func _skew_text(font: Font, baseline: Vector2, text: String, size: int, col: Color) -> void:
	var xf := Transform2D(Vector2(1, 0), Vector2(SHEAR, 1), baseline)
	draw_set_transform_matrix(xf)
	draw_string(font, Vector2.ZERO, text, HORIZONTAL_ALIGNMENT_LEFT, -1, size, col)
	draw_set_transform_matrix(Transform2D.IDENTITY)

func _list_rect(i: int) -> Rect2:
	return Rect2(ROW_X, 268.0 + float(i) * ROW_GAP, ROW_W, ROW_H)

func _piece(i: int) -> float:
	if attract:
		return 0.0
	var start := 0.05 + float(i) * 0.075
	return clampf((reveal - start) / 0.2, 0.0, 1.0)

func _paint_chrome(B: Font, fade: float = 1.0) -> void:
	if fade <= 0.02:
		return
	var dot := 0.45 + 0.55 * (0.5 + 0.5 * sin(t * 4.4))
	draw_circle(Vector2(78, 52), 5.0, Color(UiKit.HOT.r, UiKit.HOT.g, UiKit.HOT.b, dot * fade))
	draw_circle(Vector2(78, 52), 10.0, Color(UiKit.HOT.r, UiKit.HOT.g, UiKit.HOT.b, 0.18 * dot))
	var dim := Color(UiKit.DIM.r, UiKit.DIM.g, UiKit.DIM.b, fade)
	UiKit.text(self, B, Vector2(94, 58), "SYS  //  READY", 15, dim, 0, 2)
	UiKit.text(self, B, Vector2(W - 96, 58), "ARCADE    /    %s    /    COMMODIOUS WORKS" % VERSION, 15, dim, 2, 2)
	var rail := "SLOPBOXERS SYNDICATE    //    ARCADE EDITION    //    2026"
	draw_set_transform(Vector2(W - 78, H * 0.62), -PI * 0.5, Vector2.ONE)
	UiKit.text(self, B, Vector2.ZERO, rail, 14, Color(UiKit.DIM.r, UiKit.DIM.g, UiKit.DIM.b, 0.7 * fade), 1, 2)
	draw_set_transform(Vector2.ZERO, 0.0, Vector2.ONE)
	var hy := 168.0
	var hh := 640.0
	var shift := UiKit.pingpong(t * 22.0, 18.0)
	for i in range(-2, 40):
		var y := hy + float(i) * 18.0 - shift
		if y < hy - 2.0 or y > hy + hh:
			continue
		var hot := posmod(i, 2) == 0
		var stripe := Color(UiKit.HOT.r, UiKit.HOT.g, UiKit.HOT.b, fade) if hot else Color(0.04, 0.04, 0.06, fade)
		draw_rect(Rect2(W - 46, y, 16, 9), stripe)
	draw_line(Vector2(96, 1004), Vector2(W - 96, 1004), Color(1, 1, 1, 0.08), 1.0)
	UiKit.text(self, B, Vector2(96, 1040), "UP  DOWN    NAVIGATE", 16, dim, 0, 2)
	UiKit.text(self, B, Vector2(430, 1040), "%s    CONFIRM" % BindLabels.confirm_name(0), 16, dim, 0, 2)
	UiKit.text(self, B, Vector2(760, 1040), "%s    BACK" % BindLabels.back_name(0), 16, dim, 0, 2)
	UiKit.text(self, B, Vector2(W - 96, 1040), CREDIT, 16, dim, 2, 2)

func _hype_word(F: Font, pos: Vector2, text: String, size: int, fill: Color, shade: float, beat: float, hype: float) -> void:
	if shade <= 0.02:
		return
	UiKit.text(self, F, pos + Vector2(7, 5), text, size, Color(0, 0, 0, 0.58 * shade), 1, 0)
	UiKit.text(self, F, pos + Vector2(5.0 + beat * 2.0, 3.0), text, size, Color(0.15, 0.72, 1.0, (0.20 + beat * 0.14) * shade), 1, 0)
	UiKit.text(self, F, pos + Vector2(-5.0 - hype * 2.0, -3.0), text, size, Color(1.0, 0.22, 0.48, (0.16 + hype * 0.12) * shade), 1, 0)
	UiKit.text(self, F, pos, text, size, Color(fill.r, fill.g, fill.b, shade), 1, 8)

func _paint_attract(F: Font, B: Font, shade: float) -> void:
	if shade <= 0.03:
		return
	var beat := 0.5 + 0.5 * sin(t * 3.4)
	var hype := 0.5 + 0.5 * sin(t * 6.2 + 0.8)
	var bob := sin(t * 1.55) * 5.0
	var cx := W * 0.5
	var mid := H * 0.42 + bob
	draw_circle(Vector2(cx, mid - 8.0), 210.0 + beat * 18.0, Color(1.0, 0.22, 0.32, 0.06 * shade))
	draw_circle(Vector2(cx, mid - 8.0), 130.0 + hype * 12.0, Color(1.0, 0.78, 0.28, 0.07 * shade))
	var chip := "ARCADE  EDITION"
	UiKit.text(self, B, Vector2(cx, mid - 118.0), chip, 20, Color(UiKit.GOLD_HI.r, UiKit.GOLD_HI.g, UiKit.GOLD_HI.b, (0.72 + beat * 0.28) * shade), 1, 3)
	UiKit.hline_glow(self, cx - 340.0, cx - 118.0, mid - 126.0, UiKit.GOLD, 2.2)
	UiKit.hline_glow(self, cx + 118.0, cx + 340.0, mid - 126.0, UiKit.GOLD, 2.2)
	UiKit.diamond(self, Vector2(cx - 96.0, mid - 126.0), 5.0 + beat * 1.5, UiKit.GOLD_HI, UiKit.GOLD)
	UiKit.diamond(self, Vector2(cx + 96.0, mid - 126.0), 5.0 + beat * 1.5, UiKit.GOLD_HI, UiKit.GOLD)
	_hype_word(F, Vector2(cx, mid - 28.0), "SLOPBOXERS", 86, Color(1.0, 0.96, 0.88), shade, beat, hype)
	_hype_word(F, Vector2(cx, mid + 62.0), "SYNDICATE", 86, Color(1.0, 0.28, 0.22), shade, hype, beat)
	var rule_y := mid + 92.0
	UiKit.hline_glow(self, cx - 420.0, cx - 28.0, rule_y, UiKit.HOT, 2.6)
	UiKit.hline_glow(self, cx + 28.0, cx + 420.0, rule_y, UiKit.HOT, 2.6)
	UiKit.diamond(self, Vector2(cx, rule_y), 7.0 + hype * 2.0, UiKit.GOLD_HI, UiKit.HOT)
	for i in range(14):
		var spin := t * (1.1 + float(i) * 0.07) + float(i) * 1.7
		var rad := 210.0 + 70.0 * sin(spin * 0.85)
		var px := cx + cos(spin) * rad
		var py := mid + 10.0 + sin(spin * 1.15) * 70.0
		var fl := (0.18 + 0.55 * absf(sin(t * 4.0 + float(i)))) * shade
		draw_circle(Vector2(px, py), 1.6 + fl * 2.2, Color(1.0, 0.82, 0.4, fl))
	var sweep := UiKit.pingpong(t * 380.0, 980.0) - 490.0
	draw_rect(Rect2(cx + sweep, mid - 108.0, 90, 196), Color(1, 1, 1, 0.05 * shade))
	var pulse := 0.58 + 0.42 * sin(t * 2.35)
	var prompt := Vector2(cx, mid + 188.0)
	UiKit.text(self, F, prompt + Vector2(0, 6), "PRESS ANY BUTTON", 48, Color(0, 0, 0, 0.5 * shade), 1, 0)
	UiKit.text(self, F, prompt + Vector2(3, 2), "PRESS ANY BUTTON", 48, Color(0.15, 0.7, 1.0, 0.18 * pulse * shade), 1, 0)
	UiKit.text(self, F, prompt, "PRESS ANY BUTTON", 48, Color(1, 1, 1, pulse * shade), 1, 7, Color(1.0, 0.72, 0.22, 0.55 * pulse * shade))
	UiKit.text(self, B, Vector2(cx, prompt.y + 42.0), CREDIT, 18, Color(1, 1, 1, 0.38 * shade), 1, 3)

func _paint_word(F: Font, baseline: Vector2, text: String, size: int, fill: Color, fade: float = 1.0) -> void:
	if fade <= 0.02:
		return
	baseline.x += (1.0 - fade) * -80.0
	for i in range(3, 0, -1):
		var k := float(i)
		_skew_text(F, baseline + Vector2(k * 2.1, k * 2.4), text, size, Color(0.08, 0.01, 0.03, 0.5 * fade))
	_skew_text(F, baseline, text, size, Color(fill.r, fill.g, fill.b, fill.a * fade))

func _paint_row(F: Font, B: Font, r: Rect2, label: String, hot: bool, idx: String, tag: String, fade: float = 1.0) -> void:
	if fade <= 0.02:
		return
	r.position.x += (1.0 - fade) * -72.0
	var pts := _sheared(r)
	if hot:
		draw_polygon(pts, PackedColorArray([
			Color(1.0, 0.16, 0.35, fade),
			Color(1.0, 0.55, 0.12, fade),
			Color(1.0, 0.82, 0.28, fade),
			Color(1.0, 0.28, 0.16, fade),
		]))
		var sweep := UiKit.pingpong(t * 220.0, r.size.x + 40.0) - 20.0
		draw_rect(Rect2(r.position.x + sweep, r.position.y, 70, r.size.y), Color(1, 1, 1, 0.16 * fade))
	var ink := Color(0.04, 0.04, 0.07, fade) if hot else Color(0.91, 0.93, 0.98, fade)
	var dim := Color(0.04, 0.04, 0.07, 0.7 * fade) if hot else Color(UiKit.DIM.r, UiKit.DIM.g, UiKit.DIM.b, fade)
	UiKit.text(self, B, Vector2(r.position.x + 18, r.position.y + 32), idx, 16, dim, 0, 2)
	_skew_text(F, Vector2(r.position.x + 78, r.position.y + 36), label, 34 if hot else 30, ink)
	if tag != "":
		UiKit.text(self, B, Vector2(r.end.x - 18, r.position.y + 32), tag, 13, dim, 2, 2)

func _draw() -> void:
	var F := UiKit.display()
	var B := UiKit.body()
	if page != "moves" and not (page == "root" and attract):
		_paint_chrome(B, 1.0 if page != "root" else _piece(0))
	match page:
		"settings":
			var set_rows := [
				"AUDIO",
				"GRAPHICS",
				"CONTROLS",
				"MOVE LIST",
				"PROMPTS    " + BindLabels.mode_name(),
				"BUTTON OVERHEAD    " + ("ON" if BindLabels.show_overhead else "OFF"),
				"ONLINE    " + PlayAccess.status_label(),
				"FORGED FIGHTERS    " + ("ON" if FighterDef.show_forged else "OFF"),
				"HUD    " + ("ON" if Hud.shown else "OFF"),
				"GAME SPEED    " + DevTune.speed_label(),
				"GRAVITY    " + DevTune.gravity_label(),
				"RECORDS",
				"BACK",
			]
			_list(F, B, set_rows, cursor, BindLabels.menu_pair(0))
		"challenge":
			_list(F, B, [
				"TIME ATTACK    KO 3    " + Stats.line("time"),
				"DAMAGE RACE    2500    " + Stats.line("damage"),
				"SUPER CLOCK    45s    " + Stats.line("super"),
				"BACK",
			], cursor, "ESC  back")
		"records":
			var lines: PackedStringArray = Stats.page_lines()
			var rows: Array = []
			for line in lines:
				rows.append(line)
			rows.append("BACK")
			_list(F, B, rows, cursor, "ESC  back")
		"dev":
			_list(F, B, [
				"GAME SPEED    " + DevTune.speed_label(),
				"GRAVITY    " + DevTune.gravity_label(),
				"BACK",
			], cursor, "LEFT / RIGHT  change     ESC  back")
		"graphics":
			var gfx_rows: Array = []
			var vis := mini(GFX_VIS, Gfx.menu_len())
			gfx_scroll = Gfx.clamp_scroll(cursor, gfx_scroll, GFX_VIS)
			for i in range(vis):
				gfx_rows.append(Gfx.row_label(gfx_scroll + i))
			var hot := cursor - gfx_scroll
			_list(F, B, gfx_rows, hot, "LEFT / RIGHT  change     ENTER  cycle     ESC  back")
			if gfx_scroll > 0:
				UiKit.text(self, B, Vector2(ROW_X, 250), "▲", 18, UiKit.GOLD_HI, 0, 2)
			if gfx_scroll + vis < Gfx.menu_len():
				UiKit.text(self, B, Vector2(ROW_X, 760), "▼  scroll", 16, UiKit.DIM, 0, 2)
		"sound":
			var rows: Array = []
			for i in range(SOUND.size()):
				rows.append("%s    %s" % [SOUND[i], Mix.shown(_mix_val(String(SOUND_KEY[i])))])
			rows.append("BACK")
			var voice_enter := "voices on" if not Mix.voices_on() else "voices off"
			_list(F, B, rows, cursor, "LEFT quieter   RIGHT louder   ENTER  %s     %s  back" % [
				voice_enter, BindLabels.back_name(0)])
		"controls":
			_paint_controls(F, B)
		"moves":
			_paint_moves(F, B)
		"forge_pw":
			_paint_forge_pw(F, B)
		"unlock":
			_paint_unlock(F, B)
		"online":
			var link := PlayAccess.last_url
			if link == "":
				link = "no room yet"
			_list(F, B, ON_ITEMS, cursor, "STATUS  %s     ROOM  %s" % [
				PlayAccess.status_label(), PlayAccess.last_room if PlayAccess.last_room != "" else "-"])
			UiKit.text(self, B, Vector2(ROW_X, 670), "PUBLIC  internet link     LAN  same Wi-Fi     STREAM  they play on this PC", 16, UiKit.DIM, 0, 2)
			UiKit.text(self, B, Vector2(ROW_X, 706), link, 18, UiKit.GOLD_HI, 0, 2)
			if typing:
				var box := _join_box()
				draw_colored_polygon(_sheared(box), Color(0.04, 0.04, 0.07, 0.94))
				var shown := join_ip if join_ip.strip_edges() != "" else "CLICK TO PASTE  /  CTRL+V  /  TYPE LINK"
				var ink := Color(1, 1, 1) if join_ip.strip_edges() != "" else Color(1, 1, 1, 0.35)
				UiKit.text(self, B, Vector2(ROW_X + 24, box.position.y + 34), shown + ("▌" if int(t * 2.0) % 2 == 0 else ""), 20, ink, 0, 3)
				UiKit.text(self, B, Vector2(ROW_X + 24, box.position.y + 62), "ENTER CONNECT     ESC CANCEL", 14, UiKit.DIM, 0, 2)
		_:
			var a0 := _piece(0)
			var a1 := _piece(1)
			var a2 := _piece(2)
			_paint_word(F, Vector2(108, 168), "ARCADE FIGHTER", 18, UiKit.HOT, a0)
			_paint_word(F, Vector2(100, 268), "SLOPBOXERS", 92, Color(1.0, 0.96, 0.90), a1)
			_paint_word(F, Vector2(108, 368), "SYNDICATE", 92, Color(1.0, 0.32, 0.22), a2)
			if a2 > 0.02:
				var rule := PackedVector2Array([
					Vector2(108 + (1.0 - a2) * -80.0, 396), Vector2(620, 396), Vector2(600, 400), Vector2(108 + (1.0 - a2) * -80.0, 400),
				])
				draw_polygon(rule, PackedColorArray([
					Color(UiKit.HOT.r, UiKit.HOT.g, UiKit.HOT.b, a2),
					Color(UiKit.HOT2.r, UiKit.HOT2.g, UiKit.HOT2.b, a2),
					Color(UiKit.HOT2.r, UiKit.HOT2.g, UiKit.HOT2.b, 0),
					Color(UiKit.HOT.r, UiKit.HOT.g, UiKit.HOT.b, 0),
				]))
			for i in range(ITEMS.size()):
				var tag := String(TAGS[i]) if i < TAGS.size() else ""
				_paint_row(F, B, _root_item_rect(i), ITEMS[i], i == cursor, "%02d" % (i + 1), tag, _piece(3 + i))
			if typing:
				var box := Rect2(ROW_X, 910, 820, 72)
				draw_colored_polygon(_sheared(box), Color(0.04, 0.04, 0.07, 0.94))
				var shown := join_ip if join_ip.strip_edges() != "" else "PASTE LINK  /  ROOM  /  IP"
				var ink := Color(1, 1, 1) if join_ip.strip_edges() != "" else Color(1, 1, 1, 0.35)
				UiKit.text(self, B, Vector2(ROW_X + 24, 942), shown + ("▌" if int(t * 2.0) % 2 == 0 else ""), 22, ink, 0, 3)
				UiKit.text(self, B, Vector2(ROW_X + 24, 970), "CTRL+V PASTE     ENTER CONNECT     ESC CANCEL", 14, UiKit.DIM, 0, 2)
	if page == "root" and (attract or reveal < 1.0):
		var shade := 1.0 if attract else clampf(1.0 - reveal * 1.25, 0.0, 1.0)
		draw_rect(Rect2(0, 0, W, H), Color(0.02, 0.02, 0.04, 0.38 * shade))
		_paint_attract(F, B, shade)
	if toast_t > 0.0 and not attract:
		UiKit.text(self, B, Vector2(W * 0.5, 980), toast, 22, Color(1, 1, 1, clampf(toast_t, 0.0, 1.0)), 1, 4)

func _list(F: Font, B: Font, items: Array, hot: int, foot: String) -> void:
	_paint_word(F, Vector2(108, 200), page.to_upper(), 64, Color(1, 0.95, 0.9))
	for i in range(items.size()):
		var label := String(items[i])
		_paint_row(F, B, _list_rect(i), label, i == hot, "%02d" % (i + 1), "")
	UiKit.text(self, B, Vector2(ROW_X, 980), foot, 16, UiKit.DIM, 0, 2)

func _paint_controls(F: Font, B: Font) -> void:
	UiKit.text(self, F, Vector2(W * 0.5, 268), "CONTROLS", 40, Color(1, 1, 1), 1, 6)
	var p1 := hub.pad_line(0) if hub else "Keyboard"
	var p2 := hub.pad_line(1) if hub else "Keyboard"
	var pad_on := true if hub == null else hub.pad_enabled
	var head := [
		"P1 DEVICE    " + p1,
		"P2 DEVICE    " + p2,
		"CONTROLLER    " + ("ON" if pad_on else "OFF"),
		"PROMPTS    " + BindLabels.mode_name(),
		"REMAP PAD  P1",
		"REMAP PAD  P2",
	]
	var y0 := 300.0
	for i in range(head.size()):
		var on: bool = bind_row == i
		var r := Rect2(W * 0.5 - 420.0, y0 + i * 50.0, 840.0, 44.0)
		UiKit.glass(self, UiKit.cut_plate(r, 10.0), Color(0.04, 0.05, 0.1), 0.92 if on else 0.7,
			UiKit.GOLD if on else Color(1, 1, 1, 0.1), 1.6)
		UiKit.text(self, F, r.get_center() + Vector2(0, 12), String(head[i]), 24,
			Color(1, 1, 1) if on else Color(1, 1, 1, 0.55), 1, 4)
	var dev := -1
	if hub != null:
		dev = int(hub.assigned[bind_player])
	var prof: PadProfile = PadProfile.of_device(dev)
	UiKit.text(self, B, Vector2(W * 0.5, 610),
		"P%d  ·  %s     LEFT / RIGHT  switch player" % [bind_player + 1, prof.note()], 16, UiKit.STEEL, 1, 3)
	for i in range(Inp.COUNT):
		var on2: bool = bind_row == 6 + i
		var y := 628.0 + i * 32.0
		var r2 := Rect2(220.0, y, 1480.0, 30.0)
		if on2:
			UiKit.glass(self, UiKit.cut_plate(r2, 8.0), Color(0.08, 0.07, 0.04), 0.9, UiKit.GOLD, 1.5)
		var key := BindLabels.action_label(bind_player, Inp.NAMES[i])
		var lab := String(InputHub.LABELS[i])
		UiKit.text(self, B, Vector2(260, y + 22), lab.to_upper(), 18, UiKit.GOLD_HI if on2 else UiKit.STEEL, 0, 3)
		var val := "PRESS KEY OR BUTTON…" if (capturing and on2) else key
		UiKit.text(self, F, Vector2(W - 280, y + 22), val, 20, Color(1, 1, 1) if on2 else Color(1, 1, 1, 0.7), 2, 4)
	var foot := "%s  remap     LEFT / RIGHT  device or P1/P2     %s  back" % [
		BindLabels.confirm_name(0), BindLabels.back_name(0)]
	if capturing:
		foot = "PRESS A KEY OR CONTROLLER BUTTON     ESC cancel"
	UiKit.text(self, B, Vector2(W * 0.5, 1050), foot, 20, Color(1, 1, 1, 0.45), 1, 3)

func _paint_forge_pw(F: Font, B: Font) -> void:
	var box := Rect2(W * 0.5 - 420.0, 420.0, 840.0, 180.0)
	UiKit.glass(self, UiKit.cut_plate(box, 14.0), Color(0.04, 0.05, 0.09), 0.96, UiKit.GOLD, 2.0)
	var dots := ""
	for i in forge_pw.length():
		dots += "●"
	var caret := "▌" if int(t * 2.0) % 2 == 0 else ""
	UiKit.text(self, F, Vector2(W * 0.5, 490), "PASSWORD    " + dots + caret, 32, Color(1, 1, 1), 1, 5)
	var hint := "Choose a password, at least 4 characters."
	if StudioAccess.has_password():
		hint = "Studio password."
	UiKit.text(self, B, Vector2(W * 0.5, 550), hint, 20, Color(1, 1, 1, 0.55), 1, 3)
	UiKit.text(self, B, Vector2(W * 0.5, 1040), "ENTER  continue     ESC  back", 18, Color(1, 1, 1, 0.4), 1, 3)

func _paint_unlock(F: Font, B: Font) -> void:
	var seals := RosterLock.menu_list()
	UiKit.text(self, F, Vector2(W * 0.5, 120), "UNLOCK", 64, Color(1, 1, 1), 1, 6)
	UiKit.text(self, B, Vector2(W * 0.5, 168), "LEFT / RIGHT  hide or show     CONFIRM  unlock cycle", 20, Color(1, 1, 1, 0.55), 1, 3)
	var shown := 12
	var start := 0
	if seals.size() > shown:
		start = clampi(unlock_i - shown / 2, 0, seals.size() - shown)
	for n in range(mini(shown, seals.size())):
		var i := start + n
		var fid := String(seals[i])
		var hot := i == unlock_i
		var y := 210.0 + n * 48.0
		var r := Rect2(W * 0.5 - 460.0, y, 920.0, 42.0)
		var edge := UiKit.GOLD if hot else Color(1, 1, 1, 0.18)
		UiKit.glass(self, UiKit.cut_plate(r, 8.0), Color(0.04, 0.05, 0.09), 0.9 if hot else 0.55, edge, 2.0 if hot else 1.0)
		UiKit.text(self, B, Vector2(r.position.x + 24.0, y + 28.0), RosterLock.label_of(fid), 22, Color(1, 1, 1, 1.0 if hot else 0.75), 0, 3)
		var mark := RosterLock.status_label(fid)
		var mc := Color(1, 0.45, 0.4) if mark == "HIDDEN" else (UiKit.GOLD_HI if mark != "SEALED" else Color(1, 1, 1, 0.45))
		UiKit.text(self, B, Vector2(r.end.x - 24.0, y + 28.0), mark, 20, mc, 2, 3)
	if seals.is_empty():
		UiKit.text(self, B, Vector2(W * 0.5, 520), "Nothing sealed.", 24, Color(1, 1, 1, 0.6), 1, 3)
	UiKit.text(self, B, Vector2(W * 0.5, 1040), "UP / DOWN  move     LEFT / RIGHT  hide     CONFIRM  unlock     ESC  title", 18, Color(1, 1, 1, 0.4), 1, 3)


func _paint_moves(_F: Font, _B: Font) -> void:
	if roster.is_empty():
		roster = _move_roster()
	var fid := _move_fid()
	var look := fid
	if fid == "ill_mask" and move_form == 1:
		look = "ill_mask_fire"
	var d := FighterDef.load_by_id(look) if look != "" else null
	var title := "Move List"
	if d != null:
		title = d.display
		if fid == "ill_mask":
			title += "    ·    " + ("Fire" if move_form == 1 else "Base")
	var cls := FighterDef.class_of_def(d) if d != null else ""
	if cls != "":
		title += "    ·    " + cls
	var extra := ""
	if fid == "ill_mask":
		extra = "BUMPERS  base / fire"
	var foot := BindLabels.move_list_footer(0, extra)
	move_scroll_max = MoveSheet.paint(self, Rect2(32, 28, W - 64, 1024), d, 0, move_scroll, title, foot)
	move_scroll = clampi(move_scroll, 0, move_scroll_max)
