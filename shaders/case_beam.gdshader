shader_type spatial;
// The light that stands out of an open supply case: an open cone, one additive surface, no light or shadow pass (see
// SupplyCase.beam). With `prism` it is what a Prestige Vault and a Mythic thing give: it turns through the colours of the
// tier, dark strands wind up through it and sparks go with them.
render_mode unshaded, blend_add, cull_disabled, depth_draw_never, shadows_disabled;
#include "res://shaders/mythic.gdshaderinc"

uniform vec4 tint : source_color; // a: how strong it is
uniform float prism : hint_range(0.0, 1.0) = 0.0;
uniform float motion_scale = 1.0;

void fragment() {
	float h = 1.0 - UV.y;
	float falloff = (1.0 - h) * (1.0 - h);
	float shaft = pow(0.5 + 0.5 * cos(UV.x * 87.9646), 8.0);
	vec3 col = tint.rgb * 2.0;
	float a = falloff * (0.50 + 0.45 * shaft);
	if (prism > 0.0) {
		float t = TIME * motion_scale + 9.0;
		float round = UV.x * 6.28318;
		float turn = fract(UV.x + h * 0.40 - t * 0.05) * 3.0;
		vec3 hue = turn < 1.0 ? mix(vec3(1.0, 0.027, 0.124), vec3(0.296, 0.047, 1.0), turn)
			: (turn < 2.0 ? mix(vec3(0.296, 0.047, 1.0), vec3(1.0, 0.479, 0.054), turn - 1.0) : mix(vec3(1.0, 0.479, 0.054), vec3(1.0, 0.027, 0.124), turn - 2.0));
		float wind = m_cloud(vec2(cos(round + h * 3.0 - t * 0.35), sin(round + h * 3.0 - t * 0.35)) * 2.1 + vec2(0.0, 5.0 - h * 2.6 + t * 0.5));
		float ribs = pow(0.5 + 0.5 * cos(round * 9.0 + h * 5.0 - t * 0.8), 6.0);
		float body = pow(abs(dot(NORMAL, VIEW)), 1.4); // clear towards its rim, as a body of light is
		vec2 q = vec2(UV.x * 34.0, h * 9.0 - t * 0.9);
		vec2 cell = floor(q);
		float s = m_hash(mod(cell.x, 34.0) * 3.1 + cell.y * 47.0);
		vec2 off = (q - cell - 0.25 - 0.5 * vec2(m_hash(s * 91.0), m_hash(s * 53.0))) * vec2(1.0, 0.45);
		float spark = exp(-dot(off, off) * 160.0) * step(0.72, s) * (0.6 + 0.4 * sin(t * 7.0 + s * 50.0));
		vec3 light = hue * (0.35 + 1.9 * smoothstep(0.30, 0.78, wind)) * (0.62 + 0.75 * ribs) * body + mix(hue, vec3(1.0, 0.9, 0.86), 0.6) * spark * 3.0;
		// it begins higher on the side towards the eye: the hole in the case is to stay black (the side of a cylinder has only
		// the upper half of the picture: UV.y is 0.5 at its foot)
		float high = 1.0 - UV.y * 2.0;
		light *= pow(max(UV.y, 0.0), 1.35) * (FRONT_FACING ? smoothstep(0.05, 0.28, high) : smoothstep(0.0, 0.10, high));
		col = mix(col * a, light, prism);
		a = sqrt(clamp(max(col.r, max(col.g, col.b)), 0.0001, 1.0)); // what gives no light must not cover the page either
		col /= a;
	}
	ALBEDO = col;
	ALPHA = tint.a * a * smoothstep(0.0, 0.34, SCREEN_UV.y); // (it is gone before it comes to the edge of the picture)
}
