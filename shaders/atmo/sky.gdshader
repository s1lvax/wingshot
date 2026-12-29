shader_type sky;
// WINGSHOT sky: gradient, horizon haze, soft sun with glow, two moving cloud layers,
// and far ridges (the valley and the dead city beyond) as hazy silhouettes with depth.

uniform vec3 zenith_color : source_color = vec3(0.25, 0.42, 0.66);
uniform vec3 horizon_color : source_color = vec3(0.80, 0.80, 0.76);
uniform vec3 haze_color : source_color = vec3(0.86, 0.80, 0.70);
uniform vec3 ground_color : source_color = vec3(0.30, 0.30, 0.27);
uniform float horizon_curve = 3.0;
uniform float haze_height = 0.10;      // how far up the horizon haze reaches (sin of elevation)
uniform float sky_energy = 1.0;

uniform vec3 sun_dir = vec3(0.5, 0.5, 0.5);
uniform vec3 sun_color : source_color = vec3(1.0, 0.86, 0.66);
uniform float sun_disc = 12.0;         // brightness of the disc (0 hides it)
uniform float sun_size = 0.03;         // radians
uniform float sun_glow = 0.6;          // wide glow in the haze around the sun

uniform sampler2D cloud_noise : filter_linear_mipmap, repeat_enable;
uniform float cloud_cover = 0.45;      // 0 clear .. 1 overcast
uniform float cloud_soft = 0.25;
uniform float cloud_scale = 0.11;
uniform vec2 cloud_wind = vec2(0.004, 0.0015);
uniform vec2 cloud_shift = vec2(0.0);      // keeps the clouds where they are when the wind turns
uniform vec3 cloud_lit : source_color = vec3(1.0, 0.95, 0.88);
uniform vec3 cloud_dark : source_color = vec3(0.45, 0.48, 0.54);

uniform float ridge_amount = 1.0;      // 0 = no far ridges (open sea, flat desert uses less)
uniform vec3 ridge_color : source_color = vec3(0.20, 0.23, 0.22);
uniform float ridge_height = 0.035;

float ridge_line(float ang, float seed, float freq) {
	float n = texture(cloud_noise, vec2(ang * freq + seed, seed * 0.37)).r;
	float m = texture(cloud_noise, vec2(ang * freq * 4.1 + seed * 1.7, seed)).r;
	return n * 0.75 + m * 0.25;
}

// blocky skyline: the dead city on the far bank
float city_line(float ang, float seed) {
	float cells = 420.0;
	float c = floor(ang * cells);
	float h = fract(sin(c * 12.9898 + seed) * 43758.5453);
	float district = texture(cloud_noise, vec2(ang * 1.3 + seed, 0.11)).r;
	return (h * h * 0.6 + 0.2) * smoothstep(0.42, 0.62, district);
}

vec4 cloud_layer(vec3 dir, float scale, vec2 wind, float cover, float t) {
	vec2 uv = dir.xz / (dir.y + 0.12) * scale + wind * t + cloud_shift * (length(wind) / (length(cloud_wind) + 1e-6));
	float n = texture(cloud_noise, uv).r * 0.60 + texture(cloud_noise, uv * 2.7 + 0.31).g * 0.28
			+ texture(cloud_noise, uv * 6.3 + 0.67).b * 0.12;
	float d = smoothstep(1.0 - cover - cloud_soft, 1.0 - cover + cloud_soft, n);
	// self shadow: sample toward the sun
	vec2 suv = uv + normalize(sun_dir.xz + vec2(1e-4)) * 0.035 * scale * 6.0;
	float ns = texture(cloud_noise, suv).r * 0.60 + texture(cloud_noise, suv * 2.7 + 0.31).g * 0.28;
	float shade = clamp((n - ns) * 2.6 + 0.55, 0.0, 1.0);
	return vec4(vec3(shade), d);
}

void sky() {
	vec3 dir = normalize(EYEDIR);
	float h = dir.y;
	float up = clamp(h, 0.0, 1.0);
	float sd = max(dot(dir, normalize(sun_dir)), 0.0);

	vec3 col = mix(horizon_color, zenith_color, 1.0 - pow(1.0 - up, horizon_curve));
	float haze = exp(-up / max(haze_height, 0.001));
	col = mix(col, haze_color, haze * 0.85);

	// sun glow in the haze: tight and wide lobes
	vec3 glow = sun_color * (pow(sd, 6.0) * 0.22 + pow(sd, 40.0) * 0.5 + (AT_CUBEMAP_PASS ? 0.0 : pow(sd, 400.0) * 1.2)) * sun_glow;
	col += glow * (0.35 + haze * 0.65);

	float t = AT_CUBEMAP_PASS ? 0.0 : TIME;
	{
		vec4 hi = cloud_layer(dir, cloud_scale * 0.45, cloud_wind * 0.5, cloud_cover * 0.85, t);
		vec4 lo = cloud_layer(dir, cloud_scale, cloud_wind, cloud_cover, t);
		float fade = smoothstep(0.0, 0.22, h) * step(0.001, cloud_cover);      // clouds sink into the haze at the horizon
		vec3 lit = cloud_lit + sun_color * pow(sd, 5.0) * 0.9;
		vec3 c_hi = mix(cloud_dark * 1.15, lit, hi.r);
		vec3 c_lo = mix(cloud_dark, lit, lo.r);
		col = mix(col, mix(col, c_hi, 0.6), hi.a * fade * 0.7);
		col = mix(col, c_lo, lo.a * fade);
	}

	// sun disc, soft edged, dimmed by cloud
	// (not in the reflection map: the sun light itself makes the highlights, and a mirrored disc whites out windows)
	if (sun_disc > 0.0 && !AT_CUBEMAP_PASS) {
		float ang = acos(clamp(dot(dir, normalize(sun_dir)), -1.0, 1.0));
		col += sun_color * sun_disc * (1.0 - smoothstep(sun_size * 0.3, sun_size * 2.2, ang));
	}

	// far ridges, three depths: each nearer one darker and lower in the haze
	float h_edge = fwidth(h) * 1.5 + 0.0006;
	{
		float ang = atan(dir.x, dir.z) / 6.28318 + 0.5;
		for (int i = 0; i < 3; i++) {
			float fi = float(i);
			float line = ridge_line(ang, 0.13 + fi * 0.41, 1.0 + fi * 0.7) * ridge_height * (1.0 + fi * 0.55) * ridge_amount;
			if (i > 0) {
				line += city_line(ang, fi * 7.0) * ridge_height * 0.22 * ridge_amount;
			}
			float edge = h_edge;
			float m = 1.0 - smoothstep(line - edge, line + edge, h);
			float depth = 0.22 + fi * 0.2;           // nearer = more of its own colour
			vec3 rc = mix(haze_color, ridge_color, depth) + glow * 0.25 * (1.0 - depth);
			col = mix(col, rc, m);
		}
	}

	// below the horizon: hazy ground so reflections and bounce stay sane
	col = mix(col, mix(haze_color, ground_color, clamp(-h * 6.0, 0.0, 1.0)), step(h, 0.0) * smoothstep(0.0, -0.01, h));

	COLOR = col * sky_energy;
}
