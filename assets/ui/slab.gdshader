shader_type canvas_item;
// The one thing under your hand: an amber slab that ends in three claw cuts. `flash` 1 = it has just landed.

uniform float ui_scale = 1.0;
instance uniform float flash = 0.0;
instance uniform float claws = 1.0; // 0 = a plain slanted end (small slabs)
instance uniform vec4 tint = vec4(1.0, 0.68, 0.18, 1.0);

const float GROW = 26.0;

void fragment() {
	float u = ui_scale;
	vec2 full = 1.0 / max(fwidth(UV), vec2(1e-6));
	vec2 s = full - 2.0 * GROW * u;
	vec2 p = UV * full - GROW * u;
	float up = 1.0 - p.y / s.y;               // 1 at the top, 0 at the bottom
	float x = p.x - (up - 1.0) * s.y * 0.36;  // straight up in x follows the slant of the end
	float end = s.x;
	float d = max(max(-p.x, x - end), max(-p.y, p.y - s.y));
	float a = clamp(0.5 - d, 0.0, 1.0);
	// each claw: wide where it enters at the top, a point at the bottom
	float t = clamp(up, 0.0, 1.0);
	for (int i = 0; i < 3; i++) {
		float fi = float(i);
		float k = s.y / 62.0; // drawn for a slab 62 high
		float mid = end - (13.0 + fi * 14.0) * k;
		float wide = (6.5 - fi * 1.6) * k * mix(0.30, 1.0, t);
		float reach = smoothstep(-0.5, 0.5, (s.y - p.y) - fi * 0.17 * s.y); // the outer claw cuts right through, the others stop short
		a *= 1.0 - clamp(wide * 0.5 - abs(x - mid) + 0.5, 0.0, 1.0) * claws * reach;
	}
	vec3 col = tint.rgb * mix(0.90, 1.06, t);
	col += (1.0 - smoothstep(0.0, 1.5 * u, p.y)) * 0.22;
	float sweep = exp(-pow((p.x / s.x - (1.2 - flash * 1.4)) * 5.0, 2.0)) * step(0.001, flash);
	col += sweep * 0.55 + flash * 0.18;
	vec2 q = abs(p - s * 0.5) - s * 0.5;
	float out_d = length(max(q, vec2(0.0)));
	float halo = exp(-out_d / (8.0 * u)) * 0.34 * clamp(1.0 - out_d / (GROW * u), 0.0, 1.0) * step(0.0, max(q.x, q.y));
	float m = COLOR.a;
	COLOR = vec4(mix(tint.rgb, col, a), max(a, halo * (0.7 + flash)) * m);
}
