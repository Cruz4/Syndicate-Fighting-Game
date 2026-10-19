extends SceneTree
## Combo / move-list prompts follow the current pad or keyboard binds.
##   godot --headless --path game --script res://tests/bind_labels.gd

func _init() -> void:
	Inp.setup()
	BindLabels.load()
	preload("res://scripts/view/hud.gd")
	preload("res://scripts/start_menu.gd")
	preload("res://scripts/input_hub.gd")
	var fails := 0
	BindLabels.mode = BindLabels.MODE_PAD
	var pad := BindLabels.notation("2L > 5L > 5H xx [Byte Kick]", 0)
	if pad.find("X") < 0:
		print("  FAIL pad light should be X, got ", pad)
		fails += 1
	else:
		print("  ok   pad light string: ", pad)
	if pad.find("B") < 0:
		print("  FAIL pad heavy should be B, got ", pad)
		fails += 1
	if pad.find("5L") >= 0 or pad.find("2L") >= 0:
		print("  FAIL pad string still has raw L slots: ", pad)
		fails += 1
	if pad.find("Byte Kick") < 0:
		print("  FAIL named move dropped: ", pad)
		fails += 1
	var qcf := BindLabels.command("236K", 0)
	if qcf.find("A") < 0:
		print("  FAIL 236K kick should be A, got ", qcf)
		fails += 1
	else:
		print("  ok   pad 236K: ", qcf)
	BindLabels.mode = BindLabels.MODE_KEY
	var key := BindLabels.notation("2L > 5L > 5H", 0)
	if key.find("J") < 0:
		print("  FAIL key light should be J, got ", key)
		fails += 1
	else:
		print("  ok   key light string: ", key)
	if key.find("L") < 0:
		print("  FAIL key heavy should be L, got ", key)
		fails += 1
	var routes: Array = BindLabels.routes_for("byte_brawler")
	if routes.size() < 8:
		print("  FAIL byte_brawler routes ", routes.size())
		fails += 1
	else:
		print("  ok   byte_brawler routes ", routes.size())
	var first := BindLabels.notation(String(routes[0]["route"]), 0)
	print("  ok   Pixel Pop as keys: ", first)
	print("FAILS ", fails)
	quit(1 if fails else 0)
