extends "res://tests/match_kit.gd"
## The killcam: every machine keeps the last seconds of what it showed and can play them again through someone's
## eyes, while the match itself carries on untouched.

func _step_rec() -> void:
	_step()
	mm._record()

func test_the_killcam_replays_the_killers_last_seconds() -> void:
	_setup("snd", {}, [["att", "attack"], ["d1", "defense"], ["d2", "defense"]])
	_arena()
	_to_live()
	_place("att", Vector3(0, 0, 30))
	_place("d1", Vector3(0, 0, -10))
	var keep_id: String = mm.local_id
	mm.local_id = "d1"
	mm.dedicated = false
	mm._rec.clear()
	mm._rec_events.clear()
	# The killer walks up for three seconds, waits in the scope for one and a half, then shoots
	var walked := {}
	_press("att", {"forward": 1.0, "yaw": 0.0})
	for i in 180:
		_step_rec()
		walked[mm._rec_clock] = mm.combatants["att"]["pos"]
	_press("att", {"yaw": 0.0})
	for i in 20:
		_step_rec()
	var c: Dictionary = mm.combatants["att"]
	var d: Vector3 = mm.combatants["d1"]["pos"] + Vector3(0, 1.66, 0) - (c["pos"] + Vector3(0, MoveSim.EYE_HEIGHT, 0))
	var aim := {"yaw": atan2(-d.x, -d.z), "pitch": atan2(d.y, Vector2(d.x, d.z).length()), "ads": true}
	_press("att", aim)
	for i in 90:
		_step_rec()
	aim["fire"] = true
	aim["fire_pressed"] = true
	_press("att", aim)
	for i in 90:
		_step_rec()
	ok(not mm.combatants["d1"]["alive"], "the Shrike to the head killed")
	var real_pos: Vector3 = mm.combatants["att"]["pos"]

	var shots := []
	var events := []
	var ended := []
	var on_event := func(sig: String, args: Array) -> void: events.append([sig, args[0], mm.shown(args[0]).get("alive", true)])
	var on_shot := func(id: String, _w: String, _f: Vector3, _t: Vector3, info: Dictionary) -> void: shots.append([id, info.get("replay", false)])
	var on_end := func(kind: String) -> void: ended.append(kind)
	mm.shot_fired.connect(on_shot)
	mm.playback_ended.connect(on_end)
	mm.playback_event.connect(on_event)
	ok(mm.start_killcam(), "the killcam starts")
	between(mm.playback["duration"], 4.45, 4.55, "it lasts 3 s before the kill and 1.5 s after")
	eq([mm.playback["watch_id"], mm.playback["victim_id"], mm.playback["weapon_id"]], ["att", "d1", "shrike"], "through the killer's eyes, and says who and with what")
	var from_stamp: int = int(mm._pb_from)
	from_stamp += from_stamp % 2
	ok(mm.shown("att")["pos"].distance_to(walked[from_stamp]) < 0.2, "it opens where the killer was 3 s before the kill")
	ok(mm.get_view_pos("att").distance_to(walked[from_stamp]) < 0.2, "and that is where the body is drawn")
	eq(mm.shown("d1")["alive"], true, "the victim is alive again in the recording")
	eq(mm.combatants["d1"]["alive"], false, "and still dead in the match")
	mm.advance_playback(1.0)
	var mid: int = from_stamp + roundi(60.0 * mm.KILLCAM_SPEED)
	ok(mm.shown("att")["pos"].distance_to(walked[mid]) < 0.2, "a second in, the killer is where they were at slowed speed")
	ok(mm.combatants["att"]["pos"].is_equal_approx(real_pos), "the match itself has not moved")
	for i in 500:
		if not mm.playback["active"]:
			break
		eq(mm.shown("d1")["alive"], mm.playback["t"] < mm.playback["hit_t"] - 1e-5, "the victim goes down at the moment of the hit (%.3f)" % mm.playback["t"])
		mm.advance_playback(1.0 / 60.0)
	mm.shot_fired.disconnect(on_shot)
	mm.playback_event.disconnect(on_event)
	mm.playback_ended.disconnect(on_end)
	eq(shots, [["att", true]], "the shot is heard and seen once more, marked as a replay")
	eq(events, [["player_hit", "d1", false]], "so is the hit, in the very frame that shows the victim dead")
	eq(ended, ["killcam"], "it ends by itself")
	ok(mm.shown("att")["pos"].is_equal_approx(real_pos), "then the screen is back in the present")
	between(mm.playback["hit_t"], 2.95, 3.05, "the kill comes 3 s in")
	mm.local_id = keep_id
	mm.dedicated = true

func test_a_killcam_can_be_cut_short_and_never_outlives_the_round() -> void:
	_setup("snd", {"buy_time": 0.1, "round_time": 0.5}, [["att", "attack"], ["d1", "defense"]])
	_arena()
	mm.dedicated = false
	for i in 20:
		_step_rec()
	var now: float = mm._rec_clock
	ok(mm.start_playback("killcam", "att", now - 15.0, now), "started")
	mm.stop_playback()
	eq(mm.playback["active"], false, "skipped")
	ok(mm.start_playback("killcam", "att", now - 15.0, now), "started again")
	eq(mm.start_playback("killcam", "nobody", now - 15.0, now), false, "nobody to look through, no killcam")
	_until("round_end")
	_run(1.9)
	eq(mm.playback["active"], true, "it may finish while the picture fades")
	_run(0.2)
	eq(mm.playback["active"], false, "the full grey ends it")
	mm.dedicated = true

func test_dead_in_search_and_destroy_you_look_through_a_living_team_mates_eyes() -> void:
	_setup("snd", {}, [["me", "attack"], ["m1", "attack"], ["m2", "attack"], ["d1", "defense"]])
	_arena()
	_to_live()
	_place("me", Vector3(0, 0, 0))
	_place("m1", Vector3(20, 0, 5))
	_place("m2", Vector3(-20, 0, 5))
	_place("d1", Vector3(0, 0, -40))
	var keep: String = mm.local_id
	mm.local_id = "me"
	mm.dedicated = false
	var pc: Node3D = load("res://scripts/player/PlayerController.gd").new()
	tree.root.add_child(pc)
	mm._apply_damage("d1", "me", 200, "peregrine", {}, Vector3(0, 0, -40), "body")
	_press("m1", {"yaw": 0.7, "pitch": -0.2})
	_run(0.2)
	pc.in_killcam = false
	for i in 30:
		pc._process(1.0 / 60.0)
	var id: String = pc.spectating_id
	ok(id == "m1" or id == "m2", "a living team-mate is picked, never the enemy (%s)" % id)
	pc._spectate_next()
	pc._spectate_next()
	eq(pc.spectating_id, id, "next goes round the living team-mates")
	pc._spectate_next(-1)
	ok(pc.spectating_id != id and pc.spectating_id != "d1", "and there is a way back")
	pc.spectating_id = "m1"
	for i in 30:
		pc._process(1.0 / 60.0)
	var cam: Camera3D = pc.camera
	ok(cam.global_position.distance_to(Vector3(20, MoveSim.EYE_HEIGHT, 5)) < 0.05, "the camera sits at their eye (%s)" % str(cam.global_position))
	between(angle_difference(cam.global_rotation.y, 0.7), -0.02, 0.02, "looking where they look")
	between(cam.global_rotation.x, -0.22, -0.18, "up and down too")
	eq(mm.watched_id, "m1", "and the match knows whose eyes these are")
	_press("m1", {"yaw": -1.1, "pitch": 0.1})
	_run(0.1)
	for i in 30:
		pc._process(1.0 / 60.0)
	between(angle_difference(cam.global_rotation.y, -1.1), -0.02, 0.02, "it follows when they turn")
	pc.queue_free()
	mm.watched_id = ""
	mm.dedicated = true
	mm.local_id = keep

func test_a_killcam_shows_the_bolt_in_the_air() -> void:
	_setup("snd", {}, [["att", "attack"], ["d1", "defense"], ["d2", "defense"]])
	_arena()
	_to_live()
	_place("att", Vector3(0, 0, 60))
	_place("d1", Vector3(0, 0, 0))
	_place("d2", Vector3(80, 0, 0))
	mm.give_weapon("att", "virote")
	var keep_id: String = mm.local_id
	mm.local_id = "d1"
	mm.dedicated = false
	mm._rec.clear()
	mm._rec_events.clear()
	var aim := {"yaw": 0.0, "pitch": atan2(1.2 + db.bullet_drop("virote", 60.0) - MoveSim.EYE_HEIGHT, 60.0), "ads": true}
	_press("att", aim)
	for i in 90:
		_step_rec()
	aim.merge({"fire": true, "fire_pressed": true})
	_press("att", aim)
	for i in 120:
		_step_rec()
	ok(not mm.combatants["d1"]["alive"], "the bolt kills")
	eq(mm.shown_bullets(), [], "nothing in the air any more")
	if ok(mm.start_killcam(), "the killcam starts"):
		var at: Array[float] = []
		while mm.playback["active"]:
			for bl: Dictionary in mm.shown_bullets():
				at.append(bl["pos"].z)
			mm.advance_playback(T)
		between(at.size(), 45, 75, "the bolt flies again in slow-mo (frames)")
		ok(not at.is_empty() and at[0] > 50.0 and at[-1] < 8.0, "from the shooter to the body")
	eq(mm.shown_bullets(), [], "and gone with the killcam")
	mm.stop_playback()
	mm.local_id = keep_id
	mm.dedicated = true

func test_killcam_slows_across_the_shot_and_records_exact_client_aim() -> void:
	# 1. Slow-mo curve: 0.80x approach, 0.40x across the killing shot, back to 0.80x after
	between(mm._killcam_speed(0.5, 3.0), 0.79, 0.81, "approach runs at 0.80x")
	between(mm._killcam_speed(3.0, 3.0), 0.39, 0.41, "impact runs at 0.40x slow-mo")
	between(mm._killcam_speed(4.4, 3.0), 0.79, 0.81, "tail returns to 0.80x")

	# 2. Client recording uses authoritative shooter pose, server-confirmed local pose, shot-tick aim, and rewind lag
	_setup("ffa", {"fill_bots": false}, [["att", ""], ["me", ""]])
	_arena()
	var keep_id: String = mm.local_id
	mm.local_id = "me"
	mm.dedicated = false
	mm.authority = false
	mm._rec.clear()
	mm._rec_events.clear()
	mm._rec_shot_pose.clear()
	# Record 10 frames (20 ticks) where victim moves from z=0 to z=2
	for i in 10:
		mm.combatants["att"]["pos"] = Vector3(1.0, 0.0, 10.0)
		mm.combatants["att"]["yaw"] = 0.25
		mm.combatants["att"]["pitch"] = 0.05
		mm.combatants["att"]["view_pos"] = Vector3(99.0, 0.0, 99.0) # stale interpolated view_pos must NOT be recorded
		mm.combatants["att"]["view_yaw"] = -1.5
		mm.combatants["me"]["pos"] = Vector3(50.0, 0.0, 50.0) # predicted pos must NOT override srv_pos
		mm.combatants["me"]["srv_pos"] = Vector3(0.0, 0.0, float(i) * 0.2)
		mm.combatants["me"]["srv_yaw"] = 0.1
		mm.combatants["me"]["srv_pitch"] = 0.0
		mm._record()
		mm._record()
	# On the shot tick, record exact 60 Hz trigger-pull aim overriding the 30 Hz pose
	mm._record_event("shot_fired", ["att", "peregrine", Vector3.ZERO, Vector3.FORWARD, {"pos": Vector3(2.0, 0.0, 10.0), "yaw": 0.42, "pitch": -0.03, "ads": 1.0, "replay": false}])
	mm._record()
	mm._record()
	var last_frame: Array = mm._rec[-1]
	ok(last_frame[1]["att"]["pos"].is_equal_approx(Vector3(2.0, 0.0, 10.0)), "shot-tick pos overrides 30 Hz frame")
	between(last_frame[1]["att"]["yaw"], 0.419, 0.421, "shot-tick yaw overrides stale view_yaw")
	between(last_frame[1]["att"]["ads_progress"], 0.99, 1.01, "shot-tick ads captured")
	ok(last_frame[1]["me"]["pos"].is_equal_approx(Vector3(0.0, 0.0, 1.8)), "local victim uses srv_pos instead of predicted pos")

	# Lag-compensated shown() rewinds victim by _pb_lag ticks while preserving current alive flag
	mm._rec[-1][1]["me"]["alive"] = false
	mm.combatants["me"]["alive"] = false
	mm.combatants["me"]["srv_pos"] = Vector3(0.0, 0.0, 2.0)
	mm._record()
	mm._record()
	ok(mm.start_playback("killcam", "att", mm._rec[0][0], mm._rec[-1][0], 0.8, {}, mm._rec[-2][0], true, 6.0), "starts playback with 6-tick rewind")
	mm._pb_stamp = mm._rec[-2][0]
	mm._pb_cache.clear()
	var rewound: Dictionary = mm.shown("me")
	eq(rewound["alive"], false, "alive flag still flips on the exact hit frame")
	between(rewound["pos"].z, 1.35, 1.45, "victim position rewound by 6 ticks (tick 22 -> tick 16 = 1.4 m)")
	mm.stop_playback()
	mm.authority = true
	mm.local_id = keep_id
	mm.dedicated = true
