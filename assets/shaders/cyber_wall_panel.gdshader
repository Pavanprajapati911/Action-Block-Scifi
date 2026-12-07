shader_type spatial;
render_mode blend_mix, depth_draw_opaque, cull_back, diffuse_burley, specular_schlick_ggx;

uniform vec3 panel_color : source_color = vec3(0.055, 0.064, 0.078);
uniform vec3 groove_color : source_color = vec3(0.018, 0.021, 0.028);
uniform float panel_width : hint_range(0.5, 4.0) = 1.6;
uniform float panel_height : hint_range(0.5, 4.0) = 1.2;
uniform float metallic_val : hint_range(0.0, 1.0) = 0.68;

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

	vec2 p_uv = vec2(wp.x / panel_width, wp.y / panel_height);
	vec2 pid = floor(p_uv);
	vec2 pf = fract(p_uv);

	// Crisp chamfered industrial wall panel seams
	float ex = min(pf.x, 1.0 - pf.x);
	float ey = min(pf.y, 1.0 - pf.y);
	float seam = 1.0 - smoothstep(0.012, 0.028, min(ex, ey));

	// Corner industrial bolt dimples
	vec2 corner_d = min(pf, 1.0 - pf);
	float bolt = 1.0 - smoothstep(0.014, 0.024, length(corner_d - vec2(0.065, 0.08)));

	// Subtle horizontal rib + brushed metal/concrete grain
	float grain = noise(wp * 14.0) * 0.6 + noise(wp * 42.0) * 0.4;
	float panel_var = (hash21(pid) - 0.5) * 0.022;
	// Subtle grime near floor
	float grime = smoothstep(0.9, 0.0, world_pos.y) * 0.25;

	vec3 col = panel_color + vec3(panel_var) + vec3((grain - 0.5) * 0.018);
	col = mix(col, groove_color, clamp(seam * 0.85 + bolt * 0.55 + grime, 0.0, 0.92));

	ALBEDO = col;
	METALLIC = metallic_val * (1.0 - grime * 0.7) * (1.0 - seam * 0.5);
	ROUGHNESS = clamp(0.32 + grain * 0.20 + seam * 0.35 + grime * 0.25, 0.14, 0.90);
}
