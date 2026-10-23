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
	apply_pad(1, 1)

static func apply_pad(player: int, device: int = -1) -> void:
	apply_xbox_pad(player, device)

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
	var m := 0
	for i in range(COUNT):
		if Input.is_action_pressed("p%d_%s" % [p, NAMES[i]]):
			m |= (1 << i)
	# SOCD: left+right = neutral, up+down = up
	if (m & LEFT) and (m & RIGHT):
		m &= ~(LEFT | RIGHT)
	if (m & UP) and (m & DOWN):
		m &= ~DOWN
	return m

static func _joy_down(device: int, button: int) -> bool:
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
