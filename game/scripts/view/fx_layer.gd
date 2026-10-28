class_name FxLayer
extends Node2D
## Additive 2D effects drawn with primitives: hit sparks, rings, dust, speed lines, text popups.
## World space (+y down).  Everything is cosmetic and never feeds back into the sim.

var parts: Array = []
var rng := RandomNumberGenerator.new()

func _ready() -> void:
	rng.randomize()
	var m := CanvasItemMaterial.new()
	m.blend_mode = CanvasItemMaterial.BLEND_MODE_ADD
	material = m
	z_index = 40

func _add_fx(d: Dictionary) -> void:
	var a := Gfx.fx_amount()
	if a <= 0.001:
		return
	if a < 0.99 and rng.randf() > a:
		return
	parts.append(d)

func spark(p: Vector2, big: bool, col: Color, dirn: int = 1) -> void:
	_add_fx({"t": "spark", "p": p, "age": 0.0, "life": 0.22 if not big else 0.34, "col": col, "size": 150.0 if big else 80.0,
		"rot": rng.randf() * TAU, "n": 10 if big else 7})
	_add_fx({"t": "ring", "p": p, "age": 0.0, "life": 0.26, "col": col, "size": 170.0 if big else 90.0})
	var n := 12 if big else 6
	for i in range(n):
		var a := rng.randf_range(-PI * 0.9, PI * 0.9) + (0.0 if dirn > 0 else PI)
		var sp := rng.randf_range(300.0, 900.0 if big else 600.0)
		_add_fx({"t": "chip", "p": p, "v": Vector2(cos(a), sin(a)) * sp, "age": 0.0, "life": rng.randf_range(0.18, 0.4),
			"col": col, "size": rng.randf_range(4.0, 9.0)})

func block_spark(p: Vector2, big: bool) -> void:
	var c := Color(0.35, 0.85, 1.6)
	_add_fx({"t": "shield", "p": p, "age": 0.0, "life": 0.38, "col": c, "size": 108.0 if big else 78.0})
	_add_fx({"t": "ring", "p": p, "age": 0.0, "life": 0.22, "col": Color(0.55, 0.95, 1.8), "size": 90.0 if big else 64.0})
	for i in range(6):
		var a := rng.randf_range(-PI, PI)
		_add_fx({"t": "chip", "p": p, "v": Vector2(cos(a), sin(a)) * rng.randf_range(160.0, 420.0), "age": 0.0,
			"life": 0.22, "col": c, "size": 4.0})

func parry_burst(p: Vector2, perfect: bool) -> void:
	var c := Color(3.0, 2.4, 0.6)
	_add_fx({"t": "ring", "p": p, "age": 0.0, "life": 0.4, "col": c, "size": 260.0 if perfect else 170.0})
	_add_fx({"t": "spark", "p": p, "age": 0.0, "life": 0.3, "col": c, "size": 220.0, "rot": 0.0, "n": 4})
	if perfect:
		_add_fx({"t": "ring", "p": p, "age": 0.0, "life": 0.55, "col": Color(3.0, 3.0, 3.0), "size": 380.0})

func dust(p: Vector2, n: int = 8, hard: bool = false) -> void:
	for i in range(n):
		var dx := rng.randf_range(-1.0, 1.0)
		_add_fx({"t": "dust", "p": p + Vector2(dx * 30.0, 0.0), "v": Vector2(dx * (260.0 if hard else 150.0), rng.randf_range(-120.0, -30.0)),
			"age": 0.0, "life": rng.randf_range(0.3, 0.6), "size": rng.randf_range(14.0, 30.0 if hard else 22.0),
			"col": Color(0.9, 0.85, 0.8)})

func column(p: Vector2, col: Color, height: float = 420.0) -> void:
	_add_fx({"t": "column", "p": p, "age": 0.0, "life": 0.36, "col": col, "size": height})

func burst_ring(p: Vector2, col: Color, size: float) -> void:
	_add_fx({"t": "ring", "p": p, "age": 0.0, "life": 0.5, "col": col, "size": size})

func bubble(p: Vector2, col: Color) -> void:
	_add_fx({"t": "shield", "p": p, "age": 0.0, "life": 0.2, "col": col, "size": 210.0})
	_add_fx({"t": "ring", "p": p, "age": 0.0, "life": 0.26, "col": col, "size": 230.0})

## Chase balls from the first pass: a hot core on the body and wind streaks behind.
## A short gust sits in front of the flight.
func flight_aura(p: Vector2, dir: Vector2, col: Color, fit: float = 1.0) -> void:
	var travel := dir
	if travel.length() < 0.2:
		travel = Vector2(1.0, 0.0)
	travel = travel.normalized()
	var back := -travel
	var side := Vector2(-back.y, back.x)
	var k := clampf(fit, 0.55, 2.4)
	_add_fx({"t": "glow", "p": p, "age": 0.0, "life": 0.1, "col": col, "size": 96.0 * k, "op": 0.62})
	_add_fx({"t": "glow", "p": p, "age": 0.0, "life": 0.08, "col": Color(3.0, 3.0, 3.0), "size": 42.0 * k, "op": 0.42})
	for i in range(6):
		var origin := p + side * rng.randf_range(-38.0, 38.0) * k + back * rng.randf_range(8.0, 36.0) * k
		_add_fx({
			"t": "streak", "p": origin, "age": 0.0,
			"life": rng.randf_range(0.14, 0.24),
			"col": col if i % 2 == 0 else Color(3.0, 3.0, 3.0),
			"dir": back, "len": rng.randf_range(120.0, 280.0) * k,
			"w": rng.randf_range(3.0, 8.0) * k,
			"v": back * rng.randf_range(820.0, 1700.0) + side * rng.randf_range(-80.0, 80.0),
		})
	for i in range(3):
		_add_fx({
			"t": "chip", "p": p + side * rng.randf_range(-24.0, 24.0) * k,
			"v": back * rng.randf_range(500.0, 1100.0),
			"age": 0.0, "life": rng.randf_range(0.16, 0.28),
			"col": col, "size": rng.randf_range(7.0, 14.0) * k, "float": true,
		})
	var nose := p + travel * 54.0 * k
	for i in range(3):
		var puff := nose + side * rng.randf_range(-16.0, 16.0) * k
		_add_fx({
			"t": "streak", "p": puff, "age": 0.0,
			"life": rng.randf_range(0.1, 0.16),
			"col": col, "dir": travel,
			"len": rng.randf_range(40.0, 78.0) * k,
			"w": rng.randf_range(1.6, 3.0) * k,
			"v": travel * rng.randf_range(320.0, 560.0),
		})

## Horizontal shock from two flights hitting. Flat ring, then it tears left and right.
func sonic_boom(p: Vector2) -> void:
	var ice := Color(1.45, 2.0, 2.55)
	var hot := Color(2.35, 2.45, 2.6)
	_add_fx({"t": "boom", "p": p, "age": 0.0, "life": 0.16, "col": hot, "size": 36.0})
	_add_fx({"t": "boom", "p": p, "age": 0.0, "life": 0.42, "col": ice, "size": 88.0})
	for i in range(8):
		var side := -1.0 if i < 4 else 1.0
		var yoff := rng.randf_range(-22.0, 22.0)
		_add_fx({
			"t": "streak", "p": p + Vector2(side * 24.0, yoff), "age": 0.0,
			"life": rng.randf_range(0.16, 0.26),
			"col": ice if i % 2 == 0 else hot, "dir": Vector2(side, 0.0),
			"len": rng.randf_range(180.0, 420.0),
			"w": rng.randf_range(2.4, 5.5),
			"v": Vector2(side * rng.randf_range(1100.0, 1900.0), 0.0),
		})

func speed_lines(center: Vector2, col: Color, life: float = 0.5) -> void:
	for i in range(34):
		var a := rng.randf() * TAU
		_add_fx({"t": "line", "p": center, "age": 0.0, "life": life * rng.randf_range(0.6, 1.0), "col": col,
			"ang": a, "r0": rng.randf_range(260.0, 520.0), "r1": rng.randf_range(900.0, 1700.0), "w": rng.randf_range(3.0, 9.0)})

## Buff presence: a soft ellipse on the floor under a powered-up fighter.
func buff_ring(p: Vector2, col: Color, ending: bool = false) -> void:
	_add_fx({"t": "gring", "p": p, "age": 0.0, "life": 0.6, "col": col, "size": 90.0 if ending else 120.0, "op": 0.45 if ending else 1.0})

## Buff wore off: a shrinking floor ring and a pale puff off the body.
func buff_fade(p: Vector2, col: Color) -> void:
	_add_fx({"t": "gring_in", "p": p, "age": 0.0, "life": 0.45, "col": col, "size": 170.0})
	for i in range(10):
		var dx := rng.randf_range(-1.0, 1.0)
		_add_fx({"t": "dust", "p": p + Vector2(dx * 50.0, -rng.randf_range(40.0, 240.0)), "v": Vector2(dx * 90.0, rng.randf_range(-90.0, -20.0)),
			"age": 0.0, "life": rng.randf_range(0.4, 0.7), "size": rng.randf_range(14.0, 26.0), "col": col * 0.7})

func _ellipse(pos: Vector2, rx: float, ry: float, col: Color, w: float) -> void:
	var pts := PackedVector2Array()
	for i in range(33):
		var ang := TAU * float(i) / 32.0
		pts.append(pos + Vector2(cos(ang) * rx, sin(ang) * ry))
	draw_polyline(pts, col, w)

func aura(p: Vector2, col: Color) -> void:
	for i in range(3):
		_add_fx({"t": "chip", "p": p + Vector2(rng.randf_range(-40, 40), -rng.randf_range(0, 40)),
			"v": Vector2(rng.randf_range(-40, 40), rng.randf_range(-320, -120)), "age": 0.0, "life": 0.5,
			"col": col, "size": rng.randf_range(5.0, 11.0)})

## Power-up aura: rising embers, a ground ring and a glow pillar that grows with the charge level.
func charge_fx(p: Vector2, col: Color, level: int) -> void:
	for i in range(4 + level * 2):
		_add_fx({"t": "chip", "p": p + Vector2(rng.randf_range(-70, 70), -rng.randf_range(0, 30)),
			"v": Vector2(rng.randf_range(-30, 30), rng.randf_range(-520, -220)), "age": 0.0,
			"life": rng.randf_range(0.5, 0.9), "col": col, "size": rng.randf_range(5.0, 12.0)})
	_add_fx({"t": "ring", "p": p + Vector2(0, -6), "age": 0.0, "life": 0.45, "col": col, "size": 150.0 + level * 40.0})
	_add_fx({"t": "column", "p": p, "age": 0.0, "life": 0.3, "col": col * 0.8, "size": 260.0 + level * 90.0})

func bar_flash(p: Vector2, col: Color, level: int) -> void:
	_add_fx({"t": "ring", "p": p + Vector2(0, -140), "age": 0.0, "life": 0.6, "col": col, "size": 380.0})
	_add_fx({"t": "ring", "p": p + Vector2(0, -140), "age": 0.0, "life": 0.8, "col": Color(3, 3, 3), "size": 520.0})
	_add_fx({"t": "spark", "p": p + Vector2(0, -140), "age": 0.0, "life": 0.4, "col": col, "size": 260.0, "rot": 0.3, "n": 12})
	for i in range(18):
		var a := rng.randf_range(-PI, 0.0)
		_add_fx({"t": "chip", "p": p + Vector2(0, -20), "v": Vector2(cos(a), sin(a)) * rng.randf_range(300.0, 900.0),
			"age": 0.0, "life": rng.randf_range(0.4, 0.8), "col": col, "size": rng.randf_range(5.0, 11.0)})

func run_dust(p: Vector2, dirn: int) -> void:
	for i in range(3):
		_add_fx({"t": "dust", "p": p + Vector2(-dirn * rng.randf_range(10, 40), 0.0),
			"v": Vector2(-dirn * rng.randf_range(80.0, 220.0), rng.randf_range(-90.0, -20.0)), "age": 0.0,
			"life": rng.randf_range(0.25, 0.5), "size": rng.randf_range(12.0, 24.0), "col": Color(0.9, 0.85, 0.8)})

## Held heavy, drawn as that fighter's charge shape. `level` is 0..1 of the hold.
func charge_hold(p: Vector2, col: Color, level: float, shape: String) -> void:
	var lv := clampf(level, 0.0, 1.0)
	_add_fx({
		"t": "cfx", "p": p + Vector2(0, -90), "age": 0.0, "life": 0.26,
		"col": col, "size": lerpf(36.0, 150.0, lv), "shape": shape,
		"hold": true, "lv": lv, "reach": lerpf(40.0, 220.0, lv),
	})

## Release. `level` is how far the spark is allowed to travel.
func charge_burst(p: Vector2, col: Color, aim: int, facing: int, level: float, shape: String) -> void:
	var lv := clampf(level, 0.0, 1.0)
	var dir := Vector2(float(facing), 0.0)
	if aim < 0:
		dir = Vector2(-1, -0.12)
	elif aim > 0 and aim != 2:
		dir = Vector2(1, -0.12)
	elif aim == 2:
		dir = Vector2(float(facing) * 0.12, -1.0)
	var reach := lerpf(90.0, 680.0, lv)
	_add_fx({
		"t": "cfx", "p": p + Vector2(0, -110), "age": 0.0, "life": lerpf(0.18, 0.42, lv),
		"col": col, "size": lerpf(48.0, 160.0, lv), "shape": shape,
		"hold": false, "lv": lv, "reach": reach, "ang": dir.angle(), "dir": facing,
	})

## Held heavy: sparks pull into the body and a ring tightens as the charge fills.
func cock_aura(p: Vector2, col: Color, level: float) -> void:
	var lv := clampf(level, 0.0, 1.0)
	var hot := Color(col.r, col.g, col.b).lerp(Color(3.0, 2.6, 1.2), lv)
	_add_fx({"t": "ring", "p": p + Vector2(0, -8), "age": 0.0, "life": 0.28,
		"col": hot, "size": lerpf(210.0, 78.0, lv)})
	if lv > 0.72:
		_add_fx({"t": "ring", "p": p + Vector2(0, -90), "age": 0.0, "life": 0.22,
			"col": Color(3, 3, 3), "size": 120.0 + lv * 40.0})
	_add_fx({"t": "column", "p": p, "age": 0.0, "life": 0.22, "col": hot * 0.85,
		"size": 180.0 + lv * 280.0})
	var n := 4 + int(lv * 8.0)
	for i in range(n):
		var side := -1.0 if i % 2 == 0 else 1.0
		_add_fx({"t": "chip", "p": p + Vector2(side * rng.randf_range(80.0, 180.0), -rng.randf_range(20.0, 200.0)),
			"v": Vector2(-side * rng.randf_range(180.0, 420.0), rng.randf_range(-40.0, 80.0)),
			"age": 0.0, "life": 0.28, "col": hot, "size": rng.randf_range(4.0, 8.0 + lv * 4.0)})

## Full heavy release. aim: -1 left, 1 right, 2 up, 0 straight.
func charge_release(p: Vector2, col: Color, aim: int, facing: int) -> void:
	var hot := Color(3.0, 2.5, 1.15)
	var dir := Vector2(float(facing), 0.0)
	if aim < 0:
		dir = Vector2(-1, -0.15)
	elif aim > 0 and aim != 2:
		dir = Vector2(1, -0.15)
	elif aim == 2:
		dir = Vector2(float(facing) * 0.15, -1.0)
	burst_ring(p + Vector2(0, -120), hot, 420.0)
	burst_ring(p + Vector2(0, -80), col, 260.0)
	column(p, hot, 560.0 if aim == 2 else 420.0)
	for i in range(22):
		var spread := rng.randf_range(-0.45, 0.45)
		var d := Vector2(dir.x + spread * dir.y, dir.y + spread * -dir.x).normalized()
		_add_fx({"t": "chip", "p": p + Vector2(0, -110), "v": d * rng.randf_range(500.0, 1200.0),
			"age": 0.0, "life": rng.randf_range(0.25, 0.48), "col": hot if i % 2 == 0 else col, "size": rng.randf_range(5.0, 11.0)})
	for i in range(16):
		var ang := dir.angle() + rng.randf_range(-0.35, 0.35)
		_add_fx({"t": "line", "p": p + Vector2(0, -100), "age": 0.0, "life": 0.34,
			"col": hot, "ang": ang, "r0": 20.0, "r1": rng.randf_range(280.0, 640.0), "w": rng.randf_range(3.0, 8.0)})

func guard_shatter(p: Vector2, col: Color, aim: int) -> void:
	var ice := Color(0.55, 0.9, 1.8)
	var hot := Color(3.0, 2.2, 0.7)
	_add_fx({"t": "shield", "p": p, "age": 0.0, "life": 0.22, "col": ice, "size": 150.0})
	burst_ring(p, hot, 340.0)
	burst_ring(p, ice, 200.0)
	var dir := Vector2(0, -1) if aim == 2 else Vector2(-1 if aim < 0 else 1, -0.25)
	if aim == 0:
		dir = Vector2(1, -0.2)
	for i in range(18):
		var a := dir.angle() + rng.randf_range(-1.1, 1.1)
		_add_fx({"t": "chip", "p": p, "v": Vector2(cos(a), sin(a)) * rng.randf_range(280.0, 900.0),
			"age": 0.0, "life": rng.randf_range(0.22, 0.46), "col": ice if i % 3 == 0 else hot,
			"size": rng.randf_range(5.0, 12.0)})
	_add_fx({"t": "spark", "p": p, "age": 0.0, "life": 0.36, "col": hot, "size": 240.0, "rot": dir.angle(), "n": 8})

func style_cut(p: Vector2, col: Color, step: int, facing: int) -> void:
	var hot := col.lerp(Color(3, 3, 3), 0.35)
	var slash := p + Vector2(float(facing) * (50.0 + float(step) * 18.0), -130.0)
	burst_ring(slash, hot, 180.0 + float(step) * 40.0)
	_add_fx({"t": "spark", "p": slash, "age": 0.0, "life": 0.28, "col": hot,
		"size": 140.0 + float(step) * 24.0, "rot": -0.7 * float(facing), "n": 6 + step})
	for i in range(10 + step * 3):
		var ang := (-0.8 if facing > 0 else PI + 0.8) + rng.randf_range(-0.5, 0.5)
		_add_fx({"t": "line", "p": slash, "age": 0.0, "life": 0.26,
			"col": hot, "ang": ang, "r0": 10.0, "r1": rng.randf_range(160.0, 420.0 + float(step) * 40.0),
			"w": rng.randf_range(2.0, 6.0)})
	speed_lines(slash, hot, 0.32 + float(step) * 0.05)

func chain_pop(p: Vector2, col: Color, depth: int) -> void:
	_add_fx({"t": "ring", "p": p, "age": 0.0, "life": 0.22, "col": col, "size": 70.0 + depth * 18.0})

func house_corridor(p: Vector2, dirn: int = 1) -> void:
	var violet := Color(1.55, 0.42, 2.35)
	var silver := Color(1.8, 1.7, 2.4)
	column(p + Vector2(float(dirn) * 36.0, 0.0), violet, 500.0)
	column(p + Vector2(float(dirn) * 150.0, 0.0), silver * 0.85, 440.0)
	column(p + Vector2(float(dirn) * 260.0, 0.0), violet * 0.7, 380.0)
	burst_ring(p + Vector2(float(dirn) * 80.0, -170.0), violet, 300.0)
	burst_ring(p + Vector2(0.0, -140.0), silver, 180.0)
	for i in range(18):
		var a := -PI * 0.85 + TAU * 0.55 * float(i) / 17.0
		if dirn < 0:
			a = PI - a
		var c := violet if i % 2 == 0 else silver
		_add_fx({"t": "chip", "p": p + Vector2(0.0, -120.0),
			"v": Vector2(cos(a), sin(a)) * rng.randf_range(280.0, 760.0),
			"age": 0.0, "life": rng.randf_range(0.28, 0.5), "col": c, "size": rng.randf_range(4.0, 9.0)})

func constellation_burst(p: Vector2, dirn: int = 1) -> void:
	var gold := Color(2.2, 1.7, 0.55)
	var violet := Color(1.45, 0.5, 2.2)
	burst_ring(p + Vector2(0.0, -150.0), violet, 260.0)
	for i in range(12):
		var ang := TAU * float(i) / 12.0
		var star := p + Vector2(cos(ang) * 90.0 * float(dirn), -140.0 + sin(ang) * 70.0)
		_add_fx({"t": "spark", "p": star, "age": 0.0, "life": 0.32, "col": gold if i % 2 == 0 else violet,
			"size": 70.0, "rot": ang, "n": 5})
		_add_fx({"t": "chip", "p": star, "v": Vector2(cos(ang), sin(ang)) * 420.0,
			"age": 0.0, "life": 0.36, "col": gold, "size": 6.0})

func juggle_burst(p: Vector2, depth: int, dirn: int = 1) -> void:
	var n := 10 + mini(depth, 6) * 2
	for i in range(n):
		var hue := fmod(float(i) / float(maxi(n, 1)) + float(depth) * 0.08, 1.0)
		var c := Color.from_hsv(hue, 0.82, 1.85)
		var a := -PI * 0.72 + TAU * 0.62 * float(i) / float(maxi(n - 1, 1))
		if dirn < 0:
			a = PI - a
		_add_fx({"t": "chip", "p": p, "v": Vector2(cos(a), sin(a)) * (380.0 + float(depth) * 40.0),
			"age": 0.0, "life": 0.28 + float(i % 3) * 0.06, "col": c, "size": 5.0 + float(i % 4)})
	for r in range(3):
		var rc := Color.from_hsv(fmod(0.12 + float(r) * 0.28 + float(depth) * 0.1, 1.0), 0.7, 1.7)
		_add_fx({"t": "ring", "p": p, "age": 0.0, "life": 0.2 + float(r) * 0.08, "col": rc,
			"size": 70.0 + float(depth) * 16.0 + float(r) * 28.0})
	_add_fx({"t": "spark", "p": p, "age": 0.0, "life": 0.26, "col": Color.from_hsv(fmod(float(depth) * 0.16, 1.0), 0.55, 1.9),
		"size": 110.0 + float(depth) * 12.0, "rot": rng.randf() * TAU, "n": 8})

func _draw_cfx(pos: Vector2, c: Color, a: float, p: Dictionary) -> void:
	var shape := String(p.get("shape", "bolt"))
	var sz := float(p.get("size", 80.0))
	var reach := float(p.get("reach", sz))
	var ang := float(p.get("ang", 0.0))
	var dir := Vector2(cos(ang), sin(ang))
	var ink := Color(c.r, c.g, c.b, a)
	match shape:
		"meatball":
			draw_circle(pos, sz * (0.45 + 0.2 * a), Color(c.r, c.g * 0.4, c.b * 0.15, a * 0.85))
			for i in range(5):
				var drip := pos + Vector2(sin(float(i) * 1.7) * sz * 0.35, sz * 0.2 + float(i) * 10.0)
				draw_circle(drip, 6.0 + float(i), Color(c.r, c.g * 0.25, 0.05, a * 0.7))
		"tide", "wave":
			for i in range(3):
				draw_arc(pos + Vector2(dir.x * reach * 0.25, float(i) * 16.0), reach * 0.18 + float(i) * 8.0, 0.4, PI - 0.4, 12, ink, 4.0)
		"bolt", "static":
			var zig := pos
			for i in range(6):
				var nxt := pos + dir * (reach * float(i) / 6.0) + Vector2(-dir.y, dir.x) * (18.0 if i % 2 == 0 else -18.0)
				draw_line(zig, nxt, ink, 4.0 * a + 1.0)
				zig = nxt
		"flame":
			draw_colored_polygon(PackedVector2Array([
				pos + dir * reach * 0.7, pos + Vector2(-dir.y, dir.x) * sz * 0.35, pos - dir * sz * 0.2,
			]), ink)
		"note", "bass":
			draw_rect(Rect2(pos + dir * 10.0 - Vector2(6, sz * 0.4), Vector2(10, sz * 0.8)), ink)
			draw_circle(pos + dir * reach * 0.35, 14.0 * a + 6.0, ink)
		"ink", "mist", "void":
			draw_circle(pos, sz * 0.45, Color(c.r, c.g, c.b, a * 0.35))
			draw_circle(pos + dir * reach * 0.3, sz * 0.22, Color(c.r, c.g, c.b, a * 0.55))
		"shard", "slash", "cleaver":
			draw_line(pos, pos + dir * reach, ink, 7.0 * a + 1.0)
			draw_line(pos, pos + dir.rotated(0.35) * reach * 0.6, ink, 3.0)
		"byte", "cube", "gear", "iron":
			var box := sz * 0.35
			for i in range(4):
				draw_rect(Rect2(pos + dir * (float(i) * box * 1.2) - Vector2(box, box) * 0.5, Vector2(box, box)), ink)
		"coin":
			draw_circle(pos + dir * reach * 0.25, sz * 0.4, Color(c.r, c.g, c.b * 0.4, a))
		"petal":
			for i in range(4):
				draw_circle(pos + Vector2(cos(float(i)), sin(float(i))) * sz * 0.3, sz * 0.2, ink)
		"glyph", "mask":
			draw_arc(pos, sz * 0.55, 0, TAU, 6, ink, 4.0)
			draw_line(pos + Vector2(0, -sz), pos + Vector2(0, sz * 0.4), ink, 3.0)
		"drip":
			draw_circle(pos + Vector2(0, -sz * 0.2), sz * 0.35, ink)
			draw_colored_polygon(PackedVector2Array([
				pos + Vector2(-10, 0), pos + Vector2(10, 0), pos + Vector2(0, sz),
			]), ink)
		_:
			draw_line(pos, pos + dir * reach, ink, 5.0)
			draw_circle(pos + dir * reach, 8.0, Color(3, 3, 3, a))

func _process(delta: float) -> void:
	for p in parts:
		p["age"] = float(p["age"]) + delta
		if p.has("v"):
			p["p"] = Vector2(p["p"]) + Vector2(p["v"]) * delta
			if p["t"] == "dust" or p["t"] == "streak" or bool(p.get("float", false)):
				p["v"] = Vector2(p["v"]) * 0.94
			else:
				p["v"] = Vector2(p["v"]) * 0.9 + Vector2(0.0, 500.0 * delta)
	parts = parts.filter(func(q): return float(q["age"]) < float(q["life"]))
	queue_redraw()

func _draw() -> void:
	for p in parts:
		var t := float(p["age"]) / float(p["life"])
		var c: Color = p["col"]
		var pos: Vector2 = p["p"]
		var a := 1.0 - t
		match String(p["t"]):
			"spark":
				var sz := float(p["size"]) * (0.5 + 0.7 * sqrt(t))
				var n := int(p["n"])
				var rot := float(p["rot"])
				for i in range(n):
					var ang := rot + TAU * float(i) / float(n)
					var l := sz * (1.0 if i % 2 == 0 else 0.55)
					var w := 0.14
					var pts := PackedVector2Array([pos + Vector2(cos(ang + w), sin(ang + w)) * l * 0.12,
						pos + Vector2(cos(ang), sin(ang)) * l, pos + Vector2(cos(ang - w), sin(ang - w)) * l * 0.12])
					draw_colored_polygon(pts, Color(c.r * a * 1.4, c.g * a * 1.4, c.b * a * 1.4, a))
				draw_circle(pos, sz * 0.22 * (1.0 - t), Color(3.0, 3.0, 3.0, a))
			"ring":
				var rr := float(p["size"]) * (0.2 + 0.8 * (1.0 - pow(1.0 - t, 3.0)))
				draw_arc(pos, rr, 0.0, TAU, 40, Color(c.r, c.g, c.b, a), 9.0 * a + 1.0)
			"shield":
				var sz2 := float(p["size"]) * (0.72 + 0.38 * t)
				draw_circle(pos, sz2, Color(0.2, 0.55, 1.0, a * 0.28))
				draw_circle(pos, sz2 * 0.55, Color(0.45, 0.85, 1.0, a * 0.18))
				draw_arc(pos, sz2, 0.0, TAU, 40, Color(0.45, 0.9, 1.0, a), 6.5)
				draw_arc(pos, sz2 * 0.7, 0.0, TAU, 32, Color(0.85, 0.97, 1.0, a * 0.75), 2.8)
				draw_circle(pos, sz2 * 0.16, Color(1, 1, 1, a * 0.6))
			"chip":
				var s := float(p["size"]) * (1.0 - t * 0.6)
				draw_rect(Rect2(pos - Vector2(s, s) * 0.5, Vector2(s, s)), Color(c.r, c.g, c.b, a))
			"dust":
				var s2 := float(p["size"]) * (0.6 + t)
				draw_circle(pos, s2, Color(c.r * 0.6, c.g * 0.55, c.b * 0.5, a * 0.28))
			"column":
				var h := float(p["size"])
				var w := 90.0 * (1.0 - t) + 6.0
				var pts2 := PackedVector2Array([pos + Vector2(-w, 0), pos + Vector2(w, 0), pos + Vector2(w * 0.3, -h), pos + Vector2(-w * 0.3, -h)])
				var col_a := Color(c.r, c.g, c.b, a * 0.8)
				var col_b := Color(c.r, c.g, c.b, 0.0)
				draw_polygon(pts2, PackedColorArray([col_a, col_a, col_b, col_b]))
			"gring":
				var gr := float(p["size"]) * (0.6 + 0.6 * t)
				var gop := float(p.get("op", 1.0))
				_ellipse(pos, gr, gr * 0.22, Color(c.r, c.g, c.b, a * 0.6 * gop), 4.0 * a + 1.0)
			"gring_in":
				var gi := float(p["size"]) * (1.0 - 0.75 * t)
				_ellipse(pos, gi, gi * 0.22, Color(c.r, c.g, c.b, a * 0.85), 5.0 * a + 1.0)
			"cfx":
				_draw_cfx(pos, c, a, p)
			"line":
				var ang2 := float(p["ang"])
				var r0 := float(p["r0"]) + t * 400.0
				var r1 := float(p["r1"]) + t * 600.0
				var d := Vector2(cos(ang2), sin(ang2))
				draw_line(pos + d * r0, pos + d * r1, Color(c.r, c.g, c.b, a * 0.8), float(p["w"]) * a + 1.0)
			"boom":
				var rx := float(p["size"]) * (0.35 + t * 8.5)
				var ry := maxf(float(p["size"]) * 0.34 * (1.0 - t * 0.72), 5.0)
				var ring := PackedVector2Array()
				for i in range(32):
					var ang := TAU * float(i) / 32.0
					ring.append(pos + Vector2(cos(ang) * rx, sin(ang) * ry))
				ring.append(ring[0])
				draw_polyline(ring, Color(c.r, c.g, c.b, a * 0.9), 3.2 * a + 1.0)
				draw_line(pos + Vector2(-rx, 0), pos + Vector2(rx, 0), Color(2.5, 2.55, 2.7, a * 0.85), 2.4 * a + 1.0)
			"glow":
				var gs := float(p["size"])
				var op := float(p.get("op", 1.0))
				draw_circle(pos, gs, Color(c.r, c.g, c.b, a * 0.22 * op))
				draw_circle(pos, gs * 0.45, Color(c.r, c.g, c.b, a * 0.4 * op))
			"wake":
				var wd: Vector2 = p["dir"]
				var ws := Vector2(-wd.y, wd.x)
				var wlen := float(p["len"])
				var wide := float(p["w"]) * (0.55 + 0.45 * t)
				var tail := pos + wd * wlen
				var neck := pos + wd * 28.0
				draw_polygon(
					PackedVector2Array([pos, neck + ws * 16.0, tail + ws * wide, tail - ws * wide, neck - ws * 16.0]),
					PackedColorArray([
						Color(c.r, c.g, c.b, a * 0.55),
						Color(c.r, c.g, c.b, a * 0.28),
						Color(c.r, c.g, c.b, 0.0),
						Color(c.r, c.g, c.b, 0.0),
						Color(c.r, c.g, c.b, a * 0.28),
					]))
			"streak":
				var sd: Vector2 = p["dir"]
				var length := float(p["len"]) * (0.65 + 0.35 * (1.0 - t))
				draw_line(pos, pos + sd * length, Color(c.r, c.g, c.b, a * 0.9), float(p["w"]) * a + 1.2)
