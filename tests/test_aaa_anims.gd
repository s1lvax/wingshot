extends "res://tests/kit.gd"
## The bomb, the three throwables and the exo as the hands show them, a hundred and twenty times a second: no blade in a
## glove, the wires in the picture, three throws that cannot be mistaken for each other at the match's own times, and
## nothing that jumps when the body is thrown about.

const STEP := 1.0 / 120.0
const GIVE := 1.5                                   # mm a glove yields, as in the knives' own tests
const BODY := preload("res://scripts/weapons/view/sets/Body.gd")
const TYPES: Array[String] = ["flash", "smoke", "molly"]
const HELPERS := {"knife": "res://tests/test_weapons_v4b.gd", "butterfly": "res://tests/test_butterfly_anim.gd"}
const LENS := 68.0                                  # degrees, top to bottom
const WIDE := 16.0 / 9.0

var rig: ViewmodelRig

func _begin(id: String, melee: String = "knife") -> void:
	rig = ViewmodelRig.new()
	tree.root.add_child(rig)
	rig.debug_rounds = 5
	rig.melee_weapon_id = melee
	rig.equip_weapon(id, true)
	_run(1.5)

func _run(seconds: float, each: Callable = Callable(), pace := 0.0, grounded := true, wall := 0.0, slide := false, boost := false, ads := 0.0) -> void:
	for i in roundi(seconds / STEP):
		rig._still = 99.0                           # (no idle habits in between)
		rig.update_viewmodel(STEP, ads, pace, grounded, wall, slide, boost)
		if each.is_valid():
			each.call()

func _end() -> void:
	GameConfig.reduce_motion = false
	rig.free()
	await tree.create_timer(0.15).timeout           # (the dummy audio driver lets go of the last sound)

## A point of the eye's space on the screen, -1..1 from edge to edge
func _on_screen(p: Vector3) -> Vector2:
	if p.z > -0.01:
		return Vector2(9, 9)
	return Vector2(p.x / WIDE, p.y) / (-p.z * tan(deg_to_rad(LENS * 0.5)))

func _in_frame(p: Vector3) -> bool:
	var at := _on_screen(p)
	return absf(at.x) < 1.0 and absf(at.y) < 1.0

# ------------------------------------------------------------------ the bomb

## [mm between the knife at the wires and a hand (less than nothing: that deep in it), where]
func _gap(meter: RefCounted, id: String, arm: HandRig) -> Array:
	var best := [0.02, ""]
	var knife: Node3D = rig._work._knife
	var to_knife: Transform3D = knife.transform.affine_inverse() * rig._pivot.transform * arm.transform
	var parts: Array = [[]] if id == "knife" else meter._parts
	for part: Array in parts:
		var xf := to_knife if part.is_empty() else (part[0] as Node3D).transform.affine_inverse() * to_knife
		for c: Array in meter._hand(arm):
			var a: Vector3 = xf * (c[0] as Vector3)
			var b: Vector3 = xf * (c[1] as Vector3)
			var long := a.distance_to(b)
			if part.is_empty() and meter._to_knife(a.lerp(b, 0.5)) - long * 0.5 - float(c[2]) >= float(best[0]):
				continue
			var n := maxi(1, ceili(long / 0.003))
			for i in n + 1:
				var p := a.lerp(b, float(i) / n)
				var d: float = (meter._to_knife(p) if part.is_empty() else meter._to_part(p, part, float(best[0]) + float(c[2]))) - float(c[2])
				if d < float(best[0]):
					best = [d, c[3]]
	return [float(best[0]) * 1000.0, best[1]]

func _defuse(id: String) -> void:
	var meter: RefCounted = load(HELPERS[id]).new()
	meter.tree = tree
	meter._take()                                   # (it measures the knife and the palm)
	var names: Array = meter._parts.map(func(part: Array) -> String: return String((part[0] as Node).name)) if id == "butterfly" else []
	meter.rig.free()
	for from: String in [id, "merlin"]:
		_begin(from, id)
		rig.set_bomb_work(true, 0.0, true)
		for i in names.size():                      # (the knife at the bomb is one of its own)
			meter._parts[i][0] = rig._work._knife.find_child(names[i], true, false)
		var worst := {"right": [99.0, "", 0.0], "left": [99.0, "", 0.0]}
		var stray := [0.0]                          # the most the knife moves between two pictures, once it is out
		var was := [Transform3D.IDENTITY]
		var shown := [0]
		for k in roundi(4.0 * 1.34 / STEP):         # all four wires
			_run(STEP)
			var work: BombWork = rig._work
			if not work._knife.visible:
				continue
			shown[0] += 1
			var now := work._knife.transform
			if shown[0] > 1:
				stray[0] = maxf(stray[0], (now.origin - (was[0] as Transform3D).origin).length())
			was[0] = now
			for arm: HandRig in [rig._right, rig._left]:
				var side := "left" if arm.mirrored else "right"
				var gap := _gap(meter, id, arm)
				if gap[0] < worst[side][0]:
					worst[side] = [gap[0], gap[1], k * STEP]
		var what := "%s, %s put away" % [id, from]
		eq(rig._work.cuts, 4, what + ": a wire a round")
		ok(shown[0] > 600, "%s: the knife is out (%d pictures)" % [what, shown[0]])
		for side: String in worst:
			ok(worst[side][0] >= -GIVE, "%s: %.2f mm of it in the %s hand (%s, %.2f s)" % [what, -worst[side][0], side, worst[side][1], worst[side][2]])
		ok(stray[0] < 0.055, "%s: it does not jump (%.3f m between two pictures)" % [what, stray[0]])
		note("%s: nearest the right hand %.2f mm (%s, %.2f s), the left %.2f mm (%s, %.2f s); moves %.1f m/s at most" % ([what] + worst["right"] + worst["left"] + [stray[0] / STEP]))
		await _end()

func test_the_karambit_is_never_in_a_hand_at_the_wires() -> void:
	await _defuse("knife")

func test_the_butterfly_is_never_in_a_hand_at_the_wires() -> void:
	await _defuse("butterfly")

func test_the_bomb_its_terminal_and_all_four_wires_are_in_the_picture() -> void:
	for calm: bool in [false, true]:
		_begin("merlin")
		GameConfig.reduce_motion = calm
		rig.set_bomb_work(true, 0.0, true)
		_run(0.5)
		var what := "with less motion" if calm else "in full motion"
		var lit := [0.0, 0.0]
		var parted := [false]
		_run(1.34 * 4.0 - 0.6, func() -> void:
			var work: BombWork = rig._work
			ok(work._case.is_visible_in_tree() and _in_frame(work._case.transform * BombWork.BLOCK), what + ": the terminal block")
			ok(_in_frame(work._case.transform * BombWork.LED_BLOCK), what + ": its lamp")
			for wire in 4:
				if work._parted >= 0.0 and wire == work._row(0):
					continue                            # (cut: one end springs back, the other is thrown out of the picture)
				var row: Array = work.strands.slice(wire * BombWork.SEGS, (wire + 1) * BombWork.SEGS)
				var there := row.filter(func(x: Transform3D) -> bool: return x.basis.y.length() > 0.0005)
				ok(there.size() >= 1, "%s: wire %d is there" % [what, wire])
				for x: Transform3D in there:
					ok(_in_frame(x.origin), "%s: wire %d is in the picture (%s)" % [what, wire, _on_screen(x.origin)])
			lit[0] = maxf(lit[0], work.led)
			lit[1] = maxf(lit[1], work._flash)
			parted[0] = parted[0] or work._parted >= 0.0)
		ok(lit[0] > 0.5, what + ": the lamp burns")
		ok(parted[0] and lit[1] > 0.5, what + ": a wire parts with a spark")
		await _end()

func test_the_code_is_typed_and_the_bomb_set_down_in_the_picture() -> void:
	_begin("merlin")
	rig.set_bomb_work(true, 0.0, false)
	_run(0.5)
	var low := [9.0]
	var high := [-9.0]
	var leds: Array = []
	_run(2.05, func() -> void:
		var work: BombWork = rig._work
		ok(_in_frame(work._case.transform * BombWork.LED_PLANT), "the lamp is in the picture (%s)" % _on_screen(work._case.transform * BombWork.LED_PLANT))
		var tip: Vector3 = work.finger(rig._act_t)
		low[0] = minf(low[0], tip.y)
		high[0] = maxf(high[0], tip.y)
		leds.append(work.led))
	between((high[0] - low[0]) * 1000.0, 8.0, 60.0, "a finger goes down on the keys, millimetres")
	ok(leds.max() - leds.min() > 0.5, "the lamp answers the keys")
	var top: float = rig._work._case.transform.origin.y
	_run(0.40)
	ok(top - rig._work._case.transform.origin.y > 0.12, "it is set down (%.3f m)" % (top - rig._work._case.transform.origin.y))
	await _end()

# ------------------------------------------------------------------ the throwables

## One throw from the pick to the weapon's return: the right hand's way in the eye's space, by the clock of the throw.
func _throw(type: String) -> Dictionary:
	_begin("shrike")
	rig.hold_throw(type)
	var prime := PackedVector3Array()
	_run(0.75, func() -> void: prime.append(rig._pivot.transform * rig._right.position))
	rig.release_throw(false)
	var way := PackedVector3Array()
	var out := {"gone": -1.0, "gun": -1.0}
	_run(0.64, func() -> void:
		way.append(rig._pivot.transform * rig._right.position)
		if out["gone"] < 0.0 and not (is_instance_valid(rig._nade) and rig._nade.visible):
			out["gone"] = rig._act_t
		if out["gun"] < 0.0 and rig._model.visible:
			out["gun"] = rig._act_t)
	out["prime"] = prime
	out["way"] = way
	await _end()
	return out

func test_three_throws_that_cannot_be_mistaken_for_each_other() -> void:
	var seen := {}
	for type: String in TYPES:
		var clip: Dictionary = BODY.CLIPS["throw" if type == "flash" else "throw_" + type]
		eq(clip["dur"], 0.66, type + ": how long it takes")
		eq((clip["R"] as Array)[1].slice(0, 2), [0.10, "r_show"], type + ": in the hand")
		eq((clip["R"] as Array)[3][0], 0.30, type + ": the arm is out as it leaves")
		seen[type] = await _throw(type)
		between(seen[type]["gone"], 0.30, 0.30 + STEP * 2.0, type + ": it leaves the hand")
		between(seen[type]["gun"], 0.46, 0.46 + STEP * 2.0, type + ": the weapon is back")
		var way: PackedVector3Array = seen[type]["way"]
		for path: PackedVector3Array in [way, seen[type]["prime"]]:
			var most := [0.0, 0.0]                  # metres between two pictures: in the whip of the throw itself, and at any other time
			for i in range(1, path.size()):
				var whips := int(path != way or absf(i * STEP + 0.10 - 0.29) > 0.05)
				most[whips] = maxf(most[whips], path[i].distance_to(path[i - 1]))
			ok(most[0] < 0.21 and most[1] < 0.09, "%s: the hand does not jump (%.3f m in the whip, %.3f m elsewhere)" % [type, most[0], most[1]])
			note("%s: %.0f mm from picture to picture in the whip of it, %.0f mm elsewhere" % [type, most[0] * 1000.0, most[1] * 1000.0])
	for i in 3:
		var a: String = TYPES[i]
		var b: String = TYPES[(i + 1) % 3]
		for part: Array in [["way", 0.08], ["prime", 0.04]]:
			var most := 0.0
			for k in mini(seen[a][part[0]].size(), seen[b][part[0]].size()):
				most = maxf(most, (seen[a][part[0]][k] as Vector3).distance_to(seen[b][part[0]][k]))
			ok(most > part[1], "%s and %s, %s: %.3f m apart at the most" % [a, b, part[0], most])
			note("%s and %s, %s: %.0f mm apart at the most" % [a, b, part[0], most * 1000.0])
	# the flash and the bottle come from above, the smoke is swung up from below
	var back := {}
	for type: String in TYPES:
		var lowest := 9.0
		for p: Vector3 in (seen[type]["way"] as PackedVector3Array).slice(0, roundi(0.20 / STEP)):
			lowest = minf(lowest, p.y)
		back[type] = lowest
	ok(back["smoke"] < back["flash"] - 0.02, "the smoke dips before it goes: %s" % back)

func test_the_smoke_waits_in_one_hand() -> void:
	for type: String in TYPES:
		var last: Array = (BODY.CLIPS["throw" if type == "flash" else "throw_" + type]["prime"]["L"] as Array)[-1]
		eq(last[1], "l_away", type + ": the free hand ends out of the way")
		ok(last[0] <= 0.66, type + ": within the time of a throw")
	for calm: bool in [false, true]:
		_begin("merlin")
		GameConfig.reduce_motion = calm
		rig.hold_throw("smoke")
		_run(0.9)
		var ref := rig._pivot.transform * rig._nade.transform
		var sway := [0.0]
		_run(3.0, func() -> void:
			var free: Vector3 = rig._pivot.transform * rig._left.transform * HandRig.PALM
			ok(not _in_frame(free), "the free hand is out of the picture (%s)" % _on_screen(free))
			ok(rig._nade.visible and _in_frame(rig._pivot.transform * rig._nade.position), "the can is in it")
			sway[0] = maxf(sway[0], (rig._pivot.transform * rig._nade.transform).origin.distance_to(ref.origin) * 1000.0))
		if calm:
			ok(sway[0] < 0.6, "with less motion it is held still (%.2f mm)" % sway[0])
		else:
			between(sway[0], 0.8, 14.0, "its weight goes from side to side, millimetres")
		await _end()

func test_the_bottle_is_struck_lit_and_slops() -> void:
	for calm: bool in [false, true]:
		var what := "with less motion" if calm else "in full motion"
		var dos: Array = (BODY.CLIPS["throw_molly"]["prime"]["do"] as Array).map(func(e: Array) -> String: return e[1])
		for hook: String in ["strike", "catch", "snuff", "drop"]:
			ok(hook in dos, "the prime has its " + hook)
		_begin("shrike")
		GameConfig.reduce_motion = calm
		rig.hold_throw("molly")
		var peak := {"flare": 0.0, "tilt": 0.0, "churn": 0.0, "bent": 0.0}
		var look := func() -> void:
			peak["flare"] = maxf(peak["flare"], rig._fx.flare)
			peak["tilt"] = maxf(peak["tilt"], rig._slosh.value.length())
			peak["churn"] = maxf(peak["churn"], rig._churn)
			peak["bent"] = maxf(peak["bent"], rig._fx.draught.value.length())
		_run(0.36, look)
		ok(rig._nade.get_node("lighter").visible and rig._nade.find_child("RagFlame", true, false) == null, what + ": the lighter is up, the rag not yet lit")
		_run(0.30, look)
		ok(peak["flare"] > 0.5, "%s: the rag flares as it catches (%.2f)" % [what, peak["flare"]])
		ok(rig._nade.find_child("RagFlame", true, false) != null and rig._fx.rag_light() > 0.1, what + ": it burns, and lights the glove")
		ok(peak["tilt"] > 0.08 and peak["churn"] > 0.05, "%s: the fuel slops (%s)" % [what, peak])
		_run(3.0)
		ok(rig._churn < 0.1, "%s: and comes to rest (%.2f)" % [what, rig._churn])
		peak["bent"] = 0.0
		rig.release_throw(false)
		_run(0.19, look)
		ok(peak["bent"] > 0.01, "%s: the flame is left behind the swing (%.3f m)" % [what, peak["bent"]])
		await _end()

# ------------------------------------------------------------------ the exo

func _pose() -> Array:
	var p := rig._pivot.transform
	return [p.origin, p.basis.get_rotation_quaternion()]

## What it does while the body goes through `script`: [seconds, metres a second, on the ground, wall, slide, boost, falling at]
func _ride(id: String, script: Array) -> Dictionary:
	_begin(id)
	var out := {"far": 0.0, "step": 0.0, "turn": 0.0, "low": 0.0}
	var ref := _pose()
	var was := [ref]
	for part: Array in script:
		rig.game_vel = Vector3(0.0, part[6], -maxf(part[1], 0.01))
		_run(part[0], func() -> void:
			var now := _pose()
			out["far"] = maxf(out["far"], (now[0] as Vector3).distance_to(ref[0]))
			out["low"] = minf(out["low"], (now[0] as Vector3).y - (ref[0] as Vector3).y)
			out["step"] = maxf(out["step"], (now[0] as Vector3).distance_to(was[0][0]))
			out["turn"] = maxf(out["turn"], rad_to_deg((now[1] as Quaternion).angle_to(was[0][1])))
			was[0] = now, part[1], part[2], part[3], part[4], part[5])
	rig.game_vel = Vector3.ZERO
	_run(1.6)
	out["left"] = (_pose()[0] as Vector3).distance_to(ref[0])
	await _end()
	return out

func test_every_knock_ends_and_none_is_a_jump() -> void:
	for name: String in BODY.JOLTS:
		for letter: String in ["x", "y", "z", "p", "t", "r"]:
			var keys: Array = BODY.JOLTS[name].get(letter, [])
			if not keys.is_empty():
				ok(float(keys[0][1]) == 0.0 and float(keys[-1][1]) == 0.0 and float(keys[-1][0]) <= 1.0, "%s %s begins and ends at nothing" % [name, letter])
	var rides := {
		"boost": [[0.84, 5.0, false, 0.0, false, true, 3.0], [0.5, 5.0, false, 0.0, false, false, -3.0]],
		"wall-run": [[0.3, 6.0, false, 0.0, false, false, 2.0], [0.9, 8.5, false, 1.0, false, false, 0.0], [0.4, 8.5, false, 0.0, false, false, 4.0]],
		"slide": [[0.4, 7.0, true, 0.0, false, false, 0.0], [0.7, 9.0, true, 0.0, true, false, 0.0], [0.5, 5.0, true, 0.0, false, false, 0.0]],
		"landing": [[0.6, 4.0, false, 0.0, false, false, -14.0], [0.6, 4.0, true, 0.0, false, false, 0.0]]}
	for id: String in ["shrike", "peregrine"]:
		for ride: String in rides:
			var r: Dictionary = await _ride(id, rides[ride])
			ok(r["far"] > 0.008, "%s, %s: it is felt (%.3f m)" % [id, ride, r["far"]])
			ok(r["step"] < 0.028 and r["turn"] < 6.0, "%s, %s: no jump (%.4f m, %.2f degrees in one picture)" % [id, ride, r["step"], r["turn"]])
			ok(r["left"] < 0.004, "%s, %s: at rest again (%.4f m)" % [id, ride, r["left"]])
			note("%s, %s: %.0f mm at the most, %.1f mm and %.2f degrees from picture to picture" % [id, ride, r["far"] * 1000.0, r["step"] * 1000.0, r["turn"]])

func test_a_harder_landing_goes_deeper() -> void:
	var low: Array = []
	for fall: float in [-3.0, -8.0, -15.0]:
		var r: Dictionary = await _ride("merlin", [[0.5, 0.0, false, 0.0, false, false, fall], [0.6, 0.0, true, 0.0, false, false, 0.0]])
		low.append(-r["low"] * 1000.0)
	ok(low[0] < low[1] and low[1] < low[2], "millimetres it sinks from 3, 8 and 15 m/s: %s" % str(low))
	note("a landing at 3, 8 and 15 m/s sinks it by %s mm" % str(low))

# ------------------------------------------------------------------ as everybody else sees it

func test_others_see_which_throwable_it_is() -> void:
	OS.low_processor_usage_mode_sleep_usec = 1
	Avatar.movie_dt = DT
	var world := Node3D.new()
	tree.root.add_child(world)
	var ground := StaticBody3D.new()
	var cs := CollisionShape3D.new()
	cs.shape = BoxShape3D.new()
	(cs.shape as BoxShape3D).size = Vector3(100, 1, 100)
	cs.position.y = -0.5
	ground.add_child(cs)
	world.add_child(ground)
	var cam := Camera3D.new()
	cam.position = Vector3(3, 1.6, 6)
	world.add_child(cam)
	cam.current = true
	var bodies := {}
	for type: String in TYPES:
		var av := Avatar.create(world, type, "veto", "attack")
		av.position.x = bodies.size() * 3.0
		av.state.weapon_id = "shrike"
		bodies[type] = av
	var back := {}
	var out := {}
	var head := {}
	for i in 150:
		for type: String in TYPES:
			var av: Avatar = bodies[type]
			av.state.nade = type if i >= 40 and i < 100 else ""
			if i == 100:
				av.throw_grenade(type)
			av.apply(av.state)
		await tree.process_frame
		for type: String in TYPES:
			var av: Avatar = bodies[type]
			var hand: Vector3 = av._pose.rp[AvatarPose.HA_R] - av._pose.rp[AvatarPose.UA_R]
			if i == 39:
				head[type] = [av._pose.rp[AvatarPose.HEAD], 0.0]
			elif i > 39:
				head[type][1] = maxf(head[type][1], (av._pose.rp[AvatarPose.HEAD] as Vector3).distance_to(head[type][0]))
			if i == 106:
				back[type] = hand
			if i == 111:
				out[type] = hand
	ok(back["smoke"].y < -0.15 and back["flash"].y > 0.0 and back["molly"].y > 0.0, "the smoke goes back low, the others over the shoulder: %s" % back)
	for i in 3:
		var a: String = TYPES[i]
		var b: String = TYPES[(i + 1) % 3]
		ok((out[a] as Vector3).distance_to(out[b]) > 0.08, "%s and %s leave the hand in different places (%.2f m)" % [a, b, (out[a] as Vector3).distance_to(out[b])])
	for type: String in TYPES:
		ok(out[type].z > 0.25, type + ": out in front as it leaves (%.2f m)" % out[type].z)
		ok(head[type][1] < 0.12, "%s: the head stays where it is aimed at (%.3f m)" % [type, head[type][1]])
	note("from the shoulder, going back: %s; as it leaves: %s; the head moves by %s" % [back, out, head.values().map(func(h: Array) -> String: return "%.0f mm" % (h[1] * 1000.0))])
	Avatar.movie_dt = -1.0
	world.queue_free()
	await tree.process_frame
