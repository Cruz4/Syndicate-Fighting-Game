class_name AudioMix
extends RefCounted
## Persistent mix: Master / Music / Voices / FX. Applied on every play.

const SAVE := "user://audio.cfg"
const FX_DEFAULT := 0.72

static var master := 1.0
static var music := 0.85
static var voices := 0.0
static var voices_was := 1.0
static var fx := FX_DEFAULT
static var loaded := false

static func ensure() -> void:
	if loaded:
		return
	loaded = true
	var c := ConfigFile.new()
	if c.load(SAVE) == OK:
		master = clampf(float(c.get_value("mix", "master", 1.0)), 0.0, 1.0)
		music = clampf(float(c.get_value("mix", "music", 0.85)), 0.0, 1.0)
		voices = clampf(float(c.get_value("mix", "voices", 0.0)), 0.0, 1.0)
		voices_was = clampf(float(c.get_value("mix", "voices_was", 1.0 if voices <= 0.001 else voices)), 0.0, 1.0)
		fx = clampf(float(c.get_value("mix", "fx", FX_DEFAULT)), 0.0, 1.0)
		var rev := int(c.get_value("mix", "rev", 1))
		# The first mix saved FX at full. That default was a little hot.
		if rev < 2 and is_equal_approx(fx, 1.0):
			fx = FX_DEFAULT
		# Voices used to start on. Leave a custom level alone.
		if rev < 3 and is_equal_approx(voices, 1.0):
			voices_was = 1.0
			voices = 0.0
		if rev < 3:
			save()

static func save() -> void:
	var c := ConfigFile.new()
	c.set_value("mix", "master", master)
	c.set_value("mix", "music", music)
	c.set_value("mix", "voices", voices)
	c.set_value("mix", "voices_was", voices_was)
	c.set_value("mix", "fx", fx)
	c.set_value("mix", "rev", 3)
	c.save(SAVE)

static func set_bus(which: String, v: float) -> void:
	v = clampf(v, 0.0, 1.0)
	match which:
		"master":
			master = v
		"music":
			music = v
		"voices":
			voices = v
			if v > 0.001:
				voices_was = v
		"fx":
			fx = v
	save()

static func voices_on() -> bool:
	ensure()
	return master > 0.001 and voices > 0.001

static func toggle_voices() -> bool:
	ensure()
	if voices <= 0.001:
		voices = voices_was if voices_was > 0.001 else 1.0
	else:
		voices_was = voices
		voices = 0.0
	save()
	return voices_on()

static func shown(v: float) -> String:
	if v <= 0.001:
		return "OFF"
	return "%d%%" % int(round(v * 100.0))

static func fx_db(base: float = 0.0) -> float:
	ensure()
	return base + linear_to_db(maxf(master * fx, 0.0001))

static func voice_db(base: float = 0.0) -> float:
	ensure()
	if master <= 0.001 or voices <= 0.001:
		return -80.0
	return base + linear_to_db(master * voices)

static func music_db(base: float = -7.0) -> float:
	ensure()
	return base + linear_to_db(maxf(master * music, 0.0001))
