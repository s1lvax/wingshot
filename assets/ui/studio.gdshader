shader_type sky;
// What dark metal reflects in the interface's studio: a long soft light overhead, a broad dim front, a cool strip on one
// side, a low amber one behind. The barrel lies along X, so every light is a band along X.

float band(float v, float from, float to, float soft) {
	return smoothstep(from - soft, from + soft, v) * (1.0 - smoothstep(to - soft, to + soft, v));
}

void sky() {
	vec3 d = EYEDIR;
	vec3 c = vec3(0.010, 0.011, 0.013);
	float a = atan(d.y, d.z);                         // round the barrel: 0 = towards the camera, PI/2 = up
	float ends = 1.0 - smoothstep(0.55, 0.95, abs(d.x));
	c += vec3(1.0, 0.95, 0.88) * band(a, 1.15, 1.85, 0.05) * ends * 7.5;            // overhead
	c += vec3(0.75, 0.82, 0.92) * band(a, 0.42, 0.62, 0.04) * ends * 1.6;            // front, above the eye
	c += vec3(0.60, 0.66, 0.74) * smoothstep(-0.25, 0.6, a) * (1.0 - smoothstep(0.6, 1.2, a)) * 0.16;
	c += vec3(1.0, 0.62, 0.18) * band(a, 2.75, 3.02, 0.04) * ends * 2.6;             // amber, behind and low
	c += vec3(0.55, 0.62, 0.72) * smoothstep(0.80, 0.98, d.x) * 0.9;                 // the muzzle end
	COLOR = c;
}
