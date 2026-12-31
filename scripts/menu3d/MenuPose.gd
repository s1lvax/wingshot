class_name MenuPose
extends SkeletonModifier3D
## How a body stands in a menu: at ease, not fighting. It runs after the body's own step (AvatarPose) and takes the whole
## skeleton over. A quiet free take gives the weight and the breathing, a row of POSES turns it into a pose with a
## character of its own and says where the weapon is, and both hands are then put on whatever they hold. Sizes come from
## the body and the weapon themselves, so one row serves every skin and every weapon.
##
## Metres and degrees, on the body's own axes: x to its left, y up, z ahead. A turn is (ahead, to the left, over to the left).

enum { HIPS, SPINE, CHEST, UPPER, NECK, HEAD, SH_L, UA_L, LA_L, HA_L, SH_R, UA_R, LA_R, HA_R, UL_L, LL_L, FT_L, TO_L, UL_R, LL_R, FT_R, TO_R }
const BONES: Array[StringName] = [&"Hips", &"Spine", &"Chest", &"UpperChest", &"Neck", &"Head",
	&"LeftShoulder", &"LeftUpperArm", &"LeftLowerArm", &"LeftHand", &"RightShoulder", &"RightUpperArm", &"RightLowerArm", &"RightHand",
	&"LeftUpperLeg", &"LeftLowerLeg", &"LeftFoot", &"LeftToes", &"RightUpperLeg", &"RightLowerLeg", &"RightFoot", &"RightToes"]
const PARENT: Array[int] = [-1, HIPS, SPINE, CHEST, UPPER, NECK, UPPER, SH_L, UA_L, LA_L, UPPER, SH_R, UA_R, LA_R, HIPS, UL_L, LL_L, FT_L, HIPS, UL_R, LL_R, FT_R]
const FINGERS := ["Index", "Middle", "Ring", "Little", "Thumb"]
const PALM := 0.03            ## from the hand joint out to the surface of the palm

var _t := 0.0
var _b: Avatar
var _name := ""
var _row: Dictionary = {}
var _gun: Node3D
var _box := AABB()
var _grip := Vector3.ZERO
var _fore := Vector3.ZERO

# the body at rest: skeleton index, offset from the parent (m), global turn and place (m)
var _unit := 1.0
var _i := PackedInt32Array()
var _off := PackedVector3Array()
var _rg: Array[Basis] = []
var _rp := PackedVector3Array()
var _limb: Dictionary = {}            # a limb bone -> its rest turn in the frame of the limb's hinge
var _hand: Array[Basis] = [Basis(), Basis()]      # the hand bone in the frame (fingers, palm, across) of that hand
var _palm: Array[float] = [0.0, 0.0]              # from the wrist to the middle of the palm, along the fingers
var _finger: Array = [[], []]                     # per hand: [bone, axis it closes about, its rest turn] x 15
var _front := 0.2                                 # from the hips joint to the front of the belt, to its side, and the chest's front
var _side := 0.2
var _chest := 0.2
var _back := 0.2
var _top := 0.1                                   # from the shoulder joint up to what is worn on the shoulder
var _arm := 1.0                                   # how long its arms are, 1 where the rows were made

# the pose being made
var gb: Array[Basis] = []
var gp := PackedVector3Array()
var gun_at := Transform3D.IDENTITY      ## the weapon, metres
var missed: Array[float] = [0.0, 0.0]    ## how far the left and the right hand are short of what they hold, metres (for the test)

## Puts `b` into a pose of POSES for as long as it lives, and its cloth out of the shine.
static func give(b: Avatar, pose: String, later := 0.0) -> MenuPose:
	var m := MenuPose.new()
	m.name = "MenuPose"
	m._b = b
	m._t = later
	m._name = pose
	b._skeleton.add_child(m)
	m._measure()
	b._mesh.set_surface_override_material(0, _worn(b))
	if not MatchManager.dedicated:
		b._mesh.set_instance_shader_parameter(&"paint", 0.5)      # the side's colour is laid on for 60 m, not for a portrait
	b._skeleton.skeleton_updated.connect(m._show_back)         # after the body's own, which tells of the pose under this one
	return m

## Tells the body's shader where the back is, so the pack is pressed flat and keeps its cloth.
func _show_back() -> void:
	if MatchManager.dedicated:
		return
	_b._mesh.set_instance_shader_parameter(&"chest_pos", gp[UPPER] / _unit)
	_b._mesh.set_instance_shader_parameter(&"back_dir", -gb[UPPER].z)

## Another pose, at once: for while nobody is looking.
func take_up(pose: String) -> void:
	_name = pose
	_gun = null

## The same body with the gloss taken off: the textures give cloth the shine of wet leather, which two strong lamps at
## arm's length show and the street does not.
static var _matte: Shader
static func _worn(b: Avatar) -> ShaderMaterial:
	var m := b._mesh.get_surface_override_material(0).duplicate() as ShaderMaterial
	if _matte == null:
		var code := m.shader.code
		_matte = Shader.new()
		_matte.code = code.substr(0, code.rfind("}")) + WORN + "}\n"
	m.shader = _matte
	return m

const WORN := """
	float cloth = 1.0 - smoothstep(0.15, 0.55, METALLIC);
	ROUGHNESS = mix(max(ROUGHNESS, 0.45), 0.74 + 0.24 * ROUGHNESS, cloth);
	SPECULAR = mix(0.5, 0.22, cloth);
"""

# ------------------------------------------------------------------ what the body and the weapon are like

func _measure() -> void:
	var sk := _b._skeleton
	_unit = _b._unit
	for k in BONES.size():
		var i := sk.find_bone(BONES[k])
		_i.append(i)
		_off.append(sk.get_bone_rest(i).origin * _unit)
		_rg.append(sk.get_bone_global_rest(i).basis.orthonormalized())
		_rp.append(sk.get_bone_global_rest(i).origin * _unit)
		gb.append(_rg[k])
		gp.append(_rp[k])
	for a: int in [UA_L, UA_R, UL_L, UL_R]:
		var hinge := Vector3(1, 0, 0) if a >= UL_L else Vector3(0, -1 if a == UA_L else 1, 0)      # elbows and knees fold forward
		for k in 2:
			_limb[a + k] = _frame((_rp[a + k + 1] - _rp[a + k]).normalized(), hinge).transposed() * _rg[a + k]
	for s in 2:
		var side: String = ["Left", "Right"][s]
		var at := func(b: String) -> Vector3: return sk.get_bone_global_rest(sk.find_bone(side + b)).origin * _unit
		# where the palm looks at rest is each body's own affair: down on some, ahead on others
		var wrist: Vector3 = at.call("Hand")
		var f := ((at.call("MiddleProximal") as Vector3) - wrist).normalized()
		var across: Vector3 = (at.call("IndexProximal") as Vector3) - (at.call("LittleProximal") as Vector3)
		across = (across - f * across.dot(f)).normalized()
		var p := f.cross(across) if s == 0 else across.cross(f)
		_hand[s] = Basis(f, p, f.cross(p)).transposed() * _rg[HA_L + s * 4]
		_palm[s] = 0.68 * wrist.distance_to(at.call("MiddleProximal"))
		for g: String in FINGERS:
			var thumb: bool = g == "Thumb"
			var segs := ["Metacarpal", "Proximal", "Distal"] if thumb else ["Proximal", "Intermediate", "Distal"]
			var along := ((at.call(g + "Distal") as Vector3) - (at.call(g + segs[0]) as Vector3)).normalized()
			for k in 3:
				var b := sk.find_bone(side + g + segs[k])
				var axis := f.cross(p)
				if thumb:      # first it comes round under the palm, then it bends toward the little finger
					axis = across.cross(p) if k == 0 else along.cross(p * 0.6 - across * 0.8).normalized()
				(_finger[s] as Array).append([b, (sk.get_bone_global_rest(b).basis.orthonormalized().transposed() * axis).normalized(), sk.get_bone_rest(b).basis.get_rotation_quaternion()])
	_arm = (_off[LA_L].length() + _off[HA_L].length() + _off[LA_R].length() + _off[HA_R].length()) / 0.98
	_girth()

## How far the clothes stand out from the bones, from the coarsest mesh there is. Read once for each skin.
static var _girths: Dictionary = {}
func _girth() -> void:
	if _girths.has(_b.skin):
		var g: PackedFloat32Array = _girths[_b.skin]
		_front = g[0]; _side = g[1]; _chest = g[2]; _back = g[3]; _top = g[4]
		return
	var a := (_b._levels[_b._levels.size() - 1] as ArrayMesh).surface_get_arrays(0)
	var skin := _b._mesh.skin
	var points: PackedVector3Array = a[Mesh.ARRAY_VERTEX]
	var bones: PackedInt32Array = a[Mesh.ARRAY_BONES]
	var weights: PackedFloat32Array = a[Mesh.ARRAY_WEIGHTS]
	var per := bones.size() / points.size()
	var sk := _b._skeleton
	var root := sk.find_bone(skin.get_bind_name(0)) if skin.get_bind_name(0) != &"" else skin.get_bind_bone(0)
	var to := Transform3D(Basis().scaled(Vector3.ONE * _unit)) * sk.get_bone_global_rest(root) * skin.get_bind_pose(0)
	var part: Array[String] = []
	for k in skin.get_bind_count():
		var n := String(skin.get_bind_name(k))
		part.append("arm" if n.contains("Arm") or n.contains("Hand") or FINGERS.any(func(f: String) -> bool: return n.contains(f)) else "head" if n in ["Head", "Neck"] else "")
	var h := _rp[HIPS]
	var c := _rp[UPPER]
	_front = 0.0
	_side = 0.0
	_chest = 0.0
	_back = 0.0
	_top = 0.0
	var yoke := (_rp[UA_L] + _rp[UA_R]) * 0.5
	for k in points.size():
		var best := 0
		for j in per:
			if weights[k * per + j] > weights[k * per + best]:
				best = j
		var of := part[bones[k * per + best]]
		if of == "arm":
			continue
		var p := to * points[k]
		if absf(p.y - h.y - 0.06) < 0.10 and absf(p.x) < 0.16:
			_front = maxf(_front, p.z - h.z)
		if absf(p.y - h.y) < 0.08 and absf(p.z - h.z) < 0.10:
			_side = maxf(_side, absf(p.x))
		if absf(p.y - c.y) < 0.12 and absf(p.x) < 0.14:
			_chest = maxf(_chest, p.z - c.z)
			_back = maxf(_back, c.z - p.z)
		if of != "head" and absf(absf(p.x) - 0.15) < 0.04 and absf(p.z - yoke.z) < 0.08:
			_top = maxf(_top, p.y - yoke.y)
	_back = minf(_back, 0.13) + maxf(_back - 0.13, 0.0) * 0.5      # the body's shader presses a pack to half its depth
	_girths[_b.skin] = PackedFloat32Array([_front, _side, _chest, _back, _top])

func _measure_gun() -> void:
	_gun = _b._weapon
	_box = PostStage._box_of(_gun)
	var at := func(names: Array, otherwise: Vector3) -> Vector3:
		var n := AvatarKit.anchor(_gun, names)
		return AvatarKit.local_pos(_gun, n) if n != null else otherwise
	_grip = at.call(AvatarKit.GRIP, Vector3.ZERO)
	_fore = at.call(AvatarKit.SUPPORT, _grip + Vector3(0, 0.02, -0.3))
	_row = POSES[_name]
	for other: Array in [["short", 1.1], ["small", 0.6]]:
		if _box.size.z < float(other[1]):
			_row = _row.merged(_row.get(other[0], {}), true)

# ------------------------------------------------------------------ the pose, once a frame

func _process_modification_with_delta(delta: float) -> void:
	if not is_instance_valid(_b._weapon):
		return
	if _gun != _b._weapon:
		_measure_gun()
	_b._pivot.transform = Transform3D.IDENTITY      # the stage says where they face, not the stance a weapon is fired in
	_t += delta
	var q := _take()
	_legs(q)
	_trunk(q)
	_lay_gun()
	for s in 2:
		_reach(s, _row.get(["left", "right"][s], "take"))
	_write()

## The quiet take under every pose: the turn of each bone in its parent, now.
static var _idle: Animation
static var _tracks := PackedInt32Array()
func _take() -> Array[Quaternion]:
	if _idle == null:
		var scene := (load("res://assets/models/characters/moves_ual1.glb") as PackedScene).instantiate()
		_idle = (scene.find_child("AnimationPlayer", true, false) as AnimationPlayer).get_animation("Idle")
		scene.free()
		for b in BONES:
			_tracks.append(_idle.find_track(NodePath("%GeneralSkeleton:" + b), Animation.TYPE_ROTATION_3D))
	var out: Array[Quaternion] = []
	for t in _tracks:
		out.append(_idle.rotation_track_interpolate(t, fposmod(_t, _idle.length)) if t >= 0 else Quaternion.IDENTITY)
	return out

static func _turn(v: Vector3) -> Basis:
	return Basis(Vector3.UP, deg_to_rad(v.y)) * Basis(Vector3.RIGHT, deg_to_rad(v.x)) * Basis(Vector3.BACK, -deg_to_rad(v.z))

## Slow and never quite the same: what keeps a standing person from being a statue.
func _drift(a: float, b: float) -> float:
	return (sin(_t * a) + sin(_t * a * 1.618 + b)) * 0.5

## The feet are put on the ground where the row has them (each: to the left, ahead, turned out, heel up); the hips go over them.
func _legs(q: Array[Quaternion]) -> void:
	gb[HIPS] = _turn(_row.get("tilt", Vector3.ZERO)) * Basis(q[HIPS])
	gp[HIPS] = Vector3(0, _rp[HIPS].y, 0) + (_row["hips"] as Vector3) + Vector3(_drift(0.41, 1.0) * 0.007, 0.0, _drift(0.33, 2.0) * 0.005) * float(_row.get("calm", 1.0))
	var ankles := PackedVector3Array()
	var soles: Array[Basis] = []
	var low := 0.0
	for s in 2:
		var f: Array = _row["feet"][s]
		var a := FT_L + s * 4
		var ball := _rp[a + 1] - _rp[a]
		var way := Basis(Vector3.UP, deg_to_rad(float(f[2]) * (1 - 2 * s)) - atan2(ball.x, ball.z))      # turned out, seen from above
		var up := way * Basis(Vector3(ball.z, 0, -ball.x).normalized(), deg_to_rad(f[3]))
		ankles.append(Vector3(f[0], _rp[a].y, f[1]) + way * ball - up * ball)
		soles.append(up * _rg[a])
		gb[a + 1] = way * _rg[a + 1]
		var hip := gp[HIPS] + gb[HIPS] * _off[UL_L + s * 4]
		var long := (_off[a - 1].length() + _off[a].length()) * 0.995
		var flat := Vector2(hip.x - ankles[s].x, hip.z - ankles[s].z).length()
		low = maxf(low, hip.y - ankles[s].y - sqrt(maxf(long * long - flat * flat, 0.01)))
	gp[HIPS].y -= low
	for s in 2:
		var a := UL_L + s * 4
		gp[a] = gp[HIPS] + gb[HIPS] * _off[a]
		var out := deg_to_rad(float(_row["feet"][s][2]) * (1 - 2 * s))
		_bend(a, ankles[s], Vector3(sin(out), 0, cos(out)))
		gb[a + 2] = soles[s]
		gp[a + 3] = gp[a + 2] + gb[a + 2] * _off[a + 3]

func _hang(k: int, q: Array[Quaternion]) -> void:
	gb[k] = gb[PARENT[k]] * Basis(q[k])
	gp[k] = gp[PARENT[k]] + gb[PARENT[k]] * _off[k]

func _trunk(q: Array[Quaternion]) -> void:
	var calm: float = _row.get("calm", 1.0)
	var rate: float = _row.get("breath", 1.25)
	var breath := sin(_t * rate) * calm
	var chest: Vector3 = _row.get("chest", Vector3.ZERO)
	var bend := _turn(chest + Vector3(-1.1 * breath, _drift(0.27, 0.5) * 1.2, _drift(0.31, 1.9) * 0.6)).get_rotation_quaternion()
	var look := _turn((_row.get("head", Vector3.ZERO) as Vector3) + Vector3(_drift(0.53, 0.3) * 1.6, _drift(0.37, 2.2) * 4.5, _drift(0.29, 1.1) * 1.4) * calm)
	for k in range(SPINE, HA_R + 1):
		_hang(k, q)
		if k <= UPPER:
			gb[k] = Basis(Quaternion.IDENTITY.slerp(bend, [0.0, 0.25, 0.35, 0.4][k])) * gb[k]
		elif k == NECK:
			gb[k] = Basis((gb[UPPER] * _rg[UPPER].transposed()).get_rotation_quaternion().slerp(look.get_rotation_quaternion(), 0.45)) * _rg[NECK]
		elif k == HEAD:
			gb[k] = look * _rg[HEAD]
		elif k == SH_L or k == SH_R:
			var s: Vector2 = (_row.get("shoulders", [Vector2.ZERO, Vector2.ZERO]) as Array)[0 if k == SH_L else 1]      # up, ahead
			var left := 1.0 if k == SH_L else -1.0
			gb[k] = Basis(Vector3.UP, deg_to_rad(-s.y * left)) * Basis(Vector3.BACK, deg_to_rad((s.x + breath * 0.8) * left)) * gb[k]

## A place on the body: "ground", "hips", "chest" (between the shoulders), "head", "thigh_l", "thigh_r", "gun" (weapon space).
func _place(where: String) -> Transform3D:
	match where:
		"hips":
			return Transform3D(gb[HIPS] * _rg[HIPS].transposed(), gp[HIPS])
		"chest":
			return Transform3D(gb[UPPER] * _rg[UPPER].transposed(), (gp[UA_L] + gp[UA_R]) * 0.5)
		"head":
			return Transform3D(gb[HEAD] * _rg[HEAD].transposed(), gp[HEAD])
		"thigh_l", "thigh_r":
			var a := UL_L if where == "thigh_l" else UL_R
			return Transform3D(gb[a] * _rg[a].transposed(), gp[a])
		"gun":
			return gun_at
	return Transform3D.IDENTITY

## A point there; `skin` moves it out to the clothes: "front" and "side" of the belt, "chest", "back", "top" of the shoulders.
func _at(spec: Dictionary) -> Vector3:
	var p: Vector3 = spec["at"]
	if spec.get("in", "") == "chest":
		p *= _arm      # what hangs from the shoulders is as far off as the arms are long
	match String(spec.get("skin", "")):
		"front": p.z += _front
		"side": p.x += _side * signf(p.x)
		"chest": p.z += _chest + _rp[UPPER].z - (_rp[UA_L].z + _rp[UA_R].z) * 0.5
		"top": p.y += _top
		"back": p.z -= _back - _rp[UPPER].z + (_rp[UA_L].z + _rp[UA_R].z) * 0.5
	return _place(spec.get("in", "ground")) * p

func _lay_gun() -> void:
	var g: Dictionary = _row["gun"]
	var aim: Vector3 = g["aim"]      # the muzzle to the left, up; the top tipped to the left
	var b := Basis(Vector3.UP, deg_to_rad(aim.x)) * Basis(Vector3.RIGHT, -deg_to_rad(aim.y)) * Basis(Vector3(-1, 0, 0), Vector3(0, 1, 0), Vector3(0, 0, -1)) * Basis(Vector3.BACK, deg_to_rad(aim.z))
	if g.get("in", "ground") != "ground":
		b = _place(g["in"]).basis * b
	var by := _grip
	match String(g.get("by", "grip")):
		"butt": by = Vector3(0, 0.0, _box.end.z)
		"belly": by = Vector3(0, _fore.y - 0.01, _grip.z - 0.38)
		"middle": by = Vector3(0, 0.04, _box.get_center().z)
	gun_at = Transform3D(b, _at(g) - b * by)

## A hand on what the row gives it: "grip" and "fore" of the weapon, "take" (hanging as the take has it), or
## {in, at: where the surface of its palm is, skin, f: where the fingers point, p: where the palm looks, shape, elbow}.
func _reach(s: int, what: Variant) -> void:
	var a := UA_L + s * 4
	var spec: Dictionary = what if what is Dictionary else {}
	var shape: Array = SHAPES[spec.get("shape", "loose")]
	var f: Vector3
	var p: Vector3
	var elbow: Vector3 = _row.get(["elbow_left", "elbow_right"][s], Vector3(0.4 if s == 0 else -0.55, -0.8, -0.3))
	var palm: Vector3
	if what is String and what == "take":
		# the take's own hand, on this body's own palm
		var rest: Basis = gb[a + 2] * _rg[a + 2].transposed()
		f = rest * Vector3(1 - 2 * s, 0, 0)
		p = rest * Vector3.DOWN
		_turn_hand(s, _hand_turn(s, f, p))
		_close(s, shape)
		return
	if what is String:
		var b := gun_at.basis
		if what == "grip":
			palm = gun_at * (_grip + Vector3(0.014, -0.010, 0.022))
			f = b * Vector3(-0.12, -0.32, -1.0)
			p = b * Vector3(-1.0, 0.0, 0.05)
			shape = SHAPES["grip" if _box.size.z > 0.25 else "round"]      # a knife has no trigger to keep a finger at
		else:
			palm = gun_at * Vector3(-0.004, _fore.y - 0.010, _fore.z)
			f = b * Vector3(0.80, 0.16, -0.58)
			p = b * Vector3(0.05, 1.0, 0.12)
			shape = SHAPES["fore"]
	elif spec.has("staff"):
		# round an upright barrel, that far under its end, but no higher from the butt than "high"
		f = STAFF_R * Vector3(1 - 2 * (1 - s), 1, 1) * Vector3(-1, 1, 1)
		p = Vector3(f.z, 0, -f.x) * (1 - 2 * (1 - s))
		var under := maxf(spec["staff"], _box.size.z - float(spec.get("high", 9.0)))
		palm = gun_at * Vector3(0, 0.059, _box.position.z + under) - p.normalized() * 0.018
		shape = SHAPES["round"]
	else:
		var to := _place(spec.get("in", "ground")).basis
		palm = _at(spec)
		f = to * (spec["f"] as Vector3)
		p = to * (spec["p"] as Vector3)
	f = f.normalized()
	p = (p - f * p.dot(f)).normalized()
	var wrist := palm - f * _palm[s] - p * PALM
	# an arm is only so long: the hand slides back along the fore-end, and the shoulder goes after it
	var long := (_off[a + 1].length() + _off[a + 2].length()) * 0.985
	if what is String and what == "fore":
		var slid := 0.0
		while slid < 0.11 and gp[a].distance_to(wrist) > long + 0.02:
			wrist += gun_at.basis.z * 0.01
			slid += 0.01
	var far := gp[a].distance_to(wrist) - long
	missed[s] = maxf(far - 0.06, 0.0)
	if far > 0.0:
		var to := gp[a] + (wrist - gp[a]).normalized() * minf(far, 0.06)
		gb[a - 1] = Basis(Quaternion((gp[a] - gp[a - 1]).normalized(), (to - gp[a - 1]).normalized())) * gb[a - 1]
		gp[a] = gp[a - 1] + gb[a - 1] * _off[a]
	_bend(a, wrist, elbow)
	_turn_hand(s, _hand_turn(s, f, p))
	_close(s, shape)

func _hand_turn(s: int, f: Vector3, p: Vector3) -> Basis:
	return Basis(f, p, f.cross(p)) * _hand[s]

## Turns the hand, and the forearm along with it as a forearm does, so the wrist is not wrung.
func _turn_hand(s: int, turn: Basis) -> void:
	var a := LA_L + s * 4
	var along := (gb[a] * _off[a + 1]).normalized()
	var r := (turn * (gb[a] * _rg[a].transposed() * _rg[a + 1]).transposed()).get_rotation_quaternion()
	var roll := wrapf(2.0 * atan2(Vector3(r.x, r.y, r.z).dot(along), r.w), -PI, PI)
	gb[a] = Basis(along, roll * 0.6) * gb[a]
	gb[a + 1] = turn

static func _frame(along: Vector3, hinge: Vector3) -> Basis:
	var n := (hinge - along * hinge.dot(along)).normalized()
	return Basis(along, n.cross(along), n)

## Two bones from joint `a` to `to`, the middle one out toward `pole`.
func _bend(a: int, to: Vector3, pole: Vector3) -> void:
	var l1 := _off[a + 1].length()
	var l2 := _off[a + 2].length()
	var d := to - gp[a]
	var far := clampf(d.length(), absf(l1 - l2) + 0.01, (l1 + l2) * 0.999)
	var dir := d.normalized()
	var on := (l1 * l1 - l2 * l2 + far * far) / (2.0 * far)
	var out := (pole - dir * pole.dot(dir)).normalized()
	var joint := dir * on + out * sqrt(maxf(l1 * l1 - on * on, 0.0))
	var hinge := out.cross(dir)
	gb[a] = _frame(joint.normalized(), hinge) * (_limb[a] as Basis)
	gp[a + 1] = gp[a] + joint
	gb[a + 1] = _frame((dir * far - joint).normalized(), hinge) * (_limb[a + 1] as Basis)
	gp[a + 2] = gp[a] + dir * far

func _close(s: int, shape: Array) -> void:
	var sk := get_skeleton()
	for k in 15:
		var e: Array = _finger[s][k]
		sk.set_bone_pose_rotation(e[0], (e[2] as Quaternion) * Quaternion(e[1], deg_to_rad(shape[k / 3][k % 3])))

func _write() -> void:
	var sk := get_skeleton()
	sk.set_bone_pose_position(_i[HIPS], gp[HIPS] / _unit)
	for k in BONES.size():
		sk.set_bone_pose_rotation(_i[k], (gb[k] if k == HIPS else gb[PARENT[k]].transposed() * gb[k]).get_rotation_quaternion())
	_gun.transform = Transform3D(gun_at.basis.scaled(Vector3.ONE / _unit), gun_at.origin / _unit)

# ------------------------------------------------------------------ the poses

## How far each joint of a hand is closed, degrees: index, middle, ring, little finger, thumb (round under the palm, then bent).
const SHAPES := {
	"loose": [[14, 20, 12], [20, 28, 16], [26, 32, 18], [30, 34, 18], [8, 8, 8]],
	"grip": [[10, 14, 8], [52, 66, 34], [56, 68, 34], [58, 68, 34], [42, 22, 14]],
	"fore": [[44, 46, 26], [50, 46, 26], [52, 46, 26], [52, 46, 26], [4, 8, 8]],
	"round": [[58, 62, 30], [62, 64, 32], [64, 64, 32], [64, 62, 30], [48, 26, 18]],
	"flat": [[4, 6, 4], [6, 8, 4], [8, 10, 6], [10, 12, 6], [0, 6, 6]],
}

## A row: feet: left, right, each [to the left, ahead, turned out, heel up]; hips: moved from where they are at rest; tilt, chest,
## head: turns; shoulders: left, right, each (up, ahead); gun: the point of the weapon named by `by` is at `at`, `aim`: its muzzle
## to the left, up, its top tipped to the left; left, right: see _reach; breath: how fast, calm: how much of it.
## `short` is what changes for a weapon under 1.1 m, `small` what changes besides for a sidearm or a knife.
const BELT_L := {"in": "hips", "skin": "front", "at": Vector3(0.12, 0.0, 0.005), "f": Vector3(-0.35, -0.9, 0.15), "p": Vector3(-0.15, 0, -1)}
const HIP_L := {"in": "hips", "skin": "side", "at": Vector3(0.005, 0.03, 0.0), "f": Vector3(-0.25, -0.5, 0.85), "p": Vector3(-1, -0.1, -0.2)}
const HIP_R := {"in": "hips", "skin": "side", "at": Vector3(-0.005, 0.03, 0.0), "f": Vector3(0.25, -0.5, 0.85), "p": Vector3(1, -0.1, -0.2)}
const UNDER_ARM := {"in": "chest", "skin": "chest", "at": Vector3(0.12, -0.175, 0.02), "f": Vector3(1, 0.12, -0.2), "p": Vector3(0, 0, -1), "shape": "flat"}
const OVER_ARM := {"in": "chest", "skin": "chest", "at": Vector3(-0.14, -0.135, 0.09), "f": Vector3(-1, 0.25, -0.35), "p": Vector3(0, -0.1, -1)}
const OVER_KNEE := {"in": "thigh_l", "at": Vector3(-0.03, -0.44, 0.095), "f": Vector3(-0.35, -0.85, -0.3), "p": Vector3(0.1, 0.3, -1)}
const STAFF_R := Vector3(0.55, 0.1, 0.83)      # fingers of a hand round an upright barrel
const SLUNG := {"in": "chest", "skin": "back", "by": "middle", "at": Vector3(0.0, -0.14, -0.03), "aim": Vector3(90, 62, 0)}
const HOLSTER := {"in": "hips", "skin": "side", "at": Vector3(-0.02, -0.06, 0.0), "aim": Vector3(0, -82, 0)}

const ROUND_GRIP := {"in": "gun", "at": Vector3(-0.03, -0.043, 0.0), "f": Vector3(0.7, -0.2, -0.7), "p": Vector3(0.7, 0.2, 0.6), "shape": "round"}

const POSES := {
	# ---- at home
	"ease": {      # the rifle low across the body, both hands on it, the head up
		"feet": [[0.16, 0.10, 18, 0], [-0.13, -0.08, 28, 0]], "hips": Vector3(-0.035, -0.015, 0.0), "tilt": Vector3(0, 6, 3),
		"chest": Vector3(-1, -4, -4), "head": Vector3(3, 16, 0),
		"gun": {"in": "chest", "skin": "chest", "at": Vector3(-0.11, -0.30, 0.03), "aim": Vector3(58, -30, 10)}, "right": "grip", "left": "fore",
		"small": {"gun": {"in": "chest", "skin": "chest", "at": Vector3(-0.03, -0.34, 0.05), "aim": Vector3(30, -40, 0)}, "left": ROUND_GRIP},
	},
	# ---- the winners
	"proud": {      # the butt on the hip, the muzzle to the sky, the other hand on the belt; a sidearm up beside the shoulder
		"feet": [[0.21, 0.06, 20, 0], [-0.13, -0.02, 24, 0]], "hips": Vector3(-0.04, -0.01, 0.0), "tilt": Vector3(0, -4, 4),
		"chest": Vector3(-5, 6, -6), "head": Vector3(-3, 6, 1), "shoulders": [Vector2(0, -6), Vector2(2, -4)],
		"gun": {"in": "hips", "skin": "side", "by": "butt", "at": Vector3(-0.015, -0.05, 0.04), "aim": Vector3(-24, 58, 0)},
		"right": "grip", "left": HIP_L, "elbow_left": Vector3(1, -0.3, -0.7), "elbow_right": Vector3(-0.8, -0.4, -0.8),
		"small": {"gun": {"in": "chest", "at": Vector3(-0.27, 0.0, 0.22), "aim": Vector3(-8, 72, 0)}, "elbow_right": Vector3(-0.5, -1, 0)},
	},
	"shouldered": {      # over the right shoulder, held by the grip, the thumb of the other hand in the belt; a sidearm beside the leg
		"feet": [[0.17, 0.15, 24, 0], [-0.12, -0.05, 22, 0]], "hips": Vector3(-0.035, -0.015, 0.0), "tilt": Vector3(0, 8, 3),
		"chest": Vector3(-3, 4, -4), "head": Vector3(1, 10, 3), "shoulders": [Vector2(-1, -4), Vector2(3, 0)],
		"gun": {"in": "chest", "skin": "top", "by": "belly", "at": Vector3(-0.17, 0.0, 0.0), "aim": Vector3(24, 146, 0)},
		"right": "grip", "left": BELT_L, "elbow_left": Vector3(0.9, -0.4, -0.6), "elbow_right": Vector3(-0.5, -1, 0.1),
		"small": {"gun": {"in": "hips", "skin": "side", "at": Vector3(-0.09, -0.08, 0.06), "aim": Vector3(8, -74, 0)}, "elbow_right": Vector3(-0.55, -0.8, -0.3)},
	},
	"folded": {      # arms crossed, the weapon on the back; a sidearm at the hip
		"feet": [[0.18, 0.02, 14, 0], [-0.17, 0.0, 20, 0]], "hips": Vector3(0.0, -0.015, 0.0),
		"chest": Vector3(-3, 0, 0), "head": Vector3(1, -8, 0), "shoulders": [Vector2(1, 5), Vector2(1, 5)],
		"gun": SLUNG, "right": UNDER_ARM, "left": OVER_ARM, "elbow_left": Vector3(0.8, -0.8, 0.1), "elbow_right": Vector3(-0.8, -0.8, 0.1),
		"small": {"gun": HOLSTER},
	},
	"low": {      # level before the belt, both hands on it; a sidearm in both hands, pointing at the ground
		"feet": [[0.19, 0.05, 12, 0], [-0.17, -0.03, 22, 0]], "hips": Vector3(0.0, -0.02, 0.0),
		"chest": Vector3(2, 0, 0), "head": Vector3(0, -8, 0), "shoulders": [Vector2(-3, 4), Vector2(-3, 2)],
		"gun": {"in": "hips", "skin": "front", "at": Vector3(-0.15, 0.05, 0.05), "aim": Vector3(76, -14, 14)}, "right": "grip", "left": "fore",
		"small": {"gun": {"in": "hips", "skin": "front", "at": Vector3(-0.02, 0.03, 0.07), "aim": Vector3(14, -66, 0)}, "left": ROUND_GRIP},
	},
	"planted": {      # the butt on the ground, both hands round the barrel; a short one up across the chest
		"feet": [[0.18, 0.02, 20, 0], [-0.18, 0.0, 20, 0]], "hips": Vector3(0.02, -0.015, -0.01), "tilt": Vector3(0, 0, -2),
		"chest": Vector3(-1, 0, 2), "head": Vector3(0, -10, -1),
		"gun": {"by": "butt", "at": Vector3(0.0, 0.0, 0.31), "aim": Vector3(180, 84, 0)},
		"right": {"in": "gun", "staff": 0.13}, "left": {"in": "gun", "staff": 0.05},
		"short": {"gun": {"in": "chest", "skin": "chest", "at": Vector3(-0.17, -0.34, 0.06), "aim": Vector3(80, 42, 0)}, "right": "grip", "left": "fore"},
		"small": {"gun": {"in": "chest", "skin": "chest", "at": Vector3(-0.02, -0.16, 0.06), "aim": Vector3(70, 40, 0)}, "left": "take"},
	},
	# ---- the beaten
	"spent": {      # the weapon hangs from a long arm, the chin on the chest
		"feet": [[0.15, 0.06, 14, 0], [-0.15, -0.04, 20, 0]], "hips": Vector3(0.0, -0.03, -0.02), "breath": 1.7, "calm": 1.5,
		"chest": Vector3(19, 3, 1), "head": Vector3(45, -6, 3), "shoulders": [Vector2(-6, 11), Vector2(-7, 10)],
		"gun": {"in": "hips", "skin": "side", "at": Vector3(-0.07, -0.10, 0.10), "aim": Vector3(8, -62, 0)}, "right": "grip", "left": "take",
	},
	"propped": {      # bent over the planted rifle, the head near the hands; with a short one, hands on the thighs, out of breath
		"feet": [[0.20, -0.06, 18, 0], [-0.18, -0.10, 22, 0]], "hips": Vector3(0.0, -0.05, -0.16), "tilt": Vector3(14, 0, 0), "breath": 1.9, "calm": 1.4,
		"chest": Vector3(20, 0, 0), "head": Vector3(48, 0, 2), "shoulders": [Vector2(5, 8), Vector2(5, 8)],
		"gun": {"by": "butt", "at": Vector3(0.0, 0.0, 0.30), "aim": Vector3(180, 88, 0)},
		"right": {"in": "gun", "staff": 0.13}, "left": {"in": "gun", "staff": 0.05},
		"short": {
			"feet": [[0.22, 0.0, 18, 0], [-0.20, -0.03, 20, 0]], "hips": Vector3(0.0, -0.10, -0.16), "tilt": Vector3(22, 0, 0), "breath": 2.1, "calm": 1.8,
			"chest": Vector3(22, 0, 0), "head": Vector3(42, 0, 2), "shoulders": [Vector2(6, 6), Vector2(6, 6)], "gun": SLUNG,
			"left": {"in": "thigh_l", "at": Vector3(0.02, -0.22, 0.10), "f": Vector3(-0.5, -0.6, 0.4), "p": Vector3(0, -0.3, -1)}, "elbow_left": Vector3(1, 0, -0.2),
			"right": {"in": "thigh_r", "at": Vector3(-0.02, -0.22, 0.10), "f": Vector3(0.5, -0.6, 0.4), "p": Vector3(0, -0.3, -1)}, "elbow_right": Vector3(-1, 0, -0.2),
		},
		"small": {"gun": HOLSTER},
	},
	"undone": {      # hands on the hips, looking away at the ground
		"feet": [[0.15, 0.12, 26, 0], [-0.13, -0.05, 22, 0]], "hips": Vector3(-0.04, -0.02, 0.0), "tilt": Vector3(0, 6, 4), "breath": 1.6, "calm": 1.4,
		"chest": Vector3(15, 7, -5), "head": Vector3(42, 24, 4), "shoulders": [Vector2(-2, 5), Vector2(-2, 5)],
		"gun": SLUNG, "right": HIP_R, "left": HIP_L, "elbow_left": Vector3(1, -0.3, -0.5), "elbow_right": Vector3(-1, -0.3, -0.5),
		"small": {"gun": HOLSTER},
	},
	"kneeling": {      # down on one knee, one hand on the rifle, the other arm over the knee
		"feet": [[0.15, 0.30, 12, 0], [-0.14, -0.50, 6, 62]], "hips": Vector3(0.0, -0.46, -0.10), "tilt": Vector3(10, 0, 0), "breath": 1.8, "calm": 1.3,
		"chest": Vector3(20, 4, 0), "head": Vector3(44, 4, 2), "shoulders": [Vector2(-2, 8), Vector2(4, 8)],
		"gun": {"by": "butt", "at": Vector3(-0.27, 0.0, 0.32), "aim": Vector3(180, 88, 0)},
		"right": {"in": "gun", "staff": 0.16, "high": 0.88}, "left": OVER_KNEE, "elbow_left": Vector3(0.9, 0.1, -0.3), "elbow_right": Vector3(-0.8, -0.7, 0),
		"small": {"gun": {"in": "chest", "at": Vector3(-0.12, -0.46, 0.20), "aim": Vector3(6, -60, 0)}, "right": "grip", "elbow_right": Vector3(-0.55, -0.8, -0.3)},
	},
	"stricken": {      # a hand before the face, the weapon hanging
		"feet": [[0.13, 0.10, 16, 0], [-0.15, -0.05, 24, 0]], "hips": Vector3(-0.03, -0.03, -0.01), "tilt": Vector3(0, -6, 3), "breath": 1.6, "calm": 1.3,
		"chest": Vector3(17, -4, -3), "head": Vector3(41, 6, -4), "shoulders": [Vector2(3, 10), Vector2(-6, 9)],
		"gun": {"in": "hips", "skin": "side", "at": Vector3(-0.07, -0.10, 0.08), "aim": Vector3(-6, -66, 0)}, "right": "grip",
		"left": {"in": "head", "at": Vector3(0.03, 0.10, 0.14), "f": Vector3(-0.75, 0.6, -0.1), "p": Vector3(0, -0.1, -1)}, "elbow_left": Vector3(0.5, -1, 0.2),
	},
}
