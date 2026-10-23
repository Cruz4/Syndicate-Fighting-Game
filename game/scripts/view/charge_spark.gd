extends Node2D
## Traveling held-B hit. Shape comes from the fighter, not the stock orb.

const ChargeFx := preload("res://scripts/view/charge_fx.gd")

var shape := "bolt"
var col := Color(1, 1, 1)
var ratio := 1.0
var facing := 1
var age := 0

func setup(fid: String, theme: Color, charge: float, dirn: int) -> void:
	shape = ChargeFx.shape_for(fid)
	col = theme
	ratio = clampf(charge, 0.05, 1.0)
	facing = dirn if dirn != 0 else 1
	var mat := CanvasItemMaterial.new()
	mat.blend_mode = CanvasItemMaterial.BLEND_MODE_ADD
	material = mat

func sync(charge: float, dirn: int, frame: int) -> void:
	ratio = clampf(charge, 0.05, 1.0)
	facing = dirn if dirn != 0 else 1
	age = frame
	queue_redraw()

func _draw() -> void:
	var s := lerpf(28.0, 78.0, ratio)
	var pulse := 0.82 + 0.18 * sin(float(age) * 0.7)
	var hot := col.lerp(Color(3, 3, 3), 0.35)
	match shape:
		"meatball":
			draw_circle(Vector2.ZERO, s * pulse, Color(col.r, col.g * 0.45, col.b * 0.2, 0.9))
			draw_circle(Vector2(s * 0.15, -s * 0.1), s * 0.45, Color(hot.r, hot.g, hot.b, 0.7))
			for i in range(4):
				var drip := Vector2(sin(float(age + i)) * s * 0.3, s * 0.4 + float(i) * 8.0)
				draw_circle(drip, s * 0.18, Color(col.r, col.g * 0.3, 0.05, 0.75))
		"cleaver":
			draw_rect(Rect2(-s * 0.15, -s * 0.9, s * 0.3, s * 1.5), hot)
			draw_colored_polygon(PackedVector2Array([
				Vector2(s * 0.2, -s), Vector2(s * 1.3, -s * 0.15), Vector2(s * 0.2, s * 0.7),
			]), Color(col.r, col.g, col.b, 0.85))
		"plate":
			draw_arc(Vector2.ZERO, s, 0.2, PI - 0.2, 24, hot, 8.0)
			draw_line(Vector2(-s, s * 0.2), Vector2(s, s * 0.2), hot, 6.0)
		"byte":
			for i in range(5):
				var w := s * (0.25 + 0.1 * float(i % 2))
				draw_rect(Rect2(float(facing) * float(i) * w * 0.8 - s * 0.4, -w * 0.5, w, w), hot)
		"iron":
			draw_arc(Vector2.ZERO, s * 0.8, 0, TAU, 6, hot, 10.0)
			draw_circle(Vector2.ZERO, s * 0.28, Color(3, 3, 3, 0.8))
		"void":
			draw_arc(Vector2.ZERO, s, 0, TAU, 32, Color(col.r * 0.4, col.g * 0.2, col.b, 0.3), s * 0.45)
			draw_arc(Vector2.ZERO, s * 0.95, 0, TAU, 28, hot, 3.0)
		"note":
			draw_circle(Vector2(-s * 0.2, s * 0.2), s * 0.38, hot)
			draw_line(Vector2(s * 0.1, s * 0.05), Vector2(s * 0.1, -s), hot, 5.0)
			draw_line(Vector2(s * 0.1, -s), Vector2(s * 0.7, -s * 0.6), hot, 4.0)
		"tide":
			for i in range(3):
				var y := -s * 0.4 + float(i) * s * 0.35
				draw_arc(Vector2(0, y), s * 0.85, PI, TAU, 16, hot, 5.0)
		"glyph":
			draw_arc(Vector2.ZERO, s, 0, TAU, 5, hot, 4.0)
			draw_line(Vector2(0, -s), Vector2(0, s), hot, 3.0)
			draw_line(Vector2(-s * 0.6, -s * 0.2), Vector2(s * 0.6, s * 0.45), hot, 3.0)
		"drip":
			draw_circle(Vector2(0, -s * 0.2), s * 0.55, Color(col.r * 0.6, col.g, col.b * 0.3, 0.8))
			draw_colored_polygon(PackedVector2Array([
				Vector2(-s * 0.28, 0), Vector2(s * 0.28, 0), Vector2(0, s),
			]), hot)
		"slash":
			for i in range(3):
				var o := float(i - 1) * s * 0.28
				draw_line(Vector2(-s + o, s * 0.4), Vector2(s + o, -s * 0.5), hot, 4.0 + float(i))
		"bolt":
			draw_colored_polygon(PackedVector2Array([
				Vector2(-s * 0.15, -s), Vector2(s * 0.35, -s * 0.1), Vector2(0, -s * 0.1),
				Vector2(s * 0.2, s), Vector2(-s * 0.35, 0), Vector2(0, 0),
			]), hot)
		"flame":
			draw_colored_polygon(PackedVector2Array([
				Vector2(0, -s * 1.2), Vector2(s * 0.45, 0), Vector2(0, s * 0.3), Vector2(-s * 0.45, 0),
			]), hot)
			draw_colored_polygon(PackedVector2Array([
				Vector2(0, -s * 0.7), Vector2(s * 0.2, 0), Vector2(-s * 0.2, 0),
			]), Color(3, 3, 2, 0.8))
		"coin":
			draw_circle(Vector2.ZERO, s * 0.7, Color(col.r, col.g, col.b * 0.4, 0.85))
			draw_arc(Vector2.ZERO, s * 0.45, 0, TAU, 16, Color(3, 3, 1.4, 0.8), 3.0)
		"petal":
			for i in range(5):
				var a := TAU * float(i) / 5.0 + float(age) * 0.05
				draw_circle(Vector2(cos(a), sin(a)) * s * 0.45, s * 0.32, Color(col.r, col.g * 0.7, col.b, 0.75))
		"cube":
			draw_rect(Rect2(-s * 0.45, -s * 0.45, s * 0.9, s * 0.9), hot)
			draw_rect(Rect2(-s * 0.2, -s * 0.7, s * 0.4, s * 0.35), Color(3, 3, 3, 0.7))
		"bass":
			for i in range(4):
				var h := s * (0.4 + 0.25 * float((age + i) % 3))
				draw_rect(Rect2(-s + float(i) * s * 0.55, -h * 0.5, s * 0.28, h), hot)
		"gear":
			draw_arc(Vector2.ZERO, s * 0.55, 0, TAU, 18, hot, 8.0)
			for i in range(8):
				var a2 := TAU * float(i) / 8.0
				draw_line(Vector2(cos(a2), sin(a2)) * s * 0.45, Vector2(cos(a2), sin(a2)) * s, hot, 6.0)
		"shard":
			draw_colored_polygon(PackedVector2Array([
				Vector2(s, 0), Vector2(-s * 0.2, -s * 0.35), Vector2(-s * 0.55, 0), Vector2(-s * 0.2, s * 0.35),
			]), hot)
		"mist":
			draw_circle(Vector2(-s * 0.2, 0), s * 0.5, Color(col.r, col.g, col.b, 0.35))
			draw_circle(Vector2(s * 0.25, -s * 0.15), s * 0.4, Color(col.r, col.g, col.b, 0.28))
			draw_circle(Vector2(0, s * 0.2), s * 0.33, Color(3, 3, 3, 0.25))
		"ink":
			draw_circle(Vector2.ZERO, s * 0.6, Color(col.r * 0.2, col.g * 0.2, col.b * 0.3, 0.9))
			draw_circle(Vector2(s * 0.35, -s * 0.2), s * 0.28, hot)
			draw_circle(Vector2(-s * 0.4, s * 0.15), s * 0.18, hot)
		"static":
			for i in range(5):
				var y2 := -s + float(i) * s * 0.45
				var wob := sin(float(age + i * 3)) * s * 0.2
				draw_line(Vector2(-s + wob, y2), Vector2(s * 0.3 + wob, y2), hot, 3.0)
		"mask":
			draw_arc(Vector2.ZERO, s * 0.75, 0, TAU, 24, hot, 6.0)
			draw_arc(Vector2(0, s * 0.15), s * 0.35, 0.2, PI - 0.2, 12, Color(3, 3, 3, 0.8), 3.0)
		_:
			draw_circle(Vector2.ZERO, s * 0.45, hot)
			draw_line(Vector2(-s, 0), Vector2(s, 0), hot, 4.0)
