class_name BindLabels
extends RefCounted
## Turns internal notation (5L, 236K, Y) into the player's actual mapped pad button or key.
## Prompt mode is Auto / Controller / Keyboard and lives in settings.

const MODE_AUTO := 0
const MODE_PAD := 1
const MODE_KEY := 2
const MODE_NAMES := ["AUTO", "CONTROLLER", "KEYBOARD"]

const LETTER_ACT := {"L": "l", "M": "m", "H": "h", "K": "k", "Y": "style"}
const DIR_GLYPH := {"1": "↙", "2": "↓", "3": "↘", "4": "←", "5": "n", "6": "→", "7": "↖", "8": "↑", "9": "↗"}

static var mode := MODE_AUTO
static var _book: Variant = null

static func cycle_mode() -> int:
	mode = (mode + 1) % 3
	save()
	return mode

static func set_mode(m: int) -> void:
	mode = clampi(m, 0, 2)
	save()

static func mode_name() -> String:
	return String(MODE_NAMES[mode])

static func use_pad(_player: int = 0) -> bool:
	if mode == MODE_PAD:
		return true
	if mode == MODE_KEY:
		return false
	return not Input.get_connected_joypads().is_empty()

static func save() -> void:
	var c := ConfigFile.new()
	c.load("user://settings.cfg")
	c.set_value("ui", "prompt", mode)
	c.save("user://settings.cfg")

static func load() -> void:
	var c := ConfigFile.new()
	if c.load("user://settings.cfg") == OK:
		mode = clampi(int(c.get_value("ui", "prompt", MODE_AUTO)), 0, 2)

static func action_label(player: int, act: String) -> String:
	var name := "p%d_%s" % [player + 1, act]
	if not InputMap.has_action(name):
		return act.to_upper()
	var want_pad := use_pad(player)
	var pad := ""
	var key := ""
	for ev in InputMap.action_get_events(name):
		if ev is InputEventJoypadButton and pad == "":
			pad = _joy_button(int(ev.button_index), int(ev.device))
		elif ev is InputEventJoypadMotion and pad == "":
			pad = _joy_axis(int(ev.axis), float(ev.axis_value))
		elif ev is InputEventKey and key == "":
			key = _key_name(ev)
	if want_pad and pad != "":
		return pad
	if key != "":
		return key
	if pad != "":
		return pad
	return act.to_upper()

static func letter_label(player: int, ch: String) -> String:
	var u := ch.to_upper()
	if LETTER_ACT.has(u):
		return action_label(player, String(LETTER_ACT[u]))
	return ch

static func dir_label(player: int, d: String, pad: bool) -> String:
	if pad:
		return String(DIR_GLYPH.get(d, d))
	match d:
		"2":
			return action_label(player, "down")
		"4":
			return action_label(player, "left")
		"6":
			return action_label(player, "right")
		"8":
			return action_label(player, "up")
		"1":
			return action_label(player, "down") + "+" + action_label(player, "left")
		"3":
			return action_label(player, "down") + "+" + action_label(player, "right")
		"7":
			return action_label(player, "up") + "+" + action_label(player, "left")
		"9":
			return action_label(player, "up") + "+" + action_label(player, "right")
		_:
			return d

static func notation(raw: String, player: int = 0) -> String:
	var s := raw.strip_edges()
	if s == "":
		return s
	var pad := use_pad(player)
	var out := PackedStringArray()
	var buf := s.replace(" xx ", " > ").replace("xx", ">")
	for piece in buf.split(">"):
		var t := piece.strip_edges()
		if t == "":
			continue
		out.append(_token(t, player, pad))
	return "  >  ".join(out)

static func command(cmd: String, player: int = 0) -> String:
	return _token(cmd.strip_edges(), player, use_pad(player))

static func slot_tag(slot: String, player: int = 0) -> String:
	return _token(String(slot), player, use_pad(player))

static func routes_for(fid: String) -> Array:
	_ensure_book()
	if _book.has(fid):
		return _book[fid]
	return []

static func legend(player: int = 0) -> String:
	return "Light %s   Medium %s   Heavy %s   Kick %s   Dash %s   Parry %s   Style %s   Charge %s" % [
		action_label(player, "l"), action_label(player, "m"), action_label(player, "h"),
		action_label(player, "k"), action_label(player, "dash"), action_label(player, "parry"),
		action_label(player, "style"), action_label(player, "charge"),
	]

static func _token(t: String, player: int, pad: bool) -> String:
	var p := t.find("(")
	if p >= 0:
		t = t.substr(0, p).strip_edges()
	if t.begins_with("~"):
		return t
	if t == "66":
		return action_label(player, "dash")
	if t == "44":
		return action_label(player, "left") + "+" + action_label(player, "dash") if not pad else "←←"
	# named move: keep the name, optionally prefix SUPER/ULT
	if t.find("[") >= 0:
		var pre := ""
		if t.begins_with("SP-"):
			pre = "SUPER "
		elif t.begins_with("ULT-"):
			pre = "ULT "
		var a := t.find("[")
		var b := t.find("]")
		var nm := t.substr(a + 1, b - a - 1) if b > a else t
		return pre + nm
	# air: j.H / jH / j.L
	if t.begins_with("j.") or (t.begins_with("j") and t.length() >= 2 and LETTER_ACT.has(t.substr(t.length() - 1, 1).to_upper())):
		var ch := t.substr(t.length() - 1, 1)
		return "j." + letter_label(player, ch)
	# 5L / 2H / 6K
	if t.length() == 2 and t[0] >= "1" and t[0] <= "9" and LETTER_ACT.has(t[1].to_upper()):
		var d := t.substr(0, 1)
		var btn := letter_label(player, t.substr(1, 1))
		if d == "5":
			return btn
		return dir_label(player, d, pad) + "+" + btn
	# 5L2 / 5L3 chain leftovers
	if t.begins_with("5L"):
		return letter_label(player, "L")
	# motion + button: 236K, 623H, 214M, 22K, 236236H
	if t.length() >= 2:
		var last := t.substr(t.length() - 1, 1).to_upper()
		var body := t.substr(0, t.length() - 1)
		if LETTER_ACT.has(last) and _is_motion(body):
			return _motion(body, player, pad) + "+" + letter_label(player, last)
	if LETTER_ACT.has(t.to_upper()) and t.length() == 1:
		return letter_label(player, t)
	if t.to_upper() == "Y":
		return action_label(player, "style")
	return t

static func _is_motion(body: String) -> bool:
	if body == "":
		return false
	for i in range(body.length()):
		if body[i] < "1" or body[i] > "9":
			return false
	return true

static func _motion(body: String, player: int, pad: bool) -> String:
	if body == "66":
		return action_label(player, "dash")
	var bits := PackedStringArray()
	for i in range(body.length()):
		var g := dir_label(player, body.substr(i, 1), pad)
		if g != "" and g != "n":
			bits.append(g)
	return " ".join(bits)

static func _joy_button(idx: int, device: int) -> String:
	var nint := false
	if device >= 0:
		var n := Input.get_joy_name(device).to_lower()
		nint = n.find("nintendo") >= 0 or n.find("switch") >= 0
	match idx:
		JOY_BUTTON_A:
			return "B" if nint else "A"
		JOY_BUTTON_B:
			return "A" if nint else "B"
		JOY_BUTTON_X:
			return "Y" if nint else "X"
		JOY_BUTTON_Y:
			return "X" if nint else "Y"
		JOY_BUTTON_LEFT_SHOULDER:
			return "LB"
		JOY_BUTTON_RIGHT_SHOULDER:
			return "RB"
		JOY_BUTTON_LEFT_STICK:
			return "L3"
		JOY_BUTTON_RIGHT_STICK:
			return "R3"
		JOY_BUTTON_BACK:
			return "View"
		JOY_BUTTON_START:
			return "Menu"
		JOY_BUTTON_DPAD_UP:
			return "↑"
		JOY_BUTTON_DPAD_DOWN:
			return "↓"
		JOY_BUTTON_DPAD_LEFT:
			return "←"
		JOY_BUTTON_DPAD_RIGHT:
			return "→"
		_:
			return "B%d" % idx

static func _joy_axis(axis: int, value: float) -> String:
	if axis == JOY_AXIS_TRIGGER_LEFT:
		return "LT"
	if axis == JOY_AXIS_TRIGGER_RIGHT:
		return "RT"
	if axis == JOY_AXIS_LEFT_X:
		return "←" if value < 0.0 else "→"
	if axis == JOY_AXIS_LEFT_Y:
		return "↑" if value < 0.0 else "↓"
	return "AXIS"

static func _key_name(ev: InputEventKey) -> String:
	var code := ev.physical_keycode if ev.physical_keycode != KEY_NONE else ev.keycode
	match code:
		KEY_SEMICOLON:
			return ";"
		KEY_COMMA:
			return ","
		KEY_PERIOD:
			return "."
		KEY_SLASH:
			return "/"
		KEY_QUOTELEFT:
			return "`"
		KEY_APOSTROPHE:
			return "'"
		KEY_BRACKETLEFT:
			return "["
		KEY_BRACKETRIGHT:
			return "]"
		KEY_BACKSLASH:
			return "\\"
		KEY_MINUS:
			return "-"
		KEY_EQUAL:
			return "="
		KEY_KP_0:
			return "Num0"
		KEY_KP_1:
			return "Num1"
		KEY_KP_2:
			return "Num2"
		KEY_KP_3:
			return "Num3"
		KEY_KP_4:
			return "Num4"
		KEY_KP_5:
			return "Num5"
		KEY_KP_6:
			return "Num6"
		KEY_KP_7:
			return "Num7"
		KEY_KP_8:
			return "Num8"
		KEY_KP_9:
			return "Num9"
		KEY_UP:
			return "↑"
		KEY_DOWN:
			return "↓"
		KEY_LEFT:
			return "←"
		KEY_RIGHT:
			return "→"
		KEY_SPACE:
			return "Space"
		KEY_SHIFT, KEY_CTRL, KEY_ALT, KEY_META:
			return OS.get_keycode_string(code)
	var s := OS.get_keycode_string(code)
	if s.begins_with("Kp "):
		return "Num" + s.substr(3)
	if s.length() == 1:
		return s.to_upper()
	return s

static func _ensure_book() -> void:
	if _book != null:
		return
	_book = {}
	if not FileAccess.file_exists("res://data/combo_routes.json"):
		return
	var f := FileAccess.open("res://data/combo_routes.json", FileAccess.READ)
	if f == null:
		return
	var parsed = JSON.parse_string(f.get_as_text())
	if parsed is Dictionary:
		_book = parsed
