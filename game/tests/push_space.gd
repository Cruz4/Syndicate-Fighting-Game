extends SceneTree
## Walk two fighters together and confirm they stop with a visible stance gap.
##   godot --headless --path game --script res://tests/push_space.gd

var fails := 0

func check(cond: bool, msg: String) -> void:
	if cond:
		print("  ok   ", msg)
	else:
		print("  FAIL ", msg)
		fails += 1

func _init() -> void:
	_walk_in("commodious_spells", "byte_brawler")
	_walk_in("byte_brawler", "iron_bastion")
	_jab_at_lockout("byte_brawler")
	print("FAILS ", fails)
	quit(1 if fails else 0)

func _walk_in(id0: String, id1: String) -> void:
	var sim := MatchSim.new()
	sim.setup(id0, id1)
	while sim.phase != MatchSim.PH_FIGHT:
		sim.step(0, 0)
	sim.fighters[0].x = -40 * 50
	sim.fighters[1].x = 40 * 50
	sim.fighters[0].facing = 1
	sim.fighters[1].facing = -1
	for i in range(80):
		sim.step(Inp.RIGHT, Inp.LEFT)
	var a: Fighter = sim.fighters[0]
	var b: Fighter = sim.fighters[1]
	var gap := absf(b.px() - a.px())
	var need := a.push_half() + b.push_half()
	check(gap + 1.5 >= need, "%s vs %s lockout %.1f (need %.1f)" % [id0, id1, gap, need])
	check(gap >= 170.0, "%s vs %s stand at least 170px (was ~108). got %.1f" % [id0, id1, gap])
	check(not a.hurt_rect().intersects(b.hurt_rect().grow(-8.0)), "%s vs %s cores do not nest" % [id0, id1])
	print("       %s vs %s  gap=%.1f  push=%.1f+%.1f" % [id0, id1, gap, a.push_half(), b.push_half()])

func _jab_at_lockout(id0: String) -> void:
	var sim := MatchSim.new()
	sim.setup(id0, "iron_bastion")
	while sim.phase != MatchSim.PH_FIGHT:
		sim.step(0, 0)
	var a: Fighter = sim.fighters[0]
	var b: Fighter = sim.fighters[1]
	var gap := int(a.push_half() + b.push_half())
	a.x = -gap * 50
	b.x = gap * 50
	a.facing = 1
	b.facing = -1
	a.start_move(a.def.normals["5L"], false)
	var hits := 0
	for i in range(int(a.move["total"]) + 8):
		sim.step(0, 0)
		for e in sim.events:
			if String(e.get("type", "")) == "hit":
				hits += 1
	check(hits >= 1, "%s 5L still reaches at the new lockout" % id0)
