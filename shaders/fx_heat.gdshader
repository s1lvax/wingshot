shader_type spatial;
// Heat over a fire: the view behind it wobbles. One upright quad that turns to the camera.
render_mode unshaded, cull_disabled, depth_draw_never, shadows_disabled, fog_disabled; // what it shows has its fog already
uniform sampler2D screen_tex : hint_screen_texture, filter_linear, repeat_disable;
uniform sampler2D noise_tex : repeat_enable, filter_linear;
instance uniform float strength = 1.0;

void vertex() {
	vec3 centre = MODEL_MATRIX[3].xyz;
	vec3 to_cam = CAMERA_POSITION_WORLD - centre;
	to_cam.y = 0.0;
	vec3 fwd = normalize(to_cam);
	vec3 right = normalize(cross(vec3(0.0, 1.0, 0.0), fwd));
	vec3 world = centre + right * VERTEX.x * length(MODEL_MATRIX[0].xyz) + vec3(0.0, 1.0, 0.0) * VERTEX.y * length(MODEL_MATRIX[1].xyz);
	POSITION = PROJECTION_MATRIX * VIEW_MATRIX * vec4(world, 1.0);
}

void fragment() {
	vec2 n = texture(noise_tex, UV * vec2(2.0, 1.5) + vec2(0.0, TIME * 0.9)).rg - 0.5;
	float edge = smoothstep(0.0, 0.3, UV.x) * smoothstep(1.0, 0.7, UV.x) * smoothstep(0.0, 0.35, UV.y) * smoothstep(1.0, 0.75, UV.y);
	ALBEDO = texture(screen_tex, SCREEN_UV + n * 0.012 * edge * strength).rgb;
}
