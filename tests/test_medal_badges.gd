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

## A part of the display on a screen of its own, 1600 by 900.
func _shown(part: Control) -> Control:
	var vp := SubViewport.new()
	vp.size = Vector2i(1600, 900)
	tree.root.add_child(vp)
	part.size = Vector2(1600, 900)
	vp.add_child(part)
	return part

## What it has painted, as the box round all of it.
func _painted(part: Control) -> Rect2:
	part.queue_redraw()
	await tree.process_frame
	await tree.process_frame
	RenderingServer.canvas_item_set_custom_rect(part.get_canvas_item(), false)
	return RenderingServer.debug_canvas_item_get_rect(part.get_canvas_item())

func test_a_medal_comes_down_and_stands() -> void:
	var kept_still := UIPrefs.reduce_motion
	UIPrefs.reduce_motion = true # (they come in the same with it on)
	var parts: GDScript = load("res://scripts/ui/HudParts.gd")
	var its: Object = parts.Center
	for at: Array in [[0.0, 1.85, -10.0], [its.LAND, 0.96, 0.0], [0.15, 1.0, 0.0], [2.0, 1.0, 0.0]]:
		between(its.fall(at[0]), at[1] - 0.001, at[1] + 0.001, "its size %.2f s in" % at[0])
		between(its.drop_y(at[0]), at[2] - 0.001, at[2] + 0.001, "and how far above its place")
	eq([its.exit_k(1.0), its.exit_k(0.25), its.exit_k(0.0)], [1.0, 1.0, 0.0], "gone over its last quarter of a second")
	for id: String in Badges.MEDALS:
		ok(UI.text_w("cond", Badges.medal_name(id).to_upper(), 16) < its.EACH - 6.0, "the name of %s fits under it" % id)
	var center := _shown(its.new())
	center.off = true # (no crosshair)
	for id: String in ["one_shot", "headshot", "airborne"]:
		center.medal(id)
	for i in 3:
		between(float(center._medals[i][1]) - its.MEDAL_SEC, i * 0.14 - 0.001, i * 0.14 + 0.001, "medal %d waits its turn" % i)
	var was := 0.0
	for t: float in [0.03, 0.12, 0.16, 0.3, 0.4, 0.6, 2.7]:
		center.tick(t - was)
		was = t
		var r := await _painted(center)
		ok(r.has_area() and r.end.y < 280.0, "%.2f s in it stays high above the middle of the screen (%s)" % [t, r])
	center.tick(1.0)
	ok(center._medals.is_empty() and not (await _painted(center)).has_area(), "and nothing of them is left")
	for i in Badges.TIERS.size():
		center.milestone(i)
		center.tick(0.3)
		var r := await _painted(center)
		ok(r.has_area() and r.position.x > 0.0 and r.end.x < 1600.0 and r.end.y < 280.0, "the milestone %s in the same place (%s)" % [Badges.TIERS[i][1], r])
	center.get_parent().free()
	UIPrefs.reduce_motion = kept_still

func test_what_a_kill_paid_stands_beside_the_hit_marker() -> void:
	var its: Object = load("res://scripts/ui/HudParts.gd").Center
	eq([its.pop_scale(0.0), its.pop_scale(0.09), its.pop_scale(1.0)], [1.55, 1.0, 1.0], "it snaps in")
	var center := _shown(its.new())
	center.off = true
	center.tick(0.1)
	ok(not (await _painted(center)).has_area(), "nothing before the first kill")
	center.kill_note("+100")
	center.tick(0.1)
	var one := await _painted(center)
	ok(one.position.x > 820.0 and one.end.x < 940.0 and one.position.y > 420.0 and one.end.y < 470.0, "right of the crosshair (%s)" % one)
	for more: String in ["+100  +50", "+150", "+200"]:
		center.kill_note(more)
	center.tick(0.1)
	eq(center._hit_pops.map(func(p: Array) -> String: return p[0]), ["+100  +50", "+150", "+200"], "the last three")
	var three := await _painted(center)
	between(three.size.y - one.size.y, 48.0, 56.0, "one over the other, a line each")
	ok(three.position.x > 820.0 and absf(three.end.y - one.end.y) < 3.0, "the newest lowest, where the first was (%s)" % three)
	center.tick(its.POP_SEC)
	ok(center._hit_pops.is_empty() and not (await _painted(center)).has_area(), "and gone")
	center.get_parent().free()

func test_every_kill_past_thirty_is_unstoppable() -> void:
	eq([30, 31, 32, 77].map(Badges.tier_index), [5, 6, 6, 6], "the badge of a milestone")
	eq([4, 5, 30, 31, 99].map(Badges.tier_of_kills), [-1, 0, 5, 6, 6], "and of a best life")
	_setup("ffa", {"ffa_kills": 99}, [["a", ""], ["b", ""]])
	_arena()
	var path := "user://test_profile_tiers.cfg"
	var keep: String = mm.local_id
	mm.local_id = "a"
	mm.load_profile(path)
	var got := []
	var on_tier := func(tier: int, _player: String) -> void: got.append(tier)
	mm.milestone_reached.connect(on_tier)
	for i in 33:
		mm._prepare_for_round(mm.combatants["b"], 0)
		mm.combatants["b"]["spawn_shield"] = 0.0
		mm._apply_damage("a", "b", 500, "peregrine", {}, Vector3.ZERO, "body")
	eq(got, [5, 10, 15, 20, 25, 30, 31, 31, 31], "thirty-three in one life")
	eq(mm.profile["milestones"], {5: 1, 10: 1, 15: 1, 20: 1, 25: 1, 30: 1, 31: 3}, "and in the career")
	mm.milestone_reached.disconnect(on_tier)
	mm.stop_match()
	mm.profile_path = ""
	mm.profile = {}
	mm.local_id = keep
	DirAccess.remove_absolute(ProjectSettings.globalize_path(path))

## The seconds before a free for all: over the game, under everything else, and gone with the first live second.
func test_the_countdown_to_a_free_for_all() -> void:
	mm = tree.root.get_node("MatchManager")
	UI.backdrop().free() # (the menus have set theirs)
	var hud: Control = load("res://scripts/ui/Hud.gd").new()
	tree.root.add_child(hud)
	var look := func(delta: float) -> Array:
		hud._process(delta)
		return [hud.countdown.visible, hud.countdown.modulate.a]
	_setup("ffa", {"ffa_prep_time": 15.0, "ffa_kills": 40}, [["a", ""], ["b", ""]])
	hud.open(hud.map)
	look.call(0.1)
	eq(look.call(0.2), [true, 1.0], "it is up")
	ok(not hud._lit.get(hud.top, false) and not hud._lit.get(hud.weapon, false), "and the display waits for the match")
	eq([hud.countdown._veil.mouse_filter, hud.countdown.mouse_filter], [Control.MOUSE_FILTER_IGNORE, Control.MOUSE_FILTER_IGNORE], "no click ends in it")
	var glass: ShaderMaterial = hud.countdown._veil.material
	ok(glass != UI.surface("backdrop"), "a glass of its own")
	between(glass.get_shader_parameter("dark"), 0.419, 0.421, "lighter than the menus'")
	eq(UI.surface("backdrop").get_shader_parameter("dark"), 0.56, "which stays as it was")
	var painted := await _painted(hud.countdown)
	ok(painted.get_center().distance_to(hud.countdown.size * 0.5) < 20.0, "in the middle (%s)" % painted)
	for shut: String in ["away", "covered"]: # the loadout, the scores
		hud.set(shut, true)
		eq(look.call(0.016), [false, 0.0], "at once out of the way: " + shut)
		hud.set(shut, false)
	eq(look.call(0.2), [true, 1.0], "and back after it")
	_run(9.5)
	look.call(0.016)
	eq(hud.countdown._second, 6, "it says what is left")
	_run(5.6)
	eq(mm.phase, "live", "the match is on")
	look.call(0.1)
	between(hud.countdown.modulate.a, 0.4, 0.6, "it fades")
	eq(look.call(0.1), [false, 0.0], "in a fifth of a second")
	ok(hud._lit[hud.top] and hud._lit[hud.weapon], "and the display comes on")
	_setup("snd", {}, [["a", "attack"], ["b", "defense"]])
	eq([mm.phase, look.call(0.2)[0]], ["buy", false], "nothing of it before a round")
	hud.free()
	mm.stop_match()
