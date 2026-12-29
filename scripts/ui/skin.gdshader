shader_type canvas_item;
// A weapon's picture in a skin it has no picture of: the light on it stays, its metal takes the base colour, its amber
// marks the accent, and the skin's pattern lies over both. One picture height is one unit of the pattern.

instance uniform vec4 base = vec4(0.2, 0.2, 0.2, 1.0);
instance uniform vec4 accent = vec4(1.0, 0.7, 0.2, 1.0);
instance uniform float pattern = 0.0; // SkinPic.PATTERNS, from 1

varying vec4 tint;

void vertex() {
	tint = COLOR;
}

float hash(vec2 p) {
	return fract(sin(dot(p, vec2(41.7, 289.3))) * 43758.5453);
}

float noise(vec2 p) {
	vec2 i = floor(p);
	vec2 f = fract(p);
	f = f * f * (3.0 - 2.0 * f);
	return mix(mix(hash(i), hash(i + vec2(1.0, 0.0)), f.x), mix(hash(i + vec2(0.0, 1.0)), hash(i + vec2(1.0, 1.0)), f.x), f.y);
}

// The nearest and the second nearest of scattered points.
vec2 cells(vec2 p) {
	vec2 best = vec2(9.0);
	for (int y = -1; y <= 1; y++) {
		for (int x = -1; x <= 1; x++) {
			vec2 at = floor(p) + vec2(float(x), float(y));
			float d = length(at + vec2(hash(at), hash(at + 7.7)) - p);
			best = d < best.x ? vec2(d, best.x) : vec2(best.x, min(best.y, d));
		}
	}
	return best;
}

// How much of the accent lies at a place.
float cover(vec2 p) {
	int k = int(pattern + 0.5);
	if (k == 1) { // hazard: broad slanted bars
		return smoothstep(0.47, 0.53, abs(fract((p.x + p.y) * 1.3) - 0.5) * 2.0);
	} else if (k == 2) { // ivory: veins
		return (1.0 - smoothstep(0.0, 0.035, abs(noise(p * 5.0) - 0.5))) * 0.55;
	} else if (k == 3) { // cobalt: thin lines along the barrel
		return smoothstep(0.86, 0.93, abs(fract(p.y * 5.0) - 0.5) * 2.0) * 0.8;
	} else if (k == 4) { // relic: copper through the patina
		return smoothstep(0.58, 0.67, noise(p * 4.0) * 0.65 + noise(p * 11.0) * 0.35);
	} else if (k == 5) { // obsidian: the edges of broken glass
		vec2 c = cells(p * 4.0);
		return (1.0 - smoothstep(0.0, 0.10, c.y - c.x)) * 0.85;
	} else if (k == 6) { // crimson: splinters
		float a = step(0.82, fract(p.x * 1.1 + p.y * 0.55));
		float b = step(0.86, fract(p.x * 0.8 - p.y * 1.25 + 0.3));
		return max(a, b) * (1.0 - a * b) * 0.9;
	} else if (k == 7) { // azulejo: a painted tile, over and over
		vec2 t = abs(fract(p * 2.6) - 0.5) * 2.0;
		float petal = smoothstep(0.10, 0.04, abs(length(t - vec2(1.0)) - 0.78));
		float heart = smoothstep(0.34, 0.28, t.x + t.y);
		float ring = smoothstep(0.08, 0.03, abs(t.x + t.y - 0.62));
		float joint = smoothstep(0.93, 0.97, max(t.x, t.y)) * 0.6;
		return clamp(petal + heart + ring + joint, 0.0, 1.0);
	} else if (k == 8) { // solar: rays
		vec2 d = p - vec2(0.9, 1.25);
		return smoothstep(0.62, 0.72, abs(fract(atan(d.y, d.x) * 4.0) - 0.5) * 2.0) * 0.7;
	} else if (k == 9) { // aurora: slow curtains
		return smoothstep(0.25, 0.85, 0.5 + 0.5 * sin(p.x * 4.2 + noise(p * vec2(2.2, 0.9)) * 6.0 + p.y * 1.5));
	}
	return 0.0;
}

void fragment() {
	vec4 t = texture(TEXTURE, UV);
	float light = dot(t.rgb, vec3(0.30, 0.59, 0.11));
	float hi = max(t.r, max(t.g, t.b));
	float lo = min(t.r, min(t.g, t.b));
	float mark = smoothstep(0.30, 0.60, (hi - lo) / max(hi, 0.02)) * step(t.b, t.r) * smoothstep(0.20, 0.45, hi);
	vec2 p = UV * vec2(TEXTURE_PIXEL_SIZE.y / TEXTURE_PIXEL_SIZE.x, 1.0);
	vec3 metal = mix(base.rgb, accent.rgb, max(cover(p), mark));
	vec3 col = metal * clamp((light - 0.13) * 2.9, 0.12, 1.08) + vec3(max(light - 0.42, 0.0) * 0.4); // (the pictures' steel lies at 0.2 to 0.5)
	COLOR = vec4(clamp(col, 0.0, 1.0), t.a) * tint;
}
