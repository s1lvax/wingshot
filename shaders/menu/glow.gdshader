shader_type spatial;
render_mode unshaded, cull_disabled, shadows_disabled;
// Everything in a menu set that shines by itself: lamps, strips, status lights. COLOR.rgb is the light (linear),
// UV2.x how a status light blinks: 0 steady, otherwise its own rhythm. UV2.y how much brighter than its colour it is:
// a vertex colour ends at 1, and only what is brighter than that gets a halo.
uniform float energy = 1.0;
varying float on;
void vertex() {
	float beat = fract(TIME * (0.25 + UV2.x * 0.5) + UV2.x * 7.31);
	on = UV2.x < 0.001 ? 1.0 : mix(0.12, 1.0, step(0.45, beat));
}
void fragment() {
	ALBEDO = COLOR.rgb * (1.0 + UV2.y) * energy * on;
}
