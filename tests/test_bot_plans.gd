extends "res://tests/match_kit.gd"
## What the bots plan: that a match of twelve rounds is not the same round twelve times.

const SIDES: Array[String] = ["attack", "defense"]

func test_bots_vary_their_plans() -> void:
	# The choice alone, over hundreds of matches of twelve rounds with the winner drawn: whoever keeps losing, no match
	# may fall back on three plans, and none may be played half the time.
	seed(1)
	_setup("snd", {"fill_bots": true, "rounds_to_win": 13})
	var at: Array[String] = mm.team_ids("attack")
	var de: Array[String] = mm.team_ids("defense")
	for p: float in [0.05, 0.5, 0.95]:
		var few := {"attack": 0, "defense": 0}
		var most := {"attack": 0, "defense": 0}
		var after_loss := 0
		var total := {}
		for n in 200:
			mm.score_attack = 0
			mm.score_defense = 0
			var used := {"attack": {}, "defense": {}}
			var lost := {}
			for r in range(1, 13):
				mm.round_number = r
				BotBrain.plan_round(mm, at, de)
				var now: Dictionary = BotBrain.history[-1]
				for side in SIDES:
					used[side][now[side]] = int(used[side].get(now[side], 0)) + 1
					total[now[side]] = int(total.get(now[side], 0)) + 1
					if lost.get(side, "") == now[side]:
						after_loss += 1
				if randf() < p:
					mm.score_attack += 1
					lost = {"defense": now["defense"]}
				else:
					mm.score_defense += 1
					lost = {"attack": now["attack"]}
			for side in SIDES:
				few[side] += 1 if used[side].size() < 4 else 0
				most[side] = maxi(most[side], used[side].values().max())
		note("attack wins %d%%: under four plans in %d and %d of 200 matches, one plan at most %d and %d times in 12; %s" % [
			roundi(p * 100), few["attack"], few["defense"], most["attack"], most["defense"], str(total)])
		for side in SIDES:
			ok(few[side] <= 1, "%s fell back on three plans in %d of 200 matches" % [side, few[side]])
			ok(most[side] <= 6, "%s played one plan %d times in twelve rounds" % [side, most[side]])
		eq(after_loss, 0, "the plan that just lost is never repeated")

func test_bots_meet_in_different_places() -> void:
	# Rounds really played, each stopped once both sides have lost someone: where the first of each side fell. It ends
	# as soon as both sides have three areas (more rounds cannot take one away), after twelve rounds at the latest.
	seed(1)
	_setup("snd", {"fill_bots": true, "rounds_to_win": 13, "buy_time": 0.5})
	var first := {}   # round -> {side: area of that side's first death}
	var when := {}    # round -> seconds into the round when the first of either side fell
	var areas := {"attack": {}, "defense": {}}   # side -> the areas its first deaths were in
	var on_kill := func(e: Dictionary) -> void:
		var r: int = mm.round_number
		if not first.has(r):
			first[r] = {}
			when[r] = float(mm.config["round_time"]) - mm.phase_timer if mm.phase == "live" else -1.0
		var side: String = e["victim_team"]
		if not first[r].has(side):
			first[r][side] = str(mm.map.wp_id[mm.map.nearest_wp(mm.combatants[e["victim_id"]]["pos"])]).get_slice("_", 0)
			areas[side][first[r][side]] = true
	mm.kill_logged.connect(on_kill)
	var ticks := 0
	while (areas["attack"].size() < 3 or areas["defense"].size() < 3) and mm.round_number <= 12 and ticks < 60 * 150 * 12:
		_step()
		ticks += 1
		if mm.phase != "round_end" and first.get(mm.round_number, {}).size() == 2:
			mm._end_round(SIDES[mm.round_number % 2], "enough seen", 0)
		if mm.phase == "round_end":
			mm.phase_timer = minf(mm.phase_timer, 0.05)
	mm.kill_logged.disconnect(on_kill)
	for side in SIDES:
		ok(areas[side].size() >= 3, "%s first fell in at least three areas of the map within twelve rounds: %s" % [side, str(areas[side].keys())])
	var seq := PackedStringArray()
	for h: Dictionary in BotBrain.history:
		var r := int(h["round"])
		if first.has(r):
			seq.append("%s/%s@%s %.0fs %s" % [h["attack"], h["defense"], h["site"], when[r], "-".join(first[r].values())])
	note("%.0f s of play: %s" % [ticks * T, ", ".join(seq)])

func test_every_way_in_leads_to_its_site() -> void:
	# Each route of the plan is made of real waypoints, and the walk along it does not cross the site before its end
	var m := MapData.load_map("ribeira")
	for id: String in m.bot_plan["routes"]:
		for route: Array in m.bot_plan["routes"][id]:
			var brain := BotBrain.new("entry", 0)
			for w: String in route:
				ok(m.wp_index(w) >= 0, "route %s: no waypoint %s" % [str(route), w])
			brain._build_path(m, m.attack_spawns[0], m.wp_pos[m.wp_index(route[-1])], route, {})
			var early := ""
			for k in brain.path.size() - 1:
				if m.site_at(m.wp_pos[brain.path[k]]).get("id", "") == id:
					early = m.wp_id[brain.path[k]]
			ok(brain.path.size() > 3 and m.wp_id[brain.path[-1]] == route[-1], "route %s is walked to its end" % str(route))
			eq(early, "", "route %s goes round the site, not through it" % str(route))

func test_random_bot_names_are_unique_and_varied() -> void:
	var used: Array[String] = ["Marlow", "Quillon", "tessera"]
	var generated: Array[String] = []
	for i in 60:
		var name := MatchManager.random_bot_name(used)
		ok(name.length() >= 4 and name.length() <= 16, "bot name length ok: %s" % name)
		ok(not name.to_lower().contains("bot"), "no bot label in name: %s" % name)
		ok(not (name.to_lower() in used.map(func(u: String) -> String: return u.to_lower())), "unique name: %s" % name)
		used.append(name)
		generated.append(name)
	var unique := {}
	for n in generated:
		unique[n] = true
	eq(unique.size(), 60, "all 60 generated names are distinct")
	var old_set := MatchManager.BOT_NAMES
	var non_legacy: Array = generated.filter(func(n: String) -> bool: return not (n in old_set))
	eq(non_legacy.size(), 60, "all generated names come from the realistic pool (%d/60)" % non_legacy.size())
	var styled: Array = generated.filter(func(n: String) -> bool: return n == n.to_lower() or "_" in n or "." in n)
	ok(styled.size() >= 20, "realistic lowercase/underscore/dot style diversity (%d/60)" % styled.size())

func test_team_orders_direct_friendly_bots() -> void:
	_setup("snd", {"fill_bots": true, "buy_time": 10.0}, [["me", "attack"]])
	_to_live()
	mm.bomb["status"] = "carried"
	mm.bomb["carrier_id"] = "me"
	mm.combatants["me"]["has_bomb"] = true
	var mates: Array = mm.team_ids("attack").filter(func(id: String) -> bool: return id != "me")
	ok(mates.size() >= 2, "have friendly attack bots")
	var heard := []
	var on_order := func(s: String, t: String, o: String) -> void: heard.append([s, t, o])
	mm.team_order_issued.connect(on_order)
	ok(mm.issue_team_order("me", "go_b"), "issue go_b on attack")
	eq(BotBrain.atk_site, "B", "attack site switched to B")
	eq(heard[-1], ["me", "attack", "go_b"], "team_order_issued emitted")
	for id: String in mates:
		var br: BotBrain = mm._priv[id]["brain"]
		eq(br.team_order, "go_b", "%s follows go_b" % id)
	ok(mm.issue_team_order("me", "follow"), "issue follow")
	for id: String in mates:
		var br: BotBrain = mm._priv[id]["brain"]
		br._decide(mm, mm.combatants[id], T, false)
		ok(br.g_pos != Vector3.INF and br.g_pos.distance_to(mm.combatants["me"]["pos"]) < 8.0, "%s moves toward leader" % id)
	ok(mm.issue_team_order("me", "hold"), "issue hold")
	for id: String in mates:
		var br: BotBrain = mm._priv[id]["brain"]
		br._decide(mm, mm.combatants[id], T, false)
		ok(br.g_quiet and br.g_pos.distance_to(mm.combatants[id]["pos"]) < 1.0, "%s holds anchor quietly" % id)
	ok(mm.issue_team_order("me", "mid"), "issue mid on attack")
	for id: String in mates:
		var br: BotBrain = mm._priv[id]["brain"]
		br._decide(mm, mm.combatants[id], T, false)
		ok(br.g_pos != Vector3.INF, "%s picks a mid hold" % id)
	# Defense orders move def_key cleanly
	var def_id: String = mm.team_ids("defense")[0]
	mm.combatants[def_id]["is_bot"] = false
	ok(mm.issue_team_order(def_id, "go_a"), "issue go_a on defense")
	for id: String in mm.team_ids("defense"):
		var br: BotBrain = mm._priv[id]["brain"]
		eq(br.def_key, "A", "%s shifts defense to A" % id)
	ok(not mm.issue_team_order("me", "invalid"), "rejects invalid order")
	mm.team_order_issued.disconnect(on_order)

## Ribeira with the buying over and every idea in every head (elite).
func _ribeira(opts: Dictionary = {}) -> void:
	_setup("snd", {"fill_bots": true, "bot_difficulty": "elite", "buy_time": 0.5}.merged(opts, true))
	_to_live()

func _at(wp: String) -> Vector3:
	return mm.map.wp_pos[mm.map.wp_index(wp)]

func _brain(id: String) -> BotBrain:
	return mm._priv[id]["brain"]

func _think(id: String, seen: bool = false) -> BotBrain:
	var br := _brain(id)
	br._decide(mm, mm.combatants[id], T, seen)
	return br

## The bomb is down on the site's first plant spot, and nobody knows of anybody.
func _planted(site: String, fuse: float = 35.0) -> Vector3:
	var at: Vector3 = MapData._v(mm.map.bot_plan["plant"][site][0])
	mm.phase = "bomb_planted"
	for id: String in mm.combatants:
		mm.combatants[id]["has_bomb"] = false
		if _brain(id) != null:
			_brain(id).on_spawn()
	BotBrain.calls.clear()
	BotBrain.posts_at = Vector3.INF
	mm.bomb = {"status": "planted", "pos": at, "carrier_id": "", "site": site, "fuse": fuse, "fuse_total": 40.0, "defuse_progress": 0.0, "defuser_id": ""}
	return at

func test_defenders_look_into_the_corners_then_one_of_them_defuses() -> void:
	_ribeira()
	var de: Array[String] = mm.team_ids("defense")
	for site: String in ["A", "B"]:
		var at := _planted(site)
		for id in de:
			mm.combatants[id]["has_defuse_kit"] = id == de[3]
			_place(id, at + Vector3(1.2, 0, 0) if id == de[0] else at + Vector3(4, 0, 2.0 * de.find(id) - 4.0))
		var br := _think(de[0])
		ok(not br.g_interact and br.g_face != Vector3.INF and br.g_pos != Vector3.INF, "%s: time to spare and corners nobody has looked into: those first" % site)
		var corner := br.g_face
		ok(mm.map.clear_line(corner, at + Vector3(0, 0.7, 0), 1.0), "%s: it is a corner that sees the bomb" % site)
		# Two bots do not look into the same one
		ok(_think(de[1]).g_face.distance_to(corner) > 2.0, "%s: the next one takes another corner" % site)
		# All looked into: the one with the kit goes, the others watch from places of their own
		for p: Dictionary in BotBrain.posts:
			p["seen"] = 1
		var there: Array[Vector3] = []
		for id in de:
			br = _think(id)
			if id == de[3]:
				eq(br.g_pos, at, "%s: the one with the kit goes to the bomb" % site)
				continue
			ok(not br.g_interact and br.g_pos != at, "%s: the others leave it to them" % site)
			for other in there:
				ok(br.g_pos.distance_to(other) > 3.0, "%s: and watch from different places" % site)
			there.append(br.g_pos)
		# No time left, or nobody left: straight on to it
		mm.bomb["fuse"] = 6.0
		ok(_think(de[0]).g_interact, "%s: sticks to the defuse on a short fuse" % site)
		mm.bomb["fuse"] = 35.0
		for id: String in mm.team_ids("attack"):
			mm.combatants[id]["alive"] = false
		ok(_think(de[0]).g_interact, "%s: and at once when there is nobody left to come" % site)
		for id: String in mm.team_ids("attack"):
			mm.combatants[id]["alive"] = true
	# Too late for it: away from the blast, and the gun is kept for the next round. The attackers clear off too, once nobody can stop it
	for team: String in ["defense", "attack"]:
		var last := _planted("A", 3.0)
		var id: String = mm.team_ids(team)[0]
		_place(id, last + Vector3(3, 0, 0))
		ok(_think(id).g_pos.distance_to(last) > 17.5 and _brain(id).g_pos.distance_to(last) < 40.0, "%s with 3 s on the fuse: clear of the blast" % team)
		_brain(id).wits["save"] = false
		ok(_think(id).g_pos.distance_to(last) < 36.0, "%s without the idea stays" % team)
	# Somebody known to be there comes before the bomb
	var at := _planted("A")
	_place(de[0], at + Vector3(1.0, 0, 0))
	_brain(de[0]).last_known = at + Vector3(0, 0, 9)
	_brain(de[0]).last_known_t = 5.0
	var br := _think(de[0])
	ok(not br.g_interact and br.g_pos == at + Vector3(0, 0, 9), "an attacker known to be near is dealt with before the bomb")

func test_after_the_plant_each_watches_the_bomb_from_a_side_of_its_own() -> void:
	_ribeira()
	for site: String in ["A", "B"]:
		var at := _planted(site)
		var there: Array[Vector3] = []
		var far := {}
		var guns: Array[String] = ["brecha", "peregrine", "acor", "harrier", "kestrel"]
		for i in 5:
			var id: String = mm.team_ids("attack")[i]
			mm.give_weapon(id, guns[i])
			_place(id, at + Vector3(2, 0, 2))
			var br := _think(id)
			far[guns[i]] = br.g_pos.distance_to(at)
			ok(mm.map.clear_line(br.g_pos + Vector3(0, MoveSim.EYE_HEIGHT, 0), at + Vector3(0, 0.7, 0), 0.5), "%s: the %s sees the bomb from its place" % [site, guns[i]])
			ok(MoveSim.fits(mm.map, br.g_pos), "%s: and there is room to stand there" % site)
			for other in there:
				ok(br.g_pos.distance_to(other) >= 5.0, "%s: nobody stands on top of somebody else" % site)
			there.append(br.g_pos)
			eq(_think(id).g_pos, br.g_pos, "and it stays there")
		note("%s: metres from the bomb %s" % [site, str(far)])
		ok(far["brecha"] <= 13.0, "%s: the 870 Slug waits where it can reach (%.0f m)" % [site, far["brecha"]])
		ok(minf(far["peregrine"], far["harrier"]) > far["brecha"], "%s: the rifles further off" % site)

func test_a_defuse_that_is_heard_brings_one_out_and_a_fake_is_remembered() -> void:
	_ribeira()
	var at := _planted("A")
	var a: Array[String] = mm.team_ids("attack")
	var d: String = mm.team_ids("defense")[0]
	# None of them sees the bomb from where it is
	var hidden: Array[Vector3] = []
	for w: Vector3 in mm.map.wp_pos:
		if w.distance_to(at) < 40.0 and w.distance_to(at) > 9.0 and not mm.map.clear_line(w + Vector3(0, MoveSim.EYE_HEIGHT, 0), at + Vector3(0, 0.7, 0), 0.5):
			hidden.append(w)
	hidden.sort_custom(func(x: Vector3, y: Vector3) -> bool: return x.distance_to(at) < y.distance_to(at))
	for i in 3:
		_place(a[i], hidden[i * 4])
	for i in range(3, 5):
		mm.combatants[a[i]]["alive"] = false
	_place(d, at + Vector3(1, 0, 0))
	mm.bomb["defuser_id"] = d
	var out := func() -> Array: return range(3).filter(func(i: int) -> bool: return _think(a[i]).g_pos == at)
	mm.tick = 1000
	out.call()
	mm.tick += 6
	eq(out.call(), [0], "the nearest goes at once, the others listen")
	mm.tick += 150
	eq(out.call().size(), 3, "two and a half seconds of it is no fake: all of them")
	# Let go of twice: the third time they wait longer
	for i in 2:
		mm.bomb["defuser_id"] = ""
		out.call()
		mm.bomb["defuser_id"] = d
		out.call()
	eq(int(BotBrain.cue["fakes"]), 2, "both fakes counted")
	mm.tick += 6
	eq(out.call(), [0], "the nearest still looks")
	# An easy bot does not think of it: it runs at every one
	mm.config["bot_difficulty"] = "easy"
	for i in 3:
		_brain(a[i]).wits = {"fake": false}
	eq(out.call().size(), 3, "without the idea they all come running")

func test_bots_use_exo_boost_to_climb_and_chain() -> void:
	_setup("snd", {"fill_bots": true, "bot_difficulty": "hard"})
	_arena()
	_to_live()
	var id: String = mm.team_ids("attack")[0]
	var c: Dictionary = mm.combatants[id]
	var b: MoveBody = mm._bodies[id]
	var br: BotBrain = mm._priv[id]["brain"]
	_place(id, Vector3(0, 0, 0))
	b.boost = 100.0
	br.on_spawn()
	# Climb toward elevated waypoint 2.5 m up: must clear thrust_cut and burn exo thruster.
	var burned := false
	for i in 45:
		var inp := MoveInput.new()
		br._move_toward(inp, c, b, mm.map, Vector3(0, 2.5, -4.0), T, true)
		MoveSim.step(b, inp, mm.map, 1.0, false)
		c["pos"] = Vector3(b.px, b.py, b.pz)
		if b.was_thrusting:
			burned = true
	ok(burned and b.boost < 99.0 and b.py > 1.2, "bot burns exo thruster to reach high ground (burned=%s boost=%.1f y=%.2f)" % [burned, b.boost, b.py])
	# With somebody about a slide goes over into a hop, which is hard to hit; with nobody there it slides on, which is quicker
	for somebody: bool in [true, false]:
		_place(id, Vector3(0, 0, 0))
		b.boost = 100.0
		b.vx = 0.0
		b.vz = -8.0
		br.on_spawn()
		br.heard_t = 2.0 if somebody else 0.0
		br.trick = "slide"
		br.trick_t = 0.30
		var inp2 := MoveInput.new()
		inp2.forward = 1.0
		inp2.sprint = true
		br._tricks(mm, inp2, c, b, mm.map, Vector3(0, 0, -20.0), T)
		eq(br.trick, "boost_hop" if somebody else "slide", "slide, somebody about: %s" % somebody)
		eq(inp2.jump and inp2.jump_pressed, somebody, "and the jump key with it")

func test_economy_orders_control_bot_buying_and_resell() -> void:
	_setup("snd", {"fill_bots": true, "buy_time": 15.0}, [["me", "attack"]])
	var mates: Array = mm.team_ids("attack").filter(func(id: String) -> bool: return id != "me")
	ok(mates.size() >= 2, "have attack bots for economy orders")
	for id: String in mates:
		mm.combatants[id]["money"] = 4500
	# Issue tactical order first, confirm eco order keeps it intact
	ok(mm.issue_team_order("me", "go_a"), "issue tactical go_a")
	ok(mm.issue_team_order("me", "full_buy"), "issue full_buy during buy phase")
	eq(mm.team_orders["attack"]["order"], "go_a", "eco order does not overwrite tactical order")
	var spent_full := 0
	for id: String in mates:
		spent_full += 4500 - int(mm.combatants[id]["money"])
	ok(spent_full > 0, "full_buy makes bots spend their money")
	# Switching to ECO during buy phase makes bots resell round purchases and save everything
	ok(mm.issue_team_order("me", "eco"), "issue eco during buy phase")
	for id: String in mates:
		eq(int(mm.combatants[id]["money"]), 4500, "%s resells everything and saves on eco" % id)
	# HALF BUY keeps a $2000 cushion
	ok(mm.issue_team_order("me", "half_buy"), "issue half_buy during buy phase")
	for id: String in mates:
		ok(int(mm.combatants[id]["money"]) >= 2000, "%s keeps >= $2000 cushion on half_buy (left %d)" % [id, int(mm.combatants[id]["money"])])

func test_combat_exo_strafe_and_street_exo_cadence() -> void:
	_setup("snd", {"fill_bots": false, "bot_difficulty": "medium"}, [["a1", "attack"], ["d1", "defense"]])
	_arena()
	mm._priv["a1"]["brain"] = BotBrain.new("mid", 0)
	var br: BotBrain = mm._priv["a1"]["brain"]
	var c: Dictionary = mm.combatants["a1"]
	var b: MoveBody = mm.get_body("a1")
	_place("a1", Vector3(0, 0, 0))
	_place("d1", Vector3(0, 0, -18))
	c["yaw"] = 0.0
	b.boost = 100.0
	b.state = MoveBody.GROUNDED
	mm.give_weapon("a1", "peregrine")
	mm.phase = "live"
	br.enemy_id = "d1"
	br.enemy_dist = 18.0
	br.last_enemy_id = "d1"
	br.reaction_t = 0.0
	br.shot_t = 1.2 # (long enough to the next shot that it is bound to think of it)
	br.evade_cd = 0.0
	var burned := false
	for _i in 24:
		var inp := br.compute(mm, c, b, T, false)
		MoveSim.step(b, inp, mm.map, 1.0, false)
		c["pos"] = Vector3(b.px, b.py, b.pz)
		if b.boost < 99.0:
			burned = true
	ok(burned, "combat exo strafe actually burns jetpack boost without being wiped by trick='' (boost=%.1f)" % b.boost)
	# Street-leg exo cadence triggers on a 6 m clear stretch
	var triggered := false
	for _trial in 20:
		br.on_spawn()
		br.trick_cd = 0.0
		_place("a1", Vector3(0, 0, 0))
		c["yaw"] = 0.0
		b.boost = 100.0
		b.state = MoveBody.GROUNDED
		b.vx = 0.0
		b.vz = -7.0
		var inp2 := MoveInput.new()
		inp2.sprint = true
		br._tricks(mm, inp2, c, b, mm.map, Vector3(0, 0, -6.0), T)
		if br.trick != "":
			triggered = true
			break
	ok(triggered, "medium bot triggers exo movement on 6 m street stretches")

func test_the_two_nearest_trade_a_team_mates_death() -> void:
	_ribeira()
	var a: Array[String] = mm.team_ids("attack")
	var d: String = mm.team_ids("defense")[0]
	mm.bomb["carrier_id"] = a[4]
	for id in a:
		mm.combatants[id]["has_bomb"] = id == a[4]
		_brain(id).stage = Vector3.INF
	_place(d, Vector3(-37, 0, 30))
	for i in 5:
		_place(a[i], Vector3(-37, 0, [38.0, 41.0, 44.0, 47.0, 200.0][i]))
	mm.combatants[a[0]]["alive"] = false
	BotBrain.note_death(mm, a[0], d, mm.combatants[d]["pos"])
	for i in [1, 2]:
		var br := _think(a[i])
		eq(br.g_pos, mm.combatants[d]["pos"], "one of the two nearest swings on the shooter")
		ok(br.g_face.distance_to(mm.combatants[d]["pos"]) < 2.0, "looking at where the shot came from")
		ok(br.heard_t > 0.0 and br.alert > 0.0, "and expects somebody there")
	ok(_think(a[3]).g_pos != mm.combatants[d]["pos"], "the third holds the plan")
	ok(_brain(a[3]).heard == mm.combatants[d]["pos"], "but knows where it came from")
	ok(_brain(a[4]).trade_t <= 0.0, "nobody comes from the other end of the map")
	mm.combatants[a[1]]["has_bomb"] = true
	ok(_think(a[1]).g_pos != mm.combatants[d]["pos"], "and never the one with the bomb")
	_brain(a[2]).trade_t = 0.0
	ok(_think(a[2]).g_pos != mm.combatants[d]["pos"], "a few seconds later the plan goes on")

func test_places_go_to_the_gun_they_suit() -> void:
	_ribeira()
	var a: Array[String] = mm.team_ids("attack")
	var de: Array[String] = mm.team_ids("defense")
	var guns: Array[String] = ["peregrine", "harrier", "brecha", "kestrel", "acor"]
	for i in 5:
		mm.give_weapon(a[i], guns[i])
		mm.give_weapon(de[i], guns[i])
		mm.combatants[a[i]]["has_bomb"] = i == 3
	for n in 12:
		BotBrain.plan_round(mm, a, de)
		var ways := func() -> Array: return a.map(func(id: String) -> String: return str(_brain(id).route))
		var before: Array = ways.call()
		BotBrain._settle(mm, "attack")
		BotBrain._settle(mm, "defense")
		var after: Array = ways.call()
		before.sort()
		after.sort()
		eq(after, before, "the same ways in, only shared out differently")
		var far := a.map(func(id: String) -> float:
			var b := _brain(id)
			return BotBrain._range_of(mm, "attack", "", {"ledge": b.ledge, "lurk": b.lurk, "job": b.job, "route": b.route}))
		ok(far[2] <= far[4] and far[4] <= minf(far[0], far[1]), "the 870 Slug, then the 1894 Ranger, have the closest work of the side (%s): %s" % [BotBrain.atk_plan, str(far)])
		ok(_brain(a[2]).job not in ["long", "lurk"], "and go in with the first")
		ok(_brain(a[0]).job in ["long", "lurk"] and _brain(a[1]).job in ["long", "lurk"], "the AWX-338 and the M95 .50 take the long angles")
		ok(_brain(a[3]).job not in ["long", "lurk"], "the bomb does not hang back")
		ok(_brain(de[2]).ledge.is_empty() and _brain(de[4]).ledge.is_empty(), "nobody sits on a roof with a gun that has to get close")
		for x in 5:
			for y in 5:
				var bx := _brain(de[x])
				var by := _brain(de[y])
				var area := bx.def_key if bx.def_key != "" else bx.role
				if x == y or area != (by.def_key if by.def_key != "" else by.role) or bx.slot == by.slot:
					continue
				if guns[x] == "brecha" and guns[y] in ["peregrine", "harrier", "kestrel"] and by.ledge.is_empty():
					ok(BotBrain._range_of(mm, "defense", area, {"ledge": {}, "slot": bx.slot}) <= BotBrain._range_of(mm, "defense", area, {"ledge": {}, "slot": by.slot}),
						"in one area the rifle has the corner with the longer view")

func test_every_spot_of_the_map_file_can_be_stood_on_and_looks_somewhere() -> void:
	# What was built since the spots were written down stands on some of them
	var m := MapData.load_map("ribeira")
	var moved := 0
	for list: Array in m.bot_plan["holds"].values() + m.bot_plan["postPlant"].values() + [m.bot_plan["lurk"]]:
		for s: Dictionary in list:
			var f := BotBrain._fit(m, s)
			var was := MapData._v(s["pos"])
			ok(MoveSim.fits(m, f["pos"]), "%s: there is room to stand" % str(was))
			ok(f["pos"].distance_to(was) < 2.5, "%s: still the same spot" % str(was))
			moved += 1 if f["pos"] != was else 0
			var high := BotBrain._view(m, f["pos"], f["look"], MoveSim.EYE_HEIGHT)
			ok(float(f["view"]) >= minf(8.0, high), "%s: looks %.0f m, not into its own cover" % [str(was), f["view"]])
	note("%d spots stood in something and were moved" % moved)

func test_orders_of_the_wheel_are_carried_out() -> void:
	_setup("snd", {"fill_bots": true, "bot_difficulty": "elite", "buy_time": 0.5}, [["me", "attack"], ["you", "defense"]])
	_to_live()
	var mates := func(team: String) -> Array: return mm.team_ids(team).filter(func(id: String) -> bool: return mm.combatants[id]["is_bot"])
	mm.bomb["status"] = "carried"
	var carry := func(who: String) -> void:
		mm.bomb["carrier_id"] = who
		for id: String in mm.combatants:
			mm.combatants[id]["has_bomb"] = id == who
	carry.call("me")
	for site: String in ["A", "B"]:
		ok(mm.issue_team_order("me", "go_" + site.to_lower()), "attack: go %s" % site)
		eq(mm.attack_target_site, site, "the side's target is %s" % site)
		for id: String in mates.call("attack"):
			ok(_brain(id).route in mm.map.bot_plan["routes"][site], "%s takes a way into %s" % [id, site])
			var goal := _think(id).g_pos
			ok(goal.distance_to(mm.map.site(site)["center"]) < 36.0, "%s goes to %s" % [id, site])
		ok(mm.issue_team_order("you", "go_" + site.to_lower()), "defence: go %s" % site)
		for id: String in mates.call("defense"):
			ok(_think(id).g_pos.distance_to(mm.map.site(site)["center"]) < 40.0, "%s defends %s" % [id, site])
	# mid, follow and hold, on both sides
	for who: Array in [["me", "attack"], ["you", "defense"]]:
		var bots: Array = mates.call(who[1])
		ok(mm.issue_team_order(who[0], "mid"), "%s: mid" % who[1])
		for id: String in bots:
			var goal := _think(id).g_pos
			ok(mm.map.bot_plan["holds"]["mid"].any(func(s: Dictionary) -> bool: return BotBrain._fit(mm.map, s)["pos"] == goal), "%s holds a corner of mid" % id)
		ok(mm.issue_team_order(who[0], "follow"), "%s: follow" % who[1])
		for id: String in bots:
			ok(_think(id).g_pos.distance_to(mm.combatants[who[0]]["pos"]) < 8.0 or _brain(id).g_pos == mm.combatants[id]["pos"], "%s stays with the player" % id)
		ok(mm.issue_team_order(who[0], "hold"), "%s: hold" % who[1])
		for id: String in bots:
			ok(_think(id).g_quiet and _brain(id).g_pos.distance_to(mm.combatants[id]["pos"]) < 1.0, "%s stays where it is" % id)
	# With the bomb in a bot's hands an order to wait lasts until the clock says now or never. In a person's it is up to them
	var bot: String = mates.call("attack")[0]
	mm.phase_timer = 30.0
	carry.call("me")
	ok(_think(bot).g_quiet and _brain(bot).team_order == "hold", "a person has the bomb: they go on waiting")
	carry.call(bot)
	mm.phase_timer = 60.0
	eq(_think(bot).team_order, "hold", "a bot has it, and there is time: they go on waiting")
	mm.phase_timer = 30.0
	ok(_think(bot).g_pos.distance_to(mm.map.site(BotBrain.atk_site)["center"]) < 12.0, "and with the clock running out it goes and plants")
	# With the bomb down: an order from before the plant has run its course, one given since is kept while there is time
	var at := _planted("A")
	_brain(bot).team_order = "hold"
	mm.tick += 60 * 10
	ok(_think(bot).g_pos.distance_to(at) < 36.0 and not _brain(bot).g_quiet, "an old order to hold does not keep them from the bomb")
	for who: Array in [["me", "attack"], ["you", "defense"]]:
		mm.bomb["fuse"] = 33.0
		var one: String = mates.call(who[1])[0]
		_place(one, at + Vector3(0, 0, 14))
		_place(who[0], at + Vector3(0, 0, 18))
		mm.issue_team_order(who[0], "hold")
		ok(_think(one).g_quiet and _brain(one).g_pos.distance_to(mm.combatants[one]["pos"]) < 1.0, "%s: a new one does" % who[1])
		mm.issue_team_order(who[0], "follow")
		ok(_think(one).g_pos.distance_to(mm.combatants[who[0]]["pos"]) < 8.0, "%s: and they still follow" % who[1])
	mm.issue_team_order("you", "hold")
	mm.bomb["fuse"] = 9.0
	eq(_think(mates.call("defense")[0]).g_pos, at, "the defenders stop waiting when there is only just time to defuse")
	# Money: nothing, half and all of it (what each of them buys is in the test above)
	mm.phase = "buy"
	var spent := {}
	for order: String in ["eco", "half_buy", "full_buy"]:
		mm.issue_team_order("me", "eco") # (whatever they had goes back)
		for id: String in mates.call("attack"):
			mm.combatants[id]["money"] = 6000
		ok(mm.issue_team_order("me", order), order)
		spent[order] = 0
		for id: String in mates.call("attack"):
			spent[order] += 6000 - int(mm.combatants[id]["money"])
	eq(spent["eco"], 0, "eco buys nothing")
	ok(spent["half_buy"] > 0 and spent["half_buy"] < spent["full_buy"], "half a buy costs %d, a full one %d" % [spent["half_buy"], spent["full_buy"]])

func test_a_smoke_goes_between_them_and_the_street_they_cross() -> void:
	_ribeira()
	var id: String = mm.team_ids("attack")[0]
	var br := _brain(id)
	var c: Dictionary = mm.combatants[id]
	c["has_bomb"] = false
	var seen := {}
	for site: String in ["A", "B"]:
		for way: Array in mm.map.bot_plan["routes"][site]:
			br.on_spawn()
			mm.grenades.clear()
			c["smokes"] = 1
			br._nav(mm.map, mm.map.attack_spawns[0], mm.map.site(site)["center"], way)
			ok(not br._cross_smoke(mm, c, mm.map.attack_spawns[0]), "too far off yet")
			if br.cross == Vector3.INF:
				continue
			# Twelve metres before the crossing
			var at := br.cross_at
			_place(id, at + Vector3(0, 0, 12))
			ok(br._cross_smoke(mm, c, at + Vector3(0, 0, 12)), "%s: a smoke for the crossing" % str(way))
			eq(br.nade_type, "smoke", "a smoke")
			var line: Dictionary = mm.map.sightlines.filter(func(l: Dictionary) -> bool: return BotBrain._to_line(at, l["a"], l["b"]) < 4.0)[0]
			seen[line["name"]] = true
			mm.grenades.append({"id": 1, "type": "smoke", "owner": id, "team": "attack", "pos": br.nade_target, "vel": Vector3.ZERO, "active": true, "remaining": 9.0, "radius": 4.8, "resting": true})
			var end: Vector3 = line["a"] if line["a"].z < line["b"].z else line["b"]
			ok(mm.smoke_blocks(end + Vector3(0, 1.5, 0), at + Vector3(0, 1.4, 0)), "%s: nobody at the far end of %s sees them cross" % [str(way), line["name"]])
			ok(not br._cross_smoke(mm, c, at + Vector3(0, 0, 12)), "and one is enough")
	ok(seen.size() >= 3, "streets shut: %s" % str(seen.keys()))

func test_nothing_is_thrown_into_their_own_faces_or_at_their_own_feet() -> void:
	_setup("snd", {"fill_bots": false, "bot_difficulty": "elite"}, [["a1", "attack"], ["a2", "attack"], ["d1", "defense"]])
	_arena()
	mm.phase = "live"
	mm._priv["a1"]["brain"] = BotBrain.new("mid", 0)
	var br := _brain("a1")
	var c: Dictionary = mm.combatants["a1"]
	for k: String in ["smokes", "flashes", "mollies"]:
		c[k] = 2
	c["has_bomb"] = false # (it would plant)
	_place("a1", Vector3.ZERO)
	_place("a2", Vector3(2, 0, -8))
	_place("d1", Vector3(0, 0, -100)) # (too far off to be seen)
	var at := Vector3(0, 1.4, -15)
	var tries := func(type: String, where: Vector3) -> bool:
		br.nade_type = ""
		return br._throw(mm, c, type, where)
	mm.combatants["a2"]["yaw"] = 0.0   # looking that way
	ok(not tries.call("flash", at), "no flash in front of a team-mate's eyes")
	mm.combatants["a2"]["yaw"] = PI    # looking away
	ok(tries.call("flash", at), "one behind their back is fine")
	ok(not tries.call("molly", Vector3(2, 0, -10)), "no fire at a team-mate's feet")
	ok(not tries.call("molly", Vector3(0, 0, -6)), "nor at its own")
	ok(tries.call("molly", Vector3(0, 0, -16)), "but at a safe distance")
	ok(not tries.call("smoke", Vector3(0, 0, -40)), "and nothing it cannot reach")
	# Its own side's flash goes off eight metres in front of it: it has turned away by then. One without the idea has not
	var blind := {}
	for idea: bool in [true, false]:
		_place("a1", Vector3.ZERO)
		br.on_spawn()
		br.wits["turn away"] = idea
		br.scan_yaw = 0.0   # (nothing else to look at)
		br.scan_yaw_t = 9.0
		c["yaw"] = 0.0
		c["flash_blind"] = 0.0
		mm.grenades.clear()
		mm.grenades.append({"id": 1, "type": "flash", "owner": "a2", "team": "attack", "pos": Vector3(0, 1.6, -8), "vel": Vector3.ZERO, "resting": true, "remaining": 0.6, "active": false, "radius": 0.0})
		for i in 20:
			var inp := br.compute(mm, c, mm.get_body("a1"), 1.0 / 30.0, false)
			c["yaw"] = inp.yaw
			mm.grenades[0]["remaining"] -= 1.0 / 30.0
			if mm.grenades[0]["remaining"] <= 0.0:
				break
		mm._detonate_grenade(mm.grenades[0])
		blind[idea] = c["flash_blind"]
	ok(blind[true] < 0.25 and blind[false] > 0.5, "turned away %.2f blind, otherwise %.2f" % [blind[true], blind[false]])
	# Fire: a team-mate's does not burn, the enemy's does
	for who: Array in [["a2", false], ["d1", true], ["a1", true]]:
		mm.grenades.clear()
		mm.grenades.append({"id": 1, "type": "molly", "owner": who[0], "pos": Vector3.ZERO, "active": true, "remaining": 5.0})
		mm.fires = {1: {"cells": PackedVector3Array([Vector3.ZERO]), "remaining": 5.0}}
		eq(br._burns(mm, c, Vector3.ZERO), who[1], "%s's fire" % who[0])
	var out := br._out_of_fire(mm, Vector3.ZERO)
	ok(not mm.in_fire(out) and out.length() < 3.0, "and the way out of it is short")
	mm.fires.clear()
	mm.grenades.clear()

func test_nobody_stays_in_the_fire() -> void:
	# Places with something thin, low or head-high beside them, where a way out that looked open was not
	_setup("snd", {"fill_bots": false}, [["a1", "attack"]])
	mm._priv["a1"]["brain"] = BotBrain.new("mid", 0)
	var br := _brain("a1")
	var m: MapData = mm.map
	for spot: Array in [["pad_s_fora", Vector3(-41.15, 0, 24.94)], ["arc_m", Vector3(-31.5, 0, 22.51)], ["beco_e_n", Vector3(34.43, 0, 20.87)],
			["tras_w", Vector3(-13.55, 3.2, -24.99)], ["arm_e", Vector3(28.51, 0, 37.76)], ["cafe_w", Vector3(-19.92, 3.2, -5.15)]]:
		var cells := PackedVector3Array([_at(spot[0])])
		for k in 24:
			cells.append(cells[0] + Vector3(cos(TAU * k / 8.0), 0, sin(TAU * k / 8.0)) * (0.8 + 0.7 * (k / 8)))
		mm.fires = {1: {"cells": cells, "remaining": 9.0}}
		var b := MoveBody.new()
		for n in 4:
			b.reset(spot[1] + Vector3(0, 0.02, 0))
			br.on_spawn()
			br.rng.seed = n
			var t := 0
			while mm.in_fire(b.pos()) and t < 120:
				var inp := MoveInput.new()
				inp.yaw = PI * n / 2.0
				br._step_to(inp, b.pos(), br._out_of_fire(mm, b.pos()))
				inp.sprint = true
				MoveSim.step(b, inp, m, 1.0, false)
				t += 1
			ok(t < 80, "%s: out of it after %.1f seconds" % [spot[0], t * T])
	mm.fires.clear()

func test_nobody_walks_into_the_fire() -> void:
	# A bottle breaks six metres ahead of whoever is first on the way in, four times a round. The fire creeps out from there for
	# half a second: they stop short of where it ends, not of where it burns now.
	var lost := [0]
	var hopping: Array[String] = [] # (in the middle of a hop or a slide as it breaks: they come down where they come down)
	var burnt := func(v: String, _a: String, n: int, _z: String, _d: Vector3, _k: bool, w: String) -> void:
		lost[0] += n if w == "molly" and not hopping.has(v) else 0
	mm.player_hit.connect(burnt)
	var lit := 0
	for n in 12:
		seed(n)
		_ribeira()
		for c: Dictionary in mm.combatants.values():
			c["mollies"] = 0
		_run(1.2)
		for k in 4:
			mm.fires.clear()
			mm.grenades.clear()
			var ahead := Vector3.INF
			var most := 0.0
			for id: String in mm.team_ids("attack"):
				var there := _on_the_way(_brain(id), mm.combatants[id]["pos"], 6.0)
				# (in front of all of them, so it lands on nobody)
				var near: float = mm.team_ids("attack").map(func(o: String) -> float: return there.distance_to(mm.combatants[o]["pos"])).min()
				if there != Vector3.INF and near > most:
					most = near
					ahead = there
			hopping.clear()
			if most > 4.5:
				lit += 1
				for id: String in mm.combatants:
					if not mm.get_body(id).on_ground() or mm.get_body(id).slide_timer > 0.0:
						hopping.append(id)
				var g := {"id": 9000 + lit, "type": "molly", "owner": mm.team_ids("defense")[0], "team": "defense", "pos": ahead + Vector3(0, 0.2, 0),
					"vel": Vector3.ZERO, "resting": false, "remaining": 0.0, "active": false, "radius": 0.0}
				mm.grenades.append(g)
				mm._detonate_grenade(g)
			_run(1.7)
	mm.player_hit.disconnect(burnt)
	ok(lit >= 30, "%d fires lit" % lit)
	ok(lost[0] < lit * 0.5, "%d health lost to %d of them" % [lost[0], lit])
	note("%d health lost to %d fires" % [lost[0], lit])

## The point so many metres further along its way.
func _on_the_way(br: BotBrain, pos: Vector3, far: float) -> Vector3:
	for i in range(br.path_i, br.path.size()):
		var w: Vector3 = mm.map.wp_pos[br.path[i]]
		if pos.distance_to(w) >= far:
			return pos.move_toward(w, far)
		far -= pos.distance_to(w)
		pos = w
	return Vector3.INF

func test_the_gun_is_made_ready_behind_a_corner() -> void:
	_setup("snd", {"fill_bots": false, "bot_difficulty": "elite"}, [["a1", "attack"], ["d1", "defense"]])
	var m := _arena()
	m.add_box(Vector3(1.6, 0, -2), Vector3(5, 3, -1), false, "cover")
	mm._priv["a1"]["brain"] = BotBrain.new("mid", 0)
	var br := _brain("a1")
	var c: Dictionary = mm.combatants["a1"]
	var b: MoveBody = mm.get_body("a1")
	mm.give_weapon("a1", "harrier")
	mm.phase = "live"
	c["has_bomb"] = false # (it would plant)
	var foe := Vector3(0, 0, -25)
	var hid := 0
	var back := 0
	for n in 8:
		_place("a1", Vector3.ZERO)
		_place("d1", foe)
		br.on_spawn()
		br.rng.seed = n
		b.boost = 0.0   # (no dodge: it is the corner that is being tried)
		c["yaw"] = 0.0
		br.enemy_id = "d1"
		br.last_enemy_id = "d1"
		br.shot_t = 1.8     # it has just fired: the M95 .50 takes 1.7 s to the next round
		var seen_at: Array[float] = []
		for i in 150:
			var inp := br.compute(mm, c, b, T, false)
			b.boost = 0.0
			MoveSim.step(b, inp, m, 1.0, false)
			c["pos"] = Vector3(b.px, b.py, b.pz)
			c["yaw"] = inp.yaw
			if m.clear_line(foe + Vector3(0, 1.45, 0), c["pos"] + Vector3(0, 1.4, 0), 0.1):
				seen_at.append(i * T)
		if not seen_at.any(func(t: float) -> bool: return t > 0.9 and t < 1.4):
			hid += 1
		if seen_at.any(func(t: float) -> bool: return t > 1.5):
			back += 1
	ok(hid >= 7, "out of sight while the bolt works in %d of 8" % hid)
	ok(back >= 7, "and out again for the next shot in %d of 8" % back)

## A long street with a hole across it, a wall to run along beside it, and the far side out of reach of a jump.
class Street extends MapData:
	var pit := false
	func in_kill_zone(feet: Vector3) -> bool:
		return pit and feet.z < -6.0 and feet.z > -20.0

func test_no_trick_ends_in_a_hole() -> void:
	_setup("snd", {"fill_bots": false, "bot_difficulty": "elite"}, [["a1", "attack"]])
	mm._priv["a1"]["brain"] = BotBrain.new("mid", 0)
	var br := _brain("a1")
	var c: Dictionary = mm.combatants["a1"]
	var b: MoveBody = mm.get_body("a1")
	mm.phase = "live"
	var done := {}
	for kind: String in ["street", "hole", "pit"]:
		var m := Street.new()
		m.bmin = Vector3(-60, -30, -80)
		m.bmax = Vector3(60, 40, 60)
		m.pit = kind == "pit"
		m.add_box(Vector3(-4, -1, -6), Vector3(4, 0, 40), false, "near")
		m.add_box(Vector3(-4, -1, -80), Vector3(4, 0, -20), false, "far")
		if kind != "hole":
			m.add_box(Vector3(-4, -1, -20), Vector3(4, 0, -6), false, "middle") # solid, and deadly in "pit"
		m.add_box(Vector3(3, 0, -80), Vector3(4, 6, 40), true, "wall")
		mm.map = m
		done[kind] = {}
		var lost := 0
		for n in 40:
			_place("a1", Vector3(0.5, 0, 30.0 - 0.2 * n))
			br.on_spawn()
			br.rng.seed = n
			br.trick_cd = 0.0
			b.boost = 100.0
			var jump_was := false
			for i in 60 * 6:
				var inp := MoveInput.new()
				var goal := Vector3(0, 0, -5.0 if kind != "street" else -60.0)
				if absf(b.pz - goal.z) < 0.8 and b.on_ground():
					break
				br._move_toward(inp, c, b, m, goal, T, true)
				br._tricks(mm, inp, c, b, m, goal, T)
				inp.jump_pressed = inp.jump and not jump_was
				jump_was = inp.jump
				if br.trick != "":
					done[kind][br.trick] = int(done[kind].get(br.trick, 0)) + 1
				if b.wallrunning():
					done[kind]["on the wall"] = int(done[kind].get("on the wall", 0)) + 1
				MoveSim.step(b, inp, m, 1.0, false)
				c["pos"] = Vector3(b.px, b.py, b.pz)
				c["yaw"] = inp.yaw
				if b.py < -0.5 or (b.on_ground() and m.in_kill_zone(c["pos"])):
					lost += 1
					break
		eq(lost, 0, "%s: %d of 40 runs ended in it" % [kind, lost])
	note("ticks of each trick: %s" % str(done))
	for t: String in ["on the wall", "wallrun", "boost_hop", "slide"]:
		ok(done["street"].get(t, 0) > 0, "on a street without a hole they do use %s" % t)
		ok(done["hole"].get(t, 0) > 0 or t == "slide", "and far enough from the hole too (%s)" % t)

## One bot's walk from waypoint to waypoint, with the tricks or without: seconds it took (INF: never got there), seconds it stood
## still, wall-jumps, metres of the way.
func _walk(m: MapData, from: String, to: String, tricks: bool = false) -> Dictionary:
	const DT := 1.0 / 30.0
	var goal := m.wp_pos[m.wp_index(to)]
	var route := m.find_path(m.wp_index(from), m.wp_index(to))
	var out := {"sec": INF, "still": 0.0, "kicks": 0, "far": 0.0}
	for k in range(1, route.size()):
		out["far"] += m.wp_pos[route[k - 1]].distance_to(m.wp_pos[route[k]])
	var br := BotBrain.new("entry", 0)
	br.on_spawn()
	br.rng.seed = 7
	br.g_pos = goal
	var b := MoveBody.new()
	b.reset(m.wp_pos[m.wp_index(from)] + Vector3(0, 0.02, 0))
	var c := {"pos": b.pos(), "yaw": randf() * TAU, "pitch": 0.0}
	var was := b.pos()
	for t in int((out["far"] / 4.0 + 6.0) / DT):
		var on: Vector3 = br._nav(m, c["pos"], goal, [])
		if on == Vector3.INF:
			out["sec"] = t * DT
			break
		var inp := MoveInput.new()
		br._check_stuck(c, m, on, DT)
		br._move_toward(inp, c, b, m, on, DT, BotBrain._xz(goal, c["pos"]) > 6.0)
		if tricks:
			br._tricks(mm, inp, c, b, m, on, DT)
		for i in 2:
			var on_wall := b.wallrunning()
			MoveSim.step(b, inp if i == 0 else inp.held_copy(), m, 1.0, false)
			out["kicks"] += 1 if on_wall and not b.wallrunning() and b.vy > 4.0 else 0
		c = {"pos": b.pos(), "yaw": inp.yaw, "pitch": inp.pitch}
		if t % 15 == 14:
			out["still"] += 0.5 if BotBrain._xz(was, b.pos()) < 0.4 else 0.0
			was = b.pos()
	return out

func _ways(m: MapData, n: int) -> Array:
	return range(n).map(func(_i: int) -> Array: return [m.wp_id[randi() % m.wp_id.size()], m.wp_id[randi() % m.wp_id.size()]])

func test_bots_get_everywhere_and_hang_on_nothing() -> void:
	# First the ways they used to get lost on (the foot of a stair, a stair come to at a run, a door post, the tram), then
	# some drawn from every map: each arrives, and none stands against anything for long.
	seed(3)
	for id: String in ["ribeira", "freight", "sandgate"]:
		var m := MapData.load_map(id)
		var ways := _ways(m, 20)
		if id == "ribeira":
			ways = [["bilh_n", "est_galeria"], ["posto_nw", "ponte_e"], ["trav_w", "cafe_telhado_n"], ["beco_x", "beco_w"], ["beco_n", "beco_w"], ["est_escada_m", "bilh_n"]] + ways
		var still := 0.0
		var all := 0.0
		for way: Array in ways:
			var r := _walk(m, way[0], way[1])
			ok(r["sec"] < INF, "%s: from %s to %s" % [id, way[0], way[1]])
			still += r["still"]
			all += minf(r["sec"], 60.0)
		ok(still < 0.005 * all, "%s: %.1f of %.0f seconds stood against something" % [id, still, all])
		note("%s: %d walks, %.0f seconds, %.1f of them stood still" % [id, ways.size(), all, still])

func test_every_ledge_is_climbed() -> void:
	# From below it with next to nothing in the tank: a moment for that to fill, then up there in one go or two
	var m := MapData.load_map("ribeira")
	eq(m.ledges.size(), 10, "ledges")
	for l: Dictionary in m.ledges:
		var br := BotBrain.new("entry", 0)
		br.on_spawn()
		br.rng.seed = 1
		br.ledge = l
		var b := MoveBody.new()
		b.reset(l["from"] + Vector3(0, 0.02, 0))
		b.boost = 5.0
		var c := {"pos": b.pos(), "yaw": 0.0, "pitch": 0.0}
		var t := 0
		while t < 180:
			var to: Vector3 = br._nav_ledge(m, c["pos"])
			if to == Vector3.INF:
				break
			var inp := MoveInput.new()
			br._move_toward(inp, c, b, m, to, T * 2.0, true)
			for i in 2:
				MoveSim.step(b, inp if i == 0 else inp.held_copy(), m, 1.0, false)
			c = {"pos": b.pos(), "yaw": inp.yaw, "pitch": inp.pitch}
			t += 1
		ok(BotBrain._xz(b.pos(), l["pos"]) < 1.0 and b.py > l["pos"].y - 0.6, "%s after %.1f seconds" % [l["name"], t * T * 2.0])

func test_tricks_get_there_sooner() -> void:
	# A slide or a jump off a wall that ends past a corner has to be walked back: they used to cost a sixth of the way
	_setup("ffa", {"fill_bots": false, "bot_difficulty": "elite"}, [["me", "ffa"]])
	for id: String in ["ribeira", "freight", "sandgate"]:
		var m := MapData.load_map(id)
		seed(5)
		var speed := {}
		var kicks := 0
		var ways := _ways(m, 36).filter(func(w: Array) -> bool: return m.find_path(m.wp_index(w[0]), m.wp_index(w[1])).size() > 4)
		for tricks: bool in [false, true]:
			var far := 0.0
			var sec := 0.0
			for way: Array in ways:
				var r := _walk(m, way[0], way[1], tricks)
				ok(r["sec"] < INF, "%s, tricks %s: from %s to %s" % [id, tricks, way[0], way[1]])
				far += r["far"]
				sec += minf(r["sec"], 60.0)
				kicks += r["kicks"]
			speed[tricks] = far / sec
		ok(speed[true] > speed[false] * 0.99, "%s: %.2f m/s with the tricks, %.2f without" % [id, speed[true], speed[false]])
		ok(kicks > 0 or id == "sandgate", "%s: and there are jumps off walls among them" % id) # (Kasbah has next to no wall for it on the way)
		note("%s: %d walks, %.2f m/s with the tricks and %.2f without, %d jumps off a wall" % [id, ways.size(), speed[true], speed[false], kicks])

func test_the_fight_stays_out_of_the_ash() -> void:
	# Closed in to its last circle, ten bots, twenty seconds: they fight along the edge of it and hardly set foot outside
	_setup("ffa", {"fill_bots": true, "bot_difficulty": "elite", "ffa_players": 10, "zone_after_sec": 0.0, "zone_close_sec": 0.5})
	_run(0.6)
	for id: String in mm.combatants:
		_place(id, mm.map.wp_pos[mm.map.nearest_wp(mm.safe_zone["center"])])
	var outside := 0
	for i in 40:
		_run(0.5)
		for c: Dictionary in mm.combatants.values():
			outside += 1 if c["alive"] and not mm.in_safe_zone(c["pos"]) else 0
	ok(float(mm.safe_zone["radius"]) < 13.0, "the circle is closed")
	ok(outside < 5, "%.1f %% of their time in the ash" % (outside / 4.0))
	mm.config["zone_after_sec"] = 480.0 # (settings stay for the next match)

func test_shooting_is_gone_after() -> void:
	_setup("ffa", {"fill_bots": true, "bot_difficulty": "elite", "ffa_players": 4})
	_run(0.3)
	var id: String = mm.combatants.keys()[0]
	var br := _brain(id)
	br.last_known_t = 0.0
	br.heard = mm.combatants[id]["pos"] + Vector3(30, 0, 0)
	br.heard_t = 2.0
	eq(_think(id).g_pos, br.heard, "over to where the shots come from")
	mm.safe_zone["active"] = true
	br.roam = Vector3.INF
	ok(_think(id).g_pos != br.heard, "but not in the last circle, where they come from everywhere")

func test_better_bots_have_more_ideas() -> void:
	_setup("snd", {"fill_bots": false}, [["a1", "attack"]])
	var share: Array[float] = []
	for level: String in ["easy", "medium", "hard", "elite"]:
		mm.config["bot_difficulty"] = level
		var br := BotBrain.new("mid", 0)
		br.rng.seed = 5
		var n := 0
		for life in 300:
			br.on_spawn()
			n += 1 if br._knows(mm, "duck") else 0
			eq(br._knows(mm, "duck"), br._knows(mm, "duck"), "one life, one answer")
		share.append(n / 300.0)
	note("easy %.2f, medium %.2f, hard %.2f, elite %.2f" % share)
	ok(share[0] < 0.2 and share[1] > share[0] + 0.2 and share[2] > share[1] + 0.2 and share[3] == 1.0, "each level clearly more than the one below: %s" % str(share))
