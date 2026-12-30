shader_type canvas_item;
// The inside of a smoke cloud, over the whole screen: slow banks of lighter and darker smoke. It hides as much everywhere as its colour says.
uniform sampler2D noise_tex : repeat_enable, filter_linear_mipmap;
void fragment() {
	vec2 at = UV * vec2(1.0, 0.62);
	float far = texture(noise_tex, at * 0.8 + TIME * vec2(0.010, 0.006)).r;
	float near = texture(noise_tex, at * 0.45 - TIME * vec2(0.017, -0.004) + 0.4).r;
	float bank = smoothstep(0.2, 0.8, far * 0.5 + near * 0.5);
	COLOR.rgb *= mix(0.84, 1.14, bank) * mix(1.08, 0.90, UV.y);
}
