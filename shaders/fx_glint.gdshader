shader_type spatial;
// The sun caught in a scope's front lens: a small star that always faces the viewer. It is drawn with the
// depth test on, so a wall in between hides it, and it lights nothing.
render_mode unshaded, blend_add, depth_draw_never, cull_disabled, skip_vertex_transform, shadows_disabled;
instance uniform float amount = 0.0;
const vec3 SUN = vec3(1.0, 0.9, 0.66);

void vertex() {
	vec3 centre = (VIEW_MATRIX * vec4(MODEL_MATRIX[3].xyz, 1.0)).xyz;
	float dist = length(centre);
	// in front of the rifle so the barrel does not cut it; never smaller than a few pixels far away
	centre -= normalize(centre) * min(0.25, dist * 0.2);
	float size = max(0.26, dist * 0.03) * (0.45 + 0.55 * amount);
	VERTEX = centre + vec3(VERTEX.xy * size, 0.0);
}

void fragment() {
	vec2 p = UV * 2.0 - 1.0;
	float r = length(p);
	float core = exp(-r * r * 40.0) * 1.6;
	float halo = exp(-r * r * 5.0) * 0.22;
	float rays = (exp(-abs(p.y) * 34.0) + exp(-abs(p.x) * 34.0) * 0.6) * (1.0 - smoothstep(0.2, 1.0, r)) * 0.55;
	float a = (core + halo + rays) * amount;
	ALBEDO = SUN * a * 9.0;
	ALPHA = clamp(a, 0.0, 1.0);
}
