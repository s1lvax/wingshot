shader_type spatial;
// Rags: awning tatters, a flag, a tarp corner. Vertex colour is the cloth, UV2.x says how free the vertex is to move.
render_mode cull_disabled, world_vertex_coords;
uniform float wind = 0.12;

void vertex() {
	float ph = VERTEX.x * 0.9 + VERTEX.z * 1.3;
	float g = sin(TIME * 1.7 + ph) * 0.6 + sin(TIME * 3.1 + ph * 2.3) * 0.4;
	VERTEX += (NORMAL * g + vec3(0.3, 0.0, 0.2) * sin(TIME * 0.8 + ph * 0.5)) * wind * UV2.x;
}

void fragment() {
	// a coarse weave and blotchy fading so it is not a flat colour
	float w = sin(UV.x * 220.0) * sin(UV.y * 220.0) * 0.04;
	float b = sin(UV.x * 7.0 + UV.y * 3.0) * sin(UV.y * 9.0 - UV.x * 2.0) * 0.08;
	ALBEDO = COLOR.rgb * (0.9 + w + b);
	if (!FRONT_FACING) {
		NORMAL = -NORMAL;
	}
	ROUGHNESS = 0.92;
	SPECULAR = 0.1;
}
