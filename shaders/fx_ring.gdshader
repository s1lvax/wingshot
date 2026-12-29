shader_type spatial;
// Pressure wave of an explosion: a thin bright ring on a flat quad that bends what is behind it.
render_mode unshaded, blend_mix, depth_draw_never, cull_disabled;
uniform sampler2D screen_tex : hint_screen_texture, filter_linear;
instance uniform float strength = 1.0;
void fragment() {
	float r = length(UV * 2.0 - 1.0);
	float band = smoothstep(0.72, 0.9, r) * (1.0 - smoothstep(0.92, 1.0, r));
	vec2 push = normalize(UV * 2.0 - 1.0 + vec2(0.0001)) * band * 0.018 * strength;
	vec3 behind = texture(screen_tex, SCREEN_UV + push).rgb;
	ALBEDO = behind + vec3(1.0, 0.92, 0.8) * band * 0.22 * strength;
	ALPHA = band;
}
