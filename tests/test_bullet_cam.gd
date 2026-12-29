extends "res://tests/match_kit.gd"
## The bullet cam (scripts/game/BulletCam.gd): its four acts and their seconds, the way of the round and what it is made of,
## the walls it goes through, the kills that do not get one, where the lens may be on the real map, and that whatever ends
## it, the player is back behind their own eyes.

const STEP_SEC := 7.1 # of the outro: what all of it has to fit into

var pc: PlayerController
var fx: FXManager
var cam: BulletCam
var bodies := {}
var keep := ""
var scene: Node3D # (the weapon view leaves its vapour in the current scene)
var seen: Array[Dictionary] = [] # every picture since _watch

## Two players, `a` who shoots and `c` who watches it as the player of this machine, on open ground.
func _watch(mode: String, opts: Dictionary) -> void:
	var solo := mode != "snd"
	_setup(mode, {"buy_time": 0.5}.merged(opts, true), [["a", "" if solo else "attack"], ["c", "" if solo else "defense"]])
	_arena()
	keep = mm.local_id
	mm.local_id = "c"
	mm.dedicated = false
	scene = Node3D.new()
	tree.root.add_child(scene)
	tree.current_scene = scene
	mm._rec.clear()
	mm._rec_events.clear()
	pc = load("res://scripts/player/PlayerController.gd").new()
	tree.root.add_child(pc)
	mm.local_input_provider = func() -> MoveInput: return MoveInput.new()
	fx = FXManager.new()
	tree.root.add_child(fx)
	for id: String in ["a", "c"]:
		var b := BotController.new()
		b.ghost = true
		b.setup(id, mm.combatants[id]["team"])
		tree.root.add_child(b)
		bodies[id] = b
	_new_cam()
	seen = []
	for i in 1200:
		if mm.phase == "live":
			break
		_go(T)
	eq(mm.phase, "live", "on")

func _new_cam() -> void:
	cam = BulletCam.new()
	cam.player = pc
	cam.fx = fx
	cam.bodies = bodies
	tree.root.add_child(cam)

func _done() -> void:
	mm.stop_match()
	cam.free()
	for b: BotController in bodies.values():
		b.free()
	bodies.clear()
	pc.free()
	fx.free()
	scene.free()
	mm.watched_id = ""
	mm.local_id = keep
	mm.dedicated = true
	mm.local_input_provider = Callable()

## One picture, everything in the order the game does it in.
func _picture() -> void:
	if mm.playback["active"]:
		mm.advance_playback(T)
	pc._process(T)
	for b: BotController in bodies.values():
		b._process(T)
	cam._process(T)
	var lens: Camera3D = tree.root.get_camera_3d()
	seen.append({"act": cam.act, "step": mm.outro["step"], "t": mm.outro["t"], "own": lens == pc.camera, "eye": lens.global_transform, "fov": lens.fov, "mine": pc.camera.global_transform,
		"p": cam.progress, "round": cam._round.global_position if cam.act > BulletCam.EYES else Vector3.ZERO, "struck": cam.struck, "pierced": cam.pierced, "active": mm.bullet_cam_active,
		"speed": mm.playback["speed"], "killer": bodies["a"].visible, "stands": mm.shown("c").get("alive", false), "hands": pc.viewmodel.visible and pc.vm_canvas.visible})

func _go(seconds: float) -> void:
	for i in roundi(seconds / T):
		_step()
		mm._record()
		_picture()

## `a` stands `metres` away, looks through the sight, and hits `c` in the chest.
func _fire(weapon: String, metres: float) -> void:
	_place("a", Vector3(0, 0, metres))
	_place("c", Vector3.ZERO)
	if weapon != "":
		mm.give_weapon("a", weapon)
		mm.combatants["a"]["ammo"] = 5
	mm.combatants["c"]["hp"] = 1
	mm.combatants["c"]["spawn_shield"] = 0.0
	var held_id: String = mm.combatants["a"]["weapon"]
	var aim := {"yaw": 0.0, "pitch": atan2(1.2 + db.bullet_drop(held_id, metres) - MoveSim.EYE_HEIGHT, metres), "ads": true}
	_press("a", aim)
	_go(1.0)
	var charged: bool = db.get_spec(held_id).has("charged")
	_press("a", aim.merged({"fire": true, "fire_pressed": true}))
	_go(0.7 if charged else T)
	_press("a", aim)
	_go(0.6)
	eq(mm.combatants["c"]["alive"], false, "%s kills at %.1f m" % [held_id, metres])

## The body falls into the recording, and the last kill comes up again without the grey before it.
func _to_replay() -> void:
	_go(0.6)
	mm.phase_timer = float(mm.OUTRO_SEC["replay"]) + float(mm.OUTRO_SEC["board"]) - 0.001
	_go(T)
	eq([mm.outro["step"], mm.playback["active"], mm.playback["kind"]], ["replay", true, "final"], "the last kill comes up")

func _first(act: int) -> Dictionary:
	for s in seen:
		if s["act"] == act:
			return s
	return {}

func test_the_shot_that_wins_is_followed_through_four_acts_in_every_mode() -> void:
	# [mode, what makes this kill the last, weapon ("": what the mode gives), metres]
	for how: Array in [["snd", {"rounds_to_win": 1}, "peregrine", 40.0], ["ffa", {"ffa_kills": 1}, "virote", 24.0], ["oitc", {"oitc_lives": 1}, "", 9.0], ["ffa", {"ffa_kills": 1}, "brecha", 4.6], ["ffa", {"ffa_kills": 1}, "fagulha", 16.0]]:
		_watch(how[0], how[1])
		_fire(how[2], how[3])
		eq([mm.phase, mm.outro["info"]["match_over"]], ["round_end", true], "that decided it")
		if how[0] == "snd":
			_go(4.0) # once with all of its steps
			eq(mm.outro["step"], "replay", "the replay at its second")
		else:
			_to_replay()
		var what := "%s, %s at %.0f m" % [how[0], cam.shot.get("weapon_id", "?"), how[3]]
		between(cam.shot.get("distance", 0.0), how[3] - 0.6, how[3] + 0.2, what + ": the shot itself")
		_go(STEP_SEC + 0.1)
		var acts: Array = []
		for s in seen:
			if s["step"] == "replay" and not acts.has(s["act"]):
				acts.append(s["act"])
		if not eq(acts, [BulletCam.EYES, BulletCam.MUZZLE, BulletCam.FLIGHT, BulletCam.HIT], what + ": the acts, in order"):
			_done()
			continue
		var muzzle := _first(BulletCam.MUZZLE)
		var flight := _first(BulletCam.FLIGHT)
		var hit := _first(BulletCam.HIT)
		between(muzzle["t"], 1.45, 1.58, what + ": in the killer's eyes up to the trigger")
		between(flight["t"] - muzzle["t"], 0.63, 0.69, what + ": out of the muzzle")
		between(hit["t"] - flight["t"], 2.57, 2.95, what + ": the flight")
		ok(STEP_SEC - float(hit["t"]) >= 1.95, what + ": and time to see them fall (%.2f s)" % (STEP_SEC - float(hit["t"])))
		# No cut where the camera leaves: the same place, the same way, the same lens
		ok(not muzzle["own"] and (muzzle["eye"] as Transform3D).is_equal_approx(muzzle["mine"]), what + ": the first picture is still what the killer saw")
		var was := seen[seen.find(muzzle) - 1]
		between(muzzle["fov"], float(was["fov"]) - 0.5, float(was["fov"]) + 0.5, what + ": through the same lens")
		var jolt := 0.0
		var killer := false
		for i in range(2, seen.size()):
			var s := seen[i]
			if s["step"] != "replay":
				continue
			var riding: bool = s["act"] >= BulletCam.MUZZLE
			if not eq([s["active"], s["own"]], [riding, not riding], what + ": the bullet cam has the picture from the trigger on"):
				break
			if not riding:
				ok(not s["killer"], what + ": nobody sees the body they look out of")
				continue
			killer = killer or s["killer"]
			if s["act"] != BulletCam.HIT:
				ok(s["stands"], what + ": nobody falls before the round is there")
				ok(float(s["p"]) >= float(seen[i - 1]["p"]) - 0.0001, what + ": the round goes one way")
				jolt = maxf(jolt, (s["eye"].origin - 2.0 * seen[i - 1]["eye"].origin + seen[i - 2]["eye"].origin).length())
			if s["act"] == BulletCam.FLIGHT:
				ok(float(s["speed"]) < 0.2, what + ": slow motion (%.3f)" % s["speed"])
				ok(not s["hands"], what + ": no weapon in the hands any more")
		ok(killer, what + ": the killer is seen firing")
		ok(jolt < 0.06, what + ": the lens never jumps (%.0f mm)" % (jolt * 1000.0))
		note("%s: trigger %.2f s, clear of the muzzle %.2f, hit %.2f, over %.2f; lens %.0f mm at worst out of its way" % [what, muzzle["t"], flight["t"], hit["t"], STEP_SEC, jolt * 1000.0])
		between(seen[seen.find(hit) + 12]["speed"], 0.27, 0.32, what + ": they fall slowly")
		eq(seen[seen.find(hit) + 12]["stands"], false, what + ": and do fall")
		_own_eyes(what)
		eq(mm.outro["step"], "board", what + ": the scoreboard is on time")
		_done()

func test_the_round_on_the_screen_flies_where_the_real_one_did() -> void:
	_watch("ffa", {"ffa_kills": 1})
	_fire("virote", 60.0) # the slowest there is: it falls more than a metre on the way
	_to_replay()
	var shot: Dictionary = cam.shot
	var from: Vector3 = shot["from"]
	var to: Vector3 = shot["to"]
	var worst := 0.0
	var looked := 0
	for f: Array in mm._rec:
		for bl: Dictionary in f[4]:
			if bl["owner"] == "a":
				var p: float = (bl["pos"] - from).dot(from.direction_to(to)) / float(shot["distance"])
				worst = maxf(worst, (bl["pos"] as Vector3).distance_to(BulletCam.at(shot, p)))
				looked += 1
	ok(looked >= 8, "the recording has the bolt in the air (%d pictures)" % looked)
	ok(worst < 0.03, "and it is never far from where it is drawn (%.0f mm)" % (worst * 1000.0))
	var arc: float = BulletCam.at(shot, 0.5).y - from.lerp(to, 0.5).y
	between(arc, db.bullet_drop("virote", shot["distance"]) * 0.25 - 0.001, db.bullet_drop("virote", shot["distance"]) * 0.25 + 0.001, "the top of its arc")
	ok(arc > 0.25, "which is to be seen (%.2f m)" % arc)
	ok(BulletCam.at(shot, 0.0).is_equal_approx(from) and BulletCam.at(shot, 1.0).is_equal_approx(to), "from the eye to the hit")
	_go(STEP_SEC - 0.1)
	# Once past the barrel, what is drawn is on that way and gets to the end of it
	for s in seen:
		if s["act"] == BulletCam.FLIGHT and float(s["p"]) > 0.15:
			if not ok((s["round"] as Vector3).distance_to(BulletCam.at(shot, s["p"])) < 0.02, "drawn off its way at %.2f" % s["p"]):
				break
	between(BulletCam.at({"from": from, "to": to, "weapon_id": "shrike", "distance": shot["distance"]}, 0.5).y, from.lerp(to, 0.5).y - 0.0001, from.lerp(to, 0.5).y + 0.0001, "a round that is there at once goes straight")
	_done()

func test_every_weapon_sends_its_own_round() -> void:
	_watch("ffa", {"ffa_kills": 1})
	const MAKES := {"virote": "Bolt", "brecha": "Slug", "fagulha": "Dart"}
	const LONG := {"Bullet": [0.045, 0.05], "Bolt": [0.45, 0.48], "Slug": [0.03, 0.034], "Dart": [0.058, 0.063]} # metres
	var guns := 0
	for id: String in db.WEAPONS:
		if db.WEAPONS[id]["slot"] == "melee":
			continue
		guns += 1
		var made := cam.build(id)
		eq(str(made.name), MAKES.get(id, "Bullet"), id + " fires its own kind")
		var metal: AABB
		for part: MeshInstance3D in made.get_node("Spin").get_children():
			if not (part.material_override is ShaderMaterial and (part.material_override as ShaderMaterial).shader.code.contains("blend_add")): # (light has no size)
				metal = part.mesh.get_aabb() if metal.size == Vector3.ZERO else metal.merge(part.mesh.get_aabb())
		between(metal.size.z, LONG[str(made.name)][0], LONG[str(made.name)][1], id + ": as long as a real one")
		ok(made.get_children().any(func(n: Node) -> bool: return n is MeshInstance3D and ((n as MeshInstance3D).material_override as ShaderMaterial).shader.code.contains("hint_screen_texture")), id + " pushes the air aside")
		eq((made.get_meta("vapour") as Array).size(), 1, id + " leaves a wake")
		made.free()
	eq(guns, 10, "guns")
	_done()

func test_it_bursts_out_of_every_wall_it_goes_through() -> void:
	_watch("ffa", {"ffa_kills": 1})
	for z: float in [10.0, 20.0]:
		mm.map.add_box(Vector3(-3, 0, z - 0.08), Vector3(3, 4, z + 0.08), false, "sheet")
	_fire("harrier", 30.0)
	_to_replay()
	eq(cam.shot["walls"].size(), 2, "the shot knows both walls")
	var am: Node = tree.root.get_node("AudioManager")
	am.fired.erase("impact")
	_go(STEP_SEC - 0.1)
	var from: Vector3 = cam.shot["from"]
	var far: float = cam.shot["distance"]
	var ends := func(end: String) -> Array: return cam.shot["walls"].map(func(w: Dictionary) -> float: return from.distance_to(w[end]))
	var flight := seen.filter(func(s: Dictionary) -> bool: return s["act"] in [BulletCam.MUZZLE, BulletCam.FLIGHT])
	for how: Array in [["struck", "enter"], ["pierced", "exit"]]:
		var at: Array = ends.call(how[1])
		ok(flight.all(func(s: Dictionary) -> bool: return s[how[0]] == at.filter(func(m: float) -> bool: return m <= float(s["p"]) * far).size()),
			"each wall is %s as the round gets there, neither before nor after" % how[0])
	eq([seen[-1]["pierced"], am.fired.get("impact", 0)], [2, 2], "both of them, and both are heard")
	for m: float in ends.call("exit"):
		var near := flight.filter(func(s: Dictionary) -> bool: return absf(float(s["p"]) * far - m) < 0.6).size()
		ok(near >= 20, "slow enough to be seen at the wall (%d pictures)" % near)
	_done()

## What a guest who fired it has of a shot: it left before the host judged it, so not whom it hit, only the way on through
## the wall behind them to the end of the map, and by the time they fall they have run on.
func test_a_guest_has_the_same_shot() -> void:
	for how: Array in [["fagulha", 0.0], ["fagulha", 1.3], ["harrier", 1.3]]:
		_watch("ffa", {"ffa_kills": 1})
		var what := "%s, %.1f m on" % how
		_fire(how[0], 30.0)
		var way := func(z: float) -> Dictionary: return {"enter": Vector3(0, 1.4, z), "exit": Vector3(0, 1.4, z - 0.16), "look": "sheet"}
		for e: Array in mm._rec_events:
			if e[1] == "shot_fired":
				e[0] -= 6.0
				e[2][3] = e[2][2] + (e[2][3] - e[2][2]).normalized() * 80.0
				e[2][4] = e[2][4].merged({"hit_id": "", "zone": "", "walls": [way.call(12.0), way.call(-8.0)]}, true)
		for f: Array in mm._rec:
			f[1]["c"]["pos"] += Vector3(how[1], 0, 0)
		_to_replay()
		var to: Vector3 = cam.shot.get("to", Vector3.INF)
		between(Vector2(to.x - how[1], to.z).length(), 0.1, 0.42, what + ": it ends on the body, where that is by then")
		ok(to.z > 0.05, what + ": on the side it came from")
		between(to.y, 0.8, 1.6, what + ": as high as it was aimed")
		eq(cam.shot.get("walls", []).size(), 1, what + ": through the wall before them, not the one behind")
		_go(STEP_SEC - 0.1)
		var hit := _first(BulletCam.HIT)
		ok(not hit.is_empty() and hit["stands"] and (hit["round"] as Vector3).distance_to(to) < 0.05, what + ": and who it is for stands until it is there")
		_done()

## A kill that is none of the bullet cam's: from start to end it is shown as it always was.
func _plain(what: String, kind: String, seconds: float) -> void:
	eq([mm.playback["active"], mm.playback["kind"], mm.playback.get("bullet_cam", false), cam.act], [true, kind, false, BulletCam.OFF], what + ": a plain killcam")
	between(mm.playback["hit_t"], 2.97, 3.03, what + ": three seconds before")
	between(mm.playback["duration"], 4.47, 4.53, what + ": and one and a half after")
	seen = []
	_go(seconds)
	ok(seen.all(func(s: Dictionary) -> bool: return s["act"] == BulletCam.OFF and not s["active"] and s["own"]), what + ": in the killer's eyes to the end")
	ok(not seen.any(func(s: Dictionary) -> bool: return s["killer"] and s["step"] != "board"), what + ": whose body is not drawn")
	eq([mm.playback_speed_override, mm.playback_hold_t], [-1.0, INF], what + ": at the usual speed")

func test_the_other_kills_are_shown_as_they_always_were() -> void:
	const LAST := {"ffa_kills": 1}
	for by: String in ["knife", "butterfly", "molly"]:
		_watch("ffa", LAST)
		_place("a", Vector3(0, 0, 9)) # (a blade is no gun however far away its owner is by then)
		_place("c", Vector3.ZERO)
		_go(3.2)
		mm.combatants["c"]["spawn_shield"] = 0.0
		mm._apply_damage("a", "c", 200, by, {}, mm.combatants["a"]["pos"], "body")
		_to_replay()
		_plain(by, "final", 7.0 if by == "knife" else 0.5)
		_done()
	_watch("ffa", LAST)
	_go(2.5)
	_fire("peregrine", 3.6)
	_to_replay()
	ok(mm.playback["shot"]["distance"] < 4.0, "the shot is known, and short")
	_plain("under four metres", "final", 7.0)
	_done()
	_watch("snd", {"rounds_to_win": 7})
	_go(2.5)
	_fire("peregrine", 40.0)
	eq(mm.outro["info"]["match_over"], false, "a round, not the match")
	_to_replay()
	_plain("the end of a round", "final", 7.0)
	_done()
	_watch("ffa", {"ffa_kills": 30})
	_go(2.5)
	var died := func(_name: String, _weapon: String, _far: float, killer: Vector3, _took: Array) -> void: pc.start_killcam(killer) # (as Main does it)
	mm.local_player_died.connect(died)
	_fire("peregrine", 40.0)
	for i in 180:
		if mm.playback["active"]:
			break
		_go(T)
	_plain("your own death", "killcam", 3.0)
	mm.local_player_died.disconnect(died)
	_done()
	# A shot this machine never heard of (someone who has just joined): there is nothing to follow
	_watch("ffa", LAST)
	_place("a", Vector3(0, 0, 40))
	_place("c", Vector3.ZERO)
	_go(3.2)
	mm.combatants["c"]["spawn_shield"] = 0.0
	mm._apply_damage("a", "c", 200, "peregrine", {}, mm.combatants["a"]["pos"], "body")
	_to_replay()
	_plain("a shot nobody saw", "final", 0.5)
	_done()
	for d: Array in [[3.99, false], [4.0, true], [90.0, true]]:
		eq(BulletCam.qualifies(true, {"distance": d[0]}), d[1], "%.2f m" % d[0])
	eq([BulletCam.qualifies(false, {"distance": 30.0}), BulletCam.qualifies(true, {})], [false, false], "not the last kill, or no shot")

func _own_eyes(what: String) -> void:
	eq(tree.root.get_camera_3d(), pc.camera, what + ": the player's own camera")
	eq([cam.act, mm.bullet_cam_active, mm.playback_speed_override, mm.playback_hold_t], [BulletCam.OFF, false, -1.0, INF], what + ": nothing of it is left in the match")
	eq([pc.vm_canvas.get_child(0).modulate.a, pc.viewmodel._scope._mat.get_shader_parameter(&"radius")], [1.0, null], what + ": nor on the weapon view")
	eq(cam.get_child_count(), 1, what + ": no round, no light, no ring stays behind")
	eq(tree.root.get_node("AudioManager")._loops.has("bullet_air"), false, what + ": silence")
	ok(fx.pools._sys.all(func(p: GPUParticles3D) -> bool: return p.speed_scale == 1.0), what + ": sparks at their own speed")

func test_whatever_ends_it_the_player_is_back_behind_their_own_eyes() -> void:
	_watch("ffa", {"ffa_kills": 1})
	_fire("peregrine", 40.0)
	_to_replay()
	var info: Dictionary = mm.outro["info"]
	var ways := {
		"playback_ended": func() -> void: mm.stop_playback(),
		"outro_step": func() -> void: mm.outro_step.emit("board", 4.0, info),
		"match_started": func() -> void: mm.match_started.emit("ffa", "ribeira"),
		"_exit_tree": func() -> void: tree.root.remove_child(cam),
		"stop_match": func() -> void: mm.stop_match(), # (what a lost connection comes to)
	}
	for way: String in ways:
		for act: int in [BulletCam.EYES, BulletCam.MUZZLE, BulletCam.FLIGHT, BulletCam.HIT]:
			if way == "stop_match" and act != BulletCam.FLIGHT: # (there is one match to stop)
				continue
			mm.stop_playback()
			mm.outro["t"] = 0.0
			mm._play_kill("final", info)
			for i in 400:
				if cam.act == act:
					break
				mm.outro["t"] += T
				_picture()
			for i in 5 if act != BulletCam.EYES else 0:
				_picture()
			eq([cam.act, mm.bullet_cam_active], [act, act != BulletCam.EYES], "in act %d" % act)
			ways[way].call()
			_own_eyes("%s in act %d" % [way, act])
			if way == "_exit_tree":
				eq(mm.bullet_cam_takes.is_valid(), false, "the match does not ask one that is gone")
				cam.free()
				_new_cam()
	_done()

## Along shots all over the real map, at every picture of the way.
func test_the_lens_keeps_out_of_the_walls_of_ribeira() -> void:
	_watch("ffa", {"ffa_kills": 1})
	var map := MapData.load_map("ribeira")
	var world := MapBuilder.new()
	world.map_id = "ribeira"
	tree.root.add_child(world)
	world._build_architecture(JSON.parse_string(FileAccess.get_file_as_string("res://assets/maps/ribeira.json")), Dressing.PROPS, -0.26, true)
	await tree.physics_frame
	await tree.physics_frame
	cam.bodies = {} # (nobody poses for these)
	var rnd := seeded(20261229)
	var pick := func() -> Vector3: return map.wp_pos[int(rnd.call() * map.wp_pos.size())]
	var open_air := 0
	var through := 0
	var sum := {"pictures": 0, "inside": 0, "near": 0, "hidden": 0, "flight": 0, "out_of_view": 0, "victim_lost": 0, "in_victim": 0, "together": INF, "plan": 0.0, "ms": 0.0, "jolt": 0.0, "jumps": 0, "walls": 0}
	for i in 20000:
		if open_air >= 40 and through >= 12:
			break
		var from: Vector3 = pick.call() + Vector3(0, MoveSim.EYE_HEIGHT, 0)
		var feet: Vector3 = pick.call()
		var to := feet + Vector3(0, 1.2, 0)
		var far := from.distance_to(to)
		if far < BulletCam.MIN_M or far > 70.0:
			continue
		var dir := from.direction_to(to)
		map.trace_bullet(from, dir, far + 0.6, db.WEAPONS["harrier"]["wall_penetration"])
		if map.tr_stop < far + 0.5: # (nor right against a wall on the way out: they could not stand there)
			continue
		var walls: Array = []
		for k in map.tr_walls.size():
			if map.tr_walls[k] < far:
				walls.append({"enter": from + dir * map.tr_walls[k], "exit": from + dir * map.tr_exits[k], "look": map.box_look[map.tr_wall_boxes[k]]})
		if (open_air >= 40) if walls.is_empty() else (through >= 12):
			continue
		if walls.is_empty(): open_air += 1
		else: through += 1
		_ride(from, to, feet, walls, sum)
	eq([open_air, through], [40, 12], "shots to look at")
	note("%d pictures of %d shots: nearer than 25 mm to a wall %d; of %d of the flight the round is behind something in %d, out of the picture in %d, and with whom it is for in at least %.0f a shot; worst step %.0f mm; planned in %.1f ms at most, %.1f at the trigger" % [
		sum["pictures"], open_air + through, sum["near"], sum["flight"], sum["hidden"], sum["out_of_view"], sum["together"], sum["jolt"] * 1000.0, sum["plan"], sum["ms"]])
	eq([sum["inside"], sum["near"]], [0, 0], "pictures from inside a wall, or with a corner of one in the lens")
	eq([sum["victim_lost"], sum["in_victim"]], [0, 0], "hits that are not in the picture, or seen from inside whom they hit")
	ok(sum["jolt"] < 0.09, "it never jumps in the open (%.0f mm)" % (sum["jolt"] * 1000.0))
	ok(sum["jumps"] <= sum["walls"] * 2, "and cuts once for a wall (%d pictures, %d walls)" % [sum["jumps"], sum["walls"]])
	ok(sum["hidden"] < sum["flight"] * 0.02, "the round is in sight (not in %d of %d)" % [sum["hidden"], sum["flight"]])
	ok(sum["out_of_view"] < sum["flight"] * 0.005, "and in the picture, all the way to the hit (not in %d)" % sum["out_of_view"])
	ok(sum["together"] >= 15, "whom it is for is in the same picture before it gets there (%.0f pictures)" % sum["together"])
	cam.bodies = bodies
	_done()
	world.free()

func _ride(from: Vector3, to: Vector3, feet: Vector3, walls: Array, sum: Dictionary) -> void:
	var space := cam.get_world_3d().direct_space_state
	var ball := PhysicsShapeQueryParameters3D.new()
	ball.shape = SphereShape3D.new()
	ball.shape.radius = 0.025
	ball.collision_mask = 1
	mm.combatants["c"]["pos"] = feet
	pc.camera.global_transform = Transform3D(Basis.looking_at(to - from), from)
	mm.playback = {"active": false, "kind": "final", "watch_id": "a", "victim_id": "c", "t": 1.0, "duration": 2.0, "speed": 1.0, "hit_t": 1.1, "bullet_cam": true,
		"shot": {"from": from, "to": to, "weapon_id": "harrier", "hit_zone": "body", "distance": from.distance_to(to), "walls": walls, "shot_t": 1.0}}
	mm.playback_hold_t = 1.09
	var t0 := Time.get_ticks_usec()
	cam._on_playback_started("final", "a")
	sum["plan"] = maxf(sum["plan"], (Time.get_ticks_usec() - t0) / 1000.0)
	t0 = Time.get_ticks_usec()
	cam._process(T)
	sum["ms"] = maxf(sum["ms"], (Time.get_ticks_usec() - t0) / 1000.0)
	sum["walls"] += walls.size()
	var before: Array[Vector3] = []
	var together := 0
	# (what the bars leave of the picture is as wide as ever, and two thirds as high)
	var in_picture := func(p: Vector3) -> bool:
		var seen: Vector3 = cam.camera.global_transform.affine_inverse() * p
		var half := tan(deg_to_rad(cam.camera.fov) * 0.5)
		return seen.z < -0.01 and absf(seen.x / seen.z) < half * 16.0 / 9.0 and absf(seen.y / seen.z) < half * 0.68
	for i in 330:
		cam._process(T)
		var eye: Vector3 = cam.camera.global_position
		var look: Vector3 = -cam.camera.global_basis.z
		sum["pictures"] += 1
		var here := PhysicsPointQueryParameters3D.new()
		here.position = eye
		here.collision_mask = 1
		sum["inside"] += int(not space.intersect_point(here, 1).is_empty())
		ball.transform.origin = eye
		sum["near"] += int(not space.intersect_shape(ball, 1).is_empty())
		var gone: float = cam.progress * from.distance_to(to)
		var in_wall := walls.any(func(w: Dictionary) -> bool: return gone > from.distance_to(w["enter"]) - 0.02 and gone < from.distance_to(w["exit"]) + 0.02)
		if cam.act == BulletCam.FLIGHT and not in_wall:
			sum["flight"] += 1
			var at: Vector3 = cam._round.global_position
			sum["hidden"] += int(not space.intersect_ray(PhysicsRayQueryParameters3D.create(eye, at, 1)).is_empty())
			sum["out_of_view"] += int(not in_picture.call(at))
			together += int(in_picture.call(at) and in_picture.call(to))
		if cam.act != BulletCam.MUZZLE:
			sum["in_victim"] += int(Vector2(eye.x - to.x, eye.z - to.z).length() < 0.6)
		if cam.act == BulletCam.HIT and cam._u < BulletCam.MUZZLE_SEC + cam._fly + 0.02:
			sum["victim_lost"] += int(rad_to_deg(look.angle_to(to - eye)) > 30.0 or not space.intersect_ray(PhysicsRayQueryParameters3D.create(eye, to, 1)).is_empty())
		if before.size() >= 2:
			var jolt := (eye - 2.0 * before[-1] + before[-2]).length()
			if walls.is_empty(): sum["jolt"] = maxf(sum["jolt"], jolt)
			else: sum["jumps"] += int(jolt > 0.1)
		before.append(eye)
	sum["together"] = minf(sum["together"], together)
	cam.stop()
