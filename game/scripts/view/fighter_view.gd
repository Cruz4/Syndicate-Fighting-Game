class_name FighterView
extends Node2D
## Draws one fighter from sim state: sprite cel (scaled to the fighter's standard height, feet on the
## ground plane), facing, alt palette, hit flash, teleport fade, charge glow, hitstop shake.

var f: Fighter
var spr := Sprite2D.new()
var mat: ShaderMaterial
var jitter_seed := 0
var trail_spr: Array = []
var trail: Array = []

func setup(fighter: Fighter) -> void:
	f = fighter
	spr.centered = false
	spr.texture_filter = CanvasItem.TEXTURE_FILTER_LINEAR
	mat = Palettes.make_material(f.alt, f.def.id)
	spr.material = mat
	add_child(spr)
	for i in range(6):
		var g := Sprite2D.new()
		g.centered = false
		g.texture_filter = CanvasItem.TEXTURE_FILTER_LINEAR
		var cm := CanvasItemMaterial.new()
		cm.blend_mode = CanvasItemMaterial.BLEND_MODE_ADD
		g.material = cm
		g.z_index = -1
		g.visible = false
		add_child(g)
		trail_spr.append(g)

func remake_palette() -> void:
	if f == null:
		return
	mat = Palettes.make_material(f.alt, f.def.id)
	spr.material = mat

func refresh(tick: int) -> void:
	var src: FighterDef = f.clip_owner if f.clip_owner != null else f.def
	var tex := src.texture(f.anim_clip, f.anim_cel)
	spr.texture = tex
	spr.flip_h = f.facing < 0
	var nrm := src.texture_normal(f.anim_clip, f.anim_cel)
	if mat != null:
		mat.set_shader_parameter("normal_tex", nrm if nrm != null else Palettes._flat_normal())
		mat.set_shader_parameter("has_normal", 1.0 if nrm != null else 0.0)
		mat.set_shader_parameter("flip_h", 1.0 if f.facing < 0 else 0.0)
		var scn := get_parent()
		if scn != null and scn.get("stage_ambient") != null:
			var night := false
			var extra := {}
			if scn.get("stage") != null and scn.stage != null:
				var sdef: Dictionary = StageCatalog.get_def(String(scn.stage.stage_id))
				night = bool(sdef.get("night", false))
				if scn.stage.has_method("light_for"):
					extra = scn.stage.light_for(f.px())
			var key_col: Color = scn.stage_key if scn.get("stage_key") != null else Color(1.22, 1.08, 0.92)
			Palettes.apply_stage_light(
				mat,
				scn.stage_ambient,
				scn.stage_rim if scn.get("stage_rim") != null else Color(1, 1, 1),
				night,
				key_col,
				extra,
			)
	var sc := src.scale
	spr.scale = Vector2(sc, sc)
	spr.offset = Vector2(-256.0, -430.0)
	# Hit / daze / tumble are drawn cels. Never rotate the PNG around an axle.
	spr.rotation = 0.0
	var jit := Vector2.ZERO
	if f.hitstop > 0 and (f.state == Fighter.S_HIT or f.state == Fighter.S_BLOCK or f.state == Fighter.S_FALL):
		jit = Vector2(4.0 if tick % 2 == 0 else -4.0, 0.0)
	position = Vector2(f.px(), -f.py()) + jit
	z_index = 12 if f.state == Fighter.S_ATTACK else 10
	if f.hit_pose == "grabbed" and f.grab_hold > 0:
		z_index = 8
	elif f.is_throw_hold():
		z_index = 14
	var m := Color(1, 1, 1, 1)
	if f.flash > 0 and (f.state == Fighter.S_HIT or f.state == Fighter.S_FALL):
		m = Color(2.4, 2.0, 2.0, 1.0)
	var prism := f.juggle > 0 and f.combo_hits >= 2 and (f.state == Fighter.S_FALL or (f.y > 0 and f.state == Fighter.S_HIT))
	if prism:
		var hue := fmod(float(tick) * 0.07 + float(f.juggle) * 0.14, 1.0)
		var rb := Color.from_hsv(hue, 0.7, 1.75)
		m = Color(1.08 + rb.r * 0.55, 1.0 + rb.g * 0.42, 1.08 + rb.b * 0.55, 1.0)
	_paint_trail(tick, tex, sc, prism)
	if f.buff > 0:
		var th := f.def.theme_color()
		var p := 0.5 + 0.5 * sin(float(tick) * 0.3)
		m = Color(1.0 + th.r * 0.35 * p, 1.0 + th.g * 0.35 * p, 1.0 + th.b * 0.35 * p, 1.0)
	elif f.sim != null and f.sim.in_heat(f):
		var thw := f.def.theme_color()
		var pw := 0.4 + 0.6 * sin(float(tick) * 0.28)
		m = Color(1.0 + thw.r * 0.28 * pw, 1.0 + thw.g * 0.16 * pw, 1.0 + thw.b * 0.12 * pw, 1.0)
	if f.heavy_cocked:
		var lv := clampf(float(f.heavy_charge) / float(Fighter.HEAVY_FULL), 0.0, 1.0)
		var thh := f.def.theme_color()
		var pulse := 0.5 + 0.5 * sin(float(tick) * (0.55 + lv * 1.4))
		m = Color(1.0 + thh.r * (0.45 + lv) * pulse, 1.0 + thh.g * (0.35 + lv * 0.6) * pulse,
			1.0 + (0.15 + thh.b * lv) * pulse, 1.0)
		spr.scale = Vector2(sc * (1.0 + 0.04 * lv), sc * (1.0 - 0.03 * lv))
		position += Vector2(float(f.facing) * -6.0 * lv, sin(float(tick) * 0.9) * 1.5 * lv)
	if f.state == Fighter.S_CHARGE:
		var th2 := f.def.theme_color()
		var p2 := 0.5 + 0.5 * sin(float(tick) * 0.5)
		var lv := 0.25 + 0.2 * float(f.meter / 1000)
		m = Color(1.0 + th2.r * lv * (0.6 + p2), 1.0 + th2.g * lv * (0.6 + p2), 1.0 + th2.b * lv * (0.6 + p2), 1.0)
		spr.scale = Vector2(sc, sc) * (1.0 + 0.012 * sin(float(tick) * 0.7))
	if f.state == Fighter.S_EXCHANGE:
		m.a = 0.35 + 0.65 * float(mini(f.state_tick, 6)) / 6.0
	if f.state == Fighter.S_ATTACK and f.move != null and String(f.move["kind"]) == "teleport":
		var s := int(f.move["tele_at"])
		if f.move_tick < s:
			m.a = 1.0 - 0.8 * float(f.move_tick) / float(maxi(s, 1))
		else:
			m.a = minf(1.0, 0.2 + 0.18 * float(f.move_tick - s))
	# Stage light lives in the shader for every fighter. Tint is hit-flash / FX only.
	mat.set_shader_parameter("tint", m)

func _paint_trail(tick: int, tex: Texture2D, sc: float, prism: bool) -> void:
	if not prism or tex == null:
		trail.clear()
		for g in trail_spr:
			g.visible = false
		return
	if tick % 2 == 0:
		trail.append({"tex": tex, "p": position, "flip": spr.flip_h, "sc": sc,
			"hue": fmod(float(tick) * 0.09 + float(f.juggle) * 0.17, 1.0)})
		if trail.size() > trail_spr.size():
			trail.pop_front()
	for i in range(trail_spr.size()):
		var g: Sprite2D = trail_spr[i]
		if i >= trail.size():
			g.visible = false
			continue
		var rec: Dictionary = trail[i]
		var fade := float(i + 1) / float(maxi(trail.size(), 1))
		g.visible = true
		g.texture = rec["tex"]
		g.flip_h = rec["flip"]
		g.scale = Vector2(rec["sc"], rec["sc"])
		g.offset = Vector2(-256.0, -430.0)
		g.position = rec["p"] - position
		var c := Color.from_hsv(float(rec["hue"]), 0.85, 1.6)
		g.modulate = Color(c.r, c.g, c.b, 0.18 + 0.22 * fade)
