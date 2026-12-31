extends "res://tests/match_kit.gd"
## The training course, played with held keys on the real Ribeira: every stage is finished by doing what it asks.

const PROFILE := "user://test_tutorial_profile.cfg"

var flow: TutorialFlow
var keys := {}      # what the local player holds
var heard: Array = [] # [signal, argument]

func _course() -> Dictionary:
	mm = tree.root.get_node("MatchManager")
	mm.stop_match()
	mm.authority = true
	mm.auto_tick = false
	mm.dedicated = false
	mm.local_input_provider = _input
	mm.profile = mm.new_profile()
	keys = {}
	heard = []
	flow = TutorialFlow.new()
	tree.root.add_child(flow)
	flow.stage_done.connect(func(i: int) -> void: heard.append(["stage_done", i]))
	flow.missed.connect(func() -> void: heard.append(["missed", 0]))
	flow.finished.connect(func(xp: int) -> void: heard.append(["finished", xp]))
	flow.restart()
	return mm.combatants[mm.local_id]

func _end() -> void:
	flow.free()
	mm.stop_match()
	mm.local_input_provider = Callable()
	mm.profile_path = ""
	mm.auto_tick = true

func _input() -> MoveInput:
	var inp := MoveInput.new()
	for k: String in keys:
		inp.set(k, keys[k])
	for once: String in ["jump_pressed", "crouch_pressed", "fire_pressed", "select_slot", "throw_grenade"]:
		keys.erase(once)
	return inp

func _hold(sec: float, k: Dictionary = {}, until: Callable = Callable()) -> void:
	keys = k.duplicate()
	for i in roundi(sec / T):
		mm.step(T)
		flow.tick(T)
		if until.is_valid() and until.call():
			return

func _look(from: Vector3, at: Vector3) -> Dictionary:
	var d := at - from - Vector3(0, MoveSim.EYE_HEIGHT, 0)
	return {"yaw": atan2(-d.x, -d.z), "pitch": atan2(d.y, Vector2(d.x, d.z).length())}

func _to_stage(i: int) -> void:
	while flow.stage < i:
		flow.skip()

## The stage is done, stays up for its moment, and the next one follows.
func _over(i: int) -> void:
	eq(flow.done.size(), 2, "stage %d: both tasks are done" % (i + 1))
	eq(flow.stage, i, "stage %d stays up for a moment" % (i + 1))
	_hold(TutorialFlow.HOLD_SEC + 0.1)
	eq(flow.stage, i + 1, "stage %d is followed by the next" % (i + 1))
	ok(heard.has(["stage_done", i]), "stage %d says that it is done" % (i + 1))

func test_the_tutorial_is_free_play_on_ribeira_and_leaves_the_other_modes_alone() -> void:
	_course()
	eq([mm.mode, mm.map_id, mm.tutorial, mm.phase], ["freeplay", "ribeira", true, "live"], "free play underneath")
	ok(not mm.MODES.has("tutorial"), "a lobby cannot be asked for it")
	eq(flow.stage, 0, "it starts with the first stage")
	eq(TutorialFlow.STAGES.size(), 8, "of eight")
	for m: String in ["snd", "ffa", "oitc", "freeplay"]:
		mm.start_match(m, "ribeira", {"ffa_prep_time": 0.0})
		eq([mm.mode, mm.tutorial, flow.stage], [m, false, -1], "%s has no course" % m)
	mm.start_match("tutorial", "aftermath")
	eq([mm.map_id, flow.stage], ["ribeira", 0], "always on Ribeira")
	mm.stop_match()
	flow.tick(T)
	eq([mm.tutorial, flow.running(), flow.stage], [false, false, -1], "and over with the match")
	_end()

func test_1_move_and_slide() -> void:
	_course()
	_hold(0.5)
	eq(flow.done, {}, "standing about does nothing")
	_hold(1.4, {"forward": 1.0, "sprint": true, "yaw": PI / 2}) # (along the quay)
	eq(flow.done.keys(), ["sprint"], "a second's sprint")
	_hold(0.2, {"forward": 1.0, "sprint": true, "yaw": PI / 2, "crouch": true, "crouch_pressed": true})
	_over(0)
	_end()

func test_2_exo_boost() -> void:
	_course()
	_to_stage(1)
	_hold(0.1, {"jump": true, "jump_pressed": true})
	_hold(1.2)
	eq(flow.done, {}, "a plain jump is not enough")
	_hold(0.15, {"jump": true, "jump_pressed": true})
	_hold(0.05)
	_hold(1.0, {"jump": true, "jump_pressed": true})
	ok(flow.best_height > 2.5, "a held boost climbs %.2f m" % flow.best_height)
	_over(1)
	_end()

func test_3_wall_run_and_wall_jump() -> void:
	_course()
	_to_stage(2)
	eq(flow.places().size(), 1, "the lane is marked")
	mm.place(mm.local_id, Vector3(-3.9, 0.0, 32.0))
	var on_wall := func() -> bool: return flow.done.has("wall_run")
	_hold(0.5, {"forward": 1.0, "sprint": true})
	_hold(0.9, {"forward": 1.0, "sprint": true, "yaw": 0.08, "jump": true, "jump_pressed": true}, on_wall)
	ok(flow.done.has("wall_run"), "up the Escadaria's tiled wall, at %s" % mm.combatants[mm.local_id]["pos"])
	_hold(0.15, {"forward": 1.0, "sprint": true})
	ok(not flow.done.has("wall_jump"), "running along it is no kick")
	_hold(0.1, {"forward": 1.0, "sprint": true, "jump": true, "jump_pressed": true})
	_over(2)
	_end()

func test_4_three_targets_that_stand_still_and_stay_down() -> void:
	var c := _course()
	_to_stage(3)
	var ids := flow._targets()
	eq(ids.size(), 3, "three targets")
	ok(c["primary_weapon"] != "", "and a rifle for them")
	note("targets at %s" % [ids.map(func(id: String) -> Vector3: return mm.combatants[id]["pos"])])
	for id in ids:
		var at: Vector3 = mm.combatants[id]["pos"]
		between(at.distance_to(c["pos"]), 12.0, 35.0, "within range")
		ok(mm.map.clear_line(c["pos"] + Vector3(0, 1.5, 0), at + Vector3(0, 1.5, 0), 0.1), "in sight")
	var before: Vector3 = mm.combatants[ids[0]]["pos"]
	for id in ids:
		var aim := _look(c["pos"], mm.combatants[id]["pos"] + Vector3(0, 1.2, 0))
		for shot in 3:
			if mm.combatants[id]["alive"]:
				_hold(1.2, aim.merged({"ads": true}))
				_hold(0.3, aim.merged({"ads": true, "fire": true, "fire_pressed": true}))
	eq(before, mm.combatants[ids[0]]["pos"], "a target does not move")
	eq([flow.kills, flow.value("targets"), c["hp"]], [3, "3 / 3", 100], "three down, and none of them shot back")
	_over(3)
	_hold(3.0)
	eq(flow._targets().size(), 0, "none gets up again")
	_end()

func test_5_a_miss_refills_and_a_throw_on_the_mark_counts() -> void:
	var c := _course()
	_to_stage(4)
	eq([c["smokes"] > 0, c["flashes"] > 0, c["mollies"] > 0], [true, true, true], "one of each to throw")
	between(flow.mark.distance_to(c["pos"]), 10.0, 18.0, "the mark is a throw away")
	var full := flow._count(c)
	var to := _look(c["pos"], flow.mark)
	_hold(0.1, {"yaw": to["yaw"] + PI, "throw_grenade": "smoke"})
	_hold(0.1, {"yaw": to["yaw"] + PI, "fire": true, "fire_pressed": true})
	_hold(2.5, {"yaw": to["yaw"] + PI})
	ok(heard.has(["missed", 0]) and not flow.done.has("land"), "thrown the wrong way it does not count")
	eq(flow._count(c), full, "and the hands are full again")
	# The angle whose preview ends nearest the mark: what the arc on the screen is for
	var best := INF
	var pitch := 0.0
	for i in 60:
		var p := -0.6 + i * 0.02
		var miss: float = mm.predict_throw(mm.local_id, "smoke", to["yaw"], p)["end_pos"].distance_to(flow.mark)
		if miss < best:
			best = miss
			pitch = p
	_hold(0.1, {"yaw": to["yaw"], "pitch": pitch, "throw_grenade": "smoke"})
	_hold(0.1, {"yaw": to["yaw"], "pitch": pitch, "fire": true, "fire_pressed": true})
	_hold(2.5, {"yaw": to["yaw"], "pitch": pitch}, func() -> bool: return flow.done.has("land"))
	_over(4)
	_end()

func test_6_the_buy_menu() -> void:
	_course()
	mm.try_buy(mm.local_id, "kestrel")
	eq(flow.done, {}, "what is bought before its stage does not count")
	_to_stage(5)
	flow.buy_open = true
	_hold(0.1)
	eq(flow.done.keys(), ["open"], "it is open")
	mm.try_buy(mm.local_id, "no_such_thing")
	eq(flow.done.keys(), ["open"], "a refusal is no purchase")
	mm.try_buy(mm.local_id, "smoke")
	_over(5)
	_end()

func test_7_squad_callouts_bots_obey() -> void:
	var c := _course()
	_to_stage(6)
	var allies := flow._allies()
	eq(allies.size(), 2, "two friendly squadmates spawned")
	eq(flow.places().size(), 2, "allies are marked")
	var start_pos: Dictionary = {}
	var site_a: Vector3 = mm.map.site("A")["center"]
	for aid: String in allies:
		start_pos[aid] = mm.combatants[aid]["pos"]
		between((mm.combatants[aid]["pos"] as Vector3).distance_to(c["pos"]), 5.0, 14.0, "ally near player")
		var br: BotBrain = mm._priv[aid]["brain"]
		eq(br.team_order, "hold", "ally starts holding")
	_hold(0.5)
	for aid: String in allies:
		ok((mm.combatants[aid]["pos"] as Vector3).distance_to(start_pos[aid]) < 0.5, "holding ally stays put")
	ok(mm.issue_team_order(mm.local_id, "go_a"), "go_a accepted in tutorial")
	for aid: String in allies:
		eq((mm._priv[aid]["brain"] as BotBrain).team_order, "go_a", "ally received go_a")
	_hold(3.0, {}, func() -> bool: return flow.done.has("move_order"))
	ok(flow.done.has("move_order"), "allies physically obeyed go_a")
	var moved_toward_a := false
	for aid: String in allies:
		var moved: float = (mm.combatants[aid]["pos"] as Vector3).distance_to(start_pos[aid])
		var d_before: float = (start_pos[aid] as Vector3).distance_to(site_a)
		var d_after: float = (mm.combatants[aid]["pos"] as Vector3).distance_to(site_a)
		if moved > 1.5 and d_after < d_before:
			moved_toward_a = true
	ok(moved_toward_a, "at least one ally closed distance to Site A")
	ok(mm.issue_team_order(mm.local_id, "hold"), "hold accepted in tutorial")
	for aid: String in allies:
		eq((mm._priv[aid]["brain"] as BotBrain).team_order, "hold", "ally received hold")
	_over(6)
	eq(flow._allies().size(), 0, "allies removed after stage ends")
	# Verify follow brings an ally toward a repositioned player
	flow.restart()
	_to_stage(6)
	allies = flow._allies()
	var far_spot := Vector3(-18.0, 0.0, 50.0)
	mm.place(mm.local_id, far_spot)
	var before_d: float = (mm.combatants[allies[0]]["pos"] as Vector3).distance_to(far_spot)
	ok(mm.issue_team_order(mm.local_id, "follow"), "follow accepted in tutorial")
	eq((mm._priv[allies[0]]["brain"] as BotBrain).team_order, "follow", "ally received follow")
	_hold(2.0)
	var after_d: float = (mm.combatants[allies[0]]["pos"] as Vector3).distance_to(far_spot)
	ok(after_d < before_d - 2.0, "following ally moved closer to player (%.2f -> %.2f)" % [before_d, after_d])
	_end()

func test_8_plant_defuse_and_the_one_time_reward() -> void:
	var c := _course()
	DirAccess.remove_absolute(PROFILE)
	mm.load_profile(PROFILE)
	eq(mm.profile["tutorial_done"], false, "a new career has not had it")
	_to_stage(7)
	eq(flow.places()[0][1], "A", "Site A is marked")
	mm.place(mm.local_id, mm.map.site("A")["center"])
	_hold(4.0, {"interact": true}, func() -> bool: return flow.done.has("plant"))
	eq(mm.bomb["status"], "planted", "planted")
	_hold(41.0)
	eq([flow.done.has("plant"), flow.stage], [false, 7], "left to go off it has to be planted again")
	mm.place(mm.local_id, mm.map.site("A")["center"])
	_hold(4.0, {"interact": true}, func() -> bool: return flow.done.has("plant"))
	_hold(0.2)
	_hold(7.0, {"interact": true}, func() -> bool: return flow.done.has("defuse"))
	eq(flow.done.size(), 2, "stage 8: both tasks are done")
	# Skipped run pays nothing and leaves tutorial_done false
	flow._skipped = true
	_hold(TutorialFlow.HOLD_SEC + 0.1)
	ok(flow.complete() and not flow.running(), "a skipped course still completes")
	eq([heard.back(), mm.profile["tutorial_done"], mm.profile["xp"]], [["finished", 0], false, 0], "skipping pays nothing")
	# Clean run without skipping pays once
	flow.restart()
	flow._enter(7)
	mm.place(mm.local_id, mm.map.site("A")["center"])
	_hold(4.0, {"interact": true}, func() -> bool: return flow.done.has("plant"))
	_hold(0.2)
	_hold(7.0, {"interact": true}, func() -> bool: return flow.done.has("defuse"))
	_over(7)
	ok(flow.complete() and not flow.running(), "the course is complete")
	eq(heard.back(), ["finished", mm.TUTORIAL_XP], "and pays")
	eq([mm.profile["tutorial_done"], mm.profile["xp"]], [true, mm.TUTORIAL_XP], "into the career")
	# Once more from the end: no second reward, on this run or after the game has been started again
	flow.restart()
	eq([flow.stage, c["id"] in mm.combatants], [0, true], "replay starts over")
	_to_stage(8)
	eq([heard.back(), mm.profile["xp"]], [["finished", 0], mm.TUTORIAL_XP], "a replay pays nothing")
	mm.load_profile(PROFILE)
	eq([mm.profile["tutorial_done"], mm.profile["xp"], mm.profile["matches"]], [true, mm.TUTORIAL_XP, {}], "both are in the file, and no match was counted")
	flow.restart()
	_to_stage(8)
	eq([heard.back(), mm.profile["xp"]], [["finished", 0], mm.TUTORIAL_XP], "nor after a new start")
	_end()
	DirAccess.remove_absolute(PROFILE)

func test_skip_and_restart() -> void:
	_course()
	for i in 8:
		eq(flow.stage, i, "skipping goes one stage at a time")
		flow.skip()
		if i == 2:
			eq(flow._targets().size(), 3, "the targets are up")
		elif i == 3:
			eq(mm.team_ids("defense").size(), 0, "and gone with their stage")
		elif i == 5:
			eq(flow._allies().size(), 2, "the allies are up")
		elif i == 6:
			eq(flow._allies().size(), 0, "and gone with their stage")
	ok(flow.complete(), "eight skips are the end of it")
	flow.skip()
	eq([flow.stage, heard.filter(func(h: Array) -> bool: return h[0] == "finished").size()], [8, 1], "and one more does nothing")
	eq(mm.profile.get("xp", 0), 0, "a career that is not counted gets nothing")
	flow.restart()
	_to_stage(3)
	_hold(0.5)
	flow.restart()
	eq([flow.stage, flow.done, flow.kills, flow.best_height, mm.combatants.size()], [0, {}, 0, 0.0, 1], "restart clears everything")
	ok(mm.combatants[mm.local_id]["pos"].distance_to(mm.map.attack_spawns[0]) < 0.1, "and puts you back at the spawn")
	_end()

# ---------- the game itself

func _wait(sec: float) -> void:
	await tree.create_timer(sec).timeout

func test_in_the_game_from_the_menu_through_the_course_and_back() -> void:
	mm = tree.root.get_node("MatchManager")
	mm.stop_match()
	mm.dedicated = false
	mm.auto_tick = true
	var main: Node = load("res://scenes/Main.tscn").instantiate()
	tree.root.add_child(main)
	await _wait(0.5)
	var ui: GameUI = main.ui
	var course: TutorialFlow = main.course
	var shown: TutorialOverlay = main.get_node("TutorialOverlay")
	ok(not shown.visible, "nothing of it in the menu")
	mm.profile = mm.new_profile()
	var menu := ui.menu
	menu.account.required = false
	menu.open_home()
	ok(menu._first.is_visible_in_tree(), "a new career is told about it")
	menu.play.toggle_intel()
	ok(not menu._first.visible, "but not over the tactical map")
	menu.play.toggle_intel()
	mm.profile["matches"] = {"snd": 1}
	menu.play.refresh()
	ok(not menu._first.visible, "nor after a match")
	mm.profile["matches"] = {}
	mm.profile["tutorial_done"] = true
	menu.play.refresh()
	ok(not menu._first.visible, "nor after the course")
	mm.profile["tutorial_done"] = false
	ok(not menu.play._tutorial.visible, "online has no tutorial button")
	menu.play._solo_btn.pressed.emit()
	ok(menu.play._tutorial.is_visible_in_tree(), "solo has one")
	menu.play._tutorial.pressed.emit()
	for i in 600:
		if mm.active and not ui.loading.visible:
			break
		await tree.process_frame
	ok(mm.active and mm.tutorial and course.running(), "it brings the course up")
	await tree.process_frame
	ok(shown.visible and ui.hud.visible and not ui.menu.visible, "its panel is on with the display")
	ok(ui.hud.orders.visible, "team orders hint is shown during tutorial")
	eq([shown._count.text, shown._rows.keys()], ["1 / 8", ["sprint", "slide"]], "the first stage")
	var press := func(code: Key) -> void:
		var e := InputEventKey.new()
		e.keycode = code
		e.physical_keycode = code
		e.pressed = true
		main._unhandled_input(e)
	for i in 5:
		press.call(KEY_F8)
	eq([course.stage, shown._title.text], [5, "Arsenal"], "F8 skips")
	press.call(KEY_B)
	await _wait(0.1)
	ok(ui.buy.is_open and course.done.has("open"), "the shop is open and counts")
	ui.buy_item_requested.emit("smoke")
	await _wait(TutorialFlow.HOLD_SEC + 0.3)
	eq([course.stage, ui.buy.is_open, shown._title.text], [6, false, "Squad Callouts"], "a purchase advances to Squad Callouts")
	await _wait(0.1)
	ok(ui.hud.orders.top_y >= shown._panel.position.y + shown._panel.size.y, "orders hint sits below tutorial card")
	press.call(KEY_F8)
	eq([course.stage, shown._title.text], [7, "Plant & Defuse"], "F8 skips to Plant & Defuse")
	course._do("plant")
	course._do("defuse")
	press.call(KEY_ESCAPE)
	ok(ui.pause.visible, "the pause menu opens in the moment before the end")
	await _wait(TutorialFlow.HOLD_SEC + 0.3)
	eq(ui.pause.visible, false, "and makes way for it")
	ok(shown._end.visible and not shown._panel.visible and not ui.hud.visible, "the last word has the screen")
	ok(main.player.input_locked, "and the player stands")
	shown._replay.pressed.emit()
	await tree.process_frame
	ok(course.stage == 0 and not shown._end.visible and shown._panel.visible and ui.hud.visible and not main.player.input_locked, "replay")
	press.call(KEY_F8)
	press.call(KEY_F9)
	eq(course.stage, 0, "F9 starts over")
	for i in 8:
		press.call(KEY_F8)
	shown._menu.pressed.emit()
	await tree.process_frame
	ok(ui.menu.visible and not shown.visible and not mm.active and not mm.tutorial, "back in the menu")
	main._on_deploy("freeplay", "ribeira")
	await _wait(0.1)
	ok(not shown.visible and not main.player.input_locked and course.stage == -1, "free play afterwards is free play")
	main._return_to_lobby()
	mm.profile = {}
	main.queue_free()
	await tree.process_frame
	mm.local_input_provider = Callable()
