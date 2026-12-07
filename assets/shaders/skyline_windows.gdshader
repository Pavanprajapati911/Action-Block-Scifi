shader_type spatial;
render_mode blend_mix, depth_draw_opaque, cull_back, specular_schlick_ggx;

uniform vec3 building_color : source_color = vec3(0.018, 0.024, 0.036);
uniform vec3 accent_neon : source_color = vec3(0.0, 0.85, 1.0);
uniform float window_scale_x = 1.55;
uniform float window_scale_y = 0.82;
uniform float lit_ratio : hint_range(0.05, 0.85) = 0.34;
uniform float emission_strength : hint_range(0.5, 6.0) = 2.1;
uniform float building_seed = 1.0;

float hash21(vec2 p) {
	p = fract(p * vec2(127.1, 311.7));
	p += dot(p, p + 74.7);
	return fract(p.x * p.y);
}

varying vec3 world_pos;
varying vec3 world_normal;

void vertex() {
	world_pos = (MODEL_MATRIX * vec4(VERTEX, 1.0)).xyz;
	world_normal = normalize((MODEL_MATRIX * vec4(NORMAL, 0.0)).xyz);
}

void fragment() {
	vec2 wall_uv = (abs(world_normal.x) > abs(world_normal.z)) ? world_pos.zy : world_pos.xy;
	float is_roof = step(0.65, abs(world_normal.y));

	vec2 grid = vec2(wall_uv.x * window_scale_x, wall_uv.y * window_scale_y);
	vec2 cell = floor(grid);
	vec2 f = fract(grid);

	// Sleek narrow high-rise ribbon window panes with crisp dark spandrels & mullions
	float win_pane = step(0.16, f.x) * step(f.x, 0.84) * step(0.30, f.y) * step(f.y, 0.74);
	// Structural mechanical floor every 12 stories
	float mech_floor = step(0.5, mod(cell.y, 12.0));

	// Cluster rooms organically along office floors for realistic skyscraper silhouettes
	float floor_rnd = hash21(vec2(cell.y, building_seed * 3.1));
	float cluster_rnd = hash21(vec2(floor(cell.x * 0.35), cell.y + building_seed * 11.7));
	float cell_rnd = hash21(cell + vec2(building_seed * 19.7, building_seed * 7.3));

	float effective_lit = clamp(lit_ratio * (0.55 + floor_rnd * 0.9), 0.08, 0.72);
	float lit = step(1.0 - effective_lit, mix(cell_rnd, cluster_rnd, 0.48)) * win_pane * mech_floor * (1.0 - is_roof);

	// Refined cinematic Blade Runner window color temperature distribution
	vec3 w_col = vec3(0.95, 0.74, 0.44); // warm sodium/amber apartment
	if (cell_rnd > 0.94) {
		w_col = vec3(1.0, 0.16, 0.56); // rare hot magenta neon loft
	} else if (cell_rnd > 0.72) {
		w_col = vec3(0.32, 0.84, 1.0); // cool cyan office
	} else if (cell_rnd > 0.48) {
		w_col = vec3(0.76, 0.88, 1.0); // crisp fluorescent corporate
	}

	// Interior room brightness variation + ceiling glow falloff
	float room_depth = (0.45 + 0.55 * hash21(cell + vec2(4.2, 9.1))) * (0.55 + 0.45 * f.y);

	// Sleek architectural neon cornice band on occasional mechanical floors
	float trim_band = (1.0 - mech_floor) * step(0.44, f.y) * step(f.y, 0.56) * step(0.68, hash21(vec2(cell.y, building_seed))) * (1.0 - is_roof);

	// Subtle vertical atmospheric depth fade near canyon abyss
	float abyss_fade = smoothstep(-32.0, -4.0, world_pos.y);

	ALBEDO = building_color;
	ROUGHNESS = 0.50;
	METALLIC = 0.32;
	EMISSION = (w_col * lit * room_depth + accent_neon * trim_band * 1.1) * emission_strength * (0.35 + 0.65 * abyss_fade);
}
