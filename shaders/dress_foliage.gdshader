shader_type spatial;
// Leaves, grass and creeper for the dressing. Alpha-tested cards from one atlas; wind in the vertex shader;
// small things dither out with distance. UV2.x says how much a vertex moves in the wind.
render_mode cull_disabled, depth_draw_opaque, world_vertex_coords;

uniform sampler2D atlas : source_color, filter_linear_mipmap_anisotropic, repeat_disable;
uniform bool use_cells = false;      // instanced cards pick their atlas cell from INSTANCE_CUSTOM.x
uniform float fade_start = 34.0;
uniform float fade_end = 48.0;
uniform float wind_strength = 0.07;
uniform float up_normal = 0.55;
uniform float alpha_cut = 0.38;
uniform float under_dark = 0.0;       // crowns: how much darker a leaf is when seen from underneath
uniform vec3 back_light : source_color = vec3(0.20, 0.26, 0.08);

varying float v_fade;

void vertex() {
	float sway = UV2.x;
	float phase = VERTEX.x * 0.37 + VERTEX.z * 0.29;
	if (use_cells) {
		float c = floor(INSTANCE_CUSTOM.x + 0.5);
		UV = (clamp(UV, 0.01, 0.99) + vec2(mod(c, 4.0), floor(c / 4.0))) * 0.25;
		phase += INSTANCE_CUSTOM.y * 6.28;
		sway *= INSTANCE_CUSTOM.z;
	}
	float gust = 0.5 + 0.5 * sin(TIME * 0.55 + VERTEX.x * 0.045 + VERTEX.z * 0.06);
	float w = (sin(TIME * 1.9 + phase) * 0.6 + sin(TIME * 3.7 + phase * 1.7) * 0.25) * (0.35 + 0.65 * gust) + gust * 0.55;
	VERTEX.xz += normalize(vec2(1.0, 0.35)) * w * sway * wind_strength;
	VERTEX.y -= abs(w) * sway * wind_strength * 0.25;
	v_fade = 1.0 - smoothstep(fade_start, fade_end, distance(CAMERA_POSITION_WORLD, VERTEX));
	NORMAL = normalize(mix(NORMAL, vec3(0.0, 1.0, 0.0), up_normal));
}

void fragment() {
	vec4 t = texture(atlas, UV);
	float n = fract(52.9829189 * fract(dot(FRAGCOORD.xy, vec2(0.06711056, 0.00583715))));
	// far away the small gaps between leaves blur shut and a card turns into a green board: cut harder with distance
	float cut = alpha_cut + 0.2 * smoothstep(10.0, 45.0, length(VERTEX));
	if (t.a < cut || v_fade < n) {
		discard;
	}
	ALBEDO = t.rgb * COLOR.rgb;
	ALBEDO *= 1.0 - under_dark * smoothstep(0.1, -0.7, (INV_VIEW_MATRIX * vec4(VIEW, 0.0)).y);
	if (!FRONT_FACING) {
		NORMAL = -NORMAL;
	}
	ROUGHNESS = 0.82;
	SPECULAR = 0.12;
	BACKLIGHT = back_light;
}
