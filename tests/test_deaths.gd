extends "res://tests/kit.gd"
## The dead lie down and stay down: every way to die, near and far, in and out of view, and the second death of the
## same body. What counts is the pose as drawn (read when the skeleton has just been updated), not the one the
## scripts hold in between.

const CASES := {
	# name: [weapon, zone, distance from the camera, what the player was doing]
	"merlin standing": ["merlin", "chest", 5.0, {}],
	"kestrel running": ["kestrel", "chest", 6.0, {"velocity": Vector3(0, 0, -7.6), "sprinting": true}],
	"harrier scoped": ["harrier", "head", 7.0, {"ads": 1.0}],
	"peregrine in the air": ["peregrine", "chest", 8.0, {"velocity": Vector3(3, 4, 0), "on_floor": false}],
	"shrike strafing": ["shrike", "stomach", 6.0, {"velocity": Vector3(4, 0, 0)}],
	"knife crouched": ["knife", "chest", 4.0, {"stance": 1}],
	"molly backing off": ["molly", "chest", 5.0, {"velocity": Vector3(0, 0, 4)}],
	"bomb planting": ["bomb", "chest", 6.0, {"planting": true}],
	"merlin wall-running": ["merlin", "leg", 7.0, {"wall_run": 1, "on_floor": false, "velocity": Vector3(0, 0, -8)}],
	"kestrel mantling": ["kestrel", "arm", 6.0, {"mantling": true, "on_floor": false, "velocity": Vector3(0, 2, -1)}],
	"harrier sliding": ["harrier", "leg", 6.0, {"sliding": true, "velocity": Vector3(0, 0, -9)}],
	"middle distance": ["peregrine", "chest", 16.0, {}],
	"far": ["merlin", "head", 45.0, {"velocity": Vector3(2, 0, 0)}],
	"very far": ["shrike", "chest", 90.0, {}],
	"behind the camera": ["kestrel", "chest", -12.0, {}],
	"no event, only the snapshot": ["", "", 9.0, {}],
}

var _drawn := {}      # name -> [hips, head] height over the ground, as last drawn

func test_the_dead_lie_down_and_stay_down() -> void:
	var world := _ground()
	var cam := Camera3D.new()
	cam.position = Vector3(0, 1.6, 0)
	world.add_child(cam)
	cam.make_current()
	var bodies := {}
	var states := {}
	var k := 0
	for what: String in CASES:
		var c: Array = CASES[what]
		var holder := Node3D.new()
		world.add_child(holder)
		holder.position = Vector3((k - 8) * 2.5, 0, -float(c[2]))
		var av := Avatar.create(holder, "t%d" % k, "veto" if k % 2 == 0 else "radar", "attack")
		var sk: Skeleton3D = av._skeleton
		sk.skeleton_updated.connect(func() -> void:
			_drawn[what] = [_height(sk, "Hips"), _height(sk, "Head")])
		bodies[what] = av
		k += 1
	await _frames(1.0, bodies, states)
	for what: String in CASES:
		ok(_drawn[what][1] > _up(what), "%s: alive and up before the shot (head %.2f)" % [what, _drawn[what][1]])
	# (planting is a deep kneel: the head is low then)
	var levels := {}
	for what: String in bodies:
		levels[bodies[what]._level] = true
	ok(levels.has(2) and levels.has(3), "the coarser bodies are among them")
	await _kill_and_check(bodies, states, "first death")
	# the same bodies again, as after a respawn
	for what: String in bodies:
		states[what].alive = true
	await _frames(0.5, bodies, states)
	for what: String in CASES:
		ok(_drawn[what][1] > _up(what), "%s: up again after the respawn (head %.2f)" % [what, _drawn[what][1]])
	await _kill_and_check(bodies, states, "second death")
	world.queue_free()

## The bodies of a killcam are put away between killcams: nothing of them may be seen then (the weapon they dropped
## neither), and they come back in the pose of the moment, not gliding into it.
func test_a_body_put_away_is_gone_and_comes_back_in_pose() -> void:
	var world := _ground()
	var holder := Node3D.new()
	world.add_child(holder)
	var av := Avatar.create(holder, "g1", "veto", "attack")
	var twin := Avatar.create(world, "g2", "veto", "attack")      # never put away: what the pose should be
	twin.position = Vector3(3, 0, 0)
	var sk: Skeleton3D = av._skeleton
	sk.skeleton_updated.connect(func() -> void: _drawn["body"] = [_height(sk, "Hips"), _height(sk, "Head")])
	var tk: Skeleton3D = twin._skeleton
	tk.skeleton_updated.connect(func() -> void: _drawn["twin"] = [_height(tk, "Hips"), _height(tk, "Head")])
	var st := AvatarState.new()
	st.weapon_id = "merlin"
	await _step([av, twin], st, 0.6)
	# killed while its parent is not shown
	holder.visible = false
	st.alive = false
	av.die(Vector3(0, 0, -1), "chest", "merlin")
	await _step([av], st, 1.2)
	ok(_drawn["body"][1] < 0.55, "it falls unseen (head %.2f)" % _drawn["body"][1])
	var rifle: Node3D = av._weapon
	ok(rifle.top_level and not rifle.is_visible_in_tree(), "the weapon it dropped is not seen either")
	holder.visible = true
	ok(rifle.is_visible_in_tree(), "both are there when it is shown")
	av.set_resting(true)
	ok(not av.is_visible_in_tree() and not rifle.is_visible_in_tree(), "put away: neither body nor weapon")
	await _step([av], st, 0.2)
	av.set_resting(false)
	await tree.process_frame
	await tree.process_frame
	ok(_drawn["body"][1] < 0.55, "a corpse comes back lying (head %.2f)" % _drawn["body"][1])
	# and alive again, crouched, in one step
	av.set_resting(true)
	await tree.process_frame
	st.alive = true
	st.stance = AvatarState.CROUCH
	await _step([twin], st, 1.5)
	av.set_resting(false)
	await _step([av, twin], st, 0.0)
	await tree.process_frame
	ok(not is_instance_valid(rifle) or rifle.is_queued_for_deletion(), "the dropped weapon is gone with the death")
	between(_drawn["body"][1], _drawn["twin"][1] - 0.05, _drawn["twin"][1] + 0.05, "one frame after coming back the head is where it belongs")
	between(_drawn["body"][0], _drawn["twin"][0] - 0.05, _drawn["twin"][0] + 0.05, "and the hips")
	world.queue_free()

const SHOTS := {
	# name: [weapon, zone, the way of the shot (the body looks down -Z), how it moves]
	"front": ["peregrine", "chest", Vector3(0, 0, 1), Vector3.ZERO],
	"back": ["merlin", "chest", Vector3(0, 0, -1), Vector3.ZERO],
	"left": ["kestrel", "chest", Vector3(1, 0, 0), Vector3.ZERO],
	"right": ["kestrel", "chest", Vector3(-1, 0, 0), Vector3.ZERO],
	"ahead on the left": ["merlin", "arm", Vector3(0.7, 0, 0.7), Vector3.ZERO],
	"head": ["peregrine", "head", Vector3(0, 0, 1), Vector3.ZERO],
	"stomach": ["shrike", "stomach", Vector3(0, 0, 1), Vector3.ZERO],
	"leg": ["merlin", "leg", Vector3(0, 0, 1), Vector3.ZERO],
	"heavy": ["harrier", "chest", Vector3(0, 0, 1), Vector3.ZERO],
	"sprinting": ["peregrine", "chest", Vector3(0, 0, 1), Vector3(0, 0, -6.85)],
	"shot down 1": ["peregrine", "stomach", Vector3(0, 0, -1), Vector3(0, 0, -6.85)],      # (running, from behind: by chance some tumble over)
	"shot down 2": ["peregrine", "stomach", Vector3(0, 0, -1), Vector3(0, 0, -6.85)],
	"shot down 3": ["peregrine", "stomach", Vector3(0, 0, -1), Vector3(0, 0, -6.85)],
	"shot down 4": ["peregrine", "stomach", Vector3(0, 0, -1), Vector3(0, 0, -6.85)],
	"strafing": ["merlin", "chest", Vector3(0, 0, 1), Vector3(4.9, 0, 0)],
	"backing off": ["kestrel", "chest", Vector3(0, 0, -1), Vector3(0, 0, 4.4)],
	"crouched": ["peregrine", "chest", Vector3(0, 0, 1), Vector3.ZERO],
	"knife": ["knife", "chest", Vector3(0, 0, -1), Vector3.ZERO],
}
const TURN := 55.0          # degrees a bone may turn in a sixtieth of a second

## How a body goes down: in the time a body takes, no limb snapping round, away from the shot, and stretched out in the end.
func test_a_body_goes_down_away_from_the_shot() -> void:
	var world := _ground()
	var bodies := {}
	for what: String in SHOTS:
		var c: Array = SHOTS[what]
		var av := Avatar.create(world, what, "veto" if bodies.size() % 2 == 0 else "eclipse", "attack")
		av.position.x = bodies.size() * 8.0 - 50.0
		av.state.weapon_id = c[0]
		av.state.velocity = c[3]
		av.state.sprinting = (c[3] as Vector3).length() > 6.0
		av.state.stance = 1 if what == "crouched" else 0
		bodies[what] = av
		_watch(av, what)
	await _walk(bodies.values(), 0.7)
	var from := {}
	var last := {}
	var jolt := {}          # name -> [the most a bone turned in one frame, which]
	var down := {}
	for what: String in SHOTS:
		from[what] = bodies[what].global_position
		last[what] = _drawn[what]
		jolt[what] = [0.0, 0]
		bodies[what].state.alive = false
		bodies[what].die(SHOTS[what][2], SHOTS[what][1], SHOTS[what][0])
	var t := 0.0
	while t < 2.6:
		t += await _walk(bodies.values(), 0.0)
		for what: String in SHOTS:
			for i in _drawn[what].size():
				var by := rad_to_deg((last[what][i] as Transform3D).basis.get_rotation_quaternion().angle_to((_drawn[what][i] as Transform3D).basis.get_rotation_quaternion()))
				if by > jolt[what][0]:
					jolt[what] = [by, i]
			last[what] = _drawn[what]
			if not down.has(what) and _drawn[what][AvatarPose.HIPS].origin.y < 0.4:
				down[what] = t
	var line := ""
	for what: String in SHOTS:
		var at: Array = _drawn[what]
		between(down.get(what, 9.0), 0.0 if what == "crouched" else 0.35, 1.5, "%s: seconds until the hips are down" % what)
		ok(jolt[what][0] < TURN, "%s: bone %d turns %.0f degrees in one frame" % [what, jolt[what][1], jolt[what][0]])
		for i: int in [AvatarPose.HIPS, AvatarPose.HEAD, AvatarPose.LL_L, AvatarPose.LL_R, AvatarPose.FT_L, AvatarPose.FT_R]:
			ok(at[i].origin.y < 0.42, "%s: in the end bone %d is %.2f m over the ground" % [what, i, at[i].origin.y])
		var long: float = at[AvatarPose.HEAD].origin.distance_to((at[AvatarPose.FT_L].origin + at[AvatarPose.FT_R].origin) * 0.5)
		ok(long > 0.9, "%s: it lies stretched out, head %.2f m from the feet" % [what, long])
		var gone: float = (at[AvatarPose.HEAD].origin - from[what]).dot(SHOTS[what][2])
		if SHOTS[what][3] == Vector3.ZERO and what != "stomach" and what != "head":      # (those two go down where they stand, on their face)
			ok(gone > 0.3, "%s: the head went %.2f m the way of the shot" % [what, gone])
		line += "%s %.2f s, %.0f deg, %+.1f m, %.1f m long; " % [what, down.get(what, 9.0), jolt[what][0], gone, long]
	notes.append(line)
	world.queue_free()
	Engine.time_scale = 1.0

## A shot that does not kill throws the body about, the way it went, and a moment later nothing is left of it.
func test_a_hit_throws_the_body_the_way_of_the_shot() -> void:
	var world := _ground()
	var bodies: Array[Avatar] = []
	var ways := [Vector3(0, 0, 1), Vector3(0, 0, -1), Vector3(1, 0, 0), Vector3(-1, 0, 0), Vector3.ZERO]      # the last one is not hit
	for i in ways.size():
		var av := Avatar.create(world, "same", "veto", "attack")
		av.position.x = i * 4.0
		av.state.weapon_id = "merlin"
		av._pose.clock = 0.0      # (they breathe together)
		_watch(av, i)
		bodies.append(av)
	await _walk(bodies, 0.7)
	for i in 4:
		bodies[i].flinch(ways[i], "chest", 60)
	var most := [0.0, 0.0, 0.0, 0.0]
	var off := [Vector3.ZERO, Vector3.ZERO, Vector3.ZERO, Vector3.ZERO]
	var t := 0.0
	while t < 0.8:
		t += await _walk(bodies, 0.0)
		for i in 4:
			off[i] = (_drawn[i][AvatarPose.NECK].origin - bodies[i].position) - (_drawn[4][AvatarPose.NECK].origin - bodies[4].position)
			most[i] = maxf(most[i], off[i].dot(ways[i]))
	for i in 4:
		between(most[i], 0.05, 0.25, "shot going %s: how far the neck is thrown that way" % ways[i])
		ok(off[i].length() < 0.012, "and it is %.1f cm from where it was, 0.8 s later" % (off[i].length() * 100.0))
	notes.append("the neck is thrown %.0f, %.0f, %.0f and %.0f cm" % [most[0] * 100.0, most[1] * 100.0, most[2] * 100.0, most[3] * 100.0])
	world.queue_free()
	Engine.time_scale = 1.0

## _drawn[what] = its bones as they were last drawn, in the world, in the order of AvatarPose.
func _watch(av: Avatar, what: Variant) -> void:
	var sk := av._skeleton
	sk.skeleton_updated.connect(func() -> void:
		var at := []
		for i: int in av._pose._i:
			at.append(sk.global_transform * sk.get_bone_global_pose(i))
		_drawn[what] = at)

func _ground() -> Node3D:
	var world := Node3D.new()
	tree.root.add_child(world)
	var floor_body := StaticBody3D.new()
	var cs := CollisionShape3D.new()
	var box := BoxShape3D.new()
	box.size = Vector3(260, 1, 260)
	cs.shape = box
	cs.position.y = -0.5
	floor_body.add_child(cs)
	world.add_child(floor_body)
	return world

## Lets the living walk for so long (four times as fast as the clock), at least one frame. Returns how long it was.
func _walk(bodies: Array, sec: float) -> float:
	Engine.time_scale = 4.0
	var t := 0.0
	while true:
		await tree.process_frame
		var dt := minf(tree.root.get_process_delta_time(), 0.05)
		t += dt
		for av: Avatar in bodies:
			if av.state.alive:
				av.position += av.state.velocity * dt
			av.apply(av.state)
		if t >= sec:
			break
	return t

func _step(bodies: Array, st: AvatarState, sec: float) -> void:
	var until := Time.get_ticks_msec() + int(sec * 1000.0)
	while true:
		for av: Avatar in bodies:
			av.apply(st)
		await tree.process_frame
		if Time.get_ticks_msec() >= until:
			return

## How high the head joint of a living body is at least. In a slide the player's own eyes are 0.72 m up, the joint 8 cm lower.
func _up(what: String) -> float:
	return 0.3 if what == "bomb planting" else (0.55 if what.contains("sliding") else 0.7)

func _kill_and_check(bodies: Dictionary, states: Dictionary, round_name: String) -> void:
	for what: String in CASES:
		var c: Array = CASES[what]
		states[what].alive = false
		if c[0] != "":
			bodies[what].die(Vector3(0.3, 0, -1).normalized(), c[1], c[0])
	await _frames(1.5, bodies, states)
	_all_down(round_name + ", 1.5 s later")
	for av: Avatar in bodies.values():
		av._ragdoll.age = 60.0      # the time is up: every body goes to rest now
	await _frames(0.3, bodies, states)
	for what: String in bodies:
		ok(bodies[what]._ragdoll.asleep, "%s: at rest" % what)
	_all_down(round_name + ", at rest")
	for av: Avatar in bodies.values():
		(av.get_parent() as Node3D).visible = false
		av.set_revealed(true)
	await _frames(0.1, bodies, states)
	for av: Avatar in bodies.values():
		(av.get_parent() as Node3D).visible = true
		av.set_revealed(false)
	await _frames(0.1, bodies, states)
	_all_down(round_name + ", hidden and shown again")

func _all_down(when: String) -> void:
	for what: String in CASES:
		ok(_drawn[what][0] < 0.45 and _drawn[what][1] < 0.55, "%s: %s: hips %.2f and head %.2f m over the ground" % [when, what, _drawn[what][0], _drawn[what][1]])

func _height(sk: Skeleton3D, bone: String) -> float:
	return (sk.global_transform * sk.get_bone_global_pose(sk.find_bone(bone)).origin).y

func _frames(sec: float, bodies: Dictionary, states: Dictionary) -> void:
	var until := Time.get_ticks_msec() + int(sec * 1000.0)
	while Time.get_ticks_msec() < until:
		for what: String in bodies:
			if not states.has(what):
				var s := AvatarState.new()
				s.weapon_id = CASES[what][0] if WeaponDB.WEAPONS.has(CASES[what][0]) else "merlin"
				for key: String in CASES[what][3]:
					s.set(key, CASES[what][3][key])
				states[what] = s
			bodies[what].apply(states[what])
		await tree.process_frame
