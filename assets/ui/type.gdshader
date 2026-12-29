shader_type canvas_item;
// Very large type on a display: fine scan lines, and for a moment after a change (`glitch` 1 to 0) rows drop out.

uniform float ui_scale = 1.0;
uniform float moving = 1.0;
instance uniform float glitch = 0.0;

float hash(vec2 p) {
	return fract(sin(dot(p, vec2(12.9898, 78.233))) * 43758.5453);
}

void fragment() {
	float y = FRAGCOORD.y / ui_scale;
	float line = step(0.62, fract(y / 4.0)) * 0.10;
	float band = floor(y / 7.0);
	float gone = step(1.0 - glitch * 0.65 * moving, hash(vec2(band, floor(TIME * 40.0))));
	COLOR.a *= (1.0 - line) * (1.0 - gone * 0.85);
}
