shader_type canvas_item;
render_mode unshaded, blend_disabled;
// Final image: contrast-adaptive sharpen, split-tone grade, greens, vignette, a trace of grain.
// Drawn above the world and the weapon and below the interface, so the scope and HUD stay clean.

uniform sampler2D screen : hint_screen_texture, filter_linear, repeat_disable;
uniform float sharpen = 0.35;
uniform float contrast = 1.05;
uniform float saturation = 0.95;
uniform float greens = 0.2;
uniform vec3 shadow_tint : source_color = vec3(0.45, 0.52, 0.58);
uniform vec3 highlight_tint : source_color = vec3(1.0, 0.96, 0.88);
uniform float tint_amount = 0.35;
uniform float vignette = 0.2;
uniform float grain = 0.012;
uniform float speed = 0.0;   // 0 at a sprint or slower .. 1 at the fastest a chain of moves gets: streaks and blur at the edges

void fragment() {
	vec2 px = SCREEN_PIXEL_SIZE;
	vec3 c = texture(screen, SCREEN_UV).rgb;
	if (speed > 0.002) {
		// the edges of the picture smear outward from the middle; the middle, where the aim is, stays clean
		vec2 from_mid = SCREEN_UV - 0.5;
		float edge = smoothstep(0.30, 0.66, length(from_mid * vec2(1.0, 0.72)));
		float pull = 0.02 * speed * edge;
		vec3 sum = c;
		for (int i = 1; i <= 5; i++) {
			sum += textureLod(screen, SCREEN_UV - from_mid * pull * float(i) / 5.0, 0.0).rgb;
		}
		c = sum / 6.0;
		// thin bright lines streaming past, a few of them, only near the edge
		float ang = atan(from_mid.y, from_mid.x);
		float line = fract(sin(floor(ang * 70.0) * 91.7 + floor(TIME * 14.0) * 13.1) * 43758.5);
		c += vec3(0.03) * speed * edge * edge * step(0.95, line);
	}
	if (sharpen > 0.001) {
		vec3 n = texture(screen, SCREEN_UV + vec2(0.0, -px.y)).rgb;
		vec3 s = texture(screen, SCREEN_UV + vec2(0.0, px.y)).rgb;
		vec3 e = texture(screen, SCREEN_UV + vec2(px.x, 0.0)).rgb;
		vec3 w = texture(screen, SCREEN_UV + vec2(-px.x, 0.0)).rgb;
		vec3 mn = min(c, min(min(n, s), min(e, w)));
		vec3 mx = max(c, max(max(n, s), max(e, w)));
		// CAS: sharpen less where local contrast is already high (no halos on silhouettes)
		vec3 amp = sqrt(clamp(min(mn, 1.0 - mx) / max(mx, vec3(1e-4)), 0.0, 1.0));
		vec3 wgt = -amp * mix(0.125, 0.2, sharpen);
		c = clamp((c + (n + s + e + w) * wgt) / (1.0 + 4.0 * wgt), 0.0, 1.0);
	}
	float luma = dot(c, vec3(0.2126, 0.7152, 0.0722));
	// split tone: cool shade, warm light
	vec3 toned = c * mix(shadow_tint * 2.0, highlight_tint, smoothstep(0.0, 0.6, luma));
	c = mix(c, toned * (luma / max(dot(toned, vec3(0.2126, 0.7152, 0.0722)), 1e-4)), tint_amount);
	// greens a little richer than the faded walls
	float green = clamp((c.g - max(c.r, c.b)) * 4.0, 0.0, 1.0);
	c = mix(vec3(luma), c, saturation + greens * green);
	c = (c - 0.5) * contrast + 0.5;
	vec2 v = SCREEN_UV - 0.5;
	c *= 1.0 - vignette * smoothstep(0.25, 0.95, dot(v, v) * 2.2);
	c += (fract(sin(dot(FRAGCOORD.xy + fract(TIME) * 61.0, vec2(12.9898, 78.233))) * 43758.5453) - 0.5) * grain;
	COLOR = vec4(max(c, vec3(0.0)), 1.0);
}
