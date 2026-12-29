shader_type spatial;
// Standing water in the streets and wet stone at the river's edge: darkens what is under it and mirrors the sky.
render_mode blend_mix, depth_draw_never, cull_back, specular_schlick_ggx;

uniform sampler2D mask_noise : filter_linear_mipmap, repeat_enable;
uniform float fade_start = 40.0;
uniform float fade_end = 60.0;

varying vec3 v_world;

void vertex() {
	v_world = (MODEL_MATRIX * vec4(VERTEX, 1.0)).xyz;
}

void fragment() {
	// UV runs 0..1 over the patch; COLOR.a is how wet (1 = open water, lower = damp stone)
	vec2 c = UV * 2.0 - 1.0;
	float n = texture(mask_noise, v_world.xz * 0.21).r;
	float shape = 1.0 - length(c) - (n - 0.5) * 0.9;
	float a = smoothstep(0.0, 0.22, shape);
	float deep = smoothstep(0.2, 0.5, shape) * COLOR.a;
	float fade = 1.0 - smoothstep(fade_start, fade_end, distance(CAMERA_POSITION_WORLD, v_world));
	ALBEDO = mix(vec3(0.05, 0.05, 0.045), vec3(0.03, 0.035, 0.03), deep);
	ROUGHNESS = mix(0.35, 0.03, deep);
	SPECULAR = 0.7;
	METALLIC = 0.0;
	ALPHA = a * mix(0.42, 0.78, deep) * fade;
}
