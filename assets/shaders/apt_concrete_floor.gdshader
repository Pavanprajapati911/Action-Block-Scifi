shader_type spatial;
render_mode blend_mix, depth_draw_opaque, cull_back, diffuse_burley, specular_schlick_ggx;

uniform vec3 concrete_base : source_color = vec3(0.068, 0.072, 0.080);
uniform vec3 seam_color : source_color = vec3(0.024, 0.026, 0.032);
uniform float slab_size : hint_range(0.5, 4.0) = 1.8;
uniform float polish_amount : hint_range(0.0, 1.0) = 0.58;

float hash21(vec2 p) {
	p = fract(p * vec2(127.1, 311.7));
	p += dot(p, p + 43.17);
	return fract(p.x * p.y);
}

float noise(vec2 p) {
	vec2 i = floor(p);
	vec2 f = fract(p);
	vec2 u = f * f * (3.0 - 2.0 * f);
	return mix(mix(hash21(i), hash21(i + vec2(1.0, 0.0)), u.x),
	           mix(hash21(i + vec2(0.0, 1.0)), hash21(i + vec2(1.0, 1.0)), u.x), u.y);
}

float fbm(vec2 p) {
	float v = 0.0;
	float a = 0.5;
	for (int i = 0; i < 4; i++) {
		v += a * noise(p);
		p *= 2.05;
		a *= 0.5;
	}
	return v;
}

varying vec3 world_pos;

void vertex() {
	world_pos = (MODEL_MATRIX * vec4(VERTEX, 1.0)).xyz;
}

void fragment() {
	vec2 wp = world_pos.xz / slab_size;
	vec2 sid = floor(wp);
	vec2 sf = fract(wp);

	// Crisp subtle architectural concrete expansion joints
	float edge = min(min(sf.x, 1.0 - sf.x), min(sf.y, 1.0 - sf.y));
	float seam = 1.0 - smoothstep(0.004, 0.012, edge);

	// Organic mottled poured-concrete clouding & subtle micro scuffs
	float macro = fbm(world_pos.xz * 0.42);
	float mid = fbm(world_pos.xz * 2.2 + vec2(7.1, -3.4));
	float micro = noise(world_pos.xz * 24.0);
	float slab_var = (hash21(sid) - 0.5) * 0.018;

	vec3 col = concrete_base + vec3(slab_var) + vec3((macro - 0.5) * 0.028) + vec3((mid - 0.5) * 0.016);
	col = mix(col, seam_color, seam * 0.85);

	// Sleek semi-polished architectural concrete (subtle reflective sheen, NOT wet puddles)
	float sheen = smoothstep(0.32, 0.72, macro * 0.65 + mid * 0.35);
	float rough = mix(0.46, 0.14, sheen * polish_amount) + (micro - 0.5) * 0.05;
	rough = mix(rough, 0.78, seam);

	float e = 0.012;
	float h0 = mid * 0.5 + micro * 0.2 - seam * 0.8;
	float hx = fbm((world_pos.xz + vec2(e, 0.0)) * 2.2 + vec2(7.1, -3.4)) * 0.5 + noise((world_pos.xz + vec2(e, 0.0)) * 24.0) * 0.2 - seam * 0.8;
	float hy = fbm((world_pos.xz + vec2(0.0, e)) * 2.2 + vec2(7.1, -3.4)) * 0.5 + noise((world_pos.xz + vec2(0.0, e)) * 24.0) * 0.2 - seam * 0.8;
	vec3 nmap = normalize(vec3((h0 - hx) * 1.2, (h0 - hy) * 1.2, 1.0));

	ALBEDO = col;
	METALLIC = 0.08;
	ROUGHNESS = clamp(rough, 0.12, 0.88);
	SPECULAR = 0.62;
	CLEARCOAT = sheen * polish_amount * 0.45;
	CLEARCOAT_ROUGHNESS = 0.18;
	NORMAL_MAP = nmap * 0.5 + 0.5;
	NORMAL_MAP_DEPTH = 0.32;
}
