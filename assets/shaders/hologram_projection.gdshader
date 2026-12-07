shader_type spatial;
render_mode blend_add, depth_draw_never, cull_disabled, unshaded;

uniform sampler2D albedo_tex : source_color, filter_linear_mipmap;
uniform bool use_texture = false;
uniform vec3 holo_color : source_color = vec3(0.0, 0.92, 1.0);
uniform vec3 accent_color : source_color = vec3(1.0, 0.12, 0.58);
uniform float emission_strength : hint_range(0.5, 8.0) = 2.6;
uniform float scanline_density : hint_range(10.0, 260.0) = 90.0;
uniform float scanline_speed : hint_range(0.1, 8.0) = 2.2;
uniform float fresnel_power : hint_range(0.2, 6.0) = 2.0;
uniform float glitch_intensity : hint_range(0.0, 0.5) = 0.08;
uniform float opacity : hint_range(0.05, 1.0) = 0.85;

float hash11(float p) {
	return fract(sin(p * 127.1) * 43758.5453);
}

varying vec3 local_pos;

void vertex() {
	local_pos = VERTEX;
	// Occasional subtle hologram glitch horizontal jitter
	float glitch_t = floor(TIME * 7.0);
	float trigger = step(0.84, hash11(glitch_t));
	float band = step(0.65, fract(VERTEX.y * 5.0 + TIME * 1.3));
	VERTEX.x += trigger * band * (hash11(glitch_t + 19.3) - 0.5) * glitch_intensity;
}

void fragment() {
	float fresnel = pow(1.0 - abs(dot(normalize(NORMAL), normalize(VIEW))), fresnel_power);
	float scan = 0.62 + 0.38 * sin((UV.y + local_pos.y * 0.4) * scanline_density - TIME * scanline_speed * 6.0);
	float sweep = smoothstep(0.0, 0.12, abs(fract(UV.y * 0.8 - TIME * 0.22) - 0.5));
	float sweep_glow = (1.0 - sweep) * 0.65;

	float flicker = 0.92 + 0.08 * sin(TIME * 29.0) * sin(TIME * 7.3);

	if (use_texture) {
		vec2 uv = UV;
		float gt = floor(TIME * 8.0);
		if (hash11(gt) > 0.88 && abs(fract(uv.y * 3.0 + TIME) - 0.5) < 0.08) {
			uv.x += (hash11(gt + 3.1) - 0.5) * 0.035;
		}
		vec3 tex_col = texture(albedo_tex, uv).rgb;
		// Subtle chromatic aberration split on bright regions
		float r_ch = texture(albedo_tex, uv + vec2(0.003, 0.0)).r;
		float b_ch = texture(albedo_tex, uv - vec2(0.003, 0.0)).b;
		tex_col = vec3(r_ch, tex_col.g, b_ch);
		float lum = dot(tex_col, vec3(0.299, 0.587, 0.114));
		ALBEDO = tex_col * emission_strength * scan * flicker * (1.0 + sweep_glow * 0.5);
		ALPHA = clamp(lum * 1.45 * opacity * scan, 0.0, 1.0);
	} else {
		float grad = clamp(local_pos.y * 0.5 + 0.5, 0.0, 1.0);
		vec3 col = mix(holo_color, accent_color, fresnel * 0.45 + grad * 0.25);
		float alpha = clamp((0.26 + fresnel * 0.85 + sweep_glow * 0.45) * scan * opacity, 0.0, 1.0);
		ALBEDO = col * emission_strength * flicker * (1.0 + sweep_glow);
		ALPHA = alpha;
	}
}
