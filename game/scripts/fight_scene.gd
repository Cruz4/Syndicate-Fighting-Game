class_name FightScene
extends Node2D
## One match: owns the sim, feeds it inputs at 60 Hz, renders it, and turns sim events into
## sparks / sound / camera moves.
const VoiceScript := preload("res://scripts/view/voice.gd")
const PauseMenuScript := preload("res://scripts/view/pause_menu.gd")

signal exit_requested(rematch: bool)

var sim: MatchSim
var views: Array = []
var stage: Stage
var fx: FxLayer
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
var p2_modes := ["HUMAN", "CPU", "STAND", "CROUCH", "BLOCK"]
var p2_mode_idx := 1
var proj_nodes := {}

var cam_pos := Vector2.ZERO
var cam_zoom := 1.0
var shake := 0.0
var zoom_punch := 0.0
var super_timer := 0
var super_idx := 0
var super_total := 1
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
var net: NetPlay = null
var held := true
var cam_ready := false

func toggle_pause() -> void:
	if pause == null:
		return
	pause.toggle()

func start(id0: String, id1: String, p2_cpu: bool, sound: Sfx, p1_cpu: bool = false, alts: Array = [0, 0], cpu_level: float = 0.55) -> void:
	process_mode = Node.PROCESS_MODE_PAUSABLE
	sfx = sound
	voice = VoiceScript.new()
	voice.sfx = sound
	add_child(voice)
	pause = PauseMenuScript.new()
	add_child(pause)
	sim = MatchSim.new()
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
	if p1_cpu:
		brains[0] = CpuBrain.new(randi())
		brains[0].level = cpu_level
	if p2_cpu:
		brains[1] = CpuBrain.new(randi())
		brains[1].level = cpu_level
		p2_mode_idx = 1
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
	e.adjustment_contrast = 1.08
	e.adjustment_saturation = 1.12
	env.environment = e
	add_child(env)

	stage = Stage.new()
	add_child(stage)
	shadow_layer = ShadowLayer.new()
	shadow_layer.z_index = 5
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
	hud.mode_label = "P2: " + p2_modes[p2_mode_idx]
	snap_camera()
	held = true
	set_physics_process(false)
	set_process(false)
	sfx.play_music("battle")

func studio_refresh() -> void:
	for v in views:
		if v != null:
			v.remake_palette()

func snap_camera() -> void:
	if sim == null:
		return
	var f0: Fighter = sim.fighters[0]
	var f1: Fighter = sim.fighters[1]
	var mid := (f0.px() + f1.px()) * 0.5
	var dist := absf(f0.px() - f1.px())
	cam_zoom = clampf(1920.0 / (dist + 880.0), 0.85, 1.32)
	var half_view := 960.0 / cam_zoom
	var lim := maxf(0.0, MatchSim.STAGE_HALF + 420.0 - half_view)
	cam_pos.x = clampf(mid, -lim, lim)
	cam_pos.y = -(350.0 / cam_zoom) - maxf(f0.py(), f1.py()) * 0.28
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
	if cam != null:
		cam.enabled = true
		cam.make_current()
	if stage != null:
		stage.update_camera(cam_pos, cam_zoom)
	for v in views:
		v.refresh(0)

# ---------------------------------------------------------------------------------------------
class ShadowLayer extends Node2D:
	func _draw() -> void:
		var sc = get_parent()
		if sc == null or sc.sim == null:
			return
		for f in sc.sim.fighters:
			var h := float(f.py())
			var k := clampf(1.0 - h / 700.0, 0.25, 1.0)
			var pts := PackedVector2Array()
			for i in range(24):
				var a := TAU * float(i) / 24.0
				pts.append(Vector2(f.px() + cos(a) * 95.0 * k, 6.0 + sin(a) * 17.0 * k))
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
				"FALL", "DOWN", "WAKE", "KO", "WIN", "INTRO", "RUN", "CHARGE"]
			var label := "%s  %s  hs%d st%d" % [names[f.state], String(f.move["name"]) if f.move != null else "-", f.hitstop,
				f.hitstun if f.state == Fighter.S_HIT else f.blockstun]
			draw_string(ThemeDB.fallback_font, Vector2(f.px() - 100, 40), label, HORIZONTAL_ALIGNMENT_LEFT, 400, 22, Color(1, 1, 0.6))
		for p in scene.sim.projs:
			var w := float(p["w"])
			draw_rect(Rect2(float(p["x"]) / 100.0 - w * 0.5, -float(p["y"]) / 100.0 - w * 0.5, w, w), Color(1, 0.4, 1, 0.9), false, 3.0)

# ---------------------------------------------------------------------------------------------
func _input_for(i: int) -> int:
	var f: Fighter = sim.fighters[i]
	var o: Fighter = sim.fighters[1 - i]
	if brains[i] != null:
		return brains[i].next_input(f, o, sim)
	if demo and i == 0 and not demo_p1_script.is_empty():
		var k := sim.tick
		return int(demo_p1_script[k]) if k < demo_p1_script.size() else 0
	if net != null and net.live:
		return 0
	return Inp.sample(i + 1)

func _physics_process(delta: float) -> void:
	if sim == null or held:
		return
	var in0 := 0
	var in1 := 0
	if net != null and net.live:
		net.push_input(sim.tick, Inp.sample(1))
		var pair: Array = net.pair(sim.tick)
		in0 = int(pair[0])
		in1 = int(pair[1])
	else:
		in0 = _input_for(0)
		in1 = _input_for(1)
	sim.step(in0, in1)
	frame += 1
	if voice != null:
		voice.tick()
	for e in sim.events:
		_on_event(e)
		hud.on_event(e)
		if voice != null:
			voice.on_event(sim, e)
	if super_timer > 0:
		super_timer -= 1
	# aura for buffed fighters / effects
	for i in range(2):
		var f: Fighter = sim.fighters[i]
		if f.buff > 0 and frame % 4 == 0:
			fx.aura(Vector2(f.px(), -f.py() - 40.0), f.def.theme_color() * 1.8)
		_maybe_ghost(f)
	if slowmo_until > 0 and Time.get_ticks_msec() > slowmo_until:
		Engine.time_scale = 1.0
		slowmo_until = 0
	if demo:
		if shot_ticks.has(sim.tick):
			pending_shot = "shot_%04d" % sim.tick
		if quit_tick >= 0 and sim.tick >= quit_tick:
			Engine.time_scale = 1.0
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
	if cam != null:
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
		ov = 0.6 * clampf(float(super_timer) / float(super_total) * 1.4, 0.0, 1.0)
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
	var zt := clampf(1920.0 / (dist + 880.0), 0.85, 1.32)
	var focus := Vector2(mid, 0.0)
	if super_timer > 0:
		var sf: Fighter = sim.fighters[super_idx]
		zt = 1.45
		focus.x = lerpf(mid, sf.px(), 0.7)
	zt += zoom_punch
	var dt := clampf(delta, 0.0, 0.05)
	var k := 1.0 if not cam_ready else (1.0 - pow(0.0005, dt))
	cam_zoom = lerpf(cam_zoom, zt, k)
	var half_view := 960.0 / cam_zoom
	var lim := maxf(0.0, MatchSim.STAGE_HALF + 420.0 - half_view)
	var tx := clampf(focus.x, -lim, lim)
	var h := maxf(f0.py(), f1.py())
	var ty := -(350.0 / cam_zoom) - h * 0.28
	cam_pos.x = lerpf(cam_pos.x, tx, k)
	cam_pos.y = lerpf(cam_pos.y, ty, k)
	zoom_punch = maxf(0.0, zoom_punch - delta * 0.6)
	shake = maxf(0.0, shake - delta * 40.0)
	cam.position = cam_pos
	cam.zoom = Vector2(cam_zoom, cam_zoom)
	cam.offset = Vector2(randf_range(-1, 1), randf_range(-1, 1)) * shake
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
		if n is Sprite2D:
			var fr: Array = sim.fighters[int(p["owner"])].def.fx[String(p["fx"])]["frames"]
			var idx := (age / 3) % fr.size()
			n.texture = FighterDef.load_tex(String(fr[idx]))
			n.flip_h = int(p["dir"]) < 0
			n.scale = Vector2(0.75, 0.75) * (1.3 if String(p["tier"]) != "regular" else 1.0)
		else:
			n.rotation += 0.3
			n.scale = Vector2.ONE * (1.0 + 0.1 * sin(float(age) * 0.9))
		if age % 2 == 0:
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
func _wp(e: Dictionary) -> Vector2:
	return Vector2(float(e.get("x", 0.0)), -float(e.get("y", 0.0)))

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

func _on_event(e: Dictionary) -> void:
	var t := String(e["type"])
	match t:
		"hit":
			var big := bool(e["big"])
			var col := Color(3.0, 2.4, 1.0)
			if bool(e["counter"]):
				col = Color(3.0, 0.8, 0.5)
			if String(e["tier"]) == "super" or String(e["tier"]) == "finisher":
				col = Color(2.8, 0.8, 3.0)
			fx.spark(_wp(e), big, col, int(e["dir"]))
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
				"super", "finisher":
					hit_sfx = "hit_super"
				_:
					hit_sfx = "hit_light"
			sfx.play(hit_sfx, 0.0 if big else -3.0)
			if bool(e["kd"]):
				sfx.play("slam", -8.0)
			shake = maxf(shake, 14.0 if big else 5.0)
			if big:
				zoom_punch = maxf(zoom_punch, 0.05)
			if String(e["tier"]) == "finisher":
				shake = 36.0
				flash_alpha = 0.5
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
		"land":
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
			var thch: Color = sim.fighters[int(e["idx"])].def.theme_color() * 2.2
			fx.speed_lines(_wp(e) + Vector2(0, -120), thch, 0.45)
			fx.dust(Vector2(float(e["x"]), 0.0), 8)
			sfx.play("whoosh", -2.0, 1.35)
			shake = maxf(shake, 5.0)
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
		"buff":
			var th3: Color = sim.fighters[int(e["idx"])].def.theme_color() * 2.2
			fx.burst_ring(_wp(e) + Vector2(0, -140), th3, 260.0)
			sfx.play("super", -6.0, 1.3)
		"proj_spawn":
			sfx.play("proj", -3.0)
			var th4: Color = sim.fighters[int(e["idx"])].def.theme_color() * 2.0
			fx.burst_ring(_wp(e) + Vector2(float(sim.fighters[int(e["idx"])].facing) * 90.0, 0), th4, 150.0)
		"proj_end":
			if bool(e["hit"]):
				var th5: Color = sim.fighters[int(e["owner"])].def.theme_color() * 2.4
				fx.spark(_wp(e), true, th5, 1)
		"clash":
			fx.spark(_wp(e), true, Color(2.6, 2.6, 3.0), 1)
			fx.burst_ring(_wp(e), Color(2.4, 2.5, 3.0), 280.0)
			sfx.play("block", -1.0, 0.7)
			shake = maxf(shake, 8.0)
		"round_intro":
			sfx.play("round", -3.0)
		"vo_intro":
			_play_clip_sound(e, "intro")
		"fight":
			sfx.play("fight", -2.0)
		"ko_hit":
			Engine.time_scale = 0.28
			slowmo_until = Time.get_ticks_msec() + 1500
			sfx.play("ko", 0.0)
			flash_alpha = 0.7
			shake = 40.0
			zoom_punch = 0.12
		"ko":
			if bool(e["time_out"]):
				sfx.play("ko", -6.0, 0.8)
		"whiff":
			sfx.play("whoosh", -10.0, 0.8)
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
			# no freeze, slow-down or camera zoom: the Y move just goes
			fx.burst_ring(_wp(e) + Vector2(0, -150), ths, 220.0)
			sfx.play("style", -4.0)
			_play_clip_sound(e, "")
		"chain":
			var thx: Color = sim.fighters[int(e["idx"])].def.theme_color() * 2.0
			fx.chain_pop(_wp(e) + Vector2(float(sim.fighters[int(e["idx"])].facing) * 70.0, -150.0), thx, int(e["depth"]))
			sfx.play("chain", -9.0, 1.0 + 0.08 * float(int(e["depth"])))
		"run_dust":
			fx.run_dust(Vector2(float(e["x"]), 0.0), int(e["dir"]))

# ---------------------------------------------------------------------------------------------
func _unhandled_input(ev: InputEvent) -> void:
	# Start / B come through InputHub as menu_action so they are not double-handled here.
	if not (ev is InputEventKey) or not ev.pressed or ev.echo:
		return
	match ev.keycode:
		KEY_TAB:
			hud.show_moves = not hud.show_moves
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

func _apply_p2_mode() -> void:
	var m := String(p2_modes[p2_mode_idx])
	hud.mode_label = "P2: " + m
	if m == "HUMAN":
		brains[1] = null
		hud.cpu_flags[1] = false
		return
	if brains[1] == null:
		brains[1] = CpuBrain.new(randi())
	hud.cpu_flags[1] = true
	match m:
		"CPU": brains[1].mode = 1
		"STAND": brains[1].mode = 2
		"CROUCH": brains[1].mode = 3
		"BLOCK": brains[1].mode = 4
