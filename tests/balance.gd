extends Node
## Measures bots against bots on Ribeira, Search and Destroy, seeded. Not a test: it prints one JSON line of totals.
##   godot --headless --audio-driver Dummy --path . -s tests/run.gd -- --run balance.gd --buy <how> [--rifle merlin]
##       [--against peregrine] [--level hard] [--seed 1] [--sec 50] [--round-time 135]
## --buy: equal    one side has --rifle, the other --against, everyone one of each throwable, no money
##        economy  the same two rifles, bought with match money as soon as they can be, throwables with the change
##        duel     one against one, the two rifles, starting in sight of each other 12 to 60 m apart on Ribeira's streets,
##                 no throwables: the plain strength of the rifle, and hundreds of kills a minute
##        normal   what bots buy by themselves;  before  the same with the prices and limits from before G2
## Runs whole matches (first to 7, sides swap) until --sec of real time is gone.

const OLD_PRICE := {"smoke": 300, "molly": 400, "flash": 200}
var mm: Node
var how := "normal"
var guns: Array[String] = ["", ""]
var mine: Array[String] = [] # the ids carrying --rifle
var spot := {}   # bot -> [enemy, first tick, last tick]
var out := {"rounds": 0, "won": [0, 0], "won_atk": 0, "kills": [0, 0], "gun_kills": [0, 0], "shots": [0, 0], "ttk": [0.0, 0.0], "ttk_n": [0, 0],
	"live": [], "contact": [], "ends": {}, "nades": {"flash": 0, "smoke": 0, "molly": 0}, "planted": 0, "plant_at": [], "by": {}}
var live_from := 0
var contact := -1
var paid := {}

func _arg(flag: String, d: String) -> String:
	var a := OS.get_cmdline_user_args()
	return a[a.find(flag) + 1] if a.has(flag) else d

func _side(id: String) -> int:
	return 0 if mine.has(id) else 1

func _ready() -> void:
	mm = MatchManager
	how = _arg("--buy", "normal")
	guns = [_arg("--rifle", "merlin"), _arg("--against", "peregrine")]
	var s := int(_arg("--seed", "1"))
	var until := Time.get_ticks_msec() + int(float(_arg("--sec", "50")) * 1000.0)
	mm.shot_fired.connect(func(id: String, w: String, _f: Vector3, _t: Vector3, _i: Dictionary) -> void:
		if w == guns[_side(id)]: out["shots"][_side(id)] += 1)
	mm.player_hit.connect(func(_v: String, _a: String, _n: int, _z: String, _d: Vector3, _k: bool, _w: String) -> void:
		if contact < 0: contact = mm.tick)
	mm.kill_logged.connect(_on_kill)
	mm.round_started.connect(func(_n: int) -> void: _buy()) # before the bots' first step of the round, when they shop
	mm.grenade_thrown.connect(func(_i: int, type: String, _o: String, _p: Vector3) -> void: out["nades"][type] += 1)
	mm.bomb_state_changed.connect(func(st: String, _p: Vector3, _s: String, _t: float) -> void:
		if st == "planted":
			out["planted"] += 1
			out["plant_at"].append(snappedf((mm.tick - live_from) / 60.0, 0.1)))
	while Time.get_ticks_msec() < until:
		if how == "duel":
			_duels(s, until)
		else:
			_match(s, until)
		s += 100
	print("BALANCE " + JSON.stringify(out))
	mm.stop_match()
	get_tree().quit()

func _on_kill(e: Dictionary) -> void:
	var id: String = e["killer_id"]
	if id == "" or id == e["victim_id"]:
		return
	var i := _side(id)
	out["kills"][i] += 1
	var by := "%s %s" % ["rifle side" if i == 0 else "other side", e["weapon_id"]]
	out["by"][by] = int(out["by"].get(by, 0)) + 1
	if e["weapon_id"] != guns[i]:
		return
	out["gun_kills"][i] += 1
	var sp: Array = spot.get(id, ["", 0, 0])
	if sp[0] == e["victim_id"] and mm.tick - int(sp[2]) < 90:
		out["ttk"][i] += (mm.tick - int(sp[1])) / 60.0
		out["ttk_n"][i] += 1

func _match(s: int, until: int) -> void:
	seed(s)
	mm.stop_match()
	mine = []
	mm.authority = true
	mm.auto_tick = false
	mm.dedicated = true
	mm.start_match("snd", "ribeira", {"fill_bots": true, "bot_difficulty": _arg("--level", "hard"), "rounds_to_win": 7, "buy_time": 0.5,
		"round_time": float(_arg("--round-time", "135")), "bomb_fuse": 40.0, "max_per_team": 5, "friendly_fire": false})
	mine = mm.team_ids("attack" if int(s / 100.0) % 2 == 0 else "defense")
	var n := 0
	for id: String in mm.combatants.keys():
		n += 1
		mm._priv[id]["brain"].rng.seed = s * 31 + n
	_buy()
	var phase := ""
	while mm.phase != "match_end" and Time.get_ticks_msec() < until:
		mm.step(1.0 / 60.0)
		if mm.phase != phase:
			_phase(phase, mm.phase)
			phase = mm.phase
		if phase == "round_end":
			mm.phase_timer = 0.0
		_note_sight()

func _note_sight() -> void:
	for id: String in mm.combatants.keys():
		var e: String = mm._priv[id]["brain"].enemy_id
		if e == "" or not mm.combatants[id]["alive"]:
			continue
		var sp: Array = spot.get(id, ["", 0, 0])
		spot[id] = [e, sp[1] if sp[0] == e and mm.tick - int(sp[2]) < 90 else mm.tick, mm.tick]

func _duels(s: int, until: int) -> void:
	seed(s)
	mm.stop_match()
	mm.authority = true
	mm.auto_tick = false
	mm.dedicated = true
	mm.start_match("snd", "ribeira", {"fill_bots": true, "bot_difficulty": _arg("--level", "hard"), "rounds_to_win": 9999, "buy_time": 0.1,
		"round_time": 9999.0, "bomb_fuse": 40.0, "max_per_team": 1, "friendly_fire": false})
	var ids: Array = [mm.team_ids("attack")[0], mm.team_ids("defense")[0]]
	mine = [ids[0]]
	for i in 2:
		mm._priv[ids[i]]["brain"].rng.seed = s * 31 + i
	mm.step(0.2)
	var spots: Array = []
	for p: Vector3 in mm.map.wp_pos:
		spots.append(p)
	while Time.get_ticks_msec() < until:
		var from: Vector3 = spots[randi() % spots.size()]
		var to: Vector3 = spots[randi() % spots.size()]
		var up := Vector3(0, 1.5, 0)
		if from.distance_to(to) < 12.0 or from.distance_to(to) > 60.0 or not mm.map.clear_line(from + up, to + up, 0.5):
			continue
		mm.bomb["status"] = "none"
		mm.bullets.clear()
		spot.clear()
		out["rounds"] += 1
		for i in 2:
			var c: Dictionary = mm.combatants[ids[i]]
			mm._prepare_for_round(c, 0)
			c["has_bomb"] = false
			mm._priv[ids[i]]["bought"] = true
			mm.give_weapon(ids[i], guns[i])
			mm.place(ids[i], from if i == 0 else to)
			var d: Vector3 = (to - from) * (1.0 if i == 0 else -1.0)
			c["yaw"] = atan2(-d.x, -d.z) + randf_range(-0.8, 0.8)
		var t := 0
		while t < 1800 and mm.combatants[ids[0]]["alive"] and mm.combatants[ids[1]]["alive"]:
			mm.phase = "live"
			mm.phase_timer = 999.0
			mm.step(1.0 / 60.0)
			t += 1
			_note_sight()
		for i in 2:
			if mm.combatants[ids[i]]["alive"] and not mm.combatants[ids[1 - i]]["alive"]:
				out["won"][i] += 1

func _phase(was: String, now: String) -> void:
	if now == "live":
		live_from = mm.tick
		contact = -1
		spot.clear()
	elif now == "round_end":
		out["rounds"] += 1
		out["live"].append(snappedf((mm.tick - live_from) / 60.0, 0.1))
		if contact >= 0:
			out["contact"].append(snappedf((contact - live_from) / 60.0, 0.1))
		var why: String = mm.last_round_reason
		out["ends"][why] = int(out["ends"].get(why, 0)) + 1
		out["won_atk"] += 1 if mm.last_round_winner == "attack" else 0
		out["won"][0 if mm.combatants[mine[0]]["team"] == mm.last_round_winner else 1] += 1

## The shopping, in place of the match's own.
func _buy() -> void:
	if how == "normal" or mine.is_empty():
		return
	for id: String in mm.combatants.keys():
		var pv: Dictionary = mm._priv[id]
		if pv["bought"]:
			continue
		pv["bought"] = true
		var c: Dictionary = mm.combatants[id]
		var gun: String = guns[_side(id)]
		if how == "equal":
			mm.give_weapon(id, gun)
			for key: String in ["flashes", "smokes", "mollies"]:
				c[key] = 1
		elif how == "economy":
			if mm.best_gun(c) != gun:
				mm._buy(c, gun)
			if mm.best_gun(c) == gun: # the change goes on utility; until then it is saved
				for item: String in ["smoke", "flash", "molly", "flash", "smoke", "molly"]:
					mm._buy(c, item)
		elif how == "before":
			# The old shop: one smoke, one molly, one flash bought by the old prices
			for item: String in pv["brain"].choose_purchases(c):
				if not OLD_PRICE.has(item):
					mm._buy(c, item)
			for item: String in OLD_PRICE:
				if int(c["money"]) >= int(OLD_PRICE[item]) and int(c[mm.NADE_KEYS[item]]) < 1:
					mm._buy(c, item)
					c["money"] -= int(OLD_PRICE[item]) - int(WeaponDB.ECONOMY[item + "_cost"])
