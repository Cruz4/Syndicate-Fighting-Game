class_name Hud
extends CanvasLayer
## Premium heads-up display: glass health bars with portraits, medallion timer, tiered super meter,
## charge / Y-ready feedback, combo counter, cinematic banners, move list.

const W := 1920.0
const H := 1080.0

var sim: MatchSim
var canvas: HudCanvas
var show_moves := false
var show_help := true

class HudCanvas extends Control:
	var hud: Hud
	func _draw() -> void:
		if hud != null:
			hud.paint(self)

var lag := [1.0, 1.0]
var banners: Array = []
var combo_pop := [0.0, 0.0]
var combo_fade := [0.0, 0.0]
var combo_data := [{"hits": 0, "dmg": 0}, {"hits": 0, "dmg": 0}]
var hurt_shake := [0.0, 0.0]
var nometer_flash := [0.0, 0.0]
var bar_pulse := [0.0, 0.0]
var overlay_alpha := 0.0
var overlay_color := Color(0, 0, 0, 1)
var cpu_flags := [false, true]
var mode_label := ""
var super_banner := {}
var portraits: Array = []
var t := 0.0

func _ready() -> void:
	layer = 10
	process_mode = Node.PROCESS_MODE_ALWAYS
	canvas = HudCanvas.new()
	canvas.hud = self
	canvas.set_anchors_preset(Control.PRESET_FULL_RECT)
	canvas.mouse_filter = Control.MOUSE_FILTER_IGNORE
	add_child(canvas)

func setup(s: MatchSim) -> void:
	sim = s
	for i in range(2):
		var f: Fighter = sim.fighters[i]
		var p := UiKit.Portrait.new()
		p.size = Vector2(124, 124)
		p.position = Vector2(34, 26) if i == 0 else Vector2(W - 34 - 124, 26)
		p.shape = 1
		p.slant = 16.0
		p.flip = i == 1
		p.frame_col = UiKit.GOLD
		p.wide = 0.46
		canvas.add_child(p)
		p.set_fighter(f.def, f.alt)
		portraits.append(p)

func banner(text: String, color: Color, life: float = 1.4, size: int = 150, y: float = 400.0) -> void:
	banners.append({"text": text, "col": color, "age": 0.0, "life": life, "size": size, "y": y})

func on_event(e: Dictionary) -> void:
	match String(e["type"]):
		"round_intro":
			banner("ROUND %d" % int(e["round"]), Color(1, 1, 1), 1.5, 170, 410.0)
		"fight":
			banner("FIGHT!", UiKit.GOLD_HI, 0.9, 230, 410.0)
		"ko":
			if bool(e["time_out"]) and int(e["winner"]) == -2:
				banner("DRAW", Color(1, 1, 1), 2.0, 200, 430.0)
			elif bool(e["time_out"]):
				banner("TIME UP", UiKit.GOLD_HI, 2.0, 200, 430.0)
			else:
				banner("K.O.", Color(1.0, 0.28, 0.22), 2.4, 320, 460.0)
		"hit":
			var a := int(e["attacker"])
			combo_data[a] = {"hits": int(e["combo"]), "dmg": int(e["combo_dmg"])}
			combo_pop[a] = 1.0
			combo_fade[a] = 1.6
			hurt_shake[1 - a] = 1.0
			if bool(e["counter"]):
				banner("COUNTER", Color(1.0, 0.35, 0.25), 0.6, 80, 600.0)
		"parry":
			banner("PERFECT PARRY" if bool(e["perfect"]) else "PARRY", UiKit.GOLD_HI, 0.7, 80, 600.0)
		"exchange":
			banner("GUARD CANCEL" if bool(e.get("guard", false)) else "EXCHANGE", Color(0.55, 0.85, 1.0), 0.55, 70, 600.0)
		"chase":
			banner("CHASE", Color(1.0, 0.72, 0.28), 0.45, 60, 580.0)
		"surge":
			banner("SURGE BREAK" if bool(e["break"]) else "SURGE", Color(0.75, 0.45, 1.0), 0.7, 90, 600.0)
		"reflect":
			banner("REFLECT", Color(0.45, 1.0, 0.75), 0.5, 60, 580.0)
		"wall_bounce":
			banner("WALL BOUNCE", Color(1.0, 0.82, 0.35), 0.55, 70, 580.0)
		"nometer":
			nometer_flash[int(e["idx"])] = 1.0
		"charge_bar":
			bar_pulse[int(e["idx"])] = 1.0
		"super":
			super_banner = {"name": String(e["name"]), "idx": int(e["idx"]), "age": 0.0, "life": 1.1, "tier": String(e["tier"])}
		"match_over":
			pass

func _process(delta: float) -> void:
	if sim == null:
		return
	t += delta
	for i in range(2):
		var r := sim.hp_ratio(i)
		if lag[i] > r:
			lag[i] = maxf(r, lag[i] - delta * 0.35)
		else:
			lag[i] = r
		combo_pop[i] = maxf(0.0, combo_pop[i] - delta * 5.0)
		combo_fade[i] = maxf(0.0, combo_fade[i] - delta)
		hurt_shake[i] = maxf(0.0, hurt_shake[i] - delta * 5.0)
		nometer_flash[i] = maxf(0.0, nometer_flash[i] - delta * 1.6)
		bar_pulse[i] = maxf(0.0, bar_pulse[i] - delta * 3.0)
		if sim.combo[i]["hits"] == 0 and combo_fade[i] > 0.8:
			combo_fade[i] = 0.8
	for b in banners:
		b["age"] = float(b["age"]) + delta
	banners = banners.filter(func(b): return float(b["age"]) < float(b["life"]))
	if not super_banner.is_empty():
		super_banner["age"] = float(super_banner["age"]) + delta
		if float(super_banner["age"]) >= float(super_banner["life"]):
			super_banner = {}
	canvas.queue_redraw()

# ---------------------------------------------------------------------------------------------
func _hp_color(r: float) -> Color:
	if r > 0.5:
		return Color(0.18, 0.92, 0.72).lerp(Color(1.0, 0.82, 0.22), (1.0 - r) * 2.0)
	var low := Color(1.0, 0.82, 0.22).lerp(Color(1.0, 0.2, 0.16), (0.5 - r) * 2.0)
	if r < 0.22:
		low = low * (1.0 + 0.35 * sin(t * 14.0))
	return low

## Top slice (height fraction k) of a bar parallelogram, same slope, for gloss highlights.
func _top_slice(x: float, y: float, w: float, h: float, s: float, k: float, f0: float, f1: float, mir: bool) -> PackedVector2Array:
	if not mir:
		return UiKit.para(x + s * (1.0 - k), y, w - s * (1.0 - k), h * k, s * k, f0, f1, false)
	return UiKit.para(x, y, w - s * (1.0 - k), h * k, s * k, f0, f1, true)

func paint(c: Control) -> void:
	if sim == null:
		return
	UiKit.vignette(c, W, H, 0.34)
	_paint_bars(c)
	_paint_timer(c)
	_paint_meters(c)
	_paint_combo(c)
	_paint_banners(c)
	_paint_super(c)
	_paint_over(c)
	var B := UiKit.body()
	if sim.training:
		UiKit.text(c, B, Vector2(W * 0.5, 190), "TRAINING   " + mode_label, 26, UiKit.GOLD_HI, 1, 5)
	elif mode_label != "":
		UiKit.text(c, B, Vector2(W * 0.5, 190), mode_label, 24, UiKit.GOLD_HI, 1, 5)
	if show_help and not show_moves:
		UiKit.text(c, B, Vector2(W * 0.5, 1068), "START pause   TAB combo list   F8 remap   F9 touch   F1 boxes   F2 dummy",
			18, Color(1, 1, 1, 0.42), 1, 4)
	if show_moves:
		_paint_moves(c)
	if overlay_alpha > 0.0:
		c.draw_rect(Rect2(0, 0, W, H), Color(overlay_color.r, overlay_color.g, overlay_color.b, overlay_alpha))

# ---------------------------------------------------------------------------------------------
func _paint_bars(c: Control) -> void:
	var F := UiKit.display()
	var B := UiKit.body()
	var bw := 700.0
	var bh := 42.0
	var sl := 26.0
	for i in range(2):
		var f: Fighter = sim.fighters[i]
		var r := sim.hp_ratio(i)
		var mir := i == 1
		var pc := UiKit.player_color(i)
		var bx := 176.0 if not mir else W - 176.0 - bw
		var by := 54.0 + sin(t * 60.0) * 3.0 * float(hurt_shake[i])
		# plate
		var plate := UiKit.para(bx - 14, by - 12, bw + 28, bh + 24, sl + 4, 0.0, 1.0, mir)
		UiKit.glass(c, plate, Color(0.035, 0.045, 0.09), 0.93, UiKit.alpha(UiKit.GOLD, 0.95), 2.0)
		var accent := UiKit.para(bx - 14, by - 12, bw + 28, 4, 0.0, 0.0, 1.0, mir)
		UiKit.fill_h(c, accent, UiKit.alpha(pc, 1.0 if not mir else 0.0), UiKit.alpha(pc, 0.0 if not mir else 1.0))
		# track
		UiKit.fill_v(c, UiKit.para(bx, by, bw, bh, sl, 0.0, 1.0, mir), Color(0.20, 0.035, 0.05), Color(0.06, 0.01, 0.02))
		var lg := float(lag[i])
		var f0 := 0.0
		var f1 := r
		var l0 := r
		var l1 := lg
		if mir:
			f0 = 1.0 - r
			f1 = 1.0
			l0 = 1.0 - lg
			l1 = 1.0 - r
		if lg > r:
			c.draw_polygon(UiKit.para(bx, by, bw, bh, sl, l0, l1, mir), PackedColorArray([Color(1, 0.95, 0.85, 0.95), Color(1, 0.95, 0.85, 0.95), Color(0.95, 0.5, 0.35, 0.95), Color(0.95, 0.5, 0.35, 0.95)]))
		if r > 0.0:
			var hc := _hp_color(r)
			UiKit.fill_v(c, UiKit.para(bx, by, bw, bh, sl, f0, f1, mir), UiKit.mul(hc, 1.25), UiKit.mul(hc, 0.5))
			UiKit.fill_v(c, _top_slice(bx, by, bw, bh, sl, 0.45, f0, f1, mir), Color(1, 1, 1, 0.34), Color(1, 1, 1, 0.03))
			# travelling sheen
			var ph := fmod(t * 0.42 + float(i) * 0.5, 2.2)
			var s0 := clampf(ph - 0.10, 0.0, 1.0)
			var s1 := clampf(ph, 0.0, 1.0)
			if mir:
				var m0 := 1.0 - s1
				var m1 := 1.0 - s0
				s0 = clampf(m0, f0, f1)
				s1 = clampf(m1, f0, f1)
			else:
				s0 = clampf(s0, f0, f1)
				s1 = clampf(s1, f0, f1)
			if s1 - s0 > 0.002:
				UiKit.fill_h(c, UiKit.para(bx, by, bw, bh, sl, s0, s1, mir), Color(1, 1, 1, 0.0 if not mir else 0.38), Color(1, 1, 1, 0.38 if not mir else 0.0))
		# tick marks every 10 %
		for k in range(1, 10):
			var q := float(k) / 10.0
			var tx := bx + sl + (bw - sl) * q if not mir else bx + (bw - sl) * q
			var bxo := tx - sl if not mir else tx + sl
			c.draw_line(Vector2(tx, by), Vector2(bxo, by + bh), Color(0, 0, 0, 0.42), 1.5)
		# low-health alarm outline
		if r < 0.22 and r > 0.0:
			UiKit.outline(c, plate, Color(1.0, 0.2, 0.15, 0.35 + 0.35 * sin(t * 14.0)), 4.0)
		# portrait
		var pr: UiKit.Portrait = portraits[i]
		pr.position.y = 26.0 + sin(t * 60.0) * 4.0 * float(hurt_shake[i])
		pr.dim = clampf(0.55 - r * 0.55, 0.0, 0.55) if r < 0.25 else 0.0
		pr.redraw_all()
		# name plate
		var nm := f.def.display.to_upper()
		var ny := by + bh + 46.0
		var nx := bx + 8.0 if not mir else bx + bw - 8.0
		var al := 0 if not mir else 2
		UiKit.text(c, F, Vector2(nx, ny), nm, 38, Color(1, 1, 1), al, 6)
		var nw := F.get_string_size(nm, HORIZONTAL_ALIGNMENT_LEFT, -1, 38).x
		var tag := ("P%d" % (i + 1)) + ("  CPU" if cpu_flags[i] else "")
		var cx0 := nx + nw + 16.0 if not mir else nx - nw - 16.0 - 96.0
		var chip := Rect2(cx0, ny - 24.0, 96.0, 26.0)
		UiKit.glass(c, UiKit.cut_plate(chip, 6.0), UiKit.mul(pc, 0.35), 0.9, pc, 1.5)
		UiKit.text(c, B, chip.get_center() + Vector2(0, 7), tag, 17, Color(1, 1, 1), 1, 3)
		if f.alt > 0:
			var an := Palettes.alt_name(f.def.id, f.alt)
			var ax := cx0 + 106.0 if not mir else cx0 - 10.0
			UiKit.text(c, B, Vector2(ax, ny - 4.0), an, 17, UiKit.STEEL, 0 if not mir else 2, 4)
		# round pips
		for k in range(sim.rounds_to_win):
			var px := (bx + bw - 34.0 - k * 38.0) if not mir else (bx + 34.0 + k * 38.0)
			var py := by + bh + 30.0
			var won: bool = int(sim.wins[i]) > k
			if won:
				c.draw_circle(Vector2(px, py), 22.0, Color(1.0, 0.8, 0.3, 0.16))
			UiKit.diamond(c, Vector2(px, py), 14.0, Color(1.0, 0.85, 0.35) * (1.5 if won else 1.0) if won else Color(0.07, 0.08, 0.13), UiKit.GOLD if won else Color(0.35, 0.38, 0.5))
			if won:
				UiKit.diamond(c, Vector2(px, py - 2), 6.0, Color(1.0, 0.97, 0.8, 0.9), Color(0, 0, 0, 0))

func _paint_timer(c: Control) -> void:
	var F := UiKit.display()
	var B := UiKit.body()
	var secs := int(ceil(float(sim.timer) / 60.0))
	if sim.infinite_time:
		secs = 99
	var ctr := Vector2(W * 0.5, 96.0)
	var urgent := secs <= 10 and not sim.infinite_time
	var ring_col := Color(1.0, 0.3, 0.22) if urgent else UiKit.GOLD
	var pulse := 1.0 + (0.06 * sin(t * 12.0) if urgent else 0.0)
	# soft glow
	c.draw_circle(ctr, 86.0 * pulse, UiKit.alpha(ring_col, 0.08))
	c.draw_circle(ctr, 74.0 * pulse, UiKit.alpha(ring_col, 0.10))
	# medallion
	c.draw_circle(ctr, 62.0, Color(0.02, 0.025, 0.05, 0.95))
	c.draw_circle(ctr, 56.0, Color(0.06, 0.08, 0.15, 1.0))
	c.draw_circle(ctr + Vector2(0, -22), 30.0, Color(1, 1, 1, 0.045))
	c.draw_arc(ctr, 60.0, 0.0, TAU, 64, UiKit.GOLD_LO, 5.0, true)
	var frac := clampf(float(secs) / 99.0, 0.0, 1.0)
	c.draw_arc(ctr, 60.0, -PI * 0.5, -PI * 0.5 + TAU * frac, 64, ring_col, 4.0, true)
	c.draw_arc(ctr, 51.0, 0.0, TAU, 64, UiKit.alpha(UiKit.GOLD, 0.35), 1.5, true)
	# wings
	for sgn in [-1.0, 1.0]:
		var x0: float = ctr.x + sgn * 66.0
		var wing := PackedVector2Array([Vector2(x0, ctr.y - 8), Vector2(x0 + sgn * 54.0, ctr.y - 2), Vector2(x0 + sgn * 54.0, ctr.y + 2), Vector2(x0, ctr.y + 8)])
		UiKit.fill_h(c, wing, UiKit.GOLD if sgn > 0 else UiKit.alpha(UiKit.GOLD, 0.0), UiKit.alpha(UiKit.GOLD, 0.0) if sgn > 0 else UiKit.GOLD)
	var s := "%02d" % secs
	if sim.infinite_time:
		s = "99"
	UiKit.text(c, F, ctr + Vector2(0, 24), s, 74, Color(1, 0.55, 0.45) if urgent else Color(1, 1, 1), 1, 7)
	UiKit.text(c, B, Vector2(ctr.x, ctr.y + 98), "ROUND %d" % maxi(sim.round_no, 1), 18, UiKit.STEEL, 1, 4)

func _meter_color(level: int) -> Color:
	match level:
		0: return Color(0.25, 0.78, 1.0)
		1: return Color(0.62, 0.45, 1.0)
	return Color(1.0, 0.38, 0.78)

func _paint_meters(c: Control) -> void:
	var F := UiKit.display()
	var B := UiKit.body()
	var mw := 620.0
	var mh := 26.0
	var sl := 18.0
	for i in range(2):
		var f: Fighter = sim.fighters[i]
		var mir := i == 1
		var mx := 78.0 if not mir else W - 78.0 - mw
		var my := 1010.0
		var charging := f.state == Fighter.S_CHARGE
		var lvl: int = mini(f.meter / 1000, 3)
		var plate := UiKit.para(mx - 10, my - 8, mw + 20, mh + 16, sl + 2, 0.0, 1.0, mir)
		var edge := UiKit.GOLD
		if charging:
			edge = UiKit.GOLD_HI.lerp(Color(1, 0.5, 0.2), 0.5 + 0.5 * sin(t * 18.0))
		UiKit.glass(c, plate, Color(0.035, 0.045, 0.09), 0.92, UiKit.alpha(edge, 0.95), 2.0 if not charging else 3.0)
		for k in range(3):
			var fill := clampf(float(f.meter - k * 1000) / 1000.0, 0.0, 1.0)
			var a0 := float(k) / 3.0 + 0.006
			var a1 := float(k + 1) / 3.0 - 0.006
			var seg0 := a0
			var seg1 := a1
			if mir:
				seg0 = 1.0 - a1
				seg1 = 1.0 - a0
			UiKit.fill_v(c, UiKit.para(mx, my, mw, mh, sl, seg0, seg1, mir), Color(0.07, 0.09, 0.16), Color(0.03, 0.04, 0.08))
			if fill > 0.0:
				var col := _meter_color(k)
				var full := fill >= 1.0
				var glow := 1.0 + (0.55 + 0.45 * sin(t * 9.0 + float(k))) * 0.9 if full else 1.0
				if charging:
					glow += 0.5
				var span := (a1 - a0) * fill
				var f0 := a0
				var f1 := a0 + span
				if mir:
					f1 = 1.0 - a0
					f0 = f1 - span
				UiKit.fill_v(c, UiKit.para(mx, my, mw, mh, sl, f0, f1, mir), UiKit.mul(col, 1.3 * glow), UiKit.mul(col, 0.55 * glow))
				UiKit.fill_v(c, _top_slice(mx, my, mw, mh, sl, 0.45, f0, f1, mir), Color(1, 1, 1, 0.32), Color(1, 1, 1, 0.02))
		# charge flash on bar growth
		if float(bar_pulse[i]) > 0.0:
			UiKit.outline(c, plate, Color(1, 1, 1, 0.8 * float(bar_pulse[i])), 5.0)
		# level diamond
		var dctr := Vector2(mx + mw + 44.0, my + mh * 0.5) if not mir else Vector2(mx - 44.0, my + mh * 0.5)
		var lc := _meter_color(maxi(lvl - 1, 0)) if lvl > 0 else Color(0.3, 0.34, 0.45)
		if lvl >= 3:
			lc = Color(1.0, 0.85, 0.35)
		c.draw_circle(dctr, 36.0, UiKit.alpha(lc, 0.10 if lvl > 0 else 0.0))
		UiKit.diamond(c, dctr, 30.0, Color(0.03, 0.04, 0.08, 0.96), UiKit.alpha(lc, 1.0))
		UiKit.diamond(c, dctr, 24.0, UiKit.alpha(lc, 0.18), UiKit.alpha(lc, 0.5))
		UiKit.text(c, F, dctr + Vector2(0, 13), "%d" % lvl, 38, Color(1, 1, 1) if lvl > 0 else Color(0.5, 0.55, 0.65), 1, 5)
		# Y chip
		var yc := Vector2(mx + mw + 104.0, my + mh * 0.5) if not mir else Vector2(mx - 104.0, my + mh * 0.5)
		var yready := f.meter >= 500
		var ycol := UiKit.GOLD_HI if yready else Color(0.3, 0.33, 0.42)
		var yr := Rect2(yc - Vector2(24, 20), Vector2(48, 40))
		UiKit.glass(c, UiKit.cut_plate(yr, 8.0), Color(0.12, 0.09, 0.03) if yready else Color(0.05, 0.06, 0.1), 0.95, ycol, 2.0)
		UiKit.text(c, F, yc + Vector2(0, 12), "Y", 34, ycol * (1.2 + 0.2 * sin(t * 8.0)) if yready else ycol, 1, 4)
		# status line
		var sy := my - 18.0
		var sx := mx + 14.0 if not mir else mx + mw - 14.0
		var al := 0 if not mir else 2
		var fl := float(nometer_flash[i])
		if fl > 0.0:
			UiKit.text(c, F, Vector2(sx, sy), "NOT ENOUGH METER", 28, Color(1.0, 0.3, 0.25, clampf(fl * 1.6, 0.0, 1.0)), al, 5, Color(1, 0.1, 0.1, fl))
		elif charging:
			var pu := 0.65 + 0.35 * sin(t * 16.0)
			UiKit.text(c, F, Vector2(sx, sy), "POWERING UP", 28, Color(1.0, 0.8 * pu + 0.2, 0.3), al, 5, Color(1, 0.55, 0.1, 0.9))
		elif f.meter >= 3000:
			var pu2 := 0.7 + 0.3 * sin(t * 9.0)
			UiKit.text(c, F, Vector2(sx, sy), "FINISHER READY", 28, Color(1.0, 0.85 * pu2, 0.35 * pu2) * 1.4, al, 5, Color(1, 0.6, 0.15, 0.8))
		elif f.meter >= 2000:
			UiKit.text(c, F, Vector2(sx, sy), "SUPER READY", 26, Color(1.0, 0.55, 0.9) * 1.2, al, 5, Color(1, 0.3, 0.8, 0.7))
		elif f.meter >= 1000:
			UiKit.text(c, B, Vector2(sx, sy), "LEVEL 1  SPECIAL EX", 20, UiKit.STEEL, al, 4)

func _tier_word(hits: int) -> String:
	if hits >= 16:
		return "UNREAL"
	if hits >= 12:
		return "SAVAGE"
	if hits >= 8:
		return "BRUTAL"
	if hits >= 5:
		return "GREAT"
	if hits >= 3:
		return "NICE"
	return ""

func _paint_combo(c: Control) -> void:
	var F := UiKit.display()
	var B := UiKit.body()
	for i in range(2):
		var cd: Dictionary = combo_data[i]
		var live := int(sim.combo[i]["hits"])
		var hits := int(cd["hits"])
		if hits < 2 or not (live >= 2 or combo_fade[i] > 0.0):
			continue
		var a: float = clampf(float(combo_fade[i]) / 0.6, 0.0, 1.0) if live < 2 else 1.0
		var pop: float = 1.0 + float(combo_pop[i]) * 0.45
		var right := i == 1
		var x := 80.0 if not right else W - 80.0
		var al := 0 if not right else 2
		var pc := UiKit.player_color(i)
		var y := 350.0
		var hot := Color(1.0, 0.82, 0.25).lerp(Color(1.0, 0.35, 0.2), clampf(float(hits - 6) / 12.0, 0.0, 1.0))
		UiKit.slanted(c, F, Vector2(x, y), "%d" % hits, int(168.0 * pop), UiKit.alpha(hot, a), al, 12, UiKit.alpha(hot, 0.7 * a), 0.2 if not right else -0.2)
		var lab_x := x + (6.0 if not right else -6.0)
		UiKit.slanted(c, F, Vector2(lab_x, y + 58), "HITS", 60, Color(1, 1, 1, a), al, 8, Color(0, 0, 0, 0), 0.2 if not right else -0.2)
		UiKit.text(c, B, Vector2(lab_x, y + 100), "%d DAMAGE" % int(cd["dmg"]), 30, UiKit.alpha(UiKit.GOLD_HI, a), al, 5)
		var tw := _tier_word(hits)
		if tw != "":
			UiKit.text(c, F, Vector2(lab_x, y + 142), tw, 40, UiKit.alpha(pc, a) * 1.3, al, 6, UiKit.alpha(pc, 0.7 * a))
func _paint_banners(c: Control) -> void:
	var F := UiKit.display()
	for b in banners:
		var k := float(b["age"]) / float(b["life"])
		var a := 1.0 if k < 0.7 else (1.0 - (k - 0.7) / 0.3)
		var sc := 1.0 + (1.0 - minf(k * 6.0, 1.0)) * 0.9
		var sz := int(float(b["size"]) * sc)
		var col: Color = b["col"]
		var y := float(b["y"])
		# streak behind the word
		var half := float(b["size"]) * 0.62
		var band := PackedVector2Array([Vector2(0, y - half), Vector2(W, y - half), Vector2(W, y + half * 0.35), Vector2(0, y + half * 0.35)])
		var side := Color(0, 0, 0, 0.0)
		var mid := Color(0, 0, 0, 0.62 * a * minf(k * 8.0, 1.0))
		c.draw_polygon(PackedVector2Array([Vector2(0, y - half), Vector2(W * 0.5, y - half), Vector2(W * 0.5, y + half * 0.35), Vector2(0, y + half * 0.35)]),
			PackedColorArray([side, mid, mid, side]))
		c.draw_polygon(PackedVector2Array([Vector2(W * 0.5, y - half), Vector2(W, y - half), Vector2(W, y + half * 0.35), Vector2(W * 0.5, y + half * 0.35)]),
			PackedColorArray([mid, side, side, mid]))
		var wid := W * 0.5 * minf(k * 5.0, 1.0)
		UiKit.hline_glow(c, W * 0.5 - wid, W * 0.5 + wid, y - half, UiKit.alpha(col, a))
		UiKit.hline_glow(c, W * 0.5 - wid, W * 0.5 + wid, y + half * 0.35, UiKit.alpha(col, a))
		UiKit.text(c, F, Vector2(W * 0.5, y), String(b["text"]), sz, Color(col.r, col.g, col.b, a), 1, sz / 9 + 4, UiKit.alpha(col, 0.8 * a))

func _paint_super(c: Control) -> void:
	if super_banner.is_empty():
		return
	var F := UiKit.display()
	var B := UiKit.body()
	var k := float(super_banner["age"]) / float(super_banner["life"])
	var a := 1.0 if k < 0.75 else (1.0 - (k - 0.75) / 0.25)
	var slide := (1.0 - minf(k * 5.0, 1.0)) * 700.0
	var idx := int(super_banner["idx"])
	var pc := UiKit.player_color(idx)
	var fin := String(super_banner["tier"]) == "finisher"
	var col := Color(1.0, 0.82, 0.3) if fin else pc
	var yy := 270.0 if idx == 0 else 350.0
	var band := PackedVector2Array([Vector2(0, yy - 96), Vector2(W, yy - 140), Vector2(W, yy + 24), Vector2(0, yy + 68)])
	c.draw_polygon(band, PackedColorArray([Color(0, 0, 0, 0.78 * a), Color(0, 0, 0, 0.35 * a), Color(0, 0, 0, 0.35 * a), Color(0, 0, 0, 0.78 * a)]))
	c.draw_line(Vector2(0, yy - 96), Vector2(W, yy - 140), UiKit.alpha(col, 0.95 * a), 4.0)
	c.draw_line(Vector2(0, yy + 68), Vector2(W, yy + 24), UiKit.alpha(col, 0.95 * a), 4.0)
	UiKit.text(c, B, Vector2(86 - slide, yy - 68), "FINISHER" if fin else "SUPER ART", 26, UiKit.alpha(col, a), 0, 5)
	var nm := String(super_banner["name"]).to_upper()
	UiKit.slanted(c, F, Vector2(80 - slide, yy + 22), nm, 118 if fin else 104, Color(1, 1, 1, a), 0, 12, UiKit.alpha(col, 0.9 * a), 0.18)

func _paint_over(c: Control) -> void:
	if sim.phase != MatchSim.PH_OVER:
		return
	var F := UiKit.display()
	var B := UiKit.body()
	var wname := "DRAW"
	var col := Color(1, 1, 1)
	if sim.match_winner >= 0:
		wname = sim.fighters[sim.match_winner].def.display.to_upper()
		col = UiKit.player_color(sim.match_winner)
	c.draw_rect(Rect2(0, 330, W, 340), Color(0.01, 0.015, 0.03, 0.8))
	UiKit.hline_glow(c, 0, W, 330, UiKit.GOLD, 2.0)
	UiKit.hline_glow(c, 0, W, 670, UiKit.GOLD, 2.0)
	UiKit.text(c, B, Vector2(W * 0.5, 396), "VICTORY" if sim.match_winner >= 0 else "NO CONTEST", 30, UiKit.GOLD, 1, 5)
	UiKit.text(c, F, Vector2(W * 0.5, 530), wname, 168, Color(1, 1, 1), 1, 16, UiKit.alpha(col, 0.9))
	if sim.match_winner >= 0:
		UiKit.text(c, F, Vector2(W * 0.5, 596), "WINS", 64, col * 1.3, 1, 8, UiKit.alpha(col, 0.7))
	UiKit.text(c, B, Vector2(W * 0.5, 648), "START  PAUSE        A  REMATCH        B  MENU", 26, Color(1, 1, 1, 0.8), 1, 5)

# ---------------------------------------------------------------------------------------------
const STAND_SLOTS := ["5L", "5K", "5H"]
const CROUCH_SLOTS := ["2L", "2K", "2H"]
const AIR_SLOTS := ["jL", "jM", "jH", "jK"]
const SLOT_NAME := {
	"5L": "Light", "5K": "Kick", "5H": "Heavy",
	"2L": "Crouch Light", "2K": "Crouch Kick", "2H": "Crouch Heavy",
	"jL": "Jump Light", "jM": "Jump Medium", "jH": "Jump Heavy", "jK": "Jump Kick",
}

func _btn(slot: String, player: int) -> String:
	var L := BindLabels.letter_label(player, slot.substr(slot.length() - 1, 1))
	if slot.begins_with("j"):
		return "Jump + " + L
	if slot.begins_with("2"):
		return "↓  +  " + L
	return L

func _move_name(slot: String, m: Dictionary) -> String:
	var raw := String(m.get("name", "")).strip_edges()
	if raw != "" and not SLOT_NAME.has(raw) and raw != slot:
		return raw
	return String(SLOT_NAME.get(slot, raw if raw != "" else slot))

func _row(c: Control, F: Font, B: Font, x: float, y: float, btn: String, nm: String, col: Color) -> void:
	var chip := Rect2(x + 28, y - 18, 320, 30)
	UiKit.glass(c, UiKit.cut_plate(chip, 8.0), Color(0.07, 0.08, 0.14), 0.92, UiKit.alpha(UiKit.GOLD, 0.55), 1.3)
	var bsz := 16 if btn.length() > 14 else 18
	UiKit.text(c, F, Vector2(x + 188, y + 4), btn, bsz, UiKit.GOLD_HI, 1, 3)
	UiKit.text(c, B, Vector2(x + 368, y + 4), nm, 20, col, 0, 3)

func _head(c: Control, B: Font, x: float, y: float, s: String) -> void:
	UiKit.text(c, B, Vector2(x + 28, y), s, 16, UiKit.STEEL, 0, 3)

func _paint_moves(c: Control) -> void:
	var F := UiKit.display()
	var B := UiKit.body()
	c.draw_rect(Rect2(0, 0, W, H), Color(0, 0, 0, 0.62))
	for i in range(2):
		var f: Fighter = sim.fighters[i]
		var x := 40.0 if i == 0 else 980.0
		var pc := UiKit.player_color(i)
		var panel := Rect2(x, 100, 900, 920)
		UiKit.glass(c, UiKit.cut_plate(panel, 18.0), Color(0.04, 0.05, 0.1), 0.95, UiKit.GOLD, 2.0)
		UiKit.text(c, F, Vector2(x + 36, 158), "P%d   %s" % [i + 1, f.def.display.to_upper()], 36, Color(1, 1, 1), 0, 6, UiKit.alpha(pc, 0.55))
		UiKit.hline_glow(c, x + 36, x + 864, 176, pc, 2.0)
		var y := 202.0
		_head(c, B, x, y, "STANDING")
		y += 12.0
		for slot in STAND_SLOTS:
			if not f.def.normals.has(slot):
				continue
			y += 32.0
			_row(c, F, B, x, y, _btn(slot, i), _move_name(slot, f.def.normals[slot]), Color(1, 1, 1))
		y += 18.0
		_head(c, B, x, y, "CROUCH")
		y += 12.0
		for slot in CROUCH_SLOTS:
			if not f.def.normals.has(slot):
				continue
			y += 32.0
			_row(c, F, B, x, y, _btn(slot, i), _move_name(slot, f.def.normals[slot]), Color(1, 1, 1))
		y += 18.0
		_head(c, B, x, y, "JUMP")
		y += 12.0
		for slot in AIR_SLOTS:
			if not f.def.normals.has(slot):
				continue
			y += 32.0
			_row(c, F, B, x, y, _btn(slot, i), _move_name(slot, f.def.normals[slot]), Color(1, 1, 1))
		y += 20.0
		_head(c, B, x, y, "SPECIALS")
		y += 12.0
		var order := {"regular": 0, "super": 1, "finisher": 2}
		var list := f.def.specials.duplicate()
		list.sort_custom(func(a, b): return int(order[a["tier"]]) < int(order[b["tier"]]))
		for m2 in list:
			var tier := String(m2["tier"])
			var col := Color(1, 1, 1) if tier == "regular" else (Color(0.55, 0.88, 1.0) if tier == "super" else Color(1.0, 0.62, 0.92))
			var cmd := BindLabels.command(String(m2["command"]), i)
			if bool(m2["air_only"]):
				cmd = "Jump + " + cmd
			y += 32.0
			if y > 990.0:
				break
			_row(c, F, B, x, y, cmd, String(m2["name"]), col)
		if f.def.style_move != null and y <= 958.0:
			y += 32.0
			_row(c, F, B, x, y, BindLabels.action_label(i, "style"), String(f.def.style_move["name"]), UiKit.GOLD_HI)
	UiKit.text(c, B, Vector2(W * 0.5, 1048), "START  closes", 18, Color(1, 1, 1, 0.45), 1, 3)
