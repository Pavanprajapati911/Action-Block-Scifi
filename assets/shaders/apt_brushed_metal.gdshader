shader_type spatial;
render_mode blend_mix, depth_draw_opaque, cull_back, diffuse_burley, specular_schlick_ggx;

uniform vec3 metal_color : source_color = vec3(0.045, 0.050, 0.060);
uniform float metallic_amount : hint_range(0.0, 1.0) = 0.86;
uniform float base_roughness : hint_range(0.08, 0.8) = 0.32;

float hash21(vec2 p) {
	p = fract(p * vec2(127.1, 311.7));
	p += dot(p, p + 34.5);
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
	// Fine directional brushed metal streaks + subtle smudge/fingerprint roughness variation
	float brush = noise(vec2(wp.x * 85.0, wp.y * 8.0)) * 0.6 + noise(vec2(wp.x * 160.0, wp.y * 14.0)) * 0.4;
	float smudge = noise(wp * 2.8);
	vec3 col = metal_color + vec3((brush - 0.5) * 0.015) + vec3((smudge - 0.5) * 0.010);
	ALBEDO = col;
	METALLIC = metallic_amount;
	ROUGHNESS = clamp(base_roughness + (brush - 0.5) * 0.12 + (smudge - 0.5) * 0.14, 0.12, 0.72);
	SPECULAR = 0.65;
}
