extends SceneTree
## Throw chain rules: no ground re-grab loop, parry by down-back double tap, recovery from a throw.
##   godot --headless --path game --script res://tests/throw_chain.gd

var fails := 0

func check(cond: bool, msg: String) -> void:
	if cond:
		print("  ok   ", msg)
	else:
		print("  FAIL ", msg)
		fails += 1

func fresh(gap: int = 140) -> MatchSim:
	var sim := MatchSim.new()
	sim.setup("byte_brawler", "iron_bastion")
	while sim.phase != MatchSim.PH_FIGHT:
		sim.step(0, 0)
	sim.fighters[0].x = -gap * 50
	sim.fighters[1].x = gap * 50
	sim.fighters[0].meter = MatchSim.MAX_METER
	sim.fighters[1].meter = MatchSim.MAX_METER
	sim.fighters[0].hp = 99999
	sim.fighters[1].hp = 99999
	return sim

func run(sim: MatchSim, n: int, in0: int = 0, in1: int = 0) -> Array:
	var evs := []
	for i in range(n):
		sim.step(in0, in1)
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
	var A := Inp.BL | Inp.BK

	print("-- spamming grab on the ground does not loop the throw")
	var s1 := fresh()
	var ev := []
	for i in range(240):
		# mash the grab chord on and off, holding toward the victim
		var inp := (A | Inp.RIGHT) if (i % 6) < 3 else Inp.RIGHT
		s1.step(inp, 0)
		for e in s1.events:
			ev.append(e)
	print("     throws in 4s of mashing: ", count(ev, "throw"))
	check(count(ev, "throw") <= Fighter.MAX_THROW_CHAIN, "throw count never exceeds the chain cap")

	print("-- grounded re-grab of a flying victim is refused without a chase")
	var s2 := fresh()
	run(s2, 8, A)
	run(s2, 44, Inp.RIGHT)
	var v: Fighter = s2.fighters[1]
	check(v.throw_chain == 1, "first throw counted")
	var ev2 := []
	for i in range(30):
		s2.step((A | Inp.RIGHT) if (i % 4) < 2 else Inp.RIGHT, 0)
		for e in s2.events:
			ev2.append(e)
	check(count(ev2, "throw") == 0, "no second ground throw while the victim is still flying")

	print("-- down-back double tap parries (P1 faces right, back = LEFT)")
	var s3 := fresh(400)
	var a: Fighter = s3.fighters[0]
	s3.step(Inp.DOWN | Inp.LEFT, 0)
	run(s3, 3, 0, 0)
	s3.step(Inp.DOWN | Inp.LEFT, 0)
	run(s3, 2, 0, 0)
	check(a.move != null and a.move == a.def.parry_move, "down-back, down-back starts the parry")

	print("-- parry button also parries")
	var s4 := fresh(400)
	run(s4, 3, Inp.PARRY, 0)
	check(s4.fighters[0].move != null and s4.fighters[0].move == s4.fighters[0].def.parry_move, "parry button starts the parry")

	print("-- thrown victim can recover with any button")
	var s5 := fresh()
	run(s5, 8, A)
	run(s5, 44, Inp.RIGHT)
	var v5: Fighter = s5.fighters[1]
	check(v5.hit_pose.begins_with("thrown"), "victim is in a thrown pose")
	var recovered := false
	for i in range(40):
		s5.step(0, Inp.BL if (i >= 12 and (i % 4) < 2) else 0)
		if v5.air_locked:
			recovered = true
			break
	check(recovered, "victim recovers from the throw")

	print("-- chase: dash after a toss then grab can throw again (victim did nothing)")
	var s6 := fresh()
	run(s6, 8, A)
	run(s6, 44, Inp.RIGHT)
	var ev6 := []
	for i in range(130):
		var inp6 := Inp.RIGHT
		if i >= 2 and i < 14 and (i % 2) == 0:
			inp6 |= Inp.DASH
		elif i >= 14 and (i % 4) < 2:
			inp6 |= A
		s6.step(inp6, 0)
		for e in s6.events:
			ev6.append(e)
	print("     chase throws: ", count(ev6, "throw"), " grabs: ", count(ev6, "grab"), " chain=", s6.fighters[1].throw_chain)
	check(count(ev6, "grab") >= 1, "dash chase then grab catches the flying victim")
	check(s6.fighters[1].throw_chain == 2, "the chase grab ends in a second throw")
	check(s6.fighters[1].throw_chain <= Fighter.MAX_THROW_CHAIN, "chase re-throw respects the cap")

	print("-- air grab: both jump, grab freezes them in the air, down throws them to the floor")
	var s7 := fresh(100)
	var a7: Fighter = s7.fighters[0]
	var v7: Fighter = s7.fighters[1]
	var held_y := -1
	var frozen := true
	var grabbed_air := false
	var slammed := false
	for i in range(100):
		var i0 := 0
		var i1 := 0
		if i == 2 or i == 3:
			i0 = Inp.UP
		if i == 4 or i == 5:
			i1 = Inp.UP
		if i >= 14 and (i % 4) < 2:
			i0 |= A
		if i >= 24:
			i0 |= Inp.DOWN
		s7.step(i0, i1)
		if v7.hit_pose == "grabbed" and a7.y > 0:
			grabbed_air = true
			if held_y < 0:
				held_y = a7.y
			elif a7.y != held_y:
				frozen = false
		if v7.hit_pose.begins_with("thrown") and v7.vy < 0:
			slammed = true
	check(grabbed_air, "air grab connects between two jumpers")
	check(frozen, "thrower hangs at one height while the grab holds")
	check(slammed, "holding down in the air throws the victim downward")

	print(("ALL PASS" if fails == 0 else "FAILURES: %d" % fails))
	quit(fails)
