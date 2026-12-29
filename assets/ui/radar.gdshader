shader_type canvas_item;
// The minimap: the plan as a line drawing that turns under you, a ten metre grid, a slow sweep, and the bearings
// running along the rim. `build` 0 to 1 opens it from the middle at spawn.

uniform sampler2D plan : repeat_disable, filter_linear;
uniform vec2 plan_m = vec2(100.0); // the plan's size in metres
uniform float range_m = 40.0;      // from the middle to the side
uniform float ui_scale = 1.0;
uniform float moving = 1.0;
instance uniform vec2 at = vec2(0.0);  // you, in metres from the plan's corner
instance uniform float turn = 0.0;     // heading, radians
instance uniform float build = 1.0;

const float CUT = 24.0;
const vec3 INK = vec3(0.95, 0.94, 0.90);

float wall(vec2 uv) {
	return smoothstep(0.25, 0.45, texture(plan, uv).a);
}

void fragment() {
	float u = ui_scale;
	vec2 s = 1.0 / max(fwidth(UV), vec2(1e-6));
	vec2 p = UV * s;
	vec2 c = p - s * 0.5;
	vec2 q = abs(c) - s * 0.5;
	float d = max(max(q.x, q.y), ((p.x - s.x) + (p.y - s.y) + CUT * u) * 0.7071);
	float inside = clamp(0.5 - d, 0.0, 1.0);
	float r = length(c);
	float mpp = range_m / (s.x * 0.5);
	float cs = cos(turn);
	float sn = sin(turn);
	vec2 m = at + vec2(c.x * cs - c.y * sn, c.x * sn + c.y * cs) * mpp;
	vec2 uv = m / plan_m;
	vec2 e = vec2(mpp * 0.8) / plan_m;
	float here = texture(plan, uv).a;
	float solid = smoothstep(0.25, 0.45, here);
	float edge = abs(wall(uv + vec2(e.x, 0.0)) - wall(uv - vec2(e.x, 0.0))) + abs(wall(uv + vec2(0.0, e.y)) - wall(uv - vec2(0.0, e.y)));
	// a grid of ten metres on the ground, and two range rings
	vec2 g = abs(fract(m / 10.0 - 0.5) - 0.5) * 10.0 / mpp;
	float grid = clamp(1.0 - min(g.x, g.y), 0.0, 1.0) * 0.07;
	float ring = clamp(1.0 - abs(r - s.x * 0.25), 0.0, 1.0) * 0.10;
	// the sweep lights the lines as it passes
	float phase = fract(atan(c.y, c.x) / 6.2831853 - TIME * 0.22);
	float sweep = pow(phase, 7.0) * moving;
	float ink = smoothstep(0.02, 0.10, here) * 0.055 + solid * 0.09 + clamp(edge, 0.0, 1.0) * (0.62 + sweep * 0.5) + grid + ring + sweep * 0.05;
	ink *= 1.0 - smoothstep(s.x * 0.36, s.x * 0.66, r) * 0.55;
	float front = exp(-pow((r / (s.x * 0.74) - build) * 16.0, 2.0)) * (1.0 - build);
	ink = ink * step(r, build * s.x * 0.74) + front;
	// the rim: bearings every 15 degrees, a longer mark at every 45
	float bearing = degrees(atan(c.x, -c.y) + turn);
	float k = bearing / 15.0;
	float off = abs(k - round(k)) * 15.0 * r * 0.01745;
	float major = step(abs(round(k) / 3.0 - round(round(k) / 3.0)), 0.01);
	float tick = clamp(0.5 * u + 0.5 - off, 0.0, 1.0) * step(d, 0.0) * step(-mix(5.0, 9.0, major) * u, d);
	vec2 cor = min(p, s - p);
	float along = max(cor.x, cor.y);
	float rim = clamp(d + 1.5, 0.0, 1.0) * mix(0.34, 0.95, step(along, 16.0 * u));
	rim = max(rim, clamp(d + 2.0 * u + 0.5, 0.0, 1.0) * step(along, 16.0 * u) * 0.95);
	ink = max(max(ink, tick * mix(0.40, 0.8, major)), rim);
	float a = COLOR.a;
	COLOR = vec4(mix(vec3(0.022, 0.025, 0.030), INK, clamp(ink, 0.0, 1.0)), inside * max(0.80 * min(build * 3.0, 1.0), ink) * a);
}
