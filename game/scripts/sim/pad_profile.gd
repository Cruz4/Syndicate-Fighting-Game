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

static func family_of(name: String, guid: String = "") -> int:
	return _family(name.to_lower(), guid.to_lower())

static func of_device(device: int) -> PadProfile:
	var p := PadProfile.new()
	if device < 0:
		p.family = FAMILY_KEY
		p.title = "Keyboard"
		p.short_name = "Keyboard"
		return p
	var raw := Input.get_joy_name(device)
	var n := raw.to_lower()
	var guid := Input.get_joy_guid(device).to_lower()
	p.family = _family(n, guid)
	p.title = _pretty(raw, p.family)
	p.short_name = _short(raw, p.family)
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

static func of_player(hub: Object, player: int) -> PadProfile:
	var device := -1
	if hub != null and hub.get("assigned") != null:
		var assigned: Array = hub.assigned
		if player >= 0 and player < assigned.size():
			device = int(assigned[player])
	return of_device(device)

static func _family(n: String, guid: String) -> int:
	if guid.find("057e") >= 0 or n.find("nintendo") >= 0 or n.find("switch") >= 0 \
			or n.find("joy-con") >= 0 or n.find("joycon") >= 0 or n.find("pro controller") >= 0:
		return FAMILY_NINTENDO
	if guid.find("054c") >= 0 or n.find("dualsense") >= 0 or n.find("dualshock") >= 0 \
			or n.find("playstation") >= 0 or n.find("sony") >= 0 or n.find("ps5") >= 0 \
			or n.find("ps4") >= 0 or n == "wireless controller":
		return FAMILY_PLAYSTATION
	if n.find("steam") >= 0 or n.find("deck") >= 0:
		return FAMILY_STEAM
	if guid.find("045e") >= 0 or n.find("xbox") >= 0 or n.find("xinput") >= 0 or n.find("360") >= 0:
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
					return "L"
				JOY_BUTTON_RIGHT_SHOULDER:
					return "R"
				JOY_BUTTON_BACK:
					return "−"
				JOY_BUTTON_START:
					return "+"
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
		return "Left Joy-Con is stick / L. Pair the right Joy-Con or use a Pro Controller for attacks."
	if joy_con_only == "R":
		return "Right Joy-Con has the attack diamond. Pair the left Joy-Con for a stick, or use a Pro Controller."
	return fight_legend()
