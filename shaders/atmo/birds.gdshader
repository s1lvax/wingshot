shader_type spatial;
render_mode unshaded, cull_disabled, shadows_disabled;
// Far birds: each instance circles slowly high over the valley and flaps. INSTANCE_CUSTOM = (radius, height, phase, speed).
uniform vec3 color : source_color = vec3(0.05, 0.05, 0.06);
void vertex() {
	float ph = INSTANCE_CUSTOM.z * 6.283 + TIME * INSTANCE_CUSTOM.w;
	vec3 c = (MODEL_MATRIX * vec4(0.0, 0.0, 0.0, 1.0)).xyz;
	vec3 pos = c + vec3(cos(ph) * INSTANCE_CUSTOM.x, INSTANCE_CUSTOM.y + sin(ph * 0.7) * 4.0, sin(ph) * INSTANCE_CUSTOM.x);
	vec3 fwd = vec3(-sin(ph), 0.0, cos(ph));
	vec3 side = vec3(fwd.z, 0.0, -fwd.x);
	float flap = sin(TIME * 5.0 + INSTANCE_CUSTOM.z * 40.0) * 0.5;
	vec3 local = side * VERTEX.x + fwd * VERTEX.z + vec3(0.0, abs(VERTEX.x) * flap, 0.0);
	VERTEX = pos + local - c;
}
void fragment() { ALBEDO = color; }
