class_name KnifeMoves
extends RefCounted

# The Karambit's own motion. The knife hangs on the index finger by its ring: wherever that finger is, the knife is, and
# it can turn round the finger. What it does is written in sets/Karambit.gd:
#   FIST, FREE   where the knife hand and the empty one can be. The knife hand is given by where the fist is and which
#                way the blade points; the arm behind it is worked out from the shoulder, and the fist lies straight on
#                the end of it, so the wrist never has to do what a wrist cannot
#   CLIPS        the moves: R, L: [[t, pose, 1], ..]: at t the hand is there, and with a 1 it passes through at speed
#                phi (degrees the knife has turned round the finger: 0 = out below the little finger, 180 = out past the
#                thumb), idx (0 = the index hooked tight, 1 = eased out, the ring ridden out to its joint), open (0 = the
#                fingers closed on the knife, 1 = clear of it), ripple (0..1, the fingers let go and close again one after
#                the other), eye: what the head does (p t r degrees)
#                toss: [from, to, metres]: the knife leaves the finger, that high, and comes down on it
#                hit: when the blade meets what it was swung at; next: from here another move may follow without a cut;
#                stops: a spin caught in the fist; mix: seconds in which what was going on is blended away; do: as in ViewClip
# A new move always starts from the pose on screen, so any move can be cut at any frame.

const SET := preload("res://scripts/weapons/view/sets/Karambit.gd")
const CLIPS := SET.CLIPS
const CHAIN := 1.25                                 # seconds in which the next slash still follows on from the last
const TURNS: Array[String] = ["phi", "idx", "open", "ripple"]
# the right arm, metres in the eye's space (the left is its mirror image)
const SHOULDER := Vector3(0.215, -0.255, 0.075)
const UPPER := 0.29
const FORE := 0.27
const RING_AT := 0.72                               # how far along the index finger's first bone the ring rides
const RING_OUT := 0.90                              # ... and where it rides while the knife turns, clear of the palm
# a loose hook, not a fist: the first bone slopes forward so the fingers show beyond the knuckles
const IDX_HOOK := [48.0, 94.0, 52.0]
const IDX_EASED := [22.0, 20.0, 12.0]                # pointing: the knife turns on it out in front of the curled fingers
# How a spin stays out of the fingers. While the index points, the other three stay curled behind the knife's sweep
# and it can turn freely. To let go, they lift straight (open = 1) and the knife drops away under them (phi rising);
# to catch, they lift while the knife is still round the far side and it comes home from under them (phi falling
# to a whole turn), then the index hooks and they close. Never the other way round: it would pass through them.
# open = 1: thumb back, the other three laid straight
const CLEAR := [-25.0, -10.0, 0.0, 0.0, 0.0, 0.0, 0.0, 4.0, 4.0, 0.0, 5.0, 4.0, 0.0, 6.0, 4.0]
# while the index points and the knife turns: the other three shut tight, behind its sweep
const TUCK := [-25.0, -10.0, 0.0, 0.0, 0.0, 0.0, 88.0, 100.0, 62.0, 90.0, 100.0, 62.0, 92.0, 100.0, 62.0]
const THUMB_REST := [-14.0, 4.0, 22.0]              # laid along the ring, clear of it
# The rest hold (see hold()): both hands low, palms down. The right hand lies loose over the handle with the ring on
# the inner side and the blade out past the little finger, rising, its flat to the eye.
# [forearm x y z, roll, cock, flex], and where the hand is (eye space; the left one's x and forearm mirrored)
const REST_RIGHT := [0.30, -0.45, 0.84, -72.0, -8.0, 20.0]
const REST_LEFT := [0.42, -0.40, 0.81, -84.0, 0.0, 12.0]
const REST_AT := Vector3(0.105, -0.160, -0.430)
const REST_AT_LEFT := Vector3(-0.090, -0.175, -0.440)
const REST_LOOSE := 0.08                             # how far the fingers ease off the handle at rest
const FLIP := Vector3(-1, 1, 1)

var owns_hands := false
var move := ""                                      # the clip playing now ("" = at rest)
var eye := Vector3.ZERO                             # what it does to the head, degrees
var _clip: Dictionary = {}
var _t := 0.0
var _prev := 0.0
var _seen: Dictionary = {}                          # what is on screen: R, L: [place, turn, elbow, (curl)], and the TURNS
var _from: Dictionary = {}                          # what was when the move changed
var _blend := 1.0
var _blend_dur := 0.09
var _busy := 0.0                                    # 0 at rest, 1 while a move runs (eased)
var _hit := false
var _bitten := -1.0                                 # seconds since the blade met something
var _pose := ""                                     # with no move going: rest, run, or the rig's stance
var _slash := 0
var _since := 99.0                                  # seconds since the last slash began
var _inspect := 0
var _life := 0.0
var _hip := Vector3.ZERO
var _wrist := Vector3.ZERO
var _ring := Vector3(0.0, -0.014, 0.063)            # the ring's centre in the knife's own space
var _slack := 0.0                                   # how much wider the ring is than the finger
var _grasp_rev := PackedFloat32Array()
var _grasp_fwd := PackedFloat32Array()
var _tracks: Dictionary = {}                        # move + side -> its keys, worked out

# A right-hand hold from how the arm lies: `forearm` points from the wrist back to the elbow (eye space); roll turns
# the forearm (0 = thumb up, + = palm turning up, - = palm turning down); cock bends the wrist sideways (+ towards the
# thumb, - towards the little finger); flex lifts the back of the hand (+) or bends it towards the palm (-). Degrees.
static func hold(forearm: Vector3, roll: float, cock: float, flex: float) -> Quaternion:
	var y := forearm.normalized()
	var z := (Vector3.DOWN - y * Vector3.DOWN.dot(y)).normalized()
	var b := Basis(y, deg_to_rad(-roll)) * Basis(y.cross(z), y, z)
	b = b * Basis(Vector3.RIGHT, deg_to_rad(cock)) * Basis(Vector3.BACK, deg_to_rad(flex))
	return b.get_rotation_quaternion()

# ---- where the hands are ------------------------------------------------------------------------------------------

# the elbow for a wrist (right side): upper arm and forearm from the shoulder, which comes along when the reach ends
static func elbow(wrist: Vector3, pole: Vector3) -> Vector3:
	var s := SHOULDER
	var d := wrist - s
	var reach := (UPPER + FORE) * 0.97
	if d.length() > reach:
		s += d.normalized() * (d.length() - reach)
		d = wrist - s
	var l := maxf(0.05, d.length())
	var along := (UPPER * UPPER - FORE * FORE + l * l) / (2.0 * l)
	return s + d / l * along + pole.slide(d / l).normalized() * sqrt(maxf(0.0, UPPER * UPPER - along * along))

static func _basis(first: Vector3, second: Vector3) -> Basis:
	var a := first.normalized()
	var b := second.slide(a).normalized()
	return Basis(a, b, a.cross(b))

# the fingers closed on it in the forward grip, for whoever else puts it in a hand
func grasp_fwd(rig: ViewmodelRig) -> PackedFloat32Array:
	_build(rig)
	return _grasp_fwd

# a pose of the knife hand -> [place, turn, elbow] in the eye's space
func _fist(rig: ViewmodelRig, name: String) -> Array:
	_build(rig)
	var arm := rig._right
	if name == "rest":
		var q := hold(Vector3(REST_RIGHT[0], REST_RIGHT[1], REST_RIGHT[2]), REST_RIGHT[3], REST_RIGHT[4], REST_RIGHT[5])
		return [REST_AT, q, REST_AT + q * arm.forearm_point(0.27)]
	var p: Dictionary = SET.FIST[name]
	if p.has("from"):
		var r := _fist(rig, "rest")
		return [r[0] + p["from"], ViewmodelRig._euler(p["turn"]).get_rotation_quaternion() * (r[1] as Quaternion), r[2] + (p["from"] as Vector3) * 0.5]
	var at: Vector3 = p["at"]
	if p.has("f"):
		var q := _basis(-(p["f"] as Vector3), p["b"])                    # hand space: fingers -Y, the back of the hand +X
		q = Basis(q.y, q.x, -q.z)
		return [at, q.get_rotation_quaternion(), elbow(at + q * _wrist, p.get("pole", Vector3(0.6, -0.75, 0.2)))]
	var blade := (p["blade"] as Vector3).normalized()
	var inv := _basis(-knife_in_hand(arm, 0.0, float(p.get("phi", 0.0))).basis.z, Vector3.DOWN).transposed()
	var turn := Basis.IDENTITY
	var e := Vector3.ZERO
	for i in 5:                                             # the wrist is where the fist puts it, the fist lies as the arm does
		e = elbow(at + turn * _wrist, p.get("pole", Vector3(0.6, -0.75, 0.2)))
		turn = Basis(blade, deg_to_rad(float(p.get("twist", 0.0)))) * _basis(blade, at + turn * _wrist - e) * inv
	return [at, turn.get_rotation_quaternion(), e]

# the same for the empty hand: its turn is kept mirrored, as HandRig wants it, its place and elbow are not
func _free(rig: ViewmodelRig, name: String) -> Array:
	var arm := rig._left
	if name == "rest":
		var q := hold(Vector3(REST_LEFT[0], REST_LEFT[1], REST_LEFT[2]), REST_LEFT[3], REST_LEFT[4], REST_LEFT[5])
		return [REST_AT_LEFT, q, (REST_AT_LEFT * FLIP + q * arm.forearm_point(0.27)) * FLIP, HandRig.curl_deg(SET.SLACK)]
	var p: Dictionary = SET.FREE[name]
	if p.has("from"):
		var r := _free(rig, "rest")
		return [r[0] + p["from"], ViewmodelRig._euler((p["turn"] as Vector3) * Vector3(1, -1, -1)).get_rotation_quaternion() * (r[1] as Quaternion), r[2] + (p["from"] as Vector3) * 0.5, HandRig.curl_deg(SET.PALM)]
	var y := -((p["f"] as Vector3) * FLIP).normalized()
	var x := ((p["b"] as Vector3) * FLIP).slide(y).normalized()
	var turn := Basis(x, y, x.cross(y))
	var curl := HandRig.curl_deg(p["curl"])
	var at: Vector3 = p.get("at", Vector3.ZERO)
	if p.has("on"):
		var r := _fist(rig, p["on"][0])
		at = r[0] + (r[1] as Quaternion) * (knife_in_hand(rig._right, 0.0, float(SET.FIST[p["on"][0]].get("phi", 0.0))) * (p["on"][1] as Vector3)) \
			- turn * (arm.finger_points("index", curl[3], curl[4], curl[5])[0][3] as Vector3) * FLIP
	return [at, turn.get_rotation_quaternion(), elbow(at * FLIP + turn * _wrist, p.get("pole", Vector3(0.6, -0.75, 0.2))) * FLIP, curl]

func _keys(rig: ViewmodelRig, name: String, side: String) -> Array:
	var id := name + side
	if not _tracks.has(id):
		var out: Array = []
		for k: Array in CLIPS[name].get(side, [[0.0, "rest"]]):
			var p := _fist(rig, k[1]) if side == "R" else _free(rig, k[1])
			if not out.is_empty() and (out[-1][1][1] as Quaternion).dot(p[1]) < 0.0:
				p[1] = -(p[1] as Quaternion)
			out.append([float(k[0]), p, k.size() > 2])
		_tracks[id] = out
	return _tracks[id]

static func _slope(keys: Array, i: int, part: int) -> Variant:
	var a: Array = keys[maxi(i - 1, 0)]
	var b: Array = keys[mini(i + 1, keys.size() - 1)]
	return (b[1][part] - a[1][part]) * (1.0 / maxf(0.0001, float(b[0]) - float(a[0])))

# a hand on its way through the keys of a move
static func along(keys: Array, t: float) -> Array:
	var n := keys.size()
	if n == 1 or t <= float(keys[0][0]):
		return keys[0][1]
	if t >= float(keys[n - 1][0]):
		return keys[n - 1][1]
	var i := 1
	while float(keys[i][0]) < t:
		i += 1
	var a: Array = keys[i - 1]
	var b: Array = keys[i]
	var h: float = float(b[0]) - float(a[0])
	var u := (t - float(a[0])) / h
	var out: Array = []
	for part in 3:
		var v: Variant = a[1][part] * ((1.0 + 2.0 * u) * (1.0 - u) * (1.0 - u)) + b[1][part] * (u * u * (3.0 - 2.0 * u))
		if a[2]:
			v += _slope(keys, i - 1, part) * (h * u * (1.0 - u) * (1.0 - u))
		if b[2]:
			v += _slope(keys, i, part) * (h * u * u * (u - 1.0))
		out.append(v)
	out[1] = (out[1] as Quaternion).normalized()
	if (a[1] as Array).size() > 3:
		out.append(HandRig.blend_curl(a[1][3], b[1][3], u * u * (3.0 - 2.0 * u)))
	return out

static func _mix(a: Array, b: Array, w: float) -> Array:
	var out: Array = [(a[0] as Vector3).lerp(b[0], w), (a[1] as Quaternion).slerp(b[1], w), (a[2] as Vector3).lerp(b[2], w)]
	if a.size() > 3:
		out.append(HandRig.blend_curl(a[3], b[3], w))
	return out

# a pose that goes round with the stride
static func _swung(p: Array, w: Array, left: bool) -> Array:
	var turn := ViewmodelRig._euler(w[1] if not left else (w[1] as Vector3) * Vector3(1, -1, -1))
	var out := p.duplicate()
	out[0] = (p[0] as Vector3) + (w[0] as Vector3)
	out[1] = turn.get_rotation_quaternion() * (p[1] as Quaternion)
	out[2] = (p[2] as Vector3) + (w[0] as Vector3) * 0.5
	return out

# ---- what the rig calls ------------------------------------------------------------------------------------------

func start(_rig: ViewmodelRig, what: String) -> void:
	var name := what
	match what:
		"light":
			_slash = (_slash + 1) % 3 if _since < CHAIN else 0
			_since = 0.0
			name = ["light_a", "light_b", "light_c"][_slash]
		"inspect":
			if move.begins_with("inspect"):
				return
			_inspect = 1 - _inspect
			name = "inspect_a" if _inspect == 1 else "inspect_b"
		"idle":
			name = ["idle_a", "idle_b"][randi() % 2]
	_begin(name)

func _begin(name: String) -> void:
	move = name
	_clip = CLIPS[name]
	_t = 0.0
	_prev = -0.0001
	_hit = false
	_bitten = -1.0
	_blend_from_here(float(_clip.get("mix", 0.10)))
	if not _from.is_empty():                                  # the knife looks the same every full turn: from the nearest one
		var p0 := ViewClip.ev(_clip["phi"], 0.0) if _clip.has("phi") else 0.0
		_from["phi"] = p0 + wrapf(float(_from["phi"]) - p0, -180.0, 180.0)

func _blend_from_here(seconds: float) -> void:
	_from = _seen
	_blend = 0.0 if seconds > 0.0 and not _seen.is_empty() else 1.0
	_blend_dur = maxf(0.001, seconds)

# The game tells how the swing ended (may come in the same frame as the swing itself)
func result(_rig: ViewmodelRig, hit: bool, heavy: bool, _from_behind: bool) -> void:
	if heavy and move != "heavy":
		_begin("heavy")
	_hit = hit

# a run, a switch or the like breaks off an inspect or a habit: back to the hold, blended like any other change of move
func cut(what: String) -> void:
	if move != "" and move.begins_with(what):
		move = ""
		_pose = "rest"
		_blend_from_here(0.12)
		_from["phi"] = wrapf(float(_from["phi"]), -180.0, 180.0)

func update(rig: ViewmodelRig, delta: float) -> void:
	_build(rig)
	_life += delta
	_since += delta
	var now := {"phi": 0.0, "idx": 0.0, "open": 0.0, "ripple": 0.0, "toss": 0.0}
	if move == "":
		eye = Vector3.ZERO
		var pose := rig._stance if rig._stance != "" else ("run" if rig._running else "rest")
		if pose != _pose:
			_pose = pose
			_blend_from_here(0.20)
		for side: String in ["R", "L"]:
			var book: Dictionary = SET.FIST if side == "R" else SET.FREE
			var name := pose if book.has(pose) else "rest"
			now[side] = _fist(rig, name) if side == "R" else _free(rig, name)
			if name != "rest" and book[name].has("swing"):
				now[side] = _swung(now[side], rig._pumped(book[name]["swing"]), side == "L")
	else:
		_pose = ""
		_prev = _t
		# the blade meets something: it all but stops, then drags through
		if _clip.has("hit") and _hit and _bitten < 0.0 and _t >= float(_clip["hit"]):
			_bitten = 0.0
			rig.melee_bite(_clip["kick"], move == "heavy")
		if _bitten >= 0.0:
			_bitten += delta
		_t += delta * (maxf(0.05, smoothstep(0.02, 0.17 if move == "heavy" else 0.11, _bitten)) if _bitten >= 0.0 else 1.0)
		for s: float in _clip.get("stops", [_clip.get("stop", -1.0)]):
			if _prev < s and _t >= s:
				rig.knife_stop()
		for e: Array in _clip.get("do", []):
			if _prev <= float(e[0]) and _t > float(e[0]):
				rig._do(e)
		for side: String in ["R", "L"]:
			now[side] = along(_keys(rig, move, side), _t)
		for k in TURNS:
			if _clip.has(k):
				now[k] = ViewClip.ev(_clip[k], _t)
		var air: Array = _clip.get("toss", [9.0, 9.0])
		if _t > float(air[0]) and _t < float(air[1]):               # it flies by itself from the hand that throws to the hand that catches
			var u := (_t - float(air[0])) / (float(air[1]) - float(air[0]))
			now["air"] = _mix(along(_keys(rig, move, "R"), air[0]), along(_keys(rig, move, "R"), air[1]), u)
			now["toss"] = 4.0 * float(air[2]) * u * (1.0 - u)
		eye = ViewClip.at(_clip.get("eye", {}), _t)[1]
	_busy = move_toward(_busy, 1.0 if move != "" else 0.0, delta / 0.12)
	if _blend < 1.0:
		_blend = minf(1.0, _blend + delta / _blend_dur)
		var w := _blend * _blend * (3.0 - 2.0 * _blend)
		for side: String in ["R", "L"]:
			now[side] = _mix(_from[side], now[side], w)
		for k in TURNS + ["toss"]:
			now[k] = lerpf(_from[k], now[k], w)
		if _from.has("air"):
			now["air"] = _mix(_from["air"], now.get("air", now["R"]), w)
	_seen = now
	if move != "" and _t >= float(_clip["dur"]):
		move = ""
		_pose = "rest"
		_seen["phi"] = wrapf(float(now["phi"]), -180.0, 180.0)
	_apply(rig, now)

# ---- pose -> hand, fingers and knife -----------------------------------------------------------------------------

func _index(idx: float) -> Array:
	return [deg_to_rad(lerpf(IDX_HOOK[0], IDX_EASED[0], idx)), deg_to_rad(lerpf(IDX_HOOK[1], IDX_EASED[1], idx)), deg_to_rad(lerpf(IDX_HOOK[2], IDX_EASED[2], idx))]

# The knife in hand space: its ring on the index finger's first bone, turned `phi` round that bone
func knife_in_hand(arm: HandRig, idx: float, phi_deg: float) -> Transform3D:
	var a := _index(idx)
	var pts: Array = arm.finger_points("index", a[0], a[1], a[2])[0]
	var p0: Vector3 = pts[0]
	var p1: Vector3 = pts[1]
	var d := (p1 - p0).normalized()
	var e1 := (Vector3.BACK - d * d.z).normalized()
	var e2 := d.cross(e1)
	var phi := deg_to_rad(phi_deg)
	var u := e1 * cos(phi) + e2 * sin(phi)             # from the ring towards the blade
	var basis := Basis(d, (-u).cross(d), -u)
	return Transform3D(basis, p0.lerp(p1, lerpf(RING_AT, RING_OUT, idx)) + u * _slack - basis * _ring)

func _curl(p: Dictionary) -> PackedFloat32Array:
	var idx: float = p["idx"]
	var phi := absf(wrapf(float(p["phi"]), -180.0, 180.0))
	var grasp := HandRig.blend_curl(_grasp_rev, _grasp_fwd, smoothstep(60.0, 120.0, phi))
	var out := HandRig.blend_curl(grasp, HandRig.curl_deg(TUCK), smoothstep(0.0, 1.0, clampf(idx, 0.0, 1.0)))
	var loose := HandRig.blend_curl(out, HandRig.curl_deg(CLEAR), clampf(maxf(p["open"], REST_LOOSE * (1.0 - _busy)), 0.0, 1.0))
	var a := _index(idx)
	for k in 3:
		loose[3 + k] = a[k]
		# the thumb stays laid by the ring, clear of the sweep; it only presses in a little as the index changes its hold
		loose[k] = lerpf(grasp[k], deg_to_rad(CLEAR[k]), -0.5 * idx * (1.0 - idx))
	if float(p["ripple"]) > 0.0:
		for f in range(2, 5):
			var up := sin(PI * clampf((float(p["ripple"]) * 1.7 - (f - 2) * 0.35), 0.0, 1.0))
			for k in 3:
				loose[f * 3 + k] = lerpf(loose[f * 3 + k], deg_to_rad(CLEAR[f * 3 + k]), up * [0.40, 0.55, 0.5][k])
	return loose

func _apply(rig: ViewmodelRig, p: Dictionary) -> void:
	var calm := 0.0 if rig.debug_freeze or GameConfig.reduce_motion else 1.0 - _busy
	var life := Vector3(sin(_life * 0.9) * 1.3, sin(_life * 0.63 + 1.0) * 1.6, sin(_life * 1.21) * 1.8) * calm
	var hand := Transform3D(ViewmodelRig._euler(life) * Basis(p["R"][1] as Quaternion), (p["R"][0] as Vector3) - _hip)
	var held := hand if not p.has("air") else Transform3D(Basis(p["air"][1] as Quaternion), (p["air"][0] as Vector3) - _hip)
	rig._model.transform = Transform3D(Basis.IDENTITY, Vector3(0, p["toss"], 0)) * held * knife_in_hand(rig._right, p["idx"], p["phi"])
	var fingers := _curl(p)
	rig._right.apply(hand, fingers, (p["R"][2] as Vector3) - _hip)
	rig._seen["R"] = [hand, fingers, p["R"][2]]              # (what the rig blends from when it takes the hands over)
	# the empty hand breathes a little out of step with the other
	life = Vector3(sin(_life * 0.8 + 2.0) * 1.5, sin(_life * 0.55) * 1.8, sin(_life * 1.07 + 0.6) * 1.6) * calm
	var curl: PackedFloat32Array = (p["L"][3] as PackedFloat32Array).duplicate()
	for i in range(3, 15):
		curl[i] += deg_to_rad(sin(_life * 0.7 + i * 0.9) * 2.5) * calm
	hand = Transform3D(ViewmodelRig._euler(life) * Basis(p["L"][1] as Quaternion), ((p["L"][0] as Vector3) - _hip) * FLIP)
	rig._left.apply(hand, curl, (p["L"][2] as Vector3) - _hip)
	rig._seen["L"] = [hand, curl, p["L"][2]]

# Once: where its ring is, how wide, and how the fingers close on it in both grips (one shape, whatever the finish)
func _build(rig: ViewmodelRig) -> void:
	if not _grasp_fwd.is_empty():
		return
	_hip = WeaponDB.get_view("knife")["hip"]
	_wrist = rig._right.forearm_point(0.0)
	var model := WeaponView.load_view("knife", WeaponDB.get_model_path("knife", rig.finish), rig._model_cache)
	var mesh := WeaponView.collision_mesh(model)
	var ring := model.find_child("anchor_ring", true, false) as Node3D
	if ring != null:
		_ring = WeaponView.local_xform(model, ring).origin
	model.free()
	# the ring's bore: the nearest metal looking out from its centre, in the blade's plane
	var bore := 0.02
	if mesh != null:
		for i in 24:
			var dir := Vector3(0.0, sin(TAU * i / 24.0), cos(TAU * i / 24.0))
			# (a hair off the middle: the knife is two mirrored halves and a ray down the seam can slip between them)
			var from := _ring + Vector3(0.0017, 0.0, 0.0)
			var hit := WeaponView.seg_hit(mesh, from, from + dir * 0.03)
			if not hit.is_empty():
				bore = minf(bore, from.distance_to(hit["position"]))
	_slack = maxf(0.0, bore - 0.0119)
	# the thumb: as far closed over the fist as it goes without its bones passing through the ring
	var keep := {"index": IDX_HOOK, "thumb": THUMB_REST}
	var inv0 := knife_in_hand(rig._right, 0.0, 0.0).affine_inverse()
	for cand: Array in [[40.0, 44.0, 55.0], [32.0, 36.0, 46.0], [24.0, 28.0, 38.0], [16.0, 20.0, 30.0], [8.0, 12.0, 24.0], [0.0, 6.0, 22.0]]:
		var pts: Array = rig._right.finger_points("thumb", deg_to_rad(cand[0]), deg_to_rad(cand[1]), deg_to_rad(cand[2]))[0]
		var clear := true
		for k in 3:
			if not WeaponView.seg_hit(mesh, inv0 * (pts[k] as Vector3), inv0 * (pts[k + 1] as Vector3)).is_empty():
				clear = false
		if clear:
			keep["thumb"] = cand
			break
	_grasp_rev = rig._right.solve_grasp(mesh, knife_in_hand(rig._right, 0.0, 0.0).affine_inverse(), {"open": keep, "pad": -0.0015})
	_grasp_fwd = rig._right.solve_grasp(mesh, knife_in_hand(rig._right, 0.0, 180.0).affine_inverse(), {"open": keep, "pad": -0.0015})

# ---- the check: no finger through the knife, in any clip, at 144 frames a second -----------------------------------

func self_check(rig: ViewmodelRig, tell: Callable = Callable()) -> int:
	_build(rig)
	var mesh := rig._mesh                                   # (with the knife in the hand)
	var arm := rig._right
	var total := 0
	for name: String in CLIPS:
		var clip: Dictionary = CLIPS[name]
		var bad := 0
		var frames := 0
		var count := {}
		var first := {}
		var t := 0.0
		while t <= float(clip["dur"]):
			var p := {}
			for k in TURNS:
				p[k] = ViewClip.ev(clip[k], t) if clip.has(k) else 0.0
			var inv := knife_in_hand(arm, p["idx"], p["phi"]).affine_inverse()
			var c := _curl(p)
			var hit := ""
			for fi in HandRig.FINGERS.size():
				var f := HandRig.FINGERS[fi]
				var pts: Array = arm.finger_points(f, c[fi * 3], c[fi * 3 + 1], c[fi * 3 + 2])[0]
				for k in 3:
					# the bone's own line: the index is allowed through the ring, which this line does not touch
					if not WeaponView.seg_hit(mesh, inv * (pts[k] as Vector3), inv * (pts[k + 1] as Vector3)).is_empty():
						hit = f
			for q: Dictionary in HandRig.rig()["palm"]:
				var at := HandRig.v3(q["at"])
				if not WeaponView.seg_hit(mesh, inv * (at - HandRig.v3(q["out"]) * 0.005), inv * (at - HandRig.v3(q["out"]) * 0.014)).is_empty():
					hit = "palm"
			frames += 1
			if hit != "" and not (clip.has("toss") and t > float(clip["toss"][0]) and t < float(clip["toss"][1])):
				bad += 1
				count[hit] = int(count.get(hit, 0)) + 1
				if not first.has(hit):
					first[hit] = "%.2f" % t
			t += 1.0 / 144.0
		if tell.is_valid():
			tell.call("%s: %d of %d frames with a bone through the knife %s first at %s" % [name, bad, frames, count, first])
		total += bad
	return total

# how far each written pose bends the wrist, and how much of the blade's flat the eye sees (dev: lab_view --poses)
func poses(rig: ViewmodelRig) -> Array:
	_build(rig)
	var out: Array = []
	for name: String in SET.FIST:
		var p := _fist(rig, name)
		var turn := Basis(p[1] as Quaternion)
		var arm_dir := (((p[2] as Vector3) - (p[0] as Vector3) - turn * _wrist)).normalized()
		var flat := (turn * knife_in_hand(rig._right, 0.0, 0.0).basis.x).normalized()
		out.append("%s: wrist bent %.0f, flat to the eye %.2f, elbow %s" % [name, rad_to_deg(arm_dir.angle_to(turn * rig._right.forearm_point(1.0) - turn * _wrist)), absf(flat.dot((p[0] as Vector3).normalized())), p[2]])
	return out
