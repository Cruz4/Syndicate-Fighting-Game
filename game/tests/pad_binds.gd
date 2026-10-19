extends SceneTree
## Dump Xbox pad binds after Inp.setup().
##   godot --headless --path game --script res://tests/pad_binds.gd

func _init() -> void:
	Inp.setup()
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
		"parry": [JOY_BUTTON_LEFT_SHOULDER],
	}
	var fails := 0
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
	print("FAILS ", fails)
	quit(1 if fails else 0)
