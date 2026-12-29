extends "res://tests/net_kit.gd"
## Killcams and the way a round goes out, on the screens of two players over the wire. (A match: test_net_match_end.gd.)

func test_the_end_over_the_wire() -> void:
	await _over_the_wire(_all_steps)

func _all_steps() -> void:
	_sides()
	await _live()
	mm.outro_step.connect(_on_step)
	await _own_killcam()
	# Bravo is the last one now. Alfa waits in the scope for longer than the killcam is
	mm.remove_player("d9")
	mm.config["buy_time"] = 600.0
	_face_off("peregrine")
	var got: Dictionary = await _play("round", {"who": "alfa", "do": "shoot", "height": 1.15, "hold": 270, "after": 15.2})
	eq(mm.phase, "buy", "the next round")
	between(float(got["alfa"]["yaw"]), -0.01, 0.01, "alfa's screen looks north into it, not where the rifle was")
	between(absf(float(got["bravo"]["yaw"])), PI - 0.01, PI + 0.01, "and bravo's south, out of the own spawn")
	_check(got, KILL, "a kill ends the round")
	eq(_count(got["bravo"]["heard"], ["playback_started", "killcam"]), 0, "bravo's death ended it: no killcam of their own")
	eq(_count(got["bravo"]["heard"], ["killcam_in", 1.5]), 1, "bravo's screen was told of the death")
	# On the clock: no killcam
	mm.phase_timer = 0.0
	await _wait(0.3)
	steps.clear()
	mm.phase_timer = 0.0
	got = await _play("clock", {"who": "", "after": 8.0})
	_check(got, ["fade", "result", "board", ""], "time runs out")
	mm.outro_step.disconnect(_on_step)

## Bravo dies and the round goes on: a second and a half of that, then the kill through alfa's eyes.
func _own_killcam() -> void:
	_face_off("peregrine")
	var got: Dictionary = await _play("killcam", {"who": "alfa", "do": "shoot", "height": 1.15, "hold": 270, "after": 9.5})
	var heard: Array = got["bravo"]["heard"]
	var told: Array = heard.filter(func(h: Array) -> bool: return h[0] == "killcam_in")
	var show: Array = heard.filter(func(h: Array) -> bool: return h[0] == "playback_started")
	var shown: Array = heard.filter(func(h: Array) -> bool: return h[0] == "playback_ended")
	if eq([told.size(), show.size(), shown.size()], [1, 1, 1], "bravo's killcam"):
		eq([show[0][1], show[0][2]], ["killcam", a], "through alfa's eyes")
		between(float(show[0][5]) - float(told[0][2]), 1.3, 2.2, "after a second and a half on the floor")
		_whole(heard, show[0], shown[0], "bravo")
	eq(_count(got["alfa"]["heard"], ["playback_started"]), 0, "alfa plays on")
	eq([got["alfa"]["body"], got["bravo"]["body"]], [true, true], "both have had a body of their own since they joined")
	for who: String in ["alfa", "bravo"]:
		eq(_falls(got[who]["heard"], "alive"), 1, "%s: bravo falls once" % who)
	eq(steps, [], "and the round goes on")
