shader_type spatial;
render_mode blend_mix, depth_draw_opaque, cull_back, specular_schlick_ggx;

uniform sampler2D poster_atlas : source_color, filter_linear_mipmap;
uniform vec2 quadrant = vec2(0.0, 0.0);
uniform float emission_boost : hint_range(0.0, 2.5) = 0.65;

void fragment() {
	vec2 sub_uv = quadrant * 0.5 + vec2(0.012) + UV * 0.476;
	vec3 col = texture(poster_atlas, sub_uv).rgb;
	float lum = max(col.r, max(col.g, col.b));
	float glow_mask = smoothstep(0.32, 0.92, lum);
	ALBEDO = col;
	ROUGHNESS = 0.26;
	METALLIC = 0.04;
	// Subtle gallery backlight so artwork reads cleanly + glowing neon ink accents
	EMISSION = col * (0.24 + glow_mask * emission_boost);
}
