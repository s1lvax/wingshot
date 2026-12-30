extends "res://tests/match_kit.gd"
## Exercise the same boxes, fixed steps and death path as a live server.

const Dressing := preload("res://scripts/world/dress/DressAftermath.gd")

func _standing(m: MapData, p: Vector3, where: String) -> void:
	ok(absf(m.floor_below(p) - p.y) < 0.01, where + " has ground")
	var r := MoveSim.PLAYER_RADIUS
	var nearby := m.query_xz(p.x - r, p.x + r, p.z - r, p.z + r, PackedInt32Array())
	ok(not MoveSim._overlaps(m, nearby, p.x, p.y + 0.001, p.z, r, MoveSim.PLAYER_HEIGHT), where + " has room to stand")
	ok(not m.in_kill_zone(p), where + " is safe")

func test_sites_spawns_and_plans() -> void:
	var m := MapData.load_map("aftermath")
	eq(m.display_name, "Aftermath", "map title")
	eq(m.bomb_sites.size(), 2, "two plant areas")
	between(m.site("A")["center"].y, 3.799, 3.801, "A Rooftop")
	eq(m.site("B")["center"].y, -5.5, "B Metro")
	for site: String in ["A", "B"]:
		_standing(m, m.site(site)["center"], site)
		for point: Dictionary in m.bot_plan.plant[site]:
			var p := MapData._v(point)
			_standing(m, p, "plant " + site)
			eq(m.site_at(p).get("id"), site, "plant inside painted loop")
			ok(m.site_at(Vector3(p.x, 0, p.z)).is_empty(), "cannot plant from the wrong tier")
		for way: Array in m.bot_plan.routes[site]:
			for id: String in way:
				ok(m.wp_index(id) >= 0, "route waypoint " + id)
		for key: String in ["holds", "postPlant"]:
			for spot: Dictionary in m.bot_plan[key][site]:
				_standing(m, MapData._v(spot.pos), key + " " + site)
	ok(m.attack_spawns.size() >= 5 and m.defense_spawns.size() >= 5, "both starting teams fit")
	for p: Vector3 in m.attack_spawns + m.defense_spawns:
		_standing(m, p, "spawn")
	for a in m.attack_spawns:
		for d in m.defense_spawns:
			ok(not m.clear_line(a + Vector3.UP * 1.53, d + Vector3.UP * 1.53), "spawn sightline blocked")
	for l in m.sightlines:
		ok(m.clear_line(l.a + Vector3.UP * 1.53, l.b + Vector3.UP * 1.53), l.name + " sightline")

func test_every_waypoint_is_reachable_and_every_edge_traversable() -> void:
	var m := MapData.load_map("aftermath")
	ok(not m.wp_pos.is_empty(), "authored routes")
	var count := 0
	for i in m.wp_pos.size():
		_standing(m, m.wp_pos[i], m.wp_id[i])
		# Both directions to a common node prove strong connectivity even with one-way drops.
		eq(m.find_path(i, 0)[0], i, "path out of " + m.wp_id[i])
		eq(m.find_path(0, i)[0], 0, "path to " + m.wp_id[i])
		for j in m.wp_nb[i]:
			count += 1
			var edge := m.wp_id[i] + " to " + m.wp_id[j]
			for zone in m.kill_zones:
				ok(zone.intersects_segment(m.wp_pos[i], m.wp_pos[j]) == null, edge + " misses the kill volume")
			ok(_traverse(m, m.wp_pos[i], m.wp_pos[j]), edge + " can be run with no jump")
	note("%d waypoints, %d directed edges" % [m.wp_pos.size(), count])

func _traverse(m: MapData, start: Vector3, goal: Vector3) -> bool:
	var b := MoveBody.new()
	b.reset(start)
	var input := MoveInput.new()
	input.forward = 1.0
	input.sprint = true
	for tick in 225:
		var d := goal - b.pos()
		if Vector2(d.x, d.z).length() < 0.75 and absf(d.y) < 0.45:
			return true
		input.yaw = atan2(-d.x, -d.z)
		MoveSim.step(b, input, m, 1.0, false)
		if m.in_kill_zone(b.pos()) or not is_finite(m.floor_below(b.pos())):
			return false
	return false

func test_o2_straight_boost_from_garage_with_a_heavy_rifle() -> void:
	var m := MapData.load_map("aftermath")
	var p := Vector3(16, 0, -20)
	for x: float in [-1.69, 0, 1.69]:
		for z: float in [-1.69, 0, 1.69]:
			var v := p + Vector3(x, 0.01, z)
			ok(not m.raycast(v, Vector3.UP, 6), "3.4 m square clear to the sky")
	between(m.floor_below(p + Vector3(2.4, 5, 0)), 3.799, 3.801, "parking deck height")
	var b := MoveBody.new()
	b.reset(p)
	var input := MoveInput.new()
	for i in 100:
		input.jump_pressed = i == 0 or i == 2
		input.jump = i == 0 or i >= 2
		input.right = 1.0 if i > 18 else 0.0
		MoveSim.step(b, input, m, 0.86, false)
	ok(b.on_ground() and b.py >= 3.79 and b.px > 17.7, "boost and mantle out of O2")

func test_o3_slide_and_vertical_fire_into_b_metro() -> void:
	var m := MapData.load_map("aftermath")
	ok(m.raycast(Vector3(15, -5.5 + 0.01, 21), Vector3.UP, 6), "solid roof next to hole")
	between(m.hit_dist + 0.01, 5.499, 5.501, "5.5 m headroom")
	ok(m.clear_line(Vector3(14, 6, 17), Vector3(14, -5.45, 17)), "unobstructed drop")
	var b := MoveBody.new()
	var input := MoveInput.new()
	input.forward = 1
	input.sprint = true
	# Start the slide on the north pavement and enter the long axis of the hole.
	b.reset(Vector3(14, 0, 8.45))
	input.yaw = PI
	var slid := false
	for i in 104:
		input.crouch_pressed = i == 46
		input.crouch = i >= 46
		MoveSim.step(b, input, m, 1.0, false)
		slid = slid or b.state == MoveBody.SLIDING
	ok(slid and b.on_ground() and b.py == -5.5, "slide lands on the platform")

	var ball := {"pos": Vector3(14, 2, 17), "vel": Vector3.DOWN * 5}
	for tick in 44:
		m.step_ball(ball, T)
	ok(ball.get("floor_hit", false) and ball.pos.y < -4, "vertical throw hits the platform")

func test_mid_runs_access_the_overpass_and_metro_lip() -> void:
	var m := MapData.load_map("aftermath")
	for to_a: bool in [true, false]:
		var b := MoveBody.new()
		b.reset(Vector3(-6.48, 0, -0.5) if to_a else Vector3(7.13, 0, 26.2))
		var input := MoveInput.new()
		input.forward = 1
		input.sprint = true
		var kick := 121 if to_a else 57
		for i in 200:
			if i == kick:
				ok(b.wallrunning(), "still running at the kick")
				eq(b.last_wall_box, m.box_id.find("wr_1" if to_a else "wr_2"), "correct face")
			input.jump_pressed = i == 26 or i == kick or i == kick + 2
			input.jump = input.jump_pressed or (to_a and i > kick + 2 and i < kick + 41)
			input.yaw = 0 if to_a or i < kick else -0.55
			MoveSim.step(b, input, m, 0.86, false)
			if i > kick and b.on_ground():
				break
		if to_a:
			ok(b.py > 3.79 and b.pz < -19.5, "WR1 reaches the A Main deck")
		else:
			ok(b.px > 9.3 and b.py == 0 and b.pz < 20 and b.pz > 14, "WR2 reaches the drop lip")

func test_o4_jump_behind_the_train() -> void:
	var m := MapData.load_map("aftermath")
	var b := MoveBody.new()
	b.reset(Vector3(40.9, -5.5, 23.4))
	var input := MoveInput.new()
	input.forward = 1
	input.yaw = PI * 0.5
	for i in 90:
		input.jump_pressed = i == 12
		input.jump = input.jump_pressed
		MoveSim.step(b, input, m, 1, false)
	ok(b.px < 37.6 and b.px > 36.2 and b.py == -5.5, "land between the train and the east wall")

func test_wr3_kick_boost_catch_and_mantle() -> void:
	var m := MapData.load_map("aftermath")
	var near_wall := m.box_id.find("wr_3_launch")
	var far_wall := m.box_id.find("wr_3_catch")
	between(m.z0[near_wall] - m.z1[far_wall], 5.6, 6, "real break")
	ok(m.x0[near_wall] - m.x0[far_wall] >= 0.85, "distinct run planes")
	for mult: float in [1.0, 0.86]:
		var b := MoveBody.new()
		b.reset(Vector3(33.49, 0, 3.8))
		var input := MoveInput.new()
		input.forward = 1
		input.sprint = true
		var kick := -1
		var caught := false
		for i in 200:
			if kick < 0 and b.pz < -5.4:
				kick = i
			input.jump_pressed = i == 40 or i == kick or (kick > 0 and i == kick + 12)
			input.jump = input.jump_pressed or (kick > 0 and i > kick + 12 and i < kick + 39)
			if kick > 0:
				input.yaw = 0.12
			MoveSim.step(b, input, m, mult, false)
			caught = caught or (b.wall_chain == 2 and b.last_wall_box == far_wall)
		ok(caught and b.on_ground() and b.py > 3.79 and b.pz < -16.5, "caught second wall and reached A")

func _boot(mode: String) -> void:
	_setup(mode, {"buy_time": 0.1}, [["runner", "attack"], ["guard", "defense"]])
	mm.start_match(mode, "aftermath")
	_press("runner", {})
	_to_live()
	eq([mm.mode, mm.map_id, mm.map.id, mm.phase], [mode, "aftermath", "aftermath", "live"], "live on Aftermath")

func test_modes_and_authoritative_fall() -> void:
	_boot("ffa")
	eq(mm.maps_for_mode("ffa"), ["ribeira", "freight", "sandgate", "aftermath"], "FFA rotation")
	_place("runner", Vector3(32, -5, -10))
	_step()
	eq(mm.combatants.runner.deaths, 1, "spawn shield cannot protect against the abyss")
	ok(mm.dropped_weapons.is_empty(), "no pickups left below the level")
	_boot("snd")
	eq(mm.maps_for_mode("snd"), ["ribeira", "aftermath"], "S&D rotation")
	var safe := Vector3(33.3, 0, -0.75)
	_place("runner", safe)
	_step()
	eq(mm.bomb.carrier_id, "runner", "attacker carries")
	eq(mm._priv.runner.last_safe_pos, safe, "last supported position")
	_place("runner", Vector3(32, 0, -10))
	_run(0.85)
	eq([mm.combatants.runner.alive, mm.combatants.runner.deaths, mm.combatants.guard.kills], [false, 1, 0], "one uncredited death")
	if ok(not mm.kill_feed.is_empty(), "fall recorded"):
		eq([mm.kill_feed[0].weapon_id, mm.kill_feed[0].killer_id], ["fall", ""], "fall in feed")
	eq([mm.bomb.status, mm.bomb.carrier_id, mm.bomb.pos], ["dropped", "", safe + Vector3.UP * 0.15], "bomb back on the lip")
	_standing(mm.map, safe, "bomb recovery")
	mm.stop_match()

func test_teammate_can_recover_the_bomb_after_a_missed_run() -> void:
	_setup("snd", {"buy_time": 0.1}, [["runner", "attack"], ["mate", "attack"], ["guard", "defense"]])
	mm.start_match("snd", "aftermath")
	var carrier: String = mm.bomb.carrier_id
	var mate := "mate" if carrier == "runner" else "runner"
	_to_live()
	_place(carrier, Vector3(33.3, 0, 3.2))
	_press(carrier, {"forward": 1.0, "sprint": true, "yaw": 0.0})
	_run(3.0)
	var lip: Vector3 = mm._priv[carrier].last_safe_pos
	between(lip.z, -1.5, -1.22, "last supported stride")
	_standing(mm.map, lip, "cliff edge")
	eq(mm.bomb.pos, lip + Vector3.UP * 0.15, "bomb is still on the street")
	_place(mate, lip + Vector3.BACK * 0.75)
	_press(mate, {})
	_step()
	eq([mm.bomb.status, mm.bomb.carrier_id], ["carried", mate], "can collect from level ground")
	mm.stop_match()

func test_bomb_cannot_be_thrown_or_lost_in_the_gap() -> void:
	var safe := Vector3(33.3, 0, -0.75)
	for how: String in ["throw", "disconnect", "shot"]:
		_boot("snd")
		_place("runner", safe)
		_step()
		if how == "throw":
			_press("runner", {"drop_bomb": true, "yaw": 0.0})
			_step()
		else:
			_place("runner", Vector3(32, 1, -8))
			if how == "disconnect":
				mm.remove_player("runner")
			else:
				mm._apply_damage("guard", "runner", 100, "merlin", {}, Vector3.ZERO, "body")
		eq([mm.bomb.status, mm.bomb.pos], ["dropped", safe + Vector3.UP * 0.15], how + " over void")
	mm.stop_match()

func test_signs_and_notices_can_be_read() -> void:
	var m := MapData.load_map("aftermath")
	var signs: Array = JSON.parse_string(FileAccess.get_file_as_string("res://assets/maps/aftermath.dress.json")).signs
	var up := signs.map(func(s: Dictionary) -> String: return s.text)
	for word: String in ["A / TERRAÇO", "PRAÇA", "A / GARAGEM", "B / SERVIÇO", "A / VIADUTO", "M2 / CENTRO"]:
		ok(up.has(word), word + " is up")
	for s: Dictionary in signs:
		if ok(Dressing.cells().has(s.text), s.text + " is in the sheet of signs"):
			ok(Dressing.capital(s.text, s.w, s.h) >= 0.32, s.text + " has letters of 32 cm")
	for it in Dressing.NOTICES:
		var at: Vector3 = it[1]
		var n: Vector3 = it[2]
		var half := Vector2(Dressing.cells()[it[0]].size[0], Dressing.cells()[it[0]].size[1]) * float(it[3]) * 0.5
		ok(at.y - half.y - m.floor_below(at + n * 0.5) >= 2.0, "%s at %s hangs above the players" % [it[0], at])
		for s: Dictionary in signs:
			var d := MapData._v(s.pos) - at
			ok(MapData._v(s.normal) != n or absf(d.dot(n)) > 0.5 or absf(d.y) > half.y + s.h * 0.5 or absf(d.dot(Vector3.UP.cross(n))) > half.x + s.w * 0.5,
				"%s at %s leaves %s alone" % [it[0], at, s.text])

func test_low_draws_ahead_and_gives_the_camera_back() -> void:
	var cfg := tree.root.get_node("GameConfig")
	var kept: String = cfg.graphics_quality
	var mine := Camera3D.new()
	tree.root.add_child(mine)
	mine.current = true
	var builder := MapBuilder.new()
	tree.root.add_child(builder)
	var seen := {}
	var look := func() -> void: seen[tree.root.get_camera_3d().global_position] = true
	tree.process_frame.connect(look)
	for case: Array in [["low", "aftermath", 4], ["ultra", "aftermath", 0], ["low", "ribeira", 0]]:
		seen.clear()
		cfg.graphics_quality = case[0]
		builder.map_id = case[1]
		await builder.draw_ahead()
		eq(seen.size(), case[2], "places drawn ahead on %s, %s" % [case[0], case[1]])
		ok(tree.root.get_camera_3d() == mine, "the player's camera is back")
	tree.process_frame.disconnect(look)
	cfg.graphics_quality = kept
	builder.free()
	mine.free()

func test_map_picker_callouts_and_lobby_votes() -> void:
	var ui_map := UIMap.of("aftermath")
	eq(ui_map.title, "Aftermath", "map card title")
	ok(ui_map.description.begins_with("Linha M2 riverside district"), "map description")
	eq(JSON.parse_string(FileAccess.get_file_as_string("res://assets/maps/aftermath.json")).get("sector"), "SECTOR 07", "sector")
	ok(UI.map_pic("aftermath") != null, "imported picture")
	for s in ui_map.sites:
		eq(ui_map.callout_at(s.center), s.name, "correct callout at each height")
	var page := PagePlay.new()
	tree.root.add_child(page)
	page.online = false
	for mode: String in ["ffa", "snd"]:
		page.mode = mode
		page.refresh()
		ok(page._maps.aftermath.is_visible_in_tree(), mode + " offers Aftermath")
		page._maps.aftermath.pressed.emit()
		eq(page.map_id, "aftermath", "selection survives refresh")
		_setup(mode, {}, [["runner", "attack"], ["guard", "defense"]])
		mm.enter_lobby(mode, "ribeira")
		mm.vote_lobby_map("runner", "aftermath")
		mm.start_lobby_countdown(0.1)
		mm._step_lobby(0.2)
		eq([mm.active, mm.map_id, mm.next_rotation_map()], [true, "aftermath", "ribeira"], mode + " vote and rotation")
		mm.stop_match()
	page.free()
