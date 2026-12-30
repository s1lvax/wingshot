// The shape an operator's body is drawn in, for every shader that lies on it (operator_body, operator_thermal). The slimmer kits are thicker than
// their mesh and every pack is pressed to the same modest depth, so all eight are the same size to look at.
uniform float limb_bones[6];       // upper arms, forearms, hands: never part of the pack
uniform float head_bones[4];       // neck, head, hands: keep exact face & grip silhouettes when bulk is added
uniform float bulk = 0.0;          // metres pushed outward along normal on slimmer skins for fair visual readability
uniform float pack_from = 0.13;    // metres behind the chest joint where the pack starts
uniform float pack_squash = 0.5;
uniform float unit = 1.0;          // metres per model unit
instance uniform vec3 chest_pos : instance_index(4) = vec3(0.0, 1.2, 0.0);
instance uniform vec3 back_dir : instance_index(5) = vec3(0.0, 0.0, -1.0);

// Where a point of the mesh is drawn, and as w how much of it belongs to the pack without its top flap.
vec4 shaped(vec3 at, vec3 normal, vec4 bones, vec4 weights) {
	float limb = 0.0;
	float keeps = 0.0;
	for (int k = 0; k < 4; k++) {
		for (int j = 0; j < 6; j++) {
			if (abs(limb_bones[j] - bones[k]) < 0.5) { limb += weights[k]; }
		}
		for (int j = 0; j < 4; j++) {
			if (abs(head_bones[j] - bones[k]) < 0.5) { keeps += weights[k]; }
		}
	}
	vec3 rel = (at - chest_pos) * unit;
	// up along the back, so the painted flap stays where it is when the body leans (one that lies flat has none)
	vec3 up = vec3(0.0, 1.0, 0.0) - back_dir * back_dir.y;
	float high = dot(rel, up / max(length(up), 0.3));
	float on_back = step(limb, 0.4) * step(-0.40, high);
	float behind = dot(rel, back_dir);
	float pack = smoothstep(pack_from - 0.02, pack_from + 0.02, behind) * on_back * (1.0 - smoothstep(0.37, 0.41, high));
	at -= back_dir * max(behind - pack_from, 0.0) * pack_squash * on_back / unit;
	return vec4(at + normal * (bulk / unit) * (1.0 - clamp(keeps, 0.0, 1.0)) * (1.0 - pack), pack);
}
