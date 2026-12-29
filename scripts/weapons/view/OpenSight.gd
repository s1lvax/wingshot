class_name OpenSight
extends MeshInstance3D

# The light in an open sight: an amber mark on the glass that stands far away on the barrel's line, as a collimator's
# does. Wherever the eye looks through, it lies where the shot goes; from the hip it is not in the glass at all.
# The Açor has a ring. The Virote has a dot over four bars, for 20, 40, 60 and 80 m: each as far down as the bolt has
# dropped by then, and as wide as an operator's shoulders look from there.

# by model: the middle of the window and its size, in the weapon's space
const AT := {"acor": [Vector3(0, 0.0725, -0.180), Vector2(0.026, 0.021)], "virote": [Vector3(0, 0.151, -0.097), Vector2(0.025, 0.018)]}
const RANGES := [20.0, 40.0, 60.0, 80.0]
const SHOULDERS := 0.5
const CODE := """shader_type spatial;
render_mode unshaded, cull_disabled, depth_draw_never, shadows_disabled, fog_disabled;
uniform float zoom = 1.0;           // how much larger this lens shows an angle than the world's
uniform vec2 bars[4];               // half as wide, how far down; none: the ring
uniform vec3 tint : source_color = vec3(1.0, 0.40, 0.03);
float line(float off, float w) { return smoothstep(w + 0.0006, w - 0.0002, abs(off)); }
// how much of the mark is here when every line of it is `fat` wider
float mark(vec2 p, float fat) {
	float r = length(p);
	float v = line(r, 0.0019 + fat);
	if (bars[0].y > 0.0) {
		for (int i = 0; i < 4; i++) v = max(v, line(p.y + bars[i].y, 0.0008 + fat) * line(p.x, bars[i].x + fat));
		return max(v, line(r - 0.040, 0.0010 + fat) * smoothstep(0.80, 0.86, abs(p.x) / r));
	}
	return max(v, line(r - 0.0165, 0.0014 + fat));
}
void fragment() {
	vec3 ray = transpose(mat3(MODEL_MATRIX)) * mat3(INV_VIEW_MATRIX) * VERTEX;
	vec2 p = ray.xy / max(-ray.z, 0.0001) / zoom;
	float v = mark(p, 0.0);
	ALBEDO = mix(vec3(0.02, 0.01, 0.0), tint * 0.5, v);         // (brighter, the picture's own exposure turns it white)
	ALPHA = max(max(v, 0.55 * mark(p, 0.0010)), 0.02);      // (a dark edge, for bright walls; the glass itself is all but clear)
}"""

static func of(stem: String) -> OpenSight:
	if not AT.has(stem):
		return null
	var s := OpenSight.new()
	var quad := QuadMesh.new()
	quad.size = AT[stem][1]
	s.mesh = quad
	s.position = AT[stem][0]
	s.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	var mat := ShaderMaterial.new()
	mat.shader = Shader.new()
	mat.shader.code = CODE
	var bars := PackedVector2Array()
	for d: float in RANGES:
		bars.append(Vector2(SHOULDERS * 0.5 / d, WeaponDB.bullet_drop(stem, d) / d) if stem == "virote" else Vector2.ZERO)
	mat.set_shader_parameter("bars", bars)
	s.material_override = mat
	return s

# the two lenses' fields of view: the bars are angles in the world, the glass is seen through the weapon's own
func look(own: float, world: float) -> void:
	(material_override as ShaderMaterial).set_shader_parameter("zoom", tan(deg_to_rad(own) * 0.5) / tan(deg_to_rad(world) * 0.5))
