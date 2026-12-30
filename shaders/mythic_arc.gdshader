shader_type spatial;
// What leaps from a Mythic wake: arches that rise from the way of the round, drift back in the air and sink into it again.
// Each is a strip along half a ring, turned to the lens. UV: across it, along it. COLOR: which way it stands, when, how large.
render_mode unshaded, blend_add, cull_disabled, depth_draw_never, shadows_disabled, fog_disabled, skip_vertex_transform;
#include "res://shaders/mythic.gdshaderinc"
uniform vec3 ink : source_color = vec3(1.0, 0.6, 0.12);
uniform vec3 hot : source_color = vec3(1.0, 0.91, 0.64);
uniform float power = 2.6;
uniform float jag = 0.0; // 0 = drawn like those on the sun, 1 = lightning
uniform float run = 0.0;
uniform float now = 0.0;
varying float lit;

vec3 place(vec4 which, float phi) {
	float age = fract(which.g + run * 0.018);
	float high = which.b * (0.018 + 0.085 * age) * sin(age * PI);
	float turn = which.r * TAU + which.g * 9.0 + jag * floor(now * 13.0 + which.g * 7.0) * 2.4;
	vec3 up = vec3(cos(turn), sin(turn), 0.0);
	vec3 foot = vec3(-up.y * 0.8, up.x * 0.8, 0.6); // it stands aslant over the way, or from ahead it were a hairpin
	float rough = (m_noise(vec2(phi * 5.0 + which.g * 40.0, floor(now * 13.0) * jag)) - 0.5) * jag * 0.9;
	return up * high * sin(phi) * (1.0 + rough) + vec3(0.0, 0.0, age * 1.9 + 0.02) - foot * cos(phi) * high * (0.8 + rough * 0.4);
}

void vertex() {
	float phi = UV.y * PI;
	float age = fract(COLOR.g + run * 0.018);
	vec3 here = (MODELVIEW_MATRIX * vec4(place(COLOR, phi), 1.0)).xyz;
	vec3 on = (MODELVIEW_MATRIX * vec4(place(COLOR, phi + 0.05), 1.0)).xyz;
	vec3 side = normalize(cross(on - here + vec3(1e-6), here));
	VERTEX = here + side * (UV.x - 0.5) * length(MODELVIEW_MATRIX[0].xyz) * (0.004 + 0.012 * age) * (0.6 + 0.6 * sin(phi));
	NORMAL = vec3(0.0, 0.0, 1.0);
	lit = sin(age * PI) * (jag > 0.5 ? step(0.35, m_hash(COLOR.g * 50.0 + floor(now * 13.0))) : 1.0);
}

void fragment() {
	float d = abs(UV.x * 2.0 - 1.0);
	float grain = 0.55 + 0.9 * m_noise(vec2(UV.y * 14.0 - now * 5.0, lit));
	ALBEDO = (ink * exp(-d * d * 5.0) * (1.0 - d) * 0.7 + mix(hot, vec3(1.0), 0.25) * exp(-d * d * 90.0) * 2.0) * grain * lit * power;
	ALPHA = 1.0;
}
