shader_type spatial;
render_mode unshaded, shadows_disabled;
// Lamp glass and warning beacons. Custom x: flashes a second (0 = steady), y: its place in the round.
varying float lit;

void vertex() {
	lit = INSTANCE_CUSTOM.x > 0.0 ? 0.06 + 0.94 * step(0.62, fract(TIME * INSTANCE_CUSTOM.x + INSTANCE_CUSTOM.y)) : 1.0;
}

void fragment() {
	ALBEDO = COLOR.rgb * lit;
}
