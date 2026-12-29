shader_type spatial;
render_mode unshaded, cull_disabled, shadows_disabled, depth_draw_never;
// The measuring floor under a weapon: a fine grid, two rings with ticks, gone into the dark at the rim.

uniform vec4 ink : source_color = vec4(1.0, 0.95, 0.86, 1.0);
uniform vec4 hot : source_color = vec4(1.0, 0.68, 0.18, 1.0);
uniform float radius = 1.0;
uniform float turned = 0.0; // how far the subject has been turned, radians

float line(float v, float w) {
	float f = max(fwidth(v), 1e-5);
	return 1.0 - smoothstep(w * f, (w + 1.0) * f, abs(v));
}

void fragment() {
	vec2 p = (UV - 0.5) * 2.0 * radius;
	float r = length(p);
	float ang = atan(p.y, p.x) + turned;
	vec2 g = (fract(p / 0.1 - 0.5) - 0.5) * 0.1;
	float grid = max(line(g.x, 0.5), line(g.y, 0.5)) * 0.10;
	float ring = line(r - radius * 0.62, 0.8) * 0.55 + line(r - radius * 0.66, 0.4) * 0.25;
	float deg = ang / 6.2831853 * 72.0;
	float tick = step(0.47, abs(fract(deg) - 0.5)) * step(radius * 0.66, r) * step(r, radius * 0.69) * 0.5;
	float ten = step(0.485, abs(fract(deg / 6.0) - 0.5)) * step(radius * 0.66, r) * step(r, radius * 0.72);
	float fade = 1.0 - smoothstep(radius * 0.45, radius, r);
	ALBEDO = mix(ink.rgb, hot.rgb, clamp(ten, 0.0, 1.0));
	ALPHA = clamp(grid + ring * 0.6 + tick + ten * 0.8, 0.0, 1.0) * fade * 0.8;
}
