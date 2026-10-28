class_name InputHub
extends CanvasLayer
## USB / Bluetooth pads, phone touch overlay, and a remap prompt when a new controller shows up.
## The sim still only sees integer bitmasks from Inp.sample(); this node just owns the devices.

const SAVE := "user://controls.cfg"
const CFG_VER := 6
const LABELS := ["Up", "Down", "Left", "Right", "Light", "Medium", "Heavy", "Kick", "Dash", "Parry", "Style (Y)", "Charge", "Backdash"]
const HINTS := ["W", "S", "A", "D", "J", "K", "L", ";", "U", "I", "O", "P", "Shift"]

signal remap_closed
signal menu_action(act: String, player: int)

## menu_action source: the joy device id that fired it, or SRC_KEYS for keyboard / touch / mouse.
## Read `last_src` inside a menu_action handler to know WHICH remote pressed it.
const SRC_KEYS := -2

var overlay: TouchOverlay
var mapper: RemapPrompt
var known: Array = []            # connected joy device ids
var assigned := [-1, -1]         # player -> joy device, -1 = none
var manual_sides := false        # select screen: a remote joins a side only when it pushes left or right
var toast := ""
var toast_t := 0.0
var last_menu := {}              # action -> last tick we fired it (debounce)
var dir_hold := {}               # "up:0" -> [first_msec, last_fire_msec]
var force_touch := false         # F9 on desktop; phones always get the overlay when no pad
var pad_enabled := true          # fight sampling; Start / menu buttons stay live
var hold_pause := false          # pause menu is open — remapper must not unpause
var joy_held := {}               # "dev:btn" -> was pressed last poll
var second_hits := {}            # device -> presses that were not an echo of P1
var pad_snapshot: Array = []     # joy events parked while controller is off
var reclaim_clock := 0.0
var last_src := SRC_KEYS         # device behind the menu_action being emitted right now
var last_pad := -1               # last joy device that pressed a button (who drove the menus)

func _ready() -> void:
	layer = 80
	process_mode = Node.PROCESS_MODE_ALWAYS
	if OS.has_feature("mobile") or OS.has_feature("android") or OS.has_feature("ios"):
		DisplayServer.screen_set_keep_on(true)
	Inp.setup()
	BindLabels.load()
	Hud.load()
	_load()
	_apply_assigned()
	call_deferred("heal_pads")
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
		var prof := PadProfile.of_device(assigned[0])
		if Input.is_joy_known(assigned[0]):
			_toast(_hello(prof, 0))
		else:
			_toast("Unknown pad  ·  mapping buttons for P1")
			open_remap(0, assigned[0])

func _process(delta: float) -> void:
	if toast_t > 0.0:
		toast_t = maxf(0.0, toast_t - delta)
		if overlay:
			overlay.queue_redraw()
	reclaim_clock += delta
	if reclaim_clock >= 0.45:
		reclaim_clock = 0.0
		if _assignment_stale():
			reclaim()
	_menu_poll()

func _notification(what: int) -> void:
	if what == NOTIFICATION_APPLICATION_FOCUS_IN:
		reclaim()

func _input(ev: InputEvent) -> void:
	BindLabels.notice(ev)
	if ev is InputEventJoypadButton and ev.pressed:
		last_pad = int(ev.device)
		_claim_from_event(int(ev.device), ev)
	elif ev is InputEventJoypadMotion and absf(ev.axis_value) > 0.55:
		_claim_from_event(int(ev.device), ev)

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
		var who_tab := _player_of(ev.device)
		if who_tab >= 0:
			_fire_raw("tab", who_tab, false, int(ev.device))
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
	for d in Input.get_connected_joypads():
		var who := _player_of(d)
		if who < 0:
			continue
		var prof := PadProfile.of_device(d)
		_joy_edge(d, prof.start_button, "start", who)
		_joy_edge(d, prof.confirm_button, "confirm", who)
		_joy_edge(d, prof.back_button, "back", who)
		_joy_edge(d, prof.alt_down_button, "alt_down", who)
		_joy_edge(d, prof.alt_up_button, "alt_up", who)
		_joy_edge(d, JOY_BUTTON_LEFT_SHOULDER, "diff_down", who)
		_joy_edge(d, JOY_BUTTON_RIGHT_SHOULDER, "diff_up", who)

func _joy_edge(device: int, button: int, act: String, who: int) -> void:
	var key := "%d:%d" % [device, button]
	var on := Input.is_joy_button_pressed(device, button)
	var was := bool(joy_held.get(key, false))
	joy_held[key] = on
	if on and not was:
		_fire_raw(act, who, false, device)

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
	var dev := int(assigned[p]) if p >= 0 and p < assigned.size() else -1
	if dev < 0:
		var solo := p == 0 and not manual_sides and int(assigned[1]) < 0 and Input.get_connected_joypads().size() <= 1
		dev = -1 if solo else Inp.PAD_NONE
	# First nudge fires immediately. A short release latch is what stops the skip,
	# not a big delay on the press itself.
	var by_key := Inp._key_down(p + 1, act)
	var on := by_key or Inp.pad_dir(dev, act, 0.5)
	var src := SRC_KEYS if by_key else dev
	if on:
		if not dir_hold.has(key):
			# [first, last, release_at] — release_at stays 0 while held
			dir_hold[key] = [now, now, 0]
			_fire_raw(act, p, false, src)
		else:
			dir_hold[key][2] = 0
			if now - int(dir_hold[key][0]) > 240 and now - int(dir_hold[key][1]) > 90:
				dir_hold[key][1] = now
				_fire_raw(act, p, true, src)
	elif dir_hold.has(key):
		# Stick axes chatter across the deadzone. Wait before treating it as a new press.
		if int(dir_hold[key][2]) == 0:
			dir_hold[key][2] = now
		elif now - int(dir_hold[key][2]) > 45:
			dir_hold.erase(key)

func _fire_raw(act: String, p: int, repeat := false, src := SRC_KEYS) -> void:
	var key := "%s:%d" % [act, p]
	var now := Time.get_ticks_msec()
	var gap := 85 if repeat else 70
	if int(last_menu.get(key, 0)) + gap > now:
		return
	# One stick nudge must not move the cursor twice when both seats somehow hear it.
	# With manual sides every seat is pinned to its own device, so two people pushing
	# the same way at the same moment are two real presses, not an echo.
	var shared := "nav:%s" % act
	if act in ["up", "down", "left", "right"] and not manual_sides:
		if int(last_menu.get(shared, 0)) + 55 > now:
			return
		last_menu[shared] = now
	last_menu[key] = now
	emit_menu(act, p, src)

## Every menu_action goes through here so `last_src` names the device that pressed it.
func emit_menu(act: String, p: int, src := SRC_KEYS) -> void:
	last_src = src
	menu_action.emit(act, p)
	last_src = SRC_KEYS

func _on_joy(device: int, connected: bool) -> void:
	if connected:
		var had_p1: bool = assigned[0] >= 0
		_scan(false)
		var prof := PadProfile.of_device(device)
		if assigned[0] == device and not had_p1:
			if Input.is_joy_known(device):
				_toast(_hello(prof, 0))
			else:
				_toast("Unknown controller — map the buttons for P1")
				open_remap(0, device)
		elif assigned[1] == device:
			_toast(_hello(prof, 1))
		elif assigned[0] >= 0 and assigned[1] >= 0 and assigned[0] != device and assigned[1] != device:
			if not _same_physical(int(assigned[0]), device):
				_toast("Extra controller:  " + prof.title)
	else:
		for p in range(2):
			if assigned[p] == device:
				assigned[p] = -1
		second_hits.erase(device)
		_scan(false)
		_toast("Controller disconnected")
		_save()

func _scan(silent: bool) -> void:
	known = Input.get_connected_joypads()
	for p in range(2):
		if assigned[p] >= 0 and not known.has(assigned[p]):
			assigned[p] = -1
	if assigned[0] >= 0 and assigned[0] == assigned[1]:
		assigned[1] = -1
	# On the select screen each person pushes their own remote left or right.
	# Auto-seating here is what made one stick take the other character.
	if not manual_sides:
		if assigned[0] < 0:
			for d in known:
				if int(d) != int(assigned[1]):
					assigned[0] = int(d)
					break
		if assigned[1] < 0 and assigned[0] >= 0:
			for d in known:
				var id := int(d)
				if id == int(assigned[0]):
					continue
				assigned[1] = id
				if not silent:
					_toast(_hello(PadProfile.of_device(id), 1))
				break
	if not manual_sides:
		_flush_held()
	_apply_assigned()
	heal_pads()
	if overlay:
		overlay.queue_redraw()
	if not silent and known.size() > 0:
		_save()

func reclaim() -> void:
	_scan(true)

func _flush_held() -> void:
	joy_held.clear()
	dir_hold.clear()

func _same_physical(a: int, b: int) -> bool:
	if a < 0 or b < 0 or a == b:
		return a == b and a >= 0
	var ga := Input.get_joy_guid(a).to_lower()
	var gb := Input.get_joy_guid(b).to_lower()
	if ga != "" and ga == gb:
		return true
	var na := Input.get_joy_name(a).to_lower()
	var nb := Input.get_joy_name(b).to_lower()
	return na != "" and na == nb

func _assignment_stale() -> bool:
	var pads := Input.get_connected_joypads()
	if pads.is_empty():
		return assigned[0] >= 0 or assigned[1] >= 0 or known.size() > 0
	if assigned[0] >= 0 and not pads.has(assigned[0]):
		return true
	if assigned[1] >= 0 and not pads.has(assigned[1]):
		return true
	if manual_sides:
		return false
	if assigned[0] < 0:
		return true
	if int(assigned[1]) < 0 and pads.size() >= 2:
		return true
	return false

func begin_side_pick() -> void:
	manual_sides = true
	assigned[0] = -1
	assigned[1] = -1
	_apply_assigned()

func claim_side(device: int, side: int) -> bool:
	if device < 0 or side < 0 or side > 1:
		return false
	manual_sides = true
	for p in range(2):
		if int(assigned[p]) == device and p != side:
			assigned[p] = -1
	if int(assigned[side]) >= 0 and int(assigned[side]) != device:
		return false
	assigned[side] = device
	_apply_assigned()
	var now := Time.get_ticks_msec()
	for act in ["left", "right", "up", "down"]:
		dir_hold["%s:%d" % [act, side]] = [now, now, 0]
	return true

func release_side(side: int) -> void:
	if side < 0 or side > 1:
		return
	assigned[side] = -1
	_apply_assigned()

func _claim_from_event(device: int, ev: InputEvent = null) -> void:
	if device < 0 or manual_sides:
		return
	if not known.has(device):
		known = Input.get_connected_joypads()
	if assigned[0] < 0:
		assigned[0] = device
		_apply_assigned()
		return
	if assigned[0] == device or assigned[1] == device:
		return
	if assigned[1] >= 0:
		return
	# Same product name can be a second person's remote, or one remote seen
	# twice by Windows. An echo is the same control already held on P1.
	# A real second remote has to be played twice before it takes the seat.
	if _same_physical(int(assigned[0]), device):
		if _echo_of(int(assigned[0]), ev):
			return
		var hits := int(second_hits.get(device, 0)) + 1
		second_hits[device] = hits
		if hits < 2:
			return
	assigned[1] = device
	_apply_assigned()
	_save()
	_toast(_hello(PadProfile.of_device(device), 1))

func _echo_of(other: int, ev: InputEvent) -> bool:
	if other < 0 or ev == null:
		return false
	if ev is InputEventJoypadButton:
		return Input.is_joy_button_pressed(other, ev.button_index)
	if ev is InputEventJoypadMotion:
		var v := Input.get_joy_axis(other, ev.axis)
		return absf(v) > 0.5 and signf(v) == signf(ev.axis_value)
	return false

func _player_of(device: int) -> int:
	if int(assigned[1]) >= 0 and device == int(assigned[1]):
		return 1
	if int(assigned[0]) >= 0 and device == int(assigned[0]):
		return 0
	# Nobody seated: any remote may drive the menus as P1. The select screen's side pick
	# (manual_sides) seats remotes itself, so an unseated remote there drives nothing.
	if int(assigned[0]) < 0 and int(assigned[1]) < 0 and not manual_sides:
		return 0
	return -1

func _apply_assigned() -> void:
	# One pad: P1 listens on every device so a stale assigned id cannot eat the stick.
	# Two pads: pin each player to one device. P1 must not use "all devices" or the
	# second Parsec remote moves both fighters. An empty P2 listens to nobody,
	# not to device 1, which is the other person's remote.
	BindLabels.devices[0] = assigned[0]
	BindLabels.devices[1] = assigned[1]
	if not pad_enabled:
		return
	var pads := Input.get_connected_joypads()
	for p in range(2):
		var want := Inp.PAD_NONE
		if int(assigned[p]) >= 0:
			want = int(assigned[p])
		elif p == 0 and not manual_sides and int(assigned[1]) < 0 and pads.size() <= 1:
			# Lone pad, nobody on P2: P1 hears every slot. If P2 owns the only pad
			# (keyboard P1), P1 must not hear it or P2 would drive both fighters.
			want = -1
		Inp.set_pad_device(p, want)
		Inp.add_switch_remote(p, want)

func heal_pads() -> void:
	# Saved maps from before backdash / a dead joy id can strip every pad event.
	# If a remote is plugged in, P1 (and an assigned P2) must have fight buttons.
	if not pad_enabled:
		return
	if Input.get_connected_joypads().is_empty() and known.is_empty():
		return
	var dirty := false
	for p in range(2):
		if manual_sides and int(assigned[p]) < 0:
			continue
		if p == 1 and int(assigned[1]) < 0:
			continue
		if Inp.action_has_joy("p%d_l" % (p + 1)) and Inp.action_has_joy("p%d_backdash" % (p + 1)) \
				and Inp.action_has_joy("p%d_parry" % (p + 1)):
			continue
		var dev := -1
		if p == 0:
			dev = int(assigned[0]) if int(assigned[0]) >= 0 and int(assigned[1]) >= 0 else -1
		else:
			dev = int(assigned[1]) if int(assigned[1]) >= 0 else Inp.PAD_NONE
		Inp.apply_pad(p, dev)
		dirty = true
	_apply_assigned()
	if dirty:
		_save()
		_toast("Controller  ·  %s  ready" % PadProfile.of_device(assigned[0] if assigned[0] >= 0 else (int(known[0]) if known.size() > 0 else -1)).title)

func apply_pad_enabled() -> void:
	if pad_enabled:
		if not pad_snapshot.is_empty():
			_restore_pad_snapshot()
		else:
			Inp.apply_pad(0, assigned[0] if assigned[0] >= 0 and assigned[1] >= 0 else -1)
			Inp.apply_pad(1, assigned[1] if assigned[1] >= 0 else Inp.PAD_NONE)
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
	if copy is InputEventJoypadButton or copy is InputEventJoypadMotion:
		copy.device = _bind_device(player, ev.device)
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
	_toast("P%d  ·  %s  ready" % [player + 1, PadProfile.of_device(device).title])
	remap_closed.emit()

func _hello(prof: PadProfile, player: int) -> String:
	var extra := prof.note() if prof.note() != prof.fight_legend() else "F8 to change binds"
	return "P%d  ·  %s  ·  %s  ·  %s" % [player + 1, prof.title, prof.family_title(), extra]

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
					jb.device = -1
					jb.button_index = int(e["b"])
					InputMap.action_add_event(act, jb)
				elif String(e["k"]) == "axis":
					var jm := InputEventJoypadMotion.new()
					jm.device = -1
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
	return PadProfile.of_device(assigned[p] if p >= 0 and p < assigned.size() else -1).title

func pad_line(p: int) -> String:
	var prof := PadProfile.of_device(assigned[p] if p >= 0 and p < assigned.size() else -1)
	if prof.family == PadProfile.FAMILY_KEY:
		return prof.title
	return "%s  ·  %s" % [prof.title, prof.family_title()]

func device_choices() -> Array:
	var out: Array = [{"id": -1, "name": "Keyboard"}]
	for d in known:
		var prof := PadProfile.of_device(int(d))
		out.append({"id": d, "name": "%s  ·  %s" % [prof.title, prof.family_title()]})
	return out

func assign_device(player: int, device: int) -> void:
	if player < 0 or player > 1:
		return
	if device >= 0:
		for p in range(2):
			if p != player and assigned[p] == device:
				assigned[p] = assigned[player]
	assigned[player] = device
	_apply_assigned()
	_save()
	if device < 0:
		_toast("P%d  ·  Keyboard" % (player + 1))
	else:
		_toast(_hello(PadProfile.of_device(device), player))

func _bind_device(player: int, ev_device: int) -> int:
	var two: bool = int(assigned[0]) >= 0 and int(assigned[1]) >= 0
	if player == 0 and not two:
		return -1
	if player >= 0 and player < assigned.size() and int(assigned[player]) >= 0:
		return int(assigned[player])
	return ev_device

func cycle_device(player: int, dir: int) -> void:
	var ids: Array = [-1]
	for d in known:
		ids.append(d)
	var cur: int = int(assigned[player])
	var i := ids.find(cur)
	if i < 0:
		i = 0
	i = posmod(i + dir, ids.size())
	assign_device(player, int(ids[i]))

# ---------------------------------------------------------------------------------------------
class TouchOverlay extends Control:
	var hub: InputHub
	var held: Dictionary = {}     # action -> true while a finger is down
	var stick_id := -1
	var stick_origin := Vector2.ZERO
	var stick_now := Vector2.ZERO
	const DEAD := 28.0

	func _ready() -> void:
		mouse_filter = Control.MOUSE_FILTER_IGNORE
		z_index = 80
		_fit()
		get_viewport().size_changed.connect(_fit)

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

	func _edge() -> Vector2:
		# Phones steal taps along the bottom and the right edge (gesture bar, camera).
		var right := 0.0
		var bottom := 0.0
		var phone := OS.has_feature("mobile") or OS.has_feature("android") or OS.has_feature("ios")
		if phone:
			right = 72.0
			bottom = 120.0
			var safe := DisplayServer.get_display_safe_area()
			var screen := DisplayServer.screen_get_size()
			var win := get_window().size if get_window() != null else screen
			if screen.x > 0 and screen.y > 0 and win.x > 0 and win.y > 0 and size.x > 0.0 and size.y > 0.0:
				var inset_r := float(screen.x - safe.position.x - safe.size.x)
				var inset_b := float(screen.y - safe.position.y - safe.size.y)
				right = maxf(right, inset_r * (size.x / float(win.x)) + 16.0)
				bottom = maxf(bottom, inset_b * (size.y / float(win.y)) + 24.0)
		return Vector2(right, bottom)

	func _fight_live() -> bool:
		if hub == null:
			return false
		var main := hub.get_parent()
		if main == null:
			return false
		var fight = main.get("fight")
		return fight != null and is_instance_valid(fight)

	func _layout() -> Dictionary:
		var s := size
		var edge := _edge()
		var m := 36.0
		var r := 58.0
		var stick := Vector2(m + 170.0, s.y - edge.y - m - 170.0)
		var ax := s.x - edge.x - m - r
		var ay := s.y - edge.y - m - r
		return {
			"stick": stick,
			"l": Vector2(ax - 250, ay - 80), "m": Vector2(ax - 130, ay - 170),
			"h": Vector2(ax, ay - 80), "k": Vector2(ax - 130, ay + 10),
			"dash": Vector2(ax - 390, ay + 10), "parry": Vector2(ax - 390, ay - 110),
			"backdash": Vector2(ax - 510, ay - 110),
			"style": Vector2(ax - 250, ay - 230), "charge": Vector2(m + 170.0, s.y - edge.y - m - 360.0),
			"start": Vector2(s.x * 0.5 + 110, s.y - edge.y - m - 48),
			"back": Vector2(s.x * 0.5 - 110, s.y - edge.y - m - 48),
			"r": r,
		}

	func _draw() -> void:
		if wanted():
			var L: Dictionary = _layout()
			_stick(L["stick"])
			_btn(L["l"], "L", "p1_l")
			_btn(L["m"], "M", "p1_m")
			_btn(L["h"], "H", "p1_h")
			_btn(L["k"], "K", "p1_k")
			_btn(L["dash"], "DASH", "p1_dash", 44.0)
			_btn(L["parry"], "PARRY", "p1_parry", 44.0)
			_btn(L["backdash"], "BD", "p1_backdash", 44.0)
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
		for k in ["l", "m", "h", "k", "dash", "parry", "style", "charge", "backdash"]:
			if pos.distance_to(L[k]) < 78.0:
				return true
		return pos.distance_to(L["start"]) < 96.0 or pos.distance_to(L["back"]) < 96.0

	func _input(ev: InputEvent) -> void:
		if not wanted() or (hub != null and hub.mapper.visible):
			return
		var at := Pointer.pos(self, ev)
		if ev is InputEventScreenTouch:
			if ev.pressed:
				if not _hit_any(at):
					return
				_down(ev.index, at)
			else:
				_up(ev.index)
			get_viewport().set_input_as_handled()
		elif ev is InputEventScreenDrag:
			if ev.index != stick_id and not held.has(ev.index):
				return
			_drag(ev.index, at)
			get_viewport().set_input_as_handled()
		elif ev is InputEventMouseButton and ev.button_index == MOUSE_BUTTON_LEFT:
			if ev.pressed:
				if not _hit_any(at):
					return
				_down(0, at)
			else:
				_up(0)
			get_viewport().set_input_as_handled()
		elif ev is InputEventMouseMotion and stick_id == 0 and (ev.button_mask & MOUSE_BUTTON_MASK_LEFT) != 0:
			_drag(0, ev.position)

	func _down(id: int, pos: Vector2) -> void:
		var L: Dictionary = _layout()
		if pos.distance_to(L["stick"]) < 150.0:
			stick_id = id
			stick_origin = L["stick"]
			stick_now = pos
			_apply_stick()
			return
		var hits := [["l", "p1_l"], ["m", "p1_m"], ["h", "p1_h"], ["k", "p1_k"],
			["dash", "p1_dash"], ["parry", "p1_parry"], ["style", "p1_style"], ["charge", "p1_charge"],
			["backdash", "p1_backdash"]]
		for h in hits:
			if pos.distance_to(L[h[0]]) < 78.0:
				_press(String(h[1]), true)
				held[id] = h[1]
				# Menus move with the stick. A face button is the confirm those screens were missing.
				if not _fight_live() and hub != null and str(h[0]) in ["l", "m", "h", "k"]:
					hub.emit_menu("confirm", 0)
				return
		if pos.distance_to(L["start"]) < 96.0:
			if hub != null:
				hub.emit_menu("start", 0)
			return
		if pos.distance_to(L["back"]) < 96.0:
			if hub != null:
				hub.emit_menu("back", 0)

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
		Inp.apply_pad(player, device)
		_close_keep_pause()
		hub.finish_remap(player, device)

	func feed(ev: InputEvent) -> void:
		if not visible:
			return
		if Time.get_ticks_msec() < skip_until:
			return
		if ev is InputEventScreenTouch and ev.pressed:
			if _tap_chips(Pointer.pos(self, ev)):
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
			preview = PadProfile.of_device(device).button_name(ev.button_index)
		elif ev is InputEventJoypadMotion and ev.device == device and absf(ev.axis_value) > 0.55:
			var m := InputEventJoypadMotion.new()
			m.device = device
			m.axis = ev.axis
			m.axis_value = 1.0 if ev.axis_value > 0.0 else -1.0
			take = m
			preview = PadProfile.of_device(device).axis_name(ev.axis, m.axis_value)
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
		var prof := PadProfile.of_device(device)
		UiKit.text(self, B, Vector2(size.x * 0.5, box.position.y + 118),
			"P%d  ·  %s  ·  %s" % [player + 1, prof.title, prof.family_title()], 24, UiKit.STEEL, 1, 4)
		UiKit.text(self, B, Vector2(size.x * 0.5, box.position.y + 148),
			prof.note(), 16, Color(1, 1, 1, 0.45), 1, 3)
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
