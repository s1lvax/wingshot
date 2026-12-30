extends "res://tests/net_kit.gd"
## Buying, moving, throwing, shooting and medals over the wire. (How a round goes out there: test_net_end.gd.)

func test_over_the_wire() -> void:
	await _over_the_wire(_all_steps)

func _all_steps() -> void:
	_sides()
	await _buying()
	await _live()
	await _double_jump()
	await _wall_run()
	await _throwables()
	await _quick_switch()
	await _emp()
	await _rifles_and_punch()
	await _medals()

func _buying() -> void:
	for id: String in [a, b]:
		mm.combatants[id]["money"] = 1000
	mm._roster_dirty = true
	var got: Dictionary = await _play("buy", {"who": "alfa", "do": "buy", "items": ["flash", "flash", "flash", "molly", "molly", "smoke"], "after": 1.0})
	var c: Dictionary = mm.combatants[a]
	eq([c["flashes"], c["mollies"], c["smokes"], c["money"]], [2, 2, 0, 100], "host: two flashes and two mollies for 900, no third flash, no smoke for the last 100")
	eq([int(got["alfa"]["flashes"]), int(got["alfa"]["money"])], [2, 100], "alfa's own screen agrees")
	eq(_count(got["alfa"]["heard"], ["buy_result", true]), 4, "four yes")
	eq(_count(got["alfa"]["heard"], ["buy_result", false]), 2, "and two no")
	eq(_count(got["bravo"]["heard"], ["buy_result"]), 0, "bravo hears nothing of it")

func _double_jump() -> void:
	_place(a, Vector3(0, 0, 0))
	var peak := [0.0]
	var tank := [100.0]
	var watch := func() -> void:
		peak[0] = maxf(peak[0], mm.get_body(a).py)
		tank[0] = minf(tank[0], mm.get_body(a).boost)
	tree.physics_frame.connect(watch)
	var got: Dictionary = await _play("jump", {"who": "alfa", "do": "keys", "plan": [[4, {"jump": true, "jump_pressed": true}],
		[10, {}], [40, {"jump": true, "jump_pressed": true}], [30, {}]]})
	tree.physics_frame.disconnect(watch)
	var mine: Dictionary = got["alfa"]
	var peak_c: float = mine["rows"].reduce(func(m: float, r: Array) -> float: return maxf(m, r[0]), 0.0)
	var tank_c: float = mine["rows"].reduce(func(m: float, r: Array) -> float: return minf(m, r[1]), 100.0)
	ok(peak[0] > 3.0, "the second press lifts alfa over 3 m on the host (%.2f)" % peak[0])
	between(peak_c - peak[0], -0.02, 0.02, "and the same on alfa's screen")
	between(tank[0], 0.0, 60.0, "the tank pays for it")
	between(tank_c - tank[0], -1.0, 1.0, "the same on both")
	between(float(mine["worst"]), 0.0, 0.01, "nothing had to be corrected (metres)")
	note("jump: host %.3f m, tank %.1f; client %.3f m, tank %.1f; %d corrections, worst %.4f m" % [peak[0], tank[0], peak_c, tank_c, mine["corrections"], mine["worst"]])

func _wall_run() -> void:
	_place(a, Vector3(40.0, 0, 30))
	mm.get_body(a).boost = 20.0
	var seen := {"wall": false, "lo": 100.0, "hi": 0.0}
	var watch := func() -> void:
		var body: MoveBody = mm.get_body(a)
		if body.wallrunning():
			seen["wall"] = true
			seen["lo"] = minf(seen["lo"], body.boost)
			seen["hi"] = maxf(seen["hi"], body.boost)
	tree.physics_frame.connect(watch)
	var got: Dictionary = await _play("wall", {"who": "alfa", "do": "keys", "plan": [[30, {"forward": 1.0, "sprint": true, "yaw": 0.0}],
		[4, {"forward": 1.0, "right": 0.4, "sprint": true, "jump": true, "jump_pressed": true}], [70, {"forward": 1.0, "right": 0.4, "sprint": true}], [10, {}]]})
	tree.physics_frame.disconnect(watch)
	var on: Array = got["alfa"]["rows"].filter(func(r: Array) -> bool: return str(r[2]).begins_with("wallrun"))
	ok(seen["wall"] and not on.is_empty(), "alfa runs on the wall on the host and on the own screen")
	ok(float(seen["hi"]) > float(seen["lo"]) + 5.0, "the wall refuels the tank on the host (%.0f to %.0f)" % [seen["lo"], seen["hi"]])
	if not on.is_empty():
		var top: float = on.reduce(func(m: float, r: Array) -> float: return maxf(m, r[1]), 0.0)
		between(top - float(seen["hi"]), -2.0, 2.0, "and to the same mark on the screen (%.0f)" % top)
		note("wall-run: %d ticks on the wall on the screen, tank %.0f to %.0f on the host, up to %.0f on the screen" % [on.size(), seen["lo"], seen["hi"], top])
	between(float(got["alfa"]["worst"]), 0.0, 0.01, "nothing had to be corrected (metres)")

func _throwables() -> void:
	_place(a, Vector3(0, 0, 0))
	_place(b, Vector3(60, 0, -60))
	var c: Dictionary = mm.combatants[a]
	c["flashes"] = 2
	mm._roster_dirty = true
	var thrown: Array = []
	var on_throw := func(_g: int, type: String, owner: String, _p: Vector3) -> void: thrown.append([type, owner])
	mm.grenade_thrown.connect(on_throw)
	var shots: Array = []
	var on_shot := func(id: String, _w: String, _f: Vector3, _t: Vector3, _i: Dictionary) -> void: shots.append(id)
	mm.shot_fired.connect(on_shot)
	var ammo: int = c["ammo"]
	# In the hand, a right click (nothing), a left click (the throw) held on well after the weapon is back (no shot)
	var got: Dictionary = await _play("throw", {"who": "alfa", "do": "keys", "plan": [[20, {"throw_grenade": "flash", "yaw": 0.0, "pitch": 0.2}],
		[20, {"ads": true}], [10, {}], [60, {"fire": true, "fire_pressed": true}], [20, {}]]})
	eq(thrown, [["flash", a]], "one left click, one flash in the air")
	var held_at: Array = got["alfa"]["rows"].slice(25, 48).map(func(r: Array) -> String: return r[4])
	ok(held_at.all(func(n: String) -> bool: return n == "flash"), "the right click before it left the flash in alfa's hand")
	eq([c["flashes"], c["ammo"], shots.size()], [1, ammo, 0], "one left, and the click that threw fired nothing on the host")
	eq([int(got["alfa"]["ammo"]), _count(got["alfa"]["heard"], ["shot_fired", a]), _count(got["bravo"]["heard"], ["shot_fired", a])], [ammo, 0, 0], "nor on either screen")
	between(float(got["alfa"]["worst"]), 0.0, 0.01, "nothing had to be corrected (metres)")
	eq(int(got["alfa"]["flashes"]), 1, "alfa counts one too")
	ok(got["alfa"]["rows"].any(func(r: Array) -> bool: return r[4] == "flash"), "alfa had it in the hand")
	eq(str(got["alfa"]["rows"][-1][4]), "", "and goes back to the weapon")
	eq(_count(got["alfa"]["heard"], ["throw_started", a]), 1, "alfa sees the own throw once")
	eq(_count(got["bravo"]["heard"], ["throw_started", a, "flash"]), 1, "bravo sees alfa throw once")
	# Held for a while: bravo has to be told what is in alfa's hand (for spectating)
	got = await _play("hold", {"who": "alfa", "do": "keys", "plan": [[120, {"throw_grenade": "flash", "yaw": 0.0, "pitch": -0.5}]]})
	eq(str(got["bravo"]["other_nade"]), "flash", "bravo's machine knows what alfa is holding")
	got = await _play("down", {"who": "alfa", "do": "keys", "plan": [[10, {"fire": true, "fire_pressed": true, "yaw": 0.0, "pitch": -0.5}], [20, {}]]})
	eq(_count(got["bravo"]["heard"], ["throw_started", a, "flash"]), 1, "thrown looking down, bravo sees that one too")
	eq(c["flashes"], 0, "and that was the second one")
	mm.grenade_thrown.disconnect(on_throw)
	mm.shot_fired.disconnect(on_shot)

func _quick_switch() -> void:
	_place(a, Vector3(0, 0, 0))
	var c: Dictionary = mm.combatants[a]
	mm.give_weapon(a, "peregrine")
	var up := [-1]
	var fired := [-1]
	var watch := func() -> void:
		if up[0] < 0 and fired[0] < 0 and c["active_slot"] == "primary" and mm._priv[a]["last_item"] == "melee":
			up[0] = mm.tick
	var on_shot := func(id: String, _w: String, _f: Vector3, _t: Vector3, _i: Dictionary) -> void:
		if id == a: fired[0] = mm.tick
	var got: Dictionary = await _play("knife", {"who": "alfa", "do": "keys", "plan": [[30, {"select_slot": "melee", "yaw": 0.0, "pitch": 0.0}]]})
	eq(c["active_slot"], "melee", "the knife is out")
	tree.physics_frame.connect(watch)
	mm.shot_fired.connect(on_shot)
	# Q, and the trigger straight away
	got = await _play("q", {"who": "alfa", "do": "keys", "plan": [[2, {"select_slot": "last", "yaw": 0.0, "pitch": 0.0}], [60, {"fire": true, "fire_pressed": true}]]})
	tree.physics_frame.disconnect(watch)
	mm.shot_fired.disconnect(on_shot)
	eq(c["active_slot"], "primary", "Q brings the rifle back")
	ok(up[0] > 0 and fired[0] > 0, "and the click waits for it")
	between((fired[0] - up[0]) / 60.0, float(db.WEAPONS["peregrine"]["draw_block"]) - 0.09, float(db.WEAPONS["peregrine"]["draw_block"]) + 0.09, "the shot leaves when the draw is over (s)")
	eq([_count(got["alfa"]["heard"], ["shot_fired", a]), _count(got["bravo"]["heard"], ["shot_fired", a])], [1, 1], "one shot, on both screens")
	eq(int(got["alfa"]["ammo"]), 7, "one round gone on alfa's screen")

func _emp() -> void:
	# Bravo asks for one it has not earned; then alfa uses one it has
	var got: Dictionary = await _play("no_emp", {"who": "bravo", "do": "keys", "plan": [[10, {"use_streak": "emp"}]]})
	eq([got["alfa"]["emp_jammed"], got["bravo"]["emp_jammed"]], [false, false], "an EMP nobody earned does nothing")
	mm.combatants[a]["streaks"] = ["emp"]
	mm._roster_dirty = true
	got = await _play("emp", {"who": "alfa", "do": "keys", "plan": [[10, {"use_streak": "emp"}]]})
	ok(float(got["alfa"]["emp_attack"]) > 20.0, "alfa's EMP syncs 30s active duration to clients")
	eq([got["alfa"]["emp_jammed"], got["bravo"]["emp_jammed"]], [false, true], "alfa's EMP jams enemy jetpack only")
	mm.intel["attack"]["emp"] = 0.0

func _rifles_and_punch() -> void:
	for w: String in ["merlin", "kestrel", "peregrine", "harrier"]:
		var spec: Dictionary = db.WEAPONS[w]
		_stand_up(a, Vector3(0, 0, 0))
		_stand_up(b, Vector3(3, 0, -20))
		mm.give_weapon(a, w)
		mm._priv[a]["fire_cd"] = 0.0
		var got: Dictionary = await _play("gun_" + w, {"who": "alfa", "do": "shoot", "height": 1.15})
		var dmg: int = spec["damage_body"]
		if not eq(hits, [[b, a, dmg, "body", dmg >= 100, w]], "%s: host says %d to the body" % [spec["name"], dmg]):
			continue
		eq(_count(got["alfa"]["heard"], ["hit_confirmed", b, dmg, dmg >= 100]), 1, "%s: alfa gets the hit marker" % spec["name"])
		eq(_count(got["bravo"]["heard"], ["local_player_hit", a, dmg]), 1, "%s: bravo is told" % spec["name"])
		eq(_count(got["alfa"]["heard"], ["local_player_hit"]), 0, "%s: alfa was not hit" % spec["name"])
		eq(int(got["bravo"]["hp"]), maxi(0, 100 - dmg), "%s: bravo's health on bravo's screen" % spec["name"])
		var deg := Feel.aim_punch_deg(w)
		if dmg < 100:
			between(float(got["bravo"]["punched"]), deg * 0.9, deg * 1.2, "%s: bravo's aim is kicked" % spec["name"])
		eq(float(got["alfa"]["punched"]), 0.0, "%s: the shooter's is not" % spec["name"])

func _medals() -> void:
	for who: String in ["alfa", "bravo"]:
		await _play("profile", {"who": who, "do": "profile"})
	_stand_up(a, Vector3(0, 0, 0))
	_stand_up(b, Vector3(3, 0, -65))
	mm._medal = {"blood": false, "clutch": {}, "multi": {}}
	mm.combatants[a]["kill_streak"] = 4
	mm.give_weapon(a, "peregrine")
	var got: Dictionary = await _play("medal", {"who": "alfa", "do": "shoot", "height": 1.68})
	for who: String in ["alfa", "bravo"]:
		for m: String in ["one_shot", "headshot", "longshot", "first_blood"]:
			eq(_count(got[who]["heard"], ["medal_earned", m, a]), 1, "%s hears alfa's %s once" % [who, m])
		eq(_count(got[who]["heard"], ["milestone_reached", 5, a]), 1, "%s hears the fifth kill of this life" % who)
	eq(int(got["alfa"]["profile"].get("medals", {}).get("headshot", 0)), 1, "alfa's profile counts it")
	eq(int(got["alfa"]["profile"].get("milestones", {}).get("5", 0)), 1, "and the milestone")
	eq(got["bravo"]["profile"].get("medals", {}), {}, "bravo's does not")
