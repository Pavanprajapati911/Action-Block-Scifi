shader_type spatial;
render_mode blend_mix, depth_draw_opaque, cull_back, specular_schlick_ggx;

uniform sampler2D screen_atlas : source_color, filter_linear_mipmap;
uniform vec2 quadrant = vec2(0.0, 0.0); // (0,0), (1,0), (0,1), (1,1)
uniform float emission_strength : hint_range(0.5, 6.0) = 2.4;
uniform float scanline_strength : hint_range(0.0, 0.5) = 0.16;
uniform float time_offset = 0.0;

void fragment() {
	// Map 0..1 UV cleanly into selected 2x2 atlas quadrant with slight inset to avoid border bleed
	vec2 sub_uv = quadrant * 0.5 + vec2(0.012) + UV * 0.476;

	// Subtle horizontal scan sweep & micro chromatic split
	float t = TIME + time_offset;
	float sweep_pos = fract(t * 0.16);
	float sweep = exp(-abs(UV.y - sweep_pos) * 32.0) * 0.35;

	float r = texture(screen_atlas, sub_uv + vec2(0.0012, 0.0)).r;
	float g = texture(screen_atlas, sub_uv).g;
	float b = texture(screen_atlas, sub_uv - vec2(0.0012, 0.0)).b;
	vec3 col = vec3(r, g, b);

	float scan = 1.0 - scanline_strength * (0.5 + 0.5 * sin(UV.y * 420.0));
	float flicker = 0.96 + 0.04 * sin(t * 24.0 + sin(t * 5.7));

	ALBEDO = col * 0.15;
	ROUGHNESS = 0.14;
	METALLIC = 0.05;
	EMISSION = col * emission_strength * scan * flicker * (1.0 + sweep);
}
