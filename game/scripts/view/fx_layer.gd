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

func spark(p: Vector2, big: bool, col: Color, dirn: int = 1) -> void:
	parts.append({"t": "spark", "p": p, "age": 0.0, "life": 0.22 if not big else 0.34, "col": col, "size": 150.0 if big else 80.0,
		"rot": rng.randf() * TAU, "n": 10 if big else 7})
	parts.append({"t": "ring", "p": p, "age": 0.0, "life": 0.26, "col": col, "size": 170.0 if big else 90.0})
	var n := 12 if big else 6
	for i in range(n):
		var a := rng.randf_range(-PI * 0.9, PI * 0.9) + (0.0 if dirn > 0 else PI)
		var sp := rng.randf_range(300.0, 900.0 if big else 600.0)
		parts.append({"t": "chip", "p": p, "v": Vector2(cos(a), sin(a)) * sp, "age": 0.0, "life": rng.randf_range(0.18, 0.4),
			"col": col, "size": rng.randf_range(4.0, 9.0)})

func block_spark(p: Vector2, big: bool) -> void:
	var c := Color(0.6, 1.4, 2.6)
	parts.append({"t": "shield", "p": p, "age": 0.0, "life": 0.28, "col": c, "size": 120.0 if big else 80.0})
	for i in range(7):
		var a := rng.randf_range(-PI, PI)
		parts.append({"t": "chip", "p": p, "v": Vector2(cos(a), sin(a)) * rng.randf_range(200.0, 600.0), "age": 0.0,
			"life": 0.25, "col": c, "size": 5.0})

func parry_burst(p: Vector2, perfect: bool) -> void:
	var c := Color(3.0, 2.4, 0.6)
	parts.append({"t": "ring", "p": p, "age": 0.0, "life": 0.4, "col": c, "size": 260.0 if perfect else 170.0})
	parts.append({"t": "spark", "p": p, "age": 0.0, "life": 0.3, "col": c, "size": 220.0, "rot": 0.0, "n": 4})
	if perfect:
		parts.append({"t": "ring", "p": p, "age": 0.0, "life": 0.55, "col": Color(3.0, 3.0, 3.0), "size": 380.0})

func dust(p: Vector2, n: int = 8, hard: bool = false) -> void:
	for i in range(n):
		var dx := rng.randf_range(-1.0, 1.0)
		parts.append({"t": "dust", "p": p + Vector2(dx * 30.0, 0.0), "v": Vector2(dx * (260.0 if hard else 150.0), rng.randf_range(-120.0, -30.0)),
			"age": 0.0, "life": rng.randf_range(0.3, 0.6), "size": rng.randf_range(14.0, 30.0 if hard else 22.0),
			"col": Color(0.9, 0.85, 0.8)})

func column(p: Vector2, col: Color, height: float = 420.0) -> void:
	parts.append({"t": "column", "p": p, "age": 0.0, "life": 0.36, "col": col, "size": height})

func burst_ring(p: Vector2, col: Color, size: float) -> void:
	parts.append({"t": "ring", "p": p, "age": 0.0, "life": 0.5, "col": col, "size": size})

func speed_lines(center: Vector2, col: Color, life: float = 0.5) -> void:
	for i in range(34):
		var a := rng.randf() * TAU
		parts.append({"t": "line", "p": center, "age": 0.0, "life": life * rng.randf_range(0.6, 1.0), "col": col,
			"ang": a, "r0": rng.randf_range(260.0, 520.0), "r1": rng.randf_range(900.0, 1700.0), "w": rng.randf_range(3.0, 9.0)})

func aura(p: Vector2, col: Color) -> void:
	for i in range(3):
		parts.append({"t": "chip", "p": p + Vector2(rng.randf_range(-40, 40), -rng.randf_range(0, 40)),
			"v": Vector2(rng.randf_range(-40, 40), rng.randf_range(-320, -120)), "age": 0.0, "life": 0.5,
			"col": col, "size": rng.randf_range(5.0, 11.0)})

## Power-up aura: rising embers, a ground ring and a glow pillar that grows with the charge level.
func charge_fx(p: Vector2, col: Color, level: int) -> void:
	for i in range(4 + level * 2):
		parts.append({"t": "chip", "p": p + Vector2(rng.randf_range(-70, 70), -rng.randf_range(0, 30)),
			"v": Vector2(rng.randf_range(-30, 30), rng.randf_range(-520, -220)), "age": 0.0,
			"life": rng.randf_range(0.5, 0.9), "col": col, "size": rng.randf_range(5.0, 12.0)})
	parts.append({"t": "ring", "p": p + Vector2(0, -6), "age": 0.0, "life": 0.45, "col": col, "size": 150.0 + level * 40.0})
	parts.append({"t": "column", "p": p, "age": 0.0, "life": 0.3, "col": col * 0.8, "size": 260.0 + level * 90.0})

func bar_flash(p: Vector2, col: Color, level: int) -> void:
	parts.append({"t": "ring", "p": p + Vector2(0, -140), "age": 0.0, "life": 0.6, "col": col, "size": 380.0})
	parts.append({"t": "ring", "p": p + Vector2(0, -140), "age": 0.0, "life": 0.8, "col": Color(3, 3, 3), "size": 520.0})
	parts.append({"t": "spark", "p": p + Vector2(0, -140), "age": 0.0, "life": 0.4, "col": col, "size": 260.0, "rot": 0.3, "n": 12})
	for i in range(18):
		var a := rng.randf_range(-PI, 0.0)
		parts.append({"t": "chip", "p": p + Vector2(0, -20), "v": Vector2(cos(a), sin(a)) * rng.randf_range(300.0, 900.0),
			"age": 0.0, "life": rng.randf_range(0.4, 0.8), "col": col, "size": rng.randf_range(5.0, 11.0)})

func run_dust(p: Vector2, dirn: int) -> void:
	for i in range(3):
		parts.append({"t": "dust", "p": p + Vector2(-dirn * rng.randf_range(10, 40), 0.0),
			"v": Vector2(-dirn * rng.randf_range(80.0, 220.0), rng.randf_range(-90.0, -20.0)), "age": 0.0,
			"life": rng.randf_range(0.25, 0.5), "size": rng.randf_range(12.0, 24.0), "col": Color(0.9, 0.85, 0.8)})

func chain_pop(p: Vector2, col: Color, depth: int) -> void:
	parts.append({"t": "ring", "p": p, "age": 0.0, "life": 0.22, "col": col, "size": 70.0 + depth * 18.0})

func _process(delta: float) -> void:
	for p in parts:
		p["age"] = float(p["age"]) + delta
		if p.has("v"):
			p["p"] = Vector2(p["p"]) + Vector2(p["v"]) * delta
			if p["t"] == "dust":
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
				var sz2 := float(p["size"]) * (0.6 + 0.4 * t)
				draw_arc(pos, sz2, -1.2, 1.2, 14, Color(c.r, c.g, c.b, a), 10.0 * a + 2.0)
				draw_arc(pos, sz2 * 0.7, -1.0, 1.0, 12, Color(c.r, c.g, c.b, a * 0.6), 5.0)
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
			"line":
				var ang2 := float(p["ang"])
				var r0 := float(p["r0"]) + t * 400.0
				var r1 := float(p["r1"]) + t * 600.0
				var d := Vector2(cos(ang2), sin(ang2))
				draw_line(pos + d * r0, pos + d * r1, Color(c.r, c.g, c.b, a * 0.8), float(p["w"]) * a + 1.0)
