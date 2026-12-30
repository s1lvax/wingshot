extends "res://tests/kit.gd"
## What the match tests share: a match with named players on open ground, keys held, shots lined up.

const T := 1.0 / 60.0

var mm: Node
var db: Node
var seqs := {}
var held := {}
var sent := {} # the last input each test player sent (a test that makes one of them the local player reads it)

func _setup(mode: String, opts: Dictionary, humans: Array = []) -> void:
	mm = tree.root.get_node("MatchManager")
	db = tree.root.get_node("WeaponDB")
	mm.stop_match()
	mm.authority = true
	mm.auto_tick = false
	mm.dedicated = true
	mm.mode = mode
	seqs = {}
	held = {}
	for h: Array in humans:
		mm.add_human(h[0], h[0], h[2] if h.size() > 2 else 0, h[1])
	var o := {"fill_bots": false, "bot_difficulty": "medium", "rounds_to_win": 7, "buy_time": 12.0, "round_time": 105.0,
		"bomb_fuse": 40.0, "max_per_team": 5, "ffa_players": 15, "ffa_kills": 30, "ffa_prep_time": 0.0, "friendly_fire": false}
	o.merge(opts, true)
	mm.start_match(mode, "ribeira", o)

func _arena() -> MapData:
	var m := MapData.flat()
	m.bomb_sites.append({"id": "A", "name": "A", "min": Vector3(-4, 0, -4), "max": Vector3(4, 0, 4), "center": Vector3.ZERO})
	mm.map = m
	return m

func _place(id: String, pos: Vector3) -> void:
	mm.get_body(id).reset(pos)
	mm.combatants[id]["pos"] = pos
	mm._priv[id]["hist"].clear()

## Sets what a player holds down from now on. One-shot keys (a press, a throw, a weapon swap) go out once.
func _press(id: String, keys: Dictionary) -> void:
	held[id] = keys.duplicate()

## One step of the match, every test player sending their keys first, as a client would.
func _step() -> void:
	for id: String in held.keys():
		if not mm.combatants.has(id):
			continue
		var keys: Dictionary = held[id]
		var inp := MoveInput.new()
		for k: String in keys.keys():
			inp.set(k, keys[k])
		for once: String in ["jump_pressed", "crouch_pressed", "fire_pressed", "select_slot", "throw_grenade", "use_streak"]:
			keys.erase(once)
		seqs[id] = int(seqs.get(id, 0)) + 1
		inp.seq = seqs[id]
		sent[id] = inp
		mm.receive_inputs(id, [inp.to_array()])
	mm.step(T)

func _run(seconds: float) -> void:
	for i in roundi(seconds / T):
		_step()

## Runs until the match is in this phase: a round's end takes as long as its steps do.
func _until(phase: String, seconds: float = 60.0) -> void:
	for i in roundi(seconds / T):
		if mm.phase == phase:
			return
		_step()
	eq(mm.phase, phase, "%s within %.0f s" % [phase, seconds])

func _to_live() -> void:
	_run(float(mm.config["buy_time"]) + 0.05)

## Aim from one player's eyes at a height on another, scope in, fire one shot.
func _shoot(a: String, v: String, height: float, weapon: String = "", side: float = 0.0) -> void:
	var c: Dictionary = mm.combatants[a]
	if weapon != "":
		mm.give_weapon(a, weapon)
		c["ammo"] = 5
	var eye: Vector3 = c["pos"] + Vector3(0, MoveSim.EYE_HEIGHT, 0)
	var d: Vector3 = mm.combatants[v]["pos"] + Vector3(side, height, 0) - eye
	var yaw := atan2(-d.x, -d.z)
	var pitch := atan2(d.y, Vector2(d.x, d.z).length())
	_press(a, {"yaw": yaw, "pitch": pitch, "ads": true})
	_run(1.6)
	_press(a, {"yaw": yaw, "pitch": pitch, "ads": true, "fire": true, "fire_pressed": true})
	_step()
	_press(a, {"yaw": yaw, "pitch": pitch, "ads": true})
	_run(0.2) # a rifle bullet needs a few steps to arrive

## Picks a throwable and left-clicks: a full throw. Returns once it is in the air.
func _throw(id: String, type: String, yaw: float, pitch: float) -> void:
	_press(id, {"yaw": yaw, "pitch": pitch, "throw_grenade": type})
	_step()
	_press(id, {"yaw": yaw, "pitch": pitch, "fire": true, "fire_pressed": true})
	_step()
	_press(id, {"yaw": yaw, "pitch": pitch})
	_run(mm.THROW_RELEASE_SEC + 0.05)
