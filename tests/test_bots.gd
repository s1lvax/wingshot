extends "res://tests/match_kit.gd"
## How good the bots are, measured: one bot with a Velox against a player who does not shoot back, on open ground.
## The numbers pin what the owner asked for: human reactions, no snapping round, misses on a moving or far target,
## nothing through smoke, and four levels that are really different.

const LEVELS: Array[String] = ["easy", "medium", "hard", "elite"]


## One bot, one silent player `dist` metres in front of it (or behind). Returns what happened over `seconds`.
func _duel(level: String, dist: float, seconds: float, opts: Dictionary = {}) -> Dictionary:
	mm = tree.root.get_node("MatchManager")
	mm.stop_match()
	seed(int(opts.get("seed", 1))) # the match's own dice too, so a run is the same every time
	mm.tick = 0                    # and whatever ran before: bots think on odd or even ticks
	mm._seq = 1
	BotBrain.calls.clear()
	mm.authority = true
	mm.auto_tick = false
	mm.dedicated = true
	mm.add_human("me", "me", 0, "attack")
	mm.start_match("freeplay", "ribeira", {"freeplay_bots": "fighting", "freeplay_bot_count": 1, "bot_difficulty": level, "fill_bots": false})
	mm.map = MapData.flat()
	var bot: String = mm.team_ids("defense")[0]
	var brain: BotBrain = mm._priv[bot]["brain"]
	brain.rng.seed = int(opts.get("seed", 1))
	brain.strafe_dir = 1.0 # these two are rolled when the brain is made, before the seed
	brain.scan_t = 0.0
	brain.on_spawn()
	mm.get_body(bot).reset(Vector3.ZERO)
	mm.combatants[bot]["pos"] = Vector3.ZERO
	mm.combatants[bot]["yaw"] = PI if opts.get("behind", false) else 0.0
	mm.give_weapon(bot, opts.get("weapon", "kestrel"))
	mm.combatants[bot]["reserve"] = 500
	mm.get_body("me").reset(Vector3(0, 0, -dist))
	mm.combatants["me"]["pos"] = Vector3(0, 0, -dist)
	var out := {"shots": 0, "hits": 0, "first": -1.0, "spin": 0.0, "rails": 0}
	var now := [0.0]
	var on_shot := func(id: String, _w: String, _f: Vector3, _t: Vector3, info: Dictionary) -> void:
		if id == bot:
			out["shots"] += 1
			if info["charge"] >= 1.0: out["rails"] += 1
			if out["first"] < 0.0: out["first"] = now[0]
	var on_hit := func(victim: String, _a: String, _n: int, _z: String, _d: Vector3, _k: bool, _w: String) -> void:
		if victim == "me": out["hits"] += 1
	mm.shot_fired.connect(on_shot)
	mm.player_hit.connect(on_hit)
	if opts.get("smoke", false):
		mm.grenades.append({"id": 9000, "type": "smoke", "owner_id": "me", "pos": Vector3(0, 0.5, -dist * 0.5), "vel": Vector3.ZERO,
			"fuse": 0.0, "active": true, "remaining": 60.0, "radius": 5.5, "floor_hit": true})
	var seq := 0
	var yaws: Array[float] = []
	for i in roundi(seconds / T):
		now[0] = i * T
		var me: Dictionary = mm.combatants["me"]
		me["hp"] = opts.get("hp", 100)
		var inp := MoveInput.new()
		if opts.get("strafe", false):
			inp.right = 1.0 if int(now[0] / 0.9) % 2 == 0 else -1.0
			inp.sprint = true
		seq += 1
		inp.seq = seq
		mm.receive_inputs("me", [inp.to_array()])
		mm.step(T)
		# Bots think every other step, so the turn is measured over two
		yaws.append(mm.combatants[bot]["yaw"])
		if yaws.size() > 2:
			out["spin"] = maxf(out["spin"], absf(angle_difference(yaws[-3], yaws[-1])) / (2.0 * T))
	mm.shot_fired.disconnect(on_shot)
	mm.player_hit.disconnect(on_hit)
	mm.stop_match()
	return out

func _many(level: String, dist: float, seconds: float, opts: Dictionary, runs: int) -> Dictionary:
	var sum := {"shots": 0, "hits": 0, "first": 0.0, "spin": 0.0, "first_min": INF}
	for n in runs:
		var o := opts.duplicate()
		o["seed"] = 11 + n * 7
		var r := _duel(level, dist, seconds, o)
		sum["shots"] += r["shots"]
		sum["hits"] += r["hits"]
		sum["first"] += r["first"] / runs
		sum["spin"] = maxf(sum["spin"], r["spin"])
		sum["first_min"] = minf(sum["first_min"], r["first"])
	sum["rate"] = float(sum["hits"]) / maxf(1.0, sum["shots"])
	return sum

func test_bots_react_like_people_and_miss_like_people() -> void:
	var runs := 24 if full else 12
	var stand := {}
	var move := {}
	var far := {}
	for level in LEVELS:
		stand[level] = _many(level, 20.0, 12.0, {}, runs)
		move[level] = _many(level, 20.0, 12.0, {"strafe": true}, runs)
		far[level] = _many(level, 45.0, 12.0, {"strafe": true}, runs)
		note("%-6s first shot %.2f s (quickest %.2f); hits: standing at 20 m %d%%, sprinting sideways at 20 m %d%%, at 45 m %d%%" % [
			level, stand[level]["first"], stand[level]["first_min"], roundi(stand[level]["rate"] * 100), roundi(move[level]["rate"] * 100), roundi(far[level]["rate"] * 100)])
	# Seeing someone, aiming, scoping and firing takes a person most of a second; only elite is quicker
	ok(stand["easy"]["first_min"] > 1.2, "easy fired %.2f s after seeing the player" % stand["easy"]["first_min"])
	ok(stand["medium"]["first_min"] > 0.55, "medium fired %.2f s after seeing the player" % stand["medium"]["first_min"])
	ok(stand["hard"]["first_min"] > 0.4, "hard fired %.2f s after seeing the player" % stand["hard"]["first_min"])
	# Each level is better than the one below in every one of the three fights. The duels are seeded and there are some
	# 100 shots in each; over 470 it is 17, 33, 51, 85 % standing, 5, 17, 31, 82 %
	# sideways and 1, 8, 17, 49 % at 45 m
	for i in LEVELS.size() - 1:
		for fight: Array in [["standing", stand], ["moving", move], ["far", far]]:
			ok(fight[1][LEVELS[i]]["rate"] < fight[1][LEVELS[i + 1]]["rate"], "%s: %s (%d%%) hits more often than %s (%d%%)" % [fight[0],
				LEVELS[i + 1], roundi(fight[1][LEVELS[i + 1]]["rate"] * 100), LEVELS[i], roundi(fight[1][LEVELS[i]]["rate"] * 100)])
		ok(stand[LEVELS[i]]["first"] > stand[LEVELS[i + 1]]["first"], "%s shoots first before %s does" % [LEVELS[i], LEVELS[i + 1]])
	# Easy loses to someone new; medium is a fair fight
	ok(move["easy"]["rate"] < 0.2, "easy hits a sprinting player %d%% of the time" % roundi(move["easy"]["rate"] * 100))
	ok(move["medium"]["rate"] < 0.4, "medium hits a sprinting player %d%% of the time" % roundi(move["medium"]["rate"] * 100))
	ok(stand["easy"]["rate"] > 0.08, "easy still hits someone standing still now and then (%d%%)" % roundi(stand["easy"]["rate"] * 100))
	# Moving and distance both cost accuracy
	for level: String in ["easy", "medium", "hard"]:
		ok(move[level]["rate"] < stand[level]["rate"], "%s: a moving player is harder to hit than a standing one" % level)
		ok(far[level]["rate"] <= move[level]["rate"], "%s: and harder still at 45 m" % level)

func test_bots_handle_the_new_weapons() -> void:
	# A standing player whom no shot kills: each is fired at the pace its rounds and reloads allow, and mostly lands
	for w: Array in [["acor", 20.0, 11], ["brecha", 20.0, 10], ["virote", 40.0, 6], ["estalo", 12.0, 10], ["fagulha", 8.0, 14], ["fagulha", 30.0, 6]]:
		var r := _duel("elite", w[1], 12.0, {"weapon": w[0], "hp": 1000})
		note("%s at %.0f m: %d shots, %d hits, %d charged" % [w[0], w[1], r["shots"], r["hits"], r["rails"]])
		ok(r["shots"] >= w[2], "%s at %.0f m: %d shots in 12 s" % [w[0], w[1], r["shots"]])
		ok(r["hits"] * 2 > r["shots"], "%s at %.0f m: %d of %d shots hit" % [w[0], w[1], r["hits"], r["shots"]])
		if w[0] == "fagulha" and w[1] < 14.0:
			eq(r["rails"], 0, "the Fagulha is tapped up close")
		elif w[0] == "fagulha":
			ok(r["rails"] * 2 > r["shots"], "and charged at a distance: %d of %d" % [r["rails"], r["shots"]])
	eq(_duel("elite", 80.0, 6.0, {"weapon": "estalo"})["shots"], 0, "nobody fires a pistol past its range")

func test_no_bot_snaps_round() -> void:
	# A sprinting player six metres behind: heard, so the bot has to turn right round
	for level in LEVELS:
		var turn: float = BotBrain.SKILL[level]["turn"]
		var r := _many(level, 6.0, 6.0, {"behind": true, "strafe": true}, 3)
		ok(r["shots"] > 0, "%s never turned to a player sprinting behind it" % level)
		ok(r["spin"] <= turn * 1.02, "%s turned at %.1f rad/s (its hand allows %.1f)" % [level, r["spin"], turn])
		ok(r["first_min"] > PI * 0.6 / turn, "%s shot %.2f s in, before it could have turned" % [level, r["first_min"]])
		note("%-6s fastest turn %.1f rad/s, so right round takes %.2f s at the least; first shot %.2f s" % [level, r["spin"], PI / turn, r["first_min"]])

func test_bots_do_not_shoot_through_smoke() -> void:
	for level in LEVELS:
		var r := _duel(level, 24.0, 8.0, {"smoke": true, "strafe": true})
		eq(r["shots"], 0, "%s: shots at a player behind smoke" % level)

func test_bots_buy_two_throwables_and_land_them_where_they_mean_to() -> void:
	_setup("snd", {"fill_bots": true, "bot_difficulty": "hard"})
	_arena()
	mm.wind = Vector3.ZERO
	var id: String = mm.team_ids("attack")[0]
	var c: Dictionary = mm.combatants[id]
	var br: BotBrain = mm._priv[id]["brain"]
	var pieces := func(items: Array) -> int: return items.count("smoke") + items.count("flash") + items.count("molly")
	for team: String in ["attack", "defense"]:
		c["team"] = team
		for row: Array in [[800, 2], [3000, 2], [9000, 4]]: # money, at least so many throwables (one defender a round buys a kit first)
			br.index = 1
			c["primary_weapon"] = ""
			c["flashes"] = 0
			c["smokes"] = 0
			c["mollies"] = 0
			c["money"] = row[0]
			var items := br.choose_purchases(c)
			ok(pieces.call(items) >= row[1], "%s with %d: %s" % [team, row[0], items])
			for item: String in items:
				ok(mm._buy(c, item)["ok"], "%s with %d can pay for %s of %s" % [team, row[0], item, items])
	c["team"] = "attack"
	# Everyone else out of the way, the bot on open ground: where does each one end up?
	mm.phase = "live"
	mm.phase_timer = 60.0
	c["has_bomb"] = false # (standing on the arena's site it would plant)
	mm.bomb["status"] = "none"
	for other: String in mm.combatants.keys():
		if other != id:
			mm.combatants[other]["alive"] = false
	var worst := 0.0
	for type: String in ["flash", "smoke", "molly"]:
		for far: float in {"flash": [15.0, 20.0, 25.0], "smoke": [11.0, 16.0, 21.0], "molly": [11.0, 18.0, 25.0], }[type]:
			var landed := [Vector3.INF]
			var on_bang := func(_t: String, pos: Vector3, _r: float) -> void: landed[0] = pos
			mm.explosion.connect(on_bang)
			mm.grenades.clear()
			_place(id, Vector3(0, 0, 0))
			c[mm.NADE_KEYS[type]] = 1
			c["yaw"] = 2.5
			br.on_spawn()
			br._start_nade(type, Vector3(0, 0, -far))
			mm._priv[id]["last_input"] = null
			for i in 240:
				mm._bodies[id].vx = 0.0
				mm._bodies[id].vz = 0.0
				# (only this bot moves: the round must not end for lack of players)
				mm.tick += 1
				if i % 2 == 0:
					mm._priv[id]["last_input"] = br.compute(mm, c, mm._bodies[id], 1.0 / 30.0, false)
				else:
					mm._priv[id]["last_input"] = mm._priv[id]["last_input"].held_copy()
				mm._step_player(id, c, mm._bodies[id], mm._priv[id], mm._priv[id]["last_input"], T, false, true)
				mm._step_grenades(T)
				for g: Dictionary in mm.grenades:
					if g["active"] and landed[0] == Vector3.INF: landed[0] = g["pos"]
				if landed[0] != Vector3.INF:
					break
			mm.explosion.disconnect(on_bang)
			var miss: float = Vector2(landed[0].x, landed[0].z + far).length()
			worst = maxf(worst, miss)
			ok(miss < 6.5, "%s at %.0f m lands %.1f m off" % [type, far, miss])
			eq(int(c[mm.NADE_KEYS[type]]), 0, "%s thrown" % type)
	note("bots' throws at 11 to 25 m end at most %.1f m from the spot meant" % worst)
	var t0 := Time.get_ticks_usec()
	br._start_nade("smoke", Vector3(0, 0, -45))
	for i in br.ARCS:
		br._try_arc(mm, mm._bodies[id])
	note("one arc takes %.2f ms" % ((Time.get_ticks_usec() - t0) / 1000.0 / br.ARCS))
	eq(br.nade_pitch, INF, "a smoke at 45 m is out of reach, and is kept")
