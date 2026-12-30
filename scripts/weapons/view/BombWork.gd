class_name BombWork
extends Node3D

# What the hands work with at the bomb, in the eye's space: the bomb itself while it is planted; a wire and the Karambit
# while it is taken apart. The moves are "plant" and "defuse" in sets/Body.gd.

const BODY := preload("res://scripts/weapons/view/sets/Body.gd")
const WIRES: Array[Color] = [Color(0.55, 0.04, 0.03), Color(0.50, 0.40, 0.05), Color(0.05, 0.13, 0.45), Color(0.62, 0.60, 0.55)]

var moved := Transform3D.IDENTITY                    # how far the bomb is from where its poses are written for
var _case: Node3D
var _knife: Node3D
var _knife_id := "knife"
var _wire: MeshInstance3D
var _paint: StandardMaterial3D
var _rest: Transform3D
var _count := 0
var _age := 0.0                                      # how far into the first round of it

func _init(rig: ViewmodelRig, defusing: bool, knife_id: String = "knife") -> void:
	if defusing:
		_knife_id = "butterfly" if knife_id == "butterfly" else "knife"
		_knife = (load(WeaponDB.get_model_path(_knife_id, rig.finish)) as PackedScene).instantiate()
		SkinCatalog.apply_skin(_knife, rig.finish if rig.finish != "" else WeaponDB.local_finish(_knife_id))
		add_child(_knife)
		_wire = MeshInstance3D.new()
		var m := CylinderMesh.new()
		m.top_radius = 0.0017
		m.bottom_radius = 0.0017
		m.height = 1.0
		m.radial_segments = 8
		m.rings = 1
		_paint = StandardMaterial3D.new()
		_paint.roughness = 0.45
		_wire.mesh = m
		_wire.material_override = _paint
		add_child(_wire)
		return
	var b: Dictionary = BODY.BOMB
	_rest = Transform3D(ViewmodelRig._euler(b["rot"]), b["at"])
	_case = Node3D.new()
	var model := (load(b["scene"]) as PackedScene).instantiate() as Node3D
	model.scale = Vector3.ONE * float(b["scale"])
	_case.add_child(model)
	add_child(_case)

# before the hands are placed: where the bomb is now
func pose(clip: Dictionary, t: float) -> void:
	if _case == null:
		return
	var m := ViewClip.at(clip["case"], t)
	# every key gives a little under the finger
	var beat := t / BODY.KEY_SEC
	var press := exp(-pow((beat - roundf(beat)) * 5.0, 2.0)) if _typing(t) else 0.0
	_case.transform = Transform3D(ViewmodelRig._euler((m[1] as Vector3) + Vector3(-0.35 * press, 0, 0)) * _rest.basis, _rest.origin + (m[0] as Vector3) + Vector3(0, -0.0012 * press, 0))
	moved = _case.transform * _rest.affine_inverse()

static func _typing(t: float) -> bool:
	return t > 0.60 and t < 2.44

# the typing finger: how far it is from the middle of the pad, in the eye's space
func finger(t: float) -> Vector3:
	if _case == null or not _typing(t):
		return Vector3.ZERO
	var beat := t / BODY.KEY_SEC
	var i := int(beat)
	var u := beat - i
	var key: Vector2 = BODY.KEYS[i % BODY.KEYS.size()].lerp(BODY.KEYS[(i + 1) % BODY.KEYS.size()], smoothstep(0.12, 0.72, u))
	var up := 0.015 * smoothstep(0.03, 0.40, u) * (1.0 - smoothstep(0.66, 0.99, u))
	return _rest.basis * Vector3(key.x, up, key.y)

# after them: the knife in the right hand, the wire from the left one down to where the bomb is
func follow(rig: ViewmodelRig, clip: Dictionary, t: float) -> void:
	if _knife == null:
		return
	var eye := rig._pivot.transform
	_age = maxf(_age, t)
	var turned := 180.0
	if rig._kind == "knife":                                  # it is in that hand already: only turned over
		turned = 180.0 * smoothstep(0.0, 0.20, _age)
		rig._model.visible = false
	_knife.visible = rig._kind == "knife" or _age > 0.10      # (when what the hand held is out of the way)
	if _knife_id == "butterfly":
		_knife.transform = eye * rig._right.transform * Transform3D(Basis.IDENTITY, Vector3(-0.0145, -0.019, 0.011))
	else:
		_knife.transform = eye * rig._right.transform * rig._karambit.knife_in_hand(rig._right, 0.0, turned)
	var c: PackedFloat32Array = rig._seen["L"][1]
	var from: Vector3 = eye * (rig._left.transform * (rig._left.finger_points("index", c[3], c[4], c[5])[0][3] as Vector3))
	if not clip.has("wire"):
		_wire.visible = false
		return
	var span: Array = clip["wire"]
	_wire.visible = t > float(span[0])
	var to := Vector3(-0.030, -0.42, -0.62)
	if t > float(span[1]):                                    # cut: what is left of it in the fingers
		to = from + (to - from).normalized().slerp(Vector3.DOWN, 0.5) * 0.045
	if t < float(span[0]) and _paint.albedo_color != WIRES[_count % WIRES.size()]:
		_paint.albedo_color = WIRES[_count % WIRES.size()]
	elif t > float(span[1]) and _paint.albedo_color == WIRES[_count % WIRES.size()]:
		_count += 1                                           # (the next colour, once this one is out of sight)
	var d := to - from
	_wire.transform = Transform3D(Basis(Quaternion(Vector3.DOWN, d.normalized())) * Basis.from_scale(Vector3(1, d.length(), 1)), from + d * 0.5)
