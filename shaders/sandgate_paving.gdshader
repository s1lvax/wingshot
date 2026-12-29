shader_type spatial;
// Islands of flagstone under the sand, edged by a worn glazed tile course.
uniform sampler2D flags : source_color, filter_linear_mipmap_anisotropic, repeat_enable;
uniform sampler2D grain : source_color, filter_linear_mipmap_anisotropic, repeat_enable;
uniform sampler2D mosaic : source_color, filter_linear_mipmap_anisotropic, repeat_enable;
varying vec2 world;
varying vec2 size;

void vertex() {
	world = (MODEL_MATRIX * vec4(VERTEX, 1.0)).xz;
	size = INSTANCE_CUSTOM.xy;
}

void fragment() {
	vec2 rim = (0.5 - abs(UV - 0.5)) * size;
	float edge = min(rim.x, rim.y);
	vec3 sand = texture(grain, world / 3.2).rgb;
	float depth = texture(grain, world / 10.1).r * 0.8 + sand.r * 0.5;
	vec3 flag = texture(flags, world / 3.7).rgb;
	// The wind lays long tongues of sand across the slabs, filling the joints and hollows first. Their shape is the
	// sand texture's own blur (its mean is 0.39): sharp mips would only scratch the stone.
	vec2 wind = vec2(dot(world, vec2(0.84, 0.54)) / 41.0, dot(world, vec2(-0.54, 0.84)) / 13.0);
	float gust = textureLod(grain, wind, 5.0).r;
	float eddy = textureLod(grain, world / 19.0 + 0.37, 5.0).r;
	float tongue = smoothstep(0.395, 0.455, gust + 0.4 * (eddy - 0.39) + 0.22 * (0.216 - flag.r) + 0.06 * (sand.r - 0.39));
	vec3 rock = flag * vec3(1.4, 1.25, 1.05) * mix(0.84, 1.1, smoothstep(0.32, 0.46, eddy));
	float border = smoothstep(0.30, 0.35, edge) * (1.0 - smoothstep(0.88, 0.92, edge));
	// the star pattern is cut into the flags: teal and clay set in pale stone, dulled by feet
	vec3 star = texture(mosaic, world / 1.7).rgb;
	float inlay = clamp((star.b - star.r) * 4.0, 0.0, 1.0);
	float dusty = texture(grain, world / 1.9).g;
	vec3 glaze = mix(rock * vec3(1.22, 1.12, 0.96), mix(vec3(0.07, 0.17, 0.18), vec3(0.33, 0.13, 0.07), step(0.60, edge) * step(edge, 0.66)), inlay * smoothstep(0.80, 0.42, dusty) * 0.9);
	float covered = smoothstep(0.51, 0.79, depth + 0.25 * (1.0 - smoothstep(0.0, 0.5, edge)));
	covered = max(covered, tongue * 0.94);
	ALBEDO = mix(mix(rock, glaze, border), sand, covered);
	ROUGHNESS = 0.93 - 0.4 * border * (1.0 - covered);
}
