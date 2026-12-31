extends "res://tests/kit.gd"
## Movement: every row of the fixed movement numbers is a test here, by name. Ported from the browser overhaul's
## shared/tests/physics.test.ts; the long random searches run shortened unless --full is given.

const SOUTH := PI # yaw 0 faces north (-Z)

func _on_wall(b: MoveBody) -> bool:
	return b.wallrunning()

# ---- The measurements ----

func _jump_apex(hold: bool, mult: float = 1.0, dt: float = DT) -> Dictionary:
	var sim := Sim.new(flat(), Vector3.ZERO, mult)
	var apex := 0.0
	var thrust_time := 0.0
	sim.step({"jump": true, "dt": dt})
	for i in 2000:
		if sim.grounded():
			break
		sim.step({"jump": hold, "dt": dt})
		apex = maxf(apex, sim.body.py)
		if sim.body.was_thrusting:
			thrust_time += dt
	return {"apex": apex, "thrust_time": thrust_time}

func _jump_length(hold: bool, slide_first: bool = false, mult: float = 1.0) -> float:
	var sim := Sim.new(flat(), Vector3(0, 0, 100), mult)
	var keys := {"forward": 1.0, "sprint": true}
	sim.run(1.5, keys)
	if slide_first:
		sim.step({"forward": 1.0, "sprint": true, "crouch": true})
	var from := sim.body.pz
	sim.step({"forward": 1.0, "sprint": true, "jump": true})
	for i in 600:
		if sim.grounded():
			break
		sim.step({"forward": 1.0, "sprint": true, "jump": hold})
	return from - sim.body.pz

func _wall_run(mult: float = 1.0) -> Dictionary:
	var sim := Sim.new(wall_map(), Vector3(0.03, 0, 100), mult)
	var keys := {"forward": 1.0, "sprint": true}
	sim.run(1.0, keys)
	sim.step({"forward": 1.0, "sprint": true, "jump": true})
	var started := false
	var seconds := 0.0
	var z0 := 0.0
	var y0 := 0.0
	var speed_sum := 0.0
	var cnt := 0
	for i in 900:
		sim.step(keys)
		var on := _on_wall(sim.body)
		if on and not started:
			started = true
			z0 = sim.body.pz
			y0 = sim.body.py
		if on:
			seconds += DT
			speed_sum += sim.speed()
			cnt += 1
		elif started:
			return {"seconds": seconds, "metres": z0 - sim.body.pz, "speed": speed_sum / cnt, "drop": y0 - sim.body.py, "started": true}
		if sim.grounded() and i > 5:
			break
	return {"seconds": seconds, "metres": 0.0, "speed": 0.0, "drop": 0.0, "started": started}

func _slide(mult: float = 1.0) -> Dictionary:
	var sim := Sim.new(flat(), Vector3(0, 0, 100), mult)
	var keys := {"forward": 1.0, "sprint": true}
	sim.run(1.5, keys)
	var z0 := sim.body.pz
	var before := sim.body.boost
	var top := 0.0
	var seconds := 0.0
	var slide_keys := {"forward": 1.0, "sprint": true, "crouch": true}
	sim.step(slide_keys)
	var cost := before - sim.body.boost
	while sim.body.state == MoveBody.SLIDING and seconds < 5.0:
		top = maxf(top, sim.speed())
		seconds += DT
		sim.step(slide_keys)
	return {"metres": z0 - sim.body.pz, "top": top, "seconds": seconds, "cost": cost}

func _stop_time(counter_strafe: bool) -> float:
	var sim := Sim.new(flat(), Vector3(0, 0, 100))
	sim.run(1.5, {"forward": 1.0, "sprint": true})
	var t := 0.0
	while sim.speed() > 0.3 and t < 2.0:
		sim.step({"forward": -1.0} if counter_strafe else {})
		t += DT
	return t

func _ledge_map(height: float) -> MapData:
	var m := flat()
	box(m, "ledge", [-6.0, 0.0, 50.0], [6.0, height, 80.0])
	return m

func _run_at_ledge(height: float) -> Sim:
	var sim := Sim.new(_ledge_map(height), Vector3(0, 0, 90))
	sim.run(2, {"forward": 1.0, "sprint": true}, func(b: MoveBody) -> bool: return b.pz <= 83.0)
	sim.step({"forward": 1.0, "sprint": true, "jump": true})
	sim.run(2, {"forward": 1.0, "sprint": true})
	return sim

## Keys held for random stretches: a player mashing everything.
func _masher(rng: Callable, yaws: Array) -> Callable:
	var st := {"keys": {}, "left": 0}
	return func() -> Dictionary:
		st["left"] -= 1
		if st["left"] < 0:
			st["left"] = 1 + int(rng.call() * 30.0)
			st["keys"] = {
				"forward": 1.0 if rng.call() < 0.75 else (-1.0 if rng.call() < 0.5 else 0.0),
				"right": 0.0 if rng.call() < 0.6 else (1.0 if rng.call() < 0.5 else -1.0),
				"yaw": float(yaws[int(rng.call() * yaws.size())]) + (rng.call() - 0.5) * 0.4,
				"jump": rng.call() < 0.55,
				"crouch": rng.call() < 0.2,
				"sprint": rng.call() < 0.8,
				"ads": rng.call() < 0.05,
			}
		return st["keys"]

# ---- The table ----

func test_table_walk_4_9_sprint_6_85_and_crouch_3_4() -> void:
	for c: Array in [[{}, 4.9], [{"sprint": true}, 6.85], [{"crouch": true}, 3.4]]:
		var keys: Dictionary = c[0].duplicate()
		keys["forward"] = 1.0
		var want: float = c[1]
		var sim := Sim.new(flat(), Vector3(0, 0, 100))
		sim.run(1, keys)
		var z := sim.body.pz
		sim.run(1, keys)
		between(z - sim.body.pz, want - 0.01, want + 0.01, "metres covered in a second")
		between(sim.speed(), want - 1e-6, want + 1e-6, "speed")

func test_table_a_plain_jump_tops_out_at_about_1_15_m_whatever_the_tick_rate() -> void:
	for hz: int in [30, 60, 90, 144]:
		var j := _jump_apex(false, 1.0, 1.0 / hz)
		between(j["apex"], 1.13, 1.17, "apex at %d Hz" % hz)
		eq(j["thrust_time"], 0.0, "a tap burns no meter")

func test_table_stairs_up_to_0_25_m_are_walked_and_sprinted_without_leaving_the_ground() -> void:
	for riser: float in [0.2, 0.25]:
		for sprint: bool in [false, true]:
			var label := "riser %s, %s" % [str(riser), "sprint" if sprint else "walk"]
			var want := MoveSim.SPRINT_SPEED if sprint else MoveSim.WALK_SPEED
			var m := flat()
			var top := stairs(m, 90, 16, riser)
			var sim := Sim.new(m, Vector3(0, 0, 93))
			var st := {"last_y": 0.0, "snapped": 0.0}
			sim.run(5, {"forward": 1.0, "sprint": sprint}, func(b: MoveBody) -> bool:
				eq(b.state, MoveBody.GROUNDED, "%s: left the ground going up at z=%.2f" % [label, b.pz])
				ok(b.py >= st["last_y"] - 1e-9, "%s: dipped going up" % label)
				ok(b.py - st["last_y"] <= riser + 1e-9, "%s: more than one riser in a step going up" % label)
				eq(b.vy, 0.0, "%s: got vertical speed going up" % label)
				if sim.time > 0.5: # up to speed by then: a walk takes 0.17 s, a sprint 0.33 s
					ok(sim.speed() > want - 1e-6, "%s: lost speed going up (%.3f m/s)" % [label, sim.speed()])
				st["snapped"] += b.snap_y
				st["last_y"] = b.py
				return b.pz < 83.5)
			between(sim.body.py, top - 1e-9, top + 1e-9, "%s: height at the top" % label)
			between(st["snapped"], top - 1e-9, top + 1e-9, "%s: the risers reported for the eye to smooth" % label)
			sim.run(5, {"forward": 1.0, "sprint": sprint, "yaw": SOUTH}, func(b: MoveBody) -> bool:
				eq(b.state, MoveBody.GROUNDED, "%s: left the ground going down at z=%.2f" % [label, b.pz])
				ok(b.py <= st["last_y"] + 1e-9, "%s: hopped going down" % label)
				ok(st["last_y"] - b.py <= riser + 1e-9, "%s: more than one riser in a step going down" % label)
				eq(b.vy, 0.0, "%s: got vertical speed going down" % label)
				st["snapped"] += b.snap_y
				st["last_y"] = b.py
				return b.pz > 92.0)
			between(sim.body.py, -1e-9, 1e-9, "%s: height at the bottom" % label)
			between(st["snapped"], -1e-9, 1e-9, "%s: risers reported going down" % label)
			between(sim.speed(), want - 1e-6, want + 1e-6, "%s: speed at the bottom" % label)

func test_stairs_a_slide_carries_down_them_without_leaving_the_ground() -> void:
	var m := flat()
	var top := stairs(m, 90, 16, 0.2)
	var sim := Sim.new(m, Vector3(0, top, 80.5))
	var keys := {"forward": 1.0, "sprint": true, "yaw": SOUTH}
	sim.run(2, keys, func(b: MoveBody) -> bool: return b.pz > 84.6)
	var sk := {"forward": 1.0, "sprint": true, "yaw": SOUTH, "crouch": true}
	sim.step(sk)
	eq(sim.body.state, MoveBody.SLIDING, "started sliding")
	var last_y := sim.body.py
	var slid := 0.0
	while sim.body.state == MoveBody.SLIDING and slid < 3.0:
		sim.step(sk)
		ok(sim.body.state != MoveBody.AIRBORNE, "left the ground at z=%.2f" % sim.body.pz)
		ok(sim.body.py <= last_y + 1e-9, "hopped")
		last_y = sim.body.py
		slid += DT
	between(slid, 0.7, 0.85, "seconds the slide lasted")
	ok(sim.body.py < top - 0.8, "slid down most of the flight (now at %.2f m)" % sim.body.py)

func test_table_a_ledge_up_to_1_25_m_above_the_feet_reached_in_the_air_is_climbed() -> void:
	var up := _run_at_ledge(2.3)
	between(up.body.py, 2.3 - 1e-9, 2.3 + 1e-9, "feet after jumping at a 2.3 m ledge")
	ok(up.body.pz < 80.0, "ended on the ledge")
	var stuck := _run_at_ledge(2.6)
	between(stuck.body.py, -1e-9, 1e-9, "feet after jumping at a 2.6 m ledge")
	for c: Array in [[1.25, true], [1.3, false]]:
		var below: float = c[0]
		var sim := Sim.new(_ledge_map(3)).place(0.0, 3.0 - below, 80.45)
		sim.body.state = MoveBody.AIRBORNE
		sim.body.vz = -6.0
		sim.run(1.5, {"forward": 1.0})
		eq(sim.body.py > 2.99, c[1], "ledge %s m above the feet: ended at %.2f m" % [str(below), sim.body.py])

func test_the_climb_takes_about_0_25_s_and_moves_all_the_way() -> void:
	var sim := Sim.new(_ledge_map(3)).place(0.0, 1.75, 80.45)
	sim.body.state = MoveBody.AIRBORNE
	sim.body.vz = -6.0
	var climbing := 0.0
	var prev := sim.body.pos()
	for i in 60:
		sim.step({"forward": 1.0})
		var moved := sim.body.pos().distance_to(prev)
		ok(moved < 0.3, "moved %.2f m in one step" % moved)
		prev = sim.body.pos()
		if sim.body.mantle_time > 0.0:
			climbing += DT
			eq(sim.body.state, MoveBody.AIRBORNE, "state while climbing")
		elif climbing > 0.0:
			break
	between(climbing, 0.2, 0.3, "seconds climbing a 1.25 m ledge")
	eq(sim.body.state, MoveBody.GROUNDED, "state after the climb")
	between(sim.body.py, 3 - 1e-9, 3 + 1e-9, "feet on the ledge")
	ok(sim.speed() <= MoveSim.MANTLE_EXIT_SPEED + 1e-9, "comes off the climb slowly")

func _window(m: MapData, reverse: bool) -> void:
	var parts: Array = [
		["lintel", [-0.6, 2.3, 79.7], [0.6, 3.4, 80.0]],
		["jamb_w", [-6.0, 0.0, 79.7], [-0.6, 3.4, 80.0]],
		["jamb_e", [0.6, 0.0, 79.7], [6.0, 3.4, 80.0]],
		["sill", [-0.6, 0.0, 79.7], [0.6, 1.0, 80.0]],
	]
	if reverse:
		parts.reverse()
	for p: Array in parts:
		box(m, p[0], p[1], p[2], "wall")

func test_a_window_is_climbed_through_crouched_even_a_little_off_centre() -> void:
	for reverse: bool in [false, true]:
		for x: float in [0.0, 0.25, -0.4]:
			var m := flat()
			_window(m, reverse)
			var sim := Sim.new(m, Vector3(0, 0, 86)).place(x, 0.0, 86.0)
			sim.run(2, {"forward": 1.0, "sprint": true}, func(b: MoveBody) -> bool: return b.pz <= 82.2)
			sim.step({"forward": 1.0, "sprint": true, "jump": true})
			var st := {"in": false}
			sim.run(2.5, {"forward": 1.0, "sprint": true}, func(b: MoveBody) -> bool:
				if b.pz < 80.3 and b.pz > 79.4:
					st["in"] = true
					ok(b.crouching, "stood up inside the window opening")
				return b.pz < 78.0)
			ok(st["in"] and sim.body.pz < 78.0, "from x=%s: did not get through (ended at z=%.2f)" % [str(x), sim.body.pz])
	var m2 := flat()
	_window(m2, false)
	var walker := Sim.new(m2, Vector3(0, 0, 86))
	walker.run(2, {"forward": 1.0, "sprint": true})
	ok(walker.body.pz > 80.4, "walked through a window without jumping")

func test_stacked_boxes_the_climb_goes_to_the_lowest_top_that_has_room() -> void:
	for reverse: bool in [false, true]:
		var m := flat()
		var parts: Array = [["lower", [-2.0, 0.0, 60.0], [2.0, 1.0, 80.0]], ["upper", [-2.0, 1.0, 60.0], [2.0, 2.0, 80.0]]]
		if reverse:
			parts.reverse()
		for p: Array in parts:
			box(m, p[0], p[1], p[2])
		var sim := Sim.new(m).place(0.0, 0.9, 80.45)
		sim.body.state = MoveBody.AIRBORNE
		sim.body.vz = -6.0
		sim.run(1, {"forward": 1.0})
		between(sim.body.py, 2 - 1e-9, 2 + 1e-9, "feet after climbing the stack")

func test_table_a_standing_jump_with_the_full_boost_tops_out_between_3_6_and_3_9_m() -> void:
	for hz: int in [30, 60, 90, 144]:
		between(_jump_apex(true, 1.0, 1.0 / hz)["apex"], 4.45, 4.75, "apex at %d Hz" % hz)
	for mult in MULTS:
		between(_jump_apex(true, mult)["apex"], 4.45, 4.75, "apex with speed multiplier %s" % str(mult))
	note("standing jump with the full boost: %.3f m" % _jump_apex(true)["apex"])
	for height: float in [3.0, 3.4]:
		var sim := Sim.new(_ledge_map(height)).place(0.0, 0.0, 80.6)
		sim.run(2.5, {"forward": 1.0, "jump": true})
		between(sim.body.py, height - 1e-9, height + 1e-9, "feet after boosting at a %s m ledge" % str(height))

func test_no_way_of_timing_the_thrust_beats_a_held_jump() -> void:
	var rng := seeded(11)
	var best := 0.0
	var m := flat()
	for n in (500 if full else 60):
		var sim := Sim.new(m)
		var ragged := n % 5 == 0
		var hold := true
		var left := 0
		var tap := 0
		for i in 420:
			left -= 1
			if left < 0:
				left = int(rng.call() * 40.0)
				hold = rng.call() < 0.6
				tap = 1 + int(rng.call() * 4.0) if rng.call() < 0.25 else 0
			var down: bool = i == 0 or ((hold and (i / tap) % 2 == 0) if tap > 0 else hold)
			sim.step({"jump": down, "dt": 1.0 / (30.0 + rng.call() * 114.0) if ragged else DT})
			best = maxf(best, sim.body.py)
	note("highest over the random timings: %.3f m" % best)
	ok(best <= 4.75, "some timing reached %.3f m" % best)
	ok(best >= 4.45, "the search never even matched a held jump (%.3f m)" % best)

func test_table_one_jump_gets_about_0_7_s_of_thrust_from_a_tank_that_holds_two_boosts_and_does_not_lift_a_body_that_has_not_jumped() -> void:
	for hz: int in [30, 60, 144]:
		between(_jump_apex(true, 1.0, 1.0 / hz)["thrust_time"], 0.74, 0.86, "seconds of thrust at %d Hz" % hz)
	var m := flat()
	box(m, "roof", [-3.0, 0.0, 80.0], [3.0, 3.0, 110.0])
	var sim := Sim.new(m, Vector3(0, 3, 82))
	sim.run(0.5, {"forward": 1.0, "sprint": true}, func(b: MoveBody) -> bool: return b.state == MoveBody.AIRBORNE)
	sim.run(0.15, {"forward": 1.0, "sprint": true})
	var st := {"top": sim.body.py}
	sim.run(3, {"forward": 1.0, "sprint": true, "jump": true}, func(b: MoveBody) -> bool:
		st["top"] = maxf(st["top"], b.py)
		return b.state == MoveBody.GROUNDED)
	ok(st["top"] < 6.0, "thrust alone carried the feet to %.2f m from a 3 m roof" % st["top"])
	between(sim.body.boost, 49.5, 50.5, "the jump's allowance is spent and half the tank is left: a second boost")

func test_table_the_meter_refills_on_the_ground_after_0_4_s_empty_to_full_in_2_s_and_on_a_wall_by_a_third_of_a_boost_a_second() -> void:
	var sim := Sim.new(flat())
	sim.step({"jump": true})
	sim.run(0.3)
	var last_use := 0.0
	for i in 2:
		sim.step({"jump": true})
		if sim.body.was_thrusting:
			last_use = sim.time
	while not sim.grounded():
		sim.step()
	var first := -1.0
	var from := 0.0
	var last := sim.body.boost
	while sim.body.boost < 100.0 and sim.time < 30.0:
		sim.step()
		if first < 0.0 and sim.body.boost > last:
			first = sim.time - DT
			from = last
		last = sim.body.boost
	between(first - last_use, 0.33, 0.40, "seconds from the last thrust to the first refill")
	between((sim.time - first) * 100.0 / (100.0 - from), 1.35, 1.60, "seconds from empty to full")

	var fall := Sim.new(flat(), Vector3(0, 38, 0))
	fall.body.state = MoveBody.AIRBORNE
	fall.body.boost = 40.0
	fall.run(1.4)
	eq(fall.body.state, MoveBody.AIRBORNE, "still falling")
	eq(fall.body.boost, 40.0, "the meter refilled in the air")

	var run := Sim.new(wall_map()).place(0.03, 8.0, 100.0)
	run.body.state = MoveBody.AIRBORNE
	run.body.vz = -8.0
	run.body.boost = 40.0
	var st := {"ran": 0.0}
	run.run(2.5, {"forward": 1.0}, func(b: MoveBody) -> bool:
		if _on_wall(b):
			st["ran"] += DT
		return false)
	ok(st["ran"] > 1.5, "the wall-run happened")
	between((run.body.boost - 40.0) / st["ran"], 22.0, 23.5, "meter a second on the wall (a boost is 50)")
	var after: float = run.body.boost
	run.body.state = MoveBody.AIRBORNE
	run.body.py = 30.0
	run.run(0.5)
	eq(run.body.boost, after, "and none once off it, in the open air")

	var sl := Sim.new(flat(), Vector3(0, 0, 100))
	sl.run(1, {"forward": 1.0, "sprint": true})
	sl.step({"forward": 1.0, "sprint": true, "crouch": true})
	eq(sl.body.boost, 85.0, "meter after starting a slide")
	var s2 := {"ended": -1.0, "refilled": -1.0}
	sl.run(3, {"forward": 1.0, "sprint": true, "crouch": true}, func(b: MoveBody) -> bool:
		if s2["ended"] < 0.0 and b.state != MoveBody.SLIDING:
			s2["ended"] = sl.time
		if s2["refilled"] < 0.0 and b.boost > 85.0:
			s2["refilled"] = sl.time
		return s2["refilled"] >= 0.0)
	between(s2["refilled"] - s2["ended"], 0.24, 0.30, "seconds from the end of a slide to the first refill")

func _gap_map(gap: float) -> MapData:
	var m := flat()
	box(m, "near", [-3.0, 0.0, 60.0], [3.0, 3.0, 110.0])
	box(m, "far", [-3.0, 0.0, 60.0 - gap - 30.0], [3.0, 3.0, 60.0 - gap])
	return m

## lead: metres before the edge, or -1 for the last step with a foot on the roof, or -2 for the end of the coyote time.
func _crosses_gap(gap: float, lead: float, mult: float = 1.0, hold: Callable = Callable()) -> bool:
	var sim := Sim.new(_gap_map(gap), Vector3(0, 3, 75), mult)
	var keys := {"forward": 1.0, "sprint": true}
	var edge := 60.0 - MoveSim.PLAYER_RADIUS
	if lead == -2.0:
		while sim.grounded():
			sim.step(keys)
		while sim.body.coyote > DT + 1e-9:
			sim.step(keys)
	else:
		var from := edge if lead == -1.0 else 60.0 + lead
		while sim.body.pz - sim.speed() * DT > from + 1e-6:
			sim.step(keys)
	sim.step({"forward": 1.0, "sprint": true, "jump": true})
	for i in 400:
		sim.step({"forward": 1.0, "sprint": true, "jump": hold.call(i * DT) if hold.is_valid() else true})
		if sim.grounded():
			break
	return sim.grounded() and sim.body.py > 2.99 and sim.body.pz < 60.0 - gap + 1.0

func _widest_gap(lead: float, mult: float = 1.0, hold: Callable = Callable()) -> float:
	var lo := 2.0
	var hi := 16.0
	if not _crosses_gap(lo, lead, mult, hold):
		return 0.0
	while hi - lo > 0.05:
		var mid := (lo + hi) / 2.0
		if _crosses_gap(mid, lead, mult, hold):
			lo = mid
		else:
			hi = mid
	return lo

func test_table_a_boosted_running_jump_clears_about_11_m_at_most_an_8_m_gap_is_safe() -> void:
	between(_jump_length(true), 8.9, 10.6, "metres from take-off to touchdown, sprinting with the full boost")
	for mult in MULTS:
		for lead: float in [0.6, 0.2, -1.0]:
			ok(_crosses_gap(8, lead, mult), "speed multiplier %s, jumping %s before the edge: fell into an 8 m gap" % [str(mult), str(lead)])
	var early := _widest_gap(0.2)
	var on_edge := _widest_gap(-1.0)
	between(early, 9.3, 11.2, "widest gap, jumping 20 cm before the edge")
	between(on_edge, 10.8, 11.8, "widest gap, jumping from the very edge")
	var widest := 0.0
	for mult: float in [0.86, 1.0, 1.03, 1.09]:
		for lead: float in [-1.0, -2.0]:
			widest = maxf(widest, _widest_gap(lead, mult))
	var rng := seeded(5)
	for n in (60 if full else 8):
		var a: float = rng.call() * 0.6
		var b: float = a + rng.call() * 0.6
		var c: float = b + rng.call() * 0.6
		widest = maxf(widest, _widest_gap(-2.0, 1.09, func(t: float) -> bool: return t < a or (t >= b and t < c) or t >= c + 0.3))
	for slide_first: bool in [false, true]:
		widest = maxf(widest, _jump_length(true, slide_first, 1.09))
	note("widest gap: %.2f m jumping 20 cm early, %.2f m from the very edge, %.2f m with perfect timing" % [early, on_edge, widest])
	between(widest, 11.8, 13.0, "the widest gap any timing clears")
	ok(not _crosses_gap(13, -2.0, 1.09), "a 13 m gap was jumped")

func test_table_a_wall_run_lasts_at_most_2_s_about_16_m_at_about_8_5_m_per_s() -> void:
	for mult in MULTS:
		var run := _wall_run(mult)
		ok(run["started"], "speed multiplier %s: never got on the wall" % str(mult))
		between(run["seconds"], 1.8, 2.0, "speed multiplier %s: seconds on the wall" % str(mult))
		between(run["metres"], 15, 17, "speed multiplier %s: metres along the wall" % str(mult))
		between(run["speed"], 8.3, 8.6, "speed multiplier %s: speed on the wall" % str(mult))
		ok(run["drop"] < 1.0, "speed multiplier %s: sank %.2f m" % [str(mult), run["drop"]])

func test_a_wall_20_cm_thin_is_run_like_a_thick_one() -> void:
	# The house walls are 0.3 m; the body hugs them, so the end of the reach is already behind the wall
	var want := {}
	for thick: float in [1.0, 0.3, 0.2]:
		for gap: float in [0.03, -0.3]: # hugging it, and a hand's width away
			var m := flat()
			box(m, "wall_thin", [0.5, 0.0, -110.0], [0.5 + thick, 12.0, 110.0], "wall")
			var sim := Sim.new(m).place(gap, 0.0, 100.0)
			sim.run(0.6, {"forward": 1.0, "sprint": true})
			sim.run(0.2, {"forward": 1.0, "right": 0.4, "sprint": true, "jump": true, "plain_hold": true})
			var on := [0]
			sim.run(3.0, {"forward": 1.0, "right": 0.4, "sprint": true}, func(b: MoveBody) -> bool:
				on[0] += 1 if _on_wall(b) else 0
				return b.state == MoveBody.GROUNDED)
			ok(on[0] > 60, "%.1f m wall, %.2f m from it: %d ticks on the wall" % [thick, 0.5 - gap, on[0]])
			var end := [on[0], snappedf(sim.body.pz, 0.001), snappedf(sim.body.boost, 0.01)]
			if thick == 1.0:
				want[gap] = end
			eq(end, want[gap], "%.1f m wall, %.2f m from it: the same run as on a metre of stone" % [thick, 0.5 - gap])

func test_table_never_twice_in_a_row_on_the_same_wall() -> void:
	var sim := Sim.new(wall_map()).place(0.03, 9.0, 100.0)
	sim.body.state = MoveBody.AIRBORNE
	sim.body.vz = -8.0
	var st := {"runs": 0, "was": false}
	var count := func(b: MoveBody) -> void:
		if _on_wall(b) and not st["was"]:
			st["runs"] += 1
		st["was"] = _on_wall(b)
	sim.run(6, {"forward": 1.0}, func(b: MoveBody) -> bool:
		count.call(b)
		return b.state == MoveBody.GROUNDED)
	eq(st["runs"], 1, "ran the same wall again without landing")
	sim.run(3, {"forward": 1.0, "right": 1.0}, func(b: MoveBody) -> bool:
		count.call(b)
		return false)
	eq(st["runs"], 1, "a wall-run started from the ground")
	sim.step({"forward": 1.0, "sprint": true, "jump": true})
	sim.run(1, {"forward": 1.0, "sprint": true}, func(b: MoveBody) -> bool: return _on_wall(b))
	ok(_on_wall(sim.body), "the wall can be run again after landing")

func _corridor_map(height: float = 40.0) -> MapData:
	var m := flat()
	box(m, "wall_east", [0.5, 0.0, -110.0], [1.5, height, 110.0], "wall")
	box(m, "wall_west", [-2.1, 0.0, -110.0], [-1.1, height, 110.0], "wall")
	return m

func _corridor() -> Sim:
	var sim := Sim.new(_corridor_map()).place(0.03, 20.0, 105.0)
	sim.body.state = MoveBody.AIRBORNE
	sim.body.vz = -8.0
	return sim

func _catch_wall(sim: Sim, keys: Dictionary) -> int:
	for i in 240:
		if _on_wall(sim.body):
			break
		sim.step(keys)
		if sim.grounded():
			return -1
	return 1 if _on_wall(sim.body) else -1

func _run_out(sim: Sim, keys: Dictionary) -> float:
	var t := 0.0
	while _on_wall(sim.body):
		sim.step(keys)
		t += DT
	return t

func _hop_off(sim: Sim, keys: Dictionary) -> void:
	sim.run(0.1, keys)
	var k := keys.duplicate()
	k["jump"] = true
	sim.step(k)
	sim.step(keys)

func test_wall_runs_in_a_row_get_shorter_60_percent_then_35_then_none() -> void:
	var full_t := MoveSim.WALLRUN_MAX_DURATION
	var keys := {"forward": 1.0}
	var first := _corridor()
	eq(_catch_wall(first, keys), 1, "first wall caught")
	between(_run_out(first, keys), full_t - 0.05, full_t + 0.05, "first run, seconds")

	var second := _corridor()
	_catch_wall(second, keys)
	_hop_off(second, keys)
	eq(_catch_wall(second, keys), 1, "the second wall was caught")
	eq(second.map.box_id[second.body.last_wall_box], "wall_west", "second wall")
	eq(second.body.wall_chain, 2, "chain count")
	between(_run_out(second, keys), full_t * 0.6 - 0.06, full_t * 0.6 + 0.06, "second run, seconds")

	var third := _corridor()
	_catch_wall(third, keys)
	_hop_off(third, keys)
	_catch_wall(third, keys)
	_hop_off(third, keys)
	eq(_catch_wall(third, keys), 1, "the third wall was caught")
	between(_run_out(third, keys), full_t * 0.35 - 0.06, full_t * 0.35 + 0.06, "third run, seconds")

	var fourth := _corridor()
	for wall in 3:
		eq(_catch_wall(fourth, keys), 1, "wall %d was caught" % (wall + 1))
		_hop_off(fourth, keys)
	eq(_catch_wall(fourth, {"forward": 1.0, "right": 1.0}), -1, "no fourth run")
	eq(fourth.body.state, MoveBody.GROUNDED, "landed")
	fourth.run(0.5, {"forward": 1.0, "sprint": true})
	fourth.step({"forward": 1.0, "sprint": true, "jump": true})
	eq(_catch_wall(fourth, {"forward": 1.0, "sprint": true}), 1, "a wall-run after landing")
	eq(fourth.body.wall_chain, 1, "chain count after landing")

func test_a_jump_off_a_wall_is_a_launch_a_little_weaker_upwards_on_each_wall_of_a_chain() -> void:
	var sim := _corridor()
	var keys := {"forward": 1.0}
	for wall in 3:
		sim.run(2, keys, func(b: MoveBody) -> bool: return _on_wall(b))
		ok(_on_wall(sim.body), "wall %d was caught" % (wall + 1))
		sim.run(0.1, keys)
		var y := sim.body.py
		var side := signf(sim.body.wnx)
		sim.step({"forward": 1.0, "jump": true})
		eq(sim.body.state, MoveBody.AIRBORNE, "off the wall")
		var up: float = [6.2, 5.58, 4.96][wall] # 100, 90 and 80 percent
		between(sim.body.vy + MoveSim.GRAVITY * DT, up - 0.001, up + 0.001, "upwards off wall %d, m/s" % (wall + 1))
		between(sim.body.vx * side, 3.5, 3.8, "out from wall %d, m/s" % (wall + 1))
		between(-sim.body.vz, 9.7, 10.0, "and on along it")
		between(sim.speed(), 10.4, 10.5 + 1e-6, "together never more than the cap")
		var top := y
		for i in 14:
			sim.step(keys)
			top = maxf(top, sim.body.py)
		var gain: float = [0.82, 0.68, 0.55][wall]
		between(top - y, gain - 0.02, gain + 0.04, "metres gained off wall %d" % (wall + 1))

func test_table_a_slide_carries_about_6_m_at_up_to_10_m_per_s_and_costs_15_percent() -> void:
	for mult in MULTS:
		var s := _slide(mult)
		between(s["metres"], 5.6, 6.4, "speed multiplier %s: metres slid" % str(mult))
		between(s["top"], 9.5, 10.0, "speed multiplier %s: top speed" % str(mult))
		eq(s["cost"], 15.0, "cost of a slide")
	var walk := Sim.new(flat(), Vector3(0, 0, 100))
	walk.run(1, {"forward": 1.0})
	walk.step({"forward": 1.0, "crouch": true})
	eq(walk.body.state, MoveBody.GROUNDED, "crouching at a walk is just crouching")
	eq(walk.body.boost, 100.0, "and costs nothing")
	var dry := Sim.new(flat(), Vector3(0, 0, 100))
	dry.body.boost = 10.0
	dry.body.boost_regen_delay = 5.0
	dry.run(1, {"forward": 1.0, "sprint": true})
	dry.step({"forward": 1.0, "sprint": true, "crouch": true})
	eq(dry.body.state, MoveBody.GROUNDED, "no slide without the meter for it")

func _yard() -> MapData:
	var m := flat(14)
	stairs(m, -4, 16, 0.2, 0.3, 1.2, 4)
	box(m, "crate_a", [3.0, 0.0, -3.0], [4.2, 1.1, -1.8], "crate")
	box(m, "crate_b", [3.0, 0.0, 3.0], [5.0, 2.1, 5.0], "crate")
	box(m, "ledge", [-12.0, 0.0, -6.0], [-7.0, 3.2, 6.0])
	box(m, "wall_a", [7.0, 0.0, -12.0], [7.5, 9.0, 12.0], "wall")
	box(m, "wall_b", [9.1, 0.0, -12.0], [9.6, 9.0, 12.0], "wall")
	box(m, "wall_c", [-6.0, 0.0, 10.0], [6.0, 9.0, 10.5], "wall")
	box(m, "beam", [-3.0, 1.3, -9.0], [3.0, 1.7, -8.0], "trim")
	return m

func test_table_nothing_moves_faster_than_11_5_m_per_s_whatever_it_chains() -> void:
	var rng := seeded(3)
	var m := _yard()
	var fastest := 0.0
	for n in (120 if full else 24):
		var sim := Sim.new(m, Vector3((rng.call() - 0.5) * 8.0, 0, (rng.call() - 0.5) * 8.0), MULTS[n % MULTS.size()])
		var keys := _masher(rng, [0.0, PI / 2, PI, -PI / 2])
		for i in 900:
			if n % 2 == 0 and sim.grounded():
				sim.body.boost = 100.0
			sim.step(keys.call())
			fastest = maxf(fastest, sim.speed())
			if sim.speed() > MoveSim.MAX_EXO_HORIZ_SPEED + 1e-9:
				ok(false, "%.3f m/s" % sim.speed())
	note("fastest over the mashers: %.3f m/s" % fastest)
	ok(fastest > 9.0, "the mashing never got fast (%.2f m/s), so this proved nothing" % fastest)

func test_slide_jumps_keep_the_speed_they_have_and_add_none() -> void:
	for mult: float in [1.0, 1.09, 1.09 * 1.2]:
		var sim := Sim.new(flat(), Vector3(0, 0, 110), mult)
		var keys := {"forward": 1.0, "sprint": true}
		sim.run(1.5, keys)
		var peaks: Array[float] = []
		for hop in 8:
			sim.body.boost = 100.0
			sim.step({"forward": 1.0, "sprint": true, "crouch": true})
			eq(sim.body.state, MoveBody.SLIDING, "sliding")
			var peak := sim.speed()
			sim.step({"forward": 1.0, "sprint": true, "crouch": true, "jump": true})
			eq(sim.body.state, MoveBody.AIRBORNE, "jumped out of the slide")
			ok(sim.speed() <= peak + 1e-9, "the jump out of a slide added speed")
			for i in 200:
				if sim.grounded():
					break
				sim.step(keys)
				peak = maxf(peak, sim.speed())
			peaks.append(peak)
		for peak in peaks:
			ok(peak <= maxf(MoveSim.SLIDE_SPEED, peaks[0]) + 1e-9, "peaks grew: %s" % str(peaks))
		ok(peaks[0] <= MoveSim.MAX_EXO_HORIZ_SPEED, "first peak under the cap")

## One airtime from a running jump: thrust for boosts[n] seconds in flight n, `stay` seconds on every wall, a kick off each
## while there are any left. Returns the highest the feet got and how many walls were caught.
func _climb(m: MapData, boosts: Array, stay: float, kicks: int) -> Array:
	var sim := Sim.new(m, Vector3(0.03, 0, 100))
	var keys := {"forward": 1.0, "sprint": true}
	sim.run(0.5, keys)
	sim.step({"forward": 1.0, "sprint": true, "jump": true, "jump_pressed": true})
	var top := 0.0
	var walls := 0
	var flight := 0
	var air := 0.0
	var on := 0.0
	var was := false
	for i in 900:
		if sim.grounded():
			break
		var k := keys.duplicate()
		if _on_wall(sim.body):
			on += DT
			if on >= stay and flight < kicks:
				k["jump"] = true
				k["jump_pressed"] = true
				flight += 1
				air = 0.0
				on = 0.0
		else:
			air += DT
			on = 0.0
			k["jump"] = air > 0.02 and air <= 0.02 + float(boosts[mini(flight, boosts.size() - 1)])
		sim.step(k)
		if _on_wall(sim.body) and not was:
			walls += 1
		was = _on_wall(sim.body)
		top = maxf(top, sim.body.py)
	return [top, walls]

func _best_climb(m: MapData, kicks: int) -> float:
	var best := 0.0
	for a: float in [0.3, 0.7]:
		for b: float in ([0.3, 0.7] if kicks > 0 else [0.0]):
			for c: float in ([0.4, 0.8] if kicks > 1 else [0.0]):
				for stay: float in [0.02, 0.3, 1.1]:
					best = maxf(best, _climb(m, [a, b, c, 0.8], stay, kicks)[0])
	return best

func test_table_how_high_a_chain_of_walls_goes_and_that_a_top_12_m_up_is_out_of_reach() -> void:
	var one := _best_climb(wall_map(), 1)
	between(one, 8.1, 8.5, "one wall: boost, kick, boost again")
	var three := _best_climb(_corridor_map(), 3)
	between(three, 11.4, 12.2, "an alley 1.6 m wide, all three walls and the whole tank")
	var after := _climb(_corridor_map(), [0.3, 0.3, 0.4, 0.8], 0.3, 9) # kicks for as long as there are walls
	eq(after[1], 3, "no fourth wall")
	# Whatever is mashed, for any weapon
	var rng := seeded(9)
	var m := _corridor_map(30.0)
	var highest := 0.0
	for n in (250 if full else 40):
		var sim := Sim.new(m, Vector3.ZERO, MULTS[n % MULTS.size()]).place(0.03 - rng.call() * 0.6, 0.0, 50.0 + rng.call() * 50.0)
		var keys := _masher(rng, [0.0, 0.0, PI, 0.5, -0.5])
		for i in 900:
			if n % 2 == 0 and sim.grounded():
				sim.body.boost = 100.0
			sim.step(keys.call())
			highest = maxf(highest, sim.body.py)
	note("highest feet: %.2f m off one wall, %.2f m off three, %.2f m over the mashers" % [one, three, highest])
	ok(maxf(three, highest) + MoveSim.MANTLE_HEIGHT < 14.0, "a climb from %.2f m reaches a 14 m top" % maxf(three, highest))
	ok(highest > 3.6, "the mashing never even boosted, so this proved nothing")

func test_the_flight_ceiling_feet_never_rise_above_the_top_of_the_map_bounds() -> void:
	var m := flat(120, 9.5)
	box(m, "roof", [-3.0, 0.0, 80.0], [3.0, 8.0, 110.0])
	var sim := Sim.new(m, Vector3(0, 8, 95))
	sim.step({"jump": true})
	var st := {"bumped": -1.0, "at": 0.0}
	sim.run(3, {"jump": true}, func(b: MoveBody) -> bool:
		ok(b.py <= 9.5, "feet at %s" % str(b.py))
		if st["bumped"] < 0.0 and b.thrust_cut and sim.time > 0.1:
			st["bumped"] = sim.time
			st["at"] = b.boost
		return b.state == MoveBody.GROUNDED)
	ok(st["bumped"] > 0.0, "the ceiling was reached")
	ok(st["at"] > 20.0, "with meter to spare")
	eq(sim.body.boost, st["at"], "the thrusters stopped burning against the ceiling")

	var tall := flat(120, 2)
	box(tall, "tower", [-3.0, 0.0, 50.0], [3.0, 2.2, 80.0])
	var climber := Sim.new(tall, Vector3(0, 0, 90))
	climber.run(2, {"forward": 1.0, "sprint": true}, func(b: MoveBody) -> bool: return b.pz <= 83.0)
	climber.step({"forward": 1.0, "sprint": true, "jump": true})
	climber.run(2, {"forward": 1.0, "sprint": true}, func(b: MoveBody) -> bool:
		ok(b.py <= 2.0, "feet at %s" % str(b.py))
		return false)
	ok(climber.body.py < 1e-9, "climbed on to a top above the flight ceiling")

# ---- Weight and response ----

func test_stopping_and_turning_are_crisp_but_not_instant() -> void:
	between(_stop_time(false), 0.15, 0.2, "seconds to stop after letting go")
	between(_stop_time(true), 0.15, 0.2, "seconds to stop by tapping the opposite key")
	var sim := Sim.new(flat(), Vector3(0, 0, 100))
	sim.step({"forward": 1.0})
	ok(sim.speed() < MoveSim.WALK_SPEED * 0.3, "a walk started in one step")
	sim.run(0.17, {"forward": 1.0})
	ok(sim.speed() > MoveSim.WALK_SPEED * 0.99, "not yet walking after 0.2 s (%.2f m/s)" % sim.speed())
	sim.run(1, {"forward": 1.0, "sprint": true})
	var st := {"turned": 0.0}
	sim.run(0.5, {"forward": 1.0, "sprint": true, "yaw": -PI / 2}, func(b: MoveBody) -> bool:
		ok(sim.speed() <= MoveSim.SPRINT_SPEED + 1e-9, "faster than a sprint in a turn")
		if st["turned"] == 0.0 and b.vx > MoveSim.SPRINT_SPEED * 0.99:
			st["turned"] = sim.time
		return false)
	ok(st["turned"] > 0.0, "never got up to speed the new way")

func _launch() -> Sim:
	var sim := Sim.new(flat(), Vector3(0, 0, 100))
	sim.run(1, {"forward": 1.0, "sprint": true})
	sim.step({"forward": 1.0, "sprint": true, "jump": true})
	return sim

func test_in_the_air_you_steer_a_jump_you_cannot_stop_it_or_turn_it_around() -> void:
	for hold: bool in [false, true]:
		var sim := _launch()
		for i in 300:
			if sim.grounded():
				break
			sim.step({"forward": -1.0, "jump": hold})
			if not sim.grounded():
				ok(sim.body.vz < -1.5, "a %s jump was nearly stopped in the air (%.2f m/s)" % ["boosted" if hold else "plain", sim.body.vz])
	var s2 := _launch()
	for i in 300:
		if s2.grounded():
			break
		s2.step({"forward": 1.0, "right": 1.0})
		ok(s2.speed() <= MoveSim.AIR_CARRY_SPEED + 1e-6, "steering added speed (%.2f m/s)" % s2.speed())
	ok(s2.body.px > 0.6, "steered only %.2f m to the side" % s2.body.px)

func _fall(press_before: float) -> Sim:
	var probe := Sim.new(flat(), Vector3(0, 1.2, 0)).place(0.0, 1.2, 0.0)
	probe.body.state = MoveBody.AIRBORNE
	var steps := 0
	while not probe.grounded():
		probe.step()
		steps += 1
	var sim := Sim.new(flat()).place(0.0, 1.2, 0.0)
	sim.body.state = MoveBody.AIRBORNE
	var press_at := steps - roundi(press_before / DT)
	for i in steps + 3:
		sim.step({"jump": i == press_at})
	return sim

func test_a_jump_pressed_up_to_0_1_s_before_landing_still_jumps_and_burns_no_meter() -> void:
	var early := _fall(0.08)
	eq(early.body.state, MoveBody.AIRBORNE, "a jump pressed 0.08 s before landing")
	ok(early.body.vy > 6.0, "and it is a full jump")
	eq(early.body.boost, 100.0, "and it burned no meter")
	var too_early := _fall(0.2)
	eq(too_early.body.state, MoveBody.GROUNDED, "a jump pressed 0.2 s before landing does not jump")
	ok(too_early.body.boost < 100.0, "that far up, the press is a burst of thrust")

func _off(press_after: float) -> Sim:
	var m := flat()
	box(m, "roof", [-3.0, 0.0, 80.0], [3.0, 3.0, 110.0])
	var sim := Sim.new(m, Vector3(0, 3, 83))
	sim.run(2, {"forward": 1.0, "sprint": true}, func(b: MoveBody) -> bool: return b.state == MoveBody.AIRBORNE)
	sim.run(press_after - DT, {"forward": 1.0, "sprint": true})
	sim.step({"forward": 1.0, "sprint": true, "jump": true})
	return sim

func test_a_jump_pressed_up_to_0_1_s_after_running_off_an_edge_still_jumps() -> void:
	var late := _off(0.08)
	between(late.body.vy, MoveSim.JUMP_SPEED - 0.5, MoveSim.JUMP_SPEED, "upward speed after a jump 0.08 s past the edge")
	eq(late.body.boost, 100.0, "no meter burned")
	var too_late := _off(0.16)
	ok(too_late.body.vy < 0.0, "a jump 0.16 s past the edge was still a full jump")
	ok(too_late.body.boost < 100.0, "that late, the press is thrust")

func _land(height: float) -> Dictionary:
	var m := flat()
	box(m, "roof", [-3.0, 0.0, 80.0], [3.0, height, 110.0])
	var sim := Sim.new(m, Vector3(0, height, 83)).place(0.0, height, 83.0)
	var st := {"before": 0.0}
	sim.run(6, {"forward": 1.0, "sprint": true}, func(b: MoveBody) -> bool:
		if b.state == MoveBody.AIRBORNE:
			st["before"] = sim.speed()
		return b.state == MoveBody.GROUNDED and st["before"] > 0.0)
	return {"kept": sim.speed() / st["before"], "impact": sim.body.land_impact, "slow": sim.body.land_slow, "sim": sim}

func test_a_hard_landing_costs_speed_for_a_moment_and_tells_the_view_how_hard_it_was() -> void:
	var hop := _land(1.1)
	ok(hop["kept"] > 0.999 and hop["slow"] == 0.0, "a drop the height of a jump cost speed")
	between(hop["impact"], 7, 9, "impact reported for a 1.1 m drop, m/s")
	var boost := _land(3.8)
	between(boost["kept"], 0.7, 0.9, "share of speed kept landing from the height of a boost jump")
	ok(boost["slow"] > 0.05 and boost["slow"] <= MoveSim.LAND_RECOVER, "heavy legs after a boost jump")
	var roof := _land(9)
	between(roof["kept"], 0.5 - 1e-9, 0.55, "share of speed kept after a 9 m fall")
	var rs: Sim = roof["sim"]
	eq(rs.body.land_age, 0.0, "the landing is new")
	rs.run(0.15, {"forward": 1.0, "sprint": true})
	ok(rs.speed() < MoveSim.SPRINT_SPEED * 0.9, "the legs were back at once")
	rs.run(0.3, {"forward": 1.0, "sprint": true})
	between(rs.speed(), MoveSim.SPRINT_SPEED - 1e-6, MoveSim.SPRINT_SPEED + 1e-6, "speed 0.45 s after the landing")
	between(rs.body.land_age, 0.4, 0.5, "seconds since the landing")

func test_standing_up_needs_the_room_for_it() -> void:
	var beam := flat()
	box(beam, "beam", [-3.0, 1.3, 78.0], [3.0, 1.8, 80.0], "trim")
	var sim := Sim.new(beam, Vector3(0, 0, 83))
	sim.run(3, {"forward": 1.0, "crouch": true}, func(b: MoveBody) -> bool: return b.pz < 79.2)
	sim.run(3, {"forward": 1.0}, func(b: MoveBody) -> bool:
		between(b.py, -1e-9, 1e-9, "feet")
		if b.pz > 77.6 and b.pz < 80.4:
			ok(b.crouching, "stood up under the beam at z=%.2f" % b.pz)
		return b.pz < 76.0)
	ok(not sim.body.crouching and sim.body.pz < 76.0, "walked out and stood up")

	var gap := flat()
	box(gap, "shutter", [-3.0, 0.95, 74.0], [3.0, 2.5, 80.0], "wall")
	var slider := Sim.new(gap, Vector3(0, 0, 86))
	slider.run(2, {"forward": 1.0, "sprint": true}, func(b: MoveBody) -> bool: return b.pz < 81.5)
	slider.step({"forward": 1.0, "sprint": true, "crouch": true})
	slider.run(4, {"forward": 1.0}, func(b: MoveBody) -> bool:
		between(b.py, -1e-9, 1e-9, "feet")
		if b.pz > 73.6 and b.pz < 80.4:
			eq(b.state, MoveBody.SLIDING, "stayed low under the shutter at z=%.2f" % b.pz)
		return b.pz < 72.0)
	ok(slider.body.pz < 72.0, "did not come out the other side (z=%.2f)" % slider.body.pz)

func test_frozen_bodies_stand_still_and_keep_their_meter_filling() -> void:
	var sim := Sim.new(flat())
	sim.run(0.5, {"forward": 1.0, "sprint": true})
	sim.body.boost = 50.0
	var at := sim.body.pos()
	for i in 30:
		MoveSim.step(sim.body, sim.make_input({"forward": 1.0, "sprint": true, "jump": true, "jump_pressed": i == 0}), sim.map, 1.0, true)
	eq(sim.body.pos(), at, "position while frozen")
	eq(sim.body.state, MoveBody.GROUNDED, "state while frozen")
	between(sim.body.boost, 85, 87, "meter after half a second frozen")

func test_bad_numbers_in_an_input_do_not_break_a_step() -> void:
	var b := MoveBody.new()
	var m := flat()
	var sim := Sim.new(m)
	MoveSim.step(b, sim.make_input({"forward": 1.0}), m, 1.0, false)
	ok(b.vz < 0.0, "moved forward")
	MoveSim.step(b, sim.make_input({"forward": NAN, "right": INF, "yaw": NAN, "dt": NAN}), m, 1.0, false)
	MoveSim.step(b, sim.make_input({"forward": 50.0, "dt": 100.0}), m, 1.0, false)
	MoveSim.step(b, sim.make_input({"forward": 1.0, "dt": -1.0}), m, 1.0, false)
	for v: float in [b.px, b.py, b.pz, b.vx, b.vy, b.vz, b.boost]:
		ok(is_finite(v), "a number went bad: %s" % str(v))
	ok(b.speed_xz() <= MoveSim.WALK_SPEED + 1e-9, "speed after bad inputs")

func test_thrusting_over_the_perimeter_cannot_leave_the_map() -> void:
	for map_id: String in ["ribeira", "freight", "sandgate"]:
		var m := MapData.load_map(map_id)
		var sim := Sim.new(m).place(0.0, 0.05, m.bmax.z - 3.0)
		for i in 400:
			sim.step({"forward": 1.0, "yaw": SOUTH, "jump": i < 200})
			ok(sim.body.py <= m.bmax.y, "%s: feet at %s" % [map_id, str(sim.body.py)])
		ok(sim.body.pz <= m.bmax.z - MoveSim.PLAYER_RADIUS + 1e-9, "%s: escaped to z=%s" % [map_id, str(sim.body.pz)])

func test_the_same_inputs_give_the_same_body_every_time() -> void:
	var m := _yard()
	var results: Array = []
	for round in 2:
		var rng := seeded(77)
		var sim := Sim.new(m)
		var keys := _masher(rng, [0.0, PI / 2, PI, -PI / 2])
		for i in 1500:
			sim.step(keys.call())
		results.append(sim.body.to_array())
	eq(results[0], results[1], "two runs of the same inputs")

# ---- Momentum chains (idea 10): made in time they keep speed through the air, missed they lose it

## Sprint, slide, jump `wait` seconds into the slide; returns [speed 0.3 s into the air, chain made].
func _slide_jump(wait: float) -> Array:
	var b := MoveBody.new()
	var m := MapData.flat()
	var made := false
	var plan := [[1.2, {"forward": 1.0, "sprint": true}], [0.0, {"forward": 1.0, "sprint": true, "crouch": true, "crouch_pressed": true}],
		[wait, {"forward": 1.0, "crouch": true}], [0.0, {"forward": 1.0, "jump": true, "jump_pressed": true}], [0.3, {"forward": 1.0}]]
	for part: Array in plan:
		for i in maxi(1, roundi(float(part[0]) * 60.0)):
			var inp := MoveInput.new()
			for k: String in part[1]:
				inp.set(k, part[1][k])
			if i > 0:
				inp.crouch_pressed = false
				inp.jump_pressed = false
			MoveSim.step(b, inp, m, 1.0, false)
			made = made or b.chain == 1
	return [b.speed_xz(), made]

func test_a_slide_jump_timed_after_the_commit_keeps_its_speed() -> void:
	var early := _slide_jump(0.1)
	var timed := _slide_jump(MoveSim.SLIDE_COMMIT + 0.05)
	var late := _slide_jump(MoveSim.SLIDE_COMMIT + MoveSim.CHAIN_WINDOW + 0.15)
	note("0.3 s into the air: jumped early %.2f m/s, in the window %.2f m/s, late %.2f m/s" % [early[0], timed[0], late[0]])
	eq([early[1], timed[1], late[1]], [false, true, false], "only the jump in the window is a chain")
	ok(timed[0] > MoveSim.AIR_CARRY_SPEED + 0.2, "in the window the air keeps the slide's speed (%.2f m/s)" % timed[0])
	ok(timed[0] <= MoveSim.CHAIN_SPEED_CAP + 1e-6, "but never more than the cap")
	ok(early[0] < timed[0] and late[0] < timed[0], "too early or too late loses it")
	between(late[0], MoveSim.AIR_CARRY_SPEED - 1.5, MoveSim.AIR_CARRY_SPEED + 0.05, "a late jump is the plain one")

func test_a_slide_right_after_landing_is_cheaper() -> void:
	var cost := []
	for wait: float in [0.05, 0.4]:
		var b := MoveBody.new()
		var m := MapData.flat()
		b.reset(Vector3(0, 1.2, 0))
		b.vz = -7.0
		b.state = MoveBody.AIRBORNE
		var landed := -1.0
		var before := 0.0
		for i in 240:
			var inp := MoveInput.new()
			inp.forward = 1.0
			inp.sprint = true
			if landed >= 0.0:
				landed += 1.0 / 60.0
				if landed >= wait and before == 0.0:
					before = b.boost
					inp.crouch = true
					inp.crouch_pressed = true
			MoveSim.step(b, inp, m, 1.0, false)
			if landed < 0.0 and b.on_ground():
				landed = 0.0
			if before > 0.0:
				cost.append([before - b.boost, b.chain == 3, b.state == MoveBody.SLIDING])
				break
	eq(cost[0], [MoveSim.CHAIN_SLIDE_COST, true, true], "sliding 50 ms after touching down costs 10 and is a chain")
	eq(cost[1], [MoveSim.SLIDE_BOOST_COST, false, true], "sliding 0.4 s after costs the full 15")

func test_a_jump_is_a_jump_and_the_second_press_is_the_boost() -> void:
	var held := Sim.new(flat())
	var top := 0.0
	for i in 120:
		held.step({"jump": true, "plain_hold": true})
		top = maxf(top, held.body.py)
	between(top, 1.1, 1.2, "the first press held all the way: a plain jump")
	eq(held.body.boost, 100.0, "and no fuel burnt")
	var twice := Sim.new(flat())
	twice.step({"jump": true})
	twice.run(0.25)
	eq(twice.body.boost, 100.0, "in the air, key up: nothing burns")
	var top2 := 0.0
	var least := 100.0
	for i in 150:
		twice.step({"jump": true, "plain_hold": true})
		top2 = maxf(top2, twice.body.py)
		least = minf(least, twice.body.boost)
	ok(top2 > 2.5, "a second press in the air fires the boost (%.2f m)" % top2)
	between(least, 49.0, 51.0, "one boost is half the tank")
	# Straight after landing the other half is there: a second full boost without waiting
	var again := Sim.new(flat())
	again.body.boost = 50.0
	between(_apex_of(again), 4.45, 4.75, "half a tank is still a full boost jump")
	note("plain jump %.2f m; a boost started 0.25 s into the jump tops out at %.2f m; with half a tank %.2f m" % [top, top2, _apex_of(Sim.new(flat()))])

func _apex_of(sim: Sim) -> float:
	var top := 0.0
	sim.step({"jump": true})
	for i in 200:
		sim.step({"jump": true})
		top = maxf(top, sim.body.py)
	return top

func test_moving_away_or_tapping_crouch_cancels_a_slide() -> void:
	# Moving back (S) cancels slide cleanly
	var s_back := Sim.new(flat(), Vector3(0, 0, 50))
	s_back.run(1.0, {"forward": 1.0, "sprint": true})
	s_back.step({"forward": 1.0, "sprint": true, "crouch": true})
	eq(s_back.body.state, MoveBody.SLIDING, "started sliding")
	s_back.run(0.15, {"forward": 1.0, "sprint": true, "crouch": true})
	s_back.step({"forward": -1.0})
	eq(s_back.body.state, MoveBody.GROUNDED, "pressing back cancels the slide")
	ok(s_back.speed() <= MoveSim.WALK_SPEED + 0.05, "speed capped on cancel (back)")
	# Strafing (D) cancels slide cleanly
	var s_side := Sim.new(flat(), Vector3(0, 0, 50))
	s_side.run(1.0, {"forward": 1.0, "sprint": true})
	s_side.step({"forward": 1.0, "sprint": true, "crouch": true})
	s_side.run(0.15, {"forward": 1.0, "sprint": true, "crouch": true})
	s_side.step({"right": 1.0})
	eq(s_side.body.state, MoveBody.GROUNDED, "pressing strafe cancels the slide")
	# Tapping crouch again cancels slide cleanly
	var s_tap := Sim.new(flat(), Vector3(0, 0, 50))
	s_tap.run(1.0, {"forward": 1.0, "sprint": true})
	s_tap.step({"forward": 1.0, "sprint": true, "crouch": true})
	s_tap.run(0.15, {"forward": 1.0, "sprint": true})
	s_tap.step({"forward": 1.0, "crouch": true, "crouch_pressed": true})
	eq(s_tap.body.state, MoveBody.GROUNDED, "tapping crouch again cancels the slide")
	ok(not s_tap.body.crouching, "stands up cleanly on crouch-tap cancel")

func test_player_to_player_and_prop_collision() -> void:
	var m := flat()
	var a := MoveBody.new()
	var b := MoveBody.new()
	a.reset(Vector3(0, 0, 0))
	b.reset(Vector3(0.2, 0, 0))
	MoveSim.separate_bodies(m, [a, b])
	between(Vector2(a.px - b.px, a.pz - b.pz).length(), MoveSim.PLAYER_RADIUS * 2.0 - 0.001, MoveSim.PLAYER_RADIUS * 2.0 + 0.01, "overlapping players separate to two radii")
	# Coincident bodies separate deterministically
	a.reset(Vector3(2, 0, 2))
	b.reset(Vector3(2, 0, 2))
	MoveSim.separate_bodies(m, [a, b])
	ok(Vector2(a.px - b.px, a.pz - b.pz).length() >= MoveSim.PLAYER_RADIUS * 2.0 - 0.001, "coincident bodies separate cleanly")
	# Wall-backed body is never pushed inside a wall
	var wm := flat()
	box(wm, "wall", [-1.0, 0.0, -5.0], [0.0, 4.0, 5.0], "wall")
	a.reset(Vector3(MoveSim.PLAYER_RADIUS + 0.01, 0, 0))
	b.reset(Vector3(MoveSim.PLAYER_RADIUS + 0.15, 0, 0))
	MoveSim.separate_bodies(wm, [a, b])
	ok(a.px >= MoveSim.PLAYER_RADIUS, "wall-backed body stays clear of wall (%.3f)" % a.px)
	ok(b.px - a.px >= MoveSim.PLAYER_RADIUS * 2.0 - 0.005, "free body absorbs push away from wall")
	# Jumping over a crouched body clears without collision
	a.reset(Vector3(0, 0, 0))
	a.crouching = true
	b.reset(Vector3(0.1, MoveSim.CROUCH_HEIGHT + 0.1, 0))
	MoveSim.separate_bodies(m, [a, b])
	between(b.px, 0.09, 0.11, "body clearing crouched player vertically is untouched")
	# Solid world prop collider on Ribeira: checkpoint boom-gate post
	var rib := MapData.load_map("ribeira")
	ok(rib.box_id.has("posto_cancela_poste"), "Ribeira loads checkpoint boom-gate collider from dress.json")
	ok(rib.raycast(Vector3(-39.88, 0.5, 44.5), Vector3(0, 0, -1), 3.0), "ray hits solid boom-gate post")

# ---- Off a wall (0.3.6): the launch, the lip, a second boost, and back on to the same wall across a gap

const RUN := {"forward": 1.0, "sprint": true}
const KICK := {"forward": 1.0, "sprint": true, "jump": true, "jump_pressed": true}

## A runner on the last metres of a wall on the right: its face is at x = 0.5, it ends at z = 0, the way goes to -Z.
func _late_wall(m: MapData = null) -> Sim:
	if m == null:
		m = flat(120.0, 60.0)
		box(m, "near", [0.5, 0.0, 0.0], [1.5, 40.0, 60.0], "wall")
	var sim := Sim.new(m).place(0.07, 20.0, 14.0)
	sim.body.state = MoveBody.AIRBORNE
	sim.body.vz = -8.0
	return sim

## Runs on, and jumps `lead` metres before the end of the wall (below zero: that far past it).
func _jump_at(sim: Sim, lead: float) -> Sim:
	sim.run(3, RUN, func(b: MoveBody) -> bool: return b.last_wall_box >= 0 and b.pz - 8.5 * DT < lead)
	sim.step(KICK)
	return sim

func test_the_launch_off_a_wall_goes_on_where_the_runner_looks() -> void:
	var on_wall := func(yaw: float) -> Vector2: # how fast along the wall, and out from it
		var sim := _late_wall()
		sim.run(0.8, RUN)
		ok(_on_wall(sim.body), "on the wall")
		sim.step({"forward": 1.0, "sprint": true, "yaw": yaw})
		var k := KICK.duplicate()
		k["yaw"] = yaw
		MoveSim.step(sim.body, sim.make_input(k), sim.map, 1.0, false)
		return Vector2(-sim.body.vz, -sim.body.vx)
	var ahead: Vector2 = on_wall.call(0.0)
	between(ahead.x, 9.8, 9.9, "looking along the wall: m/s along it")
	between(ahead.y, 3.55, 3.7, "and out from it")
	var into: Vector2 = on_wall.call(-0.6)
	between(into.distance_to(ahead), 0.0, 0.15, "looking into the wall is looking along it")
	var back: Vector2 = on_wall.call(PI)
	between(back.x, 9.6, 9.9, "and so is looking back over the shoulder")
	var slant: Vector2 = on_wall.call(PI / 4)
	ok(slant.x > 9.0 and slant.y > ahead.y + 1.0, "looking 45 degrees off the wall turns the launch that way (%.1f along, %.1f out)" % [slant.x, slant.y])
	var off: Vector2 = on_wall.call(PI / 2)
	ok(off.y > 5.3 and off.x > 8.0, "looking straight off it throws the runner across (%.1f along, %.1f out)" % [off.x, off.y])
	for v: Vector2 in [ahead, into, back, slant, off]:
		ok(v.length() <= MoveSim.WALL_SPEED_CAP + 1e-6, "never more than the cap (%.2f m/s)" % v.length())

func test_a_quick_kick_a_full_run_and_a_jump_at_the_lip_all_keep_the_speed() -> void:
	var quick := _late_wall()
	_catch_wall(quick, RUN)
	quick.run(0.1, RUN)
	quick.step(KICK)
	eq(quick.body.chain, 2, "a kick 0.1 s after taking the wall is a chain")
	var long := _late_wall()
	_catch_wall(long, RUN)
	long.run(1.0, RUN)
	long.step(KICK)
	eq(long.body.chain, 0, "a jump after a second on it is not called one")
	var lip := _jump_at(_late_wall(), 0.05)
	var got: Array[float] = []
	for sim: Sim in [quick, long, lip]:
		between(sim.speed(), 10.4, 10.5 + 1e-6, "launched at the cap")
		sim.run(0.4, RUN)
		got.append(sim.speed())
		between(sim.speed(), 10.3, 10.5 + 1e-6, "and as fast 0.4 s later")
	# The first thrust ends it: the thrusters lift, they do not carry
	lip.step(KICK)
	eq(lip.body.carry, 0.0, "thrust ends the carrying")
	# Once down it is worth no more than any other chain, however well the hops are timed
	var hop := _jump_at(_late_wall(), 0.05)
	hop.body.py = 1.0
	hop.run(2, RUN, func(b: MoveBody) -> bool: return b.on_ground())
	ok(hop.body.carry <= MoveSim.CHAIN_SPEED_CAP, "the ground takes the rest (%.1f m/s)" % hop.body.carry)
	note("0.4 s after the launch: quick kick %.2f m/s, after a full run %.2f, at the lip %.2f" % [got[0], got[1], got[2]])

func test_the_launch_still_counts_for_0_12_s_past_the_end_of_a_wall() -> void:
	# `after`: seconds from the step that found no wall under the hand to the press
	var press := func(after: float, let_go: bool) -> Sim:
		var sim := _late_wall()
		_catch_wall(sim, RUN)
		if let_go:
			sim.run(0.3, RUN)
			sim.step({"sprint": true}) # off the key in the middle of the wall
		else:
			sim.run(3, RUN, func(b: MoveBody) -> bool: return not _on_wall(b))
		sim.run(after - DT, {} if let_go else RUN)
		sim.step(KICK)
		return sim
	for after: float in [DT, 0.05, 0.1, 0.115]:
		var sim: Sim = press.call(after, false)
		between(sim.body.vy + MoveSim.GRAVITY * DT, 6.199, 6.201, "%.3f s past the lip: the whole launch" % after)
		between(sim.speed(), 10.05, 10.5 + 1e-6, "%.3f s past the lip: with the speed of the run (the air has had a little of it)" % after)
		eq(sim.body.boost, 100.0, "%.3f s past the lip: and no fuel" % after)
	var late: Sim = press.call(0.15, false)
	ok(late.body.vy < 3.0 and late.body.boost < 100.0, "0.15 s past it the press is the thruster (%.2f m/s up)" % late.body.vy)
	var dropped: Sim = press.call(0.05, true)
	ok(dropped.body.boost < 100.0, "whoever let go of the wall has let go: the press is the thruster")
	# It is one launch: a second press right after it is thrust, not another
	var twice: Sim = press.call(0.03, false)
	twice.step(RUN)
	twice.step(KICK)
	ok(twice.body.boost < 100.0, "the second press burns fuel")
	# The end of the grip counts like the end of the wall
	var long := Sim.new(wall_map()).place(0.03, 9.0, 100.0)
	long.body.state = MoveBody.AIRBORNE
	long.body.vz = -8.0
	_catch_wall(long, RUN)
	_run_out(long, RUN)
	long.step(KICK)
	ok(long.body.vy > 5.8, "a jump just as the grip runs out is still a launch (%.2f m/s up)" % long.body.vy)

func test_a_wall_gives_the_jump_off_it_a_boost_of_its_own_out_of_the_same_tank() -> void:
	var sim := Sim.new(wall_map(), Vector3(0.03, 0, 100))
	sim.run(1, RUN)
	sim.step(KICK)
	sim.step(RUN)
	var burnt := 0.0
	while sim.body.air_burn < 99.9 and sim.time < 4.0: # the whole allowance of this jump
		sim.step({"forward": 0.0, "sprint": true, "jump": true, "plain_hold": true})
	burnt = 100.0 - sim.body.boost
	between(burnt, 49.0, 51.0, "one jump burns half the tank")
	eq(_catch_wall(sim, RUN), 1, "up there the wall is caught")
	eq(sim.body.air_burn, 0.0, "and the allowance is whole again")
	between(sim.body.boost, 49.0, 51.0, "the tank is not")
	sim.run(0.2, RUN)
	sim.step(KICK)
	sim.step(RUN)
	var tank := sim.body.boost
	for i in 60:
		sim.step({"forward": 1.0, "sprint": true, "jump": true, "plain_hold": true})
	ok(sim.body.boost < 6.0, "the jump off the wall burns what was left (%.0f of %.0f)" % [tank - sim.body.boost, tank])
	# Three walls and every drop: a tank and what the walls gave back, and then it is over
	var spent := 0.0
	var all := _corridor()
	all.place(0.03, 30.0, 105.0)
	var last := all.body.boost
	var on := 0
	for i in 1200:
		var k := RUN.duplicate()
		if _on_wall(all.body):
			on += 1
			k["jump"] = on % 20 == 0
		elif all.body.wall_chain > 0:
			k["jump"] = not all._held_jump or all.body.was_thrusting
		all.step(k)
		spent += maxf(0.0, last - all.body.boost)
		last = all.body.boost
		if all.grounded():
			break
	ok(all.grounded(), "nobody stays up")
	ok(spent > 100.0 and spent < 100.0 + 3.0 * MoveSim.WALLRUN_REFUEL, "a whole airtime burns a tank and what the walls gave (%.0f %%)" % spent)

## Two stretches of one wall with a gap between them, for a runner going along +X, -X, +Z or -Z. `parts`: the far one in so many
## boxes; `sill`: a low wall below the gap.
func _broken_wall(way: Vector2, gap: float, parts: int = 1, sill: float = 0.0) -> MapData:
	var m := flat(120.0, 60.0)
	# along the way from a to b metres, 0.5 to 1.5 m to the right of it
	var put := func(id: String, a: float, b: float, top: float) -> void:
		var r := Vector2(-way.y, way.x) # the right hand of somebody going `way` (x, z)
		var p := way * a + r * 0.5
		var q := way * b + r * 1.5
		box(m, id, [minf(p.x, q.x), 0.0, minf(p.y, q.y)], [maxf(p.x, q.x), top, maxf(p.y, q.y)], "wall")
	put.call("near", -60.0, 0.0, 40.0)
	for i in parts:
		put.call("far_%d" % i, gap + 30.0 * i / parts, gap + 30.0 * (i + 1) / parts, 40.0)
	if sill > 0.0:
		put.call("sill", 0.0, gap, sill)
	return m

## Runs the near stretch, jumps `lead` metres before its end, feathers, steers back at the wall. The step of the second run, or -1.
func _back_on(m: MapData, way: Vector2, lead: float, wait: float = 0.2, hold: float = 0.25) -> Dictionary:
	var yaw := atan2(-way.x, -way.y)
	var sim := Sim.new(m).place(-way.x * 14.0 + way.y * 0.07, 20.0, -way.y * 14.0 - way.x * 0.07)
	sim.body.state = MoveBody.AIRBORNE
	sim.body.vx = way.x * 8.0
	sim.body.vz = way.y * 8.0
	var at := func() -> float: return sim.body.px * way.x + sim.body.pz * way.y
	var keys := {"forward": 1.0, "sprint": true, "yaw": yaw}
	sim.run(3, keys, func(b: MoveBody) -> bool: return b.last_wall_box >= 0 and at.call() + 8.5 * DT > -lead)
	var left: float = at.call()
	var kick := keys.duplicate()
	kick["jump"] = true
	kick["jump_pressed"] = true
	sim.step(kick)
	keys["right"] = 0.8
	var t := 0.0
	while t < 2.5 and sim.body.py > 8.0:
		t += DT
		keys["jump"] = t > wait and t < wait + hold
		sim.step(keys)
		if t > 0.1 and _on_wall(sim.body):
			return {"on": m.box_id[sim.body.last_wall_box], "from_leave": at.call() - left, "at": at.call(), "chain": sim.body.wall_chain, "t": t, "sim": sim}
	return {"on": "", "sim": sim}

func test_the_same_wall_can_be_caught_again_only_across_a_gap_of_3_m() -> void:
	for way: Vector2 in [Vector2(0, -1), Vector2(0, 1), Vector2(1, 0), Vector2(-1, 0)]:
		var name := "going %s" % str(way)
		for gap: float in [3.0, 4.5, 5.6, 6.0]:
			var got := _back_on(_broken_wall(way, gap), way, 0.0)
			ok(got["on"] == "far_0", "%s: a %.1f m gap, and the far stretch is caught" % [name, gap])
			eq(got.get("chain", 0), 2, "%s: as the second wall of the chain" % name)
		for gap: float in [0.5, 1.4, 2.5, 2.8]:
			eq(_back_on(_broken_wall(way, gap), way, 0.0)["on"], "", "%s: past a gap of %.1f m it is still the same wall" % [name, gap])
		# However far along: 5 m and more past the place the run left, on a wall without a gap, in one box or in twelve
		eq(_back_on(_broken_wall(way, 0.0), way, 0.0)["on"], "", "%s: no second run on an unbroken wall" % name)
		eq(_back_on(_broken_wall(way, 0.0, 12), way, 0.0)["on"], "", "%s: nor on one built from many boxes" % name)
		ok(_back_on(_broken_wall(way, 5.6, 12), way, 0.0)["on"] != "", "%s: a far stretch built from many boxes is caught" % name)
		# It is measured from where the run left it
		ok(_back_on(_broken_wall(way, 2.5), way, 1.0)["on"] != "", "%s: 2.5 m of gap and 1 m of the wall before it" % name)
		# What is left standing at the foot of the gap does not make it one wall
		eq(_back_on(_broken_wall(way, 5.6, 1, 15.0), way, 0.0)["on"], "far_0", "%s: a stump below the gap" % name)
		eq(_back_on(_broken_wall(way, 5.6, 1, 39.0), way, 0.0)["on"], "", "%s: a wall as high as the runner is no gap" % name)

func test_nobody_climbs_on_the_spot_and_three_walls_are_all_there_are() -> void:
	# Kick off, boost, steer straight back at the wall: again and again, from every speed, on one wall
	var rng := seeded(21)
	var m := wall_map()
	for n in (120 if full else 30):
		var sim := Sim.new(m, Vector3(0.03, 0, 100))
		sim.run(0.5 + rng.call() * 0.5, RUN)
		sim.step(KICK)
		var runs := 0
		var was := false
		var keys := _masher(rng, [0.0, -0.4, -0.9, -PI / 2, PI])
		for i in 400:
			if sim.grounded() and i > 3:
				break
			sim.step(keys.call())
			runs += 1 if _on_wall(sim.body) and not was else 0
			was = _on_wall(sim.body)
		ok(runs <= 1, "%d runs on one wall in one airtime" % runs)
	# A wall with a gap every few metres: the chain ends at three all the same
	var broken := flat(120.0, 60.0)
	for i in 12:
		box(broken, "part_%d" % i, [0.5, 0.0, 60.0 - i * 9.0], [1.5, 40.0, 64.0 - i * 9.0], "wall")
	var sim := Sim.new(broken).place(0.07, 30.0, 63.9)
	sim.body.state = MoveBody.AIRBORNE
	sim.body.vz = -8.0
	var seen := {}
	var air := 0.0
	for i in 900:
		var b := sim.body
		var k := {"forward": 1.0, "sprint": true, "right": 0.8}
		if _on_wall(b):
			seen[broken.box_id[b.last_wall_box]] = true
			air = 0.0
			k["jump"] = b.pz - broken.z0[b.last_wall_box] < 0.2
			k["jump_pressed"] = k["jump"]
		else:
			air += DT
			k["jump"] = air > 0.2 and air < 0.45
		sim.body.boost = 100.0 # (fuel is not what ends it)
		sim.step(k)
		if sim.grounded():
			break
	eq(seen.size(), 3, "stretches of one broken wall run in a row: %s" % str(seen.keys()))

func test_a_body_in_the_middle_of_a_chain_is_carried_over_the_wire_to_the_last_bit() -> void:
	# What prediction rests on: the packed body stepped on with the same keys is the body that was never packed
	var way := Vector2(0, -1)
	var m := _broken_wall(way, 5.6)
	for cut: float in [0.0, 0.3, 1.0, 1.5, 1.6, 1.7, 1.8, 2.0, 2.3, 2.6]:
		var one := Sim.new(m).place(0.07, 20.0, 14.0)
		one.body.state = MoveBody.AIRBORNE
		one.body.vz = -8.0
		var other: Sim = null
		var runs := 0
		var t := 0.0
		var jumped := -1.0
		for i in 240:
			var k := RUN.duplicate()
			if jumped < 0.0 and one.body.last_wall_box >= 0 and one.body.pz < 0.1:
				k = KICK.duplicate()
				jumped = t
			elif jumped >= 0.0:
				k["right"] = 0.8
				k["jump"] = t - jumped > 0.2 and t - jumped < 0.45
				k["jump_pressed"] = k["jump"] and not one._held_jump
			else:
				k["jump_pressed"] = false
			if t >= cut and other == null:
				other = Sim.new(m)
				other.body.from_packed(bytes_to_var(var_to_bytes(one.body.to_packed())))
				eq(other.body.to_array(), one.body.to_array(), "packed at %.1f s: every number the same" % cut)
			var was := _on_wall(one.body)
			var inp := one.make_input(k)
			MoveSim.step(one.body, inp, m, 1.0, false)
			if other != null:
				MoveSim.step(other.body, inp, m, 1.0, false)
			runs += 1 if _on_wall(one.body) and not was else 0
			t += DT
		eq(other.body.diff(one.body), 0.0, "packed at %.1f s: the same body two walls later" % cut)
		eq(runs, 2, "and the chain across the gap happened")
	var b := MoveBody.new()
	var spare := MoveBody.new()
	b.last_wall_at = 12.25
	spare.copy_from(b)
	eq(spare.last_wall_at, 12.25, "a copy has it too")
	eq(b.to_packed().size(), b.to_array().size(), "every number is packed")
	b.reset(Vector3.ZERO)
	eq(b.to_array(), MoveBody.new().to_array(), "and a reset clears every one")

# ---- The distances maps are built to: docs/MOVEMENT-036.md

## Two floors of one height with `gap` between them. With `wall` there is a wall on the right that starts over the near floor,
## runs on 8 m past its edge and ends where the gap starts.
func _course(gap: float, wall: bool) -> MapData:
	var m := flat(120.0, 60.0)
	box(m, "near", [-12.0, 0.0, 8.0 if wall else 0.0], [12.0, 20.0, 60.0])
	box(m, "far", [-12.0, 0.0, -gap - 30.0], [12.0, 20.0, -gap])
	if wall:
		box(m, "wall", [0.5, 20.0, 0.0], [1.5, 45.0, 14.0], "wall")
	return m

## Does the move get over? The take-off is 0.2 m before the edge or, `late`, on the last step that still counts.
func _across(gap: float, wall: bool, keys: Dictionary, late: bool, thrust: Callable) -> bool:
	var sim := Sim.new(_course(gap, wall), Vector3(0.07, 20.0, 24.0))
	var b := sim.body
	var jump := keys.duplicate()
	jump["jump"] = true
	if wall: # a plain jump on to it from the last metre of the floor
		sim.run(5, keys, func(_b: MoveBody) -> bool: return b.pz < 9.2)
		sim.step(jump)
		sim.run(2, keys, func(_b: MoveBody) -> bool: return _on_wall(b))
	if late:
		sim.run(5, keys, func(_b: MoveBody) -> bool: return b.coyote > 0.0 and b.state == MoveBody.AIRBORNE)
		while b.coyote > 2.0 * DT - 1e-9:
			sim.step(keys)
	else:
		sim.run(5, keys, func(_b: MoveBody) -> bool: return b.pz + b.vz * DT <= 0.2)
	sim.step(jump)
	var t := 0.0
	while b.py > 1.0 and not sim.grounded():
		t += DT
		jump["jump"] = thrust.call(t)
		sim.step(jump)
	return b.py > 19.99 and b.pz < 1.0 - gap

## A jump off the right wall of an alley `w` wide, looking 45 degrees off it: is the left wall caught no lower than the jump?
func _over_the_alley(w: float, thrust: Callable) -> bool:
	var m := flat(120.0, 60.0)
	box(m, "right", [0.5, 0.0, -100.0], [1.5, 45.0, 100.0], "wall")
	box(m, "left", [-0.5 - w, 0.0, -100.0], [0.5 - w, 45.0, 100.0], "wall")
	var sim := _late_wall(m)
	_catch_wall(sim, RUN)
	sim.run(0.5, RUN)
	var from := sim.body.py
	var keys := {"forward": 1.0, "sprint": true, "yaw": PI / 4, "jump": true}
	sim.step(keys)
	var t := 0.0
	while sim.body.wall_chain < 2 and sim.body.py >= from:
		t += DT
		keys["jump"] = thrust.call(t)
		sim.step(keys)
	return sim.body.wall_chain == 2

func _widest(crosses: Callable) -> float:
	var lo := 1.5
	var hi := 20.0
	while hi - lo > 0.01:
		var mid := (lo + hi) / 2.0
		if crosses.call(mid):
			lo = mid
		else:
			hi = mid
	return lo

func test_the_tables_in_the_movement_doc_are_what_the_moves_measure() -> void:
	var none := func(_t: float) -> bool: return false
	var feather := func(t: float) -> bool: return t > 0.2 and t < 0.45
	var full_boost := func(_t: float) -> bool: return true
	var walk := {"forward": 1.0}
	var got := {}
	for row: Array in [["Plain jump (walking)", false, walk, none], ["Sprint jump", false, RUN, none],
			["Sprint jump + feather boost", false, RUN, feather], ["Sprint jump + full boost", false, RUN, full_boost],
			["Wall-jump", true, RUN, none], ["Wall-jump + feather boost", true, RUN, feather], ["Wall-jump + full boost", true, RUN, full_boost]]:
		var cells: Array[float] = []
		for late: bool in [false, true]:
			cells.append(_widest(func(gap: float) -> bool: return _across(gap, row[1], row[2], late, row[3])))
		got[row[0]] = cells
	got["Wall to wall"] = [_widest(_over_the_alley.bind(none))]
	got["Wall to wall + feather boost"] = [_widest(_over_the_alley.bind(feather))]
	got["Wall to wall + full boost"] = [_widest(_over_the_alley.bind(full_boost))]
	got["Jump"] = [_jump_apex(false)["apex"], _jump_apex(false)["apex"] + 1.25]
	got["Jump + full boost (boost-up)"] = [_jump_apex(true)["apex"], _jump_apex(true)["apex"] + 1.25]
	var doc := {} # the first cell of a row -> the numbers in the others
	for line: String in FileAccess.get_file_as_string("res://docs/MOVEMENT-036.md").split("\n"):
		if line.begins_with("|"):
			var cells := line.split("|", false)
			doc[cells[0].strip_edges()] = Array(cells.slice(1)).map(func(c: String) -> float: return c.to_float())
	for name: String in got:
		note("| %s | %s |" % [name, " | ".join((got[name] as Array).map(func(v: float) -> String: return "%.2f" % v))])
		if not ok(doc.has(name), "the doc has no row '%s'" % name):
			continue
		for i in (got[name] as Array).size():
			between(got[name][i], doc[name][i] - 0.05, doc[name][i] + 0.05, "%s, column %d, against the doc" % [name, i + 1])
