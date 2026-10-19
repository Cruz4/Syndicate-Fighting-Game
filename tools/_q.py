p="fight_scene.gd"
s=open(p,encoding="utf-8").read()

s=s.replace('''func start(id0: String, id1: String, p2_cpu: bool, sound: Sfx, p1_cpu: bool = false) -> void:
	sfx = sound
	sim = MatchSim.new()
	sim.setup(id0, id1)
''','''func start(id0: String, id1: String, p2_cpu: bool, sound: Sfx, p1_cpu: bool = false, alts: Array = [0, 0]) -> void:
	sfx = sound
	sim = MatchSim.new()
	sim.setup(id0, id1)
	var a0 := int(alts[0])
	var a1 := int(alts[1])
	if id0 == id1 and a0 == a1:
		a1 = (a0 + 1) % Palettes.COUNT          # duplicate fighters always get a different palette
	sim.fighters[0].alt = a0
	sim.fighters[1].alt = a1
''')

s=s.replace('''	s.texture = f.def.texture(f.anim_clip, f.anim_cel)
	s.flip_h = f.facing < 0
	s.offset = Vector2(-256.0, -430.0 + f.anim_lift)''','''	s.texture = f.def.texture(f.anim_clip, f.anim_cel)
	s.flip_h = f.facing < 0
	s.scale = Vector2(f.def.scale, f.def.scale)
	s.offset = Vector2(-256.0, -430.0)''')

s=s.replace('''"FALL", "DOWN", "WAKE", "KO", "WIN", "INTRO"]''','''"FALL", "DOWN", "WAKE", "KO", "WIN", "INTRO", "RUN", "CHARGE"]''')

s=s.replace('''		"whiff":
			sfx.play("whoosh", -10.0, 0.8)
''','''		"whiff":
			sfx.play("whoosh", -10.0, 0.8)
		"charge":
			var thc: Color = sim.fighters[int(e["idx"])].def.theme_color() * 2.0
			fx.charge_fx(_wp(e), thc, int(e["level"]))
			sfx.play("charge", -12.0, 1.0 + 0.12 * float(int(e["level"])))
		"charge_bar":
			var thb: Color = sim.fighters[int(e["idx"])].def.theme_color() * 2.6
			fx.bar_flash(_wp(e), thb, int(e["level"]))
			sfx.play("charge_bar", -3.0, 1.0 + 0.1 * float(int(e["level"])))
			shake = maxf(shake, 6.0)
		"nometer":
			sfx.play("denied", -6.0)
		"style":
			var ths: Color = sim.fighters[int(e["idx"])].def.theme_color() * 2.6
			super_idx = int(e["idx"])
			super_total = 22
			super_timer = super_total
			fx.speed_lines(_wp(e) + Vector2(0, -170), ths, 0.45)
			fx.burst_ring(_wp(e) + Vector2(0, -150), ths, 300.0)
			sfx.play("style", -2.0)
			shake = maxf(shake, 8.0)
			zoom_punch = maxf(zoom_punch, 0.07)
		"chain":
			var thx: Color = sim.fighters[int(e["idx"])].def.theme_color() * 2.0
			fx.chain_pop(_wp(e) + Vector2(float(sim.fighters[int(e["idx"])].facing) * 70.0, -150.0), thx, int(e["depth"]))
			sfx.play("chain", -9.0, 1.0 + 0.08 * float(int(e["depth"])))
		"run_dust":
			fx.run_dust(Vector2(float(e["x"]), 0.0), int(e["dir"]))
''')
open(p,"w",encoding="utf-8").write(s)

# select_screen thumbs crop later; main.gd passes alts later
