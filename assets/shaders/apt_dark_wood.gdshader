shader_type spatial;
render_mode blend_mix, depth_draw_opaque, cull_back, diffuse_burley, specular_schlick_ggx;

uniform vec3 wood_dark : source_color = vec3(0.055, 0.036, 0.025);
uniform vec3 wood_light : source_color = vec3(0.115, 0.075, 0.050);

float hash21(vec2 p) {
	p = fract(p * vec2(127.1, 311.7));
	p += dot(p, p + 41.9);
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

void vertex() {
	world_pos = (MODEL_MATRIX * vec4(VERTEX, 1.0)).xyz;
}

void fragment() {
	vec2 wp = world_pos.xz + world_pos.xy * 0.5;
	float n = noise(wp * 4.5);
	float rings = sin((wp.x * 28.0 + n * 5.2)) * 0.5 + 0.5;
	float grain = noise(vec2(wp.x * 65.0, wp.y * 8.0));
	float f = clamp(rings * 0.65 + grain * 0.35, 0.0, 1.0);
	ALBEDO = mix(wood_dark, wood_light, f);
	METALLIC = 0.02;
	ROUGHNESS = clamp(0.36 + (1.0 - f) * 0.22, 0.22, 0.70);
	CLEARCOAT = 0.25;
	CLEARCOAT_ROUGHNESS = 0.28;
}
