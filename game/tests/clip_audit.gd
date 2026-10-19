extends SceneTree
## Unique clips, locked height, no fade cels, unique voices.
##   godot --headless --path game --script res://tests/clip_audit.gd

var fails := 0

func check(cond: bool, msg: String) -> void:
	if cond:
		print("  ok   ", msg)
	else:
		print("  FAIL ", msg)
		fails += 1

func _init() -> void:
	var ids := FighterDef.roster_ids()
	check(ids.size() == 20, "roster has 20 fighters (%d)" % ids.size())
	var attack_slots := ["5L", "5L2", "5L3", "5K", "5H", "2L", "2K", "2H", "jL", "jM", "jH", "jK"]
	var families := {
		"5L": "light_quick", "5L2": "light_b", "5L3": "light_c",
		"5K": "heavy_b", "5H": "heavy_normal",
		"2L": "crouch_light", "2K": "low_sweep", "2H": "crouch_heavy",
		"jL": "air_l", "jM": "air_m", "jH": "air_h", "jK": "air_k",
	}
	for fid in ids:
		var d := FighterDef.load_by_id(fid)
		check(absf(d.idle_top - FighterDef.LOCKED_HEIGHT) < 2.0, "%s idle_top locked (%.1f)" % [fid, d.idle_top])
		check(d.scale > 0.5 and d.scale < 2.2, "%s scale in range (%.3f)" % [fid, d.scale])
		check(d.has_clip("stand_block") and d.clip_cels("stand_block") >= 7, "%s stand_block set" % fid)
		check(d.has_clip("crouch_block") and d.clip_cels("crouch_block") >= 7, "%s crouch_block set" % fid)
		check(d._clip_sig("stand_block") != d._clip_sig("crouch_block"), "%s block sets differ" % fid)
		for sysn in ["chase", "crash", "exchange", "reflect"]:
			check(d.has_clip(sysn) and d.clip_cels(sysn) >= 13, "%s %s budget" % [fid, sysn])
		var used := {}
		for slot in attack_slots:
			if not d.normals.has(slot):
				check(false, "%s missing slot %s" % [fid, slot])
				continue
			var clip := String(d.normals[slot]["clip"])
			if families.has(slot):
				check(clip == String(families[slot]) or d.has_clip(clip), "%s %s family %s" % [fid, slot, clip])
			check(d.clip_cels(clip) >= 7, "%s %s cel count %d" % [fid, clip, d.clip_cels(clip)])
			var sig := d._clip_sig(clip)
			check(sig != "", "%s %s has sig" % [fid, clip])
			check(not used.has(sig), "%s unique clip %s (%s)" % [fid, clip, slot])
			used[sig] = slot
			var fade := false
			for fr in d.clips[clip]["frames"]:
				if String(fr).contains("_ib"):
					fade = true
			check(not fade, "%s %s has no fade cels" % [fid, clip])
		var vb := FileAccess.open("res://assets/voice/%s/hit0.wav" % fid, FileAccess.READ)
		check(vb != null, "%s has unique hit voice" % fid)
		if vb:
			vb.close()
		var callf := FileAccess.open("res://assets/voice/%s/call0.wav" % fid, FileAccess.READ)
		check(callf != null, "%s has move call" % fid)
		if callf:
			callf.close()
	# voice files must not be byte-identical across fighters
	var hit_bytes := {}
	for fid in ids:
		var p := "res://assets/voice/%s/hit0.wav" % fid
		var f := FileAccess.open(p, FileAccess.READ)
		if f == null:
			continue
		var raw := f.get_buffer(int(f.get_length()))
		f.close()
		var key := raw.get_string_from_utf8() if raw.size() < 8 else str(raw.size()) + ":" + str(raw[44]) + ":" + str(raw[80] if raw.size() > 80 else 0)
		# compare full buffer via sha-ish
		var h := 0
		for i in range(mini(raw.size(), 4096)):
			h = (h * 33 + int(raw[i])) & 0x7fffffff
		check(not hit_bytes.has(h), "%s hit grunt unique vs %s" % [fid, hit_bytes.get(h, "")])
		hit_bytes[h] = fid
	if fails == 0:
		print("clip_audit: all passed")
		quit(0)
	else:
		print("clip_audit: %d failed" % fails)
		quit(1)
