// The five Mythic paints, in the room of the thing they are on: on weapons (weapon_skin.gdshader), on their pictures
// (scripts/ui/skin.gdshader), and Dark Matter on the Prestige Vault too (scripts/ui/case.gdshader).
// `p`: a place, `n`: where the surface looks there, `d`: where the eye looks, `px`: how wide a pixel is, all in units of the
// pattern; `t`: the seconds that move them. `broad`: how much broad light the picture bears before it turns pale: 1 on the
// interface's own stage, less under the sky of a map. What is thin and hot burns as bright in both.

struct Paint {
	vec3 col;
	vec3 shine; // the light it gives
	vec3 tilt;  // a relief: how far the normal leans, and where to
	float metal;
	float gloss; // (roughness)
};

vec3 grain(vec3 p) {
	p = fract(p * vec3(0.1031, 0.1030, 0.0973));
	p += dot(p, p.yxz + 33.33);
	return fract((p.xxy + p.yxx) * p.zyx);
}

// Noise for patterns that need a lot of it: the eight corners out of two hashes.
float soft(vec3 p) {
	vec3 i = floor(p);
	vec3 f = p - i;
	f = f * f * (3.0 - 2.0 * f);
	vec4 n = dot(i, vec3(1.0, 57.0, 113.0)) + vec4(0.0, 57.0, 113.0, 170.0);
	vec4 x = mix(fract(sin(n) * 43758.5453), fract(sin(n + 1.0) * 43758.5453), f.x);
	vec2 y = mix(x.xz, x.yw, f.y);
	return mix(y.x, y.y, f.z);
}

vec3 bent(vec3 p) {
	return vec3(soft(p), soft(p + 7.0), soft(p + 13.0)) - 0.5;
}

// Layers of it, each finer and turned, as far down as a pixel can show. Around 0.5.
float cloud(vec3 p, int layers, float px) {
	const mat3 TURN = mat3(vec3(0.0, 0.80, 0.60), vec3(-0.80, 0.36, -0.48), vec3(-0.60, -0.48, 0.64));
	float sum = 0.0;
	float share = 0.62;
	for (int i = 0; i < layers; i++) {
		sum += share * (1.0 - smoothstep(0.35, 0.9, px)) * (soft(p) - 0.5);
		p = TURN * p * 2.03 + 3.7;
		px *= 2.03;
		share *= 0.52;
	}
	return 0.5 + sum;
}

// How much of a pixel lies in a shape whose edge is `d` away (below 0: inside), and in a line `w` wide to each side of it:
// a thin one fades with distance, it never breaks up.
float inside(float d, float px) {
	return clamp(0.5 - d / px, 0.0, 1.0);
}

float line(float d, float w, float px) {
	return inside(d - w, px) - inside(d + w, px);
}

// The pieces of something broken: how far a place is from the nearest edge of its own, measured along the surface, and three
// random numbers of that piece. `away` leads from that edge into the piece. Where edges meet they melt into one another, the
// more the smaller `crisp`.
vec4 crack(vec3 p, vec3 stretch, float crisp, vec3 n, out vec3 away) {
	p *= stretch;
	vec3 cell = floor(p - 0.5);
	vec3 to[8];
	int mine = 0;
	for (int i = 0; i < 8; i++) {
		vec3 c = cell + vec3(float(i & 1), float(i >> 1 & 1), float(i >> 2));
		to[i] = c + 0.2 + 0.6 * grain(c + 3.1) - p;
		mine = dot(to[i], to[i]) < dot(to[mine], to[mine]) ? i : mine;
	}
	float sum = 0.0;
	away = vec3(0.0);
	for (int i = 0; i < 8; i++) {
		if (i != mine) {
			vec3 way = normalize(to[mine] - to[i]);
			float k = exp(crisp * dot(0.5 * (to[mine] + to[i]), way) / length(way * stretch));
			sum += k;
			away += k * normalize(way * stretch);
		}
	}
	away /= sum;
	float far = max(-log(sum) / crisp, 0.0) / max(length(away - n * dot(away, n)), 0.12);
	return vec4(far, grain(cell + vec3(float(mine & 1), float(mine >> 1 & 1), float(mine >> 2)) + 3.1));
}

// ---------- Dark Matter

// Stars on the way of a ray, one to a cell of the room it goes through: each has a place in the depth, so the near ones
// pass the far ones as the weapon turns. The large ones glint.
vec3 stars(vec3 p, vec3 d, float px, float t) {
	if (px > 0.3) {
		return vec3(0.0); // too far off to see any
	}
	vec3 cell = floor(p);
	vec3 way = sign(d);
	vec3 each = 1.0 / max(abs(d), vec3(0.0001));
	vec3 wall = (way * (cell - p + 0.5) + 0.5) * each;
	vec3 u = normalize(cross(d, vec3(0.0, 1.0, 0.001)));
	vec3 v = cross(d, u);
	vec3 sum = vec3(0.0);
	for (int i = 0; i < 6; i++) {
		vec3 h = grain(cell + 17.3);
		vec3 off = cell + 0.2 + 0.6 * h.yzx - p;
		float deep = dot(off, d);
		off -= d * deep;
		float r = length(off);
		float big = 0.007 + 0.030 * pow(h.x, 8.0);
		float wide = max(big, px * 0.7); // never smaller than a pixel, only fainter
		float s = exp(-r * r / (wide * wide)) * big * big / (wide * wide);
		if (h.x > 0.80) {
			vec2 a = vec2(abs(dot(off, u)), abs(dot(off, v)));
			float thin = max(big * 0.22, px * 0.6);
			s += 0.12 * big / thin * (exp(-a.x / thin - a.y / (big * 3.2)) + exp(-a.y / thin - a.x / (big * 3.2))) + 0.05 * exp(-r / (big * 2.6));
		}
		s *= step(0.0, deep) * exp(-0.20 * deep) * (1.0 - smoothstep(0.07, 0.20, r)); // (none reaches the wall of its cell)
		s *= step(0.18, h.y) * (0.30 + 0.70 * fract(h.z * 5.7)) * (0.60 + 0.40 * sin(t * (0.8 + 2.6 * h.z) + h.y * 40.0));
		sum += s * mix(mix(vec3(0.45, 0.66, 1.0), vec3(1.0, 0.72, 0.42), h.z), vec3(1.0, 0.28, 0.86), step(0.80, fract(h.y * 7.3)));
		vec3 next = step(wall.xyz, wall.yzx) * step(wall.xyz, wall.zxy);
		wall += next * each;
		cell += next * way;
	}
	return sum;
}

// A sky inside the thing: gas that winds round `core` and burns where it is thickest, rifts where it tears, nothing at all
// between, and stars behind. In the core is a hole (`rim`: half its width, 0 for none), and round it a disc that burns as it
// falls in; `hollow` is 1 where that hole is seen.
vec3 dark_matter(vec3 p, vec3 d, float px, float t, vec3 core, float rim, float broad, out float hollow) {
	hollow = 0.0;
	vec3 q = p + d * 0.20 - core;
	float a = 1.9 / (0.45 + length(q.yz)) - t * 0.035;
	q.yz = mat2(vec2(cos(a), sin(a)), vec2(-sin(a), cos(a))) * q.yz;
	vec3 drift = vec3(sin(t * 0.071), cos(t * 0.093), sin(t * 0.053 + 1.7)) * 1.4;
	vec3 w = vec3(cloud(q * 1.1 + drift, 3, px), cloud(q * 1.1 - drift.yzx + 11.3, 3, px), cloud(q * 1.1 + drift.zxy + 27.1, 3, px)) - 0.5;
	float gas = cloud(q * 1.35 + w * 3.4 + 5.0, 5, px);
	float far = cloud((q + d * 0.9) * 0.8 + w * 1.1 + 41.0, 4, px);
	float pocket = smoothstep(0.56, 0.38, cloud(q * 0.75 + w * 0.8 - drift.zxy * 0.5 + 63.0, 2, px));

	float thick = clamp((gas - 0.41 + (far - 0.5) * 0.45) * 2.0, 0.0, 1.0) * (1.0 - 0.92 * pocket);
	vec3 col = vec3(0.0010, 0.0006, 0.005) + vec3(0.006, 0.010, 0.10) * smoothstep(0.46, 0.78, far) * (1.0 - pocket); // far in, blue
	col = mix(col, vec3(0.020, 0.010, 0.17), smoothstep(0.04, 0.30, thick));
	col = mix(col, vec3(0.19, 0.014, 0.80), smoothstep(0.26, 0.58, thick));
	col = mix(col, vec3(1.05, 0.040, 0.50), smoothstep(0.52, 0.80, thick));
	col = mix(col, vec3(2.0, 0.62, 0.10), smoothstep(0.76, 1.05, thick) * smoothstep(0.42, 0.58, soft(q * 9.0 + w * 14.0)));
	col *= broad;
	float tear = abs(gas - 0.5);
	float hot = smoothstep(-0.02, 0.18, w.x) * (0.62 + 0.38 * sin(w.z * 19.0 - t * 1.3)); // not all of them burn, and it runs along them
	col += vec3(0.80, 0.03, 0.55) * exp(-tear * 30.0) * hot * 0.40 * sqrt(broad);
	col += mix(vec3(1.0, 0.05, 0.50), vec3(1.0, 0.42, 0.06), smoothstep(0.10, 0.65, hot)) * (1.0 - smoothstep(0.0, 0.013 + px * 0.6, tear)) * hot * mix(1.6, 3.4, broad);
	col += (stars(p * 2.6, d, px * 2.6, t) * 9.0 + stars(p * 6.3 + 31.0, d, px * 6.3, t) * 4.5) * (1.0 - 0.8 * thick);
	if (rim <= 0.0) {
		return col;
	}

	const vec3 AXIS = vec3(0.318, 0.936, 0.150); // of the disc
	vec3 to = core - p;
	float mid = dot(to, d);
	float r = length(to - d * mid);
	float lies = dot(d, AXIS);
	float hit = dot(to, AXIS) / (abs(lies) < 0.05 ? 0.05 : lies);
	vec3 x = d * hit - to;
	float rr = length(x);
	float turned = atan(dot(x, normalize(cross(AXIS, vec3(1.0, 0.0, 0.0)))), x.x);
	float disc = smoothstep(rim * 1.02, rim * 1.35, rr) * exp(-max(rr - rim * 1.35, 0.0) / (rim * 0.57));
	disc *= 0.62 + 0.38 * sin(turned * 2.0 + log(max(rr, 0.01)) * 9.0 + t * 1.6);
	disc *= (0.65 + 0.7 * soft(vec3(rr * 9.0 / rim, cos(turned) * 1.5 + 5.0, sin(turned) * 1.5 + t * 0.2))) * (1.0 + 0.55 * cos(turned - 1.9)); // (brighter where it comes at us)
	float clear = smoothstep(rim * 0.92, rim * 1.08, r);
	hollow = 1.0 - clear;
	float halo = (r - rim * 1.04) / max(rim * 0.057, fwidth(r) * 0.6); // (not px, which is huge on a step seen from its edge)
	float ring = exp(-halo * halo) + 0.20 * exp(-max(r - rim, 0.0) / (rim * 0.4)) * step(rim, r);
	col *= clear * (1.0 - 0.6 * clamp(disc, 0.0, 1.0));
	col += ring * mix(vec3(2.4, 1.2, 0.42), vec3(0.75, 0.04, 0.60), smoothstep(rim, rim * 1.33, r)) * mix(0.7, 1.0, broad);
	return col + disc * max(step(hit, mid), clear) * mix(vec3(3.0, 1.55, 0.50), vec3(1.3, 0.10, 0.30), smoothstep(rim * 1.2, rim * 2.6, rr)) * mix(0.35, 1.0, broad);
}

// ---------- Kintsugi Azulejo: painted tiles, broken, and mended with gold that is still warm

// How far a place is from the edge of a leaf that grows out of the middle, `far` long and `wide` to each side.
float leaf(float r, float turned, float far, float wide) {
	return r < far ? r * abs(sin(turned)) - wide * sin(3.1416 * pow(r / far, 0.8)) : r - far + wide * 0.2;
}

Paint kintsugi(vec3 p, vec3 n, float px, float t, vec3 glaze, vec3 ink, float broad) {
	vec3 bend = bent(p * 1.3) * 0.9;
	vec3 away;
	vec3 off;
	vec4 s = crack(p + bend, vec3(0.95, 1.15, 0.72), 40.0, n, away);
	vec4 f = crack(p + bend * 1.4 + 5.0, vec3(2.4, 2.8, 2.0), 60.0, n, off); // a finer net of them, in some of the pieces
	float brush = soft(p * 14.0);

	// the tile: a flower of four large and four small leaves, a rose in a ring where four tiles meet
	const float TILE = 2.3;
	const float QUARTER = 1.5708;
	vec3 m = abs(n);
	vec2 q = (m.x > max(m.y, m.z) ? p.zy : (m.y > m.z ? p.zx : p.xy)) * TILE + (s.yz - 0.5) * 0.3; // (no piece sits quite where it was)
	vec2 c = (fract(q) - 0.5) * 2.0;
	vec2 g = 1.0 - abs(c);
	float e = px * TILE * 2.0;
	float r = length(c);
	float turned = atan(c.y, c.x);
	float far = length(g);
	float pen = 0.016 + 0.020 * brush;
	float across = mod(turned, QUARTER) - QUARTER * 0.5;
	float large = leaf(r, across, 0.98, 0.20);
	float small = leaf(r, mod(turned + QUARTER * 0.5, QUARTER) - QUARTER * 0.5, 0.66, 0.13);
	float rose = leaf(far, mod(atan(g.y, g.x), QUARTER * 0.5) - QUARTER * 0.25, 0.40, 0.085);
	float band = abs(far - 0.56) - 0.055;
	float wash = max(inside(large, e) * (0.95 - 0.70 * smoothstep(0.15, 0.95, r)), inside(small, e) * (0.95 - 0.55 * smoothstep(0.05, 0.60, r)));
	wash = max(wash, max(inside(rose, e) * 0.95, inside(band, e) * 0.62)) * (0.70 + 0.45 * soft(p * 5.0 + 3.0)); // (it ran in the kiln)
	float drawn = max(line(large, pen, e), max(line(small, pen, e), line(band, pen, e)));
	drawn = max(drawn, line(abs(across) * r, 0.008, e) * step(r, 0.72)) * (1.0 - inside(r - 0.13, e)) * (0.75 + 0.25 * brush);
	float gap = line(min(g.x, g.y), 0.012, e);
	vec3 col = glaze * (0.93 + 0.09 * s.w);
	col = mix(col, mix(ink, vec3(0.03, 0.12, 0.50), 0.45), clamp(wash, 0.0, 1.0));
	col = mix(col, ink * 0.30, drawn);
	col = mix(col, vec3(0.78, 0.40, 0.05), max(inside(r - 0.10, e), inside(far - 0.075, e)));
	col = mix(col, vec3(0.42, 0.39, 0.33), gap * 0.6);

	// the gold: a bead that lies on the glaze, wider where its ways meet
	float w = 0.007 + 0.013 * soft(p * 2.6 + 5.0);
	float bead = line(s.x, w, px);
	float gold = max(bead, line(f.x, 0.005, px) * step(0.55, s.z));
	float round = min(s.x / w, 1.0) * bead;
	float breath = pow(0.5 + 0.5 * sin(t * 0.9 - (soft(p * 0.9 + 21.0) * 9.0 + p.z * 0.8)), 3.0);
	col *= 1.0 - 0.45 * line(s.x - w * 1.5, w * 0.5, px) * (1.0 - gold);
	Paint o;
	o.col = mix(col * mix(0.72, 1.0, broad), mix(vec3(0.42, 0.18, 0.018), vec3(1.0, 0.62, 0.17), broad) * (0.85 + 0.30 * brush), gold);
	o.shine = vec3(1.0, 0.36, 0.035) * (gold * (0.07 + 1.5 * breath * (1.0 - 0.6 * round)) + 0.16 * breath * exp(-s.x * 22.0)) * mix(0.55, 1.0, broad);
	o.tilt = away * 1.1 * round * (1.0 - smoothstep(w * 0.7, w * 2.0, px)) + (s.yzw - 0.5) * 0.10 * (1.0 - gold);
	o.metal = gold;
	o.gloss = mix(0.10 + gap * 0.4, 0.20, gold);
	return o;
}

// ---------- Reactive Core: brushed plates over something that heats up with every kill

// Cool to 2 kills, amber at 3, crimson at 5, white and violet from 10.
vec3 heat(float kills) {
	vec3 c = mix(vec3(0.02, 0.62, 1.0), vec3(1.0, 0.34, 0.015), smoothstep(2.0, 3.0, kills));
	c = mix(c, vec3(1.0, 0.018, 0.030), smoothstep(4.0, 5.0, kills));
	return mix(c, vec3(0.70, 0.42, 1.0), smoothstep(9.0, 10.0, kills));
}

Paint reactive(vec3 p, vec3 n, float px, float t, vec3 steel, float kills, float broad) {
	float force = clamp(kills / 10.0, 0.0, 1.0);
	float plasma = smoothstep(9.0, 10.0, kills);
	vec3 burn = heat(kills);
	vec3 bend = bent(p * 0.9);
	vec3 away;
	vec4 s = crack(p + bend * 0.7, vec3(1.5, 1.9, 0.60), 60.0, n, away);
	float brush = (soft(p * vec3(60.0, 60.0, 2.4)) - 0.5) * (1.0 - smoothstep(0.004, 0.020, px)) + (soft(p * vec3(18.0, 18.0, 0.9)) - 0.5) * 0.7;
	float beat = 0.60 + 0.40 * sin(p.z * 2.6 + s.w * 6.28 + t * (1.4 + 4.0 * force));

	// the seams, and from them fine veins that reach further into the plates the hotter it gets
	float w = 0.006 + 0.006 * force;
	float seam = line(s.x, w, px);
	vec3 k = p * vec3(2.3, 2.3, 1.5) + bend * 1.5 + 9.0;
	float v = cloud(k, 3, px * 2.3) - 0.5;
	float d = abs(v) / max(length(vec2(dFdx(v), dFdy(v))) / px, 0.12);
	float reach = smoothstep(0.0, 0.35, force * 1.4 - s.x * 2.6 - 0.35 * s.z);
	float vein = line(d, 0.003 + 0.004 * force, px) * reach;
	float near = exp(-s.x * mix(26.0, 13.0, force)) + 0.45 * exp(-d * mix(40.0, 22.0, force)) * reach;
	float run = pow(0.5 + 0.5 * sin(p.z * 1.7 - t * (0.9 + 2.2 * force) + s.w * 9.0), 6.0); // what runs along them
	Paint o;
	o.col = steel * (0.72 + 0.35 * s.y + 0.55 * brush) * mix(0.55, 1.0, broad);
	o.col = mix(o.col, vec3(0.010), max(line(s.x, w * 1.9, px), vein * 0.7));
	o.col = mix(o.col, o.col * (0.3 + burn * burn * 1.5), clamp(near, 0.0, 1.0) * (0.25 + 0.6 * force)); // the steel takes the colour of the heat
	o.shine = burn * (seam * (1.0 + 1.3 * force) + vein * (0.6 + 1.2 * force)) * beat;
	o.shine += mix(burn * burn, vec3(0.30, 0.05, 1.0), plasma) * near * (0.05 + 0.40 * force) * beat * mix(0.55, 1.0, broad);
	o.shine += mix(burn, vec3(1.0), 0.5) * line(s.x, w * 0.45, px) * (run * (0.5 + 2.6 * force) + force * force * 1.6);
	if (plasma > 0.0) { // arcs over the plates
		float b = soft(k * 1.1 + vec3(0.0, t * 0.9, t * 1.7)) * 0.65 + soft(k * 2.9 - vec3(t * 2.1, 0.0, t * 1.2)) * 0.35 - 0.5;
		float bolt = abs(b) / max(length(vec2(dFdx(b), dFdy(b))) / px, 0.2);
		float here = plasma * smoothstep(0.50, 0.66, soft(p * 1.6 + vec3(0.0, 0.0, floor(t * 7.0) * 3.7)));
		o.shine += (vec3(0.62, 0.44, 1.0) * line(bolt, 0.004, px) * 3.4 + vec3(0.30, 0.06, 1.0) * 0.30 * exp(-bolt * 30.0)) * here;
	}
	o.tilt = away * -0.9 * (1.0 - smoothstep(w, w * 3.0, s.x)) * (1.0 - smoothstep(w, w * 3.0, px));
	o.metal = 0.95;
	o.gloss = 0.34 + brush * 0.22;
	return o;
}

// ---------- Liquid Damascus: black steel and gold folded over each other, still running

// Its relief goes up and down with `h`, the height in the folds: `tilt.x` is how far, the way is for the caller to find.
Paint damascus(vec3 p, float px, float turn, float t, vec3 steel, vec3 foil, float broad, out float h) {
	vec3 q = p * vec3(1.0, 1.0, 0.55);
	vec3 drift = vec3(0.0, sin(t * 0.11) * 0.30, -t * 0.030);
	float w = cloud(q * 0.8 + drift, 2, px) - 0.5;
	h = (cloud(q * 1.25 + w * 2.4 - drift * 1.4 + 19.0, 3, px * 1.25) + w * 0.8) * 20.0 + p.y * 1.8 + t * 0.14;
	float e = max(fwidth(h), 0.001);
	float f = fract(h);
	vec3 mine = grain(vec3(floor(h), 1.0, 5.0)); // each fold has its tone, and a width of gold or none
	float tone = mix(mine.x, grain(vec3(floor(h) + 1.0, 1.0, 5.0)).x, smoothstep(1.0 - max(e, 0.12), 1.0, f));
	float wide = mix(0.04, 0.28, mine.y * mine.y) * step(0.55, mine.z);
	float even = smoothstep(0.45, 1.2, e); // too fine to tell apart: the mean of all
	const float EACH = 9.0; // and is beaten out of so many layers, a few of them gold leaf
	float k = fract(h * EACH);
	vec3 leaf_ = grain(vec3(floor(h * EACH), 2.0, 9.0));
	float ek = e * EACH;
	float blur = smoothstep(0.35, 1.1, ek);
	float foil_ = mix(line(k - 0.5, 0.20 + 0.18 * leaf_.y, ek) * step(0.82, leaf_.x), 0.04, blur);
	float layer = mix(leaf_.z * (1.0 - 0.75 * line(min(k, 1.0 - k), 0.10, ek)), 0.45, blur);
	float gold = max(mix(line(f - 0.5, wide, e), 0.13, even), foil_);
	float glint = pow(0.5 + 0.5 * sin(p.z * 1.5 + w * 7.0 + turn * 5.0 - t * 0.8), 16.0);
	Paint o;
	o.col = steel * (0.25 + 2.2 * tone * tone + 3.4 * layer * layer * (0.35 + tone)) + vec3(0.11, 0.115, 0.13) * pow(layer, 4.0) * (0.4 + tone);
	o.col = mix(o.col, mix(vec3(0.44, 0.20, 0.022), foil, broad) * (0.80 + 0.35 * layer), gold);
	o.shine = mix(vec3(0.10, 0.11, 0.13) * layer * tone, vec3(1.0, 0.50, 0.10), gold) * (0.02 + 0.75 * glint) * mix(0.6, 1.0, broad);
	o.tilt = vec3(clamp((f - 0.5) / max(wide, 0.03), -1.0, 1.0) * step(abs(f - 0.5), wide) * (1.0 - smoothstep(0.15, 0.50, e)) * 0.42 + (k - 0.5) * 0.30 * (1.0 - blur), 0.0, 0.0);
	o.metal = 1.0;
	o.gloss = mix(0.40 - 0.16 * layer, 0.17, gold);
	return o;
}

// ---------- Prismatic Titanium: a film of light on polished metal, and flakes of it that catch the eye

Paint prismatic(vec3 p, vec3 d, float px, float turn, float t, vec3 chrome, float broad) {
	const vec3 HUES[5] = vec3[](vec3(1.0, 0.60, 0.22), vec3(0.98, 0.16, 0.42), vec3(0.42, 0.10, 0.95), vec3(0.05, 0.32, 1.0), vec3(0.05, 0.78, 0.72));
	float w = cloud(p * vec3(0.8, 0.8, 0.34) + vec3(0.0, 0.0, -t * 0.028), 3, px);
	float x = turn + (w - 0.5) * 2.0 + (cloud(p * vec3(1.6, 1.6, 0.6) + w * 2.2 + 17.0, 2, px) - 0.5) * 0.9 + p.z * 0.17 + p.y * 0.16 - t * 0.016;
	vec3 film = vec3(0.0);
	for (int i = 0; i < 5; i++) {
		film += HUES[i] * (1.0 - smoothstep(0.0, 1.0, abs(mod(x * 5.0 - float(i) + 2.5, 5.0) - 2.5)));
	}
	float brush = (soft(p * vec3(70.0, 70.0, 2.0)) - 0.5) * (1.0 - smoothstep(0.004, 0.020, px));
	const float FLAKE = 30.0;
	vec3 h = grain(floor(p * FLAKE) + 0.5);
	float flash = inside(length(fract(p * FLAKE) - 0.3 - 0.4 * h) - 0.06 - 0.16 * h.x, px * FLAKE) * (1.0 - smoothstep(0.5, 1.4, px * FLAKE));
	flash *= pow(clamp(dot(normalize(h - 0.5), d), 0.0, 1.0), 14.0);
	float wave = pow(0.5 + 0.5 * sin(p.z * 0.95 + p.y * 0.7 - t * 0.85 + w * 5.0), 18.0);
	Paint o;
	o.col = mix(chrome, film, mix(0.96, 0.86, broad)) * (1.0 + brush * 0.3) * mix(0.02, 1.0, broad);
	o.shine = film * (0.06 + 0.45 * wave) * mix(0.45, 1.0, broad) + mix(film, vec3(1.0), 0.5) * flash * (1.6 + 3.0 * wave) + film.brg * pow(turn, 5.0) * 0.45 * broad;
	o.tilt = vec3(0.0);
	o.metal = 1.0;
	o.gloss = 0.15 + brush * 0.1;
	return o;
}
