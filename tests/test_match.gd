extends "res://tests/match_kit.gd"
## The rules: weapon numbers, damage, money, the round, the bomb, free for all, and bots playing a match to the end.
## Numbers on the right-hand side are the browser game's (shared/src/weapons.ts, server/src/gameRoom.ts).

func test_each_rifle_is_its_own_gun() -> void:
	# Chest shots at 20 m on a healthy player: who is left with what
	var left := {}
	for w: String in ["merlin", "kestrel", "peregrine", "harrier"]:
		_setup("snd", {}, [["att", "attack"], ["def", "defense"]])
		_arena()
		_to_live()
		mm.wind = Vector3.ZERO
		_place("att", Vector3(0, 0, 10))
		_place("def", Vector3(0, 0, -10))
		_shoot("att", "def", 1.2, w)
		left[w] = [int(mm.combatants["def"]["hp"])]
		_shoot("att", "def", 1.2, w)
		left[w].append(int(mm.combatants["def"]["hp"]))
	eq(left["merlin"], [10, 0], "Pilum: a body shot leaves 10 hp")
	eq(left["kestrel"], [45, 0], "Velox: two body shots")
	eq(left["peregrine"][0], 0, "Kairos: one shot to the chest")
	eq(left["harrier"][0], 0, "Tormenta: one shot")
	var W: Dictionary = tree.root.get_node("WeaponDB").WEAPONS
	ok(int(W["kestrel"]["damage_head"]) >= 100 and int(W["peregrine"]["damage_leg"]) < 100 and int(W["harrier"]["damage_leg"]) >= 100,
		"Velox kills with one to the head, the Kairos not in the leg, the Tormenta anywhere")
	# Light to heavy: Pilum, Velox, Kairos, Tormenta
	var order := ["merlin", "kestrel", "peregrine", "harrier"]
	for i in 3:
		var a: Dictionary = W[order[i]]
		var b: Dictionary = W[order[i + 1]]
		ok(a["ads_time"] < b["ads_time"] and a["move_speed_mult"] > b["move_speed_mult"] and a["ads_fov"] > b["ads_fov"]
			and a["wall_penetration"] < b["wall_penetration"], "%s is lighter than %s: scope, speed, zoom, walls" % [a["name"], b["name"]])
	ok(W["kestrel"]["cycle_time"] < 0.5 and W["harrier"]["cycle_time"] > W["merlin"]["cycle_time"], "the Velox fires again at once, the Tormenta has the longest bolt")

func test_the_semi_auto_stays_in_its_scope_and_the_bolt_rifles_do_not() -> void:
	for w: String in ["merlin", "kestrel", "peregrine", "harrier"]:
		_setup("snd", {}, [["att", "attack"], ["def", "defense"]])
		_arena()
		_to_live()
		_place("att", Vector3(0, 0, 10))
		_place("def", Vector3(40, 0, -10))
		var c: Dictionary = mm.combatants["att"]
		mm.give_weapon("att", w)
		c["ammo"] = 4
		_press("att", {"ads": true})
		_run(1.0)
		_press("att", {"ads": true, "fire": true, "fire_pressed": true})
		_step()
		_press("att", {"ads": true})
		_run(0.15)
		eq([c["ammo"], c["ads_progress"] > 0.99], [3, w == "kestrel"], "%s 0.15 s after a shot, right button held: still in the scope" % w)
		if w == "kestrel":
			_run(float(db.WEAPONS[w]["cycle_time"]) - 0.15)
			_press("att", {"ads": true, "fire": true, "fire_pressed": true})
			_step()
			eq(c["ammo"], 2, "and the next shot goes as soon as it has cycled")

func test_weapon_numbers() -> void:
	db = tree.root.get_node("WeaponDB")
	# id: cost, kill reward, head, body, leg, penetration, pad, cycle, ads, mag, reserve, reload, range, speed
	var want := {
		"shrike": [0, 600, 110, 55, 40, 0.0, 0.0, 0.85, 0.18, 6, 24, 2.4, 90, 1.03], # aim 0.18 s: the owner's number, the browser game had 0.3
		"merlin": [1000, 400, 400, 90, 60, 0.0, 0.03, 0.6, 0.2, 8, 24, 2.0, 200, 1.02],
		"kestrel": [1500, 300, 200, 55, 40, 0.2, 0.0, 0.4, 0.3, 10, 40, 2.4, 200, 0.98],
		"harrier": [3300, 200, 500, 170, 110, 1.6, 0.09, 1.7, 0.55, 5, 15, 3.6, 220, 0.82],
		"peregrine": [4750, 100, 400, 105, 75, 0.5, 0.03, 1.0, 0.38, 8, 24, 2.2, 220, 0.94],
		"acor": [1800, 350, 220, 100, 58, 0.15, 0.0, 0.62, 0.18, 6, 24, 3.14, 160, 1.01],
		"brecha": [2200, 350, 210, 105, 65, 0.22, 0.0, 0.96, 0.29, 4, 16, 2.30, 65, 0.93],
		"virote": [2400, 300, 350, 115, 75, 0.0, 0.03, 0.2, 0.24, 1, 12, 1.15, 150, 0.99],
		"estalo": [400, 500, 115, 58, 42, 0.0, 0.0, 0.32, 0.15, 2, 16, 1.55, 60, 1.05],
		"fagulha": [600, 450, 85, 40, 30, 0.0, 0.0, 0.28, 0.17, 6, 24, 2.1, 110, 1.03],
	}
	var keys := ["cost", "kill_reward", "damage_head", "damage_body", "damage_leg", "wall_penetration", "hitbox_pad",
		"cycle_time", "ads_time", "mag_size", "reserve_max", "reload_time", "range_m", "move_speed_mult"]
	for id: String in want.keys():
		var spec: Dictionary = db.get_spec(id)
		for k in keys.size():
			ok(is_equal_approx(float(spec[keys[k]]), float(want[id][k])), "%s %s: got %s, wanted %s" % [id, keys[k], str(spec[keys[k]]), str(want[id][k])])
	eq(db.get_spec("merlin")["name"], "R700 Scout", "merlin is the R700 Scout")
	eq(db.get_spec("kestrel")["name"], "WA-200", "kestrel is the WA-200")
	eq(db.get_spec("harrier")["name"], "M95 .50", "harrier is the M95 .50")
	eq(db.get_spec("peregrine")["name"], "AWX-338", "peregrine is the AWX-338")
	eq(db.get_spec("acor")["name"], "1894 Ranger", "acor is the 1894 Ranger")
	eq(db.get_spec("brecha")["name"], "870 Slug", "brecha is the 870 Slug")
	eq(db.get_spec("virote")["name"], "TAC-15", "virote is the TAC-15")
	eq(db.get_spec("shrike")["name"], "R-357", "shrike is the R-357")
	eq(db.get_spec("estalo")["name"], "DB-45", "estalo is the DB-45")
	eq(db.get_spec("fagulha")["name"], "XM-9 Rail", "fagulha is the XM-9 Rail")
	eq(db.get_loss_bonus(1), 1400, "first loss")
	eq(db.get_loss_bonus(2), 1900, "second loss in a row")
	eq(db.get_loss_bonus(9), 3400, "loss bonus cap")
	ok(db.get_shot_spread("peregrine", 1.0, "airborne", 9.0, false) == 0.0, "scoped in is exact even in the air")
	ok(db.get_shot_spread("peregrine", 0.0, "grounded", 0.0, false) > 0.03, "hip fire with a sniper is not exact")

func test_damage_by_zone_and_kill_reward() -> void:
	_setup("snd", {}, [["att", "attack"], ["def", "defense"]])
	_arena()
	_to_live()
	_place("att", Vector3(0, 0, 10))
	_place("def", Vector3(0, 0, -10))
	_shoot("att", "def", 1.2)
	eq(mm.combatants["def"]["hp"], 45, "Shrike to the body takes 55")
	mm.combatants["def"]["hp"] = 100
	_shoot("att", "def", 0.35)
	eq(mm.combatants["def"]["hp"], 100, "a shot between the legs misses")
	_shoot("att", "def", 0.35, "", 0.12)
	eq(mm.combatants["def"]["hp"], 60, "Shrike to the leg takes 40")
	mm.combatants["def"]["hp"] = 100
	var money: int = mm.combatants["att"]["money"]
	_shoot("att", "def", 1.66)
	ok(not mm.combatants["def"]["alive"], "Shrike to the head kills (110)")
	eq(int(mm.combatants["att"]["money"]) - money, 600 + 50 + 3250, "kill reward 600, headshot bonus 50, then the round win 3250")
	eq(mm.kill_feed[0]["headshot"], true, "the kill is logged as a headshot")
	eq(mm.phase, "round_end", "last defender dead ends the round")
	eq(mm.last_round_winner, "attack", "attackers win by elimination")

func test_walls_thickness_and_falloff() -> void:
	_setup("snd", {}, [["att", "attack"], ["def", "defense"]])
	var m := _arena()
	m.add_box(Vector3(-3, 0, -0.4), Vector3(3, 4, 0.4), false, "thin")
	_to_live()
	_place("att", Vector3(0, 0, 10))
	_place("def", Vector3(0, 0, -10))
	_shoot("att", "def", 1.2, "kestrel")
	eq(mm.combatants["def"]["hp"], 100, "the Velox does not go through a wall")
	_shoot("att", "def", 1.2, "peregrine")
	eq(mm.combatants["def"]["hp"], 100, "the Kairos (0.4 m) does not go through 0.8 m")
	_shoot("att", "def", 1.2, "harrier")
	eq(mm.combatants["def"]["alive"], false, "the Tormenta goes through 0.8 m and 170 x 0.8 = 136 kills")
	eq(mm.kill_feed[0]["tags"].has("WALLBANG"), true, "logged as a wallbang")

func test_thin_wall_takes_a_fifth() -> void:
	_setup("snd", {}, [["att", "attack"], ["def", "defense"]])
	var m := _arena()
	m.add_box(Vector3(-3, 0, -0.15), Vector3(3, 4, 0.15), false, "sheet")
	_to_live()
	_place("att", Vector3(0, 0, 10))
	_place("def", Vector3(0, 0, -10))
	_shoot("att", "def", 0.35, "peregrine")
	eq(mm.combatants["def"]["hp"], 100 - 60, "Kairos leg through 0.3 m: 75 x 0.8 = 60")

func test_knife_reach_and_no_friendly_fire() -> void:
	_setup("snd", {}, [["att", "attack"], ["mate", "attack"], ["def", "defense"]])
	_arena()
	_to_live()
	_place("att", Vector3(0, 0, 10))
	_place("mate", Vector3(0, 0, 5))
	_place("def", Vector3(0, 0, -10))
	_shoot("att", "def", 1.2)
	eq(mm.combatants["mate"]["hp"], 100, "a friend in the line of fire is not hurt")
	eq(mm.combatants["def"]["hp"], 45, "the bullet goes on to the enemy")
	_place("def", Vector3(0, 0, 8.2))
	_place("mate", Vector3(30, 0, 30))
	_press("att", {"select_slot": "melee", "yaw": 0.0})
	_run(1.0)
	_press("att", {"yaw": 0.0, "pitch": -0.2, "fire": true, "fire_pressed": true})
	_step()
	var knife: Dictionary = db.get_spec("knife")
	eq(mm.combatants["def"]["alive"], int(knife["damage_body"]) < 45, "the knife lands at 1.8 m for %d" % int(knife["damage_body"]))

func test_the_knifes_heavy_cut() -> void:
	_setup("snd", {}, [["att", "attack"], ["def", "defense"], ["d2", "defense"]])
	_arena()
	_to_live()
	_place("d2", Vector3(40, 0, 0))
	var cut: Dictionary = db.get_spec("knife")["heavy"]
	var foe: Dictionary = mm.combatants["def"]
	var seen: Array = [] # [what, when in seconds]
	var on_start := func(_id: String) -> void: seen.append(["start", mm.tick * T])
	var on_cut := func(_id: String, _w: String, _f: Vector3, _t: Vector3, info: Dictionary) -> void:
		seen.append(["heavy" if info.get("heavy", false) else "light", mm.tick * T])
	mm.heavy_started.connect(on_start)
	mm.shot_fired.connect(on_cut)
	var what := func() -> Array: return seen.map(func(s: Array) -> String: return s[0])
	var keys := func(more: Dictionary = {}) -> void: _press("att", {"yaw": 0.0, "pitch": -0.2}.merged(more))
	var face_off := func(foe_yaw: float) -> void:
		_place("att", Vector3(0, 0, 10))
		_place("def", Vector3(0, 0, 8.2))
		foe["hp"] = 100
		_press("def", {"yaw": foe_yaw})
		keys.call({"select_slot": "melee"})
		_run(1.3)
		seen.clear()
		ok(foe["alive"], "somebody to cut")

	mm.give_weapon("att", "peregrine")
	keys.call({"ads": true})
	_run(0.5)
	keys.call({"ads": true, "select_slot": "melee"})
	_run(1.0)
	eq([mm.combatants["att"]["active_slot"], seen], ["melee", []], "a right button still down from aiming cuts nothing")

	face_off.call(PI)
	keys.call({"ads": true})
	_run(0.3)
	eq([what.call(), foe["hp"]], [["start"], 100], "the click only starts it")
	_run(0.1)
	eq([what.call(), foe["hp"]], [["start", "heavy"], 100 - int(cut["damage_body"])], "from the front it hurts and does not kill")
	between(seen[1][1] - seen[0][1], float(cut["land"]) - 0.02, float(cut["land"]) + 0.02, "the blade lands when the hand on the screen does (s)")
	_run(1.5)
	eq(seen.size(), 2, "one for each press, however long the button is down")

	face_off.call(PI)
	keys.call({"ads": true})
	_run(0.1)
	keys.call({"fire": true, "fire_pressed": true})
	_run(0.4)
	foe["hp"] = 100
	keys.call({"ads": true})
	_run(1.0)
	eq(what.call(), ["start", "heavy", "start", "heavy"], "a left click on the way adds nothing, a second press waits")
	between(seen[2][1] - seen[0][1], float(cut["cycle_time"]) - 0.07, float(cut["cycle_time"]) - 0.03, "for the arm to be back (s)")

	face_off.call(PI)
	keys.call({"ads": true})
	_run(0.2)
	keys.call({"select_slot": "primary"})
	_run(0.6)
	eq([what.call(), foe["hp"]], [["start"], 100], "another weapon in the hand calls it off")

	face_off.call(PI)
	_place("att", Vector3(20, 0, 20))
	keys.call({"forward": 1.0, "sprint": true})
	_run(0.5)
	keys.call({"forward": 1.0, "sprint": true, "ads": true})
	_run(0.05)
	keys.call({"forward": 1.0, "sprint": true})
	_run(0.5)
	eq(what.call(), ["start", "heavy"], "a short press in full run is enough")

	face_off.call(0.0)
	_press("def", {"yaw": PI})
	_run(0.1)
	eq([mm._yaw_at("def", mm.tick - 12), mm._yaw_at("def", -1.0)], [0.0, PI], "which way somebody faced is judged when the shooter saw it, like where they were")
	_press("def", {"yaw": deg_to_rad(50.0)})
	keys.call({"ads": true})
	_run(0.5)
	eq([what.call(), foe["alive"]], [["start", "heavy"], false], "from behind it kills")
	mm.heavy_started.disconnect(on_start)
	mm.shot_fired.disconnect(on_cut)

func test_a_shot_is_judged_where_the_shooter_saw_the_target() -> void:
	# The shooter is a network player: what they saw is a tenth of a second old.
	_setup("snd", {}, [["att", "attack", 77], ["def", "defense"]])
	_arena()
	_to_live()
	_place("att", Vector3(0, 0, 20))
	_place("def", Vector3(-6, 0, 0))
	# The target runs across at sprint speed, the shooter scopes in on the spot where they will see it
	_press("def", {"yaw": -PI * 0.5, "forward": 1.0, "sprint": true})
	var eye := Vector3(0, MoveSim.EYE_HEIGHT, 20)
	_press("att", {"ads": true, "yaw": 0.0})
	_run(1.0)
	var seen_tick: int = mm.tick - 6                       # what is on the shooter's screen now
	var now: Vector3 = mm.combatants["def"]["pos"]
	var then: Vector3 = mm._priv["def"]["hist"][-7][1]     # where the target stood six steps ago
	ok(now.distance_to(then) > 0.6, "the target has moved on %.2f m since" % now.distance_to(then))
	var d := then + Vector3(0, 1.2, 0) - eye
	var aim := {"ads": true, "yaw": atan2(-d.x, -d.z), "pitch": atan2(d.y, Vector2(d.x, d.z).length())}
	# Aimed at what they see, with no word on when they saw it: a miss, the target has moved on
	var miss := aim.duplicate()
	miss.merge({"fire": true, "fire_pressed": true})
	_press("att", miss)
	_step()
	eq(mm.combatants["def"]["hp"], 100, "judged against where the target is now, the shot passes behind it")
	_press("att", aim)
	_run(1.0)
	seen_tick = mm.tick - 6
	then = mm._priv["def"]["hist"][-7][1]
	d = then + Vector3(0, 1.2, 0) - eye
	var hit := {"ads": true, "yaw": atan2(-d.x, -d.z), "pitch": atan2(d.y, Vector2(d.x, d.z).length()), "fire": true, "fire_pressed": true, "view_tick": float(seen_tick)}
	_press("att", hit)
	_step()
	eq(mm.combatants["def"]["hp"], 45, "judged against where the shooter saw it, the same aim hits")
	# And nobody can claim to have seen further back than half a second
	_press("att", {"ads": true, "yaw": hit["yaw"], "pitch": hit["pitch"]})
	_run(1.0)
	then = mm._priv["def"]["hist"][-50][1]
	d = then + Vector3(0, 1.2, 0) - eye
	_press("att", {"ads": true, "yaw": atan2(-d.x, -d.z), "pitch": atan2(d.y, Vector2(d.x, d.z).length()), "fire": true, "fire_pressed": true, "view_tick": float(mm.tick - 49)})
	_step()
	eq(mm.combatants["def"]["hp"], 45, "a shot at where the target was 0.8 s ago does not count")

func test_buying() -> void:
	_setup("snd", {}, [["att", "attack"], ["def", "defense"]])
	var a: Dictionary = mm.combatants["att"]
	eq(a["money"], 800, "start with 800")
	eq([a["primary_weapon"], a["secondary_weapon"]], ["", "shrike"], "start with the Shrike in slot 2 and nothing in slot 1")
	eq(mm.try_buy("att", "merlin")["ok"], false, "800 does not buy a 1000 Pilum")
	a["money"] = 5000
	eq(mm.try_buy("att", "merlin")["ok"], true, "the Pilum is bought")
	eq(a["money"], 4000, "and paid for")
	eq(a["ammo"], 8, "with a full magazine")
	eq(mm.try_buy("att", "merlin")["ok"], false, "not twice")
	eq(mm.try_buy("att", "defuse_kit")["ok"], false, "attackers cannot buy a kit")
	eq(mm.try_buy("def", "defuse_kit")["ok"], true, "defenders can (400)")
	eq(mm.combatants["def"]["money"], 400, "kit paid for")
	eq(mm.try_buy("att", "flash")["ok"], true, "first flash")
	eq(mm.try_buy("att", "flash")["ok"], true, "second flash")
	eq(mm.try_buy("att", "flash")["ok"], false, "no third flash")
	eq(mm.try_buy("att", "molly")["ok"], true, "first molly (300)")
	eq(mm.try_buy("att", "molly")["ok"], true, "second molly")
	eq(mm.try_buy("att", "molly")["ok"], false, "no third molly")
	eq(mm.try_buy("att", "frag")["ok"], false, "there is no frag grenade")
	eq(mm.try_buy("att", "knife")["ok"], false, "the blade they have already")
	_to_live()
	eq(mm.try_buy("att", "smoke")["ok"], false, "nothing is sold once the round is live")

func test_round_clock_and_loss_bonus() -> void:
	eq([MatchManager.BUY_TIME_SEC, MatchManager.LIVE_TIME_SEC], [20.0, 135.0], "20 s to buy, 2:15 to play")
	_setup("snd", {"buy_time": MatchManager.BUY_TIME_SEC, "round_time": MatchManager.LIVE_TIME_SEC}, [["att", "attack"], ["def", "defense"]])
	eq(mm.phase, "buy", "a round opens with the buy phase")
	_run(19.9)
	eq(mm.phase, "buy", "still buying at 19.9 s")
	_run(0.2)
	eq(mm.phase, "live", "live after 20 s")
	_run(134.7)
	eq(mm.phase, "live", "still live at 134.9 s")
	_run(0.3)
	eq(mm.phase, "round_end", "the clock ends the round at 2:15")
	eq(mm.last_round_winner, "defense", "time out is a defence win")
	eq(mm.combatants["def"]["money"], 800 + 3250, "defence is paid 3250")
	eq(mm.combatants["att"]["money"], 800, "an attacker alive at the buzzer gets no loss money")
	_run(7.3)
	eq(mm.phase, "round_end", "without a kill the end of a round lasts 7.5 s")
	_run(0.2)
	eq(mm.phase, "buy", "then the next round")
	eq(mm.round_number, 2, "round 2")
	# Now the attacker dies: loss bonus applies, second loss in a row
	_to_live()
	mm._apply_damage("def", "att", 200, "kestrel", {}, Vector3.ZERO, "body")
	_step()
	eq(mm.phase, "round_end", "attackers eliminated")
	eq(mm.combatants["att"]["money"], 800 + 1900, "second loss in a row pays 1900")
	eq(mm.combatants["def"]["money"], 800 + 3250 + 300 + 3250, "kill with a Velox pays 300, win 3250")

func test_death_costs_the_loadout_survival_keeps_it() -> void:
	_setup("snd", {}, [["att", "attack"], ["def", "defense"]])
	for id: String in ["att", "def"]:
		mm.combatants[id]["money"] = 9000
		mm.try_buy(id, "kestrel")
		mm.try_buy(id, "smoke")
	_to_live()
	mm._apply_damage("def", "att", 200, "kestrel", {}, Vector3.ZERO, "body")
	_run(14.5)
	eq(mm.phase, "round_end", "with a kill it lasts 14.6 s")
	_run(0.2)
	eq(mm.phase, "buy", "then the next round")
	eq([mm.combatants["att"]["primary_weapon"], mm.combatants["att"]["secondary_weapon"]], ["", "shrike"], "the dead player is back on the Shrike")
	eq(mm.combatants["att"]["smokes"], 0, "and lost the smoke")
	eq(mm.combatants["def"]["primary_weapon"], "kestrel", "the survivor keeps the rifle")
	eq(mm.combatants["def"]["smokes"], 1, "and the smoke")
	eq(mm.combatants["att"]["alive"], true, "everyone is alive again")

func test_plant_defuse_and_explosion() -> void:
	_setup("snd", {}, [["att", "attack"], ["def", "defense"]])
	_arena()
	_to_live()
	eq(mm.combatants["att"]["has_bomb"], true, "the only attacker carries the bomb")
	_place("att", Vector3(20, 0, 20))
	_place("def", Vector3(40, 0, -40))
	_press("att", {"interact": true})
	_run(4.0)
	eq(mm.phase, "live", "no planting outside a site")
	_place("att", Vector3(0, 0, 1))
	_run(3.1)
	eq(mm.phase, "live", "planting takes 3.2 s: not yet at 3.1")
	_run(0.2)
	eq(mm.phase, "bomb_planted", "planted at 3.2 s")
	eq(mm.combatants["att"]["money"], 800 + 300, "the planter gets 300")
	between(mm.bomb["fuse"], 39.8, 40.0, "the fuse is 40 s")
	_press("att", {})
	# Defuse without a kit: 5.5 s, only within 2.2 m
	_place("def", Vector3(3.5, 0, 1))
	_press("def", {"interact": true})
	_run(1.0)
	eq(mm.bomb["defuse_progress"], 0.0, "too far to defuse at 3.5 m")
	_place("def", Vector3(1.5, 0, 1))
	_run(5.4)
	eq(mm.phase, "bomb_planted", "5.5 s without a kit: not yet at 5.4")
	_run(0.2)
	eq(mm.phase, "round_end", "defused")
	eq(mm.last_round_winner, "defense", "a defuse wins it for the defence")
	eq(mm.combatants["def"]["money"], 800 + 300 + 3500, "defuser 300, round 3500")
	eq(mm.combatants["att"]["money"], 800 + 300 + 1400 + 800, "losers who planted get the loss bonus and 800")

func test_defuse_kit_and_detonation() -> void:
	_setup("snd", {}, [["att", "attack"], ["def", "defense"]])
	_arena()
	mm.try_buy("def", "defuse_kit")
	_to_live()
	_place("att", Vector3(0, 0, 1))
	_place("def", Vector3(1.5, 0, 1))
	_press("att", {"interact": true})
	_run(3.3)
	_press("att", {})
	_press("def", {"interact": true})
	_run(3.4)
	eq(mm.phase, "bomb_planted", "3.5 s with a kit: not yet at 3.4")
	_press("def", {})
	_run(0.2)
	eq(mm.bomb["defuse_progress"], 0.0, "letting go loses the defuse")
	_place("def", Vector3(60, 0, 60))
	_place("att", Vector3(5, 0, 1))
	_run(40.0 - 3.6 - 0.3)
	eq(mm.phase, "bomb_planted", "the bomb has not gone off before 40 s")
	_run(0.4)
	eq(mm.phase, "round_end", "it goes off at 40 s")
	eq(mm.last_round_winner, "attack", "detonation wins it for the attack")
	eq(mm.combatants["att"]["alive"], false, "standing 5 m from the bomb is fatal (180 at the centre, 18 m)")
	eq(mm.combatants["def"]["alive"], true, "85 m away is safe")

func test_half_time_and_first_to_seven() -> void:
	_setup("snd", {"buy_time": 0.1, "round_time": 0.2}, [["att", "attack"], ["def", "defense"]])
	var ended := []
	var on_end := func(w: String, _s: Array) -> void: ended.append(w)
	mm.match_ended.connect(on_end)
	for r in 6:
		eq(mm.combatants["att"]["team"], "attack", "sides hold through round %d" % (r + 1))
		_until("round_end")
		_until("buy")
	eq(mm.round_number, 7, "round 7 follows six rounds")
	eq(mm.combatants["att"]["team"], "defense", "sides swap at half-time")
	eq([mm.score_attack, mm.score_defense], [6, 0], "the score follows the players to their new side")
	eq(mm.combatants["att"]["money"], 800, "money starts again at half-time")
	_until("round_end")
	eq(mm.score_defense, 1, "the new defence took it")
	_until("match_end")
	mm.match_ended.disconnect(on_end)
	eq(ended, ["attack"] if mm.score_attack >= 7 else ["defense"], "match_ended fired once with the winner")
	eq(maxi(mm.score_attack, mm.score_defense), 7, "first to seven")

func test_a_player_brings_an_operator_for_each_side() -> void:
	_setup("snd", {"buy_time": 0.1, "round_time": 0.2, "rounds_to_win": 3}, [["att", "attack"], ["def", "defense"]])
	var who := func() -> Array: return [mm.combatants["att"]["skin"], mm.combatants["def"]["skin"]]
	eq(who.call(), ["veto", "radar"], "who says nothing gets the first of each side")
	mm.set_look("att", {"attack": "vertigo", "defense": "tundra", "finishes": {"merlin": "gilt", "shrike": "gold", "bazooka": "ember"}})
	mm.set_look("def", {"attack": 7, "defense": "vertigo", "finishes": "all of them"})
	mm.set_look("nobody", {})
	eq([mm.combatants["att"]["finishes"], mm.combatants["def"]["finishes"]], [{"merlin": "gilt"}, {}], "only finishes that exist, on weapons that exist")
	eq(who.call(), ["veto", "radar"], "nobody changes in the middle of a round")
	_until("round_end")
	_until("buy")
	eq(who.call(), ["vertigo", "radar"], "the next round: the pick, and no attacker's operator among the defenders")
	_until("round_end")
	_until("buy")
	eq([mm.combatants["att"]["team"], who.call()], ["defense", ["tundra", "veto"]], "after the switch: the picks for the other side")
	var row: Dictionary = mm.build_roster()["players"][0]
	eq([row["skin"], row["finishes"]], ["tundra", {"merlin": "gilt"}], "and every machine is told")

func test_the_pick_in_the_menu_is_who_the_host_plays() -> void:
	_setup("snd", {})
	var was: Dictionary = UIPrefs.operators.duplicate()
	UIPrefs.operators["attack"] = "vertigo"
	UIPrefs._push_operators() # (what the menu does, without writing the owner's settings)
	mm.dedicated = false
	mm.start_match("freeplay", "ribeira", {"freeplay_bots": "none"})
	eq(mm.local_combatant()["skin"], "vertigo", "the operator picked in the menu")
	UIPrefs.operators = was
	UIPrefs._push_operators()
	mm.start_match("freeplay", "ribeira", {"freeplay_bots": "none"})
	eq(mm.local_combatant()["skin"], was["attack"], "and another pick counts from the next match on")
	mm.stop_match()
	mm.dedicated = true

func test_streaks() -> void:
	_setup("snd", {}, [["att", "attack"], ["def", "defense"], ["d2", "defense"], ["d3", "defense"]])
	_arena()
	_to_live()
	var a: Dictionary = mm.combatants["att"]
	mm._add_streak_score(a, 100)
	mm._add_streak_score(a, 100)
	eq(a["streaks"], [], "200 points: nothing yet")
	mm._add_streak_score(a, 100)
	eq(a["streaks"], ["kite"], "300 earns the Kite")
	mm._add_streak_score(a, 200)
	eq(a["streaks"], ["kite", "stoop"], "500 earns the Stoop")
	mm._add_streak_score(a, 300)
	eq(a["streaks"], ["kite", "stoop", "emp"], "800 earns the EMP")
	eq(a["streak_score"], 0, "and the count starts again")
	_press("att", {"use_streak": "kite"})
	_step()
	between(mm.intel["attack"]["kite"], 5.9, 6.0, "the Kite lasts 6 s for the whole side")
	_press("att", {"use_streak": "stoop"})
	_step()
	between(a["overdrive"], 9.9, 10.0, "the Stoop lasts 10 s")
	mm.get_body("att").boost = 10.0
	_press("att", {})
	_step()
	eq(a["boost"], 100.0, "the Stoop keeps the thruster full")

func test_flash_and_smoke() -> void:
	_setup("snd", {}, [["att", "attack"], ["def", "defense"], ["d2", "defense"]])
	var m := _arena()
	m.add_box(Vector3(-6, 0, -1), Vector3(6, 5, 0), false, "wall")
	mm.combatants["att"]["money"] = 5000
	mm.try_buy("att", "flash")
	mm.try_buy("att", "smoke")
	_to_live()
	_place("att", Vector3(0, 0, 12))
	_place("def", Vector3(3, 0, 6))    # this side of the wall, looking at the throw
	_place("d2", Vector3(0, 0, -6))    # behind the wall
	_press("def", {"yaw": 0.0})
	var bounces := []
	var on_b := func(_id: int, pos: Vector3, _speed: float) -> void: bounces.append(pos)
	mm.grenade_bounced.connect(on_b)
	_throw("att", "flash", 0.0, 0.1)
	_step()
	_press("att", {"yaw": 0.0, "pitch": 0.1})
	eq(mm.grenades.size(), 1, "a flash is in the air")
	eq(mm.combatants["att"]["flashes"], 0, "and off the belt")
	_run(1.3 - (1.35 - float(mm.grenades[0]["remaining"]))) # the fuse runs from the moment it left the hand
	mm.grenade_bounced.disconnect(on_b)
	ok(not bounces.is_empty(), "it bounced")
	ok(bounces.is_empty() or bounces[0].z > -0.1, "off the near face of the wall, not through it")
	eq(mm.grenades.size(), 1, "still there at 1.3 s")
	_run(0.1)
	eq(mm.grenades.size(), 0, "gone off at 1.35 s")
	ok(mm.combatants["def"]["flash_blind"] > 0.2, "blinds someone facing it (%.2f)" % float(mm.combatants["def"]["flash_blind"]))
	eq(mm.combatants["d2"]["flash_blind"], 0.0, "but not through a wall")
	eq(mm.combatants["def"]["hp"], 100, "and hurts nobody")
	mm.wind = Vector3.ZERO # still air: the full fifteen seconds (wind and open ground are in test_ideas)
	_throw("att", "smoke", 0.0, 0.1)
	_run(1.6)
	ok(mm.grenades.size() == 1 and mm.grenades[0]["active"], "the smoke has opened")
	_run(2.0)
	between(mm.grenades[0]["radius"], 4.79, 4.81, "it grows to 4.8 m")
	var g: Vector3 = mm.grenades[0]["pos"]
	ok(mm.smoke_blocks(g + Vector3(-8, 1, 0), g + Vector3(8, 1, 0)), "and blocks a line through it")
	_run(12.5)
	eq(mm.grenades.size(), 1, "still up just before 15 s")
	_run(0.4)
	eq(mm.grenades.size(), 0, "and clears after 15 s")

func test_molly_burns_over_time_and_never_bursts() -> void:
	_setup("snd", {}, [["att", "attack"], ["def", "defense"], ["mate", "attack"]])
	var m := _arena()
	m.add_box(Vector3(-6, 0, -3.4), Vector3(6, 4, -3.0), false, "wall")
	mm.combatants["att"]["money"] = 5000
	mm.try_buy("att", "molly")
	_to_live()
	_place("att", Vector3(0, 0, 14))
	_place("def", Vector3(0, 0, 0))
	_place("mate", Vector3(1.0, 0, 0.5))
	var fire := [PackedVector3Array()]
	var on_f := func(_id: int, cells: PackedVector3Array, _s: float) -> void: fire[0] = cells
	mm.fire_updated.connect(on_f)
	# Lob it at the defender's feet
	_throw("att", "molly", 0.0, 0.28)
	_step()
	_press("att", {"yaw": 0.0, "pitch": 0.28})
	var lit := -1
	for i in 180:
		_step()
		if not mm.fires.is_empty():
			lit = i
			break
	ok(lit > 0, "it lights when it meets the floor")
	var centre: Vector3 = fire[0][0] if not fire[0].is_empty() else Vector3.ZERO
	note("the bottle broke %.1f m from the thrower after %.2f s" % [centre.distance_to(Vector3(0, 0, 14)), lit * T])
	_place("def", centre)
	_place("mate", centre + Vector3(0.4, 0, 0))
	eq(mm.combatants["def"]["hp"], 100, "no burst: nobody is hurt the moment it breaks")
	_run(0.5)
	var after_half: int = mm.combatants["def"]["hp"]
	between(float(after_half), 84.0, 96.0, "half a second in the fire costs about ten")
	_run(1.5)
	var after_two: int = mm.combatants["def"]["hp"]
	between(float(after_two), 25.0, 45.0, "two seconds costs about sixty-five")
	eq(mm.combatants["mate"]["hp"], 100, "a team-mate of the thrower does not burn")
	ok(fire[0].size() >= 7, "it has spread over the ground (%d patches)" % fire[0].size())
	for cell in fire[0]:
		ok(cell.z > -3.0, "but not through the wall")
	# Step out: the burning stops at once
	_place("def", centre + Vector3(0, 0, 9))
	_run(1.0)
	eq(mm.combatants["def"]["hp"], after_two, "out of the fire nothing more is lost")
	# The thrower burns in their own fire
	_place("att", centre)
	_run(0.5)
	ok(mm.combatants["att"]["hp"] < 100, "the thrower burns in their own fire")
	_place("att", Vector3(0, 0, 14))
	_run(7.0 - 3.5 - 0.2)
	ok(not mm.fires.is_empty(), "still burning just before 7 s")
	_run(0.4)
	ok(mm.fires.is_empty(), "out after 7 s")
	mm.fire_updated.disconnect(on_f)

func test_smoke_puts_fire_out_and_fire_kills_slowly() -> void:
	_setup("snd", {}, [["att", "attack"], ["def", "defense"], ["d2", "defense"]])
	_arena()
	mm.combatants["att"]["money"] = 5000
	mm.try_buy("att", "molly")
	mm.try_buy("att", "smoke")
	_to_live()
	mm.wind = Vector3.ZERO # still air: the smoke stays where it lands
	_place("att", Vector3(0, 0, 14))
	_place("def", Vector3(30, 0, 30))
	_place("d2", Vector3(40, 0, 30))
	_throw("att", "molly", 0.0, 0.28)
	_step()
	_press("att", {"yaw": 0.0, "pitch": 0.28})
	_run(2.5)
	ok(not mm.fires.is_empty(), "burning")
	var centre: Vector3 = mm.fires.values()[0]["cells"][0]
	_place("def", centre)
	var t := 0.0
	while mm.combatants["def"]["alive"] and t < 6.0:
		_step()
		t += T
	between(t, 2.4, 3.4, "standing in it kills in about three seconds, not at once")
	eq(mm.kill_feed[0]["weapon"], "Molly", "the kill feed names the molly")
	eq(mm.combatants["att"]["money"], 5000 - 300 - 225 + 300, "a molly kill pays 300")
	# Now the smoke, thrown the same way, lands on the fire and puts it out
	_throw("att", "smoke", 0.0, 0.28)
	_step()
	_press("att", {"yaw": 0.0, "pitch": 0.28})
	_run(2.2)
	ok(mm.fires.is_empty(), "smoke puts the fire out")

func test_free_for_all() -> void:
	_setup("ffa", {"fill_bots": true, "ffa_kills": 30})
	eq(mm.combatants.size(), 15, "fifteen players")
	var ids: Array = mm.combatants.keys()
	var a: Dictionary = mm.combatants[ids[0]]
	var v: Dictionary = mm.combatants[ids[1]]
	eq(a["primary_weapon"], "peregrine", "everyone has the Kairos")
	eq(mm.phase, "live", "no buy phase")
	ok(mm.are_enemies(ids[0], ids[1]), "everyone is an enemy")
	# Spawns are spread out
	var closest := INF
	for i in ids.size():
		for j in range(i + 1, ids.size()):
			closest = minf(closest, mm.combatants[ids[i]]["pos"].distance_to(mm.combatants[ids[j]]["pos"]))
	ok(closest > 5.0, "nobody spawns on top of anyone (closest pair %.1f m)" % closest)
	eq(mm._can_damage(ids[0], v), false, "a fresh spawn is shielded for 1.5 s")
	v["spawn_shield"] = 0.0
	eq(mm._can_damage(ids[0], v), true, "and then is not")
	mm._apply_damage(ids[0], ids[1], 500, "peregrine", {}, Vector3.ZERO, "head")
	eq(v["alive"], false, "dead")
	eq(a["money"], 800, "no money in free for all")
	eq(a["streaks"], [], "no streaks in free for all")
	var died_at: Vector3 = v["pos"]
	for i in 121:
		v["respawn_timer"] = minf(v["respawn_timer"], 2.0 - i * T) # whatever else happens this tick
		if v["alive"]:
			break
		_step()
	eq(v["alive"], true, "a bot is back within 2 s")
	ok(v["pos"].distance_to(died_at) > 3.0, "somewhere else")
	a["kills"] = 29
	a["alive"] = true
	v["spawn_shield"] = 0.0
	mm._apply_damage(ids[0], ids[1], 500, "peregrine", {}, Vector3.ZERO, "head")
	eq(mm.phase, "round_end", "thirty kills ends it")
	_until("match_end", 14.7)
	eq(mm.match_winner, a["name"], "for the player who got them")

func test_bots_finish_search_and_destroy() -> void:
	# Bots only. A short match by default, the full first-to-seven with --full.
	var to_win := 7 if full else 2
	_setup("snd", {"fill_bots": true, "rounds_to_win": to_win, "buy_time": 2.0})
	var t0 := Time.get_ticks_msec()
	var plants := [0]
	var defuses := [0]
	var booms := [0]
	var nades := {"flash": 0, "smoke": 0, "molly": 0}
	var on_bomb := func(state: String, _p: Vector3, _s: String, _t: float) -> void:
		if state == "planted": plants[0] += 1
		elif state == "defused": defuses[0] += 1
		elif state == "exploded": booms[0] += 1
	var on_nade := func(_i: int, t: String, _o: String, _p: Vector3) -> void: nades[t] += 1
	mm.bomb_state_changed.connect(on_bomb)
	mm.grenade_thrown.connect(on_nade)
	var ticks := 0
	var wall := 0
	var thrust := 0
	var slide := 0
	var limit := 60 * 150 * (to_win * 2 - 1)
	while mm.phase != "match_end" and ticks < limit:
		_step()
		ticks += 1
		for c: Dictionary in mm.combatants.values():
			if c["alive"]:
				if c["move_state"].begins_with("wallrun"): wall += 1
				elif c["move_state"] == "sliding": slide += 1
				if c["thrusting"]: thrust += 1
	mm.bomb_state_changed.disconnect(on_bomb)
	mm.grenade_thrown.disconnect(on_nade)
	var ms := Time.get_ticks_msec() - t0
	eq(mm.phase, "match_end", "the match finished")
	ok(mm.match_winner == "attack" or mm.match_winner == "defense", "with a winner (%s)" % mm.match_winner)
	eq(maxi(mm.score_attack, mm.score_defense), to_win, "first to %d" % to_win)
	note("%d-%d in %d rounds, %.0f s of play in %.1f s (%.0f microseconds a tick for ten bots)" % [mm.score_attack, mm.score_defense, mm.round_number, ticks * T, ms / 1000.0, ms * 1000.0 / maxi(1, ticks)])
	note("plants %d, defuses %d, detonations %d, grenades %s; bot-seconds wall-running %.1f, sliding %.1f, on the thruster %.1f" % [plants[0], defuses[0], booms[0], str(nades), wall * T, slide * T, thrust * T])
	var kills := 0
	for c: Dictionary in mm.combatants.values():
		kills += int(c["kills"])
	ok(kills > 0, "bots killed each other (%d kills)" % kills)

func test_bots_finish_free_for_all() -> void:
	var target := 30 if full else 8
	_setup("ffa", {"fill_bots": true, "ffa_kills": target})
	var t0 := Time.get_ticks_msec()
	var ticks := 0
	while mm.phase != "match_end" and ticks < 60 * 600:
		_step()
		ticks += 1
	var ms := Time.get_ticks_msec() - t0
	eq(mm.phase, "match_end", "free for all finished")
	ok(mm.match_winner != "", "with a winner")
	var top: Dictionary = mm.get_ranked_scoreboard()[0]
	eq(top["kills"], target, "the winner has %d kills" % target)
	eq(top["name"], mm.match_winner, "and tops the table")
	note("first to %d took %.0f s of play, %.1f s to run (%.0f microseconds a tick for fifteen bots)" % [target, ticks * T, ms / 1000.0, ms * 1000.0 / maxi(1, ticks)])
	mm.stop_match()
	mm.auto_tick = true
	mm.dedicated = false

func test_the_shrike_aims_in_a_fifth_of_a_second() -> void:
	_setup("snd", {"buy_time": 0.5}, [["att", "attack"], ["def", "defense"]])
	_arena()
	_to_live()
	_press("att", {"ads": true})
	_press("def", {})
	_run(0.2)
	eq(mm.combatants["att"]["ads_progress"], 1.0, "fully aimed 0.2 s after the key went down")
	_press("att", {})
	_run(0.1)
	eq(mm.combatants["att"]["ads_progress"], 0.0, "and out again in half that")

func test_any_action_cancels_an_inspect() -> void:
	var pc: GDScript = load("res://scripts/player/PlayerController.gd")
	var idle := MoveInput.new()
	idle.forward = 1.0
	ok(not pc.blocks_inspect(idle, false), "walking leaves an inspect alone")
	ok(pc.blocks_inspect(idle, true), "reloading: no inspect")
	for key: String in ["ads", "fire", "fire_pressed", "reload", "interact"]:
		var inp := MoveInput.new()
		inp.set(key, true)
		ok(pc.blocks_inspect(inp, false), "%s cancels an inspect and stops one starting" % key)
	var run := MoveInput.new()
	run.sprint = true
	run.forward = 1.0
	ok(not pc.blocks_inspect(run, false), "sprinting leaves an inspect alone")
	var swap := MoveInput.new()
	swap.select_slot = "melee"
	ok(pc.blocks_inspect(swap, false), "switching weapon cancels it")
	var nade := MoveInput.new()
	nade.throw_grenade = "flash"
	ok(pc.blocks_inspect(nade, false), "throwing cancels it")

func test_knife_strikes_immediately_while_sprinting() -> void:
	_setup("snd", {"buy_time": 0.5}, [["att", "attack"], ["def", "defense"]])
	_arena()
	_to_live()
	_place("att", Vector3(0, 0, 10))
	_place("def", Vector3(0, 0, 5))
	_press("att", {"select_slot": "melee", "yaw": 0.0})
	_step()
	_press("att", {"forward": 1.0, "sprint": true, "yaw": 0.0})
	_run(0.5)
	ok(mm.combatants["att"]["sprinting"], "sprinting with knife")
	_place("def", mm.combatants["att"]["pos"] + Vector3(0, 0, -1.5))
	var hp_before: int = mm.combatants["def"]["hp"]
	_press("att", {"forward": 1.0, "sprint": true, "yaw": 0.0, "fire": true, "fire_pressed": true})
	_step()
	ok(mm.combatants["def"]["hp"] < hp_before, "knife slash lands immediately while sprinting")

func test_free_play_never_ends_and_everything_is_free() -> void:
	_setup("freeplay", {"freeplay_bots": "targets", "freeplay_bot_count": 3}, [["me", "attack"]])
	var ends := [0]
	var on_phase := func(p: String) -> void:
		if p == "round_end" or p == "match_end": ends[0] += 1
	mm.phase_changed.connect(on_phase)
	var me: Dictionary = mm.combatants["me"]
	var money: int = me["money"]
	eq(mm.phase, "live", "live from the first moment, no buy phase")
	eq(mm.team_ids("defense").size(), 3, "three bots as asked")
	ok(me["has_bomb"], "the player carries the bomb")
	# The armory is open in the middle of play, and nothing costs anything
	for item: String in ["peregrine", "molly", "flash", "smoke", "defuse_kit", "streak_kite", "streak_stoop", "streak_emp"]:
		ok(mm.try_buy("me", item)["ok"], "bought %s outside any buy phase" % item)
	eq(me["money"], money, "money did not drop")
	eq(me["primary_weapon"], "peregrine", "holding the Kairos")
	eq([me["mollies"], me["flashes"], me["smokes"]], [2, 2, 2], "utility filled to the limit")
	eq(me["streaks"].size(), 3, "all three streaks in hand")
	_throw("me", "flash", 0.0, 0.0)
	_run(0.1)
	eq(me["flashes"], 1, "threw one")
	ok(mm.try_buy("me", "flash")["ok"], "buying again refills")
	eq(me["flashes"], 2, "back to two")
	# Passive bots stand where they are
	var bot: String = mm.team_ids("defense")[0]
	var at: Vector3 = mm.combatants[bot]["pos"]
	_press("me", {})
	_run(3.0)
	ok(mm.combatants[bot]["pos"].distance_to(at) < 0.05, "a passive bot did not move")
	# Killing all of them ends nothing, and they come back
	for id: String in mm.team_ids("defense"):
		mm._apply_damage("me", id, 500, "peregrine", {}, me["pos"], "body")
	_run(1.0)
	eq(mm.phase, "live", "every bot dead and the session goes on")
	_run(2.0)
	ok(mm.combatants[bot]["alive"], "the bot came back")
	# The bomb: plant, let it blow, and it is in hand again
	mm.config["bomb_fuse"] = 2.0
	_arena()
	_place("me", Vector3(1, 0, 1))
	_press("me", {"interact": true})
	_run(mm.PLANT_TIME_SEC + 0.2)
	eq(mm.phase, "bomb_planted", "planted")
	_press("me", {})
	_place("me", Vector3(70, 0, 70))
	_run(2.5)
	eq(mm.phase, "live", "it went off and play goes on")
	ok(me["has_bomb"], "the bomb is back in hand")
	# Plant and defuse it yourself
	mm.config["bomb_fuse"] = 40.0
	_place("me", Vector3(1, 0, 1))
	_press("me", {"interact": true})
	_run(mm.PLANT_TIME_SEC + 0.2)
	eq(mm.phase, "bomb_planted", "planted again")
	_run(1.0)
	eq(me["defusing"], 0.0, "still holding the key from the plant: no defuse yet")
	_press("me", {})
	_run(0.1)
	_press("me", {"interact": true})
	_run(mm.DEFUSE_TIME_KIT + 0.3)
	eq(mm.phase, "live", "defused, and play goes on")
	ok(me["has_bomb"], "with the bomb in hand once more")
	# Dying: back in a moment, where you fell, with the same kit
	var fell: Vector3 = me["pos"]
	mm._apply_damage(bot, "me", 500, "shrike", {}, fell, "body")
	_press("me", {})
	_run(1.5)
	ok(me["alive"], "back alive within a second and a half")
	ok(me["pos"].distance_to(fell) < 1.0, "where they fell")
	eq(me["primary_weapon"], "peregrine", "still holding the Kairos")
	eq(me["money"], money, "money never dropped")
	mm.set_freeplay_bots("none")
	eq(mm.team_ids("defense").size(), 0, "bots removed mid-session")
	mm.set_freeplay_bots("fighting", 9)
	eq(mm.team_ids("defense").size(), 9, "nine bots added mid-session")
	_run(5.0)
	eq(ends[0], 0, "no round end and no match end ever fired")
	mm.phase_changed.disconnect(on_phase)

func test_a_host_with_guests_plays_again_and_alone_the_end_screen_stays() -> void:
	_setup("snd", {"buy_time": 0.1, "round_time": 0.2, "rounds_to_win": 1}, [["att", "attack"], ["def", "defense"]])
	mm.dedicated = false
	var keep: String = mm.local_id
	mm.local_id = "att" # the host plays too (or the restart would add a third player)
	_until("match_end", 8.0) # one round wins it
	var starts := [0]
	var on_start := func(_m: String, _map: String) -> void: starts[0] += 1
	mm.match_started.connect(on_start)
	_run(14.5)
	mm.match_started.disconnect(on_start)
	eq(starts[0], 1, "with a guest the match starts again after the end screen")
	eq(mm.map_id, "ribeira", "S&D stays on Ribeira after match end")
	mm.remove_player("def")
	for i in 40:
		if mm.phase == "match_end": break
		_run(0.5)
	if mm.phase == "match_end":
		_run(20.0)
		eq(mm.phase, "match_end", "alone, the end screen stays until the player chooses")
		mm.start_match("snd", "ribeira")
		eq([mm.phase, mm.round_number, mm.score_attack + mm.score_defense], ["buy", 1, 0], "PLAY AGAIN starts a clean match")
	else:
		ok(false, "the second match did not end (phase %s)" % mm.phase)
	mm.dedicated = true
	mm.local_id = keep

func test_sniper_rifles_have_no_hip_crosshair() -> void:
	for id: String in db.WEAPONS:
		eq(db.WEAPONS[id]["hip_crosshair"], id in ["shrike", "estalo", "fagulha", "knife", "butterfly"], "%s hip crosshair" % id)

func test_plant_area_is_the_painted_loop() -> void:
	for id: String in ["ribeira", "sandgate", "freight", "nexus_skyline"]:
		var m := MapData.load_map(id)
		for s: Dictionary in m.bomb_sites:
			var tag := "%s %s" % [id, s["id"]]
			ok(s.has("loop"), tag + " has a loop")
			var mid: Vector3 = (s["min"] + s["max"]) * 0.5
			for q: Vector2 in s["loop"]:
				var p := Vector3(q.x, s["min"].y, q.y)
				if m.site_at(p.lerp(mid, 0.04)).get("id", "") != s["id"] or not m.site_at(p.lerp(mid, -0.04)).is_empty():
					ok(false, "%s: the line at %s is not the edge of the plant area" % [tag, p])
			for q: Dictionary in m.bot_plan.get("plant", {}).get(s["id"], []):
				eq(m.site_at(Vector3(q["x"], q["y"], q["z"])).get("id", ""), s["id"], tag + ": bots plant inside the line")

func test_free_for_all_goes_to_forty() -> void:
	var fresh: Node = load("res://scripts/game/MatchManager.gd").new()
	eq([fresh.config["ffa_kills"], tree.root.get_node("WeaponDB").FFA_KILLS_TO_WIN], [40, 40], "kills to win, unless the match says otherwise")
	fresh.free()

func test_ffa_gun_selection_and_respawn_persistence() -> void:
	_setup("ffa", {"fill_bots": false}, [["me", ""], ["foe", ""]])
	_arena()
	var me: Dictionary = mm.combatants["me"]
	eq([me["primary_weapon"], me["secondary_weapon"]], ["peregrine", "shrike"], "FFA starts with Kairos and Shrike by default")
	for wid: String in ["merlin", "kestrel", "harrier", "peregrine", "acor", "brecha", "virote"]:
		ok(mm.try_buy("me", wid)["ok"], "FFA lets player pick primary %s while alive" % wid)
		eq([me["primary_weapon"], me["active_slot"], me["ammo"]], [wid, "primary", int(db.WEAPONS[wid]["mag_size"])], "%s equipped with full mag" % wid)
	for sec: String in ["shrike", "estalo", "fagulha"]:
		ok(mm.try_buy("me", sec)["ok"], "FFA lets player pick sidearm %s while alive" % sec)
		eq([me["secondary_weapon"], me["active_slot"], me["ammo"]], [sec, "secondary", int(db.WEAPONS[sec]["mag_size"])], "%s equipped with full mag" % sec)
	for bad: String in ["molly", "defuse_kit", "knife"]:
		eq(mm.try_buy("me", bad)["ok"], false, "FFA rejects disallowed item %s" % bad)
	ok(mm.try_buy("me", "harrier")["ok"], "switch to Tormenta")
	ok(mm.try_buy("me", "fagulha")["ok"], "switch sidearm to Fagulha")
	# Unlimited reserve ammo for both sniper and sidearm in FFA
	var start_res: int = me["reserve"]
	_press("me", {"yaw": 0.0, "fire": true, "fire_pressed": true})
	_step()
	_press("me", {"yaw": 0.0, "reload": true})
	_run(float(db.WEAPONS["fagulha"]["reload_time"]) + 0.3)
	eq(me["reserve"], start_res, "FFA sidearm keeps unlimited reserve ammo after reload")
	mm._apply_damage("foe", "me", 500, "peregrine", {}, Vector3.ZERO, "body")
	eq(me["alive"], false, "player died")
	mm.request_respawn("me")
	_run(0.05)
	eq([me["alive"], me["primary_weapon"], me["secondary_weapon"], me["ammo"]], [true, "harrier", "fagulha", int(db.WEAPONS["harrier"]["mag_size"])], "respawn keeps chosen Tormenta and Fagulha")
	mm._apply_damage("foe", "me", 500, "peregrine", {}, Vector3.ZERO, "body")
	eq(me["alive"], false, "player died again")
	ok(mm.try_buy("me", "merlin")["ok"], "can switch sniper to Pilum while dead")
	ok(mm.try_buy("me", "estalo")["ok"], "can switch sidearm to Estalo while dead")
	mm.request_respawn("me")
	_run(0.05)
	eq([me["alive"], me["primary_weapon"], me["secondary_weapon"], me["ammo"]], [true, "merlin", "estalo", int(db.WEAPONS["merlin"]["mag_size"])], "respawns with newly chosen Pilum and Estalo")

func test_ffa_prep_countdown_freezes_players_and_goes_live() -> void:
	_setup("ffa", {"fill_bots": false, "ffa_prep_time": 15.0}, [["me", ""], ["foe", ""]])
	_arena()
	_place("me", Vector3(0, 0, 10))
	_place("foe", Vector3(0, 0, 0))
	eq(mm.phase, "buy", "FFA starts in buy/prep phase when ffa_prep_time > 0")
	between(mm.phase_timer, 14.9, 15.1, "15-second countdown")
	ok(mm.try_buy("me", "kestrel")["ok"], "can pick sniper during prep countdown")
	ok(mm.try_buy("me", "estalo")["ok"], "can pick sidearm during prep countdown")
	var start_pos: Vector3 = mm.combatants["me"]["pos"]
	_press("me", {"forward": 1.0, "sprint": true, "yaw": 0.0})
	_run(2.0)
	eq(mm.combatants["me"]["pos"], start_pos, "player stays frozen during FFA countdown")
	eq(mm._can_damage("me", mm.combatants["foe"]), false, "cannot deal damage during FFA countdown")
	_run(13.2)
	eq(mm.phase, "live", "FFA goes live after 15 seconds")
	_press("me", {"forward": 1.0, "yaw": 0.0})
	_run(0.5)
	ok(mm.combatants["me"]["pos"].distance_to(start_pos) > 0.5, "player moves freely once live")

func test_match_report_payload_and_career_kda() -> void:
	var main_script := load("res://scripts/game/Main.gd")
	var prof: Dictionary = mm.new_profile()
	eq([prof.get("deaths", -1), prof.get("assists", -1)], [0, 0], "new profile tracks career deaths and assists")
	var bots_only := [{"name": "Bot1", "team": "ffa", "kills": 10, "deaths": 2, "assists": 1, "is_bot": true}]
	eq(main_script.build_match_report_payload("Bot1", bots_only, "ffa", "ribeira", 120, "eu-1"), {}, "skips bot-only matches")
	var mixed := [
		{"name": "BotA", "team": "ffa", "kills": 30, "deaths": 5, "assists": 2, "is_bot": true},
		{"name": "RAVN", "team": "ffa", "kills": 24, "deaths": 6, "assists": 3, "is_bot": false},
	]
	eq(main_script.build_match_report_payload("RAVN", mixed, "freeplay", "ribeira", 120, "eu-1"), {}, "skips freeplay matches")
	var rep: Dictionary = main_script.build_match_report_payload("RAVN", mixed, "ffa", "freight", 305, "eu-2")
	eq([rep.get("mode"), rep.get("map_id"), rep.get("winner"), rep.get("duration_s"), rep.get("server_id")],
		["ffa", "freight", "RAVN", 305, "eu-2"], "reports human match metadata")
	eq(rep["players"][0], {"name": "RAVN", "kills": 24, "deaths": 6, "assists": 3, "score": 2400, "team": "ffa"},
		"prioritizes human player first with deaths and assists")

func test_bomb_carrier_randomizes_and_can_be_dropped() -> void:
	mm.dedicated = true
	mm.start_match("snd", "ribeira", {"fill_bots": true, "buy_time": 10.0})
	var seen := {}
	var prev := ""
	for r in 8:
		var cid: String = mm.bomb["carrier_id"]
		ok(cid != "", "round %d has a bomb carrier" % (r + 1))
		if r > 0:
			ok(cid != prev, "bomb carrier does not repeat back to back (%s)" % cid)
		seen[cid] = true
		prev = cid
		mm._start_next_round()
	ok(seen.size() >= 2, "bomb spreads across multiple attackers")
	# Drop bomb during live phase with pickup grace cooldown
	var carrier: String = mm.bomb["carrier_id"]
	var mate := ""
	for id: String in mm.team_ids("attack"):
		if id != carrier:
			mate = id
			break
	mm.phase = "live"
	mm._priv[carrier]["brain"] = null
	seqs[carrier] = int(mm.combatants[carrier]["last_seq"])
	_press(carrier, {"drop_bomb": true})
	_step()
	eq([mm.bomb["status"], mm.combatants[carrier]["has_bomb"]], ["dropped", false], "carrier drops the bomb")
	# Immediate ticks do not re-pick it up for the dropper
	for i in 10:
		_press(carrier, {})
		_step()
	eq(mm.combatants[carrier]["has_bomb"], false, "dropper does not immediately re-pick up bomb")
	# Teammate walking onto it picks it up right away
	mm._priv[mate]["brain"] = null
	seqs[mate] = int(mm.combatants[mate]["last_seq"])
	var bpos: Vector3 = mm.bomb["pos"]
	_place(mate, bpos)
	_press(mate, {})
	_step()
	eq([mm.bomb["status"], mm.bomb["carrier_id"], mm.combatants[mate]["has_bomb"]], ["carried", mate, true], "teammate picks up dropped bomb")

func test_m95_thermal_sight_charges_when_still_and_drains_on_move_or_unscope() -> void:
	_setup("snd", {}, [["me", "attack"], ["mate", "attack"], ["foe", "defense"]])
	_arena()
	_to_live()
	var keep: String = mm.local_id
	mm.local_id = "me"
	mm.give_weapon("me", "harrier")
	mm.combatants["me"]["active_slot"] = "primary"
	mm.combatants["me"]["gun_slot"] = "primary"
	mm.combatants["me"]["ads_progress"] = 1.0
	mm.combatants["me"]["thermal"] = 0.0
	_press("me", {"ads": true})
	_run(2.3)
	between(float(mm.combatants["me"]["thermal"]), 0.95, 1.0, "M95 .50 thermal charges while still and scoped")
	ok(mm.thermal_strength_for("foe") > 0.9, "enemy receives thermal highlight")
	eq(mm.thermal_strength_for("mate"), 0.0, "ally never receives thermal highlight")
	var bm: MoveBody = mm.get_body("me")
	bm.vx = 4.0
	_press("me", {"ads": true, "forward": 1.0})
	_run(0.35)
	ok(float(mm.combatants["me"]["thermal"]) < 0.75, "moving drains thermal charge")
	_press("me", {"ads": false})
	_run(0.3)
	eq(float(mm.combatants["me"]["thermal"]), 0.0, "unscoping drains thermal rapidly")
	# Other snipers do not charge thermal
	mm.give_weapon("me", "peregrine")
	mm.combatants["me"]["ads_progress"] = 1.0
	mm.combatants["me"]["thermal"] = 0.0
	_press("me", {"ads": true})
	_run(1.5)
	eq(float(mm.combatants["me"]["thermal"]), 0.0, "non-M95 sniper has no thermal sight")
	mm.local_id = keep

func test_snd_buy_phase_resell_refunds_and_blocks_old_items() -> void:
	_setup("snd", {"buy_time": 20.0}, [["def", "defense"], ["att", "attack"]])
	var d: Dictionary = mm.combatants["def"]
	d["money"] = 8000
	var start_m: int = d["money"]
	ok(mm.try_buy("def", "kestrel")["ok"], "bought WA-200")
	ok(mm.try_buy("def", "defuse_kit")["ok"], "bought kit")
	ok(mm.try_buy("def", "smoke")["ok"], "bought smoke")
	ok(mm.try_buy("def", "estalo")["ok"], "bought DB-45")
	ok(MatchManager.can_sell(d, "kestrel"), "freshly bought rifle is sellable")
	ok(mm.try_sell("def", "kestrel")["ok"], "sold WA-200")
	eq(d["primary_weapon"], "", "selling primary removes it")
	ok(mm.try_sell("def", "defuse_kit")["ok"], "sold kit")
	eq(d["has_defuse_kit"], false, "kit removed")
	ok(mm.try_sell("def", "smoke")["ok"], "sold smoke")
	eq(d["smokes"], 0, "smoke removed")
	ok(mm.try_sell("def", "estalo")["ok"], "sold DB-45")
	eq(d["secondary_weapon"], WeaponDB.STARTER_WEAPON, "selling sidearm restores starter revolver")
	eq(d["money"], start_m, "100% refund restores starting money")
	# Carry over item from earlier round cannot be sold
	ok(mm.try_buy("def", "merlin")["ok"], "bought R700 Scout")
	mm._start_next_round()
	eq(d["primary_weapon"], "merlin", "survived rifle carries over")
	ok(not mm.try_sell("def", "merlin")["ok"], "cannot sell carried-over item from earlier round")
	# Cannot sell after buy phase ends
	ok(mm.try_buy("def", "smoke")["ok"], "bought smoke in round 2")
	mm.phase = "live"
	ok(not mm.try_sell("def", "smoke")["ok"], "cannot sell once live phase begins")

func test_full_util_buys_balanced_utility_and_supports_resell() -> void:
	_setup("snd", {"buy_time": 20.0}, [["def", "defense"], ["att", "attack"]])
	var d: Dictionary = mm.combatants["def"]
	var a: Dictionary = mm.combatants["att"]
	d["money"] = 5000
	a["money"] = 5000
	ok(mm.try_buy("def", "full_util")["ok"], "defense buys full utility")
	eq([d["has_defuse_kit"], d["smokes"], d["flashes"], d["mollies"]], [true, 2, 2, 2], "defense has kit and full grenades")
	eq(int(d["money"]), 5000 - (400 + 2 * (225 + 150 + 300)), "defense charged exact utility total")
	ok(not mm.try_buy("def", "full_util")["ok"], "already full utility returns false")
	ok(mm.try_sell("def", "smoke")["ok"], "individual smoke from full_util is resellable")
	eq(d["smokes"], 1, "one smoke refunded")
	# Attack has no kit
	ok(mm.try_buy("att", "full_util")["ok"], "attack buys full utility")
	eq([a["has_defuse_kit"], a["smokes"], a["flashes"], a["mollies"]], [false, 2, 2, 2], "attack buys 2/2/2 without kit")
	# Partial budget fills balanced kit first
	mm._start_next_round()
	var a2: Dictionary = mm.combatants["att"]
	a2["money"] = 700
	a2["smokes"] = 0; a2["flashes"] = 0; a2["mollies"] = 0
	ok(mm.try_buy("att", "full_util")["ok"], "partial budget buys what fits")
	eq([a2["smokes"], a2["flashes"], a2["mollies"]], [1, 1, 1], "balanced 1 smoke, 1 flash, 1 molly for $675")
	eq(int(a2["money"]), 25, "25 left over")
	ok(not mm.try_buy("att", "full_util")["ok"], "broke player cannot buy more utility")

func test_hold_interact_picks_up_dropped_enemy_weapon_and_swaps() -> void:
	_setup("snd", {"fill_bots": false}, [["att", "attack"], ["a2", "attack"], ["def", "defense"]])
	_arena()
	_to_live()
	_place("a2", Vector3(40, 0, 40))
	var a: Dictionary = mm.combatants["att"]
	var d: Dictionary = mm.combatants["def"]
	mm.give_weapon("att", "harrier")
	a["finishes"]["harrier"] = "gold"
	a["ammo"] = 3
	a["reserve"] = 9
	mm.give_weapon("def", "merlin")
	d["ammo"] = 4
	d["reserve"] = 12
	_place("att", Vector3(0, 0, 0))
	_place("def", Vector3(1.2, 0, 0))
	mm._apply_damage("def", "att", 200, "merlin", {}, d["pos"], "body")
	eq(mm.dropped_weapons.size(), 1, "killed enemy drops primary weapon")
	var drop: Dictionary = mm.dropped_weapons[0]
	eq([drop["weapon_id"], drop["ammo"], drop["reserve"], drop["finish"]], ["harrier", 3, 9, "gold"], "drop preserves weapon, ammo, and finish")
	# Release early cancels pickup without swapping
	_press("def", {"interact": true})
	_run(0.20)
	ok(float(d["pickup_progress"]) > 0.2 and d["primary_weapon"] == "merlin", "holding E shows progress before completion")
	_press("def", {})
	_step()
	eq([float(d["pickup_progress"]), d["primary_weapon"]], [0.0, "merlin"], "releasing E early cancels pickup")
	# Hold full duration swaps and drops previous primary
	_press("def", {"interact": true})
	_run(mm.PICKUP_TIME_SEC + 0.05)
	_press("def", {})
	eq([d["primary_weapon"], d["ammo"], d["reserve"], d["finishes"]["harrier"]], ["harrier", 3, 9, "gold"], "full E hold equips dropped gun with its ammo and finish")
	eq(mm.dropped_weapons.size(), 1, "previous gun dropped in place")
	eq(mm.dropped_weapons[0]["weapon_id"], "merlin", "dropped gun is the swapped-out primary")
	# Bomb defuse takes priority over a nearby dropped gun
	mm.phase = "bomb_planted"
	mm.bomb = {"status": "planted", "pos": d["pos"], "carrier_id": "", "site": "A", "fuse": 30.0, "fuse_total": 40.0, "defuse_progress": 0.0, "defuser_id": ""}
	mm._priv["def"]["pickup_cd"] = 0.0
	_press("def", {"interact": true})
	_run(0.20)
	ok(float(d["defusing"]) > 0.0 and float(d["pickup_progress"]) == 0.0, "defusing takes priority over weapon pickup")
	_press("def", {})

func test_per_round_kda_flush_does_not_double_count() -> void:
	_setup("snd", {"fill_bots": false}, [["att", "attack"], ["def", "defense"]])
	_arena()
	_to_live()
	var tmp := "user://test_kda_flush.cfg"
	mm.load_profile(tmp, true)
	mm.profile = mm.new_profile()
	mm.local_id = "att"
	mm._match_saved_deaths = 0
	mm._match_saved_assists = 0
	# Round 1: 1 kill, 1 death, 2 assists
	mm._profile_kill({"weapon_id": "merlin", "tags": [], "headshot": false, "distance": 12.0, "scope_s": 0.0, "victim_bot": false})
	mm.combatants["att"]["deaths"] = 1
	mm.combatants["att"]["assists"] = 2
	mm._note_event("round_started", [2])
	eq([int(mm.profile["kills"]), int(mm.profile["kda_kills"]), int(mm.profile["deaths"]), int(mm.profile["assists"])], [1, 1, 1, 2], "round 2 flushes round 1 deltas")
	# Round 2: another kill, +1 death, +1 assist -> total 2K, 2D, 3A
	mm._profile_kill({"weapon_id": "merlin", "tags": [], "headshot": false, "distance": 18.0, "scope_s": 0.0, "victim_bot": false})
	mm.combatants["att"]["deaths"] = 2
	mm.combatants["att"]["assists"] = 3
	mm._note_event("round_started", [3])
	eq([int(mm.profile["kills"]), int(mm.profile["kda_kills"]), int(mm.profile["deaths"]), int(mm.profile["assists"])], [2, 2, 2, 3], "round 3 flushes only delta without double counting")
	# End match + stop_match with no new deaths/assists must not double count
	mm._profile_match("attack")
	mm.stop_match()
	eq([int(mm.profile["kills"]), int(mm.profile["kda_kills"]), int(mm.profile["deaths"]), int(mm.profile["assists"])], [2, 2, 2, 3], "match end and stop_match preserve exact totals")
	mm.profile_path = ""
	if FileAccess.file_exists(tmp):
		DirAccess.remove_absolute(ProjectSettings.globalize_path(tmp))
