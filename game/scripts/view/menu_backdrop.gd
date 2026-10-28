class_name MenuBackdrop
extends CanvasLayer
## CPU vs CPU behind the title menu. The fight renders at full rate inside its own SubViewport
## (so its Camera2D never touches the root canvas the menu draws on). The picture is the view
## through a slop-mill observation port — machine hull, not a gold picture frame.

const FightSceneScript := preload("res://scripts/fight_scene.gd")
const StageCat := preload("res://scripts/sim/stage_catalog.gd")

const W := 1920.0
const H := 1080.0
## Full-match render so the port shows a real fight, not a letterboxed still.
const VIEW_W := 1920
const VIEW_H := 1080
## Inner glass of the mill port (design pixels).
const BAND_X := 78.0
const BAND_Y := 88.0
const BAND_W := 1764.0
const BAND_H := 904.0
## Fallback if the roster is empty. Real title matches rotate so one guy is not the jobber forever.
const PAIR := ["commodious_spells", "nocturne"]
var last_pair: Array = []

var fight: FightScene
var sfx_ref: Sfx
var active := false
var busy := false
var rematch_t := 0.0
var vp: SubViewport
var band: Band
var _rng := RandomNumberGenerator.new()

class Band extends Node2D:
	var tex: Texture2D
	var rect := Rect2()
	var t := 0.0

	func _port() -> PackedVector2Array:
		var r := rect
		var cut := 54.0
		return PackedVector2Array([
			Vector2(r.position.x + cut, r.position.y),
			Vector2(r.end.x - cut, r.position.y),
			Vector2(r.end.x, r.position.y + cut * 0.72),
			Vector2(r.end.x, r.end.y - cut * 0.55),
			Vector2(r.end.x - cut, r.end.y),
			Vector2(r.position.x + cut, r.end.y),
			Vector2(r.position.x, r.end.y - cut * 0.55),
			Vector2(r.position.x, r.position.y + cut * 0.72),
		])

	func _draw() -> void:
		var hull := Color(0.018, 0.02, 0.028)
		draw_rect(Rect2(0, 0, 1920, 1080), hull)
		if tex != null:
			draw_texture_rect(tex, rect, false)
		var port := _port()
		_hull_around(port)
		_visor_glass(port)
		_chassis()
		_actuators()
		_cables()
		_bolts()
		_leds()
		_scan(port)

	func _hull_around(port: PackedVector2Array) -> void:
		var metal := Color(0.055, 0.06, 0.075)
		var r := rect
		# slabs around the glass — fight stays visible in the middle
		draw_rect(Rect2(0, 0, 1920, r.position.y), metal)
		draw_rect(Rect2(0, r.end.y, 1920, 1080.0 - r.end.y), metal)
		draw_rect(Rect2(0, r.position.y, r.position.x, r.size.y), metal)
		draw_rect(Rect2(r.end.x, r.position.y, 1920.0 - r.end.x, r.size.y), metal)
		# chew the corners so the port is a visor, not a photo
		draw_colored_polygon(PackedVector2Array([r.position, Vector2(port[0].x, r.position.y), port[7]]), metal)
		draw_colored_polygon(PackedVector2Array([Vector2(r.end.x, r.position.y), port[1], port[2]]), metal)
		draw_colored_polygon(PackedVector2Array([Vector2(r.end.x, r.end.y), port[3], port[4]]), metal)
		draw_colored_polygon(PackedVector2Array([Vector2(r.position.x, r.end.y), port[6], port[5]]), metal)
		# bevel lip
		var lip := Color(0.16, 0.18, 0.22, 0.85)
		var lip2 := Color(0.04, 0.22, 0.28, 0.55)
		for i in range(port.size()):
			var a := port[i]
			var b := port[(i + 1) % port.size()]
			draw_line(a, b, Color(0.01, 0.01, 0.015, 0.95), 14.0)
			draw_line(a, b, lip, 5.0)
			draw_line(a, b, lip2, 2.0)
		var cyan := Color(0.2, 0.85, 1.0, 0.14 + 0.06 * (0.5 + 0.5 * sin(t * 2.4)))
		var mag := Color(1.0, 0.22, 0.48, 0.08)
		for i in range(port.size()):
			var a2 := port[i]
			var b2 := port[(i + 1) % port.size()]
			draw_line(a2, b2, cyan, 3.0)
			draw_line(a2 + Vector2(0, 3), b2 + Vector2(0, 3), mag, 1.2)

	func _visor_glass(port: PackedVector2Array) -> void:
		# slight see-through tint so the mill glass reads, fight still wins
		var top_c := Color(0.05, 0.12, 0.18, 0.16)
		var bot_c := Color(0.08, 0.02, 0.06, 0.10)
		var cols := PackedColorArray()
		var mn := port[0].y
		var mx := port[4].y
		for p in port:
			cols.append(top_c.lerp(bot_c, (p.y - mn) / maxf(mx - mn, 1.0)))
		draw_polygon(port, cols)
		# chromatic scrape
		draw_line(Vector2(rect.position.x + 80, rect.position.y + 40), Vector2(rect.end.x - 120, rect.position.y + 70), Color(0.3, 0.9, 1.0, 0.05), 18.0)
		draw_line(Vector2(rect.position.x + 140, rect.end.y - 50), Vector2(rect.end.x - 80, rect.end.y - 90), Color(1.0, 0.25, 0.45, 0.04), 22.0)

	func _scan(port: PackedVector2Array) -> void:
		var y := rect.position.y + fposmod(t * 46.0, rect.size.y)
		if y > port[0].y and y < port[4].y:
			draw_line(Vector2(rect.position.x + 20, y), Vector2(rect.end.x - 20, y), Color(0.25, 0.9, 1.0, 0.07), 8.0)
			draw_line(Vector2(rect.position.x + 20, y), Vector2(rect.end.x - 20, y), Color(1.0, 0.35, 0.55, 0.04), 2.0)
		# faint raster
		var row := int(rect.position.y)
		while row < int(rect.end.y):
			draw_line(Vector2(rect.position.x, row), Vector2(rect.end.x, row), Color(0, 0, 0, 0.04), 1.0)
			row += 5

	func _chassis() -> void:
		# top rail + bottom rail (foundry housing)
		draw_rect(Rect2(0, 0, 1920, 36), Color(0.03, 0.035, 0.045))
		draw_rect(Rect2(0, 1044, 1920, 36), Color(0.03, 0.035, 0.045))
		# hazard ticks — resistance / jury-rig, no lettering
		for i in range(18):
			var x := 40.0 + i * 104.0
			var on := (i + int(t * 2.0)) % 2 == 0
			var c := Color(0.95, 0.55, 0.08, 0.22 if on else 0.1)
			draw_colored_polygon(PackedVector2Array([
				Vector2(x, 8), Vector2(x + 28, 8), Vector2(x + 16, 28), Vector2(x - 12, 28),
			]), c)
			draw_colored_polygon(PackedVector2Array([
				Vector2(x, 1052), Vector2(x + 28, 1052), Vector2(x + 16, 1072), Vector2(x - 12, 1072),
			]), c)
		# cooling slits on the cheeks
		for side in [-1, 1]:
			var cx := 28.0 if side < 0 else 1892.0
			for i in range(11):
				var y := 160.0 + i * 68.0
				var pulse := 0.12 + 0.1 * sin(t * 3.1 + float(i) * 0.45)
				draw_rect(Rect2(cx - 10.0, y, 20.0, 36.0), Color(0.01, 0.01, 0.015, 0.95))
				draw_rect(Rect2(cx - 7.0, y + 4.0, 14.0, 28.0), Color(0.15, 0.75, 0.85, pulse))

	func _actuators() -> void:
		# corner servos — the mill holding the visor open
		var spots := [
			Vector2(rect.position.x + 18, rect.position.y + 18),
			Vector2(rect.end.x - 18, rect.position.y + 18),
			Vector2(rect.position.x + 18, rect.end.y - 18),
			Vector2(rect.end.x - 18, rect.end.y - 18),
		]
		for p in spots:
			draw_circle(p, 22.0, Color(0.08, 0.09, 0.11))
			draw_arc(p, 16.0, 0.0, TAU, 22, Color(0.2, 0.85, 1.0, 0.35 + 0.15 * sin(t * 4.0 + p.x)), 2.5)
			draw_circle(p, 6.0, Color(0.04, 0.04, 0.05))
			draw_circle(p, 3.0, Color(1.0, 0.3, 0.5, 0.55 + 0.25 * sin(t * 6.0 + p.y)))

	func _cables() -> void:
		# fiber / coolant lines along the hull
		var a := Color(0.15, 0.7, 0.9, 0.28)
		var b := Color(1.0, 0.25, 0.48, 0.2)
		draw_polyline(PackedVector2Array([
			Vector2(12, 80), Vector2(36, 220), Vector2(22, 480), Vector2(40, 760), Vector2(16, 1020),
		]), a, 3.0)
		draw_polyline(PackedVector2Array([
			Vector2(1908, 90), Vector2(1884, 260), Vector2(1900, 540), Vector2(1878, 800), Vector2(1906, 1030),
		]), b, 3.0)

	func _bolts() -> void:
		var pts := [
			Vector2(52, 58), Vector2(1868, 58), Vector2(52, 1022), Vector2(1868, 1022),
			Vector2(52, 540), Vector2(1868, 540),
		]
		for p in pts:
			draw_circle(p, 7.0, Color(0.12, 0.13, 0.15))
			draw_circle(p, 3.5, Color(0.22, 0.24, 0.28))
			draw_line(p + Vector2(-3, 0), p + Vector2(3, 0), Color(0.05, 0.05, 0.06), 1.5)

	func _leds() -> void:
		# status ticks only — no captions
		for i in range(7):
			var on := sin(t * 5.0 + float(i) * 1.1) > -0.2
			var c := Color(0.2, 1.0, 0.55, 0.7 if on else 0.12)
			if i == 3:
				c = Color(1.0, 0.28, 0.48, 0.65 if on else 0.1)
			draw_rect(Rect2(88.0 + i * 18.0, 48.0, 10.0, 6.0), c)

func _ready() -> void:
	layer = -10
	_rng.randomize()
	vp = SubViewport.new()
	vp.name = "FightView"
	vp.size = Vector2i(VIEW_W, VIEW_H)
	vp.disable_3d = true
	vp.transparent_bg = false
	vp.use_hdr_2d = true
	vp.msaa_2d = Viewport.MSAA_DISABLED
	vp.handle_input_locally = false
	vp.gui_disable_input = true
	vp.render_target_update_mode = SubViewport.UPDATE_DISABLED
	vp.render_target_clear_mode = SubViewport.CLEAR_MODE_ALWAYS
	add_child(vp)
	band = Band.new()
	band.rect = Rect2(BAND_X, BAND_Y, BAND_W, BAND_H)
	band.tex = vp.get_texture()
	add_child(band)
	visible = false

func setup(sound: Sfx) -> void:
	sfx_ref = sound

func show_menu() -> void:
	active = true
	visible = true
	vp.render_target_update_mode = SubViewport.UPDATE_ALWAYS
	set_process(true)
	if fight == null:
		call_deferred("_boot_match")
	else:
		fight.visible = true
		fight.set_process(true)
		fight.set_physics_process(true)

func hide_menu() -> void:
	active = false
	visible = false
	vp.render_target_update_mode = SubViewport.UPDATE_DISABLED
	set_process(false)
	rematch_t = 0.0
	if fight == null:
		return
	fight.visible = false
	fight.set_process(false)
	fight.set_physics_process(false)

func _boot_match() -> void:
	if not active or fight != null or busy:
		return
	_begin_match()

func _pick_pair() -> Array:
	var ids: Array = RosterLock.open_roster()
	if ids.size() < 2:
		return []
	var a := String(ids[_rng.randi_range(0, ids.size() - 1)])
	var b := a
	var guard := 0
	while b == a and guard < 12:
		b = String(ids[_rng.randi_range(0, ids.size() - 1)])
		guard += 1
	if last_pair.size() >= 2 and a == String(last_pair[0]) and b == String(last_pair[1]):
		a = String(last_pair[1])
		b = String(last_pair[0])
	if _rng.randf() < 0.5:
		var sw := a
		a = b
		b = sw
	last_pair = [a, b]
	return [a, b, _rng.randi_range(0, 3), _rng.randi_range(0, 3)]

func _pair_still_open() -> bool:
	if fight == null or fight.sim == null:
		return true
	for f in fight.sim.fighters:
		if f == null or f.def == null:
			continue
		if RosterLock.is_hidden(f.def.id) or not RosterLock.is_open(f.def.id):
			return false
	return true

func _pick_stage() -> String:
	var ids: Array = StageCat.ids()
	return String(ids[_rng.randi_range(0, ids.size() - 1)])

func _begin_match() -> void:
	if busy or not active or sfx_ref == null:
		return
	busy = true
	await _spawn_match()
	busy = false

func _spawn_match() -> void:
	if fight != null:
		fight.queue_free()
		fight = null
		await get_tree().process_frame
	if not active:
		return
	var pair: Array = _pick_pair()
	if pair.size() < 4:
		return
	var id0 := String(pair[0])
	var id1 := String(pair[1])
	var alts := [int(pair[2]), int(pair[3])]
	for fid in [id0, id1]:
		var d: FighterDef = FighterDef.load_by_id(fid)
		if d != null:
			d.texture("idle", 0)
	fight = FightSceneScript.new()
	fight.menu_backdrop = true
	fight.cam_floor = 318.0
	fight.cam_zoom_mul = 0.86
	vp.add_child(fight)
	fight.start(id0, id1, true, sfx_ref, true, alts, 0.82, _pick_stage())
	await get_tree().process_frame
	if fight == null:
		return
	for brain in fight.brains:
		if brain != null:
			brain.showcase = true
			brain.level = 0.82
	fight.release_start()
	if fight.cam != null:
		fight.cam.enabled = false
	_apply_fight_cam()
	if fight.sim != null:
		fight.sim.phase = MatchSim.PH_FIGHT
		fight.sim.phase_tick = 0
		for f in fight.sim.fighters:
			f.set_state(Fighter.S_IDLE)
			f.meter = 1600
	rematch_t = 0.0

## Fight camera lives only on this SubViewport. Never let it become current on the root
## window — that scrolls the title Controls off-screen after a second or two.
func _apply_fight_cam() -> void:
	if fight == null or vp == null:
		return
	var z: float = fight.cam_zoom
	var off := Vector2.ZERO
	if fight.cam != null:
		fight.cam.enabled = false
		off = fight.cam.offset
	var half := Vector2(float(VIEW_W), float(VIEW_H)) * 0.5
	vp.canvas_transform = Transform2D(0.0, Vector2(z, z), 0.0, half - (fight.cam_pos + off) * z)
	var root := get_tree().root if get_tree() != null else null
	if root != null:
		root.canvas_transform = Transform2D()

func _process(delta: float) -> void:
	if not active:
		return
	if band != null:
		band.t += delta
		band.queue_redraw()
	_apply_fight_cam()
	if fight == null:
		return
	if not _pair_still_open() and not busy:
		rematch_t = 0.0
		_begin_match()
		return
	var sim := fight.sim
	if sim != null and sim.match_winner >= 0:
		rematch_t += delta
		if rematch_t >= 2.0 and not busy:
			_begin_match()
