extends "res://tests/match_kit.gd"
## How a round and a match go out, in every mode: your own view fading to grey, the result, the whole kill through the
## killer's eyes, the scoreboard. Order and seconds as the host runs them (tests/test_net.gd has the players' side).

const KILL := [["fade", 0.0], ["result", 2.0], ["replay", 3.5], ["board", 10.6], ["", 14.6]]
const NO_KILL := [["fade", 0.0], ["result", 2.0], ["board", 3.5], ["", 7.5]]
const BLAST := [["blast", 0.0], ["fade", 2.5], ["result", 4.5], ["board", 6.0], ["", 10.0]]

var steps: Array = []     # [step, tick, info] of everything outro_step said
var shows: Array = []     # [kind, watched, hit_t, seconds, started, ended] of every playback, in ticks
var ends: Array = []      # [winner, tick] of match_ended
var keep := ""

## A match this machine watches as `who`: the recording runs, and playbacks move on with every step.
func _watch(mode: String, opts: Dictionary, humans: Array, who: String) -> void:
	_setup(mode, opts, humans)
	_arena()
	keep = mm.local_id
	mm.local_id = who
	mm.dedicated = false
	mm.local_input_provider = func() -> MoveInput: return sent.get(who, MoveInput.new())
	steps = []
	shows = []
	ends = []
	mm.outro_step.connect(_on_step)
	mm.playback_started.connect(_on_show)
	mm.playback_ended.connect(_on_shown)
	mm.match_ended.connect(_on_end)
	if mode == "snd":
		_play(float(mm.config["buy_time"]) + 0.05)

func _done() -> void:
	mm.outro_step.disconnect(_on_step)
	mm.playback_started.disconnect(_on_show)
	mm.playback_ended.disconnect(_on_shown)
	mm.match_ended.disconnect(_on_end)
	mm.local_id = keep
	mm.dedicated = true
	mm.local_input_provider = Callable()

func _on_step(step: String, seconds: float, info: Dictionary) -> void:
	steps.append([step, mm.tick, info])
	eq([mm.outro["step"], mm.outro["seconds"], seconds], [step, float(mm.OUTRO_SEC.get(step, 0.0)), float(mm.OUTRO_SEC.get(step, 0.0))], "state and signal agree")

func _on_show(kind: String, id: String) -> void:
	shows.append([kind, id, mm.playback["hit_t"], mm.playback["duration"], mm.tick, -1])

func _on_shown(_kind: String) -> void:
	shows[-1][5] = mm.tick

func _on_end(winner: String, _board: Array) -> void:
	ends.append([winner, mm.tick])

func _play(seconds: float) -> void:
	for i in roundi(seconds / T):
		_step()
		mm._record()
		if mm.playback["active"]:
			mm.advance_playback(T)

func _hurt(by: String, who: String, weapon: String = "peregrine") -> bool:
	return mm._apply_damage(by, who, 200, weapon, {}, mm.combatants[by]["pos"] if by != "" else Vector3.ZERO, "body")

## The steps since the end, each at its second.
func _in_order(want: Array, what: String) -> void:
	var got: Array = steps.map(func(s: Array) -> String: return s[0])
	if not eq(got, want.map(func(w: Array) -> String: return w[0]), "%s: the order" % what):
		return
	for i in want.size():
		between((int(steps[i][1]) - int(steps[0][1])) * T, float(want[i][1]) - 0.03, float(want[i][1]) + 0.03, "%s: %s at its second" % [what, want[i][0] if want[i][0] != "" else "the way out"])

const DUEL := [["att", "attack"], ["a2", "attack"], ["d1", "defense"]]

func test_a_kill_ends_a_round_in_five_steps() -> void:
	_watch("snd", {}, DUEL, "a2")
	_place("att", Vector3(0, 0, 0))
	_place("d1", Vector3(0, 0, -40))
	mm.give_weapon("att", "peregrine")
	_press("att", {"yaw": 0.0, "ads": true})
	_play(8.0) # a long wait in the scope before the shot
	_hurt("att", "d1")
	_play(0.02)
	eq(mm.phase, "round_end", "over at once")
	var info: Dictionary = mm.outro["info"]
	eq([info["winner"], info["reason"], info["score_attack"], info["score_defense"], info["match_over"]], ["attack", "elimination", 1, 0, false], "who, why, the score with this round in it")
	eq([info["killer_id"], info["victim_id"], info["weapon_id"], info["killer_team"]], ["att", "d1", "peregrine", "attack"], "and the kill")
	ok(info["medals"].has("one_shot") and info["medals"].has("first_blood"), "with its medals (%s)" % [info["medals"]])
	# The fade: hands on, nothing counts
	_press("a2", {"yaw": 1.0, "forward": 1.0})
	var at: Vector3 = mm.combatants["att"]["pos"]
	_press("att", {"yaw": 2.0, "forward": 1.0})
	_play(1.0)
	between(float(mm.outro["t"]), 0.98, 1.05, "a second in, `t` says so")
	ok(mm.combatants["att"]["pos"].distance_to(at) > 1.0, "everybody can still walk")
	eq(mm.combatants["att"]["yaw"], 2.0, "and look round")
	eq([_hurt("att", "a2"), _hurt("", "att", "bomb"), mm.combatants["a2"]["hp"]], [false, false, 100], "and no damage counts, whatever it comes from")
	eq(mm._can_damage("att", mm.combatants["d1"]), false, "shots included")
	_play(1.1)
	at = mm.combatants["att"]["pos"]
	_play(1.0)
	ok(mm.combatants["att"]["pos"].distance_to(at) < 0.1, "under the full grey nobody moves")
	_play(3.0)
	eq([mm.playback["active"], mm.playback["kind"]], [true, "final"], "the final killcam runs")
	between(float(mm.playback["speed"]), 0.39, 0.81, "the final killcam is slowed")
	eq(mm.shown("d1")["alive"], true, "the victim stands again")
	between(float(mm.shown("att")["ads_progress"]), 0.99, 1.0, "the killer is in the scope")
	_play(4.2)
	eq(mm.shown("d1")["alive"], false, "and falls")
	_play(6.6)
	_in_order(KILL, "a kill")
	eq(mm.phase, "buy", "then the next round")
	eq(shows.size(), 1, "one killcam")
	eq([shows[0][0], shows[0][1]], ["final", "att"], "the final one, through the killer's eyes")
	between(shows[0][2], 2.97, 3.03, "the hit comes 3 s in")
	between(shows[0][3], 4.47, 4.53, "of 4.5 s")
	between((shows[0][5] - shows[0][4]) * T, 7.05, 7.15, "and it has the screen for all of them")
	_done()

func test_a_round_that_ends_without_a_kill_has_no_killcam() -> void:
	# On the clock, half a second after somebody fell
	_watch("snd", {"round_time": 3.0}, [["att", "attack"], ["a2", "attack"], ["d1", "defense"]], "att")
	_play(2.5)
	_hurt("d1", "a2")
	_play(9.0)
	_in_order(NO_KILL, "time")
	eq([steps[0][2]["reason"], steps[0][2]["killer_id"], shows.size()], ["time", "", 0], "the kill before it did not end it")
	_done()
	# Defused
	_watch("snd", {}, [["att", "attack"], ["d1", "defense"]], "att")
	_place("att", Vector3(0, 0, 1))
	_place("d1", Vector3(1.5, 0, 1))
	_press("att", {"interact": true})
	_play(3.4)
	_press("att", {})
	_press("d1", {"interact": true})
	_play(5.7)
	_press("d1", {})
	_play(8.0)
	_in_order(NO_KILL, "defuse")
	eq(steps[0][2]["reason"], "defuse", "and why")
	_done()
	# The bomb: its victims are not a kill, and the blast is seen before the grey comes
	_watch("snd", {"bomb_fuse": 2.0}, [["att", "attack"], ["d1", "defense"]], "att")
	_place("att", Vector3(0, 0, 1))
	_place("d1", Vector3(4, 0, 1))
	_press("att", {"interact": true})
	_play(3.4)
	_press("att", {})
	_play(13.0)
	_in_order(BLAST, "explosion")
	eq([steps[0][2]["reason"], steps[0][2]["killer_id"], shows.size()], ["explosion", "", 0], "nobody's kill")
	_done()
	# The last one falls to their own fire
	_watch("snd", {}, [["att", "attack"], ["d1", "defense"]], "att")
	_hurt("d1", "d1", "molly")
	_play(8.0)
	_in_order(NO_KILL, "own fire")
	_done()

func test_the_last_round_goes_out_the_same_way_and_then_the_match_ends() -> void:
	_watch("snd", {"rounds_to_win": 1}, DUEL, "att")
	_hurt("att", "d1")
	_play(14.5)
	eq([steps[0][2]["match_over"], ends.size(), mm.phase], [true, 0, "round_end"], "the match is decided, and not over yet")
	_play(0.3)
	_in_order(KILL, "the last round")
	eq([ends.size(), ends[0][0], mm.phase], [1, "attack", "match_end"], "after the scoreboard the match-end screen")
	eq(ends[0][1], steps[-1][1], "in the same moment")
	_done()

func test_the_solo_modes_go_out_the_same_way() -> void:
	const THREE_MEN := [["a", ""], ["b", ""], ["c", ""]]
	_watch("ffa", {"ffa_kills": 3}, THREE_MEN, "c")
	_play(5.0)
	mm.combatants["a"]["kills"] = 2
	_hurt("a", "b")
	_play(14.5)
	eq([mm.phase, ends.size()], ["round_end", 0], "free for all: decided, the match-end screen waits")
	eq([steps[0][2]["winner"], steps[0][2]["winner_name"], steps[0][2]["reason"], steps[0][2]["match_over"]], ["a", "a", "kills", true], "who and why")
	eq(mm.combatants["b"]["alive"], false, "nobody comes back meanwhile")
	_play(0.3)
	_in_order(KILL, "free for all")
	eq([shows.size(), shows[0][0], shows[0][1], ends[0][0]], [1, "final", "a", "a"], "the deciding kill, then the winner")
	_done()
	_watch("oitc", {"oitc_lives": 1}, THREE_MEN, "c")
	_play(5.0)
	_hurt("b", "c", "shrike")
	_play(3.0)
	eq(steps.size(), 0, "one in the chamber: two still in")
	_hurt("a", "b", "shrike")
	_play(14.8)
	_in_order(KILL, "one in the chamber")
	eq([shows[-1][0], shows[-1][1], ends], ["final", "a", [["a", steps[-1][1]]]], "the last kill, the last one alive")
	_done()
	_watch("oitc", {"oitc_time": 6.0}, THREE_MEN, "c")
	_play(5.0)
	_hurt("a", "b", "shrike")
	_play(8.8)
	_in_order(NO_KILL, "one in the chamber, on the clock")
	eq([steps[0][2]["reason"], steps[0][2]["winner"], ends[0][0]], ["time", "a", "a"], "most kills")
	_done()

func test_the_kill_that_counts_and_the_killers_who_are_gone() -> void:
	const FIVE := [["att", "attack"], ["a2", "attack"], ["d1", "defense"], ["d2", "defense"]]
	# Two in one tick by two shooters: the later one. A trade in the same tick does not take its place
	_watch("snd", {}, FIVE, "att")
	_play(5.0)
	_hurt("att", "d1")
	_hurt("a2", "d2")
	_hurt("d2", "a2", "merlin")
	_play(3.6)
	eq([mm.outro["info"]["killer_id"], mm.outro["info"]["victim_id"], shows[0][1]], ["a2", "d2", "a2"], "the last of the side that lost, not the last shot")
	eq(mm.shown("a2")["alive"], true, "the killer, dead by now, is alive in it")
	eq(mm.combatants["a2"]["alive"], false, "and dead in the match")
	_play(6.0)
	eq(mm.shown("a2")["alive"], false, "and falls in it where it happened")
	between((shows[0][4] - steps[0][1]) * T, 3.45, 3.55, "on time")
	_done()
	# A killer who joined two seconds before: from their first frame on, and the last picture holds
	_watch("snd", {}, [["att", "attack"], ["d1", "defense"]], "att")
	_play(5.0)
	mm.add_human("late", "late", 0, "attack")
	mm._prepare_for_round(mm.combatants["late"], 0)
	_play(2.0)
	_hurt("late", "d1")
	_play(3.6)
	eq([mm.playback["active"], mm.playback["watch_id"]], [true, "late"], "a killer who joined late has a killcam")
	between(shows[0][2], 1.95, 2.05, "as long as they were there")
	_play(6.0)
	eq([mm.outro["step"], mm.playback["active"]], ["replay", true], "its last picture stays until the step is over")
	_play(5.3)
	_in_order(KILL, "a late killer")
	_done()
	# A killer who leaves during the fade
	_watch("snd", {}, DUEL, "a2")
	_play(5.0)
	_hurt("att", "d1")
	_play(1.0)
	mm.remove_player("att")
	_play(3.0)
	eq([mm.playback["active"], mm.shown("att").get("alive", false)], [true, true], "a killer who has left is still in it")
	_play(10.8)
	_in_order(KILL, "a killer who left")
	_done()
	# Somebody who has just joined saw nothing: the same steps, no killcam
	_watch("snd", {}, DUEL, "a2")
	_play(5.0)
	_hurt("att", "d1")
	_play(1.0)
	mm._died_at.clear()
	_play(13.8)
	_in_order(KILL, "a machine that did not see it")
	eq(shows.size(), 0, "no killcam there")
	_done()

func test_your_own_killcam_comes_after_your_death_and_never_after_the_end() -> void:
	_watch("snd", {}, [["me", "attack"], ["m1", "attack"], ["d1", "defense"], ["d2", "defense"]], "me")
	_place("me", Vector3(0, 0, 0))
	_place("m1", Vector3(20, 0, 5))
	_place("d1", Vector3(0, 0, -40))
	_place("d2", Vector3(5, 0, -40))
	var pc: Node3D = load("res://scripts/player/PlayerController.gd").new()
	tree.root.add_child(pc)
	mm.local_player_died.connect(_died.bind(pc))
	var told := []
	var on_told := func(sec: float, kill: Dictionary) -> void: told.append([sec, kill["killer_id"], kill["weapon_id"]])
	mm.killcam_in.connect(on_told)
	var go := func(seconds: float) -> void:
		for i in roundi(seconds / T):
			_play(T)
			pc._process(T)
	go.call(5.0)
	var stood: float = pc.camera.global_position.y
	_hurt("d1", "me")
	eq(told, [[1.5, "d1", "peregrine"]], "the interface is told what comes, and when")
	go.call(1.4)
	eq(shows.size(), 0, "a second and a half of your own death first")
	between(pc.camera.global_position.y, 0.15, 0.25, "down on the floor (from %.2f)" % stood)
	ok(Vector2(pc.camera.global_position.x, pc.camera.global_position.z).length() < 0.05, "where you were hit")
	# Walking keys and the first presses do not skip it, a deliberate key does
	var key := func(action: String) -> void:
		var e := InputEventAction.new()
		e.action = action
		e.pressed = true
		var k: InputEvent = InputMap.action_get_events(action)[0].duplicate()
		k.set("pressed", true)
		pc._unhandled_input(k)
	go.call(0.2)
	eq([shows.size(), shows[0][0], shows[0][1]], [1, "killcam", "d1"], "then the kill through the killer's eyes")
	between(shows[0][3], 4.45, 4.55, "all of it: 4.5 s of recording")
	key.call("move_left")
	key.call("sprint")
	eq(mm.playback["active"], true, "walking keys leave it alone")
	go.call(1.0)
	key.call("jump")
	eq([mm.playback["active"], pc.spectating_id], [false, "m1"], "space skips it, on to the team-mate")
	# The next death is still in its killcam when the round ends: cut at the full grey, and the final one cannot be skipped
	_play(1.0)
	mm._prepare_for_round(mm.combatants["me"], 0)
	pc._on_spawned("me")
	go.call(4.0)
	_hurt("d1", "me")
	go.call(2.0)
	eq([shows.size(), mm.playback["kind"], mm.playback["active"]], [2, "killcam", true], "the next one runs")
	_hurt("d2", "m1")
	go.call(1.9)
	eq([mm.outro["step"], mm.playback["active"]], ["fade", true], "the round is over: it goes on while the picture fades")
	go.call(0.2)
	eq([mm.outro["step"], mm.playback["active"]], ["result", false], "and ends with the full grey")
	go.call(2.0)
	eq([mm.playback["kind"], mm.playback["active"], mm.watched_id], ["final", true, "d2"], "the final one")
	key.call("jump")
	key.call("fire")
	eq(mm.playback["active"], true, "nobody skips that")
	go.call(7.1)
	eq([mm.outro["step"], mm.playback["active"], mm.watched_id], ["board", false, ""], "the scoreboard, back in your own eyes")
	# The death that ends a round has no killcam of its own
	_until("live")
	var before := shows.size()
	pc._on_spawned("me")
	go.call(5.0)
	mm._apply_damage("d1", "m1", 200, "peregrine", {}, Vector3.ZERO, "body")
	_hurt("d1", "me")
	go.call(3.4)
	eq(shows.size(), before, "your death ended the round: straight to the grey")
	go.call(0.2)
	eq([shows.size(), shows[-1][0]], [before + 1, "final"], "and only the final killcam")
	pc.queue_free()
	mm.local_player_died.disconnect(_died)
	mm.killcam_in.disconnect(on_told)
	mm.watched_id = ""
	_done()

func _died(_n: String, _w: String, _d: float, killer_pos: Vector3, _t: Array, pc: Node3D) -> void:
	pc.start_killcam(killer_pos)

func test_what_is_in_the_air_at_the_end_does_not_go_off_over_the_killcam() -> void:
	_watch("snd", {}, DUEL, "a2")
	mm.combatants["att"]["flashes"] = 2
	mm.combatants["att"]["smokes"] = 1
	_throw("att", "smoke", 0.0, 0.3)
	_play(5.0)
	eq(mm.grenades.size(), 1, "a cloud stands")
	_hurt("att", "d1")
	_play(1.2)
	_throw("att", "flash", 0.0, 1.2)
	eq(mm.grenades.size(), 2, "a flash thrown as the picture fades")
	var bangs := []
	var on_bang := func(type: String, _p: Vector3, _r: float) -> void: bangs.append(type)
	mm.explosion.connect(on_bang)
	_play(3.0)
	mm.explosion.disconnect(on_bang)
	eq([bangs, mm.grenades.map(func(g: Dictionary) -> String: return g["type"])], [[], ["smoke"]], "it never goes off, the cloud stays")
	eq(mm.shown_grenades().map(func(g: Dictionary) -> String: return g["type"]), ["smoke"], "and it is in the recording too")
	_done()

func test_killcam_never_gets_stuck_when_skipped_or_respawned() -> void:
	var keep_motion := UIPrefs.reduce_motion
	UIPrefs.reduce_motion = false
	_watch("ffa", {"fill_bots": false}, [["me", ""], ["d1", ""]], "me")
	_place("d1", Vector3(0, 0, -25))
	_place("me", Vector3(0, 0, 0))
	var pc: Node3D = load("res://scripts/player/PlayerController.gd").new()
	tree.root.add_child(pc)
	var outro := Outro.new()
	tree.root.add_child(outro)
	tree.root.add_child(outro.frame)
	mm.local_player_died.connect(_died.bind(pc))
	var wait_bars_gone := func() -> void:
		var until := Time.get_ticks_msec() + 600
		while outro.frame.bars > 0.001 and Time.get_ticks_msec() < until:
			await tree.process_frame

	# 1. Respawn arriving during the 0.14 s shutter close must dismiss KillFrame instead of locking black
	mm.killcam_in.emit(mm.KILLCAM_WAIT_SEC, {"killer_id": "d1", "killer": "d1", "killer_team": "ffa",
		"victim_id": "me", "victim": "me", "weapon_id": "peregrine", "distance": 25.0, "medals": [], "tags": [], "tick": mm.tick})
	outro.set_process(false)
	outro._process(1.42)
	await tree.process_frame
	await tree.process_frame
	ok(outro._shutting and outro.frame.bars > 0.0, "shutter began closing before respawn")
	mm.local_player_respawn_requested.emit()
	outro.set_process(true)
	await wait_bars_gone.call()
	ok(outro.frame.bars <= 0.001 and not outro.frame.visible and not outro._shutting, "respawn during shutter close clears KillFrame")

	# 2. Early FFA skip (0.8 s .. 1.5 s) cancels pending killcam and bars even while respawn RPC is still in flight
	var go := func(seconds: float) -> void:
		for i in roundi(seconds / T):
			_play(T)
			pc._process(T)
			outro._process(T)
	go.call(5.0)
	mm.combatants["me"]["spawn_shield"] = 0.0
	_hurt("d1", "me")
	outro.set_process(false)
	go.call(1.42)
	var k: InputEvent = InputMap.action_get_events("jump")[0].duplicate()
	k.set("pressed", true)
	pc._unhandled_input(k)
	ok(not pc.in_killcam and pc._killcam_asked, "early skip leaves killcam immediately")
	mm.combatants["me"]["respawn_timer"] = 10.0 # simulate respawn RPC still in flight
	go.call(0.25)
	eq(mm.playback["active"], false, "pending killcam does not start after early skip")
	outro.set_process(true)
	await wait_bars_gone.call()
	ok(outro.frame.bars <= 0.001 and not outro.frame.visible, "early skip clears KillFrame")

	# 3. Respawning while personal killcam playback is active stops playback and clears KillFrame
	mm._prepare_for_round(mm.combatants["me"], 0)
	pc._on_spawned("me")
	go.call(5.0)
	mm.combatants["me"]["spawn_shield"] = 0.0
	_hurt("d1", "me")
	go.call(1.6)
	eq([mm.playback["active"], mm.playback["kind"]], [true, "killcam"], "personal killcam started")
	mm._prepare_for_round(mm.combatants["me"], 0)
	pc._on_spawned("me")
	eq(mm.playback["active"], false, "respawn stops personal killcam")
	outro.set_process(true)
	await wait_bars_gone.call()
	ok(outro.frame.bars <= 0.001 and not outro.frame.visible, "respawn after active killcam clears KillFrame")

	mm.local_player_died.disconnect(_died)
	outro.frame.free()
	outro.free()
	pc.free()
	UIPrefs.reduce_motion = keep_motion
	mm.watched_id = ""
	_done()

func test_defuse_after_a_kill_still_shows_last_kill_replay() -> void:
	_watch("snd", {}, [["att", "attack"], ["d1", "defense"]], "d1")
	_place("att", Vector3(0, 0, 1))
	_place("d1", Vector3(4.0, 0, 1))
	mm.give_weapon("d1", "peregrine")
	_press("att", {"interact": true})
	_play(3.4)
	_press("att", {})
	_hurt("d1", "att")
	_play(3.0)
	_place("d1", Vector3(1.0, 0, 1))
	_press("d1", {"interact": true})
	_play(5.7)
	_press("d1", {})
	_play(15.0)
	_in_order(KILL, "defuse after a kill")
	eq([steps[0][2]["reason"], steps[0][2]["killer_id"], shows.size()], ["defuse", "d1", 1], "defuse still replays the round's last kill")
	eq([shows[0][0], shows[0][1]], ["final", "d1"], "replayed as final killcam")
	_done()
