shader_type spatial;
// The fuel in a held bottle: the skin the model came with, its surface tipped by `tilt` (rise for every metre along x and z).
uniform sampler2D skin : source_color, filter_linear_mipmap_anisotropic;
uniform vec2 tilt = vec2(0.0);
uniform float level = 0.006;

void vertex() {
	// only the top moves; the sides stretch with it and the foot stays in the bottle
	float up = smoothstep(level - 0.034, level, VERTEX.y);
	VERTEX.y += dot(tilt, VERTEX.xz) * up;
	NORMAL = normalize(NORMAL - vec3(tilt.x, 0.0, tilt.y) * NORMAL.y * up);
}

void fragment() {
	vec3 c = texture(skin, UV).rgb;
	ALBEDO = pow(c, vec3(1.5)) * 0.26;      // deep amber: the lens washes anything paler out to cream
	ROUGHNESS = 0.3;
	SPECULAR = 0.15;
}

// Light goes into it and comes back amber from everywhere. Nearby lamps count for little: the burning rag, a hand's width
// above, would bleach the surface.
void light() {
	float much = LIGHT_IS_DIRECTIONAL ? 1.0 : 0.12;
	DIFFUSE_LIGHT += (0.35 + 0.65 * clamp(dot(NORMAL, LIGHT), 0.0, 1.0)) * ATTENUATION * LIGHT_COLOR * much / PI;
}
