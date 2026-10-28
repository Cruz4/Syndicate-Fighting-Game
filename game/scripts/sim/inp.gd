class_name Inp
extends RefCounted
## Input bitmask + InputMap setup.  The sim only ever sees the integer masks.

const UP := 1
const DOWN := 2
const LEFT := 4
const RIGHT := 8
const BL := 16
const BM := 32
const BH := 64
const BK := 128
const DASH := 256
const PARRY := 512
const STYLE := 1024     # R2 / ZR: the fighter's signature move (face medium is BM, not this)
const CHARGE := 2048    # hold to power up the super meter
const BACKDASH := 4096  # LB / L / L1

const COUNT := 13
## Device id that matches no pad. -1 means every pad, so an empty P2 must not use it.
const PAD_NONE := 30
const NAMES := ["up", "down", "left", "right", "l", "m", "h", "k", "dash", "parry", "style", "charge", "backdash"]
const BUTTON_BIT := {"L": 16, "M": 32, "H": 64, "K": 128, "Y": 1024}
const BTN_STYLE := 10
const BTN_CHARGE := 11
const BTN_BACKDASH := 12

## Position-based fighter diamond (DBFZ / Strive / Nintendo SDL):
##   west Light · north Medium · east Heavy · south Kick
##   Xbox: X L · Y M · B H · A K · bumper toward the opponent dashes, the far bumper backdashes · R3 parry (View too) · LT charge · RT style
##   Switch: Y L · X M · A H · B K · L backdash · R dash · R3 parry (− too) · ZL charge · ZR style
##   PlayStation: □ L · △ M · ○ H · × K · L1 backdash · R1 dash · R3 parry (Create too) · L2 charge · R2 style
const XBOX_BUTTONS := [
	JOY_BUTTON_DPAD_UP, JOY_BUTTON_DPAD_DOWN, JOY_BUTTON_DPAD_LEFT, JOY_BUTTON_DPAD_RIGHT,
	JOY_BUTTON_X, JOY_BUTTON_Y, JOY_BUTTON_B, JOY_BUTTON_A,
	JOY_BUTTON_RIGHT_SHOULDER, JOY_BUTTON_RIGHT_STICK, -1, -1, JOY_BUTTON_LEFT_SHOULDER,
]
## Parry is R3 (right stick click) or View / Create / minus, and always the away-down double tap
## (handled in the sim, so it works on every device). View also opens the move list in menus, so
## it is no longer the only parry button.
const PARRY_EXTRA_BUTTON := JOY_BUTTON_BACK
const XBOX_AXES := [
	[JOY_AXIS_LEFT_Y, -1.0, "up"], [JOY_AXIS_LEFT_Y, 1.0, "down"],
	[JOY_AXIS_LEFT_X, -1.0, "left"], [JOY_AXIS_LEFT_X, 1.0, "right"],
	[JOY_AXIS_TRIGGER_RIGHT, 1.0, "style"], [JOY_AXIS_TRIGGER_LEFT, 1.0, "charge"],
]

static func setup() -> void:
	var keys := {
		1: [KEY_W, KEY_S, KEY_A, KEY_D, KEY_J, KEY_K, KEY_L, KEY_SEMICOLON, KEY_U, KEY_I, KEY_O, KEY_P, KEY_SHIFT],
		2: [KEY_UP, KEY_DOWN, KEY_LEFT, KEY_RIGHT, KEY_KP_1, KEY_KP_2, KEY_KP_3, KEY_KP_0, KEY_KP_4, KEY_KP_5,
			KEY_KP_6, KEY_KP_9, KEY_KP_7],
	}
	for p in [1, 2]:
		for i in range(COUNT):
			var act := "p%d_%s" % [p, NAMES[i]]
			if not InputMap.has_action(act):
				InputMap.add_action(act, 0.28 if i < 4 else 0.4)
			else:
				InputMap.action_set_deadzone(act, 0.28 if i < 4 else 0.4)
			var has_key := false
			for ev in InputMap.action_get_events(act):
				if ev is InputEventKey:
					has_key = true
					break
			if not has_key:
				var ek := InputEventKey.new()
				ek.physical_keycode = keys[p][i]
				InputMap.action_add_event(act, ek)
	apply_pad(0, -1)
	apply_pad(1, PAD_NONE)

static func apply_pad(player: int, device: int = -1) -> void:
	apply_xbox_pad(player, device)
	add_switch_remote(player, device)

static func clear_pad_events(act: String) -> void:
	if not InputMap.has_action(act):
		return
	for ev in InputMap.action_get_events(act):
		if ev is InputEventJoypadButton or ev is InputEventJoypadMotion:
			InputMap.action_erase_event(act, ev)

static func apply_xbox_pad(player: int, device: int = -1) -> void:
	var p := player + 1
	for i in range(COUNT):
		var act := "p%d_%s" % [p, NAMES[i]]
		if not InputMap.has_action(act):
			InputMap.add_action(act, 0.28 if i < 4 else 0.4)
		clear_pad_events(act)
		var bi: int = int(XBOX_BUTTONS[i])
		if bi >= 0:
			var jb := InputEventJoypadButton.new()
			jb.device = device
			jb.button_index = bi
			InputMap.action_add_event(act, jb)
	var pact := "p%d_parry" % p
	if InputMap.has_action(pact):
		var jx := InputEventJoypadButton.new()
		jx.device = device
		jx.button_index = PARRY_EXTRA_BUTTON
		InputMap.action_add_event(pact, jx)
	for a in XBOX_AXES:
		var act2 := "p%d_%s" % [p, a[2]]
		var jm := InputEventJoypadMotion.new()
		jm.device = device
		jm.axis = a[0]
		jm.axis_value = a[1]
		InputMap.action_add_event(act2, jm)

## A lone Joy-Con is a full remote held sideways, the way a Switch party game
## uses it. The stick (left or right, depending on the driver) moves. SL / SR
## are the bumpers. The four face buttons are already the attack diamond.
static func add_switch_remote(player: int, device: int) -> void:
	if not _joycon_seat(device):
		return
	var p := player + 1
	var axes := [
		[JOY_AXIS_RIGHT_Y, -1.0, "up"], [JOY_AXIS_RIGHT_Y, 1.0, "down"],
		[JOY_AXIS_RIGHT_X, -1.0, "left"], [JOY_AXIS_RIGHT_X, 1.0, "right"],
	]
	for a in axes:
		_add_axis(p, device, int(a[0]), float(a[1]), String(a[2]))
	_add_button(p, device, JOY_BUTTON_PADDLE1, "backdash")
	_add_button(p, device, JOY_BUTTON_PADDLE2, "dash")
	_add_button(p, device, JOY_BUTTON_PADDLE3, "charge")
	_add_button(p, device, JOY_BUTTON_PADDLE4, "style")

static func _joycon_seat(device: int) -> bool:
	if device >= 0:
		return PadProfile.of_device(device).joy_con_only != ""
	for d in Input.get_connected_joypads():
		if PadProfile.of_device(int(d)).joy_con_only != "":
			return true
	return false

static func _add_button(p: int, device: int, button: int, name: String) -> void:
	var act := "p%d_%s" % [p, name]
	if not InputMap.has_action(act):
		return
	for ev in InputMap.action_get_events(act):
		if ev is InputEventJoypadButton and ev.button_index == button and int(ev.device) == device:
			return
	var jb := InputEventJoypadButton.new()
	jb.device = device
	jb.button_index = button
	InputMap.action_add_event(act, jb)

static func _add_axis(p: int, device: int, axis: int, value: float, name: String) -> void:
	var act := "p%d_%s" % [p, name]
	if not InputMap.has_action(act):
		return
	for ev in InputMap.action_get_events(act):
		if ev is InputEventJoypadMotion and ev.axis == axis and int(ev.device) == device and absf(ev.axis_value - value) < 0.01:
			return
	var jm := InputEventJoypadMotion.new()
	jm.device = device
	jm.axis = axis
	jm.axis_value = value
	InputMap.action_add_event(act, jm)

static func action_has_joy(act: String) -> bool:
	if not InputMap.has_action(act):
		return false
	for ev in InputMap.action_get_events(act):
		if ev is InputEventJoypadButton or ev is InputEventJoypadMotion:
			return true
	return false

static func set_pad_device(player: int, device: int) -> void:
	# Godot often hands back event copies from action_get_events — mutate-in-place
	# silently fails and leaves the pad listening to a dead device id.
	var p := player + 1
	for n in NAMES:
		var act := "p%d_%s" % [p, n]
		if not InputMap.has_action(act):
			continue
		var rebuilt: Array = []
		for ev in InputMap.action_get_events(act):
			if ev is InputEventJoypadButton or ev is InputEventJoypadMotion:
				var copy: InputEvent = ev.duplicate()
				copy.device = device
				rebuilt.append(copy)
				InputMap.action_erase_event(act, ev)
		for copy2 in rebuilt:
			InputMap.action_add_event(act, copy2)

static func sample(p: int) -> int:
	return sample_pad(p - 1, -1, true)

## Fight and menu reads. `device` is one joy slot. -1 means every slot (only a lone pad).
## PAD_NONE means this side has no remote, so the other person's controller cannot leak in.
static func sample_pad(player: int, device: int, keys: bool = true) -> int:
	var m := 0
	for i in range(COUNT):
		var name := String(NAMES[i])
		if keys and _key_down(player + 1, name):
			m |= (1 << i)
		elif i < 4:
			if pad_dir(device, name):
				m |= (1 << i)
		elif _pad_control(player, device, name):
			m |= (1 << i)
	if (m & LEFT) and (m & RIGHT):
		m &= ~(LEFT | RIGHT)
	if (m & UP) and (m & DOWN):
		m &= ~DOWN
	return m

static func pad_dir(device: int, act: String, dead := 0.45) -> bool:
	if device == PAD_NONE:
		return false
	var btn := -1
	match act:
		"up":
			btn = JOY_BUTTON_DPAD_UP
		"down":
			btn = JOY_BUTTON_DPAD_DOWN
		"left":
			btn = JOY_BUTTON_DPAD_LEFT
		"right":
			btn = JOY_BUTTON_DPAD_RIGHT
		_:
			return false
	if _joy_down(device, btn):
		return true
	var right := device < 0
	if device >= 0 and PadProfile.of_device(device).family == PadProfile.FAMILY_NINTENDO:
		right = true
	for d in _pad_ids(device):
		var id := int(d)
		var x := Input.get_joy_axis(id, JOY_AXIS_LEFT_X)
		var y := Input.get_joy_axis(id, JOY_AXIS_LEFT_Y)
		var rx := 0.0
		var ry := 0.0
		if right or (device < 0 and PadProfile.of_device(id).family == PadProfile.FAMILY_NINTENDO):
			rx = Input.get_joy_axis(id, JOY_AXIS_RIGHT_X)
			ry = Input.get_joy_axis(id, JOY_AXIS_RIGHT_Y)
		match act:
			"left":
				if x < -dead or rx < -dead:
					return true
			"right":
				if x > dead or rx > dead:
					return true
			"up":
				if y < -dead or ry < -dead:
					return true
			"down":
				if y > dead or ry > dead:
					return true
	return false

static func _pad_control(player: int, device: int, name: String) -> bool:
	if device == PAD_NONE:
		return false
	var act := "p%d_%s" % [player + 1, name]
	if not InputMap.has_action(act):
		return false
	for ev in InputMap.action_get_events(act):
		if ev is InputEventJoypadButton:
			if _joy_down(device, int(ev.button_index)):
				return true
		elif ev is InputEventJoypadMotion:
			for d in _pad_ids(device):
				var v := Input.get_joy_axis(int(d), int(ev.axis))
				if float(ev.axis_value) < 0.0 and v < -0.45:
					return true
				if float(ev.axis_value) > 0.0 and v > 0.45:
					return true
	return false

static func _pad_ids(device: int) -> Array:
	if device == PAD_NONE:
		return []
	if device >= 0:
		return [device]
	return Array(Input.get_connected_joypads())

static func _joy_down(device: int, button: int) -> bool:
	if device == PAD_NONE or button < 0:
		return false
	if device >= 0:
		return Input.is_joy_button_pressed(device, button)
	for d in Input.get_connected_joypads():
		if Input.is_joy_button_pressed(int(d), button):
			return true
	return false

static func _key_down(player: int, act: String) -> bool:
	var name := "p%d_%s" % [player, act]
	if not InputMap.has_action(name):
		return false
	for ev in InputMap.action_get_events(name):
		if ev is InputEventKey and Input.is_physical_key_pressed(ev.physical_keycode):
			return true
	return false

## The shoulder on the opponent's side is dash. The shoulder on the far side is backdash.
## Keyboard dash and backdash are left as they are.
static func orient_shoulders(mask: int, player: int, opponent_on_left: bool, device: int = -1) -> int:
	var lb := _joy_down(device, JOY_BUTTON_LEFT_SHOULDER)
	var rb := _joy_down(device, JOY_BUTTON_RIGHT_SHOULDER)
	if not lb and not rb:
		return mask
	if rb:
		mask &= ~DASH
	if lb:
		mask &= ~BACKDASH
	if _key_down(player, "dash"):
		mask |= DASH
	if _key_down(player, "backdash"):
		mask |= BACKDASH
	if opponent_on_left:
		if lb:
			mask |= DASH
		if rb:
			mask |= BACKDASH
	else:
		if rb:
			mask |= DASH
		if lb:
			mask |= BACKDASH
	return mask

## Convert a numpad command ("236K") into [PackedInt32Array motion, button_letter].
static func parse_command(cmd: String) -> Array:
	cmd = cmd.strip_edges()
	if cmd == "":
		return [PackedInt32Array(), ""]
	var btn := cmd.substr(cmd.length() - 1, 1)
	var motion := PackedInt32Array()
	for i in range(cmd.length() - 1):
		var ch := cmd.substr(i, 1)
		if ch.is_valid_int():
			motion.append(int(ch))
	return [motion, btn]
