class_name FightScene
extends Node2D
## One match: owns the sim, feeds it inputs at 60 Hz, renders it, and turns sim events into
## sparks / sound / camera moves.
const VoiceScript := preload("res://scripts/view/voice.gd")
const PauseMenuScript := preload("res://scripts/view/pause_menu.gd")
const StageCat := preload("res://scripts/sim/stage_catalog.gd")
const ChargeFx := preload("res://scripts/view/charge_fx.gd")
const ChargeSpark := preload("res://scripts/view/charge_spark.gd")

signal exit_requested(rematch: bool)

var sim: MatchSim
var views: Array = []
var stage: Stage
var fx: FxLayer
var blood: BloodFx
var hud: Hud
var cam: Camera2D
var sfx: Sfx
var voice
var pause
var shadow_layer: Node2D
var ghost_layer: Node2D
var proj_layer: Node2D
var debug_layer: Node2D
var brains: Array = [null, null]
var human := [true, false]
var p2_modes := ["HUMAN", "CPU", "GHOST", "STAND", "CROUCH", "BLOCK"]
var p2_mode_idx := 1
var style_prev := [-1, -1]
var style_eating := [false, false]
var style_arm := ["", ""]
var style_arm_key := ["", ""]
var proj_nodes := {}

var cam_pos := Vector2.ZERO
var cam_zoom := 1.0
var shake := 0.0
var zoom_punch := 0.0
var super_timer := 0
var super_idx := 0
var super_total := 1
var throw_cam_timer := 0
var throw_cam_idx := 0
var throw_cam_total := 1
var drama_timer := 0
var drama_total := 1
var drama_idx := 0
var drama_kind := ""
var drama_aim := 0
var drama_dir := 1
var combo_slow := false
var show_debug := false
var slowmo_until := 0
var frame := 0
var flash_alpha := 0.0

# demo / automation (command line)
var demo := false
var shot_ticks: Array = []
var shot_dir := ""
var quit_tick := -1
var pending_shot := ""
var demo_p1_script := []
var demo_loop := false
var net: NetPlay = null
var held := true
var cam_ready := false
var stage_id := "civic_plaza"
var stage_ambient := Color(1.0, 1.0, 1.0)
var stage_rim := Color(1.0, 1.0, 1.0)
var stage_key := Color(1.22, 1.08, 0.92)
## Title-menu backdrop: rendered inside MenuBackdrop's own SubViewport, no battle audio / HUD / blood.
var menu_backdrop := false
## Screen pixels (at zoom 1) between the camera centre and the floor line. 350 fills a 1080-tall
## frame; the widescreen title backdrop uses less so the fighters sit inside its shorter frame.
var cam_floor := 350.0
## Multiplier on the auto zoom (the title backdrop pulls back so the fighters read as a scene).
var cam_zoom_mul := 1.0

func toggle_pause() -> void:
	if pause == null:
		return
	pause.toggle()

func start(id0: String, id1: String, p2_cpu: bool, sound: Sfx, p1_cpu: bool = false, alts: Array = [0, 0], cpu_level: float = 0.55, arena_id: String = "", cpu_levels: Array = []) -> void:
	process_mode = Node.PROCESS_MODE_PAUSABLE
	sfx = sound
	stage_id = arena_id if arena_id != "" else StageCat.DEFAULT_ID
	var sdef: Dictionary = StageCat.get_def(stage_id)
	stage_ambient = sdef.get("ambient", Color(1, 1, 1))
	stage_rim = sdef.get("rim", Color(1, 1, 1))
	stage_key = sdef.get("key", Color(1.22, 1.08, 0.92))
	voice = VoiceScript.new()
	voice.sfx = sound
	add_child(voice)
	pause = PauseMenuScript.new()
	add_child(pause)
	sim = MatchSim.new()
	sim.stage_id = stage_id
	sim.setup(id0, id1)
	var a0 := int(alts[0])
	var a1 := int(alts[1])
	if id0 == id1 and a0 == a1:
		a1 = (a0 + 1) % Palettes.COUNT          # duplicate fighters always get a different palette
	sim.fighters[0].alt = a0
	sim.fighters[1].alt = a1
	# Idle only here — full cel preload happens on the loading screen so select never dies to black.
	for i in range(2):
		sim.fighters[i].def.texture("idle", 0)
	human = [not p1_cpu, not p2_cpu]
	var lv0 := float(cpu_levels[0]) if cpu_levels.size() > 0 else cpu_level
	var lv1 := float(cpu_levels[1]) if cpu_levels.size() > 1 else cpu_level
	if p1_cpu:
		brains[0] = CpuBrain.new(randi())
		brains[0].level = lv0
		if CpuBrain.is_trained(lv0):
			_arm_trained(brains[0])
	if p2_cpu:
		brains[1] = CpuBrain.new(randi())
		brains[1].level = lv1
		p2_mode_idx = 1
		if CpuBrain.is_trained(lv1):
			_arm_trained(brains[1])
	else:
		p2_mode_idx = 0

	var env := WorldEnvironment.new()
	var e := Environment.new()
	e.background_mode = Environment.BG_CANVAS
	e.glow_enabled = true
	e.glow_intensity = 0.55
	e.glow_strength = 0.8
	e.glow_bloom = 0.03
	e.glow_hdr_threshold = 0.95
	e.glow_blend_mode = Environment.GLOW_BLEND_MODE_SCREEN
	e.adjustment_enabled = true
	e.adjustment_contrast = 1.08 if not bool(sdef.get("night", false)) else 1.12
	e.adjustment_saturation = 1.12 if not bool(sdef.get("night", false)) else 0.95
	if bool(sdef.get("night", false)):
		e.glow_intensity = 0.42
	Gfx.tune_environment(e)
	env.environment = e
	add_child(env)

	stage = Stage.new()
	stage.stage_id = stage_id
	add_child(stage)
	shadow_layer = ShadowLayer.new()
	shadow_layer.z_index = 5
	shadow_layer.add_to_group("gfx_shadows")
	shadow_layer.visible = Gfx.shadows
	add_child(shadow_layer)
	ghost_layer = Node2D.new()
	ghost_layer.z_index = 9
	var gm := CanvasItemMaterial.new()
	gm.blend_mode = CanvasItemMaterial.BLEND_MODE_ADD
	ghost_layer.material = gm
	add_child(ghost_layer)
	for i in range(2):
		var v := FighterView.new()
		v.setup(sim.fighters[i])
		add_child(v)
		views.append(v)
	proj_layer = Node2D.new()
	proj_layer.z_index = 14
	add_child(proj_layer)
	fx = FxLayer.new()
	add_child(fx)
	if not menu_backdrop:
		blood = BloodFx.new()
		add_child(blood)
		blood.setup(sim)
	debug_layer = DebugLayer.new()
	debug_layer.z_index = 60
	debug_layer.set("scene", self)
	add_child(debug_layer)
	cam = Camera2D.new()
	cam.enabled = false
	add_child(cam)
	hud = Hud.new()
	add_child(hud)
	hud.setup(sim)
	hud.cpu_flags = [p1_cpu, p2_cpu]
	if menu_backdrop:
		hud.visible = false
		if pause != null:
			pause.visible = false
		if voice != null:
			voice.set_process(false)
	else:
		if p1_cpu and p2_cpu:
			hud.mode_label = "CPU vs CPU"
		else:
			hud.mode_label = "P2: " + p2_modes[p2_mode_idx]
	snap_camera()
	held = true
	set_physics_process(false)
	set_process(false)

func studio_refresh() -> void:
	for v in views:
		if v != null:
			v.remake_palette()
	if hud != null:
		hud.refresh_portraits()

func snap_camera() -> void:
	if sim == null:
		return
	var f0: Fighter = sim.fighters[0]
	var f1: Fighter = sim.fighters[1]
	var mid := (f0.px() + f1.px()) * 0.5
	var dist := absf(f0.px() - f1.px())
	cam_zoom = clampf(1920.0 / (dist + 880.0), 0.85, 1.32) * cam_zoom_mul
	var half_view := 960.0 / cam_zoom
	var lim := maxf(0.0, MatchSim.STAGE_HALF + 420.0 - half_view)
	cam_pos.x = clampf(mid, -lim, lim)
	cam_pos.y = -(cam_floor / cam_zoom) - maxf(f0.py(), f1.py()) * 0.28
	if cam != null:
		cam.position = cam_pos
		cam.zoom = Vector2(cam_zoom, cam_zoom)
		cam.offset = Vector2.ZERO
	cam_ready = true

func release_start() -> void:
	if sim != null:
		sim.new_round()
		if hud:
			hud.banners.clear()
	snap_camera()
	held = false
	visible = true
	set_physics_process(true)
	set_process(true)
	if cam != null and not menu_backdrop:
		cam.enabled = true
		cam.make_current()
	if stage != null:
		stage.update_camera(cam_pos, cam_zoom)
	for v in views:
		v.refresh(0)
	if not menu_backdrop and sfx != null:
		sfx.play_music("battle", true)

# ---------------------------------------------------------------------------------------------
class ShadowLayer extends Node2D:
	func _draw() -> void:
		var sc = get_parent()
		if sc == null or sc.sim == null:
			return
		for f in sc.sim.fighters:
			var h := float(f.py())
			var floor_y := 6.0
			var k := clampf(1.0 - h / 700.0, 0.25, 1.0)
			var pts := PackedVector2Array()
			for i in range(24):
				var a := TAU * float(i) / 24.0
				pts.append(Vector2(f.px() + cos(a) * 95.0 * k, floor_y + sin(a) * 17.0 * k))
			draw_colored_polygon(pts, Color(0, 0, 0, 0.5 * k))

class DebugLayer extends Node2D:
	var scene = null
	func _draw() -> void:
		if scene == null or not scene.show_debug:
			return
		for f in scene.sim.fighters:
			var hr: Rect2 = f.hurt_rect()
			draw_rect(Rect2(hr.position.x, -(hr.position.y + hr.size.y), hr.size.x, hr.size.y), Color(0.2, 0.6, 1.0, 0.9), false, 3.0)
			draw_rect(Rect2(hr.position.x, -(hr.position.y + hr.size.y), hr.size.x, hr.size.y), Color(0.2, 0.6, 1.0, 0.12), true)
			if f.state == Fighter.S_ATTACK and f.move != null and int(f.move["active"]) > 0:
				var ar: Rect2 = f.attack_rect()
				var col := Color(1.0, 0.2, 0.2, 0.9) if f.hit_active() else Color(1.0, 0.8, 0.2, 0.5)
				draw_rect(Rect2(ar.position.x, -(ar.position.y + ar.size.y), ar.size.x, ar.size.y), col, false, 3.0)
				if f.hit_active():
					draw_rect(Rect2(ar.position.x, -(ar.position.y + ar.size.y), ar.size.x, ar.size.y), Color(1.0, 0.2, 0.2, 0.18), true)
			draw_line(Vector2(f.px() - 38, 0), Vector2(f.px() + 38, 0), Color(0.3, 1.0, 0.3), 4.0)
			var names := ["IDLE", "WALK", "CROUCH", "PREJUMP", "AIR", "LAND", "DASH", "BDASH", "ATTACK", "HIT", "BLOCK",
				"FALL", "DOWN", "WAKE", "KO", "WIN", "INTRO", "RUN", "CHARGE", "SWAP", "ADAIR"]
			var st_name: String = str(f.state)
			if f.state >= 0 and f.state < names.size():
				st_name = String(names[f.state])
			var label := "%s  %s  hs%d st%d" % [st_name, String(f.move["name"]) if f.move != null else "-", f.hitstop,
				f.hitstun if f.state == Fighter.S_HIT else f.blockstun]
			draw_string(ThemeDB.fallback_font, Vector2(f.px() - 100, 40), label, HORIZONTAL_ALIGNMENT_LEFT, 400, 22, Color(1, 1, 0.6))
		for p in scene.sim.projs:
			var w := float(p["w"])
			draw_rect(Rect2(float(p["x"]) / 100.0 - w * 0.5, -float(p["y"]) / 100.0 - w * 0.5, w, w), Color(1, 0.4, 1, 0.9), false, 3.0)

# ---------------------------------------------------------------------------------------------
func _pad_device(i: int) -> int:
	var main := get_parent()
	if main != null and main.get("hub") != null:
		var assigned: Array = main.hub.assigned
		if i >= 0 and i < assigned.size():
			return int(assigned[i])
	return -1

## Local pad. The shoulder toward the opponent dashes; the far shoulder backdashes.
func _human_mask(fighter_i: int, pad_player: int) -> int:
	var f: Fighter = sim.fighters[fighter_i]
	var o: Fighter = sim.fighters[1 - fighter_i]
	var opp_left := o.x < f.x or (o.x == f.x and f.facing < 0)
	var dev := _fight_device(pad_player - 1)
	return Inp.orient_shoulders(Inp.sample_pad(pad_player - 1, dev, true), pad_player, opp_left, dev)

## P1 and P2 each read only their own joy slot. An empty side reads nobody,
## so a guest Switch cannot move the host's Xbox fighter.
func _fight_device(i: int) -> int:
	var dev := _pad_device(i)
	if dev >= 0:
		return dev
	if i == 0:
		var pads := Input.get_connected_joypads()
		# A lone pad that belongs to P2 (keyboard P1) must not also drive P1.
		return -1 if pads.size() <= 1 and _pad_device(1) < 0 else Inp.PAD_NONE
	return Inp.PAD_NONE

func _input_for(i: int) -> int:
	var f: Fighter = sim.fighters[i]
	var o: Fighter = sim.fighters[1 - i]
	if brains[i] != null:
		if i == 0:
			var mine := _human_mask(0, 1)
			if mine != 0:
				brains[0] = null
				human[0] = true
				if hud != null:
					hud.cpu_flags[0] = false
					hud.mode_label = "P1: YOU"
				return mine
		return brains[i].next_input(f, o, sim)
	if demo and i == 0 and not demo_p1_script.is_empty():
		var k := sim.tick
		return int(demo_p1_script[k]) if k < demo_p1_script.size() else 0
	if net != null and net.live:
		return 0
	return _human_mask(i, i + 1)

func _physics_process(delta: float) -> void:
	if sim == null or held:
		return
	var in0 := 0
	var in1 := 0
	if net != null and net.live:
		var local_i := 0 if net.hosting else 1
		net.push_input(sim.tick, _human_mask(local_i, 1))
		var pair: Array = net.pair(sim.tick)
		in0 = int(pair[0])
		in1 = int(pair[1])
	else:
		in0 = _input_for(0)
		in1 = _input_for(1)
	sim.step(in0, in1)
	_watch_style()
	if demo_loop and not demo_p1_script.is_empty() and sim.tick > demo_p1_script.size() + 70:
		sim.tick = 0
		sim.wins = [0, 0]
		sim.match_winner = -1
		sim.new_round()
		sim.fighters[0].meter = 0
		sim.fighters[1].meter = 0
		return
	var charging_combo := false
	for f in sim.fighters:
		if f.heavy_cocked and f.combo_charge:
			charging_combo = true
	if charging_combo:
		if Engine.time_scale > DevTune.speed * 0.7:
			Engine.time_scale = DevTune.scaled(0.55)
		combo_slow = true
	elif combo_slow:
		if Engine.time_scale >= DevTune.speed * 0.5 and Engine.time_scale < DevTune.speed * 0.7:
			DevTune.apply()
		combo_slow = false
	frame += 1
	if voice != null and not menu_backdrop:
		voice.tick()
	for e in sim.events:
		_on_event(e)
		if hud != null and hud.visible:
			hud.on_event(e)
		if voice != null and not menu_backdrop:
			voice.on_event(sim, e)
	if super_timer > 0:
		super_timer -= 1
	if throw_cam_timer > 0:
		throw_cam_timer -= 1
	if drama_timer > 0:
		drama_timer -= 1
	# aura for buffed fighters / effects
	for i in range(2):
		var f: Fighter = sim.fighters[i]
		if f.buff > 0:
			var thb: Color = f.def.theme_color() * 2.0
			if frame % 3 == 0:
				fx.aura(Vector2(f.px(), -f.py() - 40.0), thb)
			if frame % 12 == 0:
				fx.buff_ring(Vector2(f.px(), -f.py()), thb, f.buff <= 45)
		elif sim.in_heat(f) and frame % 3 == 0:
			fx.aura(Vector2(f.px(), -f.py() - 50.0), f.def.theme_color() * 2.5)
		if f.state == Fighter.S_ATTACK and f.move != null and String(f.move.get("kind", "")) == "chase":
			var other: Fighter = sim.fighters[1 - i]
			var aim := Vector2(other.px() - f.px(), -(other.py() - f.py()))
			if aim.length() < 12.0:
				aim = Vector2(float(f.facing), -0.2)
			var fit: Dictionary = f.def.chase_fit()
			fx.flight_aura(_chase_ball(f, fit), aim, f.def.theme_color() * 2.6, float(fit["radius"]) / 96.0)
		if f.state == Fighter.S_ATTACK and f.move != null and String(f.move.get("kind", "")) == "ripple" and frame % 4 == 0:
			fx.bubble(Vector2(f.px(), -f.py() - 120.0), f.def.theme_color() * 2.4)
		if f.heavy_cocked and frame % 2 == 0:
			var lv := clampf(float(f.heavy_charge) / float(Fighter.HEAVY_FULL), 0.0, 1.0)
			fx.charge_hold(Vector2(f.px(), -f.py()), f.def.theme_color() * 2.3, lv, ChargeFx.shape_for(f.def.id))
		_maybe_ghost(f)
	if slowmo_until > 0 and Time.get_ticks_msec() > slowmo_until:
		DevTune.apply()
		slowmo_until = 0
	if demo:
		if shot_ticks.has(sim.tick):
			pending_shot = "shot_%04d" % sim.tick
		if quit_tick >= 0 and sim.tick >= quit_tick:
			DevTune.apply()
			get_tree().quit()

func _maybe_ghost(f: Fighter) -> void:
	# afterimages only on teleports — dash/run copies stacked into a double-exposed body
	if f.hitstop > 0 or f.state != Fighter.S_ATTACK or f.move == null:
		return
	if String(f.move["kind"]) != "teleport":
		return
	if f.move_tick % 3 != 0 or f.move_tick >= int(f.move["startup"]) + 6:
		return
	var s := Sprite2D.new()
	s.centered = false
	s.texture = f.def.texture(f.anim_clip, f.anim_cel)
	s.flip_h = f.facing < 0
	s.scale = Vector2(f.def.scale, f.def.scale)
	s.offset = Vector2(-256.0, -430.0)
	s.position = Vector2(f.px(), -f.py())
	var th := f.def.theme_color()
	s.modulate = Color(th.r * 1.15, th.g * 1.15, th.b * 1.15, 0.28)
	ghost_layer.add_child(s)
	var tw := create_tween()
	tw.tween_property(s, "modulate:a", 0.0, 0.12)
	tw.tween_callback(s.queue_free)

func _process(delta: float) -> void:
	if sim == null or held:
		return
	if cam != null and not menu_backdrop:
		if not cam.enabled:
			cam.enabled = true
		if not cam.is_current():
			cam.make_current()
	for v in views:
		v.refresh(sim.tick)
	_update_projectile_views()
	_update_camera(delta)
	shadow_layer.queue_redraw()
	debug_layer.queue_redraw()
	# screen flash / dim overlay for supers
	var ov := 0.0
	if super_timer > 0:
		var charge := float(super_timer) / float(maxi(super_total, 1))
		# Lights down while the power gathers, then the blast is the picture.
		ov = 0.78 if charge > 0.55 else 0.16
	hud.overlay_alpha = maxf(ov, flash_alpha)
	hud.overlay_color = Color(1, 1, 1) if flash_alpha > ov else Color(0, 0, 0)
	flash_alpha = maxf(0.0, flash_alpha - delta * 3.0)
	if pending_shot != "":
		var name := pending_shot
		pending_shot = ""
		await RenderingServer.frame_post_draw
		var img := get_viewport().get_texture().get_image()
		DirAccess.make_dir_recursive_absolute(shot_dir)
		img.save_png(shot_dir.path_join(name + ".png"))

func _update_camera(delta: float) -> void:
	var f0: Fighter = sim.fighters[0]
	var f1: Fighter = sim.fighters[1]
	var mid := (f0.px() + f1.px()) * 0.5
	var dist := absf(f0.px() - f1.px())
	var zt := clampf(1920.0 / (dist + 880.0), 0.85, 1.32) * cam_zoom_mul
	var focus := Vector2(mid, 0.0)
	var h := maxf(f0.py(), f1.py())
	if super_timer > 0:
		var sf: Fighter = sim.fighters[super_idx]
		var charge := float(super_timer) / float(maxi(super_total, 1))
		var has_plate := sf.def.fx_plate_texture(sf.anim_clip, 0) != null
		if charge > 0.55:
			zt = lerpf(1.2, 1.62, (charge - 0.55) / 0.45) * cam_zoom_mul
			focus.x = lerpf(mid, sf.px(), 0.84)
			shake = maxf(shake, 5.0 + (charge - 0.55) * 16.0)
		elif has_plate:
			zt = 0.84 * cam_zoom_mul
			focus.x = lerpf(mid, sf.px() + float(sf.facing) * 260.0, 0.7)
			shake = maxf(shake, 16.0)
		else:
			zt = 1.18 * cam_zoom_mul
			focus.x = lerpf(mid, sf.px() + float(sf.facing) * 80.0, 0.75)
			shake = maxf(shake, 11.0)
	elif throw_cam_timer > 0:
		var tf: Fighter = sim.fighters[throw_cam_idx]
		var blend := clampf(float(throw_cam_timer) / float(maxi(throw_cam_total, 1)), 0.0, 1.0)
		zt = lerpf(1.38, 1.08, 1.0 - blend) * cam_zoom_mul
		focus.x = lerpf(mid, tf.px(), 0.82)
		h = maxf(h, tf.py() + 40.0)
	else:
		var cock_i := -1
		for i in range(2):
			if sim.fighters[i].heavy_cocked:
				cock_i = i
				break
		if cock_i >= 0:
			var cf: Fighter = sim.fighters[cock_i]
			var lv := clampf(float(cf.heavy_charge) / float(Fighter.HEAVY_FULL), 0.0, 1.0)
			zt = lerpf(1.14, 1.7, lv * lv) * cam_zoom_mul
			focus.x = lerpf(mid, cf.px() + float(cf.facing) * (36.0 + lv * 80.0), 0.86)
			h = maxf(h, cf.py() + 16.0 + lv * 36.0)
			shake = maxf(shake, 1.4 + lv * 10.0)
		elif drama_timer > 0:
			var df: Fighter = sim.fighters[drama_idx]
			var u := clampf(float(drama_timer) / float(maxi(drama_total, 1)), 0.0, 1.0)
			var lead := float(drama_dir) * 90.0
			if drama_kind == "fly":
				if drama_aim == 2:
					h = maxf(h, df.py() + 180.0 * u)
					zt = lerpf(1.2, 1.5, u) * cam_zoom_mul
					lead = float(drama_dir) * 30.0
				else:
					lead = (-180.0 if drama_aim < 0 else 180.0) if drama_aim != 0 else float(drama_dir) * 150.0
					zt = lerpf(1.16, 1.44, u) * cam_zoom_mul
				focus.x = lerpf(mid, df.px() + lead, 0.84)
			elif drama_kind == "release":
				if drama_aim == 2:
					h = maxf(h, df.py() + 90.0)
					lead = float(drama_dir) * 40.0
				elif drama_aim < 0:
					lead = -150.0
				elif drama_aim > 0:
					lead = 150.0
				else:
					lead = float(drama_dir) * 130.0
				zt = lerpf(1.52, 1.18, 1.0 - u) * cam_zoom_mul
				focus.x = lerpf(mid, df.px() + lead, 0.88)
			else:
				zt = lerpf(1.26, 1.52, u) * cam_zoom_mul
				focus.x = lerpf(mid, df.px() + float(drama_dir) * (50.0 + float(drama_aim) * 16.0), 0.78)
				h = maxf(h, df.py() + 20.0)
	zt += zoom_punch
	var dt := clampf(delta, 0.0, 0.05)
	var k := 1.0 if not cam_ready else (1.0 - pow(0.0005, dt))
	cam_zoom = lerpf(cam_zoom, zt, k)
	var half_view := 960.0 / cam_zoom
	var lim := maxf(0.0, MatchSim.STAGE_HALF + 420.0 - half_view)
	var tx := clampf(focus.x, -lim, lim)
	var lift := h * 0.28
	# Both fighters up: follow the air fight so the bodies stay on screen.
	if f0.y > 6000 and f1.y > 6000 and super_timer <= 0 and throw_cam_timer <= 0 and drama_timer <= 0:
		var low := minf(f0.py(), f1.py())
		var high := maxf(f0.py(), f1.py())
		lift = low * 0.62 + (high - low) * 0.28
	var ty := -(cam_floor / cam_zoom) - lift
	if throw_cam_timer > 0 or (drama_timer > 0 and drama_aim == 2):
		ty -= 36.0 / cam_zoom
	cam_pos.x = lerpf(cam_pos.x, tx, k)
	cam_pos.y = lerpf(cam_pos.y, ty, k)
	zoom_punch = maxf(0.0, zoom_punch - delta * 0.6)
	shake = maxf(0.0, shake - delta * 40.0)
	cam.position = cam_pos
	cam.zoom = Vector2(cam_zoom, cam_zoom)
	cam.offset = Vector2(randf_range(-1, 1), randf_range(-1, 1)) * shake * Gfx.shake_amount()
	stage.update_camera(cam_pos, cam_zoom)

func _update_projectile_views() -> void:
	var alive := {}
	for p in sim.projs:
		var uid := int(p["uid"])
		alive[uid] = true
		var n: Node2D
		if not proj_nodes.has(uid):
			n = _make_projectile_node(p)
			proj_layer.add_child(n)
			proj_nodes[uid] = n
		n = proj_nodes[uid]
		n.position = Vector2(float(p["x"]) / 100.0, -float(p["y"]) / 100.0)
		var age := int(p["age"])
		if n is ChargeSpark:
			(n as ChargeSpark).sync(float(p.get("ratio", 1.0)), int(p.get("dir", 1)), age)
		elif n is Sprite2D:
			var fr: Array = sim.fighters[int(p["owner"])].def.fx[String(p["fx"])]["frames"]
			var idx := (age / 3) % fr.size()
			n.texture = FighterDef.load_tex(String(fr[idx]))
			n.flip_h = int(p["dir"]) < 0
			n.scale = Vector2(0.75, 0.75) * (1.3 if String(p["tier"]) != "regular" else 1.0)
		else:
			n.rotation += 0.3
			n.scale = Vector2.ONE * (1.0 + 0.1 * sin(float(age) * 0.9))
		if age % 2 == 0 and not bool(p.get("charge_spark", false)):
			var th: Color = sim.fighters[int(p["owner"])].def.theme_color()
			fx.parts.append({"t": "chip", "p": n.position + Vector2(randf_range(-10, 10), randf_range(-10, 10)),
				"v": Vector2(-float(p["dir"]) * 80.0, randf_range(-40, 40)), "age": 0.0, "life": 0.3,
				"col": th * 1.8, "size": 8.0})
	for uid in proj_nodes.keys():
		if not alive.has(uid):
			proj_nodes[uid].queue_free()
			proj_nodes.erase(uid)

class OrbNode extends Node2D:
	var col := Color(1, 1, 1)
	var size := 40.0
	func _draw() -> void:
		draw_circle(Vector2.ZERO, size, Color(col.r, col.g, col.b, 0.35))
		draw_circle(Vector2.ZERO, size * 0.7, Color(col.r * 1.5, col.g * 1.5, col.b * 1.5, 0.8))
		draw_circle(Vector2.ZERO, size * 0.35, Color(3, 3, 3, 1))
		for i in range(6):
			var a := TAU * float(i) / 6.0
			draw_line(Vector2(cos(a), sin(a)) * size * 0.8, Vector2(cos(a), sin(a)) * size * 1.3, Color(col.r * 2, col.g * 2, col.b * 2, 0.8), 4.0)

func _make_projectile_node(p: Dictionary) -> Node2D:
	var owner: Fighter = sim.fighters[int(p["owner"])]
	var fxn := String(p["fx"])
	if bool(p.get("charge_spark", false)):
		if fxn != "" and owner.def.fx.has(fxn) and (owner.def.fx[fxn]["frames"] as Array).size() > 0:
			var sheet := Sprite2D.new()
			var sm := CanvasItemMaterial.new()
			sm.blend_mode = CanvasItemMaterial.BLEND_MODE_ADD
			sheet.material = sm
			return sheet
		var spark := ChargeSpark.new()
		spark.setup(owner.def.id, owner.def.theme_color(), float(p.get("ratio", 1.0)), int(p.get("dir", 1)))
		spark.scale = Vector2(lerpf(0.7, 1.35, float(p.get("ratio", 1.0))), lerpf(0.7, 1.35, float(p.get("ratio", 1.0))))
		return spark
	if fxn != "" and owner.def.fx.has(fxn) and (owner.def.fx[fxn]["frames"] as Array).size() > 0:
		var s := Sprite2D.new()
		var m := CanvasItemMaterial.new()
		m.blend_mode = CanvasItemMaterial.BLEND_MODE_MIX
		s.material = m
		return s
	var o := OrbNode.new()
	o.col = owner.def.theme_color()
	o.size = float(p["w"]) * 0.5
	var mm := CanvasItemMaterial.new()
	mm.blend_mode = CanvasItemMaterial.BLEND_MODE_ADD
	o.material = mm
	return o

# ---------------------------------------------------------------------------------------------
func _stage_punch(col: Color, power: float) -> void:
	if stage != null:
		stage.punch(power, col)

func _ko_cutin(winner: int, perfect: bool, hits: int) -> void:
	if hud == null or winner < 0 or winner >= sim.fighters.size():
		return
	var f: Fighter = sim.fighters[winner]
	var sub := ""
	if perfect:
		sub = "PERFECT"
	elif hits >= 3:
		sub = "%d HITS" % hits
	hud.begin_cutin(winner, "K.O.", f.def.display, f.def.theme_color() * 2.2, 0.95, sub)

func _drama(kind: String, who: int, ticks: int, aim: int, dirn: int) -> void:
	drama_kind = kind
	drama_idx = clampi(who, 0, 1)
	drama_total = maxi(ticks, 8)
	drama_timer = drama_total
	drama_aim = aim
	drama_dir = dirn if dirn != 0 else 1

func _punch_time(scale: float, ms: int) -> void:
	if Engine.time_scale < DevTune.speed * 0.5:
		return
	Engine.time_scale = DevTune.scaled(scale)
	slowmo_until = Time.get_ticks_msec() + int(float(ms) / maxf(scale, 0.2))

func _wp(e: Dictionary) -> Vector2:
	return Vector2(float(e.get("x", 0.0)), -float(e.get("y", 0.0)))

func _chase_ball(f: Fighter, fit: Dictionary) -> Vector2:
	return Vector2(f.px() + float(fit["x"]) * float(f.facing), -f.py() - float(fit["y"]))

func _play_clip_sound(e: Dictionary, clip: String) -> void:
	var path := String(e.get("sound", ""))
	if sim != null:
		var idx := int(e.get("idx", 0))
		if idx >= 0 and idx < sim.fighters.size():
			var f: Fighter = sim.fighters[idx]
			if path == "" and f.move != null:
				path = String(f.move.get("sound", ""))
				if clip == "":
					clip = String(f.move.get("clip", ""))
			if path == "" and clip != "":
				path = f.def.clip_sound(clip)
	if path != "" and sfx != null:
		sfx.play_file(path)

func _on_event_backdrop(e: Dictionary) -> void:
	var t := String(e["type"])
	match t:
		"hit":
			var big := bool(e.get("big", false))
			fx.spark(_wp(e), big, Color(1.5, 1.15, 0.75), int(e.get("dir", 1)))
		"block":
			fx.spark(_wp(e), false, Color(0.65, 0.82, 1.15), int(e.get("dir", 1)))
		_:
			pass

func _on_event(e: Dictionary) -> void:
	if menu_backdrop:
		_on_event_backdrop(e)
		return
	var t := String(e["type"])
	match t:
		"hit":
			var big := bool(e["big"])
			var col := Color(3.0, 2.4, 1.0)
			if bool(e["counter"]):
				col = Color(3.0, 0.8, 0.5)
				_drama("style", int(e["attacker"]), 12, 0, int(e.get("dir", 1)))
				shake = maxf(shake, 7.0)
				zoom_punch = maxf(zoom_punch, 0.04)
				flash_alpha = maxf(flash_alpha, 0.12)
				sfx.play("style", -6.0, 1.05)
			if String(e["tier"]) == "super" or String(e["tier"]) == "finisher" or String(e["tier"]) == "screen":
				col = Color(2.8, 0.8, 3.0)
			fx.spark(_wp(e), big, col, int(e["dir"]))
			if blood != null:
				blood.on_hit(e)
			if bool(e.get("rehit", false)):
				fx.juggle_burst(_wp(e), int(e.get("juggle", 1)), int(e.get("dir", 1)))
			var feel := String(e.get("feel", "heavy" if big else "light"))
			var hit_sfx := "hit_light"
			match feel:
				"medium":
					hit_sfx = "hit_medium"
				"heavy":
					hit_sfx = "hit_heavy"
				"kick":
					hit_sfx = "hit_kick"
				"special":
					hit_sfx = "hit_special"
				"super", "finisher", "screen":
					hit_sfx = "hit_super"
				_:
					hit_sfx = "hit_light"
			sfx.play(hit_sfx, 0.0 if big else -3.0)
			if bool(e["kd"]):
				sfx.play("slam", -8.0)
			shake = maxf(shake, 14.0 if big else 5.0)
			if big:
				zoom_punch = maxf(zoom_punch, 0.05)
			if String(e["tier"]) == "finisher" or String(e["tier"]) == "screen":
				shake = 36.0
				flash_alpha = 0.5
			if String(e["tier"]) == "super" or String(e["tier"]) == "finisher" or String(e["tier"]) == "screen":
				var thh: Color = sim.fighters[int(e["attacker"])].def.theme_color() * 2.2
				_stage_punch(thh, 0.7)
			var hclip := String(e.get("clip", ""))
			if hclip == "house_of_many_faces":
				fx.house_corridor(_wp(e), int(e.get("dir", 1)))
			elif hclip == "dread_constellation":
				fx.constellation_burst(_wp(e), int(e.get("dir", 1)))
		"block":
			fx.block_spark(_wp(e), bool(e["heavy"]))
			sfx.play("block_heavy" if bool(e["heavy"]) else "block_light", -2.0)
			shake = maxf(shake, 4.0)
		"parry":
			fx.parry_burst(_wp(e), bool(e["perfect"]))
			sfx.play("parry", 0.0)
			shake = maxf(shake, 8.0)
			if bool(e["perfect"]):
				flash_alpha = 0.35
		"grab":
			fx.dust(Vector2(float(e["x"]), 0.0), 6, true)
			sfx.play("whoosh", -4.0)
			shake = maxf(shake, 5.0)
		"throw_break":
			fx.dust(Vector2(float(e["x"]), 0.0), 8, true)
			sfx.play("parry", -4.0)
			shake = maxf(shake, 6.0)
		"throw":
			fx.dust(Vector2(float(e["x"]), 0.0), 8, true)
			sfx.play("slam", -6.0)
			shake = maxf(shake, 18.0)
			zoom_punch = maxf(zoom_punch, 0.1)
			flash_alpha = maxf(flash_alpha, 0.22)
			_play_clip_sound(e, "throw")
		"got_em":
			sfx.play("slam", -2.0, 1.15)
			shake = maxf(shake, 11.0)
			zoom_punch = maxf(zoom_punch, 0.06)
			flash_alpha = maxf(flash_alpha, 0.18)
		"throw_hold":
			throw_cam_total = maxi(int(e.get("ticks", 40)), 24)
			throw_cam_timer = throw_cam_total
			throw_cam_idx = int(e.get("idx", 0))
			Engine.time_scale = DevTune.scaled(0.62)
			slowmo_until = Time.get_ticks_msec() + int(320.0 / maxf(Engine.time_scale, 0.01))
			var thc: Color = sim.fighters[throw_cam_idx].def.theme_color() * 2.0
			fx.burst_ring(_wp(e) + Vector2(0, -90), thc, 160.0)
		"land":
			if blood != null:
				blood.on_land(e)
			fx.dust(Vector2(float(e["x"]), 0.0), 10 if bool(e["hard"]) else 5, bool(e["hard"]))
			sfx.play("land", -9.0 if not bool(e["hard"]) else -3.0)
			_play_clip_sound(e, "jump")
		"dash":
			fx.dust(Vector2(float(e["x"]), 0.0), 6)
			sfx.play("whoosh", -8.0)
			_play_clip_sound(e, "dash")
		"vo_attack":
			_play_clip_sound(e, String(e.get("clip", "")))
		"teleport":
			var th: Color = sim.fighters[int(e["idx"])].def.theme_color() * 2.2
			fx.column(Vector2(float(e["x0"]), 0.0), th)
			fx.column(Vector2(float(e["x1"]), 0.0), th)
			fx.burst_ring(Vector2(float(e["x1"]), -150.0), th, 200.0)
			sfx.play("teleport", -2.0)
		"exchange":
			var thex: Color = sim.fighters[int(e["idx"])].def.theme_color() * 2.4
			fx.column(Vector2(float(e["x0"]), 0.0), thex)
			fx.column(Vector2(float(e["x1"]), 0.0), thex)
			fx.burst_ring(Vector2(float(e["x1"]), -150.0), thex, 240.0)
			sfx.play("teleport", 0.0, 1.25)
			shake = maxf(shake, 7.0)
		"chase":
			var chaser: Fighter = sim.fighters[int(e["idx"])]
			var chased: Fighter = sim.fighters[1 - int(e["idx"])]
			var chase_aim := Vector2(chased.px() - chaser.px(), -(chased.py() - chaser.py()))
			if chase_aim.length() < 12.0:
				chase_aim = Vector2(float(chaser.facing), -0.2)
			var thch: Color = chaser.def.theme_color() * 2.6
			var cfit: Dictionary = chaser.def.chase_fit()
			var cball := _chase_ball(chaser, cfit)
			var cscale := float(cfit["radius"]) / 96.0
			fx.flight_aura(cball, chase_aim, thch, cscale)
			fx.flight_aura(cball, chase_aim, Color(3, 3, 3), cscale)
			sfx.play("whoosh", -6.0, 1.05)
			shake = maxf(shake, 3.0)
		"air_dash":
			fx.dust(Vector2(float(e["x"]), 0.0), 5)
			sfx.play("whoosh", -6.0, 1.15)
			_play_clip_sound(e, "dash")
		"reflect":
			fx.parry_burst(_wp(e), false)
			sfx.play("parry", -4.0, 1.2)
			shake = maxf(shake, 6.0)
		"wall_bounce":
			fx.dust(Vector2(float(e["x"]), 0.0), 10, true)
			sfx.play("slam", -4.0)
			shake = maxf(shake, 10.0)
		"ripple":
			var thr: Color = sim.fighters[int(e["idx"])].def.theme_color() * 2.6
			fx.bubble(_wp(e) + Vector2(0, -120), thr)
			fx.burst_ring(_wp(e) + Vector2(0, -120), thr, 280.0)
			sfx.play("whoosh", -4.0, 0.85)
			shake = maxf(shake, 4.0)
		"surge":
			var thsu: Color = sim.fighters[int(e["idx"])].def.theme_color() * 2.6
			fx.burst_ring(_wp(e) + Vector2(0, -140), thsu, 320.0)
			fx.speed_lines(_wp(e) + Vector2(0, -160), thsu, 0.6)
			sfx.play("super", -4.0, 1.4)
			flash_alpha = 0.4 if bool(e["break"]) else 0.22
			shake = 12.0 if bool(e["break"]) else 7.0
		"launch_fx":
			fx.dust(Vector2(float(e["x"]), 0.0), 6)
			sfx.play("whoosh", -3.0, 1.2)
		"super":
			var th2: Color = sim.fighters[int(e["idx"])].def.theme_color() * 2.4
			super_idx = int(e["idx"])
			super_total = 40 if String(e["tier"]) == "super" else 58
			super_timer = super_total
			fx.speed_lines(_wp(e) + Vector2(0, -170), th2, 0.7)
			fx.burst_ring(_wp(e) + Vector2(0, -150), th2, 340.0)
			sfx.play("super", 0.0)
			_play_clip_sound(e, "")
			shake = 10.0
			if hud != null:
				var tag := "SCREEN" if String(e["tier"]) == "screen" else ("FINISHER" if String(e["tier"]) == "finisher" else "SUPER")
				hud.begin_cutin(int(e["idx"]), tag, String(e.get("name", "")), th2, 0.65)
			_stage_punch(th2, 0.55)
		"identity_super":
			var clip_id := String(e.get("clip", ""))
			var idir := int(e.get("dir", 1))
			if clip_id == "house_of_many_faces":
				fx.house_corridor(_wp(e), idir)
				shake = maxf(shake, 16.0)
				flash_alpha = maxf(flash_alpha, 0.28)
			elif clip_id == "dread_constellation":
				fx.constellation_burst(_wp(e), idir)
				shake = maxf(shake, 11.0)
		"buff":
			var th3: Color = sim.fighters[int(e["idx"])].def.theme_color() * 2.2
			fx.burst_ring(_wp(e) + Vector2(0, -140), th3, 260.0)
			fx.column(_wp(e), th3, 380.0)
			sfx.play("super", -6.0, 1.3)
		"buff_end":
			var thx: Color = sim.fighters[int(e["idx"])].def.theme_color() * 1.8
			fx.buff_fade(_wp(e), thx)
			sfx.play("whoosh", -12.0, 0.7)
		"form":
			var fi := int(e["idx"])
			if fi >= 0 and fi < views.size() and views[fi] != null:
				views[fi].remake_palette()
			var thf: Color = sim.fighters[fi].def.theme_color() * 2.3
			fx.burst_ring(_wp(e) + Vector2(0, -140), thf, 300.0)
			sfx.play("super", -8.0, 1.15)
		"proj_spawn":
			sfx.play("proj", -3.0)
			var th4: Color = sim.fighters[int(e["idx"])].def.theme_color() * 2.0
			fx.burst_ring(_wp(e) + Vector2(float(sim.fighters[int(e["idx"])].facing) * 90.0, 0), th4, 150.0)
		"proj_end":
			if bool(e["hit"]):
				var th5: Color = sim.fighters[int(e["owner"])].def.theme_color() * 2.4
				if String(e.get("fx", "")) == "charge_heavy":
					fx.charge_burst(_wp(e), th5, 0, int(sim.fighters[int(e["owner"])].facing), 0.45, ChargeFx.shape_for(sim.fighters[int(e["owner"])].def.id))
				else:
					fx.spark(_wp(e), true, th5, 1)
		"clash":
			if bool(e.get("chase", false)):
				fx.sonic_boom(_wp(e))
				fx.spark(_wp(e), true, Color(2.2, 2.45, 2.7), 1)
				sfx.play("slam", 3.0, 0.62)
				sfx.play("whoosh", 2.0, 0.42)
				shake = maxf(shake, 18.0)
				zoom_punch = maxf(zoom_punch, 0.09)
				flash_alpha = maxf(flash_alpha, 0.28)
				_stage_punch(Color(1.7, 1.9, 2.3), 0.7)
			else:
				fx.spark(_wp(e), true, Color(2.6, 2.6, 3.0), 1)
				fx.burst_ring(_wp(e), Color(2.4, 2.5, 3.0), 280.0)
				sfx.play("super", -4.0, 0.9)
				shake = maxf(shake, 8.0)
				zoom_punch = maxf(zoom_punch, 0.05)
				flash_alpha = maxf(flash_alpha, 0.14)
				_stage_punch(Color(1.6, 1.7, 2.2), 0.35)
		"round_intro":
			if blood != null:
				blood.reset()
			sfx.play("round", -3.0)
		"vo_intro":
			_play_clip_sound(e, "intro")
		"fight":
			sfx.play("fight", -2.0)
		"mode_next":
			if hud != null:
				var wave := int(e.get("wave", 0))
				var who := String(e.get("name", "next"))
				hud.mode_label = "WAVE %d  ·  %s" % [wave + 1, who.to_upper()]
				hud.banner(who.to_upper(), Color(1.0, 0.86, 0.45), 1.1, 90, 220.0)
		"ko_hit":
			if blood != null:
				blood.on_ko(e)
			Engine.time_scale = DevTune.scaled(0.28)
			slowmo_until = Time.get_ticks_msec() + 1500
			sfx.play("ko", 0.0)
			flash_alpha = 0.7
			shake = 40.0
			zoom_punch = 0.12
			var killer := int(e.get("attacker", -1))
			_ko_cutin(killer, bool(e.get("perfect", false)), int(e.get("hits", 0)))
			if killer >= 0:
				_stage_punch(sim.fighters[killer].def.theme_color() * 2.4, 0.65)
		"boss_entrance":
			var bi := int(e.get("idx", 1))
			var bf: Fighter = sim.fighters[bi]
			var thb: Color = bf.def.theme_color() * 2.4
			super_idx = bi
			super_total = 54
			super_timer = super_total
			fx.speed_lines(Vector2(bf.px(), -bf.py() - 170.0), thb, 0.8)
			fx.burst_ring(Vector2(bf.px(), -bf.py() - 150.0), thb, 380.0)
			sfx.play("super", 0.0, 0.85)
			shake = 12.0
			flash_alpha = 0.4
			if hud != null:
				hud.begin_cutin(bi, "BOSS", bf.def.display, thb, 0.85, CpuBrain.name_for(CpuBrain.GOD_INDEX))
				hud.banner("BOSS", thb, 1.2, 160, 430.0)
			_stage_punch(thb, 0.55)
			_punch_time(0.72, 280)
		"combo_end":
			var chits := int(e.get("hits", 0))
			if chits >= 20:
				var savage := chits >= 22
				zoom_punch = maxf(zoom_punch, 0.07 if savage else 0.04)
				shake = maxf(shake, 7.0 if savage else 4.0)
				flash_alpha = maxf(flash_alpha, 0.12 if savage else 0.06)
				sfx.play("style", -8.0, 0.95)
				if chits >= 30:
					_punch_time(0.88, 90)
				if savage:
					var ci := int(e.get("idx", 0))
					_stage_punch(sim.fighters[ci].def.theme_color() * 2.2, 0.4)
		"blast_ko":
			sfx.play("ko", -4.0, 1.1)
			shake = maxf(shake, 14.0)
			flash_alpha = maxf(flash_alpha, 0.28)
			fx.spark(_wp(e), true, Color(3.0, 0.6, 1.2), 1)
		"item_get":
			sfx.play("style", -10.0, 1.2)
		"item_boom":
			sfx.play("hit_heavy", -6.0, 0.7)
			shake = maxf(shake, 8.0)
			fx.spark(_wp(e), true, Color(2.4, 0.6, 0.2), 1)
		"ko":
			if bool(e["time_out"]):
				sfx.play("ko", -6.0, 0.8)
				var tw := int(e.get("winner", -1))
				if tw >= 0:
					_ko_cutin(tw, bool(e.get("perfect", false)), 0)
		"whiff":
			sfx.play("whoosh", -10.0, 0.8)
		"heavy_cock":
			sfx.play("charge", -8.0, 0.9)
		"heavy_charge":
			if int(e.get("level", 0)) % 24 == 0:
				sfx.play("charge", -14.0, 0.8 + 0.5 * float(e.get("level", 0)) / float(maxi(int(e.get("full", 120)), 1)))
		"heavy_release":
			var thr: Color = sim.fighters[int(e["idx"])].def.theme_color() * 2.4
			var aim_r := int(e.get("aim", 0))
			var full_r := bool(e.get("full", false))
			var ratio_r := float(e.get("ratio", 1.0 if full_r else 0.2))
			fx.charge_burst(_wp(e), thr, aim_r, int(e.get("dir", 1)), ratio_r, ChargeFx.shape_for(sim.fighters[int(e["idx"])].def.id))
			if full_r or ratio_r >= 0.85:
				_drama("release", int(e["idx"]), 28, aim_r, int(e.get("dir", 1)))
				shake = maxf(shake, 16.0)
				zoom_punch = maxf(zoom_punch, 0.14)
				flash_alpha = maxf(flash_alpha, 0.34)
				sfx.play("super", -2.0, 1.15)
				_punch_time(0.72, 220)
				_stage_punch(thr, 0.55)
			else:
				sfx.play("whoosh", -6.0, 1.05)
				drama_timer = 0
		"guard_break":
			var thg: Color = sim.fighters[int(e.get("attacker", 0))].def.theme_color() * 2.5
			var aim_g := int(e.get("aim", 0))
			fx.guard_shatter(_wp(e), thg, aim_g)
			_drama("fly", int(e["idx"]), 42, aim_g, int(e.get("dir", 1)))
			shake = maxf(shake, 24.0)
			zoom_punch = maxf(zoom_punch, 0.16)
			flash_alpha = maxf(flash_alpha, 0.42)
			sfx.play("slam", -1.0, 0.85)
			sfx.play("block_heavy", -4.0, 0.7)
		"charge":
			var thc: Color = sim.fighters[int(e["idx"])].def.theme_color() * 2.0
			fx.charge_fx(_wp(e), thc, int(e["level"]))
			sfx.play("charge", -12.0, 1.0 + 0.12 * float(int(e["level"])))
		"charge_bar":
			var thb: Color = sim.fighters[int(e["idx"])].def.theme_color() * 2.6
			fx.bar_flash(_wp(e), thb, int(e["level"]))
			sfx.play("charge_bar", -3.0, 1.0 + 0.1 * float(int(e["level"])))
			shake = maxf(shake, 6.0)
		"nometer":
			sfx.play("denied", -6.0)
		"style":
			var ths: Color = sim.fighters[int(e["idx"])].def.theme_color() * 2.6
			var sdir := int(sim.fighters[int(e["idx"])].facing)
			fx.style_cut(_wp(e), ths, 0, sdir)
			_drama("style", int(e["idx"]), 22, 0, sdir)
			shake = maxf(shake, 8.0)
			zoom_punch = maxf(zoom_punch, 0.06)
			sfx.play("style", -4.0)
			_play_clip_sound(e, "")
		"style_follow":
			var thsf: Color = sim.fighters[int(e["idx"])].def.theme_color() * 2.8
			var step_n := int(e.get("step", 1))
			var fdir := int(e.get("dir", 1))
			fx.style_cut(_wp(e), thsf, step_n, fdir)
			_drama("style", int(e["idx"]), 18 + step_n * 4, step_n, fdir)
			shake = maxf(shake, 10.0 + float(step_n) * 3.0)
			zoom_punch = maxf(zoom_punch, 0.08 + float(step_n) * 0.02)
			flash_alpha = maxf(flash_alpha, 0.16 + float(step_n) * 0.05)
			sfx.play("style", -2.0, 1.05 + float(step_n) * 0.08)
			_punch_time(0.78, 160)
			_play_clip_sound(e, "")
		"chain":
			var thx: Color = sim.fighters[int(e["idx"])].def.theme_color() * 2.0
			fx.chain_pop(_wp(e) + Vector2(float(sim.fighters[int(e["idx"])].facing) * 70.0, -150.0), thx, int(e["depth"]))
			sfx.play("chain", -9.0, 1.0 + 0.08 * float(int(e["depth"])))
		"run_dust":
			fx.run_dust(Vector2(float(e["x"]), 0.0), int(e["dir"]))

# ---------------------------------------------------------------------------------------------
func _unhandled_input(ev: InputEvent) -> void:
	if menu_backdrop:
		return
	# Start / B come through InputHub as menu_action so they are not double-handled here.
	if ev is InputEventMouseButton and ev.pressed and hud != null and hud.show_moves:
		if ev.button_index == MOUSE_BUTTON_WHEEL_UP:
			hud.scroll_moves(-1)
			return
		if ev.button_index == MOUSE_BUTTON_WHEEL_DOWN:
			hud.scroll_moves(1)
			return
	if not (ev is InputEventKey) or not ev.pressed or ev.echo:
		return
	match ev.keycode:
		KEY_TAB:
			hud.toggle_moves()
		KEY_F1:
			show_debug = not show_debug
		KEY_F2:
			p2_mode_idx = (p2_mode_idx + 1) % p2_modes.size()
			_apply_p2_mode()
		KEY_F3:
			sim.reset_positions()
		KEY_F4:
			sim.infinite_meter = not sim.infinite_meter
		KEY_F5:
			sim.training = not sim.training
			sim.infinite_time = sim.training
			hud.show_help = true
		KEY_F6:
			hud.show_help = not hud.show_help
		KEY_F7:
			_forget_ghost()

func _apply_p2_mode() -> void:
	var m := String(p2_modes[p2_mode_idx])
	if m == "HUMAN":
		brains[1] = null
		hud.cpu_flags[1] = false
		hud.mode_label = "P2: HUMAN"
		return
	if brains[1] == null:
		brains[1] = CpuBrain.new(randi())
	hud.cpu_flags[1] = true
	brains[1].queue.clear()
	brains[1].plan.clear()
	brains[1].ghost_wait = 0
	brains[1].ghost_link = false
	brains[1].ghost_burst = false
	brains[1].ghost_prev = ""
	match m:
		"CPU":
			if CpuBrain.is_trained(brains[1].level):
				_arm_trained(brains[1])
				_label_ghost()
			else:
				brains[1].mode = 1
				hud.mode_label = "P2: CPU"
		"GHOST":
			_arm_trained(brains[1])
			_label_ghost()
		"STAND":
			brains[1].mode = 2
			hud.mode_label = "P2: STAND"
		"CROUCH":
			brains[1].mode = 3
			hud.mode_label = "P2: CROUCH"
		"BLOCK":
			brains[1].mode = 4
			hud.mode_label = "P2: BLOCK"

func _arm_trained(brain: CpuBrain) -> void:
	if brain == null:
		return
	brain.mode = 5
	brain.ghost = StyleGhost.for_player()
	brain.ghost_wait = 0
	brain.ghost_link = false
	brain.ghost_burst = false
	brain.ghost_prev = ""
	brain.ghost_pulse = false
	brain.ghost_air_n = 0
	brain.queue.clear()
	brain.plan.clear()

func _label_ghost() -> void:
	if hud == null:
		return
	var trained := brains[1] != null and CpuBrain.is_trained(brains[1].level)
	hud.mode_label = "P2: %s  SPARRING" % ("TRAINED" if trained else "GHOST")

func _forget_ghost() -> void:
	if sim == null:
		return
	var m := String(p2_modes[p2_mode_idx])
	if m != "GHOST" and not (brains[1] != null and (brains[1].mode == 5 or CpuBrain.is_trained(brains[1].level))):
		return
	var g := StyleGhost.for_player()
	if g != null:
		g.wipe()
	if brains[1] != null:
		brains[1].ghost = g
		brains[1].queue.clear()
		brains[1].ghost_wait = 0
		brains[1].ghost_prev = ""
	_label_ghost()

## Human commits land in that character's habit file. The ghost reads its own character.
func _watch_style() -> void:
	if sim == null or demo or menu_backdrop:
		return
	if net != null and net.live:
		return
	if sim.phase != MatchSim.PH_FIGHT:
		return
	for i in range(2):
		var f: Fighter = sim.fighters[i]
		if brains[i] != null or not human[i]:
			style_prev[i] = f.state
			style_eating[i] = false
			continue
		var o: Fighter = sim.fighters[1 - i]
		var profile := StyleGhost.for_fighter(f)
		if profile == null:
			style_prev[i] = f.state
			continue
		var prev := int(style_prev[i])
		var surged := false
		for e in sim.events:
			if String(e.get("type", "")) == "surge" and int(e.get("idx", -1)) == i and bool(e.get("break", false)):
				surged = true
		if surged:
			StyleGhost.record(f, StyleGhost.situation(f, o, Fighter.S_HIT), "surge", StyleGhost.weight_of("surge"))
			style_eating[i] = false
		elif style_eating[i] and (prev == Fighter.S_HIT or prev == Fighter.S_FALL) and f.state != Fighter.S_HIT and f.state != Fighter.S_FALL:
			StyleGhost.record(f, StyleGhost.situation(f, o, Fighter.S_HIT), "eat", StyleGhost.weight_of("eat"))
			style_eating[i] = false
		if (f.state == Fighter.S_HIT or f.state == Fighter.S_FALL) and prev != Fighter.S_HIT and prev != Fighter.S_FALL:
			style_eating[i] = true
		StyleGhost.observe(f, o, prev)
		if f.state == Fighter.S_ATTACK and f.state_tick == 0 and StyleGhost.is_charge_heavy(f) and style_arm[i] == "":
			style_arm[i] = String(f.move.get("slot", ""))
			style_arm_key[i] = StyleGhost.situation(f, o, prev if prev >= 0 else f.state)
		for e in sim.events:
			if String(e.get("type", "")) != "heavy_release" or int(e.get("idx", -1)) != i:
				continue
			if style_arm[i] == "":
				continue
			var held := bool(e.get("full", false)) or float(e.get("ratio", 0.0)) >= 0.18
			var prefix := "n:"
			if held:
				prefix = "h:"
			var act: String = prefix + String(style_arm[i])
			StyleGhost.record(f, style_arm_key[i], act, 8 if held else 4)
			style_arm[i] = ""
			style_arm_key[i] = ""
		if style_arm[i] != "" and f.state != Fighter.S_ATTACK:
			StyleGhost.record(f, style_arm_key[i], "n:" + style_arm[i], 4)
			style_arm[i] = ""
			style_arm_key[i] = ""
		# One pause per time you settle, so standing in training does not drown the buttons.
		# Holding a walk keeps counting, because approach is the habit.
		if f.state == Fighter.S_IDLE and f.state_tick == 18:
			StyleGhost.record(f, StyleGhost.situation(f, o, f.state), "wait", 1)
		elif f.state == Fighter.S_WALK and f.state_tick > 0 and f.state_tick % 20 == 0:
			StyleGhost.record(f, StyleGhost.situation(f, o, f.state), StyleGhost.action_of(f), 1)
		style_prev[i] = f.state
	if sim.tick % 30 == 0 and (String(p2_modes[p2_mode_idx]) == "GHOST" or (brains[1] != null and brains[1].mode == 5)):
		_label_ghost()

func _exit_tree() -> void:
	StyleGhost.flush_all()
