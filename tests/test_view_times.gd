extends "res://tests/match_kit.gd"
## No move of the hands or the weapon may outlast the time the match gives it (the numbers in WeaponDB.WEAPONS), and
## none may be cut off: every part and both hands are home again before the clock runs out.

const STEP := 1.0 / 120.0
var GUNS: Array = ViewClip.SETS.keys().filter(func(stem: String) -> bool: return stem != "karambit")      # every weapon with moves of its own
const HOME_M := 0.003                                # this far from home still counts as home
const HOME_DEG := 2.0
const BODY := preload("res://scripts/weapons/view/sets/Body.gd")

var rig: ViewmodelRig

func _begin(id: String, rounds: int = 5) -> Dictionary:
	db = tree.root.get_node("WeaponDB")
	rig = ViewmodelRig.new()
	tree.root.add_child(rig)
	rig.debug_freeze = true
	rig.debug_rounds = rounds
	rig.equip_weapon(id)
	_run(1.5)
	return db.get_spec(id)

func _run(seconds: float) -> void:
	for i in ceili(seconds / STEP):
		rig.update_viewmodel(STEP, 0.0, 0.0, true, 0.0, false, false)

func _apart(a: Transform3D, b: Transform3D) -> float:
	return maxf(a.origin.distance_to(b.origin) / HOME_M, rad_to_deg((a.basis.orthonormalized().get_rotation_quaternion()).angle_to(b.basis.orthonormalized().get_rotation_quaternion())) / HOME_DEG)

## How far anything the current move has out of place is from home, 1 = the most that still counts as home; and what it is.
## `stay`: parts the move is meant to leave open (the bolt after the last round).
func _off(stay: Dictionary) -> Array:
	var out: Array = [0.0, ""]
	for p: String in rig._parts:
		if p != "cylinder" and not p.begins_with("string_") and not rig._props.has(p) and not stay.get(p, {}).has("gone"):
			var home: Transform3D = rig._rest[p]
			if stay.has(p):
				var m := ViewClip.at(stay[p], 0.0)
				home = home * Transform3D(ViewmodelRig._euler(m[1]), m[0])
			var d := _apart((rig._parts[p] as Node3D).transform, home)
			if d > out[0]:
				out = [d, p]
	for left: bool in [false, true]:
		var d := _apart(rig._seen["L" if left else "R"][0], rig._resolve("l_support" if left else "r_grip", left))      # (on a pump it goes with it)
		if d > out[0]:
			out = [d, "left hand" if left else "right hand"]
	if not stay.is_empty():
		return out                                            # (the last round: straight on into the reload)
	var push: Array = rig._seen["push"]
	var d := maxf((push[0] as Vector3).length() / HOME_M, (push[1] as Vector3).length() / HOME_DEG)
	return [d, "the weapon"] if d > out[0] else out

## Plays the action that has just been started to its end. Returns [the last moment anything was away from home,
## how far it still was when the action was over, what that was, how far each thing went, whether a hand left].
func _play_out() -> Dictionary:
	var r := {"t": 0.0, "cut": 0.0, "what": "", "bolt": 0.0, "hands": false, "act": rig._act}
	var stay: Dictionary = rig._clip.get("stay", {})
	var t := 0.0
	while rig._act != "" and t < 8.0:
		r["cut"] = 0.0
		if t > 0.0:
			var off := _off(stay)
			r["cut"] = off[0]
			r["what"] = off[1]
			if off[0] > 1.0:
				r["t"] = t
		if rig._parts.has("bolt"):
			r["bolt"] = maxf(r["bolt"], (rig._parts["bolt"] as Node3D).position.distance_to((rig._rest["bolt"] as Transform3D).origin))
		for st: Dictionary in [rig._hand_l, rig._hand_r]:
			if st["w"] > 0.01 and st["a"] != st["b"]:
				r["hands"] = true
		rig.update_viewmodel(STEP, 0.0, 0.0, true, 0.0, false, false)
		t += STEP
	r["over"] = t
	return r

func _check(id: String, what: String, r: Dictionary, limit: float) -> void:
	note("%s %s: %.2f s, done at %.2f, given %.2f" % [db.get_spec(id)["name"], what, r["over"], r["t"], limit])
	ok(r["over"] <= limit + STEP * 1.5, "%s %s lasts %.3f s, the match gives %.3f" % [id, what, r["over"], limit])
	ok(r["cut"] <= 1.0, "%s %s is cut off: %s still %.1f times too far from home" % [id, what, r["what"], r["cut"]])

func _end() -> void:
	rig.free()

func test_a_shot_is_over_before_the_next_one() -> void:
	for id: String in GUNS:
		for rounds: int in [5, 0]:
			var spec := _begin(id)
			rig.debug_rounds = rounds
			var grip: PackedFloat32Array = (rig._poses["r_grip"]["curl"] as PackedFloat32Array).duplicate()
			rig.trigger_shot()
			var r := _play_out()
			eq(rig._poses["r_grip"]["curl"], grip, "%s: the hold itself is as it was before the shot" % id)
			_check(id, "shot" if rounds > 0 else "last shot", r, float(spec["cycle_time"]) - db.FIRE_GRACE_SEC)
			if spec["category"] == "sniper" and rounds > 0:
				ok(r["bolt"] > float(rig._view.get("bolt_travel", 0.085)) * 0.9, "%s: the bolt goes all the way back (%.3f m)" % [id, r["bolt"]])
				eq(r["hands"], not spec.get("semi_auto", false), "%s: a hand works the bolt only when it is not a semi-auto" % id)
			_end()

func test_a_reload_is_over_in_time() -> void:
	for id: String in GUNS:
		for rounds: int in [5, 0]:
			var spec := _begin(id, rounds)
			if spec.has("reload_shell"):
				_feed(id, spec, rounds == 0)
				_end()
				continue
			rig.trigger_reload(float(spec["reload_time"]))
			_check(id, "reload" if rounds > 0 else "empty reload", _play_out(), float(spec["reload_time"]))
			_end()

## Fed round by round: every step is as long as the match's, waits for the next one a moment, and the last brings all home.
func _feed(id: String, spec: Dictionary, empty: bool) -> void:
	var stages := ["port" if empty and spec.get("port_load", false) else "start", "shell", "shell", "end"]
	for stage: String in stages:
		var seconds := float(spec["reload_start" if stage == "port" else "reload_" + stage])
		rig.debug_rounds = 0 if stage == stages[0] and empty else 1
		rig.reload_stage(stage, seconds)
		if stage == "end":
			_check(id, "empty reload" if empty else "reload", _play_out(), seconds)
			continue
		_run(seconds + 0.1)
		eq(rig._act, "reload_" + stage, "%s: after its %s the hands wait for the match" % [id, stage])
		ok(is_equal_approx(rig._act_dur, seconds), "%s: %s is written as long as the match lets it take" % [id, stage])
		ok(not (rig._parts["round"] as Node3D).visible, "%s: the round is in after %s" % [id, stage])
	ok(rig._stay.is_empty(), "%s: the action is shut after a reload" % id)

func test_a_draw_is_over_when_the_weapon_may_fire() -> void:
	for id: String in GUNS:
		var spec := _begin(id)
		rig.equip_weapon(id)
		_check(id, "draw", _play_out(), float(spec["draw_block"]))
		# and with another weapon to put away first
		rig.equip_weapon("harrier" if id != "harrier" else "kestrel", true)
		_run(1.0)
		rig.equip_weapon(id)
		var t := 0.0
		while (rig._swap_t >= 0.0 or rig._act != "") and t < 3.0:
			rig.update_viewmodel(STEP, 0.0, 0.0, true, 0.0, false, false)
			t += STEP
		ok(t <= float(spec["draw_block"]) + STEP * 2.5, "%s is out %.3f s after the switch, the match gives %.3f" % [id, t, spec["draw_block"]])
		_end()

## Nothing on screen may jump: whatever a move is cut by, and at whatever moment, weapon and hands get there on a way.
func test_nothing_jumps() -> void:
	for id: String in GUNS:
		var spec := _begin(id)
		if ViewClip.tune(rig._stem).is_empty():
			_end()
			continue
		var worst: Array = [0.0, 0.0, "", ""]
		var feeds: Array = ViewClip.tune(rig._stem)["CLIPS"].keys().filter(func(c: String) -> bool: return c.begins_with("reload_") and spec.has("reload_shell"))
		for first: String in ["shot", "inspect", "draw", "idle_a", "idle_b"] + (["reload"] if feeds.is_empty() else feeds):
			for at: float in [0.15, 0.4, 0.62, 0.85, 1.01]:
				for next: String in ["shot", "stop"] + (["reload"] if feeds.is_empty() else ["reload_start", "reload_shell", "reload_end"]):
					if first == "shot" and next == "shot" and at < 1.0:
						continue                                  # (the match never lets one shot cut the last)
					if next in ["reload_shell", "reload_end"] and not (first in ["reload_start", "reload_port", "reload_shell"] and at > 1.0):
						continue                                  # (nor one step of a reload the step before)
					rig._stop_action()
					rig._stay = ViewClip.of(rig._stem, "shot", true).get("stay", {}) if first in ["reload_port", "reload_end_dry"] else {}
					_run(0.3)
					var seconds := ViewClip.seconds(id, first)
					rig._start_action(first, seconds)
					var last: Array = []
					var cut := seconds * at
					var t := 0.0
					while t < cut + 0.3:
						if t < cut and t + STEP >= cut:
							if next == "stop":
								rig._stop_action()
							elif next.begins_with("reload_"):
								rig.reload_stage(next.trim_prefix("reload_"), ViewClip.seconds(id, next))
							else:
								rig._start_action(next, ViewClip.seconds(id, next))
						rig.update_viewmodel(STEP, 0.0, 0.0, true, 0.0, false, false)
						t += STEP
						var now: Array = [rig._pivot.transform, rig._pivot.transform * rig._left.transform, rig._pivot.transform * rig._right.transform]
						if not last.is_empty():
							for i in 3:
								var a: Transform3D = last[i]
								var b: Transform3D = now[i]
								var m := a.origin.distance_to(b.origin)
								var d := rad_to_deg(a.basis.get_rotation_quaternion().angle_to(b.basis.get_rotation_quaternion())) if i == 0 else 0.0
								if m > worst[0]:
									worst[0] = m
									worst[2] = "%s %s, %s at %.2f, cut at %.2f" % [["weapon", "left hand", "right hand"][i], first, next, t, cut]
								if d > worst[1]:
									worst[1] = d
									worst[3] = "%s, %s at %.2f, cut at %.2f" % [first, next, t, cut]
						last = now
		note("%s: at most %.1f m/s (%s), the weapon turns %.0f degrees a second (%s)" % [spec["name"], worst[0] / STEP, worst[2], worst[1] / STEP, worst[3]])
		ok(worst[0] / STEP < 10.5, "%s jumps %.3f m in a frame: %s" % [id, worst[0], worst[2]])
		ok(worst[1] / STEP < 1100.0, "%s turns %.1f degrees in a frame: %s" % [id, worst[1], worst[3]])
		_end()

## How far outside the picture the open end of an arm's sleeve is (its rim, 16:9): 1 = right on the edge, 9 = behind the eye.
func _sleeve_out(arm: HandRig, half: float) -> float:
	var sk := arm.skeleton
	var bone: int = arm._bone["forearm"]
	var at := rig._pivot.transform * arm.transform * (sk.get_bone_global_pose(bone) * sk.get_bone_global_rest(bone).affine_inverse())
	var end := at * arm.forearm_point(float(HandRig.rig()["armLength"]))
	var across := Basis(Quaternion(Vector3.UP, (at * arm.forearm_point(0.2)).direction_to(end)))
	var out := 9.0
	for k in 12:
		var p := end + across * Vector3(cos(TAU * k / 12.0), 0.0, sin(TAU * k / 12.0)) * 0.055
		if p.z < -0.02:
			out = minf(out, maxf(absf(p.y), absf(p.x) * 9.0 / 16.0) / (-p.z * half))
	return out

## A sleeve ends somewhere past the elbow, and that open end must never come into the picture.
func test_no_sleeve_end_in_view() -> void:
	for id: String in GUNS:
		_begin(id)
		var half := tan(deg_to_rad(float(WeaponDB.get_view(id).get("fov", 68.0))) * 0.5)
		for clip: String in ViewClip.tune(rig._stem).get("CLIPS", {}):
			rig._stop_action()
			rig._stay = {}
			_run(0.3)
			rig._start_action(clip, ViewClip.seconds(id, clip))
			var worst: Array = [9.0, 0.0]
			var t := 0.0
			while rig._act != "" and t < 8.0:
				rig.update_viewmodel(STEP, 0.0, 0.0, true, 0.0, false, false)
				t += STEP
				var out := minf(_sleeve_out(rig._left, half), _sleeve_out(rig._right, half))
				if out < worst[0]:
					worst = [out, t]
			ok(worst[0] >= 1.0, "%s %s: the open end of a sleeve is in the picture at %.2f s, %.2f of the way to the edge" % [id, clip, worst[1], worst[0]])
		_end()

## The Karambit's moves flow into each other from any pose, so what has to fit is the working part: the spin of the draw
## caught in the fist, a slash done and the arm ready for the next. What is left is the hand sinking back to rest.
func test_the_knife_works_in_time() -> void:
	var spec := _begin("knife")
	for m: Array in [["draw", "stop", spec["draw_block"]], ["light_a", "next", spec["cycle_time"] - 0.05], ["light_b", "next", spec["cycle_time"] - 0.05], ["light_c", "next", spec["cycle_time"] - 0.05],
			["heavy", "hit", spec["heavy"]["land"]], ["heavy", "next", spec["heavy"]["cycle_time"] - 0.05]]:
		for hit: bool in [false, true]:                       # (a slash that lands drags through what it met)
			rig._knife._begin(m[0])
			rig._knife._hit = hit
			var need: float = KnifeMoves.CLIPS[m[0]][m[1]]
			var t := 0.0
			while rig._knife.move != "" and rig._knife._t < need and t < 3.0:
				rig.update_viewmodel(STEP, 0.0, 0.0, true, 0.0, false, false)
				t += STEP
			ok(t <= float(m[2]) + STEP * 1.5, "knife %s%s works %.3f s, the match gives %.3f" % [m[0], " (hit)" if hit else "", t, m[2]])
			_run(1.0)
	_end()

func test_no_finger_goes_through_the_knife() -> void:
	_begin("knife")
	var told: Array[String] = []
	eq(rig._knife.self_check(rig, func(line: String) -> void: told.append(line)), 0, "\n".join(told))
	_end()

## Any move of the knife cut by any other at any moment: neither hand jumps, and in the hand the knife goes with it.
func test_the_knife_never_jumps() -> void:
	_begin("knife")
	rig.debug_freeze = true
	var worst := [0.0, "", 0.0, ""]
	for first: String in KnifeMoves.CLIPS:
		for next: String in ["light_a", "light_c", "heavy", "inspect_b", ""]:
			for cut: float in [0.05, 0.13, 0.33, 0.71, 1.60, 2.55]:
				if cut > float(KnifeMoves.CLIPS[first]["dur"]):
					continue
				rig._knife._begin(first)
				_run(cut)
				var last: Array = [rig._right.transform, rig._left.transform]
				if next == "":
					rig._knife.cut("")
				else:
					rig._knife._begin(next)
				for i in 8:
					rig.update_viewmodel(STEP, 0.0, 0.0, true, 0.0, false, false)
					var now: Array = [rig._right.transform, rig._left.transform]
					for h in 2:
						var a: Transform3D = last[h]
						var b: Transform3D = now[h]
						var far := a.origin.distance_to(b.origin) / STEP
						var turned := rad_to_deg(a.basis.get_rotation_quaternion().angle_to(b.basis.get_rotation_quaternion())) / STEP
						if far > worst[0]:
							worst[0] = far
							worst[1] = "%s hand, %s cut at %.2f by %s" % [["right", "left"][h], first, cut, next]
						if turned > worst[2]:
							worst[2] = turned
							worst[3] = "%s hand, %s cut at %.2f by %s" % [["right", "left"][h], first, cut, next]
					last = now
				_run(0.8)
	note("Karambit: at most %.1f m/s (%s), %.0f degrees a second (%s)" % worst)
	ok(worst[0] < 14.0, "the knife hand jumps: %.1f m/s, %s" % [worst[0], worst[1]])
	ok(worst[2] < 3600.0, "the knife hand snaps round: %.0f degrees a second, %s" % [worst[2], worst[3]])
	_end()

## The match's aim clock reaches 1 after ads_time: by then the glass is fully up, or the iron sights are on the eye.
func test_the_scope_is_up_when_the_aim_clock_says_so() -> void:
	for id: String in GUNS:
		var spec := _begin(id)
		var p := 0.0
		var ticks := 0
		while p < 1.0 and ticks < 120:
			p = minf(1.0, p + T / float(spec["ads_time"]))
			rig.update_viewmodel(T, p, 0.0, true, 0.0, false, false)
			ticks += 1
		eq(rig._sight != null, str(spec["scope"]).begins_with("reflex"), "%s: a mark in an open sight" % id)
		if db.is_scoped(id):
			ok(rig._scope._open >= 1.0 and not rig._pivot.visible, "%s: the glass is up after %.2f s (open %.2f)" % [id, ticks * T, rig._scope._open])
		else:
			var eye := rig._pivot.transform * rig._apos("eye")
			ok(Vector2(eye.x, eye.y).length() < 0.004, "%s: the sights are on the eye after %.2f s (%s)" % [id, ticks * T, str(eye)])
		_end()

## The Virote: its string never leaves the limbs' wheels nor the shuttle, and the bolt is gone from the shot to the reload.
func test_the_string_holds() -> void:
	_begin("virote")
	var rest: Dictionary = {}                                    # how far along its rest line the string's own mesh reaches
	for side: String in ["l", "r"]:
		var at: Transform3D = rig._rest["string_" + side]
		var way: Vector3 = (rig._rest["carriage"] as Transform3D).origin - at.origin
		var far := Vector3.ZERO
		for mi: MeshInstance3D in WeaponView._mesh_nodes(rig._model, rig._parts["string_" + side]):
			for v: Vector3 in mi.mesh.get_faces():
				var u := WeaponView.local_xform(rig._parts["string_" + side], mi) * v if mi != rig._parts["string_" + side] else v
				if u.dot(way) > far.dot(way):
					far = u
		rest[side] = far
	var worst := 0.0
	for move: String in ["draw", "shot", "reload"]:
		if move == "shot":
			rig.debug_rounds = 0
			rig.trigger_shot()
		else:
			rig._start_action(move, 0.0)
		while rig._act != "":
			rig.update_viewmodel(STEP, 0.0, 0.0, true, 0.0, false, false)
			for side: String in ["l", "r"]:
				var string: Node3D = rig._parts["string_" + side]
				var cam := WeaponView.local_xform(rig._model, rig._parts["cam_" + side]).origin
				var hook: Vector3 = (rig._parts["carriage"] as Node3D).position
				worst = maxf(worst, maxf(string.position.distance_to(cam), absf((string.transform * (rest[side] as Vector3)).distance_to(hook) - ((rig._rest["string_" + side] as Transform3D) * (rest[side] as Vector3)).distance_to((rig._rest["carriage"] as Transform3D).origin))))
		if move == "shot":
			ok(not (rig._parts["bolt_arrow"] as Node3D).visible, "the bolt has left")
	ok((rig._parts["bolt_arrow"] as Node3D).visible, "the next bolt is on the rail")
	note("Virote: the string is never more than %.1f mm off its hooks" % (worst * 1000.0))
	ok(worst < 0.004, "the string is %.1f mm off" % (worst * 1000.0))
	_end()

## Over a ledge the free hand leaves the weapon and is back on it in the time of the move; busy hands stay where they are.
func test_a_ledge_takes_the_free_hand_only() -> void:
	for id: String in GUNS:
		_begin(id)
		rig.mantling = true
		_run(STEP)
		eq(rig._act, "mantle", id + ": the hand goes to the ledge")
		_check(id, "mantle", _play_out(), 0.5)
		rig.mantling = false
		_run(STEP)
		rig.trigger_shot()
		rig.mantling = true
		_run(STEP)
		eq(rig._act, "shot", id + ": a shot goes on over the ledge")
		_end()

## How far the bomb's surface is from a point in the eye's space, looking along `dir` (metres; 1 = it is not there).
func _to_bomb(mesh: TriangleMesh, from: Vector3, dir: Vector3) -> float:
	var inv := rig._work._case.transform.affine_inverse()
	var hit := WeaponView.seg_hit(mesh, inv * (from - dir * 0.02), inv * (from + dir * 0.03))
	return 1.0 if hit.is_empty() else absf(from.distance_to(rig._work._case.transform * (hit["position"] as Vector3)))

## Planting: both palms on the bomb, then a finger on its keys. Defusing: the Karambit and a wire that comes out of the
## fingers. Whatever was put away for it is back in the hand afterwards.
func test_the_hands_are_on_the_bomb() -> void:
	for id: String in ["merlin", "knife"]:
		_begin(id)
		rig.set_bomb_work(true, 0.0, false)
		var mesh := WeaponView.collision_mesh(rig._work._case)
		_run(0.45)
		for arm: HandRig in [rig._left, rig._right]:
			var hand: Transform3D = rig._pivot.transform * arm.transform
			var on := 0
			for p: Dictionary in HandRig.rig()["palm"]:
				if _to_bomb(mesh, hand * HandRig.v3(p["at"]), (hand.basis * HandRig.v3(p["out"])).normalized()) < 0.008:
					on += 1
			ok(on >= 3, "%s put away: the %s palm is on the side of the bomb (%d points of it touch)" % [id, "left" if arm.mirrored else "right", on])
		while rig._act_t < BODY.KEY_SEC * 5.0:                     # (a key goes down on every beat)
			_run(STEP)
		var c: PackedFloat32Array = rig._seen["R"][1]
		var tip: Vector3 = rig._pivot.transform * (rig._right.transform * (rig._right.finger_points("index", c[3], c[4], c[5])[0][3] as Vector3))
		var gap := _to_bomb(mesh, tip, -rig._work._case.transform.basis.y.normalized())
		ok(gap < 0.012, "%s put away: the finger is on the keys (%.3f m)" % [id, gap])
		rig.set_bomb_work(false)
		_run(0.1)
		eq([rig._work, rig._model.visible, rig._knife.owns_hands], [null, true, id == "knife"], id + " is back after the plant")
		_run(1.0)
		rig.set_bomb_work(true, 0.0, true)
		_run(0.60)
		ok(rig._work._knife.visible and rig._work._wire.visible, id + " put away: the knife and a wire")
		c = rig._seen["L"][1]
		tip = rig._pivot.transform * (rig._left.transform * (rig._left.finger_points("index", c[3], c[4], c[5])[0][3] as Vector3))
		var wire: Transform3D = rig._work._wire.transform
		gap = Geometry3D.get_closest_point_to_segment(tip, wire * Vector3(0, 0.5, 0), wire * Vector3(0, -0.5, 0)).distance_to(tip)
		ok(gap < 0.004, "the wire comes out of the fingers (%.3f m)" % gap)
		_run(3.0)                                                # (more than two rounds of it)
		eq(rig._act, "bomb", "it goes on until the match says so")
		rig.set_bomb_work(false)
		_run(0.1)
		eq([rig._work, rig._model.visible, rig._knife.owns_hands], [null, true, id == "knife"], id + " is back after the defuse")
		_end()

## The body's poses and a weapon's own are in one book: a name used twice would put the hand in the wrong place.
func test_no_pose_has_two_meanings() -> void:
	for id: String in GUNS + ["knife"]:
		_begin(id)
		for n: String in Grip.holds(rig._stem).keys() + (rig._tune.get("POSES", {}) as Dictionary).keys():
			ok(not BODY.POSES.has(n) and not n.begins_with("r_knife_"), "%s: %s is one of the body's" % [id, n])
		_end()
