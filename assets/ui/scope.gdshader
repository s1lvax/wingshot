shader_type canvas_item;
// Scope glass: black outside the tube, a soft shadow at its edge, and the reticle.
// heavy = 1: thick posts with mil-dots. heavy = 0: a fine crosshair with range ticks and thin posts.
uniform float heavy = 1.0;

float seg(vec2 p, vec2 a, vec2 b) {
	vec2 pa = p - a, ba = b - a;
	return length(pa - ba * clamp(dot(pa, ba) / dot(ba, ba), 0.0, 1.0));
}

void fragment() {
	vec2 res = 1.0 / SCREEN_PIXEL_SIZE;
	vec2 p = (UV - 0.5) * vec2(res.x / res.y, 1.0) * 2.0; // -1..1 over the height
	float r = length(p);
	float R = 0.9;
	float px = 2.0 / res.y;
	float tube = smoothstep(R - px, R + px, r);
	float shade = smoothstep(R - 0.22, R, r) * 0.75;
	vec2 q = p / R * 100.0; // reticle units: the glass is 200 across
	vec2 a = abs(q);
	float u = px / R * 100.0; // one pixel in reticle units
	float ink = 0.0;
	// hairlines
	ink = max(ink, 1.0 - smoothstep(0.0, u * 0.9, min(a.x, a.y)));
	// posts left, right and bottom, tapering to a point
	float t = mix(1.0, 1.7, heavy);
	float start = mix(43.0, 31.0, heavy);
	float tip = mix(37.0, 23.0, heavy);
	float along_h = a.x;
	float w_h = t * clamp((along_h - tip) / (start - tip), 0.0, 1.0);
	float post_h = step(tip, along_h) * (1.0 - smoothstep(w_h - u * 0.5, w_h + u * 0.5, a.y));
	float along_v = q.y; // down is positive
	float w_v = t * clamp((along_v - tip) / (start - tip), 0.0, 1.0);
	float post_v = step(tip, along_v) * (1.0 - smoothstep(w_v - u * 0.5, w_v + u * 0.5, a.x));
	ink = max(ink, max(post_h, post_v));
	// marks along the hairlines
	float along = max(a.x, a.y);
	float across = min(a.x, a.y);
	if (heavy > 0.5) {
		// mil-dots every 4 units out to 16
		float m = abs(mod(along + 2.0, 4.0) - 2.0);
		float dot_ = 1.0 - smoothstep(0.75 - u * 0.5, 0.75 + u * 0.5, length(vec2(m, across)));
		ink = max(ink, dot_ * step(3.0, along) * step(along, 17.0));
	} else {
		float m = abs(mod(along + 3.0, 6.0) - 3.0);
		float tick = (1.0 - smoothstep(0.0, u * 0.9, m)) * step(across, 1.1);
		ink = max(ink, tick * step(5.0, along) * step(along, 25.0));
	}
	vec3 col = vec3(0.01, 0.012, 0.014);
	float alpha = max(tube, max(shade * (1.0 - tube), ink * 0.92 * (1.0 - tube)));
	COLOR = vec4(col, max(alpha, tube));
}
