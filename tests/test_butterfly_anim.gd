extends "res://tests/kit.gd"
## The balisong in the hand, measured in space: the blade and both handles as their meshes are, against the bone capsules
## of the hand rig, its palm and the sleeve, 120 times a second through every move and through moves broken off.

const STEP := 1.0 / 120.0
const SPEC := preload("res://scripts/weapons/view/sets/Butterfly.gd").SPEC
const CLIPS: Array[String] = ["draw", "inspect_a", "inspect_b", "idle_a", "idle_b", "light_a", "light_b", "light_c", "heavy"]
const LOCKED: Array[String] = ["idle_b", "light_a", "light_b", "light_c"]       # the knife lies in the fist from end to end
const HITS := {"light_a": .105, "light_b": .125, "light_c": .115, "heavy": .355}
const GIVE := 1.5                                   # mm a glove yields: nothing is ever deeper in the hand
const TOUCH := 4.0                                  # mm: nearer than this the hand has it
const AWAY := 30.0                                  # mm: as far as it leaves the hand when it is thrown or handed over ...
const LOOSE := .2                                   # ... and for how long, seconds
# between two frames: the fist, metres and degrees; the knife in the hand, metres and degrees; a handle or the blade round its pin
const MOST := [.06, 18.0, .035, 14.0, 27.0]
const MOST_CUT := [.06, 25.0, .04, 29.0, 56.0]     # (a slash that breaks off a flip has a tenth of a second to get it all home)
const SCREEN := Vector2(16.0 / 9.0, 1.0)

var rig: ViewmodelRig
var moves: ButterflyMoves
var _parts: Array = []                              # [node, its outline seen along the pins, half its thickness, the outline's box]
var _palm: Array = []
var _was: Array = []
var _pace := 0.0                                    # metres a second over the ground: from 6 it is a run

# ---- the measuring ------------------------------------------------------------------------------------------------

func _take() -> void:
	rig = ViewmodelRig.new()
	tree.root.add_child(rig)
	rig.debug_freeze = true
	rig.equip_weapon("butterfly", true)
	moves = rig._knife
	_parts = []
	for id: String in ["handle_safe", "handle_bite", "blade"]:
		var part := rig._model.find_child(id, true, false) as MeshInstance3D
		var flat := PackedVector2Array()
		var half := 0.0
		for v in part.mesh.get_faces():
			flat.append(Vector2(v.y, v.z))
			half = maxf(half, absf(v.x))
		flat = Geometry2D.convex_hull(flat)
		var box := Rect2(flat[0], Vector2.ZERO)
		for p in flat:
			box = box.expand(p)
		_parts.append([part, flat, half, box])
	_palm = []
	for p: Dictionary in HandRig.rig()["palm"]:
		var at := HandRig.v3(p["at"]) - HandRig.v3(p["out"]) * .009
		_palm.append([at, at, .009, "palm"])

func _put_away() -> void:
	rig.free()
	await tree.create_timer(.15).timeout                # (the dummy audio driver lets go of the last sound)

func _run(seconds: float, step: float) -> void:
	for i in ceili(seconds / step):
		_frame(step)

func _frame(step: float) -> void:
	rig.update_viewmodel(step, 0, _pace, true, 0, false, false)

# A hand as capsules [from, to, radius, name] in its own space: the finger bones, the bones of its back, the palm, the sleeve
func _hand(arm: HandRig) -> Array:
	var out: Array = []
	for f in 5:
		var id := HandRig.FINGERS[f]
		var p: Array = arm.finger_points(id, arm.curl[f * 3], arm.curl[f * 3 + 1], arm.curl[f * 3 + 2], arm.curl[HandRig.SWING + f])[0]
		for k in 3:
			out.append([p[k], p[k + 1], arm._joint[id][k]["radius"], "%s %d" % [id, k + 1]])
		if f > 0:
			out.append([Vector3(.016, .038, (p[0] as Vector3).z * .45 + .005), p[0] + Vector3(0, .004, 0), .0135, "back of the hand"])
	out.append_array(_palm)
	var from := Vector3(.0145, .05, .0085)
	for k in 3:
		out.append([from + _sleeve(arm) * (.057 * k), from + _sleeve(arm) * (.057 * (k + 1)), .026 + .003 * k, "sleeve"])
	return out

# which way the sleeve lies from the wrist, as its bone has it (hand space)
func _sleeve(arm: HandRig) -> Vector3:
	var bone: int = arm._bone["forearm"]
	return arm.skeleton.get_bone_global_pose(bone).basis * (arm.skeleton.get_bone_global_rest(bone).basis.inverse() * arm._arm_axis)

# [mm between the knife and a hand (less than nothing: that deep in it), the part, where]
func _gap(arm: HandRig) -> Array:
	var best := [1.0, "", ""]
	var hand := _hand(arm)
	var to_knife := rig._model.transform.affine_inverse() * arm.transform
	for part: Array in _parts:
		var xf := (part[0] as Node3D).transform.affine_inverse() * to_knife
		for c: Array in hand:
			var a: Vector3 = xf * (c[0] as Vector3)
			var b: Vector3 = xf * (c[1] as Vector3)
			var n := maxi(1, ceili(a.distance_to(b) / .003))
			for i in n + 1:
				var d := _to_part(a.lerp(b, float(i) / n), part, best[0] + float(c[2])) - float(c[2])
				if d < best[0]:
					best = [d, (part[0] as Node3D).name, c[3]]
	best[0] *= 1000.0
	return best

# from a point to a part: a flat body, its outline with straight sides. More than `most` is not looked at closely
func _to_part(p: Vector3, part: Array, most: float) -> float:
	var side := absf(p.x) - float(part[2])
	var q := Vector2(p.y, p.z)
	var box: Rect2 = part[3]
	if side > most or not box.grow(maxf(0.0, most)).has_point(q):
		return most + 1.0
	var line: PackedVector2Array = part[1]
	var inside := -1.0
	var near := 1.0
	for i in line.size() - 1:                               # (the hull closes on its first point)
		var along := line[i + 1] - line[i]
		inside = maxf(inside, (q - line[i]).dot(Vector2(along.y, -along.x).normalized()))
		near = minf(near, q.distance_to(Geometry2D.get_closest_point_to_segment(q, line[i], line[i + 1])))
	var flat := near if inside > 0.0 else inside
	return Vector2(flat, side).length() if flat > 0.0 and side > 0.0 else maxf(flat, side)

# how far everything has gone since the frame before, in the order of MOST
func _went() -> Array:
	var hand := rig._right.transform
	var held := hand.affine_inverse() * rig._model.transform
	var now := [hand, held, moves._blade.rotation.x, moves._bite.rotation.x]
	var out := [0.0, 0.0, 0.0, 0.0, 0.0]
	if not _was.is_empty():
		var old: Transform3D = _was[1]
		out = [hand.origin.distance_to(_was[0].origin), _turned(_was[0], hand), (held * ButterflyMoves.SAFE).distance_to(old * ButterflyMoves.SAFE), _turned(old, held),
			rad_to_deg(maxf(absf(angle_difference(_was[2], now[2])), absf(angle_difference(_was[3], now[3]))))]
	_was = now
	return out

static func _turned(a: Transform3D, b: Transform3D) -> float:
	return rad_to_deg(a.basis.get_rotation_quaternion().angle_to(b.basis.get_rotation_quaternion()))

# a point of the rig on the screen: -1..1 from edge to edge
func _on_screen(p: Vector3) -> Vector2:
	var at := rig._pivot.transform * p
	return Vector2(at.x, at.y) / (maxf(.001, -at.z) * tan(deg_to_rad(float(rig._view["fov"]) * .5))) / SCREEN

# the open end of a sleeve is behind the eye, or past the edge by more than the sleeve is wide
func _end_hidden(arm: HandRig) -> bool:
	var end := rig._pivot.transform * (arm.transform * (arm._wrist_at + _sleeve(arm) * float(HandRig.rig()["armLength"])))
	var edge := -end.z * tan(deg_to_rad(float(rig._view["fov"]) * .5))
	return end.z > 0.0 or absf(end.y) - .05 > edge or absf(end.x) - .05 > edge * SCREEN.x

# ---- the tests ----------------------------------------------------------------------------------------------------

func test_every_frame_of_every_move() -> void:
	_take()
	for name: String in CLIPS + ["inspect_a, running", "inspect_b, running"]:
		var clip := name.get_slice(",", 0)
		_pace = 7.0 if name != clip else 0.0
		_run(.4, .05)
		ok(rig._running == (name != clip), name + ": on the run or not")
		moves._begin(clip)
		_was = []
		var stops: Array = moves._clip.get("stops", [moves._clip.get("stop", -1.0)])
		var home := Transform3D.IDENTITY
		var deepest := [0.0, "", ""]
		var widest := 0.0
		var loose := 0.0
		var longest := 0.0
		var pins := 0.0
		var slip := 0.0
		var most := [0.0, 0.0, 0.0, 0.0, 0.0]
		var out_of_view := ""
		var t := 0.0
		var frames := 0
		var after := .2                                      # ... and into what comes after it
		while moves.move == clip or after > 0.0:
			var before := t
			_frame(STEP)
			t += STEP
			after -= STEP if moves.move != clip else 0.0
			frames += 1
			# the pins, and the bite handle on its own side of the blade
			pins = maxf(pins, (moves._blade.transform * (ButterflyMoves.BITE - ButterflyMoves.SAFE)).distance_to(moves._bite.position))
			pins = maxf(pins, maxf(moves._blade.position.distance_to(ButterflyMoves.SAFE), moves._safe.transform.origin.distance_to(ButterflyMoves.SAFE)))
			ok(wrapf(moves._bite.rotation.x - moves._blade.rotation.x, -.02, TAU - .02) < PI + .02, "%s: a handle goes through the blade, %.2f s" % [name, t])
			for s: float in stops:
				if before < s and t >= s:
					ok(absf(wrapf(moves._bite.rotation.x, -PI, PI)) < .02, "%s: the handles have met at the stop, %.2f s" % [name, s])
			# the hands
			ok(float(_gap(rig._left)[0]) > 0.0, "%s: the knife is in the other hand, %.2f s" % [name, t])
			var g := _gap(rig._right)
			if -float(g[0]) > float(deepest[0]):
				deepest = [-float(g[0]), "%s in %s" % [g[1], g[2]], "%.2f s" % t]
			widest = maxf(widest, g[0])
			loose = loose + STEP if float(g[0]) > TOUCH else 0.0
			longest = maxf(longest, loose)
			# the way there
			var went := _went()
			for i in went.size():
				most[i] = maxf(most[i], went[i])
			var held := rig._right.transform.affine_inverse() * rig._model.transform
			if frames == 1:
				home = held
			slip = maxf(slip, maxf(held.origin.distance_to(home.origin) * 1000.0, _turned(home, held)))
			if clip in LOCKED or clip == "heavy":
				ok(moves._blade.rotation.x == 0.0 and moves._bite.rotation.x == 0.0, name + ": nothing swings on an open knife")
			# the screen (the draw comes up from under it)
			if clip != "draw" or t > .13:
				for p: Array in [["fist", rig._right.transform * Vector3(.01, -.03, .01)], ["pins", rig._model.transform * Vector3(0, 0, -.068)]]:
					var at := _on_screen(p[1])
					if absf(at.x) > 1.0 or absf(at.y) > 1.0:
						out_of_view = "%s at %s, %.2f s" % [p[0], at, t]
			for arm: HandRig in [rig._right, rig._left]:
				if not _end_hidden(arm):
					out_of_view = "the end of the %s sleeve shows, %.2f s" % ["left" if arm.mirrored else "right", t]
		ok(float(deepest[0]) <= GIVE, "%s: %.1f mm of the knife in the hand (%s, %s)" % [name, deepest[0], deepest[1], deepest[2]])
		ok(pins < .00001, name + ": the pins hold")
		ok(widest <= AWAY and longest <= LOOSE, "%s: %.0f mm off the hand, out of it for %.2f s" % [name, widest, longest])
		if clip in LOCKED:
			ok(slip < .1, "%s: the knife slips in the fist (%.2f)" % [name, slip])
			ok(widest <= GIVE, "%s: the fist is closed on it (%.1f mm)" % [name, widest])
		for i in most.size():
			ok(most[i] <= MOST[i], "%s: jumps between two frames: %s, at most %s" % [name, str(most), str(MOST)])
		ok(out_of_view == "", "%s: %s" % [name, out_of_view])
		ok(is_zero_approx(moves._blade.rotation.x) and absf(angle_difference(moves._bite.rotation.x, 0.0)) < .0001, name + ": ends open and locked")
		note("%-18s %3d frames, in the hand %.1f mm, off it %.1f mm for %.2f s, fist %.1f m/s, knife %.0f deg/s in the hand, parts %.0f deg/s, pins %.7f m" % [name, frames, deepest[0], widest, longest, most[0] / STEP, most[3] / STEP, most[4] / STEP, pins])
	await _put_away()

# Any move can be broken off at any moment, by a slash, by a stab, or to run. The knife gets home round the fingers
func test_broken_off_anywhere() -> void:
	_take()
	var cuts := 0
	var deepest := [0.0, ""]
	var most := [0.0, 0.0, 0.0, 0.0, 0.0]
	var every := .05 if full else .15
	for clip: String in ["draw", "idle_a", "inspect_a", "inspect_b"]:
		for k in 3:
			var into: String = ["light", "heavy", "rest"][k]
			var at := every * (.4 + .3 * k)                  # (each at moments of its own)
			while at < float(ButterflyMoves.MOVES[clip]["dur"]):
				_run(.4, .05)
				moves._begin(clip)
				_run(at, 1.0 / 60.0)
				_was = []
				_went()
				if into == "rest":
					moves.cut(clip.get_slice("_", 0))
				else:
					moves.start(rig, into)
				for i in 34:
					_frame(STEP)
					var g := _gap(rig._right)
					if -float(g[0]) > float(deepest[0]):
						deepest = [-float(g[0]), "%s at %.2f s into %s: %s in %s" % [clip, at, into, g[1], g[2]]]
					var went := _went()
					for j in went.size():
						most[j] = maxf(most[j], went[j])
				cuts += 1
				at += every
				if into != "rest":                             # the strike is over before the next one is tried
					_run(1.1, .05)
	ok(float(deepest[0]) <= GIVE, "%.1f mm of the knife in the hand: %s" % deepest)
	for i in most.size():
		ok(most[i] <= MOST_CUT[i], "jumps between two frames: %s, at most %s" % [str(most), str(MOST_CUT)])
	note("%d moves broken off: in the hand %.1f mm, most between two frames %s" % [cuts, deepest[0], str(most.map(func(v: float) -> float: return snappedf(v, .001)))])
	await _put_away()

# What the match counts on, and a click for every time the pins meet
func test_times_and_clicks() -> void:
	for clip: String in HITS:
		eq(ButterflyMoves.MOVES[clip]["hit"], HITS[clip], clip + " lands when the match says")
		ok(float(ButterflyMoves.MOVES[clip]["dur"]) <= (1.1 if clip == "heavy" else .55), clip + " is over before the next may follow")
	eq([SPEC["draw_block"], SPEC["cycle_time"], SPEC["heavy"]["land"], SPEC["heavy"]["cycle_time"]], [.25, .55, .355, 1.1], "the weapon's own times")
	for clip in CLIPS:
		var c: Dictionary = ButterflyMoves.MOVES[clip]
		for s: float in c.get("stops", [c["stop"]] if c.has("stop") else []):
			ok(c.get("do", []).any(func(e: Array) -> bool: return e[1] == "snd" and e[2] == "butterfly_flip" and is_equal_approx(e[0], s)), "%s: the stop at %.2f s is heard" % [clip, s])
