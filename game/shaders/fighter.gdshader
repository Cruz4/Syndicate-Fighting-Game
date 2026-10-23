shader_type canvas_item;

uniform float hue_shift = 0.0;
uniform float sat_mul = 1.0;
uniform float val_mul = 1.0;
uniform float neutral_hue = 0.0;
uniform float neutral_amt = 0.0;
uniform vec4 tint : source_color = vec4(1.0);
uniform sampler2D normal_tex : hint_default_white, filter_linear, repeat_disable;
uniform float has_normal = 0.0;
uniform float flip_h = 0.0;
uniform vec3 key_dir = vec3(0.42, 0.55, 0.72);
uniform vec4 key_color : source_color = vec4(1.12, 1.04, 0.92, 1.0);
uniform vec3 rim_dir = vec3(-0.55, 0.25, 0.45);
uniform vec4 rim_color : source_color = vec4(0.55, 0.7, 1.15, 1.0);
uniform vec4 ambient_color : source_color = vec4(0.78, 0.76, 0.82, 1.0);
uniform float light_amount = 1.0;

vec3 rgb2hsv(vec3 c) {
	vec4 K = vec4(0.0, -1.0 / 3.0, 2.0 / 3.0, -1.0);
	vec4 p = mix(vec4(c.bg, K.wz), vec4(c.gb, K.xy), step(c.b, c.g));
	vec4 q = mix(vec4(p.xyw, c.r), vec4(c.r, p.yzx), step(p.x, p.r));
	float d = q.x - min(q.w, q.y);
	float e = 1.0e-10;
	return vec3(abs(q.z + (q.w - q.y) / (6.0 * d + e)), d / (q.x + e), q.x);
}

vec3 hsv2rgb(vec3 c) {
	vec4 K = vec4(1.0, 2.0 / 3.0, 1.0 / 3.0, 3.0);
	vec3 p = abs(fract(c.xxx + K.xyz) * 6.0 - K.www);
	return c.z * mix(K.xxx, clamp(p - K.xxx, 0.0, 1.0), c.y);
}

vec3 decode_normal(vec2 uv) {
	vec3 n = texture(normal_tex, uv).rgb * 2.0 - 1.0;
	if (flip_h > 0.5) {
		n.x = -n.x;
	}
	return normalize(n);
}

void fragment() {
	vec4 tex = texture(TEXTURE, UV);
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
	if (light_amount > 0.001) {
		vec3 n = vec3(0.0, 0.12, 1.0);
		if (has_normal > 0.5) {
			n = decode_normal(UV);
			NORMAL_MAP = n * 0.5 + 0.5;
		}
		n = normalize(n);
		vec3 kd = normalize(key_dir);
		vec3 rd = normalize(rim_dir);
		float ndotl = max(dot(n, kd), 0.0);
		float wrap = ndotl * 0.42 + 0.58;
		float rim = pow(max(dot(n, rd), 0.0), 2.2) * 0.28;
		vec3 lit = ambient_color.rgb * 0.92 + key_color.rgb * wrap * 0.38 + rim_color.rgb * rim;
		outc *= mix(vec3(1.0), lit, clamp(light_amount, 0.0, 1.0));
	}
	COLOR = vec4(outc * tint.rgb, tex.a * a);
}
