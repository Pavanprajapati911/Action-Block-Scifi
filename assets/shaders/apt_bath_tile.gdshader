shader_type spatial;
render_mode blend_mix, depth_draw_opaque, cull_back, diffuse_burley, specular_schlick_ggx;

uniform vec3 tile_color : source_color = vec3(0.042, 0.046, 0.054);
uniform vec3 grout_color : source_color = vec3(0.014, 0.016, 0.020);
uniform vec2 tile_size = vec2(0.45, 0.22);
uniform float base_roughness : hint_range(0.1, 0.8) = 0.34;

float hash21(vec2 p) {
	p = fract(p * vec2(127.1, 311.7));
	p += dot(p, p + 31.4);
	return fract(p.x * p.y);
}

float noise(vec2 p) {
	vec2 i = floor(p);
	vec2 f = fract(p);
	vec2 u = f * f * (3.0 - 2.0 * f);
	return mix(mix(hash21(i), hash21(i + vec2(1.0, 0.0)), u.x),
	           mix(hash21(i + vec2(0.0, 1.0)), hash21(i + vec2(1.0, 1.0)), u.x), u.y);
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

	// Staggered running-bond dark charcoal slate brick tiles (Exact Reference Panel 4!)
	float row = floor(wp.y / tile_size.y);
	float offset_x = mod(row, 2.0) * 0.5;
	vec2 tuv = vec2(wp.x / tile_size.x + offset_x, wp.y / tile_size.y);
	vec2 tid = floor(tuv);
	vec2 tf = fract(tuv);

	float gx = min(tf.x, 1.0 - tf.x) * tile_size.x;
	float gy = min(tf.y, 1.0 - tf.y) * tile_size.y;
	float grout = 1.0 - smoothstep(0.003, 0.007, min(gx, gy));

	float tile_var = (hash21(tid) - 0.5) * 0.018;
	float slate_grain = noise(wp * 16.0) * 0.5 + noise(wp * 44.0) * 0.5;

	vec3 col = tile_color + vec3(tile_var) + vec3((slate_grain - 0.5) * 0.014);
	col = mix(col, grout_color, grout * 0.92);

	ALBEDO = col;
	METALLIC = 0.08;
	ROUGHNESS = clamp(base_roughness + (slate_grain - 0.5) * 0.14 + tile_var * 2.0 + grout * 0.45, 0.16, 0.92);
	SPECULAR = 0.58;
	CLEARCOAT = (1.0 - grout) * 0.28;
	CLEARCOAT_ROUGHNESS = 0.24;
}
