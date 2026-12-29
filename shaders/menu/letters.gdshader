shader_type spatial;
render_mode blend_mix, depth_draw_never;
// Stencil letters painted on an old wall: the paint has flaked off in patches and thinned at the edges.
uniform sampler2D word : filter_linear, repeat_disable;      // the letters, in its alpha
uniform sampler2D masks : filter_linear_mipmap, repeat_enable;
uniform vec3 paint : source_color = vec3(0.80, 0.77, 0.69);
uniform float worn = 0.26;
varying vec3 wpos;
void vertex() { wpos = (MODEL_MATRIX * vec4(VERTEX, 1.0)).xyz; }
void fragment() {
	vec2 q = vec2(wpos.x + wpos.z, wpos.y);
	vec4 big = texture(masks, q / 5.3 + 0.21);
	vec4 mid = texture(masks, q / 1.9 + 0.43);
	vec4 fine = texture(masks, q / 0.47);
	float left = mid.r * 0.45 + big.b * 0.3 + fine.g * 0.25;
	float thin = smoothstep(worn, worn + 0.14, left);
	ALBEDO = paint * mix(0.42, 1.0, thin) * (0.82 + 0.3 * fine.b);
	ALPHA = texture(word, UV).a * smoothstep(worn - 0.012, worn + 0.012, left) * 0.92;
	ROUGHNESS = 0.86;
	SPECULAR = 0.25;
}
