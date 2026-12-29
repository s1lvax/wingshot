shader_type spatial;
render_mode unshaded, blend_add, cull_disabled, depth_draw_never, shadows_disabled, fog_disabled;
// A bar of sunlight in dusty air, under a broken roof. UV.x runs across the bar, UV.y down it from the roof;
// UV2.x is metres across, so the streaks in the dust do not stretch with the bar.
uniform vec3 tint : source_color = vec3(1.0, 0.85, 0.6);
uniform float strength = 0.2;
uniform sampler2D noise_tex : filter_linear_mipmap, repeat_enable;
varying vec3 wpos;
void vertex() { wpos = (MODEL_MATRIX * vec4(VERTEX, 1.0)).xyz; }
void fragment() {
	float across = smoothstep(0.0, 0.3, UV.x) * smoothstep(1.0, 0.7, UV.x);
	float along = smoothstep(0.0, 0.06, UV.y) * (1.0 - smoothstep(0.5, 1.0, UV.y));
	float streak = texture(noise_tex, vec2(UV2.x * 0.31, UV.y * 0.12 + TIME * 0.003)).r;
	// thin out close to the eye: walking through a bar must never white out the view or hide anyone
	float near = smoothstep(1.0, 5.0, length(wpos - CAMERA_POSITION_WORLD));
	ALBEDO = tint;
	ALPHA = strength * across * along * (0.35 + 1.1 * streak) * near;
}
