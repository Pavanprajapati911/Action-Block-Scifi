shader_type spatial;
render_mode blend_mix, depth_draw_opaque, cull_back, specular_schlick_ggx;

uniform vec3 fluid_color : source_color = vec3(0.02, 0.78, 0.68);
uniform vec3 deep_color : source_color = vec3(0.01, 0.22, 0.28);
uniform float emission_strength : hint_range(0.5, 5.0) = 2.4;

float hash21(vec2 p) {
	p = fract(p * vec2(123.34, 456.21));
	p += dot(p, p + 45.32);
	return fract(p.x * p.y);
}

void fragment() {
	// Rising animated micro-bubbles inside bio stasis cylinder
	vec2 b_uv = vec2(UV.x * 14.0, UV.y * 12.0 - TIME * 1.15);
	vec2 id = floor(b_uv);
	vec2 gv = fract(b_uv) - 0.5;
	float h = hash21(id);
	vec2 center = vec2((h - 0.5) * 0.55, (fract(h * 13.7) - 0.5) * 0.55);
	float rad = 0.06 + fract(h * 7.1) * 0.11;
	float bubble = smoothstep(rad, rad * 0.35, length(gv - center)) * step(0.42, h);

	// Secondary smaller fast bubbles
	vec2 b_uv2 = vec2(UV.x * 26.0 + 3.1, UV.y * 22.0 - TIME * 1.85);
	vec2 id2 = floor(b_uv2);
	vec2 gv2 = fract(b_uv2) - 0.5;
	float h2 = hash21(id2);
	float bubble2 = smoothstep(0.11, 0.04, length(gv2)) * step(0.58, h2);

	float caustic = 0.5 + 0.5 * sin(UV.y * 18.0 - TIME * 2.2 + sin(UV.x * 12.0 + TIME));
	float fresnel = pow(1.0 - clamp(dot(normalize(NORMAL), normalize(VIEW)), 0.0, 1.0), 2.2);

	vec3 col = mix(deep_color, fluid_color, 0.45 + caustic * 0.35 + fresnel * 0.4);
	float b_glow = clamp(bubble + bubble2 * 0.7, 0.0, 1.0);

	ALBEDO = col;
	ROUGHNESS = 0.08;
	SPECULAR = 0.85;
	EMISSION = (col * 0.7 + vec3(0.4, 1.0, 0.92) * b_glow * 1.3 + fluid_color * fresnel * 0.6) * emission_strength;
	ALPHA = clamp(0.46 + fresnel * 0.32 + b_glow * 0.35, 0.25, 0.92);
}
