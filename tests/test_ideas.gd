extends "res://tests/match_kit.gd"
## The approved ideas (IDEAS_BRIEF.md), each pinned by what it promises.

const FOUR := [["att", "attack"], ["d1", "defense"], ["d2", "defense"], ["d3", "defense"]]

# ---- 1. trick-shot economy

func test_tricks_pay_extra_cash_in_search_and_destroy() -> void:
	_setup("snd", {}, FOUR)
	var m := _arena()
	m.add_box(Vector3(-3, 0, -0.15), Vector3(3, 4, 0.15), false, "sheet") # a thin wall between them
	_to_live()
	_place("att", Vector3(0, 0, 35))
	_place("d1", Vector3(0, 0, -35))
	mm.combatants["d1"]["hp"] = 10
	var money: int = mm.combatants["att"]["money"]
	_shoot("att", "d1", 1.66, "peregrine")
	_run(0.4)
	ok(not mm.combatants["d1"]["alive"], "the shot through the wall at 70 m kills")
	var e: Dictionary = mm.kill_feed[0]
	eq(e["bonus"], 50 + 75 + 50, "headshot 50, wallbang 75, longshot 50")
	eq(int(mm.combatants["att"]["money"]) - money, 100 + 175, "the Kairos's 100 and the bonus, in one payment")
	ok(e["tags"].has("WALLBANG") and e["tags"].has("LONGSHOT") and e["tags"].has("HEADSHOT"), "tags: %s" % str(e["tags"]))
	# Everything at once stops at the cap
	money = mm.combatants["att"]["money"]
	mm._apply_damage("att", "d2", 200, "merlin", {"headshot": true, "noscope": true, "midair": true, "wallbang": true, "quickscope": true, "longshot": true}, Vector3.ZERO, "head")
	eq(mm.kill_feed[0]["bonus"], 250, "the bonus is capped at 250")
	eq(int(mm.combatants["att"]["money"]) - money, 400 + 250, "and so is the cash")
	# A plain body kill pays what it always did
	money = mm.combatants["att"]["money"]
	mm._apply_damage("att", "d3", 200, "merlin", {}, Vector3.ZERO, "body")
	eq(mm.kill_feed[0]["bonus"], 0, "no trick, no bonus")

func test_tricks_pay_score_not_cash_in_free_for_all() -> void:
	_setup("ffa", {}, [["a", "ffa"], ["b", "ffa"]])
	_arena()
	_run(0.2)
	var money: int = mm.combatants["a"]["money"]
	mm._apply_damage("a", "b", 200, "peregrine", {"headshot": true, "noscope": true}, Vector3.ZERO, "head")
	var e: Dictionary = mm.kill_feed[0]
	eq([e["bonus"], e["score"]], [150, 250], "headshot and noscope: 100 for the kill and 150 on top")
	eq(mm.combatants["a"]["score"], 250, "the score is the player's")
	eq(int(mm.combatants["a"]["money"]) - money, 0, "no cash outside Search and Destroy")

# ---- 7. wallbang marks, 22. headshot feedback

func test_the_victim_is_told_a_hit_came_through_cover() -> void:
	_setup("snd", {}, FOUR)
	var m := _arena()
	m.add_box(Vector3(-3, 0, -0.15), Vector3(3, 4, 0.15), false, "sheet")
	_to_live()
	_place("att", Vector3(0, 0, 10))
	_place("d1", Vector3(0, 0, -10))
	mm.combatants["d1"]["hp"] = 1000
	var keep_id: String = mm.local_id
	mm.local_id = "d1"
	mm.dedicated = false
	var got := []
	var seen := []
	var on_hit := func(info: Dictionary) -> void: got.append(info)
	var on_confirm := func(_t: String, _d: int, _k: bool, style: Dictionary) -> void: seen.append(style)
	mm.local_player_hit.connect(on_hit)
	mm.hit_confirmed.connect(on_confirm)
	_shoot("att", "d1", 1.2, "peregrine")
	_run(0.3)
	mm.map = MapData.flat()
	_shoot("att", "d1", 1.2, "peregrine")
	_run(0.3)
	mm.local_player_hit.disconnect(on_hit)
	mm.hit_confirmed.disconnect(on_confirm)
	mm.local_id = keep_id
	mm.dedicated = true
	eq(got.size(), 2, "the victim hears of both hits")
	if got.size() == 2:
		eq([got[0]["wallbang"], got[1]["wallbang"]], [true, false], "only the first came through cover")
		eq(got[0]["attacker_id"], "att", "and says who shot")

func test_a_headshot_kill_has_its_own_sound() -> void:
	var am: Node = tree.root.get_node("AudioManager")
	_setup("snd", {}, FOUR)
	var keep_id: String = mm.local_id
	mm.local_id = "att"
	am.reset_log()
	am._chain_t = 0.0
	am._on_kill_logged({"killer_id": "att", "victim_id": "d1", "headshot": true, "tags": ["HEADSHOT"]})
	am._chain_t = 0.0
	am._on_kill_logged({"killer_id": "att", "victim_id": "d2", "headshot": false, "tags": []})
	mm.local_id = keep_id
	ok(am.fired.has("kill_headshot") and am.fired.has("kill"), "headshot kill and body kill sound different: %s" % str(am.fired.keys()))
	ok(am.missing.is_empty(), "no recording for: %s" % str(am.missing.keys()))

# ---- 4. glint, breath, hardscoping

func _scope_in(id: String, extra: Dictionary = {}) -> void:
	var keys := {"ads": true, "yaw": mm.combatants[id]["yaw"], "pitch": 0.0}
	keys.merge(extra, true)
	_press(id, keys)

func test_a_held_scope_glints_sways_and_slows_and_breath_steadies_it() -> void:
	_setup("snd", {}, FOUR)
	_arena()
	_to_live()
	_place("att", Vector3(0, 0, 30))
	_place("d1", Vector3(0, 0, -10))   # dead ahead of the rifle
	_place("d2", Vector3(40, 0, 30))   # off to the side
	mm.give_weapon("att", "peregrine")
	var a: Dictionary = mm.combatants["att"]
	var sc: Dictionary = db.SCOPE
	_scope_in("att")
	_run(float(db.WEAPONS["peregrine"]["ads_time"]) + 0.45)
	between(a["scope_time"], 0.4, 0.55, "scope time counts from full scope-in")
	eq(mm.scope_sway("att"), Vector2.ZERO, "the first half second is perfectly steady")
	eq(a["glint"], 0.0, "and shows no glint")
	_run(0.9)
	eq(mm.scope_sway("att"), Vector2.ZERO, "still steady at 1.3 s")
	between(a["glint"], 0.4, 0.6, "the glint is growing")
	between(mm.glint_seen("d1", "att"), 0.4, 0.6, "the player in front sees it")
	eq(mm.glint_seen("d2", "att"), 0.0, "the player off to the side does not")
	_run(3.5)
	eq(a["glint"], 1.0, "full glint after two seconds")
	var worst := 0.0
	for i in 200:
		_step()
		worst = maxf(worst, mm.scope_sway("att").length())
	between(rad_to_deg(worst), 0.3, 0.46, "a long-held scope sways up to about 0.4 degrees")
	# The shot goes where the reticle is: aim plus sway
	var shots := []
	var on_shot := func(_id: String, _w: String, from: Vector3, to: Vector3, _i: Dictionary) -> void: shots.append((to - from).normalized())
	mm.shot_fired.connect(on_shot)
	_scope_in("att", {"fire": true, "fire_pressed": true})
	var sway_then: Vector2 = Vector2.ZERO
	_step()
	sway_then = mm.sway_of(a) # the scope drops on the bolt, so read what it was from the shot itself
	mm.shot_fired.disconnect(on_shot)
	eq(shots.size(), 1, "it fires")
	if shots.size() == 1:
		ok(absf(shots[0].angle_to(MoveSim.forward_dir(a["yaw"], 0.0))) > deg_to_rad(0.02), "the bullet left off the still aim, with the reticle")
	# Breath: steady for three seconds, then out of breath
	_run(2.5)
	_scope_in("att")
	_run(3.0)
	ok(mm.scope_sway("att").length() > 0.0, "swaying again")
	_scope_in("att", {"sprint": true})
	_run(1.0)
	eq(a["breath_state"], "holding", "shift holds the breath")
	eq(mm.scope_sway("att"), Vector2.ZERO, "and the scope is still")
	between(a["breath"], 0.6, 0.7, "a third of the air gone after one second")
	_run(2.2)
	eq(a["breath_state"], "recovering", "out of breath after three seconds")
	worst = 0.0
	for i in 60:
		_step()
		worst = maxf(worst, mm.scope_sway("att").length())
	between(rad_to_deg(worst), 1.0, 1.7, "heavy sway while recovering")
	_scope_in("att")
	_run(1.2)
	eq(a["breath_state"], "", "two seconds to get it back")
	# Hardscoping costs a little speed
	var slow: float = float(sc["hard_move_mult"])
	ok(slow < 1.0 and slow > 0.8, "a little slower in a long-held scope (x%.2f)" % slow)

func test_the_weapon_comes_out_of_a_sprint_before_it_fires() -> void:
	_setup("snd", {}, FOUR)
	_arena()
	_to_live()
	_place("att", Vector3(0, 0, 30))
	var a: Dictionary = mm.combatants["att"]
	var shots := []
	var on_shot := func(_id: String, _w: String, _f: Vector3, _t: Vector3, _i: Dictionary) -> void: shots.append(mm.tick)
	mm.shot_fired.connect(on_shot)
	_press("att", {"forward": 1.0, "sprint": true, "yaw": 0.0})
	_run(1.0)
	ok(a["sprinting"], "sprinting")
	var t0: int = mm.tick
	_press("att", {"yaw": 0.0, "fire": true, "fire_pressed": true})
	_step()
	eq(shots.size(), 0, "no shot on the first step out of a sprint")
	_press("att", {"yaw": 0.0})
	_run(0.5)
	mm.shot_fired.disconnect(on_shot)
	eq(shots.size(), 1, "the trigger pull is kept and fires once the weapon is up")
	if shots.size() == 1:
		between(float(shots[0] - t0) / 60.0, 0.2, 0.25, "after the Shrike's sprint-out time (0.215 s)")

# ---- 6. bullet travel and drop

## Fires `weapon` from the already-placed shooter along yaw 0 (towards -z) at `pitch`, scoped and settled.
func _fire_level(id: String, weapon: String, pitch: float = 0.0) -> void:
	mm.give_weapon(id, weapon)
	_press(id, {"yaw": 0.0, "pitch": pitch, "ads": true})
	_run(1.0)
	_press(id, {"yaw": 0.0, "pitch": pitch, "ads": true, "fire": true, "fire_pressed": true})
	_step()
	_press(id, {"yaw": 0.0, "pitch": pitch, "ads": true})

func test_rifle_bullets_take_time_and_fall_a_little() -> void:
	for id: String in ["merlin", "kestrel", "harrier", "peregrine"]:
		ok(db.bullet_drop(id, 50.0) < 0.05, "%s drops under 5 cm at 50 m (%.3f m)" % [id, db.bullet_drop(id, 50.0)])
		between(db.bullet_drop(id, 120.0), 0.1, 0.26, "%s drops about a head at 120 m" % id)
	eq(db.bullet_drop("shrike", 80.0), 0.0, "the Shrike does not drop")
	_setup("snd", {}, FOUR)
	_arena()
	_to_live()
	_place("att", Vector3(0, 0, 60))
	_place("d1", Vector3(0, 0, -60))
	_place("d2", Vector3(60, 0, 0))
	_place("d3", Vector3(-60, 0, 0))
	mm.combatants["d1"]["hp"] = 1000
	var landed := []
	var on_land := func(who: String, _w: String, pos: Vector3, info: Dictionary) -> void: landed.append([who, pos, info["hit_id"], info["zone"]])
	mm.bullet_landed.connect(on_land)
	# Tormenta, 600 m/s, level at chest height over 120 m: 0.2 s of flight
	_fire_level("att", "harrier", atan2(1.25 - MoveSim.EYE_HEIGHT, 120.0))
	eq(mm.combatants["d1"]["hp"], 1000, "nothing has landed on the step the trigger is pulled")
	eq(mm.bullets.size(), 1, "the bullet is in the air")
	_run(0.15)
	eq(mm.combatants["d1"]["hp"], 1000, "nor after 0.15 s")
	_run(0.1)
	ok(mm.combatants["d1"]["hp"] < 1000, "it lands after about 0.2 s")
	eq(mm.bullets.size(), 0, "and is gone")
	eq(landed.size(), 1, "bullet_landed fires once")
	if landed.size() == 1:
		eq([landed[0][0], landed[0][2]], ["att", "d1"], "it says who shot and who was hit")
		between(landed[0][1].y, 0.95, 1.1, "it struck about 0.25 m under the line of aim (aimed at 1.25 m)")
	# Aimed at the very top of the head, the drop turns a headshot into a body shot
	mm.combatants["d1"]["hp"] = 1000
	landed.clear()
	_run(2.0)
	_fire_level("att", "harrier", atan2(1.74 - MoveSim.EYE_HEIGHT, 120.0))
	_run(0.3)
	if landed.size() == 1:
		eq(landed[0][3], "body", "at 120 m a shot at the crown lands in the chest")
	else:
		ok(false, "the second bullet did not land once (%d)" % landed.size())
	mm.bullet_landed.disconnect(on_land)

func test_a_moving_target_must_be_led_at_range_and_the_shrike_lands_at_once() -> void:
	_setup("snd", {}, FOUR)
	_arena()
	_to_live()
	_place("att", Vector3(0, 0, 45))
	_place("d1", Vector3(-8, 0, -45))
	_place("d2", Vector3(60, 0, 0))
	_place("d3", Vector3(-60, 0, 0))
	mm.combatants["d1"]["hp"] = 1000
	# The target walks across (+x) at 5.4 m/s, 90 m away; the Tormenta's bullet takes 0.15 s
	_press("d1", {"right": 1.0, "yaw": 0.0})
	mm.give_weapon("att", "harrier")
	_press("att", {"yaw": 0.0, "pitch": 0.0, "ads": true})
	_run(1.0)
	var results := []
	for lead: float in [0.0, 0.81]:
		mm.combatants["d1"]["hp"] = 1000
		mm._priv["att"]["fire_cd"] = 0.0
		mm.combatants["att"]["ammo"] = 3
		_press("att", {"ads": true})
		_run(0.6)
		var t: Vector3 = mm.combatants["d1"]["pos"] + Vector3(lead, 1.25, 0) - (mm.combatants["att"]["pos"] + Vector3(0, MoveSim.EYE_HEIGHT, 0))
		var aim := {"yaw": atan2(-t.x, -t.z), "pitch": atan2(t.y, Vector2(t.x, t.z).length()), "ads": true}
		_press("att", aim)
		_run(0.6)
		t = mm.combatants["d1"]["pos"] + Vector3(lead, 1.25, 0) - (mm.combatants["att"]["pos"] + Vector3(0, MoveSim.EYE_HEIGHT, 0))
		aim = {"yaw": atan2(-t.x, -t.z), "pitch": atan2(t.y, Vector2(t.x, t.z).length()), "ads": true, "fire": true, "fire_pressed": true}
		_press("att", aim)
		_step()
		aim.erase("fire")
		_press("att", aim)
		_run(0.4)
		results.append(mm.combatants["d1"]["hp"] < 1000)
	eq(results, [false, true], "aimed at where the walker is: a miss; led by 0.8 m: a hit")
	# The Shrike is still instant
	_press("d1", {"yaw": 0.0})
	_run(0.5)
	mm.combatants["d1"]["hp"] = 1000
	_place("att", mm.combatants["d1"]["pos"] + Vector3(0, 0, 60))
	mm.give_weapon("att", "shrike")
	var t2: Vector3 = Vector3(0, 1.25 - MoveSim.EYE_HEIGHT, -60)
	_press("att", {"yaw": 0.0, "pitch": atan2(t2.y, 60.0), "ads": true})
	_run(1.0)
	_press("att", {"yaw": 0.0, "pitch": atan2(t2.y, 60.0), "ads": true, "fire": true, "fire_pressed": true})
	_step()
	ok(mm.combatants["d1"]["hp"] < 1000, "the Shrike hits on the step it fires, at 60 m")

# ---- 14. smoke drifts with the wind

func _smoke_at(pos: Vector3) -> Dictionary:
	var g := {"id": 9000 + mm.grenades.size(), "type": "smoke", "owner": "att", "team": "attack", "pos": pos, "vel": Vector3.ZERO,
		"resting": true, "remaining": 15.0, "active": true, "radius": 4.8}
	mm.grenades.append(g)
	return g

func test_smoke_drifts_down_the_wind_and_slides_along_walls() -> void:
	_setup("snd", {}, FOUR)
	var m := _arena()
	m.add_box(Vector3(18, 0, -30), Vector3(19, 6, 30), false, "wall") # a long wall east of the start
	var winds := []
	var on_wind := func(w: Vector3) -> void: winds.append(w)
	mm.wind_changed.connect(on_wind)
	_to_live()
	mm._start_next_round()
	mm.wind_changed.disconnect(on_wind)
	eq(winds.size(), 1, "one wind for the round")
	between(mm.wind.length(), 0.59, 0.61, "it blows at 0.6 m/s")
	_to_live()
	for id: String in ["att", "d1", "d2", "d3"]:
		_place(id, Vector3(-60, 0, -60))
	mm.wind = Vector3(0.6, 0, 0) # due east, at the wall
	var open := _smoke_at(Vector3(-40, 0.5, 60))
	var walled := _smoke_at(Vector3(15, 0.5, 0))
	_run(5.0)
	between(open["pos"].x - (-40.0), 2.9, 3.1, "in the open, five seconds carry it 3 m down the wind")
	ok(walled["pos"].x < 17.3, "it does not pass through the wall (x %.2f, wall at 18)" % walled["pos"].x)
	# Sight follows the drifted cloud
	ok(mm.smoke_blocks(open["pos"] + Vector3(-8, 1, 0), open["pos"] + Vector3(8, 1, 0)), "the cloud blocks sight where it has drifted to")
	ok(not mm.smoke_blocks(Vector3(-48, 1, 70), Vector3(-48, 1, 50)), "and no longer two metres behind where it started")
	mm.wind = Vector3(0.42, 0, 0.42) # across the wall at an angle
	var z0: float = walled["pos"].z
	_run(5.0)
	ok(walled["pos"].x < 17.3 and walled["pos"].z - z0 > 1.5, "blown at the wall at an angle, it slides along it (moved %.2f m along)" % (walled["pos"].z - z0))
	# The open thins it sooner than an alley
	mm.grenades.clear()
	mm.wind = Vector3(0.0, 0, 0.6)
	m.add_box(Vector3(-83, 0, -30), Vector3(-82, 6, 30), false, "alley_w")
	m.add_box(Vector3(-78, 0, -30), Vector3(-77, 6, 30), false, "alley_e")
	var out := _smoke_at(Vector3(-40, 0.5, 60))
	var alley := _smoke_at(Vector3(-80, 0.5, -20))
	_run(5.0)
	between(15.0 - float(out["remaining"]), 6.0, 6.5, "in the open five seconds cost six and a quarter of its fifteen")
	between(15.0 - float(alley["remaining"]), 4.9, 5.6, "between walls five seconds cost five")

# ---- 15. molly on dry growth

func test_fire_runs_across_dry_growth_and_leaves_it_scorched() -> void:
	_setup("snd", {}, FOUR)
	var m := _arena()
	m.burn_zones.append({"id": "patch", "min": Vector3(20, 0, 20), "max": Vector3(28, 0.5, 26)})
	_to_live()
	for id: String in ["att", "d1", "d2", "d3"]:
		_place(id, Vector3(-60, 0, -60))
	var scorched := []
	var on_scorch := func(z: int) -> void: scorched.append(z)
	mm.zone_scorched.connect(on_scorch)
	var fires := []
	for pos: Vector3 in [Vector3(-20, 0, -20), Vector3(24, 0, 23)]:
		var g := {"id": 9100 + fires.size(), "type": "molly", "owner": "att", "team": "attack", "pos": pos + Vector3(0, 0.2, 0), "vel": Vector3.ZERO,
			"resting": true, "remaining": 0.0, "active": false, "radius": 0.0, "floor_hit": true}
		mm.grenades.append(g)
		fires.append(g)
	_run(2.5)
	var bare: int = fires[0]["cells"].size()
	var grown: int = fires[1]["cells"].size()
	ok(grown > bare + 6, "after 2.5 s the fire in dry growth covers more ground (%d cells against %d)" % [grown, bare])
	for cell: Vector3 in fires[1]["cells"]:
		if cell.distance_to(Vector3(24, 0, 23)) > 2.6:
			ok(m.burn_zone_at(cell) == 0, "what spread beyond the usual rings stayed on the patch")
	between(float(fires[1]["remaining"]) - float(fires[0]["remaining"]), 2.9, 3.1, "and it burns three seconds longer")
	_run(float(db.MOLLY["burn_time"]) + 1.5)
	eq(scorched, [0], "when it is out the patch is scorched")
	eq(mm.scorched, [0] as Array[int], "for the rest of the round")
	# A second bottle on scorched ground is an ordinary fire
	var again := {"id": 9200, "type": "molly", "owner": "att", "team": "attack", "pos": Vector3(24, 0.2, 23), "vel": Vector3.ZERO,
		"resting": true, "remaining": 0.0, "active": false, "radius": 0.0, "floor_hit": true}
	mm.grenades.append(again)
	_run(2.5)
	eq(again["cells"].size(), bare, "scorched growth does not burn a second time")
	mm.zone_scorched.disconnect(on_scorch)
	mm._start_next_round()
	eq(mm.scorched.size(), 0, "the next round it has grown back")

# ---- 16. birds

func test_birds_lift_for_a_sprint_a_landing_or_a_shot_but_not_a_crouch_walk() -> void:
	_setup("snd", {}, FOUR)
	var m := _arena()
	m.perches = PackedVector3Array([Vector3(0, 2, 0), Vector3(60, 2, 60)])
	_to_live()
	for id: String in ["d1", "d2", "d3"]:
		_place(id, Vector3(-60, 0, -60))
	var up := []
	var back := []
	var on_up := func(perch: int, _pos: Vector3, by: String) -> void: up.append([perch, by])
	var on_back := func(perch: int) -> void: back.append(perch)
	mm.birds_flushed.connect(on_up)
	mm.birds_returned.connect(on_back)
	# Crouch-walking right under them
	_place("att", Vector3(0, 0, 9))
	_press("att", {"forward": 1.0, "crouch": true, "yaw": 0.0})
	_run(2.0)
	eq(up, [], "a crouch-walk under the perch leaves them be")
	# Walking does too; a sprint does not
	_place("att", Vector3(0, 0, 30))
	_press("att", {"forward": 1.0, "sprint": true, "yaw": 0.0})
	_run(1.0)
	eq(up, [], "sprinting 20 m away: nothing")
	_run(2.0)
	eq(up, [[0, "att"]], "sprinting within 10 m: they lift, once, and it says who did it")
	ok(mm.birds.has(0), "they are in the air")
	_press("att", {"yaw": 0.0})
	_run(19.0)
	eq(back, [], "not back before twenty seconds")
	_run(2.5)
	eq(back, [0], "back after twenty")
	# A shot
	_place("att", Vector3(60, 0, 66))
	_press("att", {"yaw": 0.0, "fire": true, "fire_pressed": true})
	_step()
	_press("att", {"yaw": 0.0})
	eq(up.size(), 2, "a shot within 10 m lifts them")
	mm.birds_flushed.disconnect(on_up)
	mm.birds_returned.disconnect(on_back)

# --- Idea 11: one in the chamber ----------------------------------------------------------------------------

const THREE := [["a", ""], ["b", ""], ["c", ""]]

func _oitc_kill(k: String, v: String, weapon: String = "shrike") -> void:
	mm.request_respawn(v)
	_run(0.05)
	mm.combatants[v]["spawn_shield"] = 0.0
	mm._apply_damage(k, v, 200, weapon, {"melee": weapon == "knife"}, mm.combatants[k]["pos"], "body")

func test_one_in_the_chamber_one_bullet_three_lives_last_alive_wins() -> void:
	_setup("oitc", {}, THREE)
	_arena()
	eq(mm.mode, "oitc", "the mode is its own")
	ok(mm.MODES.has("oitc"), "and is on the list")
	var a: Dictionary = mm.combatants["a"]
	var b: Dictionary = mm.combatants["b"]
	eq([a["primary_weapon"], a["secondary_weapon"], a["ammo"], a["reserve"], a["lives"]], ["", "shrike", 1, 0, 3], "Shrike, one bullet, none spare, three lives")
	eq(mm.try_buy("a", "merlin")["ok"], false, "nothing to buy")
	_place("a", Vector3(0, 0, 0))
	_place("b", Vector3(0, 0, -12))
	_place("c", Vector3(40, 0, 40))
	_run(1.6) # spawn shields off
	# A hit that kills gives the bullet back
	b["hp"] = 1
	_shoot("a", "b", 1.2)
	eq([b["alive"], b["lives"], a["ammo"], a["kills"]], [false, 2, 1, 1], "a kill costs a life and pays a bullet")
	eq(a["score"], 100, "a kill with the revolver scores 100")
	# A miss leaves the knife
	_run(1.5)
	_press("a", {"yaw": 0.0, "pitch": 1.2, "fire": true, "fire_pressed": true})
	_run(0.5)
	_press("a", {"yaw": 0.0, "reload": true})
	_run(3.0)
	eq([a["ammo"], a["reserve"], a["reloading"]], [0, 0, false], "a miss: empty, and no reloading out of it")
	_press("a", {"yaw": 0.0})
	# The knife pays double
	_oitc_kill("a", "b", "knife")
	eq(a["score"], 300, "a knife kill scores double")
	eq(a["ammo"], 1, "and gives a bullet too")
	_oitc_kill("a", "b")
	eq(b["lives"], 0, "third death: out of lives")
	mm.request_respawn("b")
	_run(12.0)
	eq(b["alive"], false, "and out for good")
	eq(mm.phase, "live", "two still in: it goes on")
	for i in 3:
		_oitc_kill("a", "c")
	_until("match_end", 14.7)
	eq(mm.match_winner, "a", "last one alive wins")

func test_one_in_the_chamber_goes_to_most_kills_on_the_clock_and_bots_play_it() -> void:
	_setup("oitc", {"oitc_time": 4.0}, THREE)
	_arena()
	_place("a", Vector3(0, 0, 0))
	_place("b", Vector3(30, 0, 0))
	_place("c", Vector3(-30, 0, 30))
	_oitc_kill("c", "a")
	_run(3.5)
	eq(mm.phase, "live", "still going before the clock runs out")
	_run(1.0)
	_until("match_end", 7.6)
	eq(mm.match_winner, "c", "time: most kills wins")
	# Bots: a full lobby ends by itself with one of them left or on the clock
	seed(11)
	_setup("oitc", {"fill_bots": true, "ffa_players": 6, "oitc_time": 120.0, "bot_difficulty": "hard"})
	var n := {"kills": 0, "knife": 0}
	var on_kill := func(e: Dictionary) -> void:
		n["kills"] += 1
		if e["weapon_id"] == "knife": n["knife"] += 1
	mm.kill_logged.connect(on_kill)
	var t := 0.0
	while mm.phase == "live" and t < 125.0:
		_run(1.0)
		t += 1.0
	mm.kill_logged.disconnect(on_kill)
	var kills: int = n["kills"]
	var knife: int = n["knife"]
	_until("match_end", 15.0) # six bots finish a match
	ok(kills >= 3, "they kill each other (%d kills, %d with the knife, over in %d s)" % [kills, knife, int(t)])
	note("one in the chamber, six hard bots: %d kills, %d with the knife, ended after %d s, winner %s" % [kills, knife, int(t), mm.match_winner])

# --- Idea 13: the safe area of a long free for all ----------------------------------------------------------

func test_a_long_free_for_all_closes_in_and_the_ash_hurts() -> void:
	seed(13)
	_setup("ffa", {"zone_after_sec": 2.0, "zone_close_sec": 10.0, "fill_bots": true, "ffa_players": 6, "bot_difficulty": "easy"}, [["a", ""]])
	var z: Dictionary = mm.safe_zone
	eq(z["active"], false, "no circle at the start")
	ok(mm.in_safe_zone(Vector3(500, 0, 500)), "and nowhere is outside")
	_run(2.1)
	z = mm.safe_zone
	ok(z["active"], "it starts when the time is up")
	var start_r: float = z["start_radius"]
	var all_in := true
	for w: Vector3 in mm.map.wp_pos:
		all_in = all_in and Vector2(w.x - z["center"].x, w.z - z["center"].z).length() <= start_r
	ok(all_in, "starting around the whole map (%.0f m)" % start_r)
	eq(mm.build_roster()["world"]["zone"]["center"], z["center"], "clients are told where")
	_run(5.0)
	between(mm.safe_zone["radius"], lerpf(12.5, start_r, 0.5) - 1.0, lerpf(12.5, start_r, 0.5) + 1.0, "half closed at half time")
	_run(5.2)
	between(mm.safe_zone["radius"], 12.49, 12.51, "closed to 25 m across")
	# Outside: 8 a second
	var a: Dictionary = mm.combatants["a"]
	a["alive"] = false
	mm.request_respawn("a")
	_run(0.1)
	var c: Vector3 = mm.safe_zone["center"]
	ok(mm.in_safe_zone(a["pos"]), "a respawn is inside the circle (%.1f m from the middle)" % Vector2(a["pos"].x - c.x, a["pos"].z - c.z).length())
	var far := Vector3.ZERO
	for w: Vector3 in mm.map.wp_pos:
		if w.distance_to(c) > far.distance_to(c) or far == Vector3.ZERO:
			far = w
	for id: String in mm.combatants.keys():
		if id != "a":
			mm.combatants[id]["alive"] = false # nobody else shooting while it is measured
			mm.combatants[id]["respawn_timer"] = 100.0
	_place("a", far)
	a["hp"] = 100
	a["spawn_shield"] = 0.0
	_run(5.0)
	between(float(a["hp"]), 56.0, 64.0, "five seconds outside cost 40")
	_run(8.0)
	eq(a["alive"], false, "and it kills")
	eq(mm.kill_feed[0]["weapon"], "Ash", "the feed says what did it")

func test_bots_come_in_from_the_ash() -> void:
	seed(14)
	_setup("ffa", {"zone_after_sec": 1.0, "zone_close_sec": 25.0, "zone_dps": 0.0, "fill_bots": true, "ffa_players": 6, "ffa_kills": 999, "bot_difficulty": "easy"})
	_run(30.0)
	var inside := 0
	var alive := 0
	for k in 20: # ten seconds after it closed, looked at twice a second
		_run(0.5)
		for c: Dictionary in mm.combatants.values():
			if c["alive"]:
				alive += 1
				if mm.in_safe_zone(c["pos"], -2.0):
					inside += 1
	note("safe area closed: living bots were inside 25 m (2 m of grace) %d%% of the time" % roundi(100.0 * inside / maxf(1.0, alive)))
	ok(alive > 0 and float(inside) / float(alive) >= 0.75, "the bots keep to the circle (%d of %d looks)" % [inside, alive])

# --- Ideas 19 and 20: mastery and career --------------------------------------------------------------------

func test_the_profile_counts_kills_towards_mastery_and_the_career() -> void:
	var path := "user://test_profile_ideas.cfg"
	DirAccess.remove_absolute(ProjectSettings.globalize_path(path))
	_setup("snd", {"rounds_to_win": 1}, FOUR)
	_arena()
	eq(mm.profile_path, "", "nothing is counted until a profile is loaded")
	var keep: String = mm.local_id
	mm.local_id = "att"
	mm.load_profile(path)
	_to_live()
	_place("att", Vector3(0, 0, 0))
	_place("d1", Vector3(0, 0, -70))
	_place("d2", Vector3(30, 0, -20))
	_place("d3", Vector3(-30, 0, -20))
	mm.combatants["d2"]["is_bot"] = true
	_shoot("att", "d1", 1.66, "peregrine") # a head, 70 m out
	_run(0.5)
	var p: Dictionary = mm.profile
	eq([p["kills"], p["headshots"], p["kills_by_weapon"].get("peregrine", 0)], [1, 1, 1], "one kill, one headshot, on the Kairos")
	eq(p["mastery"].get("peregrine", 0.0), 1.0, "a player counts as a whole kill towards mastery")
	between(p["longest_shot_m"], 69.0, 71.0, "the longest shot is kept")
	eq(p["best_chain"], 1, "a trick kill starts a chain")
	_run(1.5)
	_shoot("att", "d2", 1.1, "peregrine")
	_run(0.5)
	between(p["mastery"]["peregrine"], 1.33, 1.34, "a bot counts as a third")
	eq(p["kills"], 2, "but as a whole kill in the career")
	mm._apply_damage("att", "d3", 200, "knife", {"melee": true}, Vector3.ZERO, "body")
	eq(p["mastery"].get("knife", 0.0), 1.0, "the Karambit has its own count")
	between(p["longest_shot_m"], 69.0, 71.0, "a knife kill is no shot")
	_until("match_end", 14.7)
	eq([p["matches"].get("snd", 0), p["wins"].get("snd", 0)], [1, 1], "the match and the win are counted")
	mm.load_profile(path)
	eq([mm.profile["kills"], mm.profile["matches"].get("snd", 0)], [3, 1], "and it is all on disk")
	mm.profile_path = ""
	mm.profile = {}
	mm.local_id = keep
	DirAccess.remove_absolute(ProjectSettings.globalize_path(path))

# --- Idea 5: a map that changes -----------------------------------------------------------------------------

func test_river_fog_rolls_in_and_limits_sight_low_down() -> void:
	_setup("ffa", {"fog_after_sec": 1.0, "fog_roll_sec": 2.0, "zone_after_sec": 9999.0}, [["a", ""], ["b", ""]])
	var said := []
	var on_change := func(what: String, on: bool) -> void: said.append([what, on])
	mm.map_changed.connect(on_change)
	eq(mm.map_state["fog"], 0.0, "clear at the start")
	eq(mm.sight_at(Vector3(0, 1.6, 0)), 1000.0, "and no limit on sight")
	_run(2.0)
	eq(said, [["fog", true]], "it is announced once")
	between(mm.map_state["fog"], 0.45, 0.55, "half way in after half the time")
	_run(1.2)
	eq(mm.map_state["fog"], 1.0, "fully in")
	eq(mm.sight_at(Vector3(0, 1.6, 0)), 75.0, "down in it you see 75 m")
	eq(mm.sight_at(Vector3(0, 4.8, 0)), 1000.0, "from the upper town you look out over it")
	ok(mm.fog_hides(Vector3(0, 1.6, 0), Vector3(0, 1.6, 80)), "80 m apart on the quay: lost")
	ok(not mm.fog_hides(Vector3(0, 1.6, 0), Vector3(0, 1.6, 60)), "60 m apart: still seen")
	ok(not mm.fog_hides(Vector3(0, 4.8, 0), Vector3(0, 1.6, 80)), "from above: seen")
	eq(mm.build_roster()["world"]["map"], [true, false, 1.0, 0.0], "clients who join late are told")
	mm.map_changed.disconnect(on_change)
	# Search and Destroy: from half time
	_setup("snd", {"rounds_to_win": 3}, FOUR)
	_to_live()
	eq(mm._fog_on, false, "no fog in the first half")
	mm._end_round("attack", "test", 0)
	_until("buy")
	mm._end_round("defense", "test", 0)
	_until("buy")
	eq([mm.round_number, mm._fog_on], [3, true], "it rolls in at half time")
	eq(mm._tide_on, true, "and with a side one round from winning the tide is in too")

func test_the_tide_slows_splashes_and_stops_slides() -> void:
	_setup("snd", {"rounds_to_win": 7}, FOUR)
	var m := _arena()
	m.tide_zones = [{"id": "test", "low": -1.0, "high": 0.4, "min": Vector3(-100, -1, -100), "max": Vector3(100, 1, 0)}]
	_to_live()
	eq(mm._tide_on, false, "dry while nobody is close to winning")
	mm.score_attack = 5
	mm._end_round("defense", "test", 0)
	var lines := []
	var on_line := func(title: String, _sub: String, _col: String) -> void: lines.append(title)
	mm.announcement.connect(on_line)
	_until("buy")
	_run(3.5)
	mm.announcement.disconnect(on_line)
	eq(lines.back(), "TIDE IN", "after the round banner, so it is read")
	ok(lines.has("TIDE IN"), "two rounds from the end the tide is announced")
	_to_live()
	_run(8.0)
	eq(mm.map_state["tide"], 1.0, "it is in after twenty seconds")
	# Dry side (z > 0) against wet side (z < 0), same sprint
	_place("att", Vector3(0, 0, 40))
	_place("d1", Vector3(10, 0, -40))
	_press("att", {"forward": 1.0, "sprint": true, "yaw": PI * 0.5})
	_press("d1", {"forward": 1.0, "sprint": true, "yaw": PI * 0.5})
	_run(2.0)
	var dry: float = mm.get_body("att").speed_xz()
	var wet: float = mm.get_body("d1").speed_xz()
	between(mm.combatants["d1"]["wet"], 0.39, 0.41, "0.4 m of water at the feet")
	eq(mm.combatants["att"]["wet"], 0.0, "none on the dry side")
	between(wet / dry, 0.6, 0.66, "knee-deep water takes over a third of the speed (%.2f against %.2f m/s)" % [wet, dry])
	_press("att", {"forward": 1.0, "sprint": true, "yaw": PI * 0.5, "crouch": true, "crouch_pressed": true})
	_press("d1", {"forward": 1.0, "sprint": true, "yaw": PI * 0.5, "crouch": true, "crouch_pressed": true})
	_run(0.1)
	eq([mm.combatants["att"]["move_state"], mm.combatants["d1"]["move_state"] == "sliding"], ["sliding", false], "a slide on dry ground, none in the water")

# --- Throwables: into the hand, wound up, thrown on release ---------------------------------------------------

func test_a_throwable_comes_into_the_hand_and_leaves_on_release() -> void:
	_setup("snd", {}, FOUR)
	_arena()
	var c: Dictionary = mm.combatants["att"]
	c["money"] = 5000
	mm.try_buy("att", "flash")
	mm.try_buy("att", "flash")
	mm.try_buy("att", "smoke")
	_to_live()
	_place("att", Vector3(0, 0, 40))
	for id: String in ["d1", "d2", "d3"]:
		_place(id, Vector3(60, 0, -60))
	var started := []
	var on_start := func(id: String, type: String) -> void: started.append([id, type])
	mm.throw_started.connect(on_start)
	_press("att", {"yaw": 0.0, "pitch": 0.2, "throw_grenade": "flash"})
	_run(1.0)
	eq([c["nade"], mm.grenades.size(), c["flashes"]], ["flash", 0, 2], "its key: in the hand, nothing thrown, nothing spent")
	var ammo: int = c["ammo"]
	_press("att", {"yaw": 0.0, "pitch": 0.2, "ads": true})
	_run(0.6)
	eq([mm.grenades.size(), c["ads_progress"], c["nade"], started], [0, 0.0, "flash", []], "the right click does nothing: no throw, no aim")
	_press("att", {"yaw": 0.0, "pitch": 0.2, "ads": true, "fire": true, "fire_pressed": true})
	_run(0.15)
	eq([started, mm.grenades.size(), c["nade"], c["flashes"]], [[], 0, "flash", 2], "holding left click winds and keeps flash in hand")
	ok(float(c["nade_wind"]) > 0.5, "throw wind climbs while holding")
	_press("att", {"yaw": 0.0, "pitch": 0.2, "ads": true})
	_step()
	eq([started, mm.grenades.size()], [[["att", "flash"]], 0], "releasing left click: the arm goes, nothing in the air yet")
	_run(mm.THROW_RELEASE_MIN_SEC - 0.03)
	eq(mm.grenades.size(), 0, "still in the hand just before the release")
	_run(0.08)
	eq([mm.grenades.size(), c["flashes"], c["nade"]], [1, 1, ""], "then it leaves, one fewer, and the weapon is back")
	_run(0.3)
	eq([c["ads_progress"], c["ammo"]], [0.0, ammo], "right button still down: no aim and no shot on top of it")
	_press("att", {"yaw": 0.0, "pitch": 0.2})
	var from: Vector3 = mm.grenades[0]["pos"]
	var bang := []
	var on_bang := func(_t: String, pos: Vector3, _r: float) -> void: bang.append(pos)
	mm.explosion.connect(on_bang)
	_run(2.0)
	mm.explosion.disconnect(on_bang)
	eq(bang.size(), 1, "one click, one throw: it goes off once")
	eq(c["ammo"], ammo, "and the weapon has not fired")
	eq(mm.grenades.size(), 0, "and holding the button threw no second one")
	if bang.size() == 1:
		ok(from.distance_to(bang[0]) >= 8.0, "a throw goes off %.1f m away" % from.distance_to(bang[0]))
		note("flash throw, 0.2 rad up: goes off %.1f m from the hand" % from.distance_to(bang[0]))
	# The same throw at any angle: looking down throws it down, just as hard
	mm.combatants["att"]["flashes"] = 2
	for pitch: float in [0.0, -1.0]:
		_press("att", {"yaw": 0.0, "pitch": pitch, "throw_grenade": "flash"})
		_step()
		_press("att", {"yaw": 0.0, "pitch": pitch, "fire": true, "fire_pressed": true})
		_step()
		_press("att", {"yaw": 0.0, "pitch": pitch})
		while mm.grenades.is_empty():
			_step()
		var hand: Vector3 = (mm.grenades[0]["vel"] as Vector3) - Vector3(0, 3.4, 0) # less the little lift every throw has
		between(hand.length(), 18.5, 20.0, "looking %.1f rad: thrown at full strength (m/s)" % pitch)
		between(asin(hand.normalized().y), pitch - 0.05, pitch + 0.05, "and where the player looks")
		_press("att", {"yaw": 0.0, "pitch": pitch})
		_run(1.6)
	# Switching weapon while holding left click cancels the grenade unspent
	c["flashes"] = 1
	_press("att", {"yaw": 0.0, "throw_grenade": "flash"})
	_step()
	_press("att", {"yaw": 0.0, "fire": true, "fire_pressed": true})
	_run(0.12)
	_press("att", {"yaw": 0.0, "select_slot": "secondary"})
	_step()
	_press("att", {"yaw": 0.0})
	_run(0.4)
	eq([c["flashes"], c["nade"], float(c["nade_wind"])], [1, "", 0.0], "putting away while held cancels unspent")
	# Out of a full sprint the click is still the throw's alone: no shot waits behind it
	c["flashes"] = 1
	_press("att", {"yaw": 0.0, "forward": 1.0, "sprint": true, "throw_grenade": "flash"})
	_run(0.5)
	_press("att", {"yaw": 0.0, "forward": 1.0, "sprint": true, "fire": true, "fire_pressed": true})
	_step()
	_press("att", {"yaw": 0.0, "forward": 1.0, "sprint": true})
	_run(0.4)
	_press("att", {"yaw": 0.0})
	_run(1.6)
	eq([c["flashes"], c["ammo"]], [0, ammo], "thrown on the run, nothing fired after it")
	_press("att", {"yaw": 0.0, "fire": true, "fire_pressed": true})
	_step()
	eq(c["ammo"], ammo - 1, "and the next click is a shot again")
	# A right button pressed as the arm swings is a new wish: it aims once the weapon is back
	_run(1.5)
	c["flashes"] = 1
	_press("att", {"yaw": 0.0, "throw_grenade": "flash"})
	_step()
	_press("att", {"yaw": 0.0, "fire": true, "fire_pressed": true})
	_step()
	_press("att", {"yaw": 0.0, "ads": true})
	_run(mm.THROW_RELEASE_SEC - 0.08)
	eq(c["ads_progress"], 0.0, "not while the arm is swinging")
	_run(0.3)
	ok(c["ads_progress"] > 0.5, "then it aims (%.2f)" % c["ads_progress"])
	_run(1.5)
	# Put away without throwing
	_press("att", {"yaw": 0.0, "throw_grenade": "smoke"})
	_step()
	eq(c["nade"], "smoke", "the smoke in the hand")
	_press("att", {"yaw": 0.0, "select_slot": "primary"})
	_step()
	eq(c["nade"], "smoke", "the key of an empty slot does nothing")
	_press("att", {"yaw": 0.0, "select_slot": "secondary"})
	_step()
	eq([c["nade"], c["smokes"]], ["", 1], "a weapon key puts it away unspent")
	mm.throw_started.disconnect(on_start)
	# On the real map, from a spawn: it still flies
	_setup("snd", {}, FOUR)
	mm.combatants["att"]["money"] = 5000
	mm.try_buy("att", "flash")
	_to_live()
	var c2: Dictionary = mm.combatants["att"]
	# The spawn looks at a house front six metres away: turn to where the street is open
	var open_yaw: float = c2["yaw"]
	for q in 8:
		var look := MoveSim.forward_dir(q * PI * 0.25, 0.0)
		if not mm.map.raycast(c2["pos"] + Vector3(0, 1.5, 0), look, 30.0) and not mm.map.raycast(c2["pos"] + Vector3(0, 4.5, 0), look, 30.0):
			open_yaw = q * PI * 0.25
			break
	_throw("att", "flash", open_yaw, 0.2)
	var from2: Vector3 = mm.grenades[0]["pos"]
	var last: Vector3 = from2
	while not mm.grenades.is_empty():
		last = mm.grenades[0]["pos"]
		_step()
	note("on Ribeira from the Strikers' spawn, down the open street, the same throw goes off %.1f m away" % from2.distance_to(last))
	ok(from2.distance_to(last) >= 8.0, "it does not drop at the feet there either")

## The line on the screen is the flight: each tick of it, each bounce and where it ends, against a real throw by hand.
func test_the_throw_preview_is_the_flight() -> void:
	_setup("snd", {}, FOUR)
	_arena().add_box(Vector3(-20, 0, -0.15), Vector3(20, 9, 0.15), false, "wall")
	_to_live()
	for id: String in ["d1", "d2", "d3"]:
		_place(id, Vector3(60, 0, -60))
	var c: Dictionary = mm.combatants["att"]
	var bangs := []
	var hops := [0]
	var on_bang := func(type: String, pos: Vector3, radius: float) -> void: bangs.append([type, pos, radius])
	var on_hop := func(_id: int, _pos: Vector3, _speed: float) -> void: hops[0] += 1
	mm.explosion.connect(on_bang)
	mm.grenade_bounced.connect(on_hop)
	for how: Array in [ # [what, type, from, pitch, bounces, in the air to the end, what goes off]
			["flash, straight", "flash", Vector3(0, 0, 40), 0.6, 0, true, "flash"],
			["smoke, off the floor", "smoke", Vector3(0, 0, 40), 0.0, 3, false, "smoke"],
			["smoke, off a wall", "smoke", Vector3(0, 0, 8), 0.1, 3, false, "smoke"],
			["molly, on the floor", "molly", Vector3(0, 0, 40), -0.1, 1, false, "molly"],
			["molly, off a wall and on the floor", "molly", Vector3(0, 0, 6), 0.2, 2, false, "molly"],
			["molly, out of time just over the floor", "molly", Vector3(0, 0, 60), 0.88, 0, false, "molly"],
			["molly, out of time high up", "molly", Vector3(0, 0, 60), 1.3, 0, true, "molly_fizzle"]]:
		var what: String = how[0]
		c[mm.NADE_KEYS[how[1]]] = 1
		_press("att", {"yaw": 0.0, "pitch": how[3]})
		_place("att", how[2])
		_run(0.2)
		var line: Dictionary = mm.predict_throw("att", how[1])
		var points: PackedVector3Array = line["points"]
		bangs.clear()
		hops[0] = 0
		_press("att", {"yaw": 0.0, "pitch": how[3], "throw_grenade": how[1]})
		_step()
		_press("att", {"yaw": 0.0, "pitch": how[3], "fire": true, "fire_pressed": true})
		_step()
		_press("att", {"yaw": 0.0, "pitch": how[3]})
		var steps := 0
		var off := 0.0
		for i in 200:
			_step()
			if not bangs.is_empty():
				break
			if not mm.grenades.is_empty():
				steps += 1
				off = maxf(off, (mm.grenades[0]["pos"] as Vector3).distance_to(points[mini(steps, points.size() - 1)]))
		if not eq(bangs.size(), 1, what + ": it goes off"):
			continue
		between(off, 0.0, 0.0001, what + ": the flight stays on the line (metres off at worst)")
		eq(steps, points.size() - 2, what + ": and is as long")
		eq([bangs[0][0], bangs[0][1]], [how[6], line["end_pos"]], what + ": it ends where the line does")
		eq([line["bounces"].size(), hops[0]], [how[4], how[4]], what + ": the same bounces")
		eq([line["airburst"], line["end_normal"]], [how[5], Vector3.UP], what + ": in the air or on the floor")
		if bangs[0][2] > 0.0 and how[1] != "flash":
			eq(line["radius"], bangs[0][2], what + ": as wide")
		if what.contains("wall"):
			eq(line["bounces"][0]["normal"], Vector3(0, 0, 1), what + ": the wall turns it back")
			between(line["bounces"][0]["pos"].z, 0.15 + MapData.BALL_RADIUS - 0.001, 0.15 + MapData.BALL_RADIUS + 0.001, what + ": and the mark is on it (m)")
		mm.grenades.clear()
		mm.fires.clear()
	# On the run, sliding, with a look and a place of the caller's own: the sums are the throw's
	var b: MoveBody = mm.get_body("att")
	_place("att", Vector3(3, 0, 30))
	b.vx = 4.0
	b.vz = -6.5
	b.state = MoveBody.SLIDING
	for type: String in mm.NADE_KEYS:
		mm.grenades.clear()
		c[mm.NADE_KEYS[type]] = 1
		c["yaw"] = 0.4
		c["pitch"] = 0.15
		mm._throw_grenade("att", c, b, type)
		var g: Dictionary = mm.grenades[0]
		var launch: Dictionary = mm.grenade_launch(c["pos"], b, 0.4, 0.15, type)
		eq([g["pos"], g["vel"]], [launch["origin"], launch["vel"]], type + " on the run: one set of sums")
		c["yaw"] = -2.0
		c["pitch"] = -1.0
		var line: Dictionary = mm.predict_throw("att", type, 0.4, 0.15, Vector3(3, 0, 30))
		var off := 0.0
		for i in range(1, line["points"].size()):
			mm.map.step_ball(g, T)
			off = maxf(off, (g["pos"] as Vector3).distance_to(line["points"][i]))
		eq(off, 0.0, type + " on the run: on the line")
	mm.grenades.clear()
	eq([mm.predict_throw("nobody", "flash"), mm.predict_throw("att", "frag")], [{}, {}], "nobody, or no such throwable: no line")
	mm.map = null
	eq(mm.predict_throw("att", "flash"), {}, "nor without a map")
	mm.explosion.disconnect(on_bang)
	mm.grenade_bounced.disconnect(on_hop)
	mm.stop_match()

func test_only_search_and_destroy_hears_bomb_and_side_lines() -> void:
	var am: Node = tree.root.get_node("AudioManager")
	_setup("oitc", {}, THREE)
	am.reset_log()
	for key: String in ["you_attack", "you_defend", "bomb_planted_a", "round_win_strikers", "halftime", "round_live"]:
		am.play_announcer(key)
	var said := []
	for k: String in am.fired.keys():
		if k.begins_with("announcer/"): said.append(k)
	eq(said, [], "one in the chamber never gets a bomb or side line")
	am.play_announcer("match_start")
	ok(am.fired.has("announcer/match_start"), "the lines that fit every mode are still spoken")
	am.stop_loops()

func test_a_real_shot_through_a_thin_wall_confirms_as_a_wallbang() -> void:
	_setup("snd", {}, FOUR)
	var m := _arena()
	m.add_box(Vector3(-3, 0, -0.15), Vector3(3, 4, 0.15), false, "sheet")
	_to_live()
	_place("att", Vector3(0, 0, 10))
	_place("d1", Vector3(0, 0, -10))
	mm.combatants["d1"]["hp"] = 1000
	var keep: String = mm.local_id
	mm.local_id = "att"
	mm.dedicated = false
	var keep_provider: Callable = mm.local_input_provider
	mm.local_input_provider = func() -> MoveInput: return sent["att"]
	var seen := []
	var on_confirm := func(t: String, _d: int, _k: bool, style: Dictionary) -> void: seen.append([t, style.get("wallbang", false), style.get("headshot", false)])
	mm.hit_confirmed.connect(on_confirm)
	_shoot("att", "d1", 1.2, "peregrine")
	_run(0.3)
	_shoot("att", "d1", 1.66, "peregrine")
	_run(0.3)
	mm.hit_confirmed.disconnect(on_confirm)
	mm.local_input_provider = keep_provider
	mm.local_id = keep
	mm.dedicated = true
	eq(seen, [["d1", true, false], ["d1", true, true]], "the shooter's marker is told: through the wall, and the second one a head")

func test_the_saved_profile_can_be_read_without_counting() -> void:
	var path := "user://test_profile_read.cfg"
	var cfg := ConfigFile.new()
	cfg.set_value("profile", "kills", 42)
	cfg.set_value("profile", "mastery", {"merlin": 120.0})
	cfg.save(path)
	mm.load_profile(path, false)
	eq([mm.profile["kills"], mm.profile["mastery"]["merlin"]], [42, 120.0], "the menus see the saved numbers")
	eq(mm.profile_path, "", "and nothing will be counted or written")
	var keep_fin: Dictionary = GameConfig.finishes.duplicate()
	GameConfig.finishes["merlin"] = "ember"
	eq(db.local_finish("merlin"), "carbon", "a finish not yet earned is not worn (120 of 250)")
	GameConfig.finishes["merlin"] = "gilt"
	eq(db.local_finish("merlin"), "gilt", "an earned one is")
	GameConfig.finishes = keep_fin
	mm.profile = {}
	DirAccess.remove_absolute(ProjectSettings.globalize_path(path))

# --- G3: Q takes out the last thing held ----------------------------------------------------------------------

func test_q_goes_back_to_the_last_thing_held_and_a_drawn_weapon_needs_its_draw_time() -> void:
	_setup("snd", {}, FOUR)
	_arena()
	var c: Dictionary = mm.combatants["att"]
	c["money"] = 5000
	mm.try_buy("att", "smoke")
	_to_live()
	_place("att", Vector3(0, 0, 40))
	_place("d1", Vector3(0, 0, 10))
	for id: String in ["d2", "d3"]:
		_place(id, Vector3(60, 0, -60))
	var tap := func(slot: String) -> void:
		_press("att", {"yaw": 0.0, "select_slot": slot})
		_step()
	tap.call("last")
	eq(c["active_slot"], "melee", "Q at the start: the knife (the other thing carried)")
	tap.call("last")
	eq(c["active_slot"], "secondary", "Q again: back to the revolver")
	_press("att", {"yaw": 0.0, "throw_grenade": "smoke"})
	_step()
	eq(c["nade"], "smoke", "the smoke comes into the hand")
	tap.call("last")
	eq([c["nade"], c["active_slot"]], ["", "secondary"], "Q: back to the revolver, smoke unspent")
	tap.call("last")
	eq(c["nade"], "smoke", "Q: the smoke again")
	tap.call("melee")
	tap.call("last")
	eq(c["nade"], "smoke", "from the knife, Q is the smoke that was held before it")
	_press("att", {"yaw": 0.0, "pitch": 0.3, "fire": true, "fire_pressed": true})
	_step()
	_press("att", {"yaw": 0.0, "pitch": 0.3})
	_run(mm.THROW_RELEASE_SEC + 0.05)
	eq(c["smokes"], 0, "thrown with the left click")
	tap.call("last")
	eq([c["nade"], c["active_slot"]], ["", "secondary"], "with no smoke left Q does not conjure one: the other weapon")
	# Draw time: the weapon cannot fire until it is up
	tap.call("melee")
	_run(1.0)
	tap.call("secondary")
	var ammo: int = c["ammo"]
	var draw: float = db.get_spec("shrike")["draw_block"]
	_press("att", {"yaw": 0.0, "fire": true, "fire_pressed": true})
	_run(draw - 0.1)
	eq(c["ammo"], ammo, "no shot %.2f s into a %.2f s draw" % [draw - 0.1, draw])
	_run(0.2)
	eq(c["ammo"], ammo - 1, "the click is kept and fires the moment it is up")
	ok(InputMap.has_action("quick_switch"), "and Q is an action the key settings can rebind")

# --- G5: medals and milestones -----------------------------------------------------------------------------------

func test_a_milestone_counts_the_kills_of_one_life() -> void:
	_setup("snd", {"buy_time": 0.1}, FOUR)
	_arena()
	var tiers := []
	var on_tier := func(tier: int, player: String) -> void: tiers.append([tier, player])
	mm.milestone_reached.connect(on_tier)
	var att: Dictionary = mm.combatants["att"]
	# Rounds of the first half: who falls, one after the other, to whom
	var kill := func(who: String) -> void: mm._apply_damage("att", who, 200, "peregrine", {}, Vector3.ZERO, "body")
	var next_round := func() -> void:
		_step()
		eq(mm.phase, "round_end", "the round is decided")
		mm.phase_timer = 0.0
		_until("buy", 0.1)
		_until("live", 0.2)
	_until("live", 0.2)
	for who: String in ["d1", "d2", "d3"]: kill.call(who)
	eq(att["kill_streak"], 3, "three, and the round")
	next_round.call()
	eq(att["kill_streak"], 3, "alive into the next round: still three")
	kill.call("d1")
	mm._apply_damage("d2", "att", 200, "peregrine", {}, Vector3.ZERO, "body")
	eq([att["kill_streak"], att["best_streak"], att["kills"]], [0, 4, 4], "dead after four")
	kill.call("d2") # their fire burns on: a kill, but of no life
	eq([att["kill_streak"], att["kills"], tiers], [0, 5, []], "the fifth kill of the match is no milestone")
	next_round.call()
	kill.call("d1")
	eq([att["kill_streak"], att["kills"], tiers], [1, 6, []], "nor is the first of the next life")
	kill.call("d2")
	kill.call("d3")
	next_round.call()
	kill.call("d1")
	eq(tiers, [], "four")
	kill.call("d2")
	eq(tiers, [[5, "att"]], "five in one life, over two rounds: Fledgling")
	mm._apply_damage("d3", "att", 200, "peregrine", {}, Vector3.ZERO, "body")
	next_round.call()
	for who: String in ["d1", "d2", "d3"]: kill.call(who)
	next_round.call()
	for who: String in ["d1", "d2"]: kill.call(who)
	eq(tiers, [[5, "att"], [5, "att"]], "five more in the next life: Fledgling again")
	kill.call("d3")
	eq([att["kill_streak"], att["best_streak"]], [6, 6], "six")
	var row: Dictionary = mm.get_ranked_scoreboard()[0]
	eq([row["id"], row["kill_streak"], row["best_streak"]], ["att", 6, 6], "both on the board")
	ok(mm.build_roster()["players"].all(func(r: Dictionary) -> bool: return r.has("kill_streak") and r.has("best_streak")), "and sent to every player")
	next_round.call()
	eq([mm.round_number, att["team"], att["kill_streak"], att["best_streak"]], [7, "defense", 0, 6], "the change of sides starts the count again, the best life stays")
	mm.start_match("snd", "ribeira", mm.config.duplicate())
	eq([mm.combatants["att"]["kill_streak"], mm.combatants["att"]["best_streak"]], [0, 0], "a new match has neither")
	mm.milestone_reached.disconnect(on_tier)

func test_medals_and_milestones_are_events_and_the_profile_counts_them() -> void:
	var path := "user://test_profile_medals.cfg"
	DirAccess.remove_absolute(ProjectSettings.globalize_path(path))
	_setup("snd", {"rounds_to_win": 1}, FOUR)
	_arena()
	var got := []
	var tiers := []
	var on_medal := func(id: String, player: String) -> void: got.append([id, player])
	var on_tier := func(tier: int, player: String) -> void: tiers.append([tier, player])
	mm.medal_earned.connect(on_medal)
	mm.milestone_reached.connect(on_tier)
	var keep: String = mm.local_id
	mm.local_id = "att"
	mm.load_profile(path)
	_to_live()
	mm.wind = Vector3.ZERO
	_place("att", Vector3(0, 0, 0))
	_place("d1", Vector3(0, 0, -70))
	_place("d2", Vector3(30, 0, -20))
	_place("d3", Vector3(-30, 0, -20))
	mm.combatants["att"]["kill_streak"] = 3
	_shoot("att", "d1", 1.66, "peregrine") # a head, 70 m out, the first kill of the round
	_run(0.3)
	for id: String in ["one_shot", "headshot", "longshot", "first_blood"]:
		ok(got.has([id, "att"]), "medal %s (got %s)" % [id, got])
	ok(not got.has(["double", "att"]) and tiers.is_empty(), "one kill is no double, four kills no milestone")
	mm._apply_damage("att", "d2", 200, "peregrine", {"wallbang": true, "midair": true}, Vector3.ZERO, "body")
	for id: String in ["double", "wallbang", "airborne"]:
		ok(got.has([id, "att"]), "medal %s" % id)
	eq(tiers, [[5, "att"]], "the fifth kill is a milestone (Fledgling)")
	eq(got.count(["first_blood", "att"]), 1, "first blood is once a round")
	ok(not got.has(["clutch", "att"]), "no clutch before the round is won")
	mm._apply_damage("att", "d3", 200, "peregrine", {"wallrun": true, "midair": true, "noscope": true}, Vector3.ZERO, "body")
	for id: String in ["triple", "wallrun_kill", "noscope"]:
		ok(got.has([id, "att"]), "medal %s (got %s)" % [id, got])
	eq(got.count(["airborne", "att"]), 1, "a wall-run kill is not also airborne")
	for pair: Array in got:
		ok(mm.MEDALS.has(pair[0]), "%s is a known id" % pair[0])
	_run(0.1)
	ok(got.has(["clutch", "att"]), "one against three and the round won: a clutch")
	_until("match_end", 14.7) # over and saved
	mm.load_profile(path)
	eq([mm.profile["medals"].get("headshot", 0), mm.profile["medals"].get("clutch", 0), mm.profile["milestones"].get(5, 0)], [1, 1, 1],
		"and the profile has counted them")
	mm.medal_earned.disconnect(on_medal)
	mm.milestone_reached.disconnect(on_tier)
	mm.profile_path = ""
	mm.profile = {}
	mm.local_id = keep
	DirAccess.remove_absolute(ProjectSettings.globalize_path(path))

func _medals_of(shoot: Callable) -> Array:
	var got := []
	var on_medal := func(id: String, player: String) -> void: got.append([id, player])
	mm.medal_earned.connect(on_medal)
	shoot.call()
	_run(0.3)
	mm.medal_earned.disconnect(on_medal)
	return got.filter(func(m: Array) -> bool: return m[1] == "att").map(func(m: Array) -> String: return m[0])

func test_medals_from_real_shots_through_smoke_quickscope_noscope_airborne_and_wallbang() -> void:
	var fresh := func() -> void:
		_setup("snd", {"rounds_to_win": 7}, FOUR)
		_arena()
		_to_live()
		mm.wind = Vector3.ZERO
		_place("att", Vector3(0, 0, 0))
		_place("d1", Vector3(0, 0, -30))
		_place("d2", Vector3(70, 0, 60))
		_place("d3", Vector3(-70, 0, 60))
		mm.give_weapon("att", "harrier")
	# Smoke between the two, then the same shot with the smoke off to one side
	for x: float in [0.0, 12.0]:
		fresh.call()
		mm.grenades.append({"id": 900, "type": "smoke", "owner": "d2", "team": "defense", "pos": Vector3(x, 0.1, -15), "vel": Vector3.ZERO,
			"resting": true, "remaining": 12.0, "active": true, "radius": 4.8})
		var got: Array = _medals_of(func() -> void: _shoot("att", "d1", 1.2, "harrier"))
		ok(not mm.combatants["d1"]["alive"], "the shot kills")
		eq(got.has("through_smoke"), x == 0.0, "smoke %.0f m off the line: medals %s" % [x, got])
		ok(not got.has("quickscope") and not got.has("noscope") and not got.has("airborne") and not got.has("wallbang"), "a slow scoped shot is none of the others (%s)" % [got])
	var chest := atan2(1.2 - MoveSim.EYE_HEIGHT, 30.0)
	# Quickscope: fired the moment the scope is up
	fresh.call()
	var fast: Array = _medals_of(func() -> void:
		_press("att", {"yaw": 0.0, "pitch": chest, "ads": true})
		_run(float(db.WEAPONS["harrier"]["ads_time"]) + 0.02)
		_press("att", {"yaw": 0.0, "pitch": chest, "ads": true, "fire": true, "fire_pressed": true}))
	ok(fast.has("quickscope") and not fast.has("noscope"), "fired as the scope comes up: quickscope (%s)" % [fast])
	# No scope, at arm's length so that the spread cannot miss
	fresh.call()
	_place("d1", Vector3(0, 0, -2.0))
	var hip: Array = _medals_of(func() -> void: _press("att", {"yaw": 0.0, "pitch": -0.15, "fire": true, "fire_pressed": true}))
	ok(hip.has("noscope") and not hip.has("quickscope"), "from the hip: no scope (%s)" % [hip])
	# In the air: jump, and fire near the top
	fresh.call()
	_place("d1", Vector3(0, 0, -2.0))
	var up: Array = _medals_of(func() -> void:
		_press("att", {"yaw": 0.0, "pitch": -0.5, "jump": true, "jump_pressed": true})
		_run(0.15)
		_press("att", {"yaw": 0.0, "pitch": -0.5, "fire": true, "fire_pressed": true}))
	ok(up.has("airborne") and not up.has("wallrun_kill"), "fired in the air: airborne (%s)" % [up])
	# Through a wall
	fresh.call()
	mm.map.add_box(Vector3(-3, 0, -15.2), Vector3(3, 4, -15.0), false, "sheet")
	var wall: Array = _medals_of(func() -> void: _shoot("att", "d1", 1.2, "harrier"))
	ok(wall.has("wallbang") and not wall.has("through_smoke"), "through a thin wall: wallbang (%s)" % [wall])

func test_a_clutch_needs_two_against_you_and_a_lost_round_gives_none() -> void:
	# One against one from the start of the end: no clutch
	_setup("snd", {"rounds_to_win": 7}, [["att", "attack"], ["d1", "defense"]])
	_arena()
	_to_live()
	var got: Array = _medals_of(func() -> void: mm._apply_damage("att", "d1", 200, "harrier", {}, Vector3.ZERO, "body"))
	eq([mm.phase, got.has("clutch")], ["round_end", false], "one against one is no clutch")
	# Two against two; one falls, the one left loses
	_setup("snd", {"rounds_to_win": 7}, [["att", "attack"], ["mate", "attack"], ["d1", "defense"], ["d2", "defense"]])
	_arena()
	_to_live()
	got = _medals_of(func() -> void:
		mm._apply_damage("d1", "mate", 200, "harrier", {}, Vector3.ZERO, "body")
		mm._apply_damage("d1", "att", 200, "harrier", {}, Vector3.ZERO, "body"))
	eq([mm.phase, got.has("clutch")], ["round_end", false], "left alone and beaten: no clutch")
	# The same start, won
	_setup("snd", {"rounds_to_win": 7}, [["att", "attack"], ["mate", "attack"], ["d1", "defense"], ["d2", "defense"]])
	_arena()
	_to_live()
	got = _medals_of(func() -> void:
		mm._apply_damage("d1", "mate", 200, "harrier", {}, Vector3.ZERO, "body")
		mm._apply_damage("att", "d1", 200, "harrier", {}, Vector3.ZERO, "body")
		mm._apply_damage("att", "d2", 200, "harrier", {}, Vector3.ZERO, "body"))
	eq([mm.phase, got.count("clutch")], ["round_end", 1], "left alone against two and won: a clutch")

# --- EMP: disables enemy exo jetpacks for 30s (Tracker still outlines hit enemies) -----------------------------

func test_emp_disables_enemy_jetpacks_for_thirty_seconds_without_affecting_allies() -> void:
	_setup("snd", {}, [["me", "attack"], ["mate", "attack"], ["d1", "defense"], ["d2", "defense"]])
	_arena()
	_to_live()
	var keep: String = mm.local_id
	mm.local_id = "me"
	mm.combatants["mate"]["streaks"] = ["emp"]
	_press("mate", {"use_streak": "emp"})
	_step()
	between(mm.intel["attack"]["emp"], 29.9, 30.0, "EMP lasts 30 seconds")
	eq([mm.is_emp_jammed(mm.combatants["me"]), mm.is_emp_jammed(mm.combatants["d1"])], [false, true], "EMP jams enemies only")
	# Even with Stoop overdrive active, jammed enemy boost stays locked at 0 and cannot thruster-lift
	mm.combatants["d1"]["overdrive"] = 5.0
	var bd: MoveBody = mm.get_body("d1")
	bd.boost = 100.0
	bd.py = 1.5
	bd.vy = 0.0
	bd.state = MoveBody.AIRBORNE
	var bm: MoveBody = mm.get_body("me")
	bm.boost = 100.0
	bm.py = 1.5
	bm.vy = 0.0
	bm.state = MoveBody.AIRBORNE
	_press("d1", {"jump": true})
	_press("me", {"jump": true})
	_step()
	eq(mm.combatants["d1"]["boost"], 0.0, "jammed enemy boost forced to 0 even under Stoop")
	ok(mm.combatants["me"]["boost"] > 0.0, "ally retains jetpack boost during friendly EMP")
	ok(bm.vy > bd.vy, "ally gets thruster lift while jammed enemy falls")
	# Tracker outline remains functional independently of EMP
	mm.reveal_timers["d2"] = 1.0
	eq([mm.reveals("d1"), mm.reveals("d2")], [false, true], "EMP does not grant wallhack, Tracker still reveals hit targets")
	_run(float(WeaponDB.get_streak("emp")["duration"]) + 0.1)
	eq(mm.is_emp_jammed(mm.combatants["d1"]), false, "EMP expires after 30 seconds")
	mm.local_id = keep

func test_smoke_puff_shader_and_count_optimized_for_fps() -> void:
	var fx := FXManager.new()
	ok(FXManager.PUFFS <= 8, "smoke puff count reduced for FPS (%d)" % FXManager.PUFFS)
	var pools := FXPools.new()
	tree.root.add_child(pools)
	var mesh := pools.puff_mesh() as QuadMesh
	var mat := mesh.material as ShaderMaterial
	ok(mat != null and mat.shader != null, "smoke puffs use custom shader material")
	var code: String = mat.shader.code
	ok(code.contains("shadows_disabled") and code.contains("specular_disabled") and not code.contains("hint_depth_texture"), "smoke puffs skip depth-read proximity fade, specular, and shadows")
	pools.free()
	fx.free()

# --- G8: aim punch ----------------------------------------------------------------------------------------------

func test_a_hit_kicks_the_aim_more_from_a_heavier_gun_and_it_is_back_in_a_third_of_a_second() -> void:
	between(rad_to_deg(deg_to_rad(Feel.aim_punch_deg("merlin"))), 0.99, 1.01, "Pilum: 1 degree")
	between(Feel.aim_punch_deg("harrier"), 2.49, 2.51, "Tormenta: 2.5 degrees")
	ok(Feel.aim_punch_deg("kestrel") < Feel.aim_punch_deg("peregrine"), "Velox under the Kairos")
	eq([Feel.aim_punch_deg("molly"), Feel.aim_punch_deg("zone")], [0.0, 0.0], "fire and ash kick nothing")
	_setup("snd", {}, [["me", "attack"], ["m1", "attack"], ["d1", "defense"]])
	_arena()
	_to_live()
	var keep: String = mm.local_id
	mm.local_id = "me"
	mm.dedicated = false
	var pc: Node3D = load("res://scripts/player/PlayerController.gd").new()
	tree.root.add_child(pc)
	pc.pitch = 0.0
	pc._on_player_hit("me", "m1", 10, "body", Vector3.FORWARD, false, "harrier")
	eq(pc._sample_input().pitch, 0.0, "a team-mate's hit does not move the aim")
	pc._on_player_hit("me", "d1", 10, "body", Vector3.FORWARD, false, "harrier")
	var inp: MoveInput = pc._sample_input()
	between(rad_to_deg(inp.pitch), 2.49, 2.51, "an enemy Tormenta throws the aim up 2.5 degrees: the shot goes there")
	ok(absf(rad_to_deg(inp.yaw - pc.yaw)) <= 1.26, "and a little to a side")
	pc._punch_t = 0.15
	between(rad_to_deg(pc._sample_input().pitch), 0.3, 1.3, "half way back at 0.15 s")
	pc._punch_t = 0.0
	eq(pc._sample_input().pitch, 0.0, "back where it was at 0.3 s")
	pc.queue_free()
	mm.dedicated = true
	mm.local_id = keep
