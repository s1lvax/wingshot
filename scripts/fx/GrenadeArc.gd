class_name GrenadeArc
extends MeshInstance3D
## The flight of the throwable in the hand (MatchManager.predict_throw): a line of dashes along it, a diamond where it
## strikes something, a ring where it lands with the reach of what it does around it, or a cross where it goes off in
## the air. Every part is a ribbon turned to the eye, so it is as crisp across the street as at the feet.

const TINT := {"smoke": Color(0.86, 0.94, 1.0, 0.82), "flash": Color(1.0, 0.93, 0.68, 0.86), "molly": Color(1.0, 0.54, 0.22, 0.88)}
const CLEAR_M := 0.45  # the line fades in over this much of it: it starts right in front of the eyes
const LIFT_M := 0.03   # what lies on a floor, off it
const RING_M := 0.32
const MARK := 0.02     # a bounce, metres for each metre away: as small on the screen at the feet as down the street
const REACH := 0.14    # how much of the line's ink the outer circle has (light adds up linear: this is about a third to the eye)
const MARCH := 1.1     # dashes a second

const SHADER := "shader_type spatial;
render_mode unshaded, cull_disabled, depth_draw_never, shadows_disabled, fog_disabled;
uniform float march = 0.0;
void fragment() {
	float across = abs(UV.x);
	float line = 1.0 - smoothstep(0.45, 0.7, across); // the ink, with a dark rim that keeps it readable on pale stone
	float s = UV.y / 0.6 - march;
	float dash = smoothstep(0.0, 0.08, fract(s)) - smoothstep(0.6, 0.68, fract(s));
	dash = mix(dash, 0.6, clamp(fwidth(s) * 2.0 - 0.4, 0.0, 1.0)); // too far, or seen from its end: no flicker
	ALBEDO = mix(vec3(0.02), COLOR.rgb, line);
	ALPHA = COLOR.a * (1.0 - smoothstep(0.75, 1.0, across)) * mix(0.6, 1.0, line) * (UV.y < 0.0 ? 1.0 : mix(0.05, 1.0, dash));
}"

var _ink := ShaderMaterial.new()
var _ribbons := ImmediateMesh.new()
var _march := 0.0
var _eye := Vector3.ZERO
var _right := Vector3.RIGHT

func _init() -> void:
	_ink.shader = Shader.new()
	_ink.shader.code = SHADER
	_ink.render_priority = 101 # over the fog, which is laid over everything else at 100 by the depth behind it
	mesh = _ribbons
	top_level = true
	layers = 1
	cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	visible = false

## Shows a flight as seen from here. An empty one shows nothing.
func show_flight(flight: Dictionary, type: String, eye: Transform3D, delta: float) -> void:
	visible = not flight.is_empty()
	if not visible:
		return
	_eye = eye.origin
	_right = eye.basis.x
	if not GameConfig.reduce_motion:
		_march = fmod(_march + delta * MARCH, 1.0)
		_ink.set_shader_parameter("march", _march)
	_ribbons.clear_surfaces()
	var tint: Color = TINT[type]
	var path: PackedVector3Array = flight["points"].duplicate()
	var bounces: Array = flight["bounces"]
	for i in range(bounces.size() - 1, -1, -1):
		path.insert(int(bounces[i]["at"]), bounces[i]["pos"]) # the line goes right up to the wall, between two ticks
	var hand_off: Vector3 = eye.basis.x * 0.22 - eye.basis.y * 0.14
	var first_stop: int = int(bounces[0]["at"]) if not bounces.is_empty() else path.size() - 1
	var d := 0.0
	for i in first_stop:
		if i > 0:
			d += path[i].distance_to(path[i - 1])
		var w := pow(maxf(0.0, 1.0 - d / 4.5), 2.0)
		if w <= 0.0:
			break
		path[i] += hand_off * w
	_ribbon(path, tint, true)
	for b: Dictionary in bounces:
		_ribbon(_loop(b["pos"], b["normal"], clampf(_eye.distance_to(b["pos"]) * MARK, 0.03, 0.3), 4), tint)
	var end: Vector3 = flight["end_pos"] + flight["end_normal"] * LIFT_M
	if flight["airburst"]:
		var arm := maxf(RING_M, _eye.distance_to(end) * MARK * 1.5) # (against the sky there is nothing to find it by)
		for axis: Vector3 in [Vector3.RIGHT, Vector3.UP, Vector3.BACK]:
			_ribbon(PackedVector3Array([end - axis * arm, end + axis * arm]), tint)
	else:
		_ribbon(_loop(end, flight["end_normal"], RING_M, 32), tint)
	if type != "flash" and not (type == "molly" and flight["airburst"]): # (a molly that high up fizzles: no fire)
		_ribbon(_loop(end, flight["end_normal"], flight["radius"], 72), Color(tint, tint.a * REACH))

## A closed line around a point, flat on what the normal stands on.
static func _loop(at: Vector3, normal: Vector3, radius: float, corners: int) -> PackedVector3Array:
	var x := normal.cross(Vector3.RIGHT if absf(normal.x) < 0.9 else Vector3.UP).normalized() * radius
	var y := normal.cross(x)
	var out := PackedVector3Array()
	for i in corners + 1:
		out.append(at + x * cos(TAU * i / corners) + y * sin(TAU * i / corners))
	return out

func _ribbon(path: PackedVector3Array, color: Color, flight: bool = false) -> void:
	var last := path.size() - 1
	var closed := not flight and last > 1
	var side := _right
	var run := 0.0
	color = color.srgb_to_linear()
	_ribbons.surface_begin(Mesh.PRIMITIVE_TRIANGLE_STRIP, _ink)
	for i in last + 1:
		var p := path[i]
		var before := path[last - 1 if closed and i == 0 else maxi(i - 1, 0)]
		var after := path[1 if closed and i == last else mini(i + 1, last)]
		var to_eye := _eye - p
		var across := (after - before).normalized().cross(to_eye.normalized())
		if across.length() > 0.002: # (seen from its very end a line has no sides: it keeps the last ones)
			across = across.normalized()
			side = -across if flight and across.dot(side) < 0.0 else across
		run += p.distance_to(path[maxi(i - 1, 0)])
		var ink := Color(color, color.a * (smoothstep(0.0, CLEAR_M, run) if flight else 1.0))
		var half := side * (0.003 + to_eye.length() * 0.0045)
		for edge: float in [-1.0, 1.0]:
			_ribbons.surface_set_color(ink)
			_ribbons.surface_set_uv(Vector2(edge, run if flight else -1.0))
			_ribbons.surface_add_vertex(p + half * edge)
	_ribbons.surface_end()
