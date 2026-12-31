shader_type spatial;
// The fuel in a held bottle: the skin the model came with, its surface tipped by `tilt` (rise for every metre along x and z).
// `stir` (0..1) is how hard it is thrown about: crests run round the glass. `lit`: how brightly the rag burns over it.
uniform sampler2D skin : source_color, filter_linear_mipmap_anisotropic;
uniform vec2 tilt = vec2(0.0);
uniform float level = 0.006;
uniform float stir = 0.0;
uniform float phase = 0.0;
uniform float lit = 0.0;

varying float below;     // metres under the surface

void vertex() {
	below = level - VERTEX.y;
	// only the top moves; the sides stretch with it and the foot stays in the bottle
	float up = smoothstep(level - 0.034, level, VERTEX.y);
	float round_ = atan(VERTEX.z, VERTEX.x);
	float crest = sin(round_ * 2.0 - phase) * 0.0022 + sin(round_ * 5.0 + phase * 1.7) * 0.0009;
	VERTEX.y += (dot(tilt, VERTEX.xz) + crest * stir) * up;
	NORMAL = normalize(NORMAL - vec3(tilt.x, 0.0, tilt.y) * NORMAL.y * up);
}

void fragment() {
	vec3 c = texture(skin, UV).rgb;
	ALBEDO = pow(c, vec3(1.5)) * 0.26;      // deep amber: the lens washes anything paler out to cream
	// where it climbs the glass it is thin, and the light comes through
	float rim = 1.0 - smoothstep(0.0006, 0.0052, abs(below));
	ALBEDO += vec3(0.150, 0.055, 0.006) * rim;
	EMISSION = vec3(0.34, 0.095, 0.006) * lit * (0.25 + 0.75 * rim) * smoothstep(0.075, 0.0, below);
	ROUGHNESS = 0.3;
	SPECULAR = 0.15;
}

// Light goes into it and comes back amber from everywhere. Nearby lamps count for little: the burning rag, a hand's width
// above, would bleach the surface.
void light() {
	float much = LIGHT_IS_DIRECTIONAL ? 1.0 : 0.12;
	DIFFUSE_LIGHT += (0.35 + 0.65 * clamp(dot(NORMAL, LIGHT), 0.0, 1.0)) * ATTENUATION * LIGHT_COLOR * much / PI;
}
