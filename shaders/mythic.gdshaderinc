// Mythic trails and kill effects, as light: black is nothing. The same functions draw them on a card (assets/ui/mythic.gdshader)
// and where somebody falls (mythic_kill). A trail in the air is a tube, and has patterns of its own (mythic_wake).

float m_hash(float n) {
	return fract(sin(n * 91.3458) * 47453.5453);
}

float m_noise(vec2 p) {
	vec2 i = floor(p);
	vec2 f = p - i;
	f = f * f * (3.0 - 2.0 * f);
	vec4 n = dot(i, vec2(1.0, 57.0)) + vec4(0.0, 1.0, 57.0, 58.0);
	n = fract(sin(n * 12.9898) * 43758.5453);
	return mix(mix(n.x, n.y, f.x), mix(n.z, n.w, f.x), f.y);
}

float m_cloud(vec2 p) {
	float sum = 0.0;
	float share = 0.5;
	for (int i = 0; i < 4; i++) {
		sum += share * m_noise(p);
		p = mat2(vec2(0.80, 0.60), vec2(-0.60, 0.80)) * p * 2.03 + 7.3;
		share *= 0.5;
	}
	return sum / 0.9375;
}

// 1 at zero, and gone to both sides of it. (Not with pow: under zero that is not defined.)
float m_bell(float x) {
	return exp(-x * x);
}

// How far `p` is from the line from `a` to `b`.
float m_line(vec2 p, vec2 a, vec2 b) {
	vec2 pa = p - a;
	vec2 ba = b - a;
	return length(pa - ba * clamp(dot(pa, ba) / max(dot(ba, ba), 1e-6), 0.0, 1.0));
}

// Something thin that burns: a sharp line of width `w` with light round it.
float m_burn(float d, float w) {
	return exp(-d * d / (w * w)) + 0.22 * w / (w + d * 2.2) * exp(-d * 2.6);
}

// A trail. `p.x`: how far behind the round (1 is half the width of the trail), `p.y` to either side of its way, -1 to 1.
vec3 mythic_trail(int style, vec2 p, float t, vec3 ink, vec3 hot) {
	vec3 sum = vec3(0.0);
	float far = max(p.x, 0.0);
	if (style == 1) { // Void Ribbon: three bands wound round a way that has nothing in it
		float wide = 0.08 + 0.56 * (1.0 - exp(-far * 0.42));
		for (int i = 0; i < 3; i++) {
			float a = far * 1.05 - t * 3.0 + float(i) * 2.0944;
			float near = 0.5 + 0.5 * cos(a); // 1 in front of the way, 0 behind it
			float slope = wide * 1.05 * cos(a);
			float d = abs(p.y - wide * sin(a)) / sqrt(1.0 + slope * slope);
			float w = mix(0.045, 0.15, near) * smoothstep(0.0, 0.8, far);
			float band = smoothstep(w, w * 0.72, d);
			float rim = band * smoothstep(w * 0.30, w * 0.92, d);
			vec3 c = mix(ink, hot, near * near);
			sum += c * (0.22 + 0.78 * near) * (band * 0.30 + rim * 1.25 + 0.20 * exp(-d * 8.0));
		}
		sum *= 1.0 - 0.94 * exp(-p.y * p.y / 0.0022); // the black core,
		sum += mix(ink, vec3(1.0), 0.45) * m_bell((abs(p.y) - 0.075) / 0.016) * (0.35 + 0.65 * exp(-far * 0.5)); // and its lips
	} else if (style == 2) { // Solar Gold Arc: a molten line that throws loops of itself
		float boil = m_cloud(vec2(far * 0.9 - t * 2.4, p.y * 2.2 + 4.0));
		float wide = 0.10 + 0.30 * (1.0 - exp(-far * 0.5));
		float d = abs(p.y + (boil - 0.5) * 0.34 * smoothstep(0.0, 2.0, far));
		sum += ink * exp(-d * d / (wide * wide)) * (0.25 + 1.15 * boil * boil);
		sum += hot * exp(-d * d / 0.0034) * 1.35;
		for (int i = 0; i < 4; i++) { // the loops
			float n = float(i);
			float c = fract(m_hash(n + 3.0) + t * 0.16 + n * 0.25) * 11.0 + 0.6;
			float r = 0.34 + 0.34 * m_hash(n + 9.0);
			float side = mod(n, 2.0) * 2.0 - 1.0;
			vec2 q = vec2(far - c, p.y * side) / vec2(r * 1.25, r);
			float ring = abs(length(q) - 1.0) * r;
			sum += mix(ink, hot, 0.55) * m_burn(ring, 0.022) * smoothstep(-0.05, 0.25, q.y) * (1.0 - smoothstep(8.0, 11.0, c)) * 0.95;
		}
	} else if (style == 3) { // Plasma Storm: forks of lightning that jump from place to place
		float jump = floor(t * 14.0);
		float wide = 0.16 + 0.44 * (1.0 - exp(-far * 0.6));
		sum += ink * exp(-p.y * p.y / (wide * wide * 0.55)) * (0.16 + 0.45 * m_cloud(vec2(far * 1.2 - t * 3.5, p.y * 3.0)));
		for (int i = 0; i < 4; i++) {
			float n = float(i) * 17.0 + jump * step(1.0, float(i)) + floor(t * 7.0) * step(float(i), 0.5);
			float y = (m_noise(vec2(far * 1.6 + n * 3.1, n)) - 0.5) * 1.5 + (m_noise(vec2(far * 5.5 + n * 7.7, n + 5.0)) - 0.5) * 0.5;
			float y_on = (m_noise(vec2((far + 0.05) * 1.6 + n * 3.1, n)) - 0.5) * 1.5 + (m_noise(vec2((far + 0.05) * 5.5 + n * 7.7, n + 5.0)) - 0.5) * 0.5;
			float slope = (y_on - y) * wide / 0.05;
			float d = abs(p.y - y * wide * 1.5) / sqrt(1.0 + slope * slope);
			float lit = i == 0 ? 1.0 : step(0.35, m_noise(vec2(far * 0.7 + n, n * 1.7)));
			sum += (mix(ink, hot, 0.75) * m_burn(d, i == 0 ? 0.030 : 0.017) + vec3(exp(-d * d / 0.00016)) * 0.55) * lit * (i == 0 ? 1.0 : 0.75);
		}
	} else { // Ember Wake: a white-hot line that goes out in red, and what flies off it
		float d = abs(p.y);
		float cool = exp(-far * 0.30);
		sum += mix(ink, hot, cool) * exp(-d * d / mix(0.0016, 0.0060, cool)) * (0.35 + 1.1 * cool);
		sum += ink * exp(-d * d / 0.050) * (0.10 + 0.55 * cool) * (0.5 + 0.8 * m_cloud(vec2(far * 1.4 - t * 2.0, p.y * 4.0)));
		for (int i = 0; i < 2; i++) { // sparks, one to a cell of the air behind
			float size = i == 0 ? 0.52 : 0.33;
			vec2 q = vec2(far + t * (i == 0 ? 0.9 : 1.5), p.y + float(i) * 0.13) / size;
			vec2 cell = floor(q);
			float h = m_hash(cell.x * 3.7 + cell.y * 41.3 + float(i) * 7.0);
			vec2 off = q - cell - 0.3 - 0.4 * vec2(m_hash(h * 71.0), m_hash(h * 37.0));
			off.x *= 0.55;
			float s = exp(-dot(off, off) / mix(0.0035, 0.011, h * h)) * step(0.42, h);
			s *= smoothstep(0.10 + 0.62 * (1.0 - exp(-far * 0.45)), 0.0, d) * smoothstep(0.2, 1.4, far) * (0.55 + 0.45 * sin(t * 9.0 + h * 60.0));
			sum += mix(ink, hot, h * 0.65 + 0.20 * cool) * s * 2.1;
		}
	}
	return sum;
}

// How large the hole of Void Dissolve is, `k` of the way through it.
float mythic_hole(float k) {
	return mix(0.30, 0.07, k * k * (3.0 - 2.0 * k)) * smoothstep(0.0, 0.12, k);
}

// A kill effect, `k` of the way through it (0 to 1). `p`: from its middle, 1 is its edge, up is +y.
vec3 mythic_kill(int style, vec2 p, float k, float t, vec3 ink, vec3 hot) {
	vec3 sum = vec3(0.0);
	float r = length(p);
	float a = atan(p.y, p.x);
	float fade = 1.0 - smoothstep(0.62, 1.0, k);
	if (style == 1) { // Void Dissolve: all of it is drawn into a point that was not there
		float in_ = k * k * (3.0 - 2.0 * k);
		for (int i = 0; i < 16; i++) {
			float n = float(i);
			float from = 0.42 + 0.52 * m_hash(n + 1.0);
			float off = from * (1.0 - in_ * (0.72 + 0.28 * m_hash(n + 5.0)));
			float turn = n * 2.39996 + in_ * (2.2 + 1.6 * m_hash(n + 9.0));
			vec2 head = vec2(cos(turn), sin(turn)) * off;
			vec2 tail = vec2(cos(turn - 0.34), sin(turn - 0.34)) * (off + 0.10 * (0.4 + in_));
			float d = m_line(p, head, tail);
			sum += mix(ink, hot, m_hash(n + 13.0)) * m_burn(d, 0.013 + 0.016 * m_hash(n + 21.0)) * 1.15;
		}
		float d = r - mythic_hole(k);
		sum *= smoothstep(-0.02, 0.03, d); // nothing comes out of it
		sum += mix(hot, vec3(1.0), 0.35) * exp(-d * d / 0.00045) * (0.75 + 0.25 * sin(a * 3.0 + t * 6.0));
		sum += ink * exp(-max(d, 0.0) * 7.0) * step(0.0, d) * 0.45;
	} else if (style == 2) { // Golden Ash: it comes apart in leaves of gold that go up
		float glow = exp(-dot(p * vec2(1.5, 1.0), p * vec2(1.5, 1.0)) * 4.5) * (1.0 - smoothstep(0.0, 0.55, k));
		sum += ink * glow * 0.55;
		for (int i = 0; i < 26; i++) {
			float n = float(i);
			float h = m_hash(n + 2.0);
			float up = pow(k, 0.75) * (0.45 + 0.95 * m_hash(n + 6.0));
			vec2 c = vec2((h - 0.5) * (0.80 + 0.5 * k) + sin(k * 5.0 + n * 1.7) * 0.09 * k, -0.62 + 0.95 * m_hash(n + 11.0) + up);
			float turn = n * 1.3 + k * (3.0 + 5.0 * h);
			vec2 q = mat2(vec2(cos(turn), sin(turn)), vec2(-sin(turn), cos(turn))) * (p - c);
			float flat_ = abs(cos(turn * 1.7 + n)); // a leaf seen from its edge is thin
			vec2 e = q / vec2(0.034 + 0.020 * h, (0.034 + 0.020 * h) * (0.25 + 0.75 * flat_));
			float leaf = smoothstep(1.0, 0.72, abs(e.x) + abs(e.y));
			sum += mix(ink, hot, flat_ * flat_) * (leaf * (0.45 + 0.9 * flat_) + 0.10 * exp(-dot(q, q) * 240.0));
		}
	} else { // Arc Pulse: a ring goes out, and what it was charged with runs along it
		float out_ = 1.0 - pow(1.0 - k, 3.0);
		float ring = 0.10 + 0.80 * out_;
		float jag = (m_noise(vec2(a * 5.0 + floor(t * 22.0) * 3.1, 2.0)) - 0.5) * 0.10 * (1.0 - k * 0.6);
		sum += mix(ink, hot, 0.6) * m_burn(abs(r - ring - jag * 0.35), 0.013) * 1.2;
		sum += hot * m_burn(abs(r - ring * 0.90 - jag), 0.009) * step(0.42, m_noise(vec2(a * 2.2 + floor(t * 16.0) * 1.7, 8.0))) * 0.9;
		sum += ink * exp(-abs(r - ring) * 9.0) * step(r, ring) * 0.30;
		for (int i = 0; i < 5; i++) { // sparks across it, only at the start
			float n = float(i);
			float turn = n * 1.2566 + m_hash(n + floor(t * 18.0)) * 0.7;
			vec2 dir = vec2(cos(turn), sin(turn));
			float along = dot(p, dir);
			float off = dot(p, vec2(-dir.y, dir.x)) - (m_noise(vec2(along * 13.0 + n * 9.0 + floor(t * 18.0), n)) - 0.5) * 0.16;
			sum += hot * m_burn(abs(off), 0.010) * smoothstep(0.0, 0.05, along) * smoothstep(ring, ring - 0.06, along) * (1.0 - smoothstep(0.05, 0.45, k));
		}
	}
	return sum * fade;
}
