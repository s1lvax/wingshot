shader_type spatial;
// Tracers and vapour trails: one quad per instance, stretched along the instance's Z axis and turned to the camera.
// INSTANCE_CUSTOM: x width in metres, y opacity, z kind (0 tracer, 1 vapour), w age in seconds.
render_mode unshaded, blend_add, depth_draw_never, cull_disabled, skip_vertex_transform;
uniform sampler2D noise_tex : repeat_enable, filter_linear_mipmap;
varying vec4 v_custom;
varying float v_len;

void vertex() {
	v_custom = INSTANCE_CUSTOM;
	vec3 axis = MODEL_MATRIX[2].xyz;
	v_len = length(axis);
	vec3 centre = MODEL_MATRIX[3].xyz;
	vec3 p = centre + axis * VERTEX.z;
	vec3 to_cam = normalize(INV_VIEW_MATRIX[3].xyz - p);
	vec3 side = normalize(cross(axis, to_cam));
	// never thinner than about a pixel and a half, or a tracer 60 m away is not there at all
	float w = max(INSTANCE_CUSTOM.x, INSTANCE_CUSTOM.z < 0.5 ? length(INV_VIEW_MATRIX[3].xyz - p) * 0.0032 : 0.0);
	p += side * VERTEX.x * w;
	VERTEX = (VIEW_MATRIX * vec4(p, 1.0)).xyz;
	NORMAL = (VIEW_MATRIX * vec4(to_cam, 0.0)).xyz;
}

void fragment() {
	float across = 1.0 - abs(UV.x * 2.0 - 1.0);
	float a;
	vec3 col = COLOR.rgb;
	if (v_custom.z < 0.5) {
		// tracer: hot core, soft edge, bright head (UV.y = 1) fading to the tail
		float along = smoothstep(0.0, 0.85, UV.y);
		a = pow(across, 1.6) * along * v_custom.y;
		col = mix(col, vec3(1.0), pow(across, 4.0) * along) * 6.0;
	} else {
		// vapour: a ragged ribbon that spreads and thins with age
		float n = texture(noise_tex, vec2(UV.x * 0.6 + v_custom.w * 0.05, UV.y * v_len * 0.12 - v_custom.w * 0.03)).r;
		a = smoothstep(0.0, 0.6, across) * (0.3 + 0.9 * n) * v_custom.y * 0.55;
		col *= 0.55;
	}
	ALBEDO = col * a;
	ALPHA = clamp(a, 0.0, 1.0);
}
