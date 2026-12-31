class_name TutorialFlow
extends Node
## The training course: seven stages on Ribeira, each ticked off by watching what the match says the player did. The match
## under it is free play (MatchManager.tutorial tells the two apart). TutorialOverlay shows it, Main puts them together.

signal task_done(id: String)
signal stage_done(index: int)
signal stage_started(index: int)
signal missed                 # a throwable went off away from the mark: the hands are full again
signal finished(xp: int)      # `xp`: what it paid, 0 every time but the first

## Each task: [id, what to do, the actions whose keys it shows].
const STAGES := [
	{"id": "move", "title": "Move & Slide", "tasks": [["sprint", "Sprint", ["move_forward", "sprint"]], ["slide", "Slide out of a sprint", ["crouch"]]]},
	{"id": "boost", "title": "Exo-Boost", "tasks": [["boost", "Jump, then hold in the air", ["jump"]], ["height", "Gain height", []]]},
	{"id": "wall", "title": "Wall-Run", "tasks": [["wall_run", "Jump along a wall", ["move_forward", "jump"]], ["wall_jump", "Kick off", ["jump"]]]},
	{"id": "aim", "title": "Aim & Fire", "tasks": [["ads", "Aim", ["ads"]], ["targets", "Drop the targets", ["fire"]]]},
	{"id": "utility", "title": "Utility", "tasks": [["draw", "Take a throwable", ["grenade_frag", "grenade_flash", "grenade_smoke"]], ["land", "Land it on the mark", ["fire"]]]},
	{"id": "buy", "title": "Arsenal", "tasks": [["open", "Open the buy menu", ["buy_menu"]], ["take", "Take anything", []]]},
	{"id": "orders", "title": "Squad Callouts", "tasks": [["move_order", "Call Go A, B, or Mid", ["team_orders"]], ["regroup", "Call Follow or Hold", ["team_orders"]]]},
	{"id": "bomb", "title": "Plant & Defuse", "tasks": [["plant", "Hold to plant at A", ["interact"]], ["defuse", "Hold to defuse", ["interact"]]]},
]
const SPRINT_SEC := 1.0
const HEIGHT_M := 2.5
const TARGETS := 3
const ALLIES := 2
const ALLY_OBEY_M := 1.5
const LAND_M := 6.0             # how far from the mark a throwable may go off
const KICK_VY := 4.0            # only a kick off a wall leaves it this fast without the thrusters
const WALL_LANE := Vector3(-4.5, 3.0, 25.0) # the tiled wall up the Escadaria, straight on from the spawn
const HOLD_SEC := 0.9           # a finished stage stays up this long, so its marks are seen

var stage := -1                 # -1: no course; STAGES.size(): complete
var done := {}                  # the tasks of this stage that are done
var kills := 0
var best_height := 0.0
var buy_open := false           # Main keeps it
var mark := Vector3.INF         # where the throwable has to land
var _sprint_t := 0.0
var _ground_y := 0.0
var _boosted := false
var _wall_age := INF
var _hold := 0.0
var _skipped := false
var _ally_start: Dictionary = {}
var _move_ordered := false

func _ready() -> void:
	MatchManager.match_started.connect(_on_match_started)
	MatchManager.kill_logged.connect(_on_kill)
	MatchManager.explosion.connect(_on_explosion)
	MatchManager.buy_result.connect(_on_buy_result)
	MatchManager.bomb_state_changed.connect(_on_bomb)
	MatchManager.team_order_issued.connect(_on_team_order)

func _physics_process(delta: float) -> void:
	if MatchManager.auto_tick:
		tick(delta)

func running() -> bool:
	return MatchManager.tutorial and stage >= 0 and stage < STAGES.size()

func complete() -> bool:
	return MatchManager.tutorial and stage == STAGES.size()

func current() -> Dictionary:
	return STAGES[stage] if running() else {}

## From the first stage, at the spawn: a new match does all of it.
func restart() -> void:
	MatchManager.start_match("tutorial", "ribeira")

func skip() -> void:
	if running():
		_skipped = true
		_next()

## What a task counts, "" for one that is simply done.
func value(id: String) -> String:
	match id:
		"height": return "%.1f / %.1f M" % [minf(best_height, HEIGHT_M), HEIGHT_M]
		"targets": return "%d / %d" % [mini(kills, TARGETS), TARGETS]
	return ""

## Where to go: [[place, letter], ...].
func places() -> Array:
	match current().get("id", ""):
		"wall": return [[WALL_LANE, ""]] if not done.has("wall_run") else []
		"aim": return _targets().map(func(id: String) -> Array: return [MatchManager.combatants[id]["pos"] + Vector3(0, 2.2, 0), ""])
		"utility": return [[mark + Vector3(0, 0.6, 0), "+"]] if mark.is_finite() and not done.has("land") else []
		"orders": return _allies().map(func(id: String) -> Array: return [MatchManager.combatants[id]["pos"] + Vector3(0, 2.2, 0), ""]) if not done.has("move_order") else []
		"bomb":
			if not done.has("plant"):
				return [[MatchManager.map.site("A")["center"] + Vector3(0, 1.4, 0), "A"]]
			return [[MatchManager.bomb["pos"] + Vector3(0, 0.9, 0), "!"]] if MatchManager.bomb["status"] == "planted" else []
	return []

# ---------------------------------------------------------------------------------------------

func tick(dt: float) -> void:
	if not MatchManager.tutorial or not MatchManager.active:
		stage = -1
		return
	if not running():
		return
	if _hold > 0.0:
		_hold -= dt
		if _hold <= 0.0:
			_next()
		return
	var c := MatchManager.local_combatant()
	if c.is_empty() or not c["alive"]:
		return
	match current()["id"]:
		"move": _watch_move(c, dt)
		"boost": _watch_boost(c)
		"wall": _watch_wall(c, dt)
		"aim": _watch_aim(c)
		"utility": _watch_utility(c)
		"buy":
			if buy_open:
				_do("open")
		"orders": _watch_orders()

func _watch_move(c: Dictionary, dt: float) -> void:
	_sprint_t += dt if c["sprinting"] else 0.0
	if _sprint_t >= SPRINT_SEC:
		_do("sprint")
	if c["move_state"] == "sliding":
		_do("slide")

func _watch_boost(c: Dictionary) -> void:
	if c["move_state"] in ["grounded", "sliding"]:
		_ground_y = c["pos"].y
		_boosted = false
		return
	_boosted = _boosted or c["thrusting"]
	if not _boosted:
		return
	_do("boost")
	best_height = maxf(best_height, c["pos"].y - _ground_y)
	if best_height > HEIGHT_M:
		_do("height")

func _watch_wall(c: Dictionary, dt: float) -> void:
	_wall_age += dt
	if str(c["move_state"]).begins_with("wallrun"):
		_wall_age = 0.0
		_do("wall_run")
	elif c["move_state"] == "airborne" and _wall_age < 0.25 and c["vel"].y > KICK_VY and not c["thrusting"]:
		_do("wall_jump")

func _watch_aim(c: Dictionary) -> void:
	if c["ads_progress"] >= 1.0:
		_do("ads")
	if int(c["ammo"]) + int(c["reserve"]) == 0 and c["active_slot"] != "melee":
		MatchManager.give_weapon(c["id"], c[str(c["gun_slot"]) + "_weapon"])

func _watch_utility(c: Dictionary) -> void:
	if c["nade"] != "":
		_do("draw")
	if _count(c) == 0 and float(MatchManager._priv[c["id"]]["nade_fly"]) <= 0.0 \
			and not MatchManager.grenades.any(func(g: Dictionary) -> bool: return not g["active"]):
		_fill(c)

func _watch_orders() -> void:
	if not _move_ordered or done.has("move_order"):
		return
	for id: String in _allies():
		if not _ally_start.has(id):
			continue
		if (MatchManager.combatants[id]["pos"] as Vector3).distance_to(_ally_start[id]) >= ALLY_OBEY_M:
			_do("move_order")
			return

func _do(id: String) -> void:
	if done.has(id) or _hold > 0.0:
		return
	done[id] = true
	task_done.emit(id)
	if done.size() == current()["tasks"].size():
		_hold = HOLD_SEC
		stage_done.emit(stage)

func _next() -> void:
	if current()["id"] == "aim":
		for id in _targets(): # (the fallen stay where they fell)
			MatchManager.remove_player(id)
		MatchManager.config["freeplay_bots"] = "none"
	elif current()["id"] == "orders":
		MatchManager.set_tutorial_allies(0)
	_enter(stage + 1)

func _enter(to: int) -> void:
	stage = to
	done = {}
	_hold = 0.0
	var c := MatchManager.local_combatant()
	match current().get("id", ""):
		"move":
			_sprint_t = 0.0
			_skipped = false
			if not c.is_empty():
				c["yaw"] = PI / 2.0
				MatchManager._emit_to(c["id"], "spawn_facing", [c["yaw"]])
		"boost":
			best_height = 0.0
			_boosted = false
			_ground_y = c["pos"].y
		"wall": _wall_age = INF
		"aim": _set_up_targets(c)
		"utility":
			_fill(c)
			mark = _spots(c["pos"], 1, 10.0, 18.0)[0]
		"orders":
			_set_up_allies(c)
		"bomb":
			if MatchManager.bomb["status"] != "carried":
				MatchManager._freeplay_bomb_back()
	stage_started.emit(stage)
	if stage == STAGES.size():
		finished.emit(0 if _skipped else MatchManager.finish_tutorial())

func _set_up_targets(c: Dictionary) -> void:
	kills = 0
	if c["primary_weapon"] == "":
		MatchManager.give_weapon(c["id"], "merlin")
	MatchManager.set_freeplay_bots("targets", TARGETS)
	var spots := _spots(c["pos"], TARGETS, 12.0, 35.0)
	var ids := _targets()
	for i in ids.size():
		MatchManager.place(ids[i], spots[i])
		var to_me: Vector3 = c["pos"] - spots[i]
		MatchManager.combatants[ids[i]]["yaw"] = atan2(-to_me.x, -to_me.z)

## The targets still standing.
func _targets() -> Array[String]:
	return MatchManager.team_ids("defense").filter(func(id: String) -> bool: return MatchManager.combatants[id]["alive"])

## Friendly squadmates obeying callouts during the Squad Callouts stage.
func _allies() -> Array[String]:
	return MatchManager.team_ids("attack").filter(func(id: String) -> bool: return MatchManager.combatants[id]["is_bot"] and MatchManager.combatants[id]["alive"])

func _set_up_allies(c: Dictionary) -> void:
	_ally_start.clear()
	_move_ordered = false
	MatchManager.set_tutorial_allies(ALLIES)
	var spots := _spots(c["pos"], ALLIES, 5.0, 12.0)
	var ids := _allies()
	for i in ids.size():
		var aid: String = ids[i]
		MatchManager.place(aid, spots[i])
		var to_me: Vector3 = c["pos"] - spots[i]
		MatchManager.combatants[aid]["yaw"] = atan2(-to_me.x, -to_me.z)
		var br: BotBrain = MatchManager._priv.get(aid, {}).get("brain")
		if br != null:
			br.team_order = "hold"
			br.order_by = c["id"]
			br.order_anchor = spots[i]
			br.nav_goal = Vector3.INF

## `count` places on the ground between `near` and `far` metres away that can be seen from `from`, well apart. Where fewer
## are in sight the nearest others make up the number, so there always are that many.
func _spots(from: Vector3, count: int, near: float, far: float) -> Array[Vector3]:
	var map := MatchManager.map
	var eye := from + Vector3(0, MoveSim.EYE_HEIGHT, 0)
	var ground := map.wp_pos.duplicate()
	for i in map.wp_pos.size(): # and halfway along each way between two waypoints
		for k in map.wp_nb[i]:
			if k > i:
				var mid := (map.wp_pos[i] + map.wp_pos[k]) * 0.5
				var floor_y := map.floor_below(mid + Vector3(0, 0.6, 0))
				if absf(floor_y - mid.y) < 0.6:
					ground.append(Vector3(mid.x, floor_y, mid.z))
	var ranked: Array = []
	for w in ground:
		var d := w.distance_to(from)
		if d < near:
			continue
		var seen := d <= far and map.clear_line(eye, w + Vector3(0, 0.4, 0), 0.1) and map.clear_line(eye, w + Vector3(0, 1.5, 0), 0.1)
		ranked.append([d if seen else d + 1000.0, w])
	ranked.sort_custom(func(a: Array, b: Array) -> bool: return a[0] < b[0])
	var out: Array[Vector3] = []
	for apart: float in [4.0, 0.0]:
		for r: Array in ranked:
			var w: Vector3 = r[1]
			if out.size() < count and not out.has(w) and out.all(func(o: Vector3) -> bool: return o.distance_to(w) >= apart):
				out.append(w)
	return out

func _count(c: Dictionary) -> int:
	return int(c["mollies"]) + int(c["flashes"]) + int(c["smokes"])

func _fill(c: Dictionary) -> void:
	for type: String in MatchManager.NADE_KEYS:
		c[MatchManager.NADE_KEYS[type]] = int(WeaponDB.GRENADE_CAPS[type])

# ---- What the match says

func _on_match_started(_mode: String, _map: String) -> void:
	kills = 0
	best_height = 0.0
	mark = Vector3.INF
	_ally_start.clear()
	_move_ordered = false
	if MatchManager.tutorial:
		_enter(0)
	else:
		stage = -1

func _on_kill(e: Dictionary) -> void:
	if current().get("id", "") != "aim" or not e["victim_bot"]:
		return
	MatchManager.combatants[e["victim_id"]]["respawn_timer"] = INF # (free play would stand it up again somewhere else)
	kills += 1
	if kills >= TARGETS:
		_do("targets")

func _on_explosion(type: String, pos: Vector3, _radius: float) -> void:
	if current().get("id", "") != "utility" or done.has("land") or not MatchManager.THROW_SPEED.has(type):
		return
	if pos.distance_to(mark) <= LAND_M:
		_do("draw")
		_do("land")
	else:
		_fill(MatchManager.local_combatant())
		missed.emit()

func _on_buy_result(ok: bool, _item: String, _msg: String) -> void:
	if ok and current().get("id", "") == "buy":
		_do("open")
		_do("take")

func _on_team_order(sender_id: String, _team: String, order: String) -> void:
	if current().get("id", "") != "orders" or sender_id != MatchManager.local_id:
		return
	if order in ["go_a", "go_b", "mid"]:
		_move_ordered = true
		for id: String in _allies():
			if not _ally_start.has(id):
				_ally_start[id] = MatchManager.combatants[id]["pos"]
	elif order in ["follow", "hold"]:
		_do("regroup")

func _on_bomb(state: String, _pos: Vector3, _site: String, _left: float) -> void:
	if current().get("id", "") != "bomb" or _hold > 0.0:
		return
	if state == "planted":
		_do("plant")
	elif state == "defused":
		_do("defuse")
	elif state == "exploded":
		done.erase("plant") # (free play hands the bomb back: once more)
