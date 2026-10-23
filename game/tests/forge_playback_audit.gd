extends SceneTree
## Forge fighter: clips have cels; at least one normal connects at footsies in sim.
##   godot --headless --path game --script res://tests/forge_playback_audit.gd -- --forge=JOB_ID

var fails := 0

func check(cond: bool, msg: String) -> void:
	if cond:
		print("  ok   ", msg)
	else:
		print("  FAIL ", msg)
		fails += 1

func _init() -> void:
	Inp.setup()
	var fid := ""
	for a in OS.get_cmdline_user_args():
		if a.begins_with("--forge="):
			fid = a.substr(8)
	if fid == "":
		print("forge_playback_audit: pass --forge=job_id")
		quit(1)
	var path := FighterDef.forge_fighter_json_path(fid)
	check(FileAccess.file_exists(path), "%s json %s" % [fid, path])
	var d := FighterDef.load_by_id(fid)
	for clip_key in d.clips.keys():
		var n := d.clip_cels(String(clip_key))
		check(n >= 1, "%s %s has %d cels" % [fid, clip_key, n])
	var probe_id := "byte_brawler" if fid != "byte_brawler" else "nocturne"
	var got := false
	for slot in ["5L", "5H", "2L", "2H"]:
		if not d.normals.has(slot):
			continue
		var m: Dictionary = d.normals[slot]
		var sim := MatchSim.new()
		sim.setup(fid, probe_id)
		while sim.phase != MatchSim.PH_FIGHT:
			sim.step(0, 0)
		var a: Fighter = sim.fighters[0]
		var b: Fighter = sim.fighters[1]
		a.x = -140 * 50
		b.x = 140 * 50
		a.start_move(m, false)
		for t in range(int(m["total"]) + 40):
			sim.step(0, 0)
			for e in sim.events:
				if e["type"] == "hit" and int(e["attacker"]) == 0:
					got = true
					break
			if got:
				break
		if got:
			break
	check(got or d.normals.is_empty(), "%s connects at footsies (or no normals)" % fid)
	if fails == 0:
		print("forge_playback_audit: all passed for %s" % fid)
		quit(0)
	print("forge_playback_audit: %d failed" % fails)
	quit(1)
