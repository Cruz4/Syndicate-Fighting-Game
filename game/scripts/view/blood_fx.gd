class_name BloodFx
extends Node2D
## Blood for hits: impact spray and mist, a puff at the wound, droplets that follow real gravity,
## wounds that keep dripping (and drip more the longer a fighter is being hit), floor stains and
## pools. Everything is cosmetic: it reads sim events and fighter state and never feeds back.
##
## World space like FxLayer (+y down, the floor is y ~ 6). Options: OFF / LOW / FULL, saved to
## user://blood.cfg and switched in Pause > Settings.

const GRAVITY := 2800.0
const MAX_DROPS := 820
const MAX_STAINS_FULL := 480
const MAX_STAINS_LOW := 170
const FLOOR_Y := 6.0
const CFG := "user://blood.cfg"
const ODDS_NAMES := ["OFF", "LOW", "FULL"]

static var level := 2
static var _loaded := false

static func ensure_loaded() -> void:
	if _loaded:
		return
	_loaded = true
	var c := ConfigFile.new()
	if c.load(CFG) == OK:
		level = clampi(int(c.get_value("blood", "level", 2)), 0, 2)

static func cycle() -> int:
	ensure_loaded()
	return set_level((level + 2) % 3)


static func set_level(v: int) -> int:
	ensure_loaded()
	level = clampi(v, 0, 2)
	var c := ConfigFile.new()
	c.set_value("blood", "level", level)
	c.save(CFG)
	return level

static func level_name() -> String:
	ensure_loaded()
	return String(ODDS_NAMES[level])


## The persistent floor layer sits under the fighters so stains look painted on the stage.
class BloodFloor extends Node2D:
	var stains: Array = []
	var clock := 0.0

	func _draw() -> void:
		for s in stains:
			var age := clock - float(s["t0"])
			var fresh := clampf(1.0 - age / 16.0, 0.0, 1.0)
			var base: Color = s["col"]
			var c := base.lerp(Color(0.17, 0.008, 0.012), 1.0 - fresh)
			var spread := 1.0 - exp(-age * 8.0)
			var rx := maxf(float(s["rx"]) * (0.5 + 0.5 * spread), 1.0)
			var ry := float(s["ry"]) * (0.5 + 0.5 * spread)
			var pos: Vector2 = s["p"]
			draw_set_transform(pos, 0.0, Vector2(1.0, maxf(ry / rx, 0.05)))
			draw_circle(Vector2.ZERO, rx, Color(c.r, c.g, c.b, 0.9))
			if fresh > 0.15 and rx > 5.0:
				draw_circle(Vector2(-rx * 0.22, -rx * 0.12), rx * 0.34, Color(0.9, 0.16, 0.16, 0.34 * fresh))
			for dot in s["dots"]:
				draw_circle(Vector2(dot[0], dot[1]), float(dot[2]), Color(c.r, c.g, c.b, 0.9))
		draw_set_transform(Vector2.ZERO, 0.0, Vector2.ONE)


var sim: MatchSim
var rng := RandomNumberGenerator.new()
var drops: Array = []
var clouds: Array = []
var wounds: Array = [[], []]
var bleed: Array = [0.0, 0.0]
var pool_r: Array = [0.0, 0.0]
var pool_clock: Array = [0.0, 0.0]
var last_pos: Array = [Vector2.ZERO, Vector2.ZERO]
var fvel: Array = [Vector2.ZERO, Vector2.ZERO]
var floor_layer: BloodFloor
var _frame := 0

func setup(s: MatchSim) -> void:
	sim = s
	ensure_loaded()
	rng.randomize()
	z_index = 16
	floor_layer = BloodFloor.new()
	floor_layer.z_index = -10  # relative: lands between the shadows (5) and the fighters (8+)
	add_child(floor_layer)

func reset() -> void:
	drops.clear()
	clouds.clear()
	wounds = [[], []]
	bleed = [0.0, 0.0]
	pool_r = [0.0, 0.0]
	if floor_layer != null:
		floor_layer.stains.clear()
		floor_layer.queue_redraw()

# ---------------------------------------------------------------------------------------------
# events
# ---------------------------------------------------------------------------------------------
func _mult() -> float:
	return 1.0 if level >= 2 else 0.45

## How hard the hit is: strength of the attack, plus counters, launches, and (more and more) how
## long this fighter has been getting hit and how low their health is.
func _power(e: Dictionary, victim: Fighter) -> float:
	var feel := String(e.get("feel", "light"))
	var tier := String(e.get("tier", "normal"))
	var p := 0.35
	match feel:
		"light":
			p = 0.35
		"medium":
			p = 0.55
		"kick":
			p = 0.6
		"heavy":
			p = 0.9
		"special":
			p = 1.05
		"super":
			p = 1.6
		"finisher":
			p = 2.2
	if tier == "regular" or tier == "style":
		p = maxf(p, 1.0)
	elif tier == "super":
		p = maxf(p, 1.6)
	elif tier == "finisher":
		p = maxf(p, 2.2)
	elif tier == "throw":
		p = maxf(p, 1.1)
	if bool(e.get("kd", false)):
		p += 0.25
	if bool(e.get("counter", false)):
		p += 0.25
	if bool(e.get("rehit", false)):
		p += 0.1
	p *= clampf(0.8 + float(e.get("dmg", 60)) / 420.0, 0.8, 1.45)
	return p

func _escalation(e: Dictionary, victim: Fighter) -> float:
	var hits := float(e.get("combo", 1))
	var hp_ratio := clampf(float(victim.hp) / maxf(float(victim.def.max_hp), 1.0), 0.0, 1.0)
	return 1.0 + 0.11 * minf(hits - 1.0, 12.0) + (1.0 - hp_ratio) * 0.5

## Where on the body the hit lands: low kicks near the legs, uppercuts at the head, jump-ins up high.
func _impact_point(e: Dictionary, victim: Fighter) -> Vector2:
	var x := float(e.get("x", victim.px()))
	var y := float(e.get("y", victim.py() + 120.0))
	var slot := String(e.get("slot", ""))
	var clip := String(e.get("clip", "")).to_lower()
	var top := maxf(victim.def.idle_top, 160.0)
	var rel := y - victim.py()
	if slot.begins_with("2") and slot.ends_with("K"):
		rel = top * 0.18
	elif slot.begins_with("2"):
		rel = top * 0.42
	elif clip.find("uppercut") >= 0 or clip.find("rising") >= 0:
		rel = top * 0.86
	elif slot.begins_with("j"):
		rel = top * 0.66
	elif slot.ends_with("H"):
		rel = top * 0.72
	rel += rng.randf_range(-top * 0.08, top * 0.08)
	return Vector2(x + rng.randf_range(-14.0, 14.0), -(victim.py() + clampf(rel, 14.0, top)))

func on_hit(e: Dictionary) -> void:
	ensure_loaded()
	if level <= 0 or sim == null:
		return
	var idx := int(e.get("idx", 0))
	if idx < 0 or idx > 1:
		return
	var victim: Fighter = sim.fighters[idx]
	var power := _power(e, victim)
	var esc := _escalation(e, victim)
	var pt := _impact_point(e, victim)
	var dirn := int(e.get("dir", 1))
	if dirn == 0:
		dirn = 1
	# Spray goes the way the attack pushes: sideways for punches, upward for launchers,
	# downward for slams. ky/kx are the victim's knock velocity right after the hit.
	var ky := float(e.get("ky", 0.0))
	var u := clampf(ky / 2000.0, -1.0, 1.0)
	var dv := Vector2(float(dirn) * (1.0 - 0.55 * maxf(u, 0.0)), -u * 0.95 - 0.12)
	if bool(e.get("kd", false)) and u < 0.15:
		dv.y -= 0.18
	dv = dv.normalized()
	var m := _mult()
	var n := int(clampf((8.0 + 30.0 * power) * esc * m, 4.0, 96.0))
	for i in range(n):
		var a := dv.angle() + rng.randfn(0.0, 0.34 + 0.1 * power)
		var sp := rng.randf_range(260.0, 900.0) * (0.65 + 0.55 * power) * rng.randf_range(0.8, 1.45)
		var r := rng.randf_range(1.7, 3.9) * (0.85 + 0.3 * power)
		if power > 0.8 and rng.randf() < 0.14:
			r *= 2.1
		spawn_drop(pt, Vector2.from_angle(a) * minf(sp, 2300.0), r, "spray", 3.0)
	# back-spatter toward the attacker: thinner, slower, falls near the feet
	for i in range(int(float(n) * 0.28)):
		var ab := Vector2(-float(dirn) * 0.85, -0.45).angle() + rng.randfn(0.0, 0.5)
		spawn_drop(pt, Vector2.from_angle(ab) * rng.randf_range(160.0, 560.0) * (0.7 + 0.4 * power),
			rng.randf_range(1.1, 2.4), "spray", 3.0)
	# fine mist: fast tiny drops that fade in the air
	for i in range(int((6.0 + 14.0 * power) * m)):
		var am := dv.angle() + rng.randfn(0.0, 0.7)
		spawn_drop(pt, Vector2.from_angle(am) * rng.randf_range(600.0, 1500.0), rng.randf_range(0.8, 1.4),
			"mist", rng.randf_range(0.16, 0.34))
	# a soft puff right at the wound
	var puff := {"p": pt, "v": dv * 55.0, "age": 0.0, "life": 0.26 + 0.12 * power, "r0": 12.0 + 20.0 * power,
		"r1": 36.0 + 62.0 * power, "o": [Vector2(rng.randf_range(-10, 10), rng.randf_range(-10, 10)),
		Vector2(rng.randf_range(-14, 14), rng.randf_range(-12, 12))]}
	clouds.append(puff)
	# the wound stays: it keeps dripping, and more so the longer the beating goes on
	# Anchored as fractions of the body box, so the wound goes wherever the body goes (standing,
	# flying, lying on the floor) instead of hanging at a fixed height in the air.
	var box: Rect2 = victim.hurt_rect()
	var bw := maxf(box.size.x, 20.0)
	var bh := maxf(box.size.y, 20.0)
	var wu := clampf((pt.x - victim.px()) * float(victim.facing) / (bw * 0.5), -1.0, 1.0)
	var wv := clampf((-pt.y - box.position.y) / bh, 0.08, 0.95)
	var list: Array = wounds[idx]
	list.append({"u": wu, "v": wv, "i": minf(1.4, 0.35 + 0.45 * power * minf(esc, 2.0)), "age": 0.0})
	while list.size() > 5:
		list.pop_front()
	bleed[idx] = minf(3.0, float(bleed[idx]) + 0.12 + 0.28 * power * esc)

func on_ko(e: Dictionary) -> void:
	if level <= 0 or sim == null:
		return
	var idx := int(e.get("idx", 0))
	if idx < 0 or idx > 1:
		return
	var victim: Fighter = sim.fighters[idx]
	var attacker: Fighter = sim.fighters[1 - idx]
	var pt := Vector2(float(e.get("x", victim.px())), -(victim.py() + victim.def.idle_top * 0.6))
	var dirn := attacker.facing
	var m := _mult()
	for i in range(int(70.0 * m)):
		var a := Vector2(float(dirn) * 0.9, -0.5).angle() + rng.randfn(0.0, 0.55)
		spawn_drop(pt, Vector2.from_angle(a) * rng.randf_range(300.0, 1500.0), rng.randf_range(1.6, 4.4), "spray", 3.5)
	bleed[idx] = 3.0

## A bleeding fighter that slams into the floor splashes.
func on_land(e: Dictionary) -> void:
	if level <= 0 or sim == null or not bool(e.get("hard", false)):
		return
	var idx := int(e.get("idx", -1))
	if idx < 0 or idx > 1:
		return
	var b := float(bleed[idx])
	if b < 0.25:
		return
	var x := float(e.get("x", 0.0))
	var m := _mult()
	for i in range(int((8.0 + 14.0 * minf(b, 2.0)) * m)):
		var a := -rng.randf_range(0.15, PI - 0.15)
		var sp := rng.randf_range(250.0, 800.0)
		spawn_drop(Vector2(x + rng.randf_range(-50, 50), FLOOR_Y - 3.0),
			Vector2(cos(a) * sp * 0.9, sin(a) * sp), rng.randf_range(1.3, 3.0), "spray", 2.0)
	add_stain(Vector2(x, FLOOR_Y + rng.randf_range(-4, 8)), 7.0 + 3.0 * minf(b, 2.0), Vector2.ZERO)

# ---------------------------------------------------------------------------------------------
# particles
# ---------------------------------------------------------------------------------------------
func spawn_drop(p: Vector2, v: Vector2, r: float, kind: String, life: float) -> void:
	if drops.size() >= MAX_DROPS:
		drops.pop_front()
	var shade := rng.randf()
	var col := Color(0.5 + 0.3 * shade, 0.012 + 0.02 * shade, 0.03 + 0.02 * shade, 1.0)
	drops.append({"p": p, "v": v, "r": r, "age": 0.0, "life": life, "kind": kind, "col": col,
		"fy": FLOOR_Y + rng.randf_range(-8.0, 20.0)})

func add_stain(pos: Vector2, r: float, vel: Vector2) -> void:
	var cap := MAX_STAINS_FULL if level >= 2 else MAX_STAINS_LOW
	while floor_layer.stains.size() >= cap:
		floor_layer.stains.pop_front()
	var ex := clampf(absf(vel.x) / 600.0, 0.0, 2.2)
	var rx := r * (1.8 + ex + rng.randf() * 0.6)
	var ry := rx * rng.randf_range(0.26, 0.4)
	var dots: Array = []
	if r > 1.8:
		var sgn := 1.0 if vel.x >= 0.0 else -1.0
		for i in range(rng.randi_range(0, 3)):
			dots.append([sgn * rx * rng.randf_range(1.0, 2.3) + rng.randf_range(-4.0, 4.0),
				rng.randf_range(-ry, ry) * 0.8, rng.randf_range(0.8, 1.9)])
	floor_layer.stains.append({"p": pos, "rx": rx, "ry": ry, "dots": dots, "t0": floor_layer.clock,
		"col": Color(rng.randf_range(0.5, 0.72), rng.randf_range(0.0, 0.03), rng.randf_range(0.02, 0.05))})

func _process(delta: float) -> void:
	if sim == null:
		return
	var dt := minf(delta, 0.05)
	if level <= 0:
		if not drops.is_empty() or not clouds.is_empty():
			drops.clear()
			clouds.clear()
			queue_redraw()
		return
	_frame += 1
	floor_layer.clock += dt
	_track(dt)
	_update_wounds(dt)
	_update_pools(dt)
	_update_drops(dt)
	_update_clouds(dt)
	queue_redraw()
	if _frame % 2 == 0:
		floor_layer.queue_redraw()

func _track(dt: float) -> void:
	for i in range(2):
		var f: Fighter = sim.fighters[i]
		var pos := Vector2(f.px(), -f.py())
		if dt > 0.0:
			var v: Vector2 = (pos - Vector2(last_pos[i])) / dt
			if v.length() > 2500.0:
				v = Vector2.ZERO
			fvel[i] = Vector2(fvel[i]).lerp(v, 0.4)
		last_pos[i] = pos
		bleed[i] = maxf(0.0, float(bleed[i]) - 0.05 * dt)

## Where a wound is right now: a point on the fighter's current body box. A little wander makes
## the drips come from different spots of the wound instead of one fixed pixel.
func wound_pos(f: Fighter, w: Dictionary, wander: float = 0.0) -> Vector2:
	var box: Rect2 = f.hurt_rect()
	var bw := maxf(box.size.x, 20.0)
	var bh := maxf(box.size.y, 20.0)
	var u := clampf(float(w["u"]) + rng.randf_range(-wander, wander), -1.0, 1.0)
	var v := clampf(float(w["v"]) + rng.randf_range(-wander, wander), 0.03, 0.97)
	return Vector2(f.px() + u * float(f.facing) * bw * 0.5 * 0.8, -(box.position.y + v * bh))

func _update_wounds(dt: float) -> void:
	var m := _mult()
	for i in range(2):
		var f: Fighter = sim.fighters[i]
		var list: Array = wounds[i]
		var keep: Array = []
		var b := minf(float(bleed[i]), 2.0)
		for w in list:
			w["age"] = float(w["age"]) + dt
			w["i"] = float(w["i"]) - dt * (0.07 if f.hitstun > 0 else 0.1)
			if float(w["i"]) <= 0.04:
				continue
			keep.append(w)
			var rate := (1.6 + 8.0 * float(w["i"])) * (0.55 + 0.45 * b) * m
			if rng.randf() < rate * dt:
				var vel: Vector2 = Vector2(fvel[i]) * 0.5 + Vector2(rng.randf_range(-25.0, 25.0), rng.randf_range(-10.0, 50.0))
				spawn_drop(wound_pos(f, w, 0.1) + Vector2(rng.randf_range(-4, 4), 2.0), vel, rng.randf_range(1.9, 3.5), "drip", 3.0)
		wounds[i] = keep

## A fighter who is down and bleeding leaves a growing pool.
func _update_pools(dt: float) -> void:
	for i in range(2):
		var f: Fighter = sim.fighters[i]
		var down := f.state == Fighter.S_DOWN or f.state == Fighter.S_KO
		if down and (float(bleed[i]) > 0.5 or f.is_ko):
			pool_clock[i] = float(pool_clock[i]) + dt
			if float(pool_clock[i]) > 0.09:
				pool_clock[i] = 0.0
				var cap := 120.0 if f.is_ko else 58.0
				pool_r[i] = minf(float(pool_r[i]) + (5.0 if f.is_ko else 2.4), cap)
				var pr := float(pool_r[i])
				add_stain(Vector2(f.px() + rng.randf_range(-pr, pr), FLOOR_Y + rng.randf_range(-6, 12)),
					rng.randf_range(6.0, 11.0) * (1.0 + pr / 90.0), Vector2.ZERO)
		elif not down:
			pool_r[i] = 0.0

func _update_drops(dt: float) -> void:
	var keep: Array = []
	var landed: Array = []
	for d in drops:
		var age := float(d["age"]) + dt
		d["age"] = age
		var v: Vector2 = d["v"]
		var kind := String(d["kind"])
		if kind == "mist":
			v *= maxf(0.0, 1.0 - 5.0 * dt)
			v.y += GRAVITY * 0.2 * dt
		else:
			v *= maxf(0.0, 1.0 - 0.3 * dt)
			v.y += GRAVITY * dt
		var p: Vector2 = Vector2(d["p"]) + v * dt
		d["v"] = v
		d["p"] = p
		if kind != "mist" and v.y > 0.0 and p.y >= float(d["fy"]):
			landed.append(d)
			continue
		if age < float(d["life"]) and p.y < 600.0 and absf(p.x) < 4000.0:
			keep.append(d)
	drops = keep
	for d in landed:
		_land(d)

func _land(d: Dictionary) -> void:
	var p: Vector2 = d["p"]
	var v: Vector2 = d["v"]
	var r := float(d["r"])
	var fy := float(d["fy"])
	add_stain(Vector2(p.x, fy), r, v)
	var sp := v.length()
	if sp > 650.0 and r > 2.0 and drops.size() < MAX_DROPS - 4:
		for i in range(rng.randi_range(1, 3)):
			spawn_drop(Vector2(p.x, fy - 1.0),
				Vector2(v.x * rng.randf_range(0.1, 0.35) + rng.randf_range(-130.0, 130.0), -sp * rng.randf_range(0.12, 0.3)),
				r * 0.45, "spray", 0.7)

func _update_clouds(dt: float) -> void:
	var keep: Array = []
	for c in clouds:
		c["age"] = float(c["age"]) + dt
		c["p"] = Vector2(c["p"]) + Vector2(c["v"]) * dt
		c["v"] = Vector2(c["v"]) * maxf(0.0, 1.0 - 6.0 * dt)
		if float(c["age"]) < float(c["life"]):
			keep.append(c)
	clouds = keep

# ---------------------------------------------------------------------------------------------
# drawing
# ---------------------------------------------------------------------------------------------
func _draw() -> void:
	if level <= 0 or sim == null:
		return
	for c in clouds:
		var t := float(c["age"]) / float(c["life"])
		var a := pow(1.0 - t, 1.6)
		var r := lerpf(float(c["r0"]), float(c["r1"]), sqrt(t))
		var pos: Vector2 = c["p"]
		draw_circle(pos, r, Color(0.42, 0.015, 0.025, 0.3 * a))
		for o in c["o"]:
			draw_circle(pos + Vector2(o) * (1.0 + t * 2.0), r * 0.62, Color(0.55, 0.02, 0.03, 0.32 * a))
	for d in drops:
		var kind := String(d["kind"])
		var p: Vector2 = d["p"]
		var v: Vector2 = d["v"]
		var r := float(d["r"])
		var c: Color = d["col"]
		var a := 1.0
		if kind == "mist":
			a = clampf(1.0 - float(d["age"]) / float(d["life"]), 0.0, 1.0) * 0.8
		var sp := v.length()
		var tail_len := minf(sp * (0.03 if kind == "drip" else 0.016), 14.0 if kind == "drip" else 56.0)
		if tail_len > r * 1.4 and sp > 1.0:
			var dirv := v / sp
			var tail := p - dirv * tail_len
			draw_line(tail, p - dirv * tail_len * 0.4, Color(c.r, c.g, c.b, a * 0.7), maxf(r * 0.7, 1.0))
			draw_line(p - dirv * tail_len * 0.55, p, Color(c.r, c.g, c.b, a), maxf(r * 1.5, 1.2))
		draw_circle(p, r, Color(c.r, c.g, c.b, a))
		if r > 2.6 and kind != "mist":
			draw_circle(p + Vector2(-r * 0.3, -r * 0.3), r * 0.28, Color(1.0, 0.55, 0.5, 0.55 * a))
