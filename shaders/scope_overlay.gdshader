shader_type canvas_item;
// The picture through a rifle's optic: black tube, the soft edge of the eye box, and a heavy thick-post mil-dot
// reticle. Nothing here blurs or recolours the world: the image at range stays clean.
uniform float open = 0.0;          // 0 = not scoped, 1 = fully in
uniform float pre = 0.0;           // darkening as the rifle comes to the eye
uniform vec2 lens = vec2(0.0);     // where the tube's opening sits (parallax, sway), in lens radii
uniform vec2 aim = vec2(0.0);      // where the reticle sits (breathing), in lens radii
uniform float radius = 0.46;       // lens radius as a share of the screen height
uniform int style = 0;
uniform float posts = 0.009;       // half thickness of the heavy posts, in lens radii
uniform int dots = 4;
uniform vec3 tint : source_color = vec3(0.9, 0.95, 1.0);
uniform float edge = 0.88;         // where the eye-box shadow begins
uniform int kind = 0;              // the player's choice: 0 heavy mil-dot, 1 fine cross, 2 chevron, 3 German post,
                                   // and the Mythic ones: 4 void halo, 5 sovereign gold, 6 pulse rangefinder
uniform vec3 burn = vec3(1.0);     // what a Mythic one is drawn in,
uniform vec3 hot = vec3(1.0);      // and the parts of it that shine
uniform float moving = 1.0;        // 0 = reduce motion: no pulse
uniform float drops[4];            // the bullet's fall at 100, 200, 300 and 400 m, in lens radii below the centre
uniform float breath = 1.0;        // air left, 0 to 1 (shown as an arc on the rim while it is not full)
uniform float strain = 0.0;        // 1 while getting the breath back
uniform float thermal_capable = 0.0; // 1 on M95 .50: segmented thermal loading ring + subtle cool glass wash
uniform float thermal = 0.0;       // 0..1 charge while holding still scoped

float seg(vec2 p, vec2 a, vec2 b, float w) {
	vec2 pa = p - a, ba = b - a;
	float h = clamp(dot(pa, ba) / dot(ba, ba), 0.0, 1.0);
	return length(pa - ba * h) - w;
}
float aa(float d, float px) { return 1.0 - smoothstep(-px, px, d); }

// the three heavy bars every pattern but the fine cross keeps: they find the eye fast against any background
float bars(vec2 p, float px, float gap, float w, bool bottom) {
	float ink = aa(max(gap - abs(p.x), abs(p.y) - w * (1.0 + smoothstep(gap, gap + 0.5, abs(p.x)) * 0.9)), px);
	if (bottom) {
		ink = max(ink, aa(max(gap - p.y, abs(p.x) - w * (1.0 + smoothstep(gap, gap + 0.5, p.y) * 0.9)), px));
	}
	return ink;
}

// a fine cross right across the glass with range ticks every mil, thicker out at the edge
float cross_reticle(vec2 p, float px) {
	float fine = 0.0016;
	float ink = 0.0;
	vec2 a = abs(p);
	float w = fine + (posts * 0.55 - fine) * smoothstep(0.52, 0.56, max(a.x, a.y));
	float d = min(max(abs(p.y) - w, 0.012 - a.x), max(abs(p.x) - w, 0.012 - a.y));
	ink = max(ink, aa(d, px) * step(max(a.x, a.y), 0.97));
	for (int i = 1; i <= 8; i++) {
		float o = 0.06 * float(i);
		float l = (i % 2 == 0) ? 0.022 : 0.011;
		float t = min(max(abs(a.x - o) - fine, a.y - l), max(abs(a.y - o) - fine, a.x - l));
		ink = max(ink, aa(t, px));
	}
	ink = max(ink, aa(length(p) - 0.0024, px));
	return ink;
}

// a chevron whose point is the aim, with a rung where the bullet has fallen to at each range
float chevron_reticle(vec2 p, float px) {
	float fine = 0.0019;
	float ink = bars(p, px, 0.34, posts, true);
	ink = max(ink, aa(min(seg(p, vec2(0.0), vec2(-0.040, 0.057), fine * 1.5), seg(p, vec2(0.0), vec2(0.040, 0.057), fine * 1.5)), px));
	for (int i = 0; i < 4; i++) {
		float y = drops[i];
		float half_w = 0.7 * y + 0.020 - 0.003 * float(i);
		ink = max(ink, aa(seg(p, vec2(-half_w, y), vec2(half_w, y), fine * 0.8), px));
	}
	ink = max(ink, aa(min(seg(p, vec2(-0.34, 0.0), vec2(-0.07, 0.0), fine), seg(p, vec2(0.07, 0.0), vec2(0.34, 0.0), fine)), px));
	return ink;
}

// the German post: a thick pointed post up to the aim and two bars level with its tip
float post_reticle(vec2 p, float px) {
	float w = posts * 1.5;
	float ink = aa(max(0.16 - abs(p.x), abs(p.y) - w), px);
	ink = max(ink, aa(max(abs(p.x) - min(w, p.y * 0.55), -p.y), px));
	ink = max(ink, aa(min(seg(p, vec2(-0.16, 0.0), vec2(-0.03, 0.0), 0.0015), seg(p, vec2(0.03, 0.0), vec2(0.16, 0.0), 0.0015)), px));
	return ink;
}

float reticle(vec2 p, float px) {
	if (kind == 1) { return cross_reticle(p, px); }
	if (kind == 2) { return chevron_reticle(p, px); }
	if (kind == 3) { return post_reticle(p, px); }
	float ink = 0.0;
	float gap = style == 1 ? 0.30 : 0.34;      // where the heavy posts stop
	float fine = style == 1 ? 0.0024 : 0.0017;
	// heavy posts: left, right, bottom, tapered at the tip
	for (int i = 0; i < 3; i++) {
		vec2 dir = i == 0 ? vec2(-1.0, 0.0) : (i == 1 ? vec2(1.0, 0.0) : vec2(0.0, 1.0));
		vec2 q = vec2(dot(p, dir), dot(p, vec2(-dir.y, dir.x)));
		float w = posts * (1.0 + smoothstep(gap, gap + 0.5, q.x) * 0.9);
		float tip = style == 3 ? abs(q.y) - (q.x - gap) * 0.9 : -1.0;     // the scout's posts end in a point
		float d = max(max(gap - q.x, abs(q.y) - w), tip);
		ink = max(ink, aa(d, px));
	}
	// fine wires through the middle, open at the very centre
	float open_c = style == 2 ? 0.030 : 0.012;
	float wires = min(seg(p, vec2(-gap, 0.0), vec2(-open_c, 0.0), fine), seg(p, vec2(open_c, 0.0), vec2(gap, 0.0), fine));
	wires = min(wires, min(seg(p, vec2(0.0, open_c), vec2(0.0, gap), fine), seg(p, vec2(0.0, -0.62), vec2(0.0, -open_c), fine)));
	ink = max(ink, aa(wires, px));
	// mil marks along the wires
	float step_ = (gap - 0.04) / float(dots + 1);
	for (int i = 1; i <= dots; i++) {
		float o = step_ * float(i) + 0.02;
		float d;
		if (style == 1) {          // the heavy rifle: hash marks, longer every second one
			float l = (i % 2 == 0) ? 0.020 : 0.012;
			d = min(min(seg(p, vec2(o, -l), vec2(o, l), fine), seg(p, vec2(-o, -l), vec2(-o, l), fine)),
				min(seg(p, vec2(-l, o), vec2(l, o), fine), seg(p, vec2(-l, -o), vec2(l, -o), fine)));
		} else {
			float r = style == 2 ? 0.0052 : 0.0064;
			d = min(min(length(p - vec2(o, 0.0)), length(p + vec2(o, 0.0))), min(length(p - vec2(0.0, o)), length(p + vec2(0.0, o)))) - r;
		}
		ink = max(ink, aa(d, px));
	}
	if (style == 0) {              // Kairos: a small centre cross and a chronometer scale round the rim
		ink = max(ink, aa(min(seg(p, vec2(-0.006, 0.0), vec2(0.006, 0.0), fine * 0.8), seg(p, vec2(0.0, -0.006), vec2(0.0, 0.006), fine * 0.8)), px));
		float a = atan(p.y, p.x);
		float r = length(p);
		float t = abs(fract(a / 6.2831853 * 60.0) - 0.5);
		float major = step(abs(fract(a / 6.2831853 * 12.0) - 0.5), 0.1);
		float len = mix(0.018, 0.04, major);
		float band = max(r - 0.80, (0.80 - len) - r);
		ink = max(ink, aa(max(band, (0.5 - t) * r * 0.105 - 0.0017 - 0.0012 * major), px) * 0.75);
	} else if (style == 1) {       // Tormenta: a holdover ladder under the centre
		for (int i = 1; i <= 4; i++) {
			float y = 0.045 * float(i) + 0.30 * 0.0;
			float l = 0.05 - 0.008 * float(i);
			ink = max(ink, aa(seg(p, vec2(-l, y * 1.35), vec2(l, y * 1.35), fine), px) * step(y * 1.35, gap - 0.02));
		}
		ink = max(ink, aa(abs(length(p) - 0.006) - fine * 0.7, px));
	} else if (style == 2) {       // Velox: an open ring to drop on a moving target fast
		ink = max(ink, aa(abs(length(p) - 0.030) - fine * 1.2, px));
		ink = max(ink, aa(length(p) - 0.0028, px));
	} else {                       // Pilum: a chevron under the crossing
		float d = min(seg(p, vec2(0.0, 0.004), vec2(-0.016, 0.026), fine * 1.3), seg(p, vec2(0.0, 0.004), vec2(0.016, 0.026), fine * 1.3));
		ink = max(ink, aa(d, px));
		ink = max(ink, aa(seg(p, vec2(-0.010, 0.0), vec2(0.010, 0.0), fine), px));
	}
	return ink;
}

float arc(vec2 p, float r, float mid, float half_open, float w) { // a piece of a ring, in degrees, 0 to the right, down is +
	float a = abs(mod(degrees(atan(p.y, p.x)) - mid + 540.0, 360.0) - 180.0);
	vec2 tip = vec2(cos(radians(half_open)), sin(radians(half_open))) * r;
	vec2 q = vec2(cos(radians(a)), sin(radians(a))) * length(p);
	return (a < half_open ? abs(length(p) - r) : length(q - tip)) - w;
}
float diamond(vec2 p, float big, float w) {
	return abs(abs(p.x) + abs(p.y) - big) * 0.7071 - w;
}

// The Mythic ones, as PageLoadout draws them on their cards. x: how far from its lines, y: from those that shine.
vec2 mythic_reticle(vec2 p) {
	vec2 a = abs(p);
	float fine = 0.0018;
	float d = 9.0;
	float h = 9.0;
	if (kind == 4) {               // Void Halo: a ring in three pieces with a brighter one outside, open at the very middle
		for (int i = 0; i < 3; i++) {
			d = min(d, arc(p, 0.150, float(i) * 120.0 - 30.0, 50.0, fine * 1.5));
			h = min(h, arc(p, 0.176, float(i) * 120.0 - 30.0, 30.0, fine * 0.9));
		}
		d = min(d, min(seg(vec2(a.x, p.y), vec2(0.215, 0.0), vec2(0.42, 0.0), fine), seg(p, vec2(0.0, 0.215), vec2(0.0, 0.42), fine)));
		for (int i = 0; i < 3; i++) {
			h = min(h, length(p - vec2(0.0, 0.255 + 0.055 * float(i))) - 0.0050);
		}
		h = min(h, length(p) - 0.0050);
	} else if (kind == 5) {        // Sovereign Gold: a fine cross set with diamonds, one round the aim
		vec2 q = a.x > a.y ? a : a.yx;
		d = min(seg(q, vec2(0.045, 0.0), vec2(0.97, 0.0), fine * 0.8), seg(q, vec2(0.56, 0.0), vec2(0.97, 0.0), posts * 0.55));
		for (int i = 1; i < 4; i++) {
			h = min(h, (abs(q.x - 0.12 * float(i)) + q.y - 0.0105) * 0.7071);
		}
		h = min(h, min(diamond(p, 0.036, fine * 0.9), length(p) - 0.0042));
	} else {                       // Pulse Rangefinder: brackets to either side, rungs where the round has fallen to
		vec2 q = vec2(a.x, p.y);
		h = arc(q, 0.100, 0.0, 42.0, fine * 1.4);
		d = min(arc(q, 0.205, 0.0, 26.0, fine), seg(q, vec2(0.245, 0.0), vec2(0.42, 0.0), fine));
		for (int i = -2; i <= 2; i++) {
			float t = radians(float(i) * 13.0);
			d = min(d, seg(q, vec2(cos(t), sin(t)) * 0.205, vec2(cos(t), sin(t)) * (i % 2 == 0 ? 0.225 : 0.215), fine * 0.8));
		}
		for (int i = 0; i < 4; i++) {
			float w = 0.030 + 0.012 * float(3 - i);
			d = min(d, seg(p, vec2(-w, max(drops[i], 0.02 * float(i + 1))), vec2(w, max(drops[i], 0.02 * float(i + 1))), fine * 0.8));
		}
		h = min(h, length(p) - 0.0044);
	}
	return vec2(d, h);
}

void fragment() {
	vec2 res = 1.0 / SCREEN_PIXEL_SIZE;
	vec2 p = (FRAGCOORD.xy - res * 0.5) / (res.y * radius);     // lens radii from the screen centre
	float px = 1.0 / (res.y * radius);
	float grow = mix(1.35, 1.0, open);
	vec2 q = (p - lens) * grow;
	float r = length(q);
	// the tube: black outside the glass, with a soft shadow where the eye is not quite centred
	float tube = smoothstep(1.0 - px * 2.0, 1.0 + px * 2.0, r);
	float shadow = smoothstep(edge, 1.02, length(q + lens * 2.2)) * 0.92;
	float dark = max(tube, shadow) * open;
	float shows = open * (1.0 - tube);
	float ink = (kind < 4 ? reticle(p - aim, px) : (kind != 5 ? bars(p - aim, px, 0.42, posts, true) : 0.0)) * shows;
	// a thin bright rim of the glass and a faint coating colour: reads as a lens, costs no clarity
	float rim = (1.0 - smoothstep(0.0, px * 5.0, abs(r - 0.992))) * 0.16 * open;
	// air left: a thin arc along the bottom of the rim, only while it is not full; it reddens when spent
	float ang = atan(q.x, q.y);                                 // 0 straight down, growing to either side
	float arc = (1.0 - smoothstep(0.0, px * 3.0, abs(r - 0.955))) * step(abs(ang), 0.55 * breath) * step(breath, 0.995) * open;
	// M95 .50 thermal loading ring: symmetric 24-segment ring inside the breath arc
	float th_prog = abs(atan(q.x, -q.y)) / 3.14159265;
	float th_seg = step(0.16, fract(th_prog * 24.0));
	float th_band = (1.0 - smoothstep(px * 1.5, px * 5.0, abs(r - 0.900))) * th_seg * thermal_capable * open;
	float th_track = th_band * 0.22;
	float th_fill = th_band * step(th_prog, thermal) * 0.92;
	vec3 th_col = mix(vec3(0.24, 0.88, 0.95), vec3(1.0, 0.88, 0.20), smoothstep(0.85, 1.0, thermal));
	float th_wash = (1.0 - tube) * thermal_capable * smoothstep(0.25, 1.0, thermal) * 0.13 * open;
	vec3 col = mix(vec3(0.0), tint, rim);
	col = mix(col, vec3(0.05, 0.24, 0.32), th_wash);
	col = mix(col, vec3(0.24, 0.62, 0.72), th_track);
	col = mix(col, th_col, th_fill);
	col = mix(col, mix(vec3(0.85, 0.92, 1.0), vec3(1.0, 0.35, 0.2), strain), arc);
	float a = max(max(max(dark, ink * 0.96), rim * 0.6), arc * 0.85);
	a = max(a, max(th_track, max(th_fill, th_wash)));
	a = max(a, pre * (0.35 + 0.65 * smoothstep(0.2, 1.5, length(p))));
	a = max(a, (1.0 - tube) * open * 0.035);
	if (kind >= 4) {
		// light on a dark edge, so that it stands out from a white wall as from a dark doorway
		vec2 lines = mythic_reticle(p - aim);
		float d = min(lines.x, lines.y);
		float line = aa(d, px) * shows;
		float glow = exp(-max(d, 0.0) / 0.006) * 0.22 * shows;
		if (kind == 6) { // the pulse: out from the aim and gone, and nothing of it over the target for long
			float beat = fract(TIME / 1.8);
			glow = max(glow, (1.0 - smoothstep(0.0, px * 2.0, abs(length(p - aim) - 0.40 * beat))) * 0.5 * (1.0 - beat) * smoothstep(0.02, 0.2, beat) * shows * moving);
		}
		a = max(a, aa(d - px * 1.2 - 0.0012, px) * 0.6 * shows);
		float light = max(line, glow);
		col = mix(col, mix(burn, hot, step(lines.y, lines.x)), light / max(max(a, light), 0.001));
		a = max(a, light);
	}
	COLOR = vec4(col, a);
}
