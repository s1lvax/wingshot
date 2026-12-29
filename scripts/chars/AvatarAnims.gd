class_name AvatarAnims
extends RefCounted
## One animation library and one blend tree shared by every body.
## The files are long takes from several sources; here they are cut, set on the floor and made to fit each other.

const DIR := "res://assets/models/characters/"
const SK := "%GeneralSkeleton:"
const LOOP := Animation.LOOP_LINEAR
const PING := Animation.LOOP_PINGPONG
const ONCE := Animation.LOOP_NONE

## The bones a clip may move. Fingers are posed by AvatarPose when the grip changes, not by every clip on every frame.
const BONES := ["Hips", "Spine", "Chest", "UpperChest", "Neck", "Head", "LeftShoulder", "LeftUpperArm", "LeftLowerArm", "LeftHand",
	"RightShoulder", "RightUpperArm", "RightLowerArm", "RightHand", "LeftUpperLeg", "LeftLowerLeg", "LeftFoot", "LeftToes",
	"RightUpperLeg", "RightLowerLeg", "RightFoot", "RightToes"]

# Walking and running, one whole cycle each: a left step and a right one. The takes were made by different people at
# different speeds, so each is cut to one second and fitted to the others (see _gait): the left foot has the weight about
# the start of the cycle and the right one half way through it, both for the same part of it, and a foot that is down goes
# back under the body evenly. Any mix of them then keeps in step, and no foot slides in it.
# name: [file, clip, from, to, way it goes (right, ahead), metres one cycle covers, part of it a foot is down, height of the
# hips (m; 0 = the take's), feet ahead of the hips (m), how much of the take's bounce is kept, how far the hips and the feet
# are turned the way it goes (radians)]
const GAITS := {
	"walk": ["moves_tripo", "jog", 0.0167, 0.7167, Vector2(0, 1), 1.90, 0.38, 0.91, -0.05, 1.0, 0.0],
	"walk_back": ["moves_tripo", "back", 0.0337, 0.6837, Vector2(0, -1), 1.85, 0.38, 0.90, 0.0, 1.0, 0.0],
	"walk_left": ["moves_tripo", "side", 0.0167, 0.7167, Vector2(-1, 0), 1.70, 0.38, 0.90, 0.0, 0.7, 0.95],
	"run": ["moves_tripo", "run", 0.0337, 0.6837, Vector2(0, 1), 2.90, 0.29, 0.885, -0.06, 1.0, 0.0],
	"run_back": ["moves_tripo", "back", 0.0337, 0.6837, Vector2(0, -1), 2.60, 0.30, 0.88, 0.0, 1.0, 0.0],
	"run_left": ["moves_tripo", "side", 0.0167, 0.7167, Vector2(-1, 0), 2.55, 0.28, 0.89, 0.0, 0.7, 0.95],
	"sprint": ["moves_tripo", "sprint", 0.0333, 0.5333, Vector2(0, 1), 3.50, 0.22, 0.90, -0.10, 1.0, 0.0],
	"crouch": ["moves_tripo", "crouch", 0.0163, 0.8503, Vector2(0, 1), 1.95, 0.34, 0.54, 0.14, 1.0, 0.0],
	"crouch_back": ["moves_tripo", "back", 0.0337, 0.6837, Vector2(0, -1), 1.90, 0.34, 0.55, 0.28, 0.6, 0.0],
	"crouch_left": ["moves_tripo", "side", 0.0167, 0.7167, Vector2(-1, 0), 1.80, 0.34, 0.55, 0.30, 0.6, 0.65],
}
# The same take seen in a mirror: name -> the one it is made of.
const MIRRORED := {"walk_right": "walk_left", "run_right": "run_left", "crouch_right": "crouch_left"}
# The takes above were made with a rifle in both hands. An arm that is free at a run swings as it does in this one, fitted to the same beat.
const SWING := ["moves_ual1", "Sprint", 0.0, 0.6667, Vector2(0, 1), 3.50, 0.22, 0.90, 0.0, 1.0, 0.0]
# Everything else. name: [file, clip, from, to, loop, new length (0 = keep), stood upright: the lean is then the game's to
# add, height the hips stay at (m; 0 = the take's)]
const TAKES := {
	"idle": ["moves_ual1", "Idle", 0.0, 2.5, LOOP, 0.0, true, 0.0],
	"crouch_idle": ["moves_ual1", "Crouch_Idle", 0.0, 2.93, LOOP, 0.0, true, 0.0],
	"plant": ["moves_ual1", "Fixing_Kneeling", 1.2, 4.0, PING, 0.0, false, 0.0],
	"jump_start": ["moves_tripo", "jump", 0.22, 0.56, ONCE, 0.22, true, 0.93],
	"air": ["moves_tripo", "jump", 0.50, 0.72, PING, 0.9, true, 0.93],
	"land": ["moves_tripo", "jump", 0.86, 1.48, ONCE, 0.42, true, 0.93],
}
# The slide is set by hand; no take goes down on one thigh and stays ready: the left leg folded under the right one, which has
# its heel braced ahead. Left, then right: [ankle (metres from under the hips), how the foot is turned from standing flat, which
# way the knee points]
const SLID_HIPS := 0.22
const SLID := [[Vector3(-0.08, 0.10, 0.30), Basis(Vector3(0, -1, 0), Vector3(0.8, 0, 0.6), Vector3(-0.6, 0, 0.8)), Vector3(0.86, -0.1, 0.46)],
	[Vector3(-0.10, 0.105, 0.75), Basis(Vector3(1, 0, 0), Vector3(0, 0.73, -0.68), Vector3(0, 0.68, 0.73)), Vector3(-0.1, 1.0, 0.2)]]

# Where each gait stands in the blend: m/s to the right and ahead as the hips face. A way between two of them is measured
# along the axes (see place), so a diagonal at full speed is half of each and not beyond both.
const STAND := {"idle": Vector2(0, 0), "walk": Vector2(0, 3.0), "walk_back": Vector2(0, -3.0), "walk_left": Vector2(-3.0, 0), "walk_right": Vector2(3.0, 0),
	"run": Vector2(0, 4.9), "run_back": Vector2(0, -4.9), "run_left": Vector2(-4.9, 0), "run_right": Vector2(4.9, 0), "sprint": Vector2(0, 6.85)}
const CROUCH := {"crouch_idle": Vector2(0, 0), "crouch": Vector2(0, 3.4), "crouch_back": Vector2(0, -3.4), "crouch_left": Vector2(-3.4, 0), "crouch_right": Vector2(3.4, 0)}
const STAND_MESH := [["idle", "walk", "walk_left"], ["idle", "walk", "walk_right"], ["idle", "walk_back", "walk_left"], ["idle", "walk_back", "walk_right"],
	["walk", "walk_left", "run_left"], ["walk", "walk_right", "run_right"], ["walk_back", "walk_left", "run_left"], ["walk_back", "walk_right", "run_right"],
	["walk", "run_left", "run"], ["walk", "run_right", "run"], ["walk_back", "run_left", "run_back"], ["walk_back", "run_right", "run_back"],
	["run", "run_left", "sprint"], ["run", "run_right", "sprint"]]
const CROUCH_MESH := [["crouch_idle", "crouch", "crouch_left"], ["crouch_idle", "crouch", "crouch_right"], ["crouch_idle", "crouch_back", "crouch_left"], ["crouch_idle", "crouch_back", "crouch_right"]]

## People going down: what AvatarRagdoll follows. name: [file, clip ("" the only one), from, to, which way they go over
## (radians from the way they face, + to their left; INF: whatever the way of the shot), how much faster than the take,
## seconds from which it is left to the body's own weight and by which it is, only then ("" always, "stomach" shot there,
## "limp" shot in the head or burned, "heavy" by a heavy weapon, "sprint" at a run; these come before the rest), how far round (radians, + to
## the left) the whole take is turned on the way]
const FALLS := {
	"back": ["moves_ual1", "Death01", 0.15, 1.9, PI, 1.4, 0.7, 1.1, "", 0.0],
	"forward": ["fall_forward", "", 0.9, 1.95, 0.0, 1.15, 0.45, 0.8, "", 0.0],
	"side": ["fall_side", "", 0.05, 1.95, -PI / 2, 1.2, 0.62, 0.95, "", -PI / 2],      # (its spin to the left is taken out again)
	"folds": ["fall_forward", "", 0.15, 1.95, PI, 1.6, 0.85, 1.15, "stomach", 0.0],
	"drops": ["fall_limp", "", 0.05, 1.45, INF, 1.35, 0.7, 1.0, "limp", 0.0],
	"thrown": ["moves_ual2", "Hit_Knockback", 0.0, 0.83, PI, 0.6, 0.65, 1.0, "heavy", 0.0],
	"tumbles": ["moves_ual1", "Roll", 0.17, 0.74, 0.0, 0.9, 0.4, 0.6, "sprint", 0.0],
}

## name -> the points of AvatarRagdoll in metres on the reference body, thirty times a second, the hips over the origin at
## the start; name + "~" is the same seen in a mirror.
static var falls: Dictionary = {}
## The two blends as cycle() reads them: [first corner, the other two from it as the columns of an inverse matrix, what a
## cycle covers at each corner (see _covers)] for every triangle.
static var _spaces: Array = [[], []]
## The reference body in metres: each of Avatar.HIT_BONES from its parent; hip joint, knee, ankle and ball of the foot
## (left, then right); height of the ball of the foot.
static var ref_bones: PackedVector3Array
static var ref_leg: PackedVector3Array
static var ref_ball: float

static var _library: AnimationLibrary
static var _tree: AnimationNodeBlendTree

## The body every measurement is made on and every skin is hit by: Veto's.
class Reference:
	var skeleton: Skeleton3D
	var unit: float                ## metres in one skeleton unit
	var ball_height: float         ## of the ball of the foot, standing
	var _index: Dictionary = {}
	var _scene: Node

	func _init() -> void:
		_scene = (load(DIR + "veto.glb") as PackedScene).instantiate()
		skeleton = _scene.find_children("*", "Skeleton3D", true, false)[0]
		unit = Avatar.HEAD_HEIGHT / skeleton.get_bone_global_rest(skeleton.find_bone("Head")).origin.y
		ball_height = skeleton.get_bone_global_rest(skeleton.find_bone("LeftToes")).origin.y * unit
		for b: String in BONES:
			_index[b] = skeleton.find_bone(b)

	func at_rest(bone: String) -> Basis:
		return skeleton.get_bone_global_rest(_index[bone]).basis.orthonormalized()

	func offset(bone: String) -> Vector3:
		return skeleton.get_bone_rest(skeleton.find_bone(bone)).origin * unit

	func pose(anim: Animation, t: float) -> void:
		for k in anim.get_track_count():
			var b: int = _index.get(String(anim.track_get_path(k).get_concatenated_subnames()), -1)
			if b < 0:
				continue
			if anim.track_get_type(k) == Animation.TYPE_ROTATION_3D:
				skeleton.set_bone_pose_rotation(b, anim.rotation_track_interpolate(k, t))
			elif anim.track_get_type(k) == Animation.TYPE_POSITION_3D:
				skeleton.set_bone_pose_position(b, anim.position_track_interpolate(k, t) * skeleton.motion_scale)

	## Worked out by hand: a skeleton outside the scene never updates its global poses.
	func joint(bone: String) -> Transform3D:
		var t := Transform3D.IDENTITY
		var b: int = _index[bone]
		while b >= 0:
			t = Transform3D(Basis(skeleton.get_bone_pose_rotation(b)), skeleton.get_bone_pose_position(b)) * t
			b = skeleton.get_bone_parent(b)
		return t

	## All of them at once: index of the bone -> its joint.
	func joints() -> Dictionary:
		var out := {}
		for b: String in BONES:      # (a bone always comes after the one it hangs from)
			var i: int = _index[b]
			var up := skeleton.get_bone_parent(i)
			var here := Transform3D(Basis(skeleton.get_bone_pose_rotation(i)), skeleton.get_bone_pose_position(i))
			while up >= 0 and not out.has(up):
				here = Transform3D(Basis(skeleton.get_bone_pose_rotation(up)), skeleton.get_bone_pose_position(up)) * here
				up = skeleton.get_bone_parent(up)
			out[i] = (out[up] as Transform3D) * here if up >= 0 else here
		return out

	## The hips, then hip joint, knee, ankle and ball of the left foot and of the right one, in metres.
	func leg_joints() -> Array[Transform3D]:
		var out: Array[Transform3D] = []
		for b: String in ["Hips", "LeftUpperLeg", "LeftLowerLeg", "LeftFoot", "LeftToes", "RightUpperLeg", "RightLowerLeg", "RightFoot", "RightToes"]:
			var i: int = _index[b]
			var here := Transform3D(Basis(skeleton.get_bone_pose_rotation(i)), skeleton.get_bone_pose_position(i))
			out.append(here if out.is_empty() else out[0 if b.ends_with("UpperLeg") else -1] * here)
		for i in out.size():
			out[i] = Transform3D(out[i].basis.orthonormalized(), out[i].origin * unit)
		return out

	func at(bone: String) -> Vector3:
		return joint(bone).origin * unit

	func turn(bone: String) -> Basis:
		return joint(bone).basis.orthonormalized()

	func free_scene() -> void:
		_scene.free()

static func library() -> AnimationLibrary:
	if _library != null:
		return _library
	_library = AnimationLibrary.new()
	var ref := Reference.new()
	for b: StringName in Avatar.HIT_BONES:
		ref_bones.append(ref.offset(b))
	for b in ["LeftUpperLeg", "LeftLowerLeg", "LeftFoot", "LeftToes", "RightUpperLeg", "RightLowerLeg", "RightFoot", "RightToes"]:
		ref_leg.append(ref.offset(b))
	ref_ball = ref.ball_height
	var open := {}      # file -> [scene, its player]
	for id: String in GAITS:
		var g: Array = GAITS[id]
		_library.add_animation(id, _gait(ref, _source(open, g[0], g[1]), g, false))
	for id: String in MIRRORED:
		var g: Array = GAITS[MIRRORED[id]]
		_library.add_animation(id, _gait(ref, _source(open, g[0], g[1]), g, true))
	var swing := _gait(ref, _source(open, SWING[0], SWING[1]), SWING, false)
	for id: String in ["walk", "walk_left", "walk_right", "run", "run_left", "run_right", "sprint"]:
		_give_arms(swing, _library.get_animation(id))
	for k in 2:
		var at: Dictionary = [STAND, CROUCH][k]
		_spaces[k].clear()
		for corners: Array in [STAND_MESH, CROUCH_MESH][k]:
			var from: Vector2 = at[corners[0]]
			_spaces[k].append([from, Transform2D((at[corners[1]] as Vector2) - from, (at[corners[2]] as Vector2) - from, Vector2.ZERO).affine_inverse(),
				_covers(corners[0]), _covers(corners[1]), _covers(corners[2])])
	for id: String in TAKES:
		var m: Array = TAKES[id]
		var a := _slice(_source(open, m[0], m[1]), m[2], m[3], m[4], m[5])
		if m[7] > 0.0:
			var t := a.find_track(NodePath(SK + "Hips"), Animation.TYPE_POSITION_3D)
			for key in a.track_get_key_count(t):
				a.track_set_key_value(t, key, Vector3(0, float(m[7]) / (ref.unit * ref.skeleton.motion_scale), 0))
		elif m[6]:
			_on_the_floor(ref, a)
		if m[6]:
			_upright(ref, a)
		_library.add_animation(id, a)
	_library.add_animation("slide", _slid(ref, _library.get_animation("idle")))
	_library.add_animation("slide_left", _mirrored(_library.get_animation("slide")))
	for id: String in FALLS:
		var f: Array = FALLS[id]
		falls[id] = _fall(ref, _source(open, f[0], f[1]), f[2], f[3])
		var other := PackedVector3Array()
		for i in falls[id].size():
			other.append((falls[id][i - i % AvatarRagdoll.N + AvatarRagdoll.OTHER_SIDE[i % AvatarRagdoll.N]] as Vector3) * Vector3(-1, 1, 1))
		falls[id + "~"] = other
	for f: String in open:
		(open[f][0] as Node).free()
	ref.free_scene()
	return _library

static func _fall(ref: Reference, src: Animation, t0: float, t1: float) -> PackedVector3Array:
	var out := PackedVector3Array()
	var bones := AvatarRagdoll.BONES.map(func(b: StringName) -> int: return ref.skeleton.find_bone(b))
	ref.pose(src, 0.0)      # every take begins on its feet
	var ground := minf(ref.at("LeftToes").y, ref.at("RightToes").y) - ref.ball_height
	ref.pose(src, t0)
	var under := ref.at("Hips") * Vector3(1, 0, 1) + Vector3(0, ground, 0)
	for i in roundi((t1 - t0) * 30.0) + 1:
		ref.pose(src, t0 + i / 30.0)
		var at := ref.joints()
		for k in bones.size():
			var j: Transform3D = at[bones[k]]
			out.append(j.origin * ref.unit - under + (j.basis.y.normalized() * AvatarRagdoll.HEAD_MID if k == AvatarRagdoll.P.HEAD else Vector3.ZERO))
	return out

static func _source(open: Dictionary, file: String, clip: String) -> Animation:
	if not open.has(file):
		var scene: Node = (load(DIR + file + ".glb") as PackedScene).instantiate()
		open[file] = [scene, scene.find_child("AnimationPlayer", true, false)]
	var player: AnimationPlayer = open[file][1]
	var a := player.get_animation(clip if clip != "" else String(player.get_animation_list()[0]))
	for t in a.get_track_count():      # thirty keys a second with corners at every one: a curve goes through them instead
		a.track_set_interpolation_type(t, Animation.INTERPOLATION_CUBIC)
	return a

## Cuts [t0, t1] out of a take. The way the hips travel is removed (the controller moves the body); a loop keeps how they
## rock about it. A repeat loop is closed exactly: the small mismatch between its ends is spread over its length.
static func _slice(src: Animation, t0: float, t1: float, loop: int, resample: float) -> Animation:
	var out := Animation.new()
	var length := t1 - t0
	var k := (resample / length) if resample > 0.0 else 1.0
	out.length = length * k
	out.loop_mode = loop as Animation.LoopMode
	var n := int(ceil(maxf(length, out.length) * KEYS - 0.001))
	for t in src.get_track_count():
		var type := src.track_get_type(t)
		var bone := String(src.track_get_path(t).get_concatenated_subnames())
		if not BONES.has(bone) or not (type == Animation.TYPE_ROTATION_3D or (type == Animation.TYPE_POSITION_3D and bone == "Hips")):
			continue
		var idx := out.add_track(type)
		out.track_set_path(idx, NodePath(SK + bone))
		out.track_set_interpolation_type(idx, Animation.INTERPOLATION_LINEAR)
		var q_fix := Quaternion.IDENTITY
		var p_fix := Vector3.ZERO
		var middle := Vector3.ZERO
		if loop == LOOP:
			if type == Animation.TYPE_ROTATION_3D:
				q_fix = src.rotation_track_interpolate(t, t1).inverse() * src.rotation_track_interpolate(t, t0)
			else:
				p_fix = src.position_track_interpolate(t, t0) - src.position_track_interpolate(t, t1)
				for i in n:
					middle += (src.position_track_interpolate(t, t0 + length * i / n) + p_fix * (float(i) / n)) / n
		for i in n + 1:
			var u := float(i % n if loop == LOOP else i) / float(n)
			var ts := t0 + u * length
			var to := float(i) / float(n) * out.length
			if type == Animation.TYPE_ROTATION_3D:
				var q := src.rotation_track_interpolate(t, ts) * Quaternion.IDENTITY.slerp(q_fix, u)
				out.rotation_track_insert_key(idx, to, q.normalized())
			else:
				var p := src.position_track_interpolate(t, ts) + p_fix * u
				out.position_track_insert_key(idx, to, Vector3(p.x - middle.x, p.y, p.z - middle.z) if loop == LOOP else Vector3(0.0, p.y, 0.0))
	return out

const KEYS := 60                     ## a second of a clip; a gait is one second long
const DOWN_AT := 0.035               ## metres over its lowest the ball of a foot may be and still carry
const CLEARS := 0.095                ## and as high it swings at least, or it would scrape
const LIFTS := 0.25                  ## metres of ground at each end of its swing over which it goes up or down more than along
const NARROW := 0.65                 ## the actors ran with their feet wide apart (to a side: one far ahead of the other)
const SOFT := 5                      ## keys to either side that a joint takes its turn from: a twelfth of a cycle
## One gait out of a take that keeps going (see GAITS). Each foot is taken by itself: when it comes down and when it leaves
## is moved to where the other gaits have it, and while it is down it goes back at the speed of the ground. The swing in
## between stays the take's, eased into both ends. The legs are then bent anew from the hips to those feet.
static func _gait(ref: Reference, src: Animation, g: Array, mirror: bool) -> Animation:
	var a := _slice(src, g[2], g[3], LOOP, 1.0)
	var hips := src.find_track(NodePath(SK + "Hips"), Animation.TYPE_POSITION_3D)
	var gone := src.position_track_interpolate(hips, g[3]) - src.position_track_interpolate(hips, g[2])
	var way := Vector3(-g[4].x, 0, g[4].y)      # (the rig looks down +Z with its left on +X)
	if mirror:
		a = _mirrored(a)
		gone.x = -gone.x
		way.x = -way.x
	var side := Vector3(way.z, 0, -way.x)
	var turn := Basis(Vector3.UP, atan2(way.x, way.z) - atan2(gone.x, gone.z))
	var faces := Basis(Vector3.UP, signf(way.x) * float(g[10]))
	var crosses := 0.5 * float(g[10])      # sideways the hips go round further for the leg that crosses, and back for the one that opens
	# what the take does, turned the way it is wanted
	const N := 60
	var ball := [PackedVector3Array(), PackedVector3Array()]      # along the way, up, to its side
	var sole := [[], []]
	var pole := [PackedVector3Array(), PackedVector3Array()]
	var bounce := 0.0
	for i in N:
		ref.pose(a, i / float(N))
		var at := ref.leg_joints()
		bounce += at[0].origin.y / N
		for s in 2:
			var j := 1 + s * 4
			var b := turn * (at[j + 3].origin as Vector3)
			ball[s].append(Vector3(b.dot(way), b.y, b.dot(side) * lerpf(1.0, NARROW, absf(way.z))))
			sole[s].append((faces * turn * (at[j + 2].basis as Basis)).get_rotation_quaternion())
			var leg := ((at[j + 2].origin as Vector3) - at[j].origin).normalized()
			pole[s].append(faces * turn * AvatarPose._knee(leg, at[0].basis.z, AvatarPose._round_leg(leg, at[j + 1].origin - at[j].origin, at[0].basis.z)))
	# when each foot is down in it: [middle, half of how long], in cycles
	var stands := []
	var low := [INF, INF]
	for s in 2:
		for b: Vector3 in ball[s]:
			low[s] = minf(low[s], b.y)
		var best := [0, 0]
		for i in N:
			var n := 0      # low, and on its way back under the body
			while n < N and ball[s][(i + n) % N].y < low[s] + DOWN_AT and ball[s][(i + n + 1) % N].x < ball[s][(i + n) % N].x:
				n += 1
			if n > best[1]:
				best = [i, n]
		var on: float = best[0] - _crossing(ball[s], best[0], -1, low[s] + DOWN_AT)
		var off: float = best[0] + best[1] - 1 + _crossing(ball[s], best[0] + best[1] - 1, 1, low[s] + DOWN_AT)
		stands.append([(on + off) * 0.5 / N, (off - on) * 0.5 / N])
	var second: float = stands[0][0] + fposmod(stands[1][0] - stands[0][0], 1.0)
	var half: float = g[6] * 0.5
	var far: float = g[5]
	var ends := []      # each foot's place under the hips; then how far, and how fast, it is off where it leaves and where it comes down
	for s in 2:
		var off: Vector3 = _round(ball[s], stands[s][0] + stands[s][1])
		var on: Vector3 = _round(ball[s], stands[s][0] - stands[s][1])
		var to := Vector3((on.x + off.x) * 0.5 * lerpf(NARROW, 1.0, absf(way.z)), 0, (on.z + off.z) * 0.5) + Vector3(way.z, 0, side.z) * float(g[8])
		var ground := Vector3(-far, 0, 0)
		ends.append([to, to + ground * half - off, ground - (_round(ball[s], _beat(half + 0.02, half, stands[s])) - off) / 0.02,
			to - ground * half - on, ground - (on - _round(ball[s], _beat(-half - 0.02, half, stands[s]))) / 0.02])
	# the same again, foot by foot, on the common beat
	var out := a.duplicate(true) as Animation
	var tracks := {}
	for b: String in BONES:
		tracks[b] = out.find_track(NodePath(SK + b), Animation.TYPE_ROTATION_3D)
	var hips_at := out.find_track(NodePath(SK + "Hips"), Animation.TYPE_POSITION_3D)
	var metre := 1.0 / (ref.unit * ref.skeleton.motion_scale)
	for key in KEYS + 1:
		var now := key / float(KEYS)
		var u := now * 2.0
		var body: float = lerpf(stands[0][0], second, u) if u < 1.0 else lerpf(second, stands[0][0] + 1.0, u - 1.0)
		for b: String in BONES:
			if not b.ends_with("Leg") and not b.ends_with("Foot"):
				var t := body
				if b.ends_with("Toes"):
					var s := 0 if b.begins_with("Left") else 1
					t = _beat(now - 0.5 * s, half, stands[s])
				out.track_set_key_value(tracks[b], key, a.rotation_track_interpolate(tracks[b], fposmod(t, 1.0)))
		var h := a.position_track_interpolate(hips_at, fposmod(body, 1.0)) * ref.skeleton.motion_scale * ref.unit
		h = turn * h
		h.y = (float(g[7]) if g[7] > 0.0 else bounce) + (h.y - bounce) * float(g[9])
		var swings := Basis(Vector3.UP, crosses * sin(TAU * now))
		var tilt := (swings * faces * turn * Basis(a.rotation_track_interpolate(tracks["Hips"], fposmod(body, 1.0)))).get_rotation_quaternion()
		out.track_set_key_value(tracks["Hips"], key, tilt)
		out.track_set_key_value(hips_at, key, h * metre)
		for s in 2:
			var when := wrapf(now - 0.5 * s, -0.5, 0.5)
			var t := _beat(when, half, stands[s])
			var b: Vector3 = _round(ball[s], t)
			b.y = ref.ball_height + maxf(b.y - low[s], 0.0)
			var near := 0.0      # 0 on the ground, 1 when it swings freely
			if absf(when) <= half:
				b = Vector3(ends[s][0].x - far * when, b.y, ends[s][0].z)
			else:
				# it leaves the ground and meets it again as fast as the ground goes
				var air := 1.0 - 2.0 * half
				var swing := fposmod(when - half, 1.0) / air
				var rest := 1.0 - swing
				var more: Vector3 = (ends[s][1] * (1.0 + 2.0 * swing) + ends[s][2] * swing * air) * rest * rest + (ends[s][3] * (1.0 + 2.0 * rest) - ends[s][4] * rest * air) * swing * swing
				near = smoothstep(0.0, LIFTS / (far * air), minf(swing, rest))
				# and goes up first, then ahead: it stays over the place it left, or is about to come down on, while it is low
				var over := Vector2(ends[s][0].x - far * (when if (when > 0.0) == (swing < 0.5) else when + (1.0 if swing < 0.5 else -1.0)), ends[s][0].z)
				var xz := over.lerp(Vector2(b.x + more.x, b.z + more.z), near * near)
				var least := ref.ball_height + CLEARS * near
				b = Vector3(xz.x, (b.y + least + sqrt((b.y - least) * (b.y - least) + 0.0004 * near)) * 0.5, xz.y)      # the higher of the two, without a corner
			var i := posmod(floori(t * N), N)
			var part := t * N - floorf(t * N)
			# a boot with weight on it hardly tips over its side, and bends at the ball: the toes stay flat while the heel comes up
			var on: Quaternion = (sole[s][i] as Quaternion).slerp(sole[s][(i + 1) % N], part)
			var foot: String = ["Left", "Right"][s]
			var lies := Basis(on) * ref.at_rest(foot + "Foot").transposed()
			var flat := 1.0 - near
			on = Quaternion(lies.z, -0.75 * flat * asin(clampf(lies.x.y, -1.0, 1.0))) * on
			_leg_to(ref, out, tracks, key, s, Basis(tilt), h, way * b.x + Vector3(0, b.y, 0) + side * b.z, on, swings * (pole[s][i] as Vector3).slerp(pole[s][(i + 1) % N], part), lerpf(0.03, 0.09, near))
			var toes := on.inverse() * (Basis(Vector3.UP, atan2(lies.z.x, lies.z.z)) * ref.at_rest(foot + "Toes")).get_rotation_quaternion()
			out.track_set_key_value(tracks[foot + "Toes"], key, (out.track_get_key_value(tracks[foot + "Toes"], key) as Quaternion).slerp(toes, flat * smoothstep(0.0, 0.1, -lies.z.y)))
	_iron(out, way.z != 0.0)
	_upright(ref, out, crosses)
	return out

## Both arms of one gait on another, turned in the chest as they were; its own shoulders stay as they are.
static func _give_arms(from: Animation, to: Animation) -> void:
	for side: String in ["Left", "Right"]:
		var shoulder := NodePath(SK + side + "Shoulder")
		for bone: String in ["UpperArm", "LowerArm", "Hand"]:
			var t := to.find_track(NodePath(SK + side + bone), Animation.TYPE_ROTATION_3D)
			for key in KEYS + 1:
				var q: Quaternion = from.track_get_key_value(from.find_track(to.track_get_path(t), Animation.TYPE_ROTATION_3D), key)
				if bone == "UpperArm":
					q = (to.track_get_key_value(to.find_track(shoulder, Animation.TYPE_ROTATION_3D), key) as Quaternion).inverse() * from.track_get_key_value(from.find_track(shoulder, Animation.TYPE_ROTATION_3D), key) * q
				to.track_set_key_value(t, key, q)

## Irons out the corners the fitting leaves: a knee near its full length turns every small one into a big one, and gives the
## foot away by nothing when they go. A straight gait is made the same to both sides as well, the mean of it and of itself in
## a mirror half a cycle later: over and over the smallest difference between two steps is a limp.
static func _iron(a: Animation, straight: bool) -> void:
	var from := [a.duplicate(true)]
	if straight:
		from.append(_mirrored(a))
	for t in a.get_track_count():
		var is_turn := a.track_get_type(t) == Animation.TYPE_ROTATION_3D
		for key in KEYS + 1:
			var first: Variant = from[0].track_get_key_value(t, key % KEYS)
			var sum: Variant = first * 0.0
			for other in from.size():
				for i in range(-SOFT, SOFT + 1):
					var x: Variant = from[other].track_get_key_value(t, posmod(key + i + other * KEYS / 2, KEYS))
					sum += x * ((1.0 + cos(PI * i / (SOFT + 1.0))) * (-1.0 if is_turn and first.dot(x) < 0.0 else 1.0))
			a.track_set_key_value(t, key, sum.normalized() if is_turn else sum / (2.0 * (SOFT + 1.0) * from.size()))

## The slide (see SLID), over the breath of a body that stands. It rides on what is under it.
static func _slid(ref: Reference, like: Animation) -> Animation:
	var a := like.duplicate(true) as Animation
	var tracks := {}
	for b: String in BONES:
		tracks[b] = a.find_track(NodePath(SK + b), Animation.TYPE_ROTATION_3D)
	var hips_at := a.find_track(NodePath(SK + "Hips"), Animation.TYPE_POSITION_3D)
	var tilt := Basis.from_euler(Vector3(-0.25, 0.0, -0.10))
	for key in a.track_get_key_count(hips_at):
		var t := a.track_get_key_time(hips_at, key) / a.length * TAU
		var h := Vector3(0.0, SLID_HIPS + 0.005 * sin(t * 9.0) + 0.004 * sin(t * 23.0), 0.0)
		a.track_set_key_value(hips_at, key, h / (ref.unit * ref.skeleton.motion_scale))
		a.track_set_key_value(tracks["Hips"], key, tilt.get_rotation_quaternion())
		for s in 2:
			var sole: Basis = SLID[s][1] * ref.at_rest(["LeftFoot", "RightFoot"][s])
			_leg_to(ref, a, tracks, key, s, tilt, h, (SLID[s][0] as Vector3) + sole * ref_leg[s * 4 + 3], sole.get_rotation_quaternion(), SLID[s][2])
	_upright(ref, a)
	return a

## When in the take (cycles) a foot is where it has to be `when` cycles after the middle of its time on the ground. The take
## is slowed down or hurried without a jerk.
static func _beat(when: float, half: float, stand: Array) -> float:
	return stand[0] + when + (stand[1] - half) * sin(TAU * when) / sin(TAU * half)

## A value of a loop at `t` (cycles).
static func _round(rows: PackedVector3Array, t: float) -> Vector3:
	var x := fposmod(t, 1.0) * rows.size()
	return rows[floori(x) % rows.size()].lerp(rows[(floori(x) + 1) % rows.size()], x - floorf(x))

## How far past row i, going `by`, a foot reaches the height `at` (0..1 of a row).
static func _crossing(rows: PackedVector3Array, i: int, by: int, at: float) -> float:
	var a := rows[posmod(i, rows.size())].y
	var b := rows[posmod(i + by, rows.size())].y
	return clampf((at - a) / maxf(b - a, 0.0001), 0.0, 1.0)

## Bends one leg of the reference body from hips at `h` (metres) to the ball of its foot, and writes the key.
static func _leg_to(ref: Reference, out: Animation, tracks: Dictionary, key: int, s: int, hips: Basis, h: Vector3, ball: Vector3, sole: Quaternion, pole: Vector3, gives := 0.03) -> void:
	var name_: String = ["Left", "Right"][s]
	var k := s * 4
	var up := h + hips * ref_leg[k]
	var to := ball - Basis(sole) * ref_leg[k + 3] - up
	var la := ref_leg[k + 1].length()
	var lb := ref_leg[k + 2].length()
	var dist := AvatarPose._stretch(to.length(), la, lb, gives)
	var dir := to.normalized()
	var along := (la * la - lb * lb + dist * dist) / (2.0 * dist)
	var knee := dir * along + (pole - dir * pole.dot(dir)).normalized() * sqrt(maxf(la * la - along * along, 0.0))
	var hinge := dir.cross(pole).normalized()
	var made := []
	for q: Array in [["UpperLeg", knee, ref_leg[k + 1]], ["LowerLeg", dir * dist - knee, ref_leg[k + 2]]]:
		var y := (q[1] as Vector3).normalized()
		var x := (hinge - y * hinge.dot(y)).normalized()
		var y0 := (q[2] as Vector3).normalized()
		var x0 := ref.at_rest(name_ + q[0]).transposed() * Vector3(-1, 0, 0)      # the axis a knee folds about, in the bone's own space
		x0 = (x0 - y0 * x0.dot(y0)).normalized()
		made.append((Basis(x, y, x.cross(y)) * Basis(x0, y0, x0.cross(y0)).transposed()).get_rotation_quaternion())
	out.track_set_key_value(tracks[name_ + "UpperLeg"], key, (hips.get_rotation_quaternion().inverse() * made[0]).normalized())
	out.track_set_key_value(tracks[name_ + "LowerLeg"], key, ((made[0] as Quaternion).inverse() * made[1]).normalized())
	out.track_set_key_value(tracks[name_ + "Foot"], key, ((made[1] as Quaternion).inverse() * sole).normalized())

## The same clip seen in a mirror.
static func _mirrored(src: Animation) -> Animation:
	var out := src.duplicate(true) as Animation
	for t in src.get_track_count():
		var bone := String(src.track_get_path(t).get_concatenated_subnames())
		var from := src.find_track(NodePath(SK + bone.replace("Left", "@").replace("Right", "Left").replace("@", "Right")), src.track_get_type(t))
		for key in src.track_get_key_count(t):
			var x: Variant = src.track_get_key_value(from, key)
			out.track_set_key_value(t, key, x * Vector3(-1, 1, 1) if x is Vector3 else Quaternion(x.x, -x.y, -x.z, x.w))
	return out

## Raises or lowers the whole take until its lowest foot stands on the floor.
static func _on_the_floor(ref: Reference, anim: Animation) -> void:
	var low := INF
	for i in 33:
		ref.pose(anim, anim.length * i / 32.0)
		low = minf(low, minf(ref.at("LeftToes").y, ref.at("RightToes").y))
	var t := anim.find_track(NodePath(SK + "Hips"), Animation.TYPE_POSITION_3D)
	var up := (ref.ball_height - low) / (ref.unit * ref.skeleton.motion_scale)
	for key in anim.track_get_key_count(t):
		anim.track_set_key_value(t, key, (anim.track_get_key_value(t, key) as Vector3) + Vector3(0, up, 0))

## Takes out the lean and the turn a take's chest has on average and keeps how it moves about that. The posture is then
## the game's to choose, and is the same whatever clip is running. `crosses`: how far the hips swing in it (see _gait); the
## waist takes that up and the chest stays on the target.
static func _upright(ref: Reference, anim: Animation, crosses := 0.0) -> void:
	var straight := ref.skeleton.get_bone_global_rest(ref.skeleton.find_bone("UpperChest")).basis.orthonormalized().get_rotation_quaternion()
	var sum := Quaternion(0, 0, 0, 0)
	for i in 32:
		ref.pose(anim, anim.length * i / 32.0)
		var q := ref.turn("UpperChest").get_rotation_quaternion() * straight.inverse()
		sum += q if q.w >= 0.0 else -q
	var fix := sum.normalized().inverse()
	var bones := ["Spine", "Chest", "UpperChest"]
	var share := [AvatarPose.SPINE_W[0], AvatarPose.SPINE_W[0] + AvatarPose.SPINE_W[1], 1.0]
	var tracks := []
	for b: String in bones:
		tracks.append(anim.find_track(NodePath(SK + b), Animation.TYPE_ROTATION_3D))
	var made := []
	for key in anim.track_get_key_count(tracks[0]):
		var t := anim.track_get_key_time(tracks[0], key)
		ref.pose(anim, t)
		var back := fix * Quaternion(Vector3.UP, -crosses * sin(TAU * t))
		var under := ref.turn("Hips").get_rotation_quaternion()
		var row := []
		for i in 3:
			var now := Quaternion.IDENTITY.slerp(back, share[i]) * ref.turn(bones[i]).get_rotation_quaternion()
			row.append((under.inverse() * now).normalized())
			under = now
		made.append(row)
	for key in made.size():
		for i in 3:
			anim.track_set_key_value(tracks[i], key, made[key][i])

## The blend tree. Parameters (set by Avatar):
##   stand/blend_position, crouch/blend_position    the speed as place() gives it: m/s to the right and ahead of the hips
##   low/blend_amount                               0 standing, 1 crouched
##   gait/scale                                     steps: cycles a second
##   state/transition_request                       move | jump_start | air | land | slide | slide_left | plant
## The state changes at once: AvatarPose.cut() takes the body over from the pose it was in.
## In the air the legs are AvatarPose's and only the back is the take's; on a wall they run as on the ground.
static func tree() -> AnimationNodeBlendTree:
	if _tree != null:
		return _tree
	var bt := AnimationNodeBlendTree.new()
	bt.add_node("stand", _space(STAND, STAND_MESH))
	bt.add_node("crouch", _space(CROUCH, CROUCH_MESH))
	var low := AnimationNodeBlend2.new()
	low.sync = true
	bt.add_node("low", low)
	bt.connect_node("low", 0, "stand")
	bt.connect_node("low", 1, "crouch")
	bt.add_node("gait", AnimationNodeTimeScale.new())
	bt.connect_node("gait", 0, "low")
	bt.add_node("move", AnimationNodeTimeSeek.new())
	bt.connect_node("move", 0, "gait")
	var names := ["move", "jump_start", "air", "land", "slide", "slide_left", "plant"]
	var state := AnimationNodeTransition.new()
	for i in names.size():
		state.add_input(names[i])
		if i > 0:
			bt.add_node(names[i], _clip(names[i]))
	state.set_input_reset(0, false)      # the legs carry on from the step they were in
	bt.add_node("state", state)
	for i in names.size():
		bt.connect_node("state", i, names[i])
	bt.connect_node("output", 0, "state")
	_tree = bt
	return bt

## Clips over a plane of speeds. All of them always run, so they stay in step.
static func _space(points: Dictionary, mesh: Array) -> AnimationNodeBlendSpace2D:
	var space := AnimationNodeBlendSpace2D.new()
	space.auto_triangles = false
	space.min_space = Vector2(-8, -8)
	space.max_space = Vector2(8, 8)
	space.sync = true
	var ids := points.keys()
	for id: String in ids:
		space.add_blend_point(_clip(id), points[id], -1, StringName(id))
	for t: Array in mesh:
		space.add_triangle(ids.find(t[0]), ids.find(t[1]), ids.find(t[2]))
	return space

## Metres one cycle of a clip covers, to the right and ahead, and the part of it that a foot is down.
static func _covers(id: String) -> Vector3:
	var g: Array = GAITS.get(MIRRORED.get(id, id), [Vector2.ZERO, 0, 0, 0, Vector2.ZERO, 0.0, 1.0])
	var far := (g[4] as Vector2) * float(g[5])
	return Vector3(-far.x if MIRRORED.has(id) else far.x, far.y, g[6])

## Where in the blend a body is that goes at `v` (m/s to the right and ahead of its hips): as far from the middle along the
## two axes together as it is fast, and never outside. Nor nearer than a walk: whoever moves takes whole steps, short ones
## if need be; a step half mixed with standing still would drag its feet.
static func place(v: Vector2) -> Vector2:
	var sum := absf(v.x) + absf(v.y)
	if sum < 0.001:
		return Vector2.ZERO
	var p := v * (maxf(v.length(), STAND["walk"].y) / sum)
	return p / maxf(1.0, absf(p.x) / STAND["run_right"].x + absf(p.y) / (STAND["run"] if v.y < 0.0 else STAND["sprint"]).y)

## The same place in the crouched blend, which has one speed only.
static func place_low(p: Vector2) -> Vector2:
	return p * (CROUCH["crouch"].y / maxf(absf(p.x) + absf(p.y), STAND["walk"].y))

## What one cycle covers (see _covers) with the blend at `p` (from place).
static func cycle(p: Vector2, crouched: bool) -> Vector3:
	for t: Array in _spaces[1 if crouched else 0]:
		var w: Vector2 = (t[1] as Transform2D).basis_xform(p - (t[0] as Vector2))
		if w.x > -0.0001 and w.y > -0.0001 and w.x + w.y < 1.0001:
			return (t[2] as Vector3) * (1.0 - w.x - w.y) + (t[3] as Vector3) * w.x + (t[4] as Vector3) * w.y
	return Vector3.ZERO

static func _clip(anim_name: String) -> AnimationNodeAnimation:
	var n := AnimationNodeAnimation.new()
	n.animation = &"op/" + anim_name
	return n
