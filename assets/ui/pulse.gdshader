shader_type canvas_item;
// The suit reads your heart: a pen runs over two beats and its trace fades behind it. Faster and red when hurt.

uniform float ui_scale = 1.0;
uniform float moving = 1.0;
instance uniform float level = 1.0;  // health, 0 to 1; 0 = a flat line
instance uniform vec4 ink = vec4(0.95, 0.94, 0.90, 1.0);

float bump(float p, float at, float wide) {
	return exp(-pow((p - at) / wide, 2.0));
}

float beat(float p) {
	return 0.10 * bump(p, 0.20, 0.045) - 0.14 * bump(p, 0.285, 0.014) + 0.95 * bump(p, 0.32, 0.016) - 0.30 * bump(p, 0.355, 0.016) + 0.17 * bump(p, 0.52, 0.055);
}

float trace(float x) {
	return 0.66 - beat(fract(x * 2.0)) * 0.60 * step(0.001, level);
}

void fragment() {
	vec2 s = 1.0 / max(fwidth(UV), vec2(1e-6));
	float rate = mix(1.15, 0.50, level);
	float pen = fract(TIME * rate);
	float age = fract(pen - UV.x);
	float dx = 1.0 / s.x;
	float y = trace(UV.x);
	float slope = (trace(UV.x + dx) - y) * s.y;
	float d = abs(UV.y - y) * s.y / sqrt(1.0 + slope * slope);
	float w = 0.75 * ui_scale;
	float line = clamp(w + 0.5 - d, 0.0, 1.0);
	float glow = exp(-d / (3.0 * ui_scale)) * 0.30;
	float lit = pow(1.0 - age, 1.6);
	float head = exp(-pow(age * s.x / (5.0 * ui_scale), 2.0));
	float a = (line * (0.14 + 0.86 * lit) + glow * lit) + head * exp(-d / (2.5 * ui_scale)) * 0.8;
	COLOR = vec4(ink.rgb + head * 0.25, clamp(a, 0.0, 1.0) * ink.a * COLOR.a);
}
