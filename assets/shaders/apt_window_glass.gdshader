shader_type spatial;
render_mode blend_mix, depth_draw_opaque, cull_disabled, specular_schlick_ggx;

uniform vec3 tint_color : source_color = vec3(0.03, 0.05, 0.09);
uniform float base_alpha : hint_range(0.04, 0.35) = 0.11;

void fragment() {
	float fresnel = pow(1.0 - clamp(dot(normalize(NORMAL), normalize(VIEW)), 0.0, 1.0), 3.4);
	// Subtle architectural glass condensation near very bottom sill
	float sill_mist = smoothstep(0.14, 0.0, UV.y) * 0.18;
	ALBEDO = tint_color;
	METALLIC = 0.06;
	ROUGHNESS = clamp(0.03 + sill_mist * 0.22, 0.02, 0.26);
	SPECULAR = 0.92;
	ALPHA = clamp(base_alpha + fresnel * 0.26 + sill_mist * 0.12, 0.06, 0.46);
}
