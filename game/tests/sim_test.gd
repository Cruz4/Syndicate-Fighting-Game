extends SceneTree
## Headless sim checks:  godot --headless --path game --script res://tests/sim_test.gd

var fails := 0

func check(cond: bool, msg: String) -> void:
	if cond:
		print("  ok   ", msg)
	else:
		print("  FAIL ", msg)
		fails += 1

func skip_intro(sim: MatchSim) -> void:
	while sim.phase != MatchSim.PH_FIGHT:
		sim.step(0, 0)

func run_seq(sim: MatchSim, seq: Array, p2: int = 0) -> Array:
	var evs := []
	for m in seq:
		sim.step(int(m), p2)
		for e in sim.events:
			evs.append(e)
	return evs

func count(evs: Array, t: String) -> int:
	var n := 0
	for e in evs:
		if e["type"] == t:
			n += 1
	return n

func _init() -> void:
	Inp.setup()
	var ids := FighterDef.roster_ids()
	print("roster: ", ids)
	check(ids.size() == 7, "7 fighters in roster")
	for id in ids:
		var d := FighterDef.load_by_id(id)
		var missing := []
		for k in ["idle", "walk_forward", "walk_backward", "crouch", "jump", "light_quick", "heavy_normal",
				"light_hit_reaction", "heavy_hit_reaction", "knockout"]:
			if not d.has_clip(k):
				missing.append(k)
		check(missing.is_empty(), "%s base clips (missing %s)" % [id, str(missing)])
		check(d.normals.has("5L") and d.normals.has("5H") and d.normals.has("2L"), "%s normals" % id)
		check(d.specials.size() >= 8, "%s specials=%d" % [id, d.specials.size()])
		print("    5L su/ac/rec=%d/%d/%d  5H=%d/%d/%d  hp=%d  hitbox5L=%s" % [
			d.normals["5L"]["startup"], d.normals["5L"]["active"], d.normals["5L"]["recovery"],
			d.normals["5H"]["startup"], d.normals["5H"]["active"], d.normals["5H"]["recovery"],
			d.max_hp, str(d.normals["5L"]["hitbox"])])

	print("-- input motion parser")
	var b := InputBuffer.new()
	var seq := [0, 2, 2, 3, 3, 6, 6]
	for m in [0, Inp.DOWN, Inp.DOWN, Inp.DOWN | Inp.RIGHT, Inp.DOWN | Inp.RIGHT, Inp.RIGHT, Inp.RIGHT]:
		b.push(m, 1)
	check(b.motion(PackedInt32Array([2, 3, 6]), 16), "236 recognised (2,3,6)")
	check(not b.motion(PackedInt32Array([2, 1, 4]), 16), "214 not recognised from 236")
	var b2 := InputBuffer.new()
	for m in [0, Inp.DOWN, Inp.DOWN, Inp.RIGHT, Inp.RIGHT]:
		b2.push(m, 1)
	check(b2.motion(PackedInt32Array([2, 3, 6]), 16), "236 recognised with skipped diagonal (2,6)")
	var b3 := InputBuffer.new()
	for m in [0, Inp.DOWN | Inp.RIGHT, Inp.DOWN | Inp.RIGHT, Inp.RIGHT]:
		b3.push(m, 1)
	check(not b3.motion(PackedInt32Array([2, 3, 6]), 16), "236 rejected from 3,6 only")
	var b4 := InputBuffer.new()
	for m in [0, Inp.RIGHT, 0, 0, Inp.RIGHT, Inp.RIGHT]:
		b4.push(m, 1)
	check(b4.double_tap(6, 14), "66 double tap")
	var b5 := InputBuffer.new()
	for m in [0, Inp.RIGHT, Inp.RIGHT, Inp.RIGHT, Inp.RIGHT, Inp.RIGHT, Inp.RIGHT, Inp.RIGHT, Inp.RIGHT, Inp.RIGHT, Inp.RIGHT, Inp.RIGHT, Inp.RIGHT]:
		b5.push(m, 1)
	check(not b5.double_tap(6, 14), "held forward is not a double tap")

	print("-- intro taunt events")
	var intro_sim := MatchSim.new()
	intro_sim.setup("byte_brawler", "nocturne")
	var intro_evs := []
	while intro_sim.phase != MatchSim.PH_FIGHT:
		intro_sim.step(0, 0)
		for e in intro_sim.events:
			intro_evs.append(e)
	check(count(intro_evs, "round_intro") == 1, "round_intro once")
	check(count(intro_evs, "vo_intro") == 2, "both fighters get an intro line")
	check(intro_sim.fighters[0].state == Fighter.S_IDLE, "intro ends in idle")

	print("-- scripted: 5L connects")
	var sim := MatchSim.new()
	sim.setup("byte_brawler", "nocturne")
	skip_intro(sim)
	sim.fighters[0].x = -60 * 100
	sim.fighters[1].x = 60 * 100
	var evs := run_seq(sim, [Inp.BL, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0])
	check(count(evs, "hit") == 1, "5L hits once (hits=%d)" % count(evs, "hit"))
	check(sim.fighters[1].hp < sim.fighters[1].def.max_hp, "defender lost hp")

	print("-- scripted: 236K special (Byte Kick) with command parse")
	sim = MatchSim.new()
	sim.setup("byte_brawler", "nocturne")
	skip_intro(sim)
	sim.fighters[0].x = -80 * 100
	sim.fighters[1].x = 80 * 100
	var R := Inp.RIGHT
	var D := Inp.DOWN
	evs = run_seq(sim, [D, D, D | R, D | R, R, R | Inp.BK, R | Inp.BK, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0])
	check(sim.fighters[0].move != null or count(evs, "hit") > 0 or sim.fighters[0].state == Fighter.S_ATTACK, "236K starts a move")

	print("-- scripted: link 2L > 5L")
	sim = MatchSim.new()
	sim.setup("byte_brawler", "nocturne")
	skip_intro(sim)
	sim.fighters[0].x = -60 * 100
	sim.fighters[1].x = 60 * 100
	var hits := 0
	var t := 0
	# press 2L, wait for it to hit, then press 5L at the right time and count hits / combo
	var inputs := {}
	inputs[0] = Inp.DOWN | Inp.BL
	for i in range(1, 80):
		inputs[i] = 0
	for i in range(80):
		var m := int(inputs.get(i, 0))
		# after the first hit, mash 5L every 4 ticks (buffered link)
		if hits >= 1 and i % 4 == 0:
			m = Inp.BL
		sim.step(m, 0)
		for e in sim.events:
			if e["type"] == "hit":
				hits += 1
	check(hits >= 2, "2L then 5L links (hits=%d)" % hits)

	print("-- CPU vs CPU soak (all pairs, 2400 ticks each)")
	var all_hits := 0
	var all_blocks := 0
	var all_kos := 0
	var supers := 0
	var projs := 0
	var seed := 11
	for i in range(ids.size()):
		var j := (i + 1) % ids.size()
		var s := MatchSim.new()
		s.setup(ids[i], ids[j])
		var br0 := CpuBrain.new(seed)
		var br1 := CpuBrain.new(seed + 1)
		seed += 2
		var h := 0
		var bl := 0
		var ko := 0
		var sp := 0
		var pj := 0
		var dmg := 0
		var states := {}
		for tk in range(2400):
			var a := br0.next_input(s.fighters[0], s.fighters[1], s)
			var c := br1.next_input(s.fighters[1], s.fighters[0], s)
			s.step(a, c)
			states[s.fighters[0].state] = true
			for e in s.events:
				match e["type"]:
					"hit":
						h += 1
						dmg += int(e["dmg"])
					"block": bl += 1
					"ko": ko += 1
					"super": sp += 1
					"proj_spawn": pj += 1
		print("  %-16s vs %-16s hits=%d blocks=%d dmg=%d ko=%d super=%d proj=%d states=%d rounds=%s" % [
			ids[i], ids[j], h, bl, dmg, ko, sp, pj, states.size(), str(s.wins)])
		all_hits += h
		all_blocks += bl
		all_kos += ko
		supers += sp
		projs += pj
	check(all_hits > 40, "CPU fights produce hits (%d)" % all_hits)
	check(all_blocks > 5, "blocks happen (%d)" % all_blocks)
	check(projs > 0, "projectiles fired (%d)" % projs)
	print("-- full match flow (CPU vs CPU until match over)")
	for pair in [["byte_brawler", "iron_bastion"], ["nocturne", "tidal_captain"], ["sauce_boss", "silent_verse"]]:
		var s := MatchSim.new()
		s.setup(pair[0], pair[1])
		var b0 := CpuBrain.new(5)
		var b1 := CpuBrain.new(6)
		var kos := 0
		var sup := 0
		var fin := 0
		var maxc := 0
		var tk := 0
		while s.phase != MatchSim.PH_OVER and tk < 60000:
			s.step(b0.next_input(s.fighters[0], s.fighters[1], s), b1.next_input(s.fighters[1], s.fighters[0], s))
			tk += 1
			for e in s.events:
				if e["type"] == "ko":
					kos += 1
				if e["type"] == "super":
					if e["tier"] == "finisher":
						fin += 1
					else:
						sup += 1
				if e["type"] == "hit":
					maxc = maxi(maxc, int(e["combo"]))
		print("  %s vs %s: over=%s ticks=%d wins=%s rounds_ko=%d supers=%d finishers=%d maxcombo=%d" % [
			pair[0], pair[1], s.phase == MatchSim.PH_OVER, tk, str(s.wins), kos, sup, fin, maxc])
		check(s.phase == MatchSim.PH_OVER, "%s vs %s reaches match over" % [pair[0], pair[1]])
	print("RESULT: %s (%d failures)" % ["PASS" if fails == 0 else "FAIL", fails])
	quit(0 if fails == 0 else 1)
