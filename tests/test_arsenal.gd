extends "res://tests/match_kit.gd"
## The arsenal: a rifle in slot 1, a sidearm in slot 2, the Karambit in slot 3, and what each new weapon does.

const TWO := [["att", "attack"], ["def", "defense"]]

func _slots(c: Dictionary) -> Array:
	return [c["primary_weapon"], c["secondary_weapon"], c["active_slot"]]

func _tap(slot: String) -> void:
	_press("att", {"yaw": 0.0, "select_slot": slot})
	_step()

# --- Slots ------------------------------------------------------------------------------------------------------

func test_every_weapon_has_a_slot_and_a_category() -> void:
	db = tree.root.get_node("WeaponDB")
	var where := {"sniper": "primary", "precision": "primary", "sidearm": "secondary", "melee": "melee"}
	var sorted := {}
	for id: String in db.WEAPONS:
		var spec: Dictionary = db.WEAPONS[id]
		if ok(where.has(spec["category"]), "%s has a known category" % id):
			eq(spec["slot"], where[spec["category"]], "%s sits in the slot of its category" % id)
			sorted[spec["category"]] = sorted.get(spec["category"], []) + [id]
	eq(sorted["sniper"], ["merlin", "kestrel", "harrier", "peregrine"], "the snipers")
	eq(sorted["melee"], ["knife", "butterfly"], "the blades")
	ok(sorted["sidearm"].has("shrike"), "the Shrike is a sidearm")

func test_a_rifle_and_a_sidearm_are_bought_and_kept_apart() -> void:
	_setup("snd", {"buy_time": 0.5}, TWO)
	_arena()
	var c: Dictionary = mm.combatants["att"]
	eq(_slots(c), ["", "shrike", "secondary"], "everybody starts with the Shrike in the hand and slot 1 empty")
	eq([c["ammo"], c["reserve"], c["weapon"]], [6, 24, "shrike"], "loaded, and it is the weapon others see")
	c["money"] = 9000
	ok(mm.try_buy("att", "merlin")["ok"], "a rifle")
	eq(_slots(c), ["merlin", "shrike", "primary"], "the Shrike stays; the rifle comes into the hand")
	eq([c["ammo"], c["reserve"], mm.rounds(c, "secondary")], [8, 24, [6, 24]], "each with its own rounds")
	ok(mm.try_buy("att", "kestrel")["ok"], "another rifle")
	eq(_slots(c), ["kestrel", "shrike", "primary"], "takes the place of the first and leaves the sidearm alone")
	eq(mm.try_buy("att", "shrike")["ok"], false, "the Shrike is there already")
	# Rounds and reloads belong to the weapon, not to the hand
	_to_live()
	_place("def", Vector3(60, 0, 60))
	_shot_down()
	eq(mm.rounds(c, "primary"), [9, 40], "one round out of the rifle")
	_tap("secondary")
	eq([c["active_slot"], c["ammo"], c["reserve"]], ["secondary", 6, 24], "key 2: the Shrike with its own rounds")
	_run(0.6)
	_shot_down()
	_shot_down()
	eq([c["ammo"], mm.rounds(c, "primary")], [4, [9, 40]], "two out of the Shrike, none out of the rifle")
	_press("att", {"yaw": 0.0, "reload": true})
	_run(1.0)
	ok(c["reloading"], "a reload under way")
	_tap("primary")
	_run(3.0)
	eq([c["reloading"], c["ammo"], mm.rounds(c, "secondary")], [false, 9, [4, 24]], "switching away stops it: nothing loaded, nothing lost")
	# Alive at the end of the round: both kept, both full. Then a death: back to the start
	mm._apply_damage("att", "def", 200, "kestrel", {}, Vector3.ZERO, "body")
	_until("buy")
	eq(_slots(c), ["kestrel", "shrike", "primary"], "a survivor keeps both")
	eq([mm.rounds(c, "primary"), mm.rounds(c, "secondary")], [[10, 40], [6, 24]], "loaded again")
	_to_live()
	mm._apply_damage("def", "att", 200, "shrike", {}, Vector3.ZERO, "body")
	_until("buy")
	eq(_slots(c), ["", "shrike", "secondary"], "a death costs the rifle and leaves the Shrike")
	eq([c["ammo"], c["reserve"], c["stowed"]], [6, 24, [0, 0]], "and only the Shrike's rounds")

## One trigger pull at nothing, and time for the bolt.
func _shot_down() -> void:
	_press("att", {"yaw": 0.0, "pitch": 1.2, "fire": true, "fire_pressed": true})
	_step()
	_press("att", {"yaw": 0.0, "pitch": 1.2})
	_run(1.0)

func test_q_swaps_the_last_two_things_held() -> void:
	_setup("snd", {"buy_time": 0.5}, TWO)
	_arena()
	var c: Dictionary = mm.combatants["att"]
	c["money"] = 9000
	mm.try_buy("att", "merlin")
	mm.try_buy("att", "smoke")
	_to_live()
	_place("def", Vector3(60, 0, 60))
	var held := func() -> String: return c["nade"] if c["nade"] != "" else c["active_slot"]
	var go := func(key: String, want: String, what: String) -> void:
		_tap(key)
		eq(held.call(), want, what)
	go.call("last", "secondary", "fresh from the spawn with the rifle up, Q is the sidearm")
	go.call("last", "primary", "and back")
	go.call("melee", "melee", "the knife")
	go.call("last", "primary", "Q: the rifle again")
	go.call("last", "melee", "Q: the knife again")
	go.call("secondary", "secondary", "the sidearm from the knife")
	go.call("last", "melee", "Q goes between those two now")
	go.call("last", "secondary", "both ways")
	go.call("smoke", "smoke", "a throwable")
	go.call("last", "secondary", "Q: the sidearm")
	go.call("last", "smoke", "Q: the smoke")
	go.call("primary", "primary", "the rifle")
	go.call("last", "smoke", "Q: the smoke, from slot 1 as well")
	go.call("primary", "primary", "the rifle once more")
	c["smokes"] = 0
	go.call("last", "secondary", "no smoke left: Q is the other gun, not an empty hand")

func test_a_bolt_keeps_its_own_time_through_a_switch() -> void:
	_setup("snd", {"buy_time": 0.5}, TWO)
	_arena()
	_to_live()
	_place("def", Vector3(60, 0, 60))
	var c: Dictionary = mm.combatants["att"]
	mm.give_weapon("att", "harrier")
	var shots: Array = []
	var on_shot := func(id: String, w: String, _f: Vector3, _t: Vector3, _i: Dictionary) -> void:
		if id == "att": shots.append([w, mm.tick])
	mm.shot_fired.connect(on_shot)
	var pull := {"yaw": 0.0, "pitch": 1.2, "fire": true, "fire_pressed": true}
	_run(1.0)
	_press("att", pull)
	_step()
	# Straight to the sidearm: it fires as soon as it is up, the Tormenta's 1.7 s bolt is not its business
	_tap("secondary")
	_press("att", pull)
	_run(float(db.WEAPONS["shrike"]["draw_block"]) + 0.1)
	eq(shots.map(func(s: Array) -> String: return s[0]), ["harrier", "shrike"], "a shot from each")
	# And straight back: the bolt has had 0.7 s by now and still needs the rest
	_tap("primary")
	for i in 90:
		_press("att", pull) # hammering the trigger
		_step()
	mm.shot_fired.disconnect(on_shot)
	if eq(shots.size(), 3, "then the rifle again"):
		between((shots[2][1] - shots[0][1]) * T, 1.6, 1.75, "no sooner than its bolt allows")
	eq([c["ammo"], c["stowed"]], [3, [5, 24]], "two rounds and one round")

func test_free_for_all_and_one_in_the_chamber_keep_their_weapons() -> void:
	_setup("ffa", {}, [["a", ""], ["b", ""]])
	eq(_slots(mm.combatants["a"]), ["peregrine", "shrike", "primary"], "free for all: the Kairos, the Shrike and the knife")
	_setup("oitc", {}, [["a", ""], ["b", ""], ["c", ""]])
	eq(_slots(mm.combatants["a"]), ["", "shrike", "secondary"], "one in the chamber: the Shrike and the knife")

func test_free_play_hands_over_whatever_is_taken() -> void:
	_setup("freeplay", {"freeplay_bots": "targets", "freeplay_bot_count": 1}, [["att", "attack"]])
	var c: Dictionary = mm.combatants["att"]
	mm.try_buy("att", "peregrine")
	eq(_slots(c), ["peregrine", "shrike", "primary"], "a rifle from the armory is in the hand")
	mm.try_buy("att", "shrike")
	eq(_slots(c), ["peregrine", "shrike", "secondary"], "and so is a sidearm, with the rifle still on the back")

func test_a_blade_is_swapped_and_not_bought() -> void:
	_setup("snd", {"buy_time": 5.0}, TWO)
	var c: Dictionary = mm.combatants["att"]
	mm.select_class("att", 0, {"melee": "knife"})
	var money: int = c["money"]
	eq([mm.try_buy("att", "butterfly"), c["melee"], c["active_slot"]], [{"ok": true, "msg": "Equipped Butterfly Knife"}, "butterfly", "secondary"], "the Butterfly goes in its slot, the gun stays in the hand")
	eq([mm.try_buy("att", "butterfly")["ok"], c["money"]], [false, money], "the one worn is not to be had again, and none of it costs anything")
	_tap("melee")
	eq(mm.get_active_weapon(c), "butterfly", "slot 3 takes it out")
	mm.try_buy("att", "knife")
	eq(mm.get_active_weapon(c), "knife", "with a blade out the other one is in the hand at once")
	mm.try_buy("att", "butterfly")
	mm._reset_for_new_half(c)
	mm._prepare_for_round(c, 0)
	eq(c["melee"], "butterfly", "the class goes on again for the second half, with the blade chosen since")
	# The Butterfly has to be earned; what a guest has earned the host takes their word for
	var kept := [mm.local_id, mm.profile]
	mm.dedicated = false
	mm.local_id = "att"
	mm.profile = {"xp": 0}
	c["melee"] = "knife"
	eq([mm.try_buy("att", "butterfly")["ok"], c["melee"], mm.try_buy("def", "butterfly")["ok"]], [false, "knife", true], "locked here, a guest's word for theirs")
	mm.profile = {"unlock_all": true}
	eq([mm.try_buy("att", "butterfly")["ok"], c["melee"]], [true, "butterfly"], "open")
	mm.dedicated = true
	mm.local_id = kept[0]
	mm.profile = kept[1]
	_to_live()
	eq([mm.try_buy("att", "knife")["ok"], c["melee"]], [false, "butterfly"], "not once the round is live")
	# Free play: any time, and in the hand
	_setup("freeplay", {"freeplay_bots": "targets", "freeplay_bot_count": 1}, [["att", "attack"]])
	c = mm.combatants["att"]
	var gun: String = c["active_slot"]
	eq([mm.try_buy("att", "butterfly")["ok"], mm.get_active_weapon(c)], [true, "butterfly"], "free play: at once")
	_tap("last")
	eq(c["active_slot"], gun, "Q: the gun again")
	mm.give_weapon("att", "knife")
	eq(mm.get_active_weapon(c), "knife", "handed over, it is the one that was named")
	# A heavy cut on its way belonged to the other blade
	c = _range("knife", 1.5)
	for swap: bool in [true, false]:
		_press("att", {"yaw": 0.0, "ads": true})
		_run(0.1)
		if swap:
			mm.give_weapon("att", "butterfly")
		_press("att", {"yaw": 0.0})
		_run(1.5)
		eq(mm.combatants["def"]["hp"] == 100, swap, "a heavy cut, the blade changed before it lands: %s" % swap)

# --- What each new weapon does -----------------------------------------------------------------------------------

## Two players `dist` metres apart in the live phase, "att" with this weapon in the hand and up.
func _range(weapon: String, dist: float) -> Dictionary:
	_setup("snd", {"buy_time": 0.5}, TWO)
	_arena()
	_to_live()
	_place("att", Vector3(0, 0, dist))
	_place("def", Vector3.ZERO)
	mm.give_weapon("att", weapon)
	_run(1.0)
	return mm.combatants["att"]

## Damage of one shot from this far away, aimed at this height, sights up.
func _damage(weapon: String, dist: float, height: float) -> int:
	_range(weapon, dist)
	var got := [0]
	var on_hit := func(_v: String, _a: String, amount: int, _z: String, _d: Vector3, _k: bool, _w: String) -> void: got[0] += amount
	mm.player_hit.connect(on_hit)
	_shoot("att", "def", height + db.bullet_drop(weapon, dist))
	_run(0.5) # (a bolt takes its time)
	mm.player_hit.disconnect(on_hit)
	return got[0]

func test_damage_falls_with_distance() -> void:
	db = tree.root.get_node("WeaponDB")
	var at := func(id: String, zone: String, m: float) -> float: return db.damage_at(db.get_spec(id), zone, m)
	eq([at.call("acor", "body", 3.0), at.call("acor", "body", 12.0), at.call("acor", "body", 20.0), at.call("acor", "body", 28.0), at.call("acor", "body", 90.0)],
		[100.0, 100.0, 91.0, 82.0, 82.0], "Acor to the body: 100 up to 12 m, 82 from 28 m")
	eq([at.call("acor", "head", 90.0), at.call("acor", "leg", 90.0)], [220.0, 58.0], "its head and leg do not change")
	eq([at.call("brecha", "head", 8.0), at.call("brecha", "head", 11.0), at.call("brecha", "head", 14.0), at.call("brecha", "head", 45.0)],
		[180.0, 127.5, 75.0, 75.0], "Brecha to the head drops from 8 to 14 m")
	eq([at.call("brecha", "body", 7.0), at.call("brecha", "body", 10.5), at.call("brecha", "body", 14.0), at.call("brecha", "body", 60.0)],
		[105.0, 78.5, 52.0, 52.0], "to the body from 7 to 14 m")
	eq([at.call("brecha", "leg", 7.0), at.call("brecha", "leg", 14.0)], [65.0, 35.0], "and to the leg")
	eq(at.call("merlin", "body", 150.0), 90.0, "the other rifles hit as hard anywhere")
	# And in the match
	eq(_damage("acor", 9.0, 1.15), 100, "a body at 9 m")
	between(_damage("acor", 20.0, 1.15), 90, 92, "a body at 20 m")
	eq(_damage("brecha", 45.0, 1.15), 52, "Brecha, a body at 45 m: two shots")
	eq(_damage("brecha", 45.0, 1.66), 75, "Brecha, a head at 45 m: two shots")
	ok(_damage("brecha", 7.0, 1.15) >= 100, "one to the body is enough at 7 m")
	between(_damage("brecha", 9.0, 1.15), 85, 95, "and not at 9")
	eq(_damage("estalo", 12.0, 1.15), 58, "Estalo, a body")
	eq(_damage("virote", 40.0, 1.15), 115, "Virote, a body at 40 m with the drop allowed for")

func _hold_trigger(steps: int) -> void:
	_press("att", {"yaw": 0.0, "ads": true, "fire": true, "fire_pressed": true})
	for i in steps:
		_step()
	_press("att", {"yaw": 0.0, "ads": true})
	_step()

func test_fagulha_taps_and_charges() -> void:
	var c := _range("fagulha", 20.0)
	var shots: Array = []
	var hits: Array = []
	var on_shot := func(_id: String, _w: String, _f: Vector3, _t: Vector3, info: Dictionary) -> void: shots.append(info["charge"])
	var on_hit := func(_v: String, _a: String, amount: int, _z: String, _d: Vector3, _k: bool, _w: String) -> void: hits.append(amount)
	mm.shot_fired.connect(on_shot)
	mm.player_hit.connect(on_hit)
	var fresh := func() -> void:
		shots.clear()
		hits.clear()
		mm.combatants["def"]["hp"] = 100
		_press("att", {"yaw": 0.0, "ads": true})
		_run(0.8)
	fresh.call()
	_hold_trigger(1)
	eq([shots, hits, c["ammo"]], [[0.0], [40], 5], "a tap: one cell, 40 to the body")
	between(mm._priv["att"]["fire_cd"], 0.27, 0.29, "ready again in 0.28 s")
	fresh.call()
	_hold_trigger(18)
	eq([shots, hits, c["ammo"]], [[0.0], [40], 4], "let go at 0.3 s: still the plain shot")
	# Held: the charge climbs to 1 and waits there, nothing leaves until the trigger is let go
	fresh.call()
	_press("att", {"yaw": 0.0, "ads": true, "fire": true, "fire_pressed": true})
	var seen: Array[float] = []
	for i in 60:
		_step()
		seen.append(c["charge"])
	eq(seen[0] > 0.0 and seen[0] < 0.05, true, "it starts from nothing")
	between(seen[25], 0.49, 0.53, "half way at 0.43 s")
	eq([seen[50], seen[59], shots], [1.0, 1.0, []], "full at 0.85 s, and it holds")
	_press("att", {"yaw": 0.0, "ads": true})
	_step()
	eq([shots, hits, c["ammo"], c["charge"]], [[1.0], [75], 2, 0.0], "let go: the rail, two cells, 75 to the body")
	between(mm._priv["att"]["fire_cd"], 0.64, 0.66, "and 0.65 s to vent")
	# The last cell alone gives three quarters
	fresh.call()
	c["ammo"] = 1
	_hold_trigger(46)
	eq([shots, hits, c["ammo"]], [[0.75], [56], 0], "0.75 s on the last cell: 75 percent")
	# What lets the charge go without a shot
	for how: String in ["reload", "last", "sprint", "dead"]:
		mm.give_weapon("att", "fagulha")
		fresh.call()
		_press("att", {"yaw": 0.0, "fire": true, "fire_pressed": true})
		_run(0.9)
		eq(c["charge"], 1.0, "charged (%s)" % how)
		if how == "reload": _press("att", {"yaw": 0.0, "fire": true, "reload": true})
		elif how == "last": _press("att", {"yaw": 0.0, "fire": true, "select_slot": "last"})
		elif how == "sprint": _press("att", {"yaw": 0.0, "fire": true, "sprint": true, "forward": 1.0})
		else: mm._apply_damage("def", "att", 200, "shrike", {}, Vector3.ZERO, "body")
		_run(0.05)
		_press("att", {"yaw": 0.0})
		_run(0.4)
		eq([c["charge"], shots, mm.rounds(c, "secondary")[0]], [0.0, [], 6], "%s: no charge, no shot, no cell gone" % how)
	mm.shot_fired.disconnect(on_shot)
	mm.player_hit.disconnect(on_hit)

func test_the_rail_goes_through_what_a_tap_does_not() -> void:
	var c := _range("fagulha", 20.0)
	mm.map.add_box(Vector3(-3, 0, 9.85), Vector3(3, 4, 10.15), false, "sheet")
	_hold_trigger(1)
	eq(mm.combatants["def"]["hp"], 100, "a tap stops in 0.3 m of wall")
	_run(0.5)
	_hold_trigger(51)
	eq([mm.combatants["def"]["hp"], c["ammo"]], [40, 3], "the rail goes through: 75 x 0.8")

func test_rounds_go_in_one_by_one_and_a_shot_stops_it() -> void:
	var c := _range("acor", 40.0)
	var shots := [0]
	var on_shot := func(_id: String, _w: String, _f: Vector3, _t: Vector3, _i: Dictionary) -> void: shots[0] += 1
	mm.shot_fired.connect(on_shot)
	var pull := {"yaw": 0.0, "pitch": 1.2, "fire": true, "fire_pressed": true}
	# Three rounds short: a start, three shells, an end
	c["ammo"] = 3
	_press("att", {"yaw": 0.0, "pitch": 1.2, "reload": true})
	_step()
	_press("att", {"yaw": 0.0, "pitch": 1.2})
	var log: Array = [] # [stage, rounds in, ticks]
	while c["reloading"] and log.size() < 20:
		if log.is_empty() or log[-1][0] != c["reload_stage"] or log[-1][1] != c["ammo"]:
			log.append([c["reload_stage"], c["ammo"], 0])
		log[-1][2] += 1
		_step()
	eq(log.map(func(l: Array) -> Array: return [l[0], l[1]]), [["start", 3], ["shell", 3], ["shell", 4], ["shell", 5], ["end", 6]], "its stages")
	between(log.reduce(func(n: int, l: Array) -> int: return n + l[2], 0) * T, 1.90, 1.98, "0.42 + 3 x 0.40 + 0.32 s")
	eq([c["ammo"], c["reserve"], c["reload_stage"]], [6, 21, ""], "full")
	# Interrupted by a shot half way through the second shell: that shell is not in, the first is, the shot is out at once
	c["ammo"] = 2
	_press("att", {"yaw": 0.0, "pitch": 1.2, "reload": true})
	_step()
	_press("att", {"yaw": 0.0, "pitch": 1.2})
	_run(0.42 + 0.40 + 0.20)
	eq([c["reload_stage"], c["ammo"]], ["shell", 3], "one in, one on its way")
	_press("att", pull)
	_step()
	eq([shots[0], c["ammo"], c["reserve"], c["reloading"], c["reload_stage"]], [1, 2, 20, false, ""], "the shot")
	_run(1.5)
	eq([c["ammo"], c["reloading"]], [2, false], "and the reload does not go on by itself")
	# Empty, there is nothing to fire until the first round is in
	c["ammo"] = 0
	_press("att", {"yaw": 0.0, "pitch": 1.2})
	_step()
	for i in 45:
		_press("att", pull)
		_step()
	eq([shots[0], c["reloading"]], [1, true], "a pull on an empty tube does not stop the reload")
	for i in 10:
		_press("att", pull)
		_step()
	eq(shots[0], 2, "the first round in goes out")
	# Nearly out: what is left goes in and that is all
	c["ammo"] = 1
	c["reserve"] = 2
	_press("att", {"yaw": 0.0, "pitch": 1.2, "reload": true})
	_run(2.6)
	eq([c["ammo"], c["reserve"], c["reloading"]], [3, 0, false], "two rounds left are two shells")
	mm.shot_fired.disconnect(on_shot)

func test_an_empty_brecha_is_fed_through_the_port() -> void:
	var c := _range("brecha", 40.0)
	c["ammo"] = 0
	_press("att", {"yaw": 0.0, "pitch": 1.2})
	_step()
	eq(c["reload_stage"], "port", "straight into the open port")
	_run(0.46)
	eq([c["ammo"], c["reload_stage"]], [1, "shell"], "one round after 0.45 s, the rest from below")
	var full: float = db.get_spec("brecha")["reload_time"]
	_run(full - 0.46 - 0.04)
	eq(c["reloading"], true, "still at it just before %.2f s" % full)
	_run(0.06)
	eq([c["ammo"], c["reserve"], c["reloading"]], [4, 12, false], "full %.2f s after it ran dry" % full)
	c["ammo"] = 1
	_press("att", {"yaw": 0.0, "pitch": 1.2, "reload": true})
	_step()
	eq(c["reload_stage"], "start", "with a round in the chamber it is loaded from below")

func test_virote_is_silent_falls_and_stays_where_it_lands() -> void:
	var c := _range("virote", 60.0)
	_place("def", Vector3(60, 0, 60))
	c["shot_tick"] = -1000
	var fired: Array = []
	var stuck: Array = []
	var on_shot := func(_id: String, _w: String, _f: Vector3, _t: Vector3, info: Dictionary) -> void: fired.append(info)
	var on_stuck := func(id: String, pos: Vector3, dir: Vector3, normal: Vector3, look: String) -> void: stuck.append([id, pos, dir, normal, look])
	mm.shot_fired.connect(on_shot)
	mm.bolt_stuck.connect(on_stuck)
	mm.map.add_box(Vector3(-3, 0, -1), Vector3(3, 4, 0), false, "wall", "plaster")
	_press("att", {"yaw": 0.0, "ads": true})
	_run(0.5)
	_press("att", {"yaw": 0.0, "ads": true, "fire": true, "fire_pressed": true})
	_step()
	_press("att", {"yaw": 0.0, "ads": true})
	if not (eq(fired.size(), 1, "one bolt") and eq(mm.bullets.size(), 1, "in the air")):
		return
	eq([fired[0]["silent"], fired[0]["stop_look"], c["shot_tick"]], [true, "", -1000], "silent: no bot hears it, and nobody is told early where it ends")
	# Level at first, then the arc
	var worst := 0.0
	var steps := 0
	while not mm.bullets.is_empty() and steps < 60:
		var bl: Dictionary = mm.bullets[0]
		worst = maxf(worst, absf(MoveSim.EYE_HEIGHT - db.bullet_drop("virote", 60.0 - bl["pos"].z) - bl["pos"].y))
		_step()
		steps += 1
	ok(worst < 0.03, "it falls as the sight's marks say (%.3f m off at worst)" % worst)
	between(steps * T, 0.38, 0.47, "60 m at 135 m/s")
	if eq(stuck.size(), 1, "and stays in the wall"):
		eq([stuck[0][0], stuck[0][3], stuck[0][4]], ["att", Vector3(0, 0, 1), "plaster"], "whose, which way the wall faces, what it is made of")
		between(stuck[0][1].z, -0.01, 0.01, "at the face of the wall")
		ok(stuck[0][2].z < -0.99 and stuck[0][2].y < -0.03, "pointing the way it flew: slightly down")
	_run(1.15 + 0.2)
	eq([c["ammo"], c["reserve"]], [1, 11], "the next bolt goes on by itself")
	# In a player it does not stay
	_place("def", Vector3(0, 0, 40))
	_shoot("att", "def", 1.15 + db.bullet_drop("virote", 20.0))
	eq([mm.combatants["def"]["alive"], stuck.size()], [false, 1], "a hit is a hit, not a bolt in the wall")
	mm.shot_fired.disconnect(on_shot)
	mm.bolt_stuck.disconnect(on_stuck)

func test_a_bought_sidearm_waits_behind_the_rifle() -> void:
	_setup("snd", {"buy_time": 0.5}, TWO)
	var c: Dictionary = mm.combatants["att"]
	c["money"] = 9000
	mm.try_buy("att", "estalo")
	eq(_slots(c), ["", "estalo", "secondary"], "the Estalo takes the place of the Shrike")
	mm.try_buy("att", "brecha")
	mm.try_buy("att", "fagulha")
	eq(_slots(c), ["brecha", "fagulha", "primary"], "behind a rifle a new sidearm stays on the belt")
	eq([mm.rounds(c, "primary"), mm.rounds(c, "secondary")], [[4, 16], [6, 24]], "loaded, both")
	eq(c["money"], 9000 - 400 - 2200 - 600, "paid")

func test_bots_shop_in_the_whole_armoury() -> void:
	_setup("snd", {"fill_bots": true, "max_per_team": 5})
	var bot: String = mm.team_ids("attack")[0]
	var brain: BotBrain = mm._priv[bot]["brain"]
	brain.rng.seed = 5
	var bought := {}
	for money: int in [800, 1300, 2600, 4500, 9000]:
		for i in 150:
			var c: Dictionary = mm.combatants[bot].duplicate()
			c.merge({"money": money, "primary_weapon": "", "secondary_weapon": "shrike", "smokes": 0, "flashes": 0, "mollies": 0}, true)
			var items: Array[String] = brain.choose_purchases(c)
			var slots: Array = items.filter(func(it: String) -> bool: return db.WEAPONS.has(it)).map(func(it: String) -> String: return db.WEAPONS[it]["slot"])
			ok(slots.count("primary") <= 1 and slots.count("secondary") <= 1, "one weapon a slot: %s" % str(items))
			for it in items: bought[it] = int(bought.get(it, 0)) + 1
	for id: String in db.WEAPONS:
		if int(db.WEAPONS[id]["cost"]) > 0:
			ok(bought.get(id, 0) > 5, "bots buy the %s now and then (%d)" % [id, bought.get(id, 0)])

## Lever, pump, crank, hinge and cell belong to who stands near; the one who works them hears the weapon in the hand instead.
func test_the_others_are_heard_working_their_weapons() -> void:
	var am: Node = tree.root.get_node("AudioManager")
	var want := {"acor": ["acor_lever", "acor_shell"], "brecha": ["brecha_pump", "brecha_shell"], "virote": ["virote_crank", "virote_bolt"],
		"estalo": ["estalo_open", "estalo_close"], "fagulha": ["rail_vent", "fagulha_cell_out", "fagulha_cell_in"]}
	for id: String in want:
		for ears: String in ["def", "att"]:
			_setup("snd", {"buy_time": 0.5}, TWO)
			_arena()
			_to_live()
			_place("att", Vector3(0, 0, 5))
			_place("def", Vector3.ZERO)
			mm.local_id = ears
			mm.give_weapon("att", id)
			am.get("_tracks").clear()
			am.reset_log()
			am.track(T)
			# A shot (held long enough to fill the Fagulha's coils), then a reload
			for step: Array in [[{"fire": true, "fire_pressed": true}, 0.9], [{}, 0.8], [{"reload": true}, 2.4]]:
				_press("att", (step[0] as Dictionary).merged({"yaw": PI, "pitch": 1.2}))
				for i in roundi(step[1] / T):
					_step()
					am.track(T)
			await tree.create_timer(0.35).timeout # the lever and the pump come a moment after the shot
			ok(am.missing.is_empty(), "%s: no recording for %s" % [id, str(am.missing.keys())])
			for key: String in want[id]:
				eq(am.fired.get(key, 0) > 0, ears == "def" or key == "rail_vent", "%s heard by %s" % [key, ears])
	mm.local_id = ""
	am.stop_loops()
	mm.stop_match()
