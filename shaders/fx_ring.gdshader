shader_type spatial;
// Pressure wave of an explosion: a thin bright ring on a flat quad that bends what is behind it.
render_mode unshaded, blend_mix, depth_draw_never, cull_disabled;
uniform sampler2D screen_tex : hint_screen_texture, filter_linear;
instance uniform float strength = 1.0;
void fragment() {
	float r = length(UV * 2.0 - 1.0);
	float band = smoothstep(0.70, 0.93, r) * (1.0 - smoothstep(0.95, 1.0, r));
	float front = smoothstep(0.88, 0.94, r) * (1.0 - smoothstep(0.95, 0.99, r));      // the crisp leading edge
	vec2 push = normalize(UV * 2.0 - 1.0 + vec2(0.0001)) * band * 0.022 * strength;
	vec3 behind = texture(screen_tex, SCREEN_UV + push).rgb;
	ALBEDO = behind + vec3(1.0, 0.95, 0.88) * (band * 0.16 + front * 0.45) * strength;
	ALPHA = band;
}
