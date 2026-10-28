class_name Hud
extends CanvasLayer
## Premium heads-up display: glass health bars with portraits, medallion timer, tiered super meter,
## charge / Y-ready feedback, combo counter, cinematic banners, move list.

const MoveSheet := preload("res://scripts/view/move_sheet.gd")
const W := 1920.0
const H := 1080.0

var sim: MatchSim
var canvas: HudCanvas
var show_moves := false
var show_help := true
static var shown := true

static func load() -> void:
	var cfg := ConfigFile.new()
	if cfg.load("user://settings.cfg") != OK:
		return
	shown = bool(cfg.get_value("ui", "hud", true))

static func toggle() -> bool:
	shown = not shown
	var cfg := ConfigFile.new()
	cfg.load("user://settings.cfg")
	cfg.set_value("ui", "hud", shown)
	cfg.save("user://settings.cfg")
	return shown
var move_scroll := 0
var move_focus := 0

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
var got_em := {}
var portraits: Array = []
var t := 0.0
var wash := Color(1.0, 0.8, 0.4)
var wash_a := 0.0
var letterbox := 0.0
var cutin := {}
var rank_slam := {}
## Last arcade fight. The win screen is the syndicate card instead of a plain name.
var arcade_finale := false
## Buff chip (Surge, Spark and every buff super). Same numbers the sim applies in match_sim / fighter.
const BUFF_LINE := "+20% DMG  /  +25% SPD"
const BUFF_BLINK := 45
var buff_fade := [0.0, 0.0]
var buff_last_src := ["", ""]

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
		p.visible = shown
		canvas.add_child(p)
		p.set_fighter(f.def, f.alt)
		portraits.append(p)

func refresh_portraits() -> void:
	if sim == null:
		return
	for i in range(mini(portraits.size(), 2)):
		var f: Fighter = sim.fighters[i]
		var p: UiKit.Portrait = portraits[i]
		p.set_fighter(f.def, f.alt)

func banner(text: String, color: Color, life: float = 1.4, size: int = 150, y: float = 400.0) -> void:
	banners.append({"text": text, "col": color, "age": 0.0, "life": life, "size": size, "y": y})

## Portrait slash. Used for supers, the boss walk-in, and the killing blow.
func begin_cutin(idx: int, tag: String, title: String, col: Color, life: float, sub: String = "") -> void:
	cutin = {
		"idx": idx, "tag": tag, "title": title, "sub": sub,
		"age": 0.0, "life": life, "col": col,
	}
	letterbox = 1.0
	wash = col
	wash_a = 0.16

func on_event(e: Dictionary) -> void:
	match String(e["type"]):
		"round_intro":
			banner("ROUND %d" % int(e["round"]), Color(1, 1, 1), 1.5, 170, 410.0)
		"fight":
			banner("FIGHT!", UiKit.GOLD_HI, 0.9, 230, 410.0)
		"blast_ko":
			banner("K.O.", Color(1.0, 0.28, 0.22), 1.2, 220, 430.0)
		"item_get":
			banner(String(e.get("kind", "ITEM")).to_upper(), UiKit.GOLD_HI, 0.7, 70, 560.0)
		"ko":
			if bool(e["time_out"]) and int(e["winner"]) == -2:
				banner("DRAW", Color(1, 1, 1), 2.0, 200, 430.0)
			elif bool(e["time_out"]):
				banner("TIME UP", UiKit.GOLD_HI, 2.0, 200, 430.0)
			else:
				banner("K.O.", Color(1.0, 0.28, 0.22), 2.4, 320, 460.0)
			if bool(e.get("perfect", false)):
				banner("PERFECT", UiKit.GOLD_HI, 1.6, 120, 620.0)
		"hit":
			var a := int(e["attacker"])
			combo_data[a] = {"hits": int(e["combo"]), "dmg": int(e["combo_dmg"])}
			combo_pop[a] = 1.0
			combo_fade[a] = 1.6
			hurt_shake[1 - a] = 1.0
			if bool(e["counter"]):
				banner("COUNTER", Color(1.0, 0.35, 0.25), 0.7, 160, 560.0)
		"combo_end":
			var ended := int(e["hits"])
			var word := _tier_word(ended)
			if ended >= 20 and word != "":
				rank_slam = {"text": word, "age": 0.0, "life": 0.42, "hits": ended, "idx": int(e["idx"])}
		"clash":
			banner("CLASH", Color(0.85, 0.9, 1.0), 0.65, 150, 500.0)
		"parry":
			banner("PERFECT PARRY" if bool(e["perfect"]) else "PARRY", UiKit.GOLD_HI, 0.7, 80, 600.0)
		"exchange":
			banner("GUARD CANCEL" if bool(e.get("guard", false)) else "EXCHANGE", Color(0.55, 0.85, 1.0), 0.55, 70, 600.0)
		"chase":
			banner("CHASE", Color(1.0, 0.72, 0.28), 0.45, 60, 580.0)
		"surge":
			var brk := bool(e["break"])
			if brk:
				banner("SURGE BREAK", Color(0.75, 0.45, 1.0), 0.75, 90, 600.0)
			else:
				banner("SPARK", Color(1.0, 0.78, 0.3), 0.7, 80, 600.0)
			banner(BUFF_LINE, Color(1.0, 0.92, 0.65), 0.9, 34, 655.0)
		"buff":
			if not super_banner.is_empty() and int(super_banner["idx"]) == int(e["idx"]):
				super_banner["sub"] = BUFF_LINE
				super_banner["life"] = maxf(float(super_banner["life"]), float(super_banner["age"]) + 0.9)
			else:
				banner(String(e.get("name", "POWER UP")), Color(1.0, 0.82, 0.35), 0.8, 60, 600.0)
				banner(BUFF_LINE, Color(1.0, 0.92, 0.65), 0.9, 34, 655.0)
		"buff_end":
			var bi := int(e["idx"])
			if bi >= 0 and bi < 2:
				buff_fade[bi] = 1.0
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
		"grab":
			banner("GRAB", Color(1.0, 0.82, 0.45), 0.45, 50, 560.0)
		"throw_break":
			banner("THROW BREAK", Color(0.65, 0.92, 1.0), 0.5, 60, 560.0)
		"throw", "got_em":
			got_em = {"age": 0.0, "life": 1.2, "idx": int(e.get("idx", 0))}
		"match_over":
			pass

func _process(delta: float) -> void:
	if sim == null:
		return
	t += delta
	for i in range(2):
		var bf: Fighter = sim.fighters[i]
		if bf.buff > 0:
			buff_last_src[i] = bf.buff_src
			buff_fade[i] = 0.0
		elif float(buff_fade[i]) > 0.0:
			buff_fade[i] = maxf(0.0, float(buff_fade[i]) - delta * 1.4)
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
	if not got_em.is_empty():
		got_em["age"] = float(got_em["age"]) + delta
		if float(got_em["age"]) >= float(got_em["life"]):
			got_em = {}
	if not cutin.is_empty():
		cutin["age"] = float(cutin["age"]) + delta
		letterbox = 1.0
		wash_a = maxf(wash_a, 0.12)
		if float(cutin["age"]) >= float(cutin["life"]):
			cutin = {}
	if cutin.is_empty():
		letterbox = maxf(0.0, letterbox - delta * 2.2)
		wash_a = maxf(0.0, wash_a - delta * 1.5)
	if not rank_slam.is_empty():
		rank_slam["age"] = float(rank_slam["age"]) + delta
		if float(rank_slam["age"]) >= float(rank_slam["life"]):
			rank_slam = {}
	for i in range(mini(portraits.size(), 2)):
		var hot := sim.in_heat(sim.fighters[i])
		var pr: UiKit.Portrait = portraits[i]
		if hot:
			var th: Color = sim.fighters[i].def.theme_color()
			pr.frame_col = th.lerp(Color(1.0, 0.22, 0.12), 0.18 + 0.22 * sin(t * 6.0))
			pr.rim.queue_redraw()
		elif pr.frame_col != UiKit.GOLD:
			pr.frame_col = UiKit.GOLD
			pr.rim.queue_redraw()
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
	for pr in portraits:
		if pr is CanvasItem:
			pr.visible = shown
	if wash_a > 0.01:
		c.draw_rect(Rect2(0, 0, W, H), Color(wash.r, wash.g, wash.b, wash_a * 0.55))
	var heat := _any_heat()
	if shown:
		UiKit.vignette(c, W, H, 0.4 if heat else 0.34)
		if heat:
			var pulse := 0.05 + 0.03 * sin(t * 5.0)
			c.draw_rect(Rect2(0, 0, W, H), Color(0.55, 0.02, 0.03, pulse))
		_paint_bars(c)
		_paint_heat(c)
		_paint_timer(c)
		_paint_meters(c)
		_paint_combo(c)
	_paint_banners(c)
	_paint_cutin(c)
	_paint_super(c)
	_paint_rank(c)
	_paint_got_em(c)
	_paint_letterbox(c)
	_paint_over(c)
	var B := UiKit.body()
	if shown and sim.training:
		UiKit.text(c, B, Vector2(W * 0.5, 190), "TRAINING   " + mode_label, 26, UiKit.GOLD_HI, 1, 5)
	elif shown and mode_label != "":
		UiKit.text(c, B, Vector2(W * 0.5, 190), mode_label, 24, UiKit.GOLD_HI, 1, 5)
	if shown and show_help and not show_moves:
		var help := "%s  pause   %s  move list   LB+RB Ripple   F3 reset   F4 inf meter   F5 training   F8 remap   F2 ghost" % [
			BindLabels.start_name(0), BindLabels.select_name(0)]
		if mode_label.begins_with("P2: GHOST") or mode_label.begins_with("P2: TRAINED"):
			help += "   F7 forget"
		UiKit.text(c, B, Vector2(W * 0.5, 1068), help, 18, Color(1, 1, 1, 0.42), 1, 4)
	if shown and not show_moves:
		_paint_live_pads(c)
	if shown and BindLabels.show_overhead and not show_moves:
		_paint_overhead(c)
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
		var other: Fighter = sim.fighters[1 - i]
		var mark := pc
		if other != null and other.def != null and other.def.id == f.def.id:
			mark = Palettes.swatch(f.def.id, f.def.theme_color(), f.alt)
		UiKit.glass(c, UiKit.cut_plate(chip, 6.0), UiKit.mul(mark, 0.55), 0.9, mark, 1.5)
		UiKit.text(c, B, chip.get_center() + Vector2(0, 7), tag, 17, Color(1, 1, 1), 1, 3)
		if f.alt > 0:
			var an := Palettes.alt_name(f.def.id, f.alt)
			var ax := cx0 + 106.0 if not mir else cx0 - 10.0
			UiKit.text(c, B, Vector2(ax, ny - 4.0), an, 17, UiKit.STEEL, 0 if not mir else 2, 4)
		if f.form_timer_on or f.pending_base_return:
			var bar := Rect2(bx, ny + 10.0, bw * 0.42, 6.0) if not mir else Rect2(bx + bw - bw * 0.42, ny + 10.0, bw * 0.42, 6.0)
			var fr := clampf(float(f.form_timer) / 900.0, 0.0, 1.0)
			c.draw_rect(bar, Color(0.08, 0.04, 0.04, 0.7))
			var fill := Rect2(bar.position, Vector2(bar.size.x * fr, bar.size.y))
			if mir:
				fill.position.x = bar.position.x + bar.size.x * (1.0 - fr)
			c.draw_rect(fill, Color(1.0, 0.35, 0.12, 0.95))
		if f.buff > 0 or float(buff_fade[i]) > 0.0:
			_paint_buff_chip(c, f, i, bx, bw, ny, mir)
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

## Buff chip under the name plate: source, what it does, a bar that drains with the buff, a seconds
## readout, and a blink for the last BUFF_BLINK ticks. After it runs out it fades as "ENDED".
func _paint_buff_chip(c: Control, f: Fighter, i: int, bx: float, bw: float, ny: float, mir: bool) -> void:
	var B := UiKit.body()
	var live := f.buff > 0
	var a := 1.0
	var ending := live and f.buff <= BUFF_BLINK
	if ending:
		a = 0.4 + 0.6 * absf(sin(t * 12.0))
	elif not live:
		a = clampf(float(buff_fade[i]), 0.0, 1.0)
	if a <= 0.01:
		return
	var th: Color = f.def.theme_color()
	var src := f.buff_src if live else String(buff_last_src[i])
	if src == "":
		src = "POWER"
	var label := ("%s   %s" % [src, BUFF_LINE]) if live else ("%s  ENDED" % src)
	var fs := 17
	var tw := B.get_string_size(label, HORIZONTAL_ALIGNMENT_LEFT, -1, fs).x
	var cw := tw + 28.0
	var cy := ny + (22.0 if (f.form_timer_on or f.pending_base_return) else 12.0)
	var cx := bx if not mir else bx + bw - cw
	var chip := Rect2(cx, cy, cw, 26.0)
	var edge := th.lerp(Color(1, 1, 1), 0.35)
	UiKit.glass(c, UiKit.cut_plate(chip, 6.0), UiKit.mul(th, 0.35), 0.88 * a, UiKit.alpha(edge, a), 1.5)
	UiKit.text(c, B, Vector2(chip.position.x + 14.0, chip.position.y + 19.0), label, fs,
		Color(1.0, 0.95, 0.82, a) if live else Color(0.75, 0.75, 0.8, a), 0, 3)
	var bar := Rect2(chip.position.x, chip.end.y + 4.0, cw, 5.0)
	c.draw_rect(bar, Color(0.05, 0.05, 0.08, 0.75 * a))
	if live:
		var fr := clampf(float(f.buff) / float(maxi(f.buff_total, f.buff)), 0.0, 1.0)
		var fill := Rect2(bar.position, Vector2(bar.size.x * fr, bar.size.y))
		if mir:
			fill.position.x = bar.end.x - bar.size.x * fr
		var bc := th.lerp(Color(1.0, 0.9, 0.5), 0.35)
		if ending:
			bc = bc.lerp(Color(1.0, 0.3, 0.2), 0.55)
		c.draw_rect(fill, Color(bc.r, bc.g, bc.b, 0.95 * a))
		var secs := "%.1fs" % (float(f.buff) / 60.0)
		var sx := chip.end.x + 10.0 if not mir else chip.position.x - 10.0
		UiKit.text(c, B, Vector2(sx, chip.position.y + 19.0), secs, 17, Color(1.0, 0.9, 0.6, a), 0 if not mir else 2, 3)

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
		var yready := f.meter >= 9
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
	if hits >= 30:
		return "UNREAL"
	if hits >= 22:
		return "SAVAGE"
	if hits >= 16:
		return "BRUTAL"
	if hits >= 12:
		return "GREAT"
	if hits >= 8:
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
	if super_banner.has("sub"):
		UiKit.text(c, B, Vector2(96 - slide, yy + 62), String(super_banner["sub"]), 30, Color(1.0, 0.92, 0.6, a), 0, 5, UiKit.alpha(col, 0.6 * a))

func _paint_got_em(c: Control) -> void:
	if got_em.is_empty():
		return
	var F := UiKit.display()
	var B := UiKit.body()
	var k := float(got_em["age"]) / float(got_em["life"])
	var a := 1.0 if k < 0.72 else (1.0 - (k - 0.72) / 0.28)
	var pop := 1.0 + (1.0 - minf(k * 7.0, 1.0)) * 0.55
	var slide := (1.0 - minf(k * 8.0, 1.0)) * 80.0
	var dest := Vector2(W - 108.0 + slide, H - 92.0)
	var origin := Vector2(W * 0.18, H * 0.42)
	var dir := dest - origin
	var nrm := Vector2(-dir.y, dir.x)
	if nrm.length() > 0.001:
		nrm = nrm.normalized()
	var wide := 70.0 * (0.55 + 0.45 * a)
	var tight := 10.0
	var beam := PackedVector2Array([
		origin + nrm * wide, origin - nrm * wide,
		dest - nrm * tight, dest + nrm * tight
	])
	var gold := UiKit.GOLD_HI
	c.draw_polygon(beam, PackedColorArray([
		UiKit.alpha(gold, 0.0), UiKit.alpha(gold, 0.0),
		UiKit.alpha(gold, 0.55 * a), UiKit.alpha(gold, 0.55 * a)
	]))
	var core := PackedVector2Array([
		origin + nrm * 10.0, origin - nrm * 10.0,
		dest - nrm * 3.0, dest + nrm * 3.0
	])
	c.draw_polygon(core, PackedColorArray([
		Color(1, 1, 1, 0.0), Color(1, 1, 1, 0.0),
		Color(1, 1, 1, 0.85 * a), Color(1, 1, 1, 0.85 * a)
	]))
	c.draw_circle(dest, 16.0 + 22.0 * (1.0 - minf(k * 5.0, 1.0)), Color(1.0, 0.86, 0.4, 0.35 * a))
	c.draw_circle(dest, 6.0, Color(1, 1, 1, 0.7 * a))
	var sz := int(86.0 * pop)
	UiKit.slanted(c, F, dest + Vector2(-8, 18), "GOT EM", sz, Color(1, 1, 1, a), 2, 10,
		UiKit.alpha(gold, 0.95 * a), -0.2)
	UiKit.text(c, B, dest + Vector2(-10, 58), "THROWN", 22, UiKit.alpha(gold, 0.85 * a), 2, 4)

func _any_heat() -> bool:
	if sim == null:
		return false
	for i in range(2):
		if sim.in_heat(sim.fighters[i]):
			return true
	return false

func _paint_heat(c: Control) -> void:
	var F := UiKit.display()
	for i in range(2):
		if not sim.in_heat(sim.fighters[i]):
			continue
		var th: Color = sim.fighters[i].def.theme_color()
		var pulse := 0.75 + 0.25 * sin(t * 10.0)
		var right := i == 1
		var x := 96.0 if not right else W - 96.0
		UiKit.text(c, F, Vector2(x, 176), "HEAT", 26, Color(1.0, 0.35, 0.18, 0.85) * pulse, 1 if not right else 2, 4, Color(th.r, th.g, th.b, 0.45))

## Draws the fighter inside `box` without stretching a small face across it.
## A dedicated portrait stays near its real pixel size. Everyone else uses the full idle body.
func _fit_fighter(c: Control, f: Fighter, box: Rect2, flip: bool, mod: Color) -> void:
	var d: FighterDef = f.def
	var tex: Texture2D = d.portrait_texture()
	var src := Rect2()
	if tex != null:
		src = Rect2(0, 0, tex.get_width(), tex.get_height())
	else:
		var clip := d.portrait_clip()
		if clip == "":
			return
		tex = d.texture(clip, d.portrait_cel())
		if tex == null:
			return
		src = UiKit.body_region(d).intersection(Rect2(0, 0, tex.get_width(), tex.get_height()))
	if tex == null or src.size.x < 2.0 or src.size.y < 2.0:
		return
	var fit := minf(box.size.x / src.size.x, box.size.y / src.size.y)
	fit = minf(fit, 1.15)
	var w := src.size.x * fit
	var h := src.size.y * fit
	var dst := Rect2(box.position.x + (box.size.x - w) * 0.5, box.position.y + box.size.y - h, w, h)
	var pts := PackedVector2Array([
		dst.position,
		dst.position + Vector2(w, 0),
		dst.position + Vector2(w, h),
		dst.position + Vector2(0, h),
	])
	UiKit.tex_poly(c, tex, pts, dst, src, flip, mod)

func _paint_letterbox(c: Control) -> void:
	if letterbox <= 0.02:
		return
	var h := 56.0 * letterbox
	c.draw_rect(Rect2(0, 0, W, h), Color(0, 0, 0, 0.92))
	c.draw_rect(Rect2(0, H - h, W, h), Color(0, 0, 0, 0.92))
	var edge := Color(wash.r, wash.g, wash.b, 0.85 * letterbox)
	c.draw_rect(Rect2(0, h - 4, W, 4), edge)
	c.draw_rect(Rect2(0, H - h, W, 4), edge)

func _paint_cutin(c: Control) -> void:
	if cutin.is_empty() or sim == null:
		return
	var F := UiKit.display()
	var B := UiKit.body()
	var k := float(cutin["age"]) / maxf(float(cutin["life"]), 0.01)
	var a := 1.0 if k < 0.72 else (1.0 - (k - 0.72) / 0.28)
	var idx := clampi(int(cutin["idx"]), 0, 1)
	var f: Fighter = sim.fighters[idx]
	var col: Color = cutin["col"]
	var from_left := idx == 0
	var travel := (1.0 - minf(k * 7.0, 1.0)) * 240.0
	var box := Rect2(128.0 - travel, 300.0, 280.0, 430.0) if from_left else Rect2(W - 408.0 + travel, 300.0, 280.0, 430.0)
	var plate := UiKit.para(box.position.x - 18.0, box.position.y - 16.0, box.size.x + 36.0, box.size.y + 28.0, 42.0, 0.0, 1.0, not from_left)
	c.draw_colored_polygon(plate, Color(0.02, 0.02, 0.04, 0.82 * a))
	UiKit.outline(c, plate, Color(col.r, col.g, col.b, 0.95 * a), 3.0)
	var stripe_y := box.position.y + 36.0
	for i in range(4):
		var y0 := stripe_y + float(i) * 22.0
		var x0 := 70.0 if from_left else W * 0.46
		var x1 := W * 0.46 if from_left else W - 70.0
		c.draw_line(Vector2(x0, y0), Vector2(x1, y0 - 18.0), Color(col.r, col.g, col.b, 0.22 * a), 2.0)
	_fit_fighter(c, f, box, not from_left, Color(1, 1, 1, a))
	var tx := 500.0 if from_left else W - 500.0
	var al := 0 if from_left else 2
	var lean := 0.12 if from_left else -0.12
	UiKit.text(c, B, Vector2(tx, 360), String(cutin["tag"]), 26, Color(col.r, col.g, col.b, a), al, 4)
	var title := String(cutin["title"]).to_upper()
	var sz := 92
	if title.length() > 16:
		sz = 58
	elif title.length() > 11:
		sz = 72
	UiKit.slanted(c, F, Vector2(tx + (8.0 if from_left else -8.0), 468), title, sz, Color(col.r, col.g, col.b, 0.45 * a), al, 0, Color(0, 0, 0, 0), lean)
	UiKit.slanted(c, F, Vector2(tx, 456), title, sz, Color(1, 1, 1, a), al, 8, Color(col.r, col.g, col.b, 0.8 * a), lean)
	var sub := String(cutin.get("sub", ""))
	if sub != "":
		UiKit.text(c, F, Vector2(tx, 530), sub, 36, Color(1.0, 0.86, 0.35, a), al, 5)

func _paint_rank(c: Control) -> void:
	if rank_slam.is_empty():
		return
	var F := UiKit.display()
	var k := float(rank_slam["age"]) / maxf(float(rank_slam["life"]), 0.01)
	var a := 1.0 if k < 0.55 else (1.0 - (k - 0.55) / 0.45)
	var pop := 1.0 + (1.0 - minf(k * 8.0, 1.0)) * 0.85
	var hits := int(rank_slam["hits"])
	var hot := Color(1.0, 0.86, 0.28).lerp(Color(1.0, 0.22, 0.14), clampf(float(hits - 5) / 12.0, 0.0, 1.0))
	var y := 520.0
	var band_h := 52.0 * pop
	c.draw_rect(Rect2(0, y - band_h, W, band_h * 1.5), Color(0, 0, 0, 0.22 * a))
	UiKit.slanted(c, F, Vector2(W * 0.5, y), String(rank_slam["text"]), int(118.0 * pop), Color(hot.r, hot.g, hot.b, a), 1, 8, Color(hot.r, hot.g, hot.b, 0.45 * a), 0.04)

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
	var finale := arcade_finale and sim.match_winner == 0
	c.draw_rect(Rect2(0, 250 if finale else 330, W, 520 if finale else 340), Color(0.01, 0.015, 0.03, 0.84 if finale else 0.8))
	UiKit.hline_glow(c, 0, W, 250 if finale else 330, UiKit.GOLD, 2.0)
	UiKit.hline_glow(c, 0, W, 770 if finale else 670, UiKit.GOLD, 2.0)
	if finale:
		var champ: Fighter = sim.fighters[0]
		var dst := Rect2(120, 300, 280, 420)
		var pts := UiKit.para(dst.position.x - 16.0, dst.position.y - 12.0, dst.size.x + 32.0, dst.size.y + 24.0, 36.0, 0.0, 1.0, false)
		c.draw_colored_polygon(pts, Color(0.02, 0.02, 0.04, 0.9))
		UiKit.outline(c, pts, col, 3.0)
		_fit_fighter(c, champ, dst, false, Color(1, 1, 1, 1))
		UiKit.text(c, B, Vector2(W * 0.62, 340), "ARCADE CLEAR", 28, UiKit.GOLD, 1, 5)
		UiKit.text(c, F, Vector2(W * 0.62, 470), wname, 92, Color(1, 1, 1), 1, 10, UiKit.alpha(col, 0.9))
		UiKit.text(c, F, Vector2(W * 0.62, 560), "RUNS THE SYNDICATE", 42, col * 1.3, 1, 6, UiKit.alpha(col, 0.75))
	else:
		UiKit.text(c, B, Vector2(W * 0.5, 396), "VICTORY" if sim.match_winner >= 0 else "NO CONTEST", 30, UiKit.GOLD, 1, 5)
		UiKit.text(c, F, Vector2(W * 0.5, 530), wname, 168, Color(1, 1, 1), 1, 16, UiKit.alpha(col, 0.9))
		if sim.match_winner >= 0:
			UiKit.text(c, F, Vector2(W * 0.5, 596), "WINS", 64, col * 1.3, 1, 8, UiKit.alpha(col, 0.7))
	UiKit.text(c, B, Vector2(W * 0.5, 800 if finale else 648),
		"%s  PAUSE        %s  REMATCH        %s  MENU" % [
			BindLabels.start_name(0), BindLabels.confirm_name(0), BindLabels.back_name(0)],
		26, Color(1, 1, 1, 0.8), 1, 5)

# ---------------------------------------------------------------------------------------------
func scroll_moves(dir: int) -> void:
	move_scroll = maxi(0, move_scroll + dir)
	if canvas:
		canvas.queue_redraw()

func toggle_moves() -> void:
	show_moves = not show_moves
	if show_moves:
		move_scroll = 0
	if canvas:
		canvas.queue_redraw()

## Live buttons for the remote seated on this side. The host Xbox stays on the
## left. The guest Switch stays on the right. A press on one pad does not light the other.
func _paint_live_pads(c: Control) -> void:
	var B := UiKit.body()
	var pads := Input.get_connected_joypads()
	for i in range(2):
		var dev := -1
		if i < BindLabels.devices.size():
			dev = int(BindLabels.devices[i])
		var who := "P%d  NO PAD" % (i + 1)
		if i == 1 and dev < 0:
			who = "P2  ONLY ONE CONTROLLER" if pads.size() < 2 else "P2  NO PAD"
		elif dev >= 0:
			var prof := PadProfile.of_device(dev)
			who = "P%d  %s  #%d" % [i + 1, prof.short_name, dev]
		var bits: PackedStringArray = PackedStringArray()
		if dev >= 0:
			var mask := Inp.sample_pad(i, dev, false)
			for n in range(Inp.COUNT):
				if mask & (1 << n):
					bits.append(String(Inp.NAMES[n]).to_upper())
		var pressed := "  ".join(bits) if bits.size() > 0 else "—"
		var text := "%s    %s" % [who, pressed]
		var tw := B.get_string_size(text, HORIZONTAL_ALIGNMENT_LEFT, -1, 16).x
		var plate_w := maxf(320.0, tw + 28.0)
		var x := 24.0 if i == 0 else W - 24.0 - plate_w
		var y := 212.0
		UiKit.glass(c, UiKit.cut_plate(Rect2(x, y - 22.0, plate_w, 34.0), 8.0), Color(0.02, 0.03, 0.07), 0.86, UiKit.player_color(i), 1.6)
		UiKit.text(c, B, Vector2(x + 14.0, y), text, 16, Color(1, 1, 1, 0.96), 0, 3)

func _paint_overhead(c: Control) -> void:
	var F := UiKit.display()
	var B := UiKit.body()
	var slots: Array = [0]
	if cpu_flags.size() > 1 and not bool(cpu_flags[1]):
		slots.append(1)
	for i in slots:
		var rows: Array = BindLabels.overhead_rows(i)
		var w := 300.0
		var h := 40.0 + rows.size() * 24.0
		var x := 22.0 if i == 0 else W - 22.0 - w
		var y := 728.0
		var r := Rect2(x, y, w, h)
		UiKit.glass(c, UiKit.cut_plate(r, 12.0), Color(0.03, 0.035, 0.07), 0.78, UiKit.alpha(UiKit.GOLD, 0.7), 1.3)
		var who := PadProfile.of_device(BindLabels._pad_device(i, -1))
		UiKit.text(c, B, Vector2(x + 16, y + 26), "P%d  %s" % [i + 1, who.short_name], 14, UiKit.GOLD_HI, 0, 3)
		for k in range(rows.size()):
			var pair: Array = rows[k]
			var yy := y + 48.0 + k * 24.0
			UiKit.text(c, B, Vector2(x + 16, yy), String(pair[0]), 15, UiKit.STEEL, 0, 3)
			UiKit.text(c, F, Vector2(x + w - 20, yy), String(pair[1]), 16, Color(1, 1, 1, 0.92), 2, 3)

func _paint_moves(c: Control) -> void:
	c.draw_rect(Rect2(0, 0, W, H), Color(0, 0, 0, 0.62))
	var who := clampi(move_focus, 0, 1)
	var f: Fighter = sim.fighters[who]
	var title := "P%d    %s" % [who + 1, f.def.display]
	var footer := BindLabels.move_list_footer(who)
	var max_s := MoveSheet.paint(c, Rect2(32, 28, W - 64, H - 56), f.def, who, move_scroll, title, footer)
	move_scroll = clampi(move_scroll, 0, max_s)
