shader_type spatial;
// Matte black plate of the equipment bay with a fine grid cut into it. UV is in metres. COLOR.r = 1: the round plate,
// cut with degree marks instead (UV from its middle). COLOR.g: how far the light of the amber strip reaches it.
uniform float light = 1.0;
const vec3 AMBER = vec3(1.0, 0.30, 0.02);
float cut(float x, float every, float w) {
	float d = abs(fract(x / every - 0.5) - 0.5) * every;
	float f = max(fwidth(x), 0.00001);
	return (1.0 - smoothstep(w, w + f * 1.3, d)) * clamp(every / f / 5.0, 0.0, 1.0);
}
void fragment() {
	float fine;
	float coarse;
	if (COLOR.r > 0.5) {
		float r = length(UV);
		float a = degrees(atan(UV.y, UV.x)) + 180.0;
		float w = 0.0007 / max(r, 0.01) * 57.3;
		float band = step(0.72, r / 0.42) * step(r / 0.42, 0.96);
		float da5 = abs(fract(a / 5.0 - 0.5) - 0.5) * 5.0;
		float da30 = abs(fract(a / 30.0 - 0.5) - 0.5) * 30.0;
		float fa = max(fwidth(r) / max(r, 0.01) * 57.3, 0.0001);
		fine = (1.0 - smoothstep(w, w + fa, da5)) * band * step(0.86, r / 0.42);
		coarse = (1.0 - smoothstep(w * 1.6, w * 1.6 + fa, da30)) * band;
		coarse = max(coarse, 1.0 - smoothstep(0.0008, 0.0008 + fwidth(r), abs(r - 0.30)));
	} else {
		fine = max(cut(UV.x, 0.025, 0.00035), cut(UV.y, 0.025, 0.00035));
		coarse = max(cut(UV.x, 0.1, 0.0007), cut(UV.y, 0.1, 0.0007));
	}
	float smudge = sin(UV.x * 9.0 + sin(UV.y * 7.0) * 2.0) * sin(UV.y * 11.0 + 1.0);
	ALBEDO = vec3(0.016, 0.0165, 0.017) + vec3(0.035, 0.034, 0.031) * max(fine * 0.45, coarse);
	ROUGHNESS = 0.42 + 0.06 * smudge - 0.12 * max(fine, coarse);
	SPECULAR = 0.42;
	METALLIC = 0.0;
	EMISSION = AMBER * light * COLOR.g * COLOR.g * (0.035 + 0.13 * coarse + 0.045 * fine);
}
