class_name DevTune
extends RefCounted
## Dev sliders. Speed is the baseline Engine.time_scale. Cinematic slows multiply it.
## Gravity multiplies Fighter.GRAV. Saved at user://dev.cfg.

const PATH := "user://dev.cfg"
const SPEEDS: Array = [0.25, 0.5, 0.75, 1.0, 1.25, 1.5, 2.0]
const GRAVS: Array = [0.25, 0.5, 0.75, 1.0, 1.25, 1.5, 2.0]

static var speed := 1.0
static var gravity := 1.0
static var _loaded := false


static func ensure() -> void:
	if _loaded:
		return
	_loaded = true
	var cfg := ConfigFile.new()
	if cfg.load(PATH) != OK:
		return
	speed = _snap(float(cfg.get_value("dev", "speed", 1.0)), SPEEDS)
	gravity = _snap(float(cfg.get_value("dev", "gravity", 1.0)), GRAVS)


static func apply() -> void:
	ensure()
	Engine.time_scale = speed


static func scaled(mul: float) -> float:
	ensure()
	return speed * mul


static func cycle_speed(dir: int) -> void:
	ensure()
	speed = _cycle(speed, SPEEDS, dir)
	_save()
	apply()


static func cycle_gravity(dir: int) -> void:
	ensure()
	gravity = _cycle(gravity, GRAVS, dir)
	_save()


static func speed_label() -> String:
	ensure()
	return "%.2fx" % speed


static func gravity_label() -> String:
	ensure()
	return "%.2fx" % gravity


static func restore(saved_speed: float, saved_gravity: float) -> void:
	speed = saved_speed
	gravity = saved_gravity
	_loaded = true
	_save()
	apply()


static func _snap(v: float, opts: Array) -> float:
	var best := float(opts[0])
	var best_d := 999.0
	for o in opts:
		var d := absf(float(o) - v)
		if d < best_d:
			best_d = d
			best = float(o)
	return best


static func _cycle(cur: float, opts: Array, dir: int) -> float:
	var at := 0
	var best_d := 999.0
	for i in range(opts.size()):
		var d := absf(float(opts[i]) - cur)
		if d < best_d:
			best_d = d
			at = i
	return float(opts[posmod(at + dir, opts.size())])


static func _save() -> void:
	var cfg := ConfigFile.new()
	cfg.set_value("dev", "speed", speed)
	cfg.set_value("dev", "gravity", gravity)
	cfg.save(PATH)
