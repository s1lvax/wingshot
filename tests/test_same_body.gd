extends "res://tests/kit.gd"
## Every skin is hit in the same places, whatever it is doing: eight bodies go through the same moves side by side, and
## each hit shape is compared with the first body's on every frame. And what is hit is what is seen: no joint is drawn far
## from where it is hit.

const WORST := 0.001      # metres between any two skins
const DRAWN := 0.15       # metres between a joint as drawn and as hit (a longer arm puts its elbow further out to reach the same spot)
const NAMES := ["head", "chest", "stomach", "left upper arm", "left forearm", "right upper arm", "right forearm",
	"left thigh", "left shin", "right thigh", "right shin"]
const RUN := {"velocity": Vector3(0, 0, -4.9)}

# [name, seconds, what the player is doing, what happens at its start]
const MOVES := [
	["standing", 0.6, {}, ""], ["setting off", 0.5, RUN, ""], ["running, a shot", 0.6, RUN, "fire"],
	["hit while running", 0.5, RUN, "flinch"], ["sprinting", 0.8, {"velocity": Vector3(0, 0, -6.85), "sprinting": true}, ""],
	["stopping", 0.5, {}, ""], ["to the left", 0.6, {"velocity": Vector3(-4.9, 0, 0)}, ""],
	["to the right, aiming", 0.6, {"velocity": Vector3(3, 0, 0), "ads": 1.0}, ""],
	["backwards", 0.7, {"velocity": Vector3(0, 0, 4.9)}, ""], ["turning on the spot", 0.8, {"spin": 2.4}, ""],
	["reloading", 0.8, {"reloading": true}, ""], ["throwing", 0.7, {}, "throw"], ["knife", 0.7, {}, "melee"],
	["crouched", 0.5, {"stance": 1}, ""], ["crouched run", 0.7, {"stance": 1, "velocity": Vector3(0, 0, -3.4)}, ""],
	["crouched, looking up, aiming", 0.6, {"stance": 1, "aim_pitch": 0.7, "ads": 1.0}, ""],
	["jumping", 0.7, {"velocity": Vector3(0, 3, -4.9), "on_floor": false}, ""], ["landing", 0.4, RUN, ""],
	["sliding", 0.9, {"velocity": Vector3(0, 0, -9), "sliding": true}, ""],
	["along a wall", 0.8, {"velocity": Vector3(0, 0, -8.5), "wall_run": 1, "on_floor": false}, ""],
	["climbing", 0.4, {"velocity": Vector3(0, 1, -1), "mantling": true, "on_floor": false}, ""],
	["planting", 0.9, {"planting": true}, ""], ["looking down", 0.4, {"aim_pitch": -0.9}, ""]]

func test_every_skin_is_hit_in_the_same_places() -> void:
	Engine.time_scale = 4.0      # their seconds, not ours
	if tree.root.get_camera_3d() != null:      # another test's: bodies far from a camera are not posed on every frame
		tree.root.get_camera_3d().clear_current(false)
	var world := Node3D.new()
	tree.root.add_child(world)
	var ground := StaticBody3D.new()
	world.add_child(ground)
	_box(ground, Vector3(200, 1, 400), Vector3(0, -0.5, 0))
	var bodies: Array[Avatar] = []
	var drawn := {}      # skin -> [farthest a drawn joint is from the joint that is hit, which]
	for skin: String in Avatar.SKINS:
		var av := Avatar.create(world, skin, skin, "attack")
		av.position.x = bodies.size() * 4.0
		_box(ground, Vector3(0.2, 6, 400), Vector3(av.position.x + 1.0, 3, 0))      # the wall it runs along
		av._pose.clock = 5.0
		# read as it is drawn: what a skeleton modifier sets is gone again after the frame
		av._skeleton.skeleton_updated.connect(func() -> void:
			var worst := [0.0, ""]
			for k in Avatar.HIT_BONES.size():
				var at := av._skeleton.get_bone_global_pose(av._skeleton.find_bone(Avatar.HIT_BONES[k])).origin * av._unit
				if at.distance_to(av._pose.rp[k]) > worst[0]:
					worst = [at.distance_to(av._pose.rp[k]), "%s's %s" % [av.skin, Avatar.HIT_BONES[k]]]
			drawn[av.skin] = worst)
		bodies.append(av)
	for m: Array in MOVES:
		var st := AvatarState.new()
		st.weapon_id = "merlin" if m[3] != "melee" else "knife"
		for key: String in m[2]:
			if key != "spin":
				st.set(key, m[2][key])
		var worst := 0.0
		var which := 0
		var far := 0.0
		var off := 0.0
		var off_what := ""
		var t := 0.0
		var first := true
		while t < float(m[1]):
			var dt := minf(tree.root.get_process_delta_time(), 0.05)
			t += dt
			st.aim_yaw = float(m[2].get("spin", 0.0)) * t
			for av in bodies:
				if first:
					match m[3]:
						"fire": av.fire()
						"flinch": av.flinch(Vector3(1, 0, 0.3), "chest")
						"throw": av.throw_grenade()
						"melee": av.melee()
				av.position += Vector3(st.velocity.x, 0, st.velocity.z) * dt
				av.position.x += (bodies.find(av) * 4.0 - av.position.x) * (1.0 if st.velocity.x == 0.0 else 0.0)
				av.apply(st)
			first = false
			await tree.process_frame
			for k in NAMES.size():
				var a := bodies[0]._hit_shapes[k].position
				for av in bodies:
					var d := av._hit_shapes[k].position.distance_to(a)
					if d > worst:
						worst = d
						which = k
				far = maxf(far, Vector2(a.x, a.z).length())
			for d: Array in drawn.values():
				if d[0] > off and (t > 0.1 or m != MOVES[0]):
					off = d[0]
					off_what = d[1]
		ok(worst < WORST, "%s: the %s is %.1f mm apart" % [m[0], NAMES[which], worst * 1000.0])
		ok(off < DRAWN, "%s: %s is drawn %.0f mm from where it is hit" % [m[0], off_what, off * 1000.0])
		notes.append("%-30s %4.1f mm between skins; drawn at most %3.0f mm away (%s); reaches %.2f m from the player" % [m[0], worst * 1000.0, off * 1000.0, off_what, far])
	world.queue_free()
	Engine.time_scale = 1.0

func _box(on: StaticBody3D, size: Vector3, at: Vector3) -> void:
	var cs := CollisionShape3D.new()
	var box := BoxShape3D.new()
	box.size = size
	cs.shape = box
	cs.position = at
	on.add_child(cs)
