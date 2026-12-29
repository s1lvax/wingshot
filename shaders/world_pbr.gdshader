shader_type spatial;
render_mode blend_mix, depth_draw_opaque, cull_back, diffuse_burley, specular_schlick_ggx;

uniform sampler2D albedo_tex : source_color, filter_linear_mipmap_anisotropic, repeat_enable;
uniform sampler2D normal_tex : hint_normal, filter_linear_mipmap_anisotropic, repeat_enable;
uniform sampler2D orm_tex : hint_default_white, filter_linear_mipmap_anisotropic, repeat_enable;
uniform sampler2D moss_tex : source_color, filter_linear_mipmap_anisotropic, repeat_enable;

uniform vec4 albedo_tint : source_color = vec4(1.0, 1.0, 1.0, 1.0);
uniform float uv_scale = 0.35;
uniform float normal_strength = 1.0;
uniform float roughness_mult = 1.0;
uniform float metallic_override = -1.0;
uniform float moss_amount = 0.32;
uniform float grime_amount = 0.38;
uniform float wetness_height = 0.35;
uniform float glaze_coat = 0.0;

varying vec3 v_world_pos;
varying vec3 v_world_normal;

float hash31(vec3 p) {
	p = fract(p * 0.1031);
	p += dot(p, p.yzx + 33.33);
	return fract((p.x + p.y) * p.z);
}

float noise3d(vec3 p) {
	vec3 i = floor(p);
	vec3 f = fract(p);
	f = f * f * (3.0 - 2.0 * f);
	float n000 = hash31(i + vec3(0,0,0));
	float n100 = hash31(i + vec3(1,0,0));
	float n010 = hash31(i + vec3(0,1,0));
	float n110 = hash31(i + vec3(1,1,0));
	float n001 = hash31(i + vec3(0,0,1));
	float n101 = hash31(i + vec3(1,0,1));
	float n011 = hash31(i + vec3(0,1,1));
	float n111 = hash31(i + vec3(1,1,1));
	return mix(
		mix(mix(n000, n100, f.x), mix(n010, n110, f.x), f.y),
		mix(mix(n001, n101, f.x), mix(n011, n111, f.x), f.y),
		f.z
	);
}

vec4 triplanar_sample(sampler2D tex, vec3 p, vec3 blend) {
	vec4 cx = texture(tex, p.zy);
	vec4 cy = texture(tex, p.xz);
	vec4 cz = texture(tex, p.xy);
	return cx * blend.x + cy * blend.y + cz * blend.z;
}

void vertex() {
	v_world_pos = (MODEL_MATRIX * vec4(VERTEX, 1.0)).xyz;
	v_world_normal = normalize((MODEL_MATRIX * vec4(NORMAL, 0.0)).xyz);
}

void fragment() {
	vec3 blend = pow(abs(v_world_normal), vec3(6.0));
	blend /= max(dot(blend, vec3(1.0)), 0.0001);
	vec3 p = v_world_pos * uv_scale;

	vec3 base_col = triplanar_sample(albedo_tex, p, blend).rgb * albedo_tint.rgb;
	vec3 orm = triplanar_sample(orm_tex, p, blend).rgb;
	vec3 norm_raw = triplanar_sample(normal_tex, p, blend).rgb;

	// Macro 20-years-evacuated weathering: variation + damp streaks + moss
	float macro = noise3d(v_world_pos * 0.16) * 0.65 + noise3d(v_world_pos * 0.55) * 0.35;
	float streak = noise3d(vec3(v_world_pos.x * 0.8, v_world_pos.y * 0.14, v_world_pos.z * 0.8));

	// Darken crevices & damp lower edges of walls
	float ground_damp = 1.0 - smoothstep(-0.3, 1.4, fract(v_world_pos.y / 3.2) * 3.2);
	float grime = clamp((1.0 - macro) * 0.55 + (1.0 - streak) * 0.35 * ground_damp, 0.0, 1.0) * grime_amount;
	base_col *= mix(1.0, 0.62, grime);

	// Moss & overgrowth clinging to upward faces and damp river edges
	float up_factor = smoothstep(0.45, 0.88, v_world_normal.y);
	float river_damp = 1.0 - smoothstep(-0.2, 2.2, v_world_pos.y);
	float moss_noise = smoothstep(0.46, 0.74, macro + up_factor * 0.25 + river_damp * 0.18);
	float moss_mask = clamp(moss_noise * moss_amount * (0.35 + up_factor * 0.85 + river_damp * 0.5), 0.0, 0.85);
	vec3 moss_col = triplanar_sample(moss_tex, v_world_pos * 0.28, blend).rgb * vec3(0.75, 0.84, 0.58);
	base_col = mix(base_col, moss_col, moss_mask);

	// Flooded quay waterline wetness
	float wet = 1.0 - smoothstep(-0.45, wetness_height, v_world_pos.y);
	base_col *= mix(1.0, 0.52, wet);

	ALBEDO = base_col;
	AO = clamp(orm.r * mix(1.0, 0.72, grime), 0.15, 1.0);
	float rough = clamp(orm.g * roughness_mult + moss_mask * 0.25, 0.06, 0.98);
	rough = mix(rough, 0.14, wet);
	if (glaze_coat > 0.01) {
		rough = mix(rough, 0.18, glaze_coat);
		CLEARCOAT = glaze_coat * 0.75;
		CLEARCOAT_ROUGHNESS = 0.14;
	}
	ROUGHNESS = rough;
	METALLIC = (metallic_override >= 0.0) ? metallic_override : orm.b * (1.0 - moss_mask);

	// Subtle world-space bump perturbation from normal map
	NORMAL_MAP = norm_raw;
	NORMAL_MAP_DEPTH = normal_strength;
}
