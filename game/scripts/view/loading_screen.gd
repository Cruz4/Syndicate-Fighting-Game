class_name LoadingScreen
extends CanvasLayer
## VS sting: fighters walk in on their walk cycle. Own canvas so the fight camera cannot crop it.

const ClassKit := preload("res://scripts/sim/class_kit.gd")

const W := 1920.0
const H := 1080.0
const GROUND := 820.0
const REST0 := 380.0
const REST1 := W - 380.0
const WALK_SPEED := 560.0
const START_OFF := 760.0

var id0 := ""
var id1 := ""
var alts: Array = [0, 0]
var progress := 0.0
var t := 0.0
var leaving := 0.0
var d0: FighterDef
var d1: FighterDef
var sp0 := Sprite2D.new()
var sp1 := Sprite2D.new()
var ghost0 := Sprite2D.new()
var ghost1 := Sprite2D.new()
var scale0 := 2.0
var scale1 := 2.0
var clip0 := "walk_forward"
var clip1 := "walk_forward"
var last_sig := ["", ""]
var x := [REST0 - START_OFF, REST1 + START_OFF]
var phase := "in"
var both_off := false
var haze := [0.0, 0.0]
var impact := 0.0
var flash := 0.0
var shake := 0.0
var board: Control
var front: Control
var rematch := false

class Back extends Control:
	var m: LoadingScreen
	func _draw() -> void:
		if m != null:
			m.paint_back(self)

class Front extends Control:
	var m: LoadingScreen
	func _draw() -> void:
		if m != null:
			m.paint_front(self)

func _ready() -> void:
	if board != null:
		return
	layer = 55
	process_mode = Node.PROCESS_MODE_ALWAYS
	board = Back.new()
	board.m = self
	board.set_anchors_preset(Control.PRESET_FULL_RECT)
	board.mouse_filter = Control.MOUSE_FILTER_STOP
	add_child(board)
	front = Front.new()
	front.m = self
	front.z_index = 12
	front.set_anchors_preset(Control.PRESET_FULL_RECT)
	front.mouse_filter = Control.MOUSE_FILTER_IGNORE
	add_child(front)

func setup(a: String, b: String, cols: Array = [0, 0], warm: bool = false) -> void:
	if board == null:
		_ready()
	id0 = a
	id1 = b
	alts = cols
	rematch = warm
	d0 = FighterDef.load_by_id(id0)
	d1 = FighterDef.load_by_id(id1)
	clip0 = _walk_clip(d0)
	clip1 = _walk_clip(d1)
	var alt0 := int(alts[0]) if alts.size() > 0 else 0
	var alt1 := int(alts[1]) if alts.size() > 1 else 1
	_prep(ghost0, d0, alt0, false, -1)
	_prep(sp0, d0, alt0, false, 0)
	_prep(ghost1, d1, alt1, true, -1)
	_prep(sp1, d1, alt1, true, 0)
	scale0 = _fit_scale(d0)
	scale1 = _fit_scale(d1)
	sp0.scale = Vector2(scale0, scale0)
	sp1.scale = Vector2(scale1, scale1)
	ghost0.scale = sp0.scale
	ghost1.scale = sp1.scale
	if warm:
		x = [REST0, REST1]
		phase = "wait"
		impact = 1.0
		flash = 1.0
		shake = 5.0
	else:
		x = [REST0 - START_OFF, REST1 + START_OFF]
		phase = "in"
		impact = 0.0
		flash = 0.0
		shake = 0.0
	both_off = false
	haze = [0.0, 0.0]
	sp0.flip_h = false
	sp1.flip_h = true
	sp0.position = Vector2(round(x[0]), GROUND)
	sp1.position = Vector2(round(x[1]), GROUND)
	if not warm:
		_preload_clip(d0, clip0)
		_preload_clip(d0, "idle")
		_preload_clip(d1, clip1)
		_preload_clip(d1, "idle")
	_apply_cel(sp0, ghost0, d0, "idle" if warm else clip0, 0, 0)
	_apply_cel(sp1, ghost1, d1, "idle" if warm else clip1, 0, 1)

func _walk_clip(d: FighterDef) -> String:
	if d == null:
		return "idle"
	if d.has_clip("walk_forward"):
		return "walk_forward"
	if d.has_clip("walk"):
		return "walk"
	if d.has_clip("dash"):
		return "dash"
	return "idle"

func _fit_scale(d: FighterDef) -> float:
	if d == null:
		return 2.0
	var tex_h := d.idle_top / maxf(d.scale, 0.01)
	var k := 600.0 / maxf(tex_h, 80.0)
	return snappedf(k, 0.05)

func _preload_clip(d: FighterDef, n: String) -> void:
	if d == null or not d.has_clip(n):
		return
	for i in range(d.clip_cels(n)):
		d.texture(n, i)

func _prep(sp: Sprite2D, d: FighterDef, alt: int, flip: bool, z: int) -> void:
	sp.centered = false
	sp.offset = Vector2(-256, -430)
	sp.flip_h = flip
	sp.z_index = z
	sp.texture_filter = CanvasItem.TEXTURE_FILTER_LINEAR
	sp.texture_repeat = CanvasItem.TEXTURE_REPEAT_DISABLED
	if d != null:
		sp.texture = d.texture("idle", 0)
		sp.material = Palettes.make_material(alt, d.id)
	if z < 0:
		sp.modulate = Color(1, 1, 1, 0.0)
	if sp.get_parent() == null:
		board.add_child(sp)

func set_progress(p: float) -> void:
	progress = clampf(p, 0.0, 1.0)
	if progress >= 0.90 and phase != "out":
		_begin_exit()
	if board:
		board.queue_redraw()
	if front:
		front.queue_redraw()

func _begin_exit() -> void:
	if phase == "out":
		return
	phase = "out"
	sp0.flip_h = true
	sp1.flip_h = false

func play_out(quick: bool = false) -> void:
	if quick:
		both_off = true
		leaving = 0.001
		while leaving < 1.0:
			await get_tree().process_frame
		return
	_begin_exit()
	while not both_off:
		await get_tree().process_frame
	leaving = 0.001
	while leaving < 1.0:
		await get_tree().process_frame

func _process(delta: float) -> void:
	t += delta
	if leaving > 0.0:
		leaving = minf(1.0, leaving + delta * 6.0)
		var fade := 1.0 - leaving
		if board:
			board.modulate = Color(1, 1, 1, fade)
		if front:
			front.modulate = Color(1, 1, 1, fade)
	impact = maxf(0.0, impact - delta * 1.35)
	flash = maxf(0.0, flash - delta * 2.4)
	shake = maxf(0.0, shake - delta * 14.0)
	if board:
		board.position = Vector2(sin(t * 19.0) * shake * 0.18, cos(t * 15.0) * shake * 0.1)
	var tick := int(t * 60.0)
	_step(delta, tick)
	_sync_ghost(ghost0, sp0, 0, delta)
	_sync_ghost(ghost1, sp1, 1, delta)
	if board:
		board.queue_redraw()
	if front:
		front.queue_redraw()

func _step(delta: float, tick: int) -> void:
	var walking := [false, false]
	match phase:
		"in":
			x[0] = minf(x[0] + WALK_SPEED * delta, REST0)
			x[1] = maxf(x[1] - WALK_SPEED * delta, REST1)
			walking[0] = x[0] < REST0 - 0.5
			walking[1] = x[1] > REST1 + 0.5
			if not walking[0] and not walking[1]:
				phase = "wait"
				impact = 1.0
				flash = 1.0
				shake = 7.0
				if progress >= 0.90:
					_begin_exit()
		"wait":
			if progress >= 0.90:
				_begin_exit()
		"out":
			x[0] -= WALK_SPEED * delta
			x[1] += WALK_SPEED * delta
			walking[0] = true
			walking[1] = true
			if x[0] < -300.0 and x[1] > W + 300.0:
				both_off = true
	_pose(sp0, ghost0, d0, clip0, x[0], walking[0], tick, 0)
	_pose(sp1, ghost1, d1, clip1, x[1], walking[1], tick, 1)

func _pose(sp: Sprite2D, ghost: Sprite2D, d: FighterDef, walk: String, px: float, walking: bool, tick: int, who: int) -> void:
	if d == null:
		return
	sp.position = Vector2(round(px), GROUND)
	var clip := walk if walking else "idle"
	if not d.has_clip(clip):
		clip = "idle"
	var rate := 2.0 if walking else 1.0
	_apply_cel(sp, ghost, d, clip, d.cel_at(clip, d.play_tick(clip, tick, rate)), who)

func _apply_cel(sp: Sprite2D, ghost: Sprite2D, d: FighterDef, clip: String, cel: int, who: int) -> void:
	var sig := "%s:%d" % [clip, cel]
	if sig == last_sig[who]:
		return
	last_sig[who] = sig
	var tex := d.texture(clip, cel)
	if tex == null:
		return
	if sp.texture != null and sp.texture != tex:
		ghost.texture = sp.texture
		ghost.position = sp.position
		ghost.flip_h = sp.flip_h
		ghost.scale = sp.scale
		haze[who] = 1.0
	sp.texture = tex
	sp.modulate = Color(1, 1, 1, 1)

func _sync_ghost(ghost: Sprite2D, sp: Sprite2D, who: int, delta: float) -> void:
	haze[who] = maxf(0.0, float(haze[who]) - delta * 4.2)
	var smear: float = float(haze[who])
	smear *= smear
	var trail := -1.0 if who == 0 else 1.0
	if phase == "out":
		trail = -trail
	if phase == "wait":
		trail = 0.0
	ghost.flip_h = sp.flip_h
	ghost.scale = sp.scale
	ghost.position = sp.position + Vector2(trail * 14.0 * smear, 0.0)
	ghost.modulate = Color(1, 1, 1, smear * 0.28)

func _fighter_subtitle(d: FighterDef) -> String:
	if d == null:
		return ""
	var play := ClassKit.line(FighterDef.class_of_def(d))
	if play != "":
		return play
	var arch := str(d.raw.get("archetype", "")).strip_edges()
	if arch == "" or arch == "<null>" or arch == "null":
		return ""
	return arch.to_upper()


func paint_back(c: Control) -> void:
	var F := UiKit.display()
	var B := UiKit.body()
	var c0 := d0.theme_color() if d0 else UiKit.P1
	var c1 := d1.theme_color() if d1 else UiKit.P2
	c.draw_rect(Rect2(0, 0, W, H), Color(0.008, 0.01, 0.02))
	c.draw_rect(Rect2(0, 0, W * 0.5, H), UiKit.alpha(c0, 0.16 + 0.10 * impact))
	c.draw_rect(Rect2(W * 0.5, 0, W * 0.5, H), UiKit.alpha(c1, 0.16 + 0.10 * impact))
	var knife := PackedVector2Array([
		Vector2(W * 0.5 - 18.0, 0), Vector2(W * 0.5 + 18.0, 0),
		Vector2(W * 0.5 + 8.0, H), Vector2(W * 0.5 - 8.0, H)
	])
	c.draw_polygon(knife, PackedColorArray([
		UiKit.alpha(UiKit.HOT, 0.7), UiKit.alpha(UiKit.CYAN, 0.7),
		UiKit.alpha(UiKit.HOT, 0.05), UiKit.alpha(UiKit.CYAN, 0.05)
	]))
	# floor wells — stay under the feet, never hug the silhouette
	for k in range(5):
		var rr := 210.0 - k * 28.0
		c.draw_set_transform(Vector2(x[0], GROUND + 8.0), 0.0, Vector2(1.0, 0.22))
		c.draw_circle(Vector2.ZERO, rr, UiKit.alpha(c0, 0.07))
		c.draw_set_transform(Vector2(x[1], GROUND + 8.0), 0.0, Vector2(1.0, 0.22))
		c.draw_circle(Vector2.ZERO, rr, UiKit.alpha(c1, 0.07))
	c.draw_set_transform(Vector2.ZERO, 0.0, Vector2.ONE)
	var hz := 790.0
	for i in range(-16, 17):
		c.draw_line(Vector2(W * 0.5 + i * 52.0, hz), Vector2(W * 0.5 + i * 300.0, H), Color(1.0, 0.78, 0.28, 0.05), 1.4)
	for j in range(1, 7):
		var yy := hz + (H - hz) * pow(float(j) / 6.0, 1.55)
		c.draw_line(Vector2(0, yy), Vector2(W, yy), Color(1.0, 0.78, 0.28, 0.045), 1.2)
	for i in range(36):
		var sd := float(i) * 19.17
		var px := fposmod(sin(sd) * 43758.5453, 1.0) * W
		var spd := 40.0 + fposmod(sin(sd * 2.1) * 9371.1, 1.0) * 70.0
		var py := fposmod(H - (t * spd + fposmod(sin(sd * 3.0) * 1234.5, 1.0) * H), H)
		var fl := 0.2 + 0.45 * absf(sin(t * 3.2 + sd))
		c.draw_circle(Vector2(px, py), 1.4 + fl, Color(1.0, 0.82, 0.4, fl))
	UiKit.vignette(c, W, H, 0.62)
	var title_a := 0.78 + 0.22 * impact
	UiKit.gold_text(c, F, Vector2(W * 0.5, 88), StartMenu.TITLE, 48, 1, 1.0, title_a)
	UiKit.gold_text(c, B, Vector2(W * 0.5, 142), "THE CAGE IS LIVE", 24, 1, 0.45, 0.95)
	UiKit.hline_glow(c, 430, 740, 164, UiKit.GOLD, 2.8)
	UiKit.hline_glow(c, 1180, 1490, 164, UiKit.GOLD, 2.8)
	UiKit.diamond(c, Vector2(W * 0.5, 164), 9.0 + 4.0 * impact, UiKit.GOLD_HI, UiKit.GOLD)
	var vs_size := int(186.0 + 36.0 * impact)
	UiKit.text(c, F, Vector2(W * 0.5, 430), "VS", vs_size, Color(1, 1, 1), 1, 16, Color(1.0, 0.72, 0.2, 1.0))
	if phase == "wait" or impact > 0.15:
		var sting := "AGAIN" if rematch else "GET READY"
		UiKit.gold_text(c, F, Vector2(W * 0.5, 508), sting, 38, 1, 0.7, 0.7 + 0.3 * impact)
	if d0:
		UiKit.slanted(c, F, Vector2(72, 968), d0.display.to_upper(), 62, Color(1, 1, 1), 0, 10, UiKit.alpha(c0, 0.9), 0.14)
		var sub0 := _fighter_subtitle(d0)
		if sub0 != "":
			UiKit.text(c, B, Vector2(76, 1008), sub0, 20, UiKit.STEEL, 0, 3)
	if d1:
		UiKit.slanted(c, F, Vector2(W - 72, 968), d1.display.to_upper(), 62, Color(1, 1, 1), 2, 10, UiKit.alpha(c1, 0.9), -0.14)
		var sub1 := _fighter_subtitle(d1)
		if sub1 != "":
			UiKit.text(c, B, Vector2(W - 76, 1008), sub1, 20, UiKit.STEEL, 2, 3)
	var bar := Rect2(W * 0.5 - 360, 556, 720, 14)
	UiKit.glass(c, UiKit.cut_plate(bar.grow(12), 8.0), Color(0.03, 0.04, 0.08), 0.94, UiKit.GOLD, 1.8)
	var fill_w := bar.size.x * maxf(progress, 0.04)
	c.draw_rect(Rect2(bar.position.x, bar.position.y, fill_w, bar.size.y), UiKit.GOLD_HI)
	c.draw_rect(Rect2(bar.position.x + fill_w - 8.0, bar.position.y - 4.0, 8.0, bar.size.y + 8.0), Color(1, 1, 1, 0.7))
	var label := "THE BLOCK IS WATCHING"
	if rematch:
		label = "SAME BLOOD. SAME BLOCK."
		if progress >= 1.0:
			label = "FIGHT"
	else:
		if progress > 0.22:
			label = "NO SECOND CHANCES"
		if progress > 0.48:
			label = "LOCK THE DOORS"
		if progress > 0.72:
			label = "LIGHTS. BLOOD. LEGACY."
		if progress >= 1.0:
			label = "FIGHT"
	UiKit.text(c, B, Vector2(W * 0.5, 604), label, 26, UiKit.GOLD_HI, 1, 4)
	UiKit.text(c, B, Vector2(72, H - 36), StartMenu.VERSION, 18, Color(1, 1, 1, 0.35), 0, 3)
	UiKit.text(c, B, Vector2(W - 72, H - 36), StartMenu.CREDIT, 18, Color(1, 1, 1, 0.35), 2, 3)

func paint_front(c: Control) -> void:
	if flash > 0.02:
		c.draw_rect(Rect2(0, 0, W, H), Color(1, 1, 1, 0.10 * flash))
		c.draw_rect(Rect2(W * 0.5 - 70.0, 0, 140.0, H), UiKit.alpha(UiKit.GOLD_HI, 0.16 * flash))

func _spotlight(c: Control, top: Vector2, foot: Vector2, col: Color) -> void:
	var half := 240.0 + 50.0 * sin(t * 1.7)
	var pts := PackedVector2Array([
		top + Vector2(-28, 0), top + Vector2(28, 0),
		foot + Vector2(half, 24), foot + Vector2(-half, 24)
	])
	c.draw_polygon(pts, PackedColorArray([
		UiKit.alpha(col, 0.22), UiKit.alpha(col, 0.22),
		UiKit.alpha(col, 0.0), UiKit.alpha(col, 0.0)
	]))

func _storm(c: Control, foot: Vector2, col: Color, who: int) -> void:
	var chest := foot + Vector2(0.0, -240.0)
	var side := -1.0 if who == 0 else 1.0
	var live := 3 if impact < 0.35 else 6
	for b in range(live):
		var seed := t * (9.0 + float(b) * 0.37) + float(who) * 11.0 + float(b) * 4.7
		var burst := 0.55 + 0.45 * absf(sin(seed * 1.7))
		if burst < 0.62 and impact < 0.2:
			continue
		var src: Vector2
		var dst: Vector2
		match b % 3:
			0:
				src = chest + Vector2(side * (210.0 + 40.0 * sin(seed)), -320.0)
				dst = chest + Vector2(side * 36.0, -20.0)
			1:
				src = foot + Vector2(side * (160.0 + 30.0 * cos(seed)), 40.0)
				dst = chest + Vector2(side * 18.0, 70.0)
			_:
				src = chest + Vector2(side * -80.0, -380.0)
				dst = chest + Vector2(side * -10.0, -90.0)
		var pts := _jagged(src, dst, seed, 9)
		_stroke_bolt(c, pts, col, burst)
		if burst > 0.82:
			var mid := pts[pts.size() / 2]
			var fork := _jagged(mid, mid + Vector2(side * 50.0, 36.0 + 20.0 * sin(seed)), seed + 3.1, 5)
			_stroke_bolt(c, fork, col, burst * 0.7)
	# foot sparks — stay on the ground
	for s in range(5):
		var sd := t * 14.0 + float(s) * 2.2 + float(who) * 5.0
		if absf(sin(sd)) < 0.55:
			continue
		var p := foot + Vector2((float(s) - 2.0) * 16.0 + sin(sd) * 10.0, 4.0 + cos(sd * 1.3) * 3.0)
		c.draw_circle(p, 2.0, Color(1, 1, 1, 0.55))
		c.draw_circle(p, 5.0, UiKit.alpha(col, 0.18))

func _clash(c: Control) -> void:
	var mid := Vector2(W * 0.5, 430.0)
	var a := UiKit.alpha(UiKit.GOLD_HI, 0.35 * impact)
	c.draw_circle(mid, 28.0 + 80.0 * (1.0 - impact), a)
	for k in range(7):
		var ang := float(k) * TAU / 7.0 + t * 2.0
		var far := mid + Vector2(cos(ang), sin(ang)) * (90.0 + (1.0 - impact) * 220.0)
		_stroke_bolt(c, _jagged(mid, far, t * 8.0 + float(k), 6), UiKit.GOLD_HI, impact)

func _jagged(from: Vector2, to: Vector2, seed: float, segs: int) -> PackedVector2Array:
	var pts := PackedVector2Array()
	var dir := to - from
	var nrm := Vector2(-dir.y, dir.x)
	if nrm.length() > 0.001:
		nrm = nrm.normalized()
	var n := maxi(segs, 3)
	for i in range(n + 1):
		var u := float(i) / float(n)
		var jag := 0.0
		if i > 0 and i < n:
			jag = sin(seed * 13.7 + float(i) * 2.9) * 22.0
			jag += sin(seed * 6.1 + float(i) * 5.4) * 11.0
			jag *= 1.0 - absf(u - 0.5) * 0.7
		pts.append(from.lerp(to, u) + nrm * jag)
	return pts

func _stroke_bolt(c: Control, pts: PackedVector2Array, col: Color, power: float) -> void:
	if pts.size() < 2:
		return
	var p := clampf(power, 0.0, 1.0)
	c.draw_polyline(pts, UiKit.alpha(col, 0.16 * p), 7.0, true)
	c.draw_polyline(pts, UiKit.alpha(col.lerp(Color(0.7, 0.9, 1.0), 0.55), 0.45 * p), 3.2, true)
	c.draw_polyline(pts, Color(1, 1, 1, 0.85 * p), 1.15, true)
	c.draw_circle(pts[pts.size() - 1], 2.4, Color(1, 1, 1, 0.7 * p))
