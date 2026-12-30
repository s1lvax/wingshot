extends "res://tests/match_kit.gd"
## What a player's machine makes of the host's packets when they come in the wrong order. Events are reliable, snapshots
## are not, and nothing says which is first: a body has to fall once, the way it was hit, and get up once.

var ev: Array = []
var falls: Array = [] # [what the last packet was, is the body down] each time that changed
var actor: Node

func _note(sig: String) -> Callable:
	return func(...args: Array) -> void: ev.append([sig, args])

## Two seconds of a match as the host sends it: everybody stands, `b` is shot, lies there, comes back.
func _film() -> Dictionary:
	_setup("ffa", {"ffa_kills": 30}, [["a", ""], ["b", ""], ["me", ""]])
	_arena()
	_run(5.0)
	for id: String in ["a", "b", "me"]:
		mm.combatants[id]["spawn_shield"] = 0.0
	var film := {"roster": mm.build_roster(), "stands": [], "lies": [], "back": []}
	var on := {"player_hit": _note("player_hit"), "kill_logged": _note("kill_logged"), "spawned": _note("spawned")}
	for sig: String in on: mm.connect(sig, on[sig])
	ev = []
	for part: String in ["stands", "lies", "back"]:
		if part == "lies":
			mm.tick += 1 # (inside a step, as in a match: no picture of that tick shows them standing)
			mm._apply_damage("a", "b", 200, "peregrine", {}, Vector3(0, 0, 9), "head", Vector3(0, 0, -1))
			film["shot"] = ev.duplicate()
			ev.clear()
			film["lies"].append(mm.build_snapshot())
		elif part == "back":
			mm.request_respawn("b")
		for i in 40:
			_step()
			if mm.tick % 2 == 0:
				film[part].append(mm.build_snapshot())
	film["up"] = ev.duplicate()
	for sig: String in on: mm.disconnect(sig, on[sig])
	return film

func _show(what: String, packet: Array, event: bool = false) -> void:
	if event:
		mm.receive_event(packet[0], bytes_to_var(var_to_bytes(packet[1])))
	else:
		mm.apply_snapshot(bytes_to_var(var_to_bytes(packet)), [])
	await tree.process_frame
	await tree.process_frame
	var down: bool = actor.avatar.is_dead()
	if falls.is_empty() or falls[-1][1] != down:
		falls.append([what, down])

func _join(film: Dictionary) -> void:
	mm.begin_client("me")
	mm.apply_roster(bytes_to_var(var_to_bytes(film["roster"])))
	falls = []
	actor = load("res://scripts/ai/BotController.gd").new()
	actor.setup("b", "")
	tree.root.add_child(actor)

func _leave() -> void:
	actor.free()
	mm.end_client()
	mm.dedicated = true

func test_a_body_falls_once_and_gets_up_once_whatever_comes_first() -> void:
	var film := _film()
	eq([film["shot"].map(func(e: Array) -> String: return e[0]), film["up"].map(func(e: Array) -> String: return e[0])],
		[["player_hit", "kill_logged"], ["spawned"]], "what the host says about it")
	const ONCE := [["stands", false], ["shot", true], ["back", false]]
	# The event first, then snapshots from before it
	_join(film)
	var b: Dictionary = mm.combatants["b"]
	eq([actor.fits(b), actor.fits({"team": "attack", "skin": b["skin"]}), actor.fits({"team": b["team"], "skin": "vertigo"})], [true, false, false],
		"another side or operator takes a fresh body")
	for s: Array in film["stands"].slice(0, 10): await _show("stands", s)
	for e: Array in film["shot"]: await _show("shot", e, true)
	for s: Array in film["stands"].slice(10): await _show("stands", s)
	for s: Array in film["lies"]: await _show("lies", s)
	await _show("spawned", film["up"][0], true)
	for s: Array in film["lies"].slice(-2): await _show("lies", s)
	for s: Array in film["back"]: await _show("back", s)
	eq(falls, ONCE, "the event first")
	_leave()
	# The event a fifth of a second late
	_join(film)
	for s: Array in film["stands"]: await _show("stands", s)
	for s: Array in film["lies"].slice(0, 7): await _show("lies", s)
	for e: Array in film["shot"]: await _show("shot", e, true)
	for s: Array in film["lies"].slice(7): await _show("lies", s)
	for s: Array in film["back"].slice(0, 3): await _show("back", s)
	await _show("spawned", film["up"][0], true)
	for s: Array in film["back"].slice(3): await _show("back", s)
	eq(falls, ONCE, "the snapshot first: it waits for the hit")
	_leave()
	# No event at all (it was on its way when we joined): down after half a second all the same
	_join(film)
	for s: Array in film["stands"]: await _show("stands", s)
	for s: Array in film["lies"].slice(0, 13): await _show("lies", s)
	eq(falls, [["stands", false]], "still up")
	for s: Array in film["lies"].slice(13): await _show("lies", s)
	for s: Array in film["back"]: await _show("back", s)
	eq(falls, [["stands", false], ["lies", true], ["back", false]], "never heard why: it falls half a second later")
	_leave()
	# Joined with somebody on the floor
	_join(film)
	await _show("lies", film["lies"][5])
	eq(falls, [["lies", true]], "down from the first picture on")
	_leave()
