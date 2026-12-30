class_name UITour
extends UIShots
## One picture of every screen, in the order a player meets them, all from one run:
##   godot --path . -- --ui-shots <dir> --ui-only tour            every screen
##   godot --path . -- --ui-shots <dir> --ui-only tour:home+buy   only those
##   godot --fixed-fps 60 --path . -- --ui-shots <dir> --ui-only tour:motion   the moves, frame by frame (motion2: the rest of them)

const STOPS := ["home", "play", "operators", "operators2", "loadout", "loadout2", "career", "multiplayer", "settings", "keys", "credits",
	"loading", "buyhud", "buy", "bought", "hud", "held", "kill", "scoped", "low", "tab", "pause", "killcam", "spectate", "round", "end", "freeplay", "motion", "motion2", "join", "lobby", "again", "first", "lost"]
const MENU := ["home", "play", "operators", "operators2", "loadout", "loadout2", "career", "multiplayer", "settings", "keys", "credits"]

const CAREER := {
	"mastery": {"shrike": 212.0, "merlin": 37.0, "kestrel": 118.0, "harrier": 9.0, "peregrine": 264.0, "knife": 31.0},
	"longest_shot_m": 142.0, "fastest_quickscope_s": 0.21, "best_chain": 5, "headshots": 211, "noscopes": 48, "wallbangs": 27,
	"kills_by_weapon": {"merlin": 37, "kestrel": 118, "harrier": 9, "peregrine": 264, "shrike": 212, "knife": 31},
	"matches": {"snd": 24, "ffa": 31, "oitc": 6}, "wins": {"snd": 13, "ffa": 9, "oitc": 2}, "time_played_s": 45600,
	"medals": {"headshot": 211, "one_shot": 148, "wallbang": 27, "noscope": 48, "quickscope": 63, "longshot": 19, "double": 22, "triple": 4, "airborne": 31, "first_blood": 12, "clutch": 3},
	"milestones": {5: 40, 10: 21, 15: 9, 20: 3, 25: 1},
}

var _want: PackedStringArray

func _on(stop: String) -> bool:
	return _want.is_empty() or stop in _want

func _any(stops: Array) -> bool:
	return stops.any(_on)

func _run() -> void:
	_want = only.trim_prefix("tour").trim_prefix(":").split("+", false)
	for w in _want:
		assert(w in STOPS, "no such stop: " + w)
	await _wait(2.0)
	if _any(MENU) or "motion" in _want:
		await _menu_stops()
	if _on("loading"):
		ui.loading.run("snd", "ribeira")
		await _wait(0.6)
		await _snap("loading")
		await _wait(1.4)
		ui.loading.visible = false
	if _any(STOPS.slice(STOPS.find("buyhud"), STOPS.find("freeplay"))) or "motion" in _want:
		await _match_stops()
	if "motion2" in _want:
		await _more_moves()
	if "again" in _want: # a second match in the same evening: everything is in memory by then
		for n in 3:
			var t2 := Time.get_ticks_msec()
			ui._begin_deploy("snd", "ribeira")
			var worst := 0
			while Time.get_ticks_msec() - t2 < 7000 and (ui.loading.visible or Time.get_ticks_msec() - t2 < 400):
				var a := Time.get_ticks_msec()
				await get_tree().process_frame
				worst = maxi(worst, Time.get_ticks_msec() - a)
			print("COST again, match %d: the picture was up for %d ms, stood still for %d ms%s" % [n + 1, Time.get_ticks_msec() - t2, worst, "  STUCK" if ui.loading.visible else ""])
			await _wait(1.0)
			ui.loading.visible = false
			_main.call("_return_to_lobby")
			await _wait(1.0)
	if "first" in _want:
		await _first_times()
	if "lobby" in _want: # a host that waits in its menu, starts, plays to the end and starts again: ui-tmp/lobby.sh
		var t3 := Time.get_ticks_msec()
		var told := func(what: String) -> void: print("COST lobby at %5d ms: %s" % [Time.get_ticks_msec() - t3, what])
		MatchManager.match_started.connect(func(_m: String, _p: String) -> void: told.call("the match has started"))
		ui.loading.covered.connect(func() -> void: told.call("the picture covers everything"))
		ui.loading.leaves.connect(func() -> void: told.call("the picture leaves"))
		ui.menu.open_view("multiplayer")
		NetManager.join_game("127.0.0.1", 7861)
		await _wait(1.6)
		await _snap("lobby_joined")
		for n in 2:
			while not ui.loading.visible:
				await get_tree().process_frame
			while ui.loading.visible:
				await get_tree().process_frame
			told.call("in the match: display %s, board %s, menu %s" % [not ui.hud.away and ui.hud.visible, ui.scoreboard.visible, ui.menu.visible])
			await _snap("lobby_match_%d" % n)
			if n == 0:
				while MatchManager.phase != "match_end":
					await get_tree().process_frame
				await _wait(3.0)
				await _snap("lobby_end")
	if "join" in _want: # somebody else's match: needs a server at this port (godot --headless --path . -- --server --port 7861 --mode snd) and its process number in the file $SERVER_PID_FILE
		ui.menu.open_view("multiplayer")
		await _wait(0.8)
		NetManager.join_game("127.0.0.1", 7862) # nobody there
		await _wait(0.3)
		await _snap("joining")
		NetManager.call("_on_connected_fail")
		await _wait(0.8)
		await _snap("no_answer")
		var t0 := Time.get_ticks_msec()
		var said := func(what: String) -> void: print("COST join at %5d ms: %s" % [Time.get_ticks_msec() - t0, what])
		MatchManager.match_started.connect(func(_m: String, _p: String) -> void: said.call("the match has started"))
		ui.loading.covered.connect(func() -> void: said.call("the picture covers everything"))
		ui.loading.leaves.connect(func() -> void: said.call("the picture leaves"))
		NetManager.join_game("127.0.0.1", 7861)
		for i in 18:
			var worst := 0
			var until := Time.get_ticks_msec() + 200
			while Time.get_ticks_msec() < until:
				var a := Time.get_ticks_msec()
				await get_tree().process_frame
				worst = maxi(worst, Time.get_ticks_msec() - a)
			said.call("loading %s, match %s, display %s, longest frame %d ms" % [ui.loading.visible, MatchManager.active, ui.hud.visible and not ui.hud.away, worst])
		ui.set_scoreboard_visible(true)
		await _wait(0.4)
		await _snap("ping")
		ui.set_scoreboard_visible(false)
		var server := FileAccess.get_file_as_string(OS.get_environment("SERVER_PID_FILE")).strip_edges()
		OS.execute("kill", ["-STOP", server]) # the host freezes
		said.call("the host is frozen")
		for i in 6:
			await _wait(0.3)
			said.call("frozen: marked as lost %s" % ui.hud.top.lost)
		await _snap("no_signal")
		OS.execute("kill", ["-CONT", server])
		await _wait(0.8)
		said.call("the host is back, still marked as lost: %s" % ui.hud.top.lost)
		NetManager.call("_on_server_gone")
		await _wait(1.2)
		await _snap("host_left")
		for gone in [false, true]: # once more, and once with the host gone while the picture comes up
			_main.call("_return_to_lobby")
			await _wait(0.5)
			t0 = Time.get_ticks_msec()
			NetManager.join_game("127.0.0.1", 7861)
			while not ui.loading.visible and Time.get_ticks_msec() - t0 < 5000:
				await get_tree().process_frame
			await _wait(0.3)
			if gone:
				_main.call("_on_connection_lost", "")
			await _wait(2.5)
			said.call("%s: loading %s, match %s, display %s, menu %s" % ["the host left" if gone else "a second time", ui.loading.visible, MatchManager.active, ui.hud.visible and not ui.hud.away, ui.menu.visible])
	if _on("freeplay"): # everything free: the streaks are in the shop too
		_main.call("_on_deploy", "freeplay", "ribeira")
		await _wait(1.6)
		await _snap("freeplay")
		_main.call("_set_buy_open", true)
		await _wait(0.9)
		await _snap("freeplay_buy")
	print("UI_SHOTS_DONE:", out_dir)
	get_tree().quit(0)

func _menu_stops() -> void:
	var m := ui.menu
	while m.view.stage != null and not m.view.stage.is_loaded():
		await get_tree().process_frame
	await _wait(1.4)
	if _on("home"):
		await _snap("home")
	if _on("play"):
		m.open_view("play")
		await _wait(0.7)
		await _snap("play")
	if _on("operators"):
		m.open_view("operators")
		await _wait(1.4)
		await _snap("operators")
	if _on("operators2"):
		m.open_view("operators")
		await _wait(0.2) # the page puts the focus on its first card a moment later
		(m.operators.cards["radar"] as Button).grab_focus()
		await _wait(1.2)
		await _snap("operators2")
	var real: Dictionary = MatchManager.profile
	MatchManager.profile = CAREER
	if _on("loadout"):
		m.open_view("loadout")
		await _wait(1.2)
		await _snap("loadout")
	if _on("loadout2"):
		m.open_view("loadout")
		await _wait(0.2) # the page puts the focus on your own rifle first
		(m.loadout.cards["brecha"] as Button).grab_focus()
		m.loadout._show("brecha") # (a press would put it in the class and save that)
		await _wait(1.0)
		await _snap("loadout2")
	if _on("career"):
		m.open_view("career")
		await _wait(0.8)
		await _snap("career")
	MatchManager.profile = real
	if _on("multiplayer"):
		m.open_view("multiplayer")
		await _wait(0.6)
		await _snap("multiplayer")
		NetManager.is_hosting = true # both ends of a line, made up
		NetManager.connected_peers = {1: {"name": GameConfig.player_name}, 2: {"name": "Falcon"}, 3: {"name": "Mira"}, 4: {"name": "Tano"}}
		NetManager.peer_list_changed.emit()
		await _wait(0.6)
		await _snap("hosting")
		NetManager.is_hosting = false
		NetManager.connected_peers = {}
		NetManager.is_connected_client = true # a host that has not started yet, made up
		NetManager.last_address = "192.168.1.20"
		NetManager.connection_status_changed.emit("Connected")
		MatchManager.combatants = {"a": {"name": "Ravn", "is_bot": false, "team": ""}, MatchManager.local_id: {"name": GameConfig.player_name, "is_bot": false, "team": ""}}
		MatchManager.state_changed.emit()
		await _wait(0.3)
		await _snap("joined")
		NetManager.is_connected_client = false
		MatchManager.combatants = {}
		NetManager.connection_status_changed.emit("")
	if _on("settings"):
		m.open_view("settings")
		await _wait(0.6)
		await _snap("settings")
	if _on("keys"):
		m.open_view("settings")
		await _wait(0.2)
		m.settings._items[2].grab_focus()
		await _wait(0.6)
		await _snap("keys")
	if _on("credits"):
		m.open_view("credits")
		await _wait(0.5)
		await _snap("credits")
	if "motion" in _want:
		m.open_home()
		await _wait(0.8)
		await _strip("page", m.open_view.bind("play"))
		m.open_view("loadout")
		await _wait(1.5)
		await _strip("gun", m.loadout._show.bind("harrier"))
		await _wait(0.5)
		await _strip("home", m.open_home)
	m.open_home()

func _more_moves() -> void:
	await _strip("deploy", ui._begin_deploy.bind("snd", "ribeira"))
	while ui.loading.modulate.a > 0.98:
		await get_tree().process_frame
	await _strip("drop", func() -> void: pass, 20)
	MatchManager.phase_timer = 0.05
	await _wait(4.0)
	_look(Vector3(-37.5, 0.1, 30.0), 0.0, 0.02)
	await _wait(0.4)
	await _strip("hurt", func() -> void:
		_me()["hp"] = 24
		ui.hud.damage(_player().global_position + Vector3(8, 0, 3)))
	_me()["hp"] = 100
	await _wait(0.5)
	await _strip("tier", ui.hud.milestone.bind(Badges.TIERS[1][0], MatchManager.local_id), 12)
	await _wait(3.4)
	await _strip("streak", func() -> void:
		_me()["streaks"] = ["stoop"]
		_me()["ready_streak"] = "stoop", 12)
	await _wait(2.0)
	await _strip("die", _kill.bind(_bots("theirs")[3], MatchManager.local_id, "harrier", "head", ["WALLBANG"]), 16)
	while not MatchManager.playback["active"]:
		await get_tree().process_frame
	await _strip("cam", func() -> void: pass, 12)
	while MatchManager.playback["active"]:
		await get_tree().process_frame
	await _strip("part", func() -> void: pass, 12)
	MatchManager.score_attack = MatchManager.ROUNDS_TO_WIN - 1
	MatchManager.score_defense = MatchManager.ROUNDS_TO_WIN - 1
	MatchManager.config["replay"] = false
	MatchManager.call("_end_round", _me()["team"], "Bomb defused", 3250, "defuse")
	await _until("board", 0.0)
	await _strip("win", func() -> void: pass, 28)

## The longest frame of everything that shows up in a match, the first time against the second: a first time that costs
## more is a hitch the player feels. No pictures: they would be the longest frame.
func _first_times() -> void:
	ui._begin_deploy("snd", "ribeira")
	await _wait(0.5)
	while ui.loading.visible:
		await get_tree().process_frame
	await _wait(0.6)
	MatchManager.phase_timer = 0.05
	await _wait(3.0)
	var me := MatchManager.local_id
	var foe: String = _bots("theirs")[0]
	print("COST first  %-16s %3.0f ms" % ["quiet", await _longest(2.0)])
	var tab := ui.set_scoreboard_visible
	var pause := _main.call.bind("_toggle_pause")
	var events := {
		"hit mark": [ui.hud.hit.bind(false, false)],
		"kill mark": [ui.hud.hit.bind(true, true)],
		"hurt": [ui.hud.damage.bind(Vector3(8, 0, 3))],
		"scoreboard": [tab.bind(true), tab.bind(false)],
		"pause": [pause, pause],
		"scope": [Input.action_press.bind("ads"), Input.action_release.bind("ads")],
		"announcement": [MatchManager.announcement.emit.bind("BOMB PLANTED", "", "")],
		"medal": [MatchManager.medal_earned.emit.bind("wallbang", me)],
		"milestone": [MatchManager.milestone_reached.emit.bind(10, me)],
		"flash": [ui.hud.flash.bind(0.6)],
		"subtitle": [ui.hud.subtitle.bind("MAJOR", "Two left.")],
	}
	for what: String in events:
		var cost: Array[float] = []
		for n in 2:
			events[what][0].call()
			cost.append(await _longest(0.6))
			if events[what].size() > 1:
				events[what][1].call()
				cost[-1] = maxf(cost[-1], await _longest(0.4))
			await _wait(1.2)
		print("COST first  %-16s %3.0f ms, then %3.0f ms%s" % [what, cost[0], cost[1], "   HITCH" if cost[0] > cost[1] + 20.0 else ""])
	for n in 2: # real ones: what the bodies, the sound and the match add to it
		foe = _bots("theirs")[n]
		_kill(me, foe, "peregrine", "head", ["WALLBANG"])
		print("COST round %d  a kill       %3.0f ms" % [n + 1, await _longest(1.0)])
		_kill(_bots("theirs")[3], me, "harrier", "head", ["WALLBANG"])
		print("COST round %d  my death     %3.0f ms" % [n + 1, await _longest(1.5)])
		print("COST round %d  the killcam  %3.0f ms" % [n + 1, await _longest(5.0)])
		for id: String in _bots("theirs"):
			_kill(_bots("mine")[0], id, "peregrine", "head", ["QUICKSCOPE"])
		for step: String in ["fade", "result", "replay", "board"]:
			await _until(step, 0.0)
			print("COST round %d  %-12s %3.0f ms" % [n + 1, step, await _longest({"fade": 1.8, "result": 1.3, "replay": 4.5, "board": 3.5}[step])])
		await _until("", 0.0)
		print("COST round %d  next round   %3.0f ms" % [n + 1, await _longest(2.0)])
		MatchManager.phase_timer = 0.05
		await _wait(3.0)

## Without the time the game waited for a processor (Linux tells): on a busy machine that would be most of it.
func _longest(seconds: float) -> float:
	var worst := 0.0
	var until := Time.get_ticks_msec() + int(seconds * 1000.0)
	while Time.get_ticks_msec() < until:
		var waited := _waited()
		worst = maxf(worst, (await _frames(1))[0] - (_waited() - waited))
	return worst

func _waited() -> float:
	var f := FileAccess.open("/proc/%d/schedstat" % OS.get_process_id(), FileAccess.READ)
	return float(f.get_line().get_slice(" ", 1)) / 1000000.0 if f != null else 0.0

## A move, frame by frame: a picture every other frame. With --fixed-fps 60 taking them costs the move no time.
func _strip(shot: String, begin: Callable, n: int = 8) -> void:
	begin.call()
	for i in n:
		await get_tree().process_frame
		await get_tree().process_frame
		await _snap("%s_%02d" % [shot, i])

func _frames(n: int) -> Array:
	var out := []
	for i in n:
		var t := Time.get_ticks_usec()
		await get_tree().process_frame
		out.append(snappedf((Time.get_ticks_usec() - t) / 1000.0, 0.1))
	return out

func _match_stops() -> void:
	ui._begin_deploy("snd", "ribeira") # the way a player goes, through the loading screen
	await _wait(0.5)
	var worst := 0.0
	while ui.loading.visible:
		worst = maxf(worst, (await _frames(1))[0])
	print("COST longest the loading picture stood still: %d ms" % worst)
	await _wait(0.6)
	_look(Vector3(-37.5, 0.1, 30.0), 0.0, 0.02)
	var me := MatchManager.local_id
	if _on("buyhud"):
		await _wait(0.8)
		await _snap("buyhud")
	if "motion" in _want:
		_me()["money"] = 5000
		await _strip("shop", _main.call.bind("_set_buy_open", true))
		await _wait(0.8)
		(ui.buy.cards["kestrel"] as Button).grab_focus()
		await _wait(0.5)
		await _strip("bought", _main.call.bind("_on_buy_item", "kestrel"), 16)
		await _strip("shut", _main.call.bind("_set_buy_open", false))
	if _any(["buy", "bought"]):
		_me()["money"] = 3400
		var before := Time.get_ticks_usec()
		_main.call("_set_buy_open", true)
		print("COST the call that opens the shop: %.1f ms" % ((Time.get_ticks_usec() - before) / 1000.0))
		print("COST frames while the shop opens, ms: ", await _frames(24))
		_main.call("_set_buy_open", false)
		await _wait(0.6)
		_main.call("_set_buy_open", true)
		print("COST the second time: ", await _frames(24))
		await _wait(0.9)
		if _on("buy"):
			await _snap("buy")
			(ui.buy.cards["peregrine"] as Button).grab_focus()
			await _wait(0.7)
			await _snap("buy_short")
		if _on("bought"):
			(ui.buy.cards["kestrel"] as Button).grab_focus()
			await _wait(0.5)
			_main.call("_on_buy_item", "kestrel")
			await _wait(0.11)
			await _snap("bought_flies")
			await _wait(0.4)
			_main.call("_on_buy_item", "flash")
			(ui.buy.cards["molly"] as Button).grab_focus()
			_main.call("_on_buy_item", "molly")
			await _wait(0.6)
			await _snap("bought")
		_main.call("_set_buy_open", false)
	MatchManager.phase_timer = 0.05
	await _wait(0.6)
	MatchManager.give_weapon(me, "peregrine")
	await _wait(2.6)
	_look(Vector3(-37.5, 0.1, 30.0), 0.0, 0.02)
	await _wait(0.4)
	if _on("hud"):
		await _snap("hud")
		var all := await _canvas_calls()
		ui.hud.visible = false
		print("COST HUD draw calls: %d" % (all - await _canvas_calls()))
		ui.hud.visible = true
	if _on("held"): # rounds that go in one by one, then a shot that is held: half way and ready
		MatchManager.give_weapon(me, "acor")
		_me()["ammo"] = 1
		await _wait(0.9)
		_player().set("_reload_p", true)
		await _wait(1.1)
		await _snap("one_by_one")
		_me()["primary_weapon"] = ""
		MatchManager.give_weapon(me, "fagulha")
		_me()["active_slot"] = "secondary"
		await _wait(0.9)
		Input.action_press("fire")
		_player().set("_fire_p", true)
		await _wait(0.26)
		await _snap("held_half")
		await _wait(0.4)
		await _snap("held_ready")
		Input.action_release("fire")
		await _wait(0.8)
		MatchManager.give_weapon(me, "peregrine")
		await _wait(0.8)
	if _on("kill"):
		_me()["streak_score"] = 300
		_me()["ready_streak"] = "kite"
		_me()["kills"] = 4
		_kill(_bots("mine")[0], _bots("theirs")[0], "peregrine", "head", ["QUICKSCOPE"])
		_kill(_bots("theirs")[1], _bots("mine")[1], "harrier", "body", ["WALLBANG"])
		_kill(me, _bots("theirs")[2], "peregrine", "head", ["NOSCOPE"])
		ui.hud.hit(true, true)
		await _wait(0.16)
		await _snap("kill")
		await _wait(0.7)
		await _snap("kill_medals")
		await _wait(2.6)
	if "motion" in _want:
		await _strip("hit", ui.hud.hit.bind(false, false))
		Input.action_press("ads")
		await _wait(0.8)
		await _strip("kill", func() -> void:
			_kill(me, _bots("theirs")[2], "peregrine", "head", ["WALLBANG"])
			ui.hud.hit(true, true), 16)
		Input.action_release("ads")
		await _wait(2.6)
		await _strip("tab", ui.set_scoreboard_visible.bind(true))
		ui.set_scoreboard_visible(false)
		await _wait(0.4)
		await _strip("pause", _main.call.bind("_toggle_pause"))
		_main.call("_toggle_pause")
		await _wait(0.4)
		for id: String in _bots("theirs"):
			_kill(_bots("mine")[0], id, "peregrine", "head", ["QUICKSCOPE"])
		await _until("result", 0.0)
		await _strip("won", func() -> void: pass, 24)
		await _until("board", 0.0)
		await _strip("board", func() -> void: pass, 16)
	if _on("scoped"):
		Input.action_press("ads")
		await _wait(1.0)
		await _snap("scoped")
		Input.action_release("ads")
		await _wait(0.4)
	if _on("low"):
		_me()["hp"] = 24
		_me()["ammo"] = 1
		ui.hud.damage(_player().global_position + Vector3(8, 0, 3))
		await _wait(0.25)
		await _snap("low")
	if _on("tab"):
		ui.set_scoreboard_visible(true)
		await _wait(0.5)
		await _snap("tab")
		ui.set_scoreboard_visible(false)
	if _on("pause"):
		_main.call("_toggle_pause")
		await _wait(0.5)
		await _snap("pause")
		ui.pause._open_settings()
		await _wait(0.5)
		await _snap("pause_settings")
		_main.call("_toggle_pause")
	if _any(["killcam", "spectate"]):
		_kill(_bots("theirs")[3], me, "harrier", "head", ["WALLBANG"])
		await _wait(2.4)
		if _on("killcam"):
			await _snap("killcam")
		await _wait(5.6) # the replay runs out first
		if _on("spectate"):
			await _snap("spectate")
	if _on("round"):
		for id: String in _bots("theirs"):
			_kill(_bots("mine")[0], id, "peregrine", "head", ["QUICKSCOPE"])
		await _round_end()
	if _on("end"):
		var i := 0
		for c: Dictionary in MatchManager.combatants.values():
			c["kills"] = [14, 9, 11, 6, 8, 12, 7, 10, 5, 9][i % 10]
			c["deaths"] = [6, 9, 8, 11, 10, 7, 12, 8, 13, 9][i % 10]
			i += 1
		var winner: String = _me()["team"]
		if "lost" in _want: # tour:end+lost, with names as long as they get
			winner = "defense" if winner == "attack" else "attack"
			for id: String in _bots("mine"):
				MatchManager.combatants[id]["name"] += "_of_the_river"
		if winner == "attack":
			MatchManager.score_attack = MatchManager.ROUNDS_TO_WIN - 1
		else:
			MatchManager.score_defense = MatchManager.ROUNDS_TO_WIN - 1
		MatchManager.config["replay"] = false
		MatchManager.phase = "live"
		for n in 5:
			ui.scoreboard.history[n + 1] = {"winner": "attack" if n % 2 == 0 else "defense", "reason": ["elimination", "explosion", "defuse", "time", "elimination"][n]}
		MatchManager.round_number = 6
		MatchManager.call("_end_round", winner, "Bomb defused", 3250, "defuse")
		await _until("result", 1.2)
		await _snap("victory")
		await _until("board", 2.6)
		await _snap("winners")
		var scene: Node = ui.scoreboard._podium.view.stage
		while MatchManager.phase != "match_end":
			await get_tree().process_frame
		await get_tree().process_frame
		if ui.scoreboard._podium.view.stage != scene:
			push_error("the winners were built twice")
		await _wait(3.0)
		await _snap("end")
		ui.scoreboard._scores.pressed.emit()
		await _wait(0.8)
		await _snap("end_scores")

## The steps between the last kill and the next round: [step, seconds into it, picture].
const OUTRO := [["fade", 0.35], ["fade", 1.5], ["result", 0.12], ["result", 0.8], ["replay", 0.12], ["replay", 1.2], ["replay", 4.7], ["board", 0.12], ["board", 1.4], ["", 0.15], ["", 1.0]]
func _round_end() -> void:
	for i in OUTRO.size():
		await _until(OUTRO[i][0], OUTRO[i][1])
		await _snap("round_%d_%s" % [i + 1, OUTRO[i][0] if OUTRO[i][0] != "" else "next"])

func _until(step: String, sec: float) -> void:
	while MatchManager.outro["step"] != step:
		await get_tree().process_frame
	if step == "":
		await _wait(sec)
	while step != "" and MatchManager.outro["step"] == step and float(MatchManager.outro["t"]) < sec:
		await get_tree().process_frame
