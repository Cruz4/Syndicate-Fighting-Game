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
## "?" RANDOM slot: it sits after the last fighter (index == ids.size()). While a cursor rests on it the
## big figure shuffles through silhouettes; locking it in rolls a real, open fighter.
var _roll := [0, 0]
var _roll_t := [0.0, 0.0]
## Versus seats. A "slot" is a person (P1 = slot 0, P2 = slot 1); a "side" is a half of the
## screen and the fighter that stands there. Each person drives only the side they took.
const KEYS := -2                       # keyboard / mouse / touch seat (== InputHub.SRC_KEYS)
const NOBODY := -9                     # empty seat
## Survives select -> stage -> fight -> "character select" so both players stay joined.
## main.gd clears it when the title menu opens, so a fresh Versus starts with P1 only.
static var seat_memory: Array = []
var _seat := [NOBODY, NOBODY]          # slot -> joy device id, KEYS, or NOBODY
var _seat_side := [-1, -1]             # slot -> side taken (0 left, 1 right, -1 still in the middle)
var _pad_was := {}                     # "dev:key" -> held last frame (raw edge detect)
var _seat_note := ["", ""]             # short flash under a player's controller
var _note_t := [0.0, 0.0]
var _icon_at := [Vector2.ZERO, Vector2.ZERO]
var _icon_k := [1.0, 1.0]
var _icon_set := [false, false]
var _pad_tex := {}
var _sides_ready := false
var _remote := false
var _leaving := false

class Fg extends Control:
	var s: SelectScreen
	func _draw() -> void:
		if s != null:
			s.paint_fg(self)

func setup(sound: Sfx, mode: String = "versus") -> void:
	sfx = sound
	var remote := mode == "remote"
	_remote = remote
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
	return 7 if _slot_count() > 20 else 5

func tile_size() -> float:
	return 118.0 if _slot_count() <= 20 else 96.0

func tile_gap() -> float:
	return 14.0 if _slot_count() <= 20 else 10.0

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
	var in_row := mini(cols, _slot_count() - row * cols)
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
	if locked[p] >= 0:
		return locked[p]
	if _on_random(p):
		return clampi(int(_roll[p]), 0, ids.size() - 1)
	return cursor[p]

func _rand_slot() -> int:
	return ids.size()

func _slot_count() -> int:
	return ids.size() + 1 if not ids.is_empty() else 0

func _on_random(p: int) -> bool:
	return not ids.is_empty() and locked[p] < 0 and int(cursor[p]) == ids.size()

## Indices a random roll may land on: listed, open (not sealed / locked / unreleased) fighters only.
func _open_indices() -> Array:
	var out: Array = []
	for i in range(ids.size()):
		if not _sealed(i):
			out.append(i)
	return out

## Swap the RANDOM cursor for a real fighter. Returns false when nobody is open to pick.
func _resolve_random(p: int) -> bool:
	var pool := _open_indices()
	if pool.is_empty():
		banner = "NO OPEN FIGHTERS"
		sfx.play("blip", -2.0)
		return false
	var pick := int(pool[rng.randi() % pool.size()])
	cursor[p] = pick
	alt[p] = rng.randi() % Palettes.COUNT
	return true

func _random_note(p: int) -> String:
	var i := _idx(p)
	if i < 0 or i >= defs.size():
		return ""
	return "%s RANDOM   ·   %s" % [_chip_tag(p), String(defs[i].display).to_upper()]

func swatch(i: int, a: int) -> Color:
	return Palettes.swatch(String(ids[i]), themes[i], a)

# ---------------------------------------------------------------------------------------------
func _process(delta: float) -> void:
	t += delta
	_poll_join(delta)
	if ids.is_empty():
		queue_redraw()
		if fg:
			fg.queue_redraw()
		return
	for p in range(2):
		swap_t[p] = minf(1.0, float(swap_t[p]) + delta * 4.5)
		lock_t[p] = maxf(0.0, float(lock_t[p]) - delta * 2.5)
		var rnd := _on_random(p)
		if rnd:
			_roll_t[p] = float(_roll_t[p]) - delta
			if float(_roll_t[p]) <= 0.0:
				_roll_t[p] = 0.14
				var pool := _open_indices()
				if not pool.is_empty():
					var nxt := int(pool[rng.randi() % pool.size()])
					if nxt == int(_roll[p]) and pool.size() > 1:
						nxt = int(pool[(pool.find(nxt) + 1) % pool.size()])
					_roll[p] = nxt
		var idx := _idx(p)
		var a := eff_alt(p)
		var d: FighterDef = defs[idx]
		var sp: Sprite2D = figs[p]
		var sealed := _sealed(idx) or rnd
		if idx != last_idx[p] or a != last_alt[p]:
			if idx != last_idx[p] and not (rnd and last_idx[p] >= 0 and float(swap_t[p]) >= 1.0):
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
	# Two remotes each keep the side they locked. A stick never jumps to the other character.
	if Input.get_connected_joypads().size() >= 2:
		return p
	return 1 if (p2_cpu and locked[0] >= 0 and locked[1] < 0) else p

func handle_menu(act: String, player: int) -> void:
	if player < 0:
		return
	var tgt := _target(player)
	if _join_flow():
		# Route by the remote that pressed it, not by seat number, so nobody steers the other side.
		var slot := _slot_of_src(_src(), player)
		if slot < 0:
			return
		var side := int(_seat_side[slot])
		if side < 0:
			_middle_action(slot, act)
			return
		tgt = side if _two_joined() else _solo_target(side)
		if act == "back":
			_back_slot(slot)
			return
		if act == "diff_down" or act == "diff_up":
			_nudge_diff_for(tgt, -1 if act == "diff_down" else 1)
			return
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
				if p1_cpu or p2_cpu or (locked[0] >= 0 and locked[1] >= 0):
					_start()
			else:
				_lock(tgt)
		"back":
			_back_for(player)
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
		pos = Pointer.pos(self, ev)
		tap = true
	elif ev is InputEventMouseButton and ev.pressed and ev.button_index == MOUSE_BUTTON_LEFT:
		pos = ev.position
		tap = true
	if not tap:
		return
	var tgt := _key_side()
	for i in range(_slot_count()):
		if tgt < 0:
			break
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
	if _join_flow():
		if _two_joined():
			banner = "2 PLAYERS IN   ·   P2 BACKS OUT FROM THE MIDDLE TO PLAY THE CPU"
			sfx.play("blip", -2.0)
			return
		# Alone: you vs CPU <-> CPU vs CPU. "vs PLAYER" comes from P2 pressing Start.
		var order := [1, 0, 2] if _remote else [0, 2]
		var at := order.find(versus_mode)
		versus_mode = int(order[(at + 1) % order.size()])
	else:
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
	var tgt: int = _key_side()
	# Two people in: P2's keyboard shortcuts must not reach a side a remote owns.
	var p2_keys := (play_mode == "versus" or play_mode == "training") and not (_join_flow() and _two_joined())
	# Directions, Enter and Esc come from InputHub (WASD / arrows / stick / D-pad) so they are not repeated here.
	match ev.keycode:
		KEY_Q:
			if tgt >= 0:
				_cycle_alt(tgt, -1)
		KEY_E:
			if tgt >= 0:
				_cycle_alt(tgt, 1)
		KEY_J:
			if tgt >= 0:
				_lock(tgt)
		KEY_R:
			if p2_cpu and locked[1] < 0:
				cursor[1] = rng.randi() % ids.size()
				alt[1] = rng.randi() % Palettes.COUNT
				if not ids.is_empty():
					alt_mem[1][String(ids[clampi(int(cursor[1]), 0, ids.size() - 1)])] = int(alt[1])
				sfx.play("blip", -6.0)
		KEY_K:
			if _join_flow():
				var kslot := _slot_of_src(KEYS, 0)
				if kslot >= 0:
					_back_slot(kslot)
			else:
				_back_for(0)
		KEY_COMMA:
			if p2_keys:
				_cycle_alt(1, -1)
		KEY_PERIOD:
			if p2_keys:
				_cycle_alt(1, 1)
		KEY_KP_1, KEY_SLASH:
			if p2_keys:
				_lock(1)
		KEY_KP_2:
			if p2_keys:
				locked[1] = -1
		KEY_TAB:
			if play_mode == "versus" or play_mode == "training":
				_cycle_versus()
		KEY_BRACKETLEFT, KEY_MINUS:
			_nudge_diff_for(0, -1)
		KEY_BRACKETRIGHT, KEY_EQUAL:
			_nudge_diff_for(0, 1)
		KEY_F8:
			pass

func _nudge(p: int, dx: int, dy: int) -> void:
	if locked[p] >= 0:
		return
	var n: int = _slot_count()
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
	if ids.is_empty() or int(cursor[p]) >= ids.size():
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

func _back_for(player: int) -> void:
	launching = false
	banner = ""
	if player < 0 or player > 1:
		player = 0
	if locked[player] >= 0:
		locked[player] = -1
		sfx.play("blip", -8.0)
		return
	if player == 0 and locked[1] < 0:
		_leaving = true
		cancelled.emit()

func _unlock_or_leave() -> void:
	if _join_flow():
		_back_slot(0)
	else:
		_back_for(0)

func _hub() -> InputHub:
	var n: Node = self
	while n != null:
		if n.get("hub") != null:
			return n.hub
		n = n.get_parent()
	return null

func _exit_tree() -> void:
	if _join_flow() and _sides_ready:
		seat_memory = [] if _leaving else [int(_seat[0]), int(_seat[1]), int(_seat_side[0]), int(_seat_side[1])]
	var hub := _hub()
	if hub != null and hub.manual_sides:
		hub.manual_sides = false
		hub.reclaim()

# ---------------------------------------------------------------------------------------------
# Versus seats: P1 is in from the start, P2 joins with Start on their own remote, then each
# person pushes THEIR stick left or right to take a side. A remote only ever drives its side.
func _join_flow() -> bool:
	return play_mode == "versus"

func _two_joined() -> bool:
	return int(_seat[1]) != NOBODY

func _src() -> int:
	var hub := _hub()
	return int(hub.last_src) if hub != null else KEYS

func _slot_of_dev(dev: int) -> int:
	if dev == NOBODY:
		return -1
	for s in range(2):
		if int(_seat[s]) == dev:
			return s
	return -1

## Which person a menu press belongs to. -1 means nobody, so it is ignored.
func _slot_of_src(src: int, player: int) -> int:
	if src >= 0:
		return _slot_of_dev(src)
	var kb := _slot_of_dev(KEYS)
	if kb >= 0:
		return kb
	# A keyboard nobody sits at helps P1 while P1 plays alone, never once two people are in.
	if player == 0 and not _two_joined() and int(_seat[0]) != NOBODY:
		return 0
	return -1

func _side_slot(side: int) -> int:
	for s in range(2):
		if int(_seat[s]) != NOBODY and int(_seat_side[s]) == side:
			return s
	return -1

## Alone vs the CPU: after P1 locks, P1's stick picks the CPU's fighter.
func _solo_target(side: int) -> int:
	return 1 if (p2_cpu and locked[0] >= 0 and locked[1] < 0) else side

## Side the keyboard / mouse speaks for right now, or -1.
func _key_side() -> int:
	if not _join_flow():
		return _target(0)
	var slot := _slot_of_src(KEYS, 0)
	if slot < 0:
		return -1
	var side := int(_seat_side[slot])
	if side < 0:
		return -1
	return side if _two_joined() else _solo_target(side)

func _seat_alive(dev: int, pads: Array) -> bool:
	return dev == NOBODY or dev == KEYS or pads.has(dev)

func _pick_p1(hub: InputHub, pads: Array) -> int:
	if pads.is_empty():
		return KEYS
	if BindLabels.live_seen and not BindLabels.live_pad:
		return KEYS
	if pads.has(int(hub.last_pad)):
		return int(hub.last_pad)
	if pads.has(int(hub.assigned[0])):
		return int(hub.assigned[0])
	return int(pads[0])

func _init_seats(hub: InputHub) -> void:
	var pads: Array = Array(Input.get_connected_joypads())
	var mem: Array = seat_memory.duplicate()
	seat_memory = []
	var p1 := _pick_p1(hub, pads)
	hub.begin_side_pick()
	if mem.size() == 4 and int(mem[0]) != NOBODY and _seat_alive(int(mem[0]), pads) and _seat_alive(int(mem[1]), pads):
		_seat = [int(mem[0]), int(mem[1])]
		_seat_side = [-1, -1]
		if _two_joined():
			versus_mode = 1
			p1_cpu = false
			p2_cpu = false
			for s in range(2):
				if int(mem[2 + s]) >= 0:
					_take_side(s, int(mem[2 + s]), true)
			return
	else:
		_seat = [p1, NOBODY]
	_seat_side = [-1, -1]
	_take_side(0, 0, true)

func _pad_edge(dev: int, key: String, on: bool) -> bool:
	var k := "%d:%s" % [dev, key]
	var was := bool(_pad_was.get(k, true))   # held when first seen = not a fresh press
	_pad_was[k] = on
	return on and not was

func _poll_join(delta: float) -> void:
	if not _join_flow():
		return
	var hub := _hub()
	if hub == null:
		return
	if not _sides_ready:
		_sides_ready = true
		_init_seats(hub)
	for s in range(2):
		_note_t[s] = maxf(0.0, float(_note_t[s]) - delta)
	var pads: Array = Array(Input.get_connected_joypads())
	for s in [1, 0]:
		var dev := int(_seat[s])
		if dev >= 0 and not pads.has(dev):
			_seat_lost(s)
	for d in pads:
		var id := int(d)
		var prof := PadProfile.of_device(id)
		var start := _pad_edge(id, "start", _join_press(id, prof))
		var back := _pad_edge(id, "back", Input.is_joy_button_pressed(id, prof.back_button))
		var left := _pad_edge(id, "left", Inp.pad_dir(id, "left", 0.5))
		var right := _pad_edge(id, "right", Inp.pad_dir(id, "right", 0.5))
		var north := _pad_edge(id, "y", Input.is_joy_button_pressed(id, JOY_BUTTON_Y))
		var slot := _slot_of_dev(id)
		if slot < 0:
			if start and not _p1_echo(id):
				_join(id)
			continue
		if int(_seat_side[slot]) >= 0:
			continue   # a seated remote talks through InputHub, pinned to its own side
		if left:
			_take_side(slot, 0)
		elif right:
			_take_side(slot, 1)
		elif back:
			_back_slot(slot)
		elif north:
			# Windows sometimes calls a Switch or PlayStation pad an Xbox one.
			PadProfile.cycle_family(id)
			sfx.play("blip", -6.0)
	for s in range(2):
		var goal := _seat_goal(s)
		var gk := 1.0 if int(_seat_side[s]) < 0 else 0.62
		if not bool(_icon_set[s]):
			_icon_at[s] = goal
			_icon_k[s] = gk
			_icon_set[s] = true
		else:
			var a := minf(1.0, delta * 11.0)
			_icon_at[s] = (_icon_at[s] as Vector2).lerp(goal, a)
			_icon_k[s] = lerpf(float(_icon_k[s]), gk, a)

## Start joins. A USB encoder / stick Godot has no mapping for may put Start on any index,
## so for those any button press joins.
func _join_press(id: int, prof: PadProfile) -> bool:
	if Input.is_joy_button_pressed(id, prof.start_button):
		return true
	if Input.is_joy_known(id):
		return false
	for b in range(16):
		if Input.is_joy_button_pressed(id, b):
			return true
	return false

## One remote seen twice by Windows: its echo presses at the same instant as P1.
func _p1_echo(id: int) -> bool:
	var d0 := int(_seat[0])
	if d0 < 0:
		return false
	if Input.is_joy_button_pressed(d0, PadProfile.of_device(d0).start_button):
		return true
	var hub := _hub()
	return hub != null and hub._same_physical(d0, id) and Inp.sample_pad(0, d0, false) != 0

const LANE_Y := 880.0

func _seat_goal(s: int) -> Vector2:
	var side := int(_seat_side[s])
	if side >= 0:
		var y := PANEL_Y + (116.0 if _cpu_side(side) else 82.0)
		return Vector2(_panel_x(side) + 54.0, y)
	return Vector2(W * 0.5 + (-160.0 if s == 0 else 160.0), LANE_Y)

func _flash(s: int, msg: String) -> void:
	_seat_note[s] = msg
	_note_t[s] = 1.6

func _join(dev: int) -> void:
	var nm := PadProfile.of_device(dev).title
	if int(_seat[1]) == NOBODY:
		_seat[1] = dev
		_seat_side[1] = -1
		_icon_set[1] = false
		versus_mode = 1
		p1_cpu = false
		p2_cpu = false
		launching = false
		banner = ""
		# Both pick a side from the middle. A P1 already locked in keeps their side, and a
		# keyboard P1 keeps the left (its keys are the left fighter's keys in the fight).
		var s0 := int(_seat_side[0])
		if s0 >= 0 and locked[s0] < 0 and int(_seat[0]) != KEYS:
			_to_middle(0)
		for side in range(2):
			if _side_slot(side) < 0:
				locked[side] = -1
		_flash(1, "JOINED")
		sfx.play("confirm", -4.0)
		return
	if int(_seat[0]) == KEYS:
		# Keyboard was holding P1. A remote pressing Start takes that seat over.
		_seat[0] = dev
		var side0 := int(_seat_side[0])
		if side0 >= 0:
			var hub := _hub()
			if hub != null:
				hub.claim_side(dev, side0)
		_flash(0, "JOINED")
		sfx.play("confirm", -4.0)
		return
	banner = "%s   ·   2 PLAYERS ARE ALREADY IN" % nm.to_upper()
	sfx.play("blip", -2.0)

func _take_side(slot: int, side: int, quiet := false) -> bool:
	var other := _side_slot(side)
	if other >= 0 and other != slot:
		_flash(slot, "%s SIDE IS TAKEN" % ("LEFT" if side == 0 else "RIGHT"))
		if not quiet:
			sfx.play("blip", -2.0)
		return false
	var dev := int(_seat[slot])
	# The keyboard's fight keys belong to the left fighter (WASD) so, with two people in,
	# the keyboard plays left and the controller plays right. Otherwise WASD would move P2.
	if _two_joined() and _slot_of_dev(KEYS) >= 0 and side != (0 if dev == KEYS else 1):
		_flash(slot, "KEYBOARD PLAYS LEFT   ·   CONTROLLER PLAYS RIGHT")
		if not quiet:
			sfx.play("blip", -2.0)
		return false
	var hub := _hub()
	if hub != null:
		hub.release_side(side)   # nobody sits there; clear any stale pin first
		if dev >= 0 and not hub.claim_side(dev, side):
			_flash(slot, "SIDE IS TAKEN")
			return false
	_seat_side[slot] = side
	_seat_note[slot] = ""
	banner = ""
	if not quiet:
		sfx.play("confirm", -6.0)
	return true

func _to_middle(slot: int) -> void:
	var side := int(_seat_side[slot])
	if side < 0:
		return
	_seat_side[slot] = -1
	locked[side] = -1
	var hub := _hub()
	if hub != null:
		hub.release_side(side)

func _leave_p2() -> void:
	_to_middle(1)
	_seat[1] = NOBODY
	_seat_side[1] = -1
	_icon_set[1] = false
	versus_mode = 1 if _remote else 0
	p1_cpu = false
	p2_cpu = not _remote
	launching = false
	# Alone again: P1 plays from the left and the right is the CPU.
	var s0 := int(_seat_side[0])
	if s0 == 1:
		var c := int(cursor[1])
		var a := int(alt[1])
		var l := int(locked[1])
		_to_middle(0)
		cursor[0] = c
		alt[0] = a
		locked[0] = l
	if int(_seat_side[0]) < 0:
		_take_side(0, 0, true)
	locked[1] = -1
	sfx.play("blip", -8.0)

func _seat_lost(s: int) -> void:
	if s == 1:
		_leave_p2()
		banner = "P2 CONTROLLER UNPLUGGED"
		return
	# P1's remote went away: the keyboard holds P1's seat and side until a remote presses Start.
	_seat[0] = KEYS
	var side := int(_seat_side[0])
	var hub := _hub()
	if side >= 0 and hub != null:
		hub.release_side(side)
	banner = "P1 CONTROLLER UNPLUGGED   ·   PRESS START ON A CONTROLLER TO TAKE P1"

func _middle_action(slot: int, act: String) -> void:
	match act:
		"left":
			_take_side(slot, 0)
		"right":
			_take_side(slot, 1)
		"back":
			_back_slot(slot)

func _back_slot(slot: int) -> void:
	launching = false
	banner = ""
	var side := int(_seat_side[slot])
	if side >= 0:
		if not _two_joined():
			var o := 1 - side
			if locked[o] >= 0:
				locked[o] = -1
				sfx.play("blip", -8.0)
				return
			if locked[side] >= 0:
				locked[side] = -1
				sfx.play("blip", -8.0)
				return
			_leaving = true
			cancelled.emit()
			return
		if locked[side] >= 0:
			locked[side] = -1
			sfx.play("blip", -8.0)
			return
		_to_middle(slot)
		sfx.play("blip", -8.0)
		return
	if slot == 1:
		_leave_p2()
		return
	_leaving = true
	cancelled.emit()

# ---------------------------------------------------------------------------------------------
# Versus seats on screen: each joined person is a little controller of THEIR device with its
# name under it. It waits in the middle, then slides onto the side that person took.
func _panel_tag(p: int) -> String:
	if not _join_flow():
		var tag := "PLAYER %d" % (p + 1)
		if (p == 1 and p2_cpu) or (p == 0 and p1_cpu):
			tag += "    CPU"
		return tag
	var who := _side_slot(p)
	if _two_joined():
		return "PLAYER %d" % (who + 1) if who >= 0 else "OPEN SIDE"
	if _cpu_side(p):
		return "PLAYER %d    CPU" % (p + 1) if who < 0 else "PLAYER 1    CPU"
	if who >= 0:
		return "PLAYER %d" % (who + 1)
	return "PLAYER 2"

func _chip_tag(p: int) -> String:
	if _join_flow():
		var who := _side_slot(p)
		if who >= 0:
			return "P%d" % (who + 1)
	return "P%d" % (p + 1)

func _paint_seats(c: Control) -> void:
	if not _join_flow() or not _sides_ready:
		return
	var B := UiKit.body()
	var F := UiKit.display()
	# Empty P2 seat: a ghost controller that says how to join. Not shown once P2 is in.
	if not _two_joined():
		var ghost := Vector2(W * 0.5 + 160.0, LANE_Y)
		var pulse := 0.55 + 0.45 * sin(t * 4.0)
		_draw_controller(c, ghost, null, 1.05, false, 1.0)
		UiKit.text(c, F, ghost + Vector2(0, -36), "P2", 22, UiKit.alpha(UiKit.player_color(1), 0.8), 1, 4)
		UiKit.text(c, B, ghost + Vector2(0, 46), "PRESS  START  TO  JOIN", 15, Color(1.0, 0.9, 0.5, pulse), 1, 3)
	for s in range(2):
		var dev := int(_seat[s])
		if dev == NOBODY:
			continue
		var prof := PadProfile.of_device(-1 if dev == KEYS else dev)
		var at: Vector2 = _icon_at[s]
		var k: float = float(_icon_k[s])
		var side := int(_seat_side[s])
		var pc := UiKit.player_color(s)
		var live := dev >= 0 and Inp.sample_pad(0, dev, false) != 0
		var nm := prof.title.to_upper()
		if dev == KEYS and side == 1:
			nm = "KEYBOARD   ·   ARROWS + NUMPAD"
		var note := String(_seat_note[s]) if float(_note_t[s]) > 0.0 else ""
		var arrived := side >= 0 and at.distance_to(_seat_goal(s)) < 10.0
		if arrived:
			# Sits in that side's panel header: controller, then the device name.
			_draw_controller(c, at, prof, k, live, 1.0)
			var room := PANEL_W - 130.0
			var fit := _fit_label(B, note if note != "" else nm, room, 15, 10)
			UiKit.text(c, B, at + Vector2(42, 6), String(fit["text"]), int(fit["size"]), UiKit.GOLD_HI if note == "" else UiKit.HOT, 0, 3)
			continue
		_draw_controller(c, at, prof, k, live, 1.0)
		UiKit.text(c, F, at + Vector2(0, -36.0 * k), "P%d" % (s + 1), int(22.0 * k), pc, 1, 4)
		var fit2 := _fit_label(B, nm, 270.0, 15, 10)
		UiKit.text(c, B, at + Vector2(0, 46.0 * k), String(fit2["text"]), int(fit2["size"]), Color(1, 1, 1, 0.92), 1, 3)
		if side < 0:
			var pulse2 := 0.5 + 0.5 * sin(t * 6.0 + float(s))
			_arrow(c, at + Vector2(-62.0, 0), -1, UiKit.alpha(pc, 0.5 + 0.5 * pulse2))
			_arrow(c, at + Vector2(62.0, 0), 1, UiKit.alpha(pc, 0.5 + 0.5 * pulse2))
			if note != "":
				UiKit.text(c, B, at + Vector2(0, 64.0), note, 13, UiKit.HOT, 1, 3)

func _arrow(c: Control, at: Vector2, dir: int, col: Color) -> void:
	var d := float(dir)
	c.draw_colored_polygon(PackedVector2Array([at + Vector2(9.0 * d, 0), at + Vector2(-5.0 * d, -9.0), at + Vector2(-5.0 * d, 9.0)]), col)

## Controller badge from pad silhouettes in assets/ui/pads (Xbox / DualSense / Switch / stick / keys).
## prof == null draws the empty P2 "press start" ghost pad.
func _pad_tex_for(kind: String, live: bool, ghost: bool) -> Texture2D:
	var key := "ghost" if ghost else ("%s_live" % kind if live else kind)
	if _pad_tex.has(key):
		return _pad_tex[key]
	var path := "res://assets/ui/pads/%s.png" % key
	var tex: Texture2D = null
	if ResourceLoader.exists(path):
		tex = load(path) as Texture2D
	if tex == null:
		var img := Image.new()
		var err := img.load(ProjectSettings.globalize_path(path))
		if err != OK:
			path = "res://assets/ui/pads/ghost.png" if ghost else "res://assets/ui/pads/pad.png"
			err = img.load(ProjectSettings.globalize_path(path))
		if err == OK:
			tex = ImageTexture.create_from_image(img)
	_pad_tex[key] = tex
	return tex


func _draw_controller(c: Control, at: Vector2, prof: PadProfile, k: float, live: bool, fade: float) -> void:
	var ghost := prof == null
	var kind := "pad"
	if not ghost:
		kind = String(prof.icon_kind())
		if kind == "joycon":
			kind = "switch"
	var tex := _pad_tex_for(kind, live and not ghost, ghost)
	if tex == null:
		return
	var tw := 100.0 * k
	var th := 62.0 * k
	var r := Rect2(at.x - tw * 0.5, at.y - th * 0.5, tw, th)
	var col := Color(1, 1, 1, fade)
	if ghost:
		var pulse := 0.55 + 0.45 * sin(t * 4.0)
		col = Color(1, 1, 1, 0.38 + 0.42 * pulse)
	c.draw_texture_rect(tex, r, false, col)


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
	var was_random := _on_random(p)
	if was_random and not _resolve_random(p):
		return
	if _sealed(cursor[p]):
		banner = "SEALED"
		sfx.play("blip", -2.0)
		return
	locked[p] = cursor[p]
	lock_t[p] = 1.0
	banner = _random_note(p) if was_random else ""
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
	DevTune.apply()
	if play_mode == "arcade" and locked[0] < 0:
		_lock(0)
		return
	if _join_flow():
		if _two_joined():
			for side in range(2):
				var who := _side_slot(side)
				if who < 0:
					banner = "PICK A SIDE   ·   PUSH YOUR STICK LEFT OR RIGHT"
					sfx.play("blip", -2.0)
					return
				if locked[side] < 0:
					banner = "P%d STILL PICKING" % (who + 1)
					sfx.play("blip", -2.0)
					return
		elif not p2_cpu:
			banner = "WAITING FOR P2   ·   PRESS START ON THE SECOND CONTROLLER"
			sfx.play("blip", -2.0)
			return
	if locked[0] < 0:
		if _on_random(0) and not _resolve_random(0):
			return
		if _sealed(cursor[0]):
			banner = "SEALED"
			sfx.play("blip", -2.0)
			return
		locked[0] = cursor[0]
		lock_t[0] = 1.0
	if (play_mode == "versus" or play_mode == "training") and locked[1] < 0:
		if _on_random(1) and not _resolve_random(1):
			return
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
			if _join_flow() and _two_joined() and _side_slot(p) < 0:
				continue   # nobody has taken this side yet, so it has no cursor
			var pc := UiKit.player_color(p)
			var shared := _idx(0) == _idx(1)
			var mark := swatch(i, eff_alt(p)) if shared else pc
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
			UiKit.glass(c, UiKit.cut_plate(chip, 6.0), UiKit.mul(mark, 0.55), 0.95, mark, 1.5)
			UiKit.text(c, F, chip.get_center() + Vector2(0, 8), _chip_tag(p), 22, Color(1, 1, 1), 1, 3)
	_paint_random_tile(c, F, B)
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
	if _join_flow() and _two_joined() and (int(_seat_side[0]) < 0 or int(_seat_side[1]) < 0):
		foot = "each player:  push YOUR stick or d-pad left / right to take a side          lock in a fighter on that side          back returns to the middle"
	UiKit.text(c, B, Vector2(W * 0.5, 1044), foot, 18, Color(1, 1, 1, 0.5), 1, 4)
	_paint_seats(c)
	UiKit.text(c, B, Vector2(W * 0.5, 1070), StartMenu.CREDIT, 16, Color(1, 1, 1, 0.32), 1, 3)

## The "?" RANDOM tile, drawn in the roster grid's next free slot in the same cut-plate style.
func _paint_random_tile(c: Control, F: Font, B: Font) -> void:
	var i := _rand_slot()
	var tp := tile_pos(i)
	var tw := tile_size()
	var nh := name_h()
	var two := play_mode == "versus" or play_mode == "training"
	var hot: bool = int(cursor[0]) == i or (two and int(cursor[1]) == i)
	var face := Rect2(tp, Vector2(tw, tw))
	var plate_pts := UiKit.cut_plate(face, 12.0)
	UiKit.glass(c, plate_pts, Color(0.05, 0.05, 0.10) if hot else Color(0.03, 0.035, 0.07), 0.96, UiKit.alpha(UiKit.GOLD, 0.9 if hot else 0.4), 2.0 if hot else 1.4)
	# soft diagonal stripes so it reads as a slot, not an empty hole
	for k in range(5):
		var sx := face.position.x + face.size.x * (float(k) / 5.0)
		var stripe := UiKit.alpha(UiKit.HOT if k % 2 == 0 else UiKit.CYAN, 0.05 if not hot else 0.09)
		c.draw_line(Vector2(sx, face.end.y - 6.0), Vector2(sx + face.size.x * 0.35, face.position.y + 6.0), stripe, 6.0)
	var pulse := 0.8 + 0.2 * sin(t * 5.0)
	var qsz := int(tw * (0.62 if hot else 0.56) * (pulse if hot else 1.0))
	UiKit.text(c, F, face.get_center() + Vector2(0, float(qsz) * 0.36), "?", qsz, Color(1.0, 0.88, 0.42, 1.0 if hot else 0.7), 1, 6, Color(1.0, 0.6, 0.2, 0.7 if hot else 0.35))
	var plate := Rect2(tp.x, tp.y + tw + 2.0, tw, nh)
	UiKit.glass(c, UiKit.cut_plate(plate, 6.0), Color(0.04, 0.05, 0.1), 0.92, UiKit.alpha(UiKit.GOLD, 0.8 if hot else 0.35), 1.5)
	UiKit.text(c, B, plate.get_center() + Vector2(0, 5), "RANDOM", 13, Color(1, 1, 1, 1.0 if hot else 0.6), 1, 3)
	for p in range(2):
		if not two and p == 1:
			continue
		if int(cursor[p]) != i or locked[p] >= 0:
			continue
		if _join_flow() and _two_joined() and _side_slot(p) < 0:
			continue
		var pc := UiKit.player_color(p)
		var pl_pulse := 0.65 + 0.35 * sin(t * 8.0 + p * 1.7)
		var grow := 5.0 + p * 5.0
		var rr := Rect2(tp.x - grow, tp.y - grow, tw + grow * 2.0, tw + nh + 2.0 + grow * 2.0)
		var pl := UiKit.cut_plate(rr, 12.0)
		UiKit.outline(c, pl, UiKit.alpha(pc, 0.25 * pl_pulse), 12.0)
		UiKit.outline(c, pl, UiKit.mul(pc, 0.8 + 0.5 * pl_pulse), 3.0)
		var chip_w := 44.0
		var chip := Rect2(tp.x + (3.0 if p == 0 else tw - chip_w - 3.0), tp.y + 4.0, chip_w, 20.0)
		UiKit.glass(c, UiKit.cut_plate(chip, 6.0), UiKit.mul(pc, 0.55), 0.95, pc, 1.5)
		UiKit.text(c, F, chip.get_center() + Vector2(0, 8), _chip_tag(p), 22, Color(1, 1, 1), 1, 3)

func _paint_panel(c: Control, p: int) -> void:
	var F := UiKit.display()
	var B := UiKit.body()
	var idx := _idx(p)
	var d: FighterDef = defs[idx]
	var pc := UiKit.player_color(p)
	var panel := _panel_rect(p)
	var x := panel.position.x
	var e := 1.0 - pow(1.0 - float(swap_t[p]), 3.0)
	var tag := _panel_tag(p)
	UiKit.text(c, B, Vector2(x + 22, panel.position.y + 36), tag, 22, pc, 0, 4)
	if _cpu_side(p):
		_paint_diff(c, p, pc)
	var sealed := _sealed(idx)
	if locked[p] >= 0:
		var lk := 1.0 + float(lock_t[p]) * 0.35
		UiKit.text(c, F, Vector2(x + panel.size.x - 24, panel.position.y + 36), "LOCKED", int(24.0 * lk), UiKit.GOLD_HI, 2, 4, Color(1, 0.7, 0.2, 0.7))
	var card := _card_rect(p)
	UiKit.glass(c, UiKit.cut_plate(card, 14.0), Color(0.025, 0.03, 0.06), 0.92, UiKit.alpha(pc, 0.55 * e), 1.6)
	if _on_random(p):
		var rl := card.position.x + 16.0
		UiKit.slanted(c, F, Vector2(rl, card.position.y + 52), "? RANDOM", 40, Color(1, 1, 1), 0, 5, UiKit.alpha(pc, 0.55), 0.08)
		UiKit.text(c, B, Vector2(rl, card.position.y + 92), "Lock in to roll a random fighter from the open roster.", 16, Color(1, 1, 1, 0.78), 0, 2)
		UiKit.text(c, B, Vector2(rl, card.position.y + 120), "Colour is rolled too. Undo to pick again.", 15, Color(1, 1, 1, 0.55), 0, 2)
		var qp := 0.6 + 0.4 * sin(t * 6.0)
		UiKit.text(c, F, Vector2(card.end.x - 24.0, card.position.y + 170), "? ? ?", 30, Color(1.0, 0.86, 0.4, qp), 2, 4)
		return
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
