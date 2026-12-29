shader_type spatial;
// The screens of the command post, drawn in one amber on near-black glass. COLOR.r picks the picture:
// 0.0 the town's own plan with a slow sweep, 0.25 traces, 0.5 rows of small bars, 0.75 the big map on the table.
// Nothing here is meant to be read.
uniform sampler2D plan : filter_linear_mipmap_anisotropic, repeat_disable;   // r = lines, g = floors
uniform float energy = 1.0;
const vec3 AMBER = vec3(1.0, 0.40, 0.045);
const vec3 PALE = vec3(0.86, 0.70, 0.45);

float hash(vec2 p) { return fract(sin(dot(p, vec2(127.1, 311.7))) * 43758.5453); }
float line(float x, float w) { float d = abs(x); return 1.0 - smoothstep(w, w + fwidth(x) * 1.5, d); }
float grid(vec2 p, float step_, float w) {
	vec2 q = abs(fract(p / step_ - 0.5) - 0.5) * step_;
	vec2 f = fwidth(p) * 1.2;
	vec2 l = 1.0 - smoothstep(vec2(w), vec2(w) + f, q);
	return max(l.x, l.y);
}

vec3 map_view(vec2 uv, vec2 aspect, float zoom, vec2 mid) {
	vec2 at = mid + (uv - 0.5) * zoom * aspect;
	vec2 t = texture(plan, at).rg * step(0.0, at.x) * step(at.x, 1.0) * step(0.0, at.y) * step(at.y, 1.0);
	float s = fract(TIME * 0.07);
	float after = fract(s - uv.x + 1.0);
	float trail = exp(-after * 5.0);
	vec3 c = AMBER * (t.r * (0.42 + 0.9 * trail) + t.g * 0.045);
	c += AMBER * grid((uv - 0.5) * aspect, 0.1, 0.0006) * 0.05;
	c += PALE * line(uv.x - s, 0.0009) * 0.28;
	// two places marked, a ring breathing round each
	for (int i = 0; i < 2; i++) {
		vec2 p = i == 0 ? vec2(0.27, 0.27) : vec2(0.80, 0.31);
		float d = length((at - p) / zoom);
		float r = fract(TIME * 0.35 + float(i) * 0.5);
		c += PALE * (1.0 - smoothstep(0.008, 0.011, d)) * 1.1;
		c += PALE * line(d - 0.012 - r * 0.05, 0.0012) * (1.0 - r) * 0.9;
	}
	return c;
}

void fragment() {
	vec2 uv = UV;
	float kind = floor(COLOR.r * 4.0 + 0.5);
	vec3 c = vec3(0.0);
	if (kind < 0.5) {
		c = map_view(uv, vec2(1.72, 1.0), 0.62, vec2(0.46, 0.42));
	} else if (kind < 1.5) {
		for (int i = 0; i < 3; i++) {
			float y = 0.24 + float(i) * 0.27;
			float x = uv.x * (9.0 + float(i) * 5.0) + TIME * (0.6 + 0.3 * float(i));
			float v = sin(x) * 0.5 + sin(x * 2.7 + 1.3) * 0.3 + (hash(vec2(floor(x * 6.0), float(i))) - 0.5) * 0.5;
			c += mix(AMBER, PALE, i == 1 ? 1.0 : 0.0) * line(uv.y - y - v * 0.07, 0.004) * 0.9;
			c += AMBER * line(uv.y - y - 0.13, 0.0015) * 0.12;
		}
		c += AMBER * grid(uv, 0.0625, 0.0008) * 0.06;
	} else if (kind < 2.5) {
		vec2 cell = vec2(uv.x, uv.y * 15.0);
		float row = floor(cell.y);
		float t = floor(TIME * 0.8 + hash(vec2(row, 3.0)) * 5.0);
		float len = 0.16 + 0.62 * hash(vec2(row, t));
		float bar = step(0.10, uv.x) * step(uv.x, 0.10 + len) * step(0.3, fract(cell.y)) * step(fract(cell.y), 0.72);
		bar *= step(0.2, fract(uv.x * 26.0 + hash(vec2(row, 9.0))));
		c = mix(AMBER, PALE, step(0.8, hash(vec2(row, 5.0)))) * bar * 0.7;
		c += AMBER * step(0.045, uv.x) * step(uv.x, 0.07) * step(0.3, fract(cell.y)) * step(fract(cell.y), 0.72) * 0.8;
	} else {
		c = map_view(uv, vec2(1.72, 1.0), 0.80, vec2(0.5, 0.45));
	}
	// the edge of the glass falls off, fine lines run across it
	vec2 e = smoothstep(vec2(0.0), vec2(0.03, 0.04), uv) * smoothstep(vec2(0.0), vec2(0.03, 0.04), 1.0 - uv);
	c *= e.x * e.y;
	c *= 0.88 + 0.12 * sin(uv.y * 700.0);
	ALBEDO = vec3(0.012, 0.011, 0.010);
	EMISSION = (c + AMBER * 0.006 * e.x * e.y) * energy;
	ROUGHNESS = 0.24;
	SPECULAR = 0.22;
}
