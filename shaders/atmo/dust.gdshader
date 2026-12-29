shader_type spatial;
render_mode blend_add, depth_draw_never, cull_disabled, specular_disabled, ambient_light_disabled;
// Dust motes: lit only by direct light, so they show in sun shafts and vanish in shade.
uniform float brightness = 0.9;
void vertex() {
	// billboard, keeping particle scale
	mat4 m = VIEW_MATRIX * MODEL_MATRIX;
	float s = length(m[0].xyz);
	m[0] = vec4(s, 0.0, 0.0, 0.0); m[1] = vec4(0.0, s, 0.0, 0.0); m[2] = vec4(0.0, 0.0, s, 0.0);
	MODELVIEW_MATRIX = m;
	NORMAL = vec3(0.0, 0.0, 1.0);
}
void fragment() {
	float d = length(UV - 0.5) * 2.0;
	float a = smoothstep(1.0, 0.0, d);
	ALBEDO = vec3(0.0);
	ALPHA = a * a * COLOR.a;
	// fade very near the eye so a mote never blobs across the view, and far away
	float z = -VERTEX.z;
	ALPHA *= smoothstep(0.4, 1.5, z) * smoothstep(22.0, 10.0, z);
}
void light() {
	DIFFUSE_LIGHT += LIGHT_COLOR * ATTENUATION * brightness * 0.3;
}
