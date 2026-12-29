shader_type spatial;
render_mode unshaded, cull_disabled, depth_test_disabled, depth_draw_never, shadows_disabled, fog_disabled;
// River fog that lies in the lower streets: one full-screen pass over the finished picture. For each pixel it walks
// the line of sight and adds up the fog it crosses; the fog is thick up to `top` and thins away above it over
// `soft` metres, so the quay is closed in while the upper town looks out over it.
uniform sampler2D depth_tex : hint_depth_texture, filter_nearest, repeat_disable;
uniform sampler2D noise_tex : filter_linear_mipmap, repeat_enable;
uniform float amount = 0.0;      // 0 none .. 1 fully in
uniform float thickness = 0.05;  // per metre at full: 3 / the distance at which a body is lost
uniform float top = 2.2;         // height the fog is full up to
uniform float soft = 0.7;        // how fast it thins above that
uniform float low_top = 0.25;    // the ground layer is full up to here
uniform float low_extra = 0.6;   // and this much thicker again than the fog above it
uniform int steps = 8;
uniform float billow = 1.0;      // 0 on Low: no moving banks, four steps
uniform vec3 fog_color : source_color = vec3(0.9, 0.86, 0.76);
uniform vec3 sun_color : source_color = vec3(1.0, 0.85, 0.6);
uniform vec3 sun_dir = vec3(0.3, 0.4, 0.85);
uniform vec2 drift = vec2(0.0);  // metres the banks have moved down the wind (set by Atmosphere every frame)

void vertex() {
	POSITION = vec4(VERTEX.xy * 2.0, 1.0, 1.0);
}

float density(vec3 p) {
	float d = min(1.0, exp(-(p.y - top) / soft));
	// thick only right over the water and the wet stone: it pours off the river along the ground
	d += low_extra * min(1.0, exp(-(p.y - low_top) / 0.22));
	if (billow > 0.5) {
		d *= 0.65 + 0.7 * textureLod(noise_tex, (p.xz - drift) * 0.021, 0.0).r;
	}
	return d;
}

void fragment() {
	float depth = textureLod(depth_tex, SCREEN_UV, 0.0).r;
#if CURRENT_RENDERER == RENDERER_COMPATIBILITY
	vec4 ndc = vec4(SCREEN_UV * 2.0 - 1.0, depth * 2.0 - 1.0, 1.0);
#else
	vec4 ndc = vec4(SCREEN_UV * 2.0 - 1.0, depth, 1.0);
#endif
	vec4 view = INV_PROJECTION_MATRIX * ndc;
	view.xyz /= view.w;
	vec3 eye = CAMERA_POSITION_WORLD;
	vec3 to = (INV_VIEW_MATRIX * vec4(view.xyz, 1.0)).xyz - eye;
	float len = min(length(to), 260.0);
	vec3 dir = normalize(to);
	// only the part of the line that runs below the top of the thinning layer counts
	float ceiling_y = top + soft * 5.0;
	float t0 = 0.0;
	float t1 = len;
	if (abs(dir.y) > 1e-4) {
		float tc = (ceiling_y - eye.y) / dir.y;
		if (eye.y > ceiling_y) { t0 = dir.y < 0.0 ? tc : len; }
		else if (dir.y > 0.0) { t1 = min(t1, tc); }
	} else if (eye.y > ceiling_y) { t0 = len; }
	float seg = max(t1 - t0, 0.0);
	float sum = 0.0;
	for (int i = 0; i < steps; i++) {
		sum += density(eye + dir * (t0 + seg * (float(i) + 0.5) / float(steps)));
	}
	float fog = 1.0 - exp(-thickness * amount * sum * seg / float(steps));
	float toward_sun = pow(max(dot(dir, normalize(sun_dir)), 0.0), 6.0);
	ALBEDO = fog_color + sun_color * toward_sun * 0.35;
	ALPHA = fog;
}
