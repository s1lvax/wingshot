class_name AvatarPose
extends SkeletonModifier3D
## Runs after the animation, once per posed frame: stands the feet on the ground and keeps them there, turns the spine
## to the aim, and lets AvatarArms put the weapon where it is held and both hands on it.
## Everything is in skeleton space (the rig faces +Z, one unit is `unit` metres). The bones are read once, worked on in
## `gb` and `gp`, and written once.

const UP := Vector3.UP
enum { HIPS, SPINE, CHEST, UPPER, NECK, HEAD, SH_L, UA_L, LA_L, HA_L, SH_R, UA_R, LA_R, HA_R, UL_L, LL_L, FT_L, UL_R, LL_R, FT_R }
const PARENT: Array[int] = [-1, HIPS, SPINE, CHEST, UPPER, NECK, UPPER, SH_L, UA_L, LA_L, UPPER, SH_R, UA_R, LA_R, HIPS, UL_L, LL_L, HIPS, UL_R, LL_R]
const SPINE_W := [0.25, 0.35, 0.40]
const FINGERS := ["Index", "Middle", "Ring", "Little"]
const FINGER_SEGS := ["Proximal", "Intermediate", "Distal"]
const THUMB_SEGS := ["Metacarpal", "Proximal", "Distal"]

# --- fed by Avatar every frame ---
var unit: float = 1.0               ## metres per skeleton unit (the body's scale)
var dt: float = 0.0                 ## seconds since the pose before this one
var twist: float = 0.0              ## upper-body yaw on top of the legs, radians, + is to the body's left
var pitch: float = 0.0              ## aim pitch, + up
var ads: float = 0.0
var lean: float = 0.0               ## chest pitched forward, radians, whatever clip is running
var side_lean: float = 0.0          ## chest leaned to the body's right, radians
var steady: float = 0.0             ## 0..1 the chest no longer rocks with the clip's steps: a weapon is up
var recoil: float = 0.0             ## 0..1, the shot in the body; decays in Avatar
var hurt := Vector3.ZERO            ## a hit in the chest: tipped back, leaned to its left, turned to its left, radians
var nod := Vector3.ZERO             ## and in the head, the same
var mantle: float = 0.0             ## 0..1
var mantle_edge := Vector3.ZERO     ## world: the edge it climbs or flies at, ZERO for none
var _wall_ok := false               # a wall was found beside the body this frame (skeleton space below)
var _wall_p := Vector3.ZERO
var _wall_n := Vector3.ZERO
var wall: float = 0.0               ## wall-run: -1 wall on the left, 1 on the right, 0 none
var bank: float = 0.0               ## how far the whole body is rolled for that, radians
var combat: float = 0.0             ## 0..1 shoulders rounded into the weapon
var still: float = 0.0              ## 0..1 standing still
var clock: float = 0.0              ## this body's own time, for breathing and the small shifts of its weight
var free_arms: bool = false         ## the hands are at something on the ground (planting, defusing)
var at_work: float = 0.0            ## 0..1 bent over it
var thick: float = 0.0              ## metres this body's chest stands out further than the reference body's
var chest := Basis()                ## how the chest is turned and leans, whatever its clip does with it: its right, its up, its back
var arms := AvatarArms.new()        ## the weapons, and the hands on them
var ragdoll: AvatarRagdoll
var keep_pose: bool = false         ## remember the solved pose (set for bodies posed less often than drawn)
var snap: bool = false              ## the next pose is taken as it is, nothing eases toward it
var hold_pose: bool = false         ## this frame, reuse the remembered pose instead of solving

# the legs
var grounded: bool = false          ## on its feet: they are the ground's, not the clip's
var feet_ik: float = 0.0            ## 0..1, the same, eased
var standing: bool = false          ## on the ground and going nowhere: each foot stays put and steps home by itself
var speed: float = 0.0              ## over the ground, metres a second
var turns: float = 0.0              ## how far the hips still have to turn to where the body will stand, radians
var step: float = 0.0               ## where the clip is in its pair of steps, 0..1: the left foot has the weight about 0, the right one about 0.5
var weighs: float = 0.2             ## and for how much of it to either side
var stride: float = 1.0             ## length of the steps against the clip's
var lift: float = 1.0               ## height of the steps against the clip's
var going := Vector3(0, 0, 1)       ## the way the clip's steps go
var warp: float = 0.0               ## and how far from there the body really goes, radians
var drop: float = 0.0               ## hips lower than the clip has them, metres
var shift: Vector3 = Vector3.ZERO   ## hips moved over the feet, metres
var back: float = 0.0               ## the whole body moved along the way it faces, metres: a crouch reaches far ahead of its feet
var hanging: bool = false           ## off the ground: the legs trail, tuck and reach by how the body rises and falls
var rise: float = 0.0               ## metres a second, up
var dash: float = 0.0               ## -1..1 how much of a run it is in the air, along the way the hips face
var thrust: float = 0.0             ## 0..1 on the exo's jets
var tuck: float = 0.0               ## 0..1 crouched in the air
var near: bool = true               ## close enough to look for the ground under each foot

# --- read by Avatar ---
var ground_look_l: String = ""
var ground_look_r: String = ""
var stepped: int = 0                ## feet that came down since last read: 1 left, 2 right
var late: float = 0.0               ## metres the foot with the weight is further behind the body than its clip has it: the steps are slow
## The same pose on the reference body: its joints in metres, skeleton axes. Legs, weapon and arms are worked out on it
## and only then put on this one, so every skin is hit in exactly the same places.
var rp: PackedVector3Array = PackedVector3Array()

var gb: Array[Basis] = []           ## the drawn pose: global basis of each bone (see the enum), in skeleton space
var gp: PackedVector3Array = PackedVector3Array()
var _off: PackedVector3Array = PackedVector3Array()   # each bone from its parent, at rest
var _ref: PackedVector3Array = PackedVector3Array()   # the same on the reference body, metres
var _i: PackedInt32Array = PackedInt32Array()         # skeleton index of each bone of the enum
var _q: Array[Quaternion] = []      # what was written last
var _own := Vector3.ZERO            # where this body holds the weapon, from where the reference body does, metres
var _kept: bool = false
var _roll: Array[float] = [0.0, 0.0]
var level: float = 0.0              ## how far the head is tipped to the right to be level again, radians
var _fold: float = 0.0              # how far the right shoulder is brought ahead, against the left

# after cut(): how the upper body was turned against the clip's new place, and how much of that is left
var _cut: Array[Quaternion] = []
var _cut_hips := Vector3.ZERO
var _cut_left := Vector2.ZERO       # and how fast it goes
var _cut_rate: float = 24.0
var _cut_new: bool = false
var _cut_feet: bool = false
var _stands_on: int = -1
var _clip_hips := []                # [basis, position] of the clip's own hips, while the drawn ones are still on their way there

var _b: Dictionary = {}             # bone name -> index
var _ray := PhysicsRayQueryParameters3D.new()
var _finger_idx: Array[PackedInt32Array] = [PackedInt32Array(), PackedInt32Array()]  # per side
var _thumb_idx: Array[PackedInt32Array] = [PackedInt32Array(), PackedInt32Array()]
var _finger_axis: Dictionary = {}   # bone index -> the axis it closes about, in its own space
var _curl: PackedVector2Array = PackedVector2Array([Vector2(0.5, 0.5), Vector2(0.5, 0.5)])   # wanted: other fingers, index finger
var _curled: PackedVector2Array = PackedVector2Array([Vector2(-1, -1), Vector2(-1, -1)])
var _rest_hand: Array[Basis] = [Basis(), Basis()]      # as if its fingers pointed straight out to the side and its palm down
var _as_made: Array[Basis] = [Basis(), Basis()]        # a hand as the clips have it -> the same on this body, whose hands may be modelled half turned
var _made_roll: Array[float] = [0.0, 0.0]              # and by how much, about the forearm
var _rest_spine: Array[Quaternion] = [Quaternion(), Quaternion(), Quaternion()]
var _rest_limb: Array[Basis] = []   # each bone of a limb at rest in the frame of its hinge: left arm (upper, lower, hand), right arm, left leg, right leg

func bind() -> void:
	var sk := get_skeleton()
	_ref = AvatarAnims.ref_bones
	_leg = AvatarAnims.ref_leg
	_ball_h = AvatarAnims.ref_ball
	_hips_scale = _ref[HIPS].y / (sk.get_bone_rest(sk.find_bone("Hips")).origin.y * unit)
	_b.clear()
	for i in sk.get_bone_count():
		_b[StringName(sk.get_bone_name(i))] = i
	_i.resize(PARENT.size())
	_off.resize(PARENT.size())
	gp.resize(PARENT.size())
	rp.resize(PARENT.size())
	gb.resize(PARENT.size())
	_q.resize(PARENT.size())
	for k in PARENT.size():
		_i[k] = _b[Avatar.HIT_BONES[k]]
		_off[k] = sk.get_bone_rest(_i[k]).origin
		gb[k] = sk.get_bone_global_rest(_i[k]).basis.orthonormalized()
		gp[k] = sk.get_bone_global_rest(_i[k]).origin
	for k in 3:
		_rest_spine[k] = gb[SPINE + k].get_rotation_quaternion()
	_rest_limb.clear()
	for a: int in [UA_L, UA_R, UL_L, UL_R]:
		# the axis an elbow or a knee folds about, on a straight limb: arms bend forward, knees too
		var hinge := Vector3(1, 0, 0) if a >= UL_L else Vector3(0, -1 if a == UA_L else 1, 0)
		for k in 3:
			var along := (gp[a + mini(k, 1) + 1] - gp[a + mini(k, 1)]).normalized()      # a hand is measured from its forearm
			var n := (hinge - along * hinge.dot(along)).normalized()
			_rest_limb.append(Basis(along, n.cross(along), n).transposed() * gb[a + k])
	for s in 2:
		var side := "Left" if s == 0 else "Right"
		_own_ball[s] = sk.get_bone_rest(_b[StringName(side + "Toes")]).origin * unit
		_own_ball_h[s] = sk.get_bone_global_rest(_b[StringName(side + "Toes")]).origin.y * unit
		var hand := HA_L if s == 0 else HA_R
		var knuckle := func(f: String) -> Vector3: return sk.get_bone_global_rest(_b[StringName(side + f + "Proximal")]).origin
		var out := Vector3(1 if s == 0 else -1, 0, 0)
		var f0: Vector3 = (knuckle.call("Middle") - gp[hand]).normalized()
		var p0: Vector3 = f0.cross(knuckle.call("Index") - knuckle.call("Little")).normalized() * out.x
		var even := Basis(out, Vector3.DOWN, out.cross(Vector3.DOWN)) * Basis(f0, p0, f0.cross(p0)).transposed()
		var turned := even.get_rotation_quaternion()
		_made_roll[s] = 2.0 * atan2(Vector3(turned.x, turned.y, turned.z).dot(out), turned.w)
		_rest_hand[s] = even * gb[hand]
		_as_made[s] = gb[hand].transposed() * _rest_hand[s]
		_rest_foot[s] = gb[FT_L if s == 0 else FT_R]
		_toe_i[s] = _b[StringName(side + "Toes")]
		_rest_toes[s] = sk.get_bone_global_rest(_toe_i[s]).basis.orthonormalized()
		_finger_idx[s] = PackedInt32Array()
		_thumb_idx[s] = PackedInt32Array()
		for f: String in FINGERS:
			for seg: String in FINGER_SEGS:
				_finger_idx[s].append(_b.get(StringName(side + f + seg), -1))
		for seg: String in THUMB_SEGS:
			_thumb_idx[s].append(_b.get(StringName(side + "Thumb" + seg), -1))
		# fingers close toward the palm: about -Z for the left hand, +Z for the right, in rest world axes
		for i: int in _finger_idx[s]:
			if i >= 0:
				_finger_axis[i] = ((even * sk.get_bone_global_rest(i).basis).inverse() * Vector3(0, 0, -out.x)).normalized()
		for i: int in _thumb_idx[s]:
			if i >= 0:
				_finger_axis[i] = ((even * sk.get_bone_global_rest(i).basis).inverse() * Vector3(0, out.x, 0)).normalized()
	_ray.collision_mask = 1
	arms.bind(self)

static var cost_usec: int = 0      # time spent posing, all bodies, since last read (for the frame-rate test)

func _process_modification() -> void:
	var t0 := Time.get_ticks_usec()
	var sk := get_skeleton()
	if ragdoll != null and ragdoll.active:
		lie()
	elif hold_pose and _kept:
		# a far body on a frame it is not posed: put back what was solved last time
		_write(sk)
	elif not _i.is_empty() and arms.gun != null:
		_heal(sk)
		for k in PARENT.size():
			var g := sk.get_bone_global_pose(_i[k])
			gb[k] = g.basis
			gp[k] = g.origin
		gb[HA_L] *= _as_made[0]
		gb[HA_R] *= _as_made[1]
		if snap:
			dt = 1.0
		_feet(sk)
		arms.settle(dt)
		_spine()
		arms.solve(dt)
		_turns()
		_write(sk)
		snap = false
		_kept = true
	cost_usec += Time.get_ticks_usec() - t0

func _turns() -> void:
	for k in PARENT.size():
		_q[k] = ((gb[PARENT[k]].transposed() * gb[k]) if k > 0 else gb[k]).get_rotation_quaternion()

## The body of someone who died, and what it carries.
func lie() -> void:
	ragdoll.pose(self)
	_turns()
	_write(get_skeleton())
	arms.lie()

func _write(sk: Skeleton3D) -> void:
	sk.set_bone_pose_position(_i[HIPS], gp[HIPS])
	for k in PARENT.size():
		sk.set_bone_pose_rotation(_i[k], _q[k])
	for s in 2:
		sk.set_bone_pose_rotation(_toe_i[s], _toes[s])

## A critically damped way to nothing, exact for any step: [what is left, how fast it changes].
static func _fades(x: Vector2, k: float, sec: float) -> Vector2:
	var v := x.y + x.x * k
	return Vector2(x.x + v * sec, x.y - v * k * sec) * exp(-k * sec)

## The same way to somewhere: it leaves as fast as it goes and arrives at rest, at every frame rate.
static func _eases(x: Vector2, to: float, k: float, sec: float) -> Vector2:
	return _fades(Vector2(x.x - to, x.y), k, sec) + Vector2(to, 0)

## Call before a clip is moved to another place in its time: the body goes there from where it is now. A first step says
## which foot it stands on meanwhile (0 left, 1 right): that one stays where it is, the other one leaves at once.
func cut(stands_on := -1, quick := 24.0) -> void:
	_stands_on = stands_on
	_cut_rate = quick
	var sk := get_skeleton()
	if _cut.is_empty():
		_cut.resize(UL_L)
		_cut.fill(Quaternion.IDENTITY)
	for k in UL_L:
		_cut[k] = Quaternion.IDENTITY.slerp(_cut[k], _cut_left.x) * sk.get_bone_pose_rotation(_i[k])
	_cut_hips = _cut_hips * _cut_left.x + sk.get_bone_pose_position(_i[HIPS])
	_cut_new = true
	_cut_feet = true

func _heal(sk: Skeleton3D) -> void:
	_clip_hips.clear()
	if _cut_new:
		_cut_new = false
		_cut_left = Vector2(1, 0)
		_cut_hips -= sk.get_bone_pose_position(_i[HIPS])
		for k in UL_L:
			_cut[k] *= sk.get_bone_pose_rotation(_i[k]).inverse()
	if snap or _cut_left.x < 0.002:
		_cut_left = Vector2.ZERO
		return
	_cut_left = _fades(_cut_left, _cut_rate, dt)
	_clip_hips = [Basis(sk.get_bone_pose_rotation(_i[HIPS])), sk.get_bone_pose_position(_i[HIPS])]
	sk.set_bone_pose_position(_i[HIPS], sk.get_bone_pose_position(_i[HIPS]) + _cut_hips * _cut_left.x)
	for k in UL_L:
		sk.set_bone_pose_rotation(_i[k], Quaternion.IDENTITY.slerp(_cut[k], _cut_left.x) * sk.get_bone_pose_rotation(_i[k]))

## Drops the remembered pose, so a body that comes back is not drawn as its own corpse for a frame.
func forget() -> void:
	_kept = false
	hold_pose = false
	_curled = PackedVector2Array([Vector2(-1, -1), Vector2(-1, -1)])

# ------------------------------------------------------------------ feet
enum { FREE, PLANTED, STEPPING }    # a foot goes where the clip has it | stays where it came down | is on its way home
const STEP_AT := 0.14               ## metres, and
const STEP_TURN := 0.42             ## radians a planted foot may be out of place before it steps home
const PIVOTS := 0.7                 ## radians a leg is twisted at most: the foot then turns on its ball
const STEP_SEC := 0.24
const STEP_HIGH := 0.075
const KNEEL := Vector3(0.20, 0.0, 0.31)      ## the ball of the front foot of a body on one knee: where a crouch has it
const HEEL := 0.19                  ## metres from the ball of a foot back to where its boot ends
const FOLDED := 0.17                ## metres an ankle stays away from its hip
const YIELDS := 0.075               ## the last part of its length a leg takes slowly, or its knee snaps
const ROLLS := 0.97                 ## of its length a leg reaches before its foot rolls up over the ball
# The legs in the air: [ball of the leading foot from the hips (out, up, ahead; metres), its toes down (radians), the same of the
# trailing foot], jumped on the spot and jumped from a run
const RISING := [[Vector3(0.10, -0.93, -0.05), 0.75, Vector3(0.11, -0.88, -0.17), 1.0], [Vector3(0.09, -0.56, 0.30), 0.15, Vector3(0.09, -0.84, -0.48), 1.2]]
const TOP := [[Vector3(0.13, -0.70, 0.05), 0.35, Vector3(0.14, -0.66, -0.16), 0.8], [Vector3(0.10, -0.62, 0.33), 0.05, Vector3(0.11, -0.60, -0.40), 1.25]]
const FALLING := [[Vector3(0.14, -0.86, 0.12), -0.05, Vector3(0.15, -0.82, -0.03), 0.3], [Vector3(0.11, -0.85, 0.36), -0.2, Vector3(0.12, -0.70, -0.20), 0.7]]
const HOVER := [[Vector3(0.10, -0.70, -0.04), 0.75, Vector3(0.11, -0.65, -0.22), 1.05], [Vector3(0.10, -0.64, 0.08), 0.65, Vector3(0.11, -0.59, -0.32), 1.25]]
const CLIMB := [[Vector3(0.13, -0.42, 0.34), 0.0, Vector3(0.11, -0.80, -0.20), 0.9], [Vector3(0.13, -0.42, 0.36), 0.0, Vector3(0.11, -0.74, -0.30), 1.0]]

var _leg: PackedVector3Array = PackedVector3Array()   # reference offsets: hip joint, knee, ankle, ball of the foot; left, then right
var _ball_h: float = 0.045
var _hips_scale: float = 1.0        # this skin's hips to the reference's
var _own_ball: Array[Vector3] = [Vector3.ZERO, Vector3.ZERO]      # this skin's ankle to ball of the foot, metres
var _own_ball_h: Array[float] = [0.0, 0.0]
var _mode: Array[int] = [FREE, FREE]
var _at: Array[Vector3] = [Vector3.ZERO, Vector3.ZERO]            # where a planted foot stands; where a stepping one left (world)
var _at_yaw: Array[float] = [0.0, 0.0]
var _gap: Array[Vector3] = [Vector3.ZERO, Vector3.ZERO]           # drawn foot minus the clip's, fading while the foot is free
var _gap_v: Array[Vector3] = [Vector3.ZERO, Vector3.ZERO]         # and how fast it changes: a foot leaves the ground from rest
var _gap_yaw: Array[Vector2] = [Vector2.ZERO, Vector2.ZERO]       # [angle, how fast]
var _clip_at: Array[Vector3] = [Vector3.ZERO, Vector3.ZERO]       # the clip's foot a frame ago (world)
var _step_t: Array[float] = [0.0, 0.0]
var _down: Array[bool] = [false, false]                           # on the move: it has the weight now
var _tips: Array[Vector2] = [Vector2.ZERO, Vector2.ZERO]          # how far its heel comes up for it, radians, and how fast
var _reach: Array[float] = [0.0, 0.0]                             # hip to where the ankle is wanted, against the length of the leg
var _floor: Array[float] = [0.0, 0.0]                             # height of the ground under each foot (world)
var _ground: Array[Vector2] = [Vector2.ZERO, Vector2.ZERO]        # and over the body's own feet, eased, and how fast it changes
var _normal: Array[Vector3] = [Vector3.UP, Vector3.UP]
enum { STANDS, HANGS, OTHER }
var _manner: int = STANDS                                         # what the legs were at a frame ago: the ground's | the air's | the take's own (a slide, a wall, a knee on the floor)
var _lands: bool = false                                          # it touched the ground a frame ago: what it still has to fall is no stair
var _lead: int = 0                                                # the foot that goes ahead in the air: 0 left
var _drawn: Array[Vector3] = [Vector3.ZERO, Vector3.ZERO]         # where the ball of each foot was drawn last (world)
var _ball_was: Array[Vector3] = [Vector3.ZERO, Vector3.ZERO]      # the same with its height over the ground
var _goes: Array[Vector3] = [Vector3.ZERO, Vector3.ZERO]          # and how fast it went
var _leaves: Array[Vector3] = [Vector3.ZERO, Vector3.ZERO]        # and when it began its way home
var _heads: Array[float] = [0.0, 0.0]                             # and how it will be turned there (world)
var _new: Array[bool] = [false, false]                            # the clip was cut a frame ago
var _sole: Array[Basis] = [Basis(), Basis()]                      # and how it was turned (world), before its heel came up
var _spin: Array[Vector3] = [Vector3.ZERO, Vector3.ZERO]          # and how fast it turned: axis times radians a second
var _knee_was: Array[float] = [0.0, 0.0]                          # how far round the leg its knee was
var _knee_off: Array[Vector2] = [Vector2.ZERO, Vector2.ZERO]      # and how far from where a new clip has it, and how fast that goes
var _gap_turn: Array[Quaternion] = [Quaternion.IDENTITY, Quaternion.IDENTITY]     # the turn of a foot against the clip's at a change between ground and air
var _turn_left: Array[Vector2] = [Vector2.ZERO, Vector2.ZERO]     # and what is left of it, 1 to 0, fading like _gap, and how fast
var _fade: float = 12.0                                           # how fast they fade, a second
var _wait: float = 0.0                                            # seconds a landing, or a body getting up from its knee, keeps its feet where they are
var _yaw_was: float = 0.0                                         # the way of the feet a frame ago
var _knee_warp: float = 0.0                                       # how far the knees go round toward the way of the feet
var _rest_foot: Array[Basis] = [Basis(), Basis()]
var _rest_toes: Array[Basis] = [Basis(), Basis()]
var _toes: Array[Quaternion] = [Quaternion(), Quaternion()]       # how they are bent
var _toe_i: Array[int] = [-1, -1]
var _pelvis := Vector2.ZERO         # the hips lower for the lower foot, metres, and how fast
var _at_rest: float = 0.0           # 0..1 in the stance of a shooter who stands
var _hip_y: float = 0.0
var _climbs: float = 0.0            # metres a second the ground takes it up, evened out: a stair does it by jerks
var _origin: Vector3 = Vector3.ZERO

func _feet(sk: Skeleton3D) -> void:
	var gt := sk.global_transform
	var rot := gt.basis.orthonormalized()
	var o := gt.origin
	var yaw := atan2(rot.z.x, rot.z.z)
	if _origin.distance_squared_to(o) > 2.25:      # put somewhere else
		snap = true
	var dy := 0.0
	if not snap and grounded and not hanging and _manner != HANGS and not _lands:
		# a stair lifts or drops the player at once: the feet stay on theirs and the hips come after
		dy = clampf(o.y - _origin.y, -0.5, 0.5)
		_pelvis.x -= dy
		_ground[0].x -= dy
		_ground[1].x -= dy
	_climbs = lerpf(_climbs, dy / maxf(dt, 0.00001), 1.0 - exp(-dt * 6.0))
	var gone := o - _origin
	_origin = o
	var blend := 1.0 if snap else 1.0 - exp(-dt * 20.0)
	gb[HIPS] = Basis(Vector3.RIGHT, HIPS_TIP * at_work) * gb[HIPS]
	var hips_b := gb[HIPS]
	var h := gp[HIPS] * (unit * _hips_scale) + Vector3(0, 0, back)
	# the bounce of the body goes with the length of its stride
	_hip_y = h.y if snap else lerpf(_hip_y, h.y, minf(1.0, dt * 3.0))
	var move := shift + Vector3(0, (_hip_y - h.y) * (1.0 - clampf(lift, 0.4, 1.0)) * feet_ik - drop, 0)
	var turn := Basis(UP, warp)
	_knee_warp = clampf(warp, -0.7, 0.7) if snap else move_toward(_knee_warp, clampf(warp, -0.7, 0.7), dt * 8.0)
	var knees := Basis(UP, _knee_warp) * hips_b.z      # ahead, for a knee
	_at_rest = lerpf(_at_rest, feet_ik * clampf(1.0 - speed / 1.4, 0.0, 1.0), 1.0 if snap else 1.0 - exp(-dt * 10.0))
	var at_rest := _at_rest
	var kneels := at_work > 0.0 and not grounded and not hanging
	var knee_at := [0.0, 0.0]                                     # how far round the leg from ahead the knee points, radians
	var ball: Array[Vector3] = [Vector3.ZERO, Vector3.ZERO]       # world, height over the body's feet in y
	var foot: Array[Basis] = [Basis(), Basis()]                   # world
	var moved := [0.0, 0.0]                                       # how far out of place a planted foot is, against what is allowed
	var clip_ball: Array[Vector3] = [Vector3.ZERO, Vector3.ZERO]
	var under: Array[Vector3] = [Vector3.ZERO, Vector3.ZERO]      # the clip's foot from the joint of its hip (world), and in y how far out a leg reaches
	if hanging and _manner != HANGS:
		leads()
	# out of a slide the hips are still low: a foot that swings has no more room under them than that
	var room := lift if _clip_hips.is_empty() else lift * clampf(gp[HIPS].y / (_clip_hips[1] as Vector3).y, 0.0, 1.0)
	for s in 2:
		var k := s * 4
		var ul := UL_L + s * 3
		var hip := h + hips_b * _leg[k]
		var knee := hip + gb[ul] * _leg[k + 1]
		var ankle := knee + gb[ul + 1] * _leg[k + 2]
		var b := ankle + gb[ul + 2] * _leg[k + 3]
		foot[s] = gb[ul + 2]
		if not _clip_hips.is_empty():      # the feet are the clip's at once, and get there by _gap
			var over: Basis = _clip_hips[0] * hips_b.transposed()
			b = (_clip_hips[1] as Vector3) * (unit * _hips_scale) + Vector3(0, 0, back) + over * (b - h)
			foot[s] = over * foot[s]
		knee_at[s] = _round_leg((ankle - hip).normalized(), knee - hip, hips_b.z)
		foot[s] = turn * foot[s]
		if at_rest > 0.0:      # the take stands with its legs wide apart and one knee out to the side; a shooter stands with one foot behind the other
			b.x *= lerpf(1.0, 0.68 + 0.12 * tuck, at_rest)
			if s == 1:
				foot[s] = Basis(UP, 0.6 * at_rest * (1.0 - tuck)) * foot[s]
				knee_at[s] -= 0.6 * at_rest * (1.0 - tuck)
		# never through the floor, whatever two takes make of a leg on the way from one to the other, and with some room under it while it swings
		var beat := wrapf(step - 0.5 * s, -0.5, 0.5)
		var room_ := 0.0
		if grounded and not standing:
			var swung := clampf((fposmod(beat, 1.0) - weighs) / (1.0 - 2.0 * weighs), 0.0, 1.0)
			room_ = minf(0.08, 0.5 * minf(swung, 1.0 - swung))
		b.z -= back
		b += going * ((b.x * going.x + b.z * going.z) * (stride - 1.0))
		b = turn * Vector3(b.x, _ball_h + maxf(maxf(b.y - _ball_h, 0.0) * room, room_), b.z) + Vector3(0, 0, back)
		if kneels and s == 0:
			foot[s] = turn * Basis(UP, -0.12) * _rest_foot[s]
			b = turn * KNEEL + Vector3(0, _ball_h, 0)
			knee_at[s] = -0.12
		if hanging:
			b = _hang(s) + Vector3(0, h.y + move.y, 0)
			b.z = lerpf(0.3, b.z, smoothstep(0.35, 0.75, h.y + move.y))      # still down by the floor (a jump out of a slide): the feet stay ahead
			foot[s] = turn * Basis(Vector3.RIGHT, _toes_down) * _rest_foot[s]
			b = turn * Vector3(b.x, 0, b.z) + Vector3(0, maxf(b.y, 0.0), 0)
			knee_at[s] = -0.12 if s == 0 else 0.12
		clip_ball[s] = rot * b + Vector3(o.x, 0.0, o.z)
		under[s] = rot * (b - hip - move)
		under[s].y = sqrt(maxf(pow((_leg[k + 1].length() + _leg[k + 2].length()) * ROLLS + _leg[k + 3].length() * 0.9, 2.0) - under[s].y * under[s].y, 0.04))
		foot[s] = rot * foot[s]
		var gap := _at[s] - _home(clip_ball[s], turns)
		moved[s] = maxf(Vector2(gap.x, gap.z).length() / STEP_AT, absf(wrapf(_at_yaw[s] - yaw - warp - turns, -PI, PI)) / STEP_TURN)
	var foot_yaw := yaw + warp
	var manner := HANGS if hanging else (STANDS if grounded else OTHER)
	var changed := manner != _manner
	var cuts := _cut_feet and not snap and not changed      # (a change between ground and air carries them over by itself)
	_cut_feet = false
	if changed:
		_fade = 6.0 if hanging and rise < 2.0 or kneels else (8.0 if wall != 0.0 else 12.0)
		for s in 2:
			_drawn[s] += Vector3(_goes[s].x * dt, gone.y + _goes[s].y * dt, _goes[s].z * dt) if not snap else gone      # it goes on as it went
			_gap[s] = _drawn[s] - clip_ball[s] - Vector3(0, o.y, 0)
			_gap_v[s] = Vector3.ZERO
			_gap_yaw[s] = Vector2.ZERO
			_turns_on(s, _sole[s] * foot[s].inverse())
			_mode[s] = FREE
			if grounded and standing and _manner == HANGS:      # landed on the spot: both feet stay where they touch the ground until the knees have taken it
				_mode[s] = PLANTED
				_at[s] = _drawn[s]
				_at_yaw[s] = foot_yaw
				_gap[s] = Vector3(0, _drawn[s].y - o.y - _ball_h, 0)
				stepped |= 1 << s
			elif kneels and s == 0 and moved[0] < 1.5:      # one knee goes down, the other foot stays
				_mode[0] = PLANTED
		_wait = 0.3 if _manner == HANGS or at_work > 0.0 else 0.0
		_manner = manner
	var landed := _lands
	_lands = grounded and (changed and hanging != grounded or _lands and gone.y < -0.6 * dt)      # (it is on the floor before it is drawn there)
	_wait -= dt
	var turned := wrapf(foot_yaw - _yaw_was, -PI, PI) if not changed else 0.0
	_yaw_was = foot_yaw
	late = 0.0
	for s: int in ([0, 1] if moved[0] >= moved[1] else [1, 0]):
		var clip: Vector3 = clip_ball[s]
		var v := (clip - _clip_at[s]) / maxf(dt, 0.00001) if not (cuts or changed) else Vector3.ZERO
		_clip_at[s] = clip
		if _new[s]:      # only now is it known how fast the clip it was cut to has it going
			_gap_v[s] = _goes[s] - v
		_new[s] = cuts or changed
		if cuts and _mode[s] == FREE:
			_let_go(s, clip, v, foot_yaw)
		var beat := wrapf(step - 0.5 * s, -0.5, 0.5)
		var carries: bool = grounded and not (cuts and s == 1 - _stands_on) \
			and (beat > -weighs and beat < weighs + 0.04 or s == _stands_on and _cut_left.x > 0.1)      # (it comes up before it goes on)
		var fix := 0.0
		var bare := -INF
		var was_free: bool = _mode[s] == FREE
		if snap:
			_mode[s] = PLANTED if standing else FREE
			_at[s] = clip
			_at_yaw[s] = foot_yaw
			_gap[s] = Vector3.ZERO
			_gap_v[s] = Vector3.ZERO
			_gap_yaw[s] = Vector2.ZERO
			_turn_left[s] = Vector2.ZERO
		elif not grounded:
			if _mode[s] != FREE and not (kneels and s == 0 and moved[0] < 1.5):
				_let_go(s, clip, v, foot_yaw)
		elif _mode[s] == PLANTED:
			if not standing:
				_let_go(s, clip, v, foot_yaw)
			elif moved[s] > 1.0 and _wait <= 0.0 and _mode[1 - s] != STEPPING:
				_mode[s] = STEPPING
				_step_t[s] = 0.0
				_heads[s] = foot_yaw + turns
				_at[s].y = _ball_h + _gap[s].y
				_leaves[s] = Vector3.ZERO
		elif _mode[s] == STEPPING:
			if not standing:
				_let_go(s, clip, v, foot_yaw)
		elif standing:
			# caught in the air by a stop: the foot that is ahead, or the lower one, comes down where it is and brakes; the
			# other one finishes its step
			_at[s] = clip + _gap[s] - (v * dt if _down[s] else Vector3.ZERO)
			_at_yaw[s] = foot_yaw + _gap_yaw[s].x
			var other := clip_ball[1 - s] + _gap[1 - s]
			var ahead := (_at[s] - other).dot(gone) / maxf(gone.length(), 0.01)
			if (_mode[1 - s] == STEPPING or _mode[1 - s] == FREE and _at[s].y - 0.3 * ahead <= other.y) and _reach[s] < 0.97:
				_mode[s] = PLANTED
				_gap[s] = Vector3(0, _at[s].y - _ball_h, 0)
				stepped |= 1 << s
			else:
				_mode[s] = STEPPING
				_step_t[s] = 0.0
				_heads[s] = foot_yaw + turns
				_leaves[s] = _goes[s] * Vector3(1, 0, 1)
		# where it is drawn
		match _mode[s]:
			PLANTED:
				_gap[s].y *= exp(-dt * 20.0)
				ball[s] = Vector3(_at[s].x, _ball_h + _gap[s].y, _at[s].z)
				fix = clampf(wrapf(_at_yaw[s] - foot_yaw, -PI, PI), -PIVOTS, PIVOTS)
				_at_yaw[s] = foot_yaw + fix
			STEPPING:
				_step_t[s] += dt / STEP_SEC
				_heads[s] += wrapf(foot_yaw + turns - _heads[s], -PI, PI) * (1.0 - exp(-dt * 18.0))
				var rest := wrapf(_heads[s] - foot_yaw, -PI, PI)      # the hips are not round yet, the foot is put down where they will be
				var home := _home(clip, rest)
				if _step_t[s] >= 1.0:
					_mode[s] = PLANTED
					_at[s] = home
					_at_yaw[s] = _heads[s]
					_gap[s] = Vector3.ZERO
					ball[s] = Vector3(home.x, _ball_h, home.z)
					fix = rest
				else:
					ball[s] = _stepping(s, home)
					fix = lerpf(wrapf(_at_yaw[s] - foot_yaw, -PI, PI), rest, smoothstep(0.0, 1.0, _step_t[s]))
			_:
				var was := Vector2(_gap[s].x, _gap[s].z)
				if not cuts:
					for i in 3:      # it comes up first, then over; and one with weight is on the ground, whatever two takes make of it
						var to := _ball_h - clip.y if i == 1 and carries and beat < weighs else 0.0
						var left := _fades(Vector2(_gap[s][i] - to, _gap_v[s][i]), _fade * (4.5 if i == 1 else 1.5), dt)
						_gap[s][i] = left.x + to
						_gap_v[s][i] = left.y
				if carries:
					# the ground does not move: what little the blend would have it slide it stays behind, and catches up in the air
					var from := Vector2(under[s].x, under[s].z)
					var held := (from + was - Vector2(v.x, v.z) * dt).limit_length(maxf(under[s].y * 1.1, from.length())) - from      # (it is lifted off by a leg at its full length before it is towed)
					_gap[s] = Vector3(held.x, _gap[s].y, held.y)
					late = -_gap[s].dot(gone * Vector3(1, 0, 1)) / maxf(gone.length(), 0.001)
					_gap_v[s] = Vector3(-v.x, _gap_v[s].y, -v.z)
					_gap_yaw[s] = Vector2(clampf(_gap_yaw[s].x - turned, minf(-0.4, _gap_yaw[s].x), maxf(0.4, _gap_yaw[s].x)), 0.0)
				else:
					_gap_yaw[s] = _fades(_gap_yaw[s], _fade * 1.15, dt)
				ball[s] = clip + _gap[s]
				fix = _gap_yaw[s].x
				if carries and not _down[s]:
					stepped |= 1 << s
					_at[s] = ball[s]
				ball[s].y = maxf(ball[s].y, _ball_h)
		_down[s] = carries and _mode[s] == FREE
		_goes[s] = (ball[s] - _ball_was[s]) / maxf(dt, 0.00001) if not snap else Vector3.ZERO
		_ball_was[s] = ball[s]
		if (cuts or was_free != (_mode[s] == FREE)) and not snap:      # it is let go, or caught in the middle of its swing: from the way it is turned now
			_turns_on(s, Basis(UP, -fix) * _sole[s] * foot[s].inverse())
		if _turn_left[s].x > 0.001:
			_turn_left[s] = _fades(_turn_left[s], _fade * 1.6, dt)
			foot[s] = Basis(Quaternion.IDENTITY.slerp(_gap_turn[s], _turn_left[s].x)) * foot[s]
		foot[s] = Basis(UP, fix) * foot[s]
		var spun := (foot[s] * _sole[s].transposed()).get_rotation_quaternion() if not snap else Quaternion.IDENTITY
		_spin[s] = spun.get_axis() * (spun.get_angle() / maxf(dt, 0.00001)) if spun.get_angle() > 0.001 else Vector3.ZERO
		_sole[s] = foot[s]
		if grounded:      # with its toes up it stands on its heel, not in the floor
			ball[s].y = maxf(ball[s].y, _ball_h + HEEL * (foot[s] * _rest_foot[s].transposed()).z.y)
		# the ground under it; a planted foot already knows
		if not grounded or not near or _lands:
			_floor[s] = o.y
			_normal[s] = _normal[s].lerp(UP, blend).normalized()
		elif not (_mode[s] == PLANTED or _down[s]) or stepped & (1 << s) or snap or landed:
			var hit := _look_down(sk, ball[s])
			_floor[s] = o.y if hit.is_empty() else (hit["position"] as Vector3).y
			var swings: bool = _mode[s] == FREE and not _down[s]
			if swings:
				bare = _floor[s]
			# a swinging one is lifted before it is at the step; one that is put down stands on the higher one, if only by its heel or its toes
			var ahead := (foot[s] * _rest_foot[s].transposed()).z
			for off: Vector3 in [_goes[s] * LAGS] if swings else [ahead * -0.1, ahead * 0.07]:
				var next := _look_down(sk, ball[s] + off)
				if not next.is_empty():
					_floor[s] = maxf(_floor[s], (next["position"] as Vector3).y)
			if not hit.is_empty():
				_normal[s] = _normal[s].lerp(hit["normal"], blend).normalized()
				if s == 0:
					ground_look_l = _look_of(hit)
				else:
					ground_look_r = _look_of(hit)
		_ground[s] = _toward(_ground[s], clampf(_floor[s] - o.y, -0.55, 0.55))
		ball[s].y = lerpf(ball[s].y, _ball_h, clampf(_ground[s].x / 0.4, 0.0, 1.0) * 0.7)      # it is only just lifted over a higher step: the leg has no room for more
		var sunk := bare - o.y + _ball_h - ball[s].y - _ground[s].x
		if sunk > 0.0:      # and does not go through it
			_ground[s].x += minf(sunk, dt * COMES_UP)
	_pelvis = _toward(_pelvis, clampf(minf(_ground[0].x, _ground[1].x), -0.15, 0.0) + _climbs * LAGS)
	move.y += _pelvis.x
	rp[HIPS] = h + move
	gp[HIPS] += (move + Vector3(0, 0, back)) / unit
	var inv := rot.transposed()
	_find_wall(sk, gt)
	for s in 2:
		var k := s * 4
		var p := inv * Vector3(ball[s].x - o.x, ball[s].y + _ground[s].x, ball[s].z - o.z)
		var ground := inv * Basis(Quaternion(UP, _normal[s]))
		var fb := ground * foot[s]
		if _wall_ok:
			# the wall is the ground now: a foot comes down on it, sole to it, and swings clear of it
			var high := maxf(0.0, p.y - _ball_h)
			p += _wall_n * (0.05 + high * 0.8 - _wall_n.dot(p - _wall_p)) * absf(wall)
			var flat := absf(wall) * 0.75 * (1.0 - smoothstep(0.03, 0.25, high))
			fb = Basis(Quaternion.IDENTITY.slerp(Quaternion(UP, _wall_n), flat)) * fb
		var ul := UL_L + s * 3
		rp[ul] = rp[HIPS] + hips_b * _ref[ul]
		var to := p - fb * _leg[k + 3]
		# a leg at its full length lets the heel come up, and rolls over the ball of its foot
		var full := (_leg[k + 1].length() + _leg[k + 2].length()) * ROLLS
		var heel := to - p
		var up := rp[ul] - p
		var tips := 0.0
		if (_down[s] or _mode[s] == PLANTED) and rp[ul].distance_to(to) > full:
			tips = maxf(0.0, heel.angle_to(up) - acos(clampf((up.length_squared() + heel.length_squared() - full * full) / (2.0 * up.length() * heel.length()), -1.0, 1.0)))
		_tips[s] = _toward(_tips[s], tips)
		if absf(_tips[s].x) > 0.002:
			fb = Basis(heel.cross(up).normalized(), _tips[s].x) * fb
			to = p - fb * _leg[k + 3]
		var folds := rp[ul].distance_to(to)
		if folds < FOLDED * 2.0 and not (_down[s] or _mode[s] == PLANTED):
			var out := (to - rp[ul]) * ((FOLDED + folds * folds / (4.0 * FOLDED)) / maxf(folds, 0.001) - 1.0)
			to += out
			p += out
		if cuts or changed:
			_knee_off[s] = Vector2(_knee_was[s] - knee_at[s], 0)
		_knee_off[s] = Vector2.ZERO if snap else _fades(_knee_off[s], _fade * 1.5, dt)
		_knee_was[s] = knee_at[s] + _knee_off[s].x
		var bent := _knee((to - rp[ul]).normalized(), knees, _knee_was[s])
		_reach[s] = (to - rp[ul]).length() / (_ref[ul + 1].length() + _ref[ul + 2].length())
		_ref_limb(ul, to, bent, YIELDS)
		gp[ul] = gp[HIPS] + hips_b * _off[ul]
		# its own knee goes for the reference body's; a straight leg only says which way it would bend
		_limb(2 + s, (p + Vector3(0, _own_ball_h[s] - _ball_h, 0) - fb * _own_ball[s]) / unit, rp[ul + 1] - gp[ul] * unit + bent * 0.1, YIELDS)
		gb[ul + 2] = fb
		_toes[s] = sk.get_bone_pose_rotation(_toe_i[s])
		if (_down[s] or _mode[s] == PLANTED) and not _wall_ok:      # with weight on them they stay flat while the heel is up, whatever take is running
			var lies := ground.transposed() * fb * _rest_foot[s].transposed()
			_toes[s] = _toes[s].slerp((fb.transposed() * ground * Basis(UP, atan2(lies.z.x, lies.z.z)) * _rest_toes[s]).get_rotation_quaternion(), smoothstep(0.0, 0.1, -lies.z.y))
		_drawn[s] = o + rot * p

## A height on its way to another, from the speed it has. One that keeps moving it follows LAGS seconds late.
const LAGS := 2.0 / 32.0
const COMES_UP := 4.0
func _toward(x: Vector2, to: float) -> Vector2:
	return Vector2(to, 0) if snap else _eases(x, to, 32.0, dt)

## The ground there, as high or low as a step may be from the player's own.
func _look_down(sk: Skeleton3D, at: Vector3) -> Dictionary:
	_ray.from = Vector3(at.x, _origin.y + 0.55, at.z)
	_ray.to = _ray.from - Vector3(0, 1.1, 0)
	return sk.get_world_3d().direct_space_state.intersect_ray(_ray)

## Where in the cycle a body that stands sets off along `way` (world), `far` metres a cycle: on the foot that has the weight. With both down it is
## the one that is ahead, the other swings past it; to a side it is the far one, and the near one opens the way.
func first_step(way: Vector3, aside: bool, far: float) -> float:
	var ahead := [(_drawn[0] - _origin).dot(way), (_drawn[1] - _origin).dot(way)]
	var s := 0 if (ahead[0] > ahead[1]) != aside else 1
	if (_mode[0] == PLANTED) != (_mode[1] == PLANTED):
		s = 0 if _mode[0] == PLANTED else 1
	return fposmod(0.5 * s + clampf(-ahead[s] / far, -0.12, 0.15 if _mode[1 - s] == STEPPING else 0.04), 1.0)      # (the other one needs the time for a whole swing, if it is not in one)

## The foot that goes ahead when the body leaves the ground or goes down into a slide: 0 left, 1 right. The one that was in
## its swing, the other one pushed off; with both down, the one that is ahead.
func leads() -> int:
	var apart := _clip_at[0] - _clip_at[1]
	_lead = 0 if (apart.y if absf(apart.y) > 0.05 else apart.dot(get_skeleton().global_basis.z)) >= 0.0 else 1
	return _lead

func lead() -> int:
	return _lead

## Where a hanging leg has the ball of its foot, from the hips, in metres; how far its toes point down goes to _toes_down.
var _toes_down: float = 0.0
func _hang(s: int) -> Vector3:
	var i := 0 if s == _lead else 2
	var run := absf(dash)
	var at := (TOP[0][i] as Vector3).lerp(TOP[1][i], run)
	_toes_down = lerpf(TOP[0][i + 1], TOP[1][i + 1], run)
	for to: Array in [[RISING, rise / 6.5], [FALLING, rise / -7.0], [HOVER, thrust], [CLIMB, mantle]]:
		if to[1] > 0.0:
			var w := smoothstep(0.0, 1.0, to[1])
			at = at.lerp((to[0][0][i] as Vector3).lerp(to[0][1][i], run), w)
			_toes_down = lerpf(_toes_down, lerpf(to[0][0][i + 1], to[0][1][i + 1], run), w)
	at += Vector3(0.0, 0.010, 0.022) * (sin(clock * 7.3 + 2.4 * s) * thrust)      # the wash of the jets swings the feet
	return Vector3(at.x if s == 0 else -at.x, at.y * lerpf(1.0, 0.62, tuck), at.z * (1.0 if dash >= 0.0 else -0.6))

## Where the clip's foot is once the hips have turned by so much.
func _home(clip: Vector3, by: float) -> Vector3:
	var o := Vector3(_origin.x, 0.0, _origin.z)
	return o + (clip - o).rotated(UP, by)

## A foot on its way home, in a low arc: from where it stood, or from the middle of its swing as fast as it went there. It is
## over its place before it is down.
func _stepping(s: int, home: Vector3) -> Vector3:
	var high := _at[s].y - _ball_h
	var u := clampf(_step_t[s] / 0.85 if high > 0.03 else (_step_t[s] - 0.08) / 0.77, 0.0, 1.0)
	var p := _at[s].lerp(home, smoothstep(0.0, 1.0, u)) + _leaves[s] * (STEP_SEC * 0.85 * u * (1.0 - u) * (1.0 - u))
	var far := clampf(Vector2(home.x - _at[s].x, home.z - _at[s].z).length() / 0.25, 0.5, 1.2)
	p.y = lerpf(_at[s].y, _ball_h, smoothstep(0.5, 1.0, _step_t[s])) + sin(PI * clampf(_step_t[s], 0.0, 1.0)) * STEP_HIGH * far * (1.0 - smoothstep(0.03, 0.1, high))
	return p

## It goes on to the clip's from where it is and as fast as it goes (`v`: the clip's own speed there). A foot that has to turn
## right round does it through the front.
func _let_go(s: int, clip: Vector3, v: Vector3, foot_yaw: float) -> void:
	if _mode[s] != FREE:
		var round_ := wrapf(_at_yaw[s] - foot_yaw + warp, -PI, PI) - warp
		_gap_yaw[s] = Vector2(round_ * (1.0 - smoothstep(0.0, 1.0, _step_t[s])) if _mode[s] == STEPPING else round_, 0)
	_gap[s] = _ball_was[s] + _goes[s] * dt - clip
	_gap_v[s] = _goes[s] - v
	_mode[s] = FREE

## From the way a foot is turned, `off` from where it is to get to, it turns on as fast as it did.
func _turns_on(s: int, off: Basis) -> void:
	_gap_turn[s] = off.get_rotation_quaternion()
	var a := _gap_turn[s].get_angle()
	_turn_left[s] = Vector2(1, clampf(_spin[s].dot(_gap_turn[s].get_axis()) / a, -_fade * 1.6, 0.0) if a > 0.01 else 0.0)

## Where a foot is drawn, in the world, on the ground.
func foot_world(s: int) -> Vector3:
	return Vector3(_at[s].x, _floor[s] + 0.02, _at[s].z)

func _find_wall(sk: Skeleton3D, gt: Transform3D) -> void:
	_wall_ok = false
	if absf(wall) < 0.01 or not is_inside_tree():
		return
	var side := gt.basis * Vector3(-signf(wall), 0, 0)
	side = Vector3(side.x, 0, side.z).normalized()
	_ray.from = gt * gp[HIPS]
	_ray.to = _ray.from + side * 1.3
	var hit := sk.get_world_3d().direct_space_state.intersect_ray(_ray)
	if hit.is_empty():
		return
	_wall_ok = true
	var inv := gt.basis.orthonormalized().transposed()
	_wall_p = inv * ((hit["position"] as Vector3) - gt.origin)      # metres, skeleton axes
	_wall_n = (inv * (hit["normal"] as Vector3)).normalized()

static func _look_of(hit: Dictionary) -> String:
	var col: Object = hit.get("collider")
	if col is CollisionObject3D:
		var co := col as CollisionObject3D
		var owner_obj: Object = co.shape_owner_get_owner(co.shape_find_owner(hit.get("shape", 0)))
		if owner_obj != null and owner_obj.has_meta("look"):
			return str(owner_obj.get_meta("look"))
	return "concrete"

## Which way a knee points on a leg along `line`, `round_` radians about it from straight ahead of the pelvis. The angle goes
## with the leg wherever that swings, so a knee never flips from one side to the other.
static func _knee(line: Vector3, ahead: Vector3, round_: float) -> Vector3:
	return Basis(line, round_) * (Quaternion(Vector3.DOWN, line) * Vector3(ahead.x, 0, ahead.z).normalized())

## That angle in a clip which has the knee at `knee` (from the hip). A straight leg has no side of its own to go by.
static func _round_leg(line: Vector3, knee: Vector3, ahead: Vector3) -> float:
	var n := _knee(line, ahead, 0.0)
	var b := knee - line * knee.dot(line)
	return clampf(atan2(line.dot(n.cross(b)), n.dot(b)), -2.0, 2.0) * smoothstep(0.02, 0.09, b.length())

## Which way a limb bends when it reaches along `to`, if it bends toward `pole` when it reaches along `line`: the bend is
## carried round with the limb, so it never flips from one side to the other.
static func _bend(line: Vector3, pole: Vector3, to: Vector3) -> Vector3:
	return Quaternion(line, to.normalized()) * (pole - line * pole.dot(line)).normalized()

## How far a limb of two bones gets when it reaches for `d`: it straightens gently over its last few percent instead of
## snapping to its full length.
static func _stretch(d: float, la: float, lb: float, last := 0.03) -> float:
	var full := la + lb
	var soft := full * last
	if d > full - soft:
		return full - soft * exp((full - soft - d) / soft)
	return maxf(d, absf(la - lb) + full * 0.002)

## The same limb on the reference body: `up` is the bone at its root, the next two its bend and its end.
func _ref_limb(up: int, target: Vector3, pole: Vector3, last := 0.03) -> void:
	var la := _ref[up + 1].length()
	var lb := _ref[up + 2].length()
	var d := target - rp[up]
	var dist := _stretch(d.length(), la, lb, last)
	var dir := d.normalized()
	var along := (la * la - lb * lb + dist * dist) / (2.0 * dist)
	var side := (pole - dir * pole.dot(dir)).normalized()
	rp[up + 1] = rp[up] + dir * along + side * sqrt(maxf(la * la - along * along, 0.0))
	rp[up + 2] = rp[up] + dir * dist

## Bends a limb of this body: its end at `target`, its elbow or knee toward `toward` (skeleton units; a direction from its
## root). The bones are turned like real ones whatever the clip does with them: the limb folds about one hinge.
## Returns the frame of the lower bone. `limb` 0 left arm, 1 right arm, 2 left leg, 3 right leg.
func _limb(limb: int, target: Vector3, toward: Vector3, last := 0.03) -> Basis:
	var a: int = [UA_L, UA_R, UL_L, UL_R][limb]
	var la := _off[a + 1].length()
	var lb := _off[a + 2].length()
	var d := target - gp[a]
	var dist := _stretch(d.length(), la, lb, last)
	var dir := d.normalized()
	var along := (la * la + dist * dist - lb * lb) / (2.0 * dist)
	var out := (toward - dir * toward.dot(dir)).normalized()
	var n := out.cross(dir)
	var upper := dir * along + out * sqrt(maxf(la * la - along * along, 0.0))
	var u := upper / la
	var f := (dir * dist - upper) / lb
	gp[a + 1] = gp[a] + upper
	gp[a + 2] = gp[a] + dir * dist
	var lower := Basis(f, n.cross(f), n)
	gb[a] = Basis(u, n.cross(u), n) * _rest_limb[limb * 3]
	gb[a + 1] = lower * _rest_limb[limb * 3 + 1]
	return lower

# ------------------------------------------------------------------ spine

const WAIST := 1.2                   ## radians the chest may be turned from the hips
const HIPS_TIP := 0.40               ## radians the hips tip over work on the ground,
const STOOP := 0.76                  ## the back bends from there on, and
const DOWN := 0.80                   ## the eyes go down
const CRANE := 0.46                  ## the neck goes ahead and over to the stock behind a sight
const LEVELS := 0.65                 ## how much of a bank the head takes back, and the sight before its eye with it
const ARM_EASY := 0.93               ## of its length an arm reaches before the shoulder comes after it
const SHOULDER_GIVES := 0.06         ## and how far that comes, metres

func _spine() -> void:
	var hold := arms.gun.hold
	var breath := sin(clock * 1.9) * 0.02
	var tip := lerpf(pitch * 0.85 - lean - arms.chest_lean, -STOOP, at_work) + hurt.x + breath
	var over := side_lean - hurt.y
	if wall != 0.0:
		over += 0.26 * signf(wall) * smoothstep(0.0, 1.0, absf(wall))      # on a wall the chest tips back toward it: the inside shoulder drops, the hand reaches the wall
	# the chest turns to the right under a weapon at the shoulder, as far as the waist lets it, and leans toward the target
	if steady > 0.0:
		var was := gb[UPPER].transposed()
		for k in range(SPINE, NECK):
			gb[k] = Basis(gb[k].get_rotation_quaternion().slerp(_rest_spine[k - SPINE], steady))
		was = gb[UPPER] * was
		for k in range(NECK, UL_L):
			gb[k] = was * gb[k]
	var turn := clampf(twist - arms.chest_turn * (1.0 - at_work), -WAIST, WAIST) + hurt.z
	var share := 0.0
	var r := Basis()
	for i in 3:
		# each bone of the spine takes its share of the way from the hips to the aim
		share += SPINE_W[i]
		var yaw := Basis(UP, twist * share)
		r = Basis(yaw * Vector3(0, 0, 1), over * share) * Basis(yaw * Vector3(-1, 0, 0), tip * share - HIPS_TIP * at_work) * Basis(UP, turn * share)
		gb[SPINE + i] = r * gb[SPINE + i]
	chest = r * AvatarArms.HALF_ROUND
	for k in range(NECK, UL_L):
		gb[k] = r * gb[k]
	# the head stays level and on the target however the body moves under it, the cheek on the stock behind a sight, the
	# eyes down on the hands while they work; the neck shares the way
	level = -LEVELS * bank * cos(twist)
	var cheek: float = deg_to_rad(hold["aim"][1]) * ads + level
	var look := (Basis(UP, twist + 0.22 * arms.glance) * Basis(Vector3(-1, 0, 0), lerpf(pitch * 0.92 - 0.5 * arms.glance, -DOWN, at_work)) * Basis(Vector3(0, 0, 1), cheek)).get_rotation_quaternion()
	gb[NECK] = Basis(UP, twist) * Basis(Vector3(1, 0, 0), CRANE * ads) * Basis(Vector3(0, 0, 1), CRANE * ads) * Basis(UP, -twist) * Basis(gb[NECK].get_rotation_quaternion().slerp(look, 0.45))
	gb[HEAD] = Basis(gb[HEAD].get_rotation_quaternion().slerp(look, 0.92))
	if nod != Vector3.ZERO:
		var facing := Basis(UP, twist)
		var by := facing * Basis.from_euler(Vector3(-nod.x, nod.z, -nod.y)) * facing.transposed()
		gb[HEAD] = by * gb[HEAD]
		gb[NECK] = Basis(by.get_rotation_quaternion().slerp(Quaternion.IDENTITY, 0.5)) * gb[NECK]
	# shoulders rounded ahead into the weapon; behind a rifle the right one stays back with its butt
	_fold = 1.0 if snap and hold["kind"] == &"pistol" else move_toward(_fold, 1.0 if hold["kind"] == &"pistol" else 0.35, dt * 4.0)
	if combat > 0.01:
		gb[SH_L] = Basis(UP, -0.32 * combat) * Basis(Vector3(0, 0, 1), 0.07 * combat) * gb[SH_L]
		gb[SH_R] = Basis(UP, 0.30 * combat * _fold) * Basis(Vector3(0, 0, 1), -0.07 * combat) * gb[SH_R]
	for k in range(SPINE, UL_L):
		gp[k] = gp[PARENT[k]] + gb[PARENT[k]] * _off[k]
		rp[k] = rp[PARENT[k]] + gb[PARENT[k]] * _ref[k]

# ------------------------------------------------------------------ hands and arms

## A point moved onto the wall beside the body (a palm's thickness off it), if there is one.
func _on_wall(at: Vector3) -> Vector3:
	if not _wall_ok:
		return at
	return at - _wall_n * (_wall_n.dot(at - _wall_p) - 0.03)

## Hand basis from where the fingers point and where the palm faces.
## At rest the left hand's fingers point +X, the right hand's -X, palms face -Y (see bind: _rest_hand).
func _hand_basis(side: int, fingers: Vector3, palm: Vector3) -> Basis:
	var f0 := Vector3(1, 0, 0) if side == 0 else Vector3(-1, 0, 0)
	var p0 := Vector3(0, -1, 0)
	var f := fingers.normalized()
	var p := (palm - f * palm.dot(f)).normalized()
	return Basis(f, p, f.cross(p)) * Basis(f0, p0, f0.cross(p0)).transposed() * _rest_hand[side]

## An arm is only so long: its shoulder goes after a hand that is far out.
func _shoulder(s: int, wrist: Vector3) -> void:
	var sh := SH_L if s == 0 else SH_R
	var to := wrist - rp[sh + 1]
	var short := to.length() - (_ref[sh + 2].length() + _ref[sh + 3].length()) * ARM_EASY
	if short <= 0.0:
		return
	_shrug(sh, to.normalized() * minf(short, SHOULDER_GIVES))

## A collar bone turns until the shoulder on it has gone `by` (metres), as far as it can without getting longer.
func _shrug(sh: int, by: Vector3) -> void:
	var bone := rp[sh + 1] - rp[sh]
	gb[sh] = Basis(Quaternion(bone.normalized(), (bone + by).normalized())) * gb[sh]
	rp[sh + 1] = rp[sh] + gb[sh] * _ref[sh + 1]
	gp[sh + 1] = gp[sh] + gb[sh] * _off[sh + 1]

## An arm of both bodies, its wrist at `wrist` (metres, on the reference body), the elbow toward `pole`. The forearm takes
## half of the turn of the hand.
func _arm(s: int, wrist: Vector3, pole: Vector3, hand: Basis) -> void:
	var a := UA_L if s == 0 else UA_R
	_ref_limb(a, wrist, pole)
	var lower := _limb(s, (wrist + _own) / unit, rp[a + 1] + _own - gp[a] * unit + pole.normalized() * 0.1)
	var q := (hand * (lower * _rest_limb[s * 3 + 2]).transposed()).get_rotation_quaternion()
	# with straight arms out the palm is all the way down; an arm turns it up from there and hardly further down. Half way round is a long
	# way from either end: up to there a roll goes on from what it was, so a forearm never spins round inside one frame
	var middle := (-PI * 0.5 if s == 0 else PI * 0.5) + _made_roll[s]
	var roll := 2.0 * atan2(Vector3(q.x, q.y, q.z).dot(lower.x), q.w)
	var on := _roll[s] + wrapf(roll - _roll[s], -PI, PI)
	roll = on if not snap and absf(on - middle) < PI * 1.35 else middle + wrapf(roll - middle, -PI, PI)
	_roll[s] = roll
	gb[a + 1] = Basis(lower.x, roll * 0.5) * gb[a + 1]
	gb[a + 2] = hand

## The fingers, set on the skeleton itself (not in the modifier) and only when the grip changes: no clip moves them.
func fingers() -> void:
	var sk := get_skeleton()
	for s in 2:
		if (_curl[s] - _curled[s]).length_squared() < 0.0004:
			continue
		_curled[s] = _curl[s]
		var idx := _finger_idx[s]
		for i in idx.size():
			if idx[i] >= 0:
				var a := (_curl[s].y if i < 3 else _curl[s].x) * (1.1 if i % 3 == 0 else 1.25 if i % 3 == 1 else 0.7)
				_bend_finger(sk, idx[i], a)
		for b in _thumb_idx[s]:
			if b >= 0:
				_bend_finger(sk, b, _curl[s].x * 0.35)

func _bend_finger(sk: Skeleton3D, b: int, a: float) -> void:
	sk.set_bone_pose_rotation(b, sk.get_bone_rest(b).basis.get_rotation_quaternion() * Quaternion(_finger_axis[b], a))
