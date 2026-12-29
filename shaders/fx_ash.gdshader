shader_type spatial;
// The edge of the safe area: a thin curtain of ash drifting down and along the wind. Grey, soft and see-through,
// thickest near the ground. It gives no light.
render_mode unshaded, blend_mix, depth_draw_never, cull_disabled, shadows_disabled;
uniform sampler2D noise_tex : repeat_enable, filter_linear_mipmap;
uniform float now = 0.0;
uniform float tone = 1.0;
varying vec3 v_world;
varying vec3 v_n;
varying float v_h;

void vertex() {
	v_h = VERTEX.y + 0.5;
	v_world = (MODEL_MATRIX * vec4(VERTEX, 1.0)).xyz;
	v_n = normalize(vec3(VERTEX.x, 0.0, VERTEX.z));
}

float curtain(float u, float y) {
	float body = texture(noise_tex, vec2(u * 0.045 + now * 0.012, y * 0.03 + now * 0.02)).r;
	float wisps = texture(noise_tex, vec2(u * 0.16 - now * 0.02, y * 0.07 + now * 0.06)).r;
	float flakes = texture(noise_tex, vec2(u * 2.6 + now * 0.07, y * 1.5 + now * 0.9)).r;
	return 0.3 + smoothstep(0.3, 0.75, body * 0.6 + wisps * 0.4) * 0.6 + smoothstep(0.6, 0.78, flakes) * 0.3;
}

void fragment() {
	// two flat projections blended by which way the wall faces, so there is no seam round the circle
	float wx = abs(v_n.z);
	float wz = abs(v_n.x);
	float d = (curtain(v_world.x, v_world.y) * wx + curtain(v_world.z + 31.0, v_world.y) * wz) / (wx + wz);
	float fade = (1.0 - smoothstep(0.45, 1.0, v_h)) * smoothstep(0.0, 0.02, v_h);
	float foot = 1.0 + 0.6 * (1.0 - smoothstep(0.0, 0.2, v_h));
	float near = smoothstep(0.5, 4.0, length(VERTEX));
	ALBEDO = mix(vec3(0.09, 0.085, 0.08), vec3(0.3, 0.285, 0.27), d) * tone;
	// from far off the thin wall still has to be found: it darkens with distance
	float far = smoothstep(5.0, 45.0, length(VERTEX));
	ALPHA = clamp(d * fade * foot * near * mix(0.6, 2.0, far), 0.0, 0.93);
}
