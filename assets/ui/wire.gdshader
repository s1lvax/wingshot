shader_type spatial;
render_mode unshaded, cull_disabled, shadows_disabled, depth_draw_never, depth_test_disabled;
// A weapon as its own drawing: the lines run in from the muzzle, then fade as the metal takes their place.

uniform vec4 ink : source_color = vec4(1.0, 0.72, 0.28, 1.0);
uniform float sweep = 1.0; // 0 to 1 along the barrel
uniform float fade = 1.0;
uniform float muzzle = -0.7;
uniform float butt = 0.4;
varying float z;

void vertex() {
	z = VERTEX.z;
}

void fragment() {
	float t = (z - muzzle) / (butt - muzzle);
	float front = exp(-pow((t - sweep) * 12.0, 2.0));
	ALBEDO = mix(ink.rgb, vec3(1.0), front * 0.6);
	ALPHA = clamp(step(t, sweep) * 0.42 + front, 0.0, 1.0) * fade;
}
