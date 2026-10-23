extends SceneTree
## Finds a Commodious combo that fills one bar (1000 meter) without the combo counter resetting.
##   godot --headless --path game --script res://tests/meter_hunt.gd

var brain := CpuBrain.new(1)
var best_over: Dictionary = {}
var best_under: Dictionary = {}

func _init() -> void:
	Inp.setup()
	for probe in ["5L", "2L", "5H", "[Dread Lash]"]:
		var one := run_route(probe)
		print("PROBE ", probe, " ok=", one["ok"], " fail=", one["fail"], " hits=", one["hits"], " meter=", one["meter"], " log=", one["log"])
	var alphabet := ["2L", "5L", "5M", "5H", "5K", "2H", "2M", "j.H", "j.L", "[Dread Lash]", "[Crossfade Lift]", "[Rune Palm]"]
	var beam: Array = [""]
	for depth in range(1, 8):
		var nxt: Array = []
		for base in beam:
			for tok in alphabet:
				var route := String(tok) if String(base) == "" else String(base) + " > " + String(tok)
				var res := run_route(route)
				if bool(res["ok"]):
					var meter := int(res["meter"])
					if meter >= 1000:
						if best_over.is_empty() or meter < int(best_over["meter"]) or (meter == int(best_over["meter"]) and String(res["route"]).find("[") >= 0 and String(best_over["route"]).find("[") < 0):
							best_over = res
					elif best_under.is_empty() or meter > int(best_under["meter"]):
						best_under = res
					if meter < 1000:
						nxt.append(res)
		nxt.sort_custom(func(a, b): return int(a["meter"]) > int(b["meter"]))
		beam = []
		var keep := mini(18, nxt.size())
		for i in keep:
			beam.append(String(nxt[i]["route"]))
		var under_m := int(best_under["meter"]) if not best_under.is_empty() else 0
		var over_m := int(best_over["meter"]) if not best_over.is_empty() else 0
		print("depth %d  live %d  best_under %d  best_full %d" % [depth, beam.size(), under_m, over_m])
		if not best_over.is_empty() and depth >= 5:
			break
		if beam.is_empty():
			break
	var pick: Dictionary = best_over if not best_over.is_empty() else best_under
	if pick.is_empty():
		print("NO COMBO")
		quit(1)
		return
	print("ROUTE %s" % String(pick["route"]))
	print("HITS %d" % int(pick["hits"]))
	print("METER %d" % int(pick["meter"]))
	print("DMG %d" % int(pick["dmg"]))
	print("HP_LEFT %d / %d" % [int(pick["hp_left"]), int(pick["hp_max"])])
	print("CONTINUOUS %s" % str(bool(pick["ok"])))
	for line in pick["log"]:
		print("HIT %s" % String(line))
	var path := ProjectSettings.globalize_path("res://tests/meter_combo_inputs.txt")
	var f := FileAccess.open(path, FileAccess.WRITE)
	f.store_line(String(pick["route"]))
	f.store_line(str(int(pick["meter"])))
	f.store_line(str(int(pick["hits"])))
	var masks: Array = pick["masks"]
	for m in masks:
		f.store_line(str(int(m)))
	f.close()
	print("WROTE %s (%d ticks)" % [path, masks.size()])
	quit(0)

func parse(route: String) -> Array:
	var out := []
	var s := route.replace(" xx ", " > ")
	for raw in s.split(" > "):
		var t := raw.strip_edges()
		var p := t.find("(")
		if p >= 0:
			t = t.substr(0, p).strip_edges()
		if t == "":
			continue
		var tok := {"raw": t, "k": "", "v": ""}
		if t.begins_with("["):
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
		return mname == "5L" or mname == "5L2" or mname == "5L3"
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
				return {"ok": false, "meter": 0, "hits": 0, "dmg": 0, "route": route, "hp_left": 0, "hp_max": 1, "log": [], "masks": []}
			specials[t["v"]] = mv
		elif not a.def.normals.has(String(t["v"])):
			return {"ok": false, "meter": 0, "hits": 0, "dmg": 0, "route": route, "hp_left": 0, "hp_max": 1, "log": [], "masks": []}
	var air_start := String(toks[0]["k"]) == "air"
	var want_gap := 0.0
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
	for _tick in range(1600):
		var in0 := 0
		if sim.phase == MatchSim.PH_FIGHT:
			if approaching:
				var touch := float(sim._pair_gap(a, b)) / float(MatchSim.FP)
				want_gap = touch + (48.0 if air_start else 4.0)
				var gap := absf(float(b.x - a.x)) / float(MatchSim.FP)
				if gap > want_gap:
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
		if sim.phase != MatchSim.PH_FIGHT:
			continue
		var hits := int(sim.combo[0]["hits"])
		if hits > seen_hits:
			var mvn := String(a.move["name"]) if a.move != null else "?"
			log.append("%d  %s  +%d  total %d  combo_dmg %d" % [hits, mvn, a.meter - meter_before, a.meter, int(sim.combo[0]["dmg"])])
			seen_hits = hits
			meter_at_peak = a.meter
			dmg_at_peak = int(sim.combo[0]["dmg"])
		elif seen_hits > 0 and hits == 0:
			dropped = true
		if approaching or settled > 0:
			continue
		if ti >= toks.size():
			if waiting_hit:
				if hits > prev_hits:
					landed += 1
					waiting_hit = false
				elif not (a.state == Fighter.S_ATTACK or a.state == Fighter.S_DASH or a.state == Fighter.S_FALL):
					fail = "whiff last"
					break
				continue
			if dropped or (b.state != Fighter.S_HIT and b.state != Fighter.S_FALL and b.state != Fighter.S_DOWN):
				break
			continue
		var t: Dictionary = toks[ti]
		var k := String(t["k"])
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
		if waiting_hit:
			var dealt := hits > prev_hits
			var finished := not (a.state == Fighter.S_ATTACK or a.state == Fighter.S_DASH or a.state == Fighter.S_FALL)
			if dealt:
				landed += 1
				waiting_hit = false
				tok_wait = 0
			elif finished:
				fail = "whiff " + String(t["raw"])
				break
			else:
				continue
		if dropped and ti < toks.size():
			fail = "dropped before " + String(t["raw"])
			break
		if started:
			var dmg := 0
			if k == "sp":
				dmg = int(specials[t["v"]]["dmg"])
			else:
				dmg = int(a.def.normals[String(t["v"])]["dmg"])
			last_move_name = mv_name
			if dmg > 0:
				damaging += 1
				waiting_hit = true
				prev_hits = hits
			ti += 1
			tok_wait = 0
			queue.clear()
			continue
		tok_wait += 1
		if tok_wait > 100:
			fail = "stuck " + String(t["raw"])
			break
		if hits > 0 and tok_wait > 36 and b.state != Fighter.S_HIT and b.state != Fighter.S_FALL and b.state != Fighter.S_DOWN:
			fail = "dropped before " + String(t["raw"])
			dropped = true
			break
		if queue.is_empty() and (tok_wait == 1 or (tok_wait > 1 and (tok_wait - 1) % 28 == 0)):
			queue.append_array(inputs_for(t, a, specials, b))
	if waiting_hit and seen_hits > prev_hits:
		landed += 1
	var ok := fail == "" and ti >= toks.size() and not dropped and landed >= damaging and seen_hits >= damaging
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

func inputs_for(t: Dictionary, a: Fighter, specials: Dictionary, b: Fighter) -> Array:
	var k := String(t["k"])
	var R := Inp.RIGHT if a.facing > 0 else Inp.LEFT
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
		"air":
			var btn2 := Inp.BL
			match String(t["v"]).substr(1):
				"L": btn2 = Inp.BL
				"M": btn2 = Inp.BM
				"H": btn2 = Inp.BH
				"K": btn2 = Inp.BK
			if a.y <= 0 and a.state != Fighter.S_PREJUMP and a.state != Fighter.S_AIR:
				return [Inp.UP | R, 0]
			if a.state == Fighter.S_AIR and a.vy <= 0:
				return [btn2, 0]
			return [0]
		"sp":
			var mv: Dictionary = specials[t["v"]]
			return brain.macro(String(mv["command"]), a.facing)
	return [0]
