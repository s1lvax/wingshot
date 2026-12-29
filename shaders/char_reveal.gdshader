shader_type spatial;
// Seen-through-walls outline for the Eyrie streak: only the rim, in the team colour, drawn over everything.
render_mode unshaded, depth_test_disabled, depth_draw_never, blend_add, cull_back;
instance uniform vec3 reveal_color : source_color = vec3(1.0, 0.36, 0.27);
void fragment() {
	float edge = pow(1.0 - clamp(dot(NORMAL, VIEW), 0.0, 1.0), 1.6);
	ALBEDO = reveal_color * (0.25 + edge * 1.3);
	ALPHA = 0.55 * edge + 0.12;
}
