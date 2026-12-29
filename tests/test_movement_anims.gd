extends "res://tests/kit.gd"
## How a body moves: the moves of the strip tool, played by the rules of a real match and measured on every frame, and
## bodies that keep going at every speed and in every direction there is. Feet hold the ground, nothing goes into the
## floor, no joint jerks, the steps never jump, and ten bodies cost what they may.

const SLIDES := 0.06      # m/s, on average, that a foot may slide while it is down
const FLOOR := -0.01      # metres the skin may be under the floor
# [moves, hardest jolt of a joint (degrees between one step of a sixtieth of a second and the next), lowest a knee may come (m)]
const MOVES := [
	[["idle", "turn_flick_90", "turn_slow_180"], 10.0, 0.35],
	[["walk_start", "walk_cycle", "walk_stop", "sprint_start", "sprint_cycle", "sprint_stop", "reverse", "back_cycle", "strafe_left", "strafe_right",
		"strafe_switch", "diagonal", "aimed_walk", "aimed_strafe"], 20.0, 0.35],
	[["crouch_down_up", "crouch_walk", "crouch_strafe", "crouch_back"], 20.0, 0.22],
	[["jump_running", "jump_strafe", "land_hard", "mantle", "knife_sprint", "wallrun_right", "wallrun_left"], 27.0, 0.28],
	[["slide", "slide_jump"], 21.0, 0.0],      # (its feet are meant to slide)
]

## The strip tool without its pictures. What it saw of the last move stays in it.
class Strips extends "res://scripts/chars/dev/MoveStrips.gd":
	var skin := INF             # lowest point of the skin over the floor, wherever the player is
	var hover := 0.0            # farthest the lower foot was off the floor while the player stood on it

	func _ready() -> void:
		kit = load("res://tests/match_kit.gd").new()
		kit.tree = get_tree()
		_stage()

	func _watch() -> void:
		var was := _skin
		_skin = INF
		super()
		skin = minf(skin, _skin + body.avatar.global_position.y)
		_skin = minf(was, _skin)
		if body.avatar.state.on_floor and absf(body.avatar.global_position.y) < 0.001 and body.avatar.state.velocity.length() < 0.1:
			hover = maxf(hover, minf(_toes[0][-1].y, _toes[1][-1].y) - body.avatar._pose._ball_h)

	func _report(_name: String) -> void:
		pass

class Drive extends Node:      # (bodies are moved where the game moves them: before the skeletons are posed, once a frame)
	var each: Callable
	func _process(_dt: float) -> void:
		each.call()

func test_every_move_of_the_match() -> void:
	Avatar.movie_dt = DT
	Engine.time_scale = 4.0      # the bodies go by frames; this only gets new walls into the world in time
	OS.low_processor_usage_mode_sleep_usec = 1      # (without a screen every frame would sleep this long)
	var strips := Strips.new()
	strips.name = "MoveStrips"
	tree.root.add_child(strips)
	var all := {}
	for m: Array in strips._moves():
		all[m[0]] = m
	for group: Array in MOVES:
		for id: String in group[0]:
			strips.skin = INF
			strips.hover = 0.0
			await strips._play(all[id])
			var slid := _sliding(strips._toes)
			if group[2] > 0.0:
				ok(slid <= SLIDES, "%s: a foot slides at %.2f m/s" % [id, slid])
			ok(strips.skin >= FLOOR, "%s: the skin is %.1f cm in the floor" % [id, strips.skin * -100.0])
			if id == "land_hard" or group == MOVES[0]:
				ok(strips.hover < 0.03, "%s: both feet are %.0f cm over the floor" % [id, strips.hover * 100.0])
			ok(strips._knee >= group[2], "%s: a knee comes down to %.2f m" % [id, strips._knee])
			ok(strips._jolt[0] <= group[1], "%s: %s jerks by %.1f degrees at %.2f s" % [id, strips._jolt[1], strips._jolt[0], strips._jolt[2]])
			note("%-15s slides %.2f m/s, skin %+.3f m, knee %.2f m, jolt %4.1f degrees (%s)" % [id, slid, strips.skin, strips._knee, strips._jolt[0], strips._jolt[1]])
	strips.mm.stop_match()
	strips.free()
	tree.root.disable_3d = false
	Engine.time_scale = 1.0
	Avatar.movie_dt = -1.0

## Where the ball of a foot is drawn (while the skeleton says it is updated: afterwards it has the pose of the clip again).
func _toe(av: Avatar, s: int) -> Vector3:
	return av._skeleton.global_transform * av._skeleton.get_bone_global_pose(av._pose._b[[&"LeftToes", &"RightToes"][s]]).origin

## The speed of the feet while they are within 3 cm of the lowest they come, in m/s: [left, right] of the places of the ball of the foot, a frame each.
func _sliding(toes: Array, sec := DT) -> float:
	var low := INF
	for p: Vector3 in toes[0] + toes[1]:
		low = minf(low, p.y)
	var way := 0.0
	var frames := 0
	for foot: Array in toes:
		for i in range(1, foot.size()):
			if maxf(foot[i].y, foot[i - 1].y) < low + 0.03:
				way += Vector2(foot[i].x - foot[i - 1].x, foot[i].z - foot[i - 1].z).length()
				frames += 1
	return way / (maxi(frames, 1) * sec)

func test_every_speed_and_direction() -> void:
	var world := _world()
	var rows: Array[Dictionary] = []
	for k in 8:
		for pace: Array in [[1.5, 0], [3.0, 0], [4.6, 0], [5.34, 0], [2.0, 1], [3.4, 1]]:
			rows.append({"v": Vector3(0, 0, -pace[0]).rotated(Vector3.UP, k * PI / 4), "crouched": pace[1], "gun": "peregrine"})
	for pace: float in [5.6, 6.44, 7.0, 7.47, 8.96]:
		for off: float in [-0.35, 0.0, 0.35]:
			rows.append({"v": Vector3(0, 0, -pace).rotated(Vector3.UP, off), "sprints": true, "gun": "knife" if pace > 7.0 else "merlin"})
	# a player as the network has them: never quite the same speed or way, and now and then none at all for a moment
	var luck := seeded(7)
	for pace: Array in [[4.6, 0.0], [4.6, 0.75], [4.6, PI / 2], [4.6, PI], [6.44, 0.0]]:
		rows.append({"v": Vector3(0, 0, -pace[0]).rotated(Vector3.UP, pace[1]), "sprints": pace[0] > 6.0, "gun": "peregrine", "rough": true})
	for r in rows:
		var av := Avatar.create(world, "veto", "veto", "attack")
		var st := AvatarState.new()
		st.weapon_id = r["gun"]
		st.stance = r.get("crouched", 0)
		st.sprinting = r.get("sprints", false)
		r.merge({"av": av, "st": st, "toes": [[], []], "wrist": INF, "was": -1.0, "least": INF, "most": 0.0})
		av._skeleton.skeleton_updated.connect(func() -> void:
			if r["was"] >= 0.0:
				var on := fposmod(av._cycle - r["was"] + 0.5, 1.0) - 0.5
				r["least"] = minf(r["least"], on)
				r["most"] = maxf(r["most"], on)
				for s in 2:
					r["toes"][s].append(_toe(av, s))
				r["wrist"] = minf(r["wrist"], av._pose.rp[AvatarPose.UA_L].distance_to(av._pose.rp[AvatarPose.HA_L]))
			if r.has("on"):      # it has set off
				r["was"] = av._cycle)
	await _frames(200, func(frame: int) -> void:
		for r in rows:
			var st: AvatarState = r["st"]
			st.velocity = r["v"]
			if r.has("rough") and frame > 40:
				st.velocity = Vector3.ZERO if frame % 45 < 3 else (st.velocity as Vector3).rotated(Vector3.UP, (luck.call() - 0.5) * 0.25) * (0.88 + 0.24 * luck.call())
			r["av"].position += st.velocity * DT
			r["av"].apply(st)
			if frame == 60:
				r["on"] = true)
	var worst := 0.0
	for r in rows:
		var name_ := "%.1f m/s, %.0f degrees to the left%s%s" % [r["v"].length(), rad_to_deg(Vector3.FORWARD.signed_angle_to(r["v"], Vector3.UP)), ", crouched" if r["st"].stance == 1 else "", ", unsteady" if r.has("rough") else ""]
		if not r.has("rough"):
			var slid := _sliding(r["toes"])
			worst = maxf(worst, slid)
			ok(slid <= SLIDES, "%s: a foot slides at %.2f m/s" % [name_, slid])
		ok(r["least"] > 0.0 and r["most"] < 0.06, "%s: the steps jump by %.2f to %.2f of a cycle in a frame" % [name_, r["least"], r["most"]])
		if r["st"].sprinting and r["gun"] != "peregrine":
			ok(r["wrist"] > 0.18, "%s: the free arm folds up to %.2f m" % [name_, r["wrist"]])
	note("%d bodies, the worst foot slides at %.2f m/s" % [rows.size(), worst])
	_done(world)

## Bodies that never do one thing for long: other ways and speeds all the time, stops, turns, crouches, at the pace a player has them.
func test_bodies_that_change_their_minds() -> void:
	var world := _world()
	var luck := seeded(11)
	var rows: Array[Dictionary] = []
	for i in 24:
		var av := Avatar.create(world, "veto", "veto", "attack")
		av.position = Vector3(i * 40 - 480, 0, 0)
		av.state.weapon_id = ["peregrine", "estalo", "knife"][i % 3]
		var r := {"av": av, "toes": [[], []], "until": 0, "wish": Vector3.ZERO, "aim": 0.0, "turned": {}, "steps": {}, "hard": 0, "worst": 0.0}
		rows.append(r)
		av._skeleton.skeleton_updated.connect(func() -> void:
			for s in 2:
				r["toes"][s].append(_toe(av, s))
			for j: StringName in [&"LeftUpperLeg", &"LeftLowerLeg", &"LeftFoot", &"RightUpperLeg", &"RightLowerLeg", &"RightFoot"]:
				var q := av._skeleton.get_bone_pose_rotation(av._pose._b[j])
				var step: Quaternion = (r["turned"].get(j, q) as Quaternion).inverse() * q
				var jolt := rad_to_deg(step.angle_to(r["steps"].get(j, step)))
				r["turned"][j] = q
				r["steps"][j] = step
				if r["toes"][0].size() > 20:
					r["worst"] = maxf(r["worst"], jolt)
					if jolt > 25.0:
						r["hard"] += 1)
	await _frames(360, func(frame: int) -> void:
		for r in rows:
			var av: Avatar = r["av"]
			var st := av.state
			if frame >= r["until"]:
				r["until"] = frame + 12 + int(luck.call() * 45)
				var kind: float = luck.call()
				st.sprinting = kind < 0.35
				st.stance = 1 if kind > 0.9 else 0
				r["wish"] = Vector3.ZERO if kind > 0.35 and kind < 0.5 else Vector3(0, 0, -6.44 if kind < 0.35 else (-3.2 if kind > 0.9 else -4.61)).rotated(Vector3.UP, 0.0 if kind < 0.35 else roundf(luck.call() * 8.0) * PI / 4)
				r["aim"] += (luck.call() - 0.5) * 2.4
			st.aim_yaw = lerp_angle(st.aim_yaw, r["aim"], 0.12)
			var to: Vector3 = (r["wish"] as Vector3).rotated(Vector3.UP, st.aim_yaw)
			st.velocity = st.velocity.move_toward(to, DT * (42.0 if to == Vector3.ZERO else 32.0))
			av.position += st.velocity * DT
			av.apply(st))
	var hard := 0
	var worst := 0.0
	var slid := 0.0
	for r in rows:
		hard += r["hard"]
		worst = maxf(worst, r["worst"])
		slid += _sliding(r["toes"]) / rows.size()
	ok(slid <= SLIDES, "their feet slide at %.2f m/s" % slid)
	ok(hard <= 0.5 * rows.size() * 6.0, "%d jerks of a leg by more than 25 degrees in %d seconds" % [hard, rows.size() * 6])
	note("24 restless bodies: feet slide %.2f m/s, %d jerks over 25 degrees in 144 seconds, the hardest %.0f" % [slid, hard, worst])
	_done(world)

## Up and down stairs of the town, walking and at a sprint: the feet are on the steps and not in them, and the eyes go up and down evenly.
func test_bodies_on_stairs() -> void:
	const RISE := 0.17
	const TREAD := 0.3
	const STEPS := 40
	var world := _world()
	var rows: Array[Dictionary] = []
	for i in 4:
		var up := i % 2 == 0
		var high := func(z: float) -> float:      # of the stairs there
			var k := clampi(floori(-z / TREAD) + 1, 0, STEPS)
			return RISE * (k if up else STEPS - k)
		var flight := StaticBody3D.new()
		world.add_child(flight)
		for k in STEPS + 2:
			var cs := CollisionShape3D.new()
			var box := BoxShape3D.new()
			var from := 3.0 if k == 0 else -TREAD * (k - 1)
			var to := -TREAD * k if k <= STEPS else from - 3.0
			if k == 0:
				to = 0.0
			var top: float = high.call((from + to) * 0.5)
			box.size = Vector3(2, top + 1.0, from - to)
			cs.shape = box
			cs.position = Vector3(i * 4, (top - 1.0) * 0.5, (from + to) * 0.5)
			flight.add_child(cs)
		var av := Avatar.create(world, "veto", "veto", "attack")
		av.position = Vector3(i * 4, high.call(2.0), 2.0)
		av.state.weapon_id = "peregrine"
		av.state.sprinting = i > 1
		av.state.velocity = Vector3(0, 0, -6.44 if i > 1 else -4.61)
		var r := {"av": av, "high": high, "name": "%s stairs at %.1f m/s" % ["up" if up else "down", -av.state.velocity.z], "deep": 0.0, "slid": 0.0, "down": 0, "was": [], "lower": [], "head": Vector2(INF, -INF)}
		rows.append(r)
		av._skeleton.skeleton_updated.connect(func() -> void:
			if av.position.z > -1.0 or av.position.z < TREAD * -STEPS + 1.0:
				return
			var at := []
			var lower := INF
			for s in 2:
				var toe := _toe(av, s)
				var over: float = toe.y - av._pose._ball_h - high.call(toe.z)
				at.append(toe if over < 0.03 else Vector3.INF)
				r["deep"] = minf(r["deep"], over)
				lower = minf(lower, over)
				if not r["was"].is_empty() and at[s] != Vector3.INF and r["was"][s] != Vector3.INF:
					r["slid"] += Vector2(toe.x - r["was"][s].x, toe.z - r["was"][s].z).length()
					r["down"] += 1
			r["was"] = at
			r["lower"].append(lower)
			var head: float = (av._skeleton.global_transform * av._skeleton.get_bone_global_pose(av._pose._b[&"Head"]).origin).y + av.position.z * (RISE / TREAD) * (1.0 if up else -1.0)
			r["head"] = Vector2(minf(r["head"].x, head), maxf(r["head"].y, head)))
	for i in 3:
		await tree.physics_frame      # (the stairs are only now in the world)
	await _frames(200, func(_frame: int) -> void:
		for r in rows:
			var av: Avatar = r["av"]
			av.position.z = maxf(av.position.z + av.state.velocity.z * DT, TREAD * -STEPS - 1.5)
			av.position.y = maxf(r["high"].call(av.position.z - MoveSim.PLAYER_RADIUS), r["high"].call(av.position.z + MoveSim.PLAYER_RADIUS))      # the player's box is on the highest step it touches
			av.apply(av.state))
	for r in rows:
		var slid: float = r["slid"] / (maxi(r["down"], 1) * DT)
		r["lower"].sort()
		var floats: float = r["lower"][r["lower"].size() / 2]
		var bobs: float = r["head"].y - r["head"].x
		ok(r["deep"] > -0.03, "%s: a foot is %.0f cm in a step" % [r["name"], r["deep"] * -100.0])
		ok(slid <= 0.2, "%s: a foot on a step slides at %.2f m/s" % [r["name"], slid])
		ok(floats < 0.2, "%s: the lower foot is usually %.0f cm over the steps" % [r["name"], floats * 100.0])
		ok(bobs < 0.25, "%s: the head goes %.0f cm up and down" % [r["name"], bobs * 100.0])
		note("%s: feet slide %.2f m/s, at worst %.0f cm in a step, the lower one usually %.0f cm over it, the head goes %.0f cm up and down" % [r["name"], slid, -minf(r["deep"], 0.0) * 100.0, floats * 100.0, bobs * 100.0])
	_done(world)

## The shot that wins the match, seen again at a tenth of the speed on a fast screen: the frames are very short, and the feet hold the ground in them too.
func test_slow_motion() -> void:
	const SHORT := 0.1 / 144.0
	var world := _world()
	Avatar.movie_dt = SHORT
	for pace: float in [4.6, 6.44]:
		var av := Avatar.create(world, "veto", "veto", "attack")
		av.state.weapon_id = "peregrine"
		av.state.velocity = Vector3(0, 0, -pace)
		av.state.sprinting = pace > 6.0
		var toes := [[], []]
		av._skeleton.skeleton_updated.connect(func() -> void:
			for s in 2:
				toes[s].append(_toe(av, s)))
		await _frames(1700, func(frame: int) -> void:
			if frame == 900:      # it has set off
				for s in 2:
					toes[s].clear()
			av.position += av.state.velocity * SHORT
			av.apply(av.state))
		var slid := _sliding(toes, SHORT)
		ok(slid <= SLIDES, "%.1f m/s in slow motion: a foot slides at %.2f m/s" % [pace, slid])
		av.free()
	_done(world)

func test_the_blends_and_their_clips() -> void:
	var bt := AvatarAnims.tree()
	for id: String in ["stand", "crouch"]:
		var space := bt.get_node(id) as AnimationNodeBlendSpace2D
		if ok(space != null and space.sync, "%s is a blend in two directions that keeps in step" % id):
			ok(space.get_blend_point_count() >= 5, "%s has ahead, back, left and right of its own" % id)
	var state := bt.get_node("state") as AnimationNodeTransition
	var names: Array[String] = []
	for i in state.input_count:
		names.append(state.get_input_name(i))
	for id: String in ["move", "jump_start", "air", "land", "slide", "plant"]:
		ok(names.has(id), "there is a state for %s" % id)
	# the left foot has the weight at the start of every cycle and the right one half way, whatever the take, and it goes back as fast as the ground
	var ref := AvatarAnims.Reference.new()
	for id: String in AvatarAnims.GAITS.keys() + AvatarAnims.MIRRORED.keys():
		var g: Array = AvatarAnims.GAITS[AvatarAnims.MIRRORED.get(id, id)]
		var way := Vector3(-g[4].x * (-1.0 if AvatarAnims.MIRRORED.has(id) else 1.0), 0, g[4].y)
		var clip := AvatarAnims.library().get_animation(id)
		for s in 2:
			var at: Array[Vector3] = []
			for t: float in [0.95, 0.05]:
				ref.pose(clip, fposmod(t + 0.5 * s, 1.0))
				at.append(ref.leg_joints()[4 + s * 4].origin)
			var foot: String = ["left", "right"][s]
			ok(absf(at[0].y - ref.ball_height) < 0.02 and absf(at[1].y - ref.ball_height) < 0.02, "%s: the %s foot is down in the middle of its step: %.3f, %.3f m" % [id, foot, at[0].y - ref.ball_height, at[1].y - ref.ball_height])
			var pace := (at[0] - at[1]) / 0.1
			ok((pace * Vector3(1, 0, 1) - way * float(g[5])).length() < 0.1 * float(g[5]), "%s: the %s foot goes back %s m a cycle, the ground %.2f" % [id, foot, str(pace.snappedf(0.01)), g[5]])
	ref.free_scene()

## Ten bodies close up, running and stopping, shooting and reloading; and none of them, nor one 50 m away, is posed less than sixty times a second,
## in slow motion neither.
func test_what_ten_bodies_cost() -> void:
	var world := _world()
	Avatar.movie_dt = -1.0
	Engine.max_fps = 60
	var cam := Camera3D.new()
	world.add_child(cam)
	cam.position = Vector3(0, 1.6, 6)
	cam.make_current()
	var bodies: Array[Avatar] = []
	for i in 11:
		var av := Avatar.create(world, "c%d" % i, Avatar.SKINS[i % Avatar.SKINS.size()], "attack")
		av.position = Vector3((i % 5 - 2) * 1.6, 0, -floorf(i / 5.0) * 2.0) if i < 10 else Vector3(0, 0, -44)
		av.state.weapon_id = WeaponDB.WEAPONS.keys()[i % WeaponDB.WEAPONS.size()]
		bodies.append(av)
	var spent: Array[float] = []
	var held := [0]
	await _frames(180, func(frame: int) -> void:
		Engine.time_scale = 1.0 if frame < 150 else 0.1
		spent.append((Avatar.cost_usec + AvatarPose.cost_usec) / 1000.0 * 10.0 / 11.0)
		Avatar.cost_usec = 0
		AvatarPose.cost_usec = 0
		for i in bodies.size():
			var st := bodies[i].state
			st.velocity = Vector3(0, 0, -4.9) if frame % 75 < 50 else Vector3.ZERO
			st.reloading = frame > 100
			if frame % 40 == i:
				bodies[i].fire()
			bodies[i].apply(st)
			if frame > 30 and bodies[i]._pose.hold_pose:
				held[0] += 1)
	Engine.time_scale = 1.0
	spent = spent.slice(30, 150)
	spent.sort()
	var usual := spent[spent.size() / 4]      # (whatever else the machine does only makes a frame dearer)
	ok(usual <= 4.0, "ten bodies cost %.2f ms a frame" % usual)
	eq(held[0], 0, "poses left out at 60 frames a second")
	note("ten bodies: %.2f ms a frame" % usual)
	Engine.max_fps = 0
	_done(world)

func _world() -> Node3D:
	Avatar.movie_dt = DT
	if tree.root.get_camera_3d() != null:
		tree.root.get_camera_3d().clear_current(false)
	var world := Node3D.new()
	tree.root.add_child(world)
	var ground := StaticBody3D.new()
	var cs := CollisionShape3D.new()
	cs.shape = BoxShape3D.new()
	(cs.shape as BoxShape3D).size = Vector3(400, 1, 400)
	cs.position.y = -0.5
	ground.add_child(cs)
	world.add_child(ground)
	return world

## Calls `each` with the number of the frame, on every one of so many frames.
func _frames(many: int, each: Callable) -> void:
	var at := [0]
	var drive := Drive.new()
	drive.each = func() -> void:
		each.call(at[0])
		at[0] += 1
	tree.root.add_child(drive)
	while at[0] < many:
		await tree.process_frame
	drive.free()

func _done(world: Node3D) -> void:
	world.free()
	Avatar.movie_dt = -1.0
