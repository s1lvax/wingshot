shader_type spatial;
// Molly fire. Two uses of one shader: upright sheets of flame that turn to the camera, and the burning
// ground under them. Both are torn by noise that scrolls upward (sheets) or creeps (ground), so the fire
// licks and never repeats. Per instance: CUSTOM = (seed, born, dies, tallness), times on the `now` clock.
// No fog: it would be laid over the whole sheet, the see-through parts too, and show as pale boxes round the fire.
render_mode unshaded, cull_disabled, depth_draw_never, shadows_disabled, blend_premul_alpha, fog_disabled;

uniform sampler2D noise_tex : repeat_enable, filter_linear_mipmap;
uniform bool bed = false;
uniform float now = 0.0;
uniform float bright = 1.0;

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
	// soot, blood red, deep orange, amber, and white only where it burns hardest: the lens washes out anything paler
	vec3 c = mix(vec3(0.012, 0.007, 0.005), vec3(0.30, 0.018, 0.0), smoothstep(0.05, 0.25, t));
	c = mix(c, vec3(0.95, 0.13, 0.004), smoothstep(0.22, 0.48, t));
	c = mix(c, vec3(1.9, 0.60, 0.05), smoothstep(0.48, 0.74, t));
	return mix(c, vec3(4.2, 2.6, 0.95), smoothstep(0.76, 1.0, t));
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
		// burnt black where the fuel is, cracked with embers, with fire running over it
		float glow = smoothstep(0.62, 0.86, n2 * 0.6 + n3 * 0.6 - r * 0.2) * disc;
		float crack = smoothstep(0.90, 0.99, 1.0 - abs(n2 * 2.0 - 1.0)) * disc * n3;
		vec3 fire = heat_colour(glow * (0.45 + 0.45 * n3)) * glow * bright + vec3(0.85, 0.10, 0.004) * crack * (1.0 - glow);
		float a = disc * 0.92 * v_k;
		ALBEDO = vec3(0.010, 0.008, 0.007) * (1.0 - glow) * a + fire * v_k;
		ALPHA = a;
	} else {
		float h = 1.0 - UV.y;
		float x = abs(UV.x - 0.5) * 2.0;
		float speed = 0.75 + 0.45 * fract(v_seed * 3.1);
		vec2 q = vec2(UV.x * 1.5 + v_seed * 7.3, h * 0.5 - now * speed * 0.8);
		float big = texture(noise_tex, q).r;
		float lick = texture(noise_tex, q * vec2(2.0, 1.4) + vec2(0.37 + (big - 0.5) * 0.25, -now * 0.35)).r;
		float grit = texture(noise_tex, q * vec2(5.0, 3.2) - vec2(0.0, now * 0.7)).r;
		float n = clamp((big * 0.52 + lick * 0.37 + grit * 0.11 - 0.5) * 2.1 + 0.5, 0.0, 1.0);
		// full at the foot, torn into tongues higher up, pinched at the sides
		float edge = h * 0.95 + x * x * 0.75;
		float body = n * 1.1 + (1.0 - h) * 0.42 - edge;           // how far inside the flame this is
		float a = smoothstep(-0.05, 0.20, body) * smoothstep(0.0, 0.14, h) * smoothstep(1.0, 0.55, x);
		// hottest deep inside and low down; the rim of every tongue is red, the tips go out in soot
		float t = clamp(body * 1.12 + (n - 0.5) * 0.45, 0.0, 1.0) * mix(1.0, 0.62, h) * (1.0 - x * 0.3);
		t *= mix(0.5, 1.0, smoothstep(0.0, 0.22, h));
		float alpha = a * mix(0.97, 0.55, h) * v_k;
		ALBEDO = heat_colour(t) * bright * alpha;
		ALPHA = alpha * mix(0.7, 1.0, smoothstep(0.05, 0.4, t));
	}
}
