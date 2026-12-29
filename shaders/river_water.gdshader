shader_type spatial;
render_mode blend_mix, depth_draw_opaque, cull_back, diffuse_burley, specular_schlick_ggx;

uniform sampler2D water_normal : hint_normal, filter_linear_mipmap, repeat_enable;
uniform vec3 deep_color : source_color = vec3(0.05, 0.09, 0.09);
uniform vec3 shallow_color : source_color = vec3(0.11, 0.16, 0.14);
uniform vec3 sun_tint : source_color = vec3(0.95, 0.78, 0.56);

void fragment() {
	vec2 uv1 = UV * 26.0 + vec2(TIME * 0.022, TIME * 0.011);
	vec2 uv2 = UV * 42.0 + vec2(-TIME * 0.017, TIME * 0.025);
	vec3 n1 = texture(water_normal, uv1).rgb;
	vec3 n2 = texture(water_normal, uv2).rgb;
	vec3 n = normalize(mix(n1, n2, 0.5));

	float fresnel = pow(1.0 - clamp(dot(normalize(NORMAL), normalize(VIEW)), 0.0, 1.0), 3.6);
	vec3 col = mix(deep_color, shallow_color, clamp(fresnel * 1.4, 0.0, 1.0));
	col = mix(col, sun_tint * 0.45, fresnel * 0.55);

	ALBEDO = col;
	ROUGHNESS = mix(0.16, 0.05, fresnel);
	METALLIC = 0.08;
	SPECULAR = 0.72;
	NORMAL_MAP = n;
	NORMAL_MAP_DEPTH = 0.55;
	ALPHA = 0.92;
}
