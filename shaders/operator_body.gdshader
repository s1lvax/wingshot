shader_type spatial;
// Operator body. The team colour is painted onto shoulders, upper arms and chest by bone, so it is part of the suit: light,
// fog and smoke fall on it as on the rest, and nothing is drawn on top. What keeps a body apart from a wet grey street:
// - cloth gives back little of the sky (a suit that shines has the colour of the haze behind it); metal keeps its shine
// - with distance the paint spreads over head and hips and evens out
// - the outline turns into a deep tone of the team colour, most of all from the belt up. It is colour, not light: an edge that
//   shines by itself is seen in the dark, where the eye opens and it draws white lines along every fold
render_mode cull_back, diffuse_burley, specular_schlick_ggx;

#include "res://shaders/operator_shape.gdshaderinc"

uniform sampler2D albedo_tex : source_color, filter_linear_mipmap_anisotropic;
uniform sampler2D normal_tex : hint_normal, filter_linear_mipmap_anisotropic;
uniform sampler2D rm_tex : filter_linear_mipmap_anisotropic;
uniform float arm_bones[8];        // bone indices painted fully (shoulders, upper arms), -1 unused
uniform float chest_bones[4];      // bone indices painted partly
uniform float far_bones[4];        // belly, hips, neck, head: painted only at range, where the chest alone is a few pixels
uniform float chest_paint = 0.42;
uniform vec2 far_at = vec2(8.0, 36.0); // metres (in the hip view) at which the paint starts to spread and has spread
uniform float fill = 0.12;         // least brightness of the painted parts, so they read indoors
uniform float spec = 0.18;         // what cloth gives back of the light; 0.5 is a hard surface
uniform vec4 rough = vec4(0.0, 1.0, 0.0, 1.0); // the texture's roughness from x to y is made into z to w
uniform float tone = 1.0;          // brightness of the kit under the paint
uniform float rim = 0.55;          // how far the outline goes over to the deep tone
// (number 0 is left to what is drawn over a body, operator_thermal and char_reveal: two of one number write over each other)
instance uniform vec3 team_color : source_color, instance_index(2) = vec3(0.22, 0.71, 0.79);
instance uniform float paint : instance_index(3) = 1.0;

varying float v_paint;
varying float v_far;
varying float v_pack;              // the pack keeps its own cloth, with only the top flap painted, so no skin carries a big flat slab of team colour
varying float v_up;                // 1 from the belt up, 0 below

void vertex() {
	// far away the patch would be three pixels: it spreads over the whole chest and gets cleaner with distance, smoothly, so
	// nothing changes at a step. A scope brings it back a little (the lens is negative here: the picture is upside down)
	v_far = smoothstep(far_at.x, far_at.y, length((MODELVIEW_MATRIX * vec4(VERTEX, 1.0)).xyz) / pow(max(abs(PROJECTION_MATRIX[1][1]), 0.2), 0.25));
	float p = 0.0;
	v_up = 0.0;
	for (int k = 0; k < 4; k++) {
		float bi = float(BONE_INDICES[k]);
		float w = BONE_WEIGHTS[k];
		for (int j = 0; j < 8; j++) {
			if (abs(arm_bones[j] - bi) < 0.5) { p += w; v_up += w; }
		}
		for (int j = 0; j < 4; j++) {
			if (abs(chest_bones[j] - bi) < 0.5) { p += w * mix(chest_paint, 1.0, v_far); v_up += w; }
			if (abs(far_bones[j] - bi) < 0.5) { p += w * v_far; v_up += j == 1 ? 0.0 : w; }
		}
	}
	vec4 at = shaped(VERTEX, NORMAL, vec4(BONE_INDICES), BONE_WEIGHTS);
	VERTEX = at.xyz;
	v_pack = at.w * (1.0 - v_far);
	v_paint = clamp(p, 0.0, 1.0) * paint;
}

void fragment() {
	vec3 base = texture(albedo_tex, UV).rgb;
	vec3 rm = texture(rm_tex, UV).rgb;
	float luma = dot(base, vec3(0.299, 0.587, 0.114));
	// the pack is worn canvas, whatever colour the skin's texture gave it; only its top flap keeps colour
	base = mix(base, luma * vec3(0.62, 0.58, 0.50), v_pack * 0.85) * tone;
	// paint keeps the wear of the texture underneath: dark scratches stay dark, up close and, less so, at range
	vec3 painted = team_color * mix(0.30 + 1.25 * luma, 1.2 * mix(1.0, clamp(0.55 + 2.2 * luma, 0.5, 1.5), 0.6), v_far);
	float k = smoothstep(0.2, 0.7, v_paint) * mix(0.7, 0.92, v_far) * (1.0 - v_pack);
	float edge = pow(1.0 - clamp(dot(NORMAL, VIEW), 0.0, 1.0), mix(3.0, 1.5, v_far));
	ALBEDO = mix(mix(base, painted, k), team_color * 0.36, edge * rim * mix(0.3, 1.0, clamp(v_up, 0.0, 1.0)));
	float metal = smoothstep(0.3, 0.7, rm.b);
	float r = mix(mix(rough.z, rough.w, clamp((rm.g - rough.x) / (rough.y - rough.x), 0.0, 1.0)), rm.g, metal);
	ROUGHNESS = mix(r, max(r, 0.62), k);
	SPECULAR = mix(spec, 0.5, metal);
	METALLIC = rm.b * (1.0 - k * 0.7);
	NORMAL_MAP = texture(normal_tex, UV).rgb;
	EMISSION = painted * fill * k;
}
