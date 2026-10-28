class_name UiKit
extends RefCounted
## Shared look for every menu / HUD element: fonts, colours and metallic / glass drawing helpers.

const GOLD := Color(0.93, 0.76, 0.38)
const GOLD_HI := Color(1.0, 0.94, 0.72)
const GOLD_LO := Color(0.50, 0.34, 0.12)
const HOT := Color(1.0, 0.165, 0.353)
const HOT2 := Color(1.0, 0.478, 0.094)
const CYAN := Color(0.133, 0.906, 1.0)
const DIM := Color(0.557, 0.576, 0.678)
const INK := Color(0.024, 0.024, 0.039)
const STEEL := Color(0.62, 0.68, 0.78)
const P1 := Color(0.133, 0.906, 1.0)
const P2 := Color(1.0, 0.165, 0.353)

static func pingpong(time: float, span: float) -> float:
	var loop := span * 2.0
	if loop <= 0.001:
		return 0.0
	var f := fposmod(time, loop)
	return f if f <= span else loop - f

static var _disp: Font = null
static var _body: Font = null

static func display() -> Font:
	if _disp == null:
		var s := SystemFont.new()
		s.font_names = PackedStringArray(["Segoe UI Black", "Arial Black", "Bahnschrift", "Segoe UI"])
		s.font_weight = 800
		var v := FontVariation.new()
		v.base_font = s
		v.spacing_glyph = 1
		v.spacing_space = 6
		_disp = v
	return _disp

static func body() -> Font:
	if _body == null:
		var s := SystemFont.new()
		s.font_names = PackedStringArray(["Segoe UI Semibold", "Segoe UI", "Bahnschrift", "Arial"])
		s.font_weight = 600
		var v := FontVariation.new()
		v.base_font = s
		v.spacing_glyph = 0
		v.spacing_space = 4
		_body = v
	return _body

static func player_color(i: int) -> Color:
	return P1 if i == 0 else P2

static func alpha(c: Color, a: float) -> Color:
	return Color(c.r, c.g, c.b, c.a * a)

static func mul(c: Color, k: float) -> Color:
	return Color(c.r * k, c.g * k, c.b * k, c.a)

# ---------------------------------------------------------------------------------------------
# text
# ---------------------------------------------------------------------------------------------
## align: 0 left, 1 center, 2 right (relative to pos.x).  Baseline at pos.y.
static func text(c: CanvasItem, f: Font, pos: Vector2, s: String, size: int, col: Color, align: int = 0,
		outline: int = 0, glow: Color = Color(0, 0, 0, 0), shadow: bool = true) -> void:
	var w := f.get_string_size(s, HORIZONTAL_ALIGNMENT_LEFT, -1, size).x
	var x := pos.x
	if align == 1:
		x -= w * 0.5
	elif align == 2:
		x -= w
	var p := Vector2(x, pos.y)
	if glow.a > 0.0:
		c.draw_string_outline(f, p, s, HORIZONTAL_ALIGNMENT_LEFT, -1, size, size / 5 + 6, alpha(glow, 0.18))
		c.draw_string_outline(f, p, s, HORIZONTAL_ALIGNMENT_LEFT, -1, size, size / 9 + 3, alpha(glow, 0.38))
	if shadow:
		c.draw_string(f, p + Vector2(0, size * 0.045 + 2.0), s, HORIZONTAL_ALIGNMENT_LEFT, -1, size, Color(0, 0, 0, 0.55 * col.a))
	if outline > 0:
		c.draw_string_outline(f, p, s, HORIZONTAL_ALIGNMENT_LEFT, -1, size, outline, Color(0, 0, 0, col.a))
	c.draw_string(f, p, s, HORIZONTAL_ALIGNMENT_LEFT, -1, size, col)

static func wrap_words(f: Font, s: String, size: int, width: float) -> PackedStringArray:
	var lines := PackedStringArray()
	var raw := s.strip_edges()
	if raw == "" or width <= 8.0:
		lines.append(raw)
		return lines
	for para in raw.split("\n"):
		var cur := ""
		for word in String(para).split(" ", false):
			var trial := word if cur == "" else cur + " " + word
			if f.get_string_size(trial, HORIZONTAL_ALIGNMENT_LEFT, -1, size).x <= width:
				cur = trial
			elif cur == "":
				lines.append(word)
			else:
				lines.append(cur)
				cur = word
		if cur != "":
			lines.append(cur)
	if lines.is_empty():
		lines.append(raw)
	return lines

static func text_block(c: CanvasItem, f: Font, pos: Vector2, s: String, size: int, col: Color, width: float,
		outline: int = 0, line_h: float = -1.0) -> float:
	var lh := line_h if line_h > 0.0 else float(size + 5)
	var y := 0.0
	for line in wrap_words(f, s, size, width):
		text(c, f, pos + Vector2(0, y), line, size, col, 0, outline)
		y += lh
	return maxf(y, lh)

## Metallic text: dark body with bright top half (drawn twice, the top clipped by a transform trick).
static func gold_text(c: CanvasItem, f: Font, pos: Vector2, s: String, size: int, align: int = 1, glow: float = 0.0, a: float = 1.0) -> void:
	text(c, f, pos, s, size, Color(GOLD.r, GOLD.g, GOLD.b, a), align, size / 12 + 2,
		Color(1.0, 0.7, 0.2, glow) if glow > 0.0 else Color(0, 0, 0, 0))
	# highlight band
	var w := f.get_string_size(s, HORIZONTAL_ALIGNMENT_LEFT, -1, size).x
	var x := pos.x - (w * 0.5 if align == 1 else (w if align == 2 else 0.0))
	c.draw_string(f, Vector2(x, pos.y - size * 0.07), s, HORIZONTAL_ALIGNMENT_LEFT, -1, size, Color(GOLD_HI.r, GOLD_HI.g, GOLD_HI.b, 0.55 * a))

## Text sheared to look italic / fast.
static func slanted(c: CanvasItem, f: Font, pos: Vector2, s: String, size: int, col: Color, align: int = 0,
		outline: int = 0, glow: Color = Color(0, 0, 0, 0), skew: float = 0.22) -> void:
	c.draw_set_transform_matrix(Transform2D(Vector2(1, 0), Vector2(-skew, 1), pos))
	text(c, f, Vector2.ZERO, s, size, col, align, outline, glow)
	c.draw_set_transform_matrix(Transform2D.IDENTITY)

# ---------------------------------------------------------------------------------------------
# shapes
# ---------------------------------------------------------------------------------------------
## Parallelogram slice [f0,f1] of a bar.  Not mirrored: bottom-left leans out.
static func para(x: float, y: float, w: float, h: float, s: float, f0: float = 0.0, f1: float = 1.0, mirror: bool = false) -> PackedVector2Array:
	var rw := w - s
	var a := rw * f0
	var b := rw * f1
	if not mirror:
		return PackedVector2Array([Vector2(x + s + a, y), Vector2(x + s + b, y), Vector2(x + b, y + h), Vector2(x + a, y + h)])
	return PackedVector2Array([Vector2(x + a, y), Vector2(x + b, y), Vector2(x + s + b, y + h), Vector2(x + s + a, y + h)])

static func fill_v(c: CanvasItem, pts: PackedVector2Array, top: Color, bot: Color) -> void:
	# pts order: top-left, top-right, bottom-right, bottom-left
	c.draw_polygon(pts, PackedColorArray([top, top, bot, bot]))

static func fill_h(c: CanvasItem, pts: PackedVector2Array, left: Color, right: Color) -> void:
	c.draw_polygon(pts, PackedColorArray([left, right, right, left]))

static func outline(c: CanvasItem, pts: PackedVector2Array, col: Color, w: float = 2.0) -> void:
	var p := pts.duplicate()
	p.append(pts[0])
	c.draw_polyline(p, col, w, true)

static func rect_pts(r: Rect2) -> PackedVector2Array:
	return PackedVector2Array([r.position, Vector2(r.end.x, r.position.y), r.end, Vector2(r.position.x, r.end.y)])

## Plate with cut corners (octagon-ish), good for cards and chips.
static func cut_plate(r: Rect2, cut: float) -> PackedVector2Array:
	return PackedVector2Array([
		Vector2(r.position.x + cut, r.position.y), Vector2(r.end.x - cut, r.position.y),
		Vector2(r.end.x, r.position.y + cut), Vector2(r.end.x, r.end.y - cut),
		Vector2(r.end.x - cut, r.end.y), Vector2(r.position.x + cut, r.end.y),
		Vector2(r.position.x, r.end.y - cut), Vector2(r.position.x, r.position.y + cut)])

static func diamond(c: CanvasItem, ctr: Vector2, r: float, fill: Color, edge: Color) -> void:
	var pts := PackedVector2Array([ctr + Vector2(0, -r), ctr + Vector2(r, 0), ctr + Vector2(0, r), ctr + Vector2(-r, 0)])
	c.draw_colored_polygon(pts, fill)
	outline(c, pts, edge, 2.0)

## Glass panel: dark gradient, inner highlight, gold hairline border.
static func glass(c: CanvasItem, pts: PackedVector2Array, tint: Color = Color(0.05, 0.07, 0.13), a: float = 0.88, border: Color = GOLD, edge_w: float = 2.0) -> void:
	var top := Color(tint.r * 2.2, tint.g * 2.2, tint.b * 2.2, a)
	var bot := Color(tint.r * 0.5, tint.g * 0.5, tint.b * 0.5, a)
	var ys := PackedFloat32Array()
	var mn := 1.0e9
	var mx := -1.0e9
	for p in pts:
		mn = minf(mn, p.y)
		mx = maxf(mx, p.y)
	var cols := PackedColorArray()
	for p in pts:
		cols.append(top.lerp(bot, (p.y - mn) / maxf(mx - mn, 1.0)))
	c.draw_polygon(pts, cols)
	if border.a > 0.0:
		outline(c, pts, border, edge_w)

static func hline_glow(c: CanvasItem, x0: float, x1: float, y: float, col: Color, w: float = 2.0) -> void:
	c.draw_line(Vector2(x0, y), Vector2(x1, y), alpha(col, 0.25), w * 5.0)
	c.draw_line(Vector2(x0, y), Vector2(x1, y), alpha(col, 0.9), w)

## Soft vignette around the screen.
static func vignette(c: CanvasItem, w: float, h: float, a: float = 0.55) -> void:
	var edge := Color(0, 0, 0, a)
	var clear := Color(0, 0, 0, 0)
	var t := 260.0
	c.draw_polygon(PackedVector2Array([Vector2(0, 0), Vector2(w, 0), Vector2(w, t), Vector2(0, t)]), PackedColorArray([edge, edge, clear, clear]))
	c.draw_polygon(PackedVector2Array([Vector2(0, h - t), Vector2(w, h - t), Vector2(w, h), Vector2(0, h)]), PackedColorArray([clear, clear, edge, edge]))
	var s := 360.0
	c.draw_polygon(PackedVector2Array([Vector2(0, 0), Vector2(s, 0), Vector2(s, h), Vector2(0, h)]), PackedColorArray([edge, clear, clear, edge]))
	c.draw_polygon(PackedVector2Array([Vector2(w - s, 0), Vector2(w, 0), Vector2(w, h), Vector2(w - s, h)]), PackedColorArray([clear, edge, edge, clear]))

# ---------------------------------------------------------------------------------------------
# portraits
# ---------------------------------------------------------------------------------------------
## Texture-space rectangle of a fighter's head and shoulders (idle pose).
static func head_region(d: FighterDef, wide: float = 0.42) -> Rect2:
	if d.raw.has("portrait"):
		var p: Dictionary = d.raw["portrait"]
		return Rect2(float(p["x"]), float(p["y"]), float(p["s"]), float(p["s"]))
	var sc := maxf(d.scale, 0.01)
	var tex_h := d.idle_top / sc
	var side := tex_h * wide
	var cx := 256.0
	var cy := 430.0 - tex_h + side * 0.42
	var core = d.cel_box("idle", 0, "core")
	var bbox = d.cel_box("idle", 0, "bbox")
	if core != null:
		cx = 256.0 + (float(core[0]) + float(core[2])) * 0.5 / sc
		# cape / props push bbox far wider than the body: sit on the torso, not the cloth
		var body_w := float(core[2]) - float(core[0])
		var box_w := body_w
		if bbox != null:
			box_w = float(bbox[2]) - float(bbox[0])
		var head_up := float(core[1]) + (float(core[3]) - float(core[1])) * (0.52 if box_w > body_w * 1.8 else 0.78)
		cy = 430.0 - head_up / sc
	return Rect2(cx - side * 0.5, cy - side * 0.5, side, side)

## Full-body region of a fighter's idle pose.
static func body_region(d: FighterDef) -> Rect2:
	var tex_h := d.idle_top / maxf(d.scale, 0.01)
	var h := tex_h * 1.12
	var w := h * 0.78
	return Rect2(256.0 - w * 0.5, 430.0 - tex_h - h * 0.04, w, h)

## Draws a texture region into a polygon (so portraits can be slanted / cut), via UV mapping.
static func tex_poly(c: CanvasItem, tex: Texture2D, pts: PackedVector2Array, dst: Rect2, src: Rect2, flip: bool = false, mod: Color = Color(1, 1, 1, 1)) -> void:
	if tex == null:
		return
	var ts := Vector2(tex.get_width(), tex.get_height())
	var uvs := PackedVector2Array()
	for p in pts:
		var u := (p.x - dst.position.x) / dst.size.x
		var v := (p.y - dst.position.y) / dst.size.y
		if flip:
			u = 1.0 - u
		uvs.append(Vector2(src.position.x + u * src.size.x, src.position.y + v * src.size.y) / ts)
	var cols := PackedColorArray()
	for i in range(pts.size()):
		cols.append(mod)
	c.draw_polygon(pts, cols, uvs, tex)

## Fighter portrait with the fighter's palette (alt) applied to the sprite only.
## Layers: backdrop (self) -> face (palette shader) -> rim (frame, dimming).
class Portrait extends Control:
	var def: FighterDef
	var pal := 0
	var flip := false
	var frame_col := Color(1, 1, 1)
	var shape := 0           # 0 = parallelogram, 1 = cut plate
	var slant := 18.0
	var wide := 0.42
	var dim := 0.0           # 0..1 black overlay
	var face: Control
	var rim: Control

	func _init() -> void:
		mouse_filter = Control.MOUSE_FILTER_IGNORE
		face = Face.new()
		face.p = self
		face.mouse_filter = Control.MOUSE_FILTER_IGNORE
		face.texture_filter = TEXTURE_FILTER_LINEAR
		face.set_anchors_preset(Control.PRESET_FULL_RECT)
		add_child(face)
		rim = Rim.new()
		rim.p = self
		rim.mouse_filter = Control.MOUSE_FILTER_IGNORE
		rim.set_anchors_preset(Control.PRESET_FULL_RECT)
		add_child(rim)

	func set_fighter(d: FighterDef, alt: int) -> void:
		if def == d and pal == alt and face.material != null:
			return
		def = d
		pal = alt
		if d == null:
			face.material = null
		else:
			face.material = Palettes.make_material(alt, d.id)
		redraw_all()

	func redraw_all() -> void:
		queue_redraw()
		face.queue_redraw()
		rim.queue_redraw()

	func shape_pts() -> PackedVector2Array:
		if def != null and def.portrait_texture() != null:
			return PackedVector2Array([
				Vector2.ZERO, Vector2(size.x, 0), Vector2(size.x, size.y), Vector2(0, size.y),
			])
		if shape == 0:
			return UiKit.para(0, 0, size.x, size.y, slant, 0.0, 1.0, flip)
		return UiKit.cut_plate(Rect2(Vector2.ZERO, size), slant)

	func _draw() -> void:
		var pts := shape_pts()
		var cols := PackedColorArray()
		for q in pts:
			cols.append(Color(0.05, 0.07, 0.14).lerp(Color(0.16, 0.19, 0.32), 1.0 - q.y / maxf(size.y, 1.0)))
		draw_polygon(pts, cols)

	class Face extends Control:
		var p: Portrait
		func _draw() -> void:
			if p == null or p.def == null:
				return
			var shot := p.def.portrait_texture()
			if shot != null:
				draw_texture_rect(shot, Rect2(Vector2.ZERO, size), false)
				return
			var clip := p.def.portrait_clip()
			var cel := p.def.portrait_cel()
			if clip == "":
				return
			UiKit.tex_poly(self, p.def.texture(clip, cel), p.shape_pts(), Rect2(Vector2.ZERO, p.size), UiKit.head_region(p.def, p.wide), p.flip)

	class Rim extends Control:
		var p: Portrait
		func _draw() -> void:
			if p == null:
				return
			var pts := p.shape_pts()
			if p.dim > 0.0:
				draw_colored_polygon(pts, Color(0, 0, 0, p.dim))
			UiKit.outline(self, pts, UiKit.alpha(p.frame_col, 0.35), 7.0)
			UiKit.outline(self, pts, p.frame_col, 2.5)

