class_name Stage
extends Node2D

const StageCat := preload("res://scripts/sim/stage_catalog.gd")
## Procedural "Syndicate Warehouse" arena: parallax layers in world space (+y down, floor at y=0).
## Colours above 1.0 are HDR so the environment glow turns them into neon.

class Layer extends Node2D:
	var painter: Callable
	func _draw() -> void:
		if painter.is_valid():
			painter.call(self)

const PINK := Color(2.4, 0.25, 1.4)
const CYAN := Color(0.2, 1.8, 2.4)
const AMBER := Color(2.2, 1.2, 0.25)
const NEON_RED := Color(2.6, 0.2, 0.25)

var stage_id := "warehouse"
var layers := []        # [Node2D, parallax_x, parallax_y]
var fg_layers := []
var beams := []
var t := 0.0
var crowd_rows := []
var rng := RandomNumberGenerator.new()
var floor_glow := 0.0
var crowd_pop := 0.0
var floor_flash := 0.0
var floor_col := Color(1.0, 0.85, 0.45)
var beam_kick := 0.0
var floor_react: Node2D
var _photo_def: Dictionary = {}
## Live levels from the music bus. 0 is silence, 1 is the loudest part of this track.
var music_low := 0.0
var music_mid := 0.0
var music_high := 0.0
var music_beat := 0.0
var wall_lamps: Array = []
var floor_lamps: Array = []
var wall_light_layer: Layer
var floor_light_layer: Layer
var mood: Layer
var leaves: Array = []
var rain: Array = []
## Layers that repaint every frame (train, wheel, LED wall, flickering signs, beacons).
var anim_layers: Array = []
var _tap: Node

## Heavy hits, supers, and KOs. The floor takes the attacker's color, the beams kick, and the
## spectators react one by one (see _crowd_react): who, how and when depends on the hit and on
## each person. at_x (world x of the hit) is optional; without it the camera centre is used.
func punch(power: float, col: Color, at_x: float = INF) -> void:
	var p := clampf(power, 0.0, 1.0)
	crowd_pop = maxf(crowd_pop, p)
	floor_flash = maxf(floor_flash, p)
	floor_glow = maxf(floor_glow, p)
	beam_kick = maxf(beam_kick, p)
	floor_col = col
	_crowd_react(p, at_x)
	_amb_react(p)

func _ready() -> void:
	configure(stage_id)

func configure(id: String) -> void:
	stage_id = id if id != "" else "warehouse"
	_clear_stage()
	rng.seed = 424242
	_photo_def = StageCat.get_def(stage_id)
	_life_begin()
	match stage_id:
		"civic_plaza":
			_build_civic()
		"campus_court":
			_build_campus()
		"waffle_night":
			_build_waffle()
		"rooftop_antenna":
			_build_rooftop()
		"subway_platform":
			_build_subway()
		"beach_boardwalk":
			_build_boardwalk()
		"neon_alley":
			_build_neon_alley()
		"broadcast_studio":
			_build_studio()
		"park_court":
			_build_park_court()
		"bus_terminal":
			_build_bus_terminal()
		"corner_mart":
			_build_corner_mart()
		"school_gym":
			_build_school_gym()
		"marina_docks":
			_build_marina()
		"speakeasy":
			_build_speakeasy()
		"construction_site":
			_build_construction()
		"night_market":
			_build_night_market()
		"mall_atrium":
			_build_mall_atrium()
		_:
			_build_warehouse()
	_life_extras()
	_add_floor_react()

func _clear_stage() -> void:
	for c in get_children():
		c.queue_free()
	layers.clear()
	fg_layers.clear()
	beams.clear()
	crowd_rows.clear()
	wall_lamps.clear()
	floor_lamps.clear()
	wall_light_layer = null
	floor_light_layer = null
	mood = null
	leaves.clear()
	rain.clear()
	anim_layers.clear()
	crowd_sets.clear()
	amb.clear()
	amb_layers.clear()
	_photo_def = {}

func _build_warehouse() -> void:
	_add_layer("sky", 0.0, 0.0, _paint_sky, -100)
	_add_layer("wall", 0.38, 0.12, _paint_wall, -90)
	_crowd_layer("crowd_far", 0.55, 0.15, -80, _seed_club(0))
	_crowd_layer("crowd_near", 0.72, 0.2, -70, _seed_club(1))
	_add_layer("ring", 0.9, 0.0, _paint_ropes, -60)
	_add_layer("floor", 1.0, 1.0, _paint_floor, -50)
	_add_layer("bounds", 1.0, 1.0, _paint_bounds, 8)
	_add_beams()
	_lamps_warehouse()
	_mount_lights(0.38, 0.12)
	_add_fg("fg", 1.28, 1.0, _paint_fg, 50)

## Civic Plaza: bright day, low off-white civic building with a central gable, palms, a raised
## planter and three flagpoles in front of the fight line.
func _build_civic() -> void:
	_add_layer("sky", 0.0, 0.0, _civic_sky, -100)
	_add_layer("far_palms", 0.3, 0.08, _civic_far_palms, -94)
	_add_layer("building", 0.4, 0.12, _civic_building, -90)
	_add_layer("planter", 0.6, 0.16, _civic_planter, -82)
	_crowd_layer("crowd_far", 0.7, 0.18, -75, _seed_day(0))
	_crowd_layer("crowd_near", 0.82, 0.2, -65, _seed_day(1))
	_add_layer("poles", 0.92, 0.4, _civic_poles, -58)
	_add_layer("floor", 1.0, 1.0, _civic_floor, -50)
	_add_layer("bounds", 1.0, 1.0, _paint_bounds, 8)
	mood = _add_layer("flags", 0.92, 0.4, _paint_flags, -57)
	_add_fg("fg", 1.3, 1.0, _civic_fg, 50)

## Campus Court: golden hour, concrete + glass building with the raised LOBBY on pillars, the
## wide stair, big trees on the right and a shared path painted on the ground.
func _build_campus() -> void:
	_add_layer("sky", 0.0, 0.0, _campus_sky, -100)
	_add_layer("far", 0.26, 0.08, _campus_far, -95)
	_add_layer("building", 0.4, 0.12, _campus_building, -90)
	_add_layer("trees", 0.5, 0.14, _campus_trees, -84)
	_crowd_layer("crowd_far", 0.7, 0.18, -75, _seed_day(0))
	_crowd_layer("crowd_near", 0.82, 0.2, -65, _seed_day(1))
	_add_layer("props", 0.9, 0.4, _campus_props, -58)
	_add_layer("floor", 1.0, 1.0, _campus_floor, -50)
	_add_layer("bounds", 1.0, 1.0, _paint_bounds, 8)
	_seed_leaves()
	mood = _add_layer("leaves", 0.5, 0.14, _paint_leaves, -83)
	_add_fg("fg", 1.3, 1.0, _campus_fg, 50)

## Waffle Night: rain-slick lot, the diner with its yellow header and striped awning, warm windows
## full of people, the tall tile sign, parked cars and reflections on the asphalt.
func _build_waffle() -> void:
	_add_layer("sky", 0.0, 0.0, _waffle_sky, -100)
	_add_layer("treeline", 0.28, 0.08, _waffle_treeline, -95)
	_add_layer("sign", 0.38, 0.1, _waffle_pole_sign, -92)
	_add_layer("diner", 0.42, 0.12, _waffle_diner, -90)
	_add_layer("cars", 0.6, 0.16, _waffle_cars, -80)
	_crowd_layer("crowd_near", 0.82, 0.2, -65, _seed_eyes(1))
	_add_layer("floor", 1.0, 1.0, _waffle_floor, -50)
	_add_layer("bounds", 1.0, 1.0, _paint_bounds, 8)
	_seed_rain()
	mood = _add_layer("rain", 0.72, 0.18, _paint_rain, -62)
	_add_fg("fg", 1.25, 0.7, _waffle_fg, 40)

func _add_layer(n: String, px: float, py: float, painter: Callable, z: int) -> Layer:
	var l := Layer.new()
	l.name = n
	l.painter = painter
	l.z_index = z
	add_child(l)
	layers.append([l, px, py])
	return l

func _add_fg(n: String, px: float, py: float, painter: Callable, z: int) -> void:
	var l := Layer.new()
	l.name = n
	l.painter = painter
	l.z_index = z
	add_child(l)
	fg_layers.append([l, px, py])

func _add_beams() -> void:
	var cols := [PINK, CYAN, AMBER, CYAN, PINK]
	for i in range(5):
		var p := Polygon2D.new()
		p.polygon = PackedVector2Array([Vector2(-14, 0), Vector2(14, 0), Vector2(190, 1250), Vector2(-190, 1250)])
		var c: Color = cols[i]
		var top := Color(c.r, c.g, c.b, 0.0)
		top.a = 0.22
		var bot := Color(c.r, c.g, c.b, 0.0)
		p.vertex_colors = PackedColorArray([top, top, bot, bot])
		var m := CanvasItemMaterial.new()
		m.blend_mode = CanvasItemMaterial.BLEND_MODE_ADD
		p.material = m
		p.z_index = -65
		add_child(p)
		beams.append([p, -1250.0 + i * 620.0, i * 1.7])

const REST := Vector2(0.0, -330.0)   # camera rest position the layers were authored for

func light_for(world_x: float) -> Dictionary:
	## One shared world light at this X. Neighbors blend the same cones; nobody
	## snaps to a different spotlight than the person next to them.
	_pull_music()
	var sdef: Dictionary = StageCat.get_def(stage_id)
	var fill: Color = sdef.get("key", Color(1.22, 1.08, 0.92))
	var rim_fill: Color = sdef.get("rim", Color(1, 1, 1))
	var night := bool(sdef.get("night", false))
	var out := {
		"key_color": fill,
		"rim_color": rim_fill,
		"key_dir": Vector3(0.38, 0.62, 0.68) if not night else Vector3(0.22, 0.48, 0.78),
		"rim_dir": Vector3(-0.48, 0.22, 0.5) if not night else Vector3(-0.22, 0.22, 0.55),
	}
	if beams.is_empty():
		return out
	var cols := [PINK, CYAN, AMBER, CYAN, PINK]
	var wsum := 0.0
	var lx := 0.0
	var key_c := Color(0, 0, 0, 1)
	var rim_c := Color(0, 0, 0, 1)
	for i in range(beams.size()):
		var poly: Polygon2D = beams[i][0]
		var dx: float = poly.position.x - world_x
		var w: float = 1.0 / (1.0 + (dx / 520.0) * (dx / 520.0))
		var c: Color = cols[i % cols.size()]
		key_c += c * w
		lx += dx * w
		wsum += w
		var other: Color = cols[(i + 2) % cols.size()]
		rim_c += other * w
	if wsum <= 0.001:
		return out
	key_c /= wsum
	rim_c /= wsum
	lx /= wsum
	var reach := clampf(wsum / float(maxi(beams.size(), 1)), 0.0, 1.0)
	out["key_color"] = fill.lerp(key_c, 0.42 * reach)
	out["rim_color"] = rim_fill.lerp(rim_c, 0.28 * reach)
	var side := clampf(lx / 720.0, -0.55, 0.55)
	out["key_dir"] = Vector3(side, 0.48, 0.78)
	out["rim_dir"] = Vector3(-side * 0.65, 0.22, 0.58)
	if stage_id == "warehouse":
		_wash_body(out, night)
	return out


func update_camera(cam_pos: Vector2, zoom: float) -> void:
	_pull_music()
	var d := cam_pos - REST
	_cam_dx = d.x
	if is_inside_tree() and zoom > 0.001:
		_view_half = get_viewport_rect().size.x * 0.5 / zoom
	for e in layers:
		var l: Node2D = e[0]
		l.position = Vector2(d.x * (1.0 - float(e[1])), d.y * (1.0 - float(e[2])))
		if l is Layer:
			# Subtle shared base only: the real life is per spectator (_tick_person).
			if l.name == "crowd_near":
				l.position.y -= crowd_pop * 4.0
			elif l.name == "crowd_far":
				l.position.y -= crowd_pop * 2.0
			if stage_id == "warehouse" and (l.name == "crowd_near" or l.name == "crowd_far"):
				var hop := music_beat * (2.0 if l.name == "crowd_near" else 1.2)
				l.position.y -= hop
	for e in fg_layers:
		var l: Layer = e[0]
		l.position = Vector2(d.x * (1.0 - float(e[1])), d.y * (1.0 - float(e[2])))
	for bi in range(beams.size()):
		var b: Array = beams[bi]
		var p: Polygon2D = b[0]
		var par := 0.55
		p.position = Vector2(d.x * (1.0 - par) + float(b[1]), -980.0 + d.y * (1.0 - par))
		var band := _band_of(bi)
		p.rotation = sin(t * 0.6 + float(b[2])) * 0.2 + (float(b[1]) * 0.00004)
		p.rotation += sin(t * 18.0 + float(b[2])) * beam_kick * 0.18
		p.rotation += music_beat * 0.07 * (1.0 if bi % 2 == 0 else -1.0)
		p.scale = Vector2(0.88 + band * 0.32 + music_beat * 0.08, 1.0)
		var pump := 0.72 + band * 0.78 + music_beat * 0.42
		var lit := Color(1, 1, 1).lerp(floor_col, clampf(beam_kick, 0.0, 1.0))
		lit = Color(lit.r * pump, lit.g * pump, lit.b * pump, 1.0)
		p.modulate = lit
	_redraw_lights()

func _process(delta: float) -> void:
	t += delta
	_pull_music()
	crowd_pop = maxf(0.0, crowd_pop - delta * 1.7)
	floor_flash = maxf(0.0, floor_flash - delta * 1.25)
	floor_glow = floor_flash
	beam_kick = maxf(0.0, beam_kick - delta * 1.45)
	if floor_react != null:
		floor_react.queue_redraw()
	_tick_mood(delta)
	_tick_life(delta)
	_redraw_lights()

func _add_floor_react() -> void:
	var flash := FloorReact.new()
	flash.stage = self
	flash.name = "floor_react"
	flash.z_index = -40
	add_child(flash)
	floor_react = flash

class FloorReact extends Node2D:
	var stage: Stage
	func _draw() -> void:
		if stage == null or stage.floor_flash <= 0.02:
			return
		var a := stage.floor_flash
		var c: Color = stage.floor_col
		draw_rect(Rect2(-2800, -36, 5600, 150), Color(c.r, c.g, c.b, 0.2 * a))
		draw_rect(Rect2(-2800, -8, 5600, 14), Color(1, 1, 1, 0.28 * a))

# --------------------------------------------------------------------------------------------
## Tests and the music bus both land here. Off-tree, the stored levels stay as set.
func set_music(low: float, mid: float, high: float, beat: float) -> void:
	music_low = low
	music_mid = mid
	music_high = high
	music_beat = beat

func _pull_music() -> void:
	if not is_inside_tree():
		return
	if _tap == null or not is_instance_valid(_tap):
		_tap = get_tree().get_first_node_in_group("music_tap")
	if _tap == null:
		return
	music_low = float(_tap.get("music_low"))
	music_mid = float(_tap.get("music_mid"))
	music_high = float(_tap.get("music_high"))
	music_beat = float(_tap.get("music_beat"))

func _band_of(i: int) -> float:
	if i % 3 == 1:
		return music_mid
	if i % 3 == 2:
		return music_high
	return music_low

func _night() -> bool:
	return bool(_photo_def.get("night", false))

## 0 when the track is quiet, up to 1 on the band that fixture listens to.
func _lamp_amp(band: int) -> float:
	var e := _band_of(band)
	var kick := 0.7 if band == 0 else 0.28
	var g := 1.0 if _night() else 0.4
	return clampf((e * 0.62 + music_beat * kick) * g, 0.0, 1.0)

func _wash_body(out: Dictionary, night: bool) -> void:
	var g := 1.0 if night else 0.35
	var wash := 1.0 + (music_low * 0.16 + music_beat * 0.1) * g
	var key: Color = out["key_color"]
	var rim: Color = out["rim_color"]
	out["key_color"] = Color(key.r * wash, key.g * wash, key.b * wash, key.a)
	out["rim_color"] = Color(rim.r * wash, rim.g * wash, rim.b * wash, rim.a)

func _lamp(bag: Array, kind: String, a: Vector2, b: Vector2, col: Color, band: int, w: float = 8.0) -> void:
	bag.append({"k": kind, "a": a, "b": b, "c": col, "band": band, "w": w})

func _mount_lights(px: float, py: float) -> void:
	if not wall_lamps.is_empty():
		wall_light_layer = _add_layer("lights_wall", px, py, _paint_lamps.bind(wall_lamps), -88)
		_add_blend(wall_light_layer)
	if not floor_lamps.is_empty():
		floor_light_layer = _add_layer("lights_floor", 1.0, 1.0, _paint_lamps.bind(floor_lamps), -48)
		_add_blend(floor_light_layer)

func _add_blend(l: CanvasItem) -> void:
	var m := CanvasItemMaterial.new()
	m.blend_mode = CanvasItemMaterial.BLEND_MODE_ADD
	l.material = m

func _redraw_lights() -> void:
	if wall_light_layer != null:
		wall_light_layer.queue_redraw()
	if floor_light_layer != null:
		floor_light_layer.queue_redraw()

func _paint_lamps(n: Node2D, lamps: Array) -> void:
	for L in lamps:
		var amp := _lamp_amp(int(L["band"]))
		if amp < 0.03:
			continue
		var col: Color = L["c"]
		var a := col.a * amp
		var ink := Color(col.r, col.g, col.b, a)
		match String(L["k"]):
			"line":
				var width := float(L["w"])
				n.draw_line(L["a"], L["b"], Color(col.r, col.g, col.b, a * 0.35), width * (2.2 + amp))
				n.draw_line(L["a"], L["b"], ink, width)
			"rect":
				n.draw_rect(Rect2(L["a"], L["b"]), ink)
			"glow", "pool":
				_soft_glow(n, L["a"], L["b"] * (0.82 + amp * 0.28), Color(col.r, col.g, col.b, a), 6)

func _lamps_warehouse() -> void:
	_lamp(wall_lamps, "glow", Vector2(0, -620), Vector2(620, 200), Color(PINK.r, PINK.g, PINK.b, 0.34), 0)
	_lamp(wall_lamps, "line", Vector2(-560, -705), Vector2(-560, -450), Color(CYAN.r, CYAN.g, CYAN.b, 0.7), 2, 8.0)
	_lamp(wall_lamps, "line", Vector2(560, -705), Vector2(560, -450), Color(CYAN.r, CYAN.g, CYAN.b, 0.7), 1, 8.0)
	_lamp(wall_lamps, "line", Vector2(-1700, -520), Vector2(-1300, -520), Color(AMBER.r, AMBER.g, AMBER.b, 0.65), 0, 8.0)
	_lamp(wall_lamps, "line", Vector2(1300, -520), Vector2(1700, -520), Color(AMBER.r, AMBER.g, AMBER.b, 0.65), 1, 8.0)
	_lamp(wall_lamps, "line", Vector2(-2200, -300), Vector2(-1700, -300), Color(PINK.r, PINK.g, PINK.b, 0.6), 2, 7.0)
	_lamp(wall_lamps, "line", Vector2(1700, -300), Vector2(2200, -300), Color(CYAN.r, CYAN.g, CYAN.b, 0.6), 0, 7.0)
	_lamp(wall_lamps, "glow", Vector2(-1500, -420), Vector2(160, 120), Color(CYAN.r, CYAN.g, CYAN.b, 0.28), 0)
	_lamp(wall_lamps, "glow", Vector2(1500, -420), Vector2(160, 120), Color(PINK.r, PINK.g, PINK.b, 0.28), 0)
	for p in [[-1100.0, PINK], [-350.0, CYAN], [450.0, AMBER], [1200.0, PINK]]:
		var c: Color = p[1]
		_lamp(floor_lamps, "pool", Vector2(p[0], 70), Vector2(420, 48), Color(c.r, c.g, c.b, 0.22), 0)

## Civic: three small flags on the poles, moving on a slow breeze. Not the music.
func _paint_flags(n: Node2D) -> void:
	var poles := [
		[-520.0, 980.0, Color(0.72, 0.2, 0.18, 0.62)],
		[0.0, 1140.0, Color(0.86, 0.84, 0.78, 0.55)],
		[520.0, 980.0, Color(0.2, 0.3, 0.48, 0.58)],
	]
	for i in range(poles.size()):
		var bx: float = poles[i][0]
		var h: float = poles[i][1]
		var cloth: Color = poles[i][2]
		var top := Vector2(bx + 6.0, -120.0 - h)
		var wave := sin(t * 0.8 + float(i) * 1.4) * 8.0 + sin(t * 7.0 + float(i) * 2.1) * gust * 9.0
		var flap := sin(t * 1.15 + float(i) * 0.7) * 5.0 + sin(t * 9.0 + float(i)) * gust * 7.0
		var tip := top + Vector2(70.0, 14.0 + wave)
		var foot := top + Vector2(62.0, 40.0 + flap)
		n.draw_colored_polygon(PackedVector2Array([top, tip, foot, top + Vector2(2.0, 18.0)]), cloth)

func _seed_leaves() -> void:
	leaves.clear()
	var r := RandomNumberGenerator.new()
	r.seed = 77
	for i in range(7):
		var x := r.randf_range(1550.0, 2680.0)
		var y := r.randf_range(-640.0, -200.0)
		leaves.append({
			"x": x, "y": y, "home_x": x,
			"vx": r.randf_range(-16.0, -6.0),
			"vy": r.randf_range(14.0, 28.0),
			"sz": r.randf_range(5.0, 8.0),
			"spin": r.randf() * TAU,
		})

## Campus: a few leaves drifting out of the trees on the right. They stay over there.
func _paint_leaves(n: Node2D) -> void:
	for L in leaves:
		var c := Vector2(float(L["x"]), float(L["y"]))
		var ang := float(L["spin"])
		var sz := float(L["sz"])
		var dir := Vector2(cos(ang), sin(ang) * 0.4)
		var side := Vector2(-dir.y, dir.x)
		n.draw_colored_polygon(PackedVector2Array([
			c - dir * sz * 0.4, c + dir * sz, c + side * sz * 0.45,
		]), Color(0.24, 0.4, 0.18, 0.38))

func _seed_rain(count: int = 16) -> void:
	rain.clear()
	var r := RandomNumberGenerator.new()
	r.seed = 19
	for i in range(count):
		rain.append({
			"x": r.randf_range(-2800.0, 2800.0),
			"y": r.randf_range(-1500.0, 360.0),
			"len": r.randf_range(12.0, 22.0),
			"vy": r.randf_range(340.0, 480.0),
		})

## Waffle Night: a light rain over the lot. Thin, sparse, behind the fight.
func _paint_rain(n: Node2D) -> void:
	for R in rain:
		var a := Vector2(float(R["x"]), float(R["y"]))
		var b := a + Vector2(-7.0, float(R["len"]))
		n.draw_line(a, b, Color(0.72, 0.8, 0.9, 0.16), 1.15)

func _tick_mood(delta: float) -> void:
	if stage_id == "campus_court":
		for L in leaves:
			L["x"] = float(L["x"]) + float(L["vx"]) * (1.0 + gust * 3.0) * delta
			L["y"] = float(L["y"]) + float(L["vy"]) * (1.0 + gust * 1.5) * delta
			L["spin"] = float(L["spin"]) + delta * (0.5 + gust * 4.0)
			if float(L["y"]) > -60.0 or float(L["x"]) < 1200.0:
				L["x"] = float(L["home_x"])
				L["y"] = -680.0
	elif stage_id == "waffle_night" or stage_id == "neon_alley" or stage_id == "bus_terminal":
		for R in rain:
			R["y"] = float(R["y"]) + float(R["vy"]) * delta
			R["x"] = float(R["x"]) - 28.0 * delta
			if float(R["y"]) > 420.0:
				R["y"] = -1500.0
				R["x"] = rng.randf_range(-2800.0, 2800.0)
	if mood != null:
		mood.queue_redraw()
	for al in anim_layers:
		(al as CanvasItem).queue_redraw()

func _grad_rect(n: CanvasItem, x1: float, y1: float, x2: float, y2: float, top: Color, bot: Color) -> void:
	var pts := PackedVector2Array([Vector2(x1, y1), Vector2(x2, y1), Vector2(x2, y2), Vector2(x1, y2)])
	var cols := PackedColorArray([top, top, bot, bot])
	n.draw_polygon(pts, cols)

func _paint_sky(n: Node2D) -> void:
	_grad_rect(n, -3400, -2200, 3400, 1200, Color(0.05, 0.04, 0.13), Color(0.3, 0.08, 0.28))

func _paint_wall(n: Node2D) -> void:
	var r := RandomNumberGenerator.new()
	r.seed = 7
	var x0 := -2600.0
	var x1 := 2600.0
	var top := -1150.0
	var base := -120.0
	_grad_rect(n, x0, top, x1, base, Color(0.14, 0.1, 0.22), Color(0.5, 0.26, 0.34))
	# bricks
	var row := 0
	var y := top
	while y < base:
		var h := 34.0
		var off := 0.0 if row % 2 == 0 else 60.0
		var x := x0 - off
		while x < x1:
			var w := 120.0
			var shade := r.randf_range(-0.03, 0.05)
			var c := Color(0.3 + shade, 0.16 + shade, 0.2 + shade, 0.5)
			n.draw_rect(Rect2(x + 2, y + 2, w - 4, h - 4), c)
			x += w
		y += h
		row += 1
	# big graffiti blocks
	var walls := [
		[-1900.0, -900.0, 520.0, 360.0, Color(0.9, 0.2, 0.5, 0.65)],
		[-1100.0, -820.0, 430.0, 300.0, Color(0.1, 0.8, 0.9, 0.55)],
		[900.0, -880.0, 560.0, 380.0, Color(1.0, 0.7, 0.1, 0.55)],
		[1700.0, -800.0, 420.0, 330.0, Color(0.7, 0.2, 0.9, 0.6)],
	]
	for w in walls:
		var rc := Rect2(w[0], w[1], w[2], w[3])
		var pts := PackedVector2Array([rc.position + Vector2(20, 0), rc.position + Vector2(rc.size.x, 30),
			rc.position + Vector2(rc.size.x - 25, rc.size.y), rc.position + Vector2(0, rc.size.y - 30)])
		n.draw_colored_polygon(pts, w[4])
		# spray streaks
		for i in range(14):
			var sx: float = rc.position.x + r.randf_range(10, rc.size.x - 10)
			var sy: float = rc.position.y + r.randf_range(10, rc.size.y - 10)
			var c2 := Color(1, 1, 1, 0.14)
			n.draw_line(Vector2(sx, sy), Vector2(sx + r.randf_range(-60, 60), sy + r.randf_range(30, 120)), c2, 3.0)
	# windows with city glow
	for i in range(-4, 5):
		var wx := i * 520.0 - 120.0
		n.draw_rect(Rect2(wx, -1040, 240, 150), Color(0.03, 0.04, 0.08))
		n.draw_rect(Rect2(wx + 8, -1032, 224, 134), Color(0.15, 0.3, 0.55, 0.5))
		for k in range(8):
			n.draw_rect(Rect2(wx + 14 + k * 26, -1020 + r.randi_range(0, 3) * 30, 14, 20), Color(1.6, 1.3, 0.6, 0.35))
		n.draw_line(Vector2(wx + 120, -1040), Vector2(wx + 120, -890), Color(0, 0, 0, 0.7), 6.0)
	# warm haze behind the crowd so silhouettes read
	_grad_rect(n, x0, -520, x1, base, Color(1.0, 0.45, 0.3, 0.0), Color(1.6, 0.7, 0.45, 0.55))
	# pipes + cables
	n.draw_line(Vector2(x0, -1100), Vector2(x1, -1100), Color(0.04, 0.04, 0.06), 28.0)
	n.draw_line(Vector2(x0, -1070), Vector2(x1, -1070), Color(0.25, 0.1, 0.16, 0.8), 6.0)
	# neon sign
	var font := ThemeDB.fallback_font
	var sign_c := PINK
	for ox in [-3, 3]:
		for oy in [-3, 3]:
			n.draw_string(font, Vector2(-520 + ox, -640 + oy), "SYNDICATE", HORIZONTAL_ALIGNMENT_CENTER, 1040, 210,
				Color(sign_c.r * 0.5, sign_c.g * 0.5, sign_c.b * 0.5, 0.6))
	n.draw_string(font, Vector2(-520, -640), "SYNDICATE", HORIZONTAL_ALIGNMENT_CENTER, 1040, 210, sign_c)
	n.draw_string(font, Vector2(-300, -540), "FIGHT  CLUB", HORIZONTAL_ALIGNMENT_CENTER, 600, 84, CYAN)
	# neon tubes
	n.draw_line(Vector2(-560, -705), Vector2(-560, -450), CYAN, 8.0)
	n.draw_line(Vector2(560, -705), Vector2(560, -450), CYAN, 8.0)
	n.draw_line(Vector2(-1700, -520), Vector2(-1300, -520), AMBER, 8.0)
	n.draw_line(Vector2(1300, -520), Vector2(1700, -520), AMBER, 8.0)
	n.draw_line(Vector2(-2200, -300), Vector2(-1700, -300), PINK, 7.0)
	n.draw_line(Vector2(1700, -300), Vector2(2200, -300), CYAN, 7.0)
	# speaker stacks
	for sx in [-1500.0, 1500.0]:
		for k in range(3):
			var by := base - 20.0 - k * 150.0
			n.draw_rect(Rect2(sx - 90, by - 140, 180, 140), Color(0.03, 0.03, 0.04))
			n.draw_circle(Vector2(sx, by - 70), 54.0, Color(0.1, 0.1, 0.12))
			n.draw_circle(Vector2(sx, by - 70), 28.0, Color(0.05, 0.05, 0.06))
			n.draw_arc(Vector2(sx, by - 70), 54.0, 0.0, TAU, 40, Color(0.35, 0.35, 0.4), 3.0)

func _paint_ropes(n: Node2D) -> void:
	var ropes := [[-205.0, Color(0.8, 0.8, 0.85)], [-150.0, Color(0.9, 0.12, 0.2)], [-95.0, Color(0.15, 0.4, 0.95)]]
	for r in ropes:
		var c: Color = r[1]
		n.draw_line(Vector2(-2800, r[0]), Vector2(2800, r[0]), Color(0, 0, 0, 0.6), 12.0)
		n.draw_line(Vector2(-2800, r[0] - 2), Vector2(2800, r[0] - 2), c, 7.0)
		n.draw_line(Vector2(-2800, r[0] - 4), Vector2(2800, r[0] - 4), Color(1, 1, 1, 0.25), 2.0)
	var x := -2800.0
	while x <= 2800.0:
		n.draw_rect(Rect2(x - 12, -240, 24, 200), Color(0.07, 0.07, 0.09))
		n.draw_rect(Rect2(x - 12, -240, 6, 200), Color(0.3, 0.3, 0.35))
		n.draw_circle(Vector2(x, -246), 16.0, Color(0.12, 0.12, 0.15))
		x += 520.0

func _paint_floor(n: Node2D) -> void:
	var y0 := -110.0
	_grad_rect(n, -3200, y0, 3200, 700, Color(0.36, 0.26, 0.28), Color(0.07, 0.06, 0.08))
	# perspective boards
	var vx := 0.0
	var vy := -900.0
	var i := -40
	while i <= 40:
		var bx := float(i) * 210.0
		var top_x := lerpf(vx, bx, (y0 - vy) / (700.0 - vy))
		n.draw_line(Vector2(top_x, y0), Vector2(bx, 700.0), Color(0, 0, 0, 0.35), 3.0)
		i += 1
	var yy := y0
	var step := 18.0
	while yy < 700.0:
		var a := 0.1 + (yy - y0) / 900.0
		n.draw_line(Vector2(-3200, yy), Vector2(3200, yy), Color(0, 0, 0, a * 0.5), 2.0)
		yy += step
		step *= 1.16
	# the fight line (feet) + hazard edge
	n.draw_line(Vector2(-3200, 0), Vector2(3200, 0), Color(1.0, 0.7, 0.2, 0.12), 3.0)
	# colored light pools
	var pools := [[-1100.0, PINK], [-350.0, CYAN], [450.0, AMBER], [1200.0, PINK]]
	for p in pools:
		var c: Color = p[1]
		for k in range(10):
			var f := 1.0 - float(k) / 10.0
			_ellipse(n, Vector2(p[0], 60), Vector2(460.0 * f + 40.0, 46.0 * f + 8.0), Color(c.r, c.g, c.b, 0.0075))
	# hazard stripes sit on the exact walk limit (STAGE_HALF - 60)
	var wall := float(MatchSim.STAGE_HALF - 60)
	for sx in [-wall, wall]:
		for k in range(8):
			var xx: float = sx + (k - 4) * 14.0
			n.draw_line(Vector2(xx, 2), Vector2(xx + 10.0, 22), Color(1.2, 0.9, 0.1, 0.5), 5.0)

func _paint_bounds(n: Node2D) -> void:
	var wall := float(MatchSim.STAGE_HALF - 60)
	_side_fade(n, -wall, -4200.0)
	_side_fade(n, wall, 4200.0)

func _side_fade(n: Node2D, inner: float, outer: float) -> void:
	var y0 := -2200.0
	var y1 := 900.0
	var dir := 1.0 if outer > inner else -1.0
	var edge := Color(0.0, 0.0, 0.0, 0.62)
	var mid := Color(0.0, 0.0, 0.0, 0.28)
	var clear := Color(0.0, 0.0, 0.0, 0.0)
	var blend := 240.0
	var mid_x := inner + dir * blend
	n.draw_polygon(
		PackedVector2Array([Vector2(outer, y0), Vector2(mid_x, y0), Vector2(mid_x, y1), Vector2(outer, y1)]),
		PackedColorArray([edge, mid, mid, edge]))
	n.draw_polygon(
		PackedVector2Array([Vector2(mid_x, y0), Vector2(inner, y0), Vector2(inner, y1), Vector2(mid_x, y1)]),
		PackedColorArray([mid, clear, clear, mid]))

# ============================================================================================
# Shared painting helpers for the photo-inspired arenas
# ============================================================================================
func _soft_glow(n: Node2D, c: Vector2, r: Vector2, col: Color, steps: int = 8) -> void:
	for k in range(steps):
		var f := 1.0 - float(k) / float(steps)
		_ellipse(n, c, Vector2(r.x * f, r.y * f), Color(col.r, col.g, col.b, col.a / float(steps)))

func _floor_joints(n: Node2D, y0: float, y1: float, col: Color, spacing: float, step0: float, growth: float) -> void:
	var vy := -900.0
	var i := -36
	while i <= 36:
		var bx := float(i) * spacing
		var top_x := lerpf(0.0, bx, (y0 - vy) / (y1 - vy))
		n.draw_line(Vector2(top_x, y0), Vector2(bx, y1), col, 2.0)
		i += 1
	var yy := y0
	var step := step0
	while yy < y1:
		n.draw_line(Vector2(-3400, yy), Vector2(3400, yy), col, 1.5)
		yy += step
		step *= growth

func _palm(n: Node2D, base: Vector2, h: float, lean: float, trunk: Color, frond: Color, frond_len: float, seed: int) -> void:
	var r := RandomNumberGenerator.new()
	r.seed = seed
	var segs := 8
	var prev := base
	for i in range(1, segs + 1):
		var f := float(i) / float(segs)
		var p := base + Vector2(lean * f * f * h * 0.4, -h * f)
		n.draw_line(prev, p, trunk, lerpf(h * 0.075, h * 0.04, f))
		if i % 2 == 0:
			n.draw_line(prev, p, trunk.darkened(0.25), lerpf(h * 0.075, h * 0.04, f) * 0.35)
		prev = p
	var crown := prev
	for i in range(12):
		var a := -PI * 0.5 + (float(i) - 5.5) * 0.3 + r.randf_range(-0.08, 0.08)
		var len := frond_len * r.randf_range(0.78, 1.1)
		var dir := Vector2(cos(a), sin(a))
		var tip := crown + dir * len + Vector2(0, len * 0.5)
		var mid := crown + dir * len * 0.55 + Vector2(0, len * 0.1)
		var perp := dir.orthogonal() * (len * 0.1)
		n.draw_colored_polygon(PackedVector2Array([crown, mid + perp, tip, mid - perp]), frond.darkened(r.randf_range(0.0, 0.3)))
	n.draw_circle(crown + Vector2(0, 10), h * 0.035, trunk.darkened(0.35))

func _tree(n: Node2D, base: Vector2, trunk_h: float, canopy_r: float, dark: Color, light: Color, seed: int, sun_dir: float = 1.0) -> void:
	var r := RandomNumberGenerator.new()
	r.seed = seed
	var tw := canopy_r * 0.16
	n.draw_colored_polygon(PackedVector2Array([base + Vector2(-tw, 0), base + Vector2(tw, 0),
		base + Vector2(tw * 0.6, -trunk_h), base + Vector2(-tw * 0.6, -trunk_h)]), Color(0.22, 0.16, 0.12))
	var c := base + Vector2(0, -trunk_h - canopy_r * 0.55)
	for k in range(9):
		var off := Vector2(r.randf_range(-canopy_r * 0.9, canopy_r * 0.9), r.randf_range(-canopy_r * 0.6, canopy_r * 0.45))
		var rr := canopy_r * r.randf_range(0.45, 0.75)
		n.draw_circle(c + off, rr, dark.darkened(r.randf_range(0.0, 0.2)))
		n.draw_circle(c + off + Vector2(sun_dir * rr * 0.3, -rr * 0.25), rr * 0.72, light.darkened(r.randf_range(0.0, 0.2)))

func _car(n: Node2D, x: float, base_y: float, w: float, h: float, body: Color, suv: bool) -> void:
	var roof_h := h * (0.6 if suv else 0.45)
	var top := base_y - h * 0.5
	n.draw_rect(Rect2(x - w * 0.5, top, w, h * 0.5 - 6.0), body)
	var cabin := PackedVector2Array([Vector2(x - w * 0.34, top), Vector2(x - w * 0.24, top - roof_h),
		Vector2(x + w * 0.3, top - roof_h), Vector2(x + w * 0.42, top)])
	n.draw_colored_polygon(cabin, body)
	var win := PackedVector2Array([Vector2(x - w * 0.3, top - 4), Vector2(x - w * 0.21, top - roof_h + 8),
		Vector2(x + w * 0.27, top - roof_h + 8), Vector2(x + w * 0.37, top - 4)])
	n.draw_colored_polygon(win, Color(0.18, 0.26, 0.4, 0.95))
	n.draw_line(Vector2(x + w * 0.03, top - 4), Vector2(x + w * 0.03, top - roof_h + 8), body.darkened(0.3), 5.0)
	for wx in [x - w * 0.3, x + w * 0.3]:
		n.draw_circle(Vector2(wx, base_y - 4), h * 0.17, Color(0.03, 0.03, 0.04))
		n.draw_circle(Vector2(wx, base_y - 4), h * 0.08, Color(0.32, 0.32, 0.36))
	n.draw_rect(Rect2(x + w * 0.5 - 16, top + 10, 16, 12), Color(1.9, 0.2, 0.2))
	n.draw_rect(Rect2(x - w * 0.5, top + 10, 16, 12), Color(1.6, 1.5, 1.1))
	n.draw_line(Vector2(x - w * 0.46, top + 2), Vector2(x + w * 0.46, top + 2), Color(1, 1, 1, 0.25), 3.0)

func _sil_person(n: Node2D, x: float, base_y: float, h: float, col: Color) -> void:
	var head := h * 0.16
	n.draw_colored_polygon(PackedVector2Array([Vector2(x - h * 0.22, base_y), Vector2(x - h * 0.2, base_y - h * 0.62),
		Vector2(x - h * 0.08, base_y - h * 0.72), Vector2(x + h * 0.08, base_y - h * 0.72),
		Vector2(x + h * 0.2, base_y - h * 0.62), Vector2(x + h * 0.22, base_y)]), col)
	n.draw_circle(Vector2(x, base_y - h * 0.72 - head * 0.85), head, col)

# ---------------------------------------------------------------- Civic Plaza ---------------
func _civic_sky(n: Node2D) -> void:
	_grad_rect(n, -3600, -2400, 3600, -700, Color(0.16, 0.42, 0.92), Color(0.42, 0.66, 0.97))
	_grad_rect(n, -3600, -700, 3600, 300, Color(0.42, 0.66, 0.97), Color(0.74, 0.86, 0.99))
	_soft_glow(n, Vector2(1500, -1700), Vector2(900, 700), Color(1.6, 1.5, 1.2, 0.5), 10)
	for c in [[-2000.0, -1500.0, 420.0, 70.0], [-900.0, -1750.0, 300.0, 50.0], [800.0, -1350.0, 500.0, 60.0]]:
		_ellipse(n, Vector2(c[0], c[1]), Vector2(c[2], c[3]), Color(1, 1, 1, 0.5))
		_ellipse(n, Vector2(c[0] + c[2] * 0.3, c[1] - c[3] * 0.6), Vector2(c[2] * 0.55, c[3] * 0.9), Color(1, 1, 1, 0.6))

func _civic_far_palms(n: Node2D) -> void:
	var trunk := Color(0.5, 0.42, 0.34)
	var frond := Color(0.22, 0.46, 0.2)
	_palm(n, Vector2(-2350, -520), 620.0, -0.3, trunk, frond, 240.0, 1)
	_palm(n, Vector2(-2000, -520), 540.0, 0.2, trunk, frond, 210.0, 2)
	_palm(n, Vector2(-250, -520), 580.0, 0.1, trunk, frond, 230.0, 3)
	_palm(n, Vector2(180, -520), 640.0, -0.15, trunk, frond, 250.0, 4)
	_palm(n, Vector2(2150, -520), 600.0, 0.3, trunk, frond, 240.0, 5)
	_palm(n, Vector2(2500, -520), 500.0, -0.2, trunk, frond, 200.0, 6)

func _civic_building(n: Node2D) -> void:
	var x0 := -2800.0
	var x1 := 2800.0
	var top := -560.0
	var base := -120.0
	# walls (sun from upper right → left side a touch warmer/darker)
	_grad_rect(n, x0, top, x1, base, Color(0.92, 0.9, 0.85), Color(0.8, 0.78, 0.73))
	# low pitched roof slab + fascia
	n.draw_colored_polygon(PackedVector2Array([Vector2(x0, top), Vector2(x1, top), Vector2(x1, top - 70), Vector2(x0, top - 70)]), Color(0.55, 0.56, 0.6))
	n.draw_colored_polygon(PackedVector2Array([Vector2(x0, top - 70), Vector2(x1, top - 70), Vector2(x1 - 200, top - 130), Vector2(x0 + 200, top - 130)]), Color(0.68, 0.69, 0.72))
	n.draw_line(Vector2(x0, top), Vector2(x1, top), Color(0.35, 0.36, 0.4), 6.0)
	# central gable
	n.draw_colored_polygon(PackedVector2Array([Vector2(-760, top - 60), Vector2(760, top - 60), Vector2(0, -880)]), Color(0.9, 0.89, 0.85))
	n.draw_colored_polygon(PackedVector2Array([Vector2(-800, top - 50), Vector2(0, -900), Vector2(0, -860), Vector2(-740, top - 60)]), Color(0.48, 0.49, 0.54))
	n.draw_colored_polygon(PackedVector2Array([Vector2(800, top - 50), Vector2(0, -900), Vector2(0, -860), Vector2(740, top - 60)]), Color(0.72, 0.73, 0.77))
	n.draw_colored_polygon(PackedVector2Array([Vector2(-700, top - 60), Vector2(-180, top - 60), Vector2(-180, -800)]), Color(0.0, 0.0, 0.0, 0.08))
	# gable windows with dark blue awnings
	for wx in [-420.0, -140.0, 140.0]:
		n.draw_rect(Rect2(wx, -530, 200, 120), Color(0.12, 0.16, 0.24))
		n.draw_rect(Rect2(wx + 8, -522, 184, 104), Color(0.3, 0.42, 0.62, 0.9))
		n.draw_line(Vector2(wx + 100, -530), Vector2(wx + 100, -410), Color(0.05, 0.06, 0.1), 4.0)
		n.draw_colored_polygon(PackedVector2Array([Vector2(wx - 14, -560), Vector2(wx + 214, -560), Vector2(wx + 232, -520), Vector2(wx - 32, -520)]), Color(0.12, 0.18, 0.3))
		n.draw_colored_polygon(PackedVector2Array([Vector2(wx - 32, -520), Vector2(wx + 232, -520), Vector2(wx + 232, -505), Vector2(wx - 32, -505)]), Color(0.08, 0.12, 0.2))
	# shaded entrance alcoves either side
	for sx in [-1.0, 1.0]:
		var ax: float = sx * 1250.0
		var r := Rect2(ax - 380, -520, 760, 400)
		_grad_rect(n, r.position.x, r.position.y, r.end.x, r.end.y, Color(0.22, 0.22, 0.26), Color(0.3, 0.3, 0.33))
		n.draw_rect(Rect2(ax - 130, -470, 260, 350), Color(0.1, 0.14, 0.2))
		n.draw_rect(Rect2(ax - 122, -462, 118, 334), Color(0.26, 0.38, 0.55, 0.85))
		n.draw_rect(Rect2(ax + 4, -462, 118, 334), Color(0.26, 0.38, 0.55, 0.85))
		n.draw_rect(Rect2(ax - 380, -520, 760, 26), Color(0.16, 0.16, 0.19))
		# benches in the shade
		for bx in [ax - 300.0, ax + 170.0]:
			n.draw_rect(Rect2(bx, -230, 130, 14), Color(0.05, 0.05, 0.06))
			n.draw_rect(Rect2(bx, -270, 130, 12), Color(0.05, 0.05, 0.06))
			n.draw_rect(Rect2(bx + 8, -216, 10, 90), Color(0.05, 0.05, 0.06))
			n.draw_rect(Rect2(bx + 112, -216, 10, 90), Color(0.05, 0.05, 0.06))
		# pilasters
		n.draw_rect(Rect2(ax - 420, -560, 40, 440), Color(0.84, 0.82, 0.78))
		n.draw_rect(Rect2(ax + 380, -560, 40, 440), Color(0.96, 0.95, 0.9))
	# ground-floor shadow line and wall base
	_grad_rect(n, x0, base - 60, x1, base, Color(0.0, 0.0, 0.0, 0.0), Color(0.0, 0.0, 0.0, 0.25))
	# trash cans + bollards along the wall
	for cx in [-2000.0, -800.0, 800.0, 2000.0]:
		n.draw_rect(Rect2(cx - 32, -230, 64, 110), Color(0.07, 0.07, 0.08))
		_ellipse(n, Vector2(cx, -230), Vector2(32, 10), Color(0.12, 0.12, 0.14))
	for bx in [-1750.0, -1650.0, 1650.0, 1750.0]:
		n.draw_circle(Vector2(bx, -170), 38.0, Color(0.95, 0.95, 0.93))
		n.draw_circle(Vector2(bx - 10, -182), 16.0, Color(1.1, 1.1, 1.08))

func _civic_planter(n: Node2D) -> void:
	var r := RandomNumberGenerator.new()
	r.seed = 77
	_grad_rect(n, -640, -270, 640, -130, Color(0.78, 0.76, 0.7), Color(0.62, 0.6, 0.55))
	n.draw_rect(Rect2(-650, -282, 1300, 16), Color(0.86, 0.85, 0.8))
	n.draw_colored_polygon(PackedVector2Array([Vector2(-640, -270), Vector2(-640, -130), Vector2(-560, -130), Vector2(-560, -270)]), Color(0.0, 0.0, 0.0, 0.12))
	for i in range(18):
		var bx := r.randf_range(-600.0, 600.0)
		var br := r.randf_range(45.0, 85.0)
		n.draw_circle(Vector2(bx, -300 + r.randf_range(-30, 10)), br, Color(0.14, 0.36, 0.14).darkened(r.randf_range(0, 0.25)))
		n.draw_circle(Vector2(bx + br * 0.3, -316 + r.randf_range(-30, 10)), br * 0.66, Color(0.3, 0.58, 0.22).darkened(r.randf_range(0, 0.2)))
	_palm(n, Vector2(-320, -300), 300.0, 0.15, Color(0.5, 0.42, 0.34), Color(0.26, 0.52, 0.22), 150.0, 11)
	_palm(n, Vector2(240, -300), 340.0, -0.2, Color(0.5, 0.42, 0.34), Color(0.26, 0.52, 0.22), 160.0, 12)
	# A-frame sidewalk signs
	for sx in [-830.0, 830.0]:
		n.draw_colored_polygon(PackedVector2Array([Vector2(sx - 46, -130), Vector2(sx + 46, -130), Vector2(sx + 6, -250), Vector2(sx - 6, -250)]), Color(0.96, 0.96, 0.94))
		n.draw_rect(Rect2(sx - 30, -225, 60, 60), Color(0.2, 0.3, 0.5, 0.6))

func _civic_poles(n: Node2D) -> void:
	var poles := [[-520.0, 980.0], [0.0, 1140.0], [520.0, 980.0]]
	for p in poles:
		var bx: float = p[0]
		var h: float = p[1]
		# long shadow on the plaza (sun upper right → shadow lower left)
		n.draw_colored_polygon(PackedVector2Array([Vector2(bx - 8, -100), Vector2(bx + 8, -100), Vector2(bx - 820 + 8, 330), Vector2(bx - 820 - 8, 330)]), Color(0.0, 0.0, 0.0, 0.28))
	for p in poles:
		var bx: float = p[0]
		var h: float = p[1]
		n.draw_rect(Rect2(bx - 34, -122, 68, 20), Color(0.6, 0.6, 0.62))
		n.draw_line(Vector2(bx, -120), Vector2(bx, -120 - h), Color(0.72, 0.74, 0.78), 14.0)
		n.draw_line(Vector2(bx - 3, -120), Vector2(bx - 3, -120 - h), Color(1.05, 1.05, 1.08), 4.0)
		n.draw_circle(Vector2(bx, -126 - h), 17.0, Color(0.9, 0.9, 0.86))
		n.draw_circle(Vector2(bx - 5, -131 - h), 7.0, Color(1.3, 1.3, 1.2))
		# halyard
		n.draw_line(Vector2(bx + 8, -120 - h + 20), Vector2(bx + 8, -300), Color(0.85, 0.85, 0.85, 0.6), 1.5)

func _civic_floor(n: Node2D) -> void:
	var y0 := -130.0
	_grad_rect(n, -3400, y0, 3400, 700, Color(0.84, 0.82, 0.77), Color(0.52, 0.5, 0.47))
	_floor_joints(n, y0, 700.0, Color(0.0, 0.0, 0.0, 0.1), 240.0, 24.0, 1.16)
	# tree shadows drifting in from the left palms
	n.draw_colored_polygon(PackedVector2Array([Vector2(-3000, -40), Vector2(-1700, -60), Vector2(-1500, 120), Vector2(-2600, 260), Vector2(-3200, 160)]), Color(0.0, 0.0, 0.0, 0.2))
	n.draw_colored_polygon(PackedVector2Array([Vector2(2200, -60), Vector2(3200, -40), Vector2(3400, 200), Vector2(2400, 180)]), Color(0.0, 0.0, 0.0, 0.14))
	# sun-bleached highlight band and the fight line
	_grad_rect(n, -3400, 20, 3400, 140, Color(1, 1, 1, 0.0), Color(1, 1, 1, 0.08))
	n.draw_line(Vector2(-3400, 0), Vector2(3400, 0), Color(0.0, 0.0, 0.0, 0.12), 3.0)

func _civic_fg(n: Node2D) -> void:
	var frond := Color(0.08, 0.2, 0.08)
	for i in range(7):
		var a := 0.3 + float(i) * 0.22
		var dir := Vector2(cos(a), sin(a))
		var crown := Vector2(-1500, -1200)
		var tip := crown + dir * 620.0
		var mid := crown + dir * 340.0
		var perp := dir.orthogonal() * 48.0
		n.draw_colored_polygon(PackedVector2Array([crown, mid + perp, tip, mid - perp]), frond)
	for i in range(6):
		var a := PI - 0.3 - float(i) * 0.24
		var dir := Vector2(cos(a), sin(a))
		var crown := Vector2(1650, -1150)
		var tip := crown + dir * 560.0
		var mid := crown + dir * 300.0
		var perp := dir.orthogonal() * 42.0
		n.draw_colored_polygon(PackedVector2Array([crown, mid + perp, tip, mid - perp]), frond)

# ---------------------------------------------------------------- Campus Court -------------
func _campus_sky(n: Node2D) -> void:
	_grad_rect(n, -3600, -2400, 3600, -800, Color(0.26, 0.48, 0.9), Color(0.6, 0.74, 0.95))
	_grad_rect(n, -3600, -800, 3600, 300, Color(0.6, 0.74, 0.95), Color(0.98, 0.84, 0.64))
	_soft_glow(n, Vector2(2100, -850), Vector2(1300, 700), Color(1.8, 1.4, 0.8, 0.6), 10)

func _campus_far(n: Node2D) -> void:
	# hazy distant treeline behind everything
	var r := RandomNumberGenerator.new()
	r.seed = 21
	var x := -3400.0
	while x < 3400.0:
		var rr := r.randf_range(140.0, 260.0)
		n.draw_circle(Vector2(x, -600 + r.randf_range(-40, 40)), rr, Color(0.55, 0.64, 0.68, 0.85))
		x += rr * 0.9
	_grad_rect(n, -3600, -560, 3600, -100, Color(0.6, 0.68, 0.72), Color(0.7, 0.72, 0.7))

func _campus_building(n: Node2D) -> void:
	var base := -120.0
	var font: Font = UiKit.display()
	# tall glass facade, far left
	n.draw_rect(Rect2(-2800, -1180, 1460, 1060), Color(0.6, 0.58, 0.56))
	var gx := -2760.0
	while gx < -1380.0:
		_grad_rect(n, gx, -1150, gx + 118, base, Color(0.42, 0.6, 0.9), Color(0.72, 0.84, 0.98))
		n.draw_colored_polygon(PackedVector2Array([Vector2(gx, -700), Vector2(gx + 118, -820), Vector2(gx + 118, -640), Vector2(gx, -520)]), Color(1, 1, 1, 0.14))
		gx += 130.0
	n.draw_rect(Rect2(-2800, -1200, 1460, 30), Color(0.5, 0.49, 0.48))
	# undercroft (shadow) + pillars under the lobby
	_grad_rect(n, -1360, -440, 300, base, Color(0.17, 0.16, 0.18), Color(0.26, 0.24, 0.24))
	for px in [-1240.0, -880.0, -520.0, -160.0]:
		n.draw_rect(Rect2(px, -440, 76, 320), Color(0.56, 0.54, 0.51))
		n.draw_rect(Rect2(px + 56, -440, 20, 320), Color(0.4, 0.38, 0.36))
	# the raised LOBBY box
	n.draw_rect(Rect2(-1360, -860, 1660, 420), Color(0.68, 0.66, 0.62))
	_grad_rect(n, -1320, -820, 260, -470, Color(0.2, 0.28, 0.4), Color(0.36, 0.44, 0.56))
	var mx := -1320.0
	while mx <= 260.0:
		n.draw_line(Vector2(mx, -820), Vector2(mx, -470), Color(0.14, 0.15, 0.18), 6.0)
		mx += 158.0
	n.draw_line(Vector2(-1320, -645), Vector2(260, -645), Color(0.14, 0.15, 0.18), 5.0)
	n.draw_colored_polygon(PackedVector2Array([Vector2(-1320, -600), Vector2(260, -760), Vector2(260, -680), Vector2(-1320, -520)]), Color(1.0, 0.85, 0.6, 0.12))
	UiKit.text(n, font, Vector2(-530, -690), "LOBBY", 84, Color(0.96, 0.96, 0.94), 1, 0, Color(0, 0, 0, 0), false)
	n.draw_rect(Rect2(-1360, -880, 1660, 24), Color(0.82, 0.8, 0.76))
	n.draw_rect(Rect2(-1360, -460, 1660, 22), Color(0.5, 0.48, 0.45))
	# upper deck railing
	n.draw_line(Vector2(-1360, -950), Vector2(300, -950), Color(0.78, 0.78, 0.82), 6.0)
	n.draw_line(Vector2(-1360, -915), Vector2(300, -915), Color(0.78, 0.78, 0.82), 4.0)
	var rx := -1340.0
	while rx <= 300.0:
		n.draw_line(Vector2(rx, -955), Vector2(rx, -880), Color(0.7, 0.7, 0.74), 5.0)
		rx += 110.0
	# wide stair up to the lobby
	var steps := 10
	for i in range(steps):
		var f := float(i) / float(steps)
		var sx := 300.0 + f * 560.0
		var sy := base - f * 320.0
		n.draw_rect(Rect2(sx, sy - 32, 60, 32), Color(0.8, 0.8, 0.82))
		n.draw_rect(Rect2(sx, sy - 32, 60, 6), Color(0.95, 0.95, 0.96))
		n.draw_rect(Rect2(sx + 56, sy - 32, 6, 32), Color(0.45, 0.45, 0.48))
	n.draw_line(Vector2(300, base - 140), Vector2(860, base - 460), Color(0.74, 0.74, 0.78), 7.0)
	n.draw_line(Vector2(300, base - 110), Vector2(860, base - 430), Color(0.74, 0.74, 0.78), 4.0)
	for i in range(6):
		var f := float(i) / 5.0
		n.draw_line(Vector2(300 + f * 560, base - f * 320), Vector2(300 + f * 560, base - f * 320 - 140), Color(0.66, 0.66, 0.7), 5.0)
	# ramp rising to the right of the stair
	n.draw_colored_polygon(PackedVector2Array([Vector2(900, base), Vector2(1700, base), Vector2(1700, -340), Vector2(900, -300)]), Color(0.66, 0.63, 0.58))
	n.draw_line(Vector2(900, -300), Vector2(1700, -340), Color(0.8, 0.8, 0.82), 5.0)
	# bushes along the glass base
	var r := RandomNumberGenerator.new()
	r.seed = 33
	var bx := -2700.0
	while bx < -1400.0:
		var br := r.randf_range(50.0, 90.0)
		n.draw_circle(Vector2(bx, base - br * 0.8), br, Color(0.16, 0.34, 0.14))
		n.draw_circle(Vector2(bx + br * 0.35, base - br * 1.0), br * 0.6, Color(0.36, 0.6, 0.22))
		bx += br * 1.1
	_grad_rect(n, -2800, base - 50, 2800, base, Color(0, 0, 0, 0.0), Color(0, 0, 0, 0.28))

func _campus_trees(n: Node2D) -> void:
	var dark := Color(0.14, 0.3, 0.12)
	var light := Color(0.42, 0.62, 0.22)
	_tree(n, Vector2(1500, -130), 360.0, 330.0, dark, light, 41, 1.0)
	_tree(n, Vector2(2150, -130), 420.0, 400.0, dark, light, 42, 1.0)
	_tree(n, Vector2(2750, -130), 380.0, 340.0, dark, light, 43, 1.0)
	_tree(n, Vector2(-3000, -130), 300.0, 280.0, dark, light, 44, 1.0)

func _campus_props(n: Node2D) -> void:
	# trash bin
	n.draw_rect(Rect2(-1950, -250, 90, 130), Color(0.42, 0.42, 0.44))
	n.draw_rect(Rect2(-1958, -262, 106, 16), Color(0.25, 0.25, 0.27))
	# blue bike leaning on a pillar
	var by := -124.0
	for wx in [-640.0, -530.0]:
		n.draw_circle(Vector2(wx, by - 36), 36.0, Color(0.06, 0.06, 0.07))
		n.draw_circle(Vector2(wx, by - 36), 30.0, Color(0.2, 0.2, 0.22))
		n.draw_circle(Vector2(wx, by - 36), 5.0, Color(0.7, 0.7, 0.72))
	var blue := Color(0.2, 0.45, 0.95)
	n.draw_line(Vector2(-640, by - 36), Vector2(-600, by - 100), blue, 6.0)
	n.draw_line(Vector2(-600, by - 100), Vector2(-540, by - 100), blue, 6.0)
	n.draw_line(Vector2(-540, by - 100), Vector2(-530, by - 36), blue, 6.0)
	n.draw_line(Vector2(-600, by - 100), Vector2(-575, by - 36), blue, 6.0)
	n.draw_line(Vector2(-575, by - 36), Vector2(-540, by - 100), blue, 6.0)
	n.draw_line(Vector2(-604, by - 118), Vector2(-596, by - 98), Color(0.1, 0.1, 0.1), 7.0)
	n.draw_line(Vector2(-560, by - 118), Vector2(-520, by - 118), Color(0.1, 0.1, 0.1), 6.0)
	# security booth + gate arm down the path
	n.draw_rect(Rect2(1080, -340, 230, 220), Color(0.6, 0.58, 0.55))
	n.draw_rect(Rect2(1100, -320, 190, 100), Color(0.25, 0.36, 0.52))
	n.draw_rect(Rect2(1070, -356, 250, 20), Color(0.35, 0.34, 0.33))
	n.draw_line(Vector2(1310, -230), Vector2(1700, -260), Color(0.95, 0.95, 0.9), 10.0)
	for i in range(5):
		var f := float(i) / 5.0
		n.draw_line(Vector2(1310 + f * 390, -230 - f * 30), Vector2(1310 + (f + 0.1) * 390, -230 - (f + 0.1) * 30), Color(0.9, 0.15, 0.15), 10.0)

func _campus_floor(n: Node2D) -> void:
	var y0 := -130.0
	_grad_rect(n, -3400, y0, 3400, 700, Color(0.7, 0.66, 0.6), Color(0.4, 0.38, 0.36))
	_floor_joints(n, y0, 700.0, Color(0.0, 0.0, 0.0, 0.1), 260.0, 26.0, 1.15)
	# long tree shadows from the right
	n.draw_colored_polygon(PackedVector2Array([Vector2(3400, -60), Vector2(1200, -80), Vector2(-200, 160), Vector2(-100, 320), Vector2(1800, 300), Vector2(3400, 220)]), Color(0.1, 0.08, 0.12, 0.3))
	n.draw_colored_polygon(PackedVector2Array([Vector2(2400, -90), Vector2(1900, -90), Vector2(400, 90), Vector2(700, 120)]), Color(0.1, 0.08, 0.12, 0.2))
	# shared-path markings: green discs with white glyphs + the big white arrow
	for g in [[-380.0, true], [120.0, false]]:
		var gx: float = g[0]
		_ellipse(n, Vector2(gx, 110), Vector2(130, 46), Color(0.14, 0.5, 0.24, 0.92))
		if bool(g[1]):
			n.draw_arc(Vector2(gx - 40, 116), 22.0, 0, TAU, 20, Color(1, 1, 1, 0.95), 4.0)
			n.draw_arc(Vector2(gx + 40, 116), 22.0, 0, TAU, 20, Color(1, 1, 1, 0.95), 4.0)
			n.draw_line(Vector2(gx - 40, 116), Vector2(gx, 92), Color(1, 1, 1, 0.95), 4.0)
			n.draw_line(Vector2(gx, 92), Vector2(gx + 40, 116), Color(1, 1, 1, 0.95), 4.0)
		else:
			n.draw_circle(Vector2(gx, 84), 9.0, Color(1, 1, 1, 0.95))
			n.draw_line(Vector2(gx, 92), Vector2(gx + 4, 122), Color(1, 1, 1, 0.95), 6.0)
			n.draw_line(Vector2(gx - 14, 136), Vector2(gx + 4, 122), Color(1, 1, 1, 0.95), 5.0)
			n.draw_line(Vector2(gx + 18, 134), Vector2(gx + 4, 122), Color(1, 1, 1, 0.95), 5.0)
	n.draw_colored_polygon(PackedVector2Array([Vector2(500, 100), Vector2(760, 100), Vector2(760, 76), Vector2(880, 118), Vector2(760, 160), Vector2(760, 136), Vector2(500, 136)]), Color(0.96, 0.96, 0.94, 0.92))
	n.draw_line(Vector2(-3400, 0), Vector2(3400, 0), Color(0.0, 0.0, 0.0, 0.12), 3.0)

func _campus_fg(n: Node2D) -> void:
	var r := RandomNumberGenerator.new()
	r.seed = 61
	var dark := Color(0.06, 0.14, 0.06)
	for i in range(14):
		var c := Vector2(1300 + r.randf_range(0, 900), -1250 + r.randf_range(0, 420))
		n.draw_circle(c, r.randf_range(60, 130), dark)
	n.draw_line(Vector2(1900, -1300), Vector2(1350, -1000), Color(0.08, 0.06, 0.05), 14.0)

# ---------------------------------------------------------------- Waffle Night -------------
func _waffle_sky(n: Node2D) -> void:
	_grad_rect(n, -3600, -2400, 3600, -900, Color(0.015, 0.02, 0.06), Color(0.05, 0.08, 0.2))
	_grad_rect(n, -3600, -900, 3600, 300, Color(0.05, 0.08, 0.2), Color(0.1, 0.14, 0.28))
	var r := RandomNumberGenerator.new()
	r.seed = 90
	for i in range(14):
		var c := Vector2(r.randf_range(-3400, 3400), r.randf_range(-1900, -900))
		var rr := Vector2(r.randf_range(380, 760), r.randf_range(90, 170))
		_ellipse(n, c, rr, Color(0.03, 0.04, 0.09, 0.85))
		_ellipse(n, c + Vector2(0, rr.y * 0.45), Vector2(rr.x * 0.8, rr.y * 0.4), Color(0.2, 0.16, 0.12, 0.35))
	_soft_glow(n, Vector2(-100, -600), Vector2(1900, 500), Color(1.2, 0.95, 0.45, 0.14), 8)

func _waffle_treeline(n: Node2D) -> void:
	var r := RandomNumberGenerator.new()
	r.seed = 92
	var x := -3400.0
	while x < 3400.0:
		var rr := r.randf_range(150.0, 290.0)
		n.draw_circle(Vector2(x, -620 + r.randf_range(-60, 40)), rr, Color(0.03, 0.07, 0.05))
		x += rr * 0.85
	_grad_rect(n, -3600, -560, 3600, -100, Color(0.03, 0.06, 0.05), Color(0.05, 0.07, 0.07))

func _waffle_pole_sign(n: Node2D) -> void:
	var sx := -2050.0
	var font: Font = UiKit.display()
	n.draw_line(Vector2(sx, -130), Vector2(sx, -1320), Color(0.16, 0.16, 0.18), 26.0)
	n.draw_line(Vector2(sx - 7, -130), Vector2(sx - 7, -1320), Color(0.3, 0.3, 0.34), 6.0)
	_soft_glow(n, Vector2(sx, -1200), Vector2(620, 330), Color(1.6, 1.3, 0.3, 0.55), 8)
	var tile := 96.0
	var rows := ["WAFFLE", "HOUSE"]
	for ri in range(rows.size()):
		var word: String = rows[ri]
		var wlen := word.length()
		var x0 := sx - float(wlen) * tile * 0.5
		var y := -1330.0 + float(ri) * (tile + 8.0)
		for ci in range(wlen):
			var rect := Rect2(x0 + ci * tile, y, tile - 6.0, tile - 6.0)
			n.draw_rect(rect, Color(1.9, 1.55, 0.2))
			n.draw_rect(rect.grow(-6.0), Color(2.1, 1.75, 0.3))
			UiKit.text(n, font, rect.get_center() + Vector2(0, 26), word[ci], 70, Color(0.05, 0.04, 0.02), 1, 0, Color(0, 0, 0, 0), false)
	n.draw_rect(Rect2(sx - 220, -1130, 440, 10), Color(0.2, 0.2, 0.22))

func _waffle_diner(n: Node2D) -> void:
	var x0 := -1500.0
	var x1 := 1400.0
	var base := -120.0
	var roof := -600.0
	var font: Font = UiKit.display()
	# body + flat roof
	n.draw_rect(Rect2(x0, roof, x1 - x0, base - roof), Color(0.3, 0.22, 0.2))
	n.draw_rect(Rect2(x0 - 30, roof - 30, x1 - x0 + 60, 36), Color(0.14, 0.13, 0.15))
	# glowing yellow header with the name
	_soft_glow(n, Vector2((x0 + x1) * 0.5, -560), Vector2(1700, 220), Color(1.4, 1.1, 0.3, 0.2), 8)
	n.draw_rect(Rect2(x0, roof, x1 - x0, 100), Color(1.2, 1.0, 0.14))
	n.draw_rect(Rect2(x0, roof + 100, x1 - x0, 10), Color(0.5, 0.38, 0.06))
	UiKit.text(n, font, Vector2((x0 + x1) * 0.5, -520), "WAFFLE HOUSE", 84, Color(0.05, 0.04, 0.02), 1, 0, Color(0, 0, 0, 0), false)
	# red / white striped awning
	var ax := x0
	var k := 0
	while ax < x1:
		var w := minf(64.0, x1 - ax)
		n.draw_rect(Rect2(ax, roof + 110, w, 70), Color(0.88, 0.12, 0.15) if k % 2 == 0 else Color(0.95, 0.94, 0.9))
		ax += w
		k += 1
	n.draw_colored_polygon(PackedVector2Array([Vector2(x0, roof + 180), Vector2(x1, roof + 180), Vector2(x1 + 40, roof + 215), Vector2(x0 - 40, roof + 215)]), Color(0.12, 0.1, 0.12))
	# window band with warm interior, booths and people
	var wy0 := roof + 215.0
	var wy1 := base - 70.0
	var r := RandomNumberGenerator.new()
	r.seed = 101
	var wx := x0 + 30.0
	while wx < x1 - 60.0:
		var ww := minf(250.0, x1 - 60.0 - wx)
		_grad_rect(n, wx, wy0, wx + ww, wy1, Color(1.05, 0.78, 0.4), Color(0.78, 0.42, 0.14))
		# ceiling lights + counter inside
		n.draw_rect(Rect2(wx + 20, wy0 + 18, ww - 40, 8), Color(1.5, 1.4, 1.1, 0.8))
		n.draw_rect(Rect2(wx, wy1 - 96, ww, 10), Color(0.55, 0.3, 0.12))
		# booths
		n.draw_rect(Rect2(wx + 10, wy1 - 70, ww - 20, 14), Color(0.45, 0.14, 0.08))
		n.draw_rect(Rect2(wx + 18, wy1 - 54, 22, 54), Color(0.45, 0.14, 0.08))
		n.draw_rect(Rect2(wx + ww - 40, wy1 - 54, 22, 54), Color(0.45, 0.14, 0.08))
		# people inside, looking out at the lot
		var cnt := r.randi_range(0, 2)
		for pi in range(cnt):
			var px := wx + 60.0 + float(pi) * (ww - 120.0) / maxf(float(cnt - 1), 1.0) + r.randf_range(-18, 18)
			_sil_person(n, px, wy1 - 30.0, r.randf_range(70, 100), Color(0.22, 0.1, 0.04, 0.92))
		# glass reflection
		n.draw_colored_polygon(PackedVector2Array([Vector2(wx, wy0 + 60), Vector2(wx + ww, wy0 + 10), Vector2(wx + ww, wy0 + 60), Vector2(wx, wy0 + 110)]), Color(1.0, 1.0, 1.0, 0.12))
		n.draw_line(Vector2(wx + ww + 9, wy0), Vector2(wx + ww + 9, wy1), Color(0.12, 0.1, 0.1), 18.0)
		wx += ww + 18.0
	# low brick wall under the glass
	_grad_rect(n, x0, wy1, x1, base, Color(0.36, 0.22, 0.18), Color(0.22, 0.14, 0.12))
	var bx := x0
	while bx < x1:
		n.draw_line(Vector2(bx, wy1), Vector2(bx, base), Color(0, 0, 0, 0.25), 2.0)
		bx += 60.0
	n.draw_line(Vector2(x0, wy1 + 35), Vector2(x1, wy1 + 35), Color(0, 0, 0, 0.25), 2.0)
	# entrance door
	n.draw_rect(Rect2(1060, wy0, 150, base - wy0), Color(1.5, 1.05, 0.55))
	n.draw_rect(Rect2(1060, wy0, 150, base - wy0), Color(0.12, 0.1, 0.1), false, 10.0)
	n.draw_line(Vector2(1135, wy0), Vector2(1135, base), Color(0.12, 0.1, 0.1), 8.0)
	# exterior floodlights
	for fx in [x0 + 80.0, x1 - 80.0]:
		n.draw_rect(Rect2(fx - 24, roof + 115, 48, 24), Color(0.4, 0.4, 0.44))
		_soft_glow(n, Vector2(fx, roof + 140), Vector2(380, 300), Color(1.8, 1.8, 1.7, 0.32), 8)
		n.draw_colored_polygon(PackedVector2Array([Vector2(fx - 24, roof + 139), Vector2(fx + 24, roof + 139), Vector2(fx + 330, base + 40), Vector2(fx - 330, base + 40)]), Color(1.0, 1.0, 0.95, 0.045))
	# the little palm out front
	_palm(n, Vector2(-700, -130), 300.0, 0.1, Color(0.18, 0.14, 0.1), Color(0.08, 0.22, 0.1), 160.0, 55)

func _waffle_cars(n: Node2D) -> void:
	_car(n, 1750, -135, 420.0, 170.0, Color(0.1, 0.1, 0.13), false)
	_car(n, 2300, -135, 470.0, 200.0, Color(0.85, 0.86, 0.88), true)
	_car(n, 2850, -135, 400.0, 170.0, Color(0.32, 0.08, 0.1), false)
	_car(n, -2700, -135, 440.0, 180.0, Color(0.16, 0.2, 0.3), true)

func _waffle_floor(n: Node2D) -> void:
	var y0 := -130.0
	_grad_rect(n, -3400, y0, 3400, 700, Color(0.11, 0.11, 0.15), Color(0.03, 0.03, 0.05))
	# wet reflections of the windows / header / sign / floodlights
	var wx := -1470.0
	while wx < 1340.0:
		var ww := minf(250.0, 1340.0 - wx)
		n.draw_polygon(PackedVector2Array([Vector2(wx + 10, y0), Vector2(wx + ww - 10, y0), Vector2(wx + ww + 40, 380), Vector2(wx - 40, 380)]),
			PackedColorArray([Color(1.2, 0.8, 0.35, 0.16), Color(1.2, 0.8, 0.35, 0.16), Color(1.0, 0.6, 0.2, 0.0), Color(1.0, 0.6, 0.2, 0.0)]))
		wx += 268.0
	n.draw_polygon(PackedVector2Array([Vector2(-1500, y0), Vector2(1400, y0), Vector2(1500, 240), Vector2(-1600, 240)]),
		PackedColorArray([Color(1.4, 1.2, 0.3, 0.07), Color(1.4, 1.2, 0.3, 0.07), Color(1.4, 1.2, 0.3, 0.0), Color(1.4, 1.2, 0.3, 0.0)]))
	n.draw_polygon(PackedVector2Array([Vector2(-2250, y0), Vector2(-1850, y0), Vector2(-1800, 520), Vector2(-2300, 520)]),
		PackedColorArray([Color(1.5, 1.25, 0.25, 0.14), Color(1.5, 1.25, 0.25, 0.14), Color(1.5, 1.25, 0.25, 0.0), Color(1.5, 1.25, 0.25, 0.0)]))
	for fx in [-1420.0, 1320.0]:
		n.draw_polygon(PackedVector2Array([Vector2(fx - 60, y0), Vector2(fx + 60, y0), Vector2(fx + 140, 360), Vector2(fx - 140, 360)]),
			PackedColorArray([Color(1.5, 1.5, 1.4, 0.18), Color(1.5, 1.5, 1.4, 0.18), Color(1.5, 1.5, 1.4, 0.0), Color(1.5, 1.5, 1.4, 0.0)]))
	# puddle glints + parking stripes
	var r := RandomNumberGenerator.new()
	r.seed = 120
	for i in range(26):
		_ellipse(n, Vector2(r.randf_range(-3000, 3000), r.randf_range(-80, 600)), Vector2(r.randf_range(60, 220), r.randf_range(3, 8)), Color(1.0, 0.95, 0.8, 0.07))
	for sx in [-1300.0, -900.0, -500.0, 500.0, 900.0, 1300.0]:
		n.draw_line(Vector2(sx, -100), Vector2(sx * 1.25, 200), Color(0.9, 0.9, 0.85, 0.42), 9.0)
	n.draw_line(Vector2(-3400, 0), Vector2(3400, 0), Color(1, 1, 1, 0.05), 2.0)

func _waffle_fg(n: Node2D) -> void:
	_grad_rect(n, -2600, 460, 2600, 900, Color(0, 0, 0, 0.0), Color(0, 0, 0, 0.4))
	var r := RandomNumberGenerator.new()
	r.seed = 130
	for sx in [-1900.0, 1900.0]:
		for i in range(8):
			n.draw_circle(Vector2(sx + r.randf_range(-260, 260), 560 + r.randf_range(-120, 60)), r.randf_range(80, 160), Color(0.01, 0.02, 0.015))

func _ellipse(n: Node2D, c: Vector2, r: Vector2, col: Color) -> void:
	var pts := PackedVector2Array()
	for i in range(28):
		var a := TAU * float(i) / 28.0
		pts.append(c + Vector2(cos(a) * r.x, sin(a) * r.y))
	n.draw_colored_polygon(pts, col)

func _paint_fg(n: Node2D) -> void:
	var r := RandomNumberGenerator.new()
	r.seed = 55
	# hanging cables from the top
	for i in range(-6, 7):
		var x := i * 450.0 + r.randf_range(-80, 80)
		n.draw_line(Vector2(x, -1500), Vector2(x + r.randf_range(-30, 30), -740 + r.randf_range(-60, 60)), Color(0.01, 0.01, 0.02), 6.0)
	# dark foreground barricades at the corners
	for sx in [-1900.0, 1900.0]:
		var pts := PackedVector2Array([Vector2(sx - 220, 700), Vector2(sx - 160, 380), Vector2(sx + 160, 380), Vector2(sx + 220, 700)])
		n.draw_colored_polygon(pts, Color(0.01, 0.01, 0.015, 0.97))
		n.draw_line(Vector2(sx - 150, 400), Vector2(sx + 150, 400), Color(1.2, 0.9, 0.1, 0.5), 5.0)

# ============================================================================================
# Stage pack 2: Antenna Farm, Subway Platform, Boardwalk Pier, Neon Chop Shop, Broadcast Studio.
# Visible band at the rest camera is roughly y -970..+300; the stage-select card crops to about
# x -750..750, y -730..65, so every set keeps its signature piece inside that window.
# ============================================================================================
func _ellipse_line(n: Node2D, c: Vector2, r: Vector2, col: Color, w: float) -> void:
	var pts := PackedVector2Array()
	for i in range(41):
		var a := TAU * float(i) / 40.0
		pts.append(c + Vector2(cos(a) * r.x, sin(a) * r.y))
	n.draw_polyline(pts, col, w)

func _sag(n: Node2D, a: Vector2, b: Vector2, droop: float, col: Color, w: float) -> PackedVector2Array:
	var pts := PackedVector2Array()
	for i in range(17):
		var f := float(i) / 16.0
		pts.append(a.lerp(b, f) + Vector2(0, sin(f * PI) * droop))
	n.draw_polyline(pts, col, w)
	return pts

## Trapezoid with a vertical gradient: top edge ax..bx at y0, bottom edge cx..dx at y1.
func _trap(n: Node2D, ax: float, bx: float, y0: float, cx: float, dx: float, y1: float, top: Color, bot: Color) -> void:
	n.draw_polygon(PackedVector2Array([Vector2(ax, y0), Vector2(bx, y0), Vector2(dx, y1), Vector2(cx, y1)]),
		PackedColorArray([top, top, bot, bot]))

func _lattice_mast(n: Node2D, base: Vector2, h: float, w0: float, w1: float, col: Color, rim: Color) -> void:
	var segs := maxi(int(h / 90.0), 2)
	var bl := base + Vector2(-w0 * 0.5, 0)
	var br := base + Vector2(w0 * 0.5, 0)
	var tl := base + Vector2(-w1 * 0.5, -h)
	var tr := base + Vector2(w1 * 0.5, -h)
	n.draw_line(bl, tl, col, 7.0)
	n.draw_line(br, tr, col, 7.0)
	n.draw_line(bl + Vector2(-3, 0), tl + Vector2(-3, 0), rim, 1.6)
	for i in range(segs):
		var f0 := float(i) / float(segs)
		var f1 := float(i + 1) / float(segs)
		var l0 := bl.lerp(tl, f0)
		var r0 := br.lerp(tr, f0)
		var l1 := bl.lerp(tl, f1)
		var r1 := br.lerp(tr, f1)
		n.draw_line(l0, r0, col, 3.0)
		n.draw_line(l0, r1, col, 2.0)
		n.draw_line(r0, l1, col, 2.0)
	n.draw_line(tl, tr, col, 3.0)

func _yagi(n: Node2D, base: Vector2, h: float, boom: float, col: Color) -> void:
	var top := base + Vector2(0, -h)
	n.draw_line(base, top, col, 5.0)
	n.draw_line(top + Vector2(-boom * 0.5, 0), top + Vector2(boom * 0.5, 0), col, 3.0)
	for k in range(7):
		var ex := -boom * 0.45 + float(k) * boom * 0.15
		var el := lerpf(64.0, 26.0, float(k) / 6.0)
		n.draw_line(top + Vector2(ex, -el * 0.5), top + Vector2(ex, el * 0.5), col, 2.0)

## Dish facing `aim` (radians, y down). Stand drops straight to the roof when `stand` is set.
func _dish(n: Node2D, c: Vector2, r: float, aim: float, col: Color, rim: Color, stand: bool) -> void:
	if stand:
		n.draw_line(c, c + Vector2(0, r * 1.4), col, r * 0.14)
		n.draw_line(c + Vector2(-r * 0.55, r * 1.4), c + Vector2(r * 0.55, r * 1.4), col, r * 0.12)
	var face := Vector2(cos(aim), sin(aim))
	var back := -face
	var side := face.orthogonal()
	var pts := PackedVector2Array()
	for i in range(21):
		var a := PI * float(i) / 20.0 - PI * 0.5
		pts.append(c + side * sin(a) * r + back * (cos(a) * r * 0.38))
	n.draw_colored_polygon(pts, col)
	n.draw_polyline(pts, rim, 2.0)
	var feed := c + face * r * 0.75
	n.draw_line(c + side * r * 0.85, feed, col, 3.0)
	n.draw_line(c - side * r * 0.85, feed, col, 3.0)
	n.draw_circle(feed, r * 0.08, col)

# ---------------------------------------------------------------- Antenna Farm -------------
## Antenna Farm: a tar roof high over the city at night. A lattice mast, dishes and a water
## tower in silhouette against a violet skyline. No crowd up here: the far windows stand in.
func _build_rooftop() -> void:
	_add_layer("sky", 0.0, 0.0, _roof_sky, -100)
	_add_layer("skyline_far", 0.14, 0.05, _roof_skyline_far, -96)
	_add_layer("skyline_mid", 0.3, 0.09, _roof_skyline_mid, -93)
	_add_layer("masts", 0.55, 0.15, _roof_masts, -86)
	var bl := _add_layer("beacons", 0.55, 0.15, _roof_beacons, -85)
	_add_blend(bl)
	anim_layers.append(bl)
	_add_layer("parapet", 0.85, 0.3, _roof_parapet, -60)
	_add_layer("floor", 1.0, 1.0, _roof_floor, -50)
	_add_layer("bounds", 1.0, 1.0, _paint_bounds, 8)
	_lamps_rooftop()
	_mount_lights(0.3, 0.09)
	_add_fg("fg", 1.3, 1.0, _roof_fg, 50)

func _roof_sky(n: Node2D) -> void:
	_grad_rect(n, -3600, -2400, 3600, -900, Color(0.015, 0.015, 0.06), Color(0.06, 0.035, 0.16))
	_grad_rect(n, -3600, -900, 3600, -160, Color(0.06, 0.035, 0.16), Color(0.34, 0.09, 0.32))
	_grad_rect(n, -3600, -160, 3600, 1200, Color(0.34, 0.09, 0.32), Color(0.08, 0.03, 0.1))
	var r := RandomNumberGenerator.new()
	r.seed = 501
	for i in range(150):
		var p := Vector2(r.randf_range(-3500, 3500), r.randf_range(-1400, -420))
		var s := r.randf_range(2.0, 4.5)
		n.draw_rect(Rect2(p, Vector2(s, s)), Color(1.2, 1.15, 1.35, r.randf_range(0.2, 0.75)))
	var mc := Vector2(-1180, -760)
	_soft_glow(n, mc, Vector2(420, 420), Color(0.8, 0.8, 1.5, 0.3), 8)
	n.draw_circle(mc, 66.0, Color(1.5, 1.45, 1.35))
	n.draw_circle(mc + Vector2(28, -16), 62.0, Color(0.05, 0.03, 0.13))
	_soft_glow(n, Vector2(0, -230), Vector2(3400, 460), Color(1.1, 0.28, 0.9, 0.34), 10)
	_soft_glow(n, Vector2(1500, -300), Vector2(1100, 260), Color(0.3, 0.8, 1.4, 0.2), 8)

func _roof_skyline_far(n: Node2D) -> void:
	var r := RandomNumberGenerator.new()
	r.seed = 511
	var body := Color(0.075, 0.05, 0.15)
	var x := -3400.0
	while x < 3400.0:
		var w := r.randf_range(110.0, 260.0)
		var h := r.randf_range(140.0, 520.0)
		var top := -150.0 - h
		n.draw_rect(Rect2(x, top, w, h + 30.0), body)
		if r.randf() < 0.3:
			n.draw_rect(Rect2(x + w * 0.3, top - 46.0, w * 0.4, 46.0), body)
		var wy := top + 18.0
		while wy < -175.0:
			var wx := x + 12.0
			while wx < x + w - 16.0:
				if r.randf() < 0.22:
					var wc := Color(1.25, 0.95, 0.55, r.randf_range(0.35, 0.8))
					if r.randf() < 0.4:
						wc = Color(0.55, 0.85, 1.3, r.randf_range(0.3, 0.7))
					n.draw_rect(Rect2(wx, wy, 9.0, 12.0), wc)
				wx += 20.0
			wy += 26.0
		if h > 420.0:
			n.draw_circle(Vector2(x + w * 0.5, top - 4.0), 4.0, Color(2.2, 0.2, 0.2, 0.9))
		x += w + r.randf_range(-20.0, 30.0)
	_grad_rect(n, -3600, -330, 3600, -120, Color(0.6, 0.15, 0.5, 0.0), Color(0.7, 0.2, 0.55, 0.32))

func _roof_skyline_mid(n: Node2D) -> void:
	var font: Font = UiKit.display()
	var body := Color(0.035, 0.025, 0.07)
	var edge := Color(0.8, 0.38, 1.0, 0.55)
	var towers := [
		[-2700.0, 420.0, 620.0], [-2150.0, 300.0, 860.0], [-1650.0, 380.0, 520.0],
		[-950.0, 260.0, 700.0], [-600.0, 300.0, 430.0], [20.0, 560.0, 400.0],
		[700.0, 300.0, 1150.0], [1150.0, 380.0, 640.0], [1700.0, 260.0, 900.0], [2250.0, 440.0, 600.0],
	]
	var r := RandomNumberGenerator.new()
	r.seed = 523
	for tw in towers:
		var x: float = tw[0]
		var w: float = tw[1]
		var h: float = tw[2]
		var top := -130.0 - h
		n.draw_rect(Rect2(x, top, w, h), body)
		n.draw_line(Vector2(x + 2, top), Vector2(x + 2, -130), edge, 3.0)
		n.draw_line(Vector2(x, top), Vector2(x + w, top), Color(edge.r, edge.g, edge.b, 0.35), 2.0)
		var cx := x + 20.0
		while cx < x + w - 24.0:
			var cy := top + 30.0
			while cy < -160.0:
				if r.randf() < 0.12:
					n.draw_rect(Rect2(cx, cy, 14.0, 18.0), Color(1.1, 0.9, 1.2, 0.45))
				cy += 40.0
			cx += 34.0
	# art-deco crown with cyan trim on the left tower
	var dx := -820.0
	n.draw_rect(Rect2(dx - 110, -880, 220, 54), body)
	n.draw_rect(Rect2(dx - 70, -930, 140, 52), body)
	n.draw_line(Vector2(dx, -930), Vector2(dx, -1200), body, 8.0)
	n.draw_line(Vector2(dx - 110, -880), Vector2(dx + 110, -880), Color(0.3, 1.4, 2.0, 0.8), 3.0)
	n.draw_line(Vector2(dx - 70, -930), Vector2(dx + 70, -930), Color(0.3, 1.4, 2.0, 0.8), 3.0)
	# the station billboard on the wide roof
	var bx := 60.0
	var by := -700.0
	n.draw_line(Vector2(bx + 90, by + 150), Vector2(bx + 90, -530), body, 10.0)
	n.draw_line(Vector2(bx + 390, by + 150), Vector2(bx + 390, -530), body, 10.0)
	n.draw_line(Vector2(bx + 90, -560), Vector2(bx + 390, -620), body, 5.0)
	n.draw_rect(Rect2(bx, by, 480, 150), Color(0.06, 0.02, 0.09))
	n.draw_rect(Rect2(bx, by, 480, 150), Color(2.2, 0.35, 1.9), false, 5.0)
	UiKit.text(n, font, Vector2(bx + 240, by + 86), "SYNDICATE", 70, Color(2.4, 0.5, 2.0), 1, 0, Color(1.0, 0.2, 0.9, 1.0), false)
	UiKit.text(n, font, Vector2(bx + 240, by + 134), "99.1 FM  NIGHT SHIFT", 28, Color(0.4, 1.6, 2.2), 1, 0, Color(0, 0, 0, 0), false)

func _roof_masts(n: Node2D) -> void:
	var sil := Color(0.04, 0.03, 0.07)
	var rim := Color(0.9, 0.45, 1.1, 0.55)
	# water tower, left
	var wx := -1150.0
	for lx: float in [-120.0, -40.0, 40.0, 120.0]:
		n.draw_line(Vector2(wx + lx, -140), Vector2(wx + lx * 0.8, -480), sil, 10.0)
	n.draw_line(Vector2(wx - 110, -250), Vector2(wx + 110, -390), sil, 5.0)
	n.draw_line(Vector2(wx + 110, -250), Vector2(wx - 110, -390), sil, 5.0)
	n.draw_rect(Rect2(wx - 140, -490, 280, 20), sil)
	n.draw_rect(Rect2(wx - 130, -760, 260, 280), sil)
	n.draw_colored_polygon(PackedVector2Array([Vector2(wx - 146, -755), Vector2(wx + 146, -755), Vector2(wx, -860)]), sil)
	for k in range(5):
		n.draw_line(Vector2(wx - 130, -720 + k * 54), Vector2(wx + 130, -720 + k * 54), Color(0.13, 0.08, 0.17), 3.0)
	n.draw_line(Vector2(wx - 128, -760), Vector2(wx - 128, -480), rim, 3.0)
	n.draw_line(Vector2(wx - 146, -755), Vector2(wx, -860), rim, 2.0)
	# main lattice mast, guy wires and panel antennas
	for gx: float in [-1250.0, 260.0]:
		n.draw_line(Vector2(-480, -840), Vector2(gx, -140), Color(0.35, 0.22, 0.45, 0.5), 1.5)
		n.draw_line(Vector2(-480, -540), Vector2(gx * 0.7 - 144.0, -140), Color(0.35, 0.22, 0.45, 0.5), 1.5)
	_lattice_mast(n, Vector2(-480, -140), 1500.0, 150.0, 30.0, sil, rim)
	for py: float in [-640.0, -880.0]:
		n.draw_rect(Rect2(-590, py, 26, 92), sil)
		n.draw_rect(Rect2(-396, py, 26, 92), sil)
		n.draw_line(Vector2(-564, py + 46), Vector2(-396, py + 46), sil, 4.0)
	# second mast with microwave dishes
	_lattice_mast(n, Vector2(860, -140), 780.0, 100.0, 22.0, sil, rim)
	_dish(n, Vector2(800, -640), 48.0, PI + 0.15, sil, rim, false)
	_dish(n, Vector2(920, -520), 40.0, -0.1, sil, rim, false)
	# whips, TV yagis and roof dishes
	_yagi(n, Vector2(260, -140), 300.0, 150.0, sil)
	_yagi(n, Vector2(-1750, -140), 420.0, 170.0, sil)
	_yagi(n, Vector2(1350, -140), 520.0, 190.0, sil)
	_yagi(n, Vector2(2300, -140), 380.0, 160.0, sil)
	for whx: float in [-2300.0, -260.0, 1900.0]:
		n.draw_line(Vector2(whx, -140), Vector2(whx, -720), sil, 4.0)
		n.draw_line(Vector2(whx - 40, -600), Vector2(whx + 40, -600), sil, 3.0)
	_dish(n, Vector2(560, -270), 80.0, -0.85, sil, rim, true)
	_dish(n, Vector2(1700, -300), 110.0, -0.7, sil, rim, true)
	_dish(n, Vector2(-2050, -260), 86.0, -2.3, sil, rim, true)

func _roof_beacons(n: Node2D) -> void:
	var spots := [[Vector2(-480, -900), 0.0], [Vector2(-480, -560), 1.3], [Vector2(860, -915), 2.1], [Vector2(-1150, -862), 0.7]]
	for s in spots:
		var p: Vector2 = s[0]
		var ph: float = s[1]
		var on := clampf(sin(t * 2.2 + ph) * 3.0, 0.0, 1.0)
		if on < 0.02:
			continue
		_soft_glow(n, p, Vector2(80, 80), Color(2.4, 0.15, 0.2, 0.6 * on), 6)
		n.draw_circle(p, 6.0, Color(2.8, 0.3, 0.3, on))

func _roof_parapet(n: Node2D) -> void:
	var font: Font = UiKit.display()
	var wall_top := -250.0
	_grad_rect(n, -3000, wall_top, 3000, -120, Color(0.17, 0.15, 0.21), Color(0.08, 0.07, 0.1))
	n.draw_rect(Rect2(-3000, wall_top - 16, 6000, 18), Color(0.3, 0.27, 0.34))
	n.draw_line(Vector2(-3000, wall_top - 16), Vector2(3000, wall_top - 16), Color(0.9, 0.5, 1.1, 0.45), 2.0)
	var x := -3000.0
	while x < 3000.0:
		n.draw_line(Vector2(x, wall_top + 2), Vector2(x, -120), Color(0, 0, 0, 0.25), 2.0)
		x += 240.0
	UiKit.text(n, font, Vector2(-80, -160), "SYN//CREW", 54, Color(0.3, 1.2, 1.5, 0.5), 1, 0, Color(0, 0, 0, 0), false)
	# HVAC unit
	var hx := -1500.0
	_grad_rect(n, hx, -400, hx + 400, -125, Color(0.26, 0.25, 0.3), Color(0.13, 0.12, 0.16))
	n.draw_rect(Rect2(hx - 8, -412, 416, 14), Color(0.34, 0.33, 0.38))
	for k in range(9):
		n.draw_line(Vector2(hx + 20, -360 + k * 24), Vector2(hx + 230, -360 + k * 24), Color(0.06, 0.06, 0.08), 3.0)
	n.draw_circle(Vector2(hx + 315, -265), 62.0, Color(0.07, 0.07, 0.09))
	n.draw_arc(Vector2(hx + 315, -265), 62.0, 0.0, TAU, 32, Color(0.4, 0.4, 0.46), 4.0)
	for k in range(4):
		var a := float(k) * PI * 0.5 + 0.4
		n.draw_line(Vector2(hx + 315, -265), Vector2(hx + 315, -265) + Vector2(cos(a), sin(a)) * 54.0, Color(0.3, 0.3, 0.35), 8.0)
	n.draw_line(Vector2(hx, -400), Vector2(hx, -125), Color(0.9, 0.5, 1.1, 0.35), 2.0)
	# stair bulkhead with a caged bulb over the door
	var sx := 1150.0
	_grad_rect(n, sx, -560, sx + 420, -125, Color(0.2, 0.18, 0.24), Color(0.12, 0.11, 0.15))
	n.draw_rect(Rect2(sx - 20, -580, 460, 24), Color(0.28, 0.26, 0.32))
	n.draw_rect(Rect2(sx + 140, -440, 140, 315), Color(0.07, 0.06, 0.09))
	n.draw_rect(Rect2(sx + 170, -410, 80, 60), Color(1.3, 0.9, 0.5, 0.75))
	n.draw_circle(Vector2(sx + 210, -470), 12.0, Color(2.0, 1.4, 0.6))
	_soft_glow(n, Vector2(sx + 210, -440), Vector2(240, 200), Color(1.6, 1.1, 0.5, 0.35), 8)
	n.draw_colored_polygon(PackedVector2Array([Vector2(sx + 180, -458), Vector2(sx + 240, -458), Vector2(sx + 330, -125), Vector2(sx + 90, -125)]), Color(1.4, 1.0, 0.5, 0.06))
	UiKit.text(n, font, Vector2(sx + 210, -490), "ROOF 41", 26, Color(0.9, 0.88, 0.82, 0.7), 1, 0, Color(0, 0, 0, 0), false)
	# gooseneck vents
	for vx: float in [-700.0, 520.0, 2200.0]:
		n.draw_line(Vector2(vx, -125), Vector2(vx, -300), Color(0.22, 0.21, 0.26), 22.0)
		n.draw_arc(Vector2(vx + 32, -300), 32.0, PI, TAU, 12, Color(0.22, 0.21, 0.26), 22.0)
		n.draw_line(Vector2(vx - 7, -125), Vector2(vx - 7, -300), Color(0.9, 0.5, 1.1, 0.3), 2.0)

func _roof_floor(n: Node2D) -> void:
	var y0 := -130.0
	_grad_rect(n, -3400, y0, 3400, 700, Color(0.2, 0.18, 0.25), Color(0.05, 0.045, 0.07))
	_floor_joints(n, y0, 700.0, Color(0.0, 0.0, 0.0, 0.16), 300.0, 30.0, 1.18)
	var r := RandomNumberGenerator.new()
	r.seed = 541
	for i in range(320):
		var p := Vector2(r.randf_range(-3200, 3200), r.randf_range(y0 + 6, 640))
		var s := r.randf_range(2.0, 5.0) * (1.0 + (p.y - y0) / 500.0)
		var gc := Color(0.38, 0.34, 0.44, 0.35) if r.randf() < 0.5 else Color(0.0, 0.0, 0.0, 0.3)
		n.draw_rect(Rect2(p, Vector2(s, s * 0.6)), gc)
	var puddles := [[-1300.0, 170.0, 300.0, Color(1.2, 0.3, 1.0, 0.16)], [900.0, 230.0, 380.0, Color(0.4, 0.9, 1.4, 0.14)], [2100.0, 320.0, 260.0, Color(1.2, 0.3, 1.0, 0.12)]]
	for pd in puddles:
		var px: float = pd[0]
		var py: float = pd[1]
		var pw: float = pd[2]
		var pc: Color = pd[3]
		_ellipse(n, Vector2(px, py), Vector2(pw, pw * 0.09), Color(0.02, 0.02, 0.04, 0.5))
		_ellipse(n, Vector2(px, py - 2), Vector2(pw * 0.8, pw * 0.05), pc)
	# faded helipad ring the fighters stand in
	var ink := Color(0.85, 0.85, 0.95, 0.15)
	_ellipse_line(n, Vector2(0, 60), Vector2(760, 92), ink, 12.0)
	_ellipse_line(n, Vector2(0, 60), Vector2(620, 74), Color(ink.r, ink.g, ink.b, 0.07), 5.0)
	n.draw_line(Vector2(-150, 20), Vector2(-170, 104), ink, 18.0)
	n.draw_line(Vector2(150, 20), Vector2(170, 104), ink, 18.0)
	n.draw_line(Vector2(-160, 62), Vector2(160, 62), ink, 16.0)
	n.draw_line(Vector2(-3400, 0), Vector2(3400, 0), Color(1, 1, 1, 0.05), 2.0)

func _roof_fg(n: Node2D) -> void:
	var sil := Color(0.01, 0.01, 0.02, 0.97)
	_sag(n, Vector2(-2700, -1010), Vector2(-1250, -960), 110.0, sil, 6.0)
	_sag(n, Vector2(1300, -970), Vector2(2700, -1040), 120.0, sil, 5.0)
	for sx: float in [-1950.0, 1950.0]:
		n.draw_colored_polygon(PackedVector2Array([Vector2(sx - 240, 760), Vector2(sx - 210, 420), Vector2(sx + 210, 420), Vector2(sx + 240, 760)]), sil)
		n.draw_arc(Vector2(sx, 560), 110.0, 0.0, TAU, 32, Color(0.5, 0.3, 0.7, 0.5), 5.0)
		for k in range(5):
			var a := float(k) * TAU / 5.0
			n.draw_line(Vector2(sx, 560), Vector2(sx, 560) + Vector2(cos(a), sin(a)) * 100.0, Color(0.06, 0.05, 0.08), 12.0)
		n.draw_line(Vector2(sx - 210, 424), Vector2(sx + 210, 424), Color(0.9, 0.45, 1.1, 0.5), 3.0)

func _lamps_rooftop() -> void:
	var mag := Color(2.2, 0.35, 1.9)
	var cy := Color(0.4, 1.6, 2.2)
	_lamp(wall_lamps, "glow", Vector2(300, -625), Vector2(520, 170), Color(mag.r, mag.g, mag.b, 0.4), 0)
	_lamp(wall_lamps, "line", Vector2(60, -700), Vector2(540, -700), Color(mag.r, mag.g, mag.b, 0.75), 1, 5.0)
	_lamp(wall_lamps, "line", Vector2(60, -550), Vector2(540, -550), Color(cy.r, cy.g, cy.b, 0.6), 2, 5.0)
	_lamp(wall_lamps, "line", Vector2(-930, -880), Vector2(-710, -880), Color(cy.r, cy.g, cy.b, 0.6), 1, 4.0)
	_lamp(wall_lamps, "glow", Vector2(-820, -900), Vector2(240, 110), Color(cy.r, cy.g, cy.b, 0.3), 2)
	for p in [[-1000.0, Color(1.0, 0.3, 1.2)], [0.0, Color(0.5, 0.7, 1.6)], [1000.0, Color(1.0, 0.3, 1.2)]]:
		var c: Color = p[1]
		_lamp(floor_lamps, "pool", Vector2(p[0], 70), Vector2(440, 50), Color(c.r, c.g, c.b, 0.2), 0)

# ---------------------------------------------------------------- Subway Platform ----------
## Subway Platform: cream tile wall with the yellow band and SYNDICATE ST tablets, an express
## blowing through on the far track, green I-beam columns, buzzing tubes and the yellow line.
func _build_subway() -> void:
	_add_layer("sky", 0.0, 0.0, _sub_void, -100)
	_add_layer("wall", 0.32, 0.1, _sub_wall, -94)
	_add_layer("trackbed", 0.45, 0.12, _sub_trackbed, -92)
	anim_layers.append(_add_layer("train", 0.45, 0.12, _sub_train, -90))
	_add_layer("columns", 0.62, 0.15, _sub_columns, -82)
	_crowd_layer("crowd_far", 0.72, 0.18, -75, _seed_commuters(0))
	_crowd_layer("crowd_near", 0.82, 0.2, -65, _seed_commuters(1))
	_add_layer("ceiling", 0.62, 0.15, _sub_ceiling, -63)
	_add_layer("floor", 1.0, 1.0, _sub_floor, -50)
	_add_layer("bounds", 1.0, 1.0, _paint_bounds, 8)
	_lamps_subway()
	_mount_lights(0.62, 0.15)
	if wall_light_layer != null:
		wall_light_layer.z_index = -62
	_add_fg("fg", 1.3, 1.0, _sub_fg, 50)

func _sub_void(n: Node2D) -> void:
	_grad_rect(n, -3600, -2400, 3600, 1200, Color(0.03, 0.035, 0.03), Color(0.08, 0.09, 0.07))

func _sub_wall(n: Node2D) -> void:
	var font: Font = UiKit.display()
	var top := -960.0
	var base := -200.0
	_grad_rect(n, -3400, top, 3400, base, Color(0.64, 0.66, 0.57), Color(0.36, 0.37, 0.3))
	var y := top
	var row := 0
	while y < base:
		n.draw_line(Vector2(-3400, y), Vector2(3400, y), Color(0.12, 0.13, 0.1, 0.35), 2.0)
		var x := -3400.0 + (0.0 if row % 2 == 0 else 32.0)
		while x < 3400.0:
			n.draw_line(Vector2(x, y), Vector2(x, y + 32.0), Color(0.12, 0.13, 0.1, 0.22), 2.0)
			x += 64.0
		y += 32.0
		row += 1
	# grime: soot at the bottom, a few drips
	_grad_rect(n, -3400, -420, 3400, base, Color(0.1, 0.1, 0.06, 0.0), Color(0.08, 0.07, 0.04, 0.6))
	var r := RandomNumberGenerator.new()
	r.seed = 611
	for i in range(40):
		var gx := r.randf_range(-3300, 3300)
		var gy := r.randf_range(-600, -300)
		n.draw_line(Vector2(gx, gy), Vector2(gx + r.randf_range(-4, 4), gy + r.randf_range(80, 260)), Color(0.15, 0.13, 0.06, 0.16), r.randf_range(3.0, 9.0))
	# the yellow band with a checker trim
	var band_y := -672.0
	n.draw_rect(Rect2(-3400, band_y - 8, 6800, 8), Color(0.22, 0.16, 0.05))
	n.draw_rect(Rect2(-3400, band_y, 6800, 52), Color(1.3, 0.94, 0.12))
	n.draw_rect(Rect2(-3400, band_y + 52, 6800, 8), Color(0.22, 0.16, 0.05))
	var cx := -3400.0
	var k := 0
	while cx < 3400.0:
		if k % 2 == 0:
			n.draw_rect(Rect2(cx, band_y + 18, 16, 16), Color(0.3, 0.2, 0.04))
		cx += 32.0
		k += 1
	# mosaic name tablets
	for px: float in [-1700.0, 0.0, 1700.0]:
		var pr := Rect2(px - 330, -860, 660, 150)
		n.draw_rect(pr.grow(14.0), Color(0.42, 0.12, 0.1))
		n.draw_rect(pr.grow(6.0), Color(1.2, 0.88, 0.14))
		n.draw_rect(pr, Color(0.92, 0.9, 0.82))
		UiKit.text(n, font, Vector2(px, -764), "SYNDICATE ST", 62, Color(0.08, 0.07, 0.06), 1, 0, Color(0, 0, 0, 0), false)
		n.draw_circle(Vector2(px + 420, -790), 34.0, Color(1.3, 0.95, 0.12))
		n.draw_arc(Vector2(px + 420, -790), 34.0, 0.0, TAU, 28, Color(0.2, 0.15, 0.04), 3.0)
		UiKit.text(n, font, Vector2(px + 420, -774), "9", 44, Color(0.06, 0.05, 0.02), 1, 0, Color(0, 0, 0, 0), false)
	# posters between the tablets (hidden while the express is through)
	for qx: float in [-850.0, 850.0]:
		var q := Rect2(qx - 170, -600, 340, 330)
		n.draw_rect(q.grow(10.0), Color(0.3, 0.3, 0.32))
		_grad_rect(n, q.position.x, q.position.y, q.end.x, q.end.y, Color(0.5, 0.06, 0.1), Color(0.12, 0.02, 0.06))
		n.draw_circle(q.get_center() + Vector2(0, -40), 90.0, Color(1.4, 0.7, 0.15))
		n.draw_circle(q.get_center() + Vector2(0, -40), 70.0, Color(0.12, 0.02, 0.06))
		UiKit.text(n, font, Vector2(qx, -330), "FIGHT NIGHT", 44, Color(1.4, 1.3, 1.1), 1, 0, Color(0, 0, 0, 0), false)
		UiKit.text(n, font, Vector2(qx, -296), "SAT  11PM", 24, Color(1.3, 0.9, 0.2), 1, 0, Color(0, 0, 0, 0), false)
	# signal heads at the tunnel ends
	for sx: float in [-2600.0, 2600.0]:
		n.draw_rect(Rect2(sx - 26, -560, 52, 120), Color(0.05, 0.05, 0.05))
		n.draw_circle(Vector2(sx, -530), 14.0, Color(2.4, 0.2, 0.2) if sx < 0.0 else Color(0.25, 0.4, 0.3))
		n.draw_circle(Vector2(sx, -472), 14.0, Color(0.3, 0.25, 0.25) if sx < 0.0 else Color(0.3, 2.2, 0.8))

func _sub_trackbed(n: Node2D) -> void:
	_grad_rect(n, -3400, -270, 3400, -120, Color(0.06, 0.06, 0.05), Color(0.02, 0.02, 0.02))
	var x := -3400.0
	while x < 3400.0:
		n.draw_rect(Rect2(x, -214, 60, 14), Color(0.17, 0.13, 0.1))
		x += 110.0
	n.draw_rect(Rect2(-3400, -252, 6800, 10), Color(0.9, 0.7, 0.1, 0.6))
	for ry: float in [-222.0, -198.0]:
		n.draw_line(Vector2(-3400, ry), Vector2(3400, ry), Color(0.45, 0.45, 0.48), 7.0)
		n.draw_line(Vector2(-3400, ry - 2), Vector2(3400, ry - 2), Color(1.1, 1.1, 1.15, 0.5), 2.0)

const TRAIN_CAR := 1180.0

## The express runs left to right every 11 seconds and takes about four to clear the station.
func _sub_train(n: Node2D) -> void:
	var period := 11.0
	var speed := 3400.0
	var cars := 6
	var head := -3600.0 + fposmod(t, period) * speed
	var tail := head - TRAIN_CAR * float(cars)
	if tail > 3600.0:
		return
	var top := -628.0
	var bot := -206.0
	if head < 4200.0:
		_soft_glow(n, Vector2(head + 420, -420), Vector2(760, 280), Color(1.6, 1.6, 1.3, 0.4), 8)
	for c in range(cars):
		var x1 := head - float(c) * TRAIN_CAR
		var x0 := x1 - TRAIN_CAR + 24.0
		if x1 < -3700.0 or x0 > 3700.0:
			continue
		_grad_rect(n, x0, top, x1, bot, Color(0.8, 0.82, 0.86), Color(0.36, 0.37, 0.4))
		n.draw_rect(Rect2(x0, top, x1 - x0, 14), Color(0.95, 0.96, 1.0))
		n.draw_rect(Rect2(x0, -310, x1 - x0, 26), Color(0.9, 0.2, 0.55))
		var wx := x0 + 60.0
		while wx < x1 - 160.0:
			n.draw_polygon(PackedVector2Array([Vector2(wx - 220, -536), Vector2(wx, -536), Vector2(wx, -404), Vector2(wx - 220, -404)]),
				PackedColorArray([Color(1.2, 1.15, 0.95, 0.0), Color(1.2, 1.15, 0.95, 0.4), Color(1.2, 1.15, 0.95, 0.4), Color(1.2, 1.15, 0.95, 0.0)]))
			_grad_rect(n, wx, -540, wx + 150, -400, Color(1.35, 1.3, 1.1, 0.9), Color(0.95, 0.88, 0.66, 0.9))
			wx += 210.0
		for df: float in [0.25, 0.75]:
			var door := x0 + (x1 - x0) * df
			n.draw_rect(Rect2(door - 70, -572, 140, 362), Color(0.52, 0.54, 0.58))
			n.draw_line(Vector2(door, -572), Vector2(door, -212), Color(0.2, 0.2, 0.22), 3.0)
			n.draw_rect(Rect2(door - 58, -540, 46, 120), Color(1.25, 1.2, 1.0, 0.85))
			n.draw_rect(Rect2(door + 12, -540, 46, 120), Color(1.25, 1.2, 1.0, 0.85))
		n.draw_rect(Rect2(x0 - 24, top + 40, 24, bot - top - 60), Color(0.05, 0.05, 0.05))
		var r := RandomNumberGenerator.new()
		r.seed = 600 + c
		for s in range(10):
			var sy := r.randf_range(top + 20, bot - 20)
			n.draw_line(Vector2(x0 - 360, sy), Vector2(x1, sy), Color(1, 1, 1, 0.08), r.randf_range(2.0, 6.0))
	# the cab: slanted nose and a hot headlight
	n.draw_colored_polygon(PackedVector2Array([Vector2(head, top), Vector2(head + 40, top + 30), Vector2(head + 96, top + 150),
		Vector2(head + 96, bot), Vector2(head, bot)]), Color(0.58, 0.6, 0.64))
	n.draw_colored_polygon(PackedVector2Array([Vector2(head + 8, top + 50), Vector2(head + 40, top + 50), Vector2(head + 80, top + 150), Vector2(head + 8, top + 150)]), Color(0.1, 0.12, 0.16))
	n.draw_circle(Vector2(head + 80, -300), 16.0, Color(2.6, 2.5, 2.0))
	n.draw_rect(Rect2(head + 20, -470, 60, 44), Color(0.05, 0.05, 0.05))
	UiKit.text(n, UiKit.display(), Vector2(head + 50, -436), "9", 36, Color(1.4, 1.0, 0.15), 1, 0, Color(0, 0, 0, 0), false)
	# wind trail off the last car
	n.draw_polygon(PackedVector2Array([Vector2(tail - 900, top + 40), Vector2(tail, top), Vector2(tail, bot), Vector2(tail - 900, bot - 40)]),
		PackedColorArray([Color(0.7, 0.72, 0.76, 0.0), Color(0.7, 0.72, 0.76, 0.35), Color(0.7, 0.72, 0.76, 0.35), Color(0.7, 0.72, 0.76, 0.0)]))

func _sub_columns(n: Node2D) -> void:
	var font: Font = UiKit.display()
	var green := Color(0.17, 0.32, 0.23)
	var x := -2450.0
	while x <= 2450.0:
		n.draw_rect(Rect2(x - 38, -1000, 76, 860), green)
		n.draw_rect(Rect2(x - 54, -1000, 108, 18), green.darkened(0.35))
		n.draw_rect(Rect2(x - 54, -164, 108, 24), green.darkened(0.35))
		n.draw_rect(Rect2(x - 38, -1000, 10, 860), Color(0.45, 0.64, 0.48))
		n.draw_rect(Rect2(x + 22, -1000, 16, 860), green.darkened(0.45))
		var ry := -970.0
		while ry < -170.0:
			n.draw_circle(Vector2(x - 14, ry), 3.0, Color(0.32, 0.48, 0.36))
			n.draw_circle(Vector2(x + 10, ry), 3.0, Color(0.1, 0.18, 0.13))
			ry += 64.0
		n.draw_rect(Rect2(x - 32, -470, 64, 74), Color(0.95, 0.95, 0.9))
		n.draw_circle(Vector2(x, -433), 24.0, Color(1.3, 0.95, 0.12))
		UiKit.text(n, font, Vector2(x, -420), "9", 32, Color(0.06, 0.05, 0.02), 1, 0, Color(0, 0, 0, 0), false)
		x += 700.0

func _sub_ceiling(n: Node2D) -> void:
	var font: Font = UiKit.display()
	_grad_rect(n, -3400, -1500, 3400, -930, Color(0.04, 0.045, 0.04), Color(0.15, 0.16, 0.14))
	var jx := -3400.0
	while jx < 3400.0:
		n.draw_rect(Rect2(jx, -1500, 40, 572), Color(0.08, 0.09, 0.08))
		jx += 350.0
	n.draw_rect(Rect2(-3400, -944, 6800, 16), Color(0.22, 0.24, 0.2))
	var fx := -2800.0
	var i := 0
	while fx <= 2800.0:
		n.draw_line(Vector2(fx - 100, -930), Vector2(fx - 100, -912), Color(0.1, 0.1, 0.1), 3.0)
		n.draw_line(Vector2(fx + 100, -930), Vector2(fx + 100, -912), Color(0.1, 0.1, 0.1), 3.0)
		n.draw_rect(Rect2(fx - 150, -914, 300, 18), Color(0.3, 0.32, 0.3))
		var dead := i == 3
		n.draw_rect(Rect2(fx - 140, -898, 280, 7), Color(0.35, 0.38, 0.34) if dead else Color(1.7, 1.9, 1.6))
		if not dead:
			_soft_glow(n, Vector2(fx, -890), Vector2(380, 90), Color(1.2, 1.4, 1.1, 0.25), 6)
			n.draw_colored_polygon(PackedVector2Array([Vector2(fx - 140, -890), Vector2(fx + 140, -890), Vector2(fx + 420, -150), Vector2(fx - 420, -150)]), Color(0.9, 1.0, 0.85, 0.03))
		fx += 560.0
		i += 1
	# hanging direction sign
	var hx := 1450.0
	n.draw_line(Vector2(hx - 260, -930), Vector2(hx - 260, -880), Color(0.1, 0.1, 0.1), 4.0)
	n.draw_line(Vector2(hx + 260, -930), Vector2(hx + 260, -880), Color(0.1, 0.1, 0.1), 4.0)
	n.draw_rect(Rect2(hx - 330, -882, 660, 66), Color(0.03, 0.03, 0.035))
	UiKit.text(n, font, Vector2(hx, -836), "<  DOWNTOWN      UPTOWN  >", 30, Color(1.4, 1.4, 1.4), 1, 0, Color(0, 0, 0, 0), false)

func _sub_floor(n: Node2D) -> void:
	var font: Font = UiKit.display()
	var y0 := -175.0
	_grad_rect(n, -3400, y0, 3400, 700, Color(0.46, 0.47, 0.42), Color(0.12, 0.12, 0.11))
	_floor_joints(n, y0 + 52.0, 700.0, Color(0.0, 0.0, 0.0, 0.1), 280.0, 26.0, 1.16)
	n.draw_rect(Rect2(-3400, y0, 6800, 10), Color(0.78, 0.79, 0.74))
	n.draw_rect(Rect2(-3400, y0 + 10, 6800, 6), Color(0.1, 0.1, 0.09))
	n.draw_rect(Rect2(-3400, y0 + 16, 6800, 36), Color(1.3, 0.95, 0.1))
	var dx := -3400.0
	while dx < 3400.0:
		n.draw_circle(Vector2(dx, y0 + 25.0), 4.0, Color(0.72, 0.5, 0.04))
		n.draw_circle(Vector2(dx + 11.0, y0 + 42.0), 4.0, Color(0.72, 0.5, 0.04))
		dx += 22.0
	for tx: float in [-1700.0, 0.0, 1700.0]:
		UiKit.text(n, font, Vector2(tx, -80), "STAND BEHIND THE YELLOW LINE", 28, Color(1, 1, 1, 0.22), 1, 0, Color(0, 0, 0, 0), false)
	var r := RandomNumberGenerator.new()
	r.seed = 660
	for i in range(70):
		var c := Vector2(r.randf_range(-3200, 3200), r.randf_range(-100, 620))
		var s := r.randf_range(5.0, 11.0) * (1.0 + (c.y + 100.0) / 500.0)
		_ellipse(n, c, Vector2(s, s * 0.4), Color(0.05, 0.05, 0.04, 0.35))
	var fx := -2800.0
	while fx <= 2800.0:
		_ellipse(n, Vector2(fx * 1.1, -20), Vector2(260, 18), Color(1.0, 1.1, 0.95, 0.06))
		fx += 560.0
	n.draw_line(Vector2(-3400, 0), Vector2(3400, 0), Color(0.0, 0.0, 0.0, 0.12), 3.0)

func _sub_fg(n: Node2D) -> void:
	for sx: float in [-2050.0, 2050.0]:
		n.draw_rect(Rect2(sx - 90, -1600, 180, 2400), Color(0.02, 0.035, 0.025, 0.97))
		var lit := sx + 60.0 if sx < 0.0 else sx - 90.0
		n.draw_rect(Rect2(lit, -1600, 30, 2400), Color(0.2, 0.34, 0.22, 0.9))
	_grad_rect(n, -2600, 480, 2600, 900, Color(0, 0, 0, 0.0), Color(0, 0, 0, 0.35))

func _lamps_subway() -> void:
	var fx := -2800.0
	var i := 0
	while fx <= 2800.0:
		if i != 3:
			_lamp(wall_lamps, "line", Vector2(fx - 140, -894), Vector2(fx + 140, -894), Color(1.6, 1.8, 1.5, 0.7), i % 3, 6.0)
		fx += 560.0
		i += 1
	for p: float in [-1120.0, 0.0, 1120.0]:
		_lamp(floor_lamps, "pool", Vector2(p, 40), Vector2(460, 46), Color(1.0, 1.15, 0.9, 0.2), 0)

# ---------------------------------------------------------------- Boardwalk Pier -----------
## Boardwalk Pier: bright beach afternoon. Ocean and a slowly turning Ferris wheel out on the
## pier, food shacks with striped awnings, a wood rail, plank floor and pennants overhead.
func _build_boardwalk() -> void:
	_add_layer("sky", 0.0, 0.0, _beach_sky, -100)
	anim_layers.append(_add_layer("gulls", 0.06, 0.02, _beach_gulls, -98))
	_add_layer("ocean", 0.12, 0.04, _beach_ocean, -97)
	_add_layer("pier", 0.24, 0.07, _beach_pier, -95)
	anim_layers.append(_add_layer("wheel", 0.24, 0.07, _beach_wheel, -94))
	_add_layer("stalls", 0.46, 0.12, _beach_stalls, -88)
	_add_layer("rail", 0.62, 0.16, _beach_rail, -80)
	_crowd_layer("crowd_far", 0.7, 0.18, -75, _seed_day(0))
	_crowd_layer("crowd_near", 0.82, 0.2, -65, _seed_day(1))
	_add_layer("floor", 1.0, 1.0, _beach_floor, -50)
	_add_layer("bounds", 1.0, 1.0, _paint_bounds, 8)
	_add_fg("fg", 1.28, 1.0, _beach_fg, 50)

func _beach_sky(n: Node2D) -> void:
	_grad_rect(n, -3600, -2400, 3600, -820, Color(0.1, 0.46, 0.86), Color(0.36, 0.7, 0.95))
	_grad_rect(n, -3600, -820, 3600, -430, Color(0.36, 0.7, 0.95), Color(1.0, 0.86, 0.72))
	_grad_rect(n, -3600, -430, 3600, 1200, Color(1.0, 0.86, 0.72), Color(1.0, 0.8, 0.66))
	var sun := Vector2(1250, -690)
	_soft_glow(n, sun, Vector2(900, 520), Color(1.8, 1.4, 0.9, 0.5), 10)
	n.draw_circle(sun, 76.0, Color(2.2, 1.9, 1.4))
	for c in [[-2100.0, -820.0, 360.0, 56.0], [-700.0, -880.0, 260.0, 42.0], [2300.0, -840.0, 420.0, 54.0], [-200.0, -560.0, 520.0, 26.0]]:
		_ellipse(n, Vector2(c[0], c[1]), Vector2(c[2], c[3]), Color(1, 1, 1, 0.55))
		_ellipse(n, Vector2(c[0] - c[2] * 0.25, c[1] - c[3] * 0.7), Vector2(c[2] * 0.5, c[3] * 0.9), Color(1, 1, 1, 0.6))

func _beach_gulls(n: Node2D) -> void:
	for i in range(6):
		var fi := float(i)
		var x := fposmod(fi * 1130.0 + t * (40.0 + fi * 9.0), 6400.0) - 3200.0
		var y := -860.0 + fi * 40.0 + sin(t * 0.7 + fi) * 18.0
		var flap := sin(t * 5.0 + fi * 1.7) * 10.0
		var s := 1.0 - fi * 0.08
		n.draw_polyline(PackedVector2Array([Vector2(x - 26 * s, y - flap * s), Vector2(x - 10 * s, y - 6 * s), Vector2(x, y),
			Vector2(x + 10 * s, y - 6 * s), Vector2(x + 26 * s, y - flap * s)]), Color(0.22, 0.24, 0.3, 0.75), 3.0)

func _beach_ocean(n: Node2D) -> void:
	var hz := -480.0
	_grad_rect(n, -3600, hz, 3600, -330, Color(0.1, 0.4, 0.62), Color(0.1, 0.5, 0.64))
	_grad_rect(n, -3600, -330, 3600, -262, Color(0.1, 0.5, 0.64), Color(0.32, 0.72, 0.72))
	var r := RandomNumberGenerator.new()
	r.seed = 701
	for i in range(90):
		var y := r.randf_range(hz + 4, -270)
		var spread := (y - hz) * 1.6 + 60.0
		var x := 1120.0 + r.randf_range(-spread, spread)
		n.draw_line(Vector2(x, y), Vector2(x + r.randf_range(20, 70), y), Color(1.8, 1.6, 1.2, r.randf_range(0.3, 0.7)), 2.0)
	for i in range(34):
		var y2 := r.randf_range(hz + 10, -275)
		var x2 := r.randf_range(-3400, 3400)
		n.draw_line(Vector2(x2, y2), Vector2(x2 + r.randf_range(80, 260), y2), Color(0.8, 0.95, 1.0, 0.18), 2.0)
	n.draw_line(Vector2(-3600, hz), Vector2(3600, hz), Color(0.75, 0.85, 0.95, 0.6), 2.0)
	# sailboat and a freighter on the horizon
	n.draw_colored_polygon(PackedVector2Array([Vector2(-1500, hz - 8), Vector2(-1500, hz - 92), Vector2(-1446, hz - 8)]), Color(0.98, 0.97, 0.94))
	n.draw_colored_polygon(PackedVector2Array([Vector2(-1508, hz - 10), Vector2(-1508, hz - 70), Vector2(-1540, hz - 10)]), Color(0.9, 0.9, 0.88))
	n.draw_rect(Rect2(-1550, hz - 8, 116, 10), Color(0.2, 0.22, 0.3))
	n.draw_rect(Rect2(2050, hz - 26, 420, 26), Color(0.28, 0.32, 0.4))
	n.draw_rect(Rect2(2380, hz - 62, 60, 36), Color(0.32, 0.36, 0.44))
	# surf line + sand
	var foam := PackedVector2Array()
	var fx := -3600.0
	while fx <= 3600.0:
		foam.append(Vector2(fx, -264 + sin(fx * 0.012) * 4.0))
		fx += 60.0
	n.draw_polyline(foam, Color(1.0, 1.0, 1.0, 0.75), 6.0)
	_grad_rect(n, -3600, -262, 3600, -100, Color(0.96, 0.86, 0.64), Color(0.88, 0.74, 0.52))
	var umbrellas := [[-2200.0, Color(0.95, 0.25, 0.2)], [-1650.0, Color(0.2, 0.6, 0.9)], [-320.0, Color(1.0, 0.8, 0.2)], [620.0, Color(0.95, 0.3, 0.55)], [1900.0, Color(0.2, 0.75, 0.5)]]
	for u in umbrellas:
		var ux: float = u[0]
		var uc: Color = u[1]
		n.draw_line(Vector2(ux, -150), Vector2(ux + 6, -236), Color(0.95, 0.95, 0.95), 3.0)
		var dome := PackedVector2Array()
		for k in range(13):
			var a := PI + PI * float(k) / 12.0
			dome.append(Vector2(ux + 6 + cos(a) * 64.0, -232 + sin(a) * 30.0))
		n.draw_colored_polygon(dome, uc)
		n.draw_line(Vector2(ux - 58, -232), Vector2(ux + 70, -232), uc.darkened(0.3), 3.0)
	# lifeguard tower
	var lx := -960.0
	n.draw_line(Vector2(lx - 50, -140), Vector2(lx - 36, -260), Color(0.85, 0.85, 0.82), 6.0)
	n.draw_line(Vector2(lx + 50, -140), Vector2(lx + 36, -260), Color(0.85, 0.85, 0.82), 6.0)
	n.draw_rect(Rect2(lx - 62, -340, 124, 82), Color(0.95, 0.3, 0.24))
	n.draw_rect(Rect2(lx - 44, -322, 88, 34), Color(0.2, 0.3, 0.42))
	n.draw_colored_polygon(PackedVector2Array([Vector2(lx - 76, -340), Vector2(lx + 76, -340), Vector2(lx, -384)]), Color(0.98, 0.96, 0.9))

func _beach_pier(n: Node2D) -> void:
	var deck := -330.0
	var wood := Color(0.42, 0.34, 0.28)
	n.draw_rect(Rect2(-3000, deck, 6400, 16), wood)
	var px := -3000.0
	while px < 3400.0:
		n.draw_line(Vector2(px, deck + 16), Vector2(px, deck + 70), wood.darkened(0.25), 8.0)
		px += 90.0
	# wooden coaster on the left end
	var white := Color(0.94, 0.92, 0.88)
	var track := PackedVector2Array()
	var cx := -2700.0
	while cx <= -1000.0:
		var f := (cx + 2700.0) / 1700.0
		var y := deck - 70.0 - 300.0 * absf(sin(f * PI * 1.6)) * (1.0 - f * 0.35)
		track.append(Vector2(cx, y))
		cx += 34.0
	for i in range(track.size()):
		if i % 2 == 0:
			n.draw_line(track[i], Vector2(track[i].x, deck), Color(0.86, 0.84, 0.8, 0.85), 3.0)
		if i % 4 == 0 and i + 2 < track.size():
			n.draw_line(track[i], Vector2(track[i + 2].x, deck), Color(0.86, 0.84, 0.8, 0.6), 2.0)
	n.draw_polyline(track, white, 8.0)
	n.draw_polyline(track, Color(0.92, 0.2, 0.2), 3.0)
	# drop tower with its ring
	var tx := 1750.0
	n.draw_line(Vector2(tx, deck), Vector2(tx, -980), Color(0.88, 0.88, 0.92), 18.0)
	n.draw_line(Vector2(tx - 5, deck), Vector2(tx - 5, -980), white, 4.0)
	n.draw_rect(Rect2(tx - 54, -560, 108, 40), Color(0.15, 0.55, 0.8))
	n.draw_rect(Rect2(tx - 54, -560, 108, 10), Color(1.0, 0.8, 0.2))
	n.draw_colored_polygon(PackedVector2Array([Vector2(tx, -980), Vector2(tx + 70, -960), Vector2(tx, -940)]), Color(0.92, 0.2, 0.2))
	# pavilion with a dome at the far end
	var vx := 2600.0
	n.draw_rect(Rect2(vx - 220, deck - 150, 440, 150), Color(0.96, 0.92, 0.86))
	var dome := PackedVector2Array()
	for k in range(17):
		var a := PI + PI * float(k) / 16.0
		dome.append(Vector2(vx + cos(a) * 170.0, deck - 150 + sin(a) * 110.0))
	n.draw_colored_polygon(dome, Color(0.3, 0.62, 0.62))
	for k in range(5):
		n.draw_rect(Rect2(vx - 190 + k * 84, deck - 120, 40, 90), Color(0.25, 0.32, 0.4))

func _beach_wheel(n: Node2D) -> void:
	var hub := Vector2(380, -590)
	var rad := 225.0
	var steel := Color(0.96, 0.96, 0.98)
	n.draw_line(hub, Vector2(hub.x - 130, -330), Color(0.82, 0.82, 0.86), 10.0)
	n.draw_line(hub, Vector2(hub.x + 130, -330), Color(0.82, 0.82, 0.86), 10.0)
	var spin := t * 0.12
	n.draw_arc(hub, rad, 0.0, TAU, 64, steel, 6.0)
	n.draw_arc(hub, rad * 0.92, 0.0, TAU, 64, Color(0.84, 0.84, 0.9), 3.0)
	for i in range(16):
		var a := spin + TAU * float(i) / 16.0
		var p := hub + Vector2(cos(a), sin(a)) * rad
		n.draw_line(hub, p, Color(0.88, 0.88, 0.92, 0.9), 2.0)
		n.draw_circle(p, 5.0, Color(1.6, 1.4, 0.9, 0.85))
	var cols := [Color(0.95, 0.22, 0.2), Color(1.0, 0.8, 0.15), Color(0.15, 0.7, 0.75), Color(0.97, 0.97, 0.94)]
	for i in range(12):
		var a2 := spin + TAU * float(i) / 12.0
		var p2 := hub + Vector2(cos(a2), sin(a2)) * rad
		var gc: Color = cols[i % cols.size()]
		n.draw_line(p2, p2 + Vector2(0, 14), Color(0.5, 0.5, 0.55), 2.0)
		n.draw_colored_polygon(PackedVector2Array([p2 + Vector2(-18, 12), p2 + Vector2(18, 12), p2 + Vector2(14, 42), p2 + Vector2(-14, 42)]), gc)
		n.draw_rect(Rect2(p2.x - 20, p2.y + 8, 40, 6), gc.darkened(0.3))
	n.draw_circle(hub, 22.0, Color(0.72, 0.72, 0.76))
	n.draw_circle(hub, 10.0, Color(0.95, 0.3, 0.3))

func _beach_booth(n: Node2D, x: float, w: float, h: float, label: String, wall: Color, stripe: Color, font: Font) -> void:
	var base := -130.0
	var top := base - h
	n.draw_rect(Rect2(x, top, w, h), wall)
	var y := top + 20.0
	while y < base:
		n.draw_line(Vector2(x, y), Vector2(x + w, y), wall.darkened(0.16), 2.0)
		y += 22.0
	n.draw_rect(Rect2(x + w - 12, top, 12, h), wall.darkened(0.25))
	var win := Rect2(x + w * 0.12, top + h * 0.34, w * 0.76, h * 0.32)
	n.draw_rect(win, Color(0.18, 0.11, 0.08))
	_sil_person(n, win.get_center().x - w * 0.12, win.end.y, h * 0.3, Color(0.32, 0.2, 0.14))
	n.draw_rect(Rect2(x + w * 0.08, win.end.y, w * 0.84, 14), Color(0.94, 0.92, 0.86))
	n.draw_rect(Rect2(x + w * 0.06, top - 92, w * 0.88, 80), Color(0.98, 0.96, 0.9))
	n.draw_rect(Rect2(x + w * 0.06, top - 92, w * 0.88, 80), stripe.darkened(0.2), false, 5.0)
	n.draw_line(Vector2(x + w * 0.2, top - 12), Vector2(x + w * 0.2, top), Color(0.3, 0.25, 0.2), 5.0)
	n.draw_line(Vector2(x + w * 0.8, top - 12), Vector2(x + w * 0.8, top), Color(0.3, 0.25, 0.2), 5.0)
	UiKit.text(n, font, Vector2(x + w * 0.5, top - 36), label, 38, stripe.darkened(0.35), 1, 0, Color(0, 0, 0, 0), false)
	var aw_top := top + h * 0.18
	var aw_bot := top + h * 0.31
	var span := w + 40.0
	var count := maxi(int(ceilf(span / 48.0)), 1)
	var sw := span / float(count)
	for k in range(count):
		var sx := x - 20.0 + float(k) * sw
		var c := stripe if k % 2 == 0 else Color(0.98, 0.97, 0.94)
		n.draw_colored_polygon(PackedVector2Array([Vector2(sx + 6, aw_top), Vector2(sx + sw + 6, aw_top), Vector2(sx + sw, aw_bot), Vector2(sx, aw_bot)]), c)
		n.draw_circle(Vector2(sx + sw * 0.5, aw_bot), sw * 0.5, c)

func _beach_stalls(n: Node2D) -> void:
	var font: Font = UiKit.display()
	_palm(n, Vector2(-1180, -130), 560.0, 0.25, Color(0.55, 0.44, 0.34), Color(0.24, 0.5, 0.22), 210.0, 71)
	_palm(n, Vector2(1060, -130), 500.0, -0.2, Color(0.55, 0.44, 0.34), Color(0.24, 0.5, 0.22), 190.0, 72)
	_beach_booth(n, -2560, 560, 380, "FUNNEL CAKE", Color(0.38, 0.64, 0.7), Color(0.9, 0.2, 0.2), font)
	_beach_booth(n, -1880, 500, 340, "ARCADE", Color(0.96, 0.86, 0.6), Color(0.52, 0.26, 0.78), font)
	_beach_booth(n, 1240, 520, 360, "TACOS", Color(0.96, 0.62, 0.46), Color(0.18, 0.58, 0.34), font)
	_beach_booth(n, 1900, 620, 400, "SURF SHOP", Color(0.98, 0.95, 0.9), Color(0.15, 0.45, 0.85), font)
	# surfboards leaning on the surf shop
	var boards := [[2560.0, Color(1.0, 0.45, 0.2)], [2610.0, Color(0.2, 0.75, 0.8)], [2660.0, Color(1.0, 0.85, 0.3)]]
	for b in boards:
		var bx: float = b[0]
		var bc: Color = b[1]
		_ellipse(n, Vector2(bx, -290), Vector2(24, 160), bc)
		n.draw_line(Vector2(bx, -440), Vector2(bx, -140), bc.darkened(0.3), 2.0)
	# boardwalk lamp posts
	for lx: float in [-780.0, 780.0]:
		n.draw_rect(Rect2(lx - 20, -150, 40, 22), Color(0.12, 0.2, 0.18))
		n.draw_line(Vector2(lx, -130), Vector2(lx, -560), Color(0.12, 0.2, 0.18), 12.0)
		n.draw_line(Vector2(lx - 4, -130), Vector2(lx - 4, -560), Color(0.4, 0.5, 0.46), 3.0)
		n.draw_circle(Vector2(lx, -596), 34.0, Color(1.1, 1.08, 1.0))
		n.draw_circle(Vector2(lx - 10, -606), 12.0, Color(1.5, 1.5, 1.4))
		n.draw_rect(Rect2(lx - 22, -566, 44, 12), Color(0.12, 0.2, 0.18))

func _beach_rail(n: Node2D) -> void:
	var font: Font = UiKit.display()
	var wood := Color(0.64, 0.5, 0.35)
	var dark := Color(0.4, 0.3, 0.21)
	var hi := Color(0.9, 0.76, 0.58)
	var bx := -3200.0
	while bx <= 3200.0:
		n.draw_line(Vector2(bx, -322), Vector2(bx, -130), Color(0.56, 0.43, 0.3, 0.92), 5.0)
		bx += 65.0
	n.draw_rect(Rect2(-3200, -342, 6400, 20), wood)
	n.draw_rect(Rect2(-3200, -342, 6400, 5), hi)
	n.draw_rect(Rect2(-3200, -250, 6400, 12), wood)
	var x := -3200.0
	while x <= 3200.0:
		n.draw_rect(Rect2(x - 11, -350, 22, 220), dark)
		n.draw_rect(Rect2(x - 11, -350, 7, 220), hi)
		n.draw_rect(Rect2(x - 15, -358, 30, 10), wood)
		x += 260.0
	var lr := Vector2(-600, -262)
	n.draw_arc(lr, 40.0, 0.0, TAU, 32, Color(1.0, 0.45, 0.15), 18.0)
	for k in range(4):
		n.draw_arc(lr, 40.0, float(k) * PI * 0.5 - 0.22, float(k) * PI * 0.5 + 0.22, 6, Color(0.98, 0.96, 0.92), 18.0)
	n.draw_rect(Rect2(500, -300, 200, 70), Color(0.12, 0.3, 0.55))
	n.draw_rect(Rect2(500, -300, 200, 70), Color(0.96, 0.96, 0.92), false, 3.0)
	UiKit.text(n, font, Vector2(600, -256), "PIER 9", 30, Color(0.98, 0.96, 0.9), 1, 0, Color(0, 0, 0, 0), false)

func _beach_floor(n: Node2D) -> void:
	var y0 := -130.0
	_grad_rect(n, -3400, y0, 3400, 700, Color(0.74, 0.57, 0.4), Color(0.42, 0.29, 0.18))
	var r := RandomNumberGenerator.new()
	r.seed = 760
	var yy := y0
	var step := 20.0
	while yy < 700.0:
		var f := (yy - y0) / (700.0 - y0)
		var shade := r.randf_range(-0.07, 0.06)
		if shade < 0.0:
			n.draw_rect(Rect2(-3400, yy, 6800, step), Color(0.1, 0.05, 0.0, -shade * 1.6))
		else:
			n.draw_rect(Rect2(-3400, yy, 6800, step), Color(1.0, 0.92, 0.75, shade * 1.4))
		n.draw_line(Vector2(-3400, yy), Vector2(3400, yy), Color(0.18, 0.11, 0.05, 0.55), 2.0 + f * 2.5)
		var off := r.randf()
		var sc := lerpf(0.6, 1.45, f)
		var i := -18
		while i <= 18:
			var jx := (float(i) + off) * 420.0 * sc
			n.draw_line(Vector2(jx, yy), Vector2(jx, yy + step), Color(0.18, 0.11, 0.05, 0.45), 2.0)
			n.draw_circle(Vector2(jx + 10.0 * sc, yy + step * 0.5), 1.5 + f * 1.5, Color(0.2, 0.14, 0.1, 0.6))
			n.draw_circle(Vector2(jx - 10.0 * sc, yy + step * 0.5), 1.5 + f * 1.5, Color(0.2, 0.14, 0.1, 0.6))
			i += 1
		yy += step
		step *= 1.15
	for k in range(10):
		var c := Vector2(r.randf_range(-3000, 3000), r.randf_range(-80, 520))
		_ellipse(n, c, Vector2(r.randf_range(80, 240), r.randf_range(8, 22)), Color(0.98, 0.88, 0.66, 0.22))
	_grad_rect(n, -3400, y0, 3400, y0 + 44, Color(0.1, 0.05, 0.0, 0.3), Color(0.1, 0.05, 0.0, 0.0))
	_grad_rect(n, -3400, 10, 3400, 160, Color(1, 0.95, 0.85, 0.0), Color(1, 0.95, 0.85, 0.08))
	n.draw_line(Vector2(-3400, 0), Vector2(3400, 0), Color(0.0, 0.0, 0.0, 0.12), 3.0)

func _beach_fg(n: Node2D) -> void:
	var cols := [Color(0.95, 0.25, 0.2), Color(1.0, 0.82, 0.2), Color(0.2, 0.62, 0.9), Color(0.98, 0.98, 0.95), Color(0.25, 0.75, 0.45)]
	var runs := [[Vector2(-2700, -1010), Vector2(-700, -960)], [Vector2(700, -960), Vector2(2700, -1010)]]
	for run in runs:
		var a: Vector2 = run[0]
		var b: Vector2 = run[1]
		var pts := _sag(n, a, b, 120.0, Color(0.25, 0.2, 0.16), 3.0)
		for i in range(pts.size() - 1):
			var p := pts[i]
			var q := pts[i + 1]
			var pc: Color = cols[i % cols.size()]
			n.draw_colored_polygon(PackedVector2Array([p, q, (p + q) * 0.5 + Vector2(0, 62)]), pc)
	for sx: float in [-1950.0, 1950.0]:
		for k in range(2):
			var px := sx + (float(k) * 150.0 - 75.0)
			var py := 420.0 - float(k) * 40.0
			n.draw_rect(Rect2(px - 55, py, 110, 500), Color(0.24, 0.16, 0.1, 0.97))
			n.draw_rect(Rect2(px - 55, py, 18, 500), Color(0.42, 0.3, 0.2, 0.97))
			_ellipse(n, Vector2(px, py), Vector2(55, 14), Color(0.46, 0.34, 0.22, 0.97))
		n.draw_arc(Vector2(sx, 470), 90.0, 0.2, PI - 0.2, 16, Color(0.75, 0.62, 0.4, 0.95), 10.0)

# ---------------------------------------------------------------- Neon Chop Shop -----------
## Neon Chop Shop: a rain-soaked back alley. Red CHOP SHOP sign over a half-open roll door, a
## car up on the lift, a cyan blade sign, fire escapes, and every light smeared in the wet.
func _build_neon_alley() -> void:
	_add_layer("sky", 0.0, 0.0, _alley_sky, -100)
	_add_layer("far", 0.2, 0.06, _alley_far, -95)
	_add_layer("walls", 0.36, 0.1, _alley_walls, -91)
	_add_layer("shop", 0.46, 0.12, _alley_shop, -88)
	anim_layers.append(_add_layer("signs", 0.46, 0.12, _alley_signs, -86))
	_add_layer("props", 0.62, 0.16, _alley_props, -78)
	_crowd_layer("crowd_near", 0.8, 0.2, -65, _seed_alley())
	_add_layer("floor", 1.0, 1.0, _alley_floor, -50)
	_add_layer("bounds", 1.0, 1.0, _paint_bounds, 8)
	_seed_rain(44)
	mood = _add_layer("rain", 0.72, 0.18, _paint_rain, -62)
	_lamps_alley()
	_mount_lights(0.46, 0.12)
	_add_fg("fg", 1.3, 1.0, _alley_fg, 45)

func _alley_sky(n: Node2D) -> void:
	_grad_rect(n, -3600, -2400, 3600, -700, Color(0.02, 0.01, 0.03), Color(0.1, 0.03, 0.07))
	_grad_rect(n, -3600, -700, 3600, 1200, Color(0.1, 0.03, 0.07), Color(0.22, 0.05, 0.1))
	_soft_glow(n, Vector2(0, -700), Vector2(1600, 420), Color(1.4, 0.2, 0.35, 0.2), 8)

func _alley_far(n: Node2D) -> void:
	var r := RandomNumberGenerator.new()
	r.seed = 801
	var x := -2000.0
	while x < 2000.0:
		var w := r.randf_range(140.0, 260.0)
		var top := r.randf_range(-1300.0, -900.0)
		n.draw_rect(Rect2(x, top, w, 900.0), Color(0.06, 0.03, 0.07))
		var wy := top + 20.0
		while wy < -300.0:
			if r.randf() < 0.3:
				var wc := Color(1.6, 0.3, 0.6, 0.4) if r.randf() < 0.5 else Color(0.3, 1.2, 1.6, 0.35)
				n.draw_rect(Rect2(x + r.randf_range(10, w - 40), wy, 22, 10), wc)
			wy += 34.0
		x += w + 20.0
	_soft_glow(n, Vector2(-300, -980), Vector2(90, 260), Color(2.0, 0.3, 0.8, 0.35), 6)
	_soft_glow(n, Vector2(420, -920), Vector2(70, 220), Color(0.3, 1.5, 2.0, 0.3), 6)
	_grad_rect(n, -2400, -700, 2400, -300, Color(0.4, 0.08, 0.14, 0.0), Color(0.5, 0.1, 0.16, 0.45))

func _alley_walls(n: Node2D) -> void:
	var font: Font = UiKit.display()
	var r := RandomNumberGenerator.new()
	r.seed = 811
	# left: old brick with a fire escape
	var lx0 := -3100.0
	var lx1 := -820.0
	_grad_rect(n, lx0, -1500, lx1, -120, Color(0.12, 0.05, 0.06), Color(0.24, 0.09, 0.1))
	var y := -1500.0
	var row := 0
	while y < -120.0:
		n.draw_line(Vector2(lx0, y), Vector2(lx1, y), Color(0.05, 0.02, 0.03, 0.5), 2.0)
		var bx := lx0 + (0.0 if row % 2 == 0 else 45.0)
		while bx < lx1:
			n.draw_line(Vector2(bx, y), Vector2(bx, y + 30.0), Color(0.05, 0.02, 0.03, 0.4), 2.0)
			bx += 90.0
		y += 30.0
		row += 1
	for fy: float in [-1240.0, -880.0, -520.0]:
		for wxi in range(4):
			var wx := lx0 + 200.0 + float(wxi) * 520.0
			var lit := r.randf() < 0.45
			var wc := Color(0.04, 0.03, 0.05)
			if lit:
				wc = Color(1.4, 0.3, 0.7, 0.75) if r.randf() < 0.5 else Color(0.3, 1.1, 1.4, 0.7)
			n.draw_rect(Rect2(wx - 6, fy - 6, 192, 232), Color(0.08, 0.04, 0.05))
			n.draw_rect(Rect2(wx, fy, 180, 220), wc)
			n.draw_line(Vector2(wx + 90, fy), Vector2(wx + 90, fy + 220), Color(0.05, 0.03, 0.04), 6.0)
			if r.randf() < 0.4:
				n.draw_rect(Rect2(wx + 30, fy + 220, 120, 60), Color(0.3, 0.3, 0.32))
				n.draw_line(Vector2(wx + 30, fy + 240), Vector2(wx + 150, fy + 240), Color(0.15, 0.15, 0.16), 3.0)
	var iron := Color(0.03, 0.03, 0.04)
	for py: float in [-1010.0, -650.0, -290.0]:
		n.draw_rect(Rect2(-2500, py, 900, 12), iron)
		n.draw_line(Vector2(-2500, py - 70), Vector2(-1600, py - 70), iron, 4.0)
		var rx := -2500.0
		while rx <= -1600.0:
			n.draw_line(Vector2(rx, py - 70), Vector2(rx, py), iron, 3.0)
			rx += 45.0
		n.draw_line(Vector2(-2450, py), Vector2(-1700, py - 348), iron, 8.0)
		n.draw_line(Vector2(-2450, py - 60), Vector2(-1700, py - 408), iron, 3.0)
	n.draw_line(Vector2(-1660, -290), Vector2(-1660, -120), iron, 4.0)
	n.draw_line(Vector2(-1620, -290), Vector2(-1620, -120), iron, 4.0)
	# right: stucco block with a gutter pipe and the tattoo parlor sign
	var rx0 := 820.0
	var rx1 := 3100.0
	_grad_rect(n, rx0, -1500, rx1, -120, Color(0.09, 0.08, 0.11), Color(0.17, 0.14, 0.18))
	for fy2: float in [-1240.0, -880.0]:
		for wxi2 in range(4):
			var wx2 := rx0 + 260.0 + float(wxi2) * 500.0
			var lit2 := r.randf() < 0.4
			n.draw_rect(Rect2(wx2, fy2, 160, 200), Color(1.2, 0.85, 0.5, 0.6) if lit2 else Color(0.04, 0.035, 0.05))
			n.draw_rect(Rect2(wx2, fy2, 160, 200), Color(0.05, 0.04, 0.06), false, 6.0)
	n.draw_line(Vector2(900, -1500), Vector2(900, -130), Color(0.2, 0.2, 0.22), 18.0)
	n.draw_line(Vector2(894, -1500), Vector2(894, -130), Color(0.3, 1.2, 1.5, 0.4), 2.0)
	var pink := Color(2.4, 0.3, 1.3)
	n.draw_rect(Rect2(1300, -690, 420, 120), Color(0.06, 0.02, 0.05))
	n.draw_rect(Rect2(1300, -690, 420, 120), pink, false, 5.0)
	UiKit.text(n, font, Vector2(1510, -608), "TATTOO", 70, pink, 1, 0, Color(1.0, 0.2, 0.6, 1.0), false)
	n.draw_rect(Rect2(1380, -470, 280, 340), Color(0.12, 0.04, 0.08))
	n.draw_rect(Rect2(1400, -450, 240, 160), Color(1.4, 0.3, 0.8, 0.55))
	# overhead cables with bare bulbs across the alley mouth
	for cab in [[Vector2(-1600, -980), Vector2(1600, -940), 90.0], [Vector2(-1500, -900), Vector2(1500, -960), 70.0]]:
		var a: Vector2 = cab[0]
		var b: Vector2 = cab[1]
		var dr: float = cab[2]
		var pts := _sag(n, a, b, dr, Color(0.02, 0.02, 0.03), 3.0)
		for i in range(1, pts.size() - 1, 2):
			n.draw_circle(pts[i] + Vector2(0, 8), 6.0, Color(2.0, 1.3, 0.6))
			_soft_glow(n, pts[i] + Vector2(0, 8), Vector2(40, 40), Color(2.0, 1.2, 0.5, 0.25), 4)

func _alley_shop(n: Node2D) -> void:
	var font: Font = UiKit.display()
	var x0 := -820.0
	var x1 := 820.0
	var base := -120.0
	_grad_rect(n, x0, -1400, x1, base, Color(0.1, 0.09, 0.12), Color(0.17, 0.15, 0.18))
	var y := -1400.0
	while y < base:
		n.draw_line(Vector2(x0, y), Vector2(x1, y), Color(0, 0, 0, 0.28), 2.0)
		y += 46.0
	n.draw_rect(Rect2(x0 - 20, -1420, 40, 1300), Color(0.06, 0.05, 0.07))
	n.draw_rect(Rect2(x1 - 20, -1420, 40, 1300), Color(0.06, 0.05, 0.07))
	# garage interior: warm work light, a car up on the lift, welding sparks
	var dx0 := -560.0
	var dx1 := 260.0
	var dy0 := -500.0
	_grad_rect(n, dx0, dy0, dx1, base, Color(1.0, 0.5, 0.22), Color(0.42, 0.18, 0.08))
	for px: float in [-490.0, 190.0]:
		n.draw_rect(Rect2(px - 14, dy0 + 40, 28, base - dy0 - 40), Color(0.2, 0.12, 0.08))
		n.draw_rect(Rect2(px - 40, -300, 80, 14), Color(0.25, 0.15, 0.1))
	n.draw_rect(Rect2(-520, -300, 740, 12), Color(0.25, 0.15, 0.1))
	_car(n, -150.0, -300.0, 560.0, 170.0, Color(0.1, 0.05, 0.06), false)
	for k in range(3):
		_ellipse(n, Vector2(-510 + k * 70, base - 30), Vector2(30, 30), Color(0.04, 0.03, 0.03))
		_ellipse(n, Vector2(-510 + k * 70, base - 30), Vector2(12, 12), Color(0.3, 0.18, 0.1))
	var spark := Vector2(60, -250)
	_soft_glow(n, spark, Vector2(160, 140), Color(1.4, 1.7, 2.4, 0.5), 6)
	var r := RandomNumberGenerator.new()
	r.seed = 821
	for k in range(16):
		var a := r.randf_range(0.2, PI - 0.2)
		var l := r.randf_range(30, 110)
		n.draw_line(spark, spark + Vector2(cos(a), sin(a)) * l, Color(2.4, 1.8, 0.8, 0.8), 2.0)
	# half-open roll door
	var slat := dy0
	while slat < -380.0:
		n.draw_rect(Rect2(dx0, slat, dx1 - dx0, 16), Color(0.3, 0.3, 0.33))
		n.draw_line(Vector2(dx0, slat + 15), Vector2(dx1, slat + 15), Color(0.12, 0.12, 0.14), 2.0)
		slat += 16.0
	n.draw_rect(Rect2(dx0, -384, dx1 - dx0, 10), Color(0.18, 0.18, 0.2))
	n.draw_rect(Rect2(dx0 - 16, dy0 - 16, dx1 - dx0 + 32, 16), Color(0.05, 0.05, 0.06))
	# side door
	n.draw_rect(Rect2(400, -420, 160, 300), Color(0.05, 0.05, 0.07))
	n.draw_rect(Rect2(400, -420, 160, 300), Color(0.25, 0.25, 0.3), false, 5.0)
	n.draw_circle(Vector2(535, -270), 6.0, Color(0.6, 0.6, 0.65))
	# the big red sign
	var red := Color(2.6, 0.22, 0.3)
	n.draw_rect(Rect2(-520, -705, 880, 150), Color(0.05, 0.02, 0.03))
	n.draw_rect(Rect2(-520, -705, 880, 150), red, false, 5.0)
	n.draw_line(Vector2(-400, -705), Vector2(-400, -760), Color(0.06, 0.05, 0.07), 6.0)
	n.draw_line(Vector2(240, -705), Vector2(240, -760), Color(0.06, 0.05, 0.07), 6.0)
	UiKit.text(n, font, Vector2(-80, -603), "CHOP SHOP", 108, red, 1, 0, Color(1.0, 0.1, 0.15, 1.0), false)
	UiKit.text(n, font, Vector2(-80, -520), "PARTS  /  PAINT  /  NO QUESTIONS", 28, Color(0.4, 1.6, 2.0), 1, 0, Color(0, 0, 0, 0), false)
	# graffiti on the facade
	var tags := [[480.0, -820.0, 260.0, 170.0, Color(0.9, 0.2, 0.5, 0.6)], [560.0, -700.0, 200.0, 120.0, Color(0.1, 0.8, 0.9, 0.5)]]
	for g in tags:
		var gx: float = g[0]
		var gy: float = g[1]
		var gw: float = g[2]
		var gh: float = g[3]
		var gc: Color = g[4]
		n.draw_colored_polygon(PackedVector2Array([Vector2(gx + 16, gy), Vector2(gx + gw, gy + 20), Vector2(gx + gw - 20, gy + gh), Vector2(gx, gy + gh - 24)]), gc)
	UiKit.text(n, font, Vector2(610, -745), "SYN", 70, Color(1.2, 1.1, 1.0, 0.8), 1, 0, Color(0, 0, 0, 0), false)
	# security cam
	n.draw_line(Vector2(760, -900), Vector2(700, -880), Color(0.2, 0.2, 0.22), 6.0)
	n.draw_rect(Rect2(620, -900, 90, 40), Color(0.25, 0.25, 0.28))
	n.draw_circle(Vector2(626, -880), 5.0, Color(2.6, 0.2, 0.2))

func _alley_signs(n: Node2D) -> void:
	var font: Font = UiKit.display()
	var cyan := Color(0.3, 1.7, 2.3)
	var dim := Color(0.08, 0.25, 0.32)
	var bx := -700.0
	n.draw_line(Vector2(-820, -960), Vector2(bx - 45, -960), Color(0.05, 0.05, 0.06), 8.0)
	n.draw_line(Vector2(-820, -420), Vector2(bx - 45, -420), Color(0.05, 0.05, 0.06), 8.0)
	n.draw_rect(Rect2(bx - 45, -1000, 90, 590), Color(0.03, 0.04, 0.06))
	n.draw_rect(Rect2(bx - 45, -1000, 90, 590), cyan, false, 4.0)
	var word := "SYNDICATE"
	var dead := int(fposmod(t * 0.7, 9.0))
	var flick := sin(t * 31.0) + sin(t * 13.7) > 0.4
	for i in range(word.length()):
		var off := i == dead and flick
		var c := dim if off else cyan
		var glow := Color(0, 0, 0, 0) if off else Color(0.2, 0.9, 1.0, 1.0)
		UiKit.text(n, font, Vector2(bx, -940 + i * 60), word[i], 54, c, 1, 0, glow, false)
	# OPEN 24H box over the side door, buzzing
	var on := sin(t * 2.0) > -0.85 or sin(t * 40.0) > 0.0
	var oc := cyan if on else dim
	n.draw_rect(Rect2(395, -520, 170, 70), Color(0.03, 0.04, 0.06))
	n.draw_rect(Rect2(395, -520, 170, 70), oc, false, 3.0)
	UiKit.text(n, font, Vector2(480, -472), "OPEN 24H", 32, oc, 1, 0, Color(0, 0, 0, 0), false)

func _alley_props(n: Node2D) -> void:
	var red_rim := Color(2.2, 0.25, 0.3, 0.55)
	var cyan_rim := Color(0.3, 1.6, 2.0, 0.55)
	# dumpster
	var dx := -1450.0
	n.draw_colored_polygon(PackedVector2Array([Vector2(dx - 210, -140), Vector2(dx + 210, -140), Vector2(dx + 230, -360), Vector2(dx - 230, -360)]), Color(0.08, 0.2, 0.14))
	n.draw_colored_polygon(PackedVector2Array([Vector2(dx - 240, -360), Vector2(dx + 240, -360), Vector2(dx + 220, -400), Vector2(dx - 220, -390)]), Color(0.05, 0.12, 0.09))
	for k in range(4):
		n.draw_line(Vector2(dx - 150 + k * 100, -350), Vector2(dx - 145 + k * 100, -150), Color(0.04, 0.1, 0.07), 6.0)
	n.draw_line(Vector2(dx + 230, -360), Vector2(dx + 210, -140), cyan_rim, 3.0)
	n.draw_circle(Vector2(dx - 160, -128), 14.0, Color(0.04, 0.04, 0.05))
	n.draw_circle(Vector2(dx + 160, -128), 14.0, Color(0.04, 0.04, 0.05))
	# tire stack
	var tx := 1150.0
	for k in range(5):
		var ty := -150.0 - float(k) * 44.0
		_ellipse(n, Vector2(tx, ty), Vector2(92, 30), Color(0.03, 0.03, 0.035))
		_ellipse_line(n, Vector2(tx, ty), Vector2(92, 30), Color(0.14, 0.14, 0.16), 3.0)
		_ellipse(n, Vector2(tx, ty - 4), Vector2(44, 13), Color(0.01, 0.01, 0.015))
	n.draw_arc(Vector2(tx, -326), 92.0, PI * 1.05, PI * 1.45, 8, red_rim, 3.0)
	# oil drums
	for ox: float in [1400.0, 1530.0]:
		n.draw_rect(Rect2(ox - 54, -320, 108, 190), Color(0.3, 0.06, 0.08))
		n.draw_line(Vector2(ox - 54, -270), Vector2(ox + 54, -270), Color(0.18, 0.03, 0.05), 5.0)
		n.draw_line(Vector2(ox - 54, -190), Vector2(ox + 54, -190), Color(0.18, 0.03, 0.05), 5.0)
		_ellipse(n, Vector2(ox, -320), Vector2(54, 14), Color(0.4, 0.1, 0.12))
		n.draw_line(Vector2(ox + 52, -320), Vector2(ox + 52, -130), cyan_rim, 2.5)
	# cone + pallet
	n.draw_colored_polygon(PackedVector2Array([Vector2(-980, -130), Vector2(-900, -130), Vector2(-930, -250), Vector2(-950, -250)]), Color(1.1, 0.4, 0.1))
	n.draw_rect(Rect2(-960, -205, 50, 18), Color(0.95, 0.95, 0.9))
	n.draw_colored_polygon(PackedVector2Array([Vector2(1840, -130), Vector2(1920, -130), Vector2(2080, -420), Vector2(2000, -420)]), Color(0.32, 0.22, 0.14))
	for k in range(4):
		var f := float(k) / 3.0
		n.draw_line(Vector2(lerpf(1840, 2000, f), lerpf(-130, -420, f)), Vector2(lerpf(1920, 2080, f), lerpf(-130, -420, f)), Color(0.14, 0.09, 0.06), 6.0)

func _alley_floor(n: Node2D) -> void:
	var y0 := -130.0
	_grad_rect(n, -3400, y0, 3400, 700, Color(0.08, 0.075, 0.1), Color(0.015, 0.015, 0.02))
	var red := Color(2.2, 0.2, 0.28)
	var cyan := Color(0.3, 1.6, 2.1)
	var pink := Color(2.2, 0.3, 1.2)
	_trap(n, -520, 360, y0, -600, 440, 440, Color(red.r, red.g, red.b, 0.24), Color(red.r, red.g, red.b, 0.0))
	_trap(n, -745, -655, y0, -790, -610, 560, Color(cyan.r, cyan.g, cyan.b, 0.26), Color(cyan.r, cyan.g, cyan.b, 0.0))
	_trap(n, -560, 260, y0, -640, 340, 220, Color(1.2, 0.55, 0.25, 0.14), Color(1.2, 0.55, 0.25, 0.0))
	_trap(n, 1300, 1720, y0, 1250, 1780, 380, Color(pink.r, pink.g, pink.b, 0.16), Color(pink.r, pink.g, pink.b, 0.0))
	var r := RandomNumberGenerator.new()
	r.seed = 850
	for i in range(90):
		var y := r.randf_range(y0 + 10, 460)
		var x := r.randf_range(-820, 460)
		var c := cyan if x < -620.0 else red
		var l := r.randf_range(30, 110) * (1.0 + (y - y0) / 400.0)
		n.draw_line(Vector2(x, y), Vector2(x + l, y), Color(c.r, c.g, c.b, 0.22), 2.0 + (y - y0) / 200.0)
	for i in range(16):
		var pc := Vector2(r.randf_range(-2800, 2800), r.randf_range(-60, 560))
		var k := 1.0 + (pc.y + 60.0) / 500.0
		var pr := Vector2(r.randf_range(120, 320) * k, r.randf_range(10, 24) * k)
		_ellipse(n, pc, pr, Color(0.0, 0.0, 0.0, 0.35))
		var edge := Color(cyan.r, cyan.g, cyan.b, 0.14) if pc.x < 0.0 else Color(red.r, red.g, red.b, 0.14)
		_ellipse_line(n, pc, pr, edge, 2.0)
	var mh := Vector2(820, 170)
	_ellipse(n, mh, Vector2(120, 28), Color(0.05, 0.05, 0.06))
	_ellipse_line(n, mh, Vector2(120, 28), Color(0.3, 0.3, 0.34), 3.0)
	for k in range(-3, 4):
		n.draw_line(mh + Vector2(k * 30 - 8, -18), mh + Vector2(k * 30 + 8, 18), Color(0.2, 0.2, 0.24), 2.0)
	_soft_glow(n, mh + Vector2(0, -70), Vector2(170, 100), Color(0.8, 0.85, 0.95, 0.12), 6)
	for i in range(8):
		var a := Vector2(r.randf_range(-2600, 2600), r.randf_range(-60, 500))
		var pts := PackedVector2Array([a])
		for k in range(4):
			a += Vector2(r.randf_range(40, 120), r.randf_range(-14, 14))
			pts.append(a)
		n.draw_polyline(pts, Color(0, 0, 0, 0.5), 2.0)
	n.draw_line(Vector2(-3400, 0), Vector2(3400, 0), Color(1, 1, 1, 0.04), 2.0)

func _alley_fg(n: Node2D) -> void:
	var wire := Color(0.1, 0.1, 0.12, 0.9)
	for sx: float in [-1950.0, 1950.0]:
		var x0 := sx - 260.0
		var x1 := sx + 260.0
		var top := 330.0
		var bot := 780.0
		var d := -(bot - top)
		while d < x1 - x0:
			# chain-link strands clipped to the panel: x = x0 + d + (y - top) and its mirror
			var ys := top + maxf(0.0, -d)
			var ye := top + minf(bot - top, x1 - x0 - d)
			if ye > ys:
				n.draw_line(Vector2(x0 + d + (ys - top), ys), Vector2(x0 + d + (ye - top), ye), wire, 2.0)
				n.draw_line(Vector2(x1 - d - (ys - top), ys), Vector2(x1 - d - (ye - top), ye), wire, 2.0)
			d += 34.0
		n.draw_line(Vector2(x0, top - 10), Vector2(x0, bot), Color(0.06, 0.06, 0.07), 14.0)
		n.draw_line(Vector2(x1, top - 10), Vector2(x1, bot), Color(0.06, 0.06, 0.07), 14.0)
		n.draw_line(Vector2(x0, top), Vector2(x1, top), Color(0.06, 0.06, 0.07), 10.0)
		n.draw_line(Vector2(x0 + 5, top - 10), Vector2(x0 + 5, bot), Color(2.2, 0.25, 0.3, 0.45), 2.0)
		n.draw_line(Vector2(x1 - 5, top - 10), Vector2(x1 - 5, bot), Color(0.3, 1.6, 2.0, 0.45), 2.0)
	_grad_rect(n, -2600, 520, 2600, 900, Color(0, 0, 0, 0.0), Color(0, 0, 0, 0.45))

func _lamps_alley() -> void:
	var red := Color(2.4, 0.2, 0.3)
	var cyan := Color(0.3, 1.6, 2.2)
	_lamp(wall_lamps, "glow", Vector2(-80, -630), Vector2(760, 210), Color(red.r, red.g, red.b, 0.42), 0)
	_lamp(wall_lamps, "line", Vector2(-520, -705), Vector2(360, -705), Color(red.r, red.g, red.b, 0.8), 1, 6.0)
	_lamp(wall_lamps, "line", Vector2(-520, -555), Vector2(360, -555), Color(red.r, red.g, red.b, 0.8), 2, 6.0)
	_lamp(wall_lamps, "glow", Vector2(-700, -700), Vector2(170, 420), Color(cyan.r, cyan.g, cyan.b, 0.36), 1)
	_lamp(wall_lamps, "glow", Vector2(480, -485), Vector2(160, 80), Color(cyan.r, cyan.g, cyan.b, 0.3), 2)
	_lamp(floor_lamps, "pool", Vector2(-100, 60), Vector2(520, 50), Color(red.r, red.g, red.b, 0.2), 0)
	_lamp(floor_lamps, "pool", Vector2(-760, 80), Vector2(260, 40), Color(cyan.r, cyan.g, cyan.b, 0.2), 1)
	_lamp(floor_lamps, "pool", Vector2(1100, 80), Vector2(380, 44), Color(cyan.r, cyan.g, cyan.b, 0.14), 2)

# ---------------------------------------------------------------- Broadcast Studio ---------
## Broadcast Studio: a live TV set. Lighting truss, a big LED wall running the SYNDICATE feed
## and a ticker, a riser with an anchor desk, a swinging camera jib, audience and crew.
func _build_studio() -> void:
	_add_layer("sky", 0.0, 0.0, _studio_void, -100)
	_add_layer("truss", 0.22, 0.08, _studio_truss, -96)
	anim_layers.append(_add_layer("ledwall", 0.34, 0.1, _studio_ledwall, -92))
	_add_layer("set", 0.5, 0.13, _studio_set, -86)
	_crowd_layer("crowd_far", 0.64, 0.16, -78, _seed_studio(0))
	anim_layers.append(_add_layer("rig", 0.74, 0.2, _studio_rig, -70))
	_crowd_layer("crowd_near", 0.82, 0.2, -65, _seed_studio(1))
	_add_layer("floor", 1.0, 1.0, _studio_floor, -50)
	_add_layer("bounds", 1.0, 1.0, _paint_bounds, 8)
	_lamps_studio()
	_mount_lights(0.34, 0.1)
	_add_fg("fg", 1.3, 1.0, _studio_fg, 50)

func _studio_void(n: Node2D) -> void:
	_grad_rect(n, -3600, -2400, 3600, 1200, Color(0.012, 0.015, 0.025), Color(0.05, 0.055, 0.08))

func _truss_h(n: Node2D, x0: float, x1: float, y: float, h: float, col: Color) -> void:
	n.draw_line(Vector2(x0, y), Vector2(x1, y), col, 5.0)
	n.draw_line(Vector2(x0, y + h), Vector2(x1, y + h), col, 5.0)
	var x := x0
	var up := true
	while x < x1:
		var nx := minf(x + h, x1)
		n.draw_line(Vector2(x, y + (0.0 if up else h)), Vector2(nx, y + (h if up else 0.0)), col, 2.5)
		x = nx
		up = not up

func _truss_v(n: Node2D, x: float, y0: float, y1: float, w: float, col: Color) -> void:
	n.draw_line(Vector2(x - w * 0.5, y0), Vector2(x - w * 0.5, y1), col, 5.0)
	n.draw_line(Vector2(x + w * 0.5, y0), Vector2(x + w * 0.5, y1), col, 5.0)
	var y := y0
	var left := true
	while y < y1:
		var ny := minf(y + w, y1)
		n.draw_line(Vector2(x + (-w * 0.5 if left else w * 0.5), y), Vector2(x + (w * 0.5 if left else -w * 0.5), ny), col, 2.5)
		y = ny
		left = not left

func _studio_truss(n: Node2D) -> void:
	var steel := Color(0.2, 0.21, 0.24)
	_truss_h(n, -3000, 3000, -980, 46, steel)
	_truss_v(n, -1550, -934, -130, 46, steel)
	_truss_v(n, 1550, -934, -130, 46, steel)
	var cols := [Color(2.0, 0.3, 0.9), Color(0.3, 1.4, 2.2), Color(1.8, 1.8, 2.0), Color(0.4, 2.0, 0.6), Color(0.3, 1.4, 2.2), Color(2.0, 0.3, 0.9)]
	for i in range(cols.size()):
		var hx := -1250.0 + float(i) * 500.0
		var c: Color = cols[i]
		var lean := (float(i) - 2.5) * -60.0
		n.draw_colored_polygon(PackedVector2Array([Vector2(hx - 14, -900), Vector2(hx + 14, -900), Vector2(hx + lean + 200, -140), Vector2(hx + lean - 200, -140)]), Color(c.r, c.g, c.b, 0.05))
		n.draw_rect(Rect2(hx - 26, -934, 52, 30), Color(0.08, 0.08, 0.1))
		n.draw_circle(Vector2(hx, -900), 18.0, Color(0.1, 0.1, 0.12))
		n.draw_circle(Vector2(hx, -900), 10.0, c)

func _studio_ledwall(n: Node2D) -> void:
	var font: Font = UiKit.display()
	var x0 := -1250.0
	var x1 := 1250.0
	var y0 := -860.0
	var y1 := -360.0
	n.draw_rect(Rect2(x0 - 24, y0 - 24, x1 - x0 + 48, y1 - y0 + 48), Color(0.03, 0.03, 0.04))
	var cell := 50.0
	var gap := 4.0
	var amp := clampf(music_low * 0.6 + music_beat * 0.5, 0.0, 1.0)
	var cy := y0
	while cy < y1 - 1.0:
		var cx := x0
		while cx < x1 - 1.0:
			var u := (cx - x0) / (x1 - x0)
			var v := (cy - y0) / (y1 - y0)
			var hue := fposmod(u * 0.55 - v * 0.2 + t * 0.05, 1.0)
			var wave := 0.5 + 0.5 * sin(u * 9.0 - t * 1.6 + v * 4.0)
			var val := (0.35 + wave * 0.35 + amp * 0.3) * 1.3
			var c := Color.from_hsv(hue, 0.78, 1.0)
			n.draw_rect(Rect2(cx + gap * 0.5, cy + gap * 0.5, cell - gap, cell - gap), Color(c.r * val, c.g * val, c.b * val))
			cx += cell
		cy += cell
	# equalizer along the bottom, fed by the music bus (idles on a slow wave)
	var lv := [music_low, music_mid, music_high]
	for i in range(24):
		var ex := x0 + 40.0 + float(i) * 101.0
		var lvl: float = lv[i % 3]
		var hgt := 16.0 + 80.0 * clampf(lvl * 0.9 + 0.25 + 0.2 * sin(t * 3.0 + float(i) * 0.8), 0.0, 1.0)
		n.draw_rect(Rect2(ex, y1 - 60.0 - hgt, 60.0, hgt), Color(1.6, 1.7, 1.9, 0.55))
	# station ID
	n.draw_rect(Rect2(-640, -720, 1280, 220), Color(0.0, 0.0, 0.02, 0.6))
	UiKit.text(n, font, Vector2(0, -580), "SYNDICATE", 128, Color(1.8, 1.85, 2.0), 1, 0, Color(0.5, 0.8, 1.0, 1.0), false)
	UiKit.text(n, font, Vector2(0, -526), "FIGHT  NETWORK", 34, Color(0.4, 1.6, 2.2), 1, 0, Color(0, 0, 0, 0), false)
	# LIVE bug
	n.draw_rect(Rect2(x0 + 30, -720, 150, 56), Color(1.9, 0.15, 0.2))
	UiKit.text(n, font, Vector2(x0 + 105, -678), "LIVE", 36, Color(2.0, 2.0, 2.0), 1, 0, Color(0, 0, 0, 0), false)
	if fposmod(t, 1.2) < 0.7:
		n.draw_circle(Vector2(x0 + 205, -692), 10.0, Color(2.6, 0.2, 0.25))
	# ticker, clipped to the wall a glyph at a time
	n.draw_rect(Rect2(x0, y1 - 56, x1 - x0, 56), Color(0.02, 0.04, 0.14))
	var msg := "SYNDICATE FIGHT NIGHT  //  LIVE FROM STUDIO 9  //  NO ROUND LEFT UNTHROWN  //  "
	var sz := 30
	var mw := font.get_string_size(msg, HORIZONTAL_ALIGNMENT_LEFT, -1, sz).x
	if mw > 1.0:
		var left := x0 + 210.0
		var tx := left - fposmod(t * 180.0, mw)
		while tx < x1:
			var gx := tx
			for ci in range(msg.length()):
				var ch := msg[ci]
				var adv := font.get_string_size(ch, HORIZONTAL_ALIGNMENT_LEFT, -1, sz).x
				if gx >= left and gx + adv <= x1 - 8.0:
					n.draw_char(font, Vector2(gx, y1 - 17), ch, sz, Color(1.5, 1.5, 1.6))
				gx += adv
				if gx > x1:
					break
			tx += mw
	n.draw_rect(Rect2(x0, y1 - 56, 200, 56), Color(1.9, 0.15, 0.2))
	UiKit.text(n, font, Vector2(x0 + 100, y1 - 17), "BREAKING", 28, Color(2.0, 2.0, 2.0), 1, 0, Color(0, 0, 0, 0), false)
	n.draw_rect(Rect2(x0 - 24, y0 - 24, x1 - x0 + 48, y1 - y0 + 48), Color(0.12, 0.12, 0.14), false, 6.0)

func _studio_set(n: Node2D) -> void:
	var font: Font = UiKit.display()
	# angled LED towers either side
	for sx: float in [-1.0, 1.0]:
		var cx: float = sx * 1820.0
		var r := Rect2(cx - 130, -900, 260, 770)
		_grad_rect(n, r.position.x, r.position.y, r.end.x, r.end.y, Color(0.2, 0.5, 1.2), Color(0.05, 0.1, 0.3))
		var k := 0
		var x := r.position.x + 10.0
		while x < r.end.x - 4.0:
			n.draw_line(Vector2(x, r.position.y), Vector2(x, r.end.y), Color(0.6, 1.2, 2.0, 0.5 if k % 3 == 0 else 0.15), 3.0)
			x += 24.0
			k += 1
		n.draw_rect(r, Color(0.08, 0.08, 0.1), false, 8.0)
	# riser with a glowing nose
	_grad_rect(n, -1450, -330, 1450, -130, Color(0.12, 0.12, 0.15), Color(0.05, 0.05, 0.07))
	n.draw_rect(Rect2(-1450, -336, 2900, 10), Color(1.6, 1.7, 2.0))
	n.draw_rect(Rect2(-1450, -250, 2900, 4), Color(0.6, 1.2, 2.0, 0.5))
	for k2 in range(3):
		var sy := -310.0 + float(k2) * 60.0
		n.draw_rect(Rect2(-260 - k2 * 40, sy, 520 + k2 * 80, 8), Color(1.2, 1.3, 1.6, 0.6))
	# anchor desk
	n.draw_colored_polygon(PackedVector2Array([Vector2(760, -336), Vector2(1340, -336), Vector2(1300, -470), Vector2(800, -470)]), Color(0.86, 0.88, 0.93))
	n.draw_rect(Rect2(790, -484, 520, 16), Color(0.25, 0.26, 0.3))
	n.draw_rect(Rect2(830, -410, 440, 18), Color(0.3, 1.4, 2.2))
	UiKit.text(n, font, Vector2(1050, -350), "S9", 40, Color(0.15, 0.17, 0.22), 1, 0, Color(0, 0, 0, 0), false)
	for chx: float in [900.0, 1200.0]:
		n.draw_rect(Rect2(chx - 40, -580, 80, 100), Color(0.06, 0.06, 0.08))
	# monitor on a stand with colour bars
	var mx := -1100.0
	n.draw_line(Vector2(mx, -336), Vector2(mx, -430), Color(0.1, 0.1, 0.12), 10.0)
	n.draw_rect(Rect2(mx - 120, -570, 240, 150), Color(0.05, 0.05, 0.06))
	var bars := [Color(1.3, 1.3, 1.3), Color(1.3, 1.3, 0.1), Color(0.1, 1.3, 1.3), Color(0.1, 1.3, 0.1), Color(1.3, 0.1, 1.3), Color(1.3, 0.1, 0.1), Color(0.1, 0.1, 1.3)]
	for i in range(bars.size()):
		var bc: Color = bars[i]
		n.draw_rect(Rect2(mx - 110 + float(i) * 31.4, -560, 31.4, 100), bc)
	n.draw_rect(Rect2(mx - 110, -460, 220, 30), Color(0.08, 0.08, 0.1))
	# ON AIR box
	var ax := -1820.0
	n.draw_rect(Rect2(ax - 130, -980, 260, 80), Color(0.12, 0.02, 0.02))
	n.draw_rect(Rect2(ax - 130, -980, 260, 80), Color(0.3, 0.05, 0.05), false, 6.0)
	UiKit.text(n, font, Vector2(ax, -922), "ON AIR", 50, Color(2.6, 0.25, 0.25), 1, 0, Color(1.0, 0.1, 0.1, 1.0), false)

func _studio_rig(n: Node2D) -> void:
	var sil := Color(0.03, 0.03, 0.04)
	var hi := Color(0.55, 0.6, 0.72, 0.8)
	var base := Vector2(-1650, -120)
	n.draw_colored_polygon(PackedVector2Array([base + Vector2(-150, 0), base + Vector2(150, 0), base + Vector2(40, -64), base + Vector2(-40, -64)]), sil)
	for wx: float in [-120.0, 0.0, 120.0]:
		n.draw_circle(base + Vector2(wx, -6), 14.0, Color(0.12, 0.12, 0.14))
	var pivot := base + Vector2(0, -380)
	n.draw_line(base + Vector2(0, -60), pivot, sil, 26.0)
	n.draw_line(base + Vector2(-9, -60), pivot + Vector2(-9, 0), hi, 2.0)
	var ang := -0.15 + sin(t * 0.22) * 0.1
	var dir := Vector2(cos(ang), sin(ang))
	var side := dir.orthogonal()
	var tip := pivot + dir * 1140.0
	var tail := pivot - dir * 380.0
	n.draw_line(tail + side * 14.0, tip + side * 6.0, sil, 6.0)
	n.draw_line(tail - side * 14.0, tip - side * 6.0, sil, 6.0)
	for k in range(14):
		var f0 := float(k) / 14.0
		var f1 := float(k + 1) / 14.0
		var a := tail.lerp(tip, f0)
		var b := tail.lerp(tip, f1)
		n.draw_line(a + side * lerpf(14.0, 6.0, f0), b - side * lerpf(14.0, 6.0, f1), sil, 3.0)
	n.draw_line(tail - side * 16.0, tip - side * 8.0, hi, 1.5)
	n.draw_circle(pivot, 16.0, Color(0.12, 0.12, 0.14))
	n.draw_rect(Rect2(tail.x - 44, tail.y - 10, 88, 100), sil)
	var cam := tip + Vector2(0, 44)
	n.draw_line(tip, cam, sil, 10.0)
	n.draw_rect(Rect2(cam.x - 70, cam.y - 12, 140, 70), sil)
	n.draw_rect(Rect2(cam.x + 70, cam.y + 2, 56, 44), sil)
	n.draw_circle(Vector2(cam.x + 124, cam.y + 24), 18.0, Color(0.2, 0.3, 0.6))
	n.draw_circle(Vector2(cam.x + 118, cam.y + 18), 6.0, Color(1.2, 1.5, 2.2))
	n.draw_circle(Vector2(cam.x - 40, cam.y - 20), 7.0, Color(2.6, 0.2, 0.2))
	n.draw_line(Vector2(cam.x - 70, cam.y - 12), Vector2(cam.x + 70, cam.y - 12), hi, 1.5)
	# pedestal camera on the right
	var px := 1560.0
	n.draw_colored_polygon(PackedVector2Array([Vector2(px - 130, -120), Vector2(px + 130, -120), Vector2(px + 30, -170), Vector2(px - 30, -170)]), sil)
	n.draw_line(Vector2(px, -170), Vector2(px, -360), sil, 30.0)
	n.draw_arc(Vector2(px, -300), 70.0, 0.0, TAU, 24, Color(0.1, 0.1, 0.12), 6.0)
	n.draw_rect(Rect2(px - 100, -460, 210, 100), sil)
	n.draw_rect(Rect2(px - 190, -440, 92, 64), sil)
	n.draw_circle(Vector2(px - 190, -408), 28.0, Color(0.15, 0.2, 0.4))
	n.draw_circle(Vector2(px - 196, -416), 8.0, Color(1.2, 1.5, 2.2))
	n.draw_rect(Rect2(px + 40, -510, 90, 50), Color(0.08, 0.08, 0.1))
	n.draw_rect(Rect2(px + 46, -504, 78, 38), Color(0.5, 0.8, 1.4, 0.7))
	n.draw_circle(Vector2(px + 80, -470), 7.0, Color(2.6, 0.2, 0.2))
	n.draw_line(Vector2(px + 110, -400), Vector2(px + 260, -330), sil, 8.0)
	n.draw_line(Vector2(px - 100, -460), Vector2(px + 110, -460), hi, 1.5)

func _studio_floor(n: Node2D) -> void:
	var y0 := -130.0
	_grad_rect(n, -3400, y0, 3400, 700, Color(0.1, 0.105, 0.13), Color(0.02, 0.02, 0.03))
	var bands := 10
	for i in range(bands):
		var u := float(i) / float(bands)
		var c := Color.from_hsv(fposmod(u * 0.55, 1.0), 0.75, 1.0)
		var bx0 := lerpf(-1250.0, 1250.0, u)
		var bx1 := lerpf(-1250.0, 1250.0, u + 1.0 / float(bands))
		_trap(n, bx0, bx1, y0, bx0 * 1.2, bx1 * 1.2, 380.0, Color(c.r * 1.2, c.g * 1.2, c.b * 1.2, 0.12), Color(c.r, c.g, c.b, 0.0))
	_trap(n, -1450, 1450, y0, -1560, 1560, y0 + 70, Color(1.4, 1.5, 1.8, 0.16), Color(1.4, 1.5, 1.8, 0.0))
	_floor_joints(n, y0, 700.0, Color(1.0, 1.0, 1.0, 0.035), 300.0, 30.0, 1.17)
	var marks := [[-520.0, 40.0, Color(1.2, 1.0, 0.1)], [520.0, 40.0, Color(1.2, 1.0, 0.1)], [0.0, 170.0, Color(1.4, 0.2, 0.25)], [-1400.0, 220.0, Color(0.2, 0.9, 1.3)], [1400.0, 220.0, Color(0.2, 0.9, 1.3)]]
	for m in marks:
		var mx: float = m[0]
		var my: float = m[1]
		var mc: Color = m[2]
		mc.a = 0.7
		var s := 24.0 * (1.0 + my / 400.0)
		n.draw_line(Vector2(mx - s, my - s * 0.3), Vector2(mx + s, my + s * 0.3), mc, 5.0)
		n.draw_line(Vector2(mx - s, my + s * 0.3), Vector2(mx + s, my - s * 0.3), mc, 5.0)
	for cb in [[-90.0, 0.004, 1.0], [-60.0, 0.0031, 2.3], [420.0, 0.0024, 0.4]]:
		var cy: float = cb[0]
		var fq: float = cb[1]
		var ph: float = cb[2]
		var pts := PackedVector2Array()
		var x := -3200.0
		while x <= 3200.0:
			pts.append(Vector2(x, cy + sin(x * fq + ph) * 14.0 * (1.0 + (cy + 90.0) / 300.0)))
			x += 80.0
		n.draw_polyline(pts, Color(0.01, 0.01, 0.015, 0.9), 6.0 * (1.0 + (cy + 90.0) / 400.0))
	n.draw_line(Vector2(-3400, 0), Vector2(3400, 0), Color(1, 1, 1, 0.05), 2.0)

func _studio_fg(n: Node2D) -> void:
	var sil := Color(0.01, 0.01, 0.015, 0.97)
	var a := Vector2(2700, -1180)
	var b := Vector2(1350, -960)
	n.draw_line(a, b, Color(0.08, 0.08, 0.09), 10.0)
	var dir := (b - a).normalized()
	n.draw_line(b, b + dir * 110.0, Color(0.12, 0.12, 0.13), 40.0)
	n.draw_circle(b + dir * 110.0, 20.0, Color(0.12, 0.12, 0.13))
	n.draw_circle(b, 20.0, Color(0.12, 0.12, 0.13))
	n.draw_colored_polygon(PackedVector2Array([Vector2(-2300, 820), Vector2(-2250, 400), Vector2(-1800, 380), Vector2(-1720, 460), Vector2(-1760, 820)]), sil)
	n.draw_rect(Rect2(-1760, 430, 140, 90), sil)
	n.draw_circle(Vector2(-1620, 475), 48.0, Color(0.05, 0.06, 0.1, 0.97))
	n.draw_circle(Vector2(-1630, 465), 14.0, Color(0.6, 0.8, 1.4, 0.8))
	n.draw_circle(Vector2(-2000, 420), 9.0, Color(2.6, 0.2, 0.2))
	_grad_rect(n, -2600, 520, 2600, 900, Color(0, 0, 0, 0.0), Color(0, 0, 0, 0.35))

func _lamps_studio() -> void:
	_lamp(wall_lamps, "glow", Vector2(-700, -610), Vector2(700, 320), Color(2.0, 0.3, 0.9, 0.26), 0)
	_lamp(wall_lamps, "glow", Vector2(0, -610), Vector2(700, 320), Color(0.3, 1.4, 2.2, 0.26), 1)
	_lamp(wall_lamps, "glow", Vector2(700, -610), Vector2(700, 320), Color(0.4, 2.0, 0.6, 0.26), 2)
	_lamp(wall_lamps, "line", Vector2(-1274, -884), Vector2(1274, -884), Color(1.6, 1.7, 2.0, 0.6), 0, 5.0)
	_lamp(wall_lamps, "line", Vector2(-1274, -336), Vector2(1274, -336), Color(1.6, 1.7, 2.0, 0.6), 1, 5.0)
	for p: float in [-900.0, 0.0, 900.0]:
		_lamp(floor_lamps, "pool", Vector2(p, 50), Vector2(460, 48), Color(1.2, 1.3, 1.6, 0.18), 0)

# ---------------------------------------------------------------- Park Court ---------------
## Park Court: a public outdoor basketball court on a sunny day. Chain-link fence, two hoops with
## chain nets at the ends, painted green court with red keys on cracked asphalt, park benches with
## kids watching, trees and a hazy skyline behind.
func _build_park_court() -> void:
	_add_layer("sky", 0.0, 0.0, _park_sky, -100)
	_add_layer("skyline", 0.18, 0.06, _park_skyline, -96)
	_add_layer("trees", 0.34, 0.1, _park_trees, -92)
	_add_layer("fence", 0.56, 0.15, _park_fence, -86)
	_add_layer("benches", 0.7, 0.18, _park_benches, -78)
	_crowd_layer("crowd_far", 0.7, 0.18, -76, _seed_park_kids())
	_crowd_layer("crowd_near", 0.82, 0.2, -65, _seed_park_crowd())
	anim_layers.append(_add_layer("hoops", 0.92, 0.4, _park_hoops, -58))
	_add_layer("floor", 1.0, 1.0, _park_floor, -50)
	_add_layer("bounds", 1.0, 1.0, _paint_bounds, 8)
	_add_fg("fg", 1.3, 1.0, _park_fg, 50)

func _park_sky(n: Node2D) -> void:
	_grad_rect(n, -3600, -2400, 3600, -800, Color(0.18, 0.46, 0.94), Color(0.44, 0.68, 0.98))
	_grad_rect(n, -3600, -800, 3600, 300, Color(0.44, 0.68, 0.98), Color(0.8, 0.88, 0.96))
	# the sun, upper left
	_soft_glow(n, Vector2(-1300, -1650), Vector2(1100, 800), Color(1.6, 1.45, 1.1, 0.55), 12)
	n.draw_circle(Vector2(-1300, -1650), 86.0, Color(1.7, 1.6, 1.3, 0.9))
	n.draw_circle(Vector2(-1300, -1650), 64.0, Color(2.0, 1.9, 1.6, 1.0))
	for c in [[-2300.0, -1350.0, 380.0, 60.0], [-300.0, -1800.0, 280.0, 46.0], [1100.0, -1500.0, 520.0, 70.0], [2500.0, -1250.0, 340.0, 50.0]]:
		var cx: float = c[0]
		var cy: float = c[1]
		var rx: float = c[2]
		var ry: float = c[3]
		_ellipse(n, Vector2(cx, cy), Vector2(rx, ry), Color(1, 1, 1, 0.5))
		_ellipse(n, Vector2(cx + rx * 0.3, cy - ry * 0.6), Vector2(rx * 0.55, ry * 0.9), Color(1, 1, 1, 0.62))
		_ellipse(n, Vector2(cx - rx * 0.35, cy - ry * 0.3), Vector2(rx * 0.4, ry * 0.7), Color(1, 1, 1, 0.5))

## Hazy downtown far behind the park.
func _park_skyline(n: Node2D) -> void:
	var r := RandomNumberGenerator.new()
	r.seed = 4040
	var base := -380.0
	var haze := Color(0.62, 0.72, 0.86)
	var x := -3200.0
	while x < 3200.0:
		var w := r.randf_range(120.0, 260.0)
		var h := r.randf_range(260.0, 820.0)
		if absf(x) < 500.0:
			h *= 0.6
		var col := haze.darkened(r.randf_range(0.0, 0.14))
		n.draw_rect(Rect2(x, base - h, w, h), col)
		n.draw_rect(Rect2(x + w - 18.0, base - h, 18.0, h), col.lightened(0.12))
		# window bands
		var wy := base - h + 30.0
		while wy < base - 20.0:
			n.draw_line(Vector2(x + 14.0, wy), Vector2(x + w - 24.0, wy), Color(0.5, 0.6, 0.76, 0.35), 3.0)
			wy += 34.0
		if r.randf() < 0.25:
			n.draw_line(Vector2(x + w * 0.5, base - h), Vector2(x + w * 0.5, base - h - 90.0), col, 5.0)
		x += w + r.randf_range(10.0, 70.0)
	_grad_rect(n, -3600, base - 260.0, 3600, base, Color(0.8, 0.88, 0.96, 0.0), Color(0.8, 0.88, 0.96, 0.55))

## Lawn and a row of big leafy park trees behind the fence.
func _park_trees(n: Node2D) -> void:
	_grad_rect(n, -3400, -400, 3400, -100, Color(0.38, 0.6, 0.26), Color(0.26, 0.46, 0.18))
	var dark := Color(0.12, 0.3, 0.12)
	var light := Color(0.3, 0.56, 0.22)
	var spots := [[-2700.0, 300.0, 230.0], [-2150.0, 360.0, 270.0], [-1500.0, 280.0, 210.0], [-860.0, 330.0, 250.0],
		[-250.0, 260.0, 200.0], [380.0, 350.0, 260.0], [1020.0, 290.0, 220.0], [1650.0, 370.0, 280.0], [2300.0, 300.0, 230.0], [2850.0, 340.0, 250.0]]
	for i in range(spots.size()):
		var s: Array = spots[i]
		_tree(n, Vector2(float(s[0]), -330.0), float(s[1]), float(s[2]), dark, light, 900 + i, -1.0)
	# a lamp post and a path through the lawn
	n.draw_colored_polygon(PackedVector2Array([Vector2(-3400, -250), Vector2(3400, -270), Vector2(3400, -230), Vector2(-3400, -214)]), Color(0.74, 0.7, 0.62, 0.8))
	for lx in [-1800.0, 600.0, 2400.0]:
		n.draw_line(Vector2(lx, -240), Vector2(lx, -640), Color(0.16, 0.18, 0.16), 9.0)
		n.draw_rect(Rect2(lx - 20, -670, 40, 34), Color(0.16, 0.18, 0.16))
		n.draw_rect(Rect2(lx - 14, -662, 28, 20), Color(1.1, 1.06, 0.92, 0.7))

## The chain-link fence along the back of the court, with posts, top rail and a parks sign.
func _park_fence(n: Node2D) -> void:
	var base := -128.0
	var top := -760.0
	var x0 := -3200.0
	var x1 := 3200.0
	# grass strip + curb at the foot of the fence
	_grad_rect(n, x0, base - 40.0, x1, base + 8.0, Color(0.28, 0.48, 0.2), Color(0.2, 0.36, 0.14))
	n.draw_rect(Rect2(x0, base - 6.0, x1 - x0, 14.0), Color(0.66, 0.64, 0.6))
	# mesh: diagonal wires both ways
	var mesh := Color(0.7, 0.72, 0.74, 0.42)
	var sp := 30.0
	var h := base - top
	var x := x0 - h
	while x < x1:
		n.draw_line(Vector2(x, base), Vector2(x + h, top), mesh, 1.6)
		n.draw_line(Vector2(x + h, base), Vector2(x, top), mesh, 1.6)
		x += sp
	# sunlit glint band across the mesh
	_grad_rect(n, x0, top, x1, top + 120.0, Color(1, 1, 1, 0.1), Color(1, 1, 1, 0.0))
	# posts
	var px := -3150.0
	while px <= 3200.0:
		n.draw_line(Vector2(px, base + 4.0), Vector2(px, top - 20.0), Color(0.5, 0.52, 0.55), 12.0)
		n.draw_line(Vector2(px - 3.0, base + 4.0), Vector2(px - 3.0, top - 20.0), Color(0.9, 0.92, 0.95), 3.0)
		n.draw_circle(Vector2(px, top - 22.0), 9.0, Color(0.56, 0.58, 0.6))
		px += 450.0
	# top rail and bottom tension wire
	n.draw_line(Vector2(x0, top), Vector2(x1, top), Color(0.56, 0.58, 0.6), 8.0)
	n.draw_line(Vector2(x0, top - 2.0), Vector2(x1, top - 2.0), Color(0.92, 0.94, 0.96), 2.0)
	n.draw_line(Vector2(x0, base - 10.0), Vector2(x1, base - 10.0), Color(0.5, 0.52, 0.55), 3.0)
	# a torn spot where the mesh curls
	n.draw_colored_polygon(PackedVector2Array([Vector2(-2240, base - 10), Vector2(-2120, base - 10), Vector2(-2160, base - 110), Vector2(-2230, base - 70)]), Color(0.22, 0.4, 0.16, 0.9))
	n.draw_polyline(PackedVector2Array([Vector2(-2240, base - 70), Vector2(-2200, base - 120), Vector2(-2150, base - 108), Vector2(-2120, base - 10)]), Color(0.7, 0.72, 0.74, 0.7), 2.0)
	# parks sign zip-tied to the fence
	var font: Font = UiKit.display()
	var sr := Rect2(-260, -660, 520, 120)
	n.draw_rect(sr, Color(0.12, 0.38, 0.22))
	n.draw_rect(sr.grow(-8.0), Color(0.95, 0.95, 0.9), false, 4.0)
	UiKit.text(n, font, Vector2(0, -610), "CITY PARKS", 40, Color(0.97, 0.96, 0.9), 1, 0, Color(0, 0, 0, 0), false)
	UiKit.text(n, font, Vector2(0, -566), "COURT OPEN DAWN - DUSK", 22, Color(0.97, 0.96, 0.9, 0.9), 1, 0, Color(0, 0, 0, 0), false)
	for zx in [-240.0, 240.0]:
		n.draw_line(Vector2(zx, -664), Vector2(zx, -644), Color(0.08, 0.08, 0.08), 3.0)
	# a backpack and jacket hung on the fence
	n.draw_rect(Rect2(1180, -430, 70, 96), Color(0.62, 0.16, 0.2))
	n.draw_rect(Rect2(1190, -400, 50, 30), Color(0.48, 0.1, 0.14))
	n.draw_line(Vector2(1200, -430), Vector2(1215, -470), Color(0.3, 0.08, 0.1), 5.0)
	n.draw_line(Vector2(1230, -430), Vector2(1215, -470), Color(0.3, 0.08, 0.1), 5.0)

func _park_bench(n: Node2D, x: float, base: float, w: float) -> void:
	var wood := Color(0.18, 0.4, 0.24)
	var iron := Color(0.1, 0.1, 0.11)
	n.draw_rect(Rect2(x + 10.0, base - 62.0, 10.0, 62.0), iron)
	n.draw_rect(Rect2(x + w - 20.0, base - 62.0, 10.0, 62.0), iron)
	n.draw_rect(Rect2(x, base - 74.0, w, 14.0), wood)
	n.draw_rect(Rect2(x, base - 74.0, w, 4.0), wood.lightened(0.25))
	n.draw_rect(Rect2(x + 4.0, base - 134.0, w - 8.0, 12.0), wood)
	n.draw_rect(Rect2(x + 4.0, base - 112.0, w - 8.0, 12.0), wood)
	n.draw_line(Vector2(x + 14.0, base - 74.0), Vector2(x + 8.0, base - 140.0), iron, 6.0)
	n.draw_line(Vector2(x + w - 14.0, base - 74.0), Vector2(x + w - 8.0, base - 140.0), iron, 6.0)
	_ellipse(n, Vector2(x + w * 0.5, base + 2.0), Vector2(w * 0.6, 10.0), Color(0, 0, 0, 0.22))

## Benches between the fence and the court, plus a trash can and a water fountain.
func _park_benches(n: Node2D) -> void:
	var base := -126.0
	for bx in [-2280.0, -980.0, 640.0, 2000.0]:
		_park_bench(n, bx, base, 300.0)
	# trash can
	n.draw_rect(Rect2(-1350, base - 120, 76, 120), Color(0.14, 0.32, 0.2))
	for k in range(4):
		n.draw_line(Vector2(-1340 + k * 18, base - 112), Vector2(-1340 + k * 18, base - 8), Color(0.08, 0.2, 0.12), 3.0)
	_ellipse(n, Vector2(-1312, base - 120), Vector2(40, 10), Color(0.1, 0.24, 0.14))
	# water fountain
	n.draw_rect(Rect2(1500, base - 110, 40, 110), Color(0.55, 0.56, 0.58))
	n.draw_rect(Rect2(1478, base - 128, 84, 22), Color(0.66, 0.67, 0.7))
	n.draw_rect(Rect2(1478, base - 128, 84, 5), Color(0.9, 0.9, 0.92))
	# spare ball and a water bottle under the benches
	n.draw_circle(Vector2(-760, base - 18), 20.0, Color(0.86, 0.42, 0.14))
	n.draw_arc(Vector2(-760, base - 18), 20.0, -1.2, 1.2, 8, Color(0.2, 0.08, 0.02), 2.0)
	n.draw_line(Vector2(-780, base - 18), Vector2(-740, base - 18), Color(0.2, 0.08, 0.02), 2.0)
	n.draw_rect(Rect2(900, base - 34, 14, 32), Color(0.4, 0.7, 0.95, 0.85))

func _sit_kid(n: Node2D, x: float, seat: float, s: float, shirt: Color, skin: Color, pants: Color) -> void:
	# legs over the front edge of the seat
	n.draw_line(Vector2(x - 8.0 * s, seat), Vector2(x - 24.0 * s, seat), pants, 16.0 * s)
	n.draw_line(Vector2(x - 24.0 * s, seat), Vector2(x - 26.0 * s, seat + 54.0 * s), pants, 14.0 * s)
	n.draw_rect(Rect2(x - 38.0 * s, seat + 50.0 * s, 22.0 * s, 9.0 * s), Color(0.95, 0.95, 0.95))
	# torso and head
	n.draw_colored_polygon(PackedVector2Array([Vector2(x - 20.0 * s, seat), Vector2(x - 16.0 * s, seat - 62.0 * s),
		Vector2(x + 16.0 * s, seat - 62.0 * s), Vector2(x + 20.0 * s, seat)]), shirt)
	n.draw_circle(Vector2(x, seat - 78.0 * s), 17.0 * s, skin)
	n.draw_arc(Vector2(x, seat - 80.0 * s), 17.0 * s, PI + 0.2, TAU - 0.2, 10, Color(0.1, 0.07, 0.05), 8.0 * s)
	n.draw_arc(Vector2(x, seat - 78.0 * s), 17.0 * s, PI + 0.4, PI + 1.4, 6, Color(1.3, 1.15, 0.95, 0.5), 2.0)

func _park_hoop(n: Node2D, pole_x: float, face: float) -> void:
	# face = +1 when the board faces right (left-end hoop), -1 for the right-end hoop
	var base := -112.0
	var pole := Color(0.2, 0.34, 0.6)
	var arm_y := -720.0
	var board_x := pole_x + face * 190.0
	# long shadow on the court, sun from the upper left
	n.draw_colored_polygon(PackedVector2Array([Vector2(pole_x - 10, base), Vector2(pole_x + 10, base),
		Vector2(pole_x + 520, base + 300), Vector2(pole_x + 490, base + 300)]), Color(0, 0, 0, 0.18))
	# pole, padding, arm
	n.draw_line(Vector2(pole_x, base), Vector2(pole_x, arm_y - 30.0), pole, 22.0)
	n.draw_line(Vector2(pole_x - 6.0, base), Vector2(pole_x - 6.0, arm_y - 30.0), pole.lightened(0.35), 5.0)
	n.draw_rect(Rect2(pole_x - 18, base - 220, 36, 200), Color(0.16, 0.18, 0.22))
	n.draw_rect(Rect2(pole_x - 36, base - 8, 72, 14), Color(0.4, 0.4, 0.42))
	n.draw_line(Vector2(pole_x, arm_y - 20.0), Vector2(board_x, arm_y - 20.0), pole, 14.0)
	n.draw_line(Vector2(pole_x, arm_y + 60.0), Vector2(board_x, arm_y - 20.0), pole, 9.0)
	# backboard seen at three-quarters: a skewed panel
	var bw := 150.0
	var bh := 230.0
	var near := board_x
	var far := board_x + face * bw
	var y_top := arm_y - 150.0
	var skew := 28.0
	var board := PackedVector2Array([Vector2(near, y_top), Vector2(far, y_top + skew), Vector2(far, y_top + skew + bh * 0.86), Vector2(near, y_top + bh)])
	n.draw_colored_polygon(board, Color(0.94, 0.95, 0.96))
	n.draw_polyline(PackedVector2Array([board[0], board[1], board[2], board[3], board[0]]), Color(0.2, 0.2, 0.24), 6.0)
	# shooter's square
	var sq := PackedVector2Array()
	for p in [Vector2(0.3, 0.5), Vector2(0.7, 0.52), Vector2(0.7, 0.86), Vector2(0.3, 0.88), Vector2(0.3, 0.5)]:
		var top_pt: Vector2 = board[0].lerp(board[1], p.x)
		var bot_pt: Vector2 = board[3].lerp(board[2], p.x)
		sq.append(top_pt.lerp(bot_pt, p.y))
	n.draw_polyline(sq, Color(0.9, 0.3, 0.12), 5.0)
	# rim and chain net
	var rim_c := Vector2(near + face * bw * 0.5, y_top + bh * 0.92 + 8.0)
	n.draw_line(Vector2(rim_c.x, rim_c.y - 30.0), Vector2(rim_c.x, rim_c.y), Color(0.3, 0.3, 0.32), 6.0)
	var rr := Vector2(64, 16)
	_ellipse_line(n, rim_c + Vector2(face * 50.0, 4.0), rr, Color(1.6, 0.62, 0.16), 6.0)
	var rc := rim_c + Vector2(face * 50.0, 4.0)
	var chain := Color(0.78, 0.8, 0.84)
	for k in range(9):
		var f := float(k) / 8.0
		var top_x := rc.x - rr.x + f * rr.x * 2.0
		var bot_x := rc.x - rr.x * 0.55 + f * rr.x * 1.1
		var sway := sin(t * 1.3 + f * 3.0) * 2.0
		var pts := PackedVector2Array()
		for s in range(6):
			var g := float(s) / 5.0
			var zig := 5.0 if s % 2 == 0 else -5.0
			pts.append(Vector2(lerpf(top_x, bot_x, g) + zig * (1.0 - g * 0.5) + sway * g, rc.y + 4.0 + g * 92.0))
		n.draw_polyline(pts, chain, 2.5)
	n.draw_line(Vector2(rc.x - rr.x * 0.55, rc.y + 96.0), Vector2(rc.x + rr.x * 0.55, rc.y + 96.0), chain, 2.5)

## Two hoops at either end of the court, poles just past the walk limit.
func _park_hoops(n: Node2D) -> void:
	_park_hoop(n, -1640.0, 1.0)
	_park_hoop(n, 1640.0, -1.0)

## Court coordinates: u runs baseline to baseline (-1600..1600, true at the fight line), v runs
## back sideline (0) to front sideline (1). Returns floor-space points with simple perspective.
func _court_pt(u: float, v: float) -> Vector2:
	var y := lerpf(-112.0, 600.0, v)
	return Vector2(u * (y + 900.0) / 900.0, y)

func _court_line(n: Node2D, pts: Array, col: Color, w: float) -> void:
	var out := PackedVector2Array()
	for p in pts:
		var q: Vector2 = p
		out.append(_court_pt(q.x, q.y))
	n.draw_polyline(out, col, w)

func _court_quad(n: Node2D, u0: float, v0: float, u1: float, v1: float, col: Color) -> void:
	n.draw_colored_polygon(PackedVector2Array([_court_pt(u0, v0), _court_pt(u1, v0), _court_pt(u1, v1), _court_pt(u0, v1)]), col)

## Court-space ellipse arc: centre (cu, cv), radius in feet scaled to u and v.
func _court_arc(n: Node2D, cu: float, cv: float, ru: float, rv: float, a0: float, a1: float, col: Color, w: float) -> void:
	var pts: Array = []
	for i in range(41):
		var a := lerpf(a0, a1, float(i) / 40.0)
		pts.append(Vector2(cu + cos(a) * ru, cv + sin(a) * rv))
	_court_line(n, pts, col, w)

func _park_floor(n: Node2D) -> void:
	var y0 := -130.0
	_grad_rect(n, -3400, y0, 3400, 700, Color(0.36, 0.36, 0.38), Color(0.2, 0.2, 0.22))
	var r := RandomNumberGenerator.new()
	r.seed = 2468
	# asphalt grain
	for i in range(900):
		var p := Vector2(r.randf_range(-3300, 3300), r.randf_range(y0, 700))
		var c := Color(0.0, 0.0, 0.0, 0.2) if r.randf() < 0.5 else Color(1, 1, 1, 0.08)
		n.draw_circle(p, r.randf_range(1.0, 3.0) * (p.y + 900.0) / 900.0, c)
	# painted court: faded green with red keys (1 ft = 34 u along the length, 0.02 v across)
	var U := 1600.0
	var fu := 34.0
	var fv := 0.02
	_court_quad(n, -U, 0.0, U, 1.0, Color(0.2, 0.44, 0.34, 0.88))
	for sx: float in [-1.0, 1.0]:
		_court_quad(n, sx * U, 0.5 - 8.0 * fv, sx * (U - 19.0 * fu), 0.5 + 8.0 * fv, Color(0.7, 0.24, 0.18, 0.9))
	# worn patches in the paint
	for k in range(14):
		var c := _court_pt(r.randf_range(-1500, 1500), r.randf_range(0.05, 0.95))
		_ellipse(n, c, Vector2(r.randf_range(40, 160), r.randf_range(6, 20)), Color(0.34, 0.34, 0.36, 0.45))
	var line := Color(0.96, 0.96, 0.92, 0.9)
	var lw := 5.0
	# boundary, half-court line and centre circle
	_court_line(n, [Vector2(-U, 0.0), Vector2(U, 0.0), Vector2(U, 1.0), Vector2(-U, 1.0), Vector2(-U, 0.0)], line, lw)
	_court_line(n, [Vector2(0.0, 0.0), Vector2(0.0, 1.0)], line, lw)
	_court_arc(n, 0.0, 0.5, 6.0 * fu, 6.0 * fv, 0.0, TAU, line, lw)
	_court_arc(n, 0.0, 0.5, 2.0 * fu, 2.0 * fv, 0.0, TAU, line, lw - 1.0)
	for sx: float in [-1.0, 1.0]:
		var ft := sx * (U - 19.0 * fu)
		# the key outline and free-throw circle
		_court_line(n, [Vector2(sx * U, 0.5 - 8.0 * fv), Vector2(ft, 0.5 - 8.0 * fv), Vector2(ft, 0.5 + 8.0 * fv), Vector2(sx * U, 0.5 + 8.0 * fv)], line, lw)
		_court_arc(n, ft, 0.5, 6.0 * fu, 6.0 * fv, 0.0, TAU, line, lw)
		# three-point line: straight corners then the arc around the hoop
		var hoop_u := sx * (U - 5.25 * fu)
		var corner := 22.0
		var arc_r := 23.75
		var ang := asin(corner / arc_r)
		var reach := cos(ang) * arc_r * fu
		var a_mid := PI if sx > 0.0 else 0.0
		_court_line(n, [Vector2(sx * U, 0.5 - corner * fv), Vector2(hoop_u - sx * reach, 0.5 - corner * fv)], line, lw)
		_court_line(n, [Vector2(sx * U, 0.5 + corner * fv), Vector2(hoop_u - sx * reach, 0.5 + corner * fv)], line, lw)
		_court_arc(n, hoop_u, 0.5, arc_r * fu, arc_r * fv, a_mid - ang, a_mid + ang, line, lw)
		# lane hash marks
		for hk: float in [7.0, 8.0, 11.0, 14.0]:
			var hu := sx * (U - hk * fu)
			_court_line(n, [Vector2(hu, 0.5 - 8.0 * fv), Vector2(hu, 0.5 - 9.0 * fv)], line, lw - 1.0)
			_court_line(n, [Vector2(hu, 0.5 + 8.0 * fv), Vector2(hu, 0.5 + 9.0 * fv)], line, lw - 1.0)
	# cracks through the asphalt
	for k in range(9):
		var p := Vector2(r.randf_range(-2900, 2900), r.randf_range(-100, 600))
		var pts := PackedVector2Array([p])
		for s in range(5):
			p += Vector2(r.randf_range(30, 90) * (1.0 if k % 2 == 0 else -1.0), r.randf_range(-12, 22))
			pts.append(p)
		n.draw_polyline(pts, Color(0.06, 0.06, 0.07, 0.55), 2.5)
	# fence shadow (diamond lattice) and tree shade from the left, sun upper left
	var shade := Color(0.0, 0.0, 0.0, 0.08)
	var sx2 := -3400.0
	while sx2 < 3400.0:
		n.draw_line(Vector2(sx2, y0), Vector2(sx2 + 160.0, -40.0), shade, 2.0)
		n.draw_line(Vector2(sx2 + 160.0, y0), Vector2(sx2, -40.0), shade, 2.0)
		sx2 += 46.0
	n.draw_colored_polygon(PackedVector2Array([Vector2(-3400, -60), Vector2(-2100, -90), Vector2(-1800, 140), Vector2(-2700, 300), Vector2(-3400, 220)]), Color(0.04, 0.08, 0.04, 0.22))
	n.draw_colored_polygon(PackedVector2Array([Vector2(2300, -100), Vector2(3400, -80), Vector2(3400, 160), Vector2(2600, 120)]), Color(0.04, 0.08, 0.04, 0.16))
	# sun-bleached highlight band and the fight line
	_grad_rect(n, -3400, 20, 3400, 140, Color(1, 1, 1, 0.0), Color(1, 1, 1, 0.07))
	n.draw_line(Vector2(-3400, 0), Vector2(3400, 0), Color(0.0, 0.0, 0.0, 0.12), 3.0)

func _park_fg(n: Node2D) -> void:
	# overhanging branches in the top corners
	var r := RandomNumberGenerator.new()
	r.seed = 88
	var dark := Color(0.06, 0.16, 0.06)
	var mid := Color(0.1, 0.24, 0.09)
	n.draw_line(Vector2(-2300, -1450), Vector2(-1500, -1120), Color(0.1, 0.07, 0.05), 18.0)
	n.draw_line(Vector2(2300, -1400), Vector2(1600, -1150), Color(0.1, 0.07, 0.05), 16.0)
	for i in range(14):
		n.draw_circle(Vector2(-2100 + r.randf_range(0, 700), -1420 + r.randf_range(0, 320)), r.randf_range(60, 130), dark if i % 2 == 0 else mid)
	for i in range(12):
		n.draw_circle(Vector2(1500 + r.randf_range(0, 650), -1400 + r.randf_range(0, 300)), r.randf_range(60, 120), dark if i % 2 == 0 else mid)
	# a fence corner post close to the camera on each side, out past the walls
	for px in [-2500.0, 2500.0]:
		n.draw_line(Vector2(px, 700), Vector2(px, -1500), Color(0.22, 0.23, 0.25, 0.96), 34.0)
		n.draw_line(Vector2(px - 9.0, 700), Vector2(px - 9.0, -1500), Color(0.6, 0.62, 0.66, 0.9), 7.0)

# ============================================================================================
# Living crowds + ambient life (every stage)
# --------------------------------------------------------------------------------------------
# Spectators are seeded once per match as individual records (same look as the old painters:
# each seeder replays the painter's RNG). Every frame _tick_life() advances each person's own
# idle fidgets (breathing, weight shift, head turns, nods, blinks, phones, small cheers) and any
# queued reaction to punch(); the crowd layers then redraw from that state. Reactions are
# per-person: who reacts, how (jump / arms / fist / clap / point / flinch / cover / lean / film),
# how hard and after what delay all depend on the hit's power, the spectator's temperament and
# their distance from the action, so soft hits stir a few nearby people and KOs ripple outward.
# Idle phases and temperaments come from a per-match random seed, so no two matches look alike.
# Ambient actors (birds, steam, sparks, confetti, lanterns, traffic, boats, fireworks...) give
# quiet and crowd-free sets the same life and also react to big hits through gust/punch.
# ============================================================================================
var crowd_sets: Array = []          # [{"layer": Layer, "px": float, "people": Array}]
var amb: Array = []                 # ambient actors
var amb_layers: Dictionary = {}     # key -> Layer
var life := RandomNumberGenerator.new()
var gust := 0.0                     # wind/shake from big hits, decays
var _cam_dx := 0.0
var _view_half := 4000.0
var _spont := 2.0
var _groove_stage := false
## Update spectators every Nth frame (stage-select thumbnails use 2 to stay cheap).
var life_stride := 1
## Stage select pauses the crowds on every card but the highlighted one.
var life_on := true
var _life_acc := 0.0
var _life_frame := 0

const PERS_HYPE := 0
const PERS_NERVY := 1
const PERS_COOL := 2
const PERS_FILM := 3

func _life_begin() -> void:
	crowd_sets.clear()
	amb.clear()
	amb_layers.clear()
	gust = 0.0
	life.randomize()
	_spont = life.randf_range(1.0, 3.0)
	_groove_stage = stage_id in ["warehouse", "broadcast_studio", "speakeasy", "night_market", "neon_alley", "school_gym"]

## One spectator record with the defaults of the classic silhouette.
## One living spectator: look (set once by a seeder) + live pose state (set by _tick_person).
class Spec extends RefCounted:
	var x: float = 0.0
	var y: float = 0.0
	var w: float = 0.0
	var h: float = 0.0
	var hr: float = 0.0
	var sc: float = 1.0
	var body: Color = Color(0, 0, 0)
	var skin: Color = Color(0, 0, 0)
	var hair: Color = Color(0, 0, 0, 0)
	var hairw: float = 0.5
	var hl: Color = Color(0, 0, 0, 0)
	var hl0: float = -2.4
	var hl1: float = -0.7
	var hlw: float = 2.5
	var rim2: Color = Color(0, 0, 0, 0)
	var r20: float = 0.0
	var r21: float = 0.0
	var edges: bool = false
	var shl: bool = false
	var eyes: int = 0
	var prop: String = ""
	var pc: Color = Color(1, 1, 1)
	var hold: String = ""
	var hc: Color = Color(1, 1, 1)
	var hside: float = 1.0
	var hdx: float = 0.0
	var shape: String = ""
	var nk: float = 0.75
	var hof: float = 0.8
	var nw: float = 0.15
	var sw: float = 0.42
	var bw: float = 0.5
	var shf: float = 0.62
	var fr: float = 0.0
	var px: float = 0.0
	var pers: int = 0
	var temper: float = 1.0
	var ph: float = 0.0
	var bf: float = 1.5
	var lean0: float = 0.0
	var lean_to: float = 0.0
	var look: float = 0.0
	var look_to: float = 0.0
	var fid: float = 1.0
	var nod: float = 0.0
	var tph: float = 0.0
	var fist: float = 0.0
	var blink: float = 2.0
	var groove: bool = false
	var gph: float = 0.0
	var rd: float = -1.0
	var rp: float = 0.0
	var rk: String = ""
	var rt: float = -1.0
	var ra: float = 0.0
	var rdur: float = 1.0
	var hops: int = 1
	var lean: float = 0.0
	var lift: float = 0.0
	var aL: float = 0.0
	var aR: float = 0.0
	var am: String = ""
	var amt: float = 0.0

func _mk(x: float, y: float, w: float, h: float, hr: float, body: Color, sc: float = 1.0) -> Spec:
	var s := Spec.new()
	s.x = x
	s.y = y
	s.w = w
	s.h = h
	s.hr = hr
	s.body = body
	s.skin = body
	s.sc = sc
	return s

func _life_init(s: Spec) -> void:
	var roll := life.randf()
	var pers := PERS_HYPE
	if roll < 0.38:
		pers = PERS_HYPE
	elif roll < 0.58:
		pers = PERS_NERVY
	elif roll < 0.84:
		pers = PERS_COOL
	else:
		pers = PERS_FILM
	if s.prop in ["cam", "boom", "headset"]:
		pers = PERS_COOL
	s.pers = pers
	s.temper = life.randf_range(0.55, 1.25)
	s.ph = life.randf() * TAU
	s.bf = life.randf_range(1.1, 2.3)
	s.lean0 = 0.0
	s.lean_to = life.randf_range(-2.0, 2.0)
	s.look = 0.0
	s.look_to = life.randf_range(-0.6, 0.6)
	s.fid = life.randf_range(0.3, 5.0)
	s.nod = 0.0
	s.tph = 0.0
	s.fist = 0.0
	s.blink = life.randf_range(1.0, 5.0)
	s.groove = life.randf() < 0.4
	s.gph = life.randf_range(-0.6, 0.6)
	s.rd = -1.0
	s.rp = 0.0
	s.rk = ""
	s.rt = -1.0
	s.ra = 0.0
	s.rdur = 1.0
	s.hops = 1
	s.lean = 0.0
	s.lift = 0.0
	s.aL = 0.0
	s.aR = 0.0
	s.am = ""
	s.amt = 0.0

## Registers a crowd layer whose people redraw from their live state every frame.
func _crowd_layer(lname: String, px: float, py: float, z: int, people: Array) -> Layer:
	var cs := {"px": px, "people": people}
	var l := _add_layer(lname, px, py, _paint_living.bind(cs), z)
	cs["layer"] = l
	crowd_sets.append(cs)
	for s: Spec in people:
		s.px = px
		_life_init(s)
	return l

func _rel_x(s: Spec, px: float) -> float:
	return s.x - _cam_dx * px

## A hit, super or KO lands. Not everyone sees it, not everyone cares, nobody reacts in sync.
func _crowd_react(p: float, at_x: float) -> void:
	var soft := p < 0.4
	for cs in crowd_sets:
		var px: float = cs["px"]
		var last_kind := ""
		var same_run := 0
		for s: Spec in cs["people"]:
			var rel := _rel_x(s, px)
			if at_x != INF:
				rel = s.x - (at_x - _cam_dx) - _cam_dx * px
			var dist := absf(rel)
			var near := clampf(1.0 - dist / (900.0 + p * 1800.0), 0.0, 1.0)
			var temper: float = s.temper
			var chance := 0.0
			if soft:
				chance = near * near * 0.55 * temper
			else:
				chance = (0.25 + near * 0.6) * temper * (0.6 + p * 0.6)
			if life.randf() > chance:
				continue
			var amp := clampf(p * life.randf_range(0.6, 1.25) * (0.55 + near * 0.6), 0.12, 1.0)
			if s.rt >= 0.0 and s.ra > amp * 1.1:
				continue
			var kind := _pick_reaction(s, p)
			if last_kind != "" and life.randf() < 0.3:
				kind = last_kind      # little pockets of people doing the same thing
			# keep any group varied: once two have done the same move, the next one does something else
			if kind == last_kind and same_run >= 2:
				kind = _ALT_REACT.get(kind, "arms")
			same_run = same_run + 1 if kind == last_kind else 1
			last_kind = kind
			s.rk = kind
			s.rp = amp
			s.rd = life.randf_range(0.03, 0.22) + dist / (1500.0 + p * 2200.0) + (0.0 if p >= 0.6 else life.randf_range(0.0, 0.25))
			s.hops = 2 if (p >= 0.6 and life.randf() < 0.5) else 1

const _ALT_REACT := {"jump": "arms", "arms": "fist", "fist": "clap", "clap": "point", "point": "lean", "flinch": "cover", "cover": "flinch", "lean": "nod", "nod": "clap", "phone": "point"}

func _pick_reaction(s: Spec, p: float) -> String:
	var r := life.randf()
	var big := p >= 0.55
	match int(s.pers):
		PERS_HYPE:
			if big:
				return "jump" if r < 0.45 else ("arms" if r < 0.85 else "fist")
			return "fist" if r < 0.5 else ("arms" if r < 0.75 else "clap")
		PERS_NERVY:
			if big:
				return "cover" if r < 0.45 else ("flinch" if r < 0.8 else "arms")
			return "flinch" if r < 0.6 else "cover"
		PERS_COOL:
			if big:
				return "clap" if r < 0.4 else ("point" if r < 0.7 else ("fist" if r < 0.85 else "lean"))
			return "lean" if r < 0.5 else ("nod" if r < 0.8 else "clap")
		_:
			if big:
				return "phone" if r < 0.55 else ("point" if r < 0.8 else "arms")
			return "phone" if r < 0.7 else "lean"

func _tick_life(frame_dt: float) -> void:
	if not life_on:
		return
	_life_acc += frame_dt
	_life_frame += 1
	if life_stride > 1 and _life_frame % life_stride != 0:
		return
	var delta := _life_acc
	_life_acc = 0.0
	gust = maxf(0.0, gust - delta * 0.8)
	_spont -= delta
	var all_people: Array = []
	var lim := _view_half + 320.0
	for cs in crowd_sets:
		var px: float = cs["px"]
		for s: Spec in cs["people"]:
			# off-screen people hold still (their queued reactions wait) until the camera comes back
			if absf(s.x - _cam_dx * px) <= lim:
				_tick_person(s, delta, px)
			elif s.rd >= 0.0:
				s.rd = -1.0
		all_people.append(cs["people"])
		(cs["layer"] as CanvasItem).queue_redraw()
	# now and then somebody cheers on their own, sometimes their mate joins in
	if _spont <= 0.0:
		_spont = life.randf_range(0.8, 3.2)
		if not all_people.is_empty():
			var group: Array = all_people[life.randi() % all_people.size()]
			if not group.is_empty():
				var i := life.randi() % group.size()
				for k in range(i, mini(i + 1 + (1 if life.randf() < 0.35 else 0), group.size())):
					var s: Spec = group[k]
					if s.rt < 0.0 and s.rd < 0.0:
						var kinds := ["fist", "clap", "point", "arms", "nod", "lean"]
						s.rk = kinds[life.randi() % kinds.size()]
						s.rp = life.randf_range(0.2, 0.5)
						s.rd = float(k - i) * life.randf_range(0.15, 0.4)
						s.hops = 1
	_tick_amb(delta)
	for k in amb_layers:
		(amb_layers[k] as CanvasItem).queue_redraw()

func _tick_person(s: Spec, dt: float, px: float) -> void:
	var sc: float = s.sc
	# idle fidgets
	var fid: float = s.fid - dt
	if fid <= 0.0:
		fid = life.randf_range(1.4, 6.5)
		var r := life.randf()
		if r < 0.38:
			# glance about, or back at the fight
			s.look_to = life.randf_range(-1.0, 1.0) if life.randf() < 0.6 else clampf(-_rel_x(s, px) / 600.0, -1.0, 1.0)
		elif r < 0.62:
			s.lean_to = life.randf_range(-3.5, 3.5) * sc
		elif r < 0.72:
			s.nod = 0.7
		elif r < 0.82 and s.hold == "":
			s.tph = life.randf_range(1.8, 4.0)
		elif r < 0.88:
			s.fist = 0.9
		else:
			s.look_to = 0.0
	s.fid = fid
	s.look = lerpf(s.look, s.look_to, clampf(dt * 4.0, 0.0, 1.0))
	s.lean0 = lerpf(s.lean0, s.lean_to, clampf(dt * 1.6, 0.0, 1.0))
	s.nod = maxf(0.0, s.nod - dt)
	s.tph = maxf(0.0, s.tph - dt)
	s.fist = maxf(0.0, s.fist - dt)
	var bl: float = s.blink - dt
	if bl < -0.12:
		bl = life.randf_range(1.5, 5.5)
	s.blink = bl
	# base pose: breathing + own-phase sway, a little groove on the music sets
	var breathe := sin(t * s.bf + s.ph)
	var lift := (breathe * 0.5 + 0.5) * 1.6 * sc
	var lean: float = s.lean0 + sin(t * s.bf * 0.37 + s.ph * 1.7) * 1.2 * sc
	if _groove_stage and bool(s.groove):
		lift += clampf(music_beat + s.gph * 0.3, 0.0, 1.0) * 4.0 * sc
		lean += sin(t * 2.2 + s.ph) * 1.4 * sc
	var aL := 0.0
	var aR := 0.0
	var am := ""
	var amt := 0.0
	if s.nod > 0.0:
		lift -= sin(s.nod * 9.0) * 1.5 * sc
	if s.tph > 0.0:
		am = "phone"
		amt = clampf(minf(s.tph, 4.0 - s.tph) * 3.0, 0.0, 0.75)
	if s.fist > 0.0:
		aR = maxf(aR, sin(s.fist / 0.9 * PI) * (0.6 + 0.2 * sin(t * 14.0)))
	# queued reaction
	var rd: float = s.rd
	if rd >= 0.0:
		rd -= dt
		if rd < 0.0:
			s.rt = 0.0
			s.ra = s.rp
			var kind := s.rk
			s.rdur = life.randf_range(0.7, 1.3) * (1.4 if kind == "phone" else 1.0) * (1.0 + s.ra * 0.5)
			rd = -1.0
		s.rd = rd
	var rt: float = s.rt
	if rt >= 0.0:
		rt += dt
		var dur: float = s.rdur
		if rt > dur:
			s.rt = -1.0
		else:
			s.rt = rt
			var ra: float = s.ra
			var env := clampf(rt / 0.1, 0.0, 1.0) * (1.0 - smoothstep(dur * 0.55, dur, rt)) * ra
			var toward := -signf(_rel_x(s, px))
			if toward == 0.0:
				toward = 1.0
			match s.rk:
				"jump":
					var hops: int = s.hops
					lift += absf(sin(rt / dur * PI * float(hops))) * (1.0 - rt / dur * 0.5) * 18.0 * sc * ra
					aL = maxf(aL, env * 0.9)
					aR = maxf(aR, env * 0.9)
				"arms":
					aL = maxf(aL, env * (0.88 + 0.12 * sin(rt * 15.0)))
					aR = maxf(aR, env * (0.88 + 0.12 * sin(rt * 15.0 + 1.3)))
					lift += env * 3.0 * sc
				"fist":
					aR = maxf(aR, env * (0.75 + 0.25 * sin(rt * 17.0)))
					lift += env * absf(sin(rt * 8.5)) * 4.0 * sc
				"clap":
					am = "clap"
					amt = env
				"point":
					am = "point"
					amt = env
					s.look_to = toward
				"flinch":
					lean += -toward * 8.0 * sc * env
					lift -= 3.0 * sc * env
					s.look_to = -toward * 0.6
				"cover":
					am = "cover"
					amt = env
					lift -= 2.0 * sc * env
				"lean":
					lean += toward * 6.0 * sc * env
					s.look_to = toward
				"nod":
					lift -= absf(sin(rt * 10.0)) * 2.5 * sc * env
				"phone":
					am = "phone"
					amt = maxf(amt, env)
	s.lean = lean
	s.lift = lift
	s.aL = aL
	s.aR = aR
	s.am = am
	s.amt = amt

func _paint_living(n: Node2D, cs: Dictionary) -> void:
	var px: float = cs["px"]
	var lim := _view_half + 260.0
	for s: Spec in cs["people"]:
		if absf(_rel_x(s, px)) > lim:
			continue
		if s.shape == "sit":
			_draw_sitter(n, s)
		else:
			_draw_person(n, s)

func _arm(n: Node2D, from: Vector2, to: Vector2, col: Color, hand: Color, sc: float, fr: float = 0.0) -> void:
	n.draw_line(from, to, col, 9.0 * sc)
	n.draw_circle(to, (fr if fr > 0.0 else 5.5 * sc), hand)

func _draw_person(n: Node2D, s: Spec) -> void:
	var sc: float = s.sc
	var w: float = s.w
	var h: float = s.h
	var hr: float = s.hr
	var lean: float = s.lean
	var lift: float = s.lift
	var x: float = s.x + lean * 0.25
	var by: float = s.y - lift
	var body: Color = s.body
	var skin: Color = s.skin
	var prop := s.prop
	var hold := s.hold
	var top_y := by - h * s.nk
	var sh_y := by - h * s.shf
	var tx := x + lean
	var sx := x + lean * 0.7
	var hx := tx + s.look * hr * 0.22
	var hy := top_y - hr * s.hof
	if s.nod > 0.0:
		hy += sin(s.nod * 9.0) * hr * 0.08
	var bw: float = s.bw
	var swf: float = s.sw
	var nw: float = s.nw
	# behind the body
	if prop == "pack":
		n.draw_rect(Rect2(x + w * 0.22, by - h * 0.68, w * 0.42, h * 0.42), body.darkened(0.35))
	elif prop == "umb":
		var top := Vector2(tx + w * 0.15, hy - hr * 2.4)
		n.draw_line(Vector2(sx + w * 0.3, sh_y + 6.0), top, Color(0.1, 0.1, 0.12), 3.0)
		var pc: Color = s.pc
		var ur := w * 1.15
		var pts := PackedVector2Array([top + Vector2(-ur, ur * 0.38)])
		for i in range(9):
			var a := PI + float(i) / 8.0 * PI
			pts.append(top + Vector2(cos(a) * ur, sin(a) * ur * 0.42 + ur * 0.3))
		pts.append(top + Vector2(ur, ur * 0.38))
		n.draw_colored_polygon(pts, pc)
		n.draw_polyline(pts, pc.lightened(0.25), 2.0)
	n.draw_colored_polygon(PackedVector2Array([
		Vector2(x - w * bw, by), Vector2(sx - w * swf, sh_y),
		Vector2(tx - w * nw, top_y), Vector2(tx + w * nw, top_y),
		Vector2(sx + w * swf, sh_y), Vector2(x + w * bw, by)]), body)
	if prop == "vest":
		var pc2: Color = s.pc
		n.draw_colored_polygon(PackedVector2Array([Vector2(x - w * bw * 0.8, by), Vector2(sx - w * swf * 0.8, sh_y + 4.0),
			Vector2(tx - w * nw * 0.6, top_y + 4.0), Vector2(tx, top_y + h * 0.18), Vector2(tx + w * nw * 0.6, top_y + 4.0),
			Vector2(sx + w * swf * 0.8, sh_y + 4.0), Vector2(x + w * bw * 0.8, by)]), pc2)
		n.draw_line(Vector2(x - w * bw * 0.78, by - h * 0.28), Vector2(x + w * bw * 0.78, by - h * 0.28), Color(1.6, 1.6, 1.5, 0.8), 3.0 * sc)
	if bool(s.edges):
		var c1: Color = s.hl
		var c2: Color = s.rim2
		n.draw_line(Vector2(sx - w * swf, sh_y), Vector2(x - w * bw, by), Color(c1.r, c1.g, c1.b, c1.a), 2.0)
		n.draw_line(Vector2(sx + w * swf, sh_y), Vector2(x + w * bw, by), Color(c2.r, c2.g, c2.b, c2.a), 2.0)
	if bool(s.shl):
		n.draw_line(Vector2(sx - w * 0.38, by - h * 0.63), Vector2(tx - w * 0.12, top_y + 1.0), s.hl, 2.0)
	# head
	n.draw_circle(Vector2(hx, hy), hr, skin)
	var hair: Color = s.hair
	if hair.a > 0.0:
		n.draw_arc(Vector2(hx, hy), hr * 0.98, PI + 0.3, TAU - 0.3, 10, hair, hr * s.hairw)
	var hl: Color = s.hl
	if hl.a > 0.0:
		n.draw_arc(Vector2(hx, hy), hr, s.hl0, s.hl1, 8, hl, s.hlw)
	var r2: Color = s.rim2
	if r2.a > 0.0:
		n.draw_arc(Vector2(hx, hy), hr, s.r20, s.r21, 8, r2, 2.5)
	var look: float = s.look
	var eyes: int = s.eyes
	if eyes == 1:
		var ey := hy + hr * 0.12
		for ex in [-hr * 0.36, hr * 0.36]:
			var ex2: float = hx + ex + look * hr * 0.1
			n.draw_rect(Rect2(ex2 - hr * 0.11, ey - hr * 0.07, hr * 0.22, hr * 0.14), Color(0.9, 0.88, 0.82, 0.8))
			n.draw_rect(Rect2(ex2 - hr * 0.04 + look * hr * 0.05, ey - hr * 0.05, hr * 0.08, hr * 0.1), Color(0.05, 0.04, 0.03))
	elif eyes == 2 and s.blink > 0.0:
		var eye_y := hy + hr * 0.15
		var ew := hr * 0.22
		var eh := hr * 0.14
		for ex in [-hr * 0.38, hr * 0.38]:
			var ex3: float = hx + ex + look * hr * 0.12
			n.draw_rect(Rect2(ex3 - ew * 0.5, eye_y - eh * 0.5, ew, eh), Color(0.95, 0.92, 0.85, 0.85))
			n.draw_rect(Rect2(ex3 - ew * 0.15 + look * ew * 0.25, eye_y - eh * 0.35, ew * 0.3, eh * 0.55), Color(0.02, 0.02, 0.03, 0.9))
	# hats and head props
	match prop:
		"cap":
			var cc: Color = s.pc
			n.draw_arc(Vector2(hx, hy - 2.0), hr, PI, TAU, 10, cc, hr * 0.6)
			n.draw_line(Vector2(hx - hr * 1.5 * signf(0.5 - look), hy - hr * 0.2), Vector2(hx, hy - hr * 0.2), cc, 5.0)
		"flatcap":
			var fc: Color = body.darkened(0.3)
			n.draw_rect(Rect2(hx - hr * 1.05, hy - hr * 0.72, hr * 2.1, hr * 0.5), fc)
			n.draw_rect(Rect2(hx - hr * 0.2, hy - hr * 0.36, hr * 1.6, hr * 0.2), fc)
		"hardhat":
			var hc: Color = s.pc
			n.draw_arc(Vector2(hx, hy - hr * 0.1), hr * 1.02, PI, TAU, 12, hc, hr * 0.7)
			n.draw_rect(Rect2(hx - hr * 1.3, hy - hr * 0.2, hr * 2.6, hr * 0.2), hc.darkened(0.15))
		"fedora":
			var fd: Color = s.pc
			n.draw_rect(Rect2(hx - hr * 1.45, hy - hr * 0.55, hr * 2.9, hr * 0.22), fd)
			n.draw_colored_polygon(PackedVector2Array([Vector2(hx - hr * 0.85, hy - hr * 0.5), Vector2(hx - hr * 0.7, hy - hr * 1.35),
				Vector2(hx + hr * 0.7, hy - hr * 1.35), Vector2(hx + hr * 0.85, hy - hr * 0.5)]), fd)
			n.draw_rect(Rect2(hx - hr * 0.85, hy - hr * 0.72, hr * 1.7, hr * 0.16), Color(0.5, 0.1, 0.1, 0.9))
		"beanie":
			n.draw_arc(Vector2(hx, hy - 1.0), hr * 1.0, PI + 0.1, TAU - 0.1, 10, s.pc, hr * 0.75)
		"headset":
			n.draw_arc(Vector2(hx, hy), hr * 1.12, PI * 1.1, PI * 1.9, 10, Color(0.25, 0.25, 0.3), 4.0)
			n.draw_line(Vector2(hx - hr, hy), Vector2(hx - hr * 0.2, hy + hr * 0.7), Color(0.25, 0.25, 0.3), 3.0)
			n.draw_rect(Rect2(x - w * 0.55, by - h * 0.5, w * 0.3, h * 0.22), Color(0.85, 0.85, 0.8, 0.8))
		"ember":
			var glow := 0.75 + 0.25 * sin(t * 2.3 + s.ph)
			n.draw_circle(Vector2(hx + w * 0.28, hy + hr * 0.76), 3.0, Color(2.6 * glow, 0.9 * glow, 0.2, 1.0))
		"case":
			n.draw_rect(Rect2(x + w * 0.42, by - h * 0.34, w * 0.5, h * 0.24), Color(0.12, 0.08, 0.06))
		"bags":
			var bc: Color = s.pc
			n.draw_rect(Rect2(x + w * 0.42, by - h * 0.36, w * 0.46, h * 0.28), bc)
			n.draw_arc(Vector2(x + w * 0.65, by - h * 0.36), w * 0.14, PI, TAU, 6, bc.darkened(0.4), 2.0)
		"cam":
			n.draw_rect(Rect2(hx - w * 0.1, hy - hr * 0.6, w * 0.95, hr * 1.1), body)
			n.draw_rect(Rect2(hx + w * 0.85, hy - hr * 0.35, w * 0.35, hr * 0.7), body)
			var tally := 2.6 if fposmod(t + s.ph, 3.0) < 2.6 else 0.6
			n.draw_circle(Vector2(hx + w * 0.1, hy - hr * 0.8), 4.0, Color(tally, 0.2, 0.2))
		"boom":
			var grip := Vector2(tx + w * 0.3, by - h * 0.9)
			var sway := sin(t * 0.9 + s.ph) * 10.0 + gust * 18.0 * sin(t * 6.0)
			var tip := grip + Vector2(s.hdx, s.hside) + Vector2(sway, 0.0)
			n.draw_line(Vector2(sx + w * 0.4, sh_y), grip, body, 9.0)
			n.draw_line(grip, tip, Color(0.12, 0.12, 0.14), 5.0)
			_ellipse(n, tip + Vector2(0, 18), Vector2(34, 16), Color(0.1, 0.1, 0.11))
		"chestphone":
			if s.am != "phone":
				var ph := Vector2(tx + w * 0.2, hy + hr * 1.1)
				n.draw_line(Vector2(sx + w * 0.3, by - h * 0.55), ph, body, 8.0 * sc)
				n.draw_rect(Rect2(ph.x - 6, ph.y - 12, 12, 18), Color(0.9, 1.4, 1.8, 0.9))
				_soft_glow(n, ph, Vector2(30, 26), Color(0.6, 1.0, 1.6, 0.3), 4)
	# arms
	var aL: float = s.aL
	var aR: float = s.aR
	var am := s.am
	var amt: float = s.amt
	var shL := Vector2(sx - w * swf * 0.92, sh_y + 4.0 * sc)
	var shR := Vector2(sx + w * swf * 0.92, sh_y + 4.0 * sc)
	var restL := Vector2(x - w * bw * 0.85, by - h * 0.3)
	var restR := Vector2(x + w * bw * 0.85, by - h * 0.3)
	var upL := Vector2(sx - w * 0.5, by - h - 32.0 * sc)
	var upR := Vector2(sx + w * 0.5, by - h - 32.0 * sc)
	# held items keep the right hand busy: reactions pump them instead
	if hold != "":
		var pump := maxf(aR, maxf(aL, amt * 0.6))
		var side: float = s.hside
		var sh := shR if side > 0.0 else shL
		var hand := Vector2(sh.x + s.hdx * 0.6 + side * w * 0.05, by - h - 36.0 * sc - pump * 14.0 * sc)
		hand.x += sin(t * 9.0 + s.ph) * pump * 10.0 * sc
		var fr: float = s.fr
		match hold:
			"arm":
				_arm(n, sh, hand, body, body, sc, fr)
			"phone":
				_arm(n, sh, hand + Vector2(0, 18.0 * sc), body, body, sc)
				n.draw_rect(Rect2(hand.x - 8.0, hand.y - 18.0, 18, 28), s.hc)
			"stick":
				_arm(n, sh, hand, body, body, sc)
				var tilt := Vector2(s.hdx * 0.3 + sin(t * 3.0 + s.ph) * (4.0 + pump * 10.0), -40.0)
				n.draw_line(hand, hand + tilt, s.hc, 6.0)
			"sign":
				var sw2 := 72.0 * sc
				var shL2 := shL
				_arm(n, shL2, hand + Vector2(-sw2 * 0.4, 30.0 * sc), body, skin, sc)
				_arm(n, sh, hand + Vector2(sw2 * 0.2, 30.0 * sc), body, skin, sc)
				var card := Rect2(hand.x - sw2 * 0.6, hand.y - 20.0 * sc, sw2, 44.0 * sc)
				n.draw_rect(card, Color(0.95, 0.93, 0.86))
				n.draw_rect(Rect2(card.position + Vector2(6, 8) * sc, Vector2(card.size.x - 12.0 * sc, 9.0 * sc)), s.hc)
				n.draw_rect(Rect2(card.position + Vector2(10, 24) * sc, Vector2(card.size.x * 0.6, 7.0 * sc)), s.hc)
				return
			"lantern":
				_arm(n, sh, hand + Vector2(0, 30.0 * sc), body, skin, sc)
				var lc: Color = s.hc
				var lp := hand + Vector2(sin(t * 2.0 + s.ph) * 4.0, 52.0 * sc)
				n.draw_line(hand + Vector2(0, 30.0 * sc), lp, Color(0.1, 0.08, 0.06), 2.0)
				_ellipse(n, lp + Vector2(0, 12.0 * sc), Vector2(13.0, 16.0) * sc, lc)
				_soft_glow(n, lp + Vector2(0, 12.0 * sc), Vector2(40, 40) * sc, Color(lc.r, lc.g, lc.b, 0.35), 4)
			"finger":
				_arm(n, sh, hand, s.hc, s.hc, sc * 1.5, 13.0 * sc)
				n.draw_line(hand, hand + Vector2(0, -26.0 * sc), s.hc, 8.0 * sc)
		if side > 0.0:
			aR = 0.0
		else:
			aL = 0.0
	var hand_c := skin
	if am == "clap" and amt > 0.05:
		var gap := (0.5 + 0.5 * sin(t * 22.0 + s.ph)) * w * 0.22 + 2.0
		var cy := sh_y - h * 0.08 * amt
		_arm(n, shL, shL.lerp(Vector2(tx - gap, cy), amt), body, hand_c, sc)
		if hold == "":
			_arm(n, shR, shR.lerp(Vector2(tx + gap, cy), amt), body, hand_c, sc)
		return
	if am == "cover" and amt > 0.05:
		_arm(n, shL, shL.lerp(Vector2(hx - hr * 0.45, hy + hr * 0.25), amt), body, hand_c, sc)
		if hold == "":
			_arm(n, shR, shR.lerp(Vector2(hx + hr * 0.45, hy + hr * 0.25), amt), body, hand_c, sc)
		return
	if am == "point" and amt > 0.05 and hold == "":
		var dir := -signf(s.x - _cam_dx * s.px)
		if dir == 0.0:
			dir = 1.0
		var sh2 := shR if dir > 0.0 else shL
		_arm(n, sh2, sh2.lerp(Vector2(sh2.x + dir * w * 1.05, by - h * 0.88), amt), body, hand_c, sc)
		if dir > 0.0:
			aR = 0.0
		else:
			aL = 0.0
	if am == "phone" and amt > 0.05 and hold == "":
		var ph2 := shR.lerp(Vector2(tx + w * 0.42, by - h - 22.0 * sc), amt)
		_arm(n, shR, ph2, body, hand_c, sc)
		n.draw_rect(Rect2(ph2.x - 7.0 * sc, ph2.y - 20.0 * sc, 15.0 * sc, 24.0 * sc), Color(0.08, 0.08, 0.1))
		n.draw_rect(Rect2(ph2.x - 5.0 * sc, ph2.y - 18.0 * sc, 11.0 * sc, 20.0 * sc), Color(1.5, 1.6, 2.0, 0.85 * amt))
		aR = 0.0
	if aL > 0.06:
		_arm(n, shL, restL.lerp(upL, aL), body, hand_c, sc)
	if aR > 0.06:
		_arm(n, shR, restR.lerp(upR, aR), body, hand_c, sc)

func _draw_sitter(n: Node2D, s: Spec) -> void:
	var x: float = s.x + s.lean * 0.6
	var seat: float = s.y - s.lift * 0.8
	var sc: float = s.sc
	var shirt: Color = s.body
	var skin: Color = s.skin
	_sit_kid(n, x, seat, sc, shirt, skin, s.pc)
	var aL: float = s.aL
	var aR: float = s.aR
	var am := s.am
	var amt: float = s.amt
	var shL := Vector2(x - 15.0 * sc, seat - 54.0 * sc)
	var shR := Vector2(x + 15.0 * sc, seat - 54.0 * sc)
	if am == "clap" and amt > 0.05:
		var gap := (0.5 + 0.5 * sin(t * 22.0 + s.ph)) * 8.0 * sc + 2.0
		_arm(n, shL, shL.lerp(Vector2(x - gap, seat - 70.0 * sc), amt), shirt, skin, sc * 0.8)
		_arm(n, shR, shR.lerp(Vector2(x + gap, seat - 70.0 * sc), amt), shirt, skin, sc * 0.8)
		return
	if am == "cover" and amt > 0.05:
		aL = maxf(aL, amt * 0.4)
		aR = maxf(aR, amt * 0.4)
	if aL > 0.06:
		_arm(n, shL, Vector2(x - 24.0 * sc, seat - 20.0 * sc).lerp(Vector2(x - 30.0 * sc, seat - 128.0 * sc), aL), shirt, skin, sc * 0.8)
	if aR > 0.06:
		_arm(n, shR, Vector2(x + 24.0 * sc, seat - 20.0 * sc).lerp(Vector2(x + 30.0 * sc, seat - 128.0 * sc), aR), shirt, skin, sc * 0.8)

# --------------------------------------------------------------------------------------------
# Spectator seeders. The classic ones replay the old painters' RNG so every set keeps its look.
# --------------------------------------------------------------------------------------------
func _seed_club(row: int) -> Array:
	var out: Array = []
	var r := RandomNumberGenerator.new()
	r.seed = 100 + row * 31
	var base_y := -105.0 if row == 1 else -150.0
	var scale := 1.0 if row == 1 else 0.82
	var x := -2800.0
	var col := Color(0.02, 0.015, 0.03) if row == 1 else Color(0.08, 0.05, 0.1)
	var rim_cols := [PINK, CYAN, AMBER]
	while x < 2800.0:
		var w := r.randf_range(46.0, 78.0) * scale
		var h := r.randf_range(110.0, 175.0) * scale
		var head := r.randf_range(22.0, 30.0) * scale
		var s := _mk(x, base_y, w, h, head, col, scale)
		var rc: Color = rim_cols[r.randi() % 3]
		rc.a = 0.5
		s.hl = rc
		s.hlw = 3.0
		var k := r.randf()
		if k < 0.2:
			s.hold = "arm"
			s.hside = 1.0 if r.randf() < 0.5 else -1.0
			s.hdx = r.randf_range(-12, 12)
			s.fr = 11.0 * scale
		elif k < 0.3:
			s.hold = "phone"
			s.hc = Color(1.6, 1.6, 2.0, 0.85)
		out.append(s)
		x += w * 0.78
	return out

func _day_shape(s: Spec) -> void:
	s.nk = 0.74
	s.hof = 0.75
	s.nw = 0.12
	s.sw = 0.38
	s.bw = 0.48
	s.shf = 0.6

func _seed_day(row: int) -> Array:
	var out: Array = []
	var r := RandomNumberGenerator.new()
	r.seed = 300 + row * 17
	var base_y := -108.0 if row == 1 else -148.0
	var scale := 1.0 if row == 1 else 0.84
	var shade := 0.72 if row == 1 else 0.55
	var shirts := [Color(0.2, 0.22, 0.34), Color(0.46, 0.14, 0.16), Color(0.14, 0.3, 0.22), Color(0.55, 0.47, 0.34),
		Color(0.1, 0.1, 0.12), Color(0.28, 0.32, 0.46), Color(0.7, 0.68, 0.62), Color(0.6, 0.3, 0.12)]
	var skins := [Color(0.42, 0.28, 0.2), Color(0.62, 0.44, 0.32), Color(0.3, 0.2, 0.15), Color(0.74, 0.57, 0.44)]
	var x := -2800.0
	while x < 2800.0:
		var w := r.randf_range(44.0, 72.0) * scale
		var h := r.randf_range(105.0, 168.0) * scale
		var head_r := r.randf_range(19.0, 27.0) * scale
		var shirt: Color = shirts[r.randi() % shirts.size()]
		shirt = shirt * shade
		shirt.a = 1.0
		var skin: Color = skins[r.randi() % skins.size()]
		skin = skin * shade
		skin.a = 1.0
		var s := _mk(x, base_y, w, h, head_r, shirt, scale)
		_day_shape(s)
		s.skin = skin
		s.hair = Color(0.1, 0.07, 0.05) * shade
		s.hl = Color(1.3, 1.1, 0.9, 0.55)
		s.hl0 = -1.2
		s.hl1 = -0.2
		s.eyes = 1
		out.append(s)
		x += w * 0.76
	return out

func _seed_eyes(row: int) -> Array:
	var out: Array = []
	var r := RandomNumberGenerator.new()
	r.seed = 200 + row * 41
	var base_y := -108.0 if row == 1 else -148.0
	var scale := 1.0 if row == 1 else 0.84
	var x := -2800.0
	var body := Color(0.03, 0.025, 0.04, 0.92)
	var rim: Color = _photo_def.get("rim", Color(1.2, 1.0, 0.8))
	rim.a = 0.45
	while x < 2800.0:
		var w := r.randf_range(44.0, 72.0) * scale
		var h := r.randf_range(105.0, 168.0) * scale
		var head_r := r.randf_range(20.0, 28.0) * scale
		var s := _mk(x, base_y, w, h, head_r, body, scale)
		_day_shape(s)
		s.hl = rim
		s.hl0 = -2.5
		s.hl1 = -0.8
		s.eyes = 2
		out.append(s)
		x += w * 0.76
	return out

func _seed_commuters(row: int) -> Array:
	var out: Array = []
	var r := RandomNumberGenerator.new()
	r.seed = 640 + row * 13
	var base_y := -110.0 if row == 1 else -150.0
	var scale := 1.0 if row == 1 else 0.84
	var shade := 0.75 if row == 1 else 0.55
	var coats := [Color(0.1, 0.11, 0.1), Color(0.22, 0.24, 0.2), Color(0.3, 0.21, 0.14), Color(0.14, 0.16, 0.24), Color(0.34, 0.1, 0.1), Color(0.4, 0.38, 0.32)]
	var rim: Color = _photo_def.get("key", Color(1.1, 1.2, 1.0))
	rim.a = 0.55
	var x := -2800.0
	while x < 2800.0:
		if r.randf() < 0.2:
			x += r.randf_range(60.0, 180.0)
			continue
		var w := r.randf_range(46.0, 70.0) * scale
		var h := r.randf_range(120.0, 176.0) * scale
		var head_r := r.randf_range(19.0, 25.0) * scale
		var coat: Color = coats[r.randi() % coats.size()] * shade
		coat.a = 1.0
		var k := r.randf()
		var s := _mk(x, base_y, w, h, head_r, coat, scale)
		s.nk = 0.76
		s.nw = 0.14
		s.sw = 0.4
		s.bw = 0.52
		s.skin = Color(0.07, 0.055, 0.05)
		s.hl = rim
		s.hl0 = -2.7
		s.hl1 = -0.45
		s.shl = true
		if k < 0.16:
			s.prop = "pack"
		elif k < 0.36:
			s.prop = "flatcap"
		elif k < 0.56:
			s.prop = "chestphone"
		elif k < 0.68:
			s.prop = "case"
		out.append(s)
		x += w * r.randf_range(0.85, 1.25)
	return out

func _seed_alley() -> Array:
	var out: Array = []
	var spots := [-2350.0, -1900.0, -1580.0, -1180.0, 1180.0, 1520.0, 1880.0, 2320.0]
	var r := RandomNumberGenerator.new()
	r.seed = 830
	var base_y := -110.0
	var red := Color(2.2, 0.25, 0.3, 0.6)
	var cyan := Color(0.3, 1.6, 2.0, 0.6)
	var body := Color(0.025, 0.02, 0.03, 0.96)
	for sp in spots:
		var x: float = float(sp) + r.randf_range(-60, 60)
		var h := r.randf_range(150.0, 186.0)
		var w := h * 0.4
		var head_r := h * 0.12
		var s := _mk(x, base_y, w, h, head_r * 1.18, body)
		s.nk = 0.76
		s.hof = 0.7 / 1.18
		s.nw = 0.16
		s.hl = red
		s.hl0 = PI * 0.95
		s.hl1 = PI * 1.45
		s.rim2 = cyan
		s.r20 = -PI * 0.45
		s.r21 = 0.05
		s.edges = true
		if r.randf() < 0.4:
			s.prop = "ember"
		out.append(s)
	return out

func _seed_studio(row: int) -> Array:
	var out: Array = []
	var r := RandomNumberGenerator.new()
	r.seed = 900 + row * 29
	var base_y := -108.0 if row == 1 else -150.0
	var scale := 1.0 if row == 1 else 0.82
	var body := Color(0.02, 0.022, 0.03) if row == 1 else Color(0.05, 0.055, 0.07)
	var rim: Color = _photo_def.get("key", Color(1.1, 1.1, 1.2))
	rim.a = 0.5
	var sticks := [Color(2.0, 0.3, 0.9), Color(0.3, 1.5, 2.2), Color(0.4, 2.0, 0.6)]
	var x := -2800.0
	while x < 2800.0:
		var w := r.randf_range(46.0, 72.0) * scale
		var h := r.randf_range(112.0, 170.0) * scale
		var head_r := r.randf_range(20.0, 27.0) * scale
		var kind := r.randf()
		if row == 1 and absf(x) < 900.0 and kind < 0.5:
			x += w * 1.4
			continue
		var s := _mk(x, base_y, w, h, head_r, body, scale)
		s.hl = rim
		s.hl0 = -2.5
		s.hl1 = -0.6
		if row == 0:
			if kind < 0.25:
				s.hold = "stick"
				s.hc = sticks[r.randi() % sticks.size()]
				s.hdx = r.randf_range(-16, 16)
				r.randf_range(-10, 10)
			elif kind < 0.35:
				s.hold = "phone"
				s.hc = Color(1.6, 1.6, 2.0, 0.85)
		else:
			if kind < 0.3:
				s.prop = "cam"
			elif kind < 0.5:
				s.prop = "boom"
				s.hdx = r.randf_range(180, 260) * (1.0 if x < 0.0 else -1.0)
				s.hside = -r.randf_range(200, 260)
			elif kind < 0.75:
				s.prop = "headset"
		out.append(s)
		x += w * 0.8
	return out

func _seed_park_kids() -> Array:
	var out: Array = []
	var seat := -126.0 - 74.0
	var shirts := [Color(0.9, 0.3, 0.2), Color(0.2, 0.4, 0.8), Color(0.95, 0.8, 0.2), Color(0.92, 0.92, 0.9), Color(0.3, 0.6, 0.35), Color(0.5, 0.25, 0.6)]
	var skins := [Color(0.42, 0.28, 0.2), Color(0.66, 0.48, 0.36), Color(0.3, 0.2, 0.15), Color(0.8, 0.62, 0.48)]
	var pants := [Color(0.18, 0.22, 0.34), Color(0.12, 0.12, 0.14), Color(0.5, 0.46, 0.4)]
	var seats := [[-2220.0, 0.9], [-2110.0, 1.0], [-1960.0, 0.8], [-900.0, 1.05], [-760.0, 0.85], [720.0, 0.9], [860.0, 1.0], [2080.0, 1.1], [2230.0, 0.8]]
	for i in range(seats.size()):
		var e: Array = seats[i]
		var s := _mk(float(e[0]), seat, 40.0, 70.0, 17.0, shirts[i % shirts.size()], float(e[1]))
		s.shape = "sit"
		s.skin = skins[(i * 3) % skins.size()]
		s.pc = pants[i % pants.size()]
		out.append(s)
	return out

func _seed_park_crowd() -> Array:
	var out: Array = []
	var r := RandomNumberGenerator.new()
	r.seed = 5150
	var base_y := -110.0
	var shirts := [Color(0.88, 0.88, 0.86), Color(0.2, 0.3, 0.6), Color(0.72, 0.18, 0.18), Color(0.12, 0.12, 0.14),
		Color(0.9, 0.62, 0.2), Color(0.24, 0.52, 0.3), Color(0.5, 0.5, 0.56)]
	var skins := [Color(0.42, 0.28, 0.2), Color(0.62, 0.44, 0.32), Color(0.3, 0.2, 0.15), Color(0.76, 0.58, 0.45)]
	for gx in [-2500.0, -1700.0, -420.0, 1150.0, 2500.0]:
		var count := r.randi_range(2, 4)
		for k in range(count):
			var x: float = gx + float(k) * 62.0 + r.randf_range(-10.0, 10.0)
			var w := r.randf_range(48.0, 64.0)
			var h := r.randf_range(120.0, 170.0)
			var head_r := r.randf_range(19.0, 24.0)
			var shirt: Color = shirts[r.randi() % shirts.size()]
			var skin: Color = skins[r.randi() % skins.size()]
			var s := _mk(x, base_y, w, h, head_r, shirt)
			_day_shape(s)
			s.bw = 0.46
			s.skin = skin
			s.hair = Color(0.1, 0.07, 0.05)
			s.hl = Color(1.3, 1.15, 0.95, 0.5)
			s.hl0 = PI + 0.4
			s.hl1 = PI + 1.3
			if r.randf() < 0.35:
				s.prop = "cap"
				s.pc = (shirts[(k + 2) % shirts.size()] as Color).darkened(0.3)
			out.append(s)
	return out

## Generic crowd for the newer sets. opts: seed, base_y, scale, shade, step, gap (empty band
## around x=0 for the near row), x0/x1, sparse (chance of a gap), style ("day"|"sil"),
## shirts/skins palettes, props: {prop_name: chance}, holds: {hold_name: [chance, color]}.
func _seed_folk(opts: Dictionary) -> Array:
	var out: Array = []
	var r := RandomNumberGenerator.new()
	r.seed = int(opts.get("seed", 1))
	var base_y: float = opts.get("base_y", -110.0)
	var scale: float = opts.get("scale", 1.0)
	var shade: float = opts.get("shade", 0.8)
	var step: float = opts.get("step", 0.8)
	var gap: float = opts.get("gap", 0.0)
	var sparse: float = opts.get("sparse", 0.0)
	var style := String(opts.get("style", "day"))
	var shirts: Array = opts.get("shirts", [Color(0.2, 0.22, 0.34), Color(0.46, 0.14, 0.16), Color(0.14, 0.3, 0.22), Color(0.55, 0.47, 0.34), Color(0.1, 0.1, 0.12)])
	var skins: Array = opts.get("skins", [Color(0.42, 0.28, 0.2), Color(0.62, 0.44, 0.32), Color(0.3, 0.2, 0.15), Color(0.74, 0.57, 0.44)])
	var props: Dictionary = opts.get("props", {})
	var holds: Dictionary = opts.get("holds", {})
	var rim: Color = opts.get("rim", _photo_def.get("rim", Color(1.2, 1.0, 0.8)))
	var x: float = opts.get("x0", -2800.0)
	var x1: float = opts.get("x1", 2800.0)
	while x < x1:
		var w := r.randf_range(44.0, 70.0) * scale
		if (gap > 0.0 and absf(x) < gap) or r.randf() < sparse:
			x += w * r.randf_range(0.9, 1.6)
			continue
		var h := r.randf_range(108.0, 170.0) * scale
		var head_r := r.randf_range(19.0, 26.0) * scale
		var shirt: Color = shirts[r.randi() % shirts.size()]
		var skin: Color = skins[r.randi() % skins.size()]
		var s: Spec
		if style == "sil":
			var body := Color(shirt.r * shade * 0.35, shirt.g * shade * 0.35, shirt.b * shade * 0.35, 0.96)
			s = _mk(x, base_y, w, h, head_r, body, scale)
			_day_shape(s)
			s.skin = body.darkened(0.2)
			s.hl = Color(rim.r, rim.g, rim.b, 0.5)
			s.hl0 = -2.5 if r.randf() < 0.5 else PI * 0.95
			s.hl1 = -0.7 if s.hl0 < 0.0 else PI * 1.5
			if r.randf() < float(opts.get("eyes", 0.0)):
				s.eyes = 2
		else:
			var sh := Color(shirt.r * shade, shirt.g * shade, shirt.b * shade, 1.0)
			var sk := Color(skin.r * shade, skin.g * shade, skin.b * shade, 1.0)
			s = _mk(x, base_y, w, h, head_r, sh, scale)
			_day_shape(s)
			s.skin = sk
			s.hair = Color(0.1 * shade, 0.07 * shade, 0.05 * shade, 1.0)
			s.hl = Color(rim.r, rim.g, rim.b, 0.5)
			s.hl0 = -1.2
			s.hl1 = -0.2
			s.eyes = 1 if r.randf() < 0.85 else 0
		var pr := r.randf()
		var acc := 0.0
		for pname in props:
			var pv = props[pname]
			var chance := 0.0
			if pv is Array:
				chance = float(pv[0])
			else:
				chance = float(pv)
			acc += chance
			if pr < acc:
				s.prop = String(pname)
				if pv is Array:
					var pal: Array = pv[1]
					s.pc = pal[r.randi() % pal.size()]
				break
		var hrl := r.randf()
		var hacc := 0.0
		for hname in holds:
			var hv: Array = holds[hname]
			hacc += float(hv[0])
			if hrl < hacc:
				s.hold = String(hname)
				var hpal: Array = hv[1]
				s.hc = hpal[r.randi() % hpal.size()]
				s.hside = 1.0 if r.randf() < 0.6 else -1.0
				s.hdx = r.randf_range(-12.0, 12.0)
				break
		out.append(s)
		x += w * step * r.randf_range(0.9, 1.15)
	return out

# --------------------------------------------------------------------------------------------
# Ambient actors. Each lives on an "amb_<key>" layer at its own parallax depth.
# --------------------------------------------------------------------------------------------
func _amb_layer(key: String, px: float, py: float, z: int, additive: bool = false) -> Layer:
	var l := _add_layer("amb_" + key, px, py, _paint_amb.bind(key), z)
	if additive:
		_add_blend(l)
	amb_layers[key] = l
	return l

func _amb_add(key: String, kind: String, d: Dictionary) -> Dictionary:
	d["k"] = kind
	d["L"] = key
	if not d.has("ph"):
		d["ph"] = life.randf() * TAU
	if not d.has("parts"):
		d["parts"] = []
	amb.append(d)
	return d

func _amb_birds(key: String, perches: Array, col: Color, sc: float = 1.0) -> void:
	for p in perches:
		var v: Vector2 = p
		_amb_add(key, "bird", {"hx": v.x, "hy": v.y, "x": v.x, "y": v.y, "st": 0, "vx": 0.0, "vy": 0.0,
			"tm": life.randf_range(1.0, 4.0), "face": 1.0 if life.randf() < 0.5 else -1.0, "c": col, "sc": sc * life.randf_range(0.85, 1.15), "peck": 0.0})

## Shared fight reactions for the environment.
func _amb_react(p: float) -> void:
	gust = maxf(gust, p)
	for a in amb:
		match String(a["k"]):
			"bird":
				if int(a["st"]) == 0 and life.randf() < p * 1.3 - 0.15:
					a["st"] = 1
					var dirx := 1.0 if life.randf() < 0.5 else -1.0
					a["vx"] = dirx * life.randf_range(160.0, 320.0)
					a["vy"] = -life.randf_range(150.0, 260.0)
					a["face"] = dirx
					a["tm"] = life.randf_range(2.5, 5.5) + life.randf() * 0.2
			"steam":
				for i in range(int(p * 5.0)):
					_steam_puff(a, 1.6)
			"confetti":
				if p >= 0.5:
					_confetti_burst(a, int(18.0 + p * 40.0))
			"spark":
				if p >= 0.35:
					var srcs: Array = a["src"]
					_spark_burst(a, srcs[life.randi() % srcs.size()], int(6 + p * 16.0))
			"firework":
				if p >= 0.6 or (p >= 0.5 and life.randf() < 0.4):
					_firework_launch(a)
			"fountain", "speaker", "bulbs", "flicker", "kite", "lantern":
				a["kick"] = maxf(float(a.get("kick", 0.0)), p)
			"ripple":
				for i in range(int(2 + p * 6.0)):
					_ripple_spawn(a)

func _steam_puff(a: Dictionary, speed: float = 1.0) -> void:
	var parts: Array = a["parts"]
	if parts.size() > 40:
		return
	parts.append([float(a["x"]) + life.randf_range(-12, 12), float(a["y"]), 0.0, life.randf_range(1.8, 3.2), life.randf_range(14, 24) * float(a.get("sz", 1.0)), life.randf_range(-8, 8) * speed, -life.randf_range(36, 70) * speed])

func _confetti_burst(a: Dictionary, count: int) -> void:
	var parts: Array = a["parts"]
	var cols: Array = a["cols"]
	for i in range(count):
		if parts.size() > 160:
			return
		parts.append([life.randf_range(float(a["x0"]), float(a["x1"])), float(a["y0"]) - life.randf_range(0, 260),
			life.randf_range(-40, 40), life.randf_range(90, 190), life.randf() * TAU, life.randf_range(3, 7), cols[life.randi() % cols.size()]])

func _spark_burst(a: Dictionary, at: Vector2, count: int) -> void:
	var parts: Array = a["parts"]
	for i in range(count):
		if parts.size() > 90:
			return
		parts.append([at.x, at.y, life.randf_range(-220, 220), life.randf_range(-260, 40), 0.0, life.randf_range(0.4, 0.9)])

func _firework_launch(a: Dictionary) -> void:
	var parts: Array = a["parts"]
	if parts.size() > 6:
		return
	var cols: Array = a["cols"]
	parts.append({"x": life.randf_range(float(a["x0"]), float(a["x1"])), "y": float(a["y0"]), "vy": -life.randf_range(520, 700),
		"top": float(a["top"]) + life.randf_range(-120, 80), "age": -1.0, "c": cols[life.randi() % cols.size()], "n": life.randi_range(14, 22)})

func _ripple_spawn(a: Dictionary) -> void:
	var parts: Array = a["parts"]
	if parts.size() > 30:
		return
	parts.append([life.randf_range(float(a["x0"]), float(a["x1"])), life.randf_range(float(a["y0"]), float(a["y1"])), 0.0, life.randf_range(0.7, 1.2)])

func _tick_amb(dt: float) -> void:
	for a in amb:
		match String(a["k"]):
			"bird":
				var st: int = a["st"]
				if st == 0:
					a["tm"] = float(a["tm"]) - dt
					a["peck"] = maxf(0.0, float(a["peck"]) - dt)
					if float(a["tm"]) <= 0.0:
						a["tm"] = life.randf_range(1.2, 5.0)
						var r := life.randf()
						if r < 0.45:
							a["peck"] = 0.5
						elif r < 0.8:
							a["face"] = -float(a["face"])
						else:
							a["x"] = clampf(float(a["x"]) + life.randf_range(-24, 24), float(a["hx"]) - 40.0, float(a["hx"]) + 40.0)
				elif st == 1:
					a["x"] = float(a["x"]) + float(a["vx"]) * dt
					a["y"] = float(a["y"]) + float(a["vy"]) * dt
					a["vy"] = float(a["vy"]) - 30.0 * dt
					a["tm"] = float(a["tm"]) - dt
					if float(a["tm"]) <= 0.0:
						a["st"] = 2
				else:
					var to := Vector2(float(a["hx"]), float(a["hy"])) - Vector2(float(a["x"]), float(a["y"]))
					if to.length() < 8.0:
						a["st"] = 0
						a["x"] = a["hx"]
						a["y"] = a["hy"]
						a["tm"] = life.randf_range(1.0, 3.0)
					else:
						var v := to.normalized() * minf(240.0, to.length() * 2.0 + 30.0)
						a["x"] = float(a["x"]) + v.x * dt
						a["y"] = float(a["y"]) + v.y * dt
						a["face"] = signf(v.x) if absf(v.x) > 1.0 else float(a["face"])
			"steam":
				a["acc"] = float(a.get("acc", 0.0)) + dt * float(a.get("rate", 1.5))
				while float(a["acc"]) >= 1.0:
					a["acc"] = float(a["acc"]) - 1.0
					_steam_puff(a)
				var parts: Array = a["parts"]
				for i in range(parts.size() - 1, -1, -1):
					var p: Array = parts[i]
					p[2] = float(p[2]) + dt
					p[0] = float(p[0]) + (float(p[5]) + gust * 50.0 + float(a.get("wind", 6.0))) * dt
					p[1] = float(p[1]) + float(p[6]) * dt
					if float(p[2]) > float(p[3]):
						parts.remove_at(i)
			"confetti":
				var cp: Array = a["parts"]
				for i in range(cp.size() - 1, -1, -1):
					var p: Array = cp[i]
					p[0] = float(p[0]) + (float(p[2]) + sin(t * 3.0 + float(p[4])) * 40.0) * dt
					p[1] = float(p[1]) + float(p[3]) * dt
					p[4] = float(p[4]) + dt * 4.0
					if float(p[1]) > float(a["y1"]):
						cp.remove_at(i)
				if float(a.get("idle", 0.0)) > 0.0 and life.randf() < dt * float(a["idle"]):
					_confetti_burst(a, 1)
			"spark":
				var sp: Array = a["parts"]
				for i in range(sp.size() - 1, -1, -1):
					var p: Array = sp[i]
					p[4] = float(p[4]) + dt
					p[3] = float(p[3]) + 700.0 * dt
					p[0] = float(p[0]) + float(p[2]) * dt
					p[1] = float(p[1]) + float(p[3]) * dt
					if float(p[4]) > float(p[5]):
						sp.remove_at(i)
				a["acc"] = float(a.get("acc", 0.0)) - dt
				if float(a["acc"]) <= 0.0:
					a["acc"] = life.randf_range(0.8, 3.5)
					var srcs: Array = a["src"]
					_spark_burst(a, srcs[life.randi() % srcs.size()], life.randi_range(3, 8))
			"firework":
				var fp: Array = a["parts"]
				for i in range(fp.size() - 1, -1, -1):
					var f: Dictionary = fp[i]
					if float(f["age"]) < 0.0:
						f["y"] = float(f["y"]) + float(f["vy"]) * dt
						if float(f["y"]) <= float(f["top"]):
							f["age"] = 0.0
					else:
						f["age"] = float(f["age"]) + dt
						if float(f["age"]) > 1.6:
							fp.remove_at(i)
				if float(a.get("idle", 0.0)) > 0.0 and life.randf() < dt * float(a["idle"]):
					_firework_launch(a)
			"ripple":
				var rp: Array = a["parts"]
				for i in range(rp.size() - 1, -1, -1):
					var p: Array = rp[i]
					p[2] = float(p[2]) + dt
					if float(p[2]) > float(p[3]):
						rp.remove_at(i)
				if life.randf() < dt * float(a.get("rate", 3.0)):
					_ripple_spawn(a)
			"drift":
				var dp: Array = a["parts"]
				var rect: Rect2 = a["rect"]
				for p in dp:
					p[0] = float(p[0]) + (float(p[2]) + gust * float(a.get("gust", 60.0)) * signf(float(p[2]) + 0.01)) * dt
					p[1] = float(p[1]) + (float(p[3]) + sin(t * 1.3 + float(p[4])) * 8.0) * dt
					p[4] = float(p[4]) + dt * 1.2
					if float(p[1]) > rect.end.y:
						p[1] = rect.position.y
					elif float(p[1]) < rect.position.y:
						p[1] = rect.end.y
					if float(p[0]) > rect.end.x:
						p[0] = rect.position.x
					elif float(p[0]) < rect.position.x:
						p[0] = rect.end.x
			"traffic":
				var cars: Array = a["parts"]
				for c in cars:
					c[0] = float(c[0]) + float(c[1]) * dt
					if float(c[0]) > 3600.0:
						c[0] = -3600.0
					elif float(c[0]) < -3600.0:
						c[0] = 3600.0
			"plane":
				a["x"] = float(a["x"]) + float(a["v"]) * dt
				if float(a["x"]) > 3800.0:
					a["x"] = -3800.0
			_:
				pass
		if a.has("kick"):
			a["kick"] = maxf(0.0, float(a["kick"]) - dt * 1.2)

func _paint_amb(n: Node2D, key: String) -> void:
	for a in amb:
		if String(a["L"]) != key:
			continue
		var ph: float = a["ph"]
		match String(a["k"]):
			"bird":
				var c: Color = a["c"]
				var sc: float = a["sc"]
				var p := Vector2(float(a["x"]), float(a["y"]))
				if int(a["st"]) == 0:
					var face: float = a["face"]
					var peck := sin(float(a["peck"]) * 12.0) * 3.0 * sc if float(a["peck"]) > 0.0 else 0.0
					_ellipse(n, p + Vector2(0, -7.0 * sc), Vector2(11.0, 6.5) * sc, c)
					n.draw_circle(p + Vector2(face * 9.0 * sc, -14.0 * sc + peck), 4.5 * sc, c)
					n.draw_line(p + Vector2(-face * 9.0 * sc, -8.0 * sc), p + Vector2(-face * 17.0 * sc, -4.0 * sc), c, 3.0 * sc)
					n.draw_line(p + Vector2(face * 13.0 * sc, -14.0 * sc + peck), p + Vector2(face * 17.0 * sc, -13.0 * sc + peck), c.lightened(0.3), 2.0)
				else:
					var flap := sin(t * 18.0 + ph) * 9.0 * sc
					n.draw_polyline(PackedVector2Array([p + Vector2(-16, -flap) * Vector2(sc, 1.0), p + Vector2(-6.0 * sc, -3.0),
						p, p + Vector2(6.0 * sc, -3.0), p + Vector2(16, -flap) * Vector2(sc, 1.0)]), c, 3.0 * sc)
			"steam":
				var sc2: Color = a["c"]
				for p in a["parts"]:
					var f := float(p[2]) / float(p[3])
					var rr := float(p[4]) * (1.0 + f * 2.2)
					n.draw_circle(Vector2(float(p[0]), float(p[1])), rr, Color(sc2.r, sc2.g, sc2.b, sc2.a * sin(f * PI)))
			"confetti":
				for p in a["parts"]:
					var c2: Color = p[6]
					var ang := float(p[4])
					var sz := float(p[5])
					var d := Vector2(cos(ang), sin(ang)) * sz
					n.draw_line(Vector2(float(p[0]), float(p[1])) - d, Vector2(float(p[0]), float(p[1])) + d, c2, maxf(1.5, absf(sin(ang * 1.7)) * sz))
			"spark":
				var spc: Color = a.get("c", Color(2.6, 1.8, 0.6))
				for p in a["parts"]:
					var f2 := 1.0 - float(p[4]) / float(p[5])
					var at := Vector2(float(p[0]), float(p[1]))
					n.draw_line(at, at - Vector2(float(p[2]), float(p[3])) * 0.025, Color(spc.r, spc.g, spc.b, f2), 2.0)
			"firework":
				for f in a["parts"]:
					var fc: Color = f["c"]
					var at2 := Vector2(float(f["x"]), float(f["y"]))
					if float(f["age"]) < 0.0:
						n.draw_line(at2, at2 + Vector2(0, 26), Color(2.0, 1.6, 0.8, 0.8), 3.0)
					else:
						var age := float(f["age"])
						var cnt: int = f["n"]
						var rad := 180.0 * (1.0 - pow(1.0 - minf(age / 1.1, 1.0), 3.0))
						var fade := clampf(1.6 - age, 0.0, 1.0)
						for i in range(cnt):
							var ang2 := TAU * float(i) / float(cnt)
							var tip := at2 + Vector2(cos(ang2), sin(ang2)) * rad + Vector2(0, age * age * 40.0)
							n.draw_line(tip, tip.lerp(at2, 0.12), Color(fc.r, fc.g, fc.b, fade), 3.0)
							n.draw_circle(tip, 3.0, Color(fc.r * 1.2, fc.g * 1.2, fc.b * 1.2, fade))
						if age < 0.25:
							_soft_glow(n, at2, Vector2(160, 160), Color(fc.r, fc.g, fc.b, 0.5 * (1.0 - age * 4.0)), 5)
			"ripple":
				var rc: Color = a["c"]
				for p in a["parts"]:
					var f3 := float(p[2]) / float(p[3])
					_ellipse_line(n, Vector2(float(p[0]), float(p[1])), Vector2(8.0 + f3 * 46.0, 2.5 + f3 * 11.0), Color(rc.r, rc.g, rc.b, rc.a * (1.0 - f3)), 2.0)
			"drift":
				var dc: Color = a["c"]
				var shape := String(a.get("shape", "dot"))
				for p in a["parts"]:
					var at3 := Vector2(float(p[0]), float(p[1]))
					var sz2 := float(p[5])
					if shape == "leaf":
						var dir := Vector2(cos(float(p[4])), sin(float(p[4])) * 0.4)
						n.draw_colored_polygon(PackedVector2Array([at3 - dir * sz2 * 0.4, at3 + dir * sz2, at3 + Vector2(-dir.y, dir.x) * sz2 * 0.45]), dc)
					elif shape == "moth":
						var fl := absf(sin(t * 24.0 + float(p[4]) * 3.0))
						n.draw_line(at3 - Vector2(sz2 * fl, sz2 * 0.4), at3 + Vector2(sz2 * fl, sz2 * 0.4), dc, 2.0)
					else:
						var tw := 0.6 + 0.4 * sin(t * 2.0 + float(p[4]) * 3.0)
						n.draw_circle(at3, sz2, Color(dc.r, dc.g, dc.b, dc.a * tw))
			"traffic":
				var y: float = a["y"]
				var tsc: float = a.get("sc", 1.0)
				for c3 in a["parts"]:
					var cx := float(c3[0])
					var v := float(c3[1])
					var body: Color = c3[2]
					var ww := 150.0 * tsc
					n.draw_rect(Rect2(cx - ww * 0.5, y - 34.0 * tsc, ww, 26.0 * tsc), body)
					n.draw_rect(Rect2(cx - ww * 0.3, y - 52.0 * tsc, ww * 0.55, 20.0 * tsc), body)
					var front := cx + signf(v) * ww * 0.5
					var back := cx - signf(v) * ww * 0.5
					_soft_glow(n, Vector2(front, y - 22.0 * tsc), Vector2(70, 18) * tsc, Color(1.8, 1.7, 1.3, 0.45), 4)
					n.draw_circle(Vector2(front, y - 22.0 * tsc), 5.0 * tsc, Color(2.2, 2.1, 1.7))
					n.draw_circle(Vector2(back, y - 22.0 * tsc), 4.0 * tsc, Color(2.2, 0.2, 0.2))
			"plane":
				var pp := Vector2(float(a["x"]), float(a["y"]))
				var on := fposmod(t + ph, 1.4) < 0.12
				n.draw_circle(pp, 2.5, Color(1.4, 1.4, 1.5, 0.8))
				if on:
					_soft_glow(n, pp + Vector2(-14, 0), Vector2(14, 14), Color(2.4, 0.3, 0.3, 0.8), 4)
					_soft_glow(n, pp + Vector2(14, 0), Vector2(14, 14), Color(0.3, 2.2, 0.6, 0.8), 4)
			"blink":
				var bc: Color = a["c"]
				var period: float = a.get("period", 1.6)
				if fposmod(t + ph, period) < period * float(a.get("duty", 0.35)):
					_soft_glow(n, Vector2(float(a["x"]), float(a["y"])), Vector2(float(a["r"]), float(a["r"])), bc, 5)
					n.draw_circle(Vector2(float(a["x"]), float(a["y"])), 4.0, Color(bc.r, bc.g, bc.b, 1.0))
			"flicker":
				var fc2: Color = a["c"]
				var kick: float = a.get("kick", 0.0)
				var cyc := fposmod(t * 0.37 + ph, 1.0)
				var on2 := not (cyc > 0.82 and sin(t * 47.0 + ph) > -0.2)
				if kick > 0.2 and sin(t * 61.0 + ph) > 0.1:
					on2 = not on2
				if on2:
					var fa: Vector2 = a["a"]
					var fb: Vector2 = a["b"]
					n.draw_line(fa, fb, Color(fc2.r, fc2.g, fc2.b, fc2.a * 0.35), float(a.get("w", 6.0)) * 3.0)
					n.draw_line(fa, fb, fc2, float(a.get("w", 6.0)))
			"lantern":
				var anchor := Vector2(float(a["x"]), float(a["y"]))
				var len: float = a["len"]
				var sw := sin(t * 1.1 + ph) * 0.06 + (gust + float(a.get("kick", 0.0)) * 0.5) * 0.3 * sin(t * 5.5 + ph)
				var bob := anchor + Vector2(sin(sw), cos(sw)) * len
				var lc: Color = a["c"]
				n.draw_line(anchor, bob, Color(0.06, 0.05, 0.05, 0.9), 2.0)
				var lr: float = a.get("r", 26.0)
				_soft_glow(n, bob + Vector2(0, lr * 0.4), Vector2(lr * 3.2, lr * 3.0), Color(lc.r, lc.g, lc.b, 0.22), 5)
				_ellipse(n, bob + Vector2(0, lr * 0.4), Vector2(lr, lr * 1.2), lc)
				n.draw_rect(Rect2(bob.x - lr * 0.45, bob.y - lr * 0.85, lr * 0.9, lr * 0.25), Color(0.1, 0.06, 0.03))
				n.draw_rect(Rect2(bob.x - lr * 0.45, bob.y + lr * 1.5, lr * 0.9, lr * 0.22), Color(0.1, 0.06, 0.03))
				for k in range(3):
					var yy := bob.y - lr * 0.4 + float(k) * lr * 0.4
					n.draw_line(Vector2(bob.x - lr * 0.9, yy + lr * 0.4), Vector2(bob.x + lr * 0.9, yy + lr * 0.4), Color(lc.r * 0.6, lc.g * 0.5, lc.b * 0.4, 0.5), 1.5)
			"bulbs":
				var A: Vector2 = a["a"]
				var B: Vector2 = a["b"]
				var droop: float = a["droop"]
				var cnt2: int = a["n"]
				var cols: Array = a["cols"]
				var pts := _sag(n, A, B, droop + gust * 10.0 * sin(t * 6.0 + ph), Color(0.05, 0.05, 0.06, 0.9), 2.0)
				var kick2: float = a.get("kick", 0.0)
				for i in range(cnt2):
					var u := (float(i) + 0.5) / float(cnt2)
					var bp: Vector2 = A.lerp(B, u) + Vector2(0, sin(u * PI) * (droop + gust * 10.0 * sin(t * 6.0 + ph)))
					var c4: Color = cols[i % cols.size()]
					var chase := maxf(0.0, 1.0 - absf(u - (1.0 - kick2)) * 6.0) * kick2
					var tw2 := 0.55 + 0.3 * sin(t * 2.4 + float(i) * 1.9 + ph) + chase
					n.draw_circle(bp + Vector2(0, 7), 5.0, Color(c4.r * tw2, c4.g * tw2, c4.b * tw2, 1.0))
					_soft_glow(n, bp + Vector2(0, 7), Vector2(18, 18), Color(c4.r, c4.g, c4.b, 0.25 * tw2), 3)
			"boat":
				var bx: float = a["x"]
				var by: float = a["y"]
				var bw: float = a["w"]
				var bob2 := sin(t * 1.1 + ph) * (3.0 + gust * 8.0)
				var roll := sin(t * 0.8 + ph * 1.3) * (0.03 + gust * 0.05)
				var hull: Color = a["c"]
				var o := Vector2(bx, by + bob2)
				var tr := Transform2D(roll, o)
				var hullp := PackedVector2Array([tr * Vector2(-bw * 0.5, -bw * 0.12), tr * Vector2(bw * 0.5, -bw * 0.14), tr * Vector2(bw * 0.38, 0.0), tr * Vector2(-bw * 0.42, 0.0)])
				n.draw_colored_polygon(hullp, hull)
				n.draw_line(tr * Vector2(-bw * 0.5, -bw * 0.12), tr * Vector2(bw * 0.5, -bw * 0.14), hull.lightened(0.35), 2.0)
				if bool(a.get("mast", true)):
					var mt := tr * Vector2(-bw * 0.05, -bw * 1.05)
					n.draw_line(tr * Vector2(-bw * 0.05, -bw * 0.13), mt, Color(0.12, 0.1, 0.12), 3.0)
					n.draw_colored_polygon(PackedVector2Array([mt + Vector2(4, 8), tr * Vector2(bw * 0.32, -bw * 0.18), tr * Vector2(-bw * 0.02, -bw * 0.18)]), Color(0.86, 0.8, 0.76, 0.7))
					var on3 := fposmod(t * 0.8 + ph, 2.0) < 1.4
					if on3:
						_soft_glow(n, mt, Vector2(18, 18), Color(2.2, 1.6, 0.8, 0.6), 4)
				else:
					n.draw_rect(Rect2(o.x - bw * 0.15, o.y - bw * 0.32, bw * 0.28, bw * 0.2), hull.darkened(0.2))
					n.draw_rect(Rect2(o.x - bw * 0.1, o.y - bw * 0.28, bw * 0.08, bw * 0.08), Color(1.6, 1.3, 0.7, 0.8))
			"fan":
				var fcen := Vector2(float(a["x"]), float(a["y"]))
				var fr: float = a["r"]
				var spin := t * float(a.get("sp", 2.0)) + ph
				n.draw_line(fcen + Vector2(0, -80), fcen, Color(0.06, 0.04, 0.03), 4.0)
				for k in range(4):
					var ang3 := spin + float(k) * PI * 0.5
					var tip2 := fcen + Vector2(cos(ang3) * fr, sin(ang3) * fr * 0.16)
					n.draw_line(fcen, tip2, Color(0.12, 0.08, 0.05, 0.95), 9.0)
				n.draw_circle(fcen, 10.0, Color(0.3, 0.22, 0.1))
			"hook":
				var top := Vector2(float(a["x"]), float(a["y"]))
				var hl: float = a["len"]
				var hsw := sin(t * 0.7 + ph) * 0.05 + gust * 0.22 * sin(t * 3.2 + ph)
				var end := top + Vector2(sin(hsw), cos(hsw)) * hl
				n.draw_line(top + Vector2(-4, 0), end + Vector2(-4, 0), Color(0.12, 0.12, 0.14), 2.0)
				n.draw_line(top + Vector2(4, 0), end + Vector2(4, 0), Color(0.12, 0.12, 0.14), 2.0)
				n.draw_rect(Rect2(end.x - 18, end.y - 6, 36, 26), Color(0.9, 0.62, 0.1))
				n.draw_arc(end + Vector2(0, 36), 12.0, -0.3, PI + 0.6, 10, Color(0.15, 0.15, 0.16), 6.0)
				if bool(a.get("beam", false)):
					var bend := end + Vector2(0, 52)
					n.draw_line(bend, bend + Vector2(-80, 40).rotated(hsw * 2.0), Color(0.15, 0.15, 0.16), 2.0)
					n.draw_line(bend, bend + Vector2(80, 40).rotated(hsw * 2.0), Color(0.15, 0.15, 0.16), 2.0)
					var bc2 := bend + Vector2(0, 40).rotated(hsw * 2.0)
					n.draw_rect(Rect2(bc2.x - 170, bc2.y, 340, 22), Color(0.62, 0.22, 0.12))
					n.draw_rect(Rect2(bc2.x - 170, bc2.y, 340, 5), Color(0.86, 0.4, 0.22))
			"fountain":
				var fb2 := Vector2(float(a["x"]), float(a["y"]))
				var fh: float = float(a["h"]) * (1.0 + float(a.get("kick", 0.0)) * 0.9)
				var wc: Color = a["c"]
				for k in range(5):
					var off := (float(k) - 2.0) * 34.0
					var hk := fh * (1.0 - absf(float(k) - 2.0) * 0.22) * (0.92 + 0.08 * sin(t * 5.0 + float(k) * 1.3 + ph))
					var arc := PackedVector2Array()
					for j in range(9):
						var u2 := float(j) / 8.0
						arc.append(fb2 + Vector2(off * (1.0 + u2 * 1.4), -hk * 4.0 * u2 * (1.0 - u2 * 0.75)))
					n.draw_polyline(arc, wc, 4.0)
				for k in range(10):
					var dy := fposmod(t * 160.0 + float(k) * 37.0, 90.0)
					n.draw_circle(fb2 + Vector2((float(k) - 4.5) * 22.0, -dy * 0.3), 2.5, Color(wc.r, wc.g, wc.b, wc.a * (1.0 - dy / 90.0)))
			"speaker":
				var sp2 := Vector2(float(a["x"]), float(a["y"]))
				var pump := music_low * 0.6 + music_beat * 0.5 + float(a.get("kick", 0.0)) * 0.6
				n.draw_arc(sp2, 54.0 + pump * 6.0, 0.0, TAU, 40, Color(0.5, 0.45, 0.6, 0.25 + pump * 0.3), 3.0)
				n.draw_circle(sp2, 26.0 + pump * 5.0, Color(0.08, 0.08, 0.1))
				n.draw_circle(sp2, 10.0 + pump * 2.0, Color(0.16, 0.16, 0.2))
			"water":
				var y0: float = a["y0"]
				var y1: float = a["y1"]
				var wcol: Color = a["c"]
				for k in range(int(a.get("n", 40))):
					var fk := float(k)
					var yy2 := lerpf(y0, y1, fposmod(fk * 0.618, 1.0))
					var xx := fposmod(fk * 431.0 + t * (14.0 + fposmod(fk * 7.0, 11.0)) + sin(t * 0.6 + fk) * 30.0, 6400.0) - 3200.0
					var wl := 30.0 + fposmod(fk * 13.0, 50.0) * (1.0 + (yy2 - y0) / maxf(1.0, y1 - y0))
					var tw3 := 0.5 + 0.5 * sin(t * 1.7 + fk * 2.3)
					n.draw_line(Vector2(xx - wl, yy2 + gust * 3.0 * sin(t * 6.0 + fk)), Vector2(xx + wl, yy2), Color(wcol.r, wcol.g, wcol.b, wcol.a * tw3), 2.0)
			"escal":
				var e0: Vector2 = a["a"]
				var e1: Vector2 = a["b"]
				var dirv := (e1 - e0)
				var steps := 14
				for k in range(steps):
					var u3 := fposmod(float(k) / float(steps) + t * float(a.get("sp", 0.06)), 1.0)
					var sp3 := e0 + dirv * u3
					n.draw_line(sp3 + Vector2(-34, 0), sp3 + Vector2(34, 0), Color(0.75, 0.78, 0.82, 0.55), 3.0)
			"kite":
				var anchor2 := Vector2(float(a["x"]), float(a["y"]))
				var kk := gust + float(a.get("kick", 0.0))
				var kp := anchor2 + Vector2(sin(t * 0.5 + ph) * 60.0 + kk * 40.0 * sin(t * 4.0), cos(t * 0.7 + ph) * 30.0 - kk * 30.0)
				var kc: Color = a["c"]
				n.draw_colored_polygon(PackedVector2Array([kp + Vector2(0, -34), kp + Vector2(24, 0), kp + Vector2(0, 46), kp + Vector2(-24, 0)]), kc)
				n.draw_line(kp + Vector2(0, -34), kp + Vector2(0, 46), Color(0.1, 0.1, 0.1, 0.4), 1.5)
				var tail := PackedVector2Array()
				for j in range(8):
					tail.append(kp + Vector2(sin(t * 3.0 + float(j) * 0.8) * 10.0 - float(j) * 6.0, 46.0 + float(j) * 14.0))
				n.draw_polyline(tail, kc.lightened(0.2), 2.0)
				n.draw_line(kp + Vector2(0, 10), kp + Vector2(400, 900), Color(0.9, 0.9, 0.9, 0.25), 1.0)

func _seed_drift(key: String, rect: Rect2, count: int, col: Color, shape: String, vx: Vector2, vy: Vector2, sz: Vector2, seed_n: int, gust_amt: float = 60.0) -> void:
	var r := RandomNumberGenerator.new()
	r.seed = seed_n
	var parts: Array = []
	for i in range(count):
		parts.append([r.randf_range(rect.position.x, rect.end.x), r.randf_range(rect.position.y, rect.end.y),
			r.randf_range(vx.x, vx.y), r.randf_range(vy.x, vy.y), r.randf() * TAU, r.randf_range(sz.x, sz.y)])
	_amb_add(key, "drift", {"rect": rect, "c": col, "shape": shape, "parts": parts, "gust": gust_amt})

func _seed_traffic(key: String, y: float, count: int, sc: float, seed_n: int) -> void:
	var r := RandomNumberGenerator.new()
	r.seed = seed_n
	var cars: Array = []
	for i in range(count):
		var dirv := 1.0 if i % 2 == 0 else -1.0
		cars.append([r.randf_range(-3600, 3600), dirv * r.randf_range(160, 320), Color(0.02, 0.02, 0.03, 0.95)])
	_amb_add(key, "traffic", {"y": y, "sc": sc, "parts": cars})

## Environment life for the classic ten sets (the new eight wire theirs in their _build_*).
func _life_extras() -> void:
	match stage_id:
		"civic_plaza":
			_amb_layer("planter_birds", 0.6, 0.16, -81)
			_amb_birds("planter_birds", [Vector2(-560, -282), Vector2(-450, -282), Vector2(-130, -282), Vector2(360, -282), Vector2(520, -282)], Color(0.4, 0.4, 0.44))
			_amb_layer("civic_sky", 0.04, 0.02, -99)
			_amb_add("civic_sky", "plane", {"x": -2600.0, "y": -940.0, "v": 55.0})
		"campus_court":
			_amb_layer("campus_motes", 0.5, 0.14, -84, true)
			_seed_drift("campus_motes", Rect2(-2600, -900, 5200, 760), 26, Color(1.6, 1.3, 0.8, 0.22), "dot", Vector2(-6, 6), Vector2(-5, 4), Vector2(1.6, 3.2), 3101)
		"waffle_night":
			_amb_layer("waffle_road", 0.3, 0.08, -94)
			_seed_traffic("waffle_road", -112.0, 4, 0.55, 3201)
			_amb_layer("waffle_puddles", 1.0, 1.0, -49)
			_amb_add("waffle_puddles", "ripple", {"x0": -2400.0, "x1": 2400.0, "y0": 30.0, "y1": 280.0, "c": Color(0.8, 0.85, 1.0, 0.3), "rate": 4.0})
		"warehouse":
			_amb_layer("warehouse_speakers", 0.38, 0.12, -89)
			for sx in [-1500.0, 1500.0]:
				for k in range(3):
					_amb_add("warehouse_speakers", "speaker", {"x": sx, "y": -210.0 - float(k) * 150.0})
			_amb_layer("warehouse_dust", 0.55, 0.15, -64, true)
			_seed_drift("warehouse_dust", Rect2(-2400, -1200, 4800, 1000), 34, Color(1.6, 1.2, 1.6, 0.2), "dot", Vector2(-10, 10), Vector2(-6, 6), Vector2(1.4, 2.8), 3301, 140.0)
		"rooftop_antenna":
			_amb_layer("roof_sky", 0.1, 0.04, -95)
			_amb_add("roof_sky", "plane", {"x": -1800.0, "y": -820.0, "v": 70.0})
			_amb_layer("roof_parapet_life", 0.85, 0.3, -59)
			_amb_birds("roof_parapet_life", [Vector2(-920, -266), Vector2(-780, -266), Vector2(-330, -266), Vector2(430, -266), Vector2(980, -266), Vector2(1170, -266)], Color(0.34, 0.31, 0.42))
			_amb_layer("roof_blinks", 0.3, 0.09, -92, true)
			for b in [[-620.0, -780.0, 1.6], [880.0, -840.0, 2.1], [1720.0, -720.0, 1.3], [-1500.0, -700.0, 1.9]]:
				_amb_add("roof_blinks", "blink", {"x": b[0], "y": b[1], "period": b[2], "duty": 0.3, "r": 26.0, "c": Color(2.4, 0.25, 0.2, 0.7)})
			_amb_add("roof_parapet_life", "steam", {"x": -1360.0, "y": -420.0, "c": Color(0.62, 0.6, 0.8, 0.1), "rate": 1.4, "sz": 1.1})
		"subway_platform":
			_amb_layer("sub_tube", 0.62, 0.15, -62, true)
			_amb_add("sub_tube", "flicker", {"a": Vector2(-1260, -894), "b": Vector2(-980, -894), "c": Color(1.6, 1.8, 1.5, 0.7), "w": 6.0})
			_seed_drift("sub_tube", Rect2(-2400, -900, 4800, 760), 22, Color(1.2, 1.3, 1.1, 0.14), "dot", Vector2(-4, 12), Vector2(-3, 3), Vector2(1.2, 2.4), 3401, 120.0)
		"beach_boardwalk":
			_amb_layer("beach_rail_gulls", 0.62, 0.16, -79)
			_amb_birds("beach_rail_gulls", [Vector2(-1300, -342), Vector2(-640, -342), Vector2(560, -342), Vector2(1480, -342)], Color(0.92, 0.92, 0.94), 1.15)
			_amb_layer("beach_kite", 0.1, 0.03, -96)
			_amb_add("beach_kite", "kite", {"x": -1100.0, "y": -880.0, "c": Color(1.0, 0.3, 0.4)})
		"neon_alley":
			_amb_layer("alley_steam", 0.62, 0.16, -77)
			_amb_add("alley_steam", "steam", {"x": 520.0, "y": -132.0, "c": Color(0.8, 0.6, 0.85, 0.14), "rate": 2.2, "sz": 1.3})
			_amb_layer("alley_puddles", 1.0, 1.0, -49)
			_amb_add("alley_puddles", "ripple", {"x0": -2400.0, "x1": 2400.0, "y0": 20.0, "y1": 260.0, "c": Color(1.2, 0.5, 0.8, 0.28), "rate": 6.0})
		"broadcast_studio":
			_amb_layer("studio_confetti", 0.74, 0.2, -69)
			_amb_add("studio_confetti", "confetti", {"x0": -1800.0, "x1": 1800.0, "y0": -1000.0, "y1": 0.0,
				"cols": [Color(2.0, 0.4, 1.2), Color(0.4, 1.6, 2.2), Color(1.8, 1.6, 0.3), Color(1.6, 1.6, 1.6)]})
		"park_court":
			_amb_layer("park_fence_birds", 0.56, 0.15, -85)
			_amb_birds("park_fence_birds", [Vector2(-1900, -760), Vector2(-1120, -760), Vector2(620, -760), Vector2(1500, -760), Vector2(2100, -760)], Color(0.34, 0.34, 0.4))
			_amb_layer("park_leaves", 0.4, 0.1, -87)
			_seed_drift("park_leaves", Rect2(-2600, -900, 5200, 760), 9, Color(0.32, 0.5, 0.2, 0.5), "leaf", Vector2(-14, -4), Vector2(10, 22), Vector2(5, 8), 3501, 90.0)

# ============================================================================================
# Stage pack 3: Route 9 Terminal, Kwik-Stop Lot, Eastside Gym, Pier 9 Marina, Blue Note Room,
# Steelworks Site, Lantern Market, Galleria Court. Same conventions as pack 2 (rest band y
# -970..+300, card crop about x -750..750 / y -730..65, floor line y 0).
# ============================================================================================

# ---------------------------------------------------------------- Route 9 Terminal ---------
## Rainy bus terminal at night: steel canopy, amber departure board, a city bus idling in the
## bay, commuters under umbrellas, wet asphalt full of reflections.
func _build_bus_terminal() -> void:
	_add_layer("sky", 0.0, 0.0, _bus_sky, -100)
	_add_layer("city", 0.16, 0.05, _bus_city, -96)
	_amb_layer("bus_road", 0.24, 0.07, -94)
	_seed_traffic("bus_road", -150.0, 5, 0.5, 4101)
	_add_layer("canopy", 0.4, 0.12, _bus_canopy, -90)
	anim_layers.append(_add_layer("board", 0.4, 0.12, _bus_board, -89))
	_add_layer("bus", 0.55, 0.15, _bus_bus, -84)
	_add_layer("props", 0.64, 0.17, _bus_props, -80)
	var umb := [Color(0.1, 0.1, 0.12), Color(0.5, 0.1, 0.12), Color(0.12, 0.22, 0.4), Color(0.85, 0.78, 0.2), Color(0.2, 0.32, 0.26)]
	var coats := [Color(0.16, 0.18, 0.22), Color(0.3, 0.26, 0.2), Color(0.12, 0.12, 0.14), Color(0.36, 0.14, 0.12), Color(0.22, 0.3, 0.38)]
	_crowd_layer("crowd_far", 0.72, 0.18, -75, _seed_folk({"seed": 4111, "base_y": -150.0, "scale": 0.84, "shade": 0.55, "step": 0.95,
		"sparse": 0.15, "shirts": coats, "props": {"umb": [0.22, umb], "pack": 0.12, "beanie": [0.12, [Color(0.4, 0.1, 0.1), Color(0.1, 0.1, 0.12)]], "chestphone": 0.14}}))
	_crowd_layer("crowd_near", 0.82, 0.2, -65, _seed_folk({"seed": 4112, "base_y": -110.0, "scale": 1.0, "shade": 0.62, "step": 1.0,
		"sparse": 0.22, "shirts": coats, "props": {"umb": [0.24, umb], "pack": 0.14, "case": 0.1, "flatcap": 0.08}, "holds": {"phone": [0.06, [Color(1.5, 1.6, 2.0, 0.85)]]}}))
	_add_layer("floor", 1.0, 1.0, _bus_floor, -50)
	_add_layer("bounds", 1.0, 1.0, _paint_bounds, 8)
	_amb_layer("bus_puddles", 1.0, 1.0, -49)
	_amb_add("bus_puddles", "ripple", {"x0": -2400.0, "x1": 2400.0, "y0": 20.0, "y1": 300.0, "c": Color(0.85, 0.9, 1.1, 0.3), "rate": 7.0})
	_seed_rain(40)
	mood = _add_layer("rain", 0.72, 0.18, _paint_rain, -62)
	_lamps_bus()
	_mount_lights(0.4, 0.12)
	_add_fg("fg", 1.3, 1.0, _bus_fg, 50)

func _bus_sky(n: Node2D) -> void:
	_grad_rect(n, -3600, -2400, 3600, -600, Color(0.02, 0.03, 0.06), Color(0.08, 0.1, 0.16))
	_grad_rect(n, -3600, -600, 3600, 1200, Color(0.08, 0.1, 0.16), Color(0.16, 0.16, 0.22))

func _bus_city(n: Node2D) -> void:
	var r := RandomNumberGenerator.new()
	r.seed = 4120
	var x := -3200.0
	while x < 3200.0:
		var w := r.randf_range(180.0, 380.0)
		var top := r.randf_range(-1500.0, -760.0)
		n.draw_rect(Rect2(x, top, w, 1500.0), Color(0.05, 0.06, 0.09))
		var wy := top + 30.0
		while wy < -200.0:
			var wx := x + 16.0
			while wx < x + w - 30.0:
				if r.randf() < 0.22:
					var warm := r.randf() < 0.6
					n.draw_rect(Rect2(wx, wy, 18, 12), Color(1.3, 1.0, 0.55, 0.45) if warm else Color(0.6, 0.85, 1.2, 0.4))
				wx += 34.0
			wy += 40.0
		x += w + r.randf_range(10.0, 40.0)
	_grad_rect(n, -3400, -700, 3400, -140, Color(0.3, 0.36, 0.5, 0.0), Color(0.36, 0.42, 0.56, 0.5))

func _bus_canopy(n: Node2D) -> void:
	var font: Font = UiKit.display()
	var steel := Color(0.16, 0.18, 0.22)
	var hi := Color(0.5, 0.56, 0.66)
	# back wall: glass panels with posters
	_grad_rect(n, -2800, -880, 2800, -120, Color(0.12, 0.15, 0.2), Color(0.2, 0.22, 0.26))
	var gx := -2800.0
	var r := RandomNumberGenerator.new()
	r.seed = 4130
	while gx < 2800.0:
		n.draw_rect(Rect2(gx + 6, -860, 188, 700), Color(0.24, 0.32, 0.42, 0.45))
		n.draw_line(Vector2(gx + 40, -860), Vector2(gx + 150, -160), Color(1, 1, 1, 0.05), 18.0)
		if r.randf() < 0.35 and absf(gx + 100.0) > 500.0:
			var pc: Color = [Color(0.9, 0.3, 0.2), Color(0.2, 0.6, 0.9), Color(0.95, 0.8, 0.2), Color(0.3, 0.8, 0.5)][r.randi() % 4]
			n.draw_rect(Rect2(gx + 40, -600, 120, 180), Color(pc.r * 0.8, pc.g * 0.8, pc.b * 0.8))
			n.draw_rect(Rect2(gx + 52, -580, 96, 70), Color(1, 1, 1, 0.5))
			n.draw_rect(Rect2(gx + 52, -490, 70, 10), Color(0, 0, 0, 0.5))
		gx += 200.0
	# roof slab + columns
	_trap(n, -3000, 3000, -1010, -3000, 3000, -900, Color(0.08, 0.09, 0.11), Color(0.2, 0.22, 0.26))
	n.draw_rect(Rect2(-3000, -906, 6000, 10), hi)
	for cx in range(-2400, 2401, 800):
		var x := float(cx)
		n.draw_rect(Rect2(x - 20, -900, 40, 780), steel)
		n.draw_rect(Rect2(x - 20, -900, 8, 780), hi)
		n.draw_line(Vector2(x, -880), Vector2(x - 220, -990), steel, 10.0)
		n.draw_line(Vector2(x, -880), Vector2(x + 220, -990), steel, 10.0)
	# bay numbers
	for b in range(-2, 3):
		var bx := float(b) * 800.0 + 400.0
		n.draw_rect(Rect2(bx - 44, -860, 88, 70), Color(0.95, 0.75, 0.1))
		UiKit.text(n, font, Vector2(bx, -806), str(b + 9), 48, Color(0.05, 0.05, 0.06), 1, 0, Color(0, 0, 0, 0), false)
	# curb / kerb lip
	n.draw_rect(Rect2(-3000, -140, 6000, 20), Color(0.5, 0.5, 0.48))
	n.draw_rect(Rect2(-3000, -140, 6000, 6), Color(1.2, 1.0, 0.2, 0.8))

## Amber LED departure board. Rows tick over and BOARDING blinks.
func _bus_board(n: Node2D) -> void:
	var font: Font = UiKit.display()
	var bx := -420.0
	var by := -720.0
	n.draw_rect(Rect2(bx - 14, by - 14, 868, 300), Color(0.1, 0.1, 0.12))
	n.draw_rect(Rect2(bx, by, 840, 272), Color(0.02, 0.02, 0.025))
	var amber := Color(2.1, 1.3, 0.2)
	UiKit.text(n, font, Vector2(bx + 20, by + 44), "DEPARTURES", 34, amber, 0, 0, Color(0, 0, 0, 0), false)
	var routes := [["9", "DOWNTOWN EXP"], ["14", "HARBOR / PIER 9"], ["22", "EASTSIDE HIGH"], ["31", "NIGHT MARKET"], ["7", "GALLERIA"]]
	var off := int(t / 6.0) % routes.size()
	for i in range(3):
		var row: Array = routes[(off + i) % routes.size()]
		var y := by + 96.0 + float(i) * 58.0
		var mins := (int(t / 6.0) + i * 7) % 20 + 1
		UiKit.text(n, font, Vector2(bx + 20, y), String(row[0]), 30, amber, 0, 0, Color(0, 0, 0, 0), false)
		UiKit.text(n, font, Vector2(bx + 110, y), String(row[1]), 30, amber, 0, 0, Color(0, 0, 0, 0), false)
		if i == 0:
			if fposmod(t, 1.0) < 0.6:
				UiKit.text(n, font, Vector2(bx + 820, y), "BOARDING", 30, Color(0.4, 2.0, 0.6), 2, 0, Color(0, 0, 0, 0), false)
		else:
			UiKit.text(n, font, Vector2(bx + 820, y), "%d MIN" % mins, 30, amber, 2, 0, Color(0, 0, 0, 0), false)
	_soft_glow(n, Vector2(bx + 420, by + 136), Vector2(520, 200), Color(1.6, 1.0, 0.2, 0.12), 5)

func _bus_bus(n: Node2D) -> void:
	var font: Font = UiKit.display()
	for e in [[-1350.0, 1.0, Color(0.85, 0.86, 0.84)], [1500.0, -1.0, Color(0.2, 0.42, 0.62)]]:
		var cx: float = e[0]
		var face: float = e[1]
		var body: Color = e[2]
		var w := 1180.0
		var x0 := cx - w * 0.5
		var top := -470.0
		var base := -130.0
		n.draw_rect(Rect2(x0, top, w, base - top - 30.0), body.darkened(0.15))
		n.draw_rect(Rect2(x0, top, w, 20), body)
		n.draw_rect(Rect2(x0, base - 120.0, w, 40), Color(0.9, 0.55, 0.1) if face > 0.0 else Color(0.9, 0.9, 0.9))
		# lit windows with passengers
		var wx := x0 + 60.0
		var k := 0
		while wx < x0 + w - 120.0:
			n.draw_rect(Rect2(wx, top + 50, 130, 150), Color(1.2, 1.15, 0.9, 0.85))
			if (k * 7 + int(cx)) % 3 != 0:
				_sil_person(n, wx + 65.0, top + 200.0, 120.0, Color(0.1, 0.09, 0.1, 0.9))
			n.draw_rect(Rect2(wx, top + 50, 130, 8), Color(0, 0, 0, 0.3))
			wx += 150.0
			k += 1
		# front + destination sign
		var fx := x0 + w if face > 0.0 else x0
		n.draw_rect(Rect2(fx - (60.0 if face > 0.0 else 0.0), top + 30, 60, 210), Color(0.15, 0.22, 0.3, 0.9))
		n.draw_rect(Rect2(cx - 220, top - 52, 440, 50), Color(0.03, 0.03, 0.03))
		UiKit.text(n, font, Vector2(cx, top - 14), "9  DOWNTOWN" if face > 0.0 else "14  HARBOR", 34, Color(2.1, 1.3, 0.2), 1, 0, Color(0, 0, 0, 0), false)
		_soft_glow(n, Vector2(fx + face * 10.0, base - 70.0), Vector2(160, 50), Color(1.8, 1.7, 1.3, 0.35), 5)
		for wxp in [x0 + 180.0, x0 + w - 180.0]:
			n.draw_circle(Vector2(wxp, base - 20.0), 58.0, Color(0.03, 0.03, 0.04))
			n.draw_circle(Vector2(wxp, base - 20.0), 26.0, Color(0.32, 0.32, 0.36))

func _bus_props(n: Node2D) -> void:
	var font: Font = UiKit.display()
	# bus stop sign
	var sx := 520.0
	n.draw_line(Vector2(sx, -130), Vector2(sx, -560), Color(0.3, 0.32, 0.36), 10.0)
	n.draw_rect(Rect2(sx - 60, -620, 120, 90), Color(0.1, 0.36, 0.7))
	UiKit.text(n, font, Vector2(sx, -560), "BUS", 40, Color(1.5, 1.5, 1.5), 1, 0, Color(0, 0, 0, 0), false)
	# bench + bin
	for bx in [-2200.0, 1350.0]:
		n.draw_rect(Rect2(bx - 160, -210, 320, 16), Color(0.36, 0.38, 0.42))
		n.draw_rect(Rect2(bx - 160, -270, 320, 10), Color(0.3, 0.32, 0.36))
		n.draw_line(Vector2(bx - 140, -194), Vector2(bx - 140, -130), Color(0.2, 0.2, 0.22), 8.0)
		n.draw_line(Vector2(bx + 140, -194), Vector2(bx + 140, -130), Color(0.2, 0.2, 0.22), 8.0)
	n.draw_rect(Rect2(-860, -260, 90, 130), Color(0.16, 0.26, 0.2))
	n.draw_rect(Rect2(-866, -268, 102, 14), Color(0.22, 0.34, 0.26))

func _bus_floor(n: Node2D) -> void:
	var font: Font = UiKit.display()
	var y0 := -120.0
	_grad_rect(n, -3400, y0, 3400, 700, Color(0.16, 0.17, 0.2), Color(0.04, 0.045, 0.06))
	_floor_joints(n, y0, 700.0, Color(0.0, 0.0, 0.0, 0.08), 300.0, 30.0, 1.18)
	# bay chevrons
	for bx in range(-2400, 2401, 800):
		var x := float(bx)
		n.draw_line(Vector2(x - 40, y0 + 10), Vector2(x * 1.25 - 100, 420), Color(0.9, 0.9, 0.85, 0.35), 6.0)
	UiKit.text(n, font, Vector2(0, 150), "B U S   O N L Y", 60, Color(1, 1, 1, 0.16), 1, 0, Color(0, 0, 0, 0), false)
	# wet reflections of the board, bus lights and canopy tubes
	_soft_glow(n, Vector2(0, 60), Vector2(500, 70), Color(1.6, 1.0, 0.2, 0.18), 6)
	for x in [-1350.0, 1500.0]:
		_soft_glow(n, Vector2(x, 40), Vector2(420, 50), Color(1.0, 1.0, 0.85, 0.12), 6)
	var r := RandomNumberGenerator.new()
	r.seed = 4140
	for i in range(30):
		var px := r.randf_range(-2800, 2800)
		n.draw_line(Vector2(px, 10 + r.randf_range(0, 40)), Vector2(px, 160 + r.randf_range(0, 220)), Color(0.8, 0.9, 1.1, 0.05), r.randf_range(8, 22))
	n.draw_line(Vector2(-3400, 0), Vector2(3400, 0), Color(0, 0, 0, 0.12), 3.0)

func _bus_fg(n: Node2D) -> void:
	var sil := Color(0.015, 0.02, 0.03, 0.97)
	for sx: float in [-2000.0, 2000.0]:
		n.draw_rect(Rect2(sx - 50, -1600, 100, 2400), sil)
		var lit := sx + 30.0 if sx < 0.0 else sx - 50.0
		n.draw_rect(Rect2(lit, -1600, 20, 2400), Color(0.3, 0.36, 0.48, 0.8))
	_grad_rect(n, -2600, 480, 2600, 900, Color(0, 0, 0, 0.0), Color(0, 0, 0, 0.35))

func _lamps_bus() -> void:
	for cx in range(-2400, 2401, 800):
		_lamp(wall_lamps, "line", Vector2(float(cx) + 120, -892), Vector2(float(cx) + 680, -892), Color(1.4, 1.6, 1.9, 0.7), (cx / 800 + 3) % 3, 6.0)
	_lamp(wall_lamps, "glow", Vector2(0, -584), Vector2(560, 220), Color(1.8, 1.1, 0.2, 0.3), 1)
	for p: float in [-1200.0, 0.0, 1200.0]:
		_lamp(floor_lamps, "pool", Vector2(p, 50), Vector2(460, 46), Color(0.9, 1.0, 1.3, 0.18), 0)

# ---------------------------------------------------------------- Kwik-Stop Lot ------------
## Midnight convenience store: buzzing fluorescent windows, 24/7 neon, an OPEN sign that
## stutters, moths in the lamp, a scooter and a lowrider in the lot.
func _build_corner_mart() -> void:
	_add_layer("sky", 0.0, 0.0, _mart_sky, -100)
	_add_layer("far", 0.18, 0.06, _mart_far, -95)
	_add_layer("store", 0.42, 0.12, _mart_store, -90)
	_amb_layer("mart_neon", 0.42, 0.12, -89, true)
	_amb_add("mart_neon", "flicker", {"a": Vector2(-150, -520), "b": Vector2(150, -520), "c": Color(2.4, 0.3, 0.5, 0.9), "w": 7.0})
	_amb_add("mart_neon", "flicker", {"a": Vector2(-150, -440), "b": Vector2(150, -440), "c": Color(2.4, 0.3, 0.5, 0.9), "w": 7.0, "ph": 2.0})
	_seed_drift("mart_neon", Rect2(-140, -1010, 280, 150), 8, Color(1.6, 1.6, 1.4, 0.7), "moth", Vector2(-60, 60), Vector2(-40, 40), Vector2(4, 6), 4201, 30.0)
	_add_layer("lot", 0.62, 0.16, _mart_lot, -80)
	var tees := [Color(0.12, 0.12, 0.14), Color(0.5, 0.12, 0.16), Color(0.86, 0.86, 0.84), Color(0.2, 0.3, 0.5), Color(0.4, 0.42, 0.2)]
	_crowd_layer("crowd_far", 0.72, 0.18, -75, _seed_folk({"seed": 4211, "base_y": -150.0, "scale": 0.84, "shade": 0.9, "style": "sil", "eyes": 0.3,
		"step": 1.0, "sparse": 0.35, "shirts": tees, "props": {"beanie": [0.12, [Color(0.1, 0.1, 0.1)]], "cap": [0.2, [Color(0.1, 0.1, 0.12), Color(0.4, 0.06, 0.08)]], "ember": 0.1}}))
	_crowd_layer("crowd_near", 0.82, 0.2, -65, _seed_folk({"seed": 4212, "base_y": -110.0, "scale": 1.0, "shade": 1.0, "style": "sil", "eyes": 0.35,
		"step": 1.05, "sparse": 0.4, "shirts": tees, "props": {"cap": [0.22, [Color(0.1, 0.1, 0.12), Color(0.12, 0.2, 0.4)]], "pack": 0.1, "ember": 0.08},
		"holds": {"phone": [0.08, [Color(1.5, 1.6, 2.0, 0.85)]]}}))
	_add_layer("floor", 1.0, 1.0, _mart_floor, -50)
	_add_layer("bounds", 1.0, 1.0, _paint_bounds, 8)
	_lamps_mart()
	_mount_lights(0.42, 0.12)
	_add_fg("fg", 1.3, 1.0, _mart_fg, 50)

func _mart_sky(n: Node2D) -> void:
	_grad_rect(n, -3600, -2400, 3600, 1200, Color(0.008, 0.01, 0.02), Color(0.05, 0.05, 0.08))
	var r := RandomNumberGenerator.new()
	r.seed = 4220
	for i in range(60):
		n.draw_circle(Vector2(r.randf_range(-3400, 3400), r.randf_range(-2200, -900)), r.randf_range(1.0, 2.2), Color(1, 1, 1, r.randf_range(0.2, 0.6)))

func _mart_far(n: Node2D) -> void:
	var r := RandomNumberGenerator.new()
	r.seed = 4221
	var x := -3300.0
	while x < 3300.0:
		var w := r.randf_range(260.0, 520.0)
		var h := r.randf_range(160.0, 300.0)
		n.draw_colored_polygon(PackedVector2Array([Vector2(x, -200), Vector2(x, -200 - h), Vector2(x + w * 0.5, -200 - h - 90.0), Vector2(x + w, -200 - h), Vector2(x + w, -200)]), Color(0.03, 0.035, 0.05))
		if r.randf() < 0.6:
			n.draw_rect(Rect2(x + w * 0.3, -200 - h * 0.6, 40, 30), Color(1.4, 1.0, 0.5, 0.5))
		x += w + 30.0
	# power poles + sagging wires
	for px in range(-3000, 3001, 1000):
		n.draw_line(Vector2(px, -160), Vector2(px, -1300), Color(0.04, 0.035, 0.04), 14.0)
		n.draw_line(Vector2(px - 90, -1250), Vector2(px + 90, -1250), Color(0.04, 0.035, 0.04), 8.0)
	for wy in [-1250.0, -1200.0]:
		for px in range(-3000, 3000, 1000):
			_sag(n, Vector2(px, wy), Vector2(px + 1000, wy), 90.0, Color(0.02, 0.02, 0.03), 2.0)

func _mart_store(n: Node2D) -> void:
	var font: Font = UiKit.display()
	var x0 := -1500.0
	var x1 := 1500.0
	var top := -940.0
	var base := -120.0
	# body + roof sign band
	_grad_rect(n, x0, top, x1, base, Color(0.62, 0.6, 0.56), Color(0.5, 0.48, 0.45))
	n.draw_rect(Rect2(x0 - 20, top - 30, x1 - x0 + 40, 170), Color(0.9, 0.12, 0.14))
	n.draw_rect(Rect2(x0 - 20, top + 110, x1 - x0 + 40, 26), Color(1.0, 0.75, 0.1))
	UiKit.text(n, font, Vector2(-180, top + 92), "KWIK-STOP", 120, Color(2.2, 2.2, 2.1), 1, 0, Color(0, 0, 0, 0), false)
	UiKit.text(n, font, Vector2(820, top + 88), "24/7", 96, Color(2.4, 1.5, 0.3), 1, 0, Color(0, 0, 0, 0), false)
	# windows: fluorescent interior + shelves
	var wy0 := top + 200.0
	var wy1 := base - 40.0
	for seg in [[x0 + 40, -260.0], [260.0, x1 - 40]]:
		var a: float = seg[0]
		var b: float = seg[1]
		_grad_rect(n, a, wy0, b, wy1, Color(1.25, 1.45, 1.3), Color(1.0, 1.15, 1.05))
		var r := RandomNumberGenerator.new()
		r.seed = int(a)
		for sy in [wy0 + 120.0, wy0 + 260.0, wy0 + 400.0]:
			n.draw_rect(Rect2(a + 10, sy, b - a - 20, 12), Color(0.3, 0.32, 0.32))
			var px := a + 20.0
			while px < b - 40.0:
				var pw := r.randf_range(20.0, 40.0)
				var ph := r.randf_range(40.0, 90.0)
				var pc: Color = [Color(0.9, 0.2, 0.2), Color(0.2, 0.5, 0.9), Color(0.95, 0.8, 0.2), Color(0.3, 0.75, 0.35), Color(0.9, 0.5, 0.1), Color(0.8, 0.8, 0.82)][r.randi() % 6]
				n.draw_rect(Rect2(px, sy - ph, pw - 4, ph), pc * 0.85)
				px += pw
		var mx := a + 30.0
		while mx < b:
			n.draw_rect(Rect2(mx, wy0, 10, wy1 - wy0), Color(0.3, 0.3, 0.32))
			mx += 300.0
		# posters
		n.draw_rect(Rect2(a + 60, wy1 - 210, 150, 190), Color(0.1, 0.4, 0.8))
		UiKit.text(n, font, Vector2(a + 135, wy1 - 120), "COLD", 34, Color(1.6, 1.6, 1.6), 1, 0, Color(0, 0, 0, 0), false)
		UiKit.text(n, font, Vector2(a + 135, wy1 - 80), "DRINKS", 28, Color(1.6, 1.6, 1.6), 1, 0, Color(0, 0, 0, 0), false)
	# door + OPEN sign frame
	n.draw_rect(Rect2(-240, wy0 - 20, 480, wy1 - wy0 + 60), Color(0.2, 0.22, 0.24))
	_grad_rect(n, -220, wy0, 220, base, Color(1.1, 1.3, 1.2), Color(0.9, 1.05, 0.95))
	n.draw_line(Vector2(0, wy0), Vector2(0, base), Color(0.2, 0.22, 0.24), 8.0)
	UiKit.text(n, font, Vector2(0, -472), "OPEN", 64, Color(0.4, 0.05, 0.1), 1, 0, Color(0, 0, 0, 0), false)
	# door lamp
	n.draw_rect(Rect2(-50, -985, 100, 22), Color(0.2, 0.2, 0.2))
	_soft_glow(n, Vector2(0, -950), Vector2(260, 160), Color(1.6, 1.6, 1.3, 0.4), 6)
	# ice chest + newspaper box
	n.draw_rect(Rect2(-1440, -330, 300, 210), Color(0.9, 0.92, 0.95))
	UiKit.text(n, font, Vector2(-1290, -228), "ICE", 64, Color(0.2, 0.5, 0.95), 1, 0, Color(0, 0, 0, 0), false)
	n.draw_rect(Rect2(1180, -300, 120, 180), Color(0.15, 0.3, 0.6))
	n.draw_rect(Rect2(1190, -280, 100, 50), Color(0.85, 0.85, 0.8, 0.8))
	# spill of light on the wall foot
	_grad_rect(n, x0, base - 100, x1, base, Color(1.0, 1.2, 1.0, 0.0), Color(1.0, 1.2, 1.0, 0.25))

func _mart_lot(n: Node2D) -> void:
	# scooter
	var sx := -1900.0
	n.draw_circle(Vector2(sx - 70, -150), 30.0, Color(0.04, 0.04, 0.05))
	n.draw_circle(Vector2(sx + 80, -150), 30.0, Color(0.04, 0.04, 0.05))
	n.draw_colored_polygon(PackedVector2Array([Vector2(sx - 110, -170), Vector2(sx + 40, -170), Vector2(sx + 90, -260), Vector2(sx + 60, -270), Vector2(sx - 40, -220), Vector2(sx - 100, -220)]), Color(0.7, 0.12, 0.2))
	n.draw_line(Vector2(sx + 80, -260), Vector2(sx + 60, -340), Color(0.2, 0.2, 0.22), 6.0)
	n.draw_line(Vector2(sx + 30, -340), Vector2(sx + 90, -340), Color(0.2, 0.2, 0.22), 6.0)
	# lowrider
	_car(n, 1900.0, -126.0, 560.0, 190.0, Color(0.36, 0.1, 0.4), false)
	# milk crates
	for k in range(3):
		var cx := -1150.0 + float(k % 2) * 70.0
		var cy := -160.0 - float(k / 2) * 66.0
		n.draw_rect(Rect2(cx, cy - 60, 66, 60), Color(0.1, 0.3, 0.7))
		n.draw_rect(Rect2(cx + 8, cy - 52, 50, 44), Color(0.06, 0.18, 0.4))

func _mart_floor(n: Node2D) -> void:
	var y0 := -120.0
	_grad_rect(n, -3400, y0, 3400, 700, Color(0.3, 0.32, 0.31), Color(0.07, 0.07, 0.08))
	_floor_joints(n, y0, 700.0, Color(0.0, 0.0, 0.0, 0.08), 320.0, 34.0, 1.2)
	# parking stalls
	for bx in range(-3000, 3001, 520):
		var x := float(bx)
		n.draw_line(Vector2(x * 0.82, y0 + 20), Vector2(x * 1.3, 640), Color(1.4, 1.4, 1.3, 0.35), 7.0)
	var r := RandomNumberGenerator.new()
	r.seed = 4240
	for i in range(18):
		var c := Vector2(r.randf_range(-2800, 2800), r.randf_range(-60, 520))
		_ellipse(n, c, Vector2(r.randf_range(40, 120), r.randf_range(10, 24)), Color(0.02, 0.02, 0.03, 0.3))
	# store light spill
	_soft_glow(n, Vector2(0, -40), Vector2(1600, 160), Color(1.0, 1.25, 1.05, 0.22), 8)
	n.draw_line(Vector2(-3400, 0), Vector2(3400, 0), Color(0, 0, 0, 0.12), 3.0)

func _mart_fg(n: Node2D) -> void:
	for sx: float in [-1950.0, 1950.0]:
		for k in range(2):
			var bx := sx + float(k) * (160.0 if sx < 0.0 else -160.0)
			n.draw_rect(Rect2(bx - 30, 380, 60, 400), Color(0.85, 0.7, 0.1, 0.97))
			n.draw_rect(Rect2(bx - 30, 380, 60, 26), Color(0.1, 0.1, 0.1, 0.97))
			n.draw_rect(Rect2(bx - 30, 460, 60, 26), Color(0.1, 0.1, 0.1, 0.97))
	_grad_rect(n, -2600, 480, 2600, 900, Color(0, 0, 0, 0.0), Color(0, 0, 0, 0.4))

func _lamps_mart() -> void:
	_lamp(wall_lamps, "line", Vector2(-1500, -804), Vector2(1500, -804), Color(1.0, 0.75, 0.1, 0.6), 0, 6.0)
	_lamp(wall_lamps, "glow", Vector2(820, -880), Vector2(320, 120), Color(2.4, 1.5, 0.3, 0.3), 1)
	_lamp(wall_lamps, "glow", Vector2(0, -480), Vector2(260, 120), Color(2.4, 0.3, 0.5, 0.28), 2)
	for p: float in [-1000.0, 0.0, 1000.0]:
		_lamp(floor_lamps, "pool", Vector2(p, 50), Vector2(480, 50), Color(1.0, 1.2, 1.05, 0.18), 0)

# ---------------------------------------------------------------- Eastside Gym -------------
## High-school gym during a pep rally: maroon-and-gold block walls, banners, the scoreboard
## clock running, three tiers of wooden bleachers packed with students, glossy maple floor.
const GYM_MAROON := Color(0.5, 0.1, 0.15)
const GYM_GOLD := Color(1.15, 0.82, 0.2)

func _build_school_gym() -> void:
	_add_layer("sky", 0.0, 0.0, _gym_wall, -100)
	anim_layers.append(_add_layer("upper", 0.3, 0.09, _gym_upper, -95))
	_add_layer("bleachers", 0.55, 0.15, _gym_bleachers, -88)
	var shirts := [GYM_MAROON, GYM_GOLD * 0.8, Color(0.9, 0.9, 0.88), Color(0.16, 0.16, 0.2), GYM_MAROON, Color(0.3, 0.36, 0.6)]
	var signs := {"sign": [0.07, [GYM_MAROON, Color(0.1, 0.3, 0.7)]], "finger": [0.05, [GYM_GOLD, Color(1.0, 0.2, 0.25)]]}
	var tiers := [[-470.0, 0.6, 4311], [-370.0, 0.66, 4312], [-270.0, 0.72, 4313]]
	for i in range(tiers.size()):
		var e: Array = tiers[i]
		_crowd_layer("crowd_tier%d" % i, 0.55, 0.15, -87 + i, _seed_folk({"seed": int(e[2]), "base_y": float(e[0]), "scale": float(e[1]),
			"shade": 0.62 + float(i) * 0.06, "step": 0.78, "sparse": 0.08, "shirts": shirts, "x0": -2500.0, "x1": 2500.0,
			"props": {"cap": [0.08, [GYM_MAROON]], "beanie": [0.05, [GYM_GOLD]]}, "holds": signs}))
	_crowd_layer("crowd_near", 0.82, 0.2, -65, _seed_folk({"seed": 4314, "base_y": -110.0, "scale": 1.0, "shade": 0.85, "step": 1.0,
		"sparse": 0.45, "gap": 600.0, "shirts": shirts, "props": {"cap": [0.15, [GYM_MAROON, Color(0.1, 0.1, 0.12)]]},
		"holds": {"finger": [0.12, [GYM_GOLD]], "sign": [0.08, [GYM_MAROON]]}}))
	_amb_layer("gym_confetti", 0.7, 0.18, -70)
	_amb_add("gym_confetti", "confetti", {"x0": -2000.0, "x1": 2000.0, "y0": -1000.0, "y1": -100.0,
		"cols": [GYM_MAROON * 1.6, GYM_GOLD * 1.4, Color(1.6, 1.6, 1.6)]})
	_add_layer("floor", 1.0, 1.0, _gym_floor, -50)
	_add_layer("bounds", 1.0, 1.0, _paint_bounds, 8)
	_add_fg("fg", 1.3, 1.0, _gym_fg, 50)

func _gym_wall(n: Node2D) -> void:
	_grad_rect(n, -3600, -2400, 3600, -600, Color(0.66, 0.64, 0.6), Color(0.7, 0.68, 0.64))
	_grad_rect(n, -3600, -600, 3600, 1200, GYM_MAROON, GYM_MAROON.darkened(0.3))
	n.draw_rect(Rect2(-3600, -620, 7200, 30), GYM_GOLD)
	var y := -2400.0
	var row := 0
	while y < -620.0:
		n.draw_line(Vector2(-3600, y), Vector2(3600, y), Color(0, 0, 0, 0.06), 2.0)
		var off := 0.0 if row % 2 == 0 else 90.0
		var x := -3600.0 + off
		while x < 3600.0:
			n.draw_line(Vector2(x, y), Vector2(x, y + 60.0), Color(0, 0, 0, 0.05), 2.0)
			x += 180.0
		y += 60.0
		row += 1

func _gym_upper(n: Node2D) -> void:
	var font: Font = UiKit.display()
	# high windows with daylight
	for wx in range(-2800, 2801, 700):
		var x := float(wx)
		_grad_rect(n, x - 220, -1500, x + 220, -1200, Color(0.9, 1.1, 1.3), Color(0.7, 0.85, 1.05))
		n.draw_line(Vector2(x, -1500), Vector2(x, -1200), Color(0.3, 0.3, 0.32), 8.0)
		n.draw_line(Vector2(x - 220, -1350), Vector2(x + 220, -1350), Color(0.3, 0.3, 0.32), 6.0)
	# roof truss
	n.draw_line(Vector2(-3400, -1160), Vector2(3400, -1160), Color(0.3, 0.3, 0.34), 14.0)
	var tx := -3400.0
	while tx < 3400.0:
		n.draw_line(Vector2(tx, -1160), Vector2(tx + 200, -1040), Color(0.3, 0.3, 0.34), 5.0)
		n.draw_line(Vector2(tx + 200, -1040), Vector2(tx + 400, -1160), Color(0.3, 0.3, 0.34), 5.0)
		tx += 400.0
	n.draw_line(Vector2(-3400, -1040), Vector2(3400, -1040), Color(0.3, 0.3, 0.34), 8.0)
	# banners sway a touch, more after big hits
	var banners := [[-1900.0, "STATE CHAMPS"], [-1150.0, "REGIONAL 1ST"], [1150.0, "GO EAGLES"], [1900.0, "CONF. CHAMPS"]]
	for i in range(banners.size()):
		var b: Array = banners[i]
		var bx: float = b[0]
		var sway := sin(t * 0.9 + float(i) * 1.3) * 4.0 + sin(t * 6.0 + float(i)) * gust * 10.0
		var pts := PackedVector2Array([Vector2(bx - 150, -1030), Vector2(bx + 150, -1030), Vector2(bx + 150 + sway, -800), Vector2(bx + sway * 0.5, -740), Vector2(bx - 150 + sway, -800)])
		n.draw_colored_polygon(pts, GYM_MAROON if i % 2 == 0 else Color(0.12, 0.12, 0.16))
		n.draw_polyline(pts, GYM_GOLD, 5.0)
		UiKit.text(n, font, Vector2(bx + sway * 0.4, -920), String(b[1]), 30, GYM_GOLD * 1.3, 1, 0, Color(0, 0, 0, 0), false)
	# scoreboard: clock ticks down, the home score creeps up
	var sx := 0.0
	n.draw_rect(Rect2(sx - 420, -1010, 840, 250), Color(0.04, 0.04, 0.05))
	n.draw_rect(Rect2(sx - 420, -1010, 840, 12), GYM_MAROON)
	UiKit.text(n, font, Vector2(sx - 280, -965), "HOME", 34, Color(1.6, 1.6, 1.6), 1, 0, Color(0, 0, 0, 0), false)
	UiKit.text(n, font, Vector2(sx + 280, -965), "GUEST", 34, Color(1.6, 1.6, 1.6), 1, 0, Color(0, 0, 0, 0), false)
	var home := 48 + int(t / 9.0) % 40
	var guest := 45 + int(t / 13.0) % 40
	UiKit.text(n, font, Vector2(sx - 280, -800), "%02d" % home, 110, Color(2.6, 0.3, 0.25), 1, 0, Color(0, 0, 0, 0), false)
	UiKit.text(n, font, Vector2(sx + 280, -800), "%02d" % guest, 110, Color(2.6, 0.3, 0.25), 1, 0, Color(0, 0, 0, 0), false)
	var secs := 600 - int(t) % 600
	UiKit.text(n, font, Vector2(sx, -860), "%d:%02d" % [secs / 60, secs % 60], 78, Color(2.4, 1.7, 0.3), 1, 0, Color(0, 0, 0, 0), false)

func _gym_bleachers(n: Node2D) -> void:
	var wood := Color(0.78, 0.56, 0.32)
	var dark := Color(0.36, 0.24, 0.14)
	_grad_rect(n, -2700, -560, 2700, -130, Color(0.22, 0.16, 0.12), Color(0.12, 0.09, 0.07))
	var rows := [-470.0, -370.0, -270.0, -170.0]
	for y in rows:
		n.draw_rect(Rect2(-2700, float(y) - 6.0, 5400, 22), wood)
		n.draw_rect(Rect2(-2700, float(y) - 6.0, 5400, 5), wood.lightened(0.3))
		n.draw_rect(Rect2(-2700, float(y) + 16.0, 5400, 70), dark)
	# aisle steps + rails
	for ax in [-1400.0, 0.0, 1400.0]:
		n.draw_rect(Rect2(ax - 40, -560, 80, 430), Color(0.3, 0.2, 0.12))
		n.draw_line(Vector2(ax, -620), Vector2(ax, -140), Color(0.7, 0.72, 0.76), 6.0)
	n.draw_rect(Rect2(-2700, -150, 5400, 30), GYM_MAROON.darkened(0.2))

func _gym_floor(n: Node2D) -> void:
	var y0 := -120.0
	_grad_rect(n, -3400, y0, 3400, 700, Color(0.92, 0.66, 0.38), Color(0.52, 0.32, 0.16))
	var yy := y0
	var step := 10.0
	while yy < 700.0:
		n.draw_line(Vector2(-3400, yy), Vector2(3400, yy), Color(0.4, 0.22, 0.08, 0.18), 1.5)
		yy += step
		step *= 1.12
	_floor_joints(n, y0, 700.0, Color(0.4, 0.22, 0.08, 0.1), 140.0, 9999.0, 1.0)
	# court paint
	var line := Color(0.12, 0.1, 0.12, 0.8)
	n.draw_line(Vector2(-3400, -60), Vector2(3400, -60), line, 6.0)
	n.draw_line(Vector2(0, -60), Vector2(0, 700), line, 6.0)
	_ellipse(n, Vector2(0, 150), Vector2(380, 70), GYM_MAROON)
	_ellipse_line(n, Vector2(0, 150), Vector2(380, 70), line, 6.0)
	_ellipse(n, Vector2(0, 150), Vector2(150, 28), GYM_GOLD)
	var font: Font = UiKit.display()
	UiKit.text(n, font, Vector2(0, 168), "E", 46, GYM_MAROON, 1, 0, Color(0, 0, 0, 0), false)
	for sx in [-1, 1]:
		var cx := float(sx) * 2300.0
		_ellipse_line(n, Vector2(cx, 160), Vector2(700, 150), line, 6.0)
	# window gloss
	for wx in range(-2800, 2801, 700):
		_soft_glow(n, Vector2(float(wx) * 1.1, 60), Vector2(160, 36), Color(1.6, 1.6, 1.5, 0.18), 5)
	n.draw_line(Vector2(-3400, 0), Vector2(3400, 0), Color(0, 0, 0, 0.1), 3.0)

func _gym_fg(n: Node2D) -> void:
	for sx: float in [-2000.0, 2000.0]:
		n.draw_rect(Rect2(sx - 260, 380, 520, 420), Color(0.06, 0.03, 0.04, 0.96))
		n.draw_rect(Rect2(sx - 260, 380, 520, 18), GYM_GOLD * 0.7)

# ---------------------------------------------------------------- Pier 9 Marina ------------
## Industrial marina at dusk: purple-orange sky, a setting sun over the harbour, gantry cranes,
## moored boats rocking, gulls on the pilings, stacked containers, weathered planks.
func _build_marina() -> void:
	_add_layer("sky", 0.0, 0.0, _marina_sky, -100)
	_add_layer("port", 0.1, 0.03, _marina_port, -97)
	_add_layer("water", 0.2, 0.05, _marina_water, -95)
	_amb_layer("marina_glints", 0.2, 0.05, -94, true)
	_amb_add("marina_glints", "water", {"y0": -410.0, "y1": -140.0, "c": Color(1.8, 1.0, 0.5, 0.5), "n": 60})
	_amb_layer("marina_boats", 0.3, 0.08, -93)
	_amb_add("marina_boats", "boat", {"x": -1900.0, "y": -330.0, "w": 260.0, "c": Color(0.86, 0.84, 0.8)})
	_amb_add("marina_boats", "boat", {"x": -800.0, "y": -300.0, "w": 320.0, "c": Color(0.2, 0.3, 0.5)})
	_amb_add("marina_boats", "boat", {"x": 160.0, "y": -340.0, "w": 300.0, "c": Color(0.62, 0.18, 0.14), "mast": false})
	_amb_add("marina_boats", "boat", {"x": 1300.0, "y": -320.0, "w": 280.0, "c": Color(0.9, 0.9, 0.86)})
	_add_layer("dock", 0.55, 0.15, _marina_dock, -86)
	_amb_layer("marina_gulls", 0.55, 0.15, -85)
	_amb_birds("marina_gulls", [Vector2(-1240, -392), Vector2(-420, -392), Vector2(400, -392), Vector2(1220, -392), Vector2(2040, -392)], Color(0.9, 0.88, 0.9), 1.1)
	var work := [Color(0.24, 0.3, 0.4), Color(0.5, 0.4, 0.28), Color(0.2, 0.2, 0.22), Color(0.55, 0.2, 0.15), Color(0.3, 0.38, 0.3)]
	var vest := [Color(1.4, 0.6, 0.1), Color(1.3, 1.3, 0.2)]
	_crowd_layer("crowd_far", 0.7, 0.18, -75, _seed_folk({"seed": 4411, "base_y": -148.0, "scale": 0.84, "shade": 0.5, "step": 1.0, "sparse": 0.3,
		"shirts": work, "props": {"beanie": [0.2, [Color(0.5, 0.12, 0.1), Color(0.12, 0.14, 0.2)]], "vest": [0.12, vest], "cap": [0.1, [Color(0.2, 0.2, 0.25)]]}}))
	_crowd_layer("crowd_near", 0.82, 0.2, -65, _seed_folk({"seed": 4412, "base_y": -108.0, "scale": 1.0, "shade": 0.62, "step": 1.05, "sparse": 0.38,
		"shirts": work, "props": {"beanie": [0.2, [Color(0.5, 0.12, 0.1), Color(0.1, 0.3, 0.3)]], "vest": [0.15, vest], "flatcap": 0.08}}))
	_add_layer("floor", 1.0, 1.0, _marina_floor, -50)
	_add_layer("bounds", 1.0, 1.0, _paint_bounds, 8)
	_add_fg("fg", 1.3, 1.0, _marina_fg, 50)

func _marina_sky(n: Node2D) -> void:
	_grad_rect(n, -3600, -2400, 3600, -900, Color(0.12, 0.08, 0.28), Color(0.5, 0.2, 0.42))
	_grad_rect(n, -3600, -900, 3600, -400, Color(0.5, 0.2, 0.42), Color(1.1, 0.48, 0.3))
	_grad_rect(n, -3600, -400, 3600, 300, Color(1.1, 0.48, 0.3), Color(1.3, 0.72, 0.4))
	_soft_glow(n, Vector2(560, -470), Vector2(900, 420), Color(1.8, 0.9, 0.4, 0.5), 10)
	n.draw_circle(Vector2(560, -460), 110.0, Color(2.2, 1.3, 0.6))
	for c in [[-1600.0, -760.0, 900.0], [900.0, -880.0, 1200.0], [-200.0, -560.0, 700.0]]:
		_ellipse(n, Vector2(float(c[0]), float(c[1])), Vector2(float(c[2]), 26.0), Color(0.42, 0.18, 0.36, 0.55))

func _marina_port(n: Node2D) -> void:
	n.draw_set_transform(Vector2(0, -200))
	var sil := Color(0.16, 0.08, 0.18)
	# city left
	var r := RandomNumberGenerator.new()
	r.seed = 4420
	var x := -3200.0
	while x < -400.0:
		var w := r.randf_range(120.0, 260.0)
		var h := r.randf_range(140.0, 520.0)
		n.draw_rect(Rect2(x, -200.0 - h, w, h), sil)
		for k in range(4):
			if r.randf() < 0.5:
				n.draw_rect(Rect2(x + r.randf_range(10, w - 20), -200.0 - r.randf_range(20, h - 20), 10, 8), Color(1.6, 1.1, 0.5, 0.6))
		x += w + 12.0
	# gantry cranes right
	for gx in [1300.0, 2100.0, 2800.0]:
		var top := -820.0
		n.draw_line(Vector2(gx - 120, -200), Vector2(gx - 120, top), sil, 16.0)
		n.draw_line(Vector2(gx + 120, -200), Vector2(gx + 120, top), sil, 16.0)
		n.draw_line(Vector2(gx - 120, -500), Vector2(gx + 120, -500), sil, 10.0)
		n.draw_line(Vector2(gx - 520, top), Vector2(gx + 360, top), sil, 18.0)
		n.draw_line(Vector2(gx, top - 160), Vector2(gx - 520, top), sil, 5.0)
		n.draw_line(Vector2(gx, top - 160), Vector2(gx + 360, top), sil, 5.0)
		n.draw_line(Vector2(gx, top - 160), Vector2(gx, top), sil, 10.0)
		n.draw_circle(Vector2(gx, top - 166), 6.0, Color(2.4, 0.3, 0.2))
	# stacked containers on the far quay
	var cols := [Color(0.5, 0.18, 0.14), Color(0.16, 0.3, 0.4), Color(0.6, 0.5, 0.2), Color(0.2, 0.36, 0.24)]
	for i in range(12):
		var cx := 1000.0 + float(i % 6) * 190.0
		var cy := -200.0 - float(i / 6) * 70.0
		n.draw_rect(Rect2(cx, cy - 66, 180, 66), (cols[i % 4] as Color).darkened(0.45))
	n.draw_rect(Rect2(-3400, -215, 6800, 18), Color(0.12, 0.07, 0.14))
	n.draw_set_transform(Vector2.ZERO)

func _marina_water(n: Node2D) -> void:
	_grad_rect(n, -3600, -420, 3600, 600, Color(0.62, 0.32, 0.4), Color(0.14, 0.1, 0.22))
	_grad_rect(n, 380, -420, 760, 100, Color(1.6, 0.8, 0.4, 0.35), Color(1.6, 0.8, 0.4, 0.0))

func _marina_dock(n: Node2D) -> void:
	var font: Font = UiKit.display()
	var wood := Color(0.36, 0.26, 0.22)
	# pilings with rope
	for px in range(-2880, 2881, 820):
		var x := float(px)
		n.draw_rect(Rect2(x - 26, -390, 52, 280), wood.darkened(0.2))
		n.draw_rect(Rect2(x - 26, -390, 12, 280), Color(0.9, 0.55, 0.36, 0.5))
		_ellipse(n, Vector2(x, -392), Vector2(26, 8), wood.lightened(0.2))
		for k in range(3):
			n.draw_line(Vector2(x - 28, -300 + k * 12), Vector2(x + 28, -296 + k * 12), Color(0.7, 0.6, 0.44), 5.0)
	# dock rail rope sagging between pilings
	for px in range(-2880, 2060, 820):
		_sag(n, Vector2(float(px) + 26.0, -340), Vector2(float(px) + 794.0, -340), 40.0, Color(0.72, 0.62, 0.46), 4.0)
	# containers left
	var cols := [Color(0.62, 0.22, 0.16), Color(0.16, 0.42, 0.5), Color(0.72, 0.58, 0.2)]
	for i in range(5):
		var cx := -2700.0 + float(i % 3) * 340.0
		var cy := -130.0 - float(i / 3) * 150.0
		var c: Color = cols[i % 3]
		n.draw_rect(Rect2(cx, cy - 150, 330, 150), c)
		var rx := cx + 12.0
		while rx < cx + 320.0:
			n.draw_line(Vector2(rx, cy - 144), Vector2(rx, cy - 6), c.darkened(0.25), 3.0)
			rx += 18.0
		n.draw_rect(Rect2(cx, cy - 150, 330, 8), c.lightened(0.3))
	UiKit.text(n, font, Vector2(-2365, -380), "PIER 9", 54, Color(1.5, 1.3, 1.1), 1, 0, Color(0, 0, 0, 0), false)
	# dock lamps just coming on
	for lx in [-900.0, 900.0]:
		n.draw_line(Vector2(lx, -130), Vector2(lx, -640), Color(0.12, 0.1, 0.12), 8.0)
		n.draw_line(Vector2(lx, -640), Vector2(lx + 50, -640), Color(0.12, 0.1, 0.12), 6.0)
		_soft_glow(n, Vector2(lx + 50, -620), Vector2(90, 70), Color(2.0, 1.5, 0.7, 0.5), 5)
		n.draw_circle(Vector2(lx + 50, -624), 10.0, Color(2.2, 1.8, 1.0))
	# fish barrels + crates right
	for i in range(3):
		var bx := 1900.0 + float(i) * 110.0
		n.draw_rect(Rect2(bx, -260, 90, 130), Color(0.18, 0.3, 0.5))
		n.draw_rect(Rect2(bx, -230, 90, 8), Color(0.1, 0.1, 0.12))
		n.draw_rect(Rect2(bx, -170, 90, 8), Color(0.1, 0.1, 0.12))
	n.draw_rect(Rect2(2260, -240, 160, 110), Color(0.5, 0.38, 0.24))
	n.draw_line(Vector2(2260, -240), Vector2(2420, -130), Color(0.3, 0.2, 0.12), 5.0)

func _marina_floor(n: Node2D) -> void:
	var y0 := -125.0
	_grad_rect(n, -3400, y0, 3400, 700, Color(0.5, 0.38, 0.32), Color(0.16, 0.11, 0.12))
	var yy := y0
	var step := 16.0
	var i := 0
	while yy < 700.0:
		n.draw_line(Vector2(-3400, yy), Vector2(3400, yy), Color(0.08, 0.05, 0.06, 0.55), 3.0)
		if i % 3 == 1:
			n.draw_line(Vector2(-3400, yy + step * 0.5), Vector2(3400, yy + step * 0.5), Color(1.0, 0.6, 0.4, 0.06), 2.0)
		yy += step
		step *= 1.14
		i += 1
	_floor_joints(n, y0, 700.0, Color(0.06, 0.04, 0.05, 0.22), 380.0, 9999.0, 1.0)
	for cx in [-1300.0, 1300.0]:
		n.draw_rect(Rect2(cx - 50, -40, 100, 16), Color(0.2, 0.2, 0.22))
		n.draw_rect(Rect2(cx - 14, -56, 28, 18), Color(0.2, 0.2, 0.22))
	_soft_glow(n, Vector2(560, 20), Vector2(900, 80), Color(1.6, 0.8, 0.4, 0.14), 6)
	n.draw_line(Vector2(-3400, 0), Vector2(3400, 0), Color(0, 0, 0, 0.12), 3.0)

func _marina_fg(n: Node2D) -> void:
	var sil := Color(0.05, 0.03, 0.05, 0.97)
	for sx: float in [-1980.0, 1980.0]:
		n.draw_rect(Rect2(sx - 70, -200, 140, 1000), sil)
		_ellipse(n, Vector2(sx, -200), Vector2(70, 18), Color(0.12, 0.08, 0.1, 0.97))
		for k in range(4):
			n.draw_line(Vector2(sx - 74, 40 + k * 18), Vector2(sx + 74, 46 + k * 18), Color(0.5, 0.42, 0.3, 0.9), 7.0)
	_grad_rect(n, -2600, 480, 2600, 900, Color(0, 0, 0, 0.0), Color(0.05, 0, 0.05, 0.35))

# ---------------------------------------------------------------- Blue Note Room -----------
## Underground jazz speakeasy: oxblood walls with brass deco, a trio on a little stage that
## plays along with the music, pendant lamps, slow ceiling fans and cigar haze.
func _build_speakeasy() -> void:
	_add_layer("sky", 0.0, 0.0, _jazz_wall, -100)
	_add_layer("bar", 0.32, 0.1, _jazz_bar, -94)
	_add_layer("stage", 0.4, 0.12, _jazz_stage, -91)
	anim_layers.append(_add_layer("band", 0.4, 0.12, _jazz_band, -90))
	_amb_layer("jazz_fans", 0.36, 0.11, -89)
	for fx in [-1500.0, 1500.0]:
		_amb_add("jazz_fans", "fan", {"x": fx, "y": -960.0, "r": 170.0, "sp": 2.2})
	_amb_layer("jazz_lamps", 0.5, 0.14, -87)
	for lx in [-2100.0, -1300.0, -650.0, 650.0, 1300.0, 2100.0]:
		_amb_add("jazz_lamps", "lantern", {"x": lx, "y": -1250.0, "len": 380.0 + absf(lx) * 0.04, "c": Color(1.9, 1.2, 0.5), "r": 22.0})
	_add_layer("tables", 0.6, 0.16, _jazz_tables, -82)
	_amb_layer("jazz_smoke", 0.6, 0.16, -81)
	for sx in [-1700.0, -900.0, 900.0, 1700.0]:
		_amb_add("jazz_smoke", "steam", {"x": sx, "y": -300.0, "c": Color(0.8, 0.7, 0.62, 0.06), "rate": 0.7, "sz": 2.2, "wind": 10.0})
	var suits := [Color(0.16, 0.12, 0.2), Color(0.3, 0.12, 0.12), Color(0.12, 0.14, 0.2), Color(0.36, 0.3, 0.2), Color(0.1, 0.1, 0.1)]
	var hats := [Color(0.1, 0.08, 0.07), Color(0.3, 0.24, 0.18), Color(0.14, 0.14, 0.18)]
	_crowd_layer("crowd_far", 0.7, 0.18, -75, _seed_folk({"seed": 4511, "base_y": -150.0, "scale": 0.84, "shade": 1.0, "style": "sil", "step": 0.9, "sparse": 0.2,
		"rim": Color(0.6, 0.74, 1.3), "shirts": suits, "props": {"fedora": [0.35, hats], "ember": 0.15}}))
	_crowd_layer("crowd_near", 0.82, 0.2, -65, _seed_folk({"seed": 4512, "base_y": -110.0, "scale": 1.0, "shade": 1.0, "style": "sil", "step": 1.0, "sparse": 0.3,
		"rim": Color(1.3, 0.9, 0.5), "shirts": suits, "props": {"fedora": [0.4, hats], "ember": 0.15}}))
	_add_layer("floor", 1.0, 1.0, _jazz_floor, -50)
	_add_layer("bounds", 1.0, 1.0, _paint_bounds, 8)
	_lamps_jazz()
	_mount_lights(0.4, 0.12)
	_add_fg("fg", 1.3, 1.0, _jazz_fg, 50)

func _jazz_wall(n: Node2D) -> void:
	_grad_rect(n, -3600, -2400, 3600, 1200, Color(0.08, 0.02, 0.03), Color(0.2, 0.05, 0.06))
	var brass := Color(0.9, 0.66, 0.3, 0.35)
	for px in range(-3200, 3201, 400):
		var x := float(px)
		n.draw_line(Vector2(x, -1400), Vector2(x, -200), brass, 3.0)
		for k in range(4):
			n.draw_arc(Vector2(x + 200, -1150), 40.0 + float(k) * 36.0, PI, TAU, 16, brass, 2.0)
	n.draw_line(Vector2(-3600, -1120), Vector2(3600, -1120), brass, 4.0)
	n.draw_line(Vector2(-3600, -620), Vector2(3600, -620), brass, 4.0)

func _jazz_bar(n: Node2D) -> void:
	# back bar: mirror, glowing bottles
	for side in [-1, 1]:
		var cx := float(side) * 2200.0
		n.draw_rect(Rect2(cx - 600, -1000, 1200, 760), Color(0.12, 0.06, 0.04))
		_grad_rect(n, cx - 560, -960, cx + 560, -560, Color(0.3, 0.24, 0.3, 0.6), Color(0.12, 0.08, 0.1, 0.6))
		var r := RandomNumberGenerator.new()
		r.seed = 4520 + side
		for sy in [-760.0, -560.0, -380.0]:
			n.draw_rect(Rect2(cx - 560, sy, 1120, 12), Color(0.5, 0.36, 0.2))
			var bx := cx - 540.0
			while bx < cx + 540.0:
				var bh := r.randf_range(70.0, 120.0)
				var bc: Color = [Color(1.6, 0.9, 0.2, 0.8), Color(0.4, 1.2, 0.5, 0.75), Color(1.4, 1.3, 1.1, 0.6), Color(1.2, 0.3, 0.3, 0.7)][r.randi() % 4]
				n.draw_rect(Rect2(bx, sy - bh, 26, bh), bc)
				n.draw_rect(Rect2(bx + 8, sy - bh - 26, 10, 28), bc.darkened(0.3))
				bx += r.randf_range(34.0, 48.0)
		_grad_rect(n, cx - 600, -240, cx + 600, -130, Color(0.3, 0.16, 0.08), Color(0.16, 0.08, 0.04))
		n.draw_rect(Rect2(cx - 600, -250, 1200, 14), Color(0.9, 0.66, 0.3))

func _jazz_stage(n: Node2D) -> void:
	var font: Font = UiKit.display()
	# curtains
	_grad_rect(n, -820, -1100, 820, -330, Color(0.45, 0.04, 0.08), Color(0.3, 0.02, 0.05))
	var x := -820.0
	while x < 820.0:
		n.draw_line(Vector2(x, -1100), Vector2(x, -330), Color(0.12, 0.0, 0.02, 0.45), 14.0)
		n.draw_line(Vector2(x + 30, -1100), Vector2(x + 30, -330), Color(0.8, 0.2, 0.25, 0.18), 6.0)
		x += 80.0
	n.draw_colored_polygon(PackedVector2Array([Vector2(-860, -1110), Vector2(860, -1110), Vector2(860, -1010), Vector2(0, -960), Vector2(-860, -1010)]), Color(0.55, 0.05, 0.1))
	# spotlight cone
	n.draw_colored_polygon(PackedVector2Array([Vector2(-80, -1100), Vector2(80, -1100), Vector2(620, -330), Vector2(-620, -330)]), Color(1.6, 1.3, 0.8, 0.07))
	# marquee
	UiKit.text(n, font, Vector2(0, -820), "BLUE NOTE", 120, Color(0.4, 0.9, 2.6), 1, 0, Color(0.3, 0.6, 2.0, 0.8), false)
	# riser
	n.draw_rect(Rect2(-760, -340, 1520, 30), Color(0.6, 0.4, 0.2))
	_grad_rect(n, -760, -310, 760, -150, Color(0.25, 0.12, 0.06), Color(0.12, 0.06, 0.03))
	for k in range(9):
		n.draw_circle(Vector2(-700 + k * 175, -325), 6.0, Color(2.2, 1.6, 0.6))

## The trio: sax, upright bass, piano. They lean into the music, and the sax player rears back on big hits.
func _jazz_band(n: Node2D) -> void:
	var sil := Color(0.04, 0.02, 0.03)
	var rim := Color(1.6, 1.1, 0.6, 0.6)
	var base := -340.0
	var groove := sin(t * 3.2) * 0.5 + music_beat * 0.8
	# piano (left)
	n.draw_rect(Rect2(-640, base - 170, 330, 170), Color(0.02, 0.02, 0.025))
	n.draw_colored_polygon(PackedVector2Array([Vector2(-640, base - 170), Vector2(-310, base - 170), Vector2(-360, base - 300)]), Color(0.03, 0.03, 0.035))
	n.draw_rect(Rect2(-620, base - 180, 290, 12), Color(1.3, 1.3, 1.25))
	var px := -470.0 + sin(t * 2.0) * 4.0
	_sil_person(n, px, base, 190.0 + groove * 4.0, sil)
	n.draw_line(Vector2(px + 20, base - 120), Vector2(px + 110, base - 170 + sin(t * 9.0) * 5.0), sil, 12.0)
	# upright bass (right)
	var bx := 420.0
	var sway := sin(t * 2.6 + 1.0) * 6.0 + music_low * 6.0
	_sil_person(n, bx + 40, base, 220.0, sil)
	_ellipse(n, Vector2(bx - 10 + sway * 0.3, base - 80), Vector2(55, 80), Color(0.42, 0.2, 0.08))
	n.draw_line(Vector2(bx - 10, base - 150), Vector2(bx - 4 + sway, base - 330), Color(0.2, 0.1, 0.04), 10.0)
	n.draw_line(Vector2(bx + 20, base - 150), Vector2(bx - 20, base - 80 + sin(t * 11.0) * 6.0), sil, 10.0)
	n.draw_arc(Vector2(bx + 40, base - 200), 22.0, -2.4, -0.7, 8, rim, 3.0)
	# sax (centre)
	var lean := sin(t * 1.7) * 0.12 - gust * 0.25 + music_beat * 0.06
	var sx := 0.0
	var hip := Vector2(sx, base - 120)
	var head := hip + Vector2(sin(lean) * 120.0, -cos(lean) * 120.0)
	n.draw_colored_polygon(PackedVector2Array([Vector2(sx - 34, base), hip + Vector2(-30, 0), head + Vector2(-26, 24), head + Vector2(26, 24), hip + Vector2(30, 0), Vector2(sx + 34, base)]), sil)
	n.draw_circle(head + Vector2(0, -10), 26.0, sil)
	n.draw_arc(head + Vector2(0, -10), 26.0, -2.4, -0.6, 8, rim, 3.0)
	var bell := head + Vector2(46, 110)
	n.draw_line(head + Vector2(12, 4), bell + Vector2(-8, -40), Color(1.6, 1.15, 0.4), 9.0)
	n.draw_arc(bell, 22.0, -PI * 0.2, PI * 0.9, 10, Color(1.8, 1.3, 0.45), 9.0)
	n.draw_line(head + Vector2(16, 30), bell + Vector2(-20, -30), sil, 10.0)
	# notes drift off the bell
	for k in range(3):
		var f := fposmod(t * 0.5 + float(k) / 3.0, 1.0)
		var np := bell + Vector2(30 + f * 160.0, -f * 260.0 + sin(f * 9.0 + float(k)) * 14.0)
		var a := (1.0 - f) * (0.4 + music_mid * 0.6)
		n.draw_circle(np, 8.0, Color(1.6, 1.4, 0.9, a))
		n.draw_line(np + Vector2(7, 0), np + Vector2(7, -26), Color(1.6, 1.4, 0.9, a), 3.0)

func _jazz_tables(n: Node2D) -> void:
	for tx in [-2050.0, -1700.0, -900.0, 900.0, 1700.0, 2050.0]:
		var x: float = tx
		n.draw_rect(Rect2(x - 8, -280, 16, 150), Color(0.08, 0.05, 0.04))
		_ellipse(n, Vector2(x, -282), Vector2(110, 18), Color(0.92, 0.88, 0.8))
		_ellipse(n, Vector2(x, -278), Vector2(110, 14), Color(0.4, 0.06, 0.08, 0.6))
		n.draw_rect(Rect2(x - 7, -320, 14, 34), Color(1.0, 0.9, 0.7, 0.7))
		var fl := 0.8 + 0.2 * sin(t * 9.0 + x)
		n.draw_circle(Vector2(x, -326), 5.0, Color(2.6 * fl, 1.6 * fl, 0.5))
		_soft_glow(n, Vector2(x, -320), Vector2(110, 70), Color(1.8, 1.1, 0.4, 0.25 * fl), 4)
		n.draw_rect(Rect2(x - 70, -200, 26, 70), Color(0.12, 0.06, 0.04))
		n.draw_rect(Rect2(x + 44, -200, 26, 70), Color(0.12, 0.06, 0.04))

func _jazz_floor(n: Node2D) -> void:
	var y0 := -125.0
	var y1 := 700.0
	_grad_rect(n, -3400, y0, 3400, y1, Color(0.3, 0.26, 0.22), Color(0.08, 0.06, 0.06))
	var vy := -900.0
	var rows: Array = [y0]
	var step := 24.0
	var yy := y0
	while yy < y1:
		yy += step
		step *= 1.22
		rows.append(minf(yy, y1))
	for j in range(rows.size() - 1):
		var ya: float = rows[j]
		var yb: float = rows[j + 1]
		for i in range(-30, 30):
			if (i + j) % 2 != 0:
				continue
			var x0 := float(i) * 180.0
			var x1 := x0 + 180.0
			var fa := (ya - vy) / (y1 - vy)
			var fb := (yb - vy) / (y1 - vy)
			n.draw_colored_polygon(PackedVector2Array([Vector2(x0 * fa, ya), Vector2(x1 * fa, ya), Vector2(x1 * fb, yb), Vector2(x0 * fb, yb)]),
				Color(0.86, 0.8, 0.68, 0.32 + 0.1 * float(j % 2)))
	_soft_glow(n, Vector2(0, 30), Vector2(700, 70), Color(1.6, 1.2, 0.6, 0.16), 6)
	n.draw_line(Vector2(-3400, 0), Vector2(3400, 0), Color(0, 0, 0, 0.14), 3.0)

func _jazz_fg(n: Node2D) -> void:
	var sil := Color(0.03, 0.01, 0.015, 0.97)
	for sx: float in [-2000.0, 2000.0]:
		n.draw_rect(Rect2(sx - 80, -1600, 160, 2400), sil)
		n.draw_rect(Rect2(sx - 80, -1600, 160, 2400).grow(-30), Color(0.4, 0.1, 0.1, 0.15))
		n.draw_line(Vector2(sx + (60.0 if sx < 0.0 else -60.0), -1600), Vector2(sx + (60.0 if sx < 0.0 else -60.0), 800), Color(0.9, 0.66, 0.3, 0.5), 4.0)
	_grad_rect(n, -2600, 480, 2600, 900, Color(0, 0, 0, 0.0), Color(0, 0, 0, 0.45))

func _lamps_jazz() -> void:
	_lamp(wall_lamps, "glow", Vector2(0, -860), Vector2(520, 160), Color(0.4, 0.8, 2.4, 0.32), 1)
	_lamp(wall_lamps, "glow", Vector2(0, -420), Vector2(640, 140), Color(1.8, 1.3, 0.6, 0.3), 0)
	_lamp(wall_lamps, "line", Vector2(-760, -326), Vector2(760, -326), Color(2.2, 1.6, 0.6, 0.6), 2, 5.0)
	for p: float in [-1100.0, 0.0, 1100.0]:
		_lamp(floor_lamps, "pool", Vector2(p, 50), Vector2(420, 46), Color(1.6, 1.1, 0.5, 0.2), 0)

# ---------------------------------------------------------------- Steelworks Site ----------
## Daytime construction site: a tower crane swinging its load, a steel frame with welders
## throwing sparks, workers on two scaffold decks, barriers, gravel and plywood.
func _build_construction() -> void:
	_add_layer("sky", 0.0, 0.0, _site_sky, -100)
	_add_layer("far", 0.14, 0.04, _site_far, -97)
	_add_layer("crane", 0.22, 0.07, _site_crane, -95)
	_amb_layer("site_hook", 0.22, 0.07, -94)
	_amb_add("site_hook", "hook", {"x": 260.0, "y": -945.0, "len": 300.0, "beam": true})
	_add_layer("frame", 0.38, 0.11, _site_frame, -90)
	_amb_layer("site_sparks", 0.38, 0.11, -89, true)
	_amb_add("site_sparks", "spark", {"src": [Vector2(-1560, -820), Vector2(-700, -1060), Vector2(1180, -580), Vector2(1900, -820)], "c": Color(2.6, 1.9, 0.7)})
	_add_layer("scaffold", 0.52, 0.14, _site_scaffold, -86)
	var work := [Color(0.24, 0.3, 0.44), Color(0.5, 0.42, 0.3), Color(0.3, 0.3, 0.32), Color(0.62, 0.6, 0.56), Color(0.36, 0.2, 0.14)]
	var hats := [Color(1.5, 1.2, 0.2), Color(1.0, 1.0, 1.0), Color(1.4, 0.6, 0.1), Color(0.2, 0.5, 1.0)]
	var vest := [Color(1.5, 0.7, 0.1), Color(1.3, 1.4, 0.2)]
	for i in range(2):
		var deck_y: float = [-580.0, -340.0][i]
		var lst := _seed_folk({"seed": 4611 + i, "base_y": deck_y, "scale": 0.6 + float(i) * 0.08, "shade": 0.66, "step": 1.0, "sparse": 0.5,
			"x0": -2500.0, "x1": 2500.0, "shirts": work, "props": {"hardhat": [0.75, hats]}})
		for s: Spec in lst:
			if s.prop == "" or life.randf() < 0.3:
				s.prop = "vest"
				s.pc = vest[life.randi() % vest.size()]
		_crowd_layer("crowd_deck%d" % i, 0.52, 0.14, -85 + i, lst)
	_add_layer("props", 0.64, 0.17, _site_props, -80)
	_crowd_layer("crowd_near", 0.82, 0.2, -65, _seed_folk({"seed": 4613, "base_y": -110.0, "scale": 1.0, "shade": 0.82, "step": 1.05, "sparse": 0.42,
		"shirts": work, "props": {"hardhat": [0.55, hats], "vest": [0.25, vest], "cap": [0.1, [Color(0.2, 0.2, 0.24)]]}}))
	_amb_layer("site_dust", 0.7, 0.18, -74)
	_seed_drift("site_dust", Rect2(-2600, -700, 5200, 600), 26, Color(0.8, 0.7, 0.55, 0.3), "dot", Vector2(8, 28), Vector2(-6, 4), Vector2(2.0, 4.5), 4620, 120.0)
	_add_layer("floor", 1.0, 1.0, _site_floor, -50)
	_add_layer("bounds", 1.0, 1.0, _paint_bounds, 8)
	_add_fg("fg", 1.3, 1.0, _site_fg, 50)

func _site_sky(n: Node2D) -> void:
	_grad_rect(n, -3600, -2400, 3600, -700, Color(0.42, 0.62, 0.86), Color(0.72, 0.8, 0.86))
	_grad_rect(n, -3600, -700, 3600, 1200, Color(0.72, 0.8, 0.86), Color(0.88, 0.84, 0.76))
	_soft_glow(n, Vector2(-1400, -1600), Vector2(800, 600), Color(1.6, 1.5, 1.2, 0.4), 8)

func _site_far(n: Node2D) -> void:
	var r := RandomNumberGenerator.new()
	r.seed = 4630
	var x := -3400.0
	while x < 3400.0:
		var w := r.randf_range(200.0, 420.0)
		var h := r.randf_range(300.0, 900.0)
		n.draw_rect(Rect2(x, -180.0 - h, w, h), Color(0.6, 0.66, 0.74, 0.7))
		x += w + r.randf_range(20.0, 80.0)

func _site_crane(n: Node2D) -> void:
	var c := Color(1.2, 0.82, 0.12)
	var dk := Color(0.5, 0.34, 0.06)
	var mx := 1500.0
	_lattice_mast(n, Vector2(mx, -150), 860.0, 70.0, 70.0, c, dk)
	# jib + counter-jib
	var jy := -1010.0
	n.draw_line(Vector2(mx - 2000, jy), Vector2(mx + 700, jy), c, 14.0)
	n.draw_line(Vector2(mx - 2000, jy + 50), Vector2(mx + 700, jy + 50), c, 8.0)
	var x := mx - 2000.0
	while x < mx + 700.0:
		n.draw_line(Vector2(x, jy), Vector2(x + 50, jy + 50), dk, 4.0)
		n.draw_line(Vector2(x + 50, jy + 50), Vector2(x + 100, jy), dk, 4.0)
		x += 100.0
	n.draw_line(Vector2(mx, jy - 220), Vector2(mx - 1700, jy), Color(0.2, 0.2, 0.22), 3.0)
	n.draw_line(Vector2(mx, jy - 220), Vector2(mx + 650, jy), Color(0.2, 0.2, 0.22), 3.0)
	n.draw_rect(Rect2(mx + 420, jy + 50, 260, 160), Color(0.4, 0.4, 0.42))
	n.draw_rect(Rect2(mx - 90, jy + 50, 180, 120), Color(0.9, 0.86, 0.8))
	n.draw_rect(Rect2(mx - 70, jy + 70, 140, 60), Color(0.3, 0.5, 0.7))
	# trolley above the hook
	n.draw_rect(Rect2(220, jy + 40, 80, 30), Color(0.3, 0.3, 0.32))

func _site_frame(n: Node2D) -> void:
	var steel := Color(0.52, 0.24, 0.16)
	var hi := Color(0.78, 0.4, 0.26)
	for seg in [[-2600.0, -400.0], [700.0, 2600.0]]:
		var a: float = seg[0]
		var b: float = seg[1]
		var y := -140.0
		while y > -1200.0:
			n.draw_rect(Rect2(a, y - 26, b - a, 26), steel)
			n.draw_rect(Rect2(a, y - 26, b - a, 6), hi)
			y -= 240.0
		var x := a
		while x <= b:
			n.draw_rect(Rect2(x - 14, -1186, 28, 1050), steel)
			n.draw_rect(Rect2(x - 14, -1186, 6, 1050), hi)
			x += 360.0
		# safety netting
		_grad_rect(n, a + 20, -1180, a + (b - a) * 0.45, -900, Color(1.4, 0.5, 0.1, 0.35), Color(1.4, 0.5, 0.1, 0.25))
		var nx := a + 20.0
		while nx < a + (b - a) * 0.45:
			n.draw_line(Vector2(nx, -1180), Vector2(nx, -900), Color(1.0, 0.4, 0.1, 0.4), 1.5)
			nx += 16.0

func _site_scaffold(n: Node2D) -> void:
	var font: Font = UiKit.display()
	var pipe := Color(0.62, 0.64, 0.68)
	var plank := Color(0.72, 0.56, 0.32)
	for x in range(-2500, 2501, 500):
		n.draw_line(Vector2(x, -140), Vector2(x, -800), pipe, 8.0)
	for y in [-800.0, -580.0, -340.0]:
		n.draw_line(Vector2(-2500, y - 70.0), Vector2(2500, y - 70.0), pipe, 5.0)
	for y in [-580.0, -340.0]:
		n.draw_rect(Rect2(-2520, y, 5040, 20), plank)
		n.draw_rect(Rect2(-2520, y, 5040, 5), plank.lightened(0.3))
		n.draw_rect(Rect2(-2520, y + 20, 5040, 8), Color(0.2, 0.15, 0.1))
	for x in range(-2500, 2000, 500):
		n.draw_line(Vector2(x, -140), Vector2(x + 500, -340), Color(pipe.r, pipe.g, pipe.b, 0.6), 4.0)
	# ladder
	for lx in [-1750.0, 1250.0]:
		n.draw_line(Vector2(lx, -140), Vector2(lx, -600), Color(0.3, 0.3, 0.32), 5.0)
		n.draw_line(Vector2(lx + 50, -140), Vector2(lx + 50, -600), Color(0.3, 0.3, 0.32), 5.0)
		var ry := -160.0
		while ry > -600.0:
			n.draw_line(Vector2(lx, ry), Vector2(lx + 50, ry), Color(0.3, 0.3, 0.32), 4.0)
			ry -= 40.0
	# banner on the scaffold
	n.draw_rect(Rect2(-460, -800, 920, 150), Color(0.06, 0.06, 0.08))
	UiKit.text(n, font, Vector2(0, -740), "STEELWORKS", 66, Color(1.5, 1.1, 0.2), 1, 0, Color(0, 0, 0, 0), false)
	UiKit.text(n, font, Vector2(0, -676), "SYNDICATE CONSTRUCTION", 30, Color(1.3, 1.3, 1.3), 1, 0, Color(0, 0, 0, 0), false)

func _site_props(n: Node2D) -> void:
	var font: Font = UiKit.display()
	# jersey barriers
	for bx in [-1500.0, -1100.0, 1100.0, 1500.0]:
		n.draw_colored_polygon(PackedVector2Array([Vector2(bx - 190, -130), Vector2(bx + 190, -130), Vector2(bx + 120, -220), Vector2(bx + 80, -300), Vector2(bx - 80, -300), Vector2(bx - 120, -220)]), Color(0.78, 0.76, 0.72))
		for k in range(4):
			n.draw_line(Vector2(bx - 150 + k * 90, -140), Vector2(bx - 100 + k * 90, -290), Color(1.4, 0.4, 0.1, 0.8), 18.0)
	# hazard sign
	n.draw_line(Vector2(-2300, -130), Vector2(-2300, -460), Color(0.3, 0.3, 0.32), 8.0)
	n.draw_rect(Rect2(-2460, -560, 320, 140), Color(1.4, 1.1, 0.1))
	UiKit.text(n, font, Vector2(-2300, -500), "DANGER", 44, Color(0.05, 0.05, 0.05), 1, 0, Color(0, 0, 0, 0), false)
	UiKit.text(n, font, Vector2(-2300, -450), "HARD HAT AREA", 24, Color(0.05, 0.05, 0.05), 1, 0, Color(0, 0, 0, 0), false)
	# cement mixer drum turning
	var mx := 2200.0
	n.draw_rect(Rect2(mx - 200, -250, 420, 90), Color(0.9, 0.9, 0.88))
	n.draw_circle(Vector2(mx - 120, -150), 40.0, Color(0.05, 0.05, 0.06))
	n.draw_circle(Vector2(mx + 140, -150), 40.0, Color(0.05, 0.05, 0.06))
	_ellipse(n, Vector2(mx, -330), Vector2(170, 90), Color(0.92, 0.6, 0.12))
	for k in range(3):
		var a := t * 1.4 + float(k) * TAU / 3.0
		var cx := mx + cos(a) * 140.0
		if sin(a) > -0.2:
			n.draw_line(Vector2(cx, -410), Vector2(cx - 30, -250), Color(0.5, 0.3, 0.05, 0.8), 10.0)
	# brick pallet
	for k in range(12):
		n.draw_rect(Rect2(-700 + (k % 4) * 52, -170 - (k / 4) * 28, 48, 24), Color(0.62, 0.26, 0.18))
	n.draw_rect(Rect2(-704, -146, 212, 16), Color(0.5, 0.38, 0.22))

func _site_floor(n: Node2D) -> void:
	var y0 := -120.0
	_grad_rect(n, -3400, y0, 3400, 700, Color(0.62, 0.54, 0.44), Color(0.3, 0.25, 0.2))
	var r := RandomNumberGenerator.new()
	r.seed = 4640
	for i in range(260):
		var c := Vector2(r.randf_range(-3300, 3300), r.randf_range(y0, 680))
		var s := r.randf_range(2.0, 5.0) * (1.0 + (c.y - y0) / 400.0)
		_ellipse(n, c, Vector2(s, s * 0.5), Color(0.3, 0.26, 0.2, 0.4) if i % 2 == 0 else Color(0.8, 0.74, 0.62, 0.4))
	# plywood sheets
	for e in [[-1100.0, 80.0, 1.0], [700.0, 200.0, -1.0]]:
		var cx: float = e[0]
		var cy: float = e[1]
		var sk: float = e[2]
		n.draw_colored_polygon(PackedVector2Array([Vector2(cx - 300, cy - 40), Vector2(cx + 280, cy - 40 + sk * 10.0), Vector2(cx + 320, cy + 60), Vector2(cx - 260, cy + 60 - sk * 10.0)]), Color(0.82, 0.66, 0.42))
	# tire tracks
	for tx in [-300.0, -180.0]:
		var pts := PackedVector2Array()
		for k in range(12):
			var u := float(k) / 11.0
			pts.append(Vector2(tx + sin(u * 3.0) * 200.0 + u * 900.0, y0 + 20.0 + u * 640.0))
		n.draw_polyline(pts, Color(0.22, 0.18, 0.14, 0.4), 16.0)
	n.draw_line(Vector2(-3400, 0), Vector2(3400, 0), Color(0, 0, 0, 0.1), 3.0)

func _site_fg(n: Node2D) -> void:
	for sx: float in [-1960.0, 1960.0]:
		n.draw_rect(Rect2(sx - 90, -1600, 180, 2400), Color(0.18, 0.08, 0.05, 0.97))
		n.draw_rect(Rect2(sx - 90, -1600, 30, 2400), Color(0.5, 0.24, 0.16, 0.97))
		for y in range(-1500, 800, 300):
			n.draw_circle(Vector2(sx, y), 10.0, Color(0.35, 0.16, 0.1))
	_grad_rect(n, -2600, 480, 2600, 900, Color(0, 0, 0, 0.0), Color(0.1, 0.06, 0.02, 0.3))

# ---------------------------------------------------------------- Lantern Market -----------
## Festival night market: shophouses with vertical signs, a red gate, food stalls steaming,
## rows of paper lanterns and bulb strings swinging over a packed street, fireworks on KOs.
func _build_night_market() -> void:
	_add_layer("sky", 0.0, 0.0, _mkt_sky, -100)
	_amb_layer("mkt_fireworks", 0.06, 0.02, -99, true)
	_amb_add("mkt_fireworks", "firework", {"x0": -1600.0, "x1": 1600.0, "y0": -500.0, "top": -1150.0, "idle": 0.06,
		"cols": [Color(2.4, 0.4, 0.4), Color(2.2, 1.6, 0.3), Color(0.4, 1.6, 2.4), Color(1.8, 0.5, 2.2)]})
	_add_layer("far", 0.2, 0.06, _mkt_far, -96)
	_add_layer("stalls", 0.42, 0.12, _mkt_stalls, -90)
	_amb_layer("mkt_steam", 0.42, 0.12, -89)
	for sx in [-2050.0, -1250.0, 1250.0, 2050.0]:
		_amb_add("mkt_steam", "steam", {"x": sx, "y": -380.0, "c": Color(0.9, 0.86, 0.9, 0.12), "rate": 2.0, "sz": 1.2})
	_amb_layer("mkt_bulbs", 0.5, 0.14, -87, true)
	for i in range(4):
		var x0 := -2800.0 + float(i) * 1400.0
		_amb_add("mkt_bulbs", "bulbs", {"a": Vector2(x0, -1000), "b": Vector2(x0 + 1400, -1000), "droop": 110.0, "n": 14,
			"cols": [Color(2.2, 1.4, 0.4), Color(2.2, 0.4, 0.5), Color(0.5, 1.6, 2.0), Color(0.6, 2.0, 0.6)]})
	_amb_layer("mkt_lanterns", 0.56, 0.15, -86)
	var lx := -2600.0
	var li := 0
	while lx <= 2600.0:
		var red := Color(2.0, 0.3, 0.2) if li % 3 != 2 else Color(2.0, 1.2, 0.3)
		_amb_add("mkt_lanterns", "lantern", {"x": lx, "y": -1150.0 + sin(lx * 0.002) * 30.0, "len": 160.0 + float(li % 2) * 70.0, "c": red, "r": 26.0 + float(li % 3) * 4.0})
		lx += 260.0
		li += 1
	var tees := [Color(0.86, 0.24, 0.2), Color(0.2, 0.36, 0.7), Color(0.95, 0.85, 0.6), Color(0.14, 0.14, 0.18), Color(0.3, 0.6, 0.4), Color(0.7, 0.4, 0.7), Color(0.95, 0.6, 0.2)]
	var lant := [Color(2.0, 0.3, 0.2), Color(2.0, 1.2, 0.3)]
	_crowd_layer("crowd_far", 0.7, 0.18, -75, _seed_folk({"seed": 4711, "base_y": -148.0, "scale": 0.84, "shade": 0.6, "step": 0.76,
		"shirts": tees, "rim": Color(2.0, 0.8, 0.5), "props": {"cap": [0.1, [Color(0.1, 0.1, 0.12), Color(0.6, 0.1, 0.1)]], "bags": [0.08, [Color(0.9, 0.85, 0.7)]]},
		"holds": {"lantern": [0.08, lant], "phone": [0.06, [Color(1.5, 1.6, 2.0, 0.85)]]}}))
	_crowd_layer("crowd_near", 0.82, 0.2, -65, _seed_folk({"seed": 4712, "base_y": -108.0, "scale": 1.0, "shade": 0.7, "step": 0.85, "sparse": 0.12,
		"shirts": tees, "rim": Color(2.0, 0.8, 0.5), "props": {"cap": [0.12, [Color(0.1, 0.1, 0.12)]], "beanie": [0.06, [Color(0.7, 0.2, 0.2)]], "bags": [0.08, [Color(0.95, 0.9, 0.8)]]},
		"holds": {"lantern": [0.06, lant], "phone": [0.06, [Color(1.5, 1.6, 2.0, 0.85)]]}}))
	_add_layer("floor", 1.0, 1.0, _mkt_floor, -50)
	_add_layer("bounds", 1.0, 1.0, _paint_bounds, 8)
	_lamps_mkt()
	_mount_lights(0.42, 0.12)
	_add_fg("fg", 1.3, 1.0, _mkt_fg, 50)

func _mkt_sky(n: Node2D) -> void:
	_grad_rect(n, -3600, -2400, 3600, -800, Color(0.02, 0.015, 0.07), Color(0.12, 0.04, 0.16))
	_grad_rect(n, -3600, -800, 3600, 1200, Color(0.12, 0.04, 0.16), Color(0.36, 0.1, 0.16))

func _mkt_far(n: Node2D) -> void:
	var font: Font = UiKit.display()
	var r := RandomNumberGenerator.new()
	r.seed = 4720
	var x := -3200.0
	var words := ["HOTEL", "KARAOKE", "TEA", "MASSAGE", "NOODLE", "BAR", "GAMES"]
	var k := 0
	while x < 3200.0:
		var w := r.randf_range(260.0, 420.0)
		var top := r.randf_range(-1500.0, -1100.0)
		n.draw_rect(Rect2(x, top, w, 1400.0), Color(0.08, 0.04, 0.09))
		var wy := top + 40.0
		while wy < -400.0:
			if r.randf() < 0.4:
				n.draw_rect(Rect2(x + r.randf_range(20, w - 60), wy, 40, 26), Color(1.6, 1.1, 0.5, 0.45))
			wy += 70.0
		# vertical sign
		var sc: Color = [Color(2.2, 0.3, 0.4), Color(0.3, 1.6, 2.2), Color(2.2, 1.5, 0.3), Color(1.6, 0.4, 2.0)][k % 4]
		var word: String = words[k % words.size()]
		var sx := x + w - 70.0
		n.draw_rect(Rect2(sx - 34, top + 80, 68, 60.0 * word.length() + 20.0), Color(0.03, 0.02, 0.03))
		for ci in range(word.length()):
			UiKit.text(n, font, Vector2(sx, top + 140.0 + float(ci) * 60.0), word[ci], 46, sc, 1, 0, Color(0, 0, 0, 0), false)
		x += w + 16.0
		k += 1

func _mkt_stalls(n: Node2D) -> void:
	var font: Font = UiKit.display()
	# festival gate centre
	var red := Color(0.86, 0.12, 0.1)
	for gx in [-560.0, 560.0]:
		n.draw_rect(Rect2(gx - 34, -1000, 68, 880), red)
		n.draw_rect(Rect2(gx - 34, -1000, 14, 880), Color(1.2, 0.3, 0.2))
	n.draw_colored_polygon(PackedVector2Array([Vector2(-760, -1040), Vector2(760, -1040), Vector2(700, -980), Vector2(-700, -980)]), Color(0.1, 0.05, 0.05))
	n.draw_rect(Rect2(-700, -980, 1400, 50), red)
	n.draw_rect(Rect2(-420, -920, 840, 110), Color(0.08, 0.03, 0.03))
	UiKit.text(n, font, Vector2(0, -838), "LANTERN MARKET", 74, Color(2.4, 1.7, 0.4), 1, 0, Color(2.0, 1.0, 0.2, 0.6), false)
	# stalls either side
	var stalls := [[-2050.0, "NOODLES", Color(0.9, 0.2, 0.16)], [-1250.0, "SKEWERS", Color(0.96, 0.7, 0.1)], [1250.0, "BOBA", Color(0.3, 0.7, 0.6)], [2050.0, "DUMPLINGS", Color(0.86, 0.3, 0.5)]]
	for s in stalls:
		var cx: float = s[0]
		var col: Color = s[2]
		var w := 640.0
		# awning stripes
		var stripes := 8
		for k in range(stripes):
			var x0 := cx - w * 0.5 + float(k) * w / float(stripes)
			var c := col if k % 2 == 0 else Color(0.95, 0.92, 0.86)
			n.draw_colored_polygon(PackedVector2Array([Vector2(x0, -700), Vector2(x0 + w / float(stripes), -700), Vector2(x0 + w / float(stripes) + 8, -600), Vector2(x0 + 8, -600)]), c)
		for k in range(stripes):
			var x1 := cx - w * 0.5 + float(k) * w / float(stripes) + 8.0
			n.draw_arc(Vector2(x1 + w / float(stripes) * 0.5, -600), w / float(stripes) * 0.5, 0.0, PI, 8, col if k % 2 == 0 else Color(0.95, 0.92, 0.86), 6.0)
		# sign board
		n.draw_rect(Rect2(cx - 220, -800, 440, 90), Color(0.06, 0.03, 0.03))
		UiKit.text(n, font, Vector2(cx, -738), String(s[1]), 50, Color(2.2, 1.9, 1.2), 1, 0, Color(0, 0, 0, 0), false)
		# warm interior + counter + pots
		_grad_rect(n, cx - w * 0.46, -590, cx + w * 0.46, -360, Color(1.4, 0.9, 0.4), Color(0.9, 0.5, 0.2))
		_sil_person(n, cx - 100.0, -360.0, 190.0, Color(0.15, 0.07, 0.04))
		n.draw_rect(Rect2(cx - w * 0.5, -370, w, 240), Color(0.36, 0.2, 0.12))
		n.draw_rect(Rect2(cx - w * 0.5, -380, w, 16), Color(0.6, 0.4, 0.24))
		_ellipse(n, Vector2(cx, -380), Vector2(80, 16), Color(0.3, 0.3, 0.32))
		n.draw_rect(Rect2(cx - 80, -380, 160, 40), Color(0.24, 0.24, 0.26))
		for k in range(3):
			n.draw_rect(Rect2(cx + 130 + float(k) * 40.0, -430, 30, 50), Color(1.6, 1.3, 0.8, 0.8))

func _mkt_floor(n: Node2D) -> void:
	var y0 := -120.0
	_grad_rect(n, -3400, y0, 3400, 700, Color(0.22, 0.14, 0.16), Color(0.05, 0.04, 0.06))
	_floor_joints(n, y0, 700.0, Color(0.0, 0.0, 0.0, 0.14), 160.0, 22.0, 1.16)
	var lx := -2600.0
	var li := 0
	while lx <= 2600.0:
		var c := Color(2.0, 0.3, 0.2) if li % 3 != 2 else Color(2.0, 1.2, 0.3)
		n.draw_line(Vector2(lx * 1.1, 40), Vector2(lx * 1.18, 300), Color(c.r, c.g, c.b, 0.06), 30.0)
		_soft_glow(n, Vector2(lx * 1.1, 60), Vector2(70, 18), Color(c.r, c.g, c.b, 0.12), 4)
		lx += 260.0
		li += 1
	_soft_glow(n, Vector2(0, 40), Vector2(900, 70), Color(2.0, 1.2, 0.4, 0.12), 6)
	n.draw_line(Vector2(-3400, 0), Vector2(3400, 0), Color(0, 0, 0, 0.14), 3.0)

func _mkt_fg(n: Node2D) -> void:
	var sil := Color(0.04, 0.01, 0.02, 0.97)
	for sx: float in [-1980.0, 1980.0]:
		n.draw_rect(Rect2(sx - 60, -1600, 120, 2400), sil)
		n.draw_rect(Rect2(sx - 60, -1600, 120, 2400).grow(-40), Color(0.7, 0.1, 0.08, 0.5))
	_sag(n, Vector2(-2600, -1250), Vector2(2600, -1250), 220.0, Color(0.03, 0.01, 0.02, 0.9), 5.0)
	_grad_rect(n, -2600, 480, 2600, 900, Color(0, 0, 0, 0.0), Color(0, 0, 0, 0.4))

func _lamps_mkt() -> void:
	_lamp(wall_lamps, "glow", Vector2(0, -860), Vector2(560, 160), Color(2.2, 1.4, 0.3, 0.3), 1)
	for sx: float in [-2050.0, -1250.0, 1250.0, 2050.0]:
		_lamp(wall_lamps, "glow", Vector2(sx, -480), Vector2(340, 130), Color(2.0, 1.0, 0.4, 0.22), int(absf(sx)) % 3)
	for p in [[-1100.0, Color(2.0, 0.4, 0.3)], [0.0, Color(2.0, 1.2, 0.4)], [1100.0, Color(2.0, 0.4, 0.3)]]:
		var c: Color = p[1]
		_lamp(floor_lamps, "pool", Vector2(p[0], 60), Vector2(440, 48), Color(c.r, c.g, c.b, 0.18), 0)

# ---------------------------------------------------------------- Galleria Court -----------
## Mall atrium at midday: skylight vault, a second-floor balcony full of shoppers leaning on the
## glass rail, food court counters, a moving escalator, palms and a fountain that leaps on hits.
func _build_mall_atrium() -> void:
	_add_layer("sky", 0.0, 0.0, _mall_sky, -100)
	_add_layer("upper", 0.3, 0.09, _mall_upper, -95)
	var shirts := [Color(0.9, 0.3, 0.3), Color(0.24, 0.42, 0.8), Color(0.96, 0.92, 0.86), Color(0.2, 0.2, 0.24), Color(0.95, 0.75, 0.3), Color(0.5, 0.7, 0.5), Color(0.8, 0.5, 0.7)]
	var bags := [Color(0.95, 0.3, 0.4), Color(0.95, 0.95, 0.92), Color(0.3, 0.6, 0.9), Color(0.95, 0.8, 0.3)]
	_crowd_layer("crowd_balcony", 0.3, 0.09, -94, _seed_folk({"seed": 4811, "base_y": -690.0, "scale": 0.52, "shade": 0.8, "step": 0.9, "sparse": 0.25,
		"shirts": shirts, "x0": -2700.0, "x1": 2700.0, "props": {"cap": [0.1, [Color(0.2, 0.2, 0.24)]]}, "holds": {"phone": [0.12, [Color(1.5, 1.6, 2.0, 0.85)]]}}))
	_add_layer("balcony_rail", 0.3, 0.09, _mall_rail, -93)
	_add_layer("court", 0.42, 0.12, _mall_court, -90)
	_amb_layer("mall_escal", 0.42, 0.12, -89)
	_amb_add("mall_escal", "escal", {"a": Vector2(-2350, -150), "b": Vector2(-1500, -690), "sp": 0.05})
	_amb_add("mall_escal", "escal", {"a": Vector2(1500, -690), "b": Vector2(2350, -150), "sp": 0.05})
	_add_layer("plaza", 0.6, 0.16, _mall_plaza, -84)
	_amb_layer("mall_fountain", 0.6, 0.16, -83)
	_amb_add("mall_fountain", "fountain", {"x": 0.0, "y": -230.0, "h": 70.0, "c": Color(0.8, 1.1, 1.4, 0.55)})
	_crowd_layer("crowd_far", 0.7, 0.18, -75, _seed_folk({"seed": 4812, "base_y": -148.0, "scale": 0.84, "shade": 0.72, "step": 0.9, "sparse": 0.22, "gap": 420.0,
		"shirts": shirts, "props": {"bags": [0.22, bags], "cap": [0.08, [Color(0.2, 0.2, 0.24)]]}, "holds": {"phone": [0.08, [Color(1.5, 1.6, 2.0, 0.85)]]}}))
	_crowd_layer("crowd_near", 0.82, 0.2, -65, _seed_folk({"seed": 4813, "base_y": -108.0, "scale": 1.0, "shade": 0.82, "step": 1.0, "sparse": 0.35, "gap": 520.0,
		"shirts": shirts, "props": {"bags": [0.28, bags], "pack": 0.1}, "holds": {"phone": [0.08, [Color(1.5, 1.6, 2.0, 0.85)]]}}))
	_add_layer("floor", 1.0, 1.0, _mall_floor, -50)
	_add_layer("bounds", 1.0, 1.0, _paint_bounds, 8)
	_add_fg("fg", 1.3, 1.0, _mall_fg, 50)

func _mall_sky(n: Node2D) -> void:
	_grad_rect(n, -3600, -2400, 3600, -900, Color(0.44, 0.7, 0.98), Color(0.7, 0.86, 1.0))
	_grad_rect(n, -3600, -900, 3600, 1200, Color(0.86, 0.86, 0.84), Color(0.76, 0.74, 0.72))
	# skylight vault mullions
	for k in range(-12, 13):
		var x := float(k) * 280.0
		n.draw_line(Vector2(x, -2400), Vector2(x * 1.1, -1000), Color(0.82, 0.84, 0.86), 8.0)
	for y in [-2000.0, -1600.0, -1300.0, -1100.0]:
		n.draw_line(Vector2(-3600, y), Vector2(3600, y), Color(0.82, 0.84, 0.86), 6.0)
	n.draw_rect(Rect2(-3600, -1010, 7200, 40), Color(0.92, 0.92, 0.9))
	# light shafts
	for sx in [-1400.0, 200.0, 1600.0]:
		n.draw_colored_polygon(PackedVector2Array([Vector2(sx - 140, -1000), Vector2(sx + 140, -1000), Vector2(sx + 520, -120), Vector2(sx + 120, -120)]), Color(1.5, 1.45, 1.3, 0.08))

func _mall_upper(n: Node2D) -> void:
	var font: Font = UiKit.display()
	_grad_rect(n, -3000, -970, 3000, -700, Color(0.94, 0.92, 0.9), Color(0.86, 0.84, 0.82))
	var shops := [[-2300.0, "SHOE CITY", Color(0.9, 0.2, 0.2)], [-1300.0, "GAMEZONE", Color(0.3, 0.3, 0.9)], [-300.0, "BOBA BAR", Color(0.2, 0.7, 0.5)],
		[700.0, "SPORTS+", Color(0.95, 0.5, 0.1)], [1700.0, "BEAUTY", Color(0.86, 0.4, 0.6)], [2600.0, "TECH", Color(0.2, 0.2, 0.24)]]
	for s in shops:
		var cx: float = s[0]
		var c: Color = s[2]
		n.draw_rect(Rect2(cx - 420, -940, 840, 70), c)
		UiKit.text(n, font, Vector2(cx, -887), String(s[1]), 46, Color(1.6, 1.6, 1.6), 1, 0, Color(0, 0, 0, 0), false)
		_grad_rect(n, cx - 400, -860, cx + 400, -700, Color(0.8, 0.92, 1.0, 0.8), Color(0.6, 0.72, 0.84, 0.8))
		n.draw_line(Vector2(cx, -860), Vector2(cx, -700), Color(0.6, 0.6, 0.62), 6.0)
	n.draw_rect(Rect2(-3000, -700, 6000, 70), Color(0.96, 0.95, 0.93))
	n.draw_rect(Rect2(-3000, -640, 6000, 10), Color(0.6, 0.58, 0.56))

func _mall_rail(n: Node2D) -> void:
	n.draw_rect(Rect2(-3000, -760, 6000, 70), Color(0.7, 0.86, 0.92, 0.35))
	n.draw_line(Vector2(-3000, -762), Vector2(3000, -762), Color(0.9, 0.9, 0.92), 8.0)
	var x := -3000.0
	while x <= 3000.0:
		n.draw_line(Vector2(x, -760), Vector2(x, -690), Color(0.8, 0.82, 0.84, 0.6), 3.0)
		x += 300.0

func _mall_court(n: Node2D) -> void:
	var font: Font = UiKit.display()
	_grad_rect(n, -3000, -620, 3000, -120, Color(0.88, 0.86, 0.82), Color(0.78, 0.76, 0.72))
	var counters := [[-1000.0, "PIZZA", Color(0.9, 0.3, 0.15)], [0.0, "TACOS", Color(0.95, 0.7, 0.1)], [1000.0, "WOK", Color(0.8, 0.1, 0.12)]]
	for c in counters:
		var cx: float = c[0]
		var col: Color = c[2]
		n.draw_rect(Rect2(cx - 400, -600, 800, 90), col)
		UiKit.text(n, font, Vector2(cx, -536), String(c[1]), 64, Color(1.7, 1.7, 1.6), 1, 0, Color(0, 0, 0, 0), false)
		_grad_rect(n, cx - 380, -500, cx + 380, -330, Color(0.25, 0.22, 0.2), Color(0.16, 0.14, 0.13))
		for k in range(3):
			n.draw_rect(Rect2(cx - 360 + float(k) * 250.0, -490, 220, 120), Color(0.12, 0.12, 0.12))
			n.draw_rect(Rect2(cx - 350 + float(k) * 250.0, -480, 200, 20), Color(1.4, 1.3, 1.1, 0.7))
			n.draw_rect(Rect2(cx - 350 + float(k) * 250.0, -450, 140, 10), Color(1.4, 1.3, 1.1, 0.4))
			n.draw_rect(Rect2(cx - 350 + float(k) * 250.0, -425, 170, 10), Color(1.4, 1.3, 1.1, 0.4))
		n.draw_rect(Rect2(cx - 400, -330, 800, 200), Color(0.7, 0.66, 0.6))
		n.draw_rect(Rect2(cx - 400, -330, 800, 14), Color(0.92, 0.9, 0.86))
	# escalator trusses (the steps move on their own layer)
	for e in [[Vector2(-2350, -150), Vector2(-1500, -690)], [Vector2(1500, -690), Vector2(2350, -150)]]:
		var a: Vector2 = e[0]
		var b: Vector2 = e[1]
		n.draw_colored_polygon(PackedVector2Array([a + Vector2(-60, 30), b + Vector2(-60, 30), b + Vector2(60, 60), a + Vector2(60, 60)]), Color(0.6, 0.6, 0.62))
		n.draw_line(a + Vector2(0, -70), b + Vector2(0, -70), Color(0.15, 0.15, 0.16), 10.0)
		n.draw_colored_polygon(PackedVector2Array([a + Vector2(0, -66), b + Vector2(0, -66), b + Vector2(0, 0), a]), Color(0.7, 0.86, 0.92, 0.3))

func _mall_plaza(n: Node2D) -> void:
	# fountain basin
	_ellipse(n, Vector2(0, -170), Vector2(360, 60), Color(0.78, 0.76, 0.72))
	_ellipse(n, Vector2(0, -180), Vector2(320, 44), Color(0.4, 0.6, 0.72))
	_ellipse(n, Vector2(0, -184), Vector2(240, 28), Color(0.6, 0.82, 0.92, 0.6))
	n.draw_rect(Rect2(-360, -170, 720, 50), Color(0.78, 0.76, 0.72))
	n.draw_rect(Rect2(-30, -260, 60, 80), Color(0.82, 0.8, 0.76))
	# palms in planters
	for px in [-1500.0, 1500.0]:
		n.draw_rect(Rect2(px - 110, -260, 220, 140), Color(0.5, 0.36, 0.26))
		n.draw_rect(Rect2(px - 120, -270, 240, 20), Color(0.62, 0.46, 0.32))
		_palm(n, Vector2(px, -270), 420.0, 0.1 if px < 0.0 else -0.1, Color(0.5, 0.42, 0.34), Color(0.22, 0.5, 0.22), 170.0, int(px))

func _mall_floor(n: Node2D) -> void:
	var y0 := -120.0
	_grad_rect(n, -3400, y0, 3400, 700, Color(0.9, 0.88, 0.84), Color(0.58, 0.56, 0.54))
	_floor_joints(n, y0, 700.0, Color(0.4, 0.38, 0.36, 0.22), 260.0, 40.0, 1.24)
	_ellipse_line(n, Vector2(0, 170), Vector2(900, 150), Color(0.3, 0.3, 0.34, 0.5), 10.0)
	_ellipse_line(n, Vector2(0, 170), Vector2(880, 140), Color(0.85, 0.7, 0.4, 0.5), 4.0)
	for c in [[-1000.0, Color(1.4, 0.5, 0.3)], [0.0, Color(1.4, 1.1, 0.3)], [1000.0, Color(1.4, 0.3, 0.3)]]:
		var col: Color = c[1]
		_soft_glow(n, Vector2(float(c[0]) * 1.1, 40), Vector2(260, 40), Color(col.r, col.g, col.b, 0.12), 5)
	for sx in [-1400.0, 200.0, 1600.0]:
		_soft_glow(n, Vector2(sx + 380.0, 60), Vector2(300, 50), Color(1.5, 1.45, 1.3, 0.16), 5)
	n.draw_line(Vector2(-3400, 0), Vector2(3400, 0), Color(0, 0, 0, 0.08), 3.0)

func _mall_fg(n: Node2D) -> void:
	for sx: float in [-1980.0, 1980.0]:
		n.draw_rect(Rect2(sx - 70, -1600, 140, 2400), Color(0.86, 0.84, 0.8, 0.97))
		n.draw_rect(Rect2(sx - 70, -1600, 20, 2400), Color(0.6, 0.58, 0.56, 0.97))
		n.draw_rect(Rect2(sx - 90, 300, 180, 40), Color(0.7, 0.68, 0.64, 0.97))
	_grad_rect(n, -2600, 480, 2600, 900, Color(0, 0, 0, 0.0), Color(0, 0, 0, 0.22))
