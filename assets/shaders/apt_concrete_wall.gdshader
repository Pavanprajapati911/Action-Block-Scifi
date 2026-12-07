shader_type spatial;
render_mode blend_mix, depth_draw_opaque, cull_back, diffuse_burley, specular_schlick_ggx;

uniform vec3 concrete_color : source_color = vec3(0.085, 0.090, 0.100);
uniform vec3 seam_color : source_color = vec3(0.030, 0.033, 0.040);
uniform float panel_w = 1.65;
uniform float panel_h = 1.15;

float hash21(vec2 p) {
	p = fract(p * vec2(123.34, 456.21));
	p += dot(p, p + 45.32);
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
		p *= 2.1;
		a *= 0.5;
	}
	return v;
}

varying vec3 world_pos;
varying vec3 world_normal;

void vertex() {
	world_pos = (MODEL_MATRIX * vec4(VERTEX, 1.0)).xyz;
	world_normal = normalize((MODEL_MATRIX * vec4(NORMAL, 0.0)).xyz);
}

void fragment() {
	vec2 wp = (abs(world_normal.x) > abs(world_normal.z)) ? world_pos.zy : world_pos.xy;
	if (abs(world_normal.y) > 0.7) {
		wp = world_pos.xz;
	}

	vec2 puv = vec2(wp.x / panel_w, wp.y / panel_h);
	vec2 pid = floor(puv);
	vec2 pf = fract(puv);

	// Architectural poured-concrete panel joints & tie-rod cone holes (exact reference wall detail!)
	float edge = min(min(pf.x, 1.0 - pf.x), min(pf.y, 1.0 - pf.y));
	float seam = 1.0 - smoothstep(0.007, 0.018, edge);

	vec2 tie_d = min(pf, 1.0 - pf);
	float tie_hole = 1.0 - smoothstep(0.015, 0.025, length(tie_d - vec2(0.14, 0.22)));

	float mottling = fbm(wp * 0.95);
	float pores = noise(wp * 26.0);
	float panel_tint = (hash21(pid) - 0.5) * 0.024;
	// Subtle realistic darkening near base/ceiling corners
	float base_ao = smoothstep(0.45, 0.0, mod(world_pos.y, 3.60)) * 0.16;

	vec3 col = concrete_color + vec3(panel_tint) + vec3((mottling - 0.5) * 0.032) + vec3((pores - 0.5) * 0.012);
	col = mix(col, seam_color, clamp(seam * 0.85 + tie_hole * 0.65 + base_ao, 0.0, 0.92));

	float e = 0.012;
	float h0 = mottling * 0.6 + pores * 0.25 - seam * 0.7 - tie_hole * 0.5;
	float hx = fbm((wp + vec2(e, 0.0)) * 0.95) * 0.6 + noise((wp + vec2(e, 0.0)) * 26.0) * 0.25 - seam * 0.7;
	float hy = fbm((wp + vec2(0.0, e)) * 0.95) * 0.6 + noise((wp + vec2(0.0, e)) * 26.0) * 0.25 - seam * 0.7;
	vec3 nmap = normalize(vec3((h0 - hx) * 1.3, (h0 - hy) * 1.3, 1.0));

	ALBEDO = col;
	METALLIC = 0.08;
	ROUGHNESS = clamp(0.62 + (mottling - 0.5) * 0.22 + seam * 0.22, 0.36, 0.92);
	SPECULAR = 0.45;
	NORMAL_MAP = nmap * 0.5 + 0.5;
	NORMAL_MAP_DEPTH = 0.45;
}
