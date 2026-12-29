shader_type sky;
// What the metal in a menu set mirrors: a dark room with a long soft light overhead, a tall cool window and a warm lamp.
// Never seen itself (the picture's background is a plain colour).
uniform float power = 1.0;
uniform float bench = 0.0;
float panel(vec3 d, vec3 to, vec2 size, float soft) {
	vec3 f = normalize(to);
	vec3 r = normalize(cross(vec3(0.0, 1.0, 0.0), f));
	vec3 u = cross(f, r);
	float w = dot(d, f);
	if (w <= 0.0) { return 0.0; }
	vec2 p = abs(vec2(dot(d, r), dot(d, u)) / w) - size;
	return (1.0 - smoothstep(0.0, soft, p.x)) * (1.0 - smoothstep(0.0, soft, p.y));
}
void sky() {
	vec3 d = EYEDIR;
	vec3 c = vec3(0.020, 0.021, 0.023) * (0.7 + 0.5 * d.y);
	c += vec3(0.75, 0.90, 1.05) * 1.7 * panel(d, vec3(0.45, 0.44, -1.0), vec2(0.24, 0.32), 0.10);   // the arch, as the water on the floor sees it
	c += vec3(1.05, 0.86, 0.62) * 3.0 * panel(d, vec3(-0.55, 0.95, 0.05), vec2(0.95, 0.12), 0.12);    // the long light over the bay
	c += vec3(1.0, 0.62, 0.28) * 1.1 * panel(d, vec3(-1.0, 0.25, 0.55), vec2(0.18, 0.12), 0.18);      // the lamp over the table
	c += vec3(0.89, 0.42, 0.055) * 0.5 * panel(d, vec3(1.0, -0.12, 0.0), vec2(1.2, 0.015), 0.03);      // the strip behind the bay
	// on the weapon page: a tall soft light behind the camera, bright above and fading down
	c += vec3(1.0, 0.95, 0.88) * 1.1 * bench * panel(d, vec3(-1.0, 0.55, -0.15), vec2(1.1, 0.30), 0.55);
	COLOR = c * power;
}
