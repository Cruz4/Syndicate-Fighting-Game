extends SceneTree
## Behaviour tests for blocking, sprint, charge, chains, air normals, Y moves, and system actions.
##   godot --headless --path game --script res://tests/feature_test.gd

var fails := 0

func check(cond: bool, msg: String) -> void:
	if cond:
		print("  ok   ", msg)
	else:
		print("  FAIL ", msg)
		fails += 1

func fresh(id0: String, id1: String, gap: int = 150) -> MatchSim:
	var sim := MatchSim.new()
	sim.setup(id0, id1)
	while sim.phase != MatchSim.PH_FIGHT:
		sim.step(0, 0)
	sim.fighters[0].x = -gap * 50
	sim.fighters[1].x = gap * 50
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

## Force `slot` on P1 (as if input), P2 holds `p2_in`.  Returns events.
func force_normal(id0: String, slot: String, p2_in_fn: int, gap: int = 150, air: bool = false) -> Array:
	var sim := fresh(id0, "iron_bastion", gap)
	var a: Fighter = sim.fighters[0]
	var b: Fighter = sim.fighters[1]
	var m: Dictionary = a.def.normals[slot]
	if air:
		a.y = 120 * 100
		a.vy = 100
		a.set_state(Fighter.S_AIR)
	a.start_move(m, false)
	a.hitstop = 0
	# P2 faces P1 and holds back (P2 is on the right facing left, so back = RIGHT)
	var evs := []
	for i in range(int(m["total"]) + 20):
		sim.step(0, p2_in_fn)
		for e in sim.events:
			evs.append(e)
	return evs

## Hold B must cock. A one-frame tap must not. A second R press must continue the string.
func _guard_charge_and_style() -> void:
	print("-- guard: B hold charges, B tap does not, R press continues")
	var held := fresh("byte_brawler", "iron_bastion", 140)
	var ev_hold := []
	for i in range(36):
		held.step(Inp.BH, 0)
		for e in held.events:
			ev_hold.append(e)
	check(count(ev_hold, "heavy_cock") >= 1, "holding B cocks the heavy")
	var tapped := fresh("byte_brawler", "iron_bastion", 140)
	var ev_tap := []
	for i in range(28):
		tapped.step(Inp.BH if i == 0 else 0, 0)
		for e in tapped.events:
			ev_tap.append(e)
	check(count(ev_tap, "heavy_cock") == 0, "tapping B does not cock")
	var styled := fresh("commodious_spells", "iron_bastion", 150)
	styled.fighters[0].meter = 800
	styled.fighters[1].hp = 5000
	var ev_style := []
	var saw_attack := false
	var repress := -1
	for i in range(160):
		if repress > 0:
			repress -= 1
		var mask := 0
		if i == 0 or repress == 0:
			mask = Inp.STYLE
			if repress == 0:
				repress = -1
		styled.step(mask, 0)
		if styled.fighters[0].state == Fighter.S_ATTACK and styled.fighters[0].move != null \
				and bool(styled.fighters[0].move.get("style", false)) and repress < 0 and i > 8:
			saw_attack = true
			repress = 6
		for e in styled.events:
			ev_style.append(e)
	check(saw_attack, "Commodious R move starts")
	check(count(ev_style, "style_follow") >= 1, "pressing R again continues the R string")

func _init() -> void:
	Inp.setup()
	_guard_charge_and_style()
	var ids := FighterDef.roster_ids()
	var R := Inp.RIGHT
	var D := Inp.DOWN

	print("-- blocking rules (P2 stands on the right, back = RIGHT)")
	for id in ["byte_brawler", "nocturne", "sauce_boss"]:
		var e1 := force_normal(id, "5H", R)
		check(count(e1, "block") == 1 and count(e1, "hit") == 0, "%s: hold back blocks a standing heavy" % id)
		var e2 := force_normal(id, "2K", R)
		check(count(e2, "hit") == 1, "%s: standing guard does NOT stop a low (2K)" % id)
		var e3 := force_normal(id, "2K", R | D)
		check(count(e3, "block") == 1, "%s: down+back blocks a low" % id)
		var e4 := force_normal(id, "jH", R, 150, true)
		check(count(e4, "hit") == 1 and count(e4, "block") == 0, "%s: aerial attack breaks a standing guard" % id)
		var e5 := force_normal(id, "jH", R | D, 150, true)
		check(count(e5, "block") == 1, "%s: down+back blocks an aerial attack" % id)
		var e6 := force_normal(id, "5L", R)
		check(count(e6, "block") == 1, "%s: back blocks a light" % id)

	print("-- sprint (double-tap forward and keep holding)")
	for id in ["byte_brawler", "iron_bastion"]:
		var sim := fresh(id, "nocturne", 700)
		var seq := [R, 0, R]
		for i in range(40):
			seq.append(R)
		var was_run := false
		var x0: float = sim.fighters[0].px()
		for m in seq:
			sim.step(int(m), 0)
			if sim.fighters[0].state == Fighter.S_RUN:
				was_run = true
		check(was_run, "%s enters RUN while forward is held" % id)
		check(sim.fighters[0].px() - x0 > 300.0, "%s covers ground (%.0f px)" % [id, sim.fighters[0].px() - x0])
		var k := 0
		while k < 20 and sim.fighters[0].state == Fighter.S_RUN:
			sim.step(0, 0)
			k += 1
		check(sim.fighters[0].state != Fighter.S_RUN, "%s stops running when forward is released" % id)

	print("-- charge / power-up")
	for id in ids:
		var sim2 := fresh(id, "iron_bastion", 900)
		var m0: int = sim2.fighters[0].meter
		for i in range(130):
			sim2.step(Inp.CHARGE, 0)
		check(sim2.fighters[0].state == Fighter.S_CHARGE and sim2.fighters[0].meter - m0 >= 1000,
			"%s charges a bar in ~2s (meter=%d)" % [id, sim2.fighters[0].meter])
		check(sim2.fighters[0].def.has_clip("charge"), "%s has a charge clip" % id)

	print("-- chains: 5L > 5L2 > 5L3 > 5H with variations")
	for id in ids:
		var sim3 := fresh(id, "iron_bastion", 125)
		sim3.fighters[1].hp = 5000
		var slots := []
		var hits := 0
		for i in range(150):
			var m1 := 0
			if i % 6 == 0 and i < 90:
				m1 = Inp.BL
			if i == 100:
				m1 = Inp.BH
			sim3.step(m1, 0)
			for e in sim3.events:
				if e["type"] == "hit":
					hits += 1
				if e["type"] == "chain":
					slots.append(String(e["slot"]))
		check(hits >= 3 and slots.size() >= 2, "%s: light chain connects (hits=%d, links=%s)" % [id, hits, str(slots)])
		check(slots.has("5L2"), "%s: second light is a different move (5L2)" % id)

	print("-- air normals for every button have their own sprites and connect")
	for id in ids:
		var d := FighterDef.load_by_id(id)
		for slot in ["jL", "jM", "jH", "jK"]:
			var ok := d.normals.has(slot) and String(d.normals[slot]["clip"]).begins_with("air_") and d.has_clip(String(d.normals[slot]["clip"]))
			check(ok, "%s %s -> %s" % [id, slot, String(d.normals[slot]["clip"]) if d.normals.has(slot) else "MISSING"])
		var sim4 := fresh(id, "iron_bastion", 140)
		var a4: Fighter = sim4.fighters[0]
		a4.y = 100 * 100
		a4.vy = 0
		a4.set_state(Fighter.S_AIR)
		run(sim4, 1, Inp.BM)
		check(a4.state == Fighter.S_ATTACK and a4.move != null and String(a4.move["slot"]) == "jM", "%s: M in the air does jM" % id)

	print("-- Y signature move")
	for id in ids:
		var sim5 := fresh(id, "iron_bastion", 150)
		var a5: Fighter = sim5.fighters[0]
		sim5.fighters[1].hp = 5000
		check(a5.def.style_move != null, "%s has a Y move" % id)
		a5.meter = 100
		run(sim5, 3, Inp.STYLE)
		check(a5.state != Fighter.S_ATTACK, "%s: Y without meter does nothing" % id)
		a5.meter = 600
		var hits5 := 0
		var evs5 := []
		var repress := -1
		var follows := 0
		for i in range(180):
			if repress > 0:
				repress -= 1
			var mask := 0
			if i == 0 or repress == 0:
				mask = Inp.STYLE
				if repress == 0:
					follows += 1
					repress = -1
			sim5.step(mask, 0)
			for e in sim5.events:
				evs5.append(e)
				if String(e["type"]) == "hit" and follows < 3 and repress < 0:
					repress = Fighter.STYLE_FOLLOW_FROM + 2
		hits5 = count(evs5, "hit")
		var followed := count(evs5, "style_follow")
		check(hits5 >= 2 or followed >= 1, "%s: Y follow-up comes out on another R (%d hits, %d follows, %s)" % [id, hits5, followed, String(a5.def.style_move["name"])])
		check(count(evs5, "nometer") == 0, "%s: no false 'nometer'" % id)

	print("-- no-meter feedback")
	var sim6 := fresh("byte_brawler", "iron_bastion", 400)
	var evs6 := run(sim6, 40, 0)
	var seq6 := [D, D | R, R, D, D | R, R | Inp.BL, 0, 0]
	var evs7 := []
	for m in seq6:
		sim6.step(int(m), 0)
		for e in sim6.events:
			evs7.append(e)
	check(count(evs7, "nometer") >= 1, "super motion without meter emits 'nometer'")

	print("-- chase: dash homes onto an airborne hitstun target")
	var simc := fresh("byte_brawler", "iron_bastion", 420)
	simc.fighters[1].enter_hit(48, false)
	simc.fighters[1].y = 90 * 100
	simc.fighters[1].vy = 0
	simc.fighters[1].hp = 5000
	var evc := []
	for i in range(50):
		simc.step(Inp.DASH if i == 0 else 0, 0)
		for e in simc.events:
			evc.append(e)
	check(count(evc, "chase") >= 1, "chase starts from dash vs airborne hitstun")
	check(count(evc, "hit") >= 1, "chase homes and connects")

	print("-- exchange: L+M spends a bar and crosses the opponent")
	var sime := fresh("byte_brawler", "iron_bastion", 220)
	var far: float = sime.fighters[1].px()
	sime.fighters[0].meter = 1000
	var eve := run(sime, 12, Inp.BL | Inp.BM)
	check(count(eve, "exchange") >= 1, "exchange fires on L+M")
	check(sime.fighters[0].px() > far, "exchange lands on the far side")
	check(sime.fighters[0].meter < 1000, "exchange spends meter")

	print("-- guard-cancel exchange")
	var simg := fresh("byte_brawler", "iron_bastion", 160)
	simg.fighters[0].enter_block(36, false)
	simg.fighters[0].meter = 1000
	var evg := run(simg, 14, Inp.BL | Inp.BM)
	check(count(evg, "exchange") >= 1, "exchange cancels blockstun")
	check(simg.fighters[0].state != Fighter.S_BLOCK, "blockstun ends on exchange")

	print("-- air dash once, forward or back")
	var sima := fresh("byte_brawler", "iron_bastion", 400)
	sima.fighters[0].y = 400 * 100
	sima.fighters[0].vy = 800
	sima.fighters[0].set_state(Fighter.S_AIR)
	sima.fighters[0].air_actions = 0
	sima.fighters[0].air_dash_used = false
	sima.fighters[0].air_mobility_used = false
	sima.fighters[0].meter = 1000
	var xa: float = sima.fighters[0].px()
	var eva := run(sima, 6, Inp.DASH)
	check(sima.fighters[0].state == Fighter.S_AIR_DASH, "forward air dash state")
	check(sima.fighters[0].air_dash_used, "air dash marks the jump as spent")
	check(sima.fighters[0].px() > xa + 20.0, "forward air dash covers space")
	check(count(eva, "air_dash") == 1, "one forward air dash event")
	for i in range(Fighter.AIR_DASH_TICKS + 2):
		sima.step(0, 0)
	check(sima.fighters[0].y > 0, "still airborne after first air dash")
	check(sima.fighters[0].state == Fighter.S_AIR, "returns to air after the dash")
	var ev2 := run(sima, 6, Inp.DASH)
	check(count(ev2, "air_dash") == 0, "second air dash in the same jump is refused")
	check(sima.fighters[0].state != Fighter.S_AIR_DASH, "second dash input does not re-enter air dash")

	var simb := fresh("byte_brawler", "iron_bastion", 400)
	simb.fighters[0].y = 400 * 100
	simb.fighters[0].vy = 800
	simb.fighters[0].set_state(Fighter.S_AIR)
	simb.fighters[0].air_dash_used = false
	simb.fighters[0].air_mobility_used = false
	simb.fighters[0].meter = 1000
	var xb: float = simb.fighters[0].px()
	run(simb, 6, Inp.DASH | Inp.LEFT)
	check(simb.fighters[0].state == Fighter.S_AIR_DASH, "back air dash state")
	check(simb.fighters[0].px() < xb - 20.0, "back air dash covers space")

	var sim66 := fresh("byte_brawler", "iron_bastion", 400)
	sim66.fighters[0].y = 400 * 100
	sim66.fighters[0].vy = 800
	sim66.fighters[0].set_state(Fighter.S_AIR)
	sim66.fighters[0].air_dash_used = false
	sim66.fighters[0].air_mobility_used = false
	sim66.fighters[0].meter = 1000
	var x66: float = sim66.fighters[0].px()
	for m in [Inp.RIGHT, 0, Inp.RIGHT, Inp.RIGHT, Inp.RIGHT, Inp.RIGHT]:
		sim66.step(int(m), 0)
	check(sim66.fighters[0].air_dash_used, "66 in air is a forward air dash")
	check(sim66.fighters[0].px() > x66 + 20.0, "66 air dash covers space")

	var sim44 := fresh("byte_brawler", "iron_bastion", 400)
	sim44.fighters[0].y = 400 * 100
	sim44.fighters[0].vy = 800
	sim44.fighters[0].set_state(Fighter.S_AIR)
	sim44.fighters[0].air_dash_used = false
	sim44.fighters[0].air_mobility_used = false
	sim44.fighters[0].meter = 1000
	var x44: float = sim44.fighters[0].px()
	for m in [Inp.LEFT, 0, 0, Inp.LEFT, Inp.LEFT, Inp.LEFT, Inp.LEFT]:
		sim44.step(int(m), 0)
	check(sim44.fighters[0].air_dash_used, "44 in air is a back air dash")
	check(sim44.fighters[0].px() < x44 - 20.0, "44 air dash covers space")

	print("-- high jump from crouch is taller than a normal jump")
	var simn := fresh("byte_brawler", "iron_bastion", 400)
	for i in range(30):
		simn.step(Inp.UP, 0)
	var yn: int = simn.fighters[0].y
	var simh := fresh("byte_brawler", "iron_bastion", 400)
	for i in range(8):
		simh.step(Inp.DOWN, 0)
	for i in range(30):
		simh.step(Inp.UP, 0)
	check(simh.fighters[0].y > yn + 40 * 100, "high jump peak exceeds a normal jump (%d vs %d)" % [simh.fighters[0].y, yn])

	print("-- double jump is the one extra air mobility, not stacked with air dash")
	var simdj := fresh("byte_brawler", "iron_bastion", 400)
	for i in range(8):
		simdj.step(Inp.UP, 0)
	simdj.step(0, 0)
	var y_hop: int = simdj.fighters[0].y
	var vy_hop: int = simdj.fighters[0].vy
	simdj.step(Inp.UP, 0)
	check(simdj.fighters[0].double_jumped, "second up press is a double jump")
	check(simdj.fighters[0].vy > vy_hop, "double jump adds lift (%d -> %d)" % [vy_hop, simdj.fighters[0].vy])
	check(simdj.fighters[0].y >= y_hop, "double jump does not drop them")
	check(simdj.fighters[0].air_mobility_used, "double jump spends the air-mobility slot")
	var evdj := run(simdj, 6, Inp.DASH)
	check(count(evdj, "air_dash") == 0, "air dash is refused after a double jump")
	check(simdj.fighters[0].state != Fighter.S_AIR_DASH, "cannot air dash after a double jump")

	var simxd := fresh("byte_brawler", "iron_bastion", 400)
	simxd.fighters[0].y = 400 * 100
	simxd.fighters[0].vy = 800
	simxd.fighters[0].set_state(Fighter.S_AIR)
	simxd.fighters[0].air_dash_used = false
	simxd.fighters[0].air_mobility_used = false
	simxd.fighters[0].meter = 1000
	run(simxd, 4, Inp.DASH)
	check(simxd.fighters[0].air_mobility_used, "air dash spends the air-mobility slot")
	var vy_dash: int = simxd.fighters[0].vy
	for i in range(Fighter.AIR_DASH_TICKS + 2):
		simxd.step(0, 0)
	simxd.step(Inp.UP, 0)
	check(not simxd.fighters[0].double_jumped, "double jump is refused after an air dash")
	check(simxd.fighters[0].vy <= vy_dash + 80, "no second hop after an air dash")

	print("-- jump flip is on the double jump, not the first apex")
	var simfl := fresh("byte_brawler", "iron_bastion", 400)
	var flipper: Fighter = simfl.fighters[0]
	flipper.jump_dir = 1
	flipper.jump_vy0 = Fighter.JUMP_VY
	flipper.vy = 0
	flipper.double_jumped = false
	flipper.double_jump_tick = 0
	var flip_clip := flipper._jump_air_clip()
	var apex_cel := flipper._jump_arc_cel(flip_clip)
	flipper.double_jumped = true
	flipper.double_jump_tick = 1
	flipper.vy = Fighter.JUMP_VY
	var dj_cel := flipper._jump_arc_cel(flip_clip)
	var air_cels := maxi(flipper.def.clip_cels(flip_clip) - flipper._jump_land_cels(flip_clip), 1)
	var flip_cel := air_cels / 2
	check(apex_cel < flip_cel, "first jump apex skips the somersault (cel %d < %d)" % [apex_cel, flip_cel])
	check(dj_cel >= flip_cel, "double jump starts on the flip (cel %d >= %d)" % [dj_cel, flip_cel])

	print("-- jump cancel grounded normals on hit, not on block")
	var simjc := fresh("byte_brawler", "iron_bastion", 140)
	simjc.fighters[1].hp = 5000
	var jc: Fighter = simjc.fighters[0]
	jc.start_move(jc.def.normals["5L"], false)
	jc.hitstop = 0
	var jc_ok := false
	for i in range(40):
		var jc_in := Inp.UP if (jc.move_hit and not jc.move_blocked) else 0
		simjc.step(jc_in, 0)
		if jc.state == Fighter.S_PREJUMP or (jc.state == Fighter.S_AIR and jc.y > 0):
			jc_ok = true
			break
	check(jc.move_hit and not jc.move_blocked, "5L connected")
	check(jc_ok, "hit 5L jump-cancels into the air")

	var simjb := fresh("byte_brawler", "iron_bastion", 140)
	var jb: Fighter = simjb.fighters[0]
	jb.start_move(jb.def.normals["5L"], false)
	jb.hitstop = 0
	var jb_early := false
	for i in range(int(jb.def.normals["5L"]["total"])):
		simjb.step(Inp.UP, Inp.RIGHT)
		if jb.state == Fighter.S_PREJUMP:
			jb_early = true
			break
	check(jb.move_blocked, "5L was blocked")
	check(not jb_early, "blocked 5L does not jump-cancel")

	print("-- air L+K always plays the grab, and connects at the same height")
	var simaw := fresh("byte_brawler", "iron_bastion", 700)
	simaw.fighters[0].y = 220 * 100
	simaw.fighters[0].vy = 900
	simaw.fighters[0].set_state(Fighter.S_AIR)
	var evaw := run(simaw, 4, Inp.BL | Inp.BK)
	check(simaw.fighters[0].state == Fighter.S_ATTACK, "air X+A starts an attack")
	check(simaw.fighters[0].move != null and String(simaw.fighters[0].move.get("slot", "")) == "throw", "air grab animation plays even on a miss")
	check(count(evaw, "grab") == 0, "far air grab does not connect")

	print("-- surge break from hitstun")
	var sims := fresh("byte_brawler", "iron_bastion", 150)
	sims.fighters[0].enter_hit(40, false)
	sims.fighters[0].meter = 2000
	var evs8 := run(sims, 8, Inp.PARRY)
	check(count(evs8, "surge") >= 1, "surge fires from hitstun")
	check(sims.fighters[0].state != Fighter.S_HIT, "surge leaves hitstun")
	check(sims.fighters[0].buff > 0, "surge applies the buff")

	print("-- approach chase: M+H homes from neutral")
	var simap := fresh("byte_brawler", "iron_bastion", 520)
	simap.fighters[1].hp = 5000
	var evap := run(simap, 40, Inp.BM | Inp.BH)
	check(count(evap, "chase") >= 1, "M+H starts Chase from neutral")
	check(count(evap, "hit") >= 1, "neutral Chase homes and connects")

	print("-- crash grab: L+H is unblockable and marks the combo")
	var simcr := fresh("byte_brawler", "iron_bastion", 140)
	simcr.fighters[1].hp = 5000
	var evcr := run(simcr, 30, Inp.BL | Inp.BH)
	check(count(evcr, "hit") >= 1, "crash grab connects")
	check(simcr.fighters[1].crash_taken, "crash grab marks the defender")
	var evcr2 := run(simcr, 20, Inp.BL | Inp.BH)
	check(count(evcr2, "hit") == 0, "second crash grab in the same combo is denied")

	print("-- throw: L+K grabs, then tosses left / right / up")
	for id in ids:
		var d := FighterDef.load_by_id(id)
		check(d.throw_move != null, "%s has a throw" % id)
	var simtr := fresh("byte_brawler", "iron_bastion", 140)
	simtr.fighters[1].hp = 5000
	var evtr := run(simtr, 8, Inp.BL | Inp.BK)
	evtr.append_array(run(simtr, 44, Inp.RIGHT))
	check(count(evtr, "grab") >= 1, "L+K grabs first")
	check(count(evtr, "throw") >= 1, "hold becomes a throw")
	check(simtr.fighters[1].y > 0, "defender is launched")
	check(simtr.fighters[1].vx > 0, "hold right throws right")
	var simtl := fresh("byte_brawler", "iron_bastion", 140)
	simtl.fighters[1].hp = 5000
	run(simtl, 8, Inp.BL | Inp.BK)
	run(simtl, 44, Inp.LEFT)
	check(simtl.fighters[1].vx < 0, "hold left throws left")
	var simtu := fresh("byte_brawler", "iron_bastion", 140)
	simtu.fighters[1].hp = 5000
	run(simtu, 8, Inp.BL | Inp.BK)
	run(simtu, 44, Inp.UP)
	check(simtu.fighters[1].vy > 400 or simtu.fighters[1].y > 200 * 100, "hold up throws up")
	check(simtu.fighters[1].hit_pose == "thrown_up" or simtu.fighters[1].hit_pose == "thrown", "up toss uses a thrown clip")

	print("-- throw follow-up: dash after toss can chase")
	var simch := fresh("byte_brawler", "iron_bastion", 140)
	simch.fighters[1].hp = 5000
	run(simch, 8, Inp.BL | Inp.BK)
	run(simch, 44, Inp.RIGHT)
	var evch := []
	for i in range(20):
		evch.append_array(run(simch, 1, Inp.DASH if (i % 2) == 0 else 0))
	check(count(evch, "chase") + count(evch, "dash") >= 1, "dash after throw follows")
	check(simch.fighters[1].juggle_open() or simch.fighters[1].state == Fighter.S_HIT or simch.fighters[1].state == Fighter.S_FALL, "defender stays catchable if they do not tech")

	print("-- throw break: L+K during throw startup separates both")
	var simtech := fresh("byte_brawler", "iron_bastion", 140)
	simtech.fighters[1].hp = 5000
	var evtech: Array = []
	evtech.append_array(run(simtech, 2, Inp.BL | Inp.BK, 0))
	evtech.append_array(run(simtech, 1, Inp.BL | Inp.BK, Inp.BL | Inp.BK))
	evtech.append_array(run(simtech, 20, 0, 0))
	check(count(evtech, "throw_break") >= 1, "L+K inside throw startup breaks the throw")
	check(count(evtech, "throw") == 0, "broken throw never lands")
	check(simtech.fighters[1].hp == 5000, "no damage after a throw break")

	print("-- reflect: back+K turns an incoming projectile")
	var simrf := fresh("byte_brawler", "iron_bastion", 400)
	var shot := {
		"kind": "projectile", "tier": "regular", "dmg": 40, "hs": 6, "push": 4, "adv_h": 0, "adv_b": -2,
		"level": "mid", "unblockable": false, "air": false, "heavy": false, "kd": false, "launch": 0,
		"total": 20, "fx": ""
	}
	simrf.spawn_projectile(simrf.fighters[1], shot)
	simrf.projs[0]["x"] = simrf.fighters[0].x + 180 * 100
	simrf.projs[0]["vx"] = -800
	var evrf := run(simrf, 24, Inp.LEFT | Inp.BK)
	check(count(evrf, "reflect") >= 1, "incoming shot is reflected")
	var owned := false
	for p in simrf.projs:
		if int(p["owner"]) == 0:
			owned = true
	check(owned or count(evrf, "reflect") >= 2 or count(evrf, "hit") >= 1, "reflected shot is turned or connects for P1")

	print("-- hit feel banks (light vs heavy vs kick)")
	var evfeel_l := force_normal("byte_brawler", "5L", 0, 90)
	var evfeel_h := force_normal("byte_brawler", "5H", 0, 90)
	var evfeel_k := force_normal("byte_brawler", "5K", 0, 90)
	var fl := ""
	var fh := ""
	var fk := ""
	for e in evfeel_l:
		if String(e.get("type", "")) == "hit":
			fl = String(e.get("feel", ""))
	for e in evfeel_h:
		if String(e.get("type", "")) == "hit":
			fh = String(e.get("feel", ""))
	for e in evfeel_k:
		if String(e.get("type", "")) == "hit":
			fk = String(e.get("feel", ""))
	check(fl == "light", "5L reports light feel")
	check(fh == "heavy", "5H reports heavy feel")
	check(fk == "kick", "5K reports kick feel")

	print("-- close-range 5L connects (body-to-fist box, not fist-only)")
	var evcl := force_normal("byte_brawler", "5L", 0, 90)
	check(count(evcl, "hit") >= 1, "5L hits at touching range")
	var d5 := FighterDef.load_by_id("byte_brawler")
	check(d5.normals.has("5M"), "standing medium exists")
	check(String(d5.normals["5L"]["clip"]) != String(d5.normals["5L2"]["clip"]), "5L and 5L2 use different clips")
	check(d5.has_clip("stand_block") and d5.has_clip("crouch_block"), "stand and crouch block clips exist")

	print("-- parry opens the attacker")
	var simp := fresh("byte_brawler", "iron_bastion", 120)
	var defn: Fighter = simp.fighters[1]
	if defn.def.parry_move != null:
		defn.start_move(defn.def.parry_move, false)
		run(simp, 2)
		simp.fighters[0].start_move(simp.fighters[0].def.normals["5L"], false)
		var evp := run(simp, 16)
		check(count(evp, "parry") >= 1, "parry event fires")
		check(simp.fighters[0].state == Fighter.S_HIT, "attacker is opened (hitstun)")
		check(simp.fighters[1].state != Fighter.S_ATTACK or simp.fighters[1].move == null, "defender is free after parry")

	print("-- clash: simultaneous strikes cancel damage")
	var simx := fresh("byte_brawler", "iron_bastion", 110)
	simx.fighters[0].hp = 5000
	simx.fighters[1].hp = 5000
	var hp0: int = simx.fighters[0].hp
	var hp1: int = simx.fighters[1].hp
	simx.fighters[0].start_move(simx.fighters[0].def.normals["5H"], false)
	simx.fighters[1].start_move(simx.fighters[1].def.normals["5H"], false)
	var evx := run(simx, 24)
	check(count(evx, "clash") >= 1, "same-time heavies clash")
	check(simx.fighters[0].hp == hp0 and simx.fighters[1].hp == hp1, "clash deals no damage")

	print("RESULT: %s (%d failures)" % ["PASS" if fails == 0 else "FAIL", fails])
	quit(0 if fails == 0 else 1)
