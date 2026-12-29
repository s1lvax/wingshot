shader_type spatial;
render_mode cull_back, diffuse_lambert, specular_disabled, shadows_disabled;
// Hills and the dead city around the playable area. One mesh, vertex colour = wall or ground tint,
// UV2.x = 1 for buildings. Windows, stains and roofs are drawn from world position: no textures.

uniform vec3 roof_color : source_color = vec3(0.42, 0.24, 0.17);
uniform vec3 window_color : source_color = vec3(0.045, 0.05, 0.055);
uniform vec3 scrub_color : source_color = vec3(0.16, 0.22, 0.10);
uniform sampler2D noise_tex : filter_linear_mipmap, repeat_enable;

varying vec3 wpos;
varying vec3 wnrm;

float hash(vec2 p) { return fract(sin(dot(p, vec2(127.1, 311.7))) * 43758.5453); }

void vertex() {
	wpos = (MODEL_MATRIX * vec4(VERTEX, 1.0)).xyz;
	wnrm = normalize((MODEL_MATRIX * vec4(NORMAL, 0.0)).xyz);
}

void fragment() {
	vec3 base = COLOR.rgb;
	float building = UV2.x;
	float n = texture(noise_tex, wpos.xz * 0.004).r;
	float n2 = texture(noise_tex, wpos.xz * 0.031 + wpos.y * 0.02).g;
	if (building > 0.25 && building < 0.75) {
		float st = texture(noise_tex, wpos.xz * 0.05 + wpos.y * 0.03).b;
		base *= mix(0.6, 1.1, st);
	} else if (building > 0.75) {
		if (wnrm.y > 0.3) {
			base = mix(roof_color, roof_color * vec3(0.55, 0.62, 0.5), n2) * (0.7 + 0.5 * COLOR.r);
		} else {
			float u = dot(wpos.xz, vec2(-wnrm.z, wnrm.x));
			vec2 cell = vec2(u / 2.7, wpos.y / 3.1);
			vec2 f = fract(cell);
			vec2 id = floor(cell);
			float win = step(0.33, f.x) * step(f.x, 0.67) * step(0.30, f.y) * step(f.y, 0.74);
			win *= step(0.12, hash(id + 11.0)); // some bays are blank wall
			float gone = step(0.93, hash(id + 3.0));            // a blown-out bay
			win = max(win, gone * step(0.1, f.x) * step(f.x, 0.9) * step(0.12, f.y));
			float streak = texture(noise_tex, vec2(u * 0.06, wpos.y * 0.008)).b;
			base *= mix(0.62, 1.08, streak);
			base = mix(base, scrub_color, smoothstep(0.62, 0.8, n2) * 0.7 * smoothstep(14.0, 0.0, UV2.y)); // ivy low down
			base = mix(base, window_color, win * (0.55 + 0.4 * hash(id)));
		}
	} else {
		base = mix(base, scrub_color, smoothstep(0.35, 0.62, n * 0.6 + n2 * 0.4));
		base *= 0.75 + 0.5 * n2;
	}
	ALBEDO = base;
	ROUGHNESS = 1.0;
}
