extends Node
## Scene manager: character select <-> fight.  Command-line (after `--`):
const LoadingScreenScript := preload("res://scripts/view/loading_screen.gd")
const StudioGateScript := preload("res://scripts/view/studio_gate.gd")
const ForgeHudScript := preload("res://scripts/view/forge_hud.gd")
const MenuBackdropScript := preload("res://scripts/view/menu_backdrop.gd")
const BrandIntroScript := preload("res://scripts/view/brand_intro.gd")
const StageSelectScript := preload("res://scripts/stage_select_screen.gd")
const StageCat := preload("res://scripts/sim/stage_catalog.gd")
const PlayAccess := preload("res://scripts/play_access.gd")
const Stats := preload("res://scripts/stats_book.gd")
##   --demo=<id0>,<id1>      CPU vs CPU
##   --shots=120,400,900     save screenshots at those sim ticks
##   --shotdir=<abs path>    where screenshots go
##   --quit=<tick>           quit at that sim tick
##   --select-shot           screenshot the select screen then quit
##   --script=<name>         scripted P1 input (see _demo_script)
##   --join=<room|url|ip>    skip the title and join a play link
##   --host                  skip the title and host a play link

var sfx: Sfx
var select: SelectScreen
var stage_select
var fight: FightScene
var chosen_stage_id := "civic_plaza"
var pending_fight: Dictionary = {}
var hub: InputHub
var menu: StartMenu
var brand
var greeted := false
var menu_backdrop
var net: NetPlay
var args := {}
var arcade := false
var arcade_queue: Array = []
var arcade_i := 0
var arcade_p1 := ""
var arcade_alt := 0
var arcade_level := 0.84
var arcade_boss := false
var booting := false
var last_select_mode := "versus"
var last_training := false
var studio_ui: CanvasLayer
var forge: ForgeCreator
var forge_hud: CanvasLayer
var forge_focus_id := ""
var forge_http: HTTPRequest
var forge_busy := false
var forge_poll := 0.0
var challenge_kind := "time"

func _ready() -> void:
	Gfx.ensure()
	DevTune.apply()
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
	forge_hud = ForgeHudScript.new()
	forge_hud.name = "ForgeHud"
	add_child(forge_hud)
	forge_hud.connect("open_forge", _on_forge_hud_open)
	net = NetPlay.new()
	net.name = "NetPlay"
	add_child(net)
	net.linked.connect(_on_net_linked)
	net.dropped.connect(_on_net_dropped)
	net.fight_go.connect(_on_net_fight)
	net.ready_link.connect(_on_net_ready_link)
	net.pick_rx.connect(_on_net_pick)
	var chat := preload("res://scripts/view/match_chat.gd").new()
	chat.name = "MatchChat"
	add_child(chat)
	chat.setup(net)
	ForgeSession.load_disk()
	RosterLock.load_disk()
	forge_http = HTTPRequest.new()
	forge_http.timeout = 8.0
	add_child(forge_http)
	forge_http.request_completed.connect(_on_forge_watch)
	if args.has("demo"):
		var p := String(args["demo"]).split(",")
		_start_fight(p[0], p[1] if p.size() > 1 else p[0], true, true, [int(args.get("alt0", "0")), int(args.get("alt1", "0"))],
			0.55, false, String(args.get("stage", "")))
	elif args.has("stage-shot") or args.has("menu-shot"):
		# QA: screenshot the stage select (or the title menu with its backdrop) then quit
		if args.has("stage-shot"):
			_show_stage_select()
		else:
			_show_menu()
		await get_tree().create_timer(float(args.get("wait", "2.5"))).timeout
		await RenderingServer.frame_post_draw
		var dir := String(args.get("shotdir", "user://shots"))
		DirAccess.make_dir_recursive_absolute(dir)
		var fname := "stage_select.png" if args.has("stage-shot") else "menu.png"
		get_viewport().get_texture().get_image().save_png(dir.path_join(fname))
		get_tree().quit()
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
		var boot := _boot_join()
		if boot == "__host__":
			_on_menu_pick("host", {})
		elif boot != "":
			_on_menu_pick("join", {"ip": boot})
		else:
			_show_gate()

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
	booting = false
	if hub:
		hub.hold_pause = false
		hub.reclaim()
	get_tree().paused = false
	DevTune.apply()
	if select != null:
		select.queue_free()
		select = null
	if stage_select != null:
		stage_select.queue_free()
		stage_select = null
	if fight != null:
		if fight.cam != null:
			fight.cam.enabled = false
		fight.queue_free()
		fight = null
	# no fight camera may leave its zoom / scroll on the root canvas where the menus draw
	get_viewport().canvas_transform = Transform2D()
	if brand != null:
		brand.queue_free()
		brand = null
	if menu != null:
		menu.queue_free()
		menu = null
	if forge != null:
		forge.queue_free()
		forge = null
	if menu_backdrop != null:
		menu_backdrop.hide_menu()

func _process(delta: float) -> void:
	forge_poll += delta
	if forge_poll < 1.5 or forge_busy or forge_http == null:
		return
	var active: Dictionary = ForgeSlots._read("user://forge_active.json")
	var id := String(active.get("id", ""))
	if id == "":
		return
	forge_poll = 0.0
	forge_busy = true
	forge_http.request(
		"http://127.0.0.1:%d/api/character-jobs/%s" % [ForgeAccess.PORT, id],
		PackedStringArray(),
		HTTPClient.METHOD_GET,
		""
	)

func _on_forge_watch(result: int, code: int, _headers: PackedStringArray, body: PackedByteArray) -> void:
	forge_busy = false
	if result != HTTPRequest.RESULT_SUCCESS or code >= 400:
		return
	var data = JSON.parse_string(body.get_string_from_utf8())
	if not data is Dictionary:
		return
	var id := String(data.get("id", ""))
	var state := String(data.get("state", ""))
	if bool(data.get("playable", false)):
		ForgeSlots.consume(id)
	if bool(data.get("complete", false)) or state == "failed" or state == "cancelled" or state == "ready":
		if state == "failed" or state == "cancelled":
			ForgeSlots.release(id)
		DirAccess.remove_absolute(ProjectSettings.globalize_path("user://forge_active.json"))

func _on_forge_hud_open(id: String) -> void:
	if forge != null:
		forge.open_job(id)
		return
	forge_focus_id = id
	_show_forge()


func _show_forge() -> void:
	_clear()
	sfx.play_music("menu")
	forge = ForgeCreator.new()
	add_child(forge)
	forge.setup(sfx)
	forge.closed.connect(_show_menu)
	if forge_focus_id != "":
		forge.open_job(forge_focus_id)
		forge_focus_id = ""

func _show_menu() -> void:
	_clear()
	SelectScreen.seat_memory = []   # a fresh Versus from the title starts with P1 only
	arcade = false
	if net:
		net.close()
	sfx.play_music("menu")
	if menu_backdrop != null:
		menu_backdrop.hide_menu()
	menu = StartMenu.new()
	add_child(menu)
	menu.setup(sfx, hub)
	menu.picked.connect(_on_menu_pick)
	if not greeted:
		menu.begin_attract()
		greeted = true
	if hub:
		hub.reclaim()

func _menu_backdrop_on() -> void:
	if menu_backdrop != null:
		menu_backdrop.show_menu()

func open_studio() -> void:
	if studio_ui != null and studio_ui.has_method("show_gate"):
		studio_ui.show_gate()

func studio_refresh(_fighters: PackedStringArray = PackedStringArray()) -> void:
	if select != null:
		var latest: Array = select.id_list()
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
	select.chosen.connect(_on_chosen)
	select.online_picked.connect(_on_online_pick)
	select.cancelled.connect(_show_menu)
	add_child(select)
	select.setup(sfx, mode)

func _on_menu_pick(mode: String, extra: Dictionary) -> void:
	match mode:
		"arcade":
			_show_select("arcade")
		"versus":
			_show_select("versus")
		"training":
			_show_select("training")
		"survival":
			_show_select("arcade")
			last_select_mode = "survival"
			if select:
				select.banner = "SURVIVAL  ·  " + Stats.line("survival")
		"challenge":
			challenge_kind = String(extra.get("kind", "time"))
			_show_select("arcade")
			last_select_mode = "challenge"
			if select:
				select.banner = challenge_kind.to_upper() + "  ·  " + Stats.line(challenge_kind)
		"remote":
			var hint := PlayAccess.open_stream_host()
			_show_select("remote")
			if select:
				select.banner = hint
			if menu:
				menu.flash(hint)
		"host":
			var want_public := bool(extra.get("public", true))
			var ip := net.host_game(want_public)
			if ip == "":
				if menu:
					menu.flash(net.note if net.note != "" else "Could not host")
				return
			_show_select("online")
			if select:
				select.banner = net.status_line()
				if net.note != "":
					select.banner = net.note + "  ·  " + select.banner
		"join":
			var ipj := String(extra.get("ip", "127.0.0.1")).strip_edges()
			if ipj == "":
				ipj = "127.0.0.1"
			if not net.join_game(ipj):
				if menu:
					menu.flash(net.note if net.note != "" else "Could not join")
				return
			_show_select("online")
			if select:
				select.banner = net.status_line()
		"controls":
			if hub:
				hub.open_remap(0)
		"settings":
			pass
		"studio":
			if studio_ui:
				studio_ui.show_gate()
		"forge":
			_show_forge()
		"quit":
			get_tree().quit()

func _on_net_linked() -> void:
	if select:
		select.banner = "CONNECTED  —  lock in your fighter"
	net.flush_pick()

func _on_net_ready_link(url: String, room: String) -> void:
	if select:
		select.banner = net.status_line()
	if url != "":
		PlayAccess.remember_link(url, room)
	if menu and room == "" and url != "":
		menu.flash("Copied  " + url)

func _on_net_pick(side: int, fid: String, _alt: int) -> void:
	if select:
		var who := "THEY" if (net.hosting and side == 1) or (not net.hosting and side == 0) else "YOU"
		select.banner = "%s LOCKED  %s  —  lock in your fighter" % [who, fid.to_upper()]

func _on_net_dropped(why: String) -> void:
	_show_menu()
	if menu:
		menu.flash(why)

func _on_online_pick(fid: String, alt: int) -> void:
	net.send_pick(fid, alt)
	if select:
		select.banner = "LOCKED  —  waiting for opponent"

func _boot_join() -> String:
	if args.has("host"):
		return "__host__"
	if args.has("join"):
		return String(args["join"])
	if args.has("room"):
		return String(args["room"])
	if OS.has_feature("web"):
		if PlayAccess.web_has("host"):
			return "__host__"
		var room := PlayAccess.web_query("room")
		if room == "":
			room = PlayAccess.web_query("join")
		return room
	return ""

func _on_net_fight(id0: String, id1: String, alts: Array) -> void:
	arcade = false
	_start_fight(id0, id1, false, false, alts)
	if fight:
		fight.net = net

func _on_chosen(id0: String, id1: String, p2_cpu: bool, alts: Array, p1_cpu: bool = false, cpu_levels: Array = []) -> void:
	pending_fight = {
		"id0": id0,
		"id1": id1,
		"p2_cpu": p2_cpu,
		"p1_cpu": p1_cpu,
		"alts": alts,
		"train": last_select_mode == "training",
		"arcade": id1 == "",
		"cpu_levels": cpu_levels if not cpu_levels.is_empty() else [0.55, 0.55],
	}
	_show_stage_select()

func _show_stage_select() -> void:
	if select != null:
		select.queue_free()
		select = null
	if stage_select != null:
		stage_select.queue_free()
		stage_select = null
	sfx.play_music("select")
	stage_select = StageSelectScript.new()
	add_child(stage_select)
	stage_select.setup(sfx, chosen_stage_id, last_select_mode)
	stage_select.picked.connect(_on_stage_picked)
	stage_select.cancelled.connect(_on_stage_cancelled)

func _on_stage_cancelled() -> void:
	var mode := last_select_mode
	if mode == "survival" or mode == "challenge":
		_show_select("arcade")
		last_select_mode = mode
	else:
		_show_select(mode if mode != "" else "versus")

func _on_stage_picked(stage_id: String) -> void:
	chosen_stage_id = stage_id
	var pf := pending_fight.duplicate()
	pending_fight = {}
	if stage_select != null:
		stage_select.queue_free()
		stage_select = null
	if last_select_mode == "survival" or last_select_mode == "challenge":
		var malt: Array = pf.get("alts", [0, 0])
		_start_mode_fight(String(pf.get("id0", "")), int(malt[0]) if not malt.is_empty() else 0, stage_id)
		return
	if bool(pf.get("arcade", false)):
		var alv: Array = pf.get("cpu_levels", [0.78, 0.78])
		_begin_arcade(String(pf.get("id0", "")), int(pf.get("alts", [0])[0]), float(alv[1]) if alv.size() > 1 else 0.78)
		return
	arcade = false
	var train := bool(pf.get("train", false))
	var lv: Array = pf.get("cpu_levels", [0.55, 0.55])
	if train:
		lv = [0.35, 0.35]
	_start_fight(
		String(pf.get("id0", "")),
		String(pf.get("id1", "")),
		true if train else bool(pf.get("p2_cpu", true)),
		bool(pf.get("p1_cpu", false)),
		pf.get("alts", [0, 0]),
		float(lv[1]) if lv.size() > 1 else 0.55,
		train,
		chosen_stage_id,
		lv,
	)

func _begin_arcade(id0: String, alt0: int, cpu_level: float = 0.78) -> void:
	arcade = true
	arcade_p1 = id0
	arcade_alt = alt0
	arcade_i = 0
	arcade_level = cpu_level
	arcade_queue = []
	for id in FighterDef.roster_ids():
		var fid := String(id)
		if fid != id0 and RosterLock.is_open(fid):
			arcade_queue.append(fid)
	_start_arcade_fight()

func _start_arcade_fight() -> void:
	if arcade_i >= arcade_queue.size():
		ForgeSlots.note_arcade_clear()
		_show_menu()
		if menu:
			menu.flash("ARCADE CLEAR")
		return
	var opp: String = arcade_queue[arcade_i]
	var last := arcade_i >= arcade_queue.size() - 1
	arcade_boss = last
	var boss_lv := float(CpuBrain.DIFF_LEVELS[CpuBrain.DIFF_LEVELS.size() - 1])
	var opp_lv := boss_lv if last else arcade_level
	_start_fight(arcade_p1, opp, true, false, [arcade_alt, (arcade_alt + 1) % Palettes.COUNT], opp_lv, false, chosen_stage_id, [arcade_level, opp_lv])

var last_cfg := ["", "", true, [0, 0], false, false, "civic_plaza", [0.55, 0.55]]

func _start_fight(id0: String, id1: String, p2_cpu: bool, p1_cpu: bool, alts: Array = [0, 0], cpu_level: float = 0.55, training: bool = false, arena_id: String = "", cpu_levels: Array = []) -> void:
	if booting:
		return
	if id0 == "" or id1 == "":
		push_error("start_fight missing id  %s vs %s" % [id0, id1])
		if select != null:
			select.launching = false
		return
	booting = true
	if get_tree() != null:
		get_tree().paused = false
	DevTune.apply()
	var sid := arena_id if arena_id != "" else chosen_stage_id
	chosen_stage_id = sid
	var same_pair := String(last_cfg[0]) == id0 and String(last_cfg[1]) == id1
	var lv: Array = cpu_levels.duplicate() if not cpu_levels.is_empty() else [cpu_level, cpu_level]
	if lv.size() < 2:
		lv = [cpu_level, cpu_level]
	last_cfg = [id0, id1, p2_cpu, alts, p1_cpu, training, sid, lv]
	last_training = training
	var load = LoadingScreenScript.new()
	add_child(load)
	load.setup(id0, id1, alts, same_pair)
	load.set_progress(0.06 if not same_pair else 0.92)
	await get_tree().process_frame
	await get_tree().process_frame
	if select != null:
		select.queue_free()
		select = null
	if menu != null:
		menu.queue_free()
		menu = null
	if menu_backdrop != null:
		menu_backdrop.hide_menu()
	if fight != null:
		fight.queue_free()
		fight = null
	DevTune.apply()
	fight = FightScene.new()
	if net != null and net.live and not p1_cpu and not p2_cpu:
		fight.net = net
	fight.visible = false
	add_child(fight)
	fight.start(id0, id1, p2_cpu, sfx, p1_cpu, alts, cpu_level, sid, lv)
	if training and fight.sim != null:
		fight.sim.training = true
		fight.sim.infinite_time = true
		fight.sim.infinite_meter = true
		fight.p2_mode_idx = 2
		fight._apply_p2_mode()
		if fight.hud:
			fight.hud.show_help = true
			fight.hud.cpu_flags = [false, true]
	if arcade and fight.hud:
		fight.hud.cpu_flags = [false, true]
		if arcade_boss and fight.sim != null:
			fight.sim.boss_fight = true
			fight.hud.arcade_finale = true
			fight.hud.mode_label = "ARCADE  BOSS  %d / %d" % [arcade_i + 1, maxi(arcade_queue.size(), 1)]
		else:
			fight.hud.mode_label = "ARCADE  %s  %d / %d" % [CpuBrain.name_for_level(arcade_level), arcade_i + 1, maxi(arcade_queue.size(), 1)]
	if fight != null and fight.hud and not training:
		if p1_cpu and p2_cpu:
			fight.hud.mode_label = "CPU vs CPU  %s / %s" % [CpuBrain.name_for_level(float(lv[0])), CpuBrain.name_for_level(float(lv[1]))]
		elif p2_cpu:
			fight.hud.mode_label = "CPU  %s" % CpuBrain.name_for_level(float(lv[1]))
	fight.exit_requested.connect(_on_fight_exit)
	if fight.pause:
		fight.pause.setup(fight, sfx, hub)
		fight.pause.character_select.connect(_on_pause_select)
		fight.pause.rematch.connect(_on_pause_rematch)
		fight.pause.main_menu.connect(_on_pause_menu)
	# Warm every picture either fighter can show this match: body cels, move FX
	# overlays, projectile sheets, and any form they transform into. Nothing is
	# decoded on the fight thread the first time a move plays.
	var need: Array = []
	var warm_defs: Array = []
	if fight.sim != null:
		for fi in range(2):
			var d0: FighterDef = fight.sim.fighters[fi].def
			if d0 != null and not warm_defs.has(d0):
				warm_defs.append(d0)
				for d1 in d0.related_defs():
					if not warm_defs.has(d1):
						warm_defs.append(d1)
	var seen := {}
	for d in warm_defs:
		for it in (d as FighterDef).warm_list():
			var path := String(it[0])
			if path == "" or seen.has(path) or FighterDef.tex_cached(path):
				continue
			seen[path] = true
			need.append(it)
	await _warm_textures(need, load)
	for d in warm_defs:
		(d as FighterDef).theme_color()
	load.set_progress(1.0)
	await load.play_out(same_pair and need.is_empty())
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
			var sname := String(args["script"])
			if sname == "meterbar":
				fight.demo_p1_script = _meterbar_masks()
				fight.demo_loop = true
				Engine.time_scale = DevTune.scaled(0.4)
			else:
				fight.demo_p1_script = _demo_script(sname)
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
		if String(args.get("script", "")) == "meterbar" and fight.hud != null:
			fight.hud.mode_label = "COMMODOUS  63 HIT KILL"

func _note_fight_stats() -> void:
	if fight == null or fight.sim == null:
		return
	var sim: MatchSim = fight.sim
	var mode := "versus"
	if arcade:
		mode = "arcade"
	elif sim.mode_kind != "":
		mode = sim.mode_kind
	elif last_select_mode == "training":
		mode = "training"
	elif net != null and net.live:
		mode = "online"
	var p: Fighter = sim.fighters[0]
	var won := sim.match_winner == 0
	var clear_time := 0
	if won and (mode == "time" or mode == "damage" or mode == "super"):
		clear_time = sim.tick
	Stats.note_fight(mode, won, p.stat_dealt, p.stat_taken, p.stat_best_combo, p.stat_supers, p.stat_parries, sim.tick, sim.mode_wave, clear_time, 0)

func _start_mode_fight(id0: String, alt: int, stage: String) -> void:
	arcade = false
	var foe := id0
	for id in FighterDef.roster_ids():
		if String(id) != id0:
			foe = String(id)
			break
	await _start_fight(id0, foe, true, false, [alt, 0], 0.7, false, stage, [0.7, 0.7])
	if fight == null or fight.sim == null or fight.hud == null:
		return
	var sim: MatchSim = fight.sim
	sim.rounds_to_win = 1
	if last_select_mode == "survival":
		sim.mode_kind = "survival"
		sim.infinite_time = true
		fight.hud.mode_label = "SURVIVAL  ·  " + Stats.line("survival")
	elif challenge_kind == "time":
		sim.mode_kind = "time"
		sim.mode_goal = 3
		sim.infinite_time = true
		fight.hud.mode_label = "TIME ATTACK  ·  " + Stats.line("time")
	elif challenge_kind == "damage":
		sim.mode_kind = "damage"
		sim.mode_goal = 2500
		sim.timer = 60 * 60
		sim.infinite_time = false
		fight.hud.mode_label = "DAMAGE RACE  ·  " + Stats.line("damage")
	else:
		sim.mode_kind = "super"
		sim.mode_goal = 1
		sim.timer = 45 * 60
		sim.infinite_time = false
		fight.hud.mode_label = "SUPER CLOCK  ·  " + Stats.line("super")

func _on_fight_exit(rematch: bool) -> void:
	_note_fight_stats()
	if not arcade:
		var versus_won := fight != null and fight.sim != null and fight.sim.match_winner == 0
		var local := net == null or not net.live
		if versus_won and local and bool(last_cfg[2]):
			ForgeSlots.note_versus_win()
	if arcade:
		var won := fight != null and fight.sim != null and fight.sim.match_winner == 0
		if won:
			arcade_i += 1
			arcade_level = minf(1.0, arcade_level + 0.04)
			_start_arcade_fight()
			return
		if rematch:
			_start_arcade_fight()
			return
		_show_menu()
		return
	if rematch:
		var tr := bool(last_cfg[5]) if last_cfg.size() > 5 else false
		var sid := String(last_cfg[6]) if last_cfg.size() > 6 else chosen_stage_id
		var lv: Array = last_cfg[7] if last_cfg.size() > 7 else [0.55, 0.55]
		if tr:
			lv = [0.35, 0.35]
		# Versus ROTATE: every rematch rolls a NEW arena (never the one just played when possible).
		var net_live := net != null and net.live
		if StageSelectScript.rotate_on and StageSelectScript.rotate_allowed(last_select_mode) and not tr and not net_live:
			sid = _next_rotate_stage(sid)
		_start_fight(last_cfg[0], last_cfg[1], last_cfg[2], bool(last_cfg[4]) if last_cfg.size() > 4 else false, last_cfg[3], float(lv[1]) if lv.size() > 1 else 0.55, tr, sid, lv)
	else:
		_show_menu()

var _rotate_bag: Array = []

## Shuffle-bag over the whole stage catalog so Rotate visits every arena before repeating,
## and never hands back the stage that was just played.
func _next_rotate_stage(current: String) -> String:
	var all_ids: Array = StageCat.ids()
	if all_ids.size() <= 1:
		return current if current != "" else StageCat.DEFAULT_ID
	_rotate_bag = _rotate_bag.filter(func(x): return all_ids.has(x) and String(x) != current)
	if _rotate_bag.is_empty():
		for x in all_ids:
			if String(x) != current:
				_rotate_bag.append(String(x))
		_rotate_bag.shuffle()
	return String(_rotate_bag.pop_back())

func _on_pause_select() -> void:
	_show_select(last_select_mode if last_select_mode != "" else "versus")

func _on_pause_rematch() -> void:
	_on_fight_exit(true)

func _on_pause_menu() -> void:
	_show_menu()

func _show_gate() -> void:
	var url := ""
	var f := FileAccess.open("res://data/release.json", FileAccess.READ)
	if f != null:
		var parsed = JSON.parse_string(f.get_as_text())
		f.close()
		if typeof(parsed) == TYPE_DICTIONARY:
			url = str(parsed.get("status_url", "")).strip_edges()
	if url == "":
		_show_brand()
		return
	var gate := preload("res://scripts/view/release_gate.gd").new()
	gate.name = "ReleaseGate"
	gate.finished.connect(_on_gate_done)
	add_child(gate)

func _on_gate_done() -> void:
	var gate := get_node_or_null("ReleaseGate")
	if gate != null:
		gate.queue_free()
	_show_brand()

func _show_brand() -> void:
	_clear()
	brand = BrandIntroScript.new()
	brand.name = "BrandIntro"
	add_child(brand)
	brand.finished.connect(_on_brand_done)
	brand.setup(sfx)

func _on_brand_done() -> void:
	if brand != null:
		brand.queue_free()
		brand = null
	_show_menu()

func _on_menu(act: String, player: int) -> void:
	if brand != null:
		brand.handle_menu(act)
		return
	if forge != null:
		forge.handle_menu(act, player)
		return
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
		if fight.hud != null and fight.hud.show_moves:
			if act == "tab" or act == "back":
				fight.hud.show_moves = false
				return
			if act == "up":
				fight.hud.scroll_moves(-1)
				return
			if act == "down":
				fight.hud.scroll_moves(1)
				return
			if act == "left":
				fight.hud.move_focus = 0
				fight.hud.move_scroll = 0
				return
			if act == "right":
				fight.hud.move_focus = 1
				fight.hud.move_scroll = 0
				return
		if act == "tab" and fight.hud:
			# View / Create / minus is also a parry button, so in a live fight it must not pop the move
			# list over the match. Menu (Start) -> Move List opens it, and View still closes it.
			if over:
				fight.hud.toggle_moves()
			return
		if over and act == "confirm":
			DevTune.apply()
			_on_fight_exit(true)
			return
		if over and act == "back":
			DevTune.apply()
			_on_fight_exit(false)
			return
		if act == "start":
			fight.toggle_pause()
			return
	if stage_select != null:
		stage_select.handle_menu(act, player)
		return
	if select != null:
		select.handle_menu(act, player)

## Scripted P1 inputs for visual checks.  Returns an Array[int] indexed by sim tick.
func _meterbar_masks() -> Array:
	var path := ProjectSettings.globalize_path("res://tests/meter_combo_inputs.txt")
	var f := FileAccess.open(path, FileAccess.READ)
	var masks: Array = []
	if f == null:
		push_error("missing meter combo recording")
		return masks
	f.get_line()
	f.get_line()
	f.get_line()
	while not f.eof_reached():
		var line := f.get_line().strip_edges()
		if line.is_valid_int():
			masks.append(int(line))
	f.close()
	return masks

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

## Decode cels on worker threads (PNG decode + alpha solidify is the slow part),
## upload them to the GPU on the main thread a batch per frame.
func _warm_textures(need: Array, screen) -> void:
	var n := need.size()
	if n == 0:
		return
	var threaded := OS.get_processor_count() > 1 and not OS.has_feature("web") and not OS.has_feature("nothreads")
	if not threaded:
		var i := 0
		while i < n:
			var step := 0
			while step < 8 and i < n:
				FighterDef.load_tex(String(need[i][0]), bool(need[i][1]))
				i += 1
				step += 1
			screen.set_progress(0.12 + 0.86 * float(i) / float(n))
			await get_tree().process_frame
		return
	var decoded: Array = []
	decoded.resize(n)
	var mtx := Mutex.new()
	var job := func(k: int) -> void:
		var img: Image = FighterDef.decode_tex_image(String(need[k][0]), bool(need[k][1]))
		mtx.lock()
		if img != null:
			decoded[k] = img
		else:
			decoded[k] = false
		mtx.unlock()
	var gid := WorkerThreadPool.add_group_task(job, n, -1, false, "warm fighter textures")
	var up := 0
	while up < n:
		var t0 := Time.get_ticks_msec()
		while up < n and Time.get_ticks_msec() - t0 < 12:
			mtx.lock()
			var got = decoded[up]
			if got != null:
				decoded[up] = null
			mtx.unlock()
			if got == null:
				if not WorkerThreadPool.is_group_task_completed(gid):
					break
				# Worker finished without a result (script error): load it here.
				FighterDef.load_tex(String(need[up][0]), bool(need[up][1]))
				up += 1
				continue
			if got is Image:
				FighterDef.store_decoded(String(need[up][0]), got)
			else:
				FighterDef.store_decoded(String(need[up][0]), null)
			up += 1
		screen.set_progress(0.12 + 0.86 * float(up) / float(n))
		await get_tree().process_frame
	WorkerThreadPool.wait_for_group_task_completion(gid)
