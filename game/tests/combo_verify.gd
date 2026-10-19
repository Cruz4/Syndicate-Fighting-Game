extends SceneTree
## Plays every combo route from updated-character_roster_blueprint.md through the real sim with real
## button inputs against a standing dummy, and reports which routes connect.
##   godot --headless --path game --script res://tests/combo_verify.gd [-- --only=byte_brawler]

var brain := CpuBrain.new(1)
var only := ""
var dbg := false
var dbg_all := false
var summary := {}

func _init() -> void:
	Inp.setup()
	for a in OS.get_cmdline_user_args():
		if a == "--dbgall":
			dbg_all = true
		if a == "--dbg":
			dbg = true
		if a.begins_with("--only="):
			only = a.trim_prefix("--only=")
	var path := ProjectSettings.globalize_path("res://").path_join("../updated-character_roster_blueprint.md")
	var f := FileAccess.open(path, FileAccess.READ)
	if f == null:
		print("cannot open blueprint at ", path)
		quit(1)
		return
	var lines := f.get_as_text().split("\n")
	var ids := FighterDef.roster_ids()
	var by_name := {}
	for id in ids:
		by_name[FighterDef.load_by_id(id).display.to_lower()] = id
	var cur := ""
	var total := 0
	var verified := 0
	var partial := 0
	var failed := 0
	var setup := 0
	var rx_char := RegEx.create_from_string("^### Character #\\d+ — (.+)$")
	var rx_route := RegEx.create_from_string("^(\\d+)\\. \\*\\*(.+?)\\*\\* — (.*)$")
	for ln in lines:
		var m := rx_char.search(ln.strip_edges())
		if m != null:
			var nm := m.get_string(1).strip_edges().to_lower()
			cur = String(by_name.get(nm, ""))
			if cur != "" and (only == "" or only == cur):
				print("\n== %s" % cur)
			continue
		if cur == "" or (only != "" and only != cur):
			continue
		var r := rx_route.search(ln.strip_edges())
		if r == null:
			continue
		var rest := r.get_string(3)
		var bt := rest.find("`")
		var bt2 := rest.find("`", bt + 1)
		if bt < 0 or bt2 < 0:
			continue
		var prefix := rest.substr(0, bt).to_lower()
		var route := rest.substr(bt + 1, bt2 - bt - 1)
		total += 1
		var res := run_route(cur, route, prefix, rest.substr(bt2 + 1).to_lower())
		var tag := String(res["status"])
		match tag:
			"VERIFIED": verified += 1
			"PARTIAL": partial += 1
			"SETUP": setup += 1
			_: failed += 1
		print("  %2s %-22s %-9s hits=%d  %s" % [r.get_string(1), r.get_string(2), tag, int(res["hits"]), String(res["detail"])])
	print("\nROUTES=%d  VERIFIED=%d  PARTIAL=%d  FAILED=%d  NEEDS_SETUP=%d" % [total, verified, partial, failed, setup])
	quit(0)

# ---------------------------------------------------------------------------------------------
func parse(route: String) -> Array:
	var out := []
	var s := route.replace(" xx ", " > ")
	for raw in s.split(" > "):
		var t := raw.strip_edges()
		# drop annotations in parentheses like (hit) / (absorb hit)
		var p := t.find("(")
		if p >= 0:
			t = t.substr(0, p).strip_edges()
		if t == "":
			continue
		var tok := {"raw": t, "k": "", "v": ""}
		if t.begins_with("SP-[") or t.begins_with("ULT-["):
			tok["k"] = "sp"
			tok["v"] = t.substr(t.find("[") + 1, t.find("]") - t.find("[") - 1)
		elif t.begins_with("["):
			tok["k"] = "sp"
			tok["v"] = t.substr(1, t.find("]") - 1)
		elif t == "66":
			tok["k"] = "dash"
		elif t == "44":
			tok["k"] = "bdash"
		elif t.begins_with("j."):
			tok["k"] = "air"
			tok["v"] = "j" + t.substr(2)
		elif t.begins_with("~"):
			tok["k"] = "delay"
			tok["v"] = t.trim_prefix("~").trim_suffix("f")
		else:
			tok["k"] = "n"
			var slot := t
			if slot.begins_with("6"):
				slot = "5" + slot.substr(1)       # no forward normals: use the standing version
			tok["v"] = slot
		out.append(tok)
	return out

func find_special(d: FighterDef, name: String) -> Variant:
	var want := name.to_lower().strip_edges()
	for m in d.specials:
		if String(m["name"]).to_lower() == want:
			return m
	for m in d.specials:
		var nm := String(m["name"]).to_lower()
		if nm.begins_with(want) or want.begins_with(nm):
			return m
	if d.blink_move != null and String(d.blink_move["name"]).to_lower() == want:
		return d.blink_move
	if d.parry_move != null and String(d.parry_move["name"]).to_lower() == want:
		return d.parry_move
	return null

func normal_ok(slot: String, mname: String) -> bool:
	if slot == "5L":
		return mname == "5L" or mname == "5L2" or mname == "5L3"
	return mname == slot

func run_route(id: String, route: String, prefix: String, rest_text: String = "") -> Dictionary:
	if route.find("[") < 0 and route.find("L") < 0 and route.find("H") < 0:
		return {"status": "FAILED", "hits": 0, "detail": "route is written as prose, not notation"}
	if prefix.find("perfect") >= 0 or prefix.find("successful") >= 0 or prefix.find("counter") >= 0 or rest_text.find("evade") >= 0 or rest_text.find("punish route") >= 0:
		return {"status": "SETUP", "hits": 0, "detail": "starts from a parry/counter catch (needs the defender to attack)"}
	var toks := parse(route)
	var sim := MatchSim.new()
	sim.setup(id, "iron_bastion")
	while sim.phase != MatchSim.PH_FIGHT:
		sim.step(0, 0)
	sim.infinite_meter = true
	var a: Fighter = sim.fighters[0]
	var b: Fighter = sim.fighters[1]
	var d := a.def
	var half := 90
	if toks.size() > 0:
		var t0: Dictionary = toks[0]
		if t0["k"] == "air":
			half = 200
		elif t0["k"] == "sp":
			var m0 = find_special(d, String(t0["v"]))
			if m0 != null and bool(m0["air_only"]):
				half = 200
	a.x = -half * 50
	b.x = half * 50
	b.hp = 99999
	a.hp = 99999
	# resolve specials up front
	var specials := {}
	for t in toks:
		if t["k"] == "sp":
			var mv = find_special(d, String(t["v"]))
			if mv == null:
				return {"status": "FAILED", "hits": 0, "detail": "unknown move [%s]" % t["v"]}
			specials[t["v"]] = mv
		elif t["k"] == "n" or t["k"] == "air":
			if not d.normals.has(String(t["v"])):
				return {"status": "FAILED", "hits": 0, "detail": "no normal %s" % t["v"]}
	var queue: Array = []
	var ti := 0
	var waiting_hit := false
	var prev_hits := 0
	var tok_wait := 0
	var results := []
	var delay_left := -1
	var done_tick := -1
	var max_hits := 0
	var last_move_name := ""
	var damaging := 0
	var landed := 0
	var fail_detail := ""
	for tick in range(1500):
		var in0 := 0
		if not queue.is_empty():
			in0 = int(queue.pop_front())
		sim.step(in0, 0)
		var hits := int(sim.combo[0]["hits"])
		max_hits = maxi(max_hits, hits)
		if dbg_all:
			print("      %d in=%d a.st=%d mv=%s mt=%d y=%d ax=%d bx=%d hits=%d b.st=%d b.y=%d" % [tick, in0, a.state, (String(a.move["name"]) if a.move != null else "-"), a.move_tick, a.y / 100, a.x / 100, b.x / 100, hits, b.state, b.y / 100])
		if ti >= toks.size():
			if done_tick < 0:
				done_tick = tick
			if tick - done_tick > 170:
				break
			continue
		var t: Dictionary = toks[ti]
		var k := String(t["k"])
		# did the pending token just start?
		var started := false
		var mv_name := ""
		if a.move != null:
			mv_name = String(a.move["name"])
		match k:
			"n", "air":
				started = a.state == Fighter.S_ATTACK and mv_name != "" and normal_ok(String(t["v"]), mv_name) and (mv_name != last_move_name or a.move_tick <= 2)
			"sp":
				var want = specials[t["v"]]
				started = a.state == Fighter.S_ATTACK and a.move != null and String(a.move["name"]) == String(want["name"]) and (mv_name != last_move_name or a.move_tick <= 2)
			"dash":
				started = a.state == Fighter.S_DASH or a.state == Fighter.S_RUN
			"bdash":
				started = a.state == Fighter.S_BACKDASH
			"delay":
				if delay_left < 0:
					delay_left = int(t["v"])
				delay_left -= 1
				started = delay_left <= 0
		if waiting_hit:
			# hold the next input until this move has either hit or finished
			var dealt := hits > prev_hits
			var finished := not (a.state == Fighter.S_ATTACK or a.state == Fighter.S_DASH or a.state == Fighter.S_BACKDASH or a.state == Fighter.S_RUN)
			var whiffed := finished and not dealt
			if dealt:
				landed += 1
			if dealt or whiffed:
				waiting_hit = false
				tok_wait = 0
			else:
				continue
		if started:
			var dmg := 0
			if k == "sp":
				dmg = int(specials[t["v"]]["dmg"])
			elif k == "n" or k == "air":
				dmg = int(d.normals[t["v"]]["dmg"])
			results.append(String(t["raw"]))
			last_move_name = mv_name
			if dmg > 0:
				damaging += 1
				waiting_hit = true
				prev_hits = hits
			ti += 1
			delay_left = -1
			tok_wait = 0
			queue.clear()
			continue
		# not started yet: (re)issue the input every few ticks
		tok_wait += 1
		var limit := 110
		if tok_wait > limit:
			fail_detail = "stuck at '%s' (token %d/%d)" % [t["raw"], ti + 1, toks.size()]
			break
		if hits > 0 and tok_wait > 40 and b.state != Fighter.S_HIT and b.state != Fighter.S_FALL:
			fail_detail = "combo dropped before '%s' (token %d/%d)" % [t["raw"], ti + 1, toks.size()]
			break
		var per_tick: bool = k == "air" or (k == "sp" and bool(specials[t["v"]]["air_only"]))
		if queue.is_empty() and (per_tick or tok_wait == 1 or (tok_wait > 1 and (tok_wait - 1) % 36 == 0)):
			queue.append_array(inputs_for(t, a, specials, b))
			if dbg:
				print("    t=%d issue %s q=%s a.st=%d mv=%s hits=%d b.st=%d" % [tick, t["raw"], str(queue), a.state, mv_name, hits, b.state])
	if waiting_hit and max_hits > prev_hits:
		landed += 1
	var ok := ti >= toks.size()
	var status := "FAILED"
	var detail := " > ".join(results)
	if ok:
		status = "VERIFIED" if landed >= damaging else "PARTIAL"
		if status == "PARTIAL":
			detail += "   [%d/%d attacks connected]" % [landed, damaging]
	else:
		detail = fail_detail + "   [" + detail + "]"
		if ti >= 2:
			status = "PARTIAL"
	return {"status": status, "hits": max_hits, "detail": detail}

func inputs_for(t: Dictionary, a: Fighter, specials: Dictionary, b: Fighter) -> Array:
	var k := String(t["k"])
	var R := Inp.RIGHT if a.facing > 0 else Inp.LEFT
	var BK := Inp.LEFT if a.facing > 0 else Inp.RIGHT
	match k:
		"n":
			var slot := String(t["v"])
			var btn := 0
			match slot.substr(1):
				"L", "L2", "L3": btn = Inp.BL
				"K": btn = Inp.BK
				"H": btn = Inp.BH
				"M": btn = Inp.BM
			if slot.begins_with("2"):
				return [Inp.DOWN, Inp.DOWN | btn, Inp.DOWN]
			return [btn, 0]
		"air":
			var btn2 := 0
			match String(t["v"]).substr(1):
				"L": btn2 = Inp.BL
				"M": btn2 = Inp.BM
				"H": btn2 = Inp.BH
				"K": btn2 = Inp.BK
			if a.y <= 0 and a.state != Fighter.S_PREJUMP and a.state != Fighter.S_AIR:
				return [Inp.UP | R, 0]
			if a.state == Fighter.S_AIR and a.vy <= 0 and (absf(float(b.x - a.x)) < 150.0 * 100.0 or a.y < 110 * 100):
				return [btn2, 0]
			return [0]
		"sp":
			var mv: Dictionary = specials[t["v"]]
			if bool(mv["air_only"]) and a.y <= 0:
				if a.state != Fighter.S_PREJUMP and a.state != Fighter.S_AIR:
					return [Inp.UP | R, 0]
				return [0]
			return brain.macro(String(mv["command"]), a.facing)
		"dash":
			return [R, 0, R, R]
		"bdash":
			return [BK, 0, BK]
	return [0]
