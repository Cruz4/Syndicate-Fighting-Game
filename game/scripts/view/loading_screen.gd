class_name LoadingScreen
extends CanvasLayer
## VS sting: fighters walk in on their walk cycle. Own canvas so the fight camera cannot crop it.

const W := 1920.0
const H := 1080.0
const LITE := OS.has_feature("mobile") or OS.has_feature("android") or OS.has_feature("ios")
const GROUND := 820.0
const REST0 := 380.0
const REST1 := W - 380.0
const WALK_SPEED := 540.0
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
var scale0 := 2.0
var scale1 := 2.0
var clip0 := "walk_forward"
var clip1 := "walk_forward"
var last_sig := ["", ""]
var x := [REST0 - START_OFF, REST1 + START_OFF]
var phase := "in"
var both_off := false
var board: Control

class Paint extends Control:
	var m: LoadingScreen
	func _draw() -> void:
		if m != null:
			m.paint(self)

func _ready() -> void:
	if board != null:
		return
	layer = 55
	process_mode = Node.PROCESS_MODE_ALWAYS
	board = Paint.new()
	board.m = self
	board.set_anchors_preset(Control.PRESET_FULL_RECT)
	board.mouse_filter = Control.MOUSE_FILTER_STOP
	add_child(board)

func setup(a: String, b: String, cols: Array = [0, 0]) -> void:
	if board == null:
		_ready()
	id0 = a
	id1 = b
	alts = cols
	d0 = FighterDef.load_by_id(id0)
	d1 = FighterDef.load_by_id(id1)
	clip0 = _walk_clip(d0)
	clip1 = _walk_clip(d1)
	_prep(sp0, d0, int(alts[0]) if alts.size() > 0 else 0, false)
	_prep(sp1, d1, int(alts[1]) if alts.size() > 1 else 1, true)
	scale0 = _fit_scale(d0)
	scale1 = _fit_scale(d1)
	sp0.scale = Vector2(scale0, scale0)
	sp1.scale = Vector2(scale1, scale1)
	x = [REST0 - START_OFF, REST1 + START_OFF]
	phase = "in"
	both_off = false
	sp0.flip_h = false
	sp1.flip_h = true
	sp0.position = Vector2(round(x[0]), GROUND)
	sp1.position = Vector2(round(x[1]), GROUND)
	_preload_clip(d0, clip0)
	_preload_clip(d0, "idle")
	_preload_clip(d1, clip1)
	_preload_clip(d1, "idle")
	_apply_cel(sp0, d0, clip0, 0, 0)
	_apply_cel(sp1, d1, clip1, 0, 1)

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
	var k := 620.0 / maxf(tex_h, 80.0)
	return snappedf(k, 0.05)

func _preload_clip(d: FighterDef, n: String) -> void:
	if d == null or not d.has_clip(n):
		return
	for i in range(d.clip_cels(n)):
		d.texture(n, i)

func _prep(sp: Sprite2D, d: FighterDef, alt: int, flip: bool) -> void:
	sp.centered = false
	sp.offset = Vector2(-256, -430)
	sp.flip_h = flip
	sp.texture_filter = CanvasItem.TEXTURE_FILTER_LINEAR if LITE else CanvasItem.TEXTURE_FILTER_NEAREST
	sp.texture_repeat = CanvasItem.TEXTURE_REPEAT_DISABLED
	sp.texture = d.texture("idle", 0)
	sp.material = Palettes.make_material(alt, d.id)
	board.add_child(sp)

func set_progress(p: float) -> void:
	progress = clampf(p, 0.0, 1.0)
	if progress >= 0.90 and phase != "out":
		_begin_exit()
	if board:
		board.queue_redraw()

func _begin_exit() -> void:
	if phase == "out":
		return
	phase = "out"
	sp0.flip_h = true
	sp1.flip_h = false

func play_out() -> void:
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
		if board:
			board.modulate = Color(1, 1, 1, 1.0 - leaving)
	var tick := int(t * 60.0)
	_step(delta, tick)
	if board:
		board.queue_redraw()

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
	_pose(sp0, d0, clip0, x[0], walking[0], tick, 0)
	_pose(sp1, d1, clip1, x[1], walking[1], tick, 1)

func _pose(sp: Sprite2D, d: FighterDef, walk: String, px: float, walking: bool, tick: int, who: int) -> void:
	if d == null:
		return
	sp.position = Vector2(round(px), GROUND)
	var clip := walk if walking else "idle"
	if not d.has_clip(clip):
		clip = "idle"
	_apply_cel(sp, d, clip, d.cel_at(clip, tick * 2 if walking else tick), who)

func _apply_cel(sp: Sprite2D, d: FighterDef, clip: String, cel: int, who: int) -> void:
	var sig := "%s:%d" % [clip, cel]
	if sig == last_sig[who]:
		return
	last_sig[who] = sig
	var tex := d.texture(clip, cel)
	if tex != null:
		sp.texture = tex

func paint(c: Control) -> void:
	var F := UiKit.display()
	var B := UiKit.body()
	c.draw_rect(Rect2(0, 0, W, H), Color(0.01, 0.012, 0.03))
	var c0 := d0.theme_color() if d0 else UiKit.P1
	var c1 := d1.theme_color() if d1 else UiKit.P2
	var glow_n := 4 if LITE else 10
	for k in range(glow_n):
		c.draw_circle(Vector2(360, 520), 640.0 - k * 48.0, UiKit.alpha(c0, 0.03))
		c.draw_circle(Vector2(W - 360, 520), 640.0 - k * 48.0, UiKit.alpha(c1, 0.03))
	if not LITE:
		for i in range(10):
			var x := fmod(float(i) * 240.0 + t * 28.0, W + 400.0) - 200.0
			var pts := PackedVector2Array([Vector2(x, 0), Vector2(x + 70, 0), Vector2(x - 380, H), Vector2(x - 450, H)])
			c.draw_polygon(pts, PackedColorArray([
				Color(1.0, 0.75, 0.3, 0.04), Color(1.0, 0.75, 0.3, 0.04),
				Color(1.0, 0.75, 0.3, 0.0), Color(1.0, 0.75, 0.3, 0.0)
			]))
	UiKit.vignette(c, W, H, 0.55 if LITE else 0.72)
	UiKit.gold_text(c, F, Vector2(W * 0.5, 118), "SYNDICATE", 92, 1, 0.55)
	UiKit.hline_glow(c, 520, 780, 148, UiKit.GOLD, 2.0)
	UiKit.hline_glow(c, 1140, 1400, 148, UiKit.GOLD, 2.0)
	UiKit.diamond(c, Vector2(W * 0.5, 148), 7.0, UiKit.GOLD_HI, UiKit.GOLD)
	UiKit.text(c, F, Vector2(W * 0.5, 430), "VS", 150, Color(1, 1, 1), 1, 12, Color(1.0, 0.7, 0.25, 0.85))
	if d0:
		UiKit.slanted(c, F, Vector2(80, 980), d0.display.to_upper(), 56, Color(1, 1, 1), 0, 8, UiKit.alpha(c0, 0.7), 0.14)
		var arch0 := str(d0.raw.get("archetype", "")).strip_edges()
		if arch0 != "" and arch0 != "<null>" and arch0 != "null":
			UiKit.text(c, B, Vector2(84, 1016), arch0.to_upper(), 20, UiKit.STEEL, 0, 3)
	if d1:
		UiKit.slanted(c, F, Vector2(W - 80, 980), d1.display.to_upper(), 56, Color(1, 1, 1), 2, 8, UiKit.alpha(c1, 0.7), -0.14)
		var arch1 := str(d1.raw.get("archetype", "")).strip_edges()
		if arch1 != "" and arch1 != "<null>" and arch1 != "null":
			UiKit.text(c, B, Vector2(W - 84, 1016), arch1.to_upper(), 20, UiKit.STEEL, 2, 3)
	var bar := Rect2(W * 0.5 - 340, 520, 680, 14)
	UiKit.glass(c, UiKit.cut_plate(bar.grow(8), 8.0), Color(0.04, 0.05, 0.1), 0.92, UiKit.GOLD, 1.6)
	var fill := Rect2(bar.position.x, bar.position.y, bar.size.x * maxf(progress, 0.04 + 0.03 * sin(t * 8.0)), bar.size.y)
	c.draw_rect(fill, UiKit.GOLD_HI)
	var label := "WIRING THE WAREHOUSE"
	if progress > 0.35:
		label = "LOCKING THE CAGE"
	if progress > 0.7:
		label = "LIGHTS UP"
	if progress >= 1.0:
		label = "FIGHT"
	UiKit.text(c, B, Vector2(W * 0.5, 568), label, 22, UiKit.GOLD_HI, 1, 4)
	UiKit.text(c, B, Vector2(72, H - 36), StartMenu.VERSION, 18, Color(1, 1, 1, 0.35), 0, 3)
