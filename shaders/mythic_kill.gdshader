shader_type spatial;
// A Mythic kill effect where somebody falls: a square of light turned to the lens. It hides nothing but, for a moment, what
// is behind the small hole of Void Dissolve.
render_mode unshaded, blend_premul_alpha, cull_disabled, depth_draw_never, shadows_disabled, fog_disabled, skip_vertex_transform;
#include "res://shaders/mythic.gdshaderinc"
uniform float power = 1.9;
uniform sampler2D depth_tex : hint_depth_texture, filter_nearest, repeat_disable;
instance uniform int style = 1;
instance uniform vec3 ink : source_color = vec3(0.55, 0.24, 1.0);
instance uniform vec3 hot : source_color = vec3(1.0, 0.31, 0.78);
instance uniform vec3 at = vec3(0.4, 0.0, 1.0); // how far through it is, 0 to 1; seconds, for what flickers; how much of it there is

void vertex() {
	vec3 centre = (MODELVIEW_MATRIX * vec4(0.0, 0.0, 0.0, 1.0)).xyz;
	float far = max(length(centre), 0.1);
	centre *= 1.0 - 0.60 * smoothstep(2.0, 5.0, far) / far; // on this side of the body and its arms; up close it stands round them
	VERTEX = centre + vec3(VERTEX.xy, 0.0) * length(MODELVIEW_MATRIX[0].xyz);
	NORMAL = vec3(0.0, 0.0, 1.0);
}

void fragment() {
	vec4 behind = INV_PROJECTION_MATRIX * vec4(SCREEN_UV * 2.0 - 1.0, texture(depth_tex, SCREEN_UV).r, 1.0);
	float into = VERTEX.z - behind.z / behind.w; // metres to what is behind it: it dies out into a floor or a wall
	vec2 p = vec2(UV.x * 2.0 - 1.0, 1.0 - UV.y * 2.0);
	float there = smoothstep(0.0, 0.22, into) * (1.0 - smoothstep(0.86, 1.0, length(p))) * at.z;
	ALBEDO = mythic_kill(style, p, at.x, at.y, ink, hot) * there * power;
	ALPHA = style == 1 ? smoothstep(0.01, -0.02, length(p) - mythic_hole(at.x)) * there * (1.0 - smoothstep(0.62, 1.0, at.x)) : 0.0;
}
