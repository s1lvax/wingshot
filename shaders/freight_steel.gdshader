shader_type spatial;
// Paint wears thin at the rails. Narrow streaks pick up more dirt below the upper seam.
uniform sampler2D oxide : source_color, filter_linear_mipmap, repeat_enable;
uniform sampler2D atlas : source_color, filter_linear_mipmap_anisotropic, repeat_disable;
varying vec3 local;
varying vec2 mark;
varying vec3 along;         // the hull's length and the way its side faces, in view space
varying vec3 flank;
varying flat float lid;     // 1 on the roof sheet

void vertex() {
	local = VERTEX;
	mark = INSTANCE_CUSTOM.xy;
	lid = step(0.7, NORMAL.y);
	along = normalize((VIEW_MATRIX * MODEL_MATRIX * vec4(1.0, 0.0, 0.0, 0.0)).xyz);
	flank = normalize((VIEW_MATRIX * MODEL_MATRIX * vec4(0.0, 0.0, sign(VERTEX.z), 0.0)).xyz);
}

void fragment() {
	vec2 p = (lid > 0.5 ? local.xz : vec2(local.x + local.z, local.y + local.z * 0.25)) + mark.y * 11.0;
	vec3 rust = texture(oxide, p * vec2(0.37, 0.46)).rgb;
	float streak = texture(oxide, lid > 0.5 ? p.yx * vec2(0.83, 0.21) : p * vec2(1.3, 0.07)).r;
	float edge = smoothstep(0.94, 1.28, abs(local.y));
	float wear = smoothstep(0.18, 0.36, streak * 0.74 + rust.r * 0.39 + 0.13 * edge);
	vec3 paint = pow(COLOR.rgb, vec3(2.0));
	// The ribs are a hand wide: once they shrink below a few pixels they melt into one even sheet instead of
	// shimmering. Metres of hull under one pixel, from the distance and how end-on the hull is seen.
	float end_on = dot(VIEW, along);
	float pixel = -VERTEX.z * 2.0 / (abs(PROJECTION_MATRIX[1][1]) * VIEWPORT_SIZE.y * sqrt(max(1.0 - end_on * end_on, 0.0004)));
	float melt = smoothstep(0.06, 0.15, pixel);
	if (UV2.x > 0.5) {
		float rib = mix(UV2.x, 0.853, melt);
		paint *= rib * rib;
		NORMAL = normalize(mix(NORMAL, flank, melt));
		vec2 uv = mark.x == 2.0 ? (UV - vec2(0.75, 0.18)) * vec2(3.1, 3.4) + 0.5 : (UV - 0.5) * vec2(1.35, 1.52) + 0.5;
		vec2 cell = vec2(mod(mark.x, 4.0), floor(mark.x / 4.0));
		vec4 stamp = texture(atlas, (clamp(uv, 0.012, 0.988) + cell) * 0.25);
		paint = mix(paint, stamp.rgb * (0.50 + rust.r), stamp.a * 0.83);
	}
	ALBEDO = mix(paint * (0.61 + rust.r * 1.8), rust * 1.4, wear) * mix(0.55, 1.0, smoothstep(-1.3, -0.55, local.y));
	ROUGHNESS = mix(0.49, 0.83, wear);
	if (lid > 0.5) {
		// the roof sheet: pressed ribs across it, bleached on the crests, rain and rust standing in the troughs
		float crest = sin(local.x * 21.0) * (1.0 - melt);
		float pool = smoothstep(0.30, 0.44, texture(oxide, p * 0.13 + 0.31).r + 0.1 * (1.0 - crest)) * (1.0 - smoothstep(0.8, 1.1, abs(local.z)));
		ALBEDO = mix(ALBEDO * mix(0.62, 1.12, smoothstep(-0.7, 0.6, crest)), rust * 0.75, pool * 0.6);
		ROUGHNESS = mix(ROUGHNESS, 0.16, pool * step(crest, 0.1) * 0.85);
		NORMAL = normalize(NORMAL - along * cos(local.x * 21.0) * 0.42 * (1.0 - melt) * step(abs(local.z), 1.12));
	}
	METALLIC = 0.21;
}
