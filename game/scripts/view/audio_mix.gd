class_name AudioMix
extends RefCounted
## Persistent mix: Master / Music / Voices / FX. Applied on every play.

const SAVE := "user://audio.cfg"

static var master := 1.0
static var music := 0.85
static var voices := 1.0
static var fx := 1.0
static var loaded := false

static func ensure() -> void:
	if loaded:
		return
	loaded = true
	var c := ConfigFile.new()
	if c.load(SAVE) == OK:
		master = clampf(float(c.get_value("mix", "master", 1.0)), 0.0, 1.0)
		music = clampf(float(c.get_value("mix", "music", 0.85)), 0.0, 1.0)
		voices = clampf(float(c.get_value("mix", "voices", 1.0)), 0.0, 1.0)
		fx = clampf(float(c.get_value("mix", "fx", 1.0)), 0.0, 1.0)

static func save() -> void:
	var c := ConfigFile.new()
	c.set_value("mix", "master", master)
	c.set_value("mix", "music", music)
	c.set_value("mix", "voices", voices)
	c.set_value("mix", "fx", fx)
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
		"fx":
			fx = v
	save()

static func fx_db(base: float = 0.0) -> float:
	ensure()
	return base + linear_to_db(maxf(master * fx, 0.0001))

static func voice_db(base: float = 0.0) -> float:
	ensure()
	return base + linear_to_db(maxf(master * voices, 0.0001))

static func music_db(base: float = -7.0) -> float:
	ensure()
	return base + linear_to_db(maxf(master * music, 0.0001))
