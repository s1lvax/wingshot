shader_type spatial;
// Molly fire. Two uses of one shader: upright sheets of flame that turn to the camera, and the burning
// ground under them. Both are torn by noise that scrolls upward (sheets) or creeps (ground), so the fire
// licks and never repeats. Per instance: CUSTOM = (seed, born, dies, tallness), times on the `now` clock.
// No fog: it would be laid over the whole sheet, the see-through parts too, and show as pale boxes round the fire.
render_mode unshaded, cull_disabled, depth_draw_never, shadows_disabled, blend_premul_alpha, fog_disabled;

uniform sampler2D noise_tex : repeat_enable, filter_linear_mipmap;
uniform bool bed = false;
uniform float now = 0.0;
uniform float bright = 1.15;

varying float v_seed;
varying float v_k;

void vertex() {
	v_seed = INSTANCE_CUSTOM.x;
	float grow = smoothstep(0.0, bed ? 0.9 : 0.55, now - INSTANCE_CUSTOM.y);
	float die = smoothstep(0.0, 0.7, INSTANCE_CUSTOM.z - now);
	v_k = grow * die;
	vec3 centre = MODEL_MATRIX[3].xyz;
	float w = length(MODEL_MATRIX[0].xyz);
	float h = length(MODEL_MATRIX[1].xyz);
	vec3 world;
	if (bed) {
		// the patch creeps outward from its middle as it catches
		world = centre + (vec3(VERTEX.x, 0.0, VERTEX.y)) * w * mix(0.25, 1.0, grow);
	} else {
		vec3 to_cam = CAMERA_POSITION_WORLD - centre;
		to_cam.y = 0.0;
		vec3 right = normalize(cross(vec3(0.0, 1.0, 0.0), normalize(to_cam)));
		float up = VERTEX.y + 0.5;                // 0 at the foot, 1 at the tip
		// the tips lean and whip in the draught
		float sway = (sin(now * 3.1 + v_seed * 40.0) * 0.10 + sin(now * 7.7 + v_seed * 17.0) * 0.05) * up * up;
		world = centre + right * (VERTEX.x + sway) * w + vec3(0.0, 1.0, 0.0) * up * h * mix(0.3, 1.0, v_k);
	}
	POSITION = PROJECTION_MATRIX * VIEW_MATRIX * vec4(world, 1.0);
}

vec3 heat_colour(float t) {
	// soot red, deep red, orange, yellow; never plain white
	vec3 c = mix(vec3(0.20, 0.02, 0.0), vec3(0.85, 0.10, 0.01), smoothstep(0.0, 0.3, t));
	c = mix(c, vec3(1.0, 0.27, 0.02), smoothstep(0.25, 0.6, t));
	return mix(c, vec3(1.0, 0.62, 0.14), smoothstep(0.55, 0.95, t));
}

void fragment() {
	if (bed) {
		vec2 p = UV - 0.5;
		float r = length(p) * 2.0;
		float n1 = texture(noise_tex, UV * 1.6 + vec2(v_seed * 5.0, now * 0.05)).r;
		float n2 = texture(noise_tex, UV * 3.7 + vec2(now * 0.11, -now * 0.16 + v_seed * 3.0)).r;
		float n3 = texture(noise_tex, UV * 2.2 - vec2(now * 0.21, now * 0.09) + v_seed).r;
		// ragged rim: patches from neighbouring spots run together
		float disc = smoothstep(1.0, 0.55, r + (n1 - 0.5) * 0.9);
		// burnt black where the fuel is, glowing where it is still burning, with fire running over it
		float glow = smoothstep(0.62, 0.84, n2 * 0.6 + n3 * 0.6 - r * 0.2) * disc;
		vec3 fire = heat_colour(glow * (0.55 + 0.45 * n3)) * glow * bright * 0.6;
		float a = disc * 0.9 * v_k;
		ALBEDO = (vec3(0.012, 0.010, 0.008) * (1.0 - glow) * a + fire * v_k);
		ALPHA = a;
	} else {
		float h = 1.0 - UV.y;
		float x = abs(UV.x - 0.5) * 2.0;
		float speed = 0.75 + 0.45 * fract(v_seed * 3.1);
		vec2 q = vec2(UV.x * 1.5 + v_seed * 7.3, h * 0.5 - now * speed * 0.8);
		float n = texture(noise_tex, q).r * 0.62 + texture(noise_tex, q * 2.3 + vec2(0.37, -now * 0.35)).r * 0.38;
		n = clamp((n - 0.5) * 1.9 + 0.5, 0.0, 1.0);
		// full at the foot, torn into tongues higher up, pinched at the sides
		float edge = h * 0.95 + x * x * 0.75;
		float a = smoothstep(edge - 0.05, edge + 0.28, n * 1.1 + (1.0 - h) * 0.42);
		a *= smoothstep(0.0, 0.2, h) * smoothstep(1.0, 0.55, x);
		float t = a * (1.0 - h * 0.6) * (0.5 + 0.65 * n) * (1.0 - x * 0.4);
		// the foot of a fuel fire is dark red and half see-through, the body bright, the tips sooty
		t *= mix(0.45, 1.0, smoothstep(0.0, 0.2, h));
		vec3 c = heat_colour(clamp(t, 0.0, 1.0)) * bright * mix(0.5, 1.0, smoothstep(0.05, 0.4, t));
		float alpha = a * mix(0.97, 0.5, h) * v_k;
		ALBEDO = c * alpha;
		ALPHA = alpha * mix(0.75, 1.0, smoothstep(0.1, 0.5, t));
	}
}
