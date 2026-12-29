shader_type spatial;
// Test-scene ground: a textured surface with the shared wet-ground treatment.
#include "res://shaders/atmo/wet.gdshaderinc"
uniform sampler2D albedo_tex : source_color, filter_linear_mipmap_anisotropic, repeat_enable;
uniform sampler2D normal_tex : hint_normal, filter_linear_mipmap_anisotropic, repeat_enable;
uniform sampler2D orm_tex : hint_default_white, filter_linear_mipmap_anisotropic, repeat_enable;
uniform float uv_scale = 0.4;
varying vec3 wpos;
varying vec3 wnrm;
void vertex() {
	wpos = (MODEL_MATRIX * vec4(VERTEX, 1.0)).xyz;
	wnrm = normalize((MODEL_MATRIX * vec4(NORMAL, 0.0)).xyz);
}
void fragment() {
	vec2 uv = wpos.xz * uv_scale;
	vec3 orm = texture(orm_tex, uv).rgb;
	vec3 albedo = texture(albedo_tex, uv).rgb;
	float rough = orm.g;
	float puddle;
	wet_surface(wpos, wnrm, albedo, rough, puddle);
	ALBEDO = albedo;
	ROUGHNESS = rough;
	AO = orm.r;
	NORMAL_MAP = texture(normal_tex, uv).rgb;
	NORMAL_MAP_DEPTH = 1.0 - puddle;
}
