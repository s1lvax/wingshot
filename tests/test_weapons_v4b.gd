extends "res://tests/kit.gd"
## Four weapons built anew: the slug gun, the revolver, the double barrel and the Karambit. The imported scenes themselves,
## against the numbers sights, hands and moves go by; what the guns' moves do with their parts, a 240th of a second at a
## time; and the Karambit in the hand, measured in space 120 times a second: the knife as its mesh is, against the bone
## capsules of the hand rig, its palm and the sleeve, through every move and through moves broken off.

const STEP := 1.0 / 120.0
const GIVE := 1.5                                   # mm a glove yields: nothing is ever deeper in the hand
# between two frames: the fist, metres and degrees; the knife in the hand, metres and degrees
const MOST := [.065, 25.0, .035, 37.0]
const MOST_CUT := [.085, 30.0, .06, 37.0]
const MOST_AWAY := [.12, 45.0, .06, 37.0]           # (whipped away, from wherever it was, in seven hundredths of a second)
const AWAKE: Array[String] = ["draw", "heavy", "inspect_a", "inspect_b", "idle_a"]      # the knife turns in the hand
const KNIFE := {
	"draw": {"dur": .50, "stop": .243}, "away": {"dur": .07},
	"light_a": {"dur": .78, "hit": .105, "next": .36}, "light_b": {"dur": .80, "hit": .125, "next": .38}, "light_c": {"dur": .72, "hit": .115, "next": .36},
	"heavy": {"dur": 1.22, "hit": .355, "next": .95, "stops": [1.04]}, "mantle": {"dur": .50},
	"inspect_a": {"dur": 3.35, "stops": [.62, 2.97]}, "inspect_b": {"dur": 3.20, "stops": [2.40], "toss": [1.42, 1.80, .145]},
	"idle_a": {"dur": 1.15, "stops": [.76]}, "idle_b": {"dur": 2.20},
}
const CELL := .0008                                 # metres: how finely the knife's outline is looked at
const SIDE: Array[float] = [0.0, 1.0, 2.0, 3.0, 4.0, 5.0, 6.0, 7.0, 8.0, 9.0, 10.0, 11.0, 12.0, 14.0, 17.0, 21.0, 26.0, 33.0]      # mm off its middle

var rig: ViewmodelRig
var moves: KnifeMoves
var _lo := Vector2.ZERO                             # the knife from the side: a corner of the table (up, back), its size in cells
var _n := Vector2i.ZERO
var _far: Array[PackedFloat32Array] = []            # for every SIDE: metres to the metal, less than nothing inside it
var _thick := 0.0                                   # half of the most it measures across
var _palm: Array = []
var _was: Array = []
var _pace := 0.0                                    # metres a second over the ground: from 6 it is a run
var _air := false
var _slide := false
var _wall := 0.0

# ---- the measuring ------------------------------------------------------------------------------------------------

func _take() -> void:
	rig = ViewmodelRig.new()
	tree.root.add_child(rig)
	rig.debug_freeze = true
	rig.equip_weapon("knife", true)
	moves = rig._knife
	if _far.is_empty():
		_measure(rig._model)
	_was = []
	_palm = []
	for p: Dictionary in HandRig.rig()["palm"]:
		var at := HandRig.v3(p["at"]) - HandRig.v3(p["out"]) * .009
		_palm.append([at, at, .009, "palm"])

func _put_away() -> void:
	rig.free()
	await tree.create_timer(.15).timeout                # (the dummy audio driver lets go of the last sound)

# How thick the knife is at every point of its outline, and from that how far it is from anywhere (it is alike on both sides)
func _measure(model: Node3D) -> void:
	var body := model.find_child("body", true, false) as MeshInstance3D
	var to := WeaponView.local_xform(model, body)
	var tris := body.mesh.get_faces()
	var hi := Vector2(-9, -9)
	_lo = Vector2(9, 9)
	for i in tris.size():
		tris[i] = to * tris[i]
		_lo = _lo.min(Vector2(tris[i].y, tris[i].z))
		hi = hi.max(Vector2(tris[i].y, tris[i].z))
		_thick = maxf(_thick, absf(tris[i].x))
	_lo -= Vector2.ONE * .036
	_n = Vector2i(((hi + Vector2.ONE * .036 - _lo) / CELL).ceil()) + Vector2i.ONE
	var half := PackedFloat32Array()
	half.resize(_n.x * _n.y)
	for i in range(0, tris.size(), 3):
		var a := (Vector2(tris[i].y, tris[i].z) - _lo) / CELL
		var b := (Vector2(tris[i + 1].y, tris[i + 1].z) - _lo) / CELL
		var c := (Vector2(tris[i + 2].y, tris[i + 2].z) - _lo) / CELL
		var area := (b - a).cross(c - a)
		if absf(area) < .0001:
			continue
		var from := Vector2i(a.min(b).min(c).ceil())
		var upto := Vector2i(a.max(b).max(c).floor())
		for x in range(from.x, upto.x + 1):
			for y in range(from.y, upto.y + 1):
				var q := Vector2(x, y)
				var v := (q - a).cross(c - a) / area
				var w := (b - a).cross(q - a) / area
				if v >= -.001 and w >= -.001 and v + w <= 1.001:
					var k := x * _n.y + y
					half[k] = maxf(half[k], absf(tris[i].x * (1.0 - v - w) + tris[i + 1].x * v + tris[i + 2].x * w))
	_far = []
	for s in SIDE:
		var off := s * .001
		var out := PackedFloat32Array()                      # from outside: over the metal's edge and down to it
		var inn := PackedFloat32Array()                      # from inside: up through its face, or out past its edge
		out.resize(half.size())
		inn.resize(half.size())
		for k in half.size():
			out[k] = pow(maxf(0.0, off - half[k]), 2.0) if half[k] > 0.0 else 1.0
			inn[k] = pow(maxf(0.0, half[k] - off), 2.0)
		out = _spread(out)
		if off < .011:
			inn = _spread(inn)
		var d := PackedFloat32Array()
		d.resize(half.size())
		for k in half.size():
			d[k] = -sqrt(inn[k]) if half[k] > off else sqrt(out[k])
		_far.append(d)

# the least of (value there + the way there, squared), for every cell: along one direction, then along the other
func _spread(f: PackedFloat32Array) -> PackedFloat32Array:
	for axis in 2:
		var n := _n.y if axis == 0 else _n.x
		var rows := _n.x if axis == 0 else _n.y
		var by := 1 if axis == 0 else _n.y
		var out := f.duplicate()
		var at := PackedInt32Array()
		var edge := PackedFloat32Array()
		at.resize(n)
		edge.resize(n + 1)
		for r in rows:
			var base := r * (_n.y if axis == 0 else 1)
			var k := 0
			at[0] = 0
			edge[0] = -1e9
			edge[1] = 1e9
			for q in range(1, n):
				var fq := f[base + q * by] / (CELL * CELL) + q * q
				var s := (fq - (f[base + at[k] * by] / (CELL * CELL) + at[k] * at[k])) / (2.0 * (q - at[k]))
				while s <= edge[k]:
					k -= 1
					s = (fq - (f[base + at[k] * by] / (CELL * CELL) + at[k] * at[k])) / (2.0 * (q - at[k]))
				k += 1
				at[k] = q
				edge[k] = s
				edge[k + 1] = 1e9
			k = 0
			for q in n:
				while edge[k + 1] < q:
					k += 1
				out[base + q * by] = f[base + at[k] * by] + pow((q - at[k]) * CELL, 2.0)
		f = out
	return f

# metres from a point of the knife's space to its metal, less than nothing inside it
func _to_knife(p: Vector3) -> float:
	var at := (Vector2(p.y, p.z) - _lo) / CELL
	var on := at.clamp(Vector2.ZERO, Vector2(_n) - Vector2(1.001, 1.001))
	var off := at.distance_to(on) * CELL
	var x := int(on.x)
	var y := int(on.y)
	var fx := on.x - x
	var fy := on.y - y
	var s := minf(absf(p.x) * 1000.0, SIDE[-1])
	var i := mini(int(s), 12)
	while SIDE[i + 1] < s:
		i += 1
	var out := 0.0
	var k := x * _n.y + y
	var w := (s - SIDE[i]) / (SIDE[i + 1] - SIDE[i])
	for j in 2:
		var t := _far[i + j]
		out += (w if j == 1 else 1.0 - w) * ((t[k] * (1.0 - fy) + t[k + 1] * fy) * (1.0 - fx) + (t[k + _n.y] * (1.0 - fy) + t[k + _n.y + 1] * fy) * fx)
	out = maxf(out, absf(p.x) - _thick)                      # (further aside than the table goes)
	return out if off == 0.0 else Vector2(maxf(out, 0.0), off).length()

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

# [mm between the knife and a hand (less than nothing: that deep in it), where]
func _gap(arm: HandRig) -> Array:
	var best := [1.0, ""]
	var to_knife := rig._model.transform.affine_inverse() * arm.transform
	for c: Array in _hand(arm):
		var a: Vector3 = to_knife * (c[0] as Vector3)
		var b: Vector3 = to_knife * (c[1] as Vector3)
		var long := a.distance_to(b)
		if _to_knife(a.lerp(b, .5)) - long * .5 - float(c[2]) >= float(best[0]):
			continue
		var n := maxi(1, ceili(long / .003))
		for i in n + 1:
			var d := _to_knife(a.lerp(b, float(i) / n)) - float(c[2])
			if d < float(best[0]):
				best = [d, c[3]]
	best[0] = float(best[0]) * 1000.0
	return best

func _frame(step: float) -> void:
	rig.update_viewmodel(step, 0, _pace, not _air, _wall, _slide, false)

func _run(seconds: float, step: float = .05) -> void:
	for i in ceili(seconds / step):
		_frame(step)

# how far everything has gone since the frame before, in the order of MOST
func _went() -> Array:
	var hand := rig._right.transform
	var held := hand.affine_inverse() * rig._model.transform
	var now := [hand, held]
	var out := [0.0, 0.0, 0.0, 0.0]
	if not _was.is_empty():
		out = [hand.origin.distance_to(_was[0].origin), _turned(_was[0], hand), (held * moves._ring).distance_to(_was[1] * moves._ring), _turned(_was[1], held)]
	_was = now
	return out

static func _turned(a: Transform3D, b: Transform3D) -> float:
	return rad_to_deg(a.basis.get_rotation_quaternion().angle_to(b.basis.get_rotation_quaternion()))

# One film of what is on screen, told by the frame: the deepest the knife is in either hand and the most anything moves
class Film:
	var right := [9.0, "", 0.0]                          # mm, where, when, in what
	var left := [9.0, "", 0.0]
	var most := [0.0, 0.0, 0.0, 0.0]
	var when := ["", "", "", ""]
	var frames := 0

func _look(film: Film, t: float, story: String = "") -> void:
	film.frames += 1
	for arm: HandRig in [rig._right, rig._left]:
		var g := _gap(arm)
		var worst: Array = film.left if arm.mirrored else film.right
		if float(g[0]) < float(worst[0]):
			worst.assign([snappedf(g[0], .01), "%s%s" % [g[1], story], snappedf(t, .001)])
	var went := _went()
	for i in went.size():
		if went[i] > film.most[i]:
			film.most[i] = went[i]
			film.when[i] = "%.2f s%s" % [t, story]

# ---- the Karambit --------------------------------------------------------------------------------------------------

func test_the_knife_is_never_in_the_hand() -> void:
	_take()
	_run(.5)
	var at_rest := _gap(rig._right)
	between(at_rest[0], -GIVE, .5, "at rest the glove lies on it (%s)" % at_rest[1])
	for name: String in KnifeMoves.CLIPS.keys() + ["inspect_a, running", "inspect_b, running"]:
		var clip := name.get_slice(",", 0)
		_pace = 7.0 if name != clip else 0.0
		_run(.6)
		moves._begin(clip)
		_was = []
		var film := Film.new()
		var t := 0.0
		var after := .2 if clip != "away" else 0.0           # ... and into what comes after it (after this one: the next weapon)
		var near := 0.0
		while moves.move == clip or after > 0.0:
			_frame(STEP)
			t += STEP
			after -= STEP if moves.move != clip else 0.0
			_look(film, t)
			if clip == "inspect_a" and t > .96 and t < 1.44:
				near = maxf(near, _gap(rig._left)[0])
		ok(film.right[0] >= -GIVE, "%s: %.1f mm of it in the hand (%s, %.2f s)" % [name, -film.right[0], film.right[1], film.right[2]])
		ok(film.left[0] >= -GIVE, "%s: %.1f mm of it in the other hand (%s, %.2f s)" % [name, -film.left[0], film.left[1], film.left[2]])
		if clip == "inspect_a":
			ok(near < 2.5, "%s: a fingertip goes along its back, from the guard to the point (%.1f mm off it)" % [name, near])
		else:
			ok(film.left[0] > 0.0, "%s: the other hand is clear of it (%.1f mm)" % [name, film.left[0]])
		for i in MOST.size():
			ok(film.most[i] <= MOST[i], "%s: jumps between two frames: %s, at most %s" % [name, str(film.most), str(MOST)])
		note("%-18s %3d frames: right hand %.2f mm (%s, %.2f s), left %.1f mm; fist %.1f m/s %.0f deg/s, knife in it %.1f m/s %.0f deg/s" % [name, film.frames,
			film.right[0], film.right[1], film.right[2], film.left[0], film.most[0] / STEP, film.most[1] / STEP, film.most[2] / STEP, film.most[3] / STEP])
	_pace = 0.0
	await _put_away()

func test_nor_on_the_move() -> void:
	_take()
	for how: Array in [["run", 7.0, 0.0, false, false], ["air", 5.0, 0.0, true, false], ["wall on the left", 7.0, -1.0, true, false], ["wall on the right", 7.0, 1.0, true, false],
			["slide", 9.0, 0.0, false, true], ["rest", 0.0, 0.0, false, false]]:
		_pace = how[1]
		_wall = how[2]
		_air = how[3]
		_slide = how[4]
		_was = []
		var film := Film.new()
		for i in 150:
			_frame(STEP)
			_look(film, i * STEP)
		ok(film.right[0] >= -GIVE and film.left[0] > 0.0, "%s: %.1f mm from the hand (%s), %.1f from the other (%s)" % [how[0], film.right[0], film.right[1], film.left[0], film.left[1]])
		note("%-18s right hand %.2f mm, left %.1f mm" % [how[0], film.right[0], film.left[0]])
	_pace = 0.0
	_wall = 0.0
	_air = false
	_slide = false
	await _put_away()

# One slash after another, as soon as the next may follow and later: they run into each other
func test_slash_after_slash() -> void:
	_take()
	for wait: float in [0.0, .08, .2, .4]:
		_run(1.5)
		_was = []
		var film := Film.new()
		var t := 0.0
		for i in 7:
			moves.start(rig, "light" if i != 5 else "heavy")
			var upto := t + float(moves._clip["next"]) + wait
			while t < upto:
				_frame(STEP)
				t += STEP
				_look(film, t, ", " + moves.move)
		ok(film.right[0] >= -GIVE and film.left[0] > 0.0, "%.2f s between them: right hand %s, left %s" % [wait, str(film.right), str(film.left)])
		note("%.2f s between them: right hand %s, left %s" % [wait, str(film.right), str(film.left)])
	await _put_away()

# Any move can be broken off at any moment by any other, or to run, or to put it away: it gets home round the fingers
func test_broken_off_to_strike() -> void:
	await _break_off(["light", "heavy"])

func test_broken_off_to_look_or_run() -> void:
	await _break_off(["inspect", "run"])

func test_broken_off_to_stop_or_switch() -> void:
	await _break_off(["rest", "away"])

func _break_off(intos: Array[String]) -> void:
	_take()
	var cuts := 0
	var film := Film.new()
	for clip: String in KnifeMoves.CLIPS:
		if clip == "away":
			continue
		var every := (.05 if full else .12) * (1.0 if clip in AWAKE else 4.0)      # (in the others it lies in the fist from end to end)
		for k in intos.size():
			var at := every * (.15 + .7 * k / intos.size())     # (each at moments of its own)
			while at < float(KnifeMoves.CLIPS[clip]["dur"]):
				_pace = 0.0
				_run(.5)
				moves._begin(clip)
				_run(at, 1.0 / 60.0)
				_was = []
				_went()
				_break(intos[k])
				for i in 8 if intos[k] == "away" else 46:
					_frame(STEP)
					_look(film, i * STEP, ", %s at %.3f s into %s" % [clip, at, intos[k]])
				if intos[k] in ["rest", "run", "light"]:
					ok(not moves._astray and is_zero_approx(moves._seen["idx"]) and absf(wrapf(moves._seen["phi"], -180.0, 180.0)) < .01, "%s at %.2f s into %s: it is in the fist again" % [clip, at, intos[k]])
				cuts += 1
				at += every
	_judge(film, MOST_CUT if not intos.has("away") else MOST_AWAY)
	note("into %s: %d moves broken off, %d frames" % [" and ".join(intos), cuts, film.frames])
	_pace = 0.0
	await _put_away()

func _judge(film: Film, most: Array) -> void:
	ok(film.right[0] >= -GIVE, "in the hand: %s" % str(film.right))
	ok(film.left[0] >= -GIVE, "in the other hand: %s" % str(film.left))
	for i in most.size():
		ok(film.most[i] <= most[i], "jumps between two frames: %.3f, at most %.3f, at %s" % [film.most[i], most[i], film.when[i]])
	note("right hand %s, left %s, most between two frames %s" % [str(film.right), str(film.left), str(film.most.map(func(v: float) -> float: return snappedf(v, .001)))])

func _break(into: String) -> void:
	match into:
		"light", "heavy", "inspect": moves.start(rig, into)
		"rest": moves.cut(moves.move)
		"away": moves._begin("away")
		"run":
			moves.cut(moves.move)
			_pace = 7.0

# Keys hammered at random, one on top of the other before the last is done with
func test_hammered_at_random() -> void:
	_take()
	_run(.5)
	var rnd := seeded(4)
	var film := Film.new()
	var story: Array[String] = []
	var t := 0.0
	var next := 0.0
	while t < (60.0 if full else 25.0):
		if t >= next:
			var into: String = ["light", "light", "heavy", "inspect", "inspect", "rest", "run", "draw", "idle_a", "idle_b"][int(rnd.call() * 9.999)]
			_pace = 0.0
			if into in ["draw", "idle_a", "idle_b"]:
				moves._begin(into)
			else:
				_break(into)
			if into == "draw":                                   # (another knife comes out)
				_was = []
			story.append("%s %.2f" % [into, t])
			next = t + pow(rnd.call(), 2.0) * .9 + STEP          # (mostly within a tenth of a second)
		_frame(STEP)
		t += STEP
		_look(film, t, " after " + ", ".join(story.slice(-4)))
	_judge(film, MOST_CUT)
	note("%d keys in %.0f s" % [story.size(), t])
	_pace = 0.0
	await _put_away()

# What the match counts on: nothing of it has moved
func test_the_knife_keeps_its_times() -> void:
	for clip: String in KNIFE:
		var c: Dictionary = KnifeMoves.CLIPS[clip]
		var got := {}
		for k: String in ["dur", "hit", "next", "stop", "stops", "toss"]:
			if c.has(k):
				got[k] = c[k]
		eq(got, KNIFE[clip], clip)
	eq(KnifeMoves.CLIPS.keys().size(), KNIFE.size(), "all of them")

# ---- the four models -----------------------------------------------------------------------------------------------

# metres in the weapon's own space (right, up, back): where the models before these had them
const DATUMS := {
	"brecha": {"anchor_grip": [0, -.033, 0], "anchor_trigger": [0, .00868, -.06202], "anchor_support": [0, .03018, -.41451], "anchor_muzzle": [0, .07872, -.69958],
		"anchor_eject": [.02234, .07872, -.1749], "anchor_eye": [0, .11724, .06241], "anchor_mag": [0, .02478, -.16642], "part_trigger": [0, .02324, -.05933],
		"part_bolt": [0, .07872, -.17567], "part_shell_port": [0, .02941, -.12482], "part_safety": [.02157, .04636, -.21188], "part_pump": [0, .04019, -.41528]},
	"shrike": {"anchor_grip": [0, -.03325, .00087], "anchor_trigger": [0, -.0105, -.07191], "anchor_support": [0, -.03605, -.02643], "anchor_muzzle": [0, .03238, -.2653],
		"anchor_eject": [.0217, .03325, -.04295], "anchor_eye": [0, .07175, .20814], "anchor_mag": [0, .02625, -.07163], "part_hammer": [0, .03206, -.01383],
		"part_crane": [-.0105, -.00175, -.10203], "part_cylinder": [0, .02625, -.07163], "part_rounds": [0, .02625, -.07163], "part_trigger": [0, .00315, -.06038],
		"part_latch": [-.01715, .0259, -.02713]},
	"estalo": {"anchor_grip": [0, -.033, 0], "anchor_trigger": [0, -.00851, -.05683], "anchor_support": [0, -.06547, .01002], "anchor_muzzle": [0, .04369, -.19932],
		"anchor_eject": [0, .04369, -.06563], "anchor_eye": [0, .07305, .16374], "anchor_mag": [0, .04369, -.07047], "part_barrel": [0, .00845, -.11607],
		"part_ejector": [0, .04334, -.06702], "part_shells": [0, .04369, -.06598], "part_latch": [0, .043, -.03834], "part_hammer_l": [-.017, .033, -.034],
		"part_hammer_r": [.017, .033, -.034], "part_trigger": [0, .00362, -.05458]},
	"karambit": {"anchor_grip": [0, 0, 0], "anchor_ring": [0, -.014, .063], "anchor_tip": [0, -.077, -.136]},
}
const HANGS := {"part_cylinder": "part_crane", "part_rounds": "part_cylinder", "part_ejector": "part_barrel", "part_shells": "part_barrel"}
const FINISHES: Array[String] = ["carbon", "gilt", "ember"]
const TIERS := {"": [45000, 105000, 2048], "_lod": [12000, 15000, 1024], "_far": [1200, 1750, 256]}      # triangles, and how wide its maps are

func test_the_models_keep_their_datums_budgets_and_maps() -> void:
	for id: String in DATUMS:
		for tier: String in TIERS:
			var first: Array = []                                # the carbon one's surfaces: the others are the same metal, painted
			for finish: String in FINISHES:
				var path := "res://assets/models/weapons/%s_%s%s.glb" % [id, finish, tier]
				var scene := (load(path) as PackedScene).instantiate() as Node3D
				for key: String in DATUMS[id]:
					var node := scene.find_child(key, true, false) as Node3D
					if not ok(node != null, path + " has " + key):
						continue
					var at := WeaponView.local_xform(scene, node)
					var want := HandRig.v3(DATUMS[id][key])
					ok(at.origin.distance_to(want) < .00001 and at.basis.is_equal_approx(Basis.IDENTITY), "%s: %s is at %s, wanted %s" % [path, key, at, want])
					ok(key.begins_with("anchor_") or node is MeshInstance3D and (node as MeshInstance3D).mesh.get_surface_count() > 0, "%s: %s has a shape" % [path, key])
					if HANGS.has(key):
						eq(node.get_parent().name, StringName(HANGS[key]), path + ": what carries " + key)
				var tris := 0
				var now: Array = []
				for mi: MeshInstance3D in scene.find_children("*", "MeshInstance3D", true, false):
					for i in mi.mesh.get_surface_count():
						var arrays := mi.mesh.surface_get_arrays(i)
						now.append([mi.name, arrays[Mesh.ARRAY_VERTEX], arrays[Mesh.ARRAY_INDEX]])
						tris += (arrays[Mesh.ARRAY_INDEX] as PackedInt32Array).size() / 3
						_check_paint(mi.get_active_material(i) as BaseMaterial3D, TIERS[tier][2], "%s, %s" % [path, mi.name])
						if finish == "carbon":
							eq(_inverted(arrays), 0, "%s, %s: triangles inside out" % [path, mi.name])
				between(tris, TIERS[tier][0], TIERS[tier][1], path + ": triangles")
				if finish == "carbon":
					first = now
					note("%s%s: %d triangles" % [id, tier, tris])
				else:
					ok(now == first, path + ": the shape of the carbon one")
				scene.free()

func _check_paint(m: BaseMaterial3D, wide: int, what: String) -> void:
	if not ok(m != null and m.albedo_texture != null and m.normal_texture != null and m.roughness_texture != null and m.emission_texture != null, what + ": all four maps"):
		return
	ok(m.normal_enabled and m.ao_enabled and m.emission_enabled and m.ao_texture != null and m.metallic_texture != null, what + ": all of them in use")
	for t: Texture2D in [m.albedo_texture, m.normal_texture, m.roughness_texture, m.emission_texture]:
		eq(t.get_size(), Vector2(wide, wide), what + ": map size")

# triangles whose face looks the other way than their corners' normals say (but for slivers of less than .02 square
# millimetres, a hundredth of one wide: the importer rounds their corners, and that alone turns them)
static func _inverted(arrays: Array) -> int:
	var v: PackedVector3Array = arrays[Mesh.ARRAY_VERTEX]
	var n: PackedVector3Array = arrays[Mesh.ARRAY_NORMAL]
	var ix: PackedInt32Array = arrays[Mesh.ARRAY_INDEX]
	var out := 0
	for i in range(0, ix.size(), 3):
		var a := ix[i]
		var b := ix[i + 1]
		var c := ix[i + 2]
		var face := (v[c] - v[a]).cross(v[b] - v[a])
		if face.dot(n[a] + n[b] + n[c]) < 0.0 and face.length_squared() > 1.6e-15:
			out += 1
	return out

func test_pack_skins_keep_the_lights() -> void:
	for id: String in ["brecha", "shrike", "estalo", "knife"]:
		var scene := (load(WeaponDB.get_model_path(id, "carbon")) as PackedScene).instantiate() as Node3D
		var body := scene.find_child("body", true, false) as MeshInstance3D
		var source := body.get_active_material(0) as BaseMaterial3D
		for skin: String in SkinCatalog.SKINS:
			if SkinCatalog.is_pack_skin(skin):
				SkinCatalog.apply_skin(scene, skin)
				var paint := body.get_active_material(0) as ShaderMaterial
				if ok(paint != null, "%s painted in %s" % [id, skin]):
					eq(paint.get_shader_parameter("glow_map"), source.emission_texture, "%s in %s keeps its own lights" % [id, skin])
		SkinCatalog.apply_skin(scene, "carbon")
		eq(body.get_active_material(0), source, id + " returns to the carbon finish")
		scene.free()

# ---- the guns' parts at work ---------------------------------------------------------------------------------------

const FINE := 1.0 / 240.0
# seconds as written, and the moments others keep step with: the match's, so they are where they were
const TIMES := {
	"brecha": {"shot": [.73, {"pump_back": .345, "case": .335, "pump_home": .515}], "shot_dry": [.73, {"pump_back": .345, "case": .335}],
		"reload_port": [.45, {"round_in": .285, "pump_home": .425}], "reload_start": [.45, {"hand_off": .05}], "reload_shell": [.46, {"round_in": .24}],
		"reload_shell_dry": [.46, {"round_in": .29}], "reload_end": [.35, {"hand_back": .24}], "reload_end_dry": [.35, {}], "draw": [.52, {"pump_home": .355}],
		"away": [.10, {}], "inspect": [3.40, {}], "idle_a": [1.3, {}], "idle_b": [2.0, {}]},
	"shrike": {"shot": [.80, {"cock_from": .31, "cocked": .405}], "shot_quick": [.80, {"cock_from": .285, "cocked": .335}], "shot_dry": [.80, {}],
		"reload_dry": [2.4, {"open": .25, "brass": .55, "loader_in": 1.215, "shut": 1.50}], "reload": [2.4, {"open": .34, "brass": .57, "loader_in": 1.14, "shut": 1.89}],
		"draw": [.55, {"hand_back": .50}], "away": [.07, {}], "inspect": [3.36, {}], "idle_a": [1.5, {}], "idle_b": [1.35, {}]},
	"estalo": {"shot": [.27, {}], "shot_dry": [.27, {}], "reload": [1.55, {"open": .275, "shells_out": .32, "shells_in": .955, "shut": 1.17}],
		"reload_dry": [1.55, {"open": .275, "shells_out": .32, "shells_in": .955, "shut": 1.17}], "draw": [.22, {"hand_back": .20}], "away": [.07, {}],
		"inspect": [3.0, {}], "idle_a": [1.3, {}], "idle_b": [1.5, {}]},
}

func test_the_guns_keep_their_times() -> void:
	for id: String in TIMES:
		var clips: Dictionary = ViewClip.tune(id)["CLIPS"]
		eq(clips.keys().size(), TIMES[id].size(), id + ": as many moves")
		for clip: String in TIMES[id]:
			eq([clips[clip]["dur"], clips[clip].get("beats", {})], TIMES[id][clip], "%s %s" % [id, clip])

func _hold(id: String, rounds: int = 5) -> void:
	rig = ViewmodelRig.new()
	tree.root.add_child(rig)
	rig.debug_freeze = true
	rig.debug_rounds = rounds
	rig.equip_weapon(id, true)
	_film([], .5)

# How far a part is from its place: "pump.z" metres back, "hammer.p" degrees up, "crane.r" degrees over to the left
func _off(look: String) -> float:
	var p := look.get_slice(".", 0)
	var by: Transform3D = (rig._rest[p] as Transform3D).affine_inverse() * (rig._parts[p] as Node3D).transform
	match look.get_slice(".", 1):
		"z": return by.origin.z
		"p": return rad_to_deg(by.basis.get_euler().x)
	return rad_to_deg(by.basis.get_euler().z)

# Plays on for so long: for every step the time, and what each of `looks` says then
func _film(looks: Array, seconds: float) -> Array:
	var out := []
	for i in roundi(seconds / FINE):
		rig.update_viewmodel(FINE, 0.0, 0.0, true, 0.0, false, false)
		out.append([(i + 1) * FINE] + looks.map(_off))
	return out

static func _then(film: Array, t: float) -> Array:
	return film[clampi(roundi(t / FINE) - 1, 0, film.size() - 1)]

static func _all(film: Array, i: int) -> Array:
	return film.map(func(f: Array) -> float: return f[i])

func test_every_part_a_move_works_is_there_and_goes_home() -> void:
	for id: String in TIMES:
		_hold(id)
		var clips: Dictionary = ViewClip.tune(id)["CLIPS"]
		for clip: String in clips:
			var c: Dictionary = clips[clip]
			for p: String in c.get("parts", {}).keys() + c.get("stay", {}).keys():
				ok(rig._parts.has(p), "%s %s: works %s" % [id, clip, p])
			if clip == "away" or c.has("hold"):                  # (gone for the next weapon, or the match goes on from there)
				continue
			rig._stop_action()
			rig._stay = {}
			_film([], .3)
			rig._start_action(clip, c["dur"])
			_film([], float(c["dur"]) + .2)
			for p: String in rig._parts:
				if rig._props.has(p):
					continue
				var by: Array = ViewClip.at(c.get("stay", {}).get(p, {}), 0.0)
				var want: Transform3D = (rig._rest[p] as Transform3D) * Transform3D(ViewmodelRig._euler(by[1]), by[0])
				var is_at := (rig._parts[p] as Node3D).transform
				if p == "cylinder":                                 # (six chambers, all alike)
					want = want * Transform3D(Basis(Vector3.BACK, deg_to_rad(roundf(_off("cylinder.r") / 60.0) * 60.0)), Vector3.ZERO)
				ok(is_at.origin.distance_to(want.origin) < .0002 and _turned(is_at, want) < .3, "%s %s leaves %s %.1f mm, %.1f degrees out of its place" % [id, clip, p, is_at.origin.distance_to(want.origin) * 1000.0, _turned(is_at, want)])
		await _put_away()

func test_the_pump_works_breech_lock_and_lifter() -> void:
	for rounds: int in [5, 0]:
		_hold("brecha")
		rig.debug_rounds = rounds
		var beats := ViewClip.beats("brecha", "shot", rounds == 0)
		rig.trigger_shot()
		var film := _film(["pump.z", "bolt.z", "safety.z", "shell_port.p"], beats["end"] + .1)
		var what := "shot" if rounds > 0 else "last shot"
		between(_all(film, 1).max(), .0795, .0803, what + ": the pump goes to its stop")
		between(_all(film, 2).max(), .0855, .0863, what + ": the breech with it")
		ok(_all(film, 1).min() > -.0002 and _all(film, 2).min() > -.0002, what + ": neither past its place")
		ok(_then(film, beats["pump_back"])[1] > .078, what + ": back when the match says so (%.4f m)" % _then(film, beats["pump_back"])[1])
		var up := 0.0
		for i in film.size():
			var f: Array = film[i]
			ok(absf(f[2] - f[1]) < .0125, "%s: pump and breech are one piece of work (%.1f mm apart at %.3f s)" % [what, (f[2] - f[1]) * 1000.0, f[0]])
			ok(f[2] < .0005 or f[3] > .0095, "%s: the breech moves only unlocked (%.3f s)" % [what, f[0]])
			ok(f[4] < 6.0 or rounds > 0 and f[1] < .0795 and f[1] <= film[i - 1][1], "%s: the lifter comes up with the pump on its way home, not otherwise (%.3f s)" % [what, f[0]])
			up = maxf(up, f[4])
		if rounds > 0:
			ok(_then(film, beats["pump_home"])[1] < .001, what + ": home when the match says so (%.4f m)" % _then(film, beats["pump_home"])[1])
			ok(up > 20.0, what + ": the next slug is lifted (%.0f degrees)" % up)
			ok(film[-1].slice(1).all(func(v: float) -> bool: return absf(v) < .0002), what + ": all of it home")
		else:
			between(film[-1][1], .0798, .0802, what + ": it stays back")
			between(film[-1][3], .0118, .0122, what + ": and unlocked")
			# the one over the top: shut on it, and the lifter goes with that too
			var port := ViewClip.beats("brecha", "reload", true)
			rig.reload_stage("port", ViewClip.seconds("brecha", "reload_port"))
			film = _film(["pump.z", "bolt.z", "safety.z", "shell_port.p"], ViewClip.seconds("brecha", "reload_port") + .1)
			ok(film[-1].slice(1).all(func(v: float) -> bool: return absf(v) < .0002), "loaded over the top: shut (%s)" % str(film[-1]))
			ok(_all(film, 4).max() > 20.0, "and lifted")
		await _put_away()

func test_a_slug_goes_past_the_lifter() -> void:
	_hold("brecha", 3)
	for stage: String in ["reload_start", "reload_shell", "reload_shell", "reload_end"]:
		rig.reload_stage(stage.trim_prefix("reload_"), ViewClip.seconds("brecha", stage))
		var film := _film(["shell_port.p", "pump.z"], ViewClip.seconds("brecha", stage))
		if stage == "reload_shell":
			var beats: Dictionary = TIMES["brecha"]["reload_shell"][1]
			var at := float(beats["round_in"]) * ViewClip.seconds("brecha", stage) / .46
			ok(_then(film, at)[1] > 21.0, "it is up when the slug goes in (%.1f)" % _then(film, at)[1])
			ok(_all(film, 1).min() < -1.0, "and claps down after the thumb")
		ok(absf(film[-1][1]) < .5 and _all(film, 2).max() < .0001, stage + ": down again, the pump at rest")
	await _put_away()

func test_the_hammer_turns_the_drum() -> void:
	for how: String in ["shot", "shot_quick", "shot_dry"]:
		_hold("shrike")
		rig.debug_rounds = 0 if how == "shot_dry" else 5
		if how == "shot_quick":                                # (one straight after another, from the hip)
			rig.trigger_shot()
			_film([], ViewClip.seconds("shrike", "shot") + .02)
		rig.trigger_shot()
		eq(rig._clip, ViewClip.of("shrike", how), how + " is the move played")
		var end := ViewClip.seconds("shrike", "shot")
		var film := _film(["hammer.p", "cylinder.r", "crane.r"], end + .1)
		ok(_then(film, .05)[1] < -38.0, "%s: it has fallen (%.1f degrees)" % [how, _then(film, .05)[1]])
		ok(_all(film, 3).max() < .01, how + ": the drum stays in the frame")
		if how == "shot_dry":
			ok(film[-1][1] < -38.9 and _all(film, 1).slice(24).max() < -33.0, "the last: it stays down")
		else:
			var cocked := float(TIMES["shrike"][how][1]["cocked"]) * end / .80
			ok(_then(film, cocked)[1] > 0.0, "%s: drawn when the match says so (%.1f degrees)" % [how, _then(film, cocked)[1]])
			ok(absf(film[-1][1]) < .01 and absf(film[-1][2]) < .01, how + ": drawn, and the next chamber locked behind the barrel")
			for i in range(12, film.size()):
				ok(absf(film[i][2] - film[i - 1][2]) < .01 or film[i][1] > -38.0, "%s: the drum turns with the hammer, not by itself (%.3f s)" % [how, film[i][0]])
		await _put_away()

func test_the_drum_swings_out() -> void:
	for how: String in ["reload", "reload_dry", "inspect"]:
		_hold("shrike", 0 if how == "reload_dry" else 3)
		if how == "reload_dry":
			rig._stay = ViewClip.of("shrike", "shot", true)["stay"]
			_film([], .3)
		if how == "inspect":
			rig.trigger_inspect()
		else:
			rig.trigger_reload(ViewClip.seconds("shrike", "reload"))
		eq(rig._clip, ViewClip.of("shrike", how), how + " is the move played")
		var looks := ["crane.r", "hammer.p", "cylinder.r"]
		var brass: float = TIMES["shrike"][how][1].get("brass", 1.0)
		var film := _film(looks, brass + .02)
		eq(rig._fx._brass.size(), {"reload_dry": 6, "reload": 3, "inspect": 0}[how], how + ": empties")
		for f: Array in _film(looks, float(TIMES["shrike"][how][0]) - brass + .1):
			film.append([float(film[-1][0]) + FINE] + f.slice(1))
		between(_all(film, 1).max(), 99.0, 109.0, how + ": all the way out")
		var ran := 0.0
		for i in range(1, film.size()):
			var f: Array = film[i]
			var by := absf(wrapf(f[3] - film[i - 1][3], -180.0, 180.0))
			ok(f[1] < 5.0 or f[2] < -30.0, "%s: never out with the hammer drawn (%.2f s)" % [how, f[0]])
			ok(by < .02 or f[1] > .0 or film[i - 1][1] > 0.0 or f[2] > -38.0 or f[0] < .2, "%s: shut and at rest it is locked (%.2f s)" % [how, f[0]])
			ran += by if f[1] > 50.0 else 0.0
		if how == "inspect":
			ok(ran > 540.0, "run round while it hangs open (%.0f degrees)" % ran)
		else:
			var beats: Dictionary = TIMES["shrike"][how][1]
			ok(_then(film, beats["open"])[1] > 40.0 and _then(film, beats["brass"])[1] > 95.0, how + ": out before the brass falls")
			ok(_then(film, beats["shut"])[1] < 1.0, how + ": shut when the match says so (%.1f degrees)" % _then(film, beats["shut"])[1])
		ok(absf(film[-1][1]) < .01 and absf(film[-1][2]) < .01, how + ": shut, and drawn")
		var over := absf(wrapf(film[-1][3], -30.0, 30.0))
		ok(over < .05 or over > 59.95, "%s: a chamber behind the barrel (%.2f degrees off)" % [how, over])
		await _put_away()

func test_a_hammer_for_each_barrel() -> void:
	_hold("estalo", 1)
	var looks := ["hammer_l.p", "hammer_r.p", "barrel.p"]
	rig.trigger_shot()
	var film := _film(looks, ViewClip.seconds("estalo", "shot") + .1)
	ok(_then(film, .04)[2] < -38.0 and film[-1][2] < -39.9, "the right one falls and stays down")
	ok(_all(film, 1).max() < .01 and _all(film, 1).min() > -.01, "the left one is still drawn")
	# one shell left, and broken open all the same: the barrels draw the one that is down
	rig.trigger_reload(ViewClip.seconds("estalo", "reload"))
	film = _film(looks, ViewClip.seconds("estalo", "reload") + .1)
	ok(_all(film, 1).max() < .01 and _all(film, 1).min() > -.01, "the left one has nothing to do")
	_check_opened(film, [2], "with one left")
	rig.debug_rounds = 1
	rig.trigger_shot()
	_film(looks, ViewClip.seconds("estalo", "shot") + .02)
	rig.debug_rounds = 0
	rig.trigger_shot()
	film = _film(looks, ViewClip.seconds("estalo", "shot") + .1)
	ok(_all(film, 2).max() < -34.0, "the left barrel leaves the right hammer alone")
	ok(_then(film, .04)[1] < -38.0 and film[-1][1] < -39.9, "its own falls")
	ok(_all(film, 3).max() < .01 and _all(film, 3).min() > -.01, "the barrels stay shut")
	rig.trigger_reload(ViewClip.seconds("estalo", "reload"))
	eq(rig._clip, ViewClip.of("estalo", "reload", true), "empty, it is another reload")
	film = _film(looks, ViewClip.seconds("estalo", "reload") + .1)
	_check_opened(film, [1, 2], "empty")
	await _put_away()

func _check_opened(film: Array, hammers: Array, what: String) -> void:
	var beats: Dictionary = TIMES["estalo"]["reload"][1]
	between(_all(film, 3).min(), -51.0, -48.0, what + ": flung open")
	ok(_then(film, beats["open"])[3] < -47.0, what + ": open when the match says so")
	ok(_then(film, beats["shut"])[3] > -1.0, what + ": shut when the match says so (%.1f degrees)" % _then(film, beats["shut"])[3])
	for h: int in hammers:
		ok(_then(film, .15)[h] < -38.0, what + ": still down before the barrels move")
		ok(_then(film, float(beats["open"]) + .03)[h] > -.5, what + ": drawn by them (%.1f degrees)" % _then(film, float(beats["open"]) + .03)[h])
		ok(absf(film[-1][h]) < .01, what + ": and it stays drawn")

func test_the_thumb_tries_a_hammer() -> void:
	_hold("estalo")
	rig.trigger_inspect()
	var film := _film(["hammer_l.p", "hammer_r.p", "barrel.p", "latch.p"], float(TIMES["estalo"]["inspect"][0]) + .1)
	ok(_all(film, 1).min() < -39.0 and absf(_then(film, .80)[1]) < .01, "let down and drawn again, before the latch")
	ok(_all(film, 2).max() < .01 and _all(film, 2).min() > -.01, "the right one is left alone")
	ok(_all(film.slice(0, roundi(.80 / FINE)), 3).min() > -.01, "the barrels are shut meanwhile")
	between(_all(film, 3).min(), -51.0, -48.0, "then it is flicked open")
	ok(film[-1].slice(1).all(func(v: float) -> bool: return absf(v) < .01), "and home")
	rig._take_out(ViewClip.seconds("estalo", "draw"))
	film = _film(["barrel.p"], .22)
	ok(film[2][1] < -10.0 and absf(_then(film, .12)[1]) < .01, "drawn, the barrels clap shut on the way up")
	await _put_away()
