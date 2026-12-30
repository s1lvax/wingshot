shader_type spatial;
// A smoke grenade's cloud, one camera-facing puff per instance, as wide as `puff_tex`. Dark smoke shows a bright wall behind
// it sooner than pale smoke does, so a puff is never thinner than its texture and COLOR say, and thicker in between: the
// lumps only fray that. The rest is light: every puff is a lumpy ball, dark in its creases.
// INSTANCE_CUSTOM: x turn in radians, y seed. COLOR: shade, and how much of it is there.
render_mode blend_mix, depth_draw_never, cull_disabled, shadows_disabled, specular_disabled, skip_vertex_transform;
uniform sampler2D puff_tex : repeat_disable, filter_linear_mipmap;
uniform sampler2D billow_tex : repeat_enable, filter_linear_mipmap;
uniform sampler2D billow_normal : hint_normal, repeat_enable, filter_linear_mipmap;
const vec3 SLATE = vec3(0.26, 0.315, 0.385);
varying vec2 v_at;
varying flat vec2 v_turn;
varying flat float v_seed;

void vertex() {
	v_turn = vec2(cos(INSTANCE_CUSTOM.x), sin(INSTANCE_CUSTOM.x));
	v_seed = INSTANCE_CUSTOM.y;
	vec2 at = mat2(v_turn, vec2(-v_turn.y, v_turn.x)) * VERTEX.xy;
	v_at = at * 2.0;
	VERTEX = (VIEW_MATRIX * vec4(MODEL_MATRIX[3].xyz, 1.0)).xyz + vec3(at * length(MODEL_MATRIX[0].xyz), 0.0);
	NORMAL = vec3(0.0, 0.0, 1.0);
}

void fragment() {
	float soft = texture(puff_tex, UV).a;
	vec2 q = UV * 0.6 + vec2(v_seed * 7.3, v_seed * 3.1 + TIME * 0.012);
	float lump = texture(billow_tex, q).r;
	vec2 slope = texture(billow_normal, q).xy * 2.0 - 1.0;
	slope = mat2(v_turn, vec2(-v_turn.y, v_turn.x)) * slope;
	NORMAL = normalize(vec3(v_at * 0.75 + slope * 1.1, sqrt(max(0.05, 1.0 - dot(v_at, v_at) * 0.8))));
	float crease = mix(0.38, 1.15, smoothstep(0.12, 0.8, lump)) * (0.86 + 0.2 * v_at.y);
	ALBEDO = COLOR.rgb * SLATE * crease;
	EMISSION = vec3(0.040, 0.047, 0.056) * crease;      // in an unlit room it is still grey to the eye, never a black hole
	ROUGHNESS = 1.0;
	float a = soft * COLOR.a;
	ALPHA = min(a + a * (1.0 - a) * mix(0.6, 1.7, lump), 1.0);
}

// Light goes round it, loses most of its colour in it, and a strong sun does not bleach it.
void light() {
	vec3 c = LIGHT_COLOR / PI;
	float much = dot(c, vec3(0.3, 0.6, 0.1));
	c = mix(vec3(much), c, LIGHT_IS_DIRECTIONAL ? 0.3 : 0.8) / (1.0 + 0.25 * much);
	float round = clamp(dot(NORMAL, LIGHT) * 0.6 + 0.4, 0.0, 1.0);
	DIFFUSE_LIGHT += c * round * round * ATTENUATION;
}
