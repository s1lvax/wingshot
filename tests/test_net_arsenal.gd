extends "res://tests/net_kit.gd"
## The crossbow's bolt, the rail pistol's charge and a reload round by round over the wire. (A file of its own, so that it
## can run beside test_net.gd.)

func test_the_arsenal_over_the_wire() -> void:
	await _over_the_wire(func() -> void:
		_sides()
		await _live()
		await _looks()
		await _arsenal())

func _looks() -> void:
	var got := await _play("look", {"who": "alfa", "do": "look", "attack": "diesel"})
	eq([got["alfa"]["other_look"], got["bravo"]["other_look"]], [["tundra", {"acor": "gilt"}], ["nitro", {"acor": "gilt"}]],
		"each sees the operator and the earned finish the other came with")
	eq([mm.combatants[a]["skin"], mm._priv[a]["operators"]["attack"]], ["nitro", "diesel"], "a new pick reaches the host and waits for the next life")

## The values a column of a client's rows went through, repeats left out.
func _went(rows: Array, col: int) -> Array:
	return rows.map(func(r: Array) -> Variant: return r[col]).reduce(func(out: Array, v: Variant) -> Array:
		if out.is_empty() or out[-1] != v: out.append(v)
		return out, [])

func _arsenal() -> void:
	# A crossbow's bolt: fired, flown and stuck in the same spot on all three machines
	_stand_up(a, Vector3(0, 0, 0))
	_stand_up(b, Vector3(30, 0, -20))
	mm.give_weapon(a, "virote")
	var stuck: Array = []
	var on_stuck := func(id: String, at: Vector3, _d: Vector3, _n: Vector3, _l: String) -> void: stuck.append([id, at])
	mm.bolt_stuck.connect(on_stuck)
	var got: Dictionary = await _play("bolt", {"who": "alfa", "do": "keys", "after": 0.6, "plan": [[40, {"yaw": 0.0, "pitch": -0.02, "ads": true}],
		[4, {"ads": true, "fire": true, "fire_pressed": true}], [100, {}]]})
	mm.bolt_stuck.disconnect(on_stuck)
	if eq(stuck.size(), 1, "one bolt in the ground"):
		between(stuck[0][1].z, -49.0, -43.0, "where the arc ends")
		for who: String in ["alfa", "bravo"]:
			var there: Array = got[who]["heard"].filter(func(h: Array) -> bool: return h[0] == "bolt_stuck")
			if eq(there.size(), 1, "%s: one bolt" % who):
				ok(Vector3(there[0][2], there[0][3], there[0][4]).distance_to(stuck[0][1]) < 0.01, "%s: in the same place" % who)
			eq(_count(got[who]["heard"], ["shot_fired", a, "virote"]), 1, "%s: one shot" % who)
			var seen: Array = got[who]["rows"].map(func(r: Array) -> int: return int(r[6]))
			eq(seen.max(), 1, "%s sees one bolt in the air, not two" % who)
			between(seen.count(1), 14, 32, "%s sees it fly (ticks)" % who)
	eq([mm.combatants[a]["ammo"], mm.combatants[a]["reserve"]], [1, 11], "the next one is on")
	eq(int(got["alfa"]["ammo"]), 1, "on alfa's screen too")

	# The rail: held, let go, and bravo sees the coils fill
	_stand_up(a, Vector3(0, 0, 0))
	_stand_up(b, Vector3(3, 0, -20))
	mm.give_weapon(a, "fagulha")
	got = await _play("rail", {"who": "alfa", "do": "shoot", "height": 1.15, "trigger": 40})
	eq(hits, [[b, a, 75, "body", false, "fagulha"]], "the rail: 75 to the body")
	for who: String in ["alfa", "bravo"]:
		eq(_count(got[who]["heard"], ["shot_fired", a, "fagulha", 1.0]), 1, "%s: one charged shot" % who)
		eq(_count(got[who]["heard"], ["shot_fired"]), 1, "%s: and nothing else" % who)
		var charge := _went(got[who]["rows"], 7 if who == "alfa" else 8)
		ok(charge.max() >= 0.95, "%s: the coils fill (%.2f)" % [who, charge.max()])
		var up := charge.slice(1, charge.find(charge.max()) + 1)
		var steady := up.duplicate()
		steady.sort()
		eq([up, charge[0], charge[-1]], [steady, 0.0, 0.0], "%s: from nothing, without a dip, and back to nothing" % who)
	eq([mm.combatants[a]["ammo"], int(got["alfa"]["ammo"])], [4, 4], "two cells, on both")
	between(float(got["bravo"]["punched"]), Feel.AIM_PUNCH_MAX_DEG * 0.9, Feel.AIM_PUNCH_MAX_DEG * 1.2, "bravo's aim is kicked as hard as it gets")

	# Rounds going in one by one, stopped by a shot half way into the second
	mm.give_weapon(a, "acor")
	mm.combatants[a]["ammo"] = 2
	got = await _play("shells", {"who": "alfa", "do": "keys", "plan": [[2, {"reload": true, "yaw": 0.0, "pitch": 1.0}], [60, {}],
		[4, {"fire": true, "fire_pressed": true}], [30, {}]]})
	eq([mm.combatants[a]["ammo"], mm.combatants[a]["reserve"], mm.combatants[a]["reloading"]], [2, 23, false], "one in, one out, and the reload is over")
	eq(_went(got["alfa"]["rows"], 3), [2.0, 3.0, 2.0], "alfa counts the same, never a round too many or too few on the way")
	eq(_went(got["alfa"]["rows"], 9), ["", "start", "shell", ""], "alfa's hands go through the same stages")
	# (bravo's rows begin a moment earlier, before the new weapon has arrived)
	eq([_went(got["bravo"]["rows"], 10).slice(-3), _went(got["bravo"]["rows"], 11)], [[2.0, 3.0, 2.0], ["", "start", "shell", ""]], "and whoever watches alfa sees both")

	# The knife's heavy cut: started once and landed once on both screens, the same moment on alfa's as on the host
	_stand_up(a, Vector3(0, 0, 0))
	_stand_up(b, Vector3(0, 0, -1.7))
	await _play("knife", {"who": "alfa", "do": "keys", "plan": [[40, {"select_slot": "melee", "yaw": 0.0, "pitch": -0.2}]]})
	got = await _play("cut", {"who": "alfa", "do": "keys", "plan": [[5, {"yaw": 0.0, "pitch": -0.2, "ads": true}], [70, {}]]})
	var cut: Dictionary = db.get_spec("knife")["heavy"]
	eq(hits.map(func(h: Array) -> Array: return [h[0], h[1], h[2] in [cut["damage_body"], cut["damage_behind"]], h[5]]), [[b, a, true, "knife"]], "one cut, one hit")
	for who: String in ["alfa", "bravo"]:
		eq([_count(got[who]["heard"], ["heavy_started", a]), _count(got[who]["heard"], ["shot_fired", a, "knife"])], [1, 1], "%s: one start, one landing" % who)
	eq([int(got["alfa"]["corrections"]), _count(got["alfa"]["heard"], ["hit_confirmed", b])], [0, 1], "nothing had to be corrected, and alfa is told of the hit")
