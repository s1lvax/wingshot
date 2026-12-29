class_name AvatarRagdoll
extends RefCounted
## A body made of seventeen points held together by fixed lengths (position-based, so it cannot blow up: every step only
## moves points toward where the lengths say they belong). It goes down the way a person in a take did (see follow), less
## and less closely, and then by its own weight. The world stops it with ray casts, and it goes to sleep once it is still.

enum P { PELVIS, HIP_L, HIP_R, CHEST, SH_L, SH_R, NECK, HEAD, ELBOW_L, WRIST_L, ELBOW_R, WRIST_R, KNEE_L, ANKLE_L, KNEE_R, ANKLE_R, WAIST }
const N := 17
const BONES := [&"Hips", &"LeftUpperLeg", &"RightUpperLeg", &"UpperChest", &"LeftUpperArm", &"RightUpperArm", &"Neck",
	&"Head", &"LeftLowerArm", &"LeftHand", &"RightLowerArm", &"RightHand", &"LeftLowerLeg", &"LeftFoot", &"RightLowerLeg", &"RightFoot", &"Chest"]
## The same bones as AvatarPose counts them.
const OF := [AvatarPose.HIPS, AvatarPose.UL_L, AvatarPose.UL_R, AvatarPose.UPPER, AvatarPose.UA_L, AvatarPose.UA_R, AvatarPose.NECK,
	AvatarPose.HEAD, AvatarPose.LA_L, AvatarPose.HA_L, AvatarPose.LA_R, AvatarPose.HA_R, AvatarPose.LL_L, AvatarPose.FT_L, AvatarPose.LL_R, AvatarPose.FT_R, AvatarPose.CHEST]
const HEAD_MID := 0.09             ## the head's point is its middle, this far up from its joint, metres
const RADIUS := [0.12, 0.09, 0.09, 0.14, 0.08, 0.08, 0.07, 0.11, 0.05, 0.05, 0.05, 0.05, 0.065, 0.06, 0.065, 0.06, 0.12]
# two stiff pieces, hips and ribcage, that turn against each other at the waist
const STIFF := [[P.PELVIS, P.HIP_L, P.HIP_R, P.WAIST], [P.WAIST, P.CHEST, P.SH_L, P.SH_R, P.NECK]]
const LINKS := [[P.NECK, P.HEAD], [P.SH_L, P.ELBOW_L], [P.ELBOW_L, P.WRIST_L], [P.SH_R, P.ELBOW_R], [P.ELBOW_R, P.WRIST_R],
	[P.HIP_L, P.KNEE_L], [P.KNEE_L, P.ANKLE_L], [P.HIP_R, P.KNEE_R], [P.KNEE_R, P.ANKLE_R]]
# [a, b, least share of the distance on a body that stands straight, most]: how far a neck and a waist bend and twist
const RANGES := [[P.HEAD, P.SH_L, 0.75, 1.2], [P.HEAD, P.SH_R, 0.75, 1.2], [P.HEAD, P.CHEST, 0.85, 1.05],
	[P.NECK, P.PELVIS, 0.86, 1.0], [P.SH_L, P.HIP_R, 0.84, 1.06], [P.SH_R, P.HIP_L, 0.84, 1.06]]
# [a, b, least distance in metres once all strength is gone]: these keep a body from folding into a ball: ankles stay away
# from the hips and chest, knees from the chest, hands from the shoulders, so it comes to rest stretched out like a person
# lying down. Until then the muscles hold: from what it is at the start the distance goes there over TONE seconds.
const APART := [[P.KNEE_L, P.KNEE_R, 0.16], [P.ANKLE_L, P.ANKLE_R, 0.20], [P.ANKLE_L, P.HIP_L, 0.50], [P.ANKLE_R, P.HIP_R, 0.50],
	[P.WRIST_L, P.SH_L, 0.30], [P.WRIST_R, P.SH_R, 0.30], [P.WRIST_L, P.CHEST, 0.22], [P.WRIST_R, P.CHEST, 0.22],
	[P.ANKLE_L, P.PELVIS, 0.55], [P.ANKLE_R, P.PELVIS, 0.55], [P.HEAD, P.PELVIS, 0.60], [P.KNEE_L, P.CHEST, 0.50], [P.KNEE_R, P.CHEST, 0.50],
	[P.ANKLE_L, P.CHEST, 0.95], [P.ANKLE_R, P.CHEST, 0.95], [P.ANKLE_L, P.HEAD, 1.2], [P.ANKLE_R, P.HEAD, 1.2],
	[P.ELBOW_L, P.ELBOW_R, 0.30], [P.WRIST_L, P.PELVIS, 0.20], [P.WRIST_R, P.PELVIS, 0.20]]
const LIMBS := [[P.SH_L, P.ELBOW_L, P.WRIST_L], [P.SH_R, P.ELBOW_R, P.WRIST_R], [P.HIP_L, P.KNEE_L, P.ANKLE_L], [P.HIP_R, P.KNEE_R, P.ANKLE_R]]
const LIMB_AT := [AvatarPose.UA_L, AvatarPose.UA_R, AvatarPose.UL_L, AvatarPose.UL_R]
# where a shot is felt: how much of its push each point gets (a limb's: the one that was hit)
const FELT := {
	"head": {P.HEAD: 1.0, P.NECK: 0.6, P.CHEST: 0.3, P.SH_L: 0.3, P.SH_R: 0.3},
	"chest": {P.CHEST: 1.0, P.SH_L: 1.0, P.SH_R: 1.0, P.NECK: 1.0, P.HEAD: 0.5, P.WAIST: 0.8, P.PELVIS: 0.45, P.HIP_L: 0.45, P.HIP_R: 0.45, P.ELBOW_L: 0.7, P.ELBOW_R: 0.7, P.WRIST_L: 0.4, P.WRIST_R: 0.4},
	"stomach": {P.WAIST: 1.0, P.PELVIS: 1.0, P.HIP_L: 1.0, P.HIP_R: 1.0, P.CHEST: 0.3, P.HEAD: -0.3, P.KNEE_L: 0.4, P.KNEE_R: 0.4},
	"arm": {P.SH_L: 0.9, P.ELBOW_L: 1.4, P.WRIST_L: 1.2, P.CHEST: 0.5, P.NECK: 0.5, P.HEAD: 0.3},
	"leg": {P.KNEE_L: 1.4, P.ANKLE_L: 1.2, P.HIP_L: 0.5, P.PELVIS: 0.3, P.HEAD: -0.3},
}
const OTHER_SIDE := [P.PELVIS, P.HIP_R, P.HIP_L, P.CHEST, P.SH_R, P.SH_L, P.NECK, P.HEAD, P.ELBOW_R, P.WRIST_R, P.ELBOW_L, P.WRIST_L, P.KNEE_R, P.ANKLE_R, P.KNEE_L, P.ANKLE_L, P.WAIST]

# [point, the joint it hangs from, how it goes along]: from the pose it died in into the take's a body turns about its
# joints; dragged there in straight lines it would pass through itself. The hips (LOW) and the ribcage (TOP) turn as one
# piece each, head and arms POINT, and so do legs in the air; those of a body on its feet reach for the PLACE where they stand
enum { POINT, PLACE, LOW, TOP }
const HANGS := [[P.PELVIS, -1, PLACE], [P.HIP_L, P.PELVIS, LOW], [P.HIP_R, P.PELVIS, LOW], [P.WAIST, P.PELVIS, LOW], [P.CHEST, P.WAIST, TOP],
	[P.SH_L, P.CHEST, TOP], [P.SH_R, P.CHEST, TOP], [P.NECK, P.CHEST, TOP], [P.HEAD, P.NECK, POINT],
	[P.ELBOW_L, P.SH_L, POINT], [P.WRIST_L, P.ELBOW_L, POINT], [P.ELBOW_R, P.SH_R, POINT], [P.WRIST_R, P.ELBOW_R, POINT],
	[P.KNEE_L, P.HIP_L, PLACE], [P.ANKLE_L, P.KNEE_L, PLACE], [P.KNEE_R, P.HIP_R, PLACE], [P.ANKLE_R, P.KNEE_R, PLACE]]

const STEP := 1.0 / 90.0
const GRAVITY := 12.0
const MAX_SPEED := 14.0            ## metres per second, per point: the hard ceiling
const TONE := 0.65
const GRIP := 0.7                  ## of the ground on what lies on it
const ROLL := 12.0                 ## radians a second
const SEEN := 0.04                 ## metres a point may go before it looks for the world around it again
const MEET := 0.3                  ## seconds in which the pose it died in becomes the take's
const FELT_FAR := 0.07            ## metres a push of 1 m/s throws the part it hits, in a take

var active: bool = false
var asleep: bool = false
var age: float = 0.0

var _pos := PackedVector3Array()
var _prev := PackedVector3Array()
var _links: Array[Vector2i] = []
var _len := PackedFloat32Array()
var _reach := PackedFloat32Array()       # the distances of RANGES on a body that stands straight
var _range: Array = []
var _apart := PackedFloat32Array()       # the distances of APART when it was let loose, and when that was (INF: not yet)
var _loose: float = 0.0
var _acc: float = 0.0
var _still: int = 0
var _ray := PhysicsRayQueryParameters3D.new()
var _seen_at := PackedVector3Array()     # where each point last looked for the world, and the plane it found (0: none)
var _plane := PackedVector3Array()
var _plane_at := PackedVector3Array()

# the take it follows
var _take := PackedVector3Array()        # N points for each thirtieth of a second, metres, the body facing +Z
var _fps: float = 30.0
var _base := Vector3.ZERO
var _yaw := Vector2.ZERO                 # at the start, and how much further round by the time it lies
var _drift := Vector3.ZERO
var _planted: bool = true
var _highest: float = INF
var _off := PackedVector3Array()         # how the body stood: against the take's first frame (PLACE), or its way from its joint
var _far := PackedFloat32Array()         # and how far it is from that joint
var _was_low := Quaternion.IDENTITY      # how its hips and its ribcage were turned then against the take's
var _was_top := Quaternion.IDENTITY
var _now := PackedVector3Array()         # the take at this moment, and what it asks for
var _goal := PackedVector3Array()
var _let_go := Vector2.ZERO              # seconds: it begins to leave the take, it has left it
var _push := Vector3.ZERO
var _felt := PackedFloat32Array()

# how the drawn bones lie on the points
var _rel: Array[Basis] = []              # each bone of the trunk against the piece it is on, each of a limb against its hinge
var _rel_top: Array[Basis] = []          # the two of the waist against the ribcage (and _rel against the hips)
var _loll := Basis()                     # the head, once it only hangs from the neck
var _limb_rel: Array[Quaternion] = []
var _limb_slack: Array[Quaternion] = []
var _line := PackedVector3Array()        # of each limb, on the piece it hangs from: its way from root to end, and the side its elbow or knee is on
var _out := PackedVector3Array()
var _posed: float = 0.0                  # age of the body when it was last drawn

## From the pose as it is drawn.
func start(p: AvatarPose, velocity: Vector3) -> void:
	var gt := p.get_skeleton().global_transform
	var v := velocity.limit_length(9.0)
	for a: PackedVector3Array in [_pos, _prev, _seen_at, _plane, _plane_at, _off, _now, _goal]:
		a.resize(N)
	_far.resize(N)
	_felt.resize(N)
	_felt.fill(0.0)
	_plane.fill(Vector3.ZERO)
	_seen_at.fill(Vector3.INF)
	for i in N:
		var k: int = OF[i]
		_pos[i] = gt * (p.gp[k] + (p.gb[k].y * (HEAD_MID / p.unit) if i == P.HEAD else Vector3.ZERO))
		_prev[i] = _pos[i] - v * STEP
	_links.clear()
	_len.clear()
	for piece: Array in STIFF:
		for i in piece.size():
			for j in range(i + 1, piece.size()):
				_link(piece[i], piece[j], p)
	for l: Array in LINKS:
		_link(l[0], l[1], p)
	_reach.resize(RANGES.size())
	for i in RANGES.size():
		_reach[i] = _straight(RANGES[i][0], p).distance_to(_straight(RANGES[i][1], p))
	_ray.collision_mask = 1
	_take = PackedVector3Array()
	_push = Vector3.ZERO
	active = true
	asleep = false
	age = 0.0
	_let_loose()
	_acc = 0.0
	_still = 0
	_remember(p)

## From here on it is a body of its own: what it may bend to counts from the pose it has now, and its strength leaves it
## within TONE seconds.
func _let_loose() -> void:
	_loose = age
	_range.clear()
	for i in RANGES.size():
		var r: Array = RANGES[i]
		var now := _pos[r[0]].distance_to(_pos[r[1]])
		_range.append([r[0], r[1], minf(_reach[i] * r[2], now), maxf(_reach[i] * r[3], now)])
	_apart.resize(APART.size())
	for i in APART.size():
		_apart[i] = _pos[APART[i][0]].distance_to(_pos[APART[i][1]])

## A bone's point on this body when it stands at rest, metres.
static func _straight(i: int, p: AvatarPose) -> Vector3:
	var sk := p.get_skeleton()
	var g := sk.get_bone_global_rest(p._i[OF[i]])
	return (g.origin + (g.basis.y.normalized() * (HEAD_MID / p.unit) if i == P.HEAD else Vector3.ZERO)) * p.unit

func _link(a: int, b: int, p: AvatarPose) -> void:
	_links.append(Vector2i(a, b))
	_len.append(_straight(a, p).distance_to(_straight(b, p)))

## Goes down as in `take` (AvatarAnims.falls), turned to `yaw` in the world and round by `turn` more on the way.
## `let_go`: seconds from which it leaves the take and by which it has. `planted`: its feet stay down for a while. `rises`:
## it is thrown up; else the hips only go down, whatever the take does.
func follow(take: PackedVector3Array, floor_at: Vector3, yaw: float, turn: float, let_go: Vector2, rate: float, drift: Vector3, planted: bool, rises: bool) -> void:
	_take = take
	_fps = 30.0 * rate
	_yaw = Vector2(yaw, turn)
	_let_go = let_go
	_loose = INF
	_drift = drift
	_planted = planted
	_highest = INF if rises else _pos[P.PELVIS].y
	var here := Vector3(_pos[P.PELVIS].x, floor_at.y, _pos[P.PELVIS].z)
	_base = here
	var b := Basis(Vector3.UP, yaw)
	var low := _frame(_pos, P.HIP_L, P.HIP_R, P.PELVIS, P.WAIST)
	var top := _frame(_pos, P.SH_L, P.SH_R, P.CHEST, P.NECK)
	_was_low = ((b * _frame(take, P.HIP_L, P.HIP_R, P.PELVIS, P.WAIST)).transposed() * low).get_rotation_quaternion()
	_was_top = ((b * _frame(take, P.SH_L, P.SH_R, P.CHEST, P.NECK)).transposed() * top).get_rotation_quaternion()
	for h: Array in HANGS:
		var i: int = h[0]
		var way := _pos[i] - _pos[h[1]] if h[1] >= 0 else Vector3.ZERO
		_far[i] = way.length()
		if _way_of(h) == PLACE:
			_off[i] = _pos[i] - _base - b * take[i]
		else:
			_off[i] = (low if _on_hips(h) else top).transposed() * way

func _way_of(h: Array) -> int:
	return POINT if h[2] == PLACE and h[1] >= 0 and not _planted else h[2]

## The hips carry the waist and the legs, the ribcage all the rest.
static func _on_hips(h: Array) -> bool:
	return h[2] == LOW or h[2] == PLACE

## The blow: `push` metres a second. `left`: the limb that was hit is the body's left one.
func hit(zone: String, push: Vector3, left: bool) -> void:
	var felt: Dictionary = FELT.get(zone, FELT["chest"])
	_push = push
	for i: int in felt:
		var at: int = i if left or not (zone == "arm" or zone == "leg") else OTHER_SIDE[i]
		_felt[at] = felt[i]
		_prev[at] -= push * float(felt[i]) * STEP

## Adds velocity (metres per second) to some points.
func kick(points: Array, vel: Vector3) -> void:
	for i: int in points:
		_prev[i] -= vel * STEP

func kick_all(vel: Vector3) -> void:
	for i in N:
		_prev[i] -= vel * STEP

func step(delta: float, space: PhysicsDirectSpaceState3D) -> void:
	if not active or asleep:
		return
	_acc = minf(_acc + delta, STEP * 6.0)
	while _acc >= STEP:
		_acc -= STEP
		age += STEP
		_substep(space)
	if _still > 45 or age > 7.0:
		asleep = true

func _substep(space: PhysicsDirectSpaceState3D) -> void:
	var cap := MAX_SPEED * STEP
	var fall := Vector3(0, -GRAVITY * STEP * STEP, 0)
	for i in N:
		var p := _pos[i]
		_pos[i] = p + ((p - _prev[i]) * 0.996 + fall).limit_length(cap)
		_prev[i] = p
	var held := 0.0
	if not _take.is_empty():
		held = _follow()
	if _loose == INF and age >= _let_go.x:
		_let_loose()
	var gone := smoothstep(0.0, TONE, age - _loose)
	for _it in 6:
		for k in _links.size():
			var l := _links[k]
			var a := _pos[l.x]
			var b := _pos[l.y]
			var ab := b - a
			var dist := ab.length()
			if dist < 1e-5:
				continue
			var corr := ab * (0.5 * (dist - _len[k]) / dist)
			_pos[l.x] = a + corr
			_pos[l.y] = b - corr
		if _loose == INF:
			continue      # (a take knows by itself how a body bends)
		for r: Array in _range:
			_keep(r[0], r[1], r[2], r[3])
		for k in APART.size():
			var r: Array = APART[k]
			var least: float = r[2]
			_keep(r[0], r[1], lerpf(_apart[k] * 0.95, least, gone) if _apart[k] > least else lerpf(_apart[k], least, gone * 0.5 + 0.5 * smoothstep(TONE, TONE * 3.0, age - _loose)), 1e9)
		_bend(P.HIP_L, P.KNEE_L, P.ANKLE_L, 1.0, 0.0)
		_bend(P.HIP_R, P.KNEE_R, P.ANKLE_R, 1.0, 0.0)
		_bend(P.PELVIS, P.WAIST, P.NECK, -1.0, 0.04)
	var most := 0.0
	for i in N:
		most = maxf(most, _meet_world(i, space, held))
	_still = _still + 1 if (most < 0.002 and age > 0.6) else 0

## Toward where the take has it now. Returns how closely, 1..0.
func _follow() -> float:
	var left := 1.0 - smoothstep(_let_go.x, _let_go.y, age)
	if left <= 0.0:
		_take = PackedVector3Array()
		return 0.0
	var held := left * left * left      # a third of the pull is already a loose one
	var at := minf(age * _fps, _take.size() / float(N) - 1.001)
	var k := int(at) * N
	var u := at - int(at)
	var b := Basis(Vector3.UP, _yaw.x + _yaw.y * smoothstep(0.0, 0.6, age))
	var base := _base + _drift * ((1.0 - exp(-3.5 * age)) / 3.5)
	var meet := 1.0 - smoothstep(0.0, MEET, age)
	var jerk := _push * (FELT_FAR * (1.0 - exp(-age / 0.04)) * exp(-age / 0.4))
	for i in N:
		_now[i] = b * _take[k + i].lerp(_take[k + N + i], u)
	# how it stood is carried along with the take and fades: seen from the world, a body that rolls would at some moment be
	# half a turn away from how it stood, and not know which way round
	var low_now := _frame(_now, P.HIP_L, P.HIP_R, P.PELVIS, P.WAIST)
	var top_now := _frame(_now, P.SH_L, P.SH_R, P.CHEST, P.NECK)
	var low := low_now * Basis(Quaternion.IDENTITY.slerp(_was_low, meet))
	var top := top_now * Basis(Quaternion.IDENTITY.slerp(_was_top, meet))
	for h: Array in HANGS:
		var i: int = h[0]
		var on: int = h[1]
		var to := base + _now[i] + _off[i] * meet + jerk * _felt[i]
		var felt := (jerk * (_felt[i] - _felt[on])).limit_length(_far[i] * 0.35) if on >= 0 else Vector3.ZERO      # no further than its joint gives
		match _way_of(h):
			LOW: to = _goal[on] + low * _off[i] + felt
			TOP: to = _goal[on] + top * _off[i] + felt
			POINT:
				var has := (low_now if _on_hips(h) else top_now).transposed() * (_now[i] - _now[on]).normalized()
				to = _goal[on] + (low if _on_hips(h) else top) * _off[i].normalized().slerp(has, 1.0 - meet) * _far[i] + felt
		if on < 0:
			to.y = minf(to.y, _highest)
		_goal[i] = to if on < 0 else _goal[on] + (to - _goal[on]).normalized() * _far[i]
		_pos[i] = _pos[i].lerp(_goal[i], held)
	return held

## Keeps a point out of the ground and the walls. What it found last time holds as long as it is still about there.
## Returns how far the point went in this step.
func _meet_world(i: int, space: PhysicsDirectSpaceState3D, held: float) -> float:
	var from := _prev[i]
	var to := _pos[i]
	var r: float = RADIUS[i]
	if to.distance_squared_to(_seen_at[i]) > SEEN * SEEN:
		_seen_at[i] = to
		_plane[i] = Vector3.ZERO
		var mv := to - from
		var hit := {}
		if mv.length_squared() > 1e-8:
			_ray.from = from
			_ray.to = to + mv.normalized() * (r + SEEN)
			hit = space.intersect_ray(_ray)
		if hit.is_empty():
			_ray.from = to + Vector3(0, r, 0)
			_ray.to = to - Vector3(0, r + SEEN, 0)
			hit = space.intersect_ray(_ray)
		if not hit.is_empty():
			_plane[i] = hit["normal"]
			_plane_at[i] = hit["position"]
	var n := _plane[i]
	if n != Vector3.ZERO:
		var deep := r - (to - _plane_at[i]).dot(n)
		if deep > 0.0:
			var out := to + n * deep
			if n.y < 0.5 and deep > 0.03 and held > 0.0:
				_let_go = Vector2(minf(_let_go.x, age), minf(_let_go.y, age + 0.15))      # a wall is in the way of the take: the rest is the world's
			# along the surface it goes on, less the friction; what went into it is gone
			var slide := out - from
			slide -= n * slide.dot(n)
			var far := slide.length()
			slide *= maxf(0.0, 1.0 - GRIP * deep / far) if far > 1e-6 else 0.0
			_pos[i] = out
			_prev[i] = out - slide
			return far
	return from.distance_to(to)

func _keep(a: int, b: int, least: float, most: float) -> void:
	var ab := _pos[b] - _pos[a]
	var dist := ab.length()
	if dist < 1e-5 or (dist >= least and dist <= most):
		return
	var corr := ab * (0.5 * (dist - clampf(dist, least, most)) / dist)
	_pos[a] += corr
	_pos[b] -= corr

## Knees bend the way the hips face, a back the other way: `mid` is no further than `most` on the wrong side.
## (An elbow may be on any side: a shoulder turns.)
func _bend(root: int, mid: int, tip: int, sign: float, most: float) -> void:
	var fwd := (_pos[P.HIP_L] - _pos[P.HIP_R]).cross(_pos[P.WAIST] - _pos[P.PELVIS])
	if fwd.length_squared() < 1e-8:
		return
	fwd = fwd.normalized() * sign
	var off := (_pos[mid] - (_pos[root] + _pos[tip]) * 0.5).dot(fwd) + most
	if off < 0.0:
		_pos[mid] -= fwd * off * 0.5

func point(i: int) -> Vector3:
	return _pos[i]

func velocity(i: int) -> Vector3:
	return (_pos[i] - _prev[i]) / STEP

# ------------------------------------------------------------------ the bones on the points

static func _frame(at: PackedVector3Array, left: int, right: int, low: int, high: int) -> Basis:
	var x := (at[left] - at[right]).normalized()
	var y := at[high] - at[low]
	y = (y - x * y.dot(x)).normalized()
	return Basis(x, y, x.cross(y))

func _in_skeleton(p: AvatarPose) -> PackedVector3Array:
	var inv := p.get_skeleton().global_transform.affine_inverse()
	var at := PackedVector3Array()
	at.resize(N)
	for i in N:
		at[i] = inv * _pos[i]
	return at

## How every bone lies against the points now, so that it goes on from there.
func _remember(p: AvatarPose) -> void:
	var at := _in_skeleton(p)
	var gb: Array[Basis] = p.gb.duplicate()
	var gp := p.gp.duplicate()
	var low := _frame(at, P.HIP_L, P.HIP_R, P.PELVIS, P.WAIST)
	var top := _frame(at, P.SH_L, P.SH_R, P.CHEST, P.NECK)
	var neck := _neck(top, at)
	_rel.resize(AvatarPose.UL_L)
	_rel_top.resize(2)
	for k in AvatarPose.UL_L:
		_rel[k] = (low if k < AvatarPose.UPPER else (neck if k == AvatarPose.NECK or k == AvatarPose.HEAD else top)).transposed() * gb[k]
	for k in 2:
		_rel_top[k] = top.transposed() * gb[AvatarPose.SPINE + k]
	_posed = 0.0
	_loll = _rel[AvatarPose.NECK] * p.get_skeleton().get_bone_rest(p._i[AvatarPose.HEAD]).basis.orthonormalized()
	_line.resize(4)
	_out.resize(4)
	_limb_rel.resize(12)
	_limb_slack.resize(12)
	for l in 4:
		var a: int = LIMB_AT[l]
		var on := low if l >= 2 else top
		var line := (at[LIMBS[l][2]] - gp[a]).normalized()
		var side := at[LIMBS[l][1]] - gp[a]
		side -= line * side.dot(line)
		if side.length() * p.unit < 0.02:
			side = on.z if l >= 2 else -on.z
			side -= line * side.dot(line)
		_line[l] = on.transposed() * line
		_out[l] = on.transposed() * side.normalized()
		var hinge := _hinge(p, l, at, on)
		for k in 3:
			_limb_rel[l * 3 + k] = (hinge[mini(k, 1)].transposed() * gb[a + k]).get_rotation_quaternion()
			_limb_slack[l * 3 + k] = p._rest_limb[l * 3 + k].get_rotation_quaternion()
		if l >= 2:
			_limb_slack[l * 3 + 2] = Quaternion(Vector3.BACK, 0.6) * _limb_slack[l * 3 + 2]      # the toes hang
		else:
			_limb_slack[l * 3 + 2] = _limb_rel[l * 3 + 2].slerp(_limb_slack[l * 3 + 2], 0.5)
	p.gb = gb
	p.gp = gp

static func _neck(top: Basis, at: PackedVector3Array) -> Basis:
	return Basis(Quaternion(top.y, (at[P.HEAD] - at[P.NECK]).normalized())) * top

## Bends a limb of the drawn body along its points; returns the frames of its two bones. A straight limb goes on with the
## side it was bent to, turning with the piece it hangs from, and no limb rolls about itself faster than ROLL.
func _hinge(p: AvatarPose, l: int, at: PackedVector3Array, on: Basis) -> Array[Basis]:
	var a: int = LIMB_AT[l]
	var tip := at[LIMBS[l][2]]
	var line := (tip - p.gp[a]).normalized()
	var off := at[LIMBS[l][1]] - p.gp[a]
	off -= line * off.dot(line)
	var out := (Quaternion(on * _line[l], line) * (on * _out[l])).normalized()
	var most := ROLL * (age - _posed)
	out = out.rotated(line, clampf(atan2(line.dot(out.cross(off)), out.dot(off)) * smoothstep(0.01, 0.05, off.length() * p.unit), -most, most))
	_line[l] = on.transposed() * line
	_out[l] = on.transposed() * out
	var lower := p._limb(l, tip, out)
	return [p.gb[a] * p._rest_limb[l * 3].transposed(), lower]

## Puts the bones of the drawn body (AvatarPose.gb and gp) where the points are.
func pose(p: AvatarPose) -> void:
	var at := _in_skeleton(p)
	var slack := smoothstep(0.0, 0.6, age)
	var low := _frame(at, P.HIP_L, P.HIP_R, P.PELVIS, P.WAIST)
	var top := _frame(at, P.SH_L, P.SH_R, P.CHEST, P.NECK)
	var neck := _neck(top, at)
	p.gb[AvatarPose.HIPS] = low * _rel[AvatarPose.HIPS]
	for k in 2:
		var b := AvatarPose.SPINE + k
		p.gb[b] = Basis((low * _rel[b]).get_rotation_quaternion().slerp((top * _rel_top[k]).get_rotation_quaternion(), 0.3 + 0.35 * k))
	for b: int in [AvatarPose.UPPER, AvatarPose.SH_L, AvatarPose.SH_R]:
		p.gb[b] = top * _rel[b]
	p.gb[AvatarPose.NECK] = neck * _rel[AvatarPose.NECK]
	p.gb[AvatarPose.HEAD] = neck * Basis(_rel[AvatarPose.HEAD].get_rotation_quaternion().slerp(_loll.get_rotation_quaternion(), slack))
	p.gp[AvatarPose.HIPS] = at[P.PELVIS]
	for b: int in [AvatarPose.SPINE, AvatarPose.CHEST, AvatarPose.UPPER, AvatarPose.NECK, AvatarPose.HEAD, AvatarPose.SH_L, AvatarPose.UA_L, AvatarPose.SH_R, AvatarPose.UA_R, AvatarPose.UL_L, AvatarPose.UL_R]:
		p.gp[b] = p.gp[AvatarPose.PARENT[b]] + p.gb[AvatarPose.PARENT[b]] * p._off[b]
	for l in 4:
		var hinge := _hinge(p, l, at, low if l >= 2 else top)
		for k in 3:
			p.gb[int(LIMB_AT[l]) + k] = hinge[mini(k, 1)] * Basis(_limb_rel[l * 3 + k].slerp(_limb_slack[l * 3 + k], slack))
	_posed = age
