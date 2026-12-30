extends "res://tests/kit.gd"
## Both hands are on every weapon in every way of holding it (the left one anywhere along the fore-end) and the barrel points where the player aims; they
## work the bolt and the magazine; and while weapons change hands no arm spins round inside a frame.

const HOLDS := [["at rest", {}], ["up", {"up": true}], ["aimed", {"ads": 1.0}], ["aimed high", {"ads": 1.0, "aim_pitch": 0.6}],
	["running", {"velocity": Vector3(0, 0, -4.9)}], ["flat out", {"velocity": Vector3(0, 0, -6.85), "sprinting": true}], ["crouched", {"stance": 1}]]
const OFF := 0.03           # metres a palm may be from what it holds, on the longest-armed and the shortest-armed body
const SPIN := 62.0          # radians a second: half a turn inside one frame, even a slow one, is more

func test_both_hands_are_on_every_weapon() -> void:
	var world := _world()
	var bodies: Array[Avatar] = []
	for id: String in WeaponDB.WEAPONS:
		for skin: String in ["veto", "eclipse"]:
			var av := Avatar.create(world, id, skin, "attack")
			av.position.x = bodies.size() * 3.0
			bodies.append(av)
			av.state.weapon_id = id
	var off := {}                # weapon, body -> how far a palm is from its place, how far the barrel is off the aim, how far a palm is turned from what it holds
	for av in bodies:
		av._skeleton.skeleton_updated.connect(func() -> void: off[av] = _off(av))
	for h: Array in HOLDS:
		var clean := AvatarState.new()
		var t := 0.0
		while t < 0.9:
			var dt := minf(tree.root.get_process_delta_time(), 0.05)
			t += dt
			for av in bodies:
				for key: String in ["ads", "aim_pitch", "velocity", "sprinting", "stance"]:
					av.state.set(key, h[1].get(key, clean.get(key)))
				if h[1].has("up"):
					av._since_fire = 0.0
				elif h[0] in ["at rest", "running", "flat out"]:
					av._since_fire = 9.0
				av.position += av.state.velocity * dt
				av.apply(av.state)
			await tree.process_frame
		var worst := 0.0
		for av in bodies:
			var what := "%s's %s, %s" % [av.skin, av.state.weapon_id, h[0]]
			ok(off[av].x < OFF, "%s: a hand is %.1f cm from the weapon" % [what, off[av].x * 100.0])
			ok(off[av].z < 3.0, "%s: a palm is turned %.0f degrees away from it" % [what, off[av].z])
			if str(WeaponDB.WEAPONS[av.state.weapon_id]["slot"]) != "melee" and h[0] not in ["at rest", "running", "flat out"]:
				ok(off[av].y < (1.0 if av.state.ads > 0.0 else 12.0), "%s: the barrel is %.1f degrees off the aim" % [what, off[av].y])
			worst = maxf(worst, off[av].x)
		notes.append("%-11s a hand at most %.1f cm from its place" % [h[0], worst * 100.0])
	world.queue_free()
	Engine.time_scale = 1.0

func _off(av: Avatar) -> Vector3:
	var p := av._pose
	var a := av._arms
	var far := 0.0
	var turned := 0.0
	for s in 2:
		var w := AvatarPose.HA_L if s == 0 else AvatarPose.HA_R
		var d := (a._flat * Basis(a.gun.mover.turn)).transposed() * (p.gp[w] * p.unit + p.gb[w] * a._palm[s] - (a._mid + a._flat * a._hands[s].at + p._own))
		far = maxf(far, Vector3(d.x, d.y, minf(d.z, maxf(0.0, d.z - 0.08)) if s == 0 else d.z).length())
		# the palm as its knuckles have it: some bodies are modelled with their hands half turned
		var joint := func(b: String) -> Vector3: return av._skeleton.get_bone_global_pose(av._skeleton.find_bone(("Left" if s == 0 else "Right") + b)).origin
		var palm: Vector3 = (joint.call("MiddleProximal") - joint.call("Hand")).cross(joint.call("IndexProximal") - joint.call("LittleProximal")) * (1.0 if s == 0 else -1.0)
		turned = maxf(turned, rad_to_deg(palm.angle_to(a._flat * Basis(a._hands[s].turn) * (p._rest_hand[s].transposed() * Vector3.DOWN))))
	var aim := Basis(Vector3.UP, av.state.aim_yaw) * Basis(Vector3.RIGHT, av.state.aim_pitch) * Vector3.FORWARD
	return Vector3(far, rad_to_deg((-a.gun.node.global_basis.z).angle_to(aim)), turned)

## A runner's weapon goes with the steps, from side to side, up and down, ahead and back, the heavy one furthest; behind a
## sight there is next to nothing of it.
func test_a_weapon_goes_with_the_steps() -> void:
	var world := _world()
	var path := {}               # body -> [the least, the most] of where the trigger hand is from between the shoulders
	for id: String in ["merlin", "harrier", "shrike", "virote"]:
		for ads: float in [0.0, 1.0]:
			var av := Avatar.create(world, id, "veto", "attack")
			av.position.x = path.size() * 3.0
			av.state.weapon_id = id
			av.state.ads = ads
			av.state.velocity = Vector3(0, 0, -4.9)
			path[av] = [Vector3.INF, -Vector3.INF]
	var t := 0.0
	while t < 2.0:
		var dt := minf(tree.root.get_process_delta_time(), 0.05)
		t += dt
		for av: Avatar in path:
			av._since_fire = 9.0
			av.position += av.state.velocity * dt
			av.apply(av.state)
			if t > 0.9:
				path[av] = [path[av][0].min(av._arms.gun.mover.at), path[av][1].max(av._arms.gun.mover.at)]
		await tree.process_frame
	for av: Avatar in path:
		var far: Vector3 = (path[av][1] - path[av][0]) * 1000.0
		note("%s%s: %.0f mm from side to side, %.0f up and down, %.0f ahead and back" % [av.state.weapon_id, ", aimed" if av.state.ads > 0.0 else "", far.x, far.y, far.z])
		if av.state.ads == 0.0:
			ok(far.x > 35.0 and far.y > 55.0 and far.z > 32.0, "%s: it is carried like a tray: %s" % [av.state.weapon_id, str(far)])
		else:
			ok(maxf(far.x, maxf(far.y, far.z)) < 20.0, "%s: it swings about at the eye: %s" % [av.state.weapon_id, str(far)])
	world.queue_free()
	Engine.time_scale = 1.0

## The heavy cut: the arm goes back first, and the blade is furthest out when the match says it lands.
func test_a_heavy_cut_lands_when_it_counts() -> void:
	var world := _world()
	var av := Avatar.create(world, "h", "veto", "attack")
	av.state.weapon_id = "knife"
	for i in 60:
		av.apply(av.state)
		await tree.process_frame
	av.melee(true)
	var far := [0.0, 0.0]      # how far ahead of the body the knife was, and when
	var high := [0.0, 0.0]
	var t := 0.0
	while t < 0.8:
		av.apply(av.state)
		t += minf(tree.root.get_process_delta_time(), 0.05)
		await tree.process_frame
		var at := av.global_transform.affine_inverse() * av._arms.gun.node.global_position
		if absf(at.z) > far[0]:
			far = [absf(at.z), t]
		if at.y > high[0]:
			high = [at.y, t]
	var land: float = WeaponDB.get_spec("knife")["heavy"]["land"]
	ok(absf(far[1] - land) < 0.04, "the blade is out after %.3f s, it lands after %.3f" % [far[1], land])
	var shoulder := av._pose.rp[AvatarPose.UA_R].y
	ok(high[1] < land - 0.05 and high[0] > shoulder + 0.1, "the arm goes back over the shoulder first (%.2f m up at %.3f s)" % high)
	notes.append("shoulder %.2f m up, arm %.2f m at %.3f s, blade %.2f m out at %.3f s, lands at %.3f s" % [shoulder, high[0], high[1], far[0], far[1], land])
	world.queue_free()
	Engine.time_scale = 1.0

## A body works its weapon with the moves its owner sees (scripts/weapons/view/sets/): while a hand has hold of a part, it is on it.
func test_the_hands_go_with_the_parts_they_work() -> void:
	var world := _world()
	Engine.time_scale = 1.0
	var fx := FXManager.new()
	world.add_child(fx)
	var seen := {}               # body -> {hold: how far the palm was from its place at worst}
	var todo := {}               # body -> [weapon, move, dry]
	for id: String in WeaponDB.WEAPONS:
		for m: Array in [["shot", false], ["shot", true], ["reload", false], ["reload", true]]:
			if str(WeaponDB.WEAPONS[id]["slot"]) == "melee" or (id == "virote" and not m[1]):      # (a crossbow is empty after every shot)
				continue
			var skin := "eclipse" if m[1] else "veto"      # the shortest arms and the reference
			var av := Avatar.create(world, id, skin, "attack")
			av.position = Vector3(todo.size() * 3.0, 0, 0)
			av.state.weapon_id = id
			av.state.rounds = 0 if m[1] else 5
			todo[av] = [id, m[0], m[1]]
			seen[av] = {}
			av._skeleton.skeleton_updated.connect(func() -> void: _look_at_the_hands(av, seen[av]))
	var t := 0.0
	while t < 3.9:
		var dt := minf(tree.root.get_process_delta_time(), 0.05)
		for av: Avatar in todo:
			var spec: Dictionary = WeaponDB.get_spec(todo[av][0])
			var sec: float = float(spec["reload_time"])
			if todo[av][1] == "shot" and t >= 0.2 and av._since_fire > 5.0:
				av.fire()
			av.state.reloading = todo[av][1] == "reload" and t >= 0.2 and t < 0.2 + sec
			if todo[av][1] == "reload" and t >= 0.2 + sec:
				av.state.rounds = 5
			if todo[av][1] == "reload" and spec.has("reload_shell") and t >= 0.2:
				_feed(av.state, spec, todo[av][2], t - 0.2)
			av.apply(av.state)
		t += dt
		await tree.process_frame
	ok(fx._casing.size() == 8 + 4 + 3 + 6 + 4, "eight rifle shots, four of the lever and the slug gun, two reloads of the Shrike and two of the Estalo threw %d cases" % fx._casing.size())
	ok(fx._dropped.size() == 7, "four magazines (the Pilum's always, the others' when empty, the Kairos's never), a speedloader and two batteries are thrown away, %d were" % fx._dropped.size())
	for d: Dictionary in fx._dropped:
		ok(d["rest"] and absf((d["p"] as Vector3).y) < 0.05, "a magazine is %.2f m off the ground" % (d["p"] as Vector3).y)
	for av: Avatar in todo:
		var what := "%s %s%s" % [av.state.weapon_id, todo[av][1], " with none left" if todo[av][2] else ""]
		var bolt := av._arms.gun.gone({"shrike": "hammer", "estalo": "barrel", "fagulha": "cell", "virote": "carriage"}.get(av.state.weapon_id, "bolt"))
		var open: bool = todo[av][1] == "shot" and todo[av][2] and av.state.weapon_id not in ["estalo", "fagulha"]
		ok((bolt.origin.length() > 0.03 or bolt.basis.get_euler().length() > 0.5) == open, "%s: its bolt is %.0f mm out of its place when it is over" % [what, bolt.origin.length() * 1000.0])
		ok(not (seen[av] as Dictionary).is_empty() or todo[av][1] == "shot" and av.state.weapon_id not in ["merlin", "harrier", "peregrine", "acor"], what + ": no hand ever took hold of anything")
		for hold: String in seen[av]:
			ok(seen[av][hold] < OFF, "%s: the hand is %.1f cm from %s" % [what, seen[av][hold] * 100.0, hold])
		notes.append("%-32s %s" % [what, ", ".join((seen[av] as Dictionary).keys().map(func(h: String) -> String: return "%s %.1f cm" % [h, seen[av][h] * 100.0]))])
	world.queue_free()

## A tube is filled round by round: two of them, and what the match says meanwhile.
func _feed(st: AvatarState, spec: Dictionary, dry: bool, t: float) -> void:
	st.rounds = 0 if dry else 3
	for step: String in ["port" if dry and spec.get("port_load", false) else "start", "shell", "shell", "end"]:
		st.reload_stage = step
		st.reloading = true
		t -= float(spec["reload_start" if step == "port" else "reload_" + step])
		if t < 0.0:
			return
		st.rounds += 1 if step == "port" or step == "shell" else 0
	st.reload_stage = ""
	st.reloading = false

func _look_at_the_hands(av: Avatar, seen: Dictionary) -> void:
	var a := av._arms
	var p := av._pose
	for s in 2:
		var h := a.moves.hand("L" if s == 0 else "R")
		if h.is_empty() or a.moves.name == "draw" or a._brings != "" or h[0] == "l_support" or h[0] != h[4] or (h[3] as Dictionary).has("via") or a._hold(h[0])["on"] == "":
			continue
		var place: Vector3 = a.gun.node.transform * (a.gun.gone(a._hold(h[0])["on"]) * (a._hold(h[0])["at"] as Vector3)) * p.unit
		var bone := AvatarPose.HA_L if s == 0 else AvatarPose.HA_R
		var palm := p.gp[bone] * p.unit + p.gb[bone] * a._palm[s]
		seen[h[0]] = maxf(seen.get(h[0], 0.0), palm.distance_to(place))

func test_no_arm_spins_round_while_weapons_change() -> void:
	var world := _world()
	var av := Avatar.create(world, "x", "veto", "attack")
	var st := av.state
	st.primary_id = "peregrine"
	st.secondary_id = "shrike"
	var seen := {"was": {}, "worst": 0.0, "what": "", "doing": ""}
	av._skeleton.skeleton_updated.connect(func() -> void:
		var sec := clampf(tree.root.get_process_delta_time(), 1.0 / 60.0, 0.05)
		for k: int in [AvatarPose.UA_L, AvatarPose.LA_L, AvatarPose.HA_L, AvatarPose.UA_R, AvatarPose.LA_R, AvatarPose.HA_R]:
			var now := av._pose._q[k]
			if seen["was"].has(k) and (seen["was"][k] as Quaternion).angle_to(now) / sec > seen["worst"]:
				seen["worst"] = (seen["was"][k] as Quaternion).angle_to(now) / sec
				seen["what"] = "%s, %s" % [Avatar.HIT_BONES[k], seen["doing"]]
			seen["was"][k] = now)
	for m: Array in [["peregrine", {}], ["shrike", {}], ["knife", {}], ["peregrine", {}], ["knife", {"velocity": Vector3(0, 0, -6.85), "sprinting": true}], ["shrike", {}],
			["peregrine", {"nade": "flash"}], ["peregrine", {}], ["merlin", {}], ["merlin", {"wall_run": -1, "on_floor": false}], ["merlin", {"wall_run": 1, "on_floor": false}],
			["kestrel", {}], ["harrier", {}], ["harrier", {"reloading": true}], ["merlin", {"mantling": true, "on_floor": false}], ["shrike", {"reloading": true}], ["merlin", {}]]:
		var clean := AvatarState.new()
		for key: String in ["velocity", "sprinting", "nade", "wall_run", "on_floor", "reloading", "mantling"]:
			st.set(key, m[1].get(key, clean.get(key)))
		if WeaponDB.get_spec(m[0])["slot"] == "primary":
			st.primary_id = m[0]
		st.weapon_id = m[0]
		seen["doing"] = "going to %s %s" % [m[0], m[1]]
		var t := 0.0
		while t < 0.8:
			var dt := minf(tree.root.get_process_delta_time(), 0.05)
			t += dt
			av.position += st.velocity * dt
			av.apply(st)
			await tree.process_frame
	ok(seen["worst"] < SPIN, "the %s turns %.0f degrees in a sixtieth of a second" % [seen["what"], rad_to_deg(seen["worst"] / 60.0)])
	notes.append("the quickest: %s, %.0f degrees in a sixtieth of a second" % [seen["what"], rad_to_deg(seen["worst"] / 60.0)])
	world.queue_free()
	Engine.time_scale = 1.0

func _world() -> Node3D:
	Engine.time_scale = 4.0      # their seconds, not ours
	var world := Node3D.new()
	tree.root.add_child(world)
	var ground := StaticBody3D.new()
	var cs := CollisionShape3D.new()
	cs.shape = WorldBoundaryShape3D.new()
	ground.add_child(cs)
	world.add_child(ground)
	return world
