class_name InputHub
extends CanvasLayer
## USB / Bluetooth pads, phone touch overlay, and a remap prompt when a new controller shows up.
## The sim still only sees integer bitmasks from Inp.sample(); this node just owns the devices.

const SAVE := "user://controls.cfg"
const CFG_VER := 3
const LABELS := ["Up", "Down", "Left", "Right", "Light", "Medium", "Heavy", "Kick", "Dash", "Parry", "Style (Y)", "Charge"]
const HINTS := ["W", "S", "A", "D", "J", "K", "L", ";", "U", "I", "O", "P"]

signal remap_closed
signal menu_action(act: String, player: int)

var overlay: TouchOverlay
var mapper: RemapPrompt
var known: Array = []            # connected joy device ids
var assigned := [-1, -1]         # player -> joy device, -1 = none
var toast := ""
var toast_t := 0.0
var last_menu := {}              # action -> last tick we fired it (debounce)
var dir_hold := {}               # "up:0" -> [first_msec, last_fire_msec]
var force_touch := false         # F9 on desktop; phones always get the overlay when no pad
var pad_enabled := true          # fight sampling; Start / menu buttons stay live
var hold_pause := false          # pause menu is open — remapper must not unpause
var joy_held := {}               # "dev:btn" -> was pressed last poll
var pad_snapshot: Array = []     # joy events parked while controller is off

func _ready() -> void:
	layer = 80
	process_mode = Node.PROCESS_MODE_ALWAYS
	if OS.has_feature("mobile") or OS.has_feature("android") or OS.has_feature("ios"):
		DisplayServer.screen_set_keep_on(true)
		Engine.max_fps = 60
	Inp.setup()
	BindLabels.load()
	_load()
	_apply_assigned()
	overlay = TouchOverlay.new()
	overlay.hub = self
	overlay.process_mode = Node.PROCESS_MODE_ALWAYS
	add_child(overlay)
	mapper = RemapPrompt.new()
	mapper.hub = self
	mapper.process_mode = Node.PROCESS_MODE_ALWAYS
	add_child(mapper)
	Input.joy_connection_changed.connect(_on_joy)
	_scan(true)
	if known.size() > 0 and assigned[0] >= 0:
		var jn := pad_name(0)
		if Input.is_joy_known(assigned[0]):
			_toast("%s  recognized as P1  ·  F8 to change binds" % jn)
		else:
			_toast("Unknown pad  ·  mapping buttons for P1")
			open_remap(0, assigned[0])

func _process(delta: float) -> void:
	if toast_t > 0.0:
		toast_t = maxf(0.0, toast_t - delta)
		if overlay:
			overlay.queue_redraw()
	_menu_poll()

func _unhandled_input(ev: InputEvent) -> void:
	if mapper.visible:
		mapper.feed(ev)
		get_viewport().set_input_as_handled()
		return
	if ev is InputEventKey and ev.pressed and not ev.echo:
		if ev.keycode == KEY_F8:
			open_remap(0)
			get_viewport().set_input_as_handled()
			return
		if ev.keycode == KEY_F9:
			force_touch = not force_touch
			_toast("Touch overlay  " + ("ON" if force_touch else "OFF"))
			get_viewport().set_input_as_handled()
			return
		if ev.keycode == KEY_ESCAPE:
			_fire_raw("back", 0)
			get_viewport().set_input_as_handled()
			return
		if ev.keycode == KEY_ENTER or ev.keycode == KEY_KP_ENTER:
			_fire_raw("start", 0)
			get_viewport().set_input_as_handled()
			return
	elif ev is InputEventJoypadButton and ev.pressed and ev.button_index == JOY_BUTTON_BACK:
		_fire_raw("tab", _player_of(ev.device))
		get_viewport().set_input_as_handled()

func _menu_poll() -> void:
	if mapper.visible:
		return
	for p in range(2):
		var pre := "p%d_" % (p + 1)
		_hold_dir(pre + "left", "left", p)
		_hold_dir(pre + "right", "right", p)
		_hold_dir(pre + "up", "up", p)
		_hold_dir(pre + "down", "down", p)
		# Phone overlay (and keyboard) use fight binds; menus listen on the same faces as Xbox A/B/X/Y.
		_fire_edge(pre + "kick", "confirm", p)
		_fire_edge(pre + "heavy", "back", p)
		_fire_edge(pre + "light", "alt_down", p)
		_fire_edge(pre + "medium", "alt_up", p)
	for d in Input.get_connected_joypads():
		var who := _player_of(d)
		_joy_edge(d, JOY_BUTTON_START, "start", who)
		_joy_edge(d, JOY_BUTTON_A, "confirm", who)
		_joy_edge(d, JOY_BUTTON_B, "back", who)
		_joy_edge(d, JOY_BUTTON_X, "alt_down", who)
		_joy_edge(d, JOY_BUTTON_Y, "alt_up", who)

func _joy_edge(device: int, button: int, act: String, who: int) -> void:
	var key := "%d:%d" % [device, button]
	var on := Input.is_joy_button_pressed(device, button)
	var was := bool(joy_held.get(key, false))
	joy_held[key] = on
	if on and not was:
		_fire_raw(act, who)

func _fire_edge(action: String, act: String, p: int) -> void:
	if not InputMap.has_action(action):
		return
	if Input.is_action_just_pressed(action):
		_fire_raw(act, p)

func _hold_dir(action: String, act: String, p: int) -> void:
	if not InputMap.has_action(action):
		return
	var key := "%s:%d" % [act, p]
	var now := Time.get_ticks_msec()
	if Input.is_action_pressed(action):
		if not dir_hold.has(key):
			dir_hold[key] = [now, now]
			_fire_raw(act, p, true)
		elif now - int(dir_hold[key][0]) > 280 and now - int(dir_hold[key][1]) > 140:
			dir_hold[key][1] = now
			_fire_raw(act, p, true)
	else:
		dir_hold.erase(key)

func _fire_raw(act: String, p: int, repeat := false) -> void:
	var key := "%s:%d" % [act, p]
	var now := Time.get_ticks_msec()
	var gap := 80 if repeat else 180
	if int(last_menu.get(key, 0)) + gap > now:
		return
	last_menu[key] = now
	menu_action.emit(act, p)

func _on_joy(device: int, connected: bool) -> void:
	if connected:
		var slot: int = 0 if assigned[0] < 0 else (1 if assigned[1] < 0 else -1)
		_scan(false)
		var jn := Input.get_joy_name(device)
		if slot < 0:
			_toast("Extra controller:  " + jn)
			return
		if Input.is_joy_known(device):
			_toast("%s  recognized as P%d  ·  F8 to change binds" % [jn, slot + 1])
		else:
			_toast("Unknown controller — map the buttons for P%d" % (slot + 1))
			open_remap(slot, device)
	else:
		for p in range(2):
			if assigned[p] == device:
				assigned[p] = -1
		_scan(false)
		_toast("Controller disconnected")
		_save()

func _scan(silent: bool) -> void:
	known = Input.get_connected_joypads()
	for p in range(2):
		if assigned[p] >= 0 and not known.has(assigned[p]):
			assigned[p] = -1
	for d in known:
		if assigned[0] != d and assigned[1] != d:
			if assigned[0] < 0:
				assigned[0] = d
			elif assigned[1] < 0:
				assigned[1] = d
	_apply_assigned()
	if overlay:
		overlay.queue_redraw()
	if not silent and known.size() > 0:
		_save()

func _player_of(device: int) -> int:
	if assigned[1] == device:
		return 1
	return 0

func _apply_assigned() -> void:
	# One pad: P1 listens on every device so a stale assigned id cannot eat the stick.
	# Two pads: pin each action set so P1 and P2 do not steal each other.
	if not pad_enabled:
		return
	var two: bool = int(assigned[0]) >= 0 and int(assigned[1]) >= 0
	for p in range(2):
		var want: int = -1
		if p == 0:
			want = int(assigned[0]) if two else -1
		else:
			want = int(assigned[1]) if int(assigned[1]) >= 0 else 1
		Inp.set_pad_device(p, want)

func apply_pad_enabled() -> void:
	if pad_enabled:
		if not pad_snapshot.is_empty():
			_restore_pad_snapshot()
		else:
			Inp.apply_xbox_pad(0, assigned[0] if assigned[0] >= 0 else -1)
			Inp.apply_xbox_pad(1, assigned[1] if assigned[1] >= 0 else 1)
		_apply_assigned()
		_toast("Controller  ON")
	else:
		_snapshot_pad()
		for p in range(2):
			for i in range(Inp.COUNT):
				Inp.clear_pad_events("p%d_%s" % [p + 1, Inp.NAMES[i]])
		_toast("Controller  OFF  ·  keyboard only")
	_save()

func _snapshot_pad() -> void:
	pad_snapshot = []
	for p in range(2):
		for i in range(Inp.COUNT):
			var act := "p%d_%s" % [p + 1, Inp.NAMES[i]]
			for ev in InputMap.action_get_events(act):
				if ev is InputEventJoypadButton or ev is InputEventJoypadMotion:
					pad_snapshot.append([act, ev.duplicate()])

func _restore_pad_snapshot() -> void:
	for p in range(2):
		for i in range(Inp.COUNT):
			Inp.clear_pad_events("p%d_%s" % [p + 1, Inp.NAMES[i]])
	for row in pad_snapshot:
		InputMap.action_add_event(String(row[0]), row[1])
	pad_snapshot = []

func open_remap(player: int, device: int = -1) -> void:
	if device < 0:
		device = assigned[player]
		if device < 0 and known.size() > 0:
			device = int(known[0])
	if device < 0:
		_toast("No controller detected. Plug one in, or use the on-screen buttons.")
		return
	mapper.begin(player, device)

func bind_action(player: int, action_i: int, ev: InputEvent) -> void:
	var act := "p%d_%s" % [player + 1, Inp.NAMES[action_i]]
	# drop previous pad events for this action, keep keyboard
	for old in InputMap.action_get_events(act):
		if old is InputEventJoypadButton or old is InputEventJoypadMotion:
			InputMap.action_erase_event(act, old)
	var copy: InputEvent = ev.duplicate()
	if copy is InputEventJoypadButton:
		copy.device = assigned[player] if assigned[player] >= 0 else ev.device
	elif copy is InputEventJoypadMotion:
		copy.device = assigned[player] if assigned[player] >= 0 else ev.device
	InputMap.action_add_event(act, copy)
	_save()

func bind_key(player: int, action_i: int, ev: InputEventKey) -> void:
	if action_i < 0 or action_i >= Inp.COUNT:
		return
	var act := "p%d_%s" % [player + 1, Inp.NAMES[action_i]]
	for old in InputMap.action_get_events(act):
		if old is InputEventKey:
			InputMap.action_erase_event(act, old)
	var copy: InputEvent = ev.duplicate()
	InputMap.action_add_event(act, copy)
	_save()
	_toast("P%d  %s  →  %s" % [player + 1, LABELS[action_i], BindLabels.action_label(player, Inp.NAMES[action_i])])

func finish_remap(player: int, device: int) -> void:
	assigned[player] = device
	_apply_assigned()
	_save()
	_toast("P%d  ·  %s  ready" % [player + 1, Input.get_joy_name(device)])
	remap_closed.emit()

func _toast(s: String) -> void:
	toast = s
	toast_t = 3.4

func _save() -> void:
	var c := ConfigFile.new()
	c.set_value("meta", "ver", CFG_VER)
	c.set_value("pad", "p1", assigned[0])
	c.set_value("pad", "p2", assigned[1])
	c.set_value("pad", "enabled", pad_enabled)
	for p in range(2):
		for i in range(Inp.COUNT):
			var act := "p%d_%s" % [p + 1, Inp.NAMES[i]]
			var pack: Array = []
			for ev in InputMap.action_get_events(act):
				if ev is InputEventJoypadButton:
					pack.append({"k": "btn", "b": ev.button_index})
				elif ev is InputEventJoypadMotion:
					pack.append({"k": "axis", "a": ev.axis, "v": ev.axis_value})
				elif ev is InputEventKey:
					pack.append({"k": "key", "c": ev.keycode, "p": ev.physical_keycode})
			c.set_value("map", act, pack)
	c.save(SAVE)

func _load() -> void:
	var c := ConfigFile.new()
	if c.load(SAVE) != OK:
		return
	# Old saves pinned dead device ids and leftover face-button menus. Xbox defaults win.
	if int(c.get_value("meta", "ver", 0)) < CFG_VER:
		return
	assigned[0] = int(c.get_value("pad", "p1", -1))
	assigned[1] = int(c.get_value("pad", "p2", -1))
	pad_enabled = bool(c.get_value("pad", "enabled", true))
	for p in range(2):
		for i in range(Inp.COUNT):
			var act := "p%d_%s" % [p + 1, Inp.NAMES[i]]
			if not InputMap.has_action(act):
				continue
			var pack = c.get_value("map", act, null)
			if pack == null:
				continue
			var has_key := false
			for e0 in pack:
				if String(e0["k"]) == "key":
					has_key = true
					break
			for old in InputMap.action_get_events(act):
				if old is InputEventJoypadButton or old is InputEventJoypadMotion:
					InputMap.action_erase_event(act, old)
				elif has_key and old is InputEventKey:
					InputMap.action_erase_event(act, old)
			for e in pack:
				if String(e["k"]) == "btn":
					var jb := InputEventJoypadButton.new()
					jb.device = assigned[p]
					jb.button_index = int(e["b"])
					InputMap.action_add_event(act, jb)
				elif String(e["k"]) == "axis":
					var jm := InputEventJoypadMotion.new()
					jm.device = assigned[p]
					jm.axis = int(e["a"])
					jm.axis_value = float(e["v"])
					InputMap.action_add_event(act, jm)
				elif String(e["k"]) == "key":
					var ek := InputEventKey.new()
					ek.keycode = int(e["c"])
					ek.physical_keycode = int(e.get("p", e["c"]))
					InputMap.action_add_event(act, ek)
	if not pad_enabled:
		_snapshot_pad()
		for p2 in range(2):
			for i2 in range(Inp.COUNT):
				Inp.clear_pad_events("p%d_%s" % [p2 + 1, Inp.NAMES[i2]])

func pad_name(p: int) -> String:
	if assigned[p] < 0:
		return "none"
	return Input.get_joy_name(assigned[p])

## On-screen fight buttons (A/B/X/Y faces). Menus do not read InputMap from touch reliably.
func touch_menu_from_fight_action(fight_action: String) -> void:
	match fight_action:
		"p1_k":
			_fire_raw("confirm", 0)
		"p1_h":
			_fire_raw("back", 0)
		"p1_l":
			_fire_raw("alt_down", 0)
		"p1_m":
			_fire_raw("alt_up", 0)
		_:
			pass

# ---------------------------------------------------------------------------------------------
class TouchOverlay extends Control:
	var hub: InputHub
	var held: Dictionary = {}     # action -> true while a finger is down
	var stick_id := -1
	var stick_origin := Vector2.ZERO
	var stick_now := Vector2.ZERO
	const DEAD := 28.0

	func _ready() -> void:
		mouse_filter = Control.MOUSE_FILTER_STOP
		z_index = 80
		_fit()
		get_viewport().size_changed.connect(_fit)

	func _process(_delta: float) -> void:
		mouse_filter = Control.MOUSE_FILTER_STOP if wanted() else Control.MOUSE_FILTER_IGNORE

	func _fit() -> void:
		position = Vector2.ZERO
		size = get_viewport().get_visible_rect().size

	func wanted() -> bool:
		if hub != null and hub.force_touch:
			return true
		var phone := OS.has_feature("mobile") or OS.has_feature("android") or OS.has_feature("ios")
		if not phone:
			return false
		# bluetooth pad on a phone: hide the virtual stick so thumbs aren't in the way
		if hub != null and int(hub.assigned[0]) >= 0:
			return false
		return true

	func _layout() -> Dictionary:
		var s := size
		var m := 36.0
		var r := 52.0
		var stick := Vector2(m + 150.0, s.y - m - 150.0)
		var ax := s.x - m - r
		var ay := s.y - m - r
		return {
			"stick": stick,
			"l": Vector2(ax - 250, ay - 70), "m": Vector2(ax - 130, ay - 150),
			"h": Vector2(ax, ay - 70), "k": Vector2(ax - 130, ay + 20),
			"dash": Vector2(ax - 370, ay + 20), "parry": Vector2(ax - 370, ay - 90),
			"style": Vector2(ax - 250, ay - 190), "charge": Vector2(m + 150.0, s.y - m - 330.0),
			"start": Vector2(s.x * 0.5 + 80, s.y - m - 36),
			"back": Vector2(s.x * 0.5 - 80, s.y - m - 36),
			"r": r,
		}

	func _draw() -> void:
		if wanted():
			var L: Dictionary = _layout()
			_stick(L["stick"])
			_btn(L["l"], "L", "p1_l")
			_btn(L["m"], "M", "p1_m")
			_btn(L["h"], "B", "p1_h")
			_btn(L["k"], "A", "p1_k")
			_btn(L["dash"], "DASH", "p1_dash", 44.0)
			_btn(L["parry"], "PARRY", "p1_parry", 44.0)
			_btn(L["style"], "Y", "p1_style", 44.0)
			_btn(L["charge"], "CHG", "p1_charge", 44.0)
			_chip(L["start"], "START")
			_chip(L["back"], "BACK")
		if hub != null and hub.toast_t > 0.0:
			var a := clampf(hub.toast_t, 0.0, 1.0)
			UiKit.glass(self, UiKit.cut_plate(Rect2(size.x * 0.5 - 420, 24, 840, 54), 12.0), Color(0.04, 0.05, 0.1), 0.92, UiKit.GOLD, 2.0)
			UiKit.text(self, UiKit.body(), Vector2(size.x * 0.5, 60), hub.toast, 22, Color(1, 1, 1, a), 1, 4)

	func _stick(c: Vector2) -> void:
		draw_circle(c, 132.0, Color(0.05, 0.07, 0.12, 0.55))
		draw_arc(c, 132.0, 0.0, TAU, 48, Color(1, 1, 1, 0.22), 3.0)
		var kn := c
		if stick_id >= 0:
			var d := stick_now - stick_origin
			if d.length() > 90.0:
				d = d.normalized() * 90.0
			kn = c + d
		draw_circle(kn, 46.0, Color(0.9, 0.9, 1.0, 0.28 if stick_id < 0 else 0.55))

	func _btn(c: Vector2, lab: String, act: String, r: float = 52.0) -> void:
		var on := Input.is_action_pressed(act)
		draw_circle(c, r, Color(0.08, 0.1, 0.16, 0.72 if on else 0.5))
		draw_arc(c, r, 0.0, TAU, 40, UiKit.GOLD if on else Color(1, 1, 1, 0.28), 3.0)
		UiKit.text(self, UiKit.display(), c + Vector2(0, 12), lab, 26 if lab.length() < 3 else 18, Color(1, 1, 1, 0.9), 1, 4)

	func _chip(c: Vector2, lab: String) -> void:
		var rr := Rect2(c.x - 70, c.y - 22, 140, 44)
		UiKit.glass(self, UiKit.cut_plate(rr, 10.0), Color(0.05, 0.06, 0.12), 0.85, UiKit.GOLD, 1.5)
		UiKit.text(self, UiKit.body(), c + Vector2(0, 8), lab, 18, UiKit.GOLD_HI, 1, 3)

	func _hit_any(pos: Vector2) -> bool:
		var L: Dictionary = _layout()
		if pos.distance_to(L["stick"]) < 150.0:
			return true
		for k in ["l", "m", "h", "k", "dash", "parry", "style", "charge"]:
			if pos.distance_to(L[k]) < 60.0:
				return true
		return pos.distance_to(L["start"]) < 80.0 or pos.distance_to(L["back"]) < 80.0

	func _gui_input(ev: InputEvent) -> void:
		if not wanted() or (hub != null and hub.mapper.visible):
			return
		if _feed(ev):
			accept_event()

	func _feed(ev: InputEvent) -> bool:
		if ev is InputEventScreenTouch:
			if ev.pressed:
				if not _hit_any(ev.position):
					return false
				_down(ev.index, ev.position)
			else:
				_up(ev.index)
			return true
		if ev is InputEventScreenDrag:
			if ev.index != stick_id and not held.has(ev.index):
				return false
			_drag(ev.index, ev.position)
			return true
		if ev is InputEventMouseButton and ev.button_index == MOUSE_BUTTON_LEFT:
			if OS.has_feature("android") or OS.has_feature("ios"):
				return false
			if ev.pressed:
				if not _hit_any(ev.position):
					return false
				_down(0, ev.position)
			else:
				_up(0)
			return true
		if ev is InputEventMouseMotion and stick_id == 0 and (ev.button_mask & MOUSE_BUTTON_MASK_LEFT) != 0:
			_drag(0, ev.position)
			return true
		return false

	func _down(id: int, pos: Vector2) -> void:
		var L: Dictionary = _layout()
		if pos.distance_to(L["stick"]) < 150.0:
			stick_id = id
			stick_origin = L["stick"]
			stick_now = pos
			_apply_stick()
			return
		var hits := [["l", "p1_l"], ["m", "p1_m"], ["h", "p1_h"], ["k", "p1_k"],
			["dash", "p1_dash"], ["parry", "p1_parry"], ["style", "p1_style"], ["charge", "p1_charge"]]
		for h in hits:
			if pos.distance_to(L[h[0]]) < 60.0:
				var fa := String(h[1])
				_press(fa, true)
				held[id] = fa
				if hub != null:
					hub.touch_menu_from_fight_action(fa)
				return
		if pos.distance_to(L["start"]) < 80.0:
			if hub != null:
				hub._fire_raw("start", 0)
			return
		if pos.distance_to(L["back"]) < 80.0:
			if hub != null:
				hub._fire_raw("back", 0)

	func _drag(id: int, pos: Vector2) -> void:
		if id == stick_id:
			stick_now = pos
			_apply_stick()

	func _up(id: int) -> void:
		if id == stick_id:
			stick_id = -1
			_press("p1_up", false)
			_press("p1_down", false)
			_press("p1_left", false)
			_press("p1_right", false)
			queue_redraw()
			return
		if held.has(id):
			_press(String(held[id]), false)
			held.erase(id)

	func _apply_stick() -> void:
		var d := stick_now - stick_origin
		_press("p1_right", d.x > DEAD)
		_press("p1_left", d.x < -DEAD)
		_press("p1_down", d.y > DEAD)
		_press("p1_up", d.y < -DEAD)
		queue_redraw()

	func _press(act: String, on: bool) -> void:
		if on:
			Input.action_press(act)
		else:
			Input.action_release(act)
		queue_redraw()

# ---------------------------------------------------------------------------------------------
class RemapPrompt extends Control:
	var hub: InputHub
	var player := 0
	var device := 0
	var step := 0
	var skip_until := 0
	var preview := ""

	func _ready() -> void:
		mouse_filter = Control.MOUSE_FILTER_IGNORE
		z_index = 90
		visible = false
		_fit()
		get_viewport().size_changed.connect(_fit)

	func _fit() -> void:
		position = Vector2.ZERO
		size = get_viewport().get_visible_rect().size

	func _chips() -> Dictionary:
		var cy := size.y * 0.5 + 200
		return {
			"defaults": Rect2(size.x * 0.5 - 420, cy, 250, 56),
			"skip": Rect2(size.x * 0.5 - 125, cy, 250, 56),
			"cancel": Rect2(size.x * 0.5 + 170, cy, 250, 56),
		}

	func begin(p: int, d: int) -> void:
		player = p
		device = d
		step = 0
		preview = ""
		skip_until = Time.get_ticks_msec() + 250
		visible = true
		mouse_filter = Control.MOUSE_FILTER_STOP
		get_tree().paused = true
		_fit()
		queue_redraw()

	func _tap_chips(pos: Vector2) -> bool:
		var C: Dictionary = _chips()
		if C["defaults"].has_point(pos):
			_use_defaults()
			return true
		if C["skip"].has_point(pos):
			_skip()
			return true
		if C["cancel"].has_point(pos):
			_cancel()
			return true
		return false

	func _use_defaults() -> void:
		Inp.apply_xbox_pad(player, device)
		_close_keep_pause()
		hub.finish_remap(player, device)

	func feed(ev: InputEvent) -> void:
		if not visible:
			return
		if Time.get_ticks_msec() < skip_until:
			return
		if ev is InputEventScreenTouch and ev.pressed:
			if _tap_chips(ev.position):
				return
		elif ev is InputEventMouseButton and ev.pressed and ev.button_index == MOUSE_BUTTON_LEFT:
			if _tap_chips(ev.position):
				return
		if ev is InputEventKey and ev.pressed and not ev.echo:
			if ev.keycode == KEY_ESCAPE:
				_cancel()
				return
			if ev.keycode == KEY_ENTER or ev.keycode == KEY_KP_ENTER:
				_skip()
				return
		var take: InputEvent = null
		if ev is InputEventJoypadButton and ev.pressed and ev.device == device:
			take = ev
			preview = "Button %d" % ev.button_index
		elif ev is InputEventJoypadMotion and ev.device == device and absf(ev.axis_value) > 0.55:
			var m := InputEventJoypadMotion.new()
			m.device = device
			m.axis = ev.axis
			m.axis_value = 1.0 if ev.axis_value > 0.0 else -1.0
			take = m
			preview = "Axis %d %s" % [ev.axis, ("+" if m.axis_value > 0.0 else "-")]
		if take == null:
			return
		hub.bind_action(player, step, take)
		skip_until = Time.get_ticks_msec() + 220
		step += 1
		preview = ""
		if step >= Inp.COUNT:
			_done()
		queue_redraw()

	func _skip() -> void:
		step += 1
		if step >= Inp.COUNT:
			_done()
		queue_redraw()

	func _cancel() -> void:
		_close_keep_pause()
		hub.remap_closed.emit()

	func _done() -> void:
		_close_keep_pause()
		hub.finish_remap(player, device)

	func _close_keep_pause() -> void:
		visible = false
		mouse_filter = Control.MOUSE_FILTER_IGNORE
		if hub == null or not hub.hold_pause:
			get_tree().paused = false

	func _input(ev: InputEvent) -> void:
		if not visible:
			return
		feed(ev)
		get_viewport().set_input_as_handled()

	func _draw() -> void:
		if not visible:
			return
		draw_rect(Rect2(Vector2.ZERO, size), Color(0, 0, 0, 0.72))
		var box := Rect2(size.x * 0.5 - 460, size.y * 0.5 - 280, 920, 560)
		UiKit.glass(self, UiKit.cut_plate(box, 22.0), Color(0.04, 0.05, 0.1), 0.96, UiKit.GOLD, 2.5)
		var F := UiKit.display()
		var B := UiKit.body()
		UiKit.gold_text(self, F, Vector2(size.x * 0.5, box.position.y + 70), "SET CONTROLLER", 56, 1, 0.5)
		var nm := Input.get_joy_name(device)
		UiKit.text(self, B, Vector2(size.x * 0.5, box.position.y + 118),
			"P%d  ·  %s" % [player + 1, nm], 24, UiKit.STEEL, 1, 4)
		var lab: String = String(InputHub.LABELS[clampi(step, 0, InputHub.LABELS.size() - 1)])
		UiKit.text(self, F, Vector2(size.x * 0.5, box.position.y + 230), "Press  " + lab, 48, Color(1, 1, 1), 1, 8)
		UiKit.text(self, B, Vector2(size.x * 0.5, box.position.y + 280),
			"keyboard default:  " + InputHub.HINTS[clampi(step, 0, InputHub.HINTS.size() - 1)], 22, Color(1, 1, 1, 0.45), 1, 4)
		if preview != "":
			UiKit.text(self, B, Vector2(size.x * 0.5, box.position.y + 330), preview, 26, UiKit.GOLD_HI, 1, 4)
		var dots := ""
		for i in range(Inp.COUNT):
			dots += ("●" if i < step else "○") + " "
		UiKit.text(self, B, Vector2(size.x * 0.5, box.position.y + 390), dots, 22, UiKit.GOLD, 1, 3)
		var C: Dictionary = _chips()
		_chip_btn(C["defaults"], "USE DEFAULTS")
		_chip_btn(C["skip"], "SKIP")
		_chip_btn(C["cancel"], "CANCEL")

	func _chip_btn(rr: Rect2, lab: String) -> void:
		UiKit.glass(self, UiKit.cut_plate(rr, 10.0), Color(0.07, 0.08, 0.14), 0.9, UiKit.GOLD, 1.6)
		UiKit.text(self, UiKit.body(), rr.get_center() + Vector2(0, 8), lab, 20, UiKit.GOLD_HI, 1, 3)
