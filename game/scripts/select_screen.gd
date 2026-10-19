class_name SelectScreen
extends Control
## Premium two-player character select with colour (alt) picking.
##   Stick / D-pad / WASD / arrows move the 5-column roster
##   X / Y (or Q / E) cycle colour · A lock · B undo · Start fight
##   TAB / Select: P2 human/CPU

signal chosen(id0: String, id1: String, p2_cpu: bool, alts: Array)
signal online_picked(fid: String, alt: int)
signal cancelled()

const W := 1920.0
const H := 1080.0

var ids: Array = []
var defs: Array = []
var themes: Array = []
var cursor := [0, 1]
var locked := [-1, -1]
var alt := [0, 1]
var p2_cpu := true
var play_mode := "versus"          # versus | arcade | online
var banner := ""
var t := 0.0
var sfx: Sfx
var rng := RandomNumberGenerator.new()

var tiles: Array = []              # UiKit.Portrait per roster entry
var figs: Array = []               # Sprite2D per player
var fg: Control
var swap_t := [1.0, 1.0]
var lock_t := [0.0, 0.0]
var last_idx := [-1, -1]
var last_alt := [-1, -1]
var launching := false

class Fg extends Control:
	var s: SelectScreen
	func _draw() -> void:
		if s != null:
			s.paint_fg(self)

func setup(sound: Sfx, mode: String = "versus") -> void:
	sfx = sound
	play_mode = mode
	p2_cpu = mode != "versus"
	ids = FighterDef.roster_ids()
	for id in ids:
		var d := FighterDef.load_by_id(id)
		defs.append(d)
		themes.append(d.theme_color())
	cursor = [0, mini(1, ids.size() - 1)]
	rng.randomize()
	set_anchors_preset(Control.PRESET_FULL_RECT)
	mouse_filter = Control.MOUSE_FILTER_STOP
	# roster tiles
	for i in range(ids.size()):
		var p := UiKit.Portrait.new()
		p.size = Vector2(118, 118)
		p.position = tile_pos(i)
		p.shape = 1
		p.slant = 12.0
		p.wide = 0.48
		p.frame_col = Color(1, 1, 1, 0.28)
		add_child(p)
		p.set_fighter(defs[i], 0)
		tiles.append(p)
	# big figures
	for p in range(2):
		var sp := Sprite2D.new()
		sp.centered = false
		sp.offset = Vector2(-256, -430)
		sp.flip_h = p == 1
		sp.texture_filter = CanvasItem.TEXTURE_FILTER_LINEAR
		sp.visible = p == 0 or mode == "versus"
		add_child(sp)
		figs.append(sp)
	fg = Fg.new()
	fg.s = self
	fg.set_anchors_preset(Control.PRESET_FULL_RECT)
	fg.mouse_filter = Control.MOUSE_FILTER_IGNORE
	fg.z_index = 2
	add_child(fg)

func reload_live() -> void:
	ids = FighterDef.roster_ids()
	for i in range(mini(defs.size(), ids.size())):
		defs[i] = FighterDef.load_by_id(String(ids[i]))
		themes[i] = defs[i].theme_color()
		if i < tiles.size():
			tiles[i].set_fighter(defs[i], 0)
	last_idx = [-1, -1]
	last_alt = [-1, -1]

func tile_pos(i: int) -> Vector2:
	var cols := 5
	var tw := 118.0
	var gap := 12.0
	var row := i / cols
	var col := i % cols
	var in_row := mini(cols, ids.size() - row * cols)
	var total := in_row * tw + (in_row - 1) * gap
	var x0 := (W - total) * 0.5
	return Vector2(x0 + col * (tw + gap), 198.0 + row * 124.0)

func eff_alt(p: int) -> int:
	var a: int = alt[p]
	if p == 1 and _idx(0) == _idx(1) and alt[0] == alt[1]:
		a = (a + 1) % Palettes.COUNT
	return a

func _idx(p: int) -> int:
	return locked[p] if locked[p] >= 0 else cursor[p]

func swatch(i: int, a: int) -> Color:
	return Palettes.swatch(String(ids[i]), themes[i], a)

# ---------------------------------------------------------------------------------------------
func _process(delta: float) -> void:
	t += delta
	for p in range(2):
		swap_t[p] = minf(1.0, float(swap_t[p]) + delta * 4.5)
		lock_t[p] = maxf(0.0, float(lock_t[p]) - delta * 2.5)
		var idx := _idx(p)
		var a := eff_alt(p)
		var d: FighterDef = defs[idx]
		var sp: Sprite2D = figs[p]
		if idx != last_idx[p] or a != last_alt[p]:
			if idx != last_idx[p]:
				swap_t[p] = 0.0
			last_idx[p] = idx
			last_alt[p] = a
			sp.material = Palettes.make_material(a, d.id)
		var frames: Array = d.clips["idle"]["frames"]
		var n := maxi(frames.size(), 1)
		var fps := 8.5 if n >= 6 else 7.0
		var cel := int(floor(t * fps)) % n
		sp.texture = d.texture("idle", cel)
		var tex_h := d.idle_top / maxf(d.scale, 0.01)
		var breath := 1.0 + 0.01 * sin(t * 2.4)
		var k := 500.0 / tex_h * breath
		sp.scale = Vector2(k, k)
		if play_mode != "versus":
			sp.visible = p == 0
		var e := 1.0 - pow(1.0 - float(swap_t[p]), 3.0)
		var cx := 330.0 if p == 0 else W - 330.0
		var slide := (1.0 - e) * (-90.0 if p == 0 else 90.0)
		sp.position = Vector2(cx + slide, 776.0)
		var dimk := 1.0 if locked[p] < 0 else 0.92
		(sp.material as ShaderMaterial).set_shader_parameter("tint", Color(dimk, dimk, dimk, e))
	for i in range(tiles.size()):
		var p: UiKit.Portrait = tiles[i]
		var hot: bool = cursor[0] == i or cursor[1] == i
		p.dim = 0.0 if hot else 0.42
		p.redraw_all()
	queue_redraw()
	fg.queue_redraw()

func _target(p: int) -> int:
	return 1 if (p2_cpu and locked[0] >= 0 and locked[1] < 0) else p

func handle_menu(act: String, player: int) -> void:
	if launching:
		return
	var tgt := _target(player)
	match act:
		"left":
			_nudge(tgt, -1, 0)
		"right":
			_nudge(tgt, 1, 0)
		"up":
			_nudge(tgt, 0, -1)
		"down":
			_nudge(tgt, 0, 1)
		"alt_up":
			_cycle_alt(tgt, 1)
		"alt_down":
			_cycle_alt(tgt, -1)
		"confirm":
			_lock(tgt)
		"back":
			if locked[1] >= 0:
				locked[1] = -1
			elif locked[0] >= 0:
				locked[0] = -1
			else:
				cancelled.emit()
		"tab":
			if play_mode == "versus":
				p2_cpu = not p2_cpu
				sfx.play("blip")
		"start":
			var tgt2 := _target(0)
			if locked[tgt2] < 0:
				_lock(tgt2)
			elif play_mode == "versus" and not p2_cpu and locked[1] < 0:
				_lock(1)
			elif locked[0] >= 0 and (play_mode != "versus" or p2_cpu or locked[1] >= 0):
				_start()
			else:
				_lock(tgt2)

func _gui_input(ev: InputEvent) -> void:
	var pos := Vector2.ZERO
	var tap := false
	if ev is InputEventScreenTouch and ev.pressed:
		pos = ev.position
		tap = true
	elif ev is InputEventMouseButton and ev.pressed and ev.button_index == MOUSE_BUTTON_LEFT:
		pos = ev.position
		tap = true
	if not tap:
		return
	var tgt := _target(0)
	for i in range(ids.size()):
		var tp := tile_pos(i)
		if Rect2(tp, Vector2(118, 118)).has_point(pos):
			if cursor[tgt] == i and locked[tgt] < 0:
				_lock(tgt)
			elif locked[tgt] < 0:
				cursor[tgt] = i
				sfx.play("blip", -6.0)
			accept_event()
			return
	if play_mode == "versus" and Rect2(W * 0.5 - 280.0, 918.0, 560.0, 44.0).has_point(pos):
		p2_cpu = not p2_cpu
		sfx.play("blip")
		accept_event()

func _unhandled_input(ev: InputEvent) -> void:
	if not (ev is InputEventKey) or not ev.pressed or ev.echo:
		return
	var tgt: int = _target(0)
	# Directions come from InputHub (WASD / arrows / stick / D-pad) so they are not repeated here.
	match ev.keycode:
		KEY_Q:
			_cycle_alt(tgt, -1)
		KEY_E:
			_cycle_alt(tgt, 1)
		KEY_J:
			_lock(tgt)
		KEY_R:
			if p2_cpu and locked[1] < 0:
				cursor[1] = rng.randi() % ids.size()
				alt[1] = rng.randi() % Palettes.COUNT
				sfx.play("blip", -6.0)
		KEY_K, KEY_ESCAPE:
			if locked[1] >= 0:
				locked[1] = -1
			elif locked[0] >= 0:
				locked[0] = -1
			else:
				cancelled.emit()
		KEY_COMMA:
			if play_mode == "versus":
				_cycle_alt(1, -1)
		KEY_PERIOD:
			if play_mode == "versus":
				_cycle_alt(1, 1)
		KEY_KP_1, KEY_SLASH:
			if play_mode == "versus":
				_lock(1)
		KEY_KP_2:
			if play_mode == "versus":
				locked[1] = -1
		KEY_TAB:
			if play_mode == "versus":
				p2_cpu = not p2_cpu
				sfx.play("blip")
		KEY_ENTER, KEY_KP_ENTER:
			_start()
		KEY_F8:
			pass

func _nudge(p: int, dx: int, dy: int) -> void:
	if locked[p] >= 0:
		return
	var n: int = ids.size()
	if n <= 0:
		return
	var cols := 5
	var i: int = int(cursor[p])
	var row := i / cols
	var col := i % cols
	var rows := int(ceili(float(n) / float(cols)))
	if dx != 0:
		var row_len := mini(cols, n - row * cols)
		col = posmod(col + dx, row_len)
		i = row * cols + col
	if dy != 0:
		row = posmod(row + dy, rows)
		var row_len := mini(cols, n - row * cols)
		col = mini(col, row_len - 1)
		i = row * cols + col
	cursor[p] = clampi(i, 0, n - 1)
	sfx.play("blip", -6.0)

func _cycle_alt(p: int, d: int) -> void:
	if locked[p] >= 0:
		return
	alt[p] = (alt[p] + d + Palettes.COUNT) % Palettes.COUNT
	sfx.play("blip", -9.0)

func _lock(p: int) -> void:
	if locked[p] >= 0:
		return
	locked[p] = cursor[p]
	lock_t[p] = 1.0
	sfx.play("confirm", -4.0)
	if play_mode == "arcade" and p == 0:
		_start()
		return
	if play_mode == "online" and p == 0:
		_start()
		return
	if locked[0] >= 0 and locked[1] >= 0:
		_start()

func _start() -> void:
	if launching:
		return
	launching = true
	if locked[0] < 0:
		locked[0] = cursor[0]
		lock_t[0] = 1.0
	if play_mode == "versus" and locked[1] < 0:
		locked[1] = cursor[1]
		lock_t[1] = 1.0
	sfx.play("confirm")
	banner = "HERE WE GO"
	fg.queue_redraw()
	await get_tree().create_timer(0.55).timeout
	var a: int = _idx(0)
	if play_mode == "arcade":
		chosen.emit(String(ids[a]), "", true, [eff_alt(0), 0])
		return
	if play_mode == "online":
		online_picked.emit(String(ids[a]), eff_alt(0))
		launching = false
		return
	var b: int = _idx(1)
	chosen.emit(String(ids[a]), String(ids[b]), p2_cpu, [eff_alt(0), eff_alt(1)])

# ---------------------------------------------------------------------------------------------
func _draw() -> void:
	var fade := clampf(t / 0.45, 0.0, 1.0)
	# base gradient
	var top := Color(0.012, 0.016, 0.04)
	var mid := Color(0.045, 0.05, 0.11)
	var bot := Color(0.01, 0.012, 0.025)
	draw_polygon(PackedVector2Array([Vector2(0, 0), Vector2(W, 0), Vector2(W, H * 0.55), Vector2(0, H * 0.55)]), PackedColorArray([top, top, mid, mid]))
	draw_polygon(PackedVector2Array([Vector2(0, H * 0.55), Vector2(W, H * 0.55), Vector2(W, H), Vector2(0, H)]), PackedColorArray([mid, mid, bot, bot]))
	# player colour wash behind each panel
	for p in range(2):
		if play_mode != "versus" and p == 1:
			continue
		var pc := UiKit.player_color(p)
		var cx := 330.0 if p == 0 else W - 330.0
		for k in range(8):
			draw_circle(Vector2(cx, 560), 520.0 - k * 55.0, UiKit.alpha(pc, 0.018))
	# light shafts
	for i in range(9):
		var x := fmod(float(i) * 260.0 + t * 22.0, W + 500.0) - 250.0
		var pts := PackedVector2Array([Vector2(x, 0), Vector2(x + 90, 0), Vector2(x - 420, H), Vector2(x - 510, H)])
		draw_polygon(pts, PackedColorArray([Color(0.4, 0.5, 1.0, 0.035), Color(0.4, 0.5, 1.0, 0.035), Color(0.4, 0.5, 1.0, 0.0), Color(0.4, 0.5, 1.0, 0.0)]))
	# perspective floor grid
	var hz := 820.0
	for i in range(-14, 15):
		draw_line(Vector2(W * 0.5 + i * 60.0, hz), Vector2(W * 0.5 + i * 330.0, H), Color(0.35, 0.5, 1.0, 0.07), 1.5)
	for j in range(1, 8):
		var yy := hz + (H - hz) * pow(float(j) / 7.0, 1.7)
		draw_line(Vector2(0, yy), Vector2(W, yy), Color(0.35, 0.5, 1.0, 0.06), 1.5)
	# drifting embers
	for i in range(46):
		var sd := float(i) * 12.9898
		var px := fposmod(sin(sd) * 43758.5453, 1.0) * W
		var spd := 14.0 + fposmod(sin(sd * 2.0) * 9371.1, 1.0) * 30.0
		var py := fposmod(H - (t * spd + fposmod(sin(sd * 3.0) * 1234.5, 1.0) * H), H)
		var rr := 1.2 + fposmod(sin(sd * 5.0) * 777.7, 1.0) * 2.4
		var fl := 0.25 + 0.35 * sin(t * 2.0 + sd)
		draw_circle(Vector2(px + sin(t * 0.6 + sd) * 24.0, py), rr, Color(1.0, 0.8, 0.45, fl))
	UiKit.vignette(self, W, H, 0.7)
	# panels (behind sprites)
	for p in range(2):
		if play_mode != "versus" and p == 1:
			continue
		var pc := UiKit.player_color(p)
		var x := 70.0 if p == 0 else W - 70.0 - 520.0
		var r := Rect2(x, 200, 520, 730)
		var plate := UiKit.cut_plate(r, 26.0)
		UiKit.glass(self, plate, Color(0.03, 0.04, 0.085), 0.78, UiKit.alpha(UiKit.GOLD, 0.9), 2.0)
		# floor glow under feet
		var cx := 330.0 if p == 0 else W - 330.0
		for k in range(6):
			draw_set_transform(Vector2(cx, 800), 0.0, Vector2(1.0, 0.16))
			draw_circle(Vector2.ZERO, 230.0 - k * 28.0, UiKit.alpha(pc, 0.07))
		draw_set_transform(Vector2.ZERO, 0.0, Vector2.ONE)
		# top accent
		var acc := PackedVector2Array([Vector2(x + 26, 200), Vector2(x + 494, 200), Vector2(x + 494, 206), Vector2(x + 26, 206)])
		UiKit.fill_h(self, acc, UiKit.alpha(pc, 1.0), UiKit.alpha(pc, 0.0) if p == 0 else UiKit.alpha(pc, 1.0))
	if fade < 1.0:
		draw_rect(Rect2(0, 0, W, H), Color(0, 0, 0, 1.0 - fade))

func paint_fg(c: Control) -> void:
	var F := UiKit.display()
	var B := UiKit.body()
	# title
	UiKit.gold_text(c, F, Vector2(W * 0.5, 126), "SYNDICATE", 104, 1, 0.6)
	UiKit.hline_glow(c, 560, 780, 154, UiKit.GOLD, 2.0)
	UiKit.hline_glow(c, 1140, 1360, 154, UiKit.GOLD, 2.0)
	UiKit.diamond(c, Vector2(W * 0.5, 154), 6.0, UiKit.GOLD_HI, UiKit.GOLD)
	var sub := "S E L E C T   Y O U R   F I G H T E R"
	if play_mode == "arcade":
		sub = "A R C A D E     S E L E C T"
	elif play_mode == "online":
		sub = "O N L I N E     S E L E C T"
	UiKit.text(c, B, Vector2(W * 0.5, 184), sub, 24, UiKit.STEEL, 1, 4)
	# roster tiles overlay
	for i in range(ids.size()):
		var tp := tile_pos(i)
		var hot: bool = cursor[0] == i or (play_mode == "versus" and cursor[1] == i)
		var plate := Rect2(tp.x, tp.y + 118, 118, 24)
		UiKit.glass(c, UiKit.cut_plate(plate, 6.0), Color(0.04, 0.05, 0.1), 0.92, UiKit.alpha(UiKit.GOLD, 0.8 if hot else 0.35), 1.5)
		UiKit.text(c, B, plate.get_center() + Vector2(0, 6), String(defs[i].display).to_upper(), 13, Color(1, 1, 1, 1.0 if hot else 0.6), 1, 3)
		for p in range(2):
			if play_mode != "versus" and p == 1:
				continue
			if cursor[p] != i and locked[p] != i:
				continue
			var pc := UiKit.player_color(p)
			var pulse := 0.65 + 0.35 * sin(t * 8.0 + p * 1.7)
			var grow := 5.0 + p * 5.0
			var rr := Rect2(tp.x - grow, tp.y - grow, 118 + grow * 2.0, 118 + grow * 2.0 + 24.0)
			var pl := UiKit.cut_plate(rr, 12.0)
			if locked[p] == i:
				UiKit.outline(c, pl, UiKit.alpha(pc, 0.3), 12.0)
				UiKit.outline(c, pl, pc, 4.0)
			else:
				UiKit.outline(c, pl, UiKit.alpha(pc, 0.25 * pulse), 12.0)
				UiKit.outline(c, pl, UiKit.mul(pc, 0.8 + 0.5 * pulse), 3.0)
			var chip := Rect2(tp.x + (3.0 if p == 0 else 118.0 - 48.0 - 3.0), tp.y + 4.0, 48.0, 20.0)
			UiKit.glass(c, UiKit.cut_plate(chip, 6.0), UiKit.mul(pc, 0.35), 0.95, pc, 1.5)
			UiKit.text(c, F, chip.get_center() + Vector2(0, 8), "P%d" % (p + 1), 22, Color(1, 1, 1), 1, 3)
	# VS emblem (versus only — 20-tile grid needs the center)
	if play_mode == "versus":
		var vs := 0.9 + 0.1 * sin(t * 3.0)
		c.draw_circle(Vector2(W * 0.5, 800), 48.0, Color(1.0, 0.7, 0.25, 0.05))
		UiKit.text(c, F, Vector2(W * 0.5, 818), "VS", int(56.0 * vs), Color(1, 1, 1), 1, 8, Color(1.0, 0.7, 0.25, 0.9))
	# mode chip
	var chip_txt := "P2   " + ("CPU" if p2_cpu else "HUMAN") + "     [TAB / SELECT]"
	if play_mode == "arcade":
		chip_txt = "ARCADE    lock in and fight the roster"
	elif play_mode == "online":
		chip_txt = "ONLINE    lock YOUR fighter"
	if banner != "":
		chip_txt = banner
	var mr := Rect2(W * 0.5 - 280.0, 918.0, 560.0, 44.0)
	UiKit.glass(c, UiKit.cut_plate(mr, 10.0), Color(0.05, 0.06, 0.11), 0.95, UiKit.GOLD, 2.0)
	UiKit.text(c, B, mr.get_center() + Vector2(0, 8), chip_txt, 20, UiKit.GOLD_HI, 1, 4)
	# panel overlays
	for p in range(2):
		if play_mode != "versus" and p == 1:
			continue
		_paint_panel(c, p)
	# footer
	var foot := "stick / WASD move   X/Y colour   A lock   B undo          START  fight          SELECT / F8  remap pad"
	if play_mode != "versus":
		foot = "WASD move   X/Y colour   A lock   B menu          START fight          SELECT / F8 remap pad"
	elif p2_cpu:
		foot = "stick move   X/Y colour   A lock   B back          START fight          SELECT / F8 remap pad"
		if locked[0] >= 0 and locked[1] < 0:
			var pulse := 0.6 + 0.4 * sin(t * 6.0)
			UiKit.text(c, F, Vector2(W * 0.5, 1004), "CHOOSE YOUR OPPONENT", 34, Color(1.0, 0.85, 0.4, pulse), 1, 6, Color(1.0, 0.6, 0.2, 0.6 * pulse))
		elif locked[0] >= 0 and locked[1] >= 0:
			var pulse2 := 0.7 + 0.3 * sin(t * 8.0)
			UiKit.text(c, F, Vector2(W * 0.5, 1004), "START   TO   FIGHT" if not launching else "HERE WE GO", 36, Color(1.0, 0.9, 0.45, pulse2), 1, 6, Color(1.0, 0.65, 0.2, 0.55 * pulse2))
	UiKit.text(c, B, Vector2(W * 0.5, 1050), foot, 20, Color(1, 1, 1, 0.5), 1, 4)

func _paint_panel(c: Control, p: int) -> void:
	var F := UiKit.display()
	var B := UiKit.body()
	var idx := _idx(p)
	var d: FighterDef = defs[idx]
	var pc := UiKit.player_color(p)
	var x := 70.0 if p == 0 else W - 70.0 - 520.0
	var e := 1.0 - pow(1.0 - float(swap_t[p]), 3.0)
	# header tag
	var tag := "PLAYER %d" % (p + 1)
	if p == 1 and p2_cpu:
		tag += "   CPU"
	UiKit.text(c, B, Vector2(x + 30, 240), tag, 24, pc, 0, 4)
	if locked[p] >= 0:
		var lk := 1.0 + float(lock_t[p]) * 0.35
		UiKit.text(c, F, Vector2(x + 490, 242), "LOCKED", int(28.0 * lk), UiKit.GOLD_HI, 2, 5, Color(1, 0.7, 0.2, 0.7))
	# name band
	var ny := 838.0
	var band := PackedVector2Array([Vector2(x, ny - 62), Vector2(x + 520, ny - 62), Vector2(x + 520, ny + 14), Vector2(x, ny + 14)])
	UiKit.fill_h(c, band, Color(0, 0, 0, 0.0 if p == 1 else 0.7), Color(0, 0, 0, 0.7 if p == 1 else 0.0))
	var nm := d.display.to_upper()
	var nx := x + 28.0 if p == 0 else x + 492.0
	UiKit.slanted(c, F, Vector2(nx + (1.0 - e) * (-40.0 if p == 0 else 40.0), ny), nm, 64, Color(1, 1, 1, e), 0 if p == 0 else 2, 9, UiKit.alpha(pc, 0.6 * e), 0.16 if p == 0 else -0.16)
	var arch := str(d.raw.get("archetype", "")).strip_edges()
	if arch != "" and arch != "<null>" and arch != "null":
		var ax := x + 30.0 if p == 0 else x + 490.0
		UiKit.text(c, B, Vector2(ax, ny + 28), arch.to_upper(), 16, Color(1, 1, 1, 0.45 * e), 0 if p == 0 else 2, 3)
	# stats
	var keys := ["STR", "SPD", "DEF", "TECH"]
	for i in range(4):
		var v := int(d.stats.get(keys[i], 3))
		var bx := x + 30.0 + i * 120.0
		UiKit.text(c, B, Vector2(bx, 884), keys[i], 16, UiKit.STEEL, 0, 3)
		for s in range(5):
			var on := s < v
			var pts := UiKit.para(bx + s * 20.0, 892.0, 18.0, 12.0, 5.0)
			if on:
				UiKit.fill_v(c, pts, UiKit.mul(pc, 1.4), UiKit.mul(pc, 0.6))
			else:
				c.draw_polygon(pts, PackedColorArray([Color(0.14, 0.16, 0.24), Color(0.14, 0.16, 0.24), Color(0.1, 0.12, 0.18), Color(0.1, 0.12, 0.18)]))
	# colour swatches
	var sy := 972.0
	var sx := x + 30.0
	UiKit.text(c, B, Vector2(sx, sy - 26.0), "COLOUR   " + Palettes.alt_name(String(ids[idx]), eff_alt(p)), 20, UiKit.GOLD_HI, 0, 4)
	for a in range(Palettes.COUNT):
		var ctr := Vector2(sx + 20.0 + a * 52.0, sy + 6.0)
		var col := swatch(idx, a)
		var sel := a == eff_alt(p)
		if sel:
			c.draw_circle(ctr, 26.0, UiKit.alpha(pc, 0.22))
		UiKit.diamond(c, ctr, 20.0 if sel else 15.0, col, UiKit.GOLD_HI if sel else Color(0.4, 0.45, 0.58))
	UiKit.text(c, B, Vector2(x + 490, sy + 12.0), "X / Y" if p == 0 else "X / Y", 17, Color(1, 1, 1, 0.4), 2, 3)
