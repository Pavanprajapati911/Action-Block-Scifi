shader_type spatial;
render_mode blend_mix, depth_draw_never, cull_disabled, unshaded;

uniform vec4 steam_color : source_color = vec4(0.35, 0.88, 0.92, 0.22);

void vertex() {
	// Camera-facing billboard preserving particle scale
	mat4 m = MODELVIEW_MATRIX;
	float sx = length(vec3(MODEL_MATRIX[0].xyz));
	float sy = length(vec3(MODEL_MATRIX[1].xyz));
	MODELVIEW_MATRIX = VIEW_MATRIX * mat4(
		vec4(INV_VIEW_MATRIX[0].xyz * sx, 0.0),
		vec4(INV_VIEW_MATRIX[1].xyz * sy, 0.0),
		vec4(INV_VIEW_MATRIX[2].xyz, 0.0),
		MODEL_MATRIX[3]
	);
}

void fragment() {
	vec2 d = UV - vec2(0.5);
	float dist = length(d) * 2.0;
	// Soft wispy radial puff fading smoothly to 0 well before quad edges
	float puff = pow(clamp(1.0 - dist, 0.0, 1.0), 2.1);
	float swirl = 0.78 + 0.22 * sin(UV.x * 9.0 + TIME * 1.4) * cos(UV.y * 9.0 - TIME * 1.1);
	ALBEDO = steam_color.rgb * COLOR.rgb;
	ALPHA = puff * swirl * steam_color.a * COLOR.a;
}
