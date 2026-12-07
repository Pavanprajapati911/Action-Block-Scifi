shader_type spatial;
render_mode blend_mix, depth_draw_opaque, cull_back, diffuse_burley, specular_schlick_ggx;

uniform vec3 base_color : source_color = vec3(0.035, 0.040, 0.050);
uniform vec3 seam_color : source_color = vec3(0.015, 0.018, 0.024);
uniform float tile_scale : hint_range(0.2, 4.0) = 1.0;
uniform float wetness : hint_range(0.0, 1.0) = 0.72;
uniform float puddle_scale : hint_range(0.05, 1.0) = 0.22;

float hash21(vec2 p) {
	p = fract(p * vec2(123.34, 456.21));
	p += dot(p, p + 45.32);
	return fract(p.x * p.y);
}

float noise(vec2 p) {
	vec2 i = floor(p);
	vec2 f = fract(p);
	vec2 u = f * f * (3.0 - 2.0 * f);
	float a = hash21(i);
	float b = hash21(i + vec2(1.0, 0.0));
	float c = hash21(i + vec2(0.0, 1.0));
	float d = hash21(i + vec2(1.0, 1.0));
	return mix(mix(a, b, u.x), mix(c, d, u.x), u.y);
}

float fbm(vec2 p) {
	float v = 0.0;
	float amp = 0.5;
	for (int i = 0; i < 4; i++) {
		v += amp * noise(p);
		p *= 2.07;
		amp *= 0.5;
	}
	return v;
}

varying vec3 world_pos;

void vertex() {
	world_pos = (MODEL_MATRIX * vec4(VERTEX, 1.0)).xyz;
}

void fragment() {
	vec2 wp = world_pos.xz * tile_scale;
	vec2 tile_uv = fract(wp * 0.5);
	vec2 tile_id = floor(wp * 0.5);

	// Recessed industrial slab tile grooves + sub-panel detail
	float edge_x = min(tile_uv.x, 1.0 - tile_uv.x);
	float edge_y = min(tile_uv.y, 1.0 - tile_uv.y);
	float edge = min(edge_x, edge_y);
	float seam = 1.0 - smoothstep(0.008, 0.024, edge);

	// Micro concrete / brushed epoxy grit
	float grain = fbm(wp * 6.5);
	float macro_var = fbm(world_pos.xz * 0.35);
	float tile_tint = (hash21(tile_id) - 0.5) * 0.015;

	// Puddle / wet sheen mask
	float wet_noise = fbm(world_pos.xz * puddle_scale + vec2(4.2, -1.7));
	float puddle = smoothstep(1.0 - wetness, 1.0 - wetness * 0.38, wet_noise);

	vec3 col = base_color + vec3(tile_tint) + vec3((grain - 0.5) * 0.022);
	col = mix(col, seam_color, seam * 0.85);
	// Wet areas darken slightly for realism
	col *= mix(1.0, 0.62, puddle);

	float rough = mix(0.42 + grain * 0.16 + macro_var * 0.08, 0.045, puddle);
	rough = mix(rough, 0.72, seam * (1.0 - puddle * 0.7));

	// Procedural micro normal perturbation (flat in puddles, tactile on dry slabs)
	float e = 0.015;
	float h0 = fbm(wp * 8.0) * (1.0 - puddle * 0.92) - seam * 0.65;
	float hx = fbm((wp + vec2(e, 0.0)) * 8.0) * (1.0 - puddle * 0.92) - seam * 0.65;
	float hy = fbm((wp + vec2(0.0, e)) * 8.0) * (1.0 - puddle * 0.92) - seam * 0.65;
	vec3 n_map = normalize(vec3((h0 - hx) * 1.4, (h0 - hy) * 1.4, 1.0));

	ALBEDO = col;
	METALLIC = mix(0.24, 0.10, puddle);
	ROUGHNESS = clamp(rough, 0.03, 0.92);
	SPECULAR = mix(0.55, 0.85, puddle);
	CLEARCOAT = puddle * 0.95;
	CLEARCOAT_ROUGHNESS = 0.04;
	NORMAL_MAP = n_map * 0.5 + 0.5;
	NORMAL_MAP_DEPTH = 0.45;
}
