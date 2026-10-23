extends SceneTree
## Continuous Commodious combo that fills one bar from 0 and KOs Iron Bastion.
##   godot --headless --path game --script res://tests/kill_hunt.gd

func _init() -> void:
	Inp.setup()
	var probe := MatchSim.new()
	probe.setup("commodious_spells", "iron_bastion")
	for slot in ["5L", "6L", "2L", "4L", "5L2", "5L3"]:
		var mv: Dictionary = probe.fighters[0].def.normals[slot]
		print("SLOT ", slot, " su=", int(mv["startup"]), " clip=", String(mv["clip"]))
	var specials := ["jump"]
	var winner: Dictionary = {}
	for sp in specials:
		var route := build_route(sp)
		print("TRY ", sp)
		var res := run_route(route)
		print("  ok=%s hits=%d meter=%d dmg=%d hp=%d/%d fail=%s" % [
			str(bool(res["ok"])), int(res["hits"]), int(res["meter"]), int(res["dmg"]),
			int(res["hp_left"]), int(res["hp_max"]), String(res["fail"])])
		var flog: Array = res["log"]
		var from := maxi(0, flog.size() - 6)
		for i in range(from, flog.size()):
			print("   ", flog[i])
		if bool(res["ok"]) and (winner.is_empty() or int(res["hits"]) > int(winner["hits"])):
			winner = res
			break
	if winner.is_empty():
		print("NO KILL")
		quit(1)
		return
	print("ROUTE %s" % String(winner["route"]))
	print("HITS %d" % int(winner["hits"]))
	print("METER %d" % int(winner["meter"]))
	print("DMG %d" % int(winner["dmg"]))
	print("HP_LEFT %d / %d" % [int(winner["hp_left"]), int(winner["hp_max"])])
	print("CONTINUOUS %s" % str(bool(winner["ok"])))
	var log: Array = winner["log"]
	var show := mini(8, log.size())
	for i in show:
		print("HIT %s" % String(log[i]))
	if log.size() > show:
		print("...")
		for i in range(maxi(show, log.size() - 4), log.size()):
			print("HIT %s" % String(log[i]))
	var path := ProjectSettings.globalize_path("res://tests/meter_combo_inputs.txt")
	var f := FileAccess.open(path, FileAccess.WRITE)
	f.store_line(String(winner["route"]))
	f.store_line(str(int(winner["meter"])))
	f.store_line(str(int(winner["hits"])))
	for m in winner["masks"]:
		f.store_line(str(int(m)))
	f.close()
	print("WROTE %s (%d ticks)" % [path, winner["masks"].size()])
	quit(0)

func build_route(_special: String) -> String:
	var parts: Array = []
	# Eleven heavies fills the chain. Double Take does not knock down, so a jab can
	# restart the chain while the counter is still going. Repeat until the KO.
	for _i in 80:
		parts.append("5H")
	return " > ".join(parts)

func parse(route: String) -> Array:
	var out := []
	for raw in route.split(" > "):
		var t := raw.strip_edges()
		if t == "":
			continue
		var tok := {"raw": t, "k": "", "v": ""}
		if t == "dash":
			tok["k"] = "dash"
		elif t.begins_with("["):
			tok["k"] = "sp"
			tok["v"] = t.substr(1, t.find("]") - 1)
		elif t.begins_with("j."):
			tok["k"] = "air"
			tok["v"] = "j" + t.substr(2)
		else:
			tok["k"] = "n"
			tok["v"] = t
		out.append(tok)
	return out

func find_special(d: FighterDef, name: String):
	var want := name.to_lower().strip_edges()
	for m in d.specials:
		if String(m["name"]).to_lower() == want:
			return m
	return null

func normal_ok(slot: String, mname: String) -> bool:
	if slot == "5L":
		return mname == "5L" or mname == "5L2" or mname == "5L3" or mname == "6L" or mname == "4L" or mname == "2L"
	if slot == "5H":
		return mname == "5H" or mname == "5Hf" or mname == "6H" or mname == "4H"
	if slot == "5M":
		return mname == "5M" or mname == "5Mf"
	if slot == "5K":
		return mname == "5K" or mname == "5Kf"
	return mname == slot

func run_route(route: String) -> Dictionary:
	var toks := parse(route)
	var sim := MatchSim.new()
	sim.setup("commodious_spells", "iron_bastion")
	var masks: Array = []
	var log: Array = []
	var a: Fighter = sim.fighters[0]
	var b: Fighter = sim.fighters[1]
	var specials := {}
	for t in toks:
		if t["k"] == "sp":
			var mv = find_special(a.def, String(t["v"]))
			if mv == null:
				return _bad(route, "missing special")
			specials[t["v"]] = mv
		elif String(t["k"]) == "dash":
			pass
		elif not a.def.normals.has(String(t["v"])):
			return _bad(route, "missing normal")
	var approaching := true
	var settled := 0
	var queue: Array = []
	var ti := 0
	var waiting_hit := false
	var prev_hits := 0
	var tok_wait := 0
	var last_move_name := ""
	var damaging := 0
	var landed := 0
	var dropped := false
	var seen_hits := 0
	var meter_at_peak := 0
	var dmg_at_peak := 0
	var fail := ""
	var killed := false
	var armed := false
	var route_done := false
	for _tick in range(14000):
		var in0 := 0
		if sim.phase == MatchSim.PH_FIGHT and not killed:
			if approaching:
				var touch := float(sim._pair_gap(a, b)) / float(MatchSim.FP)
				var gap := absf(float(b.x - a.x)) / float(MatchSim.FP)
				if gap > touch + 4.0:
					in0 = Inp.RIGHT if a.facing > 0 else Inp.LEFT
				else:
					approaching = false
					settled = 4
			elif settled > 0:
				settled -= 1
			elif not queue.is_empty():
				in0 = int(queue.pop_front())
		masks.append(in0)
		var meter_before := a.meter
		sim.step(in0, 0)
		if sim.phase != MatchSim.PH_FIGHT and sim.phase != MatchSim.PH_KO:
			continue
		var hits := int(sim.combo[0]["hits"])
		if hits > seen_hits:
			var mvn := String(a.move["name"]) if a.move != null else "?"
			log.append("%d  %s  +%d  total %d  combo_dmg %d  hp %d" % [hits, mvn, a.meter - meter_before, a.meter, int(sim.combo[0]["dmg"]), b.hp])
			seen_hits = hits
			meter_at_peak = a.meter
			dmg_at_peak = int(sim.combo[0]["dmg"])
		elif seen_hits > 0 and hits == 0 and not b.is_ko:
			dropped = true
		if b.is_ko and not dropped and seen_hits > 0:
			killed = true
			break
		if approaching or settled > 0 or killed:
			continue
		if ti >= toks.size():
			route_done = true
			if b.state == Fighter.S_HIT or b.state == Fighter.S_FALL or b.state == Fighter.S_DOWN:
				continue
			break
		var t: Dictionary = toks[ti]
		var k := String(t["k"])
		var started := false
		var mv_name := ""
		if a.move != null:
			mv_name = String(a.move["name"])
		match k:
			"n", "air":
				started = a.state == Fighter.S_ATTACK and mv_name != "" and normal_ok(String(t["v"]), mv_name) and (mv_name != last_move_name or a.move_tick <= 2)
			"dash":
				started = a.state == Fighter.S_DASH or a.state == Fighter.S_RUN
			"sp":
				var want = specials[t["v"]]
				started = a.state == Fighter.S_ATTACK and a.move != null and String(a.move["name"]) == String(want["name"]) and (mv_name != last_move_name or a.move_tick <= 2)
		if waiting_hit:
			var dealt := hits > prev_hits
			var finished := not (a.state == Fighter.S_ATTACK or a.state == Fighter.S_DASH or a.state == Fighter.S_FALL)
			if dealt:
				landed += 1
				waiting_hit = false
				tok_wait = 0
			elif finished:
				if b.state == Fighter.S_HIT or b.state == Fighter.S_FALL:
					waiting_hit = false
					tok_wait = 0
					armed = false
				else:
					var gap := absf(float(b.x - a.x)) / float(MatchSim.FP)
					fail = "whiff %s move=%s opp=%d gap=%.0f depth=%d" % [String(t["raw"]), mv_name, b.state, gap, a.chain_depth]
					break
			else:
				continue
		if dropped and ti < toks.size():
			fail = "dropped before " + String(t["raw"])
			break
		if started:
			if seen_hits >= 11:
				var sgap := absf(float(b.x - a.x)) / float(MatchSim.FP)
				log.append("START %s gap=%.0f face=%d dx=%d st=%d y=%d stun=%d" % [mv_name, sgap, a.facing, b.x - a.x, a.state, a.y, b.hitstun])
			last_move_name = mv_name
			damaging += 1
			waiting_hit = true
			prev_hits = hits
			ti += 1
			tok_wait = 0
			armed = false
			queue.clear()
			continue
		tok_wait += 1
		if seen_hits >= 12 and (tok_wait == 50 or tok_wait == 70 or tok_wait == 85):
			var mnm := String(a.move["name"]) if a.move != null else "-"
			print("LINK tw=%d st=%d move=%s opp=%d stun=%d q=%d" % [tok_wait, a.state, mnm, b.state, b.hitstun, queue.size()])
		if tok_wait > 140:
			fail = "stuck " + String(t["raw"]) + " st=%d opp=%d depth=%d" % [a.state, b.state, a.chain_depth]
			break
		if hits > 0 and tok_wait > 90 and b.state != Fighter.S_HIT and b.state != Fighter.S_FALL and b.state != Fighter.S_DOWN and not b.is_ko:
			fail = "dropped before " + String(t["raw"]) + " st=%d opp=%d depth=%d stop=%d" % [a.state, b.state, a.chain_depth, a.hitstop]
			dropped = true
			break
		var ground_chain := k == "n" and a.state == Fighter.S_ATTACK and a.y <= 0 and a.move != null and String(a.move.get("tier", "")) == "normal" and not String(a.move.get("name", "")).begins_with("j")
		var can_walk := a.state == Fighter.S_IDLE or a.state == Fighter.S_WALK or a.state == Fighter.S_CROUCH
		var dash_link := k == "n" and (a.state == Fighter.S_DASH or a.state == Fighter.S_RUN) and a.state_tick >= 11
		var special_link := k == "n" and a.state == Fighter.S_ATTACK and a.move != null and String(a.move.get("tier", "")) == "regular" and a.move_tick >= int(a.move.get("total", 99)) - 4
		if k == "n" and not ground_chain and not special_link and not dash_link:
			if not can_walk:
				continue
			var touch := float(sim._pair_gap(a, b)) / float(MatchSim.FP)
			var gap := absf(float(b.x - a.x)) / float(MatchSim.FP)
			if gap > touch + 6.0 and queue.is_empty() and b.state != Fighter.S_HIT and b.state != Fighter.S_FALL:
				queue.append(Inp.RIGHT if b.x > a.x else Inp.LEFT)
				continue
		if (special_link or dash_link) and queue.is_empty():
			queue.append_array(inputs_for(t, a, specials))
			continue
		var idle_link := a.state != Fighter.S_ATTACK and a.state != Fighter.S_DASH
		if k == "air" and queue.is_empty() and a.hitstop <= 4:
			var packet := inputs_for(t, a, specials)
			var useful := false
			for p in packet:
				if int(p) != 0:
					useful = true
			if useful:
				queue.append_array(packet)
		elif queue.is_empty() and a.hitstop <= 4 and not armed:
			queue.append_array(inputs_for(t, a, specials))
			armed = true
		elif queue.is_empty() and idle_link and (b.state == Fighter.S_HIT or b.state == Fighter.S_FALL) and tok_wait % 2 == 0:
			queue.append_array(inputs_for(t, a, specials))
		elif queue.is_empty() and idle_link and armed and tok_wait > 8 and tok_wait % 4 == 0:
			queue.append_array(inputs_for(t, a, specials))
	if waiting_hit and seen_hits > prev_hits:
		landed += 1
	var ok := killed and not dropped and seen_hits > 10 and meter_at_peak >= 1000
	if killed and meter_at_peak < 1000 and fail == "":
		fail = "killed under a bar"
	if killed and dropped and fail == "":
		fail = "counter dropped"
	return {
		"ok": ok,
		"meter": meter_at_peak,
		"hits": seen_hits,
		"dmg": dmg_at_peak,
		"route": route,
		"hp_left": b.hp,
		"hp_max": b.def.max_hp,
		"log": log,
		"masks": masks,
		"fail": fail,
	}

func _bad(route: String, why: String) -> Dictionary:
	return {"ok": false, "meter": 0, "hits": 0, "dmg": 0, "route": route, "hp_left": 0, "hp_max": 1, "log": [], "masks": [], "fail": why}

func inputs_for(t: Dictionary, a: Fighter, specials: Dictionary) -> Array:
	var k := String(t["k"])
	match k:
		"n":
			var slot := String(t["v"])
			var btn := Inp.BL
			match slot.substr(1):
				"L": btn = Inp.BL
				"K": btn = Inp.BK
				"H": btn = Inp.BH
				"M": btn = Inp.BM
			if slot.begins_with("2"):
				return [Inp.DOWN, Inp.DOWN | btn, Inp.DOWN]
			return [btn, 0]
		"dash":
			return [Inp.DASH, 0]
		"air":
			var btn2 := Inp.BH
			match String(t["v"]).substr(1):
				"L": btn2 = Inp.BL
				"M": btn2 = Inp.BM
				"H": btn2 = Inp.BH
				"K": btn2 = Inp.BK
			if a.y <= 0 and a.state != Fighter.S_PREJUMP and a.state != Fighter.S_AIR:
				var up := Inp.UP
				return [up | btn2, up | btn2, up | btn2, up, up, up]
			if (a.state == Fighter.S_PREJUMP or a.state == Fighter.S_AIR) and a.move == null:
				if a.state == Fighter.S_AIR and not (a.vy < 0 and a.y < 110 * MatchSim.FP):
					return [0]
				return [btn2, 0]
			return [0]
		"sp":
			var mv: Dictionary = specials[t["v"]]
			return brain_macro(String(mv["command"]), a.facing)
	return [0]

func brain_macro(cmd: String, facing: int) -> Array:
	var pc := Inp.parse_command(cmd)
	var mot: PackedInt32Array = pc[0]
	var btn := String(pc[1])
	var out := []
	var bit := int(Inp.BUTTON_BIT.get(btn, 16))
	if mot.size() == 2 and mot[0] == mot[1]:
		out.append(_dmask(mot[0], facing))
		out.append(_dmask(mot[0], facing))
		out.append(0)
		out.append(0)
		out.append(_dmask(mot[0], facing))
		out.append(_dmask(mot[0], facing) | bit)
		out.append(bit)
		return out
	for d in mot:
		out.append(_dmask(d, facing))
		out.append(_dmask(d, facing))
	if out.size() > 0:
		out[out.size() - 1] = out[out.size() - 1] | bit
	out.append(bit)
	out.append(0)
	return out

func _dmask(d: int, facing: int) -> int:
	var fw := Inp.RIGHT if facing > 0 else Inp.LEFT
	var bk := Inp.LEFT if facing > 0 else Inp.RIGHT
	match d:
		1: return Inp.DOWN | bk
		2: return Inp.DOWN
		3: return Inp.DOWN | fw
		4: return bk
		6: return fw
		7: return Inp.UP | bk
		8: return Inp.UP
		9: return Inp.UP | fw
	return 0
