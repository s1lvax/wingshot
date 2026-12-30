extends "res://tests/net_kit.gd"
## The lobby before a match: who is in, the vote, the seconds that run by themselves, the rotation. On one machine first,
## then with two players over the wire.

var told := [] # every status `lobby_changed` came with

func _on_told(s: Dictionary) -> void:
	told.append(s["status"])

## A lobby on this machine, `dedicated` or with a player of its own ("p1").
func _open(dedicated: bool, mode: String = "ffa", map: String = "freight") -> void:
	mm = tree.root.get_node("MatchManager")
	nm = tree.root.get_node("NetManager")
	mm.stop_match()
	mm.authority = true
	mm.auto_tick = false
	mm.dedicated = dedicated
	mm.local_id = "p1"
	mm.config["mode"] = mode
	mm.lobby_state.merge({"mode": "ffa", "map_id": "ribeira"}, true)
	told.clear()
	mm.lobby_changed.connect(_on_told)
	mm.enter_lobby(mode, map)

func _close() -> void:
	mm.lobby_changed.disconnect(_on_told)
	mm.stop_match()
	mm.dedicated = true

func _who() -> Array:
	return mm.lobby_state["players"].map(func(p: Dictionary) -> String: return p["id"] + (" host" if p["host"] else ""))

func test_the_seconds_run_by_themselves() -> void:
	_open(false)
	var s: Dictionary = mm.lobby_state
	eq([s["status"], s["mode"], s["map_id"], s["rotation"], s["votes"], s["countdown"]], ["countdown", "ffa", "freight", ["ribeira", "freight", "sandgate", "aftermath"], {}, MatchManager.LOBBY_AUTO_SEC], "open, and it counts for the one who is in it")
	eq([_who(), mm.active, mm.phase], [["p1 host"], false, "lobby"], "with the player of this machine in it")
	eq(s["players"][0].keys(), ["id", "name", "level", "operator", "team", "ready", "host"], "what is told of everyone")
	mm._step_lobby(2.5)
	mm.add_human("p2", "Two", 2, "", {"level": 12, "attack": "vertigo"})
	eq([s["players"][1]["name"], s["players"][1]["level"], s["players"][1]["operator"]], ["Two", 12, "vertigo"], "somebody joins")
	mm.receive_lobby_action("p2", "ready", [false])
	mm.set_lobby_ready("p1", false)
	eq([s["status"], s["countdown"], s["players"].all(func(p: Dictionary) -> bool: return p["ready"])], ["countdown", MatchManager.LOBBY_AUTO_SEC - 2.5, true], "the seconds go on, and nobody can hold them up")
	mm.add_human("p3", "Three", 3)
	mm.remove_player("p3")
	eq([s["status"], s["countdown"]], ["countdown", MatchManager.LOBBY_AUTO_SEC - 2.5], "nor does who comes and goes")
	told.clear()
	for i in int(round((MatchManager.LOBBY_AUTO_SEC - 2.5) * 10)) - 1:
		mm._step_lobby(0.1)
	eq([s["status"], told.size(), mm.active], ["countdown", int(MatchManager.LOBBY_AUTO_SEC - 3.0), false], "a word every second, and not a moment early")
	mm._step_lobby(0.2)
	eq([s["status"], mm.active, mm.mode, mm.map_id, mm.human_count()], ["in_match", true, "ffa", "freight", 2], "and the match is on, with both")
	mm.vote_lobby_map("p2", "ribeira")
	mm.set_lobby_config("snd", "ribeira")
	mm.start_lobby_countdown()
	eq([s["status"], s["mode"], s["votes"]], ["in_match", "ffa", {}], "nothing of the lobby during the match")
	_close()
	eq([mm.lobby_state["status"], mm.lobby_state["players"]], ["idle", []], "closed with the match")

func test_the_wait_is_cut_short() -> void:
	_open(true)
	mm.add_human("p2", "Two", 2)
	var s: Dictionary = mm.lobby_state
	mm._step_lobby(4.0)
	mm.set_lobby_config("oitc", "sandgate")
	eq([s["mode"], s["map_id"], s["countdown"]], ["oitc", "sandgate", MatchManager.LOBBY_AUTO_SEC - 4.0], "there is time to change the match")
	mm.start_lobby_countdown()
	eq([s["status"], s["countdown"]], ["countdown", 3.0], "three seconds, for who does not want to wait")
	mm.set_lobby_config("ffa", "freight")
	eq([s["mode"], s["map_id"]], ["oitc", "sandgate"], "in which the match stands")
	mm._step_lobby(1.0)
	mm.start_lobby_countdown()
	eq(s["countdown"], 2.0, "asked again, it is no longer")
	mm._step_lobby(2.1)
	eq([mm.active, mm.mode, mm.map_id], [true, "oitc", "sandgate"], "and it starts")
	_close()

func test_the_vote_and_the_rotation() -> void:
	_open(true, "ffa", "ribeira")
	for id: String in ["p2", "p3", "p4"]:
		mm.add_human(id, id, 0)
	mm.vote_lobby_map("p2", "sandgate")
	mm.vote_lobby_map("p3", "freight")
	mm.vote_lobby_map("p4", "atlantis")
	mm.vote_lobby_map("p9", "freight")
	eq([mm.lobby_state["votes"], mm.lobby_map()], [{"p2": "sandgate", "p3": "freight"}, "sandgate"], "a draw without the map that is set: the first one voted for")
	mm.vote_lobby_map("p4", "ribeira")
	eq(mm.lobby_map(), "ribeira", "a draw with it: that one")
	mm.vote_lobby_map("p4", "freight")
	eq(mm.lobby_map(), "freight", "two are more than one")
	mm.vote_lobby_map("p3", "")
	mm.remove_player("p4")
	eq([mm.lobby_state["votes"], mm.lobby_map()], [{"p2": "sandgate"}, "sandgate"], "taken back, and gone with who left")
	var played := []
	for i in 4:
		mm.start_lobby_countdown(0.5)
		mm._step_lobby(0.6)
		played.append(mm.map_id)
		eq([mm.active, mm.mode], [true, "ffa"], "match %d" % i)
		mm.phase = "match_end"
		mm.phase_timer = 0.0
		mm._update_phase(T)
		eq([mm.lobby_state["status"], mm.lobby_state["countdown"], mm.active, mm.phase, _who(), mm.lobby_state["votes"]], ["countdown", MatchManager.LOBBY_AUTO_SEC, false, "lobby", ["p2 host", "p3"], {}], "back in the lobby %d: everybody, no votes, no bots, and on to the next one" % i)
	eq(played, ["sandgate", "aftermath", "ribeira", "freight"], "the vote, then one map after the other")
	eq(mm.next_rotation_map(), "sandgate", "and round again")
	_close()

func test_who_may_do_what() -> void:
	_open(true)
	var s: Dictionary = mm.lobby_state
	eq([_who(), s["status"], s["countdown"]], [[], "waiting", 0.0], "an empty server")
	mm.add_human("p5", "Five", 5)
	mm.add_human("p6", "Six", 6)
	mm._step_lobby(1.0)
	eq([s["status"], s["countdown"]], ["countdown", MatchManager.LOBBY_AUTO_SEC - 1.0], "the first one in sets it going")
	mm.remove_player("p5")
	mm.remove_player("p6")
	eq([s["status"], s["countdown"]], ["waiting", 0.0], "nobody is left: it does not start for nobody")
	mm.add_human("p5", "Five", 5)
	mm.add_human("p6", "Six", 6)
	mm.receive_lobby_action("p6", "config", ["snd", "sandgate"])
	mm.receive_lobby_action("p6", "start", [])
	eq([s["mode"], s["map_id"], s["countdown"]], ["ffa", "freight", MatchManager.LOBBY_AUTO_SEC], "a server does what the first one in it says, not the second")
	mm.receive_lobby_action("p5", "config", ["oitc", "sandgate"])
	eq([s["mode"], s["map_id"]], ["oitc", "sandgate"], "the first may")
	mm.receive_lobby_action("p5", "config", ["golf", "atlantis"])
	for bad: Array in [["ready", ["yes"]], ["ready", []], ["vote", [3]], ["vote", [["freight"]]], ["config", ["snd"]], ["config", [1, 2]], ["start", [0.1]], ["quit", []], ["", [{}]]]:
		mm.receive_lobby_action("p5", bad[0], bad[1])
	eq([s["mode"], s["map_id"], s["votes"], _who(), s["countdown"]], ["oitc", "sandgate", {}, ["p5 host", "p6"], MatchManager.LOBBY_AUTO_SEC], "nonsense does nothing")
	mm.receive_lobby_action("p6", "vote", ["freight"])
	eq(s["votes"], {"p6": "freight"}, "everybody votes")
	mm.receive_lobby_action("p5", "start", [])
	eq([s["status"], s["countdown"]], ["countdown", 3.0], "and the first cuts the wait short")
	mm.remove_player("p5")
	eq([_who(), s["status"]], [["p6 host"], "countdown"], "the next one leads")
	_close()

func test_the_page_opens_again() -> void:
	_open(false, "ffa", "ribeira")
	mm.add_human("p2", "Two", 2)
	mm.vote_lobby_map("p2", "sandgate")
	mm._step_lobby(5.0)
	mm.enter_lobby("ffa", "ribeira")
	eq([_who(), mm.lobby_state["votes"], mm.lobby_state["countdown"]], [["p1 host", "p2"], {"p2": "sandgate"}, MatchManager.LOBBY_AUTO_SEC - 5.0], "the votes stay and the seconds run on")
	mm.enter_lobby("oitc", "freight")
	eq([mm.lobby_state["mode"], mm.lobby_state["map_id"]], ["oitc", "freight"], "another match was picked in between")
	mm.start_lobby_countdown()
	mm._step_lobby(3.1)
	eq([mm.active, mm.map_id], [true, "sandgate"], "the match, where the vote sent it")
	mm.phase = "match_end"
	mm.phase_timer = 0.0
	mm._update_phase(T)
	mm.enter_lobby("oitc", "freight")
	eq([mm.lobby_state["status"], mm.lobby_state["map_id"]], ["countdown", "aftermath"], "after sandgate: the rotation's map stands, whatever the page had chosen before")
	# Without a lobby everything is as it was
	mm.stop_match()
	mm.start_match("ffa", "ribeira", {"fill_bots": false})
	eq([mm.lobby_state["status"], mm.active], ["idle", true], "a match started directly has none")
	mm.enter_lobby()
	eq([mm.lobby_state["status"], mm.active, mm.lobby_state["mode"]], ["countdown", false, "oitc"], "out of a running match, with the mode it had last")
	_close()

func test_a_host_and_its_lobby() -> void:
	_open(false)
	mm.stop_match()
	if ok([7871, 7872, 7873].any(func(p: int) -> bool: return nm.host_game(p)), "a free port"):
		mm.enter_lobby("ffa", "freight")
		eq([_who(), mm.lobby_state["countdown"]], [["p1 host"], MatchManager.LOBBY_AUTO_SEC], "it does not wait for friends either")
		nm.connected_peers[9] = {"name": "Nine"}
		mm.add_human("p9", "Nine", 9)
		nm.close_network()
		eq([mm.lobby_state["status"], mm.combatants.size()], ["idle", 0], "it stops hosting: no match starts by itself after that")
	_close()

func test_a_server_keeps_its_difficulty() -> void:
	var kept := GameConfig.bot_difficulty
	GameConfig.bot_difficulty = "easy"
	for own: Array in [[true, "medium"], [false, "easy"]]: # a server's is given to it, a player's is in the settings
		_open(own[0])
		mm.config["bot_difficulty"] = "medium"
		if own[0]:
			mm.add_human("p2", "Two", 2)
		mm.start_lobby_countdown(0.5)
		mm._step_lobby(0.6)
		eq([mm.active, mm.config["bot_difficulty"]], [true, own[1]], "from the lobby into a match, %s" % ["on a server" if own[0] else "at home"])
		_close()
	GameConfig.bot_difficulty = kept

# --- Over the wire

func _tell(step: String, who: String, calls: Array) -> void:
	mm._emit("announcement", ["#net", step, JSON.stringify({"who": who, "do": "calls", "calls": calls})])
	ok(await _await(func() -> bool: return FileAccess.file_exists("%s/%s.done" % [folder, step]), 20.0), who + " did " + step)

## What each of the two sees.
func _seen(step: String) -> Array:
	mm._emit("announcement", ["#report", step, ""])
	var out := []
	for who: String in ["alfa", "bravo"]:
		var path := "%s/%s-%s.json" % [folder, who, step]
		ok(await _await(func() -> bool: return FileAccess.file_exists(path), 20.0), who + " answers")
		out.append(JSON.parse_string(FileAccess.get_file_as_string(path)))
	return out

func test_a_lobby_over_the_wire() -> void:
	_open(true, "ffa", "freight")
	mm.lobby_changed.disconnect(_on_told)
	folder = ProjectSettings.globalize_path("user://nettest_%d" % OS.get_process_id())
	DirAccess.make_dir_recursive_absolute(folder)
	var ports: Array = [7874, 7875, 7876].filter(func(p: int) -> bool: return not nm.is_hosting and nm.host_game(p, true))
	if ok(not ports.is_empty(), "a free port"):
		mm.auto_tick = true
		mm.enter_lobby("ffa", "freight")
		pids.append(_start("alfa", ports[0]))
		pids.append(_start("bravo", ports[0]))
		ok(await _await(func() -> bool:
			_hold()
			return mm.human_count() == 2, 40.0), "both are in")
		await _two_in_it()
	for pid in pids:
		OS.kill(pid)
	for f in DirAccess.get_files_at(folder):
		DirAccess.remove_absolute(folder + "/" + f)
	DirAccess.remove_absolute(folder)
	nm.close_network()
	mm.auto_tick = false
	mm.stop_match()

func _start(who: String, port: int) -> int:
	return OS.create_process(OS.get_executable_path(), ["--headless", "--audio-driver", "Dummy", "--path", ProjectSettings.globalize_path("res://"),
		"-s", "tests/run.gd", "--", "--run", "net_client.gd", "--net-client", str(port), who, folder])

## The games take their time to load and to answer: the seconds wait for them.
func _hold() -> void:
	if mm.lobby_state["status"] == "countdown":
		mm.lobby_state["countdown"] = 60.0

func _two_in_it() -> void:
	_hold()
	mm._tell_lobby()
	eq([mm.active, mm.lobby_state["status"]], [false, "countdown"], "a server with a lobby does not start with the first one in")
	var ids := {}
	for c: Dictionary in mm.combatants.values():
		ids[c["name"]] = c["id"]
	var first: String = mm.combatants.values()[0]["name"]
	var second := "bravo" if first == "alfa" else "alfa"
	for see: Dictionary in await _seen("in"):
		eq([see["active"], see["lobby"]["status"], see["lobby"]["map_id"], see["lobby"]["players"].size()], [false, "countdown", "freight", 2], "%s sees the lobby" % see["name"])
		between(see["lobby"]["countdown"], 30.0, 60.0, "and its seconds")
	const CLASS := {"name": "Wired", "primary": "merlin", "secondary": "estalo", "melee": "knife", "perk1": "overclock", "perk2": "deadeye",
		"attachments": {"primary": {"mag": "fast_mag", "laser": ""}, "secondary": {"mag": "", "laser": ""}}}
	await _tell("vote", second, [["send_lobby_vote", ["sandgate"]], ["send_lobby_config", ["snd", "ribeira"]], ["send_lobby_start", []], ["send_class", [0, CLASS]], ["send_lobby_ready", [true]]])
	await _wait(0.3)
	eq([mm.lobby_state["votes"], mm.lobby_state["mode"], mm.lobby_state["map_id"], mm.lobby_state["countdown"] > 3.0], [{ids[second]: "sandgate"}, "ffa", "freight", true], "the second votes; the match is not theirs to choose or start")
	_hold()
	await _tell("start", first, [["send_lobby_start", []]])
	ok(await _await(func() -> bool: return mm.active or mm.lobby_state["countdown"] <= 3.0, 5.0), "the first need not wait")
	ok(await _await(func() -> bool: return mm.active, 8.0), "it starts")
	eq([mm.map_id, mm.mode, mm.lobby_state["status"]], ["sandgate", "ffa", "in_match"], "on the map that was voted for")
	await _wait(1.5)
	for see: Dictionary in await _seen("playing"):
		eq([see["active"], see["map"], see["lobby"]["status"]], [true, "sandgate", "in_match"], "%s is in the match" % see["name"])
		if see["name"] == second:
			eq([see["weapon"], see["ammo"], see["spec"][0], snappedf(see["spec"][1], 0.001)], ["merlin", 6.0, 6.0, 0.65], "with the class, and reckons with it like the host")
	eq([mm.combatants[ids[second]]["perks"], mm.combatants[ids[first]]["perks"]], [["overclock", "deadeye"], []], "the host has it too, and it is theirs alone")
	mm.phase = "match_end"
	mm.phase_timer = 0.1
	ok(await _await(func() -> bool: return mm.lobby_state["status"] == "countdown", 5.0), "the match is over")
	_hold()
	await _wait(0.5)
	for see: Dictionary in await _seen("back"):
		eq([see["active"], see["phase"], see["lobby"]["status"], see["lobby"]["map_id"], see["lobby"]["players"].size(), see["connected"]], [false, "lobby", "countdown", "aftermath", 2, true], "%s is back in the lobby, still connected, with the next map up" % see["name"])

func test_snd_lobby_and_match_restrict_to_ribeira() -> void:
	_open(true, "ffa", "freight")
	mm.add_human("p2", "Two", 2)
	mm.vote_lobby_map("p2", "freight")
	mm.set_lobby_config("snd", "freight")
	eq([mm.lobby_state["mode"], mm.lobby_state["map_id"], mm.lobby_state["rotation"], mm.lobby_state["votes"]], ["snd", "ribeira", ["ribeira", "aftermath"], {}], "S&D narrows lobby to Ribeira and Aftermath and clears disallowed votes")
	mm.vote_lobby_map("p2", "freight")
	eq(mm.lobby_state["votes"], {}, "voting for freight in S&D is ignored")
	mm.start_match("snd", "freight", {"fill_bots": false})
	eq([mm.map_id, mm.next_rotation_map()], ["ribeira", "aftermath"], "S&D forces Ribeira and rotates Ribeira and Aftermath")
	mm.start_match("ffa", "freight", {"fill_bots": false})
	eq([mm.map_id, mm.next_rotation_map()], ["freight", "sandgate"], "FFA still uses all maps and rotates normally")
	_close()
