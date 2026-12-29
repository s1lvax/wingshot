shader_type spatial;
render_mode unshaded, blend_mix, depth_draw_never, cull_disabled, shadows_disabled, fog_disabled;
// Morning mist standing in the lane: a few sheets, one behind the other, COLOR.a = how thick. The last one is the sky.
uniform sampler2D masks : filter_linear_mipmap, repeat_enable;
uniform vec3 low_light : source_color = vec3(0.66, 0.70, 0.73);
uniform vec3 high_light : source_color = vec3(0.45, 0.52, 0.60);
uniform float power = 1.0;
varying vec3 wpos;
void vertex() { wpos = (MODEL_MATRIX * vec4(VERTEX, 1.0)).xyz; }
void fragment() {
	float drift = texture(masks, vec2(UV.x * 0.4 + TIME * 0.003, wpos.y * 0.03)).b;
	float up = clamp(wpos.y / 14.0, 0.0, 1.0);
	ALBEDO = mix(low_light, high_light, up) * power;
	ALPHA = COLOR.a > 0.99 ? 1.0 : COLOR.a * (0.6 + 0.8 * drift) * mix(1.15, 0.6, up);
}
