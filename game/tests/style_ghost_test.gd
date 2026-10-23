extends SceneTree
## Habit table: record a situation, roll it back, and make the ghost press that button.
##   godot --headless --path game --script res://tests/style_ghost_test.gd

const TEST_ID := "style_ghost_test"

var fails := 0

func check(cond: bool, msg: String) -> void:
	if cond:
		print("  ok   ", msg)
	else:
		print("  FAIL ", msg)
		fails += 1

func fresh(gap: int = 150) -> MatchSim:
	var sim := MatchSim.new()
	sim.setup("byte_brawler", "byte_brawler")
	while sim.phase != MatchSim.PH_FIGHT:
		sim.step(0, 0)
	sim.fighters[0].x = -gap * 50
	sim.fighters[1].x = gap * 50
	sim.fighters[0].form_base_id = TEST_ID
	sim.fighters[1].form_base_id = TEST_ID
	return sim

func _init() -> void:
	var g := StyleGhost.for_id(TEST_ID)
	g.wipe()
	print("-- pick follows the habit")
	g.note("mid|neu|neu", "backdash", 4)
	g.note("mid|neu|neu", "backdash", 4)
	var rng := RandomNumberGenerator.new()
	rng.seed = 1
	var got := g.pick("mid|neu|neu", rng)
	check(got == "backdash", "dominant action is backdash, got %s" % got)
	check(g.pick("far|air|neu", rng) == "", "a thin situation stays empty")
	check(g.pick("far|neu|atk", rng) == "backdash", "same self-state fills in from other ranges")

	print("-- save and load")
	g.save()
	StyleGhost.release(TEST_ID)
	var loaded := StyleGhost.for_id(TEST_ID)
	check(loaded.samples == 8, "loaded sample count, got %d" % loaded.samples)
	check(loaded.pick("mid|neu|neu", rng) == "backdash", "loaded table still picks backdash")
	loaded.wipe()
	StyleGhost.release(TEST_ID)

	print("-- a real light is filed under the situation it came from")
	var sim := fresh(80)
	var me: Fighter = sim.fighters[1]
	var opp: Fighter = sim.fighters[0]
	me.start_move(me.def.normals["5L"], false)
	StyleGhost.observe(me, opp, Fighter.S_IDLE)
	var recorded := StyleGhost.for_id(TEST_ID)
	var key := StyleGhost.situation(me, opp, Fighter.S_IDLE)
	check(recorded.bins.has(key), "situation %s was recorded" % key)
	var bin: Dictionary = recorded.bins.get(key, {})
	check(int(bin.get("n:5L", 0)) >= 4, "5L is the recorded action")
	me.move = null
	me.set_state(Fighter.S_IDLE)
	me.start_move(me.def.normals["5H"], false)
	var before := recorded.samples
	StyleGhost.observe(me, opp, Fighter.S_IDLE)
	check(recorded.samples == before, "a held-B heavy waits for the release")

	print("-- ghost brain presses the habit, not a random poke")
	recorded.wipe()
	var key2 := StyleGhost.situation(me, opp, me.state)
	# start_move left P2 in an attack. Put them back in neutral for the decision.
	me.move = null
	me.set_state(Fighter.S_IDLE)
	key2 = StyleGhost.situation(me, opp, me.state)
	for _i in range(2):
		recorded.note(key2, "backdash", 4)
	var brain := CpuBrain.new(1)
	brain.mode = 5
	brain.ghost = recorded
	var mask := brain.next_input(me, opp, sim)
	check(mask == Inp.BACKDASH, "ghost opens with backdash, got %d" % mask)

	recorded.wipe()

	print("-- a copied held B is a real hold, not a tap")
	var hold_key := StyleGhost.situation(me, opp, me.state)
	recorded.note(hold_key, "h:5H", 8)
	var ghost := CpuBrain.new(2)
	ghost.mode = 5
	ghost.ghost = recorded
	var held := ghost.next_input(me, opp, sim)
	check((held & Inp.BH) != 0, "ghost holds B, got %d" % held)
	check(ghost.queue.size() > 40, "the hold lasts, queued %d" % ghost.queue.size())

	print("-- a cocked B gets hit, not walked away from")
	var live := fresh(70)
	var p1: Fighter = live.fighters[0]
	var p2: Fighter = live.fighters[1]
	var cpu := CpuBrain.new(3)
	cpu.mode = 1
	cpu.level = 0.32
	var cocked := false
	var answers := 0
	var retreats := 0
	for _i in range(50):
		var m := 0
		if p1.heavy_cocked:
			cocked = true
			m = cpu.next_input(p2, p1, live)
			var buttons := Inp.BL | Inp.BK | Inp.BH | Inp.BM | Inp.DASH | Inp.BACKDASH | Inp.UP
			if (m & buttons) != 0:
				answers += 1
			elif (m & p2.back_bit()) != 0:
				retreats += 1
		live.step(Inp.BH, m if p1.heavy_cocked else 0)
	check(cocked, "holding B cocks the heavy")
	check(answers > retreats, "cpu answers the cock (%d hits, %d retreats)" % [answers, retreats])

	StyleGhost.release(TEST_ID)
	var leftover := FileAccess.file_exists("user://style/%s.json" % TEST_ID)
	check(not leftover, "test profile is removed")

	print("RESULT: %s (%d failures)" % ["PASS" if fails == 0 else "FAIL", fails])
	quit(0 if fails == 0 else 1)
