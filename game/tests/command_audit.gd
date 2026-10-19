extends SceneTree
## Feeds every move's command as real button presses (keyboard-style masks) and checks it starts.
##   godot --headless --path game --script res://tests/command_audit.gd

var fails := 0
var total := 0

func _init() -> void:
	Inp.setup()
	var brain := CpuBrain.new(1)
	for id in FighterDef.roster_ids():
		var d := FighterDef.load_by_id(id)
		print("== %s" % id)
		var cmds := []
		for m in d.specials:
			cmds.append([String(m["name"]), String(m["command"]), bool(m["air_only"]), String(m["tier"])])
		cmds.append(["Pixel", "Y", false, "style"])
		for c in cmds:
			total += 1
			var ok := try_cmd(id, String(c[0]), String(c[1]), bool(c[2]), String(c[3]), brain)
			print("  %-26s %-9s %-8s %s" % [c[0], c[1], c[3], "ok" if ok else "<<<< DID NOT START"])
			if not ok:
				fails += 1
	print("COMMANDS=%d  FAILED=%d" % [total, fails])
	quit(0)

func try_cmd(id: String, mname: String, cmd: String, air_only: bool, tier: String, brain: CpuBrain) -> bool:
	var sim := MatchSim.new()
	sim.setup(id, "iron_bastion")
	while sim.phase != MatchSim.PH_FIGHT:
		sim.step(0, 0)
	var a: Fighter = sim.fighters[0]
	a.x = -150 * 50
	sim.fighters[1].x = 150 * 50
	sim.fighters[1].hp = 9999
	a.meter = 3000
	if air_only:
		a.y = 160 * 100
		a.vy = 0
		a.set_state(Fighter.S_AIR)
	var masks: Array
	if cmd == "Y":
		masks = [Inp.STYLE, 0]
	else:
		masks = brain.macro(cmd, 1)
	# pre-roll a few neutral ticks so the buffer is clean
	for i in range(6):
		sim.step(0, 0)
	var started := false
	var seen := ""
	for m in masks:
		sim.step(int(m), 0)
		if a.move != null:
			seen = String(a.move["name"])
			if cmd == "Y":
				started = a.move["style"]
			elif tier == "regular" or tier == "super" or tier == "finisher":
				started = a.move["tier"] == tier and a.move["name"] == mname
	for i in range(20):
		sim.step(0, 0)
		if a.move != null:
			seen = String(a.move["name"])
			if cmd == "Y":
				started = started or bool(a.move["style"])
			else:
				started = started or (a.move["name"] == mname)
	if not started:
		print("      (saw move '%s', state %d)" % [seen, a.state])
	return started
