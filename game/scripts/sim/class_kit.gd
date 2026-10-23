class_name ClassKit
extends RefCounted
## What a class changes in a match. Stats still set the body. The class sets the habit:
## how they move, what they are allowed to threaten, and what pays them.

static func of(play_class: String) -> Dictionary:
	var row: Dictionary = _ALL.get(play_class, {})
	var out := _BASE.duplicate(true)
	for k in row.keys():
		out[k] = row[k]
	return out

static func blurb(play_class: String) -> String:
	return String(of(play_class).get("blurb", ""))

static func line(play_class: String) -> String:
	if play_class == "":
		return ""
	var b := blurb(play_class)
	if b == "":
		return play_class.to_upper()
	return play_class.to_upper() + "   ·   " + b

## Ordered chips for a select card. Only the rules that actually change.
static func traits(play_class: String) -> Array:
	var kit := of(play_class)
	var scored: Array = []
	for spec in _TRAIT:
		var key := String(spec["key"])
		var base = _BASE.get(key, 1.0)
		var val = kit.get(key, base)
		var cheap := bool(spec.get("cheap", false))
		var delta := 0.0
		var up := true
		var detail := ""
		if typeof(base) == TYPE_INT or typeof(val) == TYPE_INT:
			var iv := int(val)
			var ib := int(base)
			if iv == ib:
				continue
			delta = absf(float(iv - ib))
			up = iv > ib
			if cheap:
				up = iv < ib
			detail = ("%+d" % (iv - ib)) + String(spec.get("unit", ""))
		else:
			var fv := float(val)
			var fb := float(base)
			if absf(fv - fb) < 0.035:
				continue
			delta = absf(fv - fb)
			up = fv > fb
			if cheap:
				up = fv < fb
			var pct := int(round((fv / maxf(fb, 0.01) - 1.0) * 100.0))
			if cheap:
				detail = "CHEAPER" if up else "DEARER"
			else:
				detail = "%+d%%" % pct
		scored.append({
			"key": key,
			"label": String(spec["name"]),
			"up": up,
			"detail": detail,
			"score": delta,
		})
	scored.sort_custom(func(a, b): return float(a["score"]) > float(b["score"]))
	if scored.size() > 4:
		scored.resize(4)
	return scored

const _TRAIT := [
	{"key": "hp", "name": "LIFE"},
	{"key": "speed", "name": "MOVE"},
	{"key": "backdash", "name": "BACKDASH"},
	{"key": "dash_cost", "name": "DASH COST", "cheap": true},
	{"key": "normal", "name": "NORMALS"},
	{"key": "special", "name": "SPECIALS"},
	{"key": "throw_range", "name": "GRAB REACH"},
	{"key": "throw_dmg", "name": "GRAB HIT"},
	{"key": "proj_speed", "name": "SHOT SPEED"},
	{"key": "proj_life", "name": "SHOT HANG"},
	{"key": "proj_dmg", "name": "SHOT HIT"},
	{"key": "parry_window", "name": "PARRY", "unit": " FR"},
	{"key": "parry_cost", "name": "PARRY COST", "cheap": true},
	{"key": "parry_meter", "name": "PARRY PAY"},
	{"key": "counter", "name": "COUNTER"},
	{"key": "meter", "name": "METER"},
	{"key": "block_meter", "name": "BLOCK METER"},
	{"key": "chip", "name": "CHIP TAKEN", "cheap": true},
	{"key": "exchange", "name": "SWITCH COST", "cheap": true},
	{"key": "form", "name": "FORM TIME"},
	{"key": "install", "name": "OTHER FORM"},
	{"key": "style", "name": "STYLE LINKS", "unit": ""},
]

const _BASE := {
	"blurb": "",
	"speed": 1.0,
	"backdash": 1.0,
	"dash_cost": 1.0,
	"hp": 1.0,
	"throw_range": 1.0,
	"throw_dmg": 1.0,
	"meter": 1.0,
	"parry_window": 0,
	"parry_cost": 1.0,
	"parry_meter": 1.0,
	"counter": 1.0,
	"proj_speed": 1.0,
	"proj_life": 1.0,
	"proj_dmg": 1.0,
	"normal": 1.0,
	"special": 1.0,
	"chip": 1.0,
	"exchange": 1.0,
	"form": 1.0,
	"install": 1.0,
	"style": 0,
	"block_meter": 1.0,
}

const _ALL := {
	"Rushdown": {
		"blurb": "Cheap dash. Lives in your face.",
		"speed": 1.18, "dash_cost": 0.55, "hp": 0.88, "special": 1.06,
	},
	"Rekka": {
		"blurb": "Follow-ups stay open. The string is the point.",
		"style": 12, "meter": 1.18, "dash_cost": 0.85, "special": 0.94,
	},
	"Mixup": {
		"blurb": "Long grab. Cheap side switch.",
		"throw_range": 1.42, "throw_dmg": 1.12, "exchange": 0.5, "speed": 1.1, "hp": 0.9,
	},
	"Counter": {
		"blurb": "Parry early. The counter hit is the damage.",
		"parry_window": 3, "parry_cost": 0.65, "counter": 1.32, "speed": 0.94,
	},
	"Zoner": {
		"blurb": "Fast shots. Fights from outside.",
		"proj_speed": 1.32, "proj_life": 1.28, "proj_dmg": 1.24, "backdash": 1.24, "special": 0.92,
	},
	"Trapper": {
		"blurb": "Slow shots that sit in the lane.",
		"proj_speed": 0.68, "proj_life": 2.05, "proj_dmg": 1.1, "meter": 1.08,
	},
	"Grappler": {
		"blurb": "The grab is the round.",
		"throw_range": 1.34, "throw_dmg": 1.55, "speed": 0.84, "dash_cost": 1.3, "special": 0.9,
	},
	"Juggernaut": {
		"blurb": "More health. Harder hits. Chip barely sticks.",
		"hp": 1.26, "special": 1.14, "speed": 0.8, "dash_cost": 1.4, "chip": 0.4,
	},
	"Sentinel": {
		"blurb": "Normals own the space in front.",
		"normal": 1.16, "special": 0.92, "backdash": 1.26,
	},
	"Pressure": {
		"blurb": "Their block fills your bar.",
		"block_meter": 2.4, "dash_cost": 0.75, "speed": 1.08, "meter": 1.1,
	},
	"Copy": {
		"blurb": "Becomes them. The form lasts.",
		"form": 1.7, "exchange": 0.7, "meter": 1.12,
	},
	"Predictive": {
		"blurb": "Parry is cheap, and it pays you.",
		"parry_cost": 0.5, "parry_window": 2, "parry_meter": 1.85,
	},
	"Install": {
		"blurb": "The other form is the real one.",
		"form": 1.9, "install": 1.22, "meter": 1.12, "special": 0.9,
	},
}
