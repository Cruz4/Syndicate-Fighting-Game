class_name FighterView
extends Node2D
## Draws one fighter from sim state: sprite cel (scaled to the fighter's standard height, feet on the
## ground plane), facing, alt palette, hit flash, teleport fade, charge glow, hitstop shake.

var f: Fighter
var spr := Sprite2D.new()
var mat: ShaderMaterial
var jitter_seed := 0

func setup(fighter: Fighter) -> void:
	f = fighter
	spr.centered = false
	spr.texture_filter = CanvasItem.TEXTURE_FILTER_LINEAR
	mat = Palettes.make_material(f.alt, f.def.id)
	spr.material = mat
	add_child(spr)

func remake_palette() -> void:
	if f == null:
		return
	mat = Palettes.make_material(f.alt, f.def.id)
	spr.material = mat

func refresh(tick: int) -> void:
	var tex := f.def.texture(f.anim_clip, f.anim_cel)
	spr.texture = tex
	spr.flip_h = f.facing < 0
	var sc := f.def.scale
	spr.scale = Vector2(sc, sc)
	spr.offset = Vector2(-256.0, -430.0)
	var jit := Vector2.ZERO
	if f.hitstop > 0 and (f.state == Fighter.S_HIT or f.state == Fighter.S_BLOCK or f.state == Fighter.S_FALL):
		jit = Vector2(4.0 if tick % 2 == 0 else -4.0, 0.0)
	position = Vector2(f.px(), -f.py()) + jit
	z_index = 12 if f.state == Fighter.S_ATTACK else 10
	var m := Color(1, 1, 1, 1)
	if f.flash > 0 and (f.state == Fighter.S_HIT or f.state == Fighter.S_FALL):
		m = Color(2.4, 2.0, 2.0, 1.0)
	if f.buff > 0:
		var th := f.def.theme_color()
		var p := 0.5 + 0.5 * sin(float(tick) * 0.3)
		m = Color(1.0 + th.r * 0.35 * p, 1.0 + th.g * 0.35 * p, 1.0 + th.b * 0.35 * p, 1.0)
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
	mat.set_shader_parameter("tint", m)
