shader_type spatial;
// Operator body. The team colour is painted onto shoulders, upper arms and chest by bone, so it is part of
// the suit (lit like the rest, no glow) and large enough to read at range. A faint edge sheen keeps the
// outline apart from a dark wall.
render_mode cull_back, diffuse_burley, specular_schlick_ggx;

uniform sampler2D albedo_tex : source_color, filter_linear_mipmap_anisotropic;
uniform sampler2D normal_tex : hint_normal, filter_linear_mipmap_anisotropic;
uniform sampler2D rm_tex : filter_linear_mipmap_anisotropic;
uniform float arm_bones[8];      // bone indices painted fully (shoulders, upper arms), -1 unused
uniform float chest_bones[4];    // bone indices painted partly
uniform float far_bones[4];      // belly, hips, neck, head: painted only at range, where the chest alone is a few pixels
uniform float chest_paint = 0.42;
uniform float sheen = 0.065;
uniform float floor_light = 0.075; // least brightness of the painted parts, so they read indoors
instance uniform vec3 team_color : source_color = vec3(0.22, 0.71, 0.79);
instance uniform float paint = 1.0;
// the pack on the back: every skin's pack is pressed to the same modest depth and keeps its own cloth,
// with only the top flap painted, so no skin carries a big flat slab of team colour
uniform float limb_bones[6];       // upper arms, forearms, hands: never part of the pack
uniform float head_bones[4];       // neck, head, hands: keep exact face & grip silhouettes when bulk is added
uniform float bulk = 0.0;          // metres pushed outward along normal on slimmer skins for fair visual readability
uniform float pack_from = 0.13;   // metres behind the chest joint where the pack starts
uniform float pack_squash = 0.5;
uniform float unit = 1.0;         // metres per model unit
instance uniform vec3 chest_pos = vec3(0.0, 1.2, 0.0);
instance uniform vec3 back_dir = vec3(0.0, 0.0, -1.0);

varying float v_paint;
varying float v_far;
varying float v_pack;

void vertex() {
	// far away the patch would be three pixels: it spreads over the whole chest and gets cleaner with
	// distance, smoothly, so the side still reads at 60 m and nothing changes at a step
	v_far = smoothstep(18.0, 55.0, length((MODELVIEW_MATRIX * vec4(VERTEX, 1.0)).xyz));
	float p = 0.0;
	for (int k = 0; k < 4; k++) {
		float bi = float(BONE_INDICES[k]);
		float w = BONE_WEIGHTS[k];
		for (int j = 0; j < 8; j++) {
			if (abs(arm_bones[j] - bi) < 0.5) { p += w; }
		}
		for (int j = 0; j < 4; j++) {
			if (abs(chest_bones[j] - bi) < 0.5) { p += w * mix(chest_paint, 1.0, v_far); }
			if (abs(far_bones[j] - bi) < 0.5) { p += w * v_far; }
		}
	}
	float tw = 0.0;
	for (int k = 0; k < 4; k++) {
		for (int j = 0; j < 6; j++) {
			if (abs(limb_bones[j] - float(BONE_INDICES[k])) < 0.5) { tw += BONE_WEIGHTS[k]; }
		}
	}
	vec3 rel = (VERTEX - chest_pos) * unit;
	float on_back = step(tw, 0.4) * step(-0.40, rel.y);
	float behind = dot(rel, back_dir);
	VERTEX -= back_dir * max(behind - pack_from, 0.0) * pack_squash * on_back / unit;
	float flap = smoothstep(0.37, 0.41, rel.y);
	v_pack = smoothstep(pack_from - 0.02, pack_from + 0.02, behind) * on_back * (1.0 - flap) * (1.0 - v_far);
	if (bulk > 0.0001) {
		float hw = 0.0;
		for (int k = 0; k < 4; k++) {
			float bi = float(BONE_INDICES[k]);
			for (int j = 0; j < 4; j++) {
				if (abs(head_bones[j] - bi) < 0.5) { hw += BONE_WEIGHTS[k]; }
			}
		}
		VERTEX += NORMAL * (bulk / unit) * (1.0 - clamp(hw, 0.0, 1.0)) * (1.0 - v_pack);
	}
	v_paint = clamp(p, 0.0, 1.0) * paint;
}

void fragment() {
	vec3 base = texture(albedo_tex, UV).rgb;
	vec3 rm = texture(rm_tex, UV).rgb;
	float luma = dot(base, vec3(0.299, 0.587, 0.114));
	// the pack is worn canvas, whatever colour the skin's texture gave it; only its top flap keeps colour
	base = mix(base, luma * vec3(0.62, 0.58, 0.50), v_pack * 0.85);
	// paint keeps the wear of the texture underneath: dark scratches stay dark
	vec3 painted = team_color * mix(0.30 + 1.25 * luma, 0.85, v_far * 0.7);
	// at range the colour is cleaner and a little lighter, so a cool colour stands off a hazy street as a warm one does
	painted = mix(painted, team_color * 1.15 + 0.06, v_far * 0.6);
	float k = smoothstep(0.2, 0.7, v_paint) * mix(0.7, 0.92, v_far) * (1.0 - v_pack);
	ALBEDO = mix(base, painted, k);
	ROUGHNESS = mix(rm.g, max(rm.g, 0.62), k);
	METALLIC = rm.b * (1.0 - k * 0.7);
	NORMAL_MAP = texture(normal_tex, UV).rgb;
	float edge = pow(1.0 - clamp(dot(NORMAL, VIEW), 0.0, 1.0), 3.0);
	EMISSION = vec3(sheen * edge) + painted * floor_light * k;
}
