class_name Stage
extends Node2D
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

var layers := []        # [Layer, parallax_x, parallax_y]
var fg_layers := []
var beams := []
var t := 0.0
var crowd_rows := []
var rng := RandomNumberGenerator.new()
var floor_glow := 0.0

func _ready() -> void:
	rng.seed = 424242
	_add_layer("sky", 0.0, 0.0, _paint_sky, -100)
	_add_layer("wall", 0.38, 0.12, _paint_wall, -90)
	_add_layer("crowd_far", 0.55, 0.15, _paint_crowd.bind(0), -80)
	_add_layer("crowd_near", 0.72, 0.2, _paint_crowd.bind(1), -70)
	_add_layer("ring", 0.9, 0.0, _paint_ropes, -60)
	_add_layer("floor", 1.0, 1.0, _paint_floor, -50)
	_add_beams()
	_add_fg("fg", 1.28, 1.0, _paint_fg, 50)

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

func update_camera(cam_pos: Vector2, zoom: float) -> void:
	var d := cam_pos - REST
	for e in layers:
		var l: Layer = e[0]
		l.position = Vector2(d.x * (1.0 - float(e[1])), d.y * (1.0 - float(e[2])))
		if l.name == "crowd_near":
			l.position.y += sin(t * 5.0) * 4.0
		elif l.name == "crowd_far":
			l.position.y += sin(t * 3.7 + 1.0) * 3.0
	for e in fg_layers:
		var l: Layer = e[0]
		l.position = Vector2(d.x * (1.0 - float(e[1])), d.y * (1.0 - float(e[2])))
	for b in beams:
		var p: Polygon2D = b[0]
		var par := 0.55
		p.position = Vector2(d.x * (1.0 - par) + float(b[1]), -980.0 + d.y * (1.0 - par))
		p.rotation = sin(t * 0.6 + float(b[2])) * 0.2 + (float(b[1]) * 0.00004)

func _process(delta: float) -> void:
	t += delta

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
	# hazard stripes at the arena limits
	for sx in [-1500.0, 1500.0]:
		for k in range(8):
			var xx: float = sx + (k - 4) * 14.0
			n.draw_line(Vector2(xx, 2), Vector2(xx + 10.0, 22), Color(1.2, 0.9, 0.1, 0.5), 5.0)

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
