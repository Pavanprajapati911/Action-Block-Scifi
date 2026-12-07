shader_type spatial;
render_mode blend_mix, depth_draw_opaque, cull_back, diffuse_burley, specular_schlick_ggx;

uniform vec3 rug_color : source_color = vec3(0.072, 0.075, 0.084);
uniform vec3 accent_thread : source_color = vec3(0.115, 0.118, 0.128);

float hash21(vec2 p) {
	p = fract(p * vec2(127.1, 311.7));
	p += dot(p, p + 41.2);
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
	vec2 wp = world_pos.xz;
	// Fine woven charcoal heather texture matching Panels 1, 2, 3, 4 area rugs
	float warp = sin(wp.x * 160.0) * 0.5 + 0.5;
	float weft = sin(wp.y * 160.0) * 0.5 + 0.5;
	float weave = mix(warp, weft, 0.5);
	float heather = noise(wp * 5.5) * 0.6 + noise(wp * 22.0) * 0.4;
	vec3 col = mix(rug_color, accent_thread, clamp(heather * 0.75 + weave * 0.25, 0.0, 1.0));
	ALBEDO = col;
	METALLIC = 0.0;
	ROUGHNESS = clamp(0.88 + weave * 0.10, 0.80, 0.98);
	SPECULAR = 0.15;
}
