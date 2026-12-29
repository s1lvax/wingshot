extends "res://tests/kit.gd"
## Every staircase of Ribeira, walked up and down by the movement model at walking speed with no jump:
## it must take about what level ground would, never stall, and end at the right height.

func test_every_staircase_in_ribeira_is_walked_up_and_down() -> void:
	var m := MapData.load_map("ribeira")
	var flights := {}
	var re := RegEx.create_from_string("^(.*)_(\\d+)$")
	for bx: Dictionary in m.raw["boxes"]:
		var hit := re.search(str(bx["id"]))
		var kind := str(bx.get("kind", ""))
		if hit == null or (kind != "floor" and kind != "platform"):
			continue
		var mn := MapData._v(bx["min"])
		var mx := MapData._v(bx["max"])
		if minf(mx.x - mn.x, mx.z - mn.z) > 0.45:
			continue
		if not flights.has(hit.get_string(1)):
			flights[hit.get_string(1)] = []
		flights[hit.get_string(1)].append([mn, mx])
	var walked := 0
	var slowest := 0.0
	for id: String in flights.keys():
		var steps: Array = flights[id]
		if steps.size() < 3:
			continue
		steps.sort_custom(func(a: Array, b: Array) -> bool: return a[1].y < b[1].y)
		var real := true
		for i in steps.size() - 1:
			var rise: float = steps[i + 1][1].y - steps[i][1].y
			if rise < 0.05 or rise > 0.35:
				real = false
		if not real:
			continue
		var c0: Vector3 = (steps[0][0] + steps[0][1]) * 0.5
		var c1: Vector3 = (steps[-1][0] + steps[-1][1]) * 0.5
		var dir := Vector3(c1.x - c0.x, 0, c1.z - c0.z).normalized()
		var foot := Vector3(c0.x, steps[0][1].y - 0.2, c0.z) - dir
		var head := Vector3(c1.x, steps[-1][1].y, c1.z) + dir
		for way in 2:
			var from := foot if way == 0 else head
			var to := head if way == 0 else foot
			var d := dir if way == 0 else -dir
			var b := MoveBody.new()
			var start_y := m.floor_below(from + Vector3(0, 0.3, 0))
			b.reset(Vector3(from.x, start_y, from.z))
			var inp := MoveInput.new()
			inp.yaw = atan2(-d.x, -d.z)
			inp.forward = 1.0
			var length := Vector2(to.x - from.x, to.z - from.z).length()
			var level := length / MoveSim.WALK_SPEED
			var t := 0.0
			var stalled := 0
			var air := 0
			var arrived := false
			while t < level * 3.0 + 2.0:
				MoveSim.step(b, inp, m, 1.0, false)
				t += DT
				if b.speed_xz() < MoveSim.WALK_SPEED * 0.5 and t > 0.3:
					stalled += 1
				if not b.on_ground():
					air += 1
				if Vector2(b.px - to.x, b.pz - to.z).dot(Vector2(d.x, d.z)) >= 0.0:
					arrived = true
					break
			var what := "%s %s" % [id, "up" if way == 0 else "down"]
			walked += 1
			slowest = maxf(slowest, t / level)
			if not ok(arrived, "%s: never got there (stopped at %.2f %.2f %.2f)" % [what, b.px, b.py, b.pz]):
				continue
			ok(t <= level * 1.1 + 0.1, "%s: took %.2f s, level ground takes %.2f s" % [what, t, level])
			eq(stalled, 0, "%s: ticks spent stuck" % what)
			var want_y := m.floor_below(Vector3(b.px, to.y + 0.6, b.pz))
			ok(absf(b.py - want_y) < 0.02 or not b.on_ground(), "%s: ended at height %.2f, the ground there is %.2f" % [what, b.py, want_y])
			if way == 0:
				eq(air, 0, "%s: ticks off the ground on the way up" % what)
	ok(walked >= 32, "walked %d flights (sixteen staircases, both ways)" % walked)
	note("%d walks; the slowest took %.2f times its level-ground time" % [walked, slowest])
