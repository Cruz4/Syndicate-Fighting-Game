extends SceneTree
## Grab must pin, hold, then toss the stick way — and not get shoved to stance lockout.
##   godot --headless --path game --script res://tests/throw_hold.gd

var fails := 0

func check(cond: bool, msg: String) -> void:
	if cond:
		print("  ok   ", msg)
	else:
		print("  FAIL ", msg)
		fails += 1

func _init() -> void:
	var sim := MatchSim.new()
	sim.setup("commodious_spells", "byte_brawler")
	while sim.phase != MatchSim.PH_FIGHT:
		sim.step(0, 0)
	var a: Fighter = sim.fighters[0]
	var b: Fighter = sim.fighters[1]
	a.x = -80 * 50
	b.x = 80 * 50
	a.facing = 1
	b.facing = -1
	a.start_move(a.throw_move, false)
	var pinned := false
	var tossed := false
	var min_gap := 9999.0
	for i in range(80):
		var stick := Inp.UP if i > 8 else 0
		sim.step(stick, 0)
		if b.hit_pose == "grabbed":
			pinned = true
			min_gap = minf(min_gap, absf(b.px() - a.px()))
		if b.hit_pose.begins_with("thrown"):
			tossed = true
			break
	check(pinned, "victim enters grabbed")
	check(min_gap < 160.0, "hold stays in the hands (gap %.1f, was shoved to ~220)" % min_gap)
	check(tossed, "toss after the hold")
	check(b.vy > 1800, "up-stick launches up (vy %d)" % b.vy)
	print("FAILS ", fails)
	quit(1 if fails else 0)
