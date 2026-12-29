class_name HandRig
extends Node3D

# One first-person arm: the gloved hand and sleeve (assets/models/hands/arm.glb, tools/blender/build_hand.py), posed
# by code. The left arm is the same mesh mirrored. Everything here works in "hand space" (the file's own: metres,
# fingers along -Y, back of the hand +X, thumb side -Z) and in the space of the weapon model; for the left arm that
# space is the weapon mirrored in X, so one solver serves both hands.
#
# A hand's pose is 20 angles: three for each finger from the knuckle out (thumb, index, middle, ring, little), then the
# thumb's swing across the palm and how far each of the four fingers is spread from the middle one.

const ARM_SCENE := "res://assets/models/hands/arm.glb"
const RIG_JSON := "res://assets/models/hands/hand_rig.json"
const FINGERS: Array[String] = ["thumb", "index", "middle", "ring", "pinky"]
const ANGLES := 20
const SWING := 15                                 # where the thumb's swing sits; the four spreads follow it
# How far each joint may close, degrees (thumb: base, middle, tip; fingers: knuckle, middle, tip)
const LIMIT := {"thumb": [50.0, 55.0, 75.0], "index": [88.0, 104.0, 66.0], "middle": [88.0, 104.0, 66.0], "ring": [88.0, 104.0, 66.0], "pinky": [88.0, 104.0, 66.0]}
const SWING_AXIS := Vector3(0.0, 0.594, -0.804)   # the thumb swings straight out in front of the palm
const MIRROR := Basis(Vector3(-1, 0, 0), Vector3(0, 1, 0), Vector3(0, 0, 1))
const WRIST_BEND := 62.0                          # degrees the hand may turn off the forearm's line
const ARM_ROLL := 78.0                            # degrees the elbow end may lag behind a hand that rolls over
# the arm's bones from the wrist out, and how much of that lag each takes
const FOREARM := [["forearm_twist", 0.12], ["forearm_mid", 0.55], ["forearm", 1.0]]

static var _rig: Dictionary = {}
static var PALM := v3(rig()["palmAt"])            # the hollow of the palm, on the glove's surface

var mirrored := false
var skeleton: Skeleton3D
var _arm: Node3D
var _bone: Dictionary = {}            # bone name -> index
var _joint: Dictionary = {}           # finger -> Array of {idx, half, at, to, axis, side axis (hand space), local axes, rest, radius, back}
var _wrist_at := Vector3.ZERO
var _arm_axis := Vector3.UP
var _arm_rest: Array[Transform3D] = []
var _wrist_half := -1
var _wrist_half_rest := Transform3D.IDENTITY
var curl := PackedFloat32Array()      # the angles in radians as applied now
var _posed := false

static func rig() -> Dictionary:
	if _rig.is_empty():
		_rig = JSON.parse_string(FileAccess.get_file_as_string(RIG_JSON))
	return _rig

static func v3(a: Array) -> Vector3:
	return Vector3(a[0], a[1], a[2])

func _init(is_left: bool = false) -> void:
	mirrored = is_left

func _ready() -> void:
	_arm = (load(ARM_SCENE) as PackedScene).instantiate()
	add_child(_arm)
	skeleton = _arm.find_child("Skeleton3D", true, false) as Skeleton3D
	for i in skeleton.get_bone_count():
		_bone[skeleton.get_bone_name(i)] = i
	var r := rig()
	_arm_axis = v3(r["armAxis"]).normalized()
	_wrist_at = v3(r["wrist"])
	for a: Array in FOREARM:
		_arm_rest.append(skeleton.get_bone_global_rest(_bone[a[0]]))
	_wrist_half = _bone["wrist_half"]
	_wrist_half_rest = skeleton.get_bone_global_rest(_wrist_half)
	curl.resize(ANGLES)
	for f in FINGERS:
		var list: Array = []
		for s: Dictionary in r["fingers"][f]["segments"]:
			var idx: int = _bone[s["bone"]]
			var axis := v3(s["bend"]).normalized()
			var back := v3(s["back"]).normalized()
			var at := v3(s["at"])
			var to := v3(s["to"])
			# closing a joint must carry the fingertip towards the palm
			var toward := (PALM + Vector3(-0.03, -0.03, 0.0) - to) if f != "thumb" else (PALM + Vector3(0.0, -0.04, 0.02) - to)
			if (Basis(axis, 0.3) * (to - at) - (to - at)).dot(toward) < 0.0:
				axis = -axis
			# the first joint also moves sideways: the thumb swings in front of the palm, a finger spreads from its neighbour
			var side := Vector3.ZERO
			if list.is_empty():
				side = SWING_AXIS if f == "thumb" else (back if f == "index" else -back)
			var inv := skeleton.get_bone_global_rest(idx).basis.inverse()
			list.append({"idx": idx, "half": _bone.get(str(s["bone"]) + "_half", -1), "at": at, "to": to, "axis": axis, "side": side, "radius": float(s["radius"]),
				"back": back, "local_axis": (inv * axis).normalized(), "local_side": (inv * side).normalized() if side != Vector3.ZERO else Vector3.UP,
				"rest": skeleton.get_bone_rest(idx).basis.get_rotation_quaternion()})
		_joint[f] = list

# a point on the forearm's own line, so far from the wrist, as it lies with a straight wrist (hand space)
func forearm_point(dist: float) -> Vector3:
	return _wrist_at + _arm_axis * dist

func set_layers(bits: int) -> void:
	for m in _arm.find_children("*", "MeshInstance3D", true, false):
		(m as MeshInstance3D).layers = bits
		(m as MeshInstance3D).extra_cull_margin = 2.0

func set_material(mat: Material) -> void:
	for m in _arm.find_children("*", "MeshInstance3D", true, false):
		(m as MeshInstance3D).material_override = mat

# ---- forward kinematics in hand space ---------------------------------------------------------------------------

# Where the joints of one finger are for its angles: [at0, at1, at2, tip], and the 'back' direction of each segment
func finger_points(f: String, a0: float, a1: float, a2: float, side: float = 0.0) -> Array:
	var j: Array = _joint[f]
	var t := Transform3D.IDENTITY
	var pts: Array = []
	var backs: Array = []
	var ang := [a0, a1, a2]
	for k in 3:
		var at: Vector3 = j[k]["at"]
		var turn := Basis(j[k]["axis"], ang[k])
		if k == 0 and side != 0.0:
			turn = Basis(j[k]["side"], side) * turn
		t = t * Transform3D(Basis.IDENTITY, at) * Transform3D(turn, Vector3.ZERO) * Transform3D(Basis.IDENTITY, -at)
		pts.append(t * at)
		backs.append(t.basis * (j[k]["back"] as Vector3))
	pts.append(t * (j[2]["to"] as Vector3))
	return [pts, backs]

# ---- closing the hand on a weapon -------------------------------------------------------------------------------

# Closes the fingers until they touch `mesh`. `hand` is the hand frame in the mesh's space (for the left arm: in
# the mirrored space). Options: skip (fingers left open), open (fixed angles in degrees by finger),
# index_to (a point the index fingertip pad should reach), pad (extra clearance in metres), side (degrees: the thumb's
# swing and the fingers' spread, by finger)
func solve_grasp(mesh: TriangleMesh, hand: Transform3D, opt: Dictionary = {}) -> PackedFloat32Array:
	var out := PackedFloat32Array()
	out.resize(ANGLES)
	var pad: float = opt.get("pad", 0.0)
	var fixed: Dictionary = opt.get("open", {})
	var sides: Dictionary = opt.get("side", {})
	for fi in FINGERS.size():
		var f := FINGERS[fi]
		var side := deg_to_rad(float(sides.get(f, 0.0)))
		out[SWING + fi] = side
		if fixed.has(f):
			for k in 3:
				out[fi * 3 + k] = deg_to_rad(float(fixed[f][k]))
			continue
		if f == "index" and opt.has("index_to"):
			var best := _reach(f, hand.affine_inverse() * (opt["index_to"] as Vector3), side)
			for k in 3:
				out[fi * 3 + k] = best[k]
			continue
		var ang := [0.0, 0.0, 0.0]
		var lim: Array = LIMIT[f]
		var step := deg_to_rad(3.0)
		for k in 3:
			var prev_tip: Vector3 = _contact_points(f, ang, k, hand, pad, side)[1]
			while ang[k] + step <= deg_to_rad(lim[k]):
				ang[k] += step
				var seg := _contact_points(f, ang, k, hand, pad, side)
				if _hits(mesh, seg[0], seg[1]) or _hits(mesh, prev_tip, seg[1]) or _hits(mesh, seg[2], seg[3]):
					ang[k] -= step
					break
				prev_tip = seg[1]
		# a finger that found nothing to hold relaxes into a loose curl instead of a fist
		if is_equal_approx(ang[0], deg_to_rad(lim[0]) - fmod(deg_to_rad(lim[0]), step)) and f != "thumb":
			ang = [deg_to_rad(38.0), deg_to_rad(52.0), deg_to_rad(30.0)]
		for k in 3:
			out[fi * 3 + k] = ang[k]
	return out

func _contact_points(f: String, ang: Array, k: int, hand: Transform3D, pad: float, side: float) -> Array:
	var fp := finger_points(f, ang[0], ang[1], ang[2], side)
	var pts: Array = fp[0]
	var back: Vector3 = fp[1][k]
	var r: float = float(_joint[f][k]["radius"]) + pad
	var a: Vector3 = pts[k]
	var b: Vector3 = pts[k + 1]
	# the pad side of the segment (towards the palm), and its centre line
	return [_to_mesh(hand * (a.lerp(b, 0.25) - back * r)), _to_mesh(hand * (b - back * r)), _to_mesh(hand * a.lerp(b, 0.3)), _to_mesh(hand * b)]

func _to_mesh(p: Vector3) -> Vector3:
	return Vector3(-p.x, p.y, p.z) if mirrored else p

func _hits(mesh: TriangleMesh, a: Vector3, b: Vector3) -> bool:
	if mesh == null:
		return false
	return not WeaponView.seg_hit(mesh, a, b).is_empty()

# Index finger angles that put the pad of the fingertip on a point (hand space)
func _reach(f: String, target: Vector3, side: float = 0.0) -> Array:
	var best := [0.0, 0.0, 0.0]
	var best_d := 1e9
	var lim: Array = LIMIT[f]
	for i in 24:
		var a0 := deg_to_rad(-12.0 + (float(lim[0]) + 12.0) * i / 23.0)
		for j2 in 24:
			var a1 := deg_to_rad(float(lim[1]) * j2 / 23.0)
			var a2 := a1 * 0.45
			var fp := finger_points(f, a0, a1, a2, side)
			var tip: Vector3 = fp[0][3]
			var prev: Vector3 = fp[0][2]
			var pad_pt := tip.lerp(prev, 0.45) - (fp[1][2] as Vector3) * float(_joint[f][2]["radius"])
			var d := pad_pt.distance_to(target)
			if d < best_d:
				best_d = d
				best = [a0, a1, a2]
	return best

# ---- applying a pose --------------------------------------------------------------------------------------------

# hand: the hand frame in this node's parent space (for the left arm in the mirrored space: the mirror is applied
# here). elbow: where the elbow should be, in the parent's space. up: the way the forearm's back faces at the elbow
# end, same space; the sleeve winds between that and the hand.
func apply(hand: Transform3D, angles: PackedFloat32Array, elbow: Vector3, up: Vector3 = Vector3(0.55, 0.83, 0.0)) -> void:
	transform = Transform3D(MIRROR, Vector3.ZERO) * hand if mirrored else hand
	_lay_forearm(hand, elbow, up)
	if _posed and angles == curl:                             # held still: the finger bones are where they were
		return
	curl = angles
	_posed = true
	for fi in FINGERS.size():
		var list: Array = _joint[FINGERS[fi]]
		for k in 3:
			var j: Dictionary = list[k]
			var a := angles[fi * 3 + k]
			var turn := Quaternion(j["local_axis"], a)
			var half := Quaternion(j["local_axis"], a * 0.5)
			if k == 0 and angles.size() > SWING and angles[SWING + fi] != 0.0:
				turn = Quaternion(j["local_side"], angles[SWING + fi]) * turn
				half = Quaternion(j["local_side"], angles[SWING + fi] * 0.5) * half
			skeleton.set_bone_pose_rotation(j["idx"], (j["rest"] as Quaternion) * turn)
			if int(j["half"]) >= 0:
				skeleton.set_bone_pose_rotation(j["half"], (j["rest"] as Quaternion) * half)

# The sleeve heads for the elbow. The wrist bends up to a limit, half of it in the wrist's own ring of skin; a hand
# that rolls takes the near end of the sleeve with it while the elbow end stays, wound evenly in between.
func _lay_forearm(hand: Transform3D, elbow: Vector3, up: Vector3) -> void:
	var e := elbow
	var u := up
	if mirrored:
		e.x = -e.x
	var inv := hand.basis.inverse()
	var want := (inv * (e - hand * _wrist_at)).normalized()
	var q := Quaternion(_arm_axis, want) if _arm_axis.dot(want) < 0.9999 else Quaternion.IDENTITY
	if q.get_angle() > deg_to_rad(WRIST_BEND):
		q = Quaternion(q.get_axis().normalized(), deg_to_rad(WRIST_BEND))
	var line := q * _arm_axis
	var back := q * Vector3.RIGHT
	var aim := (inv * u).slide(line)
	var lag := 0.0
	if aim.length() > 0.05:
		lag = clampf(back.signed_angle_to(aim, line), -deg_to_rad(ARM_ROLL), deg_to_rad(ARM_ROLL))
	for i in FOREARM.size():
		var turn := Basis(line, lag * float(FOREARM[i][1])) * Basis(q)
		_set_bone(_bone[FOREARM[i][0]], _arm_rest[i], turn)
	_set_bone(_wrist_half, _wrist_half_rest, Basis(Quaternion.IDENTITY.slerp(q, 0.5)))

# a bone that hangs on nothing, turned about the wrist
func _set_bone(idx: int, rest: Transform3D, turn: Basis) -> void:
	skeleton.set_bone_pose_position(idx, _wrist_at + turn * (rest.origin - _wrist_at))
	skeleton.set_bone_pose_rotation(idx, (turn * rest.basis).get_rotation_quaternion())

static func blend_curl(a: PackedFloat32Array, b: PackedFloat32Array, w: float) -> PackedFloat32Array:
	var out := PackedFloat32Array()
	out.resize(ANGLES)
	for i in ANGLES:
		out[i] = lerpf(a[i], b[i], w)
	return out

# 15 joint angles in degrees, and if wanted the thumb's swing and the four spreads after them
static func curl_deg(values: Array) -> PackedFloat32Array:
	var out := PackedFloat32Array()
	out.resize(ANGLES)
	for i in mini(ANGLES, values.size()):
		out[i] = deg_to_rad(float(values[i]))
	return out
