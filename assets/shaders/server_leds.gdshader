shader_type spatial;
render_mode blend_mix, depth_draw_opaque, cull_back, specular_schlick_ggx;

uniform float seed_offset = 0.0;
uniform float emission_strength : hint_range(1.0, 8.0) = 3.8;

float hash21(vec2 p) {
	p = fract(p * vec2(127.1, 311.7));
	p += dot(p, p + 34.5);
	return fract(p.x * p.y);
}

void fragment() {
	// 18 columns x 36 rows of miniature server status LEDs
	vec2 grid = vec2(18.0, 36.0);
	vec2 cell = floor(UV * grid);
	vec2 f = fract(UV * grid);

	// Only light up LED strips along each server blade edge (skip every 3rd row for ventilation slot)
	float is_blade_row = step(0.5, mod(cell.y, 3.0));
	// Make small crisp rectangular LED dots
	float dot_mask = step(0.24, f.x) * step(f.x, 0.76) * step(0.32, f.y) * step(f.y, 0.68);

	float id = hash21(cell + vec2(seed_offset * 17.3, seed_offset * 9.1));
	float speed = 1.5 + id * 7.5;
	float pulse = step(0.42, sin(TIME * speed + id * 45.0) * 0.5 + 0.5);
	// Some LEDs stay steady on, others blink rapidly
	float steady = step(0.72, id);
	float active = max(steady, pulse * step(0.30, id));

	// Assign cyberpunk telemetry LED palette: cyan, green, amber, occasional red alert
	vec3 led_col = vec3(0.0, 0.92, 1.0);
	if (id < 0.45) {
		led_col = vec3(0.12, 1.0, 0.45); // matrix green
	} else if (id > 0.88) {
		led_col = vec3(1.0, 0.18, 0.15); // fault red
	} else if (id > 0.74) {
		led_col = vec3(1.0, 0.58, 0.08); // amber disk I/O
	}

	float final_mask = is_blade_row * dot_mask * active;
	ALBEDO = vec3(0.015, 0.018, 0.022);
	ROUGHNESS = 0.25;
	METALLIC = 0.4;
	EMISSION = led_col * final_mask * emission_strength;
}
