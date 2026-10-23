extends SceneTree
## Dump Xbox pad binds after Inp.setup().
##   godot --headless --path game --script res://tests/pad_binds.gd

func _init() -> void:
	var fails := 0
	Inp.setup()
	if InputHub.HINTS.size() != Inp.COUNT or InputHub.LABELS.size() != Inp.COUNT:
		print("  FAIL HINTS/LABELS size ", InputHub.HINTS.size(), "/", InputHub.LABELS.size(), " COUNT ", Inp.COUNT)
		fails += 1
	else:
		print("  ok   HINTS/LABELS match COUNT ", Inp.COUNT)
	var expect := {
		"up": [JOY_BUTTON_DPAD_UP],
		"down": [JOY_BUTTON_DPAD_DOWN],
		"left": [JOY_BUTTON_DPAD_LEFT],
		"right": [JOY_BUTTON_DPAD_RIGHT],
		"l": [JOY_BUTTON_X],
		"m": [JOY_BUTTON_Y],
		"h": [JOY_BUTTON_B],
		"k": [JOY_BUTTON_A],
		"dash": [JOY_BUTTON_RIGHT_SHOULDER],
		"backdash": [JOY_BUTTON_LEFT_SHOULDER],
	}
	for n in expect:
		var act := "p1_%s" % n
		var buttons: Array = []
		var axes: Array = []
		var any_dev := false
		for ev in InputMap.action_get_events(act):
			if ev is InputEventJoypadButton:
				buttons.append(ev.button_index)
				if ev.device < 0:
					any_dev = true
			elif ev is InputEventJoypadMotion:
				axes.append([ev.axis, ev.axis_value])
		for b in expect[n]:
			if not buttons.has(b):
				print("  FAIL ", act, " missing button ", b, " have ", buttons)
				fails += 1
		print("  ok   ", act, " buttons=", buttons, " axes=", axes, " any_device=", any_dev)
	var up_has_stick := false
	for ev in InputMap.action_get_events("p1_up"):
		if ev is InputEventJoypadMotion and ev.axis == JOY_AXIS_LEFT_Y and ev.axis_value < 0.0:
			up_has_stick = true
	if up_has_stick:
		print("  ok   p1_up has left-stick")
	else:
		print("  FAIL p1_up missing left-stick")
		fails += 1
	Inp.set_pad_device(0, 7)
	var pinned := false
	for ev in InputMap.action_get_events("p1_l"):
		if ev is InputEventJoypadButton and ev.device == 7:
			pinned = true
	if pinned:
		print("  ok   set_pad_device rewrote joy device")
	else:
		print("  FAIL set_pad_device did not stick")
		fails += 1
	Inp.set_pad_device(0, -1)
	print("FAILS ", fails)
	quit(1 if fails else 0)
