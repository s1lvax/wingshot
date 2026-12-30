shader_type spatial;
// The thermal sight (M95 .50): the whole body glows. The depth test stays on, so whatever is solid hides it; it is drawn after the
// smoke (render_priority in Avatar.gd), so smoke does not.
render_mode unshaded, depth_draw_never, cull_back;

#include "res://shaders/operator_shape.gdshaderinc"

instance uniform float thermal_strength : instance_index(0) = 0.0;

void vertex() {
	VERTEX = shaped(VERTEX, NORMAL, vec4(BONE_INDICES), BONE_WEIGHTS).xyz;
	// on the body and not in it: 3 mm nearer at 10 metres, and no more, or it shines through a thin wall (Z_CLIP_SCALE would make it half a metre)
	vec4 at = MODELVIEW_MATRIX * vec4(VERTEX, 1.0);
	at.xyz *= 0.9997;
	POSITION = PROJECTION_MATRIX * at;
}

void fragment() {
	float rim = pow(1.0 - clamp(dot(NORMAL, VIEW), 0.0, 1.0), 1.4);
	vec3 core = vec3(1.0, 0.88, 0.16);
	vec3 hot = vec3(1.0, 0.54, 0.08);
	ALBEDO = mix(core, hot, rim * 0.55) * (1.15 + rim * 0.45);
	ALPHA = clamp(thermal_strength * (0.72 + rim * 0.28), 0.0, 0.96);
}
