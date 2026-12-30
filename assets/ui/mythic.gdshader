shader_type canvas_item;
// The Mythic things on the interface: a trail, a kill effect that plays over and over, a banner with its emblem, and the
// edge of a Mythic card. One quad each (MythicArt); clear where they give no light.
#include "res://shaders/mythic.gdshaderinc"

uniform float ui_scale = 1.0;
uniform float moving : hint_range(0.0, 1.0) = 1.0; // 0 = reduce motion: one good moment of each

instance uniform vec4 what = vec4(3.0, 1.0, 0.5, 1.0); // kind (1 trail, 2 kill, 3 banner, 4 edge), style, where a banner has its emblem (0 to 1), how large
instance uniform vec4 ink = vec4(1.0);
instance uniform vec4 hot = vec4(1.0);

const float GROW = 30.0; // interface pixels the edge of a card reaches beyond it, as in MythicArt
const float CUT = 22.0;

float soft_line(float d, float w, float px) {
	return 1.0 - smoothstep(w - px, w + px, d);
}

vec3 rainbow(float x) { // the light of the tier: crimson, violet, gold, and round again
	vec3 a = vec3(1.0, 0.18, 0.39);
	vec3 b = vec3(0.58, 0.24, 1.0);
	vec3 c = vec3(1.0, 0.72, 0.26);
	x = fract(x) * 3.0;
	return x < 1.0 ? mix(a, b, smoothstep(0.0, 1.0, x)) : (x < 2.0 ? mix(b, c, smoothstep(1.0, 2.0, x)) : mix(c, a, smoothstep(2.0, 3.0, x)));
}

float star_field(vec2 p, float px, float t) {
	float sum = 0.0;
	for (int i = 0; i < 2; i++) {
		vec2 q = p * (i == 0 ? 5.0 : 9.0) + float(i) * 13.7;
		vec2 cell = floor(q);
		float h = m_hash(cell.x * 1.31 + cell.y * 57.7);
		vec2 off = q - cell - 0.25 - 0.5 * vec2(m_hash(h * 91.0), m_hash(h * 53.0));
		float w = max(0.05 + 0.07 * h * h, px * (i == 0 ? 5.0 : 9.0) * 0.8);
		sum += exp(-dot(off, off) / (w * w)) * step(0.52, h) * (0.35 + 0.65 * h) * (0.65 + 0.35 * sin(t * (1.0 + 3.0 * h) + h * 40.0));
	}
	return sum;
}

// ---------- the banners: `p` from the emblem, 1 is half the height of the strip, down is +y. rgb light, a how solid

vec4 event_horizon(vec2 p, float px, float t) {
	// a black hole with its disc nearly on edge; the light of the disc behind it is bent over the top
	vec2 q = mat2(vec2(0.978, -0.208), vec2(0.208, 0.978)) * p;
	float r = length(q);
	float gas = m_cloud(vec2(p.x * 0.35 - t * 0.02, p.y * 1.3 + 3.0) + m_cloud(p * vec2(0.5, 1.2) + 9.0) * 1.4);
	vec3 col = vec3(0.016, 0.008, 0.040) + ink.rgb * pow(smoothstep(0.42, 0.86, gas), 1.4) * 0.42;
	col += vec3(0.80, 0.86, 1.0) * star_field(p, px, t) * smoothstep(0.75, 1.3, r) * 0.9;
	vec2 e = vec2(q.x, q.y / 0.215);
	float er = length(e);
	float ea = atan(e.y, e.x);
	float run = t * 1.6 / pow(max(er, 0.4), 1.5);
	float streak = 0.35 + 0.95 * m_cloud(vec2(er * 7.0, (ea - run) * 1.3)) * (0.55 + 0.45 * sin(er * 26.0 - run * 2.0));
	float disc = smoothstep(0.92, 1.10, er) * exp(-max(er - 1.1, 0.0) * 0.95);
	vec3 fire = mix(vec3(1.0, 0.93, 0.80), hot.rgb, smoothstep(1.0, 1.55, er));
	fire = mix(fire, vec3(1.0, 0.16, 0.52), smoothstep(1.5, 2.4, er));
	fire = mix(fire, ink.rgb, smoothstep(2.2, 3.6, er));
	fire *= 1.0 - 0.55 * q.x / max(r, 0.2); // the side that comes towards us is the brighter one
	vec3 light = fire * disc * streak * 1.5;
	float hole = 1.0 - smoothstep(0.52 - px, 0.52 + px, r);
	float arch = m_bell((r - 0.70) / 0.085) * smoothstep(0.35, -0.30, q.y / max(r, 0.01));
	float under = m_bell((r - 0.62) / 0.035) * smoothstep(-0.10, 0.50, q.y / max(r, 0.01)) * 0.5;
	vec3 bent = mix(hot.rgb, vec3(1.0, 0.93, 0.80), 0.35) * (arch * 1.05 + under) * (0.70 + 0.30 * m_noise(vec2(ea * 5.0 - t * 1.2, 1.0))) * (1.0 - 0.45 * q.x / max(r, 0.2));
	float ring = m_bell((r - 0.545) / 0.018);
	col = mix(col, vec3(0.0), hole);
	col += bent + vec3(1.0, 0.90, 0.78) * ring * 0.9;
	float front = smoothstep(-0.02, 0.02, q.y); // the near half of the disc goes before the hole, the far half behind it
	col += light * max(front, 1.0 - hole) * mix(smoothstep(0.50, 0.64, r), 1.0, front);
	return vec4(col, 1.0);
}

// Half a laurel: leaves along an arc.
float laurel(vec2 p, float px) {
	p.x = abs(p.x);
	float best = 0.0;
	for (int i = 0; i < 8; i++) {
		float a = 1.25 - float(i) * 0.285; // from the foot up
		vec2 c = vec2(cos(a), sin(a)) * 0.80;
		for (int j = 0; j < 2; j++) {
			float lean = a - 1.5708 + (j == 0 ? 0.62 : -0.55);
			vec2 q = p - c;
			q = vec2(dot(q, vec2(cos(lean), sin(lean))), dot(q, vec2(-sin(lean), cos(lean))));
			q.x -= 0.095;
			float w = 0.038 * (1.0 - pow(abs(q.x) / 0.105, 2.0));
			best = max(best, soft_line(abs(q.y), w, px) * step(abs(q.x), 0.105));
		}
	}
	return max(best, soft_line(abs(length(p) - 0.80), 0.010, px) * smoothstep(1.30, 1.20, atan(p.y, p.x)) * smoothstep(-0.85, -0.75, atan(p.y, p.x)));
}

float crown(vec2 p, float px) { // about 0.4 to either side of its middle, its foot at y = 0.22
	p.x = abs(p.x);
	float body = 0.0;
	vec2 tips[3] = vec2[](vec2(0.0, -0.34), vec2(0.235, -0.24), vec2(0.42, -0.10));
	for (int i = 0; i < 3; i++) {
		vec2 tip = tips[i];
		float foot = i == 0 ? 0.0 : tip.x * 0.86;
		float half_w = 0.118;
		float y = (p.y - tip.y) / (0.14 - tip.y);
		float mid = mix(tip.x, foot, y);
		body = max(body, soft_line(abs(p.x - mid), half_w * clamp(y, 0.0, 1.0), px) * step(tip.y, p.y) * step(p.y, 0.14));
		body = max(body, soft_line(length(p - tip + vec2(0.0, 0.030)), 0.030, px));
	}
	return max(body, soft_line(abs(p.y - 0.205), 0.030, px) * step(p.x, 0.40));
}

vec4 sovereign_crest(vec2 p, float px, float t) {
	float r = length(p);
	float a = atan(p.y, p.x);
	// engraved like a banknote: two families of fine lines that cross
	float wave = sin(p.x * 1.4) * 0.22 + sin(p.x * 0.53 + 1.0) * 0.30;
	float fine = 13.0;
	float one = abs(fract((p.y + wave) * fine * 0.5) - 0.5) * 2.0;
	float two = abs(fract((p.y - wave * 0.8 + sin(p.x * 2.3) * 0.07) * fine * 0.5) - 0.5) * 2.0;
	float px2 = px * fine;
	float lines = max(smoothstep(0.80 - px2, 0.80 + px2, one), smoothstep(0.86 - px2, 0.86 + px2, two) * 0.7);
	float sweep = pow(0.5 + 0.5 * cos((p.x * 0.55 + p.y * 0.35) - t * 0.9), 10.0);
	vec3 col = vec3(0.050, 0.030, 0.008) + ink.rgb * 0.055 * m_cloud(p * vec2(0.7, 1.6));
	col += ink.rgb * lines * (0.13 + 0.42 * sweep) * smoothstep(0.95, 1.5, r);
	// rays behind the emblem
	float ray = pow(abs(cos(a * 14.0)), 24.0) * smoothstep(1.9, 0.85, r) * smoothstep(0.55, 0.9, r);
	col += ink.rgb * (ray * 0.42 + 0.34 * exp(-r * r * 1.7));
	float gold = max(laurel(p, px), crown((p + vec2(0.0, 0.02)) / 0.92, px / 0.92));
	float bevel = 0.62 + 0.38 * sin(a * 2.0 - 0.9 + p.y * 5.0);
	float glint = pow(0.5 + 0.5 * cos((p.x + p.y) * 2.4 - t * 1.8), 16.0);
	vec3 metal = mix(ink.rgb * 0.72, hot.rgb, clamp(bevel * 0.75 + glint, 0.0, 1.0));
	return vec4(mix(col, metal, gold), 1.0);
}

vec4 obsidian_crown(vec2 p, float px, float t) {
	// knapped volcanic glass: long shards, black until one of two lights slides over them
	vec2 q = mat2(vec2(0.62, -0.95), vec2(0.42, 1.30)) * p + 31.0;
	vec2 cell = floor(q);
	float first = 9.0;
	float second = 9.0;
	vec2 id = vec2(0.0);
	vec2 to = vec2(0.0);
	for (int y = -1; y <= 1; y++) {
		for (int x = -1; x <= 1; x++) {
			vec2 c = cell + vec2(float(x), float(y));
			float h = m_hash(c.x * 7.1 + c.y * 113.0);
			vec2 off = c + vec2(h, m_hash(h * 61.0)) - q;
			float d = dot(off, off);
			if (d < first) {
				second = first;
				first = d;
				id = vec2(h, m_hash(h * 17.0));
				to = off;
			} else {
				second = min(second, d);
			}
		}
	}
	float seam = sqrt(second) - sqrt(first);
	float slope = dot(to, vec2(cos(id.x * 6.283), sin(id.x * 6.283))); // each is hollowed a little: the light runs across it
	float shine = pow(0.5 + 0.5 * cos(id.x * 6.283 + slope * 1.6 + p.x * 0.4 + t * 0.45), 9.0);
	float other = pow(0.5 + 0.5 * cos(id.y * 6.283 - slope * 1.3 - p.x * 0.3 - t * 0.37), 12.0);
	vec3 col = vec3(0.010, 0.011, 0.018) + ink.rgb * shine * 0.26 + hot.rgb * other * 0.15;
	col += (ink.rgb * (shine + 0.10) + hot.rgb * other) * (1.0 - smoothstep(0.0, 0.035 + px * 1.5, seam)) * 0.55;
	float r = length(p);
	col *= 1.0 - 0.80 * exp(-r * r * 0.8);
	col += (ink.rgb * 0.30 + hot.rgb * 0.10) * exp(-r * r * 1.3);

	// the crown: four small splinters behind five large ones, lit along one side each, on a band
	for (int i = 0; i < 9; i++) {
		float n = i > 3 ? float(i) - 6.0 : float(i) - 1.5;
		float lean = n * 0.17;
		float tall = i > 3 ? 1.20 - 0.16 * abs(n) : 0.80 - 0.07 * abs(n);
		vec2 s = p - vec2(n * 0.235, 0.46);
		s = vec2(dot(s, vec2(cos(lean), sin(lean))), dot(s, vec2(sin(lean), -cos(lean))));
		float y = s.y / tall;
		float half_w = 0.140 * clamp(1.0 - y, 0.0, 1.0);
		float ridge = s.x / max(half_w, 0.001) + 0.10;
		vec3 face = ridge < 0.0 ? ink.rgb * (0.10 + 0.80 * y * y) : hot.rgb * (0.03 + 0.34 * y * y);
		face += (ridge < 0.0 ? mix(ink.rgb, vec3(1.0), 0.30) : hot.rgb * 0.8) * smoothstep(1.0 - 0.10 - px / max(half_w, 0.02), 1.0, abs(ridge));
		face += vec3(0.85, 0.90, 1.0) * exp(-ridge * ridge / 0.006) * (0.15 + 0.85 * pow(0.5 + 0.5 * sin(y * 4.0 + n * 1.3 - t * 1.3), 8.0));
		col = mix(col, (vec3(0.008, 0.008, 0.014) + face) * (i > 3 ? 1.0 : 0.55), soft_line(abs(s.x), half_w, px) * step(0.0, s.y));
	}
	float y = p.y - 0.50 - 0.10 * p.x * p.x;
	float band = soft_line(abs(y), 0.075, px) * soft_line(abs(p.x), 0.615, px);
	vec3 metal = vec3(0.012, 0.012, 0.020) + mix(ink.rgb, vec3(1.0), 0.35) * smoothstep(0.075 - 2.5 * px - 0.008, 0.075, abs(y)) * (0.45 + 0.55 * cos(p.x * 4.0 - t));
	float gem = abs(p.x - 0.235 * clamp(round(p.x / 0.235), -2.0, 2.0)) * 0.8 + abs(y);
	metal = mix(metal, mix(hot.rgb, vec3(1.0), 0.35 * smoothstep(0.035, 0.0, gem)), soft_line(gem, 0.040, px));
	return vec4(mix(col, metal, band), 1.0);
}

void fragment() {
	vec2 full = 1.0 / max(fwidth(UV), vec2(1e-6)); // in real pixels
	int kind = int(what.x + 0.5);
	int style = int(what.y + 0.5);
	float t = TIME * moving;
	vec3 col = vec3(0.0);
	float a = 0.0;
	if (kind == 1) {
		// the round at the right, its trail to the left out of the picture
		float half_h = full.y * 0.5;
		vec2 p = vec2((0.93 - UV.x) * full.x, (UV.y - 0.5) * full.y) / half_h * vec2(1.0, 1.0) / what.w;
		float left = smoothstep(0.93 * full.x / half_h / what.w, 0.55 * full.x / half_h / what.w, p.x);
		if (p.x > 0.0) {
			col = mythic_trail(style, p, t + 2.3, ink.rgb, hot.rgb) * left * smoothstep(0.0, 0.10, p.x);
		}
		vec2 q = p - vec2(-0.02, 0.0);
		col += mix(hot.rgb, vec3(1.0), 0.6) * (exp(-dot(q * vec2(1.0, 2.2), q * vec2(1.0, 2.2)) * 38.0) * 1.6 + exp(-dot(q, q) * 7.0) * 0.38);
	} else if (kind == 2) {
		vec2 p = (UV - 0.5) * full / (min(full.x, full.y) * 0.5) * vec2(1.0, -1.0) / what.w;
		float beat = moving > 0.5 ? fract(t / 1.8 + float(style) * 0.37) : (style == 2 ? 0.28 : 0.42); // (slower than in the match, and each at its own time)
		col = mythic_kill(style, p, beat * 0.84, t, ink.rgb, hot.rgb) * (1.0 - smoothstep(0.88, 1.0, beat));
		col += ink.rgb * exp(-dot(p, p) * 2.4) * 0.10;
	} else if (kind == 3) {
		float half_h = full.y * 0.5;
		vec2 p = vec2((UV.x - what.z) * full.x, (UV.y - 0.5) * full.y) / half_h / what.w;
		float px = 1.0 / half_h / what.w;
		vec4 c = style == 1 ? event_horizon(p, px, t + 30.0) : (style == 2 ? sovereign_crest(p, px, t + 1.2) : obsidian_crown(p, px, t + 2.0));
		COLOR = vec4(min(c.rgb, vec3(1.0)) * COLOR.rgb, c.a * COLOR.a);
	} else {
		// the edge of a card with its lower right corner cut, light that runs round it, and a sheen that crosses it
		float u = ui_scale;
		vec2 s = full - 2.0 * GROW * u;
		vec2 p = UV * full - GROW * u;
		vec2 q = abs(p - s * 0.5) - s * 0.5;
		float d = max(max(q.x, q.y), ((p.x - s.x) + (p.y - s.y) + CUT * u) * 0.7071);
		float round = atan((p.y - s.y * 0.5) / s.y, (p.x - s.x * 0.5) / s.x) / 6.2832;
		vec3 c = rainbow(round + t * 0.10 + p.y / s.y * 0.15);
		float run = pow(0.5 + 0.5 * cos((round * 2.0 - t * 0.33) * 6.2832), 14.0);
		float line = m_bell((d + 1.5 * u) / (1.7 * u));
		float glow = d > 0.0 ? exp(-d / (7.5 * u)) * clamp(1.0 - d / (GROW * u), 0.0, 1.0) : exp(d / (13.0 * u)) * 0.55;
		col = c * (line * (0.95 + 0.8 * run) + glow * (0.42 + 0.55 * run)) + vec3(1.0, 0.94, 0.90) * line * run * 0.7;
		float cross_ = (p.x + p.y * 0.45) / (s.x + s.y * 0.45) * 1.5 - 0.25;
		float at = fract(t * 0.27) * 1.8 - 0.4;
		float sheen = m_bell((cross_ - at) * 13.0) * step(d, 0.0) * moving;
		col += (rainbow(cross_ * 1.4 + 0.1) * 0.6 + 0.25) * sheen * 0.34;
	}
	if (kind != 3) {
		col *= COLOR.rgb;
		a = clamp(max(col.r, max(col.g, col.b)), 0.0, 1.0);
		COLOR = vec4(min(col / max(a, 0.001), vec3(1.0)), a * COLOR.a);
	}
}
