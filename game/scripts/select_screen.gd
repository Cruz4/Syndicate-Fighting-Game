class_name SelectScreen
extends Control
## Premium two-player character select with colour (alt) picking.

const ClassKit := preload("res://scripts/sim/class_kit.gd")
##   Stick / D-pad / WASD / arrows move the 5-column roster
##   X / Y (or Q / E) cycle colour · A lock · B undo · Start fight
##   TAB / Select: You vs CPU, You vs Player, CPU vs CPU
##   CPU slots: bumpers / [ ] set Easy · Norm · Hard · Hardcode · God

signal chosen(id0: String, id1: String, p2_cpu: bool, alts: Array, p1_cpu: bool, cpu_levels: Array)
signal online_picked(fid: String, alt: int)
signal cancelled()

const W := 1920.0
const H := 1080.0

const PANEL_Y := 176.0
const PANEL_W := 540.0
const PANEL_H := 748.0
const PANEL_IN := 56.0
const MODE_Y := 948.0

var ids: Array = []
var defs: Array = []
var themes: Array = []
var cursor := [0, 1]
var locked := [-1, -1]
var alt := [0, 0]
var alt_mem := [{}, {}]
var p2_cpu := true
var p1_cpu := false
var versus_mode := 0
var play_mode := "versus"          # versus | arcade | online
var diff := [1, 1]                 # CpuBrain difficulty index per side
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
var show_t := [0.0, 0.0]

class Fg extends Control:
	var s: SelectScreen
	func _draw() -> void:
		if s != null:
			s.paint_fg(self)

func setup(sound: Sfx, mode: String = "versus") -> void:
	sfx = sound
	var remote := mode == "remote"
	play_mode = "versus" if remote else mode
	p2_cpu = true
	p1_cpu = false
	versus_mode = 0
	if remote:
		p2_cpu = false
		versus_mode = 1
		banner = "REMOTE PLAY    they join THIS PC on Parsec / Steam    they are P2"
	if mode == "training":
		p2_cpu = true
		versus_mode = 0
	if mode == "arcade":
		diff = [2, 2]
	else:
		diff = [1, 1]
	ids = id_list()
	FighterDef.apply_studio_push(ids)
	for id in ids:
		var d := FighterDef.load_by_id(id)
		defs.append(d)
		themes.append(d.theme_color())
	cursor = [0, mini(1, ids.size() - 1)]
	rng.randomize()
	set_anchors_preset(Control.PRESET_FULL_RECT)
	mouse_filter = Control.MOUSE_FILTER_STOP
	process_mode = Node.PROCESS_MODE_ALWAYS
	# roster tiles
	var tw := tile_size()
	for i in range(ids.size()):
		var p := UiKit.Portrait.new()
		p.size = Vector2(tw, tw)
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
		sp.visible = p == 0 or mode == "versus" or mode == "training"
		add_child(sp)
		figs.append(sp)
	fg = Fg.new()
	fg.s = self
	fg.set_anchors_preset(Control.PRESET_FULL_RECT)
	fg.mouse_filter = Control.MOUSE_FILTER_IGNORE
	fg.z_index = 2
	add_child(fg)

func id_list() -> Array:
	FighterDef.load_forge_show()
	var out: Array = []
	for raw in FighterDef.playable_ids(play_mode != "online"):
		var fid := String(raw)
		if RosterLock.is_hidden(fid) or not RosterLock.is_open(fid):
			continue
		out.append(fid)
	return out

func reload_live() -> void:
	var latest: Array = id_list()
	var same := latest.size() == ids.size()
	if same:
		for i in range(latest.size()):
			if String(latest[i]) != String(ids[i]):
				same = false
				break
	ids = latest
	FighterDef.apply_studio_push(ids)
	if not same or tiles.size() != ids.size():
		_rebuild_tiles()
		return
	for i in range(ids.size()):
		defs[i] = FighterDef.load_by_id(String(ids[i]))
		themes[i] = defs[i].theme_color()
		if i < tiles.size():
			var tw := tile_size()
			tiles[i].size = Vector2(tw, tw)
			tiles[i].position = tile_pos(i)
			tiles[i].set_fighter(defs[i], 0)
	last_idx = [-1, -1]
	last_alt = [-1, -1]

func _rebuild_tiles() -> void:
	for tile in tiles:
		if tile != null:
			tile.queue_free()
	tiles.clear()
	defs.clear()
	themes.clear()
	for id in ids:
		var d := FighterDef.load_by_id(id)
		defs.append(d)
		themes.append(d.theme_color())
	var tw := tile_size()
	for i in range(ids.size()):
		var p := UiKit.Portrait.new()
		p.size = Vector2(tw, tw)
		p.position = tile_pos(i)
		p.shape = 1
		p.slant = 12.0
		p.wide = 0.48
		p.frame_col = Color(1, 1, 1, 0.28)
		add_child(p)
		p.set_fighter(defs[i], 0)
		tiles.append(p)
	cursor = [0, mini(1, ids.size() - 1)]
	locked = [-1, -1]
	last_idx = [-1, -1]
	last_alt = [-1, -1]
	if fg != null:
		move_child(fg, -1)

func roster_cols() -> int:
	return 7 if ids.size() > 20 else 5

func tile_size() -> float:
	return 118.0 if ids.size() <= 20 else 96.0

func tile_gap() -> float:
	return 14.0 if ids.size() <= 20 else 10.0

func name_h() -> float:
	return 22.0

func row_pitch() -> float:
	return tile_size() + name_h() + 10.0

func tile_pos(i: int) -> Vector2:
	var cols := roster_cols()
	var tw := tile_size()
	var gap := tile_gap()
	var row := i / cols
	var col := i % cols
	var in_row := mini(cols, ids.size() - row * cols)
	var total := in_row * tw + (in_row - 1) * gap
	var x0 := (W - total) * 0.5
	return Vector2(x0 + col * (tw + gap), 198.0 + row * row_pitch())

func _panel_x(p: int) -> float:
	return PANEL_IN if p == 0 else W - PANEL_IN - PANEL_W

func _panel_rect(p: int) -> Rect2:
	return Rect2(_panel_x(p), PANEL_Y, PANEL_W, PANEL_H)

func _card_rect(p: int) -> Rect2:
	var x := _panel_x(p)
	return Rect2(x + 16.0, PANEL_Y + PANEL_H - 214.0, PANEL_W - 32.0, 198.0)

func tile_hit(i: int) -> Rect2:
	var tp := tile_pos(i)
	var tw := tile_size()
	return Rect2(tp, Vector2(tw, tw + name_h()))

func showcase_clip(d: FighterDef) -> String:
	if d != null and d.has_clip("select"):
		return "select"
	return "idle"

func showcase_cel(d: FighterDef, at: float) -> int:
	var clip := showcase_clip(d)
	if d == null or not d.has_clip(clip):
		return 0
	var n := d.clip_cels(clip)
	if n <= 1:
		return 0
	# Turn one cel before the last so the loop seam does not blink, then reverse
	# without holding the end frame or the first frame twice.
	var use := n - 1 if n > 2 else n
	var ticks: Array = d.clips[clip]["ticks"]
	var seq: Array = []
	for i in range(use):
		var hold := maxi(int(ticks[i]), 1)
		for _k in range(hold):
			seq.append(i)
	if use > 1:
		for i in range(use - 2, 0, -1):
			var hold_back := maxi(int(ticks[i]), 1)
			for _k in range(hold_back):
				seq.append(i)
	if seq.is_empty():
		return 0
	var tick := int(floor(at * 60.0 * d.clip_speed(clip)))
	var idx := int(seq[posmod(tick, seq.size())])
	return d._rev_cel(clip, idx)

func _fit_label(font: Font, text: String, max_w: float, start_size: int, min_size: int) -> Dictionary:
	var t := text
	var sz := start_size
	while sz >= min_size:
		if font.get_string_size(t, HORIZONTAL_ALIGNMENT_LEFT, -1, sz).x <= max_w:
			return {"text": t, "size": sz}
		sz -= 1
	sz = min_size
	var parts := t.split(" ")
	if parts.size() > 1:
		var first := String(parts[0])
		if font.get_string_size(first, HORIZONTAL_ALIGNMENT_LEFT, -1, sz).x <= max_w:
			return {"text": first, "size": sz}
	while t.length() > 1:
		t = t.substr(0, t.length() - 1)
		var cut := t + "…"
		if font.get_string_size(cut, HORIZONTAL_ALIGNMENT_LEFT, -1, sz).x <= max_w:
			return {"text": cut, "size": sz}
	return {"text": t, "size": sz}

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
	if ids.is_empty():
		queue_redraw()
		if fg:
			fg.queue_redraw()
		return
	for p in range(2):
		swap_t[p] = minf(1.0, float(swap_t[p]) + delta * 4.5)
		lock_t[p] = maxf(0.0, float(lock_t[p]) - delta * 2.5)
		var idx := _idx(p)
		var a := eff_alt(p)
		var d: FighterDef = defs[idx]
		var sp: Sprite2D = figs[p]
		var sealed := _sealed(idx)
		if idx != last_idx[p] or a != last_alt[p]:
			if idx != last_idx[p]:
				swap_t[p] = 0.0
				show_t[p] = 0.0
			last_idx[p] = idx
			last_alt[p] = a
			sp.material = Palettes.make_material(a, d.id)
		show_t[p] = float(show_t[p]) + delta
		if sealed:
			sp.texture = d.texture("idle", 0)
			sp.flip_h = false
		else:
			var clip := showcase_clip(d)
			var cel := showcase_cel(d, float(show_t[p]))
			sp.texture = d.texture(clip, cel)
			sp.flip_h = p == 1
		var tex_h := d.idle_top / maxf(d.scale, 0.01)
		var breath := 1.0 + 0.01 * sin(t * 2.4)
		var k := 500.0 / tex_h * breath
		sp.scale = Vector2(k, k)
		sp.visible = p == 0 or play_mode == "versus" or play_mode == "training"
		var e := 1.0 - pow(1.0 - float(swap_t[p]), 3.0)
		var cx := _panel_x(p) + PANEL_W * 0.5
		var slide := (1.0 - e) * (-90.0 if p == 0 else 90.0)
		sp.position = Vector2(cx + slide, _card_rect(p).position.y - 6.0)
		var dimk := 1.0 if locked[p] < 0 else 0.92
		var ink := Color(0.03, 0.03, 0.04, e) if sealed else Color(dimk, dimk, dimk, e)
		(sp.material as ShaderMaterial).set_shader_parameter("tint", ink)
	for i in range(tiles.size()):
		var tile: UiKit.Portrait = tiles[i]
		var hot: bool = cursor[0] == i or cursor[1] == i
		tile.dim = 0.0 if hot else 0.42
		var mat := tile.face.material as ShaderMaterial
		if mat != null:
			var tile_ink := Color(1, 1, 1, 1)
			if i < ids.size() and _sealed(i):
				tile_ink = Color(0.03, 0.03, 0.04, 1)
			mat.set_shader_parameter("tint", tile_ink)
		tile.redraw_all()
	queue_redraw()
	fg.queue_redraw()

func _target(p: int) -> int:
	if play_mode == "arcade" or play_mode == "online":
		return 0
	return 1 if (p2_cpu and locked[0] >= 0 and locked[1] < 0) else p

func handle_menu(act: String, player: int) -> void:
	var tgt := _target(player)
	match act:
		"left":
			if _diff_nudge(tgt, -1):
				pass
			else:
				_nudge(tgt, -1, 0)
		"right":
			if _diff_nudge(tgt, 1):
				pass
			else:
				_nudge(tgt, 1, 0)
		"up":
			if _diff_nudge(tgt, 1):
				pass
			else:
				_nudge(tgt, 0, -1)
		"down":
			if _diff_nudge(tgt, -1):
				pass
			else:
				_nudge(tgt, 0, 1)
		"alt_up":
			_cycle_alt(tgt, 1)
		"alt_down":
			_cycle_alt(tgt, -1)
		"confirm":
			if locked[tgt] >= 0:
				_start()
			else:
				_lock(tgt)
		"back":
			_unlock_or_leave()
		"tab":
			if play_mode == "versus" or play_mode == "training":
				_cycle_versus()
		"diff_down":
			_nudge_diff_for(player, -1)
		"diff_up":
			_nudge_diff_for(player, 1)
		"start":
			_start()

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
		if tile_hit(i).has_point(pos):
			if cursor[tgt] == i and locked[tgt] < 0:
				_lock(tgt)
			elif locked[tgt] < 0:
				cursor[tgt] = i
				_apply_cursor_alt(tgt)
				sfx.play("blip", -6.0)
			accept_event()
			return
	if (play_mode == "versus") and Rect2(W * 0.5 - 280.0, MODE_Y, 560.0, 40.0).has_point(pos):
		_cycle_versus()
		accept_event()
		return
	if play_mode == "arcade" and Rect2(W * 0.5 - 380.0, MODE_Y, 760.0, 40.0).has_point(pos):
		_cycle_diff(1, 1 if pos.x >= W * 0.5 else -1)
		accept_event()
		return
	for p in range(2):
		if not _cpu_side(p):
			continue
		var picked := _diff_at(p, pos)
		if picked == -2:
			_cycle_diff(p, 1 if pos.x >= _diff_hit(p).get_center().x else -1)
			accept_event()
			return
		if picked >= 0:
			diff[_diff_index(p)] = picked
			sfx.play("blip", -8.0)
			accept_event()
			return

func _cycle_versus() -> void:
	versus_mode = (versus_mode + 1) % 3
	p1_cpu = versus_mode == 2
	p2_cpu = versus_mode != 1
	sfx.play("blip")

func _cpu_side(p: int) -> bool:
	if play_mode == "training" or play_mode == "online":
		return false
	if play_mode == "arcade":
		return p == 0
	return p1_cpu if p == 0 else p2_cpu

func _diff_index(p: int) -> int:
	return 1 if play_mode == "arcade" else p

func _nudge_diff_for(player: int, d: int) -> bool:
	var side := -1
	if play_mode == "arcade":
		side = 1
	elif play_mode == "versus":
		if versus_mode == 2:
			side = _target(player)
		elif p2_cpu:
			side = 1
	if side < 0:
		return false
	_cycle_diff(side, d)
	return true

func _diff_hit(p: int) -> Rect2:
	var x := _panel_x(p)
	return Rect2(x + 16.0, PANEL_Y + 46.0, PANEL_W - 32.0, 34.0)

func _diff_slots(p: int) -> Array:
	var hit := _diff_hit(p)
	var n := CpuBrain.DIFF_NAMES.size()
	var gap := 6.0
	var bw := (hit.size.x - gap * float(maxi(n - 1, 1))) / float(maxi(n, 1))
	var slots: Array = []
	for k in range(n):
		slots.append(Rect2(hit.position.x + float(k) * (bw + gap), hit.position.y + 3.0, bw, 28.0))
	return slots

func _diff_at(p: int, pos: Vector2) -> int:
	if not _diff_hit(p).has_point(pos):
		return -1
	var slots := _diff_slots(p)
	for k in range(slots.size()):
		if (slots[k] as Rect2).has_point(pos):
			return k
	return -2

func _cycle_diff(p: int, d: int) -> void:
	var side := _diff_index(p)
	diff[side] = posmod(int(diff[side]) + d, CpuBrain.DIFF_NAMES.size())
	sfx.play("blip", -8.0)

func _diff_nudge(p: int, d: int) -> bool:
	if play_mode == "arcade" and locked[0] >= 0:
		_cycle_diff(1, d)
		return true
	if _cpu_side(p) and (locked[p] >= 0 or p1_cpu or p2_cpu):
		# After lock, stick sets CPU difficulty. Before lock, only if that side is already CPU.
		if locked[p] >= 0:
			_cycle_diff(p, d)
			return true
	return false


func _versus_chip() -> String:
	var key := BindLabels.select_name(0)
	match versus_mode:
		1:
			return "YOU  vs  PLAYER     [%s]" % key
		2:
			return "CPU vs CPU    %s / %s     %s     [%s]" % [CpuBrain.name_for(int(diff[0])), CpuBrain.name_for(int(diff[1])), BindLabels.diff_names(0), key]
		_:
			return "YOU  vs  CPU    %s     %s  difficulty     [%s]" % [CpuBrain.name_for(int(diff[1])), BindLabels.diff_names(0), key]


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
				if not ids.is_empty():
					alt_mem[1][String(ids[clampi(int(cursor[1]), 0, ids.size() - 1)])] = int(alt[1])
				sfx.play("blip", -6.0)
		KEY_K, KEY_ESCAPE:
			_unlock_or_leave()
		KEY_COMMA:
			if play_mode == "versus" or play_mode == "training":
				_cycle_alt(1, -1)
		KEY_PERIOD:
			if play_mode == "versus" or play_mode == "training":
				_cycle_alt(1, 1)
		KEY_KP_1, KEY_SLASH:
			if play_mode == "versus" or play_mode == "training":
				_lock(1)
		KEY_KP_2:
			if play_mode == "versus" or play_mode == "training":
				locked[1] = -1
		KEY_TAB:
			if play_mode == "versus" or play_mode == "training":
				_cycle_versus()
		KEY_BRACKETLEFT, KEY_MINUS:
			_nudge_diff_for(0, -1)
		KEY_BRACKETRIGHT, KEY_EQUAL:
			_nudge_diff_for(0, 1)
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
	var cols := roster_cols()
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
	_apply_cursor_alt(p)
	banner = ""
	sfx.play("blip", -6.0)

func _apply_cursor_alt(p: int) -> void:
	if ids.is_empty():
		return
	var fid := String(ids[clampi(int(cursor[p]), 0, ids.size() - 1)])
	alt[p] = int(alt_mem[p].get(fid, 0))

func _cycle_alt(p: int, d: int) -> void:
	if locked[p] >= 0:
		return
	if _sealed(cursor[p]):
		return
	alt[p] = (alt[p] + d + Palettes.COUNT) % Palettes.COUNT
	alt_mem[p][String(ids[int(cursor[p])])] = int(alt[p])
	sfx.play("blip", -9.0)

func _unlock_or_leave() -> void:
	launching = false
	banner = ""
	if locked[1] >= 0:
		locked[1] = -1
	elif locked[0] >= 0:
		locked[0] = -1
	else:
		cancelled.emit()

func _listed_open(fid: String) -> bool:
	if RosterLock.is_open(fid):
		return true
	FighterDef.load_forge_show()
	return FighterDef.show_forged and FighterDef.forge_is_playable(fid)


func _sealed(i: int) -> bool:
	return i < 0 or i >= ids.size() or not _listed_open(String(ids[i]))

func _lock(p: int) -> void:
	if locked[p] >= 0:
		return
	if _sealed(cursor[p]):
		banner = "SEALED"
		sfx.play("blip", -2.0)
		return
	locked[p] = cursor[p]
	lock_t[p] = 1.0
	banner = ""
	sfx.play("confirm", -4.0)
	if play_mode == "arcade" and p == 0:
		return
	if play_mode == "online" and p == 0:
		_start()
		return
	if (play_mode == "versus") and (p1_cpu or p2_cpu):
		return
	if locked[0] >= 0 and locked[1] >= 0:
		_start()

func _start() -> void:
	var tree := get_tree()
	if tree != null:
		tree.paused = false
	Engine.time_scale = 1.0
	if play_mode == "arcade" and locked[0] < 0:
		_lock(0)
		return
	if locked[0] < 0:
		if _sealed(cursor[0]):
			banner = "SEALED"
			sfx.play("blip", -2.0)
			return
		locked[0] = cursor[0]
		lock_t[0] = 1.0
	if (play_mode == "versus" or play_mode == "training") and locked[1] < 0:
		if _sealed(cursor[1]):
			banner = "SEALED"
			sfx.play("blip", -2.0)
			return
		locked[1] = cursor[1]
		lock_t[1] = 1.0
	if launching or ids.is_empty() or not is_inside_tree():
		return
	launching = true
	sfx.play("confirm")
	banner = "HERE WE GO"
	if fg:
		fg.queue_redraw()
	var a: int = clampi(_idx(0), 0, ids.size() - 1)
	if play_mode == "arcade":
		chosen.emit(String(ids[a]), "", true, [eff_alt(0), 0], false, _cpu_levels())
		return
	if play_mode == "online":
		online_picked.emit(String(ids[a]), eff_alt(0))
		launching = false
		return
	var b: int = clampi(_idx(1), 0, ids.size() - 1)
	chosen.emit(String(ids[a]), String(ids[b]), p2_cpu, [eff_alt(0), eff_alt(1)], p1_cpu, _cpu_levels())

func _cpu_levels() -> Array:
	return [CpuBrain.level_for(int(diff[0])), CpuBrain.level_for(int(diff[1]))]

# ---------------------------------------------------------------------------------------------
func _draw() -> void:
	var fade := clampf(t / 0.45, 0.0, 1.0)
	# base gradient
	var top := Color(0.05, 0.012, 0.03)
	var mid := Color(0.03, 0.03, 0.05)
	var bot := Color(0.012, 0.02, 0.03)
	draw_polygon(PackedVector2Array([Vector2(0, 0), Vector2(W, 0), Vector2(W, H * 0.55), Vector2(0, H * 0.55)]), PackedColorArray([top, top, mid, mid]))
	draw_polygon(PackedVector2Array([Vector2(0, H * 0.55), Vector2(W, H * 0.55), Vector2(W, H), Vector2(0, H)]), PackedColorArray([mid, mid, bot, bot]))
	# player colour wash behind each panel
	for p in range(2):
		if play_mode != "versus" and play_mode != "training" and p == 1:
			continue
		var pc := UiKit.player_color(p)
		var cx := _panel_x(p) + PANEL_W * 0.5
		for k in range(8):
			draw_circle(Vector2(cx, 520), 460.0 - k * 48.0, UiKit.alpha(pc, 0.018))
	# light shafts
	for i in range(9):
		var travel := UiKit.pingpong(t * 0.35 + float(i) * 0.41, 1.0)
		var x := -250.0 + travel * (W + 520.0)
		var shaft := UiKit.HOT if i % 2 == 0 else UiKit.CYAN
		var pts := PackedVector2Array([Vector2(x, 0), Vector2(x + 90, 0), Vector2(x - 420, H), Vector2(x - 510, H)])
		draw_polygon(pts, PackedColorArray([Color(shaft.r, shaft.g, shaft.b, 0.045), Color(shaft.r, shaft.g, shaft.b, 0.045), Color(shaft.r, shaft.g, shaft.b, 0.0), Color(shaft.r, shaft.g, shaft.b, 0.0)]))
	# perspective floor grid
	var hz := 820.0
	for i in range(-14, 15):
		draw_line(Vector2(W * 0.5 + i * 60.0, hz), Vector2(W * 0.5 + i * 330.0, H), Color(UiKit.CYAN.r, UiKit.CYAN.g, UiKit.CYAN.b, 0.07), 1.5)
	for j in range(1, 8):
		var yy := hz + (H - hz) * pow(float(j) / 7.0, 1.7)
		draw_line(Vector2(0, yy), Vector2(W, yy), Color(UiKit.HOT.r, UiKit.HOT.g, UiKit.HOT.b, 0.05), 1.5)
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
		if play_mode != "versus" and play_mode != "training" and p == 1:
			continue
		var pc := UiKit.player_color(p)
		var r := _panel_rect(p)
		var x := r.position.x
		var plate := UiKit.cut_plate(r, 26.0)
		UiKit.glass(self, plate, Color(0.03, 0.04, 0.085), 0.78, UiKit.alpha(UiKit.GOLD, 0.9), 2.0)
		var cx := x + PANEL_W * 0.5
		var feet := _card_rect(p).position.y - 4.0
		for k in range(6):
			draw_set_transform(Vector2(cx, feet), 0.0, Vector2(1.0, 0.16))
			draw_circle(Vector2.ZERO, 210.0 - k * 26.0, UiKit.alpha(pc, 0.07))
		draw_set_transform(Vector2.ZERO, 0.0, Vector2.ONE)
		var acc := PackedVector2Array([Vector2(x + 26, r.position.y), Vector2(x + r.size.x - 26, r.position.y), Vector2(x + r.size.x - 26, r.position.y + 6), Vector2(x + 26, r.position.y + 6)])
		UiKit.fill_h(self, acc, UiKit.alpha(pc, 1.0), UiKit.alpha(pc, 0.0) if p == 0 else UiKit.alpha(pc, 1.0))
	if fade < 1.0:
		draw_rect(Rect2(0, 0, W, H), Color(0, 0, 0, 1.0 - fade))

func paint_fg(c: Control) -> void:
	var F := UiKit.display()
	var B := UiKit.body()
	# title
	UiKit.gold_text(c, F, Vector2(W * 0.5, 118), StartMenu.TITLE, 48, 1, 0.6)
	UiKit.hline_glow(c, 560, 780, 154, UiKit.GOLD, 2.0)
	UiKit.hline_glow(c, 1140, 1360, 154, UiKit.GOLD, 2.0)
	UiKit.diamond(c, Vector2(W * 0.5, 154), 6.0, UiKit.GOLD_HI, UiKit.GOLD)
	if play_mode == "training":
		UiKit.text(c, B, Vector2(W * 0.5, 184), "T R A I N I N G", 26, UiKit.GOLD_HI, 1, 4)
	elif play_mode == "arcade":
		UiKit.text(c, B, Vector2(W * 0.5, 184), "A R C A D E", 26, UiKit.STEEL, 1, 4)
	elif play_mode == "online":
		UiKit.text(c, B, Vector2(W * 0.5, 184), "O N L I N E", 26, UiKit.STEEL, 1, 4)
	if ids.is_empty():
		UiKit.text(c, B, Vector2(W * 0.5, 540), "NO FIGHTERS ON THE ROSTER", 28, Color(1, 1, 1, 0.7), 1, 4)
		UiKit.text(c, B, Vector2(W * 0.5, 580), "Type UNLOCK on the title to show one.", 20, Color(1, 1, 1, 0.45), 1, 3)
		return
	# roster tiles overlay
	var tw := tile_size()
	var nh := name_h()
	for i in range(ids.size()):
		var tp := tile_pos(i)
		var hot: bool = cursor[0] == i or ((play_mode == "versus" or play_mode == "training") and cursor[1] == i)
		var plate := Rect2(tp.x, tp.y + tw + 2.0, tw, nh)
		UiKit.glass(c, UiKit.cut_plate(plate, 6.0), Color(0.04, 0.05, 0.1), 0.92, UiKit.alpha(UiKit.GOLD, 0.8 if hot else 0.35), 1.5)
		if _listed_open(String(ids[i])):
			var fitted := _fit_label(B, String(defs[i].display).to_upper(), tw - 10.0, 13, 8)
			UiKit.text(c, B, plate.get_center() + Vector2(0, 5), String(fitted["text"]), int(fitted["size"]), Color(1, 1, 1, 1.0 if hot else 0.6), 1, 3)
		for p in range(2):
			if play_mode != "versus" and play_mode != "training" and p == 1:
				continue
			if cursor[p] != i and locked[p] != i:
				continue
			var pc := UiKit.player_color(p)
			var pulse := 0.65 + 0.35 * sin(t * 8.0 + p * 1.7)
			var grow := 5.0 + p * 5.0
			var rr := Rect2(tp.x - grow, tp.y - grow, tw + grow * 2.0, tw + nh + 2.0 + grow * 2.0)
			var pl := UiKit.cut_plate(rr, 12.0)
			if locked[p] == i:
				UiKit.outline(c, pl, UiKit.alpha(pc, 0.3), 12.0)
				UiKit.outline(c, pl, pc, 4.0)
			else:
				UiKit.outline(c, pl, UiKit.alpha(pc, 0.25 * pulse), 12.0)
				UiKit.outline(c, pl, UiKit.mul(pc, 0.8 + 0.5 * pulse), 3.0)
			var chip_w := 44.0
			var chip := Rect2(tp.x + (3.0 if p == 0 else tw - chip_w - 3.0), tp.y + 4.0, chip_w, 20.0)
			UiKit.glass(c, UiKit.cut_plate(chip, 6.0), UiKit.mul(pc, 0.35), 0.95, pc, 1.5)
			UiKit.text(c, F, chip.get_center() + Vector2(0, 8), "P%d" % (p + 1), 22, Color(1, 1, 1), 1, 3)
	# VS emblem (versus only — 20-tile grid needs the center)
	if play_mode == "versus" or play_mode == "training":
		var vs := 0.9 + 0.1 * sin(t * 3.0)
		c.draw_circle(Vector2(W * 0.5, 800), 48.0, Color(1.0, 0.7, 0.25, 0.05))
		UiKit.text(c, F, Vector2(W * 0.5, 818), "VS", int(56.0 * vs), Color(1, 1, 1), 1, 8, Color(1.0, 0.7, 0.25, 0.9))
	# mode chip
	var chip_txt := _versus_chip()
	if play_mode == "arcade":
		var arcade_lv := CpuBrain.name_for(int(diff[1]))
		chip_txt = "ARCADE    %s     %s  difficulty" % [arcade_lv, BindLabels.diff_names(0)]
	elif play_mode == "training":
		chip_txt = "TRAINING    P1 you   P2 dummy   F2 cycles GHOST"
	elif play_mode == "online":
		chip_txt = "ONLINE    lock YOUR fighter"
	if banner != "":
		chip_txt = banner
	var mr := Rect2(W * 0.5 - 380.0, MODE_Y, 760.0, 40.0)
	UiKit.glass(c, UiKit.cut_plate(mr, 10.0), Color(0.05, 0.06, 0.11), 0.95, UiKit.GOLD, 2.0)
	UiKit.text(c, B, mr.get_center() + Vector2(0, 8), chip_txt, 20, UiKit.GOLD_HI, 1, 4)
	# panel overlays
	for p in range(2):
		if play_mode != "versus" and play_mode != "training" and p == 1:
			continue
		_paint_panel(c, p)
	# footer
	var alts := BindLabels.alt_names(0)
	var lock := BindLabels.confirm_name(0)
	var undo := BindLabels.back_name(0)
	var start := BindLabels.start_name(0)
	var sel := BindLabels.select_name(0)
	var bumps := BindLabels.diff_names(0)
	var foot := "stick / WASD move   %s colour   %s lock in   %s undo          %s  fight          %s / F8  remap pad" % [
		alts, lock, undo, start, sel]
	if play_mode == "arcade":
		foot = "%s lock   %s CPU difficulty   %s colour   %s menu          %s fight" % [lock, bumps, alts, undo, start]
	elif play_mode != "versus":
		foot = "%s lock in (or Enter)   %s colour   %s menu          %s fight          %s / F8 remap pad" % [
			lock, alts, undo, start, sel]
	elif p2_cpu or p1_cpu:
		foot = "stick move   %s CPU difficulty   %s colour   %s lock   %s back          %s fight" % [
			bumps, alts, lock, undo, start]
		if locked[0] >= 0 and locked[1] < 0:
			var pulse := 0.6 + 0.4 * sin(t * 6.0)
			UiKit.text(c, F, Vector2(W * 0.5, 1004), "CHOOSE YOUR OPPONENT", 34, Color(1.0, 0.85, 0.4, pulse), 1, 6, Color(1.0, 0.6, 0.2, 0.6 * pulse))
		elif locked[0] >= 0 and locked[1] >= 0:
			var pulse2 := 0.7 + 0.3 * sin(t * 8.0)
			var go := "START   TO   FIGHT" if not launching else "HERE WE GO"
			if p1_cpu or p2_cpu:
				go = "%s  CPU  %s     %s" % [BindLabels.diff_names(0), CpuBrain.name_for(int(diff[1])), go]
			UiKit.text(c, F, Vector2(W * 0.5, 1004), go, 32, Color(1.0, 0.9, 0.45, pulse2), 1, 6, Color(1.0, 0.65, 0.2, 0.55 * pulse2))
	if play_mode == "arcade" and locked[0] >= 0 and not launching:
		var ap := 0.7 + 0.3 * sin(t * 7.0)
		UiKit.text(c, F, Vector2(W * 0.5, 1004), "%s  %s     START" % [BindLabels.diff_names(0), CpuBrain.name_for(int(diff[1]))], 32, Color(1.0, 0.9, 0.45, ap), 1, 6, Color(1.0, 0.65, 0.2, 0.5 * ap))
	UiKit.text(c, B, Vector2(W * 0.5, 1044), foot, 18, Color(1, 1, 1, 0.5), 1, 4)
	UiKit.text(c, B, Vector2(W * 0.5, 1070), StartMenu.CREDIT, 16, Color(1, 1, 1, 0.32), 1, 3)

func _paint_panel(c: Control, p: int) -> void:
	var F := UiKit.display()
	var B := UiKit.body()
	var idx := _idx(p)
	var d: FighterDef = defs[idx]
	var pc := UiKit.player_color(p)
	var panel := _panel_rect(p)
	var x := panel.position.x
	var e := 1.0 - pow(1.0 - float(swap_t[p]), 3.0)
	var tag := "PLAYER %d" % (p + 1)
	if p == 1 and p2_cpu:
		tag += "    CPU"
	if p == 0 and p1_cpu:
		tag += "    CPU"
	UiKit.text(c, B, Vector2(x + 22, panel.position.y + 36), tag, 22, pc, 0, 4)
	if _cpu_side(p):
		_paint_diff(c, p, pc)
	var sealed := _sealed(idx)
	if locked[p] >= 0:
		var lk := 1.0 + float(lock_t[p]) * 0.35
		UiKit.text(c, F, Vector2(x + panel.size.x - 24, panel.position.y + 36), "LOCKED", int(24.0 * lk), UiKit.GOLD_HI, 2, 4, Color(1, 0.7, 0.2, 0.7))
	var card := _card_rect(p)
	UiKit.glass(c, UiKit.cut_plate(card, 14.0), Color(0.025, 0.03, 0.06), 0.92, UiKit.alpha(pc, 0.55 * e), 1.6)
	if sealed:
		UiKit.text(c, F, card.get_center() + Vector2(0, 8), "SEALED", 36, Color(1, 1, 1, 0.45 * e), 1, 5)
		return
	var left := card.position.x + 16.0
	var inner := card.size.x - 32.0
	var nm := d.display.to_upper()
	var fitted := _fit_label(F, nm, inner, 36, 20)
	UiKit.slanted(c, F, Vector2(left, card.position.y + 42), String(fitted["text"]), int(fitted["size"]), Color(1, 1, 1, e), 0, 5, UiKit.alpha(pc, 0.55 * e), 0.08)
	var cls := FighterDef.class_of_def(d)
	var kit := ClassKit.of(cls)
	var blurb := String(kit.get("blurb", "")).strip_edges()
	var chip := cls.to_upper() if cls != "" else str(d.raw.get("archetype", "")).strip_edges().to_upper()
	if chip == "<NULL>" or chip == "NULL":
		chip = ""
	var text_x := left
	if chip != "":
		var cw := B.get_string_size(chip, HORIZONTAL_ALIGNMENT_LEFT, -1, 15).x + 22.0
		var chip_r := Rect2(left, card.position.y + 48, cw, 24.0)
		UiKit.glass(c, UiKit.cut_plate(chip_r, 6.0), UiKit.mul(pc, 0.28), 0.95, pc, 1.3)
		UiKit.text(c, B, chip_r.get_center() + Vector2(0, 6), chip, 15, Color(1, 1, 1, e), 1, 2)
		text_x = chip_r.end.x + 12.0
	if blurb != "":
		var room := card.end.x - 16.0 - text_x
		var line := _fit_label(B, blurb, room, 15, 11)
		UiKit.text(c, B, Vector2(text_x, card.position.y + 66), String(line["text"]), int(line["size"]), Color(1, 1, 1, 0.78 * e), 0, 2)
	var rules: Array = ClassKit.traits(cls)
	if not rules.is_empty():
		var n := mini(rules.size(), 3)
		var gap := 8.0
		var tw := (inner - gap * float(n - 1)) / float(n)
		for i in range(n):
			var row: Dictionary = rules[i]
			_paint_trait(c, B, Rect2(left + float(i) * (tw + gap), card.position.y + 82, tw, 28.0), row, e)
	var keys := ["STR", "SPD", "DEF", "TECH"]
	var col_w := inner / 4.0
	var stat_y := card.position.y + 128.0
	for i in range(4):
		var bx := left + float(i) * col_w
		var v := int(d.stats.get(keys[i], 3))
		UiKit.text(c, B, Vector2(bx, stat_y + 12.0), keys[i], 13, UiKit.STEEL, 0, 2)
		for s in range(5):
			var on := s < v
			var pts := UiKit.para(bx + 40.0 + s * 14.0, stat_y + 2.0, 12.0, 9.0, 3.0)
			if on:
				UiKit.fill_v(c, pts, UiKit.mul(pc, 1.35), UiKit.mul(pc, 0.55))
			else:
				c.draw_polygon(pts, PackedColorArray([Color(0.14, 0.16, 0.24), Color(0.14, 0.16, 0.24), Color(0.1, 0.12, 0.18), Color(0.1, 0.12, 0.18)]))
	var sy := card.position.y + 162.0
	UiKit.text(c, B, Vector2(left, sy), "COLOUR", 13, UiKit.GOLD_HI, 0, 2)
	var cname := Palettes.alt_name(String(ids[idx]), eff_alt(p))
	UiKit.text(c, B, Vector2(left + 78, sy), cname, 13, Color(1, 1, 1, 0.9 * e), 0, 2)
	for a in range(Palettes.COUNT):
		var ctr := Vector2(left + 250.0 + a * 36.0, sy - 4.0)
		var col2 := swatch(idx, a)
		var sel := a == eff_alt(p)
		if sel:
			c.draw_circle(ctr, 14.0, UiKit.alpha(pc, 0.22))
		UiKit.diamond(c, ctr, 11.0 if sel else 8.0, col2, UiKit.GOLD_HI if sel else Color(0.4, 0.45, 0.58))
	var hint := _fit_label(B, BindLabels.alt_names(0), 90.0, 12, 10)
	UiKit.text(c, B, Vector2(card.end.x - 14.0, sy), String(hint["text"]), int(hint["size"]), Color(1, 1, 1, 0.4), 2, 2)

func _paint_trait(c: Control, B: Font, r: Rect2, row: Dictionary, fade: float) -> void:
	var up := bool(row.get("up", true))
	var edge := UiKit.GOLD if up else UiKit.HOT
	UiKit.glass(c, UiKit.cut_plate(r, 6.0), Color(0.05, 0.06, 0.1), 0.92, UiKit.alpha(edge, 0.75 * fade), 1.2)
	var detail := String(row.get("detail", ""))
	if detail == "CHEAPER":
		detail = "CHEAP"
	elif detail == "DEARER":
		detail = "COSTLY"
	var line := _fit_label(B, "%s  %s" % [String(row.get("label", "")), detail], r.size.x - 12.0, 13, 10)
	UiKit.text(c, B, r.get_center() + Vector2(0, 5), String(line["text"]), int(line["size"]), Color(1, 1, 1, fade), 1, 2)

func _paint_diff(c: Control, p: int, pc: Color) -> void:
	var B := UiKit.body()
	var i: int = int(diff[_diff_index(p)])
	var slots := _diff_slots(p)
	for k in range(slots.size()):
		var r: Rect2 = slots[k]
		var on := k == i
		UiKit.glass(c, UiKit.cut_plate(r, 6.0), UiKit.mul(pc, 0.35 if on else 0.12), 0.94, pc if on else Color(0.4, 0.45, 0.58), 1.4)
		var label := CpuBrain.name_for(k)
		var sz := 13 if label.length() <= 6 else 11
		var ink := Color(1, 0.86, 0.4) if on else Color(1, 1, 1, 0.55)
		UiKit.text(c, B, r.get_center() + Vector2(0, 6), label, sz, ink, 1, 2)
