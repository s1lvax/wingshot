shader_type spatial;
render_mode cull_back, diffuse_lambert, specular_schlick_ggx, shadows_disabled;
// The river and the sea around the map: dark slow water that mirrors the sky and glitters under the sun.
uniform sampler2D water_normal : hint_normal, filter_linear_mipmap_anisotropic, repeat_enable;
uniform vec3 deep_color : source_color = vec3(0.07, 0.10, 0.08);
uniform vec2 flow = vec2(0.012, 0.003);
uniform float detail = 1.0; // 0 = one normal sample (low quality level)
varying vec3 wpos;
void vertex() { wpos = (MODEL_MATRIX * vec4(VERTEX, 1.0)).xyz; }
void fragment() {
	vec2 uv = wpos.xz;
	vec3 n1 = texture(water_normal, uv * 0.09 + TIME * flow).rgb;
	vec3 n2 = n1;
	vec3 n3 = n1;
	if (detail > 0.5) {
		n2 = textureLod(water_normal, uv * 0.031 - TIME * flow * 0.6 + 0.37, 0.0).rgb;
		n3 = textureLod(water_normal, uv * 0.007 + TIME * flow * 0.2, 0.0).rgb;
	}
	// ripples calm down with distance so the far river is a clean mirror, not noise
	float dist = length(wpos - CAMERA_POSITION_WORLD);
	float calm = 1.0 - smoothstep(30.0, 260.0, dist);
	NORMAL_MAP = normalize(mix(vec3(0.5, 0.5, 1.0), (n1 + n2 + n3) / 3.0, 0.35 + 0.65 * calm));
	NORMAL_MAP_DEPTH = 0.38;
	ALBEDO = deep_color;
	ROUGHNESS = 0.07;
	METALLIC = 0.0;
	SPECULAR = 0.9;
}
