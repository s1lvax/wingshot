extends "res://tests/match_kit.gd"
## How the bolt rifles are worked and how the arms carry the body, measured on the rig itself: no waiting about after a
## shot, one stroke running into the next, the knob in plain sight; and nothing of the stride left at the eye.

const STEP := 1.0 / 240.0
## The hold the lift is done with; how long the hand may take to be on the knob, and how long the bolt may stand at its
## stop (the Tormenta's hand goes round behind the knob there).
const BOLTS := {"peregrine": ["l_tips", 0.15, 0.08], "merlin": ["l_bolt", 0.13, 0.05], "harrier": ["l_haul", 0.30, 0.20]}
var GUNS: Array = ViewClip.SETS.keys().filter(func(stem: String) -> bool: return stem != "karambit") + ["knife", "butterfly"]
const SLEEVE := 0.038                                # how thick a forearm is in the way of a look at the knob (radius)

var rig: ViewmodelRig
var cam: Camera3D

func _begin(id: String) -> Dictionary:
	db = tree.root.get_node("WeaponDB")
	mm = tree.root.get_node("MatchManager")
	cam = Camera3D.new()
	tree.root.add_child(cam)
	rig = ViewmodelRig.new()
	cam.add_child(rig)
	rig.debug_freeze = true
	rig.debug_rounds = 5
	rig.game_sprinting = 0
	rig.equip_weapon(id, true)
	_hold(1.0)
	return db.get_spec(id)

func _end() -> void:
	cam.free()

func _hold(seconds: float, step: float = STEP, ads: float = 0.0, speed: float = 0.0, wall: float = 0.0) -> void:
	for i in roundi(seconds / step):
		rig._still = 99.0                                    # (no idle habits in between)
		rig.update_viewmodel(step, ads, speed, wall == 0.0, wall, false, false)

static func _turned(from: Transform3D, to: Transform3D) -> Vector3:
	var a := from.basis.get_euler(EULER_ORDER_YXZ)
	var b := to.basis.get_euler(EULER_ORDER_YXZ)
	return Vector3(rad_to_deg(b.x - a.x), rad_to_deg(b.y - a.y), rad_to_deg(b.z - a.z))

## How far the bolt is back (metres) and how far it is lifted (degrees).
func _bolt() -> Vector2:
	var b := (rig._rest["bolt"] as Transform3D).affine_inverse() * (rig._parts["bolt"] as Node3D).transform
	return Vector2(b.origin.length(), rad_to_deg(b.basis.get_rotation_quaternion().get_angle()))

## Where the middle of the knob is, in the eye's space.
func _knob(hold: String) -> Vector3:
	var d := WeaponView.local_xform(rig._model, rig._parts["bolt"]) * (rig._rest_in["bolt"] as Transform3D).affine_inverse()
	return rig._pivot.transform * (d * (rig._poses[hold]["about"] as Vector3))

## The nearest that any joint or tip of the left hand's fingers is to a point of the eye's space.
func _reach(to: Vector3) -> float:
	var arm := rig._left
	var near := 9.0
	for i in HandRig.FINGERS.size():
		var pts: Array = arm.finger_points(HandRig.FINGERS[i], arm.curl[i * 3], arm.curl[i * 3 + 1], arm.curl[i * 3 + 2], arm.curl[HandRig.SWING + i])[0]
		for k in 3:
			near = minf(near, to.distance_to(Geometry3D.get_closest_point_to_segment(to, rig._pivot.transform * arm.transform * (pts[k] as Vector3), rig._pivot.transform * arm.transform * (pts[k + 1] as Vector3))))
	return near

## How far the left forearm is off the line from the eye to this point, where it is in front of it (metres, 1 = nowhere near).
func _arm_off(point: Vector3) -> float:
	var arm := rig._left
	var sk := arm.skeleton
	var bone: int = arm._bone["forearm"]
	var at := rig._pivot.transform * arm.transform * (sk.get_bone_global_pose(bone) * sk.get_bone_global_rest(bone).affine_inverse())
	var off := 1.0
	for k in 21:
		var p := at * arm.forearm_point(float(HandRig.rig()["armLength"]) * k / 20.0)
		if p.z < -0.02 and p.length() < point.length():
			off = minf(off, p.distance_to(p.project(point)))
	return off

## Out of the recoil straight on to the knob; the pull begins before the lift ends, and it is being shut before it is home.
func test_the_bolt_is_worked_in_one_go() -> void:
	for id: String in BOLTS:
		var spec := _begin(id)
		var hold: String = BOLTS[id][0]
		var travel := float(rig._view.get("bolt_travel", 0.085))
		rig.trigger_shot()
		var at := {}
		var t := 0.0
		var lift := 0.0
		var slack := 0.0
		while rig._act != "":
			_hold(STEP)
			t += STEP
			var b := _bolt()
			lift = maxf(lift, b.y)
			for m: Array in [["on", str(rig._hand_l["b"]) == hold and float(rig._hand_l["w"]) > 0.98], ["pull", b.x > 0.002], ["up", b.y > 55.0], ["stop", b.x > travel * 0.97],
					["drive", at.has("stop") and b.x < travel * 0.95], ["shut", at.has("stop") and b.y < 54.0], ["home", at.has("stop") and b.x < 0.002], ["down", at.has("shut") and b.y < 3.0]]:
				if m[1] and not at.has(m[0]):
					at[m[0]] = t
			if b.x > 0.004 or b.y > 4.0:                       # whenever it is open there are fingers on it: no slap at the air
				slack = maxf(slack, _reach(_knob(hold)) if not (at.has("stop") and not at.has("drive")) else 0.0)
		note("%s: on the knob %.3f, pull %.3f, up %.3f, stop %.3f, drive %.3f, shut %.3f, home %.3f, down %.3f of %.2f s; fingers at most %.0f mm from the knob" % [spec["name"], at["on"], at["pull"], at["up"], at["stop"], at["drive"], at["shut"], at["home"], at["down"], t, slack * 1000.0])
		ok(at["on"] <= float(BOLTS[id][1]) + STEP, "%s: %.3f s before the hand is on the bolt" % [id, at["on"]])
		ok(at["pull"] < at["up"], "%s: it is lifted (%.3f), and only then pulled (%.3f)" % [id, at["up"], at["pull"]])
		ok(at["shut"] < at["home"], "%s: it is pushed home (%.3f), and only then shut (%.3f)" % [id, at["home"], at["shut"]])
		ok(at["drive"] - at["stop"] <= float(BOLTS[id][2]) + STEP, "%s: it stands open for %.3f s" % [id, at["drive"] - at["stop"]])
		ok(slack < 0.035, "%s: the bolt goes by itself, the nearest finger %.0f mm off" % [id, slack * 1000.0])
		_end()

## The bolt's side is turned to the eye for as long as it is open, and no arm lies across the view of it.
func test_the_bolt_is_shown() -> void:
	for id: String in BOLTS:
		for move: String in ["shot", "shot_dry", "reload_dry"]:
			var spec := _begin(id)
			var hip := rig._pivot.transform
			var hold: String = BOLTS[id][0]
			rig._stay = ViewClip.of(rig._stem, "shot", true).get("stay", {}) if move == "reload_dry" else {}
			rig._start_action(move, ViewClip.seconds(id, move.trim_suffix("_dry")))
			var beats := ViewClip.beats(id, move.trim_suffix("_dry"), move.ends_with("_dry"))
			var from: float = beats["bolt_up"] if move != "reload_dry" else float(beats["bolt_home"]) - 0.08
			var till: float = beats["bolt_down"] if beats.has("bolt_down") else beats["bolt_back"]
			var least := -90.0
			var clear := 1.0
			var t := 0.0
			while rig._act != "":
				_hold(STEP)
				t += STEP
				if t < from or t > till:
					continue
				least = maxf(least, _turned(hip, rig._pivot.transform).z)
				var k := _knob(hold)
				clear = minf(clear, _arm_off(k))
				var half := tan(deg_to_rad(float(rig._view.get("fov", 68.0))) * 0.5) * -k.z
				ok(absf(k.y) < half * 0.95 and absf(k.x) < half * 1.7, "%s %s: the knob is out of the picture at %.2f" % [id, move, t])
			note("%s %s: canted %.0f degrees at the least, the forearm %.0f mm off the look at the knob" % [spec["name"], move, -least, clear * 1000.0])
			ok(least < -18.0, "%s %s: the bolt's side is hardly turned to the eye (%.0f degrees)" % [id, move, -least])
			ok(clear > SLEEVE, "%s %s: the forearm lies across the bolt (%.0f mm)" % [id, move, clear * 1000.0])
			_end()

## The moments a move names for others (ViewClip.beats) are the moments when it happens.
func test_the_beats_are_true() -> void:
	for stem: String in ["peregrine", "merlin", "harrier", "kestrel"]:
		for move: String in ["shot", "shot_dry", "reload_dry"]:
			var clip := ViewClip.of(stem, move)
			var z: Array = clip["parts"]["bolt"]["z"]
			var r: Array = clip["parts"]["bolt"].get("r", [[0.0, 0.0]])
			var far := 0.0
			for k: Array in z:
				far = maxf(far, k[1])
			for beat: String in clip["beats"]:
				var t: float = clip["beats"][beat]
				var just := t - 0.03
				var true_now := true
				match beat:
					"bolt_up": true_now = ViewClip.ev(r, t) < -57.0 and ViewClip.ev(r, just) > -57.0
					"bolt_back": true_now = ViewClip.ev(z, t) > far * 0.98 and ViewClip.ev(z, just) < far * 0.98
					"bolt_home": true_now = ViewClip.ev(z, t) < 0.001 and ViewClip.ev(z, just) > 0.001
					"bolt_down": true_now = absf(ViewClip.ev(r, t)) < 3.0 and absf(ViewClip.ev(r, just)) > 3.0
					"hand_off": true_now = is_equal_approx(t, clip["L"][0][0])
					"hand_back": true_now = is_equal_approx(t, clip["L"][-1][0]) and clip["L"][-1][1] == "l_support"
				ok(true_now, "%s %s: %s is not at %.3f" % [stem, move, beat, t])

## A shot through the scope: the rifle sinks off the eye without a lurch, and from the first pull on it is the same move
## as from the hip.
func test_out_of_the_scope_into_the_bolt() -> void:
	for id: String in BOLTS:
		var paths: Array = []
		var pull: float = 0.0
		var worst := 0.0
		for aimed: bool in [false, true]:
			var spec := _begin(id)
			var ads := 1.0 if aimed else 0.0
			_hold(0.5, STEP, ads)
			rig.trigger_shot()
			rig._s_recoil_pos.snap(Vector3.ZERO)               # (a shot from the hip kicks differently: not what is looked at)
			rig._s_recoil_rot.snap(Vector3.ZERO)
			var path: Array[Transform3D] = []
			for i in roundi(0.6 / STEP):
				ads = maxf(0.0, ads - STEP / (float(spec["ads_time"]) * 0.5))
				_hold(STEP, STEP, ads)
				path.append(rig._pivot.transform)
				if i > 1:
					worst = maxf(worst, (path[i].origin - 2.0 * path[i - 1].origin + path[i - 2].origin).length() / STEP)
			paths.append(path)
			pull = ViewClip.beats(id, "shot")["bolt_up"]
			_end()
		var apart := 0.0
		var askew := 0.0
		for i in range(roundi(pull / STEP), (paths[0] as Array).size()):
			apart = maxf(apart, (paths[0][i] as Transform3D).origin.distance_to((paths[1][i] as Transform3D).origin))
			askew = maxf(askew, _turned(paths[0][i], paths[1][i]).length())
		note("%s: from the bolt's lift on %.1f mm and %.1f degrees from the same shot off the hip; its speed never changes by more than %.1f m/s in a frame" % [id, apart * 1000.0, askew, worst])
		ok(apart < 0.012 and askew < 3.0, "%s: still coming off the eye while the bolt is worked: %.0f mm, %.1f degrees" % [id, apart * 1000.0, askew])
		ok(worst < 2.0, "%s: lurches as it leaves the eye or gets to the hip: %.1f m/s from one frame to the next" % [id, worst])

## Where the weapon is after this long of going like this (metres a second as the body looks: right, up, back).
func _carried(vel: Vector3, crouch: bool, ads: float, seconds: float = 1.0, step: float = 1.0 / 120.0) -> Transform3D:
	rig._s_lean.snap(Vector3.ZERO)
	rig._time = 0.0                                          # (the same breath and the same foot every time)
	rig._bob_phase = 0.0
	rig.game_vel = vel
	rig.game_crouching = crouch
	_hold(seconds, step, ads, vel.length())
	return rig._pivot.transform

## Into a strafe the weapon is shifted and banked, in a crouch canted and tucked in, whatever weapon it is; and at the
## eye there is nothing of either, nor of the steps.
func test_the_body_is_in_the_arms_and_not_at_the_eye() -> void:
	for id: String in GUNS:
		_begin(id)
		rig.debug_freeze = false
		var seen: Array = []
		for ads: float in [0.0, 1.0]:
			if ads > 0.0 and rig._kind == "knife":
				continue
			var right := _carried(Vector3(4.9, 0, 0), false, ads)
			var left := _carried(Vector3(-4.9, 0, 0), false, ads)
			var stand := _carried(Vector3.ZERO, false, ads)
			var low := _carried(Vector3.ZERO, true, ads)
			seen.append([_turned(left, right).z, (right.origin - left.origin).x * 1000.0, _turned(stand, low).z, (low.origin - stand.origin).z * 1000.0])
			if ads > 0.0:
				ok(right.origin.distance_to(stand.origin) < 0.0002 and _turned(stand, right).length() < 0.05, "%s: the steps show at the eye: %.2f mm, %.2f degrees" % [id, right.origin.distance_to(stand.origin) * 1000.0, _turned(stand, right).length()])
				ok(right.origin.distance_to(left.origin) < 0.0002 and absf(seen[1][0]) < 0.05, "%s: a strafe shows at the eye: %s" % [id, str(seen[1])])
				ok(low.origin.distance_to(stand.origin) < 0.0002 and absf(seen[1][2]) < 0.05, "%s: a crouch shows at the eye: %s" % [id, str(seen[1])])
			else:
				ok(seen[0][0] < -5.0 and seen[0][1] < -4.0, "%s: a strafe does not show: %.1f degrees, %.1f mm from left to right" % [id, seen[0][0], seen[0][1]])
				ok(seen[0][2] < -5.0 and seen[0][3] > 10.0, "%s: a crouch does not show: %.1f degrees, %.1f mm" % [id, seen[0][2], seen[0][3]])
		note("%s: strafing banks it %.1f degrees and %.1f mm from left to right, a crouch cants it %.1f degrees and tucks it in %.1f mm" % ([id] + seen[0]))
		_end()

## The same second and a half of strafing, crouching and stopping, however many pictures it is cut into.
func test_every_frame_rate_looks_the_same() -> void:
	var paths := {}
	for fps: int in [144, 240, 360]:
		_begin("merlin")
		rig.debug_freeze = false
		var path: Array[Transform3D] = [_carried(Vector3.ZERO, false, 0.0, 0.0)]
		for i in 12:
			rig.game_vel = Vector3(4.9 if i < 8 else 0.0, 0, 0)
			rig.game_crouching = i >= 4
			_hold(0.125, 1.0 / fps, 0.0, rig.game_vel.length())
			path.append(rig._pivot.transform)
		paths[fps] = path
		_end()
	for fps: int in [144, 240]:
		var apart := 0.0
		var askew := 0.0
		for i in 13:
			apart = maxf(apart, (paths[fps][i] as Transform3D).origin.distance_to((paths[360][i] as Transform3D).origin))
			askew = maxf(askew, _turned(paths[fps][i], paths[360][i]).length())
		note("at %d pictures a second: %.1f mm and %.1f degrees from 360" % [fps, apart * 1000.0, askew])
		ok(apart < 0.002 and askew < 0.5, "%d pictures a second look different from 360: %.1f mm, %.1f degrees" % [fps, apart * 1000.0, askew])

## Down on to a foot quicker than up off it, one foot heavier than the other, and no corner anywhere: not a clock.
func test_the_stride_has_weight() -> void:
	var walk: Dictionary = ViewClip.tune("merlin")["WALK"]
	for what: Array in [["the head", func(ph: float) -> float: return Feel.bob(ph, 1.0).y], ["the weapon", func(ph: float) -> float: return (ViewClip.wave(walk, ph)[0] as Vector3).y / absf(walk["y"][2])]]:
		var y: Array[float] = []
		for i in 722:
			y.append((what[1] as Callable).call(TAU * i / 720.0))
		var down := 0
		var corner := 0.0
		var feet: Array[float] = []                             # how low each foot takes it
		for i in 720:
			down += int(y[i + 1] < y[i])
			corner = maxf(corner, absf(y[i + 2] - 2.0 * y[i + 1] + y[i]))
			if y[i + 1] < y[i] and y[i + 1] <= y[i + 2]:
				feet.append(-y[i + 1])
		eq(feet.size(), 2, "%s: two feet to a stride" % what[0])
		note("%s: %.0f%% of a stride going down, the feet %.2f and %.2f deep" % [what[0], down / 7.2, feet[0], feet[1]])
		ok(down < 0.45 * 720, "%s goes down as slowly as up (%.0f%%)" % [what[0], down / 7.2])
		ok(absf(feet[0] - feet[1]) > 0.1 * feet[0], "%s: both feet are the same (%s)" % [what[0], str(feet)])
		ok(corner < 0.003, "%s: a corner in its path (%.4f)" % [what[0], corner])

## The match with one player in it whom we see through their own eyes: strafing, sprinting, a jump and its landing, and
## a knife that meets something.
## The most that the head tips, swings off its place, bends its knees and nods, and that the view widens; and how far a
## strafe moves the weapon.
func _run_about(calm: bool, watched: bool) -> Dictionary:
	_setup("snd", {}, [["me", "attack"], ["foe", "defense"]])
	_arena()
	_to_live()
	_place("me", Vector3(0, 0, 40))
	_place("foe", Vector3(60, 0, -60))
	mm.local_id = "me"
	mm.dedicated = false
	GameConfig.reduce_motion = calm
	var pc := PlayerController.new()
	tree.root.add_child(pc)
	mm.local_input_provider = func() -> MoveInput: return sent.get("me", MoveInput.new())
	var most := {"tip": 0.0, "sway": 0.0, "dip": 0.0, "nod": 0.0, "wide": 0.0, "arms": 0.0}
	var home := Transform3D.IDENTITY
	_press("me", {})
	for i in 200:
		if i == 60:
			home = pc.viewmodel._pivot.transform
			_press("me", {"right": 1.0})
		elif i == 100:
			_press("me", {"forward": 1.0, "sprint": true})
		elif i == 140:
			_press("me", {"forward": 1.0, "jump": true, "jump_pressed": true})
		elif i == 150:
			pc.add_trauma(1.0)                                # (something goes off beside them)
		elif i == 185:
			pc.viewmodel.melee_bite(Vector3(-3.4, 0.8, 0.0), true)
		_step()
		if watched:
			pc._draw_watch("me", T)
		else:
			pc._process(T)
		if i < 60:
			continue                                              # (the draw)
		var look: Vector3 = pc.camera.global_basis.get_euler()
		var off: Vector3 = pc.head.global_position - (mm.get_view_pos("me") if watched else pc.global_position)
		most["tip"] = maxf(most["tip"], rad_to_deg(absf(look.z)))
		most["nod"] = maxf(most["nod"], rad_to_deg(absf(look.x)))
		most["wide"] = maxf(most["wide"], absf(pc.camera.fov - GameConfig.base_fov))
		if i < 140:
			most["sway"] = maxf(most["sway"], Vector2(off.x, off.z).length() * 1000.0)
			most["dip"] = maxf(most["dip"], absf(off.y - MoveSim.EYE_HEIGHT) * 1000.0)
		if i < 100:
			most["arms"] = maxf(most["arms"], home.origin.distance_to(pc.viewmodel._pivot.transform.origin) * 1000.0)
	GameConfig.reduce_motion = false
	mm.watched_id = ""
	mm.throw_started.disconnect(pc._on_throw_started)
	mm.local_input_provider = Callable()
	pc.free()
	mm.local_id = ""
	mm.dedicated = true
	mm.stop_match()
	return most

## "Reduce motion": the head neither tips, bobs, nods nor shakes and the view does not widen, in play or looking on; but
## the weapon is still carried by feet that walk.
func test_reduce_motion_keeps_the_view_still() -> void:
	for watched: bool in [false, true]:
		var who := "looking on" if watched else "in play"
		var moving := _run_about(false, watched)
		var calm := _run_about(true, watched)
		note("%s: %s; with less motion %s" % [who, str(moving), str(calm)])
		ok(moving["tip"] > 1.0 and moving["sway"] > 4.0 and moving["dip"] > 5.0 and moving["nod"] > 0.5 and moving["arms"] > 8.0 and (watched or moving["wide"] > 1.0), "%s the run is not felt: %s" % [who, str(moving)])
		ok(calm["tip"] < 0.001 and calm["sway"] < 0.1 and calm["dip"] < 0.1 and calm["nod"] < 0.001 and calm["wide"] < 0.001, "%s the view still moves with less motion asked for: %s" % [who, str(calm)])
		ok(calm["arms"] > 6.0 and calm["arms"] < moving["arms"] * 0.8, "%s the weapon is a statue, or swings as far as ever, with less motion asked for: %s" % [who, str(calm)])

## The same for what is in the hands: nobody is seen to breathe, but walking, running and going along a wall are still in
## the arms, two thirds as far and without a jerk. Only a frozen rig (screenshots) has none of it.
func test_less_motion_leaves_the_stride_in_the_arms() -> void:
	const FRAME := 1.0 / 60.0
	for id: String in GUNS:
		var seen := {}
		_begin(id)
		for mode: String in ["full", "less", "frozen"]:
			GameConfig.reduce_motion = mode == "less"
			rig.debug_freeze = mode == "frozen"
			seen[mode] = {}
			for how: Array in [["standing", 0.0, 0.0], ["walking", 4.9, 0.0], ["in a run", 7.0, 0.0], ["along a wall", 8.0, -1.0]]:
				rig.game_sprinting = int(how[0] == "in a run")
				rig._bob_phase = 0.0                            # (the same feet every time)
				_hold(1.0, FRAME, 0.0, how[1], how[2])
				var path: Array[PackedVector3Array] = []        # the weapon and both hands
				var off := 0.0
				var jerk := 0.0                                 # how much its speed changes from one picture to the next, m/s
				for i in 45:
					_hold(FRAME, FRAME, 0.0, how[1], how[2])
					path.append(PackedVector3Array([rig._pivot.position, rig._pivot.transform * rig._left.position, rig._pivot.transform * rig._right.position]))
					for k in 3:
						off = maxf(off, path[0][k].distance_to(path[i][k]) * 1000.0)
						if i > 1:
							jerk = maxf(jerk, (path[i][k] - 2.0 * path[i - 1][k] + path[i - 2][k]).length() / FRAME)
				seen[mode][how[0]] = [snappedf(off, 0.1), snappedf(jerk, 0.01)]
		_end()
		GameConfig.reduce_motion = false
		note("%s: millimetres it moves by, and how suddenly: %s" % [id, str(seen)])
		ok(seen["less"]["standing"][0] < 0.1, "%s: it breathes with less motion asked for: %s" % [id, str(seen["less"])])
		for how: String in ["walking", "in a run", "along a wall"]:
			var full: Array = seen["full"][how]
			var less: Array = seen["less"][how]
			ok(full[0] > 15.0, "%s: %s it is hardly in the arms: %s" % [id, how, str(full)])
			ok(absf(less[0] / full[0] - 0.65) < 0.1, "%s: %s less motion is %.2f of it all" % [id, how, less[0] / full[0]])
			ok(full[1] < 0.8 and less[1] < 0.5, "%s: %s there is a jerk in it: %s, %s" % [id, how, str(full), str(less)])
			ok(seen["frozen"][how][0] < 0.1, "%s: %s a frozen rig moves: %s" % [id, how, str(seen["frozen"])])
