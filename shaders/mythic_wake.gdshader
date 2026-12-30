shader_type spatial;
// What a Mythic trail leaves behind a round: a tube of light about its way, seen from both sides. UV.x goes round it, UV.y
// along it (0 at the round). It also takes away from what is behind it, or all its colours would be pale in the sun.
// The bullet cam goes along with it; from behind the gun that fired (`own`) it is a whirl about the line of fire.
render_mode unshaded, blend_premul_alpha, cull_disabled, depth_draw_never, shadows_disabled, fog_disabled;
#include "res://shaders/mythic.gdshaderinc"
uniform int style = 1;
uniform vec3 ink : source_color = vec3(0.55, 0.24, 1.0);
uniform vec3 hot : source_color = vec3(1.0, 0.31, 0.78);
uniform float power = 2.4;
uniform float run = 0.0; // how far it has flown, for what stays behind in the air,
uniform float now = 0.0; // and seconds, for what flickers
uniform float own = 0.0; // more than 0: a player's own shot as they see it, so many metres of it from the muzzle (UV.y = 1) on,
uniform float reach = 0.5; // so wide,
uniform float left = 1.0;  // and so much left of it
const float LONG = 2.6;  // metres of it, before it is drawn larger than life
varying float wide;      // from its way to the wall of the tube

void vertex() {
	wide = length(VERTEX.xy);
	if (own > 0.0) { // a flat sheet, rolled up here, and every part of it about as long on the screen
		vec2 side = vec2(cos(UV.x * TAU), sin(UV.x * TAU));
		float far = 0.5 * (pow(1.0 + own / 0.5, 1.0 - UV.y) - 1.0);
		VERTEX = vec3(side * reach * far / (far + 0.6), -far);
		NORMAL = vec3(side, 0.0);
		wide = 0.045;
	}
}

// A cloud that closes on itself round the tube: `tight` is how much of it goes round, `along` where on the way this is.
float round_cloud(float turn, float tight, vec2 along) {
	return m_cloud(vec2(cos(turn * TAU), sin(turn * TAU)) * tight + along + 31.0);
}

// Where round the tube a bolt of lightning is, `s` metres behind the round.
float bolt(float s, float n) {
	return m_hash(n) + (m_noise(vec2(s * 4.0 + n * 3.1, n)) - 0.5) * 1.1 + (m_noise(vec2(s * 23.0 + n * 7.7, n + 5.0)) - 0.5) * 0.30;
}

void fragment() {
	float s = max(UV.y, 0.0) * LONG;
	float a = UV.x;
	vec3 sum = vec3(0.0);
	float veil; // how much of what is behind it does not come through
	if (style == 1) { // Void Ribbon: three bands of silk wound about it, each with one edge on fire
		float w = (a - 2.4 * log(1.0 + 3.2 * s)) * 3.0 + run * 0.22;
		float n = mod(floor(w), 3.0);
		float x = fract(w) / (0.56 + 0.12 * sin(s * 6.0 + n * 2.1 - now * 2.0));
		float on = smoothstep(0.0, 0.05, x) * (1.0 - smoothstep(0.95, 1.0, x));
		float silk = m_noise(vec2(x * 8.0 + n * 5.0, s * 7.0 - run * 0.2)) * 0.65 + m_noise(vec2(x * 21.0 + n * 9.0, s * 5.0 - run * 0.2)) * 0.35;
		vec2 sky = vec2(x * 22.0, (s - run * 0.02) * 90.0);
		vec2 off = fract(sky) - 0.5;
		float star = step(0.955, m_hash(floor(sky.x) + n * 31.0 + floor(sky.y) * 57.0)) * (exp(-dot(off, off) * 34.0) + 0.35 * exp(-dot(off * off, vec2(260.0, 9.0))));
		sum = mix(ink, hot, 0.15 + 0.6 * x * x) * on * (0.10 + 0.75 * silk * silk);
		sum += mix(hot, vec3(1.0), 0.30) * m_bell((x - 0.93) / 0.055) * 1.7;
		sum += ink * m_bell((x - 0.05) / 0.07) * 0.9 + vec3(0.85, 0.80, 1.0) * star * on * 2.4;
		veil = 0.42 + 0.38 * on;
	} else if (style == 2) { // Solar Gold Arc: molten, and boiling as it is drawn out
		float flow = round_cloud(a, 0.9, vec2(s * 3.1 - run * 0.22, s * 1.3));
		float fine = round_cloud(a + s * 0.45, 2.3, vec2(s * 6.5 - run * 0.4, -s * 2.0));
		float vein = pow(1.0 - abs(2.0 * fine - 1.0), 10.0);
		sum = ink * smoothstep(0.38, 0.80, flow) * 0.75 + mix(ink, hot, vein) * vein * (0.35 + 2.4 * flow * flow);
		veil = 0.12 + 0.55 * smoothstep(0.30, 0.75, flow);
	} else if (style == 3) { // Plasma Storm: lightning that will not stay on one side of it
		float jump = floor(now * 13.0);
		float storm = round_cloud(a, 1.2, vec2(s * 4.0 - run * 0.3, now * 0.8));
		sum = ink * (0.05 + 0.75 * storm * storm * storm);
		veil = 0.20 + 0.45 * storm;
		for (int i = 0; i < 5; i++) {
			float n = float(i) * 17.0 + floor((jump + float(i)) / 3.0) * 3.7;
			float at = bolt(s, n);
			float slope = (bolt(s + 0.004, n) - at) / 0.004 * TAU * wide;
			float d = abs(fract(a - at + 0.5) - 0.5) * TAU * wide / sqrt(1.0 + slope * slope);
			float lit = i < 2 ? 1.0 : step(0.40, m_noise(vec2(s * 2.6 + n, n * 1.7)));
			float w = wide * (i < 2 ? 0.075 : 0.045);
			sum += (mix(ink, hot, 0.75) * exp(-d / w * 0.55) * 0.55 + mix(hot, vec3(1.0), 0.6) * exp(-d * d / (w * w) * 3.0) * 1.7) * lit;
		}
	} else { // Ember Wake: fire, white at the round and out in red
		float heat = exp(-s * 1.3);
		float flame = round_cloud(a, 1.5, vec2(s * 2.4 - run * 0.35, s * 0.9 - now * 0.7));
		float lick = smoothstep(0.52 - 0.24 * heat, 0.92, flame + 0.10 * heat);
		float thread = pow(1.0 - abs(2.0 * round_cloud(a - s * 0.2, 2.6, vec2(s * 5.0 - run * 0.5, s)) - 1.0), 12.0);
		vec2 grid = vec2(a * 24.0, (s - run * 0.03) * 60.0);
		float coal = step(0.93, m_hash(floor(grid.x) + floor(grid.y) * 57.0)) * exp(-dot(fract(grid) - 0.5, fract(grid) - 0.5) * 14.0);
		sum = ink * lick * (0.10 + 0.26 * heat) + mix(ink, hot, 0.10 + 0.45 * heat * heat) * thread * (0.30 + 1.0 * heat);
		sum += mix(ink, hot, 0.45) * coal * 2.2 * (0.5 + 0.5 * sin(now * 11.0 + grid.y * 3.0));
		veil = 0.24 + 0.52 * smoothstep(0.30, 0.65, flame); // (smoke)
	}
	float there = smoothstep(0.0, 0.012, UV.y) * pow(max(1.0 - UV.y, 0.0), 1.3);
	if (own > 0.0) { // never where their aim is: round the middle of the screen, and in a scope only along its rim
		float clear = clamp(0.06 + 0.26 * (abs(PROJECTION_MATRIX[1][1]) - 1.0), 0.06, 0.56);
		there = smoothstep(0.0, 0.35, UV.y) * smoothstep(1.0, 0.9, UV.y) * left;
		there *= smoothstep(clear, clear * 1.3 + 0.12, length((SCREEN_UV - 0.5) * vec2(VIEWPORT_SIZE.x / VIEWPORT_SIZE.y, 1.0) * 2.0));
	}
	ALBEDO = sum * power * there * mix(0.45, 1.0, abs(dot(normalize(NORMAL), normalize(VIEW))));
	ALPHA = clamp(veil, 0.0, 0.85) * there;
}
