extends "res://tests/net_kit.gd"
## The way a match goes out, on the screens of two players over the wire.

func test_the_end_of_a_match_over_the_wire() -> void:
	await _over_the_wire(_all_steps)

func _all_steps() -> void:
	mm.outro_step.connect(_on_step)
	# Free for all: the deciding kill, and the match-end screen only after the scoreboard
	mm.start_match("ffa", "ribeira", {"fill_bots": false, "ffa_kills": 5, "ffa_prep_time": 0.0})
	mm.map = NetClient.arena()
	mm.phase_timer = 0.0
	await _wait(1.0)
	mm.combatants[a]["kills"] = 4
	_face_off("peregrine")
	var got: Dictionary = await _play("match", {"who": "alfa", "do": "shoot", "height": 1.15, "hold": 270, "after": 15.2})
	eq(mm.phase, "match_end", "the match is over")
	_check(got, KILL, "a kill ends the match")
	for who: String in ["alfa", "bravo"]:
		var heard: Array = got[who]["heard"]
		var end: Array = heard.filter(func(h: Array) -> bool: return h[0] == "match_ended")
		if eq(end.size(), 1, "%s: the match ends once" % who):
			between(float(end[0][2]) - float(steps[-1][1]), 0.0, 1.0, "%s: with the scoreboard's last second" % who)
			eq(end[0][1], "alfa", "%s: and the right winner" % who)
	mm.outro_step.disconnect(_on_step)
	# A slow machine loads for ten seconds and answers nothing meanwhile (on a line that has been good for a while)
	await _play("load", {"who": "bravo", "do": "freeze", "msec": 10000, "after": 3.0})
	ok(mm.combatants.has(b), "bravo is still in the match afterwards")
