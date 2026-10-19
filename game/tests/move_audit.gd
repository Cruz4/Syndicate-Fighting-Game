extends SceneTree
## Forces every move of every fighter at a range of distances against a standing dummy and reports
## where it connects.   godot --headless --path game --script res://tests/move_audit.gd

const DISTS := [60, 90, 120, 150, 180, 210, 240, 280, 320, 380, 440, 520]

func _init() -> void:
	Inp.setup()
	var only := ""
	for a in OS.get_cmdline_user_args():
		if a.begins_with("--only="):
			only = a.substr(7)
	var total := 0
	var dead := 0
	for id in FighterDef.roster_ids():
		if only != "" and id != only:
			continue
		var d := FighterDef.load_by_id(id)
		var moves := []
		for k in d.normals.keys():
			moves.append(d.normals[k])
		for m in d.specials:
			moves.append(m)
		print("== %s" % id)
		for m in moves:
			total += 1
			var res := probe(id, m)
			var mark := ""
			var kind := String(m["kind"])
			if res["hit_d"].is_empty() and res["block_d"].is_empty():
				if kind in ["teleport", "buff", "parry"]:
					mark = "(utility) fx=%s" % str(res["util"])
				else:
					mark = "  <<<< NEVER CONNECTS"
					dead += 1
			print("  %-26s %-9s %-9s su/ac/rc=%d/%d/%d dmg=%s reach hit=%s %s" % [
				String(m["name"]), kind, String(m["tier"]), int(m["startup"]), int(m["active"]), int(m["recovery"]),
				str(res["dmg"]), range_str(res["hit_d"]), mark])
	print("MOVES=%d  NEVER_CONNECT=%d" % [total, dead])
	quit(0)

func range_str(a: Array) -> String:
	if a.is_empty():
		return "-"
	return "%d..%d" % [a[0], a[a.size() - 1]]

func probe(id: String, m: Dictionary) -> Dictionary:
	var hit_d := []
	var block_d := []
	var dmg := 0
	var util := ""
	for dist in DISTS:
		var sim := MatchSim.new()
		sim.setup(id, "nocturne" if id != "nocturne" else "iron_bastion")
		while sim.phase != MatchSim.PH_FIGHT:
			sim.step(0, 0)
		var a: Fighter = sim.fighters[0]
		var b: Fighter = sim.fighters[1]
		a.x = -dist * 50
		b.x = dist * 50
		a.meter = 3000
		b.facing = -1
		if bool(m["air"]) or bool(m["air_only"]):
			a.y = 90 * 100
			a.vy = 200
			a.set_state(Fighter.S_AIR)
		a.start_move(m, false)
		a.hitstop = 0
		sim.events.clear()
		var got := false
		for t in range(int(m["total"]) + 60):
			sim.step(0, 0)
			for e in sim.events:
				if e["type"] == "hit" and int(e["attacker"]) == 0:
					got = true
					dmg = maxi(dmg, int(e["dmg"]))
				elif e["type"] == "teleport" or e["type"] == "buff":
					util = String(e["type"])
			if got:
				break
		if got:
			hit_d.append(dist)
	return {"hit_d": hit_d, "block_d": block_d, "dmg": dmg, "util": util}
