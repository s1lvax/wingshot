extends "res://tests/match_kit.gd"
## The bullet cam (scripts/game/BulletCam.gd): its four acts and their seconds, the way of the round and what it is made of,
## the walls it goes through, the kills that do not get one, the six ways it may be shown and which of them it is, where the
## lens may be on the real map and in the narrowest places, and that whatever ends it, the player is back behind their own
## eyes.

const STEP_SEC := 7.1 # of the outro: what all of it has to fit into
const SHAKE := 60.0   # degrees a second that the jolt of a shot or a hit may add to a turn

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
	cam.force_style = "classic_chase" # (the ways it may go have tests of their own: test_each_style_...)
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

## Search & Destroy: the last kill of every round has it, not only the match's, and the next round starts as if nothing had
## been. Twice over, with the HUD's own bars and metres, for the one who was hit and is up again for the next.
func test_every_round_of_search_and_destroy_ends_with_it_and_the_next_one_starts_clean() -> void:
	_watch("snd", {"rounds_to_win": 7})
	var hud := Hud.new()
	tree.root.add_child(hud)
	var bars: HudParts.Letterbox = hud.letterbox
	for n: int in [1, 2]:
		var what := "round %d" % n
		_until("live", 5.0)
		eq([mm.round_number, mm.score_attack], [n, n - 1], what)
		_fire("peregrine", 40.0)
		eq([mm.phase, mm.outro["info"]["match_over"]], ["round_end", false], what + ": decided, and the match goes on")
		seen = []
		for i in 600:
			if cam.act == BulletCam.FLIGHT:
				break
			_go(T)
		_go(0.3)
		await tree.create_timer(0.4).timeout # (the bars move with the frames of the screen)
		ok(mm.bullet_cam_active and bars.visible and bars.drawn > 0.95, what + ": the strips are drawn in (%.2f)" % bars.drawn)
		between(bars.metres, 1, 40, what + ": and the metres run down")
		for i in 600:
			if mm.outro["step"] == "board":
				break
			_go(T)
		var acts: Array = []
		for s in seen:
			if s["step"] == "replay" and not acts.has(s["act"]):
				acts.append(s["act"])
		eq(acts, [BulletCam.EYES, BulletCam.MUZZLE, BulletCam.FLIGHT, BulletCam.HIT], what + ": the four acts, in order")
		_own_eyes(what + ", on the scoreboard")
		seen = []
		for i in 600:
			if mm.phase == "buy":
				break
			_go(T)
		eq([mm.phase, mm.round_number, mm.combatants["c"]["alive"]], ["buy", n + 1, true], what + ": and then the next one")
		await tree.create_timer(0.4).timeout
		_go(0.2)
		ok(seen.all(func(s: Dictionary) -> bool: return s["own"] and s["act"] == BulletCam.OFF and not s["active"]), what + ": from the scoreboard on nothing but the player's own camera")
		_own_eyes(what + ", in the next one")
		eq([mm.playback["active"], bars.visible, bars.drawn, bars.metres], [false, false, 0.0, 0], what + ": no replay, no strips, no metres")
		ok(pc.camera.global_position.distance_to(mm.combatants["c"]["pos"] + Vector3(0, MoveSim.EYE_HEIGHT, 0)) < 0.05 and pc.viewmodel.is_visible_in_tree() and pc.vm_canvas.visible,
			what + ": up again, behind their own eyes, their weapon in the hands")
	hud.free()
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
	_fire("peregrine", 3.6)
	_to_replay()
	_plain("the end of a round, under four metres", "final", 7.0)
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
	eq(BulletCam.qualifies(false, {"distance": 30.0}, "snd"), true, "any round of Search & Destroy")
	eq([BulletCam.qualifies(false, {"distance": 30.0}, "ffa"), BulletCam.qualifies(false, {"distance": 30.0}), BulletCam.qualifies(true, {}), BulletCam.qualifies(false, {}, "snd"),
		BulletCam.qualifies(false, {"distance": 3.9}, "snd")], [false, false, false, false, false], "not the last kill anywhere else, no shot, too near")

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
		"round_started": func() -> void: mm.round_started.emit(2),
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

## ------------------------------------------------------------- the six ways

## A shot for the camera, with no match round it.
func _load_shot(from: Vector3, to: Vector3, more: Dictionary = {}) -> void:
	mm.combatants["c"]["pos"] = more.get("feet", to - Vector3(0, 1.2, 0))
	pc.camera.global_transform = Transform3D(Basis.looking_at(to - from), from)
	mm.playback = {"active": false, "kind": "final", "watch_id": "a", "victim_id": "c", "t": 1.0, "duration": 2.0, "speed": 1.0, "hit_t": 1.1, "bullet_cam": true, "tags": more.get("tags", []), "tick": more.get("tick", 1),
		"shot": {"from": from, "to": to, "weapon_id": more.get("weapon", "peregrine"), "hit_zone": "body", "distance": from.distance_to(to), "walls": more.get("walls", []), "shot_t": 1.0}}
	mm.playback_hold_t = 1.09

## The same, and every picture of it from the trigger to a second after the hit.
func _shown(style: String, from: Vector3, to: Vector3, more: Dictionary = {}) -> Array[Dictionary]:
	_load_shot(from, to, more)
	cam.force_style = style
	cam._on_playback_started("final", "a")
	var out: Array[Dictionary] = []
	for i in 268:
		cam._process(T)
		var lens := cam.camera
		out.append({"u": cam._u, "act": cam.act, "eye": lens.global_position, "way": -lens.global_basis.z, "turn": lens.global_basis.get_rotation_quaternion(), "up": lens.global_basis.y.y, "lean": absf(lens.global_basis.x.y),
			"lens": lens.global_transform, "fov": lens.fov, "round": cam._round.global_position, "part": cam._in, "clips": _clips(lens), "lit": _in_light()})
	cam.stop()
	return out

## Whether the lens is within the light that a Mythic trail leaves behind the round.
func _in_light() -> bool:
	var light: Array = cam._round.get_meta("trail", [])
	var f := cam._along(cam._gone(cam._u))
	var back := cam._round.global_position - cam.camera.global_position
	var behind := back.dot(f)
	if light.is_empty() or behind <= 0.0 or cam.act == BulletCam.HIT:
		return false
	var size := (light[0] as Node3D).global_basis
	var i := BulletCam.AURA.find_custom(func(r: Array) -> bool: return float(r[0]) * size.z.length() >= behind)
	return float(BulletCam.AURA[i][1]) * size.x.length() > maxf((back - f * behind).length(), 0.006) # (a thread of it there may be)

## Something the lens has to keep out of (the ground of a test match is only there for bodies).
func _solid(a: Vector3, b: Vector3) -> void:
	var body := StaticBody3D.new()
	var shape := CollisionShape3D.new()
	shape.shape = BoxShape3D.new()
	shape.shape.size = b - a
	body.position = (a + b) * 0.5
	body.add_child(shape)
	scene.add_child(body)

## How many of the lens and the four corners the picture begins at are inside something.
func _clips(lens: Camera3D) -> int:
	var dot := PhysicsPointQueryParameters3D.new()
	dot.collision_mask = 1
	var high := tan(deg_to_rad(lens.fov) * 0.5) * lens.near
	var n := 0
	for at: Vector3 in [Vector3.ZERO, Vector3(1, 1, 0), Vector3(-1, 1, 0), Vector3(1, -1, 0), Vector3(-1, -1, 0)]:
		dot.position = lens.global_transform * (Vector3(at.x * high * 16.0 / 9.0, at.y * high, -lens.near) if at != Vector3.ZERO else at)
		n += int(not lens.get_world_3d().direct_space_state.intersect_point(dot, 1).is_empty())
	return n

## (what the bars leave of the picture is as wide as ever, and two thirds as high: the one below is the taller)
static func _in_picture(lens: Transform3D, fov: float, p: Vector3) -> bool:
	var at := lens.affine_inverse() * p
	var half := tan(deg_to_rad(fov) * 0.5)
	return at.z < -0.01 and absf(at.x / at.z) < half * 16.0 / 9.0 and absf(at.y / at.z + half * 0.049) < half * 0.693

## Degrees a second the picture turns by at the most, but for the cuts.
static func _turns(shown: Array[Dictionary]) -> float:
	var most := 0.0
	for i in range(1, shown.size()):
		if shown[i]["part"] == shown[i - 1]["part"] and (shown[i]["eye"] as Vector3).distance_to(shown[i - 1]["eye"]) < 1.2:
			most = maxf(most, rad_to_deg((shown[i]["turn"] as Quaternion).angle_to(shown[i - 1]["turn"])) / T)
	return most

func test_what_kind_of_kill_it_was_says_how_it_is_shown() -> void:
	const FOUR := ["classic_chase", "spiral_orbit", "ground_skim", "incoming_pull"]
	var wall := [{"enter": Vector3.ZERO, "exit": Vector3.ONE, "look": "brick"}]
	# [what, weapon, metres, tags, walls, with a Mythic trail, the odds of the arc, of the spiral]
	for how: Array in [
		["a long shot", "peregrine", 40.0, ["LONGSHOT"], [], false, 0.0, 3.0 / 11.0],
		["with a trail to see", "peregrine", 40.0, [], [], true, 0.0, 5.0 / 13.0],
		["near", "merlin", 11.9, [], [], false, 2.0 / 3.0, 1.0 / 18.0],
		["not so near", "merlin", 12.0, [], [], false, 0.0, 3.0 / 11.0],
		["in the air", "harrier", 60.0, ["MIDAIR"], [], false, 2.0 / 3.0, 1.0 / 11.0],
		["along a wall", "harrier", 60.0, ["WALLRUN"], [], false, 2.0 / 3.0, 1.0 / 11.0],
		["a quickscope", "merlin", 24.0, ["QUICKSCOPE"], [], false, 2.0 / 3.0, 1.0 / 11.0],
		["a quickscope from afar", "merlin", 25.0, ["QUICKSCOPE"], [], false, 0.0, 3.0 / 11.0],
		["a slug", "brecha", 20.0, [], [], false, 2.0 / 3.0, 1.0 / 11.0],
		["a dart", "fagulha", 20.0, [], [], false, 2.0 / 3.0, 1.0 / 11.0],
		["a bolt", "virote", 20.0, [], [], false, 2.0 / 3.0, 1.0 / 11.0],
		["a bolt from afar", "virote", 30.0, [], [], false, 0.0, 3.0 / 11.0],
	]:
		var odds := BulletCam.odds({"weapon_id": how[1], "distance": how[2], "walls": how[4]}, how[3], how[5])
		var all := 0.0
		for id: String in odds:
			ok(id in BulletCam.STYLES, "%s: %s is one of them" % [how[0], id])
			all += odds[id]
		ok(FOUR.all(func(id: String) -> bool: return odds.get(id, 0.0) > 0.0) and not odds.has("wallbang_breach"), "%s: any of the four, and no breach without a wall" % how[0])
		between(odds.get("kinetic_arc", 0.0) / all, how[6] - 0.001, how[6] + 0.001, "%s: the arc round the shooter" % how[0])
		between(odds["spiral_orbit"] / all, how[7] - 0.001, how[7] + 0.001, "%s: the spiral" % how[0])
	for tags: Array in [[], ["WALLBANG"], ["MIDAIR", "QUICKSCOPE"]]:
		eq(BulletCam.odds({"weapon_id": "brecha", "distance": 6.0, "walls": wall}, tags, true), {"wallbang_breach": 1.0}, "through a wall it is the breach, whatever else it was")

func test_never_the_same_way_twice_running() -> void:
	_watch("ffa", {"ffa_kills": 1})
	cam.force_style = ""
	cam._trail = {}
	var wall := [{"enter": Vector3(0, 1.4, 20.1), "exit": Vector3(0, 1.4, 19.9), "look": "brick"}]
	var draw := func(n: int, more: Dictionary, before: String) -> Array[String]:
		_load_shot(Vector3(0, 1.62, 40), Vector3(0, 1.2, 0), more.merged({"tick": n}))
		cam.shot = mm.playback["shot"]
		cam.last_style = before
		return cam._choices()
	# Each style's share of a long night, and never two of them in a row
	for how: Array in [[{}, {"classic_chase": 0.21, "spiral_orbit": 0.26, "ground_skim": 0.26, "incoming_pull": 0.26}], [{"tags": ["MIDAIR"]}, {"kinetic_arc": 0.41}]]:
		var count := {}
		var before := ""
		var twice := 0
		for n in 700:
			var ways: Array[String] = draw.call(n * 7, how[0], before)
			twice += int(before in ways)
			before = ways[0]
			count[before] = int(count.get(before, 0)) + 1
		eq(twice, 0, "the one before is not among those that are tried")
		for id: String in how[1]:
			between(count.get(id, 0) / 700.0, how[1][id] - 0.05, how[1][id] + 0.05, "%s: %s" % [how[0], id])
		ok(not count.has("wallbang_breach"), "no breach where there is no wall")
	# One wall after the other: the breach, and in between the two that go along with the round
	var before := ""
	for n in 12:
		var ways: Array[String] = draw.call(n, {"walls": wall}, before)
		eq(ways[0], "wallbang_breach" if n % 2 == 0 else "classic_chase", "wall number %d" % n)
		before = ways[0]
	eq(draw.call(1, {"walls": wall}, "classic_chase"), ["wallbang_breach", "spiral_orbit"] as Array[String], "after the classic")
	# On every machine that saw the same kills
	for n in 40:
		eq(draw.call(n, {}, "ground_skim"), draw.call(n, {}, "ground_skim"), "the same kill, the same way")
	# What was asked for is shown, twice running as well; what there is not is as if nobody had asked
	for id: String in BulletCam.STYLES:
		cam.force_style = id
		eq([draw.call(3, {}, id), draw.call(3, {"walls": wall}, id)], [[id] as Array[String], [id] as Array[String]], id + " when it is asked for")
	cam.force_style = "no_such_style"
	eq(draw.call(5, {}, "classic_chase"), (func() -> Array[String]:
		cam.force_style = ""
		return draw.call(5, {}, "classic_chase")).call(), "one there is not is not asked for")
	# And with the pictures: what was before is what was really seen, not what was only got ready
	cam.last_style = ""
	var shown: Array[String] = []
	for n in 6:
		_shown("", Vector3(0, 1.62, 40), Vector3(0, 1.2, 0), {"tick": n})
		eq(cam.last_style, cam.style, "it is remembered")
		shown.append(cam.style)
	ok(range(1, 6).all(func(i: int) -> bool: return shown[i] != shown[i - 1]), "no two in a row: %s" % ", ".join(shown))
	var was := cam.last_style
	_load_shot(Vector3(0, 1.62, 40), Vector3(0, 1.2, 0), {"tick": 99})
	cam._on_playback_started("final", "a")
	cam.stop()
	eq(cam.last_style, was, "one that ended before the trigger was not shown")
	_done()

## The same four acts and the same seconds, whoever fired what, with anything Mythic on that there is: the match, the frame
## round the picture and the sound go by those.
func test_every_style_has_the_same_acts_and_wears_what_is_mythic() -> void:
	# weapon: [style, trail, kill effect]...
	const SHOWN := {
		"peregrine": [["classic_chase", "solar_arc", "arc_pulse"], ["spiral_orbit", "void_ribbon", "void_dissolve"], ["ground_skim", "ember_wake", "golden_ash"], ["incoming_pull", "plasma_storm", "void_dissolve"], ["wallbang_breach", "solar_arc", "golden_ash"], ["kinetic_arc", "", ""]],
		"virote": [["kinetic_arc", "plasma_storm", "arc_pulse"], ["ground_skim", "", ""]],
		"brecha": [["incoming_pull", "", ""]],
		"fagulha": [["spiral_orbit", "", ""]],
	}
	var worn := {}
	for weapon: String in SHOWN:
		_watch("ffa", {"ffa_kills": 1})
		_fire(weapon, 18.0)
		_to_replay()
		var info: Dictionary = mm.outro["info"]
		for how: Array in SHOWN[weapon]:
			var what := "%s, %s, %s, %s" % [weapon, how[0], how[1], how[2]]
			mm.stop_playback()
			mm.combatants["a"]["mythic"] = {"trail": how[1], "kill": how[2], "banner": "event_horizon"}
			cam.force_style = how[0]
			mm.outro["t"] = 0.0
			mm._play_kill("final", info)
			eq([cam.style, cam._trail.get("name", ""), (cam._round.get_meta("vapour") as Array).size() > 1], [how[0], MythicCatalog.about("trail", how[1]).get("name", ""), how[1] != ""], what + ": the round wears it")
			seen = []
			var fell := false
			var burnt := 0 # pictures with the lens in the light behind the round,
			var twice := 0 # and with the one off the crossbow beside it
			var bright: float = 0.052 * (2.0 if weapon == "virote" else 1.0)
			for i in roundi(STEP_SEC / T) - 2:
				mm.outro["t"] += T
				_picture()
				fx._update_falls(T)
				var rail: Array = (bodies["a"] as BotController).avatar._arms.gun.parts.get("bolt_arrow", [])
				twice += int(cam.act in [BulletCam.MUZZLE, BulletCam.FLIGHT] and cam._u > 0.0 and not rail.is_empty() and (rail[1] as Node3D).visible)
				fell = fell or (cam.act == BulletCam.HIT and fx._falls.any(func(f: MeshInstance3D) -> bool: return f.visible))
				if cam.act == BulletCam.FLIGHT:
					var f := cam._along(cam._gone(cam._u))
					var back := cam._round.global_position - cam.camera.global_position
					var along := back.dot(f)
					burnt += int(along > 0.0 and (back - f * along).length() < bright * cam._round.global_basis.x.length() * minf(1.0, 0.25 + along / 2.6) + 0.03)
			var acts: Array = []
			for s in seen:
				if not acts.has(s["act"]):
					acts.append(s["act"])
			eq(acts, [BulletCam.EYES, BulletCam.MUZZLE, BulletCam.FLIGHT, BulletCam.HIT], what + ": the acts, in order")
			var muzzle := _first(BulletCam.MUZZLE)
			var flight := _first(BulletCam.FLIGHT)
			var hit := _first(BulletCam.HIT)
			between(muzzle["t"], 1.45, 1.58, what + ": the trigger")
			between(flight["t"] - muzzle["t"], 0.63, 0.69, what + ": out of the muzzle")
			between(hit["t"] - flight["t"], 2.57, 2.95, what + ": the flight")
			ok(STEP_SEC - float(hit["t"]) >= 1.95, what + ": and time to see them fall (%.2f s)" % (STEP_SEC - float(hit["t"])))
			ok((muzzle["eye"] as Transform3D).is_equal_approx(muzzle["mine"]), what + ": it begins with what the killer saw")
			eq(fell, how[2] != "", what + ": the kill effect about them as they fall")
			eq(burnt, 0, what + ": the lens is never in the light behind the round")
			eq(twice, 0, what + ": and there is one round in the air, not two")
			worn[how[1]] = true
			worn[how[2]] = true
			mm.stop_playback()
			_own_eyes(what)
		_done()
	for id: String in MythicCatalog.TRAILS.keys() + MythicCatalog.KILLS.keys():
		ok(worn.has(id), id + " has been seen")

func test_each_style_shows_what_it_is_there_for() -> void:
	_watch("ffa", {"ffa_kills": 1})
	_solid(Vector3(-60, -1, -60), Vector3(60, 0, 60))
	_solid(Vector3(20, 0, 14.9), Vector3(32, 5, 15.1)) # (a wall beside the others' way, for the breach)
	await tree.physics_frame
	await tree.physics_frame
	cam.bodies = {}
	var from := Vector3(0, 1.62, 30)
	var to := Vector3(0, 1.2, 0)
	var f := from.direction_to(to)
	var far := from.distance_to(to)
	var beside := func(s: Dictionary) -> float: return (s["round"] - s["eye"]).normalized().dot(f) # 1 = right behind it, 0 = beside it, -1 = before it
	var in_flight := func(s: Dictionary) -> bool: return s["act"] in [BulletCam.MUZZLE, BulletCam.FLIGHT] and s["u"] > 0.5
	var shown := {}
	for id: String in BulletCam.STYLES:
		var off := Vector3(26, 0, 0) if id == "wallbang_breach" else Vector3.ZERO
		var through := [{"enter": from.lerp(to, 14.9 / 30.0) + off, "exit": from.lerp(to, 15.1 / 30.0) + off, "look": "brick"}] if id == "wallbang_breach" else []
		var pictures := _shown(id, from + off, to + off, {"walls": through})
		shown[id] = pictures
		eq(cam.style, id, id + " is the one shown")
		eq(pictures.reduce(func(n: int, s: Dictionary) -> int: return n + int(s["clips"]), 0), 0, id + ": nothing in the lens")
		ok(_turns(pictures) <= BulletCam.TURN.x + SHAKE, id + ": no faster than an eye can follow (%.0f degrees a second)" % _turns(pictures))
		var hit: Dictionary = pictures[pictures.find_custom(func(s: Dictionary) -> bool: return s["act"] == BulletCam.HIT)]
		ok(_in_picture(hit["lens"], hit["fov"], to + off) and hit["up"] > 0.96, id + ": the hit is in the picture, and that is level")
		ok(pictures.all(func(s: Dictionary) -> bool: return not in_flight.call(s) or (id == "wallbang_breach" and s["part"] == 0) or _in_picture(s["lens"], s["fov"], s["round"])), id + ": and the round all the way there")
	# The classic: close along the side of the round
	var side: Array = shown["classic_chase"].filter(func(s: Dictionary) -> bool: return in_flight.call(s) and absf(beside.call(s)) < 0.3)
	ok(side.any(func(s: Dictionary) -> bool: return (s["round"] as Vector3).distance_to(s["eye"]) < 0.36), "the classic is close beside the round")
	# The spiral: once round it, and the world goes over
	var turned := _goes_round(shown["spiral_orbit"].filter(in_flight), f)
	ok(turned > 330.0, "the spiral goes all the way round it (%.0f degrees)" % turned)
	ok(shown["spiral_orbit"].any(func(s: Dictionary) -> bool: return s["up"] < -0.9), "and over")
	ok(_goes_round(shown["classic_chase"].filter(in_flight), f) < 120.0, "which the classic does not")
	# The skim: down on the ground, looking up, as the round comes over it
	var skim: Array = shown["ground_skim"].filter(in_flight)
	var over: Dictionary = skim.reduce(func(a: Dictionary, b: Dictionary) -> Dictionary: return a if absf(beside.call(a)) < absf(beside.call(b)) else b)
	between((over["eye"] as Vector3).y, 0.1, 0.5, "the skim is right above the ground as the round goes over it")
	ok((over["round"] as Vector3).y - (over["eye"] as Vector3).y > 0.8 and (over["way"] as Vector3).y > 0.15, "looking up at it")
	ok(beside.call(skim[skim.size() / 5]) < -0.8 and beside.call(skim[-1]) > 0.3, "it comes towards the lens and goes away from it")
	# The incoming one: from beyond them, back to the muzzle; by the lens, and round after it
	var coming: Array = shown["incoming_pull"].filter(in_flight)
	ok((coming[0]["eye"] as Vector3).z < -0.4 and (coming[0]["eye"] as Vector3).distance_to(to) < 2.6, "the incoming one begins over the shoulder of whom it is for")
	ok((coming[0]["way"] as Vector3).dot(f) < -0.95 and _in_picture(coming[0]["lens"], coming[0]["fov"], from), "and sees who fired")
	var by := coming.find_custom(func(s: Dictionary) -> bool: return beside.call(s) > 0.0)
	ok(by > 30 and coming.slice(0, by - 20).all(func(s: Dictionary) -> bool: return (s["way"] as Vector3).dot(f) < -0.8), "up the way until the round is there (%d pictures)" % by)
	between(coming.slice(by - 6, by + 6).map(func(s: Dictionary) -> float: return (s["round"] as Vector3).distance_to(s["eye"])).min(), 0.3, 0.7, "which goes by close to the lens")
	ok((coming[-1]["way"] as Vector3).dot(((to - coming[-1]["eye"]) as Vector3).normalized()) > 0.9, "and the lens after it, to the hit")
	# The breach: at the wall behind the round, cut, and on the far side the hole it comes out of
	var breach: Array = shown["wallbang_breach"]
	var cut := breach.find_custom(func(s: Dictionary) -> bool: return s["part"] == 1)
	between((breach[cut - 1]["eye"] as Vector3).z - 15.1, 0.05, 0.7, "the breach throws the lens at the wall")
	between(14.9 - (breach[cut]["eye"] as Vector3).z, 0.8, 3.0, "and has it wait on the far side")
	var hole := from.lerp(to, 15.1 / 30.0) + Vector3(26, 0, 0)
	ok(_in_picture(breach[cut]["lens"], breach[cut]["fov"], hole) and (breach[cut]["way"] as Vector3).dot(f) < -0.3, "looking back at where it comes out")
	ok(breach.slice(cut).filter(func(s: Dictionary) -> bool: return s["act"] == BulletCam.FLIGHT and _in_picture(s["lens"], s["fov"], hole) and (s["round"] as Vector3).z < 14.9).size() >= 8, "and sees it come")
	# The arc: round the shooter while the round hangs before the muzzle, onto the line of the barrel, and after it
	var arc: Array = shown["kinetic_arc"].filter(in_flight)
	var hangs := arc.filter(func(s: Dictionary) -> bool: return (s["round"] as Vector3).distance_to(from) < 2.3)
	var bearing := func(s: Dictionary) -> float: return rad_to_deg(Vector2(s["eye"].x - from.x, s["eye"].z - from.z).angle_to(Vector2(0, 1)))
	var swept: float = hangs.map(bearing).max() - hangs.map(bearing).min()
	ok(hangs.size() >= 40 and swept > 70.0, "the arc goes %.0f degrees round who fires as the round hangs there (%d pictures)" % [swept, hangs.size()])
	ok(hangs.slice(0, 36).all(func(s: Dictionary) -> bool: return _in_picture(s["lens"], s["fov"], from - Vector3(0, 0.1, 0))), "with both of them in the picture")
	ok(arc.filter(func(s: Dictionary) -> bool: return beside.call(s) > 0.9 and (s["round"] as Vector3).distance_to(from) > 5.0).size() >= 25, "and then straight down the barrel after it")
	var low := func(pictures: Array[Dictionary]) -> float: return pictures.filter(func(s: Dictionary) -> bool: return s["u"] > 0.5 and s["u"] < 1.1).map(func(s: Dictionary) -> float: return s["eye"].y).min()
	var up := Vector3(0, 3, 0)
	ok(low.call(_shown("kinetic_arc", from + up, to, {"tags": ["MIDAIR"]})) < low.call(_shown("kinetic_arc", from + up, to)) - 0.3, "from further down at somebody in the air")
	_done()

## Degrees the lens goes round the way of the round, from one end of its swing to the other.
static func _goes_round(shown: Array, f: Vector3) -> float:
	var sum := 0.0
	var least := 0.0
	var most := 0.0
	for i in range(1, shown.size()):
		var a: Vector3 = (shown[i - 1]["eye"] - shown[i - 1]["round"] as Vector3).slide(f)
		var b: Vector3 = (shown[i]["eye"] - shown[i]["round"] as Vector3).slide(f)
		sum += a.signed_angle_to(b, f)
		least = minf(least, sum)
		most = maxf(most, sum)
	return rad_to_deg(most - least)

## Somebody whom a picture that turns makes ill: no style leans, shakes or goes over, and none turns as fast.
func test_with_reduce_motion_every_style_is_a_quiet_one() -> void:
	_watch("ffa", {"ffa_kills": 1})
	_solid(Vector3(-60, -1, -60), Vector3(60, 0, 60))
	await tree.physics_frame
	await tree.physics_frame
	cam.bodies = {}
	var was: bool = GameConfig.reduce_motion
	var from := Vector3(3, 1.62, 26)
	var to := Vector3(0, 1.2, 0)
	for id: String in BulletCam.STYLES:
		GameConfig.reduce_motion = false
		var loud := _shown(id, from, to)
		GameConfig.reduce_motion = true
		var quiet := _shown(id, from, to)
		var lean := func(pictures: Array[Dictionary]) -> float: return rad_to_deg(asin(pictures.map(func(s: Dictionary) -> float: return s["lean"]).max()))
		ok(lean.call(quiet) < 2.0 and quiet.all(func(s: Dictionary) -> bool: return s["up"] > 0.5), "%s: the horizon stays level (%.1f degrees)" % [id, lean.call(quiet)])
		ok(lean.call(loud) > 3.0, "%s: which it does not without it (%.1f)" % [id, lean.call(loud)])
		ok(_turns(quiet) <= BulletCam.TURN.y + 1.0, "%s: it turns slowly (%.0f degrees a second)" % [id, _turns(quiet)])
		var shakes := func(pictures: Array[Dictionary]) -> int: # pictures in which it turns back on itself just after the hit
			var after := pictures.filter(func(s: Dictionary) -> bool: return s["act"] == BulletCam.HIT)
			return range(2, 12).filter(func(i: int) -> bool: return (after[i]["way"] - after[i - 1]["way"] as Vector3).dot(after[i - 1]["way"] - after[i - 2]["way"]) < 0.0).size()
		eq(shakes.call(quiet), 0, id + ": nothing shakes")
		ok(shakes.call(loud) > 0, id + ": which it does without it")
		var hit: Dictionary = quiet[quiet.find_custom(func(s: Dictionary) -> bool: return s["act"] == BulletCam.HIT)]
		ok(_in_picture(hit["lens"], hit["fov"], to), id + ": and the hit is in the picture all the same")
		eq(quiet.map(func(s: Dictionary) -> int: return s["act"]), loud.map(func(s: Dictionary) -> int: return s["act"]), id + ": as long as ever")
	GameConfig.reduce_motion = true
	var round_it := _goes_round(_shown("spiral_orbit", from, to).filter(func(s: Dictionary) -> bool: return s["act"] == BulletCam.FLIGHT), from.direction_to(to))
	between(round_it, 40.0, 110.0, "the spiral swings over the round instead of going about it")
	ok(_shown("incoming_pull", from, to).filter(func(s: Dictionary) -> bool: return s["u"] > 0.3).all(func(s: Dictionary) -> bool: return (s["round"] - s["eye"] as Vector3).dot(from.direction_to(to)) < 0.0), "and nothing flies past the lens")
	GameConfig.reduce_motion = was
	_done()

## A passage no wider than two shoulders, a loft with the roof on one's head, an underground station five and a half metres
## high with its columns and the drop to the rails, a wall with a hole in it as wide as a hand: closed boxes, which the lens
## has to stay in, and out of the light behind a Mythic round.
func test_the_lens_stays_in_the_narrowest_places() -> void:
	const PLACES := {
		"passage": [Vector3(-0.65, 0, -3), Vector3(0.65, 2.4, 25), Vector3(-0.3, 1.62, 23), Vector3(0.3, 1.2, 0)],
		"loft": [Vector3(-4, 0, -3), Vector3(4, 1.85, 19), Vector3(-2.5, 1.62, 17), Vector3(1.5, 1.2, 0)],
		"station": [Vector3(-5, -1.1, -4), Vector3(9, 4.4, 40), Vector3(-3.8, 1.62, 36), Vector3(2.6, 1.2, 0)],
		"loophole": [Vector3(-3, 0, -3), Vector3(3, 3, 25), Vector3(0, 1.62, 23), Vector3(0, 1.2, 0)],
	}
	_watch("ffa", {"ffa_kills": 1})
	var n := 0
	for name: String in PLACES:
		var at := Vector3(60.0 * n, 0, 0)
		var a: Vector3 = PLACES[name][0] + at
		var b: Vector3 = PLACES[name][1] + at
		for i in 3: # two metres of stone on every side
			var out := Vector3.ZERO
			out[i] = 2.0
			var wide := Vector3(2, 2, 2) - out
			_solid(a - out - wide, Vector3(a.x if i == 0 else b.x + wide.x, a.y if i == 1 else b.y + wide.y, a.z if i == 2 else b.z + wide.z))
			_solid(Vector3(b.x if i == 0 else a.x - wide.x, b.y if i == 1 else a.y - wide.y, b.z if i == 2 else a.z - wide.z), b + out + wide)
		if name == "station":
			_solid(a, Vector3(at.x + 4.5, 0, b.z)) # the platform, with the rails beside it
			for z in 6:
				_solid(at + Vector3(-1.9, 0, 5.2 + z * 6.0), at + Vector3(-1.3, 4.4, 5.8 + z * 6.0))
				_solid(at + Vector3(3.2, 0, 2.2 + z * 6.0), at + Vector3(3.8, 4.4, 2.8 + z * 6.0))
		if name == "loophole":
			for y: float in [-3.0, 0.11]:
				_solid(at + Vector3(-3, 1.40 + y, 11.0), at + Vector3(3, 1.40 + y + 2.89, 11.4))
			for x: float in [-3.0, 0.11]:
				_solid(at + Vector3(x, 1.2, 11.0), at + Vector3(x + 2.89, 1.6, 11.4))
		n += 1
	await tree.physics_frame
	await tree.physics_frame
	cam.bodies = {}
	var was: bool = GameConfig.reduce_motion
	mm.combatants["a"]["mythic"] = {"trail": "plasma_storm", "kill": "", "banner": ""}
	n = 0
	for name: String in PLACES:
		var at := Vector3(60.0 * n, 0, 0)
		var room := AABB(PLACES[name][0] + at, PLACES[name][1] - PLACES[name][0])
		for calm: bool in [false, true]:
			GameConfig.reduce_motion = calm
			for id: String in BulletCam.STYLES + ([""] as Array[String]) if not calm else BulletCam.CALM.keys():
				var shown := _shown(id, PLACES[name][2] + at, PLACES[name][3] + at, {"tick": n})
				var what := "%s, %s%s" % [name, id if id != "" else "whatever fits (%s)" % cam.style, ", quiet" if calm else ""]
				eq([shown.filter(func(s: Dictionary) -> bool: return not room.has_point(s["eye"])).size(), shown.filter(func(s: Dictionary) -> bool: return s["clips"] > 0).size()], [0, 0], what + ": pictures from outside, and with a wall in the lens")
				var flight := shown.filter(func(s: Dictionary) -> bool: return s["act"] == BulletCam.FLIGHT)
				var lost := flight.filter(func(s: Dictionary) -> bool: return not _in_picture(s["lens"], s["fov"], s["round"])).size()
				eq(shown.filter(func(s: Dictionary) -> bool: return s["lit"]).size(), 0, what + ": never in the light behind the round")
				ok(lost <= flight.size() * 0.02, what + ": the round is in the picture (not in %d of %d)" % [lost, flight.size()])
				ok(_turns(shown) <= (BulletCam.TURN.y + 1.0 if calm else BulletCam.TURN.x + SHAKE), what + ": it turns no faster there (%.0f)" % _turns(shown))
		n += 1
	GameConfig.reduce_motion = was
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
	const NONE := {"pictures": 0, "inside": 0, "near": 0, "hidden": 0, "flight": 0, "out_of_view": 0, "cut_off": 0, "victim_lost": 0, "in_victim": 0, "together": INF, "plan": 0.0, "ms": 0.0, "jolt": 0.0, "jumps": 0, "walls": 0, "turn": 0.0}
	var sum := NONE.duplicate()
	var shots: Array = [[], []] # in the open, and through something: [from, to, feet, walls]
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
		shots[int(not walls.is_empty())].append([from, to, feet, walls])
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
	# The other ways, along some of the same shots: as they are, the quiet ones, and whatever a kill brings
	var was: bool = GameConfig.reduce_motion
	for how: Array in [["spiral_orbit", 6, 2], ["ground_skim", 6, 0], ["incoming_pull", 6, 0], ["wallbang_breach", 0, 8], ["kinetic_arc", 6, 0], ["", 10, 4],
			["spiral_orbit", 3, 1, "quiet"], ["ground_skim", 4, 0, "quiet"], ["incoming_pull", 4, 0, "quiet"], ["kinetic_arc", 3, 0, "quiet"]]:
		var quiet := how.size() > 3
		GameConfig.reduce_motion = quiet
		cam.force_style = how[0]
		sum = NONE.duplicate()
		for kind in 2:
			for i: int in how[kind + 1]:
				_ride.callv((shots[kind][(i * 3 + int(quiet)) % shots[kind].size()] as Array) + [sum])
		var what := "%s%s" % [how[0] if how[0] != "" else "whatever comes", ", quiet" if quiet else ""]
		note("%s, %d pictures: the round behind something in %d of %d, together in at least %.0f a shot, an end of it out of the picture in %d, worst step %.0f mm, %.0f degrees a second" % [what, sum["pictures"], sum["hidden"], sum["flight"], sum["together"], sum["cut_off"], sum["jolt"] * 1000.0, sum["turn"]])
		eq([sum["inside"], sum["near"]], [0, 0], what + ": pictures from inside a wall, or with a corner of one in the lens")
		eq([sum["victim_lost"], sum["in_victim"]], [0, 0], what + ": hits that are not in the picture, or seen from inside whom they hit")
		ok(sum["jolt"] < 0.1 and sum["jumps"] <= sum["walls"] * 2, "%s: it jumps for a wall and else never (%.0f mm, %d pictures)" % [what, sum["jolt"] * 1000.0, sum["jumps"]])
		ok(sum["hidden"] <= sum["flight"] * (0.02 if how[0] == "" else 0.1), "%s: the round is in sight (not in %d of %d)" % [what, sum["hidden"], sum["flight"]])
		ok(sum["out_of_view"] < sum["flight"] * 0.005 and sum["cut_off"] < sum["flight"] * 0.06, "%s: and in the picture (not in %d), from end to end (not in %d)" % [what, sum["out_of_view"], sum["cut_off"]])
		ok(sum["together"] >= 15, "%s: with whom it is for (%.0f pictures)" % [what, sum["together"]])
		ok(sum["turn"] <= (BulletCam.TURN.y + 1.0 if quiet else BulletCam.TURN.x + SHAKE), "%s: it turns no faster than it may (%.0f)" % [what, sum["turn"]])
	# (nobody gets these three through a wall, but whoever asks for them keeps out of it all the same)
	GameConfig.reduce_motion = false
	sum = NONE.duplicate()
	for i in 6:
		cam.force_style = ["ground_skim", "incoming_pull", "kinetic_arc"][i % 3]
		_ride.callv((shots[1][i * 2] as Array) + [sum])
	eq([sum["inside"], sum["near"], sum["victim_lost"], sum["in_victim"]], [0, 0, 0, 0], "through a wall in a way that is not for walls")
	GameConfig.reduce_motion = was
	cam.bodies = bodies
	_done()
	world.free()

func _ride(from: Vector3, to: Vector3, feet: Vector3, walls: Array, sum: Dictionary) -> void:
	var space := cam.get_world_3d().direct_space_state
	var ball := PhysicsShapeQueryParameters3D.new()
	ball.shape = SphereShape3D.new()
	ball.shape.radius = 0.025
	ball.collision_mask = 1
	_load_shot(from, to, {"feet": feet, "walls": walls, "weapon": "harrier", "tick": int(sum["pictures"])})
	var t0 := Time.get_ticks_usec()
	cam._on_playback_started("final", "a")
	sum["plan"] = maxf(sum["plan"], (Time.get_ticks_usec() - t0) / 1000.0)
	t0 = Time.get_ticks_usec()
	cam._process(T)
	sum["ms"] = maxf(sum["ms"], (Time.get_ticks_usec() - t0) / 1000.0)
	sum["walls"] += walls.size()
	var before: Array[Vector3] = []
	var together := 0
	var in_picture := func(p: Vector3) -> bool: return _in_picture(cam.camera.global_transform, cam.camera.fov, p)
	var turned := Quaternion.IDENTITY
	var part := 0
	var cut := 2 # pictures since the last one
	for i in 330:
		cam._process(T)
		var eye: Vector3 = cam.camera.global_position
		var look: Vector3 = -cam.camera.global_basis.z
		sum["pictures"] += 1
		sum["inside"] += int(_clips(cam.camera) > 0)
		ball.transform.origin = eye
		sum["near"] += int(not space.intersect_shape(ball, 1).is_empty())
		var gone: float = cam.progress * from.distance_to(to)
		var in_wall := walls.any(func(w: Dictionary) -> bool: return gone > from.distance_to(w["enter"]) - 0.02 and gone < from.distance_to(w["exit"]) + 0.02)
		if cam.act == BulletCam.FLIGHT and not in_wall:
			sum["flight"] += 1
			var at: Vector3 = cam._round.global_position
			sum["hidden"] += int(not space.intersect_ray(PhysicsRayQueryParameters3D.create(eye, at, 1)).is_empty())
			sum["out_of_view"] += int(not in_picture.call(at))
			var nose := cam._round.global_basis.z * float(cam._round.get_meta("nose"))
			var rim: Vector3 = cam.camera.global_basis.y * 0.0043 * cam._round.global_basis.x.length() # (half as thick as it is)
			sum["cut_off"] += int(not [nose + rim, nose - rim, -nose + rim, -nose - rim].all(func(end: Vector3) -> bool: return in_picture.call(at + end)))
			together += int(in_picture.call(at) and in_picture.call(to))
		if cam.act != BulletCam.MUZZLE:
			sum["in_victim"] += int(Vector2(eye.x - to.x, eye.z - to.z).length() < 0.6)
		if cam.act == BulletCam.HIT and cam._u < BulletCam.MUZZLE_SEC + cam._fly + 0.02:
			sum["victim_lost"] += int(rad_to_deg(look.angle_to(to - eye)) > 30.0 or not space.intersect_ray(PhysicsRayQueryParameters3D.create(eye, to, 1)).is_empty())
		cut = 0 if cam._in != part or (cam.style == "incoming_pull" and cam._u >= BulletCam.CUT_SEC and cam._u - T < BulletCam.CUT_SEC) else cut + 1
		part = cam._in
		var q := cam.camera.global_basis.get_rotation_quaternion()
		if before.size() >= 1 and cut > 0:
			sum["turn"] = maxf(sum["turn"], rad_to_deg(turned.angle_to(q)) / T)
		turned = q
		if before.size() >= 2 and (cut > 1 or not walls.is_empty()):
			var jolt := (eye - 2.0 * before[-1] + before[-2]).length()
			if walls.is_empty(): sum["jolt"] = maxf(sum["jolt"], jolt)
			else: sum["jumps"] += int(jolt > 0.1)
		before.append(eye)
	sum["together"] = minf(sum["together"], together)
	cam.stop()
