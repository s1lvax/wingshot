extends "res://tests/match_kit.gd"
## What the tests over the wire share: a dedicated host in this process and two players in their own, over real sockets
## with 40 ms each way and one packet in fifty lost (Wire). What the host decides has to be what each player sees.

const NetClient := preload("res://tests/net_client.gd")
const DELAY_MS := 40
const LOSS := 0.02

## A UDP relay between the players and the host: late, and now and then lost.
class Wire extends Node:
	var server := UDPServer.new()
	var host_port := 0
	var pairs: Array = []  # [the player's side, the host's side]
	var queue: Array = []  # [when, to, packet]
	var rng := RandomNumberGenerator.new()

	func _process(_d: float) -> void:
		server.poll()
		while server.is_connection_available():
			var up := PacketPeerUDP.new()
			up.connect_to_host("127.0.0.1", host_port)
			pairs.append([server.take_connection(), up])
		var now := Time.get_ticks_msec()
		for pair: Array in pairs:
			for side in 2:
				while pair[side].get_available_packet_count() > 0:
					var data: PackedByteArray = pair[side].get_packet()
					if rng.randf() >= LOSS:
						queue.append([now + DELAY_MS, pair[1 - side], data])
		while not queue.is_empty() and queue[0][0] <= now:
			var q: Array = queue.pop_front()
			q[1].put_packet(q[2])

var folder := ""
var pids: Array[int] = []
var nm: Node
var hits: Array = []
var a := "" # alfa's and bravo's ids in the match
var b := ""

func _wait(sec: float) -> void:
	await tree.create_timer(sec).timeout

func _await(what: Callable, sec: float) -> bool:
	var until := Time.get_ticks_msec() + int(sec * 1000.0)
	while not what.call():
		if Time.get_ticks_msec() > until:
			return false
		await tree.process_frame
	return true

func _join(who: String, port: int) -> String:
	pids.append(OS.create_process(OS.get_executable_path(), ["--headless", "--audio-driver", "Dummy", "--path", ProjectSettings.globalize_path("res://"),
		"-s", "tests/run.gd", "--", "--run", "net_client.gd", "--net-client", str(port), who, folder]))
	var found := [""]
	await _await(func() -> bool:
		for c: Dictionary in mm.combatants.values():
			if c["name"] == who:
				found[0] = c["id"]
		return found[0] != "", 40.0)
	return found[0]

## Names a step to the players, waits until the one whose step it is has played it and the host has it all (and `after`
## seconds more), then reads back what each of them saw.
func _play(step: String, o: Dictionary) -> Dictionary:
	hits.clear()
	mm._emit("announcement", ["#net", step, JSON.stringify(o)])
	var there := func(path: String) -> bool: return FileAccess.file_exists("%s/%s" % [folder, path])
	if o["who"] != "": # (nobody: it plays itself)
		ok(await _await(there.bind(step + ".done"), 30.0), "%s plays %s" % [o["who"], step])
	var pv: Dictionary = mm._priv[a if o["who"] == "alfa" else b]
	await _await(func() -> bool: return pv["queue"].is_empty(), 5.0)
	var until: int = mm.tick + roundi(float(o.get("after", 0.4)) * 60.0)
	await _await(func() -> bool: return mm.tick >= until, 20.0)
	mm._emit("announcement", ["#report", step, ""])
	var out := {}
	for who: String in ["alfa", "bravo"]:
		var file := "%s-%s.json" % [who, step]
		if ok(await _await(there.bind(file), 30.0), "%s answers %s" % [who, step]): # (long: right after a freeze a lost packet takes its time)
			out[who] = JSON.parse_string(FileAccess.get_file_as_string("%s/%s" % [folder, file]))
		else:
			out[who] = {"heard": [], "rows": [[0.0, 0.0, "", 0, "", ""]], "punched": 0.0, "corrections": 0, "worst": 0.0, "profile": {}}
	return out

func _count(heard: Array, row: Array) -> int:
	return heard.filter(func(h: Array) -> bool: return str(h.slice(0, row.size())) == str(JSON.parse_string(JSON.stringify(row)))).size()

## Hosts a match, brings alfa and bravo in, runs `steps` and clears everything away.
func _over_the_wire(steps: Callable) -> void:
	# A folder of its own for every run: two checkouts tested at once share user://
	folder = ProjectSettings.globalize_path("user://nettest_%d" % OS.get_process_id())
	DirAccess.make_dir_recursive_absolute(folder)
	mm = tree.root.get_node("MatchManager")
	nm = tree.root.get_node("NetManager")
	db = tree.root.get_node("WeaponDB")
	mm.stop_match()
	var port := 0
	for p: int in [7862, 7864, 7866, 7868, 7860]: # two at a time: the host's and the relay's
		if nm.host_game(p, true):
			port = p
			break
	if not ok(port > 0, "a free port between 7860 and 7869"):
		return
	var wire := Wire.new()
	wire.host_port = port
	wire.rng.seed = 7
	ok(wire.server.listen(port + 1, "127.0.0.1") == OK, "the relay listens")
	tree.root.add_child(wire)
	mm.start_match("snd", "ribeira", {"fill_bots": false, "bot_difficulty": "medium", "rounds_to_win": 7, "buy_time": 600.0, "round_time": 600.0, "friendly_fire": false})
	mm.map = NetClient.arena()
	mm.auto_tick = true
	var on_hit := func(v: String, by: String, n: int, zone: String, _d: Vector3, killed: bool, w: String) -> void: hits.append([v, by, n, zone, killed, w])
	mm.player_hit.connect(on_hit)
	a = await _join("alfa", port + 1)
	b = await _join("bravo", port + 1)
	if ok(a != "" and b != "", "both players are in"):
		for who: String in ["alfa", "bravo"]:
			ok(await _await(func() -> bool: return FileAccess.file_exists("%s/%s.in" % [folder, who]), 30.0), "%s has loaded" % who)
		await steps.call()
	for pid in pids:
		OS.kill(pid)
	for f in DirAccess.get_files_at(folder):
		DirAccess.remove_absolute(folder + "/" + f)
	DirAccess.remove_absolute(folder)
	mm.player_hit.disconnect(on_hit)
	nm.close_network()
	wire.queue_free()
	mm.auto_tick = false
	mm.stop_match()
	mm.authority = true

func _sides() -> void:
	mm.combatants[a]["team"] = "attack"
	mm.combatants[b]["team"] = "defense"
	mm._roster_dirty = true
	# Someone else on each side, far off, so that a death does not end the round
	mm.add_human("d9", "d9", 0, "defense")
	mm.add_human("a9", "a9", 0, "attack")
	mm.wind = Vector3.ZERO

func _live() -> void:
	mm.phase_timer = 0.0
	await _wait(0.3)
	eq(mm.phase, "live", "the round is on")
	mm.bomb["status"] = "none"
	_place("d9", Vector3(-80, 0, 80))
	_place("a9", Vector3(-80, 0, 90))

func _stand_up(id: String, pos: Vector3) -> void:
	if not mm.combatants[id]["alive"]:
		mm._prepare_for_round(mm.combatants[id], 0)
	mm.combatants[id]["hp"] = 100
	mm.combatants[id]["spawn_shield"] = 0.0
	mm._priv[id]["contributors"].clear()
	_place(id, pos)
	mm._roster_dirty = true

# --- How a round or a match goes out, on both screens

const KILL := ["fade", "result", "replay", "board", ""]
var steps: Array = [] # [step, the computer's clock] on the host

func _on_step(step: String, _s: float, _i: Dictionary) -> void:
	steps.append([step, NetClient.now()])

func _face_off(weapon: String) -> void:
	_stand_up(a, Vector3(0, 0, 0))
	_stand_up(b, Vector3(3, 0, -40))
	mm.give_weapon(a, weapon)
	mm.combatants[a]["ammo"] = 8
	steps.clear()

## One killcam as a machine showed it: from three seconds before the hit to one and a half after, slowed across the shot.
func _whole(heard: Array, show: Array, shown: Array, who: String) -> void:
	between(show[3], 2.9, 3.1, "%s: from three seconds before the kill" % who)
	between(show[4], 4.4, 4.6, "%s: to one and a half after it" % who)
	between(float(shown[2]) - float(show[5]), 6.6, 7.8, "%s: on the screen for the slowed replay" % who)
	var falls: Array = heard.filter(func(h: Array) -> bool: return h[0] == "shown" and h[1] == b and not h[2])
	if eq(falls.size(), 1, "%s: bravo falls once in it" % who):
		between(float(falls[0][4]) - float(show[3]), -0.01, 0.15, "%s: when the bullet lands" % who)

func _falls(heard: Array, what: String) -> int:
	return heard.filter(func(h: Array) -> bool: return h[0] == what and h[1] == b and not h[2]).size()

## Both screens went through the host's steps at the host's times.
func _check(got: Dictionary, want: Array, what: String) -> void:
	eq(steps.map(func(s: Array) -> String: return s[0]), want, "%s: the host's steps" % what)
	for who: String in ["alfa", "bravo"]:
		var me := "%s, %s" % [what, who]
		var heard: Array = got[who]["heard"]
		var theirs: Array = heard.filter(func(h: Array) -> bool: return h[0] == "outro_step")
		if not eq(theirs.map(func(h: Array) -> String: return h[1]), want, "%s: the same steps" % me):
			continue
		var late: Array = range(want.size()).map(func(i: int) -> float: return snappedf(theirs[i][3] - steps[i][1], 0.001))
		between(late.min(), 0.0, 0.3, "%s: never before the host" % me)
		# (One may wait for a lost packet, or for a busy computer: the rest are on time all the same)
		late.sort()
		between(late[-2], 0.0, 0.3, "%s: and a line's delay after it (%s)" % [me, late])
		between(late[-1], 0.0, 1.5, "%s: none much later (%s)" % [me, late])
		var show: Array = heard.filter(func(h: Array) -> bool: return h[0] == "playback_started" and h[1] == "final")
		var shown: Array = heard.filter(func(h: Array) -> bool: return h[0] == "playback_ended" and h[1] == "final")
		var kill := want.has("replay")
		eq(theirs[0][2], a if kill else "", "%s: whose kill" % me)
		if not eq([show.size(), shown.size()], [1, 1] if kill else [0, 0], "%s: the final killcam" % me) or not kill:
			continue
		eq(show[0][2], a, "%s: through alfa's eyes" % me)
		_whole(heard, show[0], shown[0], me)
		eq(_falls(heard, "alive"), 1, "%s: in the match bravo falls once" % me)
