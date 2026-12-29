shader_type canvas_item;
// One sheet of dark glass: the picture behind it out of focus, a thin edge that is bright at the corners, a fine
// grid that fades away and a slow scan. `build` 0 to 1 draws it from its lines; `glow` 1 is the amber focus.
// The quad is GROW interface pixels larger than the panel on every side, for the shadow and the glow.

uniform sampler2D screen : hint_screen_texture, repeat_disable, filter_linear_mipmap;
uniform float ui_scale = 1.0;       // real pixels in one interface pixel
uniform vec2 look = vec2(0.0);      // the mouse, -1 to 1: the sheen moves against it
uniform float moving : hint_range(0.0, 1.0) = 1.0; // 0 = reduce motion

instance uniform float build = 1.0;
instance uniform float glow = 0.0;
instance uniform float body = 0.80;
instance uniform float cut = 16.0;
instance uniform float seed = 0.0;
instance uniform vec4 accent = vec4(1.0, 0.68, 0.18, 1.0);

const float GROW = 26.0;
const vec3 GLASS = vec3(0.030, 0.034, 0.040);
const vec3 EDGE = vec3(1.0, 0.965, 0.90);

float hash(vec2 p) {
	return fract(sin(dot(p, vec2(12.9898, 78.233))) * 43758.5453);
}

void fragment() {
	float u = ui_scale;
	vec2 full = 1.0 / max(fwidth(UV), vec2(1e-6));
	vec2 s = full - 2.0 * GROW * u;
	vec2 p = UV * full - GROW * u;
	vec2 q = abs(p - s * 0.5) - s * 0.5;
	float c = cut * u;
	float d = max(max(q.x, q.y), ((p.x - s.x) + (p.y - s.y) + c) * 0.7071); // under 0 = inside
	float inside = clamp(0.5 - d, 0.0, 1.0);

	// the lines come first, from the corners; then the glass wipes in behind a bright front
	float lines = clamp(build * 1.7, 0.0, 1.0);
	float wipe = clamp(build * 1.7 - 0.7, 0.0, 1.0);
	vec2 k = min(p, s - p);
	float along = max(k.x, k.y); // on an edge: how far to the nearest corner
	float drawn = step(along, lines * 0.5 * max(s.x, s.y) + 1.0) * step(0.001, build);
	float at = (p.x / s.x) * 0.72 + (p.y / s.y) * 0.28;
	float shown = smoothstep(at - 0.02, at, wipe * 1.05);
	float front = exp(-pow((at - wipe * 1.05) * 26.0, 2.0)) * (1.0 - wipe) * step(0.001, wipe);

	// glass
	vec2 bend = normalize(p - s * 0.5 + 0.001) * smoothstep(-14.0 * u, 0.0, d) * 3.0 * u;
	vec3 behind = textureLod(screen, SCREEN_UV + bend * SCREEN_PIXEL_SIZE, 3.6).rgb;
	vec3 col = mix(behind * 0.62, GLASS, body);
	col += (1.0 - smoothstep(0.0, 150.0 * u, p.y)) * 0.028;
	float sheen = 1.0 - abs((p.x + p.y * 0.55) / (s.x + s.y * 0.55) - 0.30 + look.x * 0.16) * 3.2;
	col += smoothstep(0.0, 1.0, sheen) * 0.026;

	// grid: faint lines, a small plus at every second crossing, gone towards the lower left
	float cell = 28.0 * u;
	vec2 g = abs(fract(p / cell - 0.5) - 0.5) * cell;
	float keep = smoothstep(0.15, 1.0, p.x / s.x) * (1.0 - smoothstep(0.2, 1.1, p.y / s.y));
	float hair = clamp(1.0 - min(g.x, g.y), 0.0, 1.0);
	vec2 g2 = abs(fract(p / (cell * 4.0) - 0.5) - 0.5) * cell * 4.0;
	float cross_mark = max(step(g2.x, 0.6) * step(g2.y, 4.0 * u), step(g2.y, 0.6) * step(g2.x, 4.0 * u));
	col += EDGE * (hair * 0.018 + cross_mark * 0.13) * keep;

	// a slow scan down the panel
	float y = fract(TIME * 0.085 + seed) * (s.y + 260.0 * u) - 130.0 * u;
	float below = p.y - y;
	col += EDGE * (exp(-pow(below / (30.0 * u), 2.0)) * 0.022 * step(below, 0.0) + step(abs(below), 0.5) * 0.05) * moving;

	// the edge
	float w = max(1.0, floor(u + 0.25));
	float line = clamp(d + w + 0.5, 0.0, 1.0) * inside;
	float thick = clamp(d + w * 2.0 + 0.5, 0.0, 1.0) * inside;
	float bright = mix(0.15, 0.55, 1.0 - smoothstep(16.0 * u, 60.0 * u, along));
	float run = fract((p.x + p.y) / (s.x + s.y) - TIME * 0.07 - seed);
	bright += smoothstep(0.90, 1.0, run) * 0.35 * moving;
	float bracket = thick * step(along, 15.0 * u) * 0.9;
	vec3 edge_col = mix(EDGE, accent.rgb, glow);
	float edge = max(line * mix(bright, 1.0, glow), bracket) * drawn;

	// focus: light held inside the edge
	col += accent.rgb * exp(d / (16.0 * u)) * 0.20 * glow;
	col += (hash(p) - 0.5) * 0.010;
	col = mix(col, edge_col, clamp(edge, 0.0, 1.0));
	col += edge_col * front * 0.55;

	float out_d = length(max(q, vec2(0.0)));
	float shadow = pow(clamp(1.0 - out_d / (GROW * u), 0.0, 1.0), 2.0) * 0.42 * wipe;
	float halo = exp(-max(d, 0.0) / (7.0 * u)) * 0.42 * glow * lines;
	halo *= clamp(1.0 - out_d / (GROW * u), 0.0, 1.0);

	float a_in = max(shown, edge);
	vec3 out_col = accent.rgb * halo / max(halo + shadow, 0.001);
	float a_out = clamp(halo + shadow, 0.0, 1.0);
	float m = COLOR.a;
	COLOR = vec4(mix(out_col, col, inside), mix(a_out, a_in, inside) * m);
}
