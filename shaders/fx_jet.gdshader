shader_type spatial;
// Exo thruster jet: a cone of hot gas. Mesh is a cone along -Y, UV.y runs 0 at the nozzle to 1 at the tip.
render_mode unshaded, blend_add, depth_draw_never, cull_disabled;
uniform sampler2D noise_tex : repeat_enable, filter_linear_mipmap;
instance uniform float power = 1.0;
void fragment() {
	float n = texture(noise_tex, vec2(UV.x * 2.0, UV.y * 1.5 - TIME * 6.0)).r;
	float body = (1.0 - UV.y);
	float a = body * body * body * (0.35 + 0.8 * n) * power;
	float side = pow(clamp(dot(NORMAL, VIEW) * (FRONT_FACING ? 1.0 : -1.0), 0.0, 1.0), 0.7);
	vec3 hot = mix(vec3(1.0, 0.45, 0.12), vec3(0.75, 0.9, 1.0), smoothstep(0.35, 1.0, body));
	ALBEDO = hot * a * (0.35 + side) * 1.5;
	ALPHA = clamp(a, 0.0, 1.0);
}
