shader_type spatial;
// Shared stencil sheet. Abrasion stays fixed in world space across runs of paint.
uniform sampler2D atlas : source_color, filter_linear_mipmap_anisotropic, repeat_disable;
uniform sampler2D wear : filter_linear_mipmap, repeat_enable;
varying vec2 world_uv;

void vertex() {
	UV = (INSTANCE_CUSTOM.xy + mix(vec2(0.012), vec2(0.988), UV)) * 0.25;
	vec3 p = (MODEL_MATRIX * vec4(VERTEX, 1.0)).xyz;
	world_uv = vec2(p.x + p.z, p.y + p.z * 0.71);
}

void fragment() {
	vec4 paint = texture(atlas, UV);
	float dirt = texture(wear, world_uv * 0.34).r;
	ALBEDO = paint.rgb * COLOR.rgb * pow(dirt, 3.0);
	ROUGHNESS = 0.82;
	ALPHA = paint.a * smoothstep(0.67, 0.91, dirt);
	ALPHA_SCISSOR_THRESHOLD = 0.4;
}
