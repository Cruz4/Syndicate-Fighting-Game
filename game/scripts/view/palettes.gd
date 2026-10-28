class_name Palettes
extends RefCounted
## Alternate colour schemes ("alts").  Every fighter has its own set of four looks (classic + 3), tuned to
## that fighter's costume: saturated colours are hue-rotated (skin protected) and neutral colours (greys,
## whites, blacks - armour, hoodies, coats) are colourised, so no alt is a repeat of another.

const COUNT := 4

# per fighter, per alt: [name, hue_shift, sat_mul, val_mul, neutral_hue, neutral_amt]
const SETS := {
	"byte_brawler": [
		["CLASSIC", 0.0, 1.0, 1.0, 0.0, 0.0],
		["INFERNO", 0.42, 1.05, 1.0, 0.0, 0.0],
		["TOXIC", -0.27, 1.0, 1.0, 0.0, 0.0],
		["MIDNIGHT", 0.18, 0.9, 0.85, 0.72, 0.25],
	],
	"iron_bastion": [
		["CLASSIC", 0.0, 1.0, 1.0, 0.0, 0.0],
		["ARCTIC", 0.0, 1.0, 1.1, 0.58, 0.55],
		["CRIMSON", 0.0, 1.0, 1.0, 0.0, 0.6],
		["DESERT", 0.0, 1.0, 1.15, 0.10, 0.5],
	],
	"sauce_boss": [
		["CLASSIC", 0.0, 1.0, 1.0, 0.0, 0.0],
		["GREEN LINE", 0.33, 1.0, 1.0, 0.33, 0.25],
		["BLUE PLATE", 0.62, 1.0, 1.0, 0.60, 0.28],
		["NIGHT SHIFT", 0.83, 1.0, 0.95, 0.80, 0.32],
	],
	"nocturne": [
		["CLASSIC", 0.0, 1.0, 1.0, 0.0, 0.0],
		["FROST", 0.55, 0.9, 1.05, 0.58, 0.30],
		["VENOM", 0.33, 1.0, 1.0, 0.33, 0.28],
		["GILDED", 0.12, 0.85, 1.1, 0.12, 0.30],
	],
	"silent_verse": [
		["CLASSIC", 0.0, 1.0, 1.0, 0.0, 0.0],
		["INDIGO", 0.0, 1.0, 1.0, 0.66, 0.50],
		["JADE", 0.0, 1.0, 1.0, 0.42, 0.45],
		["EMBER", 0.0, 1.0, 1.0, 0.02, 0.50],
	],
	"tidal_captain": [
		["CLASSIC", 0.0, 1.0, 1.0, 0.0, 0.0],
		["DEEP SEA", 0.58, 1.0, 1.0, 0.58, 0.18],
		["KELP", 0.33, 1.0, 1.0, 0.33, 0.20],
		["VIOLET TIDE", 0.78, 1.0, 1.0, 0.78, 0.22],
	],
	"commodious_spells": [
		["CLASSIC", 0.0, 1.0, 1.0, 0.0, 0.0],
		["EMERALD", 0.60, 1.0, 1.15, 0.36, 0.50],
		["CRIMSON", 0.25, 1.05, 1.15, 0.0, 0.55],
		["AZURE", -0.20, 1.0, 1.15, 0.58, 0.50],
	],
	"mudjaw": [
		["CLASSIC", 0.0, 1.0, 1.0, 0.0, 0.0],
		["BAYOU", 0.28, 1.05, 1.0, 0.28, 0.22],
		["NIGHT", 0.72, 0.9, 0.85, 0.72, 0.28],
		["RUST", 0.05, 1.1, 1.05, 0.04, 0.30],
	],
	"chrome_fang": [
		["CLASSIC", 0.0, 1.0, 1.0, 0.0, 0.0],
		["CYAN", 0.48, 1.0, 1.1, 0.52, 0.40],
		["BLOOD", 0.0, 1.05, 1.0, 0.0, 0.45],
		["VOID", 0.72, 0.7, 0.75, 0.72, 0.35],
	],
	"ampstorm": [
		["CLASSIC", 0.0, 1.0, 1.0, 0.0, 0.0],
		["PURPLE HAZE", 0.78, 1.1, 1.05, 0.78, 0.28],
		["GOLD", 0.12, 1.0, 1.1, 0.12, 0.30],
		["BLACKOUT", 0.0, 0.4, 0.7, 0.0, 0.22],
	],
	"gold_jackal": [
		["CLASSIC", 0.0, 1.0, 1.0, 0.0, 0.0],
		["BLACK SUIT", 0.0, 0.6, 0.7, 0.0, 0.55],
		["ROSE", 0.92, 1.0, 1.05, 0.92, 0.35],
		["EMERALD", 0.36, 1.0, 1.05, 0.36, 0.32],
	],
	"redline": [
		["CLASSIC", 0.0, 1.0, 1.0, 0.0, 0.0],
		["HOT", 0.0, 1.1, 1.05, 0.02, 0.28],
		["ACID", 0.32, 1.1, 1.05, 0.32, 0.25],
		["NIGHT RACE", 0.72, 0.85, 0.85, 0.72, 0.30],
	],
	"pink_noir": [
		["CLASSIC", 0.0, 1.0, 1.0, 0.0, 0.0],
		["IVORY", 0.0, 0.3, 1.15, 0.1, 0.4],
		["MIDNIGHT", 0.66, 0.8, 0.85, 0.66, 0.35],
		["GOLD LEAF", 0.12, 1.0, 1.1, 0.12, 0.32],
	],
	"candy_crash": [
		["CLASSIC", 0.0, 1.0, 1.0, 0.0, 0.0],
		["LIME", 0.32, 1.15, 1.05, 0.32, 0.22],
		["BLUE RAVE", 0.58, 1.1, 1.05, 0.58, 0.25],
		["BLACKOUT", 0.82, 0.7, 0.8, 0.82, 0.28],
	],
	"bass_knuckle": [
		["CLASSIC", 0.0, 1.0, 1.0, 0.0, 0.0],
		["MAGENTA", 0.86, 1.1, 1.05, 0.86, 0.25],
		["ICE", 0.55, 0.9, 1.1, 0.55, 0.28],
		["GOLD", 0.12, 1.0, 1.1, 0.12, 0.28],
	],
	"iron_empress": [
		["CLASSIC", 0.0, 1.0, 1.0, 0.0, 0.0],
		["OBSIDIAN", 0.0, 0.5, 0.7, 0.0, 0.5],
		["ROYAL", 0.78, 0.9, 1.0, 0.78, 0.4],
		["GOLDEN", 0.12, 1.05, 1.1, 0.12, 0.45],
	],
	"razor_veil": [
		["CLASSIC", 0.0, 1.0, 1.0, 0.0, 0.0],
		["GOLD", 0.12, 1.05, 1.1, 0.12, 0.32],
		["ICE", 0.55, 0.85, 1.1, 0.55, 0.30],
		["NOIR", 0.0, 0.4, 0.7, 0.0, 0.4],
	],
	"bass_riot": [
		["CLASSIC", 0.0, 1.0, 1.0, 0.0, 0.0],
		["VIOLET", 0.78, 1.1, 1.05, 0.78, 0.28],
		["CYAN", 0.52, 1.1, 1.1, 0.52, 0.25],
		["GOLD", 0.12, 1.0, 1.1, 0.12, 0.28],
	],
	"algorithm": [
		["CLASSIC", 0.0, 1.0, 1.0, 0.0, 0.0],
		["MAGENTA", 0.86, 1.15, 1.1, 0.86, 0.35],
		["GOLD", 0.12, 1.05, 1.15, 0.12, 0.35],
		["REDSHIFT", 0.0, 1.1, 1.05, 0.0, 0.4],
	],
	"inkwraith": [
		["CLASSIC", 0.0, 1.0, 1.0, 0.0, 0.0],
		["ULTRA", 0.72, 1.2, 1.1, 0.72, 0.3],
		["TOXIC", 0.32, 1.15, 1.05, 0.32, 0.28],
		["BLOOD", 0.0, 1.1, 1.0, 0.0, 0.32],
	],
	"ill_mask": [
		["CLASSIC", 0.0, 1.0, 1.0, 0.0, 0.0],
		["OLIVE", 0.28, 1.05, 1.0, 0.28, 0.22],
		["MIDNIGHT", 0.72, 0.85, 0.82, 0.72, 0.30],
		["GOLD MIC", 0.12, 1.05, 1.1, 0.12, 0.32],
	],
	"ill_mask_fire": [
		["CLASSIC", 0.0, 1.0, 1.0, 0.0, 0.0],
		["CYAN EDGE", 0.52, 1.1, 1.05, 0.52, 0.28],
		["SOOT", 0.0, 0.55, 0.7, 0.0, 0.45],
		["GOLD CROWN", 0.10, 1.05, 1.12, 0.12, 0.35],
	],
	"memo_the_stick": [
		["CLASSIC", 0.0, 1.0, 1.0, 0.0, 0.0],
		["MAGENTA TRACE", 0.86, 1.1, 1.05, 0.86, 0.28],
		["TOXIC BUS", 0.32, 1.15, 1.05, 0.32, 0.25],
		["VOID DIMM", 0.72, 0.55, 0.7, 0.72, 0.40],
	],
}

const DEFAULT_SET := [
	["CLASSIC", 0.0, 1.0, 1.0, 0.0, 0.0],
	["VERDANT", 0.30, 1.0, 1.0, 0.30, 0.25],
	["EMBER", -0.22, 1.1, 1.0, 0.0, 0.30],
	["ARCTIC", 0.55, 1.0, 1.0, 0.58, 0.30],
]

const SHADER_CODE := """
shader_type canvas_item;
uniform float hue_shift = 0.0;
uniform float sat_mul = 1.0;
uniform float val_mul = 1.0;
uniform float neutral_hue = 0.0;
uniform float neutral_amt = 0.0;
uniform vec4 tint : source_color = vec4(1.0);

vec3 rgb2hsv(vec3 c) {
	float mx = max(c.r, max(c.g, c.b));
	float mn = min(c.r, min(c.g, c.b));
	float d = mx - mn;
	float h = 0.0;
	if (d > 1.0e-5) {
		if (mx == c.r) {
			h = (c.g - c.b) / d;
			if (h < 0.0) {
				h += 6.0;
			}
		} else if (mx == c.g) {
			h = (c.b - c.r) / d + 2.0;
		} else {
			h = (c.r - c.g) / d + 4.0;
		}
		h /= 6.0;
	}
	float s = mx > 1.0e-5 ? d / mx : 0.0;
	return vec3(h, s, mx);
}
vec3 hsv2rgb(vec3 c) {
	vec3 rgb = clamp(abs(mod(c.x * 6.0 + vec3(0.0, 4.0, 2.0), 6.0) - 3.0) - 1.0, 0.0, 1.0);
	return c.z * mix(vec3(1.0), rgb, c.y);
}
void fragment() {
	vec4 tex = texture(TEXTURE, UV);
	// Keep cloth, hair, and pale suits. Old 0.62 cutoff punched holes in white coats.
	if (tex.a < 0.08) {
		discard;
	}
	float a = tint.a;
	vec3 disp = pow(max(tex.rgb, vec3(0.0)), vec3(1.0 / 2.2));
	vec3 h = rgb2hsv(disp);
	vec3 s = vec3(fract(h.x + hue_shift), clamp(h.y * sat_mul, 0.0, 1.0), h.z * val_mul);
	vec3 shifted = hsv2rgb(s);
	float hue_warm = smoothstep(0.012, 0.04, h.x) * (1.0 - smoothstep(0.11, 0.16, h.x));
	float sat_mid = 1.0 - smoothstep(0.80, 0.93, h.y);
	float skin = hue_warm * sat_mid;
	float keep = abs(hue_shift) > 0.001 ? skin : 0.0;
	vec3 base = mix(shifted, disp, keep);
	float nm = (1.0 - smoothstep(0.10, 0.32, h.y)) * smoothstep(0.04, 0.20, h.z) * step(0.001, neutral_amt);
	float ns = neutral_amt * (0.55 + 0.45 * (1.0 - h.z));
	vec3 neut = hsv2rgb(vec3(neutral_hue, ns, clamp(h.z * val_mul, 0.0, 1.0)));
	vec3 outc = pow(mix(base, neut, nm), vec3(2.2));
	COLOR = vec4(outc * tint.rgb, tex.a * a);
}
"""

static var _shader: Shader = null
static var _flat: Texture2D = null

static func _flat_normal() -> Texture2D:
	if _flat == null:
		var img := Image.create(1, 1, false, Image.FORMAT_RGBA8)
		img.set_pixel(0, 0, Color(0.5, 0.5, 1.0, 1.0))
		_flat = ImageTexture.create_from_image(img)
	return _flat

static func apply_stage_light(
	mat: ShaderMaterial,
	ambient: Color,
	rim: Color,
	night: bool,
	key_col: Color = Color(1.22, 1.08, 0.92, 1),
	extra: Dictionary = {},
) -> void:
	if mat == null:
		return
	var key := key_col
	if extra.has("key_color"):
		key = extra["key_color"]
	if extra.has("rim_color"):
		rim = extra["rim_color"]
	mat.set_shader_parameter("ambient_color", ambient)
	mat.set_shader_parameter("key_color", key)
	mat.set_shader_parameter("rim_color", rim)
	var kd := Vector3(0.62, 0.28, 0.72) if night else Vector3(0.38, 0.62, 0.68)
	var rd := Vector3(-0.72, 0.18, 0.38) if night else Vector3(-0.48, 0.22, 0.5)
	if extra.has("key_dir"):
		kd = extra["key_dir"]
	if extra.has("rim_dir"):
		rd = extra["rim_dir"]
	mat.set_shader_parameter("key_dir", kd)
	mat.set_shader_parameter("rim_dir", rd)
	mat.set_shader_parameter("light_amount", 1.0)

static func set_of(fid: String) -> Array:
	if fid != "":
		var path := "res://data/fighters/%s.json" % fid
		if FileAccess.file_exists(path):
			var f := FileAccess.open(path, FileAccess.READ)
			if f != null:
				var raw = JSON.parse_string(f.get_as_text())
				if raw is Dictionary and raw.has("palettes") and raw["palettes"] is Array:
					var rows: Array = raw["palettes"]
					if rows.size() > 0:
						return _normalize_set(rows)
	return SETS.get(fid, DEFAULT_SET)

static func _normalize_set(rows: Array) -> Array:
	var out: Array = []
	for i in range(COUNT):
		if i < rows.size() and rows[i] is Array and (rows[i] as Array).size() >= 6:
			var r: Array = rows[i]
			out.append([String(r[0]), float(r[1]), float(r[2]), float(r[3]), float(r[4]), float(r[5])])
		else:
			out.append((DEFAULT_SET[i] if i < DEFAULT_SET.size() else ["ALT", 0.0, 1.0, 1.0, 0.0, 0.0]).duplicate())
	return out

static func entry(fid: String, alt: int) -> Array:
	var s: Array = set_of(fid)
	return s[clampi(alt, 0, s.size() - 1)]

static func alt_name(fid: String, alt: int) -> String:
	return String(entry(fid, alt)[0])

## Preview colour for the select-screen swatches.
static func swatch(fid: String, theme: Color, alt: int) -> Color:
	var e: Array = entry(fid, alt)
	if float(e[5]) > 0.0 and theme.s < 0.35:
		return Color.from_hsv(float(e[4]), clampf(float(e[5]) * 1.5, 0.0, 1.0), clampf(maxf(theme.v, 0.55) * float(e[3]), 0.0, 1.0))
	return Color.from_hsv(fposmod(theme.h + float(e[1]), 1.0), clampf(theme.s * float(e[2]), 0.0, 1.0), clampf(theme.v * float(e[3]), 0.0, 1.0))

static func make_material(alt: int, fid: String = "") -> ShaderMaterial:
	if _shader == null:
		var loaded: Shader = load("res://shaders/fighter.gdshader")
		if loaded != null:
			_shader = loaded
		else:
			_shader = Shader.new()
			_shader.code = SHADER_CODE
	var m := ShaderMaterial.new()
	m.shader = _shader
	var e: Array = entry(fid, alt)
	m.set_shader_parameter("hue_shift", float(e[1]))
	m.set_shader_parameter("sat_mul", float(e[2]))
	m.set_shader_parameter("val_mul", float(e[3]))
	m.set_shader_parameter("neutral_hue", float(e[4]))
	m.set_shader_parameter("neutral_amt", float(e[5]))
	m.set_shader_parameter("tint", Color(1, 1, 1, 1))
	m.set_shader_parameter("normal_tex", _flat_normal())
	m.set_shader_parameter("has_normal", 0.0)
	m.set_shader_parameter("flip_h", 0.0)
	m.set_shader_parameter("light_amount", 0.0)
	return m
