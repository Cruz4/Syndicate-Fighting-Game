class_name PadProfile
extends RefCounted
## Detects Switch / Xbox / PlayStation / Steam / generic pads and names their buttons
## the way a fighting-game player reads that remote. Fight mapping stays position-based
## (west Light, north Medium, east Heavy, south Kick) — Godot already stores Nintendo
## face buttons on those Xbox-style slots.

const FAMILY_KEY := 0
const FAMILY_XBOX := 1
const FAMILY_NINTENDO := 2
const FAMILY_PLAYSTATION := 3
const FAMILY_STEAM := 4
const FAMILY_GENERIC := 5

const FAMILY_TITLE := {
	FAMILY_KEY: "Keyboard",
	FAMILY_XBOX: "Xbox",
	FAMILY_NINTENDO: "Nintendo Switch",
	FAMILY_PLAYSTATION: "PlayStation",
	FAMILY_STEAM: "Steam",
	FAMILY_GENERIC: "Controller",
}

var family := FAMILY_GENERIC
var title := "Controller"
var short_name := "Pad"
var confirm_button := JOY_BUTTON_A
var back_button := JOY_BUTTON_B
var alt_down_button := JOY_BUTTON_X
var alt_up_button := JOY_BUTTON_Y
var start_button := JOY_BUTTON_START
var select_button := JOY_BUTTON_BACK
var joy_con_only := ""
var raw_name := ""        # what the driver calls it (Input.get_joy_name)
var arcade := false       # fight stick / hitbox / zero-delay USB encoder

## Device id -> family chosen on the select screen when Windows calls a Switch an Xbox.
static var forced_family := {}

static func family_of(name: String, guid: String = "", vendor: int = 0) -> int:
	return _family(name.to_lower(), guid.to_lower(), vendor)

static func cycle_family(device: int) -> int:
	var order := [FAMILY_XBOX, FAMILY_NINTENDO, FAMILY_PLAYSTATION]
	var cur := of_device(device).family
	var at := order.find(cur)
	var nxt: int = order[(at + 1) % order.size()] if at >= 0 else FAMILY_NINTENDO
	forced_family[device] = nxt
	return nxt

static func of_device(device: int) -> PadProfile:
	var p := PadProfile.new()
	if device < 0:
		p.family = FAMILY_KEY
		p.title = "Keyboard"
		p.short_name = "Keyboard"
		return p
	var joy_name := Input.get_joy_name(device)
	p.raw_name = joy_name
	var names: PackedStringArray = PackedStringArray()
	names.append(joy_name)
	var guid := Input.get_joy_guid(device).to_lower()
	var vendor := 0
	var info: Dictionary = Input.get_joy_info(device)
	vendor = int(info.get("vendor_id", 0))
	var raw_info := String(info.get("raw_name", "")).strip_edges()
	if raw_info != "" and raw_info != joy_name:
		names.append(raw_info)
	var best_f := FAMILY_GENERIC
	var best_name := joy_name
	for nm in names:
		var f := _family(String(nm).to_lower(), guid, vendor)
		if _rank(f) > _rank(best_f):
			best_f = f
			best_name = String(nm)
	var forced := forced_family.has(device)
	if forced:
		best_f = int(forced_family[device])
	p.family = best_f
	p.title = _pretty(best_name, p.family)
	p.short_name = _short(best_name, p.family)
	if forced:
		p.title = String(FAMILY_TITLE.get(p.family, "Controller"))
		p.short_name = _short("", p.family)
		if p.family == FAMILY_NINTENDO:
			p.title = "Nintendo Switch"
			p.short_name = "Switch"
		elif p.family == FAMILY_XBOX:
			p.short_name = "Xbox"
		elif p.family == FAMILY_PLAYSTATION:
			p.short_name = "PlayStation"
	var n := best_name.to_lower()
	p.arcade = is_arcade_name(joy_name) or is_arcade_name(raw_info)
	if p.family == FAMILY_NINTENDO:
		# Printed Switch A is east, B is south — menus use the printed letters.
		p.confirm_button = JOY_BUTTON_B
		p.back_button = JOY_BUTTON_A
		p.alt_down_button = JOY_BUTTON_X
		p.alt_up_button = JOY_BUTTON_Y
		if n.find("joy-con (l)") >= 0 or n.find("joy-con l") >= 0:
			p.joy_con_only = "L"
		elif n.find("joy-con (r)") >= 0 or n.find("joy-con r") >= 0:
			p.joy_con_only = "R"
	return p

## Arcade sticks and hitboxes mostly report as XInput pads or a plain "USB Joystick".
## The name is the only hint, so this only picks the select-screen icon, never the mapping.
static func is_arcade_name(raw: String) -> bool:
	var n := raw.to_lower()
	if n == "":
		return false
	for k in ["arcade", "fightstick", "fight stick", "fighting stick", "fighting edge", "qanba", "victrix",
			"hitbox", "hit box", "snackbox", "snack box", "panthera", "dragonrise", "zero delay",
			"xinmotek", "mayflash f", "joystick", "tekken"]:
		if n.find(String(k)) >= 0:
			return true
	return n.find("stick") >= 0 and n.find("fight") >= 0

## Which little controller the select screen draws for this device.
func icon_kind() -> String:
	if family == FAMILY_KEY:
		return "keys"
	if arcade:
		return "stick"
	match family:
		FAMILY_XBOX:
			return "xbox"
		FAMILY_PLAYSTATION:
			return "ps"
		FAMILY_NINTENDO:
			if joy_con_only != "" or title.find("Joy-Con") >= 0:
				return "joycon"
			return "switch"
		FAMILY_STEAM:
			return "steam"
	return "pad"

static func of_player(hub: Object, player: int) -> PadProfile:
	var device := -1
	if hub != null and hub.get("assigned") != null:
		var assigned: Array = hub.assigned
		if player >= 0 and player < assigned.size():
			device = int(assigned[player])
	return of_device(device)

static func _rank(f: int) -> int:
	if f == FAMILY_NINTENDO or f == FAMILY_PLAYSTATION or f == FAMILY_STEAM:
		return 3
	if f == FAMILY_XBOX:
		return 2
	if f == FAMILY_GENERIC:
		return 1
	return 0

static func _family(n: String, guid: String, vendor: int = 0) -> int:
	if vendor == 0x057e or guid.find("057e") >= 0 or n.find("nintendo") >= 0 or n.find("switch") >= 0 \
			or n.find("joy-con") >= 0 or n.find("joycon") >= 0 or n.find("pro controller") >= 0:
		return FAMILY_NINTENDO
	if vendor == 0x054c or guid.find("054c") >= 0 or n.find("dualsense") >= 0 or n.find("dualshock") >= 0 \
			or n.find("playstation") >= 0 or n.find("sony") >= 0 or n.find("ps5") >= 0 \
			or n.find("ps4") >= 0 or n == "wireless controller":
		return FAMILY_PLAYSTATION
	if n.find("steam") >= 0 or n.find("deck") >= 0:
		return FAMILY_STEAM
	if vendor == 0x045e or guid.find("045e") >= 0 or n.find("xbox") >= 0 or n.find("xinput") >= 0 or n.find("360") >= 0:
		return FAMILY_XBOX
	if n.find("8bitdo") >= 0:
		return FAMILY_XBOX
	if n == "" or n.find("generic") >= 0:
		return FAMILY_GENERIC
	return FAMILY_XBOX if n.find("controller") >= 0 else FAMILY_GENERIC

static func _pretty(raw: String, family: int) -> String:
	var n := raw.to_lower()
	if n.find("joy-con") >= 0 and (n.find("combined") >= 0 or n.find("pair") >= 0):
		return "Switch Joy-Con pair"
	if n.find("joy-con (l)") >= 0:
		return "Switch Joy-Con (L)"
	if n.find("joy-con (r)") >= 0:
		return "Switch Joy-Con (R)"
	if n.find("pro controller") >= 0 or n.find("switch") >= 0:
		return "Switch Pro Controller"
	if n.find("dualsense") >= 0 or n.find("ps5") >= 0:
		return "PlayStation DualSense"
	if n.find("dualshock") >= 0 or n.find("ps4") >= 0:
		return "PlayStation DualShock"
	if n.find("steam deck") >= 0:
		return "Steam Deck"
	if n.find("xbox") >= 0:
		return raw if raw != "" else "Xbox Controller"
	if raw.strip_edges() != "":
		return raw
	return String(FAMILY_TITLE.get(family, "Controller"))

static func _short(raw: String, family: int) -> String:
	var n := raw.to_lower()
	if n.find("joy-con") >= 0 and n.find("(l)") >= 0:
		return "Joy-Con L"
	if n.find("joy-con") >= 0 and n.find("(r)") >= 0:
		return "Joy-Con R"
	if n.find("joy-con") >= 0:
		return "Joy-Cons"
	if family == FAMILY_NINTENDO:
		return "Switch Pro"
	if family == FAMILY_PLAYSTATION:
		return "PlayStation"
	if family == FAMILY_STEAM:
		return "Steam Deck"
	if family == FAMILY_XBOX:
		return "Xbox"
	return "Controller"

func family_title() -> String:
	return String(FAMILY_TITLE.get(family, "Controller"))

func button_name(idx: int) -> String:
	var fam := family if family != FAMILY_KEY else FAMILY_XBOX
	match fam:
		FAMILY_NINTENDO:
			match idx:
				JOY_BUTTON_A:
					return "B"
				JOY_BUTTON_B:
					return "A"
				JOY_BUTTON_X:
					return "Y"
				JOY_BUTTON_Y:
					return "X"
				JOY_BUTTON_LEFT_SHOULDER:
					return "SL" if joy_con_only != "" else "L"
				JOY_BUTTON_RIGHT_SHOULDER:
					return "SR" if joy_con_only != "" else "R"
				JOY_BUTTON_BACK:
					return "−"
				JOY_BUTTON_START:
					return "−" if joy_con_only == "L" else "+"
				JOY_BUTTON_MISC1:
					return "Capture"
		FAMILY_PLAYSTATION:
			match idx:
				JOY_BUTTON_A:
					return "×"
				JOY_BUTTON_B:
					return "○"
				JOY_BUTTON_X:
					return "□"
				JOY_BUTTON_Y:
					return "△"
				JOY_BUTTON_LEFT_SHOULDER:
					return "L1"
				JOY_BUTTON_RIGHT_SHOULDER:
					return "R1"
				JOY_BUTTON_BACK:
					return "Create"
				JOY_BUTTON_START:
					return "Options"
				JOY_BUTTON_MISC1:
					return "PS"
		FAMILY_STEAM, FAMILY_XBOX, FAMILY_GENERIC:
			match idx:
				JOY_BUTTON_A:
					return "A"
				JOY_BUTTON_B:
					return "B"
				JOY_BUTTON_X:
					return "X"
				JOY_BUTTON_Y:
					return "Y"
				JOY_BUTTON_LEFT_SHOULDER:
					return "LB"
				JOY_BUTTON_RIGHT_SHOULDER:
					return "RB"
				JOY_BUTTON_BACK:
					return "View"
				JOY_BUTTON_START:
					return "Menu"
	match idx:
		JOY_BUTTON_LEFT_STICK:
			return "L3"
		JOY_BUTTON_RIGHT_STICK:
			return "R3"
		JOY_BUTTON_DPAD_UP:
			return "↑"
		JOY_BUTTON_DPAD_DOWN:
			return "↓"
		JOY_BUTTON_DPAD_LEFT:
			return "←"
		JOY_BUTTON_DPAD_RIGHT:
			return "→"
		JOY_BUTTON_GUIDE:
			return "Home"
		_:
			return "B%d" % idx

func axis_name(axis: int, value: float) -> String:
	var fam := family if family != FAMILY_KEY else FAMILY_XBOX
	match fam:
		FAMILY_NINTENDO:
			if axis == JOY_AXIS_TRIGGER_LEFT:
				return "ZL"
			if axis == JOY_AXIS_TRIGGER_RIGHT:
				return "ZR"
		FAMILY_PLAYSTATION:
			if axis == JOY_AXIS_TRIGGER_LEFT:
				return "L2"
			if axis == JOY_AXIS_TRIGGER_RIGHT:
				return "R2"
		_:
			if axis == JOY_AXIS_TRIGGER_LEFT:
				return "LT"
			if axis == JOY_AXIS_TRIGGER_RIGHT:
				return "RT"
	if axis == JOY_AXIS_LEFT_X:
		return "←" if value < 0.0 else "→"
	if axis == JOY_AXIS_LEFT_Y:
		return "↑" if value < 0.0 else "↓"
	if axis == JOY_AXIS_RIGHT_X:
		return "R←" if value < 0.0 else "R→"
	if axis == JOY_AXIS_RIGHT_Y:
		return "R↑" if value < 0.0 else "R↓"
	return "AXIS"

func fight_legend() -> String:
	match family:
		FAMILY_NINTENDO:
			return "Y light   X medium   A heavy   B kick   bumper toward them dashes, far bumper backdashes   R3 or ↙↙ parry   ZL charge   ZR style   L+K throw"
		FAMILY_PLAYSTATION:
			return "□ light   △ medium   ○ heavy   × kick   bumper toward them dashes, far bumper backdashes   R3 or ↙↙ parry   L2 charge   R2 style   L+× throw"
		FAMILY_KEY:
			return "J light   K medium   L heavy   ; kick   I or ↙↙ parry   O style   P charge   J+; throw"
		_:
			return "X light   Y medium   B heavy   A kick   bumper toward them dashes, far bumper backdashes   R3 or ↙↙ parry   LT charge   RT style   X+A throw"

func menu_hint() -> String:
	match family:
		FAMILY_NINTENDO:
			return "%s confirm     %s back     %s start" % [button_name(confirm_button), button_name(back_button), button_name(start_button)]
		FAMILY_PLAYSTATION:
			return "× confirm     ○ back     Options start"
		FAMILY_KEY:
			return "ENTER confirm     ESC back"
		_:
			return "A confirm     B back     Menu start"

func note() -> String:
	if joy_con_only == "L":
		return "Sideways, like a Switch. Stick moves. The four buttons are the attacks. SL backdash, SR dash. − starts."
	if joy_con_only == "R":
		return "Sideways, like a Switch. Stick moves. Y light, X medium, A heavy, B kick. SL backdash, SR dash. + starts."
	return fight_legend()
