shader_type spatial;
// What an open Prestige Vault has in it, and any other case with something Mythic: no bottom, but a sky with a hole in the
// middle that everything falls into (mythic_paint.gdshaderinc), and the light of the case along its walls.
render_mode unshaded, shadows_disabled, fog_disabled;
#include "res://shaders/mythic_paint.gdshaderinc"
uniform vec4 tint : source_color = vec4(1.0);
uniform float power = 1.0;
uniform float motion_scale = 1.0;
uniform vec2 room = vec2(0.225, 0.1275); // half its width and depth, in metres
const float UNITS = 8.5; // of the pattern to a metre
varying vec3 at;
varying vec3 to_eye;
varying vec3 core; // the hole, right behind the middle of it from wherever it is seen

void vertex() {
	at = VERTEX;
	vec3 eye = (inverse(MODEL_MATRIX) * vec4(CAMERA_POSITION_WORLD, 1.0)).xyz;
	to_eye = eye - VERTEX;
	core = -normalize(eye) * 0.42;
}

void fragment() {
	vec3 p = at * UNITS;
	float px = max(length(dFdx(p)), length(dFdy(p)));
	float hollow;
	vec3 sky = dark_matter(p, -normalize(to_eye), px, TIME * motion_scale + 40.0, core, 0.27, 1.0, hollow);
	vec2 wall = abs(at.xz) / room;
	float near = pow(max(wall.x, wall.y), 5.0);
	ALBEDO = (sky * 1.25 + tint.rgb * (0.05 + 1.1 * near) * (1.0 - hollow)) * power;
}
