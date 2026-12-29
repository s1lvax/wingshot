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
