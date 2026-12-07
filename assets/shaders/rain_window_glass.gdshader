shader_type spatial;
render_mode blend_mix, depth_draw_opaque, cull_disabled, specular_schlick_ggx;

uniform vec3 tint_color : source_color = vec3(0.04, 0.09, 0.13);
uniform vec3 neon_tint : source_color = vec3(0.10, 0.65, 0.95);
uniform float rain_density : hint_range(2.0, 24.0) = 10.0;
uniform float rain_speed : hint_range(0.1, 2.0) = 0.48;
uniform float base_alpha : hint_range(0.05, 0.6) = 0.20;

float hash21(vec2 p) {
	p = fract(p * vec2(234.34, 435.345));
	p += dot(p, p + 34.23);
	return fract(p.x * p.y);
}

vec3 rain_layer(vec2 uv, float t, float scale) {
	vec2 aspect = vec2(2.6, 1.0);
	vec2 st = uv * scale * aspect;
	st.y += t * 0.25;
	vec2 id = floor(st);
	vec2 gv = fract(st) - 0.5;

	float n = hash21(id);
	float lt = t + n * 6.2831;
	float w = uv.y * 10.0;
	float x = (n - 0.5) * 0.72;
	x += (0.4 - abs(x)) * sin(3.0 * w) * pow(sin(w), 6.0) * 0.42;
	float y = -sin(lt + sin(lt + sin(lt) * 0.5)) * 0.43;
	y -= (gv.x - x) * (gv.x - x);

	vec2 drop_pos = (gv - vec2(x, y)) / aspect;
	float drop = smoothstep(0.055, 0.02, length(drop_pos));

	vec2 trail_pos = (gv - vec2(x, t * 0.25)) / aspect;
	trail_pos.y = (fract(trail_pos.y * 8.0) - 0.5) / 8.0;
	float trail = smoothstep(0.032, 0.01, length(trail_pos));
	float fog_trail = smoothstep(-0.05, 0.05, drop_pos.y);
	fog_trail *= smoothstep(0.5, y, gv.y);
	trail *= fog_trail;
	fog_trail *= smoothstep(0.055, 0.025, abs(drop_pos.x));

	return vec3(drop_pos * drop * 30.0 + trail_pos * trail * 15.0, max(drop, trail * 0.7) + fog_trail * 0.35);
}

void fragment() {
	float t = TIME * rain_speed;
	vec3 r1 = rain_layer(UV, t, rain_density);
	vec3 r2 = rain_layer(UV * 1.45 + vec2(0.37, 0.19), t * 1.18, rain_density * 1.2);
	vec2 drop_offset = r1.xy + r2.xy * 0.65;
	float drop_mask = clamp(r1.z + r2.z * 0.75, 0.0, 1.0);

	// Subtle condensation fogging near bottom & edges
	float edge_cond = smoothstep(0.38, 0.0, UV.y) * 0.35 + smoothstep(0.08, 0.0, min(UV.x, 1.0 - UV.x)) * 0.25;
	float fresnel = pow(1.0 - clamp(dot(normalize(NORMAL), normalize(VIEW)), 0.0, 1.0), 3.0);

	vec3 n_pert = normalize(vec3(drop_offset.x * 0.18, drop_offset.y * 0.18, 1.0));
	NORMAL_MAP = n_pert * 0.5 + 0.5;
	NORMAL_MAP_DEPTH = 0.6;

	ALBEDO = mix(tint_color, neon_tint * 0.35, fresnel * 0.5 + drop_mask * 0.3);
	METALLIC = 0.1;
	ROUGHNESS = clamp(0.04 + edge_cond * 0.28 - drop_mask * 0.18, 0.02, 0.35);
	SPECULAR = 0.9;
	EMISSION = neon_tint * (drop_mask * 0.22 + fresnel * 0.12);
	ALPHA = clamp(base_alpha + fresnel * 0.24 + edge_cond * 0.14 + drop_mask * 0.16, 0.08, 0.68);
}
