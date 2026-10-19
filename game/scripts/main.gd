extends Node
## Scene manager: character select <-> fight.  Command-line (after `--`):
const LoadingScreenScript := preload("res://scripts/view/loading_screen.gd")
const StudioGateScript := preload("res://scripts/view/studio_gate.gd")
##   --demo=<id0>,<id1>      CPU vs CPU
##   --shots=120,400,900     save screenshots at those sim ticks
##   --shotdir=<abs path>    where screenshots go
##   --quit=<tick>           quit at that sim tick
##   --select-shot           screenshot the select screen then quit
##   --script=<name>         scripted P1 input (see _demo_script)

var sfx: Sfx
var select: SelectScreen
var fight: FightScene
var hub: InputHub
var menu: StartMenu
var net: NetPlay
var args := {}
var arcade := false
var arcade_queue: Array = []
var arcade_i := 0
var arcade_p1 := ""
var arcade_alt := 0
var arcade_level := 0.32
var booting := false
var last_select_mode := "versus"
var studio_ui: CanvasLayer

func _ready() -> void:
	Inp.setup()
	hub = InputHub.new()
	add_child(hub)
	hub.menu_action.connect(_on_menu)
	for a in OS.get_cmdline_user_args():
		var kv := a.trim_prefix("--").split("=", true, 1)
		args[kv[0]] = kv[1] if kv.size() > 1 else "1"
	sfx = Sfx.new()
	add_child(sfx)
	studio_ui = StudioGateScript.new()
	studio_ui.name = "StudioGate"
	add_child(studio_ui)
	net = NetPlay.new()
	net.name = "NetPlay"
	add_child(net)
	net.linked.connect(_on_net_linked)
	net.dropped.connect(_on_net_dropped)
	net.fight_go.connect(_on_net_fight)
	if args.has("demo"):
		var p := String(args["demo"]).split(",")
		_start_fight(p[0], p[1] if p.size() > 1 else p[0], true, true, [int(args.get("alt0", "0")), int(args.get("alt1", "0"))])
	elif args.has("altsheet"):
		await _alt_sheet()
	elif args.has("select-shot"):
		_show_select("versus")
		await get_tree().create_timer(0.6).timeout
		await RenderingServer.frame_post_draw
		var dir := String(args.get("shotdir", "user://shots"))
		DirAccess.make_dir_recursive_absolute(dir)
		get_viewport().get_texture().get_image().save_png(dir.path_join("select.png"))
		get_tree().quit()
	else:
		_show_menu()

## QA: every fighter x every alt, idle (and optionally a clip via --clip=<name>), saved as altsheet_<n>.png
func _alt_sheet() -> void:
	var ids := FighterDef.roster_ids()
	var clip := String(args.get("clip", "idle"))
	var cel := int(args.get("cel", "0"))
	var root := Node2D.new()
	add_child(root)
	var bg := ColorRect.new()
	bg.color = Color(0.12, 0.13, 0.17)
	bg.size = Vector2(1920, 1080)
	root.add_child(bg)
	var per := 4
	for i in range(ids.size()):
		var d := FighterDef.load_by_id(ids[i])
		var row := i % per
		var page := i / per
		if page != int(args.get("page", "0")):
			continue
		for a in range(Palettes.COUNT):
			var sp := Sprite2D.new()
			sp.centered = false
			sp.offset = Vector2(-256, -430)
			sp.texture = d.texture(clip if d.clips.has(clip) else "idle", cel)
			var k := 0.62 * d.scale
			sp.scale = Vector2(k, k)
			sp.position = Vector2(260 + a * 460, 250 + row * 260)
			sp.material = Palettes.make_material(a, ids[i])
			root.add_child(sp)
			var lb := Label.new()
			lb.text = "%s / %s" % [ids[i], Palettes.alt_name(ids[i], a)]
			lb.position = Vector2(150 + a * 460, 250 + row * 260 + 6)
			root.add_child(lb)
	await get_tree().create_timer(0.8).timeout
	await RenderingServer.frame_post_draw
	var dir := String(args.get("shotdir", "user://shots"))
	DirAccess.make_dir_recursive_absolute(dir)
	get_viewport().get_texture().get_image().save_png(dir.path_join("altsheet_%s.png" % args.get("page", "0")))
	get_tree().quit()

func _clear() -> void:
	if hub:
		hub.hold_pause = false
	get_tree().paused = false
	Engine.time_scale = 1.0
	if select != null:
		select.queue_free()
		select = null
	if fight != null:
		fight.queue_free()
		fight = null
	if menu != null:
		menu.queue_free()
		menu = null

func _show_menu() -> void:
	_clear()
	arcade = false
	if net:
		net.close()
	sfx.play_music("menu")
	menu = StartMenu.new()
	add_child(menu)
	menu.setup(sfx)
	menu.picked.connect(_on_menu_pick)

func open_studio() -> void:
	if studio_ui != null and studio_ui.has_method("show_gate"):
		studio_ui.show_gate()

func studio_refresh(_fighters: PackedStringArray = PackedStringArray()) -> void:
	if select != null:
		var latest: Array = FighterDef.roster_ids()
		var same := latest.size() == select.ids.size()
		if same:
			for i in range(latest.size()):
				if String(latest[i]) != String(select.ids[i]):
					same = false
					break
		if same:
			select.reload_live()
		else:
			_show_select(select.play_mode)
	if fight != null:
		fight.studio_refresh()

func _show_select(mode: String = "versus") -> void:
	_clear()
	last_select_mode = mode
	sfx.play_music("select")
	select = SelectScreen.new()
	add_child(select)
	select.setup(sfx, mode)
	select.chosen.connect(_on_chosen)
	select.online_picked.connect(_on_online_pick)
	select.cancelled.connect(_show_menu)

func _on_menu_pick(mode: String, extra: Dictionary) -> void:
	match mode:
		"arcade":
			_show_select("arcade")
		"versus":
			_show_select("versus")
		"host":
			var ip := net.host_game()
			if ip == "":
				if menu:
					menu.flash("Could not host")
				return
			_show_select("online")
			if select:
				select.banner = "HOST  %s  :  %d   waiting for challenger" % [ip, NetPlay.PORT]
		"join":
			var ipj := String(extra.get("ip", "127.0.0.1"))
			net.join_game(ipj)
			_show_select("online")
			if select:
				select.banner = "JOINING  " + ipj
		"controls":
			if hub:
				hub.open_remap(0)
		"settings":
			pass
		"studio":
			if studio_ui:
				studio_ui.show_gate()
		"quit":
			get_tree().quit()

func _on_net_linked() -> void:
	if select:
		select.banner = "CONNECTED  —  lock in your fighter"
	net.flush_pick()

func _on_net_dropped(why: String) -> void:
	_show_menu()
	if menu:
		menu.flash(why)

func _on_online_pick(fid: String, alt: int) -> void:
	net.send_pick(fid, alt)

func _on_net_fight(id0: String, id1: String, alts: Array) -> void:
	arcade = false
	_start_fight(id0, id1, false, false, alts)
	if fight:
		fight.net = net

func _on_chosen(id0: String, id1: String, p2_cpu: bool, alts: Array) -> void:
	if id1 == "":
		_begin_arcade(id0, int(alts[0]))
		return
	arcade = false
	_start_fight(id0, id1, p2_cpu, false, alts)

func _begin_arcade(id0: String, alt0: int) -> void:
	arcade = true
	arcade_p1 = id0
	arcade_alt = alt0
	arcade_i = 0
	arcade_level = 0.32
	arcade_queue = []
	for id in FighterDef.roster_ids():
		if String(id) != id0:
			arcade_queue.append(String(id))
	_start_arcade_fight()

func _start_arcade_fight() -> void:
	if arcade_i >= arcade_queue.size():
		_show_menu()
		if menu:
			menu.flash("ARCADE CLEAR")
		return
	var opp: String = arcade_queue[arcade_i]
	_start_fight(arcade_p1, opp, true, false, [arcade_alt, (arcade_alt + 1) % Palettes.COUNT], arcade_level)
	if fight and fight.hud:
		fight.hud.mode_label = "ARCADE  %d / %d" % [arcade_i + 1, arcade_queue.size()]
		fight.hud.cpu_flags = [false, true]

var last_cfg := ["", "", true, [0, 0]]

func _start_fight(id0: String, id1: String, p2_cpu: bool, p1_cpu: bool, alts: Array = [0, 0], cpu_level: float = 0.55) -> void:
	if booting:
		return
	booting = true
	last_cfg = [id0, id1, p2_cpu, alts]
	var load = LoadingScreenScript.new()
	add_child(load)
	load.setup(id0, id1, alts)
	load.set_progress(0.06)
	await get_tree().process_frame
	await get_tree().process_frame
	if select != null:
		select.queue_free()
		select = null
	if menu != null:
		menu.queue_free()
		menu = null
	if fight != null:
		fight.queue_free()
		fight = null
	Engine.time_scale = 1.0
	fight = FightScene.new()
	if net != null and net.live and not p1_cpu and not p2_cpu:
		fight.net = net
	fight.visible = false
	add_child(fight)
	fight.start(id0, id1, p2_cpu, sfx, p1_cpu, alts, cpu_level)
	fight.exit_requested.connect(_on_fight_exit)
	if fight.pause:
		fight.pause.setup(fight, sfx, hub)
		fight.pause.character_select.connect(_on_pause_select)
		fight.pause.rematch.connect(_on_pause_rematch)
		fight.pause.main_menu.connect(_on_pause_menu)
	var paths: Array = []
	if fight.sim != null:
		paths.append_array(fight.sim.fighters[0].def.tex_paths())
		paths.append_array(fight.sim.fighters[1].def.tex_paths())
	var phone := OS.has_feature("mobile") or OS.has_feature("android") or OS.has_feature("ios")
	if phone:
		for rid in FighterDef.roster_ids():
			var rs := String(rid)
			if rs != id0 and rs != id1:
				FighterDef.drop_textures(rs)
	var i := 0
	var n: int = maxi(paths.size(), 1)
	var batch := 1 if phone else 2
	while i < paths.size():
		var step := 0
		while step < batch and i < paths.size():
			FighterDef.load_tex(String(paths[i]))
			i += 1
			step += 1
		load.set_progress(0.12 + 0.86 * float(i) / float(n))
		await get_tree().process_frame
	load.set_progress(1.0)
	await load.play_out()
	load.queue_free()
	fight.release_start()
	booting = false
	if args.has("demo"):
		fight.demo = true
		fight.shot_dir = String(args.get("shotdir", "user://shots"))
		for s in String(args.get("shots", "")).split(","):
			if s.is_valid_int():
				fight.shot_ticks.append(int(s))
		fight.quit_tick = int(args.get("quit", "-1"))
		if args.has("script"):
			fight.demo_p1_script = _demo_script(String(args["script"]))
			fight.brains[0] = null
		if args.has("moves"):
			fight.hud.show_moves = true
		if args.has("debug"):
			fight.show_debug = true
		if args.has("meter"):
			fight.sim.infinite_meter = true
		if args.has("lowhp"):
			fight.sim.fighters[1].hp = int(args["lowhp"])
		if args.has("training"):
			fight.sim.training = true
			fight.sim.infinite_time = true
		if args.has("p2mode"):
			fight.p2_mode_idx = int(args["p2mode"])
			fight._apply_p2_mode()

func _on_fight_exit(rematch: bool) -> void:
	if arcade:
		var won := fight != null and fight.sim != null and fight.sim.match_winner == 0
		if won:
			arcade_i += 1
			arcade_level = minf(1.0, arcade_level + 0.085)
			_start_arcade_fight()
			return
		if rematch:
			_start_arcade_fight()
			return
		_show_menu()
		return
	if rematch:
		_start_fight(last_cfg[0], last_cfg[1], last_cfg[2], false, last_cfg[3])
	else:
		_show_menu()

func _on_pause_select() -> void:
	_show_select(last_select_mode if last_select_mode != "" else "versus")

func _on_pause_rematch() -> void:
	_on_fight_exit(true)

func _on_pause_menu() -> void:
	_show_menu()

func _on_menu(act: String, player: int) -> void:
	if studio_ui != null and bool(studio_ui.get("open")):
		if act == "back":
			studio_ui.hide_gate()
		return
	if menu != null:
		menu.handle_menu(act, player)
		return
	if fight != null and fight.pause != null and fight.pause.open:
		fight.pause.handle_menu(act, player)
		return
	if fight != null:
		var over: bool = fight.sim != null and fight.sim.phase == MatchSim.PH_OVER
		if act == "tab" and fight.hud:
			fight.hud.show_moves = not fight.hud.show_moves
			return
		if over and act == "confirm":
			Engine.time_scale = 1.0
			_on_fight_exit(true)
			return
		if over and act == "back":
			Engine.time_scale = 1.0
			_on_fight_exit(false)
			return
		if act == "start":
			fight.toggle_pause()
			return
	if select != null:
		select.handle_menu(act, player)

## Scripted P1 inputs for visual checks.  Returns an Array[int] indexed by sim tick.
func _demo_script(name: String) -> Array:
	var s := []
	s.resize(3000)
	s.fill(0)
	var R := Inp.RIGHT
	var D := Inp.DOWN
	var t := 110     # after the intro
	if name.begins_with("air_"):
		# air_L / air_M / air_H / air_K : neutral jump, then the button at the top of the arc
		var btn := {"L": Inp.BL, "M": Inp.BM, "H": Inp.BH, "K": Inp.BK}[name.substr(4, 1)] as int
		s[t] = Inp.UP
		s[t + 1] = Inp.UP
		for i in range(14, 17):
			s[t + i] = btn
		return s
	match name:
		"combo":
			# 2L > 5L > 5H xx 623H (rising uppercut) with walking in first
			for i in range(100):
				s[t + i] = R
			t += 100
			s[t] = D | Inp.BL
			t += 17
			s[t] = Inp.BL
			t += 15
			s[t] = Inp.BH
			t += 16
			var seq := [R, D, D | R, D | R, R | Inp.BH, R | Inp.BH]
			for i in range(seq.size()):
				s[t + i] = seq[i]
		"super":
			var seq2 := [D, D | R, R, D, D | R, R | Inp.BL]
			for i in range(seq2.size()):
				s[t + i * 2] = seq2[i]
				s[t + i * 2 + 1] = seq2[i]
		"finisher":
			var seq3 := [D, D | R, R, D, D | R, R | Inp.BH]
			for i in range(seq3.size()):
				s[t + i * 2] = seq3[i]
				s[t + i * 2 + 1] = seq3[i]
		"specials":
			var cmds := [[D, D | R, R | Inp.BK], [R, D, D | R, D | R | Inp.BH], [D, D, D | Inp.BM]]
			for c in cmds:
				for i in range(c.size()):
					s[t + i * 2] = c[i]
				t += 90
	return s
