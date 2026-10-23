extends SceneTree
## Combo / move-list prompts follow the current pad or keyboard binds.
##   godot --headless --path game --script res://tests/bind_labels.gd

func _init() -> void:
	Inp.setup()
	BindLabels.load()
	preload("res://scripts/view/hud.gd")
	preload("res://scripts/view/pause_menu.gd")
	var MoveSheet := preload("res://scripts/view/move_sheet.gd")
	preload("res://scripts/start_menu.gd")
	preload("res://scripts/input_hub.gd")
	var fails := 0
	BindLabels.live_seen = false
	BindLabels.live_pad = false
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
	var oh: Array = BindLabels.overhead_rows(0)
	if oh.size() < 9 or String(oh[0][0]) != "Light" or String(oh[3][0]) != "Kick":
		print("  FAIL overhead rows ", oh)
		fails += 1
	else:
		print("  ok   overhead Light/Kick: ", oh[0], " ", oh[3], " grab ", oh[8])
	var routes: Array = BindLabels.routes_for("byte_brawler")
	if routes.size() < 8:
		print("  FAIL byte_brawler routes ", routes.size())
		fails += 1
	else:
		print("  ok   byte_brawler routes ", routes.size())
	var first := BindLabels.notation(String(routes[0]["route"]), 0)
	print("  ok   Pixel Pop as keys: ", first)
	var d := FighterDef.load_by_id("byte_brawler")
	var moves: Array = MoveSheet.move_rows(d, 0)
	var combos: Array = MoveSheet.combo_rows(d, 0)
	if moves.size() < 20:
		print("  FAIL move sheet too short ", moves.size())
		fails += 1
	else:
		print("  ok   move sheet rows ", moves.size())
	if combos.size() < 8:
		print("  FAIL combo sheet ", combos.size())
		fails += 1
	else:
		print("  ok   combo sheet rows ", combos.size())
	var missing := []
	for id in FighterDef.roster_ids():
		if BindLabels.routes_for(id).is_empty() and id != "ill_mask_fire":
			missing.append(id)
	if not missing.is_empty():
		print("  FAIL no combo book for ", missing)
		fails += 1
	else:
		print("  ok   combo book covers roster")
	var joy := InputEventJoypadMotion.new()
	joy.axis = JOY_AXIS_LEFT_X
	joy.axis_value = 0.8
	BindLabels.notice(joy)
	if not BindLabels.use_pad(0):
		print("  FAIL stick should switch prompts to pad")
		fails += 1
	else:
		print("  ok   stick switches to pad prompts")
	var key_ev := InputEventKey.new()
	key_ev.pressed = true
	key_ev.keycode = KEY_J
	BindLabels.notice(key_ev)
	if BindLabels.use_pad(0):
		print("  FAIL key should switch prompts to keyboard")
		fails += 1
	else:
		print("  ok   key switches to keyboard prompts")
	print("FAILS ", fails)
	quit(1 if fails else 0)
