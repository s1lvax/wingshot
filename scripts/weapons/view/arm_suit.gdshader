shader_type spatial;
render_mode cull_back;

// The first-person arm in the operator's suit. The pictures come from tools/blender/build_hand.py: detail_tex is the
// sculpt's colour with every material's middle tone divided out, so a dye times it is worn leather or cloth in that
// colour. The vertices say what a piece is: red the sleeve, green the wrist strap, blue the knuckle guard, black the
// glove, half green the strap's inside. orm_tex: R shade in the folds, G roughness, B the sleeve's stripe (the side's colour) or the glove's hard ribs.

uniform sampler2D detail_tex : source_color, filter_linear_mipmap_anisotropic, repeat_disable;
uniform sampler2D normal_tex : hint_normal, filter_linear_mipmap_anisotropic, repeat_disable;
uniform sampler2D orm_tex : hint_default_white, filter_linear_mipmap_anisotropic, repeat_disable;
uniform vec3 glove = vec3(0.03);
uniform vec3 sleeve = vec3(0.06);
uniform vec3 strap = vec3(0.02);
uniform vec3 plate = vec3(0.05);
uniform vec3 trim = vec3(0.02, 0.30, 0.38);
uniform vec3 patch = vec3(0.0);                 // a second colour in soft blots on the sleeve (camouflage)
uniform float patches = 0.0;
uniform float gloss = 0.0;                      // 0 dry leather and cloth, 1 oiled and wet-looking
uniform float plate_metal = 0.0;
uniform float relief = 1.0;
uniform float wear = 0.85;                      // how strongly the glove shows its scuffs and creases

const float TWILL = 1500.0;                     // threads across the whole picture

varying float shine;                            // how much the surface mirrors, for the lights below

float hash(vec2 p) {
	return fract(sin(dot(p, vec2(127.1, 311.7))) * 43758.5453);
}

float blot(vec2 p) {
	vec2 i = floor(p);
	vec2 f = fract(p);
	f = f * f * (3.0 - 2.0 * f);
	return mix(mix(hash(i), hash(i + vec2(1.0, 0.0)), f.x), mix(hash(i + vec2(0.0, 1.0)), hash(i + vec2(1.0, 1.0)), f.x), f.y);
}

void fragment() {
	vec3 orm = texture(orm_tex, UV).rgb;
	float inside = smoothstep(0.25, 0.45, COLOR.g) * (1.0 - smoothstep(0.55, 0.75, COLOR.g));
	vec3 worn = mix(vec3(1.0), texture(detail_tex, UV).rgb * 4.0, mix(wear, 0.62, COLOR.r));
	float hard = max(COLOR.b, orm.b * (1.0 - COLOR.r) * (1.0 - COLOR.g));
	float stripe = orm.b * COLOR.r;
	vec3 cloth = sleeve;
	if (patches > 0.0) {
		float b = blot(UV * vec2(17.0, 21.0)) * 0.62 + blot(UV * vec2(41.0, 47.0) + 7.0) * 0.38;
		cloth = mix(sleeve, patch, smoothstep(0.50, 0.56, b) * patches);
	}
	vec3 dye = mix(mix(glove, cloth, COLOR.r), strap, COLOR.g);
	dye = mix(mix(dye, plate, hard), trim, stripe);
	NORMAL_MAP = texture(normal_tex, UV).rgb;
	NORMAL_MAP_DEPTH = relief * mix(1.0, 0.72, COLOR.r);      // (a jacket, not scales)
	// no shadows fall on the arms: the folds are darkened by their own shade, and what faces down is darker
	float up = (INV_VIEW_MATRIX * vec4(NORMAL, 0.0)).y;
	float shade = orm.r * orm.r;
	ALBEDO = dye * worn * mix(0.30, 1.0, shade) * mix(0.45, 1.0, smoothstep(-0.7, 0.75, up));
	// dry canvas in a fine twill, faded where it would only shimmer
	float cloth_on = COLOR.r * (1.0 - stripe * 0.5);
	float line = (UV.x + UV.y) * TWILL;
	float seen = 1.0 - smoothstep(0.20, 0.55, fwidth(line));
	float fleck = blot(UV * vec2(310.0, 270.0)) - 0.5;
	ALBEDO *= 1.0 + cloth_on * (fleck * 0.22 + (abs(fract(line) - 0.5) * 2.0 - 0.5) * 0.30 * seen);
	// matte all over: worn leather a little smoother where hands and guns rub it, the guard a dull hard shell
	float light = dot(worn, vec3(0.333));
	float leather = clamp(mix(0.64, 0.80, smoothstep(0.35, 0.85, orm.g)) - 0.05 * clamp(light - 1.0, -0.5, 1.0), 0.60, 0.82);
	float rough = mix(leather, 0.88, COLOR.r);
	rough = mix(rough, 0.54, hard * 0.85);
	ROUGHNESS = mix(rough, 0.34, gloss * (1.0 - COLOR.r * 0.6));
	METALLIC = hard * plate_metal;
	// (dry cloth mirrors next to nothing: with the usual half the open sky lays a grey film over dark dyes)
	shine = mix(mix(0.26, 0.12, COLOR.r), 0.40, max(hard, gloss));
	// down inside the strap it is dark
	ALBEDO *= 1.0 - 0.92 * inside;
	shine *= 1.0 - inside;
	ROUGHNESS = mix(ROUGHNESS, 1.0, inside);
	SPECULAR = shine;
	AO = shade * (1.0 - 0.9 * inside);
	AO_LIGHT_AFFECT = 0.25;
}

// Worn leather and cloth under a light from behind: the engine's own highlight starts at full strength the moment a
// surface turns past the light, which draws ragged bright patches along folds. This one grows in.
void light() {
	float nl = dot(NORMAL, LIGHT);
	float nv = clamp(dot(NORMAL, VIEW), 0.08, 1.0);
	vec3 h = normalize(LIGHT + VIEW);
	float nh = clamp(dot(NORMAL, h), 0.0, 1.0);
	float lh = clamp(dot(LIGHT, h), 0.0, 1.0);
	float a = ROUGHNESS * ROUGHNESS;
	float d = nh * nh * (a * a - 1.0) + 1.0;
	float lobe = a * a / (PI * d * d);
	float c = clamp(nl, 0.0, 1.0);
	float hide = 0.5 / mix(2.0 * c * nv, c + nv, a);
	vec3 f0 = mix(vec3(0.16 * shine * shine), ALBEDO, METALLIC);
	vec3 f = f0 + max(vec3(min(1.0, dot(f0, vec3(16.5)))) - f0, vec3(0.0)) * pow(1.0 - lh, 5.0);
	// a little of the light creeps round the edge, as it does over fibres
	float wrap = clamp((nl + 0.12) / 1.12, 0.0, 1.0);
	DIFFUSE_LIGHT += wrap * wrap * mix(1.0, 1.12, c) * ATTENUATION * LIGHT_COLOR / PI;
	SPECULAR_LIGHT += lobe * hide * f * c * smoothstep(0.0, 0.35, nl) * SPECULAR_AMOUNT * ATTENUATION * LIGHT_COLOR;
}
