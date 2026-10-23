class_name Stage
extends Node2D

const StageCat := preload("res://scripts/sim/stage_catalog.gd")
## Procedural "Syndicate Warehouse" arena: parallax layers in world space (+y down, floor at y=0).
## Colours above 1.0 are HDR so the environment glow turns them into neon.

class Layer extends Node2D:
	var painter: Callable
	func _draw() -> void:
		if painter.is_valid():
			painter.call(self)

const PINK := Color(2.4, 0.25, 1.4)
const CYAN := Color(0.2, 1.8, 2.4)
const AMBER := Color(2.2, 1.2, 0.25)
const NEON_RED := Color(2.6, 0.2, 0.25)

var stage_id := "warehouse"
var layers := []        # [Node2D, parallax_x, parallax_y]
var fg_layers := []
var beams := []
var t := 0.0
var crowd_rows := []
var rng := RandomNumberGenerator.new()
var floor_glow := 0.0
var crowd_pop := 0.0
var floor_flash := 0.0
var floor_col := Color(1.0, 0.85, 0.45)
var beam_kick := 0.0
var floor_react: Node2D
var _photo_def: Dictionary = {}

## Heavy hits, supers, and KOs. The crowd jumps, the floor takes the attacker's color, the beams kick.
func punch(power: float, col: Color) -> void:
	var p := clampf(power, 0.0, 1.0)
	crowd_pop = maxf(crowd_pop, p)
	floor_flash = maxf(floor_flash, p)
	floor_glow = maxf(floor_glow, p)
	beam_kick = maxf(beam_kick, p)
	floor_col = col

func _ready() -> void:
	configure(stage_id)

func configure(id: String) -> void:
	stage_id = id if id != "" else "warehouse"
	_clear_stage()
	rng.seed = 424242
	_photo_def = StageCat.get_def(stage_id)
	match stage_id:
		"civic_plaza":
			_build_civic()
		"campus_court":
			_build_campus()
		"waffle_night":
			_build_waffle()
		_:
			_build_warehouse()
	_add_floor_react()

func _clear_stage() -> void:
	for c in get_children():
		c.queue_free()
	layers.clear()
	fg_layers.clear()
	beams.clear()
	crowd_rows.clear()
	_photo_def = {}

func _build_warehouse() -> void:
	_add_layer("sky", 0.0, 0.0, _paint_sky, -100)
	_add_layer("wall", 0.38, 0.12, _paint_wall, -90)
	_add_layer("crowd_far", 0.55, 0.15, _paint_crowd.bind(0), -80)
	_add_layer("crowd_near", 0.72, 0.2, _paint_crowd.bind(1), -70)
	_add_layer("ring", 0.9, 0.0, _paint_ropes, -60)
	_add_layer("floor", 1.0, 1.0, _paint_floor, -50)
	_add_layer("bounds", 1.0, 1.0, _paint_bounds, 8)
	_add_beams()
	_add_fg("fg", 1.28, 1.0, _paint_fg, 50)

## Civic Plaza: bright day, low off-white civic building with a central gable, palms, a raised
## planter and three flagpoles in front of the fight line.
func _build_civic() -> void:
	_add_layer("sky", 0.0, 0.0, _civic_sky, -100)
	_add_layer("far_palms", 0.3, 0.08, _civic_far_palms, -94)
	_add_layer("building", 0.4, 0.12, _civic_building, -90)
	_add_layer("planter", 0.6, 0.16, _civic_planter, -82)
	_add_layer("crowd_far", 0.7, 0.18, _paint_crowd_day.bind(0), -75)
	_add_layer("crowd_near", 0.82, 0.2, _paint_crowd_day.bind(1), -65)
	_add_layer("poles", 0.92, 0.4, _civic_poles, -58)
	_add_layer("floor", 1.0, 1.0, _civic_floor, -50)
	_add_layer("bounds", 1.0, 1.0, _paint_bounds, 8)
	_add_fg("fg", 1.3, 1.0, _civic_fg, 50)

## Campus Court: golden hour, concrete + glass building with the raised LOBBY on pillars, the
## wide stair, big trees on the right and a shared path painted on the ground.
func _build_campus() -> void:
	_add_layer("sky", 0.0, 0.0, _campus_sky, -100)
	_add_layer("far", 0.26, 0.08, _campus_far, -95)
	_add_layer("building", 0.4, 0.12, _campus_building, -90)
	_add_layer("trees", 0.5, 0.14, _campus_trees, -84)
	_add_layer("crowd_far", 0.7, 0.18, _paint_crowd_day.bind(0), -75)
	_add_layer("crowd_near", 0.82, 0.2, _paint_crowd_day.bind(1), -65)
	_add_layer("props", 0.9, 0.4, _campus_props, -58)
	_add_layer("floor", 1.0, 1.0, _campus_floor, -50)
	_add_layer("bounds", 1.0, 1.0, _paint_bounds, 8)
	_add_fg("fg", 1.3, 1.0, _campus_fg, 50)

## Waffle Night: rain-slick lot, the diner with its yellow header and striped awning, warm windows
## full of people, the tall tile sign, parked cars and reflections on the asphalt.
func _build_waffle() -> void:
	_add_layer("sky", 0.0, 0.0, _waffle_sky, -100)
	_add_layer("treeline", 0.28, 0.08, _waffle_treeline, -95)
	_add_layer("sign", 0.38, 0.1, _waffle_pole_sign, -92)
	_add_layer("diner", 0.42, 0.12, _waffle_diner, -90)
	_add_layer("cars", 0.6, 0.16, _waffle_cars, -80)
	_add_layer("crowd_near", 0.82, 0.2, _paint_crowd_eyes.bind(1), -65)
	_add_layer("floor", 1.0, 1.0, _waffle_floor, -50)
	_add_layer("bounds", 1.0, 1.0, _paint_bounds, 8)
	_add_fg("fg", 1.25, 0.7, _waffle_fg, 40)

func _add_layer(n: String, px: float, py: float, painter: Callable, z: int) -> Layer:
	var l := Layer.new()
	l.name = n
	l.painter = painter
	l.z_index = z
	add_child(l)
	layers.append([l, px, py])
	return l

func _add_fg(n: String, px: float, py: float, painter: Callable, z: int) -> void:
	var l := Layer.new()
	l.name = n
	l.painter = painter
	l.z_index = z
	add_child(l)
	fg_layers.append([l, px, py])

func _add_beams() -> void:
	var cols := [PINK, CYAN, AMBER, CYAN, PINK]
	for i in range(5):
		var p := Polygon2D.new()
		p.polygon = PackedVector2Array([Vector2(-14, 0), Vector2(14, 0), Vector2(190, 1250), Vector2(-190, 1250)])
		var c: Color = cols[i]
		var top := Color(c.r, c.g, c.b, 0.0)
		top.a = 0.22
		var bot := Color(c.r, c.g, c.b, 0.0)
		p.vertex_colors = PackedColorArray([top, top, bot, bot])
		var m := CanvasItemMaterial.new()
		m.blend_mode = CanvasItemMaterial.BLEND_MODE_ADD
		p.material = m
		p.z_index = -65
		add_child(p)
		beams.append([p, -1250.0 + i * 620.0, i * 1.7])

const REST := Vector2(0.0, -330.0)   # camera rest position the layers were authored for

func light_for(world_x: float) -> Dictionary:
	## One shared world light at this X. Neighbors blend the same cones; nobody
	## snaps to a different spotlight than the person next to them.
	var sdef: Dictionary = StageCat.get_def(stage_id)
	var fill: Color = sdef.get("key", Color(1.22, 1.08, 0.92))
	var rim_fill: Color = sdef.get("rim", Color(1, 1, 1))
	var night := bool(sdef.get("night", false))
	var out := {
		"key_color": fill,
		"rim_color": rim_fill,
		"key_dir": Vector3(0.38, 0.62, 0.68) if not night else Vector3(0.22, 0.48, 0.78),
		"rim_dir": Vector3(-0.48, 0.22, 0.5) if not night else Vector3(-0.22, 0.22, 0.55),
	}
	if beams.is_empty():
		return out
	var cols := [PINK, CYAN, AMBER, CYAN, PINK]
	var wsum := 0.0
	var lx := 0.0
	var key_c := Color(0, 0, 0, 1)
	var rim_c := Color(0, 0, 0, 1)
	for i in range(beams.size()):
		var poly: Polygon2D = beams[i][0]
		var dx: float = poly.position.x - world_x
		var w: float = 1.0 / (1.0 + (dx / 520.0) * (dx / 520.0))
		var c: Color = cols[i % cols.size()]
		key_c += c * w
		lx += dx * w
		wsum += w
		var other: Color = cols[(i + 2) % cols.size()]
		rim_c += other * w
	if wsum <= 0.001:
		return out
	key_c /= wsum
	rim_c /= wsum
	lx /= wsum
	var reach := clampf(wsum / float(maxi(beams.size(), 1)), 0.0, 1.0)
	out["key_color"] = fill.lerp(key_c, 0.42 * reach)
	out["rim_color"] = rim_fill.lerp(rim_c, 0.28 * reach)
	var side := clampf(lx / 720.0, -0.55, 0.55)
	out["key_dir"] = Vector3(side, 0.48, 0.78)
	out["rim_dir"] = Vector3(-side * 0.65, 0.22, 0.58)
	return out


func update_camera(cam_pos: Vector2, zoom: float) -> void:
	var d := cam_pos - REST
	for e in layers:
		var l: Node2D = e[0]
		l.position = Vector2(d.x * (1.0 - float(e[1])), d.y * (1.0 - float(e[2])))
		if l is Layer:
			if l.name == "crowd_near":
				l.position.y += sin(t * 5.0) * 4.0
				l.position.y -= crowd_pop * 16.0
				l.position.x += sin(t * 42.0) * crowd_pop * 2.0
			elif l.name == "crowd_far":
				l.position.y += sin(t * 3.7 + 1.0) * 3.0
				l.position.y -= crowd_pop * 7.0
	for e in fg_layers:
		var l: Layer = e[0]
		l.position = Vector2(d.x * (1.0 - float(e[1])), d.y * (1.0 - float(e[2])))
	for b in beams:
		var p: Polygon2D = b[0]
		var par := 0.55
		p.position = Vector2(d.x * (1.0 - par) + float(b[1]), -980.0 + d.y * (1.0 - par))
		p.rotation = sin(t * 0.6 + float(b[2])) * 0.2 + (float(b[1]) * 0.00004)
		p.rotation += sin(t * 18.0 + float(b[2])) * beam_kick * 0.18
		var lit := Color(1, 1, 1).lerp(floor_col, clampf(beam_kick, 0.0, 1.0))
		lit.a = 1.0
		p.modulate = lit

func _process(delta: float) -> void:
	t += delta
	crowd_pop = maxf(0.0, crowd_pop - delta * 1.7)
	floor_flash = maxf(0.0, floor_flash - delta * 1.25)
	floor_glow = floor_flash
	beam_kick = maxf(0.0, beam_kick - delta * 1.45)
	if floor_react != null:
		floor_react.queue_redraw()

func _add_floor_react() -> void:
	var flash := FloorReact.new()
	flash.stage = self
	flash.name = "floor_react"
	flash.z_index = -40
	add_child(flash)
	floor_react = flash

class FloorReact extends Node2D:
	var stage: Stage
	func _draw() -> void:
		if stage == null or stage.floor_flash <= 0.02:
			return
		var a := stage.floor_flash
		var c: Color = stage.floor_col
		draw_rect(Rect2(-2800, -36, 5600, 150), Color(c.r, c.g, c.b, 0.2 * a))
		draw_rect(Rect2(-2800, -8, 5600, 14), Color(1, 1, 1, 0.28 * a))

# --------------------------------------------------------------------------------------------
func _grad_rect(n: CanvasItem, x1: float, y1: float, x2: float, y2: float, top: Color, bot: Color) -> void:
	var pts := PackedVector2Array([Vector2(x1, y1), Vector2(x2, y1), Vector2(x2, y2), Vector2(x1, y2)])
	var cols := PackedColorArray([top, top, bot, bot])
	n.draw_polygon(pts, cols)

func _paint_sky(n: Node2D) -> void:
	_grad_rect(n, -3400, -2200, 3400, 1200, Color(0.05, 0.04, 0.13), Color(0.3, 0.08, 0.28))

func _paint_wall(n: Node2D) -> void:
	var r := RandomNumberGenerator.new()
	r.seed = 7
	var x0 := -2600.0
	var x1 := 2600.0
	var top := -1150.0
	var base := -120.0
	_grad_rect(n, x0, top, x1, base, Color(0.14, 0.1, 0.22), Color(0.5, 0.26, 0.34))
	# bricks
	var row := 0
	var y := top
	while y < base:
		var h := 34.0
		var off := 0.0 if row % 2 == 0 else 60.0
		var x := x0 - off
		while x < x1:
			var w := 120.0
			var shade := r.randf_range(-0.03, 0.05)
			var c := Color(0.3 + shade, 0.16 + shade, 0.2 + shade, 0.5)
			n.draw_rect(Rect2(x + 2, y + 2, w - 4, h - 4), c)
			x += w
		y += h
		row += 1
	# big graffiti blocks
	var walls := [
		[-1900.0, -900.0, 520.0, 360.0, Color(0.9, 0.2, 0.5, 0.65)],
		[-1100.0, -820.0, 430.0, 300.0, Color(0.1, 0.8, 0.9, 0.55)],
		[900.0, -880.0, 560.0, 380.0, Color(1.0, 0.7, 0.1, 0.55)],
		[1700.0, -800.0, 420.0, 330.0, Color(0.7, 0.2, 0.9, 0.6)],
	]
	for w in walls:
		var rc := Rect2(w[0], w[1], w[2], w[3])
		var pts := PackedVector2Array([rc.position + Vector2(20, 0), rc.position + Vector2(rc.size.x, 30),
			rc.position + Vector2(rc.size.x - 25, rc.size.y), rc.position + Vector2(0, rc.size.y - 30)])
		n.draw_colored_polygon(pts, w[4])
		# spray streaks
		for i in range(14):
			var sx: float = rc.position.x + r.randf_range(10, rc.size.x - 10)
			var sy: float = rc.position.y + r.randf_range(10, rc.size.y - 10)
			var c2 := Color(1, 1, 1, 0.14)
			n.draw_line(Vector2(sx, sy), Vector2(sx + r.randf_range(-60, 60), sy + r.randf_range(30, 120)), c2, 3.0)
	# windows with city glow
	for i in range(-4, 5):
		var wx := i * 520.0 - 120.0
		n.draw_rect(Rect2(wx, -1040, 240, 150), Color(0.03, 0.04, 0.08))
		n.draw_rect(Rect2(wx + 8, -1032, 224, 134), Color(0.15, 0.3, 0.55, 0.5))
		for k in range(8):
			n.draw_rect(Rect2(wx + 14 + k * 26, -1020 + r.randi_range(0, 3) * 30, 14, 20), Color(1.6, 1.3, 0.6, 0.35))
		n.draw_line(Vector2(wx + 120, -1040), Vector2(wx + 120, -890), Color(0, 0, 0, 0.7), 6.0)
	# warm haze behind the crowd so silhouettes read
	_grad_rect(n, x0, -520, x1, base, Color(1.0, 0.45, 0.3, 0.0), Color(1.6, 0.7, 0.45, 0.55))
	# pipes + cables
	n.draw_line(Vector2(x0, -1100), Vector2(x1, -1100), Color(0.04, 0.04, 0.06), 28.0)
	n.draw_line(Vector2(x0, -1070), Vector2(x1, -1070), Color(0.25, 0.1, 0.16, 0.8), 6.0)
	# neon sign
	var font := ThemeDB.fallback_font
	var sign_c := PINK
	for ox in [-3, 3]:
		for oy in [-3, 3]:
			n.draw_string(font, Vector2(-520 + ox, -640 + oy), "SYNDICATE", HORIZONTAL_ALIGNMENT_CENTER, 1040, 210,
				Color(sign_c.r * 0.5, sign_c.g * 0.5, sign_c.b * 0.5, 0.6))
	n.draw_string(font, Vector2(-520, -640), "SYNDICATE", HORIZONTAL_ALIGNMENT_CENTER, 1040, 210, sign_c)
	n.draw_string(font, Vector2(-300, -540), "FIGHT  CLUB", HORIZONTAL_ALIGNMENT_CENTER, 600, 84, CYAN)
	# neon tubes
	n.draw_line(Vector2(-560, -705), Vector2(-560, -450), CYAN, 8.0)
	n.draw_line(Vector2(560, -705), Vector2(560, -450), CYAN, 8.0)
	n.draw_line(Vector2(-1700, -520), Vector2(-1300, -520), AMBER, 8.0)
	n.draw_line(Vector2(1300, -520), Vector2(1700, -520), AMBER, 8.0)
	n.draw_line(Vector2(-2200, -300), Vector2(-1700, -300), PINK, 7.0)
	n.draw_line(Vector2(1700, -300), Vector2(2200, -300), CYAN, 7.0)
	# speaker stacks
	for sx in [-1500.0, 1500.0]:
		for k in range(3):
			var by := base - 20.0 - k * 150.0
			n.draw_rect(Rect2(sx - 90, by - 140, 180, 140), Color(0.03, 0.03, 0.04))
			n.draw_circle(Vector2(sx, by - 70), 54.0, Color(0.1, 0.1, 0.12))
			n.draw_circle(Vector2(sx, by - 70), 28.0, Color(0.05, 0.05, 0.06))
			n.draw_arc(Vector2(sx, by - 70), 54.0, 0.0, TAU, 40, Color(0.35, 0.35, 0.4), 3.0)

func _paint_crowd(n: Node2D, row: int) -> void:
	var r := RandomNumberGenerator.new()
	r.seed = 100 + row * 31
	var base_y := -105.0 if row == 1 else -150.0
	var scale := 1.0 if row == 1 else 0.82
	var x := -2800.0
	var col := Color(0.02, 0.015, 0.03) if row == 1 else Color(0.08, 0.05, 0.1)
	var rim_cols := [PINK, CYAN, AMBER]
	while x < 2800.0:
		var w := r.randf_range(46.0, 78.0) * scale
		var h := r.randf_range(110.0, 175.0) * scale
		var head := r.randf_range(22.0, 30.0) * scale
		var body := PackedVector2Array([Vector2(x - w * 0.5, base_y), Vector2(x - w * 0.42, base_y - h * 0.62),
			Vector2(x - w * 0.15, base_y - h * 0.75), Vector2(x + w * 0.15, base_y - h * 0.75),
			Vector2(x + w * 0.42, base_y - h * 0.62), Vector2(x + w * 0.5, base_y)])
		n.draw_colored_polygon(body, col)
		n.draw_circle(Vector2(x, base_y - h * 0.75 - head * 0.8), head, col)
		# rim light on one shoulder
		var rc: Color = rim_cols[r.randi() % 3]
		rc.a = 0.5
		n.draw_arc(Vector2(x, base_y - h * 0.75 - head * 0.8), head, -2.4, -0.7, 8, rc, 3.0)
		# raised arms / phones
		var k := r.randf()
		if k < 0.2:
			var ax := x + (w * 0.4 if r.randf() < 0.5 else -w * 0.4)
			n.draw_line(Vector2(ax, base_y - h * 0.6), Vector2(ax + r.randf_range(-12, 12), base_y - h - 40), col, 11.0 * scale)
			n.draw_circle(Vector2(ax, base_y - h - 46), 11.0 * scale, col)
		elif k < 0.3:
			var ax2 := x + w * 0.35
			n.draw_line(Vector2(ax2, base_y - h * 0.6), Vector2(ax2 + 6, base_y - h - 20), col, 9.0 * scale)
			n.draw_rect(Rect2(ax2 - 2, base_y - h - 44, 18, 28), Color(1.6, 1.6, 2.0, 0.85))
		x += w * 0.78

func _paint_ropes(n: Node2D) -> void:
	var ropes := [[-205.0, Color(0.8, 0.8, 0.85)], [-150.0, Color(0.9, 0.12, 0.2)], [-95.0, Color(0.15, 0.4, 0.95)]]
	for r in ropes:
		var c: Color = r[1]
		n.draw_line(Vector2(-2800, r[0]), Vector2(2800, r[0]), Color(0, 0, 0, 0.6), 12.0)
		n.draw_line(Vector2(-2800, r[0] - 2), Vector2(2800, r[0] - 2), c, 7.0)
		n.draw_line(Vector2(-2800, r[0] - 4), Vector2(2800, r[0] - 4), Color(1, 1, 1, 0.25), 2.0)
	var x := -2800.0
	while x <= 2800.0:
		n.draw_rect(Rect2(x - 12, -240, 24, 200), Color(0.07, 0.07, 0.09))
		n.draw_rect(Rect2(x - 12, -240, 6, 200), Color(0.3, 0.3, 0.35))
		n.draw_circle(Vector2(x, -246), 16.0, Color(0.12, 0.12, 0.15))
		x += 520.0

func _paint_floor(n: Node2D) -> void:
	var y0 := -110.0
	_grad_rect(n, -3200, y0, 3200, 700, Color(0.36, 0.26, 0.28), Color(0.07, 0.06, 0.08))
	# perspective boards
	var vx := 0.0
	var vy := -900.0
	var i := -40
	while i <= 40:
		var bx := float(i) * 210.0
		var top_x := lerpf(vx, bx, (y0 - vy) / (700.0 - vy))
		n.draw_line(Vector2(top_x, y0), Vector2(bx, 700.0), Color(0, 0, 0, 0.35), 3.0)
		i += 1
	var yy := y0
	var step := 18.0
	while yy < 700.0:
		var a := 0.1 + (yy - y0) / 900.0
		n.draw_line(Vector2(-3200, yy), Vector2(3200, yy), Color(0, 0, 0, a * 0.5), 2.0)
		yy += step
		step *= 1.16
	# the fight line (feet) + hazard edge
	n.draw_line(Vector2(-3200, 0), Vector2(3200, 0), Color(1.0, 0.7, 0.2, 0.12), 3.0)
	# colored light pools
	var pools := [[-1100.0, PINK], [-350.0, CYAN], [450.0, AMBER], [1200.0, PINK]]
	for p in pools:
		var c: Color = p[1]
		for k in range(10):
			var f := 1.0 - float(k) / 10.0
			_ellipse(n, Vector2(p[0], 60), Vector2(460.0 * f + 40.0, 46.0 * f + 8.0), Color(c.r, c.g, c.b, 0.0075))
	# hazard stripes sit on the exact walk limit (STAGE_HALF - 60)
	var wall := float(MatchSim.STAGE_HALF - 60)
	for sx in [-wall, wall]:
		for k in range(8):
			var xx: float = sx + (k - 4) * 14.0
			n.draw_line(Vector2(xx, 2), Vector2(xx + 10.0, 22), Color(1.2, 0.9, 0.1, 0.5), 5.0)

func _paint_bounds(n: Node2D) -> void:
	var wall := float(MatchSim.STAGE_HALF - 60)
	_side_fade(n, -wall, -4200.0)
	_side_fade(n, wall, 4200.0)

func _side_fade(n: Node2D, inner: float, outer: float) -> void:
	var y0 := -2200.0
	var y1 := 900.0
	var dir := 1.0 if outer > inner else -1.0
	var edge := Color(0.0, 0.0, 0.0, 0.62)
	var mid := Color(0.0, 0.0, 0.0, 0.28)
	var clear := Color(0.0, 0.0, 0.0, 0.0)
	var blend := 240.0
	var mid_x := inner + dir * blend
	n.draw_polygon(
		PackedVector2Array([Vector2(outer, y0), Vector2(mid_x, y0), Vector2(mid_x, y1), Vector2(outer, y1)]),
		PackedColorArray([edge, mid, mid, edge]))
	n.draw_polygon(
		PackedVector2Array([Vector2(mid_x, y0), Vector2(inner, y0), Vector2(inner, y1), Vector2(mid_x, y1)]),
		PackedColorArray([mid, clear, clear, mid]))

# ============================================================================================
# Shared painting helpers for the photo-inspired arenas
# ============================================================================================
func _soft_glow(n: Node2D, c: Vector2, r: Vector2, col: Color, steps: int = 8) -> void:
	for k in range(steps):
		var f := 1.0 - float(k) / float(steps)
		_ellipse(n, c, Vector2(r.x * f, r.y * f), Color(col.r, col.g, col.b, col.a / float(steps)))

func _floor_joints(n: Node2D, y0: float, y1: float, col: Color, spacing: float, step0: float, growth: float) -> void:
	var vy := -900.0
	var i := -36
	while i <= 36:
		var bx := float(i) * spacing
		var top_x := lerpf(0.0, bx, (y0 - vy) / (y1 - vy))
		n.draw_line(Vector2(top_x, y0), Vector2(bx, y1), col, 2.0)
		i += 1
	var yy := y0
	var step := step0
	while yy < y1:
		n.draw_line(Vector2(-3400, yy), Vector2(3400, yy), col, 1.5)
		yy += step
		step *= growth

func _palm(n: Node2D, base: Vector2, h: float, lean: float, trunk: Color, frond: Color, frond_len: float, seed: int) -> void:
	var r := RandomNumberGenerator.new()
	r.seed = seed
	var segs := 8
	var prev := base
	for i in range(1, segs + 1):
		var f := float(i) / float(segs)
		var p := base + Vector2(lean * f * f * h * 0.4, -h * f)
		n.draw_line(prev, p, trunk, lerpf(h * 0.075, h * 0.04, f))
		if i % 2 == 0:
			n.draw_line(prev, p, trunk.darkened(0.25), lerpf(h * 0.075, h * 0.04, f) * 0.35)
		prev = p
	var crown := prev
	for i in range(12):
		var a := -PI * 0.5 + (float(i) - 5.5) * 0.3 + r.randf_range(-0.08, 0.08)
		var len := frond_len * r.randf_range(0.78, 1.1)
		var dir := Vector2(cos(a), sin(a))
		var tip := crown + dir * len + Vector2(0, len * 0.5)
		var mid := crown + dir * len * 0.55 + Vector2(0, len * 0.1)
		var perp := dir.orthogonal() * (len * 0.1)
		n.draw_colored_polygon(PackedVector2Array([crown, mid + perp, tip, mid - perp]), frond.darkened(r.randf_range(0.0, 0.3)))
	n.draw_circle(crown + Vector2(0, 10), h * 0.035, trunk.darkened(0.35))

func _tree(n: Node2D, base: Vector2, trunk_h: float, canopy_r: float, dark: Color, light: Color, seed: int, sun_dir: float = 1.0) -> void:
	var r := RandomNumberGenerator.new()
	r.seed = seed
	var tw := canopy_r * 0.16
	n.draw_colored_polygon(PackedVector2Array([base + Vector2(-tw, 0), base + Vector2(tw, 0),
		base + Vector2(tw * 0.6, -trunk_h), base + Vector2(-tw * 0.6, -trunk_h)]), Color(0.22, 0.16, 0.12))
	var c := base + Vector2(0, -trunk_h - canopy_r * 0.55)
	for k in range(9):
		var off := Vector2(r.randf_range(-canopy_r * 0.9, canopy_r * 0.9), r.randf_range(-canopy_r * 0.6, canopy_r * 0.45))
		var rr := canopy_r * r.randf_range(0.45, 0.75)
		n.draw_circle(c + off, rr, dark.darkened(r.randf_range(0.0, 0.2)))
		n.draw_circle(c + off + Vector2(sun_dir * rr * 0.3, -rr * 0.25), rr * 0.72, light.darkened(r.randf_range(0.0, 0.2)))

func _car(n: Node2D, x: float, base_y: float, w: float, h: float, body: Color, suv: bool) -> void:
	var roof_h := h * (0.6 if suv else 0.45)
	var top := base_y - h * 0.5
	n.draw_rect(Rect2(x - w * 0.5, top, w, h * 0.5 - 6.0), body)
	var cabin := PackedVector2Array([Vector2(x - w * 0.34, top), Vector2(x - w * 0.24, top - roof_h),
		Vector2(x + w * 0.3, top - roof_h), Vector2(x + w * 0.42, top)])
	n.draw_colored_polygon(cabin, body)
	var win := PackedVector2Array([Vector2(x - w * 0.3, top - 4), Vector2(x - w * 0.21, top - roof_h + 8),
		Vector2(x + w * 0.27, top - roof_h + 8), Vector2(x + w * 0.37, top - 4)])
	n.draw_colored_polygon(win, Color(0.18, 0.26, 0.4, 0.95))
	n.draw_line(Vector2(x + w * 0.03, top - 4), Vector2(x + w * 0.03, top - roof_h + 8), body.darkened(0.3), 5.0)
	for wx in [x - w * 0.3, x + w * 0.3]:
		n.draw_circle(Vector2(wx, base_y - 4), h * 0.17, Color(0.03, 0.03, 0.04))
		n.draw_circle(Vector2(wx, base_y - 4), h * 0.08, Color(0.32, 0.32, 0.36))
	n.draw_rect(Rect2(x + w * 0.5 - 16, top + 10, 16, 12), Color(1.9, 0.2, 0.2))
	n.draw_rect(Rect2(x - w * 0.5, top + 10, 16, 12), Color(1.6, 1.5, 1.1))
	n.draw_line(Vector2(x - w * 0.46, top + 2), Vector2(x + w * 0.46, top + 2), Color(1, 1, 1, 0.25), 3.0)

func _sil_person(n: Node2D, x: float, base_y: float, h: float, col: Color) -> void:
	var head := h * 0.16
	n.draw_colored_polygon(PackedVector2Array([Vector2(x - h * 0.22, base_y), Vector2(x - h * 0.2, base_y - h * 0.62),
		Vector2(x - h * 0.08, base_y - h * 0.72), Vector2(x + h * 0.08, base_y - h * 0.72),
		Vector2(x + h * 0.2, base_y - h * 0.62), Vector2(x + h * 0.22, base_y)]), col)
	n.draw_circle(Vector2(x, base_y - h * 0.72 - head * 0.85), head, col)

func _paint_crowd_day(n: Node2D, row: int) -> void:
	var r := RandomNumberGenerator.new()
	r.seed = 300 + row * 17
	var base_y := -108.0 if row == 1 else -148.0
	var scale := 1.0 if row == 1 else 0.84
	var shade := 0.72 if row == 1 else 0.55
	var shirts := [Color(0.2, 0.22, 0.34), Color(0.46, 0.14, 0.16), Color(0.14, 0.3, 0.22), Color(0.55, 0.47, 0.34),
		Color(0.1, 0.1, 0.12), Color(0.28, 0.32, 0.46), Color(0.7, 0.68, 0.62), Color(0.6, 0.3, 0.12)]
	var skins := [Color(0.42, 0.28, 0.2), Color(0.62, 0.44, 0.32), Color(0.3, 0.2, 0.15), Color(0.74, 0.57, 0.44)]
	var x := -2800.0
	while x < 2800.0:
		var w := r.randf_range(44.0, 72.0) * scale
		var h := r.randf_range(105.0, 168.0) * scale
		var head_r := r.randf_range(19.0, 27.0) * scale
		var shirt: Color = shirts[r.randi() % shirts.size()]
		shirt = shirt * shade
		shirt.a = 1.0
		var skin: Color = skins[r.randi() % skins.size()]
		skin = skin * shade
		skin.a = 1.0
		var hy := base_y - h * 0.75 - head_r * 0.75
		n.draw_colored_polygon(PackedVector2Array([
			Vector2(x - w * 0.48, base_y), Vector2(x - w * 0.38, base_y - h * 0.6),
			Vector2(x - w * 0.12, base_y - h * 0.74), Vector2(x + w * 0.12, base_y - h * 0.74),
			Vector2(x + w * 0.38, base_y - h * 0.6), Vector2(x + w * 0.48, base_y)]), shirt)
		n.draw_circle(Vector2(x, hy), head_r, skin)
		n.draw_arc(Vector2(x, hy), head_r * 0.98, PI + 0.3, TAU - 0.3, 10, Color(0.1, 0.07, 0.05) * shade, head_r * 0.5)
		n.draw_arc(Vector2(x, hy), head_r, -1.2, -0.2, 6, Color(1.3, 1.1, 0.9, 0.55), 2.5)
		var ey := hy + head_r * 0.12
		for ex in [-head_r * 0.36, head_r * 0.36]:
			n.draw_rect(Rect2(x + ex - head_r * 0.11, ey - head_r * 0.07, head_r * 0.22, head_r * 0.14), Color(0.9, 0.88, 0.82, 0.8))
			n.draw_rect(Rect2(x + ex - head_r * 0.04, ey - head_r * 0.05, head_r * 0.08, head_r * 0.1), Color(0.05, 0.04, 0.03))
		x += w * 0.76

# ---------------------------------------------------------------- Civic Plaza ---------------
func _civic_sky(n: Node2D) -> void:
	_grad_rect(n, -3600, -2400, 3600, -700, Color(0.16, 0.42, 0.92), Color(0.42, 0.66, 0.97))
	_grad_rect(n, -3600, -700, 3600, 300, Color(0.42, 0.66, 0.97), Color(0.74, 0.86, 0.99))
	_soft_glow(n, Vector2(1500, -1700), Vector2(900, 700), Color(1.6, 1.5, 1.2, 0.5), 10)
	for c in [[-2000.0, -1500.0, 420.0, 70.0], [-900.0, -1750.0, 300.0, 50.0], [800.0, -1350.0, 500.0, 60.0]]:
		_ellipse(n, Vector2(c[0], c[1]), Vector2(c[2], c[3]), Color(1, 1, 1, 0.5))
		_ellipse(n, Vector2(c[0] + c[2] * 0.3, c[1] - c[3] * 0.6), Vector2(c[2] * 0.55, c[3] * 0.9), Color(1, 1, 1, 0.6))

func _civic_far_palms(n: Node2D) -> void:
	var trunk := Color(0.5, 0.42, 0.34)
	var frond := Color(0.22, 0.46, 0.2)
	_palm(n, Vector2(-2350, -520), 620.0, -0.3, trunk, frond, 240.0, 1)
	_palm(n, Vector2(-2000, -520), 540.0, 0.2, trunk, frond, 210.0, 2)
	_palm(n, Vector2(-250, -520), 580.0, 0.1, trunk, frond, 230.0, 3)
	_palm(n, Vector2(180, -520), 640.0, -0.15, trunk, frond, 250.0, 4)
	_palm(n, Vector2(2150, -520), 600.0, 0.3, trunk, frond, 240.0, 5)
	_palm(n, Vector2(2500, -520), 500.0, -0.2, trunk, frond, 200.0, 6)

func _civic_building(n: Node2D) -> void:
	var x0 := -2800.0
	var x1 := 2800.0
	var top := -560.0
	var base := -120.0
	# walls (sun from upper right → left side a touch warmer/darker)
	_grad_rect(n, x0, top, x1, base, Color(0.92, 0.9, 0.85), Color(0.8, 0.78, 0.73))
	# low pitched roof slab + fascia
	n.draw_colored_polygon(PackedVector2Array([Vector2(x0, top), Vector2(x1, top), Vector2(x1, top - 70), Vector2(x0, top - 70)]), Color(0.55, 0.56, 0.6))
	n.draw_colored_polygon(PackedVector2Array([Vector2(x0, top - 70), Vector2(x1, top - 70), Vector2(x1 - 200, top - 130), Vector2(x0 + 200, top - 130)]), Color(0.68, 0.69, 0.72))
	n.draw_line(Vector2(x0, top), Vector2(x1, top), Color(0.35, 0.36, 0.4), 6.0)
	# central gable
	n.draw_colored_polygon(PackedVector2Array([Vector2(-760, top - 60), Vector2(760, top - 60), Vector2(0, -880)]), Color(0.9, 0.89, 0.85))
	n.draw_colored_polygon(PackedVector2Array([Vector2(-800, top - 50), Vector2(0, -900), Vector2(0, -860), Vector2(-740, top - 60)]), Color(0.48, 0.49, 0.54))
	n.draw_colored_polygon(PackedVector2Array([Vector2(800, top - 50), Vector2(0, -900), Vector2(0, -860), Vector2(740, top - 60)]), Color(0.72, 0.73, 0.77))
	n.draw_colored_polygon(PackedVector2Array([Vector2(-700, top - 60), Vector2(-180, top - 60), Vector2(-180, -800)]), Color(0.0, 0.0, 0.0, 0.08))
	# gable windows with dark blue awnings
	for wx in [-420.0, -140.0, 140.0]:
		n.draw_rect(Rect2(wx, -530, 200, 120), Color(0.12, 0.16, 0.24))
		n.draw_rect(Rect2(wx + 8, -522, 184, 104), Color(0.3, 0.42, 0.62, 0.9))
		n.draw_line(Vector2(wx + 100, -530), Vector2(wx + 100, -410), Color(0.05, 0.06, 0.1), 4.0)
		n.draw_colored_polygon(PackedVector2Array([Vector2(wx - 14, -560), Vector2(wx + 214, -560), Vector2(wx + 232, -520), Vector2(wx - 32, -520)]), Color(0.12, 0.18, 0.3))
		n.draw_colored_polygon(PackedVector2Array([Vector2(wx - 32, -520), Vector2(wx + 232, -520), Vector2(wx + 232, -505), Vector2(wx - 32, -505)]), Color(0.08, 0.12, 0.2))
	# shaded entrance alcoves either side
	for sx in [-1.0, 1.0]:
		var ax: float = sx * 1250.0
		var r := Rect2(ax - 380, -520, 760, 400)
		_grad_rect(n, r.position.x, r.position.y, r.end.x, r.end.y, Color(0.22, 0.22, 0.26), Color(0.3, 0.3, 0.33))
		n.draw_rect(Rect2(ax - 130, -470, 260, 350), Color(0.1, 0.14, 0.2))
		n.draw_rect(Rect2(ax - 122, -462, 118, 334), Color(0.26, 0.38, 0.55, 0.85))
		n.draw_rect(Rect2(ax + 4, -462, 118, 334), Color(0.26, 0.38, 0.55, 0.85))
		n.draw_rect(Rect2(ax - 380, -520, 760, 26), Color(0.16, 0.16, 0.19))
		# benches in the shade
		for bx in [ax - 300.0, ax + 170.0]:
			n.draw_rect(Rect2(bx, -230, 130, 14), Color(0.05, 0.05, 0.06))
			n.draw_rect(Rect2(bx, -270, 130, 12), Color(0.05, 0.05, 0.06))
			n.draw_rect(Rect2(bx + 8, -216, 10, 90), Color(0.05, 0.05, 0.06))
			n.draw_rect(Rect2(bx + 112, -216, 10, 90), Color(0.05, 0.05, 0.06))
		# pilasters
		n.draw_rect(Rect2(ax - 420, -560, 40, 440), Color(0.84, 0.82, 0.78))
		n.draw_rect(Rect2(ax + 380, -560, 40, 440), Color(0.96, 0.95, 0.9))
	# ground-floor shadow line and wall base
	_grad_rect(n, x0, base - 60, x1, base, Color(0.0, 0.0, 0.0, 0.0), Color(0.0, 0.0, 0.0, 0.25))
	# trash cans + bollards along the wall
	for cx in [-2000.0, -800.0, 800.0, 2000.0]:
		n.draw_rect(Rect2(cx - 32, -230, 64, 110), Color(0.07, 0.07, 0.08))
		_ellipse(n, Vector2(cx, -230), Vector2(32, 10), Color(0.12, 0.12, 0.14))
	for bx in [-1750.0, -1650.0, 1650.0, 1750.0]:
		n.draw_circle(Vector2(bx, -170), 38.0, Color(0.95, 0.95, 0.93))
		n.draw_circle(Vector2(bx - 10, -182), 16.0, Color(1.1, 1.1, 1.08))

func _civic_planter(n: Node2D) -> void:
	var r := RandomNumberGenerator.new()
	r.seed = 77
	_grad_rect(n, -640, -270, 640, -130, Color(0.78, 0.76, 0.7), Color(0.62, 0.6, 0.55))
	n.draw_rect(Rect2(-650, -282, 1300, 16), Color(0.86, 0.85, 0.8))
	n.draw_colored_polygon(PackedVector2Array([Vector2(-640, -270), Vector2(-640, -130), Vector2(-560, -130), Vector2(-560, -270)]), Color(0.0, 0.0, 0.0, 0.12))
	for i in range(18):
		var bx := r.randf_range(-600.0, 600.0)
		var br := r.randf_range(45.0, 85.0)
		n.draw_circle(Vector2(bx, -300 + r.randf_range(-30, 10)), br, Color(0.14, 0.36, 0.14).darkened(r.randf_range(0, 0.25)))
		n.draw_circle(Vector2(bx + br * 0.3, -316 + r.randf_range(-30, 10)), br * 0.66, Color(0.3, 0.58, 0.22).darkened(r.randf_range(0, 0.2)))
	_palm(n, Vector2(-320, -300), 300.0, 0.15, Color(0.5, 0.42, 0.34), Color(0.26, 0.52, 0.22), 150.0, 11)
	_palm(n, Vector2(240, -300), 340.0, -0.2, Color(0.5, 0.42, 0.34), Color(0.26, 0.52, 0.22), 160.0, 12)
	# A-frame sidewalk signs
	for sx in [-830.0, 830.0]:
		n.draw_colored_polygon(PackedVector2Array([Vector2(sx - 46, -130), Vector2(sx + 46, -130), Vector2(sx + 6, -250), Vector2(sx - 6, -250)]), Color(0.96, 0.96, 0.94))
		n.draw_rect(Rect2(sx - 30, -225, 60, 60), Color(0.2, 0.3, 0.5, 0.6))

func _civic_poles(n: Node2D) -> void:
	var poles := [[-520.0, 980.0], [0.0, 1140.0], [520.0, 980.0]]
	for p in poles:
		var bx: float = p[0]
		var h: float = p[1]
		# long shadow on the plaza (sun upper right → shadow lower left)
		n.draw_colored_polygon(PackedVector2Array([Vector2(bx - 8, -100), Vector2(bx + 8, -100), Vector2(bx - 820 + 8, 330), Vector2(bx - 820 - 8, 330)]), Color(0.0, 0.0, 0.0, 0.28))
	for p in poles:
		var bx: float = p[0]
		var h: float = p[1]
		n.draw_rect(Rect2(bx - 34, -122, 68, 20), Color(0.6, 0.6, 0.62))
		n.draw_line(Vector2(bx, -120), Vector2(bx, -120 - h), Color(0.72, 0.74, 0.78), 14.0)
		n.draw_line(Vector2(bx - 3, -120), Vector2(bx - 3, -120 - h), Color(1.05, 1.05, 1.08), 4.0)
		n.draw_circle(Vector2(bx, -126 - h), 17.0, Color(0.9, 0.9, 0.86))
		n.draw_circle(Vector2(bx - 5, -131 - h), 7.0, Color(1.3, 1.3, 1.2))
		# halyard
		n.draw_line(Vector2(bx + 8, -120 - h + 20), Vector2(bx + 8, -300), Color(0.85, 0.85, 0.85, 0.6), 1.5)

func _civic_floor(n: Node2D) -> void:
	var y0 := -130.0
	_grad_rect(n, -3400, y0, 3400, 700, Color(0.84, 0.82, 0.77), Color(0.52, 0.5, 0.47))
	_floor_joints(n, y0, 700.0, Color(0.0, 0.0, 0.0, 0.1), 240.0, 24.0, 1.16)
	# tree shadows drifting in from the left palms
	n.draw_colored_polygon(PackedVector2Array([Vector2(-3000, -40), Vector2(-1700, -60), Vector2(-1500, 120), Vector2(-2600, 260), Vector2(-3200, 160)]), Color(0.0, 0.0, 0.0, 0.2))
	n.draw_colored_polygon(PackedVector2Array([Vector2(2200, -60), Vector2(3200, -40), Vector2(3400, 200), Vector2(2400, 180)]), Color(0.0, 0.0, 0.0, 0.14))
	# sun-bleached highlight band and the fight line
	_grad_rect(n, -3400, 20, 3400, 140, Color(1, 1, 1, 0.0), Color(1, 1, 1, 0.08))
	n.draw_line(Vector2(-3400, 0), Vector2(3400, 0), Color(0.0, 0.0, 0.0, 0.12), 3.0)

func _civic_fg(n: Node2D) -> void:
	var frond := Color(0.08, 0.2, 0.08)
	for i in range(7):
		var a := 0.3 + float(i) * 0.22
		var dir := Vector2(cos(a), sin(a))
		var crown := Vector2(-1500, -1200)
		var tip := crown + dir * 620.0
		var mid := crown + dir * 340.0
		var perp := dir.orthogonal() * 48.0
		n.draw_colored_polygon(PackedVector2Array([crown, mid + perp, tip, mid - perp]), frond)
	for i in range(6):
		var a := PI - 0.3 - float(i) * 0.24
		var dir := Vector2(cos(a), sin(a))
		var crown := Vector2(1650, -1150)
		var tip := crown + dir * 560.0
		var mid := crown + dir * 300.0
		var perp := dir.orthogonal() * 42.0
		n.draw_colored_polygon(PackedVector2Array([crown, mid + perp, tip, mid - perp]), frond)

# ---------------------------------------------------------------- Campus Court -------------
func _campus_sky(n: Node2D) -> void:
	_grad_rect(n, -3600, -2400, 3600, -800, Color(0.26, 0.48, 0.9), Color(0.6, 0.74, 0.95))
	_grad_rect(n, -3600, -800, 3600, 300, Color(0.6, 0.74, 0.95), Color(0.98, 0.84, 0.64))
	_soft_glow(n, Vector2(2100, -850), Vector2(1300, 700), Color(1.8, 1.4, 0.8, 0.6), 10)

func _campus_far(n: Node2D) -> void:
	# hazy distant treeline behind everything
	var r := RandomNumberGenerator.new()
	r.seed = 21
	var x := -3400.0
	while x < 3400.0:
		var rr := r.randf_range(140.0, 260.0)
		n.draw_circle(Vector2(x, -600 + r.randf_range(-40, 40)), rr, Color(0.55, 0.64, 0.68, 0.85))
		x += rr * 0.9
	_grad_rect(n, -3600, -560, 3600, -100, Color(0.6, 0.68, 0.72), Color(0.7, 0.72, 0.7))

func _campus_building(n: Node2D) -> void:
	var base := -120.0
	var font: Font = UiKit.display()
	# tall glass facade, far left
	n.draw_rect(Rect2(-2800, -1180, 1460, 1060), Color(0.6, 0.58, 0.56))
	var gx := -2760.0
	while gx < -1380.0:
		_grad_rect(n, gx, -1150, gx + 118, base, Color(0.42, 0.6, 0.9), Color(0.72, 0.84, 0.98))
		n.draw_colored_polygon(PackedVector2Array([Vector2(gx, -700), Vector2(gx + 118, -820), Vector2(gx + 118, -640), Vector2(gx, -520)]), Color(1, 1, 1, 0.14))
		gx += 130.0
	n.draw_rect(Rect2(-2800, -1200, 1460, 30), Color(0.5, 0.49, 0.48))
	# undercroft (shadow) + pillars under the lobby
	_grad_rect(n, -1360, -440, 300, base, Color(0.17, 0.16, 0.18), Color(0.26, 0.24, 0.24))
	for px in [-1240.0, -880.0, -520.0, -160.0]:
		n.draw_rect(Rect2(px, -440, 76, 320), Color(0.56, 0.54, 0.51))
		n.draw_rect(Rect2(px + 56, -440, 20, 320), Color(0.4, 0.38, 0.36))
	# the raised LOBBY box
	n.draw_rect(Rect2(-1360, -860, 1660, 420), Color(0.68, 0.66, 0.62))
	_grad_rect(n, -1320, -820, 260, -470, Color(0.2, 0.28, 0.4), Color(0.36, 0.44, 0.56))
	var mx := -1320.0
	while mx <= 260.0:
		n.draw_line(Vector2(mx, -820), Vector2(mx, -470), Color(0.14, 0.15, 0.18), 6.0)
		mx += 158.0
	n.draw_line(Vector2(-1320, -645), Vector2(260, -645), Color(0.14, 0.15, 0.18), 5.0)
	n.draw_colored_polygon(PackedVector2Array([Vector2(-1320, -600), Vector2(260, -760), Vector2(260, -680), Vector2(-1320, -520)]), Color(1.0, 0.85, 0.6, 0.12))
	UiKit.text(n, font, Vector2(-530, -690), "LOBBY", 84, Color(0.96, 0.96, 0.94), 1, 0, Color(0, 0, 0, 0), false)
	n.draw_rect(Rect2(-1360, -880, 1660, 24), Color(0.82, 0.8, 0.76))
	n.draw_rect(Rect2(-1360, -460, 1660, 22), Color(0.5, 0.48, 0.45))
	# upper deck railing
	n.draw_line(Vector2(-1360, -950), Vector2(300, -950), Color(0.78, 0.78, 0.82), 6.0)
	n.draw_line(Vector2(-1360, -915), Vector2(300, -915), Color(0.78, 0.78, 0.82), 4.0)
	var rx := -1340.0
	while rx <= 300.0:
		n.draw_line(Vector2(rx, -955), Vector2(rx, -880), Color(0.7, 0.7, 0.74), 5.0)
		rx += 110.0
	# wide stair up to the lobby
	var steps := 10
	for i in range(steps):
		var f := float(i) / float(steps)
		var sx := 300.0 + f * 560.0
		var sy := base - f * 320.0
		n.draw_rect(Rect2(sx, sy - 32, 60, 32), Color(0.8, 0.8, 0.82))
		n.draw_rect(Rect2(sx, sy - 32, 60, 6), Color(0.95, 0.95, 0.96))
		n.draw_rect(Rect2(sx + 56, sy - 32, 6, 32), Color(0.45, 0.45, 0.48))
	n.draw_line(Vector2(300, base - 140), Vector2(860, base - 460), Color(0.74, 0.74, 0.78), 7.0)
	n.draw_line(Vector2(300, base - 110), Vector2(860, base - 430), Color(0.74, 0.74, 0.78), 4.0)
	for i in range(6):
		var f := float(i) / 5.0
		n.draw_line(Vector2(300 + f * 560, base - f * 320), Vector2(300 + f * 560, base - f * 320 - 140), Color(0.66, 0.66, 0.7), 5.0)
	# ramp rising to the right of the stair
	n.draw_colored_polygon(PackedVector2Array([Vector2(900, base), Vector2(1700, base), Vector2(1700, -340), Vector2(900, -300)]), Color(0.66, 0.63, 0.58))
	n.draw_line(Vector2(900, -300), Vector2(1700, -340), Color(0.8, 0.8, 0.82), 5.0)
	# bushes along the glass base
	var r := RandomNumberGenerator.new()
	r.seed = 33
	var bx := -2700.0
	while bx < -1400.0:
		var br := r.randf_range(50.0, 90.0)
		n.draw_circle(Vector2(bx, base - br * 0.8), br, Color(0.16, 0.34, 0.14))
		n.draw_circle(Vector2(bx + br * 0.35, base - br * 1.0), br * 0.6, Color(0.36, 0.6, 0.22))
		bx += br * 1.1
	_grad_rect(n, -2800, base - 50, 2800, base, Color(0, 0, 0, 0.0), Color(0, 0, 0, 0.28))

func _campus_trees(n: Node2D) -> void:
	var dark := Color(0.14, 0.3, 0.12)
	var light := Color(0.42, 0.62, 0.22)
	_tree(n, Vector2(1500, -130), 360.0, 330.0, dark, light, 41, 1.0)
	_tree(n, Vector2(2150, -130), 420.0, 400.0, dark, light, 42, 1.0)
	_tree(n, Vector2(2750, -130), 380.0, 340.0, dark, light, 43, 1.0)
	_tree(n, Vector2(-3000, -130), 300.0, 280.0, dark, light, 44, 1.0)

func _campus_props(n: Node2D) -> void:
	# trash bin
	n.draw_rect(Rect2(-1950, -250, 90, 130), Color(0.42, 0.42, 0.44))
	n.draw_rect(Rect2(-1958, -262, 106, 16), Color(0.25, 0.25, 0.27))
	# blue bike leaning on a pillar
	var by := -124.0
	for wx in [-640.0, -530.0]:
		n.draw_circle(Vector2(wx, by - 36), 36.0, Color(0.06, 0.06, 0.07))
		n.draw_circle(Vector2(wx, by - 36), 30.0, Color(0.2, 0.2, 0.22))
		n.draw_circle(Vector2(wx, by - 36), 5.0, Color(0.7, 0.7, 0.72))
	var blue := Color(0.2, 0.45, 0.95)
	n.draw_line(Vector2(-640, by - 36), Vector2(-600, by - 100), blue, 6.0)
	n.draw_line(Vector2(-600, by - 100), Vector2(-540, by - 100), blue, 6.0)
	n.draw_line(Vector2(-540, by - 100), Vector2(-530, by - 36), blue, 6.0)
	n.draw_line(Vector2(-600, by - 100), Vector2(-575, by - 36), blue, 6.0)
	n.draw_line(Vector2(-575, by - 36), Vector2(-540, by - 100), blue, 6.0)
	n.draw_line(Vector2(-604, by - 118), Vector2(-596, by - 98), Color(0.1, 0.1, 0.1), 7.0)
	n.draw_line(Vector2(-560, by - 118), Vector2(-520, by - 118), Color(0.1, 0.1, 0.1), 6.0)
	# security booth + gate arm down the path
	n.draw_rect(Rect2(1080, -340, 230, 220), Color(0.6, 0.58, 0.55))
	n.draw_rect(Rect2(1100, -320, 190, 100), Color(0.25, 0.36, 0.52))
	n.draw_rect(Rect2(1070, -356, 250, 20), Color(0.35, 0.34, 0.33))
	n.draw_line(Vector2(1310, -230), Vector2(1700, -260), Color(0.95, 0.95, 0.9), 10.0)
	for i in range(5):
		var f := float(i) / 5.0
		n.draw_line(Vector2(1310 + f * 390, -230 - f * 30), Vector2(1310 + (f + 0.1) * 390, -230 - (f + 0.1) * 30), Color(0.9, 0.15, 0.15), 10.0)

func _campus_floor(n: Node2D) -> void:
	var y0 := -130.0
	_grad_rect(n, -3400, y0, 3400, 700, Color(0.7, 0.66, 0.6), Color(0.4, 0.38, 0.36))
	_floor_joints(n, y0, 700.0, Color(0.0, 0.0, 0.0, 0.1), 260.0, 26.0, 1.15)
	# long tree shadows from the right
	n.draw_colored_polygon(PackedVector2Array([Vector2(3400, -60), Vector2(1200, -80), Vector2(-200, 160), Vector2(-100, 320), Vector2(1800, 300), Vector2(3400, 220)]), Color(0.1, 0.08, 0.12, 0.3))
	n.draw_colored_polygon(PackedVector2Array([Vector2(2400, -90), Vector2(1900, -90), Vector2(400, 90), Vector2(700, 120)]), Color(0.1, 0.08, 0.12, 0.2))
	# shared-path markings: green discs with white glyphs + the big white arrow
	for g in [[-380.0, true], [120.0, false]]:
		var gx: float = g[0]
		_ellipse(n, Vector2(gx, 110), Vector2(130, 46), Color(0.14, 0.5, 0.24, 0.92))
		if bool(g[1]):
			n.draw_arc(Vector2(gx - 40, 116), 22.0, 0, TAU, 20, Color(1, 1, 1, 0.95), 4.0)
			n.draw_arc(Vector2(gx + 40, 116), 22.0, 0, TAU, 20, Color(1, 1, 1, 0.95), 4.0)
			n.draw_line(Vector2(gx - 40, 116), Vector2(gx, 92), Color(1, 1, 1, 0.95), 4.0)
			n.draw_line(Vector2(gx, 92), Vector2(gx + 40, 116), Color(1, 1, 1, 0.95), 4.0)
		else:
			n.draw_circle(Vector2(gx, 84), 9.0, Color(1, 1, 1, 0.95))
			n.draw_line(Vector2(gx, 92), Vector2(gx + 4, 122), Color(1, 1, 1, 0.95), 6.0)
			n.draw_line(Vector2(gx - 14, 136), Vector2(gx + 4, 122), Color(1, 1, 1, 0.95), 5.0)
			n.draw_line(Vector2(gx + 18, 134), Vector2(gx + 4, 122), Color(1, 1, 1, 0.95), 5.0)
	n.draw_colored_polygon(PackedVector2Array([Vector2(500, 100), Vector2(760, 100), Vector2(760, 76), Vector2(880, 118), Vector2(760, 160), Vector2(760, 136), Vector2(500, 136)]), Color(0.96, 0.96, 0.94, 0.92))
	n.draw_line(Vector2(-3400, 0), Vector2(3400, 0), Color(0.0, 0.0, 0.0, 0.12), 3.0)

func _campus_fg(n: Node2D) -> void:
	var r := RandomNumberGenerator.new()
	r.seed = 61
	var dark := Color(0.06, 0.14, 0.06)
	for i in range(14):
		var c := Vector2(1300 + r.randf_range(0, 900), -1250 + r.randf_range(0, 420))
		n.draw_circle(c, r.randf_range(60, 130), dark)
	n.draw_line(Vector2(1900, -1300), Vector2(1350, -1000), Color(0.08, 0.06, 0.05), 14.0)

# ---------------------------------------------------------------- Waffle Night -------------
func _waffle_sky(n: Node2D) -> void:
	_grad_rect(n, -3600, -2400, 3600, -900, Color(0.015, 0.02, 0.06), Color(0.05, 0.08, 0.2))
	_grad_rect(n, -3600, -900, 3600, 300, Color(0.05, 0.08, 0.2), Color(0.1, 0.14, 0.28))
	var r := RandomNumberGenerator.new()
	r.seed = 90
	for i in range(14):
		var c := Vector2(r.randf_range(-3400, 3400), r.randf_range(-1900, -900))
		var rr := Vector2(r.randf_range(380, 760), r.randf_range(90, 170))
		_ellipse(n, c, rr, Color(0.03, 0.04, 0.09, 0.85))
		_ellipse(n, c + Vector2(0, rr.y * 0.45), Vector2(rr.x * 0.8, rr.y * 0.4), Color(0.2, 0.16, 0.12, 0.35))
	_soft_glow(n, Vector2(-100, -600), Vector2(1900, 500), Color(1.2, 0.95, 0.45, 0.14), 8)

func _waffle_treeline(n: Node2D) -> void:
	var r := RandomNumberGenerator.new()
	r.seed = 92
	var x := -3400.0
	while x < 3400.0:
		var rr := r.randf_range(150.0, 290.0)
		n.draw_circle(Vector2(x, -620 + r.randf_range(-60, 40)), rr, Color(0.03, 0.07, 0.05))
		x += rr * 0.85
	_grad_rect(n, -3600, -560, 3600, -100, Color(0.03, 0.06, 0.05), Color(0.05, 0.07, 0.07))

func _waffle_pole_sign(n: Node2D) -> void:
	var sx := -2050.0
	var font: Font = UiKit.display()
	n.draw_line(Vector2(sx, -130), Vector2(sx, -1320), Color(0.16, 0.16, 0.18), 26.0)
	n.draw_line(Vector2(sx - 7, -130), Vector2(sx - 7, -1320), Color(0.3, 0.3, 0.34), 6.0)
	_soft_glow(n, Vector2(sx, -1200), Vector2(620, 330), Color(1.6, 1.3, 0.3, 0.55), 8)
	var tile := 96.0
	var rows := ["WAFFLE", "HOUSE"]
	for ri in range(rows.size()):
		var word: String = rows[ri]
		var wlen := word.length()
		var x0 := sx - float(wlen) * tile * 0.5
		var y := -1330.0 + float(ri) * (tile + 8.0)
		for ci in range(wlen):
			var rect := Rect2(x0 + ci * tile, y, tile - 6.0, tile - 6.0)
			n.draw_rect(rect, Color(1.9, 1.55, 0.2))
			n.draw_rect(rect.grow(-6.0), Color(2.1, 1.75, 0.3))
			UiKit.text(n, font, rect.get_center() + Vector2(0, 26), word[ci], 70, Color(0.05, 0.04, 0.02), 1, 0, Color(0, 0, 0, 0), false)
	n.draw_rect(Rect2(sx - 220, -1130, 440, 10), Color(0.2, 0.2, 0.22))

func _waffle_diner(n: Node2D) -> void:
	var x0 := -1500.0
	var x1 := 1400.0
	var base := -120.0
	var roof := -600.0
	var font: Font = UiKit.display()
	# body + flat roof
	n.draw_rect(Rect2(x0, roof, x1 - x0, base - roof), Color(0.3, 0.22, 0.2))
	n.draw_rect(Rect2(x0 - 30, roof - 30, x1 - x0 + 60, 36), Color(0.14, 0.13, 0.15))
	# glowing yellow header with the name
	_soft_glow(n, Vector2((x0 + x1) * 0.5, -560), Vector2(1700, 220), Color(1.4, 1.1, 0.3, 0.2), 8)
	n.draw_rect(Rect2(x0, roof, x1 - x0, 100), Color(1.2, 1.0, 0.14))
	n.draw_rect(Rect2(x0, roof + 100, x1 - x0, 10), Color(0.5, 0.38, 0.06))
	UiKit.text(n, font, Vector2((x0 + x1) * 0.5, -520), "WAFFLE HOUSE", 84, Color(0.05, 0.04, 0.02), 1, 0, Color(0, 0, 0, 0), false)
	# red / white striped awning
	var ax := x0
	var k := 0
	while ax < x1:
		var w := minf(64.0, x1 - ax)
		n.draw_rect(Rect2(ax, roof + 110, w, 70), Color(0.88, 0.12, 0.15) if k % 2 == 0 else Color(0.95, 0.94, 0.9))
		ax += w
		k += 1
	n.draw_colored_polygon(PackedVector2Array([Vector2(x0, roof + 180), Vector2(x1, roof + 180), Vector2(x1 + 40, roof + 215), Vector2(x0 - 40, roof + 215)]), Color(0.12, 0.1, 0.12))
	# window band with warm interior, booths and people
	var wy0 := roof + 215.0
	var wy1 := base - 70.0
	var r := RandomNumberGenerator.new()
	r.seed = 101
	var wx := x0 + 30.0
	while wx < x1 - 60.0:
		var ww := minf(250.0, x1 - 60.0 - wx)
		_grad_rect(n, wx, wy0, wx + ww, wy1, Color(1.05, 0.78, 0.4), Color(0.78, 0.42, 0.14))
		# ceiling lights + counter inside
		n.draw_rect(Rect2(wx + 20, wy0 + 18, ww - 40, 8), Color(1.5, 1.4, 1.1, 0.8))
		n.draw_rect(Rect2(wx, wy1 - 96, ww, 10), Color(0.55, 0.3, 0.12))
		# booths
		n.draw_rect(Rect2(wx + 10, wy1 - 70, ww - 20, 14), Color(0.45, 0.14, 0.08))
		n.draw_rect(Rect2(wx + 18, wy1 - 54, 22, 54), Color(0.45, 0.14, 0.08))
		n.draw_rect(Rect2(wx + ww - 40, wy1 - 54, 22, 54), Color(0.45, 0.14, 0.08))
		# people inside, looking out at the lot
		var cnt := r.randi_range(0, 2)
		for pi in range(cnt):
			var px := wx + 60.0 + float(pi) * (ww - 120.0) / maxf(float(cnt - 1), 1.0) + r.randf_range(-18, 18)
			_sil_person(n, px, wy1 - 30.0, r.randf_range(70, 100), Color(0.22, 0.1, 0.04, 0.92))
		# glass reflection
		n.draw_colored_polygon(PackedVector2Array([Vector2(wx, wy0 + 60), Vector2(wx + ww, wy0 + 10), Vector2(wx + ww, wy0 + 60), Vector2(wx, wy0 + 110)]), Color(1.0, 1.0, 1.0, 0.12))
		n.draw_line(Vector2(wx + ww + 9, wy0), Vector2(wx + ww + 9, wy1), Color(0.12, 0.1, 0.1), 18.0)
		wx += ww + 18.0
	# low brick wall under the glass
	_grad_rect(n, x0, wy1, x1, base, Color(0.36, 0.22, 0.18), Color(0.22, 0.14, 0.12))
	var bx := x0
	while bx < x1:
		n.draw_line(Vector2(bx, wy1), Vector2(bx, base), Color(0, 0, 0, 0.25), 2.0)
		bx += 60.0
	n.draw_line(Vector2(x0, wy1 + 35), Vector2(x1, wy1 + 35), Color(0, 0, 0, 0.25), 2.0)
	# entrance door
	n.draw_rect(Rect2(1060, wy0, 150, base - wy0), Color(1.5, 1.05, 0.55))
	n.draw_rect(Rect2(1060, wy0, 150, base - wy0), Color(0.12, 0.1, 0.1), false, 10.0)
	n.draw_line(Vector2(1135, wy0), Vector2(1135, base), Color(0.12, 0.1, 0.1), 8.0)
	# exterior floodlights
	for fx in [x0 + 80.0, x1 - 80.0]:
		n.draw_rect(Rect2(fx - 24, roof + 115, 48, 24), Color(0.4, 0.4, 0.44))
		_soft_glow(n, Vector2(fx, roof + 140), Vector2(380, 300), Color(1.8, 1.8, 1.7, 0.32), 8)
		n.draw_colored_polygon(PackedVector2Array([Vector2(fx - 24, roof + 139), Vector2(fx + 24, roof + 139), Vector2(fx + 330, base + 40), Vector2(fx - 330, base + 40)]), Color(1.0, 1.0, 0.95, 0.045))
	# the little palm out front
	_palm(n, Vector2(-700, -130), 300.0, 0.1, Color(0.18, 0.14, 0.1), Color(0.08, 0.22, 0.1), 160.0, 55)

func _waffle_cars(n: Node2D) -> void:
	_car(n, 1750, -135, 420.0, 170.0, Color(0.1, 0.1, 0.13), false)
	_car(n, 2300, -135, 470.0, 200.0, Color(0.85, 0.86, 0.88), true)
	_car(n, 2850, -135, 400.0, 170.0, Color(0.32, 0.08, 0.1), false)
	_car(n, -2700, -135, 440.0, 180.0, Color(0.16, 0.2, 0.3), true)

func _waffle_floor(n: Node2D) -> void:
	var y0 := -130.0
	_grad_rect(n, -3400, y0, 3400, 700, Color(0.11, 0.11, 0.15), Color(0.03, 0.03, 0.05))
	# wet reflections of the windows / header / sign / floodlights
	var wx := -1470.0
	while wx < 1340.0:
		var ww := minf(250.0, 1340.0 - wx)
		n.draw_polygon(PackedVector2Array([Vector2(wx + 10, y0), Vector2(wx + ww - 10, y0), Vector2(wx + ww + 40, 380), Vector2(wx - 40, 380)]),
			PackedColorArray([Color(1.2, 0.8, 0.35, 0.16), Color(1.2, 0.8, 0.35, 0.16), Color(1.0, 0.6, 0.2, 0.0), Color(1.0, 0.6, 0.2, 0.0)]))
		wx += 268.0
	n.draw_polygon(PackedVector2Array([Vector2(-1500, y0), Vector2(1400, y0), Vector2(1500, 240), Vector2(-1600, 240)]),
		PackedColorArray([Color(1.4, 1.2, 0.3, 0.07), Color(1.4, 1.2, 0.3, 0.07), Color(1.4, 1.2, 0.3, 0.0), Color(1.4, 1.2, 0.3, 0.0)]))
	n.draw_polygon(PackedVector2Array([Vector2(-2250, y0), Vector2(-1850, y0), Vector2(-1800, 520), Vector2(-2300, 520)]),
		PackedColorArray([Color(1.5, 1.25, 0.25, 0.14), Color(1.5, 1.25, 0.25, 0.14), Color(1.5, 1.25, 0.25, 0.0), Color(1.5, 1.25, 0.25, 0.0)]))
	for fx in [-1420.0, 1320.0]:
		n.draw_polygon(PackedVector2Array([Vector2(fx - 60, y0), Vector2(fx + 60, y0), Vector2(fx + 140, 360), Vector2(fx - 140, 360)]),
			PackedColorArray([Color(1.5, 1.5, 1.4, 0.18), Color(1.5, 1.5, 1.4, 0.18), Color(1.5, 1.5, 1.4, 0.0), Color(1.5, 1.5, 1.4, 0.0)]))
	# puddle glints + parking stripes
	var r := RandomNumberGenerator.new()
	r.seed = 120
	for i in range(26):
		_ellipse(n, Vector2(r.randf_range(-3000, 3000), r.randf_range(-80, 600)), Vector2(r.randf_range(60, 220), r.randf_range(3, 8)), Color(1.0, 0.95, 0.8, 0.07))
	for sx in [-1300.0, -900.0, -500.0, 500.0, 900.0, 1300.0]:
		n.draw_line(Vector2(sx, -100), Vector2(sx * 1.25, 200), Color(0.9, 0.9, 0.85, 0.42), 9.0)
	n.draw_line(Vector2(-3400, 0), Vector2(3400, 0), Color(1, 1, 1, 0.05), 2.0)

func _waffle_fg(n: Node2D) -> void:
	_grad_rect(n, -2600, 460, 2600, 900, Color(0, 0, 0, 0.0), Color(0, 0, 0, 0.4))
	var r := RandomNumberGenerator.new()
	r.seed = 130
	for sx in [-1900.0, 1900.0]:
		for i in range(8):
			n.draw_circle(Vector2(sx + r.randf_range(-260, 260), 560 + r.randf_range(-120, 60)), r.randf_range(80, 160), Color(0.01, 0.02, 0.015))

func _paint_crowd_eyes(n: Node2D, row: int) -> void:
	var r := RandomNumberGenerator.new()
	r.seed = 200 + row * 41
	var base_y := -108.0 if row == 1 else -148.0
	var scale := 1.0 if row == 1 else 0.84
	var x := -2800.0
	var body := Color(0.03, 0.025, 0.04, 0.92)
	var rim: Color = _photo_def.get("rim", Color(1.2, 1.0, 0.8))
	rim.a = 0.45
	while x < 2800.0:
		var w := r.randf_range(44.0, 72.0) * scale
		var h := r.randf_range(105.0, 168.0) * scale
		var head_r := r.randf_range(20.0, 28.0) * scale
		var hx := x
		var hy := base_y - h * 0.75 - head_r * 0.75
		var poly := PackedVector2Array([
			Vector2(x - w * 0.48, base_y), Vector2(x - w * 0.38, base_y - h * 0.6),
			Vector2(x - w * 0.12, base_y - h * 0.74), Vector2(x + w * 0.12, base_y - h * 0.74),
			Vector2(x + w * 0.38, base_y - h * 0.6), Vector2(x + w * 0.48, base_y)])
		n.draw_colored_polygon(poly, body)
		n.draw_circle(Vector2(hx, hy), head_r, body)
		n.draw_arc(Vector2(hx, hy), head_r, -2.5, -0.8, 10, rim, 2.5)
		var eye_y := hy + head_r * 0.15
		var eye_dx := head_r * 0.38
		var ew := head_r * 0.22
		var eh := head_r * 0.14
		for ex in [-eye_dx, eye_dx]:
			n.draw_rect(Rect2(hx + ex - ew * 0.5, eye_y - eh * 0.5, ew, eh), Color(0.95, 0.92, 0.85, 0.85))
			n.draw_rect(Rect2(hx + ex - ew * 0.15, eye_y - eh * 0.35, ew * 0.3, eh * 0.55), Color(0.02, 0.02, 0.03, 0.9))
		x += w * 0.76

func _ellipse(n: Node2D, c: Vector2, r: Vector2, col: Color) -> void:
	var pts := PackedVector2Array()
	for i in range(28):
		var a := TAU * float(i) / 28.0
		pts.append(c + Vector2(cos(a) * r.x, sin(a) * r.y))
	n.draw_colored_polygon(pts, col)

func _paint_fg(n: Node2D) -> void:
	var r := RandomNumberGenerator.new()
	r.seed = 55
	# hanging cables from the top
	for i in range(-6, 7):
		var x := i * 450.0 + r.randf_range(-80, 80)
		n.draw_line(Vector2(x, -1500), Vector2(x + r.randf_range(-30, 30), -740 + r.randf_range(-60, 60)), Color(0.01, 0.01, 0.02), 6.0)
	# dark foreground barricades at the corners
	for sx in [-1900.0, 1900.0]:
		var pts := PackedVector2Array([Vector2(sx - 220, 700), Vector2(sx - 160, 380), Vector2(sx + 160, 380), Vector2(sx + 220, 700)])
		n.draw_colored_polygon(pts, Color(0.01, 0.01, 0.015, 0.97))
		n.draw_line(Vector2(sx - 150, 400), Vector2(sx + 150, 400), Color(1.2, 0.9, 0.1, 0.5), 5.0)
