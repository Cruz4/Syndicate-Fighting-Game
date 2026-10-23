shader_type canvas_item;
render_mode unshaded, blend_mix;

uniform float t = 0.0;
uniform vec2 view = vec2(1920.0, 1080.0);
uniform float pulse = 0.0;

float hash(vec2 p) {
	return fract(sin(dot(p, vec2(127.1, 311.7))) * 43758.5453);
}

float ping(float x) {
	return 1.0 - abs(fract(x) * 2.0 - 1.0);
}

void fragment() {
	vec2 uv = FRAGCOORD.xy / max(view, vec2(1.0));
	vec2 p = uv * 2.0 - 1.0;
	p.x *= view.x / max(view.y, 1.0);
	vec2 px = FRAGCOORD.xy;

	vec3 col = mix(vec3(0.020, 0.020, 0.031), vec3(0.078, 0.078, 0.122), exp(-dot(p * vec2(0.72, 0.9), p * vec2(0.72, 0.9))) * 0.9);
	float g_hot = exp(-dot((uv - vec2(0.02, -0.08)) * vec2(2.1, 2.3), (uv - vec2(0.02, -0.08)) * vec2(2.1, 2.3)));
	col = mix(col, vec3(0.55, 0.05, 0.12), g_hot * 0.8);
	float g_cyan = exp(-dot((uv - vec2(1.05, 1.08)) * vec2(2.0, 2.1), (uv - vec2(1.05, 1.08)) * vec2(2.0, 2.1)));
	col = mix(col, vec3(0.02, 0.28, 0.36), g_cyan * 0.7);

	float ang = -0.349;
	vec2 rot = vec2(px.x * cos(ang) - px.y * sin(ang), px.x * sin(ang) + px.y * cos(ang));
	float slide = ping(t / 3.6) * 34.0;
	float thin = 1.0 - smoothstep(0.0, 0.045, fract((rot.x + slide) / 28.0));
	col += vec3(0.75, 0.12, 0.22) * thin * 0.55;
	float thick = 1.0 - smoothstep(0.0, 0.018, fract((rot.x + ping(t / 2.4) * 120.0) / 110.0));
	col += vec3(1.0, 0.165, 0.353) * thick * 0.7;

	vec2 cell = floor(uv * vec2(42.0, 24.0));
	float h = hash(cell);
	if (h > 0.93) {
		float d = length(fract(uv * vec2(42.0, 24.0)) - 0.5);
		float tw = 0.45 + 0.55 * hash(cell + floor(t * 1.5));
		vec3 ec = h > 0.975 ? vec3(0.133, 0.906, 1.0) : (h > 0.95 ? vec3(1.0, 0.165, 0.353) : vec3(1.0, 0.55, 0.2));
		col += ec * tw * smoothstep(0.16, 0.0, d);
	}

	col *= 0.9 + 0.1 * smoothstep(0.2, 0.8, abs(fract(px.y / 3.0) - 0.5) * 2.0);
	col *= mix(0.4, 1.0, smoothstep(1.15, 0.48, length(p * vec2(0.82, 1.0))));
	col += vec3(1.0, 0.165, 0.353) * pulse * 0.04;
	COLOR = vec4(col, 1.0);
}
