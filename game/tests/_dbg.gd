extends SceneTree

func _init() -> void:
	for id in ["iron_bastion", "byte_brawler"]:
		var d := FighterDef.load_by_id(id)
		for s in ["jL", "jM", "jH", "jK"]:
			var m: Dictionary = d.normals[s]
			print(id, " ", s, " hb=", m["hitbox"], " su/ac/rc=", m["startup"], "/", m["active"], "/", m["recovery"], " cels=", m.get("cels"), " clip=", m.get("clip", ""))
		var c: Dictionary = d.clips["air_h"]
		print("air_h ticks=", c["ticks"])
		for b in c["boxes"]:
			print("   box=", b)
	quit()
