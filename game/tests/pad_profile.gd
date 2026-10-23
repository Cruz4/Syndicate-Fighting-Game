extends SceneTree
## Family names + printed-button prompts for Switch / PlayStation / Xbox.
##   godot --headless --path game --script res://tests/pad_profile.gd

func _init() -> void:
	var fails := 0
	fails += _expect_family("Nintendo Switch Pro Controller", "057e", PadProfile.FAMILY_NINTENDO)
	fails += _expect_family("Joy-Con (L)", "", PadProfile.FAMILY_NINTENDO)
	fails += _expect_family("Joy-Con (R)", "", PadProfile.FAMILY_NINTENDO)
	fails += _expect_family("Wireless Controller", "054c", PadProfile.FAMILY_PLAYSTATION)
	fails += _expect_family("DualSense Wireless Controller", "", PadProfile.FAMILY_PLAYSTATION)
	fails += _expect_family("Xbox Wireless Controller", "045e", PadProfile.FAMILY_XBOX)
	fails += _expect_family("Steam Deck", "", PadProfile.FAMILY_STEAM)
	fails += _expect_family("8BitDo Pro 2", "", PadProfile.FAMILY_XBOX)
	fails += _expect_family("8BitDo Pro 2 Nintendo Switch", "", PadProfile.FAMILY_NINTENDO)

	var sw := PadProfile.new()
	sw.family = PadProfile.FAMILY_NINTENDO
	sw.confirm_button = JOY_BUTTON_B
	sw.back_button = JOY_BUTTON_A
	if sw.button_name(JOY_BUTTON_B) != "A":
		print("  FAIL switch printed A")
		fails += 1
	else:
		print("  ok   switch east is printed A")
	if sw.button_name(JOY_BUTTON_A) != "B":
		print("  FAIL switch printed B")
		fails += 1
	else:
		print("  ok   switch south is printed B")
	if sw.button_name(JOY_BUTTON_LEFT_SHOULDER) != "L" or sw.axis_name(JOY_AXIS_TRIGGER_LEFT, 1.0) != "ZL":
		print("  FAIL switch shoulders")
		fails += 1
	else:
		print("  ok   switch L / ZL")
	if sw.fight_legend().find("Y light") < 0 or sw.fight_legend().find("B kick") < 0:
		print("  FAIL switch fight legend ", sw.fight_legend())
		fails += 1
	else:
		print("  ok   switch fight legend")

	var ps := PadProfile.new()
	ps.family = PadProfile.FAMILY_PLAYSTATION
	if ps.button_name(JOY_BUTTON_A) != "×" or ps.button_name(JOY_BUTTON_X) != "□":
		print("  FAIL playstation faces")
		fails += 1
	else:
		print("  ok   playstation × / □")
	if ps.axis_name(JOY_AXIS_TRIGGER_RIGHT, 1.0) != "R2":
		print("  FAIL playstation R2")
		fails += 1
	else:
		print("  ok   playstation R2")

	print("FAILS ", fails)
	quit(1 if fails else 0)

func _expect_family(name: String, guid: String, want: int) -> int:
	var got := PadProfile.family_of(name, guid)
	if got != want:
		print("  FAIL family ", name, " got ", got, " want ", want)
		return 1
	print("  ok   family ", name)
	return 0
