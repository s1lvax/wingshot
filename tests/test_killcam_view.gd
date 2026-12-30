extends "res://tests/match_kit.gd"
## What the screen shows in a killcam or a final-kill replay: the killer's own view, moving as a head does, their own
## weapon already in the hands, the past's clouds and fires and none of the present's.

var pc: Node3D
var fx: FXManager
var keep: String

func _stage() -> void:
	_setup("snd", {}, [["att", "attack"], ["a2", "attack"], ["d1", "defense"], ["d2", "defense"]])
	_arena()
	_to_live()
	_place("att", Vector3(0, 0, 30))
	_place("d1", Vector3(0, 0, -10))
	_place("d2", Vector3(30, 0, -30))
	_place("a2", Vector3(-30, 0, 30))
	keep = mm.local_id
	mm.local_id = "d1"
	mm.dedicated = false
	mm._rec.clear()
	mm._rec_events.clear()
	mm.give_weapon("att", "peregrine")
	mm.combatants["att"]["finishes"] = {"peregrine": "ember"}
	pc = load("res://scripts/player/PlayerController.gd").new()
	tree.root.add_child(pc)
	fx = FXManager.new()
	tree.root.add_child(fx)

func _clear() -> void:
	mm.stop_playback()
	pc.free()
	fx.free()
	mm.watched_id = ""
	mm.local_id = keep
	mm.dedicated = true
	mm.stop_match()

func _both() -> void:
	_step()
	mm._record()

func _aimed_shot(at: String) -> void:
	var c: Dictionary = mm.combatants["att"]
	var d: Vector3 = mm.combatants[at]["pos"] + Vector3(0, 1.3, 0) - (c["pos"] + Vector3(0, MoveSim.EYE_HEIGHT, 0))
	var aim := {"yaw": atan2(-d.x, -d.z), "pitch": atan2(d.y, Vector2(d.x, d.z).length()), "ads": true}
	_press("att", aim)
	for i in 60:
		_both()
	aim["fire"] = true
	aim["fire_pressed"] = true
	_press("att", aim)
	for i in 50:
		_both()

func test_the_killers_view_is_smooth_and_holds_the_killers_own_weapon() -> void:
	_stage()
	# crouched first, then up and running, then the shot: the eye must glide through all of it
	_press("att", {"crouch": true})
	for i in 90:
		_both()
	_press("att", {"forward": 1.0, "yaw": 0.0})
	for i in 90:
		_both()
	_aimed_shot("d1")
	ok(not mm.combatants["d1"]["alive"], "the round killed")
	var drawn := []
	var seen_by: Callable = func(kind: String) -> void: drawn.append(kind)
	mm.playback_ended.connect(seen_by)
	ok(mm.start_playback("killcam", "att", mm._died_at["d1"][0] - 200, mm._died_at["d1"][0] + 40), "it plays")
	ok(pc._draw_watch("att", 0.0), "someone to look through")
	var rig: ViewmodelRig = pc.viewmodel
	eq(rig.finish, "ember", "the killer's finish")
	eq(rig.current_weapon_id, "peregrine", "the killer's weapon")
	ok(rig._act == "" or rig._act.begins_with("idle"), "already in the hands: nothing is drawn or put away, not " + rig._act)
	var eye: float = pc.head.global_position.y
	between(eye, MoveSim.eye_for(true, false) - 0.05, MoveSim.eye_for(true, false) + 0.05, "it opens at the height the killer was at")
	var last: Vector3 = pc.head.global_position
	var last_q: Quaternion = pc.head.global_basis.get_rotation_quaternion()
	var jump := 0.0
	var turn := 0.0
	var top := eye
	while mm.playback["active"]:
		mm.advance_playback(1.0 / 120.0)
		if not mm.playback["active"]:
			break
		pc._draw_watch("att", 1.0 / 120.0)
		var at: Vector3 = pc.head.global_position
		var q: Quaternion = pc.head.global_basis.get_rotation_quaternion()
		jump = maxf(jump, at.distance_to(last))
		if mm.playback["t"] < 2.6:      # the kick of the shot is meant to be sudden
			turn = maxf(turn, rad_to_deg(q.angle_to(last_q)))
		top = maxf(top, at.y)
		last = at
		last_q = q
	mm.playback_ended.disconnect(seen_by)
	between(top, MoveSim.EYE_HEIGHT - 0.06, MoveSim.EYE_HEIGHT + 0.08, "and stands up with them")
	ok(jump < 0.09, "no jump of the eye from picture to picture (worst %.0f mm)" % (jump * 1000.0))
	note("worst step of the eye %.0f mm, of the look %.1f degrees, at 120 pictures a second" % [jump * 1000.0, turn])
	_clear()

func test_the_replay_stays_on_the_sight_until_the_body_is_down() -> void:
	_stage()
	_aimed_shot("d1")
	ok(not mm.combatants["d1"]["alive"], "the round killed")
	var hit: float = mm._died_at["d1"][0]
	ok(mm.start_playback("final", "att", hit - 60.0, hit + 48.0, 1.0, {}, hit), "it plays")
	var least := 1.0
	var recorded := 1.0
	while float(mm.playback["t"]) < float(mm.playback["hit_t"]) + 0.65:
		mm.advance_playback(1.0 / 60.0)
		pc._draw_watch("att", 1.0 / 60.0)
		if float(mm.playback["t"]) > float(mm.playback["hit_t"]) - 0.2:
			least = minf(least, pc.ads_progress)
			recorded = minf(recorded, mm.shown("att")["ads_progress"])
	ok(recorded < 0.1, "the bolt took the scope off the eye in the match (%.2f)" % recorded)
	ok(least > 0.95, "the replay shows the fall through it (%.2f)" % least)
	_clear()

func test_the_killers_hands_do_what_was_recorded_and_nothing_else() -> void:
	_stage()
	_place("att", Vector3(0, 0, -8.2))
	mm.combatants["att"]["smokes"] = 1
	_press("att", {"yaw": 0.0, "pitch": 1.2, "select_slot": "melee"})
	for i in 60:
		_both()
	_press("att", {"yaw": 0.0, "pitch": 1.2, "throw_grenade": "smoke"})
	for i in 30:
		_both()
	_press("att", {"yaw": 0.0, "pitch": 1.2, "fire": true, "fire_pressed": true})
	for i in 60:
		_both()
	_press("att", {"yaw": 0.0, "pitch": -0.2})
	for i in 10:
		_both()
	_press("att", {"yaw": 0.0, "pitch": -0.2, "ads": true})
	for i in 80:
		_both()
	ok(not mm.combatants["d1"]["alive"], "a heavy cut from behind killed")
	var hit: float = mm._died_at["d1"][0]
	ok(mm.start_playback("killcam", "att", hit - 150.0, hit + 40.0, 1.0, {}, hit), "it plays")
	var knife: KnifeMoves = pc.viewmodel._knife
	var threw := false
	var told := false
	var cuts: Array = [] # [which, when from the kill]
	var last := ["", 0.0]
	while mm.playback["active"]:
		mm.advance_playback(1.0 / 60.0)
		if not mm.playback["active"]:
			break
		if not told and float(mm.playback["t"]) > 0.2:
			told = true # the killer lives on in the match underneath
			mm.heavy_started.emit("att")
			mm.shot_fired.emit("att", "knife", Vector3.ZERO, Vector3.ZERO, {"hit_id": ""})
			mm.throw_started.emit("att", "smoke")
			eq([knife.move, pc.viewmodel._act], ["", ""], "what the killer does in the match meanwhile is not in the picture")
		pc._draw_watch("att", 1.0 / 60.0)
		threw = threw or pc.viewmodel._act == "throw" and not pc.viewmodel.throw_hold
		if (knife.move == "heavy" or knife.move.begins_with("light")) and (knife.move != last[0] or knife._t < last[1]):
			cuts.append([knife.move, float(mm.playback["t"]) - float(mm.playback["hit_t"])])
		last = [knife.move, knife._t]
	ok(threw, "the hands throw what was thrown")
	if eq(cuts.map(func(m: Array) -> String: return m[0]), ["heavy"], "and make the one cut that was recorded"):
		between(cuts[0][1], -0.39, -0.31, "so that the blade is there when the victim falls (s)")
	_clear()

func test_a_killer_who_fell_leaves_an_empty_view_and_nobody_moves_it() -> void:
	_stage()
	for i in 60:
		_both()
	mm._apply_damage("d2", "att", 500, "peregrine", {}, Vector3(30, 1.5, -30), "chest")
	for i in 60:
		_both()
	ok(mm.start_playback("killcam", "att", float(mm._rec_clock) - 110.0, float(mm._rec_clock) - 2.0), "it plays")
	pc._draw_watch("att", 0.0)
	ok(pc.viewmodel.visible, "alive: the weapon is in view")
	var held_at := Vector3.ZERO
	while mm.playback["active"]:
		mm.advance_playback(1.0 / 60.0)
		if not mm.playback["active"]:
			break
		pc._draw_watch("att", 1.0 / 60.0)
		if not mm.shown("att")["alive"]:
			ok(not pc.viewmodel.visible, "dead: the hands are gone")
			if held_at != Vector3.ZERO:
				ok(pc.head.global_position.is_equal_approx(held_at), "and the view stays where the eyes were")
			held_at = pc.head.global_position
	ok(held_at != Vector3.ZERO, "the fall was in the recording")
	_clear()

func test_the_past_has_its_own_clouds_and_fires_and_the_present_comes_back() -> void:
	_stage()
	for i in 90:
		_both()
	fx.smoke_explode(Vector3(5, 0, 5), 3.0)
	fx.fire(7, PackedVector3Array([Vector3(-5, 0, 5), Vector3(-4, 0, 5)]), 6.0)
	fx.stick_bolt(Vector3(6, 1, 0), Vector3.FORWARD, Vector3.BACK, "wood")
	eq([fx._smokes.size(), fx._fires.size(), fx._bolt.size()], [1, 1, 1], "a cloud, a fire and a crossbow's bolt in the present")
	ok(mm.start_playback("final", "att", float(mm._rec_clock) - 80.0, float(mm._rec_clock) - 2.0), "it plays")
	fx._follow_playback()
	eq([fx._smokes.size(), fx._fires.size(), fx._bolt.size()], [0, 0, 0], "none of them belongs in the picture")
	fx._on_playback_event("bullet_landed", ["att", "virote", Vector3(1, 1, 1), {"hit_id": "", "zone": "", "dir": Vector3.FORWARD, "stop_look": "metal", "stop_normal": Vector3.BACK}])
	eq(fx._bolt.size(), 1, "a bolt that struck then does")
	fx.fire(7, PackedVector3Array([Vector3(-5, 0, 5)]), 5.0)          # the match goes on underneath
	fx.fire(8, PackedVector3Array([Vector3(-9, 0, 5)]), 5.0)
	fx.grenade_explode("smoke", Vector3(9, 0, 9), 2.0)
	fx.stick_bolt(Vector3(7, 1, 0), Vector3.FORWARD, Vector3.BACK, "wood")
	eq([fx._smokes.size(), fx._fires.size(), fx._bolt.size()], [0, 0, 1], "nor what happens meanwhile")
	var trails: int = fx._beams.visible_instance_count
	mm.stop_playback()
	fx._follow_playback()
	eq([fx._smokes.size(), fx._fires.size(), fx._bolt.size()], [2, 2, 2], "both clouds, both fires and both bolts are there again")
	eq(fx._fires[7]["cells"].size(), 1, "the fire that shrank meanwhile is as small as the match has it")
	ok(trails >= 0, "")
	_clear()
