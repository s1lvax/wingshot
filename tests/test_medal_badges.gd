extends "res://tests/match_kit.gd"
## The interface's side of the medals: every id the match can send has a badge and a name, and a bot match is
## counted once, no more and no less.

func test_every_medal_and_milestone_has_a_badge_and_a_name() -> void:
	mm = tree.root.get_node("MatchManager")
	var badges: GDScript = load("res://scripts/ui/Badges.gd")
	eq(mm.MEDALS.size(), 13, "medal ids the match sends")
	for id: String in mm.MEDALS:
		ok(badges.MEDALS.has(id) and str(badges.MEDALS[id][0]) != "", "medal %s has a name and a colour" % id)
	eq(badges.MEDALS.size(), mm.MEDALS.size(), "and there is no badge for a medal that does not exist")
	for kills: int in mm.MILESTONES:
		var i: int = badges.tier_index(kills)
		ok(i >= 0 and str(badges.TIERS[i][1]) == str(mm.MILESTONES[kills]), "milestone at %d kills is %s" % [kills, mm.MILESTONES[kills]])

func test_the_rarest_three_pop_up() -> void:
	var center: Control = load("res://scripts/ui/HudParts.gd").Center.new()
	var shown := func() -> Array: return center._medals.map(func(m: Array) -> String: return m[0])
	for id: String in ["one_shot", "headshot", "noscope", "longshot", "first_blood"]:
		center.medal(id)
	eq(shown.call(), ["noscope", "first_blood", "longshot"], "five medals from one kill")
	center.medal("one_shot")
	center.medal("noscope")
	eq(shown.call(), ["noscope", "first_blood", "longshot"], "a commoner one does not push them out, a repeat is not shown twice")
	center.medal("clutch")
	eq(shown.call(), ["clutch", "noscope", "first_blood"], "a rarer one does")
	center.free()

func test_a_bot_match_is_counted_once() -> void:
	mm = tree.root.get_node("MatchManager")
	var badges: GDScript = load("res://scripts/ui/Badges.gd")
	var hud: Control = load("res://scripts/ui/Hud.gd").new()
	tree.root.add_child(hud)
	badges.tally["left over"] = {"headshot": 9}
	var sent_medals := {}
	var tiers := {}
	var heads := {}
	var life := {}   # kills since the last death, the best of them, and the milestones that makes
	var best := {}
	var want := {}
	var on_medal := func(id: String, player: String) -> void:
		sent_medals[player + " " + id] = int(sent_medals.get(player + " " + id, 0)) + 1
	var on_tier := func(tier: int, player: String) -> void:
		tiers[player + " " + str(tier)] = int(tiers.get(player + " " + str(tier), 0)) + 1
	var on_kill := func(e: Dictionary) -> void:
		life[e["victim_id"]] = 0
		if e["killer_id"] != "" and mm.combatants[e["killer_id"]]["alive"]:
			var n: int = int(life.get(e["killer_id"], 0)) + 1
			life[e["killer_id"]] = n
			best[e["killer_id"]] = maxi(int(best.get(e["killer_id"], 0)), n)
			if mm.MILESTONES.has(n):
				want[e["killer_id"] + " " + str(n)] = int(want.get(e["killer_id"] + " " + str(n), 0)) + 1
		if e["headshot"] and e["killer_id"] != "" and e["killer_id"] != e["victim_id"]:
			heads[e["killer_id"]] = int(heads.get(e["killer_id"], 0)) + 1
	mm.medal_earned.connect(on_medal)
	mm.milestone_reached.connect(on_tier)
	mm.kill_logged.connect(on_kill)
	_setup("ffa", {"fill_bots": true, "ffa_kills": 12})
	ok(not badges.tally.has("left over"), "a new match starts from nothing")
	var ticks := 0
	while mm.phase != "match_end" and ticks < 60 * 600:
		_step()
		ticks += 1
	eq(mm.phase, "match_end", "the match finished")
	var total := 0
	var ids := {}
	for who: String in badges.tally:
		for id: String in badges.tally[who]:
			eq(badges.tally[who][id], sent_medals.get(who + " " + id, 0), "%s %s on the scoreboard as sent" % [who, id])
			ids[id] = int(ids.get(id, 0)) + int(badges.tally[who][id])
		eq(int(badges.tally[who].get("headshot", 0)), int(heads.get(who, 0)), "%s: headshot medals and headshot kills" % who)
		total += badges.count(who)
	var sent_total := 0
	for n: int in sent_medals.values():
		sent_total += n
	eq(total, sent_total, "medals counted and medals sent")
	ok(total > 0, "somebody earned one")
	eq(tiers, want, "a milestone for every life that got that far")
	for row: Dictionary in mm.get_ranked_scoreboard():
		eq(int(row["best_streak"]), int(best.get(row["id"], 0)), "%s: the best life on the scoreboard" % row["id"])
	note("%d medals: %s; milestones %s" % [total, ids, tiers])
	mm.medal_earned.disconnect(on_medal)
	mm.milestone_reached.disconnect(on_tier)
	mm.kill_logged.disconnect(on_kill)
	badges.tally.clear()
	hud.free()
	mm.stop_match()
	mm.auto_tick = true
	mm.dedicated = false

func test_black_ops_medal_entrance_curves() -> void:
	var kept_still := UIPrefs.reduce_motion
	UIPrefs.reduce_motion = true # medal pop-ins stay punchy even with reduce_motion on
	var center_cls: GDScript = load("res://scripts/ui/HudParts.gd")
	var c_type: Object = center_cls.Center
	ok(c_type.fall(0.0) > 2.2, "starts oversized before the slam")
	ok(c_type.fall(c_type.LAND) < 0.92, "compresses on impact")
	ok(c_type.fall(c_type.LAND + 0.10) > 1.05, "rebounds past resting size")
	ok(absf(c_type.fall(0.5) - 1.0) < 0.001, "settles cleanly to 1.0")
	ok(c_type.drop_y(0.0) < -20.0, "drops in from above")
	ok(absf(c_type.drop_y(0.5)) < 0.001, "settles cleanly to y=0")
	eq(c_type.exit_k(1.0), 1.0, "full alpha before exit window")
	eq(c_type.exit_k(0.0), 0.0, "fades out completely at end")
	var vp := SubViewport.new()
	vp.size = Vector2i(1600, 900)
	tree.root.add_child(vp)
	var center: Control = c_type.new()
	center.size = Vector2(1600, 900)
	vp.add_child(center)
	center.medal("one_shot")
	center.medal("headshot")
	center.medal("airborne")
	ok(float(center._medals[1][1]) > float(center._medals[0][1]), "second medal staggers after first")
	ok(float(center._medals[2][1]) > float(center._medals[1][1]), "third medal staggers after second")
	var at := 0.0
	for target_t: float in [0.05, 0.15, 0.24, 0.45, 2.75]:
		center.tick(target_t - at)
		at = target_t
		await tree.process_frame
	vp.free()
	UIPrefs.reduce_motion = kept_still
