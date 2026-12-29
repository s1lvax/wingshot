extends Node3D
## Test stage for bodies and effects, on the real map, photographed from a player's eye.
##   scripts/chars/tools/offscreen.sh godot --path . res://scripts/chars/dev/chars_lab.tscn -- --shots <dir> --set ops,moves
## Sets: ops, moves, hands, deaths, fx, perf

const EYE := 1.64
const QUAY := Vector3(-12.0, 0.0, 49.0)       # open quay in full sun; look along +X to have the sun behind you
const AHEAD := Vector3(1, 0, 0)
const FACING := PI * 0.5                      # aim_yaw that looks back at the camera on the quay
const INDOOR := Vector3(9.0, 0.0, 37.0)       # inside the warehouse, dark
const STAIRS := Vector3(0.0, 0.0, 23.0)       # foot of the long stair, climbing toward -Z

var map: MapBuilder
var fx: FXManager
var cam: Camera3D
var out_dir := "/tmp/chars-lab"
var actors: Array[LabActor] = []
var actors_extra: Array[Node3D] = []

class LabActor extends Node3D:
	var avatar: Avatar
	var st := AvatarState.new()
	var drive: Callable            # optional: func(actor, t, dt)
	var t := 0.0
	var move := Vector3.ZERO       # world velocity; the actor really moves
	var treadmill := false         # play the motion without travelling
	func _process(dt: float) -> void:
		t += dt
		if drive.is_valid():
			drive.call(self, t, dt)
		st.velocity = move
		if not treadmill:
			global_position += move * dt
			# stand on whatever is below
			var q := PhysicsRayQueryParameters3D.create(global_position + Vector3(0, 0.9, 0), global_position - Vector3(0, 1.5, 0), 1)
			var hit := get_world_3d().direct_space_state.intersect_ray(q)
			if not hit.is_empty() and st.on_floor:
				global_position.y = (hit["position"] as Vector3).y
		avatar.apply(st)

func _ready() -> void:
	var args := OS.get_cmdline_user_args()
	var sets := ["ops"]
	for i in args.size():
		if args[i] == "--shots" and i + 1 < args.size():
			out_dir = args[i + 1]
		if args[i] == "--set" and i + 1 < args.size():
			sets = Array(args[i + 1].split(","))
	DirAccess.make_dir_recursive_absolute(out_dir)
	map = MapBuilder.new()
	add_child(map)
	map.build_map("ribeira")
	fx = FXManager.new()
	add_child(fx)
	cam = Camera3D.new()
	cam.fov = 90.0
	cam.near = 0.08
	cam.far = 420.0
	add_child(cam)
	cam.current = true
	await get_tree().create_timer(1.0).timeout
	for s: String in sets:
		if has_method("set_" + s):
			await call("set_" + s)
		clear()
	print("LAB_DONE ", out_dir)
	get_tree().quit()

# ------------------------------------------------------------------ helpers

func actor(skin: String, team: String, pos: Vector3, yaw: float, weapon := "peregrine") -> LabActor:
	var a := LabActor.new()
	add_child(a)
	a.global_position = pos
	a.avatar = Avatar.create(a, "lab%d" % actors.size(), skin, team)
	a.st.aim_yaw = yaw
	a.st.weapon_id = weapon
	actors.append(a)
	return a

func clear() -> void:
	for a in actors:
		a.queue_free()
	actors.clear()

## Camera at a player's eye standing at `feet`, looking at `target`.
func eye(feet: Vector3, target: Vector3, fov := 90.0) -> void:
	cam.fov = fov
	cam.global_position = feet + Vector3(0, EYE, 0)
	cam.look_at(target, Vector3.UP)

func wait(sec: float) -> void:
	await get_tree().create_timer(sec).timeout

func shot(shot_name: String) -> void:
	await RenderingServer.frame_post_draw
	get_viewport().get_texture().get_image().save_png("%s/%s.png" % [out_dir, shot_name])

func frames(shot_name: String, count: int, gap: float) -> void:
	for i in count:
		await RenderingServer.frame_post_draw
		get_viewport().get_texture().get_image().save_jpg("%s/%s_%02d.jpg" % [out_dir, shot_name, i], 0.9)
		await wait(gap)

# ------------------------------------------------------------------ sets

func set_ops() -> void:
	# each operator at 3 m and at 40 m in sun, then at 3 m indoors
	for i in Avatar.SKINS.size():
		var skin: String = Avatar.SKINS[i]
		var team := "attack" if i % 2 == 0 else "defense"
		var a := actor(skin, team, QUAY + AHEAD * 3.0, FACING + 0.5)
		eye(QUAY, a.global_position + Vector3(0, 1.0, 0))
		await wait(0.6)
		await shot("op_%s_3m" % skin)
		# 40 m away along a line that really is clear from eye to boots
		var far := QUAY + AHEAD * 40.0
		for k in 24:
			var d := Vector3(cos(k * TAU / 24.0), 0, sin(k * TAU / 24.0))
			var c := a.global_position + d * 40.0
			var g := ray(c + Vector3(0, 3, 0), c - Vector3(0, 3, 0))
			if g.is_empty() or absf((g["position"] as Vector3).y - a.global_position.y) > 0.5:
				continue
			c = g["position"]
			if ray(c + Vector3(0, EYE, 0), a.global_position + Vector3(0, 0.15, 0)).is_empty() and ray(c + Vector3(0, EYE, 0), a.global_position + Vector3(0, 1.5, 0)).is_empty():
				far = c
				break
		a.st.aim_yaw = atan2(-(far - a.global_position).x, -(far - a.global_position).z) + 0.4
		eye(far, a.global_position + Vector3(0, 1.0, 0))
		await wait(0.3)
		await shot("op_%s_40m" % skin)
		eye(far, a.global_position + Vector3(0, 1.0, 0), 18.0)
		await wait(0.2)
		await shot("op_%s_40m_scoped" % skin)
		if i < 1:
			var far60 := a.global_position + (far - a.global_position) * 1.5
			if true:
				# both sides next to each other, 60 m off, unscoped
				var other := actor("radar" if skin == "veto" else "veto", "defense" if team == "attack" else "attack", a.global_position + Vector3(0, 0, 1.6), a.st.aim_yaw)
				other.avatar.apply(other.st)
				eye(far60, a.global_position + Vector3(0, 1.0, 0.8))
				await wait(0.2)
				await shot("op_%s_60m" % skin)
		a.global_position = INDOOR + AHEAD * 3.0
		a.st.aim_yaw = FACING + 0.5
		eye(INDOOR, a.global_position + Vector3(0, 1.0, 0))
		await wait(0.3)
		await shot("op_%s_3m_indoor" % skin)
		clear()

## The climb and the two wall-runs, seven frames each, with the ledge and the wall they are made for.
func set_clips() -> void:
	var at := QUAY + AHEAD * 4.0
	var block := MeshInstance3D.new()
	block.mesh = BoxMesh.new()
	add_child(block)
	var body := StaticBody3D.new()
	var shape := CollisionShape3D.new()
	shape.shape = BoxShape3D.new()
	body.add_child(shape)
	block.add_child(body)
	# climb: a 1.25 m ledge in front (the body faces -Z)
	(block.mesh as BoxMesh).size = Vector3(1.6, 1.25, 1.2)
	(shape.shape as BoxShape3D).size = Vector3(1.6, 1.25, 1.2)
	block.global_position = at + Vector3(0, 0.625, -1.05)
	var a := actor("veto", "attack", at, 0.0)
	a.treadmill = true
	eye(at + Vector3(4.2, -0.4, -0.5), at + Vector3(0, 1.3, -0.5), 46.0)
	await wait(0.6)
	var t0 := a.t
	a.drive = func(x: LabActor, t: float, dt: float) -> void:
		var on := t - t0 < 0.25
		x.st.mantling = on
		x.st.on_floor = not on
		x.move = Vector3(0, 5.0, -2.4) if on else Vector3.ZERO
		x.global_position += x.move * dt
	await frames("clip_mantle", 7, 0.065)
	clear()
	for side: int in [-1, 1]:
		(block.mesh as BoxMesh).size = Vector3(0.3, 3.0, 5.0)
		(shape.shape as BoxShape3D).size = Vector3(0.3, 3.0, 5.0)
		block.global_position = at + Vector3((0.45 + 0.15) * side, 1.5, 0)      # its face 3 cm past the player's radius
		a = actor("veto", "attack", at, 0.0)
		a.treadmill = true
		a.st.on_floor = false
		a.st.wall_run = side
		a.move = Vector3(0, 0, -8.5)
		eye(at + Vector3(-3.4 * side, 0, -2.6), at + Vector3(0, 1.0, 0), 46.0)
		await wait(0.6)
		await frames("clip_wallrun_%s" % ("left" if side < 0 else "right"), 7, 0.08)
		clear()
	block.queue_free()
	# the smoke as it is now: from 10 m, then from the middle of it
	fx.smoke_explode(QUAY + AHEAD * 10.0)
	eye(QUAY, QUAY + AHEAD * 10.0 + Vector3(0, 1.4, 0), 90.0)
	await wait(3.0)
	await shot("smoke_from_10m")
	var mid: Vector3 = fx._smokes[0]["pos"]
	eye(Vector3(mid.x, QUAY.y, mid.z), Vector3(mid.x, QUAY.y, mid.z) + AHEAD * 5.0 + Vector3(0, 1.0, 0), 90.0)
	await wait(0.8)
	await shot("smoke_from_inside")
	fx.clear_all()

## GPU time of the frame and the effects' own script time, averaged over two seconds. Other programs on the
## machine do not skew these the way they skew frames per second.
func gpu_time(label: String) -> void:
	var rid := get_viewport().get_viewport_rid()
	var gpu := 0.0
	var n := 0
	FXManager.cost_usec = 0
	var end := Time.get_ticks_msec() + 2000
	while Time.get_ticks_msec() < end:
		await get_tree().process_frame
		gpu += RenderingServer.viewport_get_measured_render_time_gpu(rid)
		n += 1
	print("PERF LAG %s: GPU %.2f ms a frame, smoke script %.3f ms a frame" % [label, gpu / n, FXManager.cost_usec / 1000.0 / n])

## Frame time with no smoke, one, three, and with the camera inside one; then the worst frame when each streak
## machine is called in for the first and for the second time. Numbers only, no pictures.
func set_lag() -> void:
	RenderingServer.viewport_set_measure_render_time(get_viewport().get_viewport_rid(), true)
	DisplayServer.window_set_vsync_mode(DisplayServer.VSYNC_DISABLED)
	Engine.max_fps = 0
	eye(QUAY, QUAY + AHEAD * 14.0 + Vector3(0, 1.0, 0), 90.0)
	await wait(1.0)
	await gpu_time("no smoke")
	fx.smoke_explode(QUAY + AHEAD * 10.0)
	await wait(3.0)
	await gpu_time("one smoke at 10 m")
	fx.smoke_explode(QUAY + AHEAD * 14.0 + Vector3(0, 0, 5.0))
	fx.smoke_explode(QUAY + AHEAD * 14.0 + Vector3(0, 0, -5.0))
	await wait(3.0)
	await gpu_time("three smokes at 10 to 15 m")
	# the clouds have drifted down the wind: stand in the middle of the first one, wherever it is now
	var mid: Vector3 = fx._smokes[0]["pos"]
	var spot := Vector3(mid.x, QUAY.y, mid.z)
	eye(spot, spot + AHEAD * 5.0 + Vector3(0, 1.0, 0), 90.0)
	await wait(0.8)
	await gpu_time("camera inside a smoke, three alive")
	print("PERF LAG veil %.2f, puffs drawn %d" % [fx._veil_now, fx._puffs.visible_instance_count])
	fx.clear_all()
	await wait(0.5)
	await gpu_time("same spot, no smoke")
	eye(QUAY, QUAY + AHEAD * 14.0 + Vector3(0, 1.0, 0), 90.0)
	await wait(1.0)
	for pass_no in 2:
		for id: String in ["kite", "stoop", "eyrie"]:
			var last := Time.get_ticks_usec()
			var worst := 0.0
			fx.streak(id, QUAY + AHEAD * 8.0, "attack")
			for f in 40:
				await get_tree().process_frame
				var now := Time.get_ticks_usec()
				worst = maxf(worst, (now - last) / 1000.0)
				last = now
			print("PERF LAG streak %s, call %d: worst frame %.1f ms" % [id, pass_no + 1, worst])
			await wait(0.5)

## Every movement state, side-on at 4 m, four frames each (the body plays the motion on the spot).
func set_moves() -> void:
	var fwd := Vector3(0, 0, -1)
	var right := Vector3(1, 0, 0)
	var moves := {
		"idle": func(a: LabActor) -> void: pass,
		"walk": func(a: LabActor) -> void: a.move = fwd * 1.6,
		"run": func(a: LabActor) -> void: a.move = fwd * 5.4,
		"sprint": func(a: LabActor) -> void: a.move = fwd * 7.6; a.st.sprinting = true,
		"back": func(a: LabActor) -> void: a.move = fwd * -4.5,
		"strafe_right": func(a: LabActor) -> void: a.move = right * 5.4,
		"strafe_left": func(a: LabActor) -> void: a.move = right * -5.4,
		"diagonal": func(a: LabActor) -> void: a.move = (fwd + right).normalized() * 5.4,
		"crouch_idle": func(a: LabActor) -> void: a.st.stance = AvatarState.CROUCH,
		"crouch_walk": func(a: LabActor) -> void: a.st.stance = AvatarState.CROUCH; a.move = fwd * 3.4,
		"jump": func(a: LabActor) -> void: a.st.on_floor = false; a.move = fwd * 4.0 + Vector3.UP * 6.0,
		"fall": func(a: LabActor) -> void: a.st.on_floor = false; a.move = fwd * 4.0 + Vector3.DOWN * 9.0,
		"thrust": func(a: LabActor) -> void: a.st.on_floor = false; a.st.thrusting = true; a.move = fwd * 6.0 + Vector3.UP * 5.0,
		"wallrun_left": func(a: LabActor) -> void: a.st.on_floor = false; a.st.wall_run = -1; a.move = fwd * 8.5,
		"wallrun_right": func(a: LabActor) -> void: a.st.on_floor = false; a.st.wall_run = 1; a.move = fwd * 8.5,
		"slide": func(a: LabActor) -> void: a.st.sliding = true; a.st.stance = AvatarState.CROUCH; a.move = fwd * 9.0,
		"mantle": func(a: LabActor) -> void: a.st.mantling = true; a.st.on_floor = false; a.move = Vector3.UP * 2.0,
		"aim_up": func(a: LabActor) -> void: a.st.aim_pitch = 0.9,
		"aim_down": func(a: LabActor) -> void: a.st.aim_pitch = -0.9,
		"ads": func(a: LabActor) -> void: a.st.ads = 1.0,
		"reload": func(a: LabActor) -> void: a.st.reloading = true,
		"plant": func(a: LabActor) -> void: a.st.planting = true,
	}
	for m: String in moves:
		var a := actor("veto", "attack", QUAY + AHEAD * 4.0, 0.0)
		a.treadmill = true
		(moves[m] as Callable).call(a)
		if m.begins_with("strafe") or m.begins_with("wallrun") or m == "mantle":
			# from the front quarter: side steps and wall work are judged by the legs and the free hand
			eye(a.global_position + Vector3(3.4, 0, -2.6), a.global_position + Vector3(0, 1.0, 0), 46.0)
		else:
			eye(QUAY, a.global_position + Vector3(0, 1.0, 0), 40.0)
		await wait(0.55)
		await frames("move_%s" % m, 4, 0.09)
		clear()
	# one-shot actions
	for m: String in ["fire", "knife", "throw", "flinch", "land"]:
		var a := actor("veto", "attack", QUAY + AHEAD * 4.0, 0.0, "knife" if m == "knife" else "peregrine")
		a.treadmill = true
		eye(QUAY, a.global_position + Vector3(0, 1.0, 0), 40.0)
		await wait(0.5)
		match m:
			"fire": a.avatar.fire()
			"knife": a.avatar.melee()
			"throw": a.avatar.throw_grenade()
			"flinch": a.avatar.flinch(Vector3(0, 0, 1), "chest")
			"land":
				a.st.on_floor = false
				a.move = Vector3.DOWN * 9.0
				await wait(0.3)
				a.st.on_floor = true
				a.move = Vector3.ZERO
		await frames("act_%s" % m, 6, 0.1)
		clear()

## Both hands on each weapon, from the front quarter and the side, close.
func set_hands() -> void:
	for w: String in ["shrike", "merlin", "kestrel", "harrier", "peregrine", "knife"]:
		for view: Array in [["front", FACING + 0.6], ["side", 0.0], ["back", -FACING + 0.5]]:
			var a := actor("veto", "attack", QUAY + AHEAD * 2.2, view[1], w)
			eye(QUAY, a.global_position + Vector3(0, 1.3, 0), 38.0)
			await wait(0.45)
			await shot("hands_%s_%s" % [w, view[0]])
			clear()
	for skin: String in Avatar.SKINS:
		var a := actor(skin, "defense", QUAY + AHEAD * 2.2, FACING + 0.6, "peregrine")
		eye(QUAY, a.global_position + Vector3(0, 1.3, 0), 38.0)
		await wait(0.45)
		await shot("hands_skin_%s" % skin)
		clear()

## Each kind of death, six frames from the shot to the body at rest, then every skin's ragdoll at rest.
func set_deaths() -> void:
	var cases := [["head", "peregrine", Vector3(1, 0, 0)], ["chest", "harrier", Vector3(1, 0, 0)], ["stomach", "shrike", Vector3(1, 0, 0)],
		["leg", "merlin", Vector3(0, 0, -1)], ["arm", "kestrel", Vector3(0, 0, 1)], ["chest", "knife", Vector3(-1, 0, 0)],
		["chest", "bomb", Vector3(0.7, 0, 0.7)], ["chest", "molly", Vector3(0, 0, 0)], ["head", "peregrine", Vector3(-1, 0, 0)]]
	for c: Array in cases:
		var a := actor("veto", "attack", QUAY + AHEAD * 5.0, FACING + 0.3)
		a.treadmill = true
		eye(QUAY, a.global_position + Vector3(0.8, 0.7, 0), 46.0)
		await wait(0.5)
		a.avatar.die(c[2], c[0], c[1])
		a.st.alive = false
		await frames("death_%s_%s_%s" % [c[0], c[1], "front" if (c[2] as Vector3).x > 0.0 else "other"], 6, 0.28)
		await wait(2.0)
		await shot("rest_%s_%s_%s" % [c[0], c[1], "front" if (c[2] as Vector3).x > 0.0 else "other"])
		clear()
	# on the stairs, running: must come to rest on the steps
	var r := actor("radar", "defense", STAIRS + Vector3(0.5, 0, -2.0), 0.0)
	r.move = Vector3(0, 0, -3.0)
	eye(STAIRS + Vector3(-0.5, 0, 2.0), STAIRS + Vector3(0.3, 1.6, -6.0), 50.0)
	await wait(1.1)
	await shot("stairs_run")
	r.move = Vector3.ZERO
	r.avatar.die(Vector3(0, 0, 1), "chest", "harrier")
	r.st.alive = false
	await frames("death_stairs", 6, 0.3)
	await wait(2.5)
	await shot("rest_stairs")

# ------------------------------------------------------------------ effects

func ray(from: Vector3, to: Vector3) -> Dictionary:
	return get_world_3d().direct_space_state.intersect_ray(PhysicsRayQueryParameters3D.create(from, to, 1))

## Nearest wall around a place: {position, normal}.
func wall_near(origin: Vector3) -> Dictionary:
	var best := {}
	for i in 8:
		var d := Vector3(cos(i * PI / 4.0), 0, sin(i * PI / 4.0))
		var hit := ray(origin + Vector3(0, 1.3, 0), origin + Vector3(0, 1.3, 0) + d * 30.0)
		if not hit.is_empty() and absf((hit["normal"] as Vector3).y) < 0.3:
			if best.is_empty() or origin.distance_to(hit["position"]) < origin.distance_to(best["position"]):
				best = hit
	return best

## Every effect, once in full sun on the quay and once in the dark warehouse.
func set_fx() -> void:
	for place: Array in [["sun", QUAY], ["dark", INDOOR]]:
		if OS.get_environment("LAB_PLACE") != "" and OS.get_environment("LAB_PLACE") != place[0]:
			continue
		var tag: String = place[0]
		var base: Vector3 = place[1]
		var ground := base + AHEAD * 3.5
		var g := ray(ground + Vector3(0, 1, 0), ground - Vector3(0, 2, 0))
		if not g.is_empty():
			ground = g["position"]
		# muzzle flash, smoke, light and casing for each weapon, side-on at 3 m
		for w: String in ["shrike", "merlin", "kestrel", "harrier", "peregrine"]:
			var a := actor("veto", "attack", base + AHEAD * 3.0, 0.0, w)
			eye(base, a.global_position + Vector3(0, 1.3, -0.6), 60.0)
			await wait(0.5)
			a.avatar.fire()
			await frames("fx_%s_muzzle_%s" % [tag, w], 4, 0.0)
			clear()
		# tracers going away from the eye, and the heavy rifle's vapour trail
		eye(base, base + AHEAD * 30.0 + Vector3(0, 1.4, 0), 70.0)
		var from := base + Vector3(0.4, 1.4, 0.5)
		for w: String in ["merlin", "harrier"]:
			var end := ray(from, from + AHEAD * 80.0 + Vector3(0, 0.5, 2.0))
			var to: Vector3 = end["position"] if not end.is_empty() else from + AHEAD * 80.0
			Engine.time_scale = 0.08         # a round crosses the quay in three frames: slowed to be photographed
			fx.tracer(w, from, to)
			await frames("fx_%s_tracer_%s" % [tag, w], 4, 0.0)
			Engine.time_scale = 1.0
			await frames("fx_%s_trail_%s" % [tag, w], 3, 0.4)
		# crossing shots seen from the side
		for i in 5:
			fx.tracer("peregrine", base + AHEAD * 12.0 + Vector3(0, 1.2 + i * 0.2, -15.0), base + AHEAD * 12.0 + Vector3(0, 1.2 + i * 0.2, 15.0))
		Engine.time_scale = 0.08
		await frames("fx_%s_tracer_cross" % tag, 3, 0.0)
		Engine.time_scale = 1.0
		# impacts on each kind of surface: on the ground 3.5 m ahead and on the nearest wall
		var wall := wall_near(base)
		for look: String in ["plaster", "brick", "azulejo", "wood", "metal", "rust", "glass", "water", "sand", "cloth", "foliage"]:
			eye(base, ground, 50.0)
			for i in 4:
				fx.impact(ground + Vector3(randf_range(-0.4, 0.4), 0, randf_range(-0.4, 0.4)), Vector3.UP, look, (ground - cam.global_position).normalized(), "peregrine")
			await frames("fx_%s_impact_ground_%s" % [tag, look], 3, 0.06)
		await wait(1.5)
		await shot("fx_%s_marks_ground" % tag)
		if not wall.is_empty():
			var wp: Vector3 = wall["position"]
			var wn: Vector3 = wall["normal"]
			var stand := Vector3(wp.x, base.y, wp.z) + wn * 3.0
			var side := wn.cross(Vector3.UP)
			eye(stand, wp, 60.0)
			await wait(0.2)
			var col := 0
			for look: String in ["plaster", "azulejo", "wood", "metal", "glass"]:
				for i in 3:
					fx.impact(wp + side * (col * 0.5 - 1.0 + randf_range(-0.12, 0.12)) + Vector3(0, randf_range(-0.4, 0.4), 0), wn, look, -wn, "harrier" if i == 0 else "merlin")
				col += 1
				await frames("fx_%s_impact_wall_%s" % [tag, look], 2, 0.07)
			await wait(1.6)
			await shot("fx_%s_marks_wall" % tag)
			fx.exit_puff(wp + Vector3(0, 0.3, 0), wn, "plaster", wn)
			await frames("fx_%s_exit_puff" % tag, 4, 0.08)
			# blood: a body standing a metre from the wall, hit from the camera side
			var v := actor("radar", "defense", Vector3(wp.x, base.y, wp.z) + wn * 0.9, 0.0)
			await wait(0.4)
			fx.blood(v.global_position + Vector3(0, 1.3, 0), -wn, "chest")
			v.avatar.flinch(wn, "chest")
			await frames("fx_%s_blood" % tag, 4, 0.07)
			clear()
		# casings: five shots, then where they lie
		var s := actor("veto", "attack", base + AHEAD * 2.5, 0.0, "merlin")
		eye(base, s.global_position + Vector3(0, 0.6, 0), 55.0)
		await wait(0.4)
		for i in 5:
			s.avatar.fire()
			await wait(0.12)
		await frames("fx_%s_casings" % tag, 4, 0.15)
		clear()
		# what a body kicks up
		eye(base, ground + Vector3(0, 0.4, 0), 50.0)
		fx.land_dust(ground, "cobble", 1.0)
		await frames("fx_%s_land_dust" % tag, 3, 0.12)
		for i in 4:
			fx.step_dust(ground + Vector3(0, 0, i * 0.5 - 1.0), "sand", 1.0)
		await frames("fx_%s_step_dust" % tag, 2, 0.12)
		for i in 12:
			fx.slide_scrape(ground + Vector3(0, 0, i * 0.2 - 1.2), Vector3(0, 0, 9), "cobble")
			await get_tree().process_frame
		await frames("fx_%s_slide" % tag, 2, 0.08)
		var t := actor("veto", "attack", base + AHEAD * 4.0 + Vector3(0, 1.2, 0), 0.0)
		t.treadmill = true
		t.st.on_floor = false
		t.st.thrusting = true
		t.move = Vector3(0, 4, -5)
		eye(base, t.global_position + Vector3(0, 0.6, 0), 55.0)
		await wait(0.5)
		await frames("fx_%s_thrust" % tag, 3, 0.1)
		clear()
		# flash: from the eye of someone looking at it
		eye(base, base + AHEAD * 7.0 + Vector3(0, 1.2, 0), 90.0)
		await wait(0.3)
		fx.flash_explode(base + AHEAD * 7.0 + Vector3(0, 1.2, 0))
		await frames("fx_%s_flash" % tag, 6, 0.5)
		await wait(1.0)
		# molly: bursts, spreads, burns, dies; a second one put out by smoke
		var back := actor("radar", "defense", base + AHEAD * 13.0, FACING)
		fx.throw_grenade("molly", "lab", base + Vector3(0, 1.5, 0), AHEAD + Vector3(0, -0.1, 0))
		await frames("fx_%s_molly_throw" % tag, 3, 0.12)
		fx.molly_explode(base + AHEAD * 7.0)
		await frames("fx_%s_molly" % tag, 4, 0.5)
		await wait(2.5)
		await frames("fx_%s_molly_late" % tag, 3, 1.2)
		await wait(1.0)
		await shot("fx_%s_molly_scorch" % tag)
		fx.molly_explode(base + AHEAD * 7.0)
		await wait(2.0)
		# smoke on top of the fire: the fire goes out; the body 13 m off must not be seen through it
		fx.smoke_explode(base + AHEAD * 7.5)
		await frames("fx_%s_smoke_open" % tag, 4, 0.45)
		await wait(4.0)
		await shot("fx_%s_smoke_6s" % tag)
		print("smoke_blocks ", fx.smoke_blocks(cam.global_position, back.global_position + Vector3(0, 1.3, 0)))
		await wait(6.0)
		await shot("fx_%s_smoke_12s" % tag)
		await wait(2.6)
		await frames("fx_%s_smoke_end" % tag, 3, 1.0)
		clear()
		# the bomb: armed lamp between beeps and on a beep, then the explosion from 25 m
		var site := base + AHEAD * 4.0
		fx.update_bomb_visual("planted", Vector3(site.x, ground.y, site.z))
		eye(base, site + Vector3(0, 0.1, 0), 40.0)
		await wait(0.5)
		await shot("fx_%s_bomb_dark" % tag)
		fx._bomb_pulse = 1.0
		await frames("fx_%s_bomb_beep" % tag, 3, 0.06)
		eye(base - AHEAD * 14.0 if tag == "sun" else base - AHEAD * 4.0, site + Vector3(0, 3.0, 0), 90.0)
		await wait(0.2)
		fx.update_bomb_visual("exploded", site)
		await frames("fx_%s_bomb_explode" % tag, 8, 0.3)
		await wait(2.0)
		# streaks
		for id: String in ["kite", "stoop", "eyrie"]:
			fx.streak(id, base + AHEAD * 8.0, "attack")
			await wait(1.6)
			var sn: Node3D = fx._streaks[-1]["node"]
			eye(base, sn.global_position, 80.0 if id != "kite" else 25.0)
			await shot("fx_%s_streak_%s" % [tag, id])
			await wait(1.2)
			eye(base, sn.global_position, 80.0 if id != "kite" else 25.0)
			await shot("fx_%s_streak_%s_b" % [tag, id])
		var k := 0
		for id: String in ["kite", "stoop", "eyrie"]:
			var m: Node3D = FXKit.build(id, Avatar.TEAM_COLORS["attack"])
			add_child(m)
			m.global_position = base + AHEAD * 3.0 + Vector3(0, 0.6, (k - 1) * 1.4)
			m.rotation.y = 0.6
			k += 1
			actors_extra.append(m)
		eye(base, base + AHEAD * 3.0 + Vector3(0, 1.1, 0), 70.0)
		await wait(0.2)
		await shot("fx_%s_streak_models" % tag)
		for m in actors_extra:
			m.queue_free()
		actors_extra.clear()
		fx.clear_all()
		await wait(0.3)

## Are the pooled particles really there, the size asked for, and alive as long as they should be?
func set_fxdbg() -> void:
	eye(QUAY, QUAY + AHEAD * 6.0 + Vector3(0, 1.2, 0), 70.0)
	await wait(0.3)
	for k in 10:
		for j in 6:
			fx.pools.emit(k, QUAY + AHEAD * 6.0 + Vector3(0, 0.3 + j * 0.4, (k - 4.5) * 0.9), Vector3.ZERO, Color(1, 0.3, 0.2, 1), 0.3)
	await frames("dbg", 6, 0.12)

# ------------------------------------------------------------------ frame rate

func measure(label: String, sec: float) -> void:
	var times := PackedFloat32Array()
	Avatar.cost_usec = 0
	AvatarPose.cost_usec = 0
	var last := Time.get_ticks_usec()
	var end := last + int(sec * 1e6)
	while Time.get_ticks_usec() < end:
		await get_tree().process_frame
		var now := Time.get_ticks_usec()
		times.append((now - last) / 1000.0)
		last = now
	print("PERF   body code per frame: apply+hit shapes %.2f ms, pose %.2f ms" % [Avatar.cost_usec / 1000.0 / times.size(), AvatarPose.cost_usec / 1000.0 / times.size()])
	times.sort()
	var sum := 0.0
	for t in times:
		sum += t
	var worst := times[int(times.size() * 0.99)]
	print("PERF %s: avg %.1f fps (%.2f ms), 1%% worst frame %.2f ms = %.0f fps, frames %d" % [label, 1000.0 * times.size() / sum, sum / times.size(), worst, 1000.0 / worst, times.size()])

## Ten, then twenty bodies running and firing in view at 1600x900, then the same with smoke and fire burning.
func set_perf() -> void:
	DisplayServer.window_set_vsync_mode(DisplayServer.VSYNC_DISABLED)
	Engine.max_fps = 0
	eye(QUAY, QUAY + AHEAD * 14.0 + Vector3(0, 1.0, 0), 90.0)
	await wait(1.0)
	await measure("empty map", 4.0)
	var weapons := ["shrike", "merlin", "kestrel", "harrier", "peregrine"]
	for n: int in [10, 20]:
		while actors.size() < n:
			var i := actors.size()
			var a := actor(Avatar.SKINS[i % 8], "attack" if i % 2 == 0 else "defense",
				QUAY + AHEAD * (7.0 + (i % 5) * 3.5) + Vector3(0, 0, (i / 5) * 2.4 - 3.6), 0.0, weapons[i % 5])
			a.drive = func(me: LabActor, t: float, _dt: float) -> void:
				# run a small loop and fire about twice a second, every shot with tracer, impact and casing
				var ang := t * 1.1 + i
				me.move = Vector3(cos(ang), 0, sin(ang)) * 4.5
				me.st.aim_yaw = ang
				if randf() < _dt * 2.0:
					me.avatar.fire()
					var from := me.avatar.muzzle_transform().origin
					var to := from + Vector3(cos(ang), -0.12, sin(ang)).normalized() * 30.0
					var hit := ray(from, to)
					fx.tracer(me.st.weapon_id, from, hit["position"] if not hit.is_empty() else to)
					if not hit.is_empty():
						fx.impact(hit["position"], hit["normal"], "cobble", (to - from).normalized(), me.st.weapon_id)
		await wait(1.5)
		await measure("%d players running and firing" % n, 6.0)
		await shot("perf_%d" % n)
	fx.smoke_explode(QUAY + AHEAD * 10.0)
	fx.molly_explode(QUAY + AHEAD * 16.0 + Vector3(0, 0, 3.0))
	fx.molly_explode(QUAY + AHEAD * 8.0 + Vector3(0, 0, -3.0))
	await wait(2.0)
	await measure("20 players firing, smoke and two fires", 4.5)
	await shot("perf_20_smoke_fire")

## Where the time goes: twenty bodies standing, then hidden, with triangle and draw-call counts.
func set_perf2() -> void:
	DisplayServer.window_set_vsync_mode(DisplayServer.VSYNC_DISABLED)
	Engine.max_fps = 0
	eye(QUAY, QUAY + AHEAD * 14.0 + Vector3(0, 1.0, 0), 90.0)
	await wait(1.0)
	await measure("empty", 3.0)
	print("PERF tris %d draws %d" % [Performance.get_monitor(Performance.RENDER_TOTAL_PRIMITIVES_IN_FRAME), Performance.get_monitor(Performance.RENDER_TOTAL_DRAW_CALLS_IN_FRAME)])
	for i in 20:
		actor(Avatar.SKINS[i % 8], "attack", QUAY + AHEAD * (7.0 + (i % 5) * 3.5) + Vector3(0, 0, (i / 5) * 2.4 - 3.6), 0.0, ["shrike", "merlin", "kestrel", "harrier", "peregrine"][i % 5])
	await wait(1.5)
	await measure("20 standing", 3.0)
	print("PERF tris %d draws %d process %.2f ms" % [Performance.get_monitor(Performance.RENDER_TOTAL_PRIMITIVES_IN_FRAME), Performance.get_monitor(Performance.RENDER_TOTAL_DRAW_CALLS_IN_FRAME), Performance.get_monitor(Performance.TIME_PROCESS) * 1000.0])
	for a in actors:
		a.avatar.visible = false
	await wait(0.5)
	await measure("20 standing, hidden", 3.0)
	print("PERF process %.2f ms" % (Performance.get_monitor(Performance.TIME_PROCESS) * 1000.0))
	for a in actors:
		a.avatar.visible = true
		if is_instance_valid(a.avatar._weapon):
			a.avatar._weapon.visible = false
	await wait(0.5)
	await measure("20 standing, no weapons", 3.0)
	print("PERF tris %d draws %d" % [Performance.get_monitor(Performance.RENDER_TOTAL_PRIMITIVES_IN_FRAME), Performance.get_monitor(Performance.RENDER_TOTAL_DRAW_CALLS_IN_FRAME)])
	for a in actors:
		a.set_process(false)
		a.avatar.set_process(false)
	await wait(0.5)
	await measure("20 visible, not updated", 3.0)

## Checks with numbers: every skin is hit in the same places; a body stands up again after dying.
func set_check() -> void:
	var ref: Array[Vector3] = []
	var worst := 0.0
	# every skin at once and at the same point of its breathing: what is left is the skin alone
	for skin: String in Avatar.SKINS:
		var a := actor(skin, "attack", QUAY + AHEAD * 4.0 + Vector3(float(actors.size()) * 1.5, 0, 0), 0.0)
		a.treadmill = true
		a.st.stance = AvatarState.CROUCH    # a held pose with bent legs and a raised rifle: no step phase to differ by
		a.st.aim_pitch = 0.3
		a.avatar._pose.clock = 0.0
	await wait(1.2)
	await get_tree().physics_frame
	for a: LabActor in actors:
		var skin := a.avatar.skin
		var pts: Array[Vector3] = []
		var head_y := 0.0
		for area: Area3D in a.avatar.hit_areas():
			for cs in area.get_children():
				if cs is CollisionShape3D:
					pts.append(a.to_local((cs as CollisionShape3D).global_position))
					if area.get_meta("hit_zone") == "head":
						head_y = pts[-1].y
		if ref.is_empty():
			ref = pts
		var dev := 0.0
		var each := ""
		for i in pts.size():
			dev = maxf(dev, pts[i].distance_to(ref[i]))
			each += "%d " % int(pts[i].distance_to(ref[i]) * 1000.0)
		print("CHECK   per shape mm: ", each)
		worst = maxf(worst, dev)
		print("CHECK hit shapes %s: %d shapes, head centre %.3f m, furthest from veto %.1f mm" % [skin, pts.size(), head_y, dev * 1000.0])
	clear()
	await get_tree().process_frame
	print("CHECK hit shapes worst difference between skins: %.1f mm" % (worst * 1000.0))
	# how far the hit shapes reach from where the player really is: standing, sprinting, sliding, climbing
	for what: String in ["stand", "sprint", "slide", "climb"]:
		var m := actor("veto", "attack", QUAY + AHEAD * 4.0, 0.0)
		m.treadmill = true
		m.st.sliding = what == "slide"
		m.st.sprinting = what == "sprint"
		m.move = Vector3(0, 0, -7.6) if what in ["slide", "sprint"] else Vector3.ZERO
		await wait(0.6)
		var t0 := m.t
		var aside := {"head": 0.0, "chest": 0.0, "stomach": 0.0}
		var low := 9.0
		while m.t - t0 < 0.6:
			if what == "climb":
				var on := m.t - t0 < 0.25
				m.st.mantling = on
				m.st.on_floor = not on
			await get_tree().process_frame
			for area: Area3D in m.avatar.hit_areas():
				for cs in area.get_children():
					if cs is CollisionShape3D:
						var at := m.to_local((cs as CollisionShape3D).global_position)
						var zone: String = area.get_meta("hit_zone")
						if aside.has(zone):
							aside[zone] = maxf(aside[zone], Vector2(at.x, at.z).length())
						low = minf(low, at.y)
		print("CHECK reach %s: head %.2f m, chest %.2f m, belly %.2f m from the player's centre; lowest limb %.2f m up" % [what, aside["head"], aside["chest"], aside["stomach"], low])
		clear()
		await get_tree().process_frame
	var b := actor("radar", "defense", QUAY + AHEAD * 4.0, FACING)
	eye(QUAY, b.global_position + Vector3(0, 1.0, 0), 60.0)
	await wait(0.4)
	b.avatar.die(Vector3(1, 0, 0), "chest", "harrier")
	b.st.alive = false
	await wait(2.0)
	b.st.alive = true
	b.avatar.respawn()
	await wait(0.6)
	print("CHECK respawn: dead=%s head at %.2f m" % [b.avatar.is_dead(), b.avatar.head_position().y - b.global_position.y])
	await shot("check_respawn")
	b.avatar.set_skin("tundra")
	b.avatar.set_team("attack")
	b.avatar.set_revealed(true)
	await wait(0.4)
	await shot("check_skin_swap_revealed")
	b.avatar.set_revealed(false)
	var fp := actor("veto", "attack", QUAY, -FACING)
	fp.avatar.queue_free()
	fp.avatar = Avatar.create(fp, "fp", "veto", "attack", true)
	eye(QUAY, QUAY + AHEAD * 4.0 + Vector3(0, -0.6, 0), 90.0)
	await wait(0.5)
	await shot("check_first_person_shadow_only")

## The fighting stance: idle from the side and the front, then walk and sprint from the side.
func set_stance() -> void:
	for view: Array in [["side", 0.0], ["front", FACING], ["quarter", FACING * 0.5]]:
		for pair: Array in [["veto", "attack", "peregrine"], ["radar", "defense", "shrike"]]:
			var a := actor(pair[0], pair[1], QUAY + AHEAD * 3.2, view[1], pair[2])
			a.treadmill = true
			eye(QUAY, a.global_position + Vector3(0, 0.95, 0), 42.0)
			await wait(1.3)
			await shot("stance_idle_%s_%s" % [view[0], pair[0]])
			for area: Area3D in a.avatar.hit_areas():
				if area.get_meta("hit_zone") == "head":
					print("STANCE %s idle: head hit centre %.3f m above the feet, head joint %.3f m" % [pair[0], (area.get_child(0) as Node3D).global_position.y - a.global_position.y, a.avatar.head_position().y - a.global_position.y])
			a.avatar.fire()
			a.st.ads = 1.0
			await wait(0.5)
			await shot("stance_aim_%s_%s" % [view[0], pair[0]])
			clear()
	for mv: Array in [["walk", 2.2, false], ["run", 5.4, false], ["sprint", 7.6, true]]:
		var a := actor("veto", "attack", QUAY + AHEAD * 3.6, 0.0)
		a.treadmill = true
		a.move = Vector3(0, 0, -float(mv[1]))
		a.st.sprinting = mv[2]
		eye(QUAY, a.global_position + Vector3(0, 0.95, 0), 42.0)
		await wait(0.9)
		await frames("stance_%s" % mv[0], 4, 0.1)
		clear()

## Only the molly and the smoke, in the sun and in the dark room: near, far, late, and what is left.
func set_fire() -> void:
	for place: Array in [["sun", QUAY], ["dark", INDOOR]]:
		if OS.get_environment("LAB_PLACE") != "" and OS.get_environment("LAB_PLACE") != place[0]:
			continue
		var tag: String = place[0]
		var base: Vector3 = place[1]
		var reach := 7.0 if tag == "sun" else 5.0
		actor("radar", "defense", base + AHEAD * (reach + 4.0), FACING)
		eye(base, base + AHEAD * reach + Vector3(0, 0.6, 0), 80.0)
		await wait(0.3)
		fx.molly_explode(base + AHEAD * reach)
		await wait(0.25)
		await shot("fire_%s_0_catch" % tag)
		await wait(0.5)
		await shot("fire_%s_1_spread" % tag)
		await wait(1.5)
		await frames("fire_%s_2_full" % tag, 3, 0.35)
		if tag == "sun":
			eye(base - AHEAD * 18.0, base + AHEAD * reach + Vector3(0, 0.6, 0), 80.0)
			await shot("fire_sun_3_from_25m")
			eye(base, base + AHEAD * reach + Vector3(0, 0.6, 0), 80.0)
		await wait(3.6)
		await shot("fire_%s_4_dying" % tag)
		await wait(1.6)
		await shot("fire_%s_5_scorch" % tag)
		cam.global_position = base + AHEAD * (reach - 2.5) + Vector3(0, 3.0, 0)
		cam.look_at(base + AHEAD * reach)
		await shot("fire_%s_5b_scorch_above" % tag)
		eye(base, base + AHEAD * reach + Vector3(0, 0.6, 0), 80.0)
		fx.smoke_explode(base + AHEAD * reach)
		await wait(1.0)
		await shot("fire_%s_6_smoke_1s" % tag)
		await wait(5.0)
		await shot("fire_%s_7_smoke_6s" % tag)
		fx.clear_all()
		clear()
		await wait(0.3)

## The three streak machines close up, standing still, then in the air as the game shows them.
func set_kit() -> void:
	var at := QUAY + AHEAD * 4.0
	var i := 0
	for id: String in ["kite", "eyrie", "stoop"]:
		var m := FXKit.build(id, Avatar.TEAM_COLORS["attack"])
		add_child(m)
		m.global_position = at + Vector3(0, 1.25, 0)
		for yaw: float in [0.7, 2.6]:
			m.rotation = Vector3(0.25, yaw, 0.0)
			eye(QUAY + AHEAD * (2.9 if id == "stoop" else 0.0), m.global_position, 34.0 if id != "stoop" else 30.0)
			await wait(0.2)
			await shot("kit_%s_%d" % [id, i])
			i += 1
		m.queue_free()
	actor("veto", "attack", at, FACING)
	for id: String in ["kite", "eyrie", "stoop"]:
		fx.streak(id, at, "attack")
	eye(QUAY, at + Vector3(0, 6.0, 0), 80.0)
	await wait(2.5)
	await shot("kit_in_use")

## The knife in the hand: standing, from the front, the side and the back quarter, then mid-swing.
func set_knife() -> void:
	var a := actor("veto", "attack", QUAY + AHEAD * 4.0, FACING, "knife")
	a.treadmill = true
	await wait(0.6)
	var hand := a.global_position + Vector3(0, 1.25, 0)
	for v: Array in [["front", Vector3(-1.6, 0.0, 0.25)], ["side", Vector3(-0.3, 0.0, 1.6)], ["back", Vector3(1.1, 0.0, 1.2)]]:
		cam.fov = 38.0
		cam.global_position = hand + (v[1] as Vector3) + Vector3(0, 0.15, 0)
		cam.look_at(hand)
		await wait(0.15)
		await shot("knife_hold_%s" % v[0])
	cam.global_position = hand + Vector3(-2.2, 0.2, 1.2)
	cam.look_at(hand)
	a.avatar.melee()
	await frames("knife_swing", 5, 0.07)

## What ten bodies cost near (all within 20 m) and far (45 to 60 m), standing and running, against the empty map.
func set_cost() -> void:
	DisplayServer.window_set_vsync_mode(DisplayServer.VSYNC_DISABLED)
	Engine.max_fps = 0
	var far60 := QUAY - AHEAD * 40.0
	for place: Array in [["near", QUAY, 7.0], ["far", QUAY, 46.0]]:
		eye(place[1], (place[1] as Vector3) + AHEAD * 14.0 + Vector3(0, 1.0, 0), 90.0)
		await wait(0.8)
		await measure("%s: empty" % place[0], 3.0)
		for i in 10:
			var a := actor(Avatar.SKINS[i % 8], "attack" if i % 2 == 0 else "defense",
				(place[1] as Vector3) + AHEAD * (float(place[2]) + (i % 5) * 3.0) + Vector3(0, 0, (i / 5) * 2.4 - 1.2), FACING, ["shrike", "merlin", "kestrel", "harrier", "peregrine"][i % 5])
			a.treadmill = true
			a.move = Vector3(0, 0, 4.5) if i % 2 == 0 else Vector3.ZERO
		await wait(1.5)
		await measure("%s: ten bodies" % place[0], 4.0)
		print("PERF tris %d draws %d" % [Performance.get_monitor(Performance.RENDER_TOTAL_PRIMITIVES_IN_FRAME), Performance.get_monitor(Performance.RENDER_TOTAL_DRAW_CALLS_IN_FRAME)])
		await shot("cost_%s" % place[0])
		clear()
		await wait(0.5)

## Close looks that were missing: hits on a real sunlit wall, casings, dust from feet, each skin's hands on the rifle.
func set_inspect() -> void:
	var from := QUAY + AHEAD * 6.0 + Vector3(0, 1.3, 0)
	var wall := ray(from, from + Vector3(0, 0, -25.0))
	if not wall.is_empty():
		var wp: Vector3 = wall["position"]
		var wn: Vector3 = wall["normal"]
		var side := wn.cross(Vector3.UP)
		cam.fov = 55.0
		cam.global_position = wp + wn * 2.4 + side * 0.9 + Vector3(0, 0.2, 0)
		cam.look_at(wp)
		await wait(0.3)
		await shot("inspect_wall_0_clean")
		var col := 0
		for look: String in ["plaster", "brick", "azulejo", "wood", "metal"]:
			for i in 3:
				fx.impact(wp + side * (col * 0.45 - 0.9 + randf_range(-0.1, 0.1)) + Vector3(0, randf_range(-0.35, 0.35), 0), wn, look, -wn, "harrier" if i == 0 else "merlin")
			col += 1
			await frames("inspect_wall_hit_%s" % look, 2, 0.06)
		await wait(1.8)
		await shot("inspect_wall_9_marks")
		cam.global_position = wp + wn * 0.9 + Vector3(0, 0.05, 0)
		cam.look_at(wp)
		await shot("inspect_wall_9_marks_close")
	clear()
	# casings: seen from low on the shooter's right, in the air and lying
	var s := actor("veto", "attack", QUAY + AHEAD * 4.0, FACING, "merlin")
	await wait(0.5)
	cam.fov = 50.0
	cam.global_position = s.global_position + Vector3(0.3, 0.55, -1.9)
	cam.look_at(s.global_position + Vector3(0, 0.9, -0.3))
	for i in 6:
		s.avatar.fire()
		if i == 3:
			await frames("inspect_casings_air", 3, 0.03)
		await wait(0.11)
	await wait(1.0)
	cam.global_position = s.global_position + Vector3(0.2, 0.5, -1.3)
	cam.look_at(s.global_position + Vector3(0.0, 0.0, -0.6))
	await shot("inspect_casings_lying")
	clear()
	# dust: a sprint past the eye, a hard landing, a slide
	var r := actor("radar", "defense", QUAY + AHEAD * 5.0, 0.0)
	r.treadmill = true
	r.move = Vector3(0, 0, -7.6)
	r.st.sprinting = true
	cam.fov = 45.0
	cam.global_position = r.global_position + Vector3(-3.2, 0.5, 0.4)
	cam.look_at(r.global_position + Vector3(0, 0.4, 0))
	await wait(0.6)
	await frames("inspect_dust_sprint", 4, 0.09)
	r.st.sprinting = false
	r.st.sliding = true
	r.st.stance = AvatarState.CROUCH
	r.move = Vector3(0, 0, -9.0)
	await wait(0.25)
	await frames("inspect_dust_slide", 3, 0.09)
	r.st.sliding = false
	r.st.stance = AvatarState.STAND
	r.move = Vector3.ZERO
	fx.land_dust(r.global_position, "cobble", 1.0)
	await frames("inspect_dust_land", 3, 0.07)
	clear()
	# hands on the rifle, every skin, close
	for skin: String in Avatar.SKINS:
		var a := actor(skin, "defense", QUAY + AHEAD * 4.0, FACING, "peregrine")
		a.st.ads = 1.0
		await wait(0.5)
		cam.fov = 26.0
		cam.global_position = a.global_position + Vector3(-1.5, 1.45, -0.9)
		cam.look_at(a.global_position + Vector3(-0.25, 1.38, 0))
		await wait(0.1)
		await shot("inspect_hands_%s" % skin)
		clear()

# ------------------------------------------------------------------ the ideas round

## Scope glint: what an enemy sees of someone scoped in on him. Near, mid and far; just outside the cone;
## the first half second; behind a wall.
func set_glint() -> void:
	Avatar.viewer_team = "attack"
	for d: Array in [["12m", 12.0, 30.0], ["35m", 35.0, 30.0], ["60m", 60.0, 30.0]]:
		var a := actor("radar", "defense", QUAY + AHEAD * float(d[1]) + Vector3(0, 0, 3.0), FACING, "peregrine")
		a.treadmill = true
		a.st.ads = 1.0
		eye(QUAY, a.global_position + Vector3(0, 1.45, 0), float(d[2]))
		await wait(0.9)
		await shot("glint_%s_0p9s" % d[0])
		await wait(1.6)
		await shot("glint_%s_full" % d[0])
		clear()
	# aiming 30 degrees off: no glint. A team-mate scoped in: no glint.
	var off := actor("radar", "defense", QUAY + AHEAD * 20.0, FACING + deg_to_rad(30.0), "peregrine")
	off.treadmill = true
	off.st.ads = 1.0
	var mate := actor("veto", "attack", QUAY + AHEAD * 20.0 + Vector3(0, 0, 2.5), FACING, "peregrine")
	mate.treadmill = true
	mate.st.ads = 1.0
	var foe := actor("radar", "defense", QUAY + AHEAD * 20.0 + Vector3(0, 0, -2.5), FACING, "kestrel")
	foe.treadmill = true
	foe.st.ads = 1.0
	eye(QUAY, QUAY + AHEAD * 20.0 + Vector3(0, 1.4, 0), 30.0)
	await wait(2.6)
	await shot("glint_rules_enemy_on_left_30deg_off_centre_mate_right")
	clear()
	Avatar.viewer_team = ""

## Bullets in flight (stub of the match's list): seen from the side, coming at you, and by the shooter.
func set_tracers() -> void:
	for w: String in ["peregrine", "harrier"]:
		for v: Array in [["side", QUAY + Vector3(18, 0, 9), ""], ["incoming", QUAY + Vector3(-1.5, 0, 0.8), ""], ["shooter", QUAY + AHEAD * 0.2 + Vector3(0, 0, 0.3), "me"]]:
			var from := QUAY + AHEAD * (0.8 if v[0] == "shooter" else 46.0) + Vector3(0, 1.5, 0)
			var dirv := AHEAD if v[0] == "shooter" else -AHEAD
			eye(v[1], QUAY + AHEAD * 22.0 + Vector3(0, 1.5, 0), 70.0)
			var pos := from
			var vel := dirv * 700.0
			var n := 0
			# three bullets a few metres apart, stepped at the match's tick; photographed mid-flight
			for k in 3:
				pos = from + dirv * (10.0 + 12.0 * k)
				fx.bullets([{"id": 1, "owner": "me", "weapon": w, "pos": from, "vel": vel}], v[2])
				fx.bullets([{"id": 1, "owner": "me", "weapon": w, "pos": pos, "vel": vel * 0.01}], v[2])
				await wait(0.05)
				await shot("tracer_%s_%s_%d" % [w, v[0], n])
				n += 1
			fx.bullets([], "")
			await wait(0.5)
			await shot("tracer_%s_%s_after" % [w, v[0]])
			await wait(1.6)

## The safe area's edge: from inside looking along it, from outside, close up, and from a roof height.
func set_ash() -> void:
	var c := QUAY + AHEAD * 14.0
	fx.set_wind(Vector3(0.52, 0, 0.3))
	fx.safe_area(c, 12.5)
	var a := actor("veto", "attack", c + Vector3(-3, 0, 2), FACING)
	a.treadmill = true
	await wait(2.5)
	eye(QUAY + AHEAD * -14.0, c + Vector3(0, 1.5, 0), 75.0)
	await shot("ash_outside_28m")
	eye(c + Vector3(-9, 0, 0), c + Vector3(12, 2.0, 6), 90.0)
	await wait(1.0)
	await shot("ash_inside")
	eye(c + Vector3(-15.5, 0, 0), c + Vector3(0, 1.4, 0), 90.0)
	await wait(1.0)
	await shot("ash_close_outside_3m")
	cam.global_position = c + Vector3(-34, 16, 10)
	cam.look_at(c)
	await wait(0.5)
	await shot("ash_from_above")
	fx.safe_area(c, 30.0)
	eye(QUAY + AHEAD * -6.0, c + Vector3(0, 1.5, 0), 90.0)
	await wait(1.5)
	await shot("ash_large_60m_across_inside")
	fx.safe_area(c, 0.0)

## Smoke in the open and in an alley: opening, drifting, late; the lab plays the host (no match), so the cloud
## moves on its own wind.
func set_smoke() -> void:
	fx.set_wind(Vector3(0.52, 0, 0.3))
	for place: Array in [["open", QUAY + AHEAD * 12.0, QUAY], ["room", INDOOR + Vector3(4, 0, 0), INDOOR + Vector3(-5, 0, 2)]]:
		var at: Vector3 = place[1]
		var a := actor("radar", "defense", at + (at - (place[2] as Vector3)).normalized() * 3.0, FACING)
		a.treadmill = true
		eye(place[2], at + Vector3(0, 1.6, 0), 80.0)
		fx.smoke_explode(at)
		for t: Array in [["1s", 1.0], ["3s", 2.0], ["6s", 3.0], ["9s", 3.0]]:
			await wait(float(t[1]))
			await shot("smoke_%s_%s" % [place[0], t[0]])
		if place[0] == "open":
			cam.global_position = at + Vector3(-6, 17, 12)
			cam.look_at(at + Vector3(2, 0, 1))
			fx.smoke_explode(at)
			await wait(1.5)
			await shot("smoke_open_above_1s")
			await wait(8.0)
			await shot("smoke_open_above_9s_drifted")
		await wait(4.0)
		fx.clear_all()
		clear()

## Fire reaching a dry patch: it races across (the lab plays the host: two cells every 0.15 s), burns, and the
## patch is left black.
func set_burn() -> void:
	var lo := QUAY + AHEAD * 9.0 + Vector3(0, -0.2, -3.0)
	fx.set_burn_zones([{"id": "lab", "min": lo, "max": lo + Vector3(9.0, 1.0, 6.0)}])
	eye(QUAY + Vector3(2, 0, 3), lo + Vector3(4.5, 0.3, 3.0), 58.0)
	await wait(0.3)
	await shot("burn_0_before")
	var cells := PackedVector3Array()
	var order: Array[Vector3] = []
	for ix in 6:
		for iz in 4:
			order.append(lo + Vector3(0.8 + ix * 1.5, 0.2, 0.7 + iz * 1.5 + (0.5 if ix % 2 == 1 else 0.0)))
	# an ordinary molly beside the patch first, then the patch catches
	var start := lo + Vector3(-1.6, 0.2, 3.0)
	cells.append(start)
	fx.fire(77, cells, 10.0)
	await wait(0.8)
	await shot("burn_1_molly_beside_patch")
	var k := 0
	var left := 10.0
	while k < order.size():
		cells.append(order[k])
		if k + 1 < order.size():
			cells.append(order[k + 1])
		k += 2
		left -= 0.15
		fx.fire(77, cells, left)
		await wait(0.15)
		if k == 8:
			await shot("burn_2_racing_0p6s")
		if k == 16:
			await shot("burn_3_racing_1p2s")
	await wait(0.6)
	await shot("burn_4_whole_patch_alight")
	await wait(2.5)
	await shot("burn_5_burning")
	fx.fire(77, PackedVector3Array(), 0.0)
	fx.scorch_zone(0)
	await wait(4.0)
	await shot("burn_6_scorched")
	cam.global_position = lo + Vector3(4.5, 11, 9)
	cam.look_at(lo + Vector3(4.5, 0, 3))
	await wait(0.3)
	await shot("burn_7_scorched_from_above")
	fx.clear_all()

## Standing idle as in the buy phase (starter revolver, and a rifle): side-on from near, and from 20 m.
func set_idle() -> void:
	var at := QUAY + AHEAD * 20.0 + Vector3(0, 0, 2.0)
	var who := [["veto", "attack", "shrike", -3.0], ["radar", "defense", "shrike", -1.0], ["veto", "attack", "peregrine", 1.0], ["radar", "defense", "peregrine", 3.0]]
	for w: Array in who:
		var a := actor(w[0], w[1], at + Vector3(0, 0, float(w[3])), 0.0, w[2])     # aiming along -Z: side-on to the quay camera
		a.treadmill = true
	await wait(2.5)
	eye(QUAY, at + Vector3(0, 1.0, 0), 75.0)
	await shot("idle_20m_game_view")
	eye(QUAY, at + Vector3(0, 0.95, 0), 20.0)
	await shot("idle_20m_zoomed")
	for i in who.size():
		var p := actors[i].global_position
		cam.fov = 30.0
		cam.global_position = p + Vector3(-4.2, 1.0, 0)
		cam.look_at(p + Vector3(0, 0.95, 0))
		for other in actors:
			other.visible = other == actors[i]
		await wait(0.2)
		await shot("idle_side_%s_%s" % [who[i][0], who[i][2]])
		for area: Area3D in actors[i].avatar.hit_areas():
			if area.get_meta("hit_zone") == "head":
				print("IDLE %s %s: head hit centre %.3f m above the feet" % [who[i][0], who[i][2], (area.get_child(0) as Node3D).global_position.y - p.y])

## Body detail levels as the player sees them: the same two bodies at 3, 7, 15 and 35 m, normal field of view.
func set_levels() -> void:
	for d: float in [3.0, 7.0, 15.0, 35.0]:
		var v := actor("veto", "attack", QUAY + AHEAD * d + Vector3(0, 0, -0.7), FACING + 0.5)
		var r := actor("radar", "defense", QUAY + AHEAD * d + Vector3(0, 0, 0.7), FACING - 0.5)
		v.treadmill = true
		r.treadmill = true
		eye(QUAY, QUAY + AHEAD * d + Vector3(0, 1.0, 0), 75.0)
		await wait(1.2)
		await shot("levels_%02dm" % int(d))
		print("LEVELS %.0f m: veto level %d (%d triangles), radar level %d (%d triangles), shadow body %d" % [d, v.avatar._level, v.avatar._mesh.mesh.surface_get_array_index_len(0) / 3, r.avatar._level, r.avatar._mesh.mesh.surface_get_array_index_len(0) / 3, v.avatar._shade.mesh.surface_get_array_index_len(0) / 3])
		clear()
	for id: String in ["shrike", "merlin", "kestrel", "harrier", "peregrine", "knife"]:
		var n: Node3D = WeaponDB.get_world_model(id, "")
		var t := 0
		var parts := n.find_children("*", "MeshInstance3D", true, false)
		for mi: MeshInstance3D in parts:
			for si in mi.mesh.get_surface_count():
				var il: int = mi.mesh.surface_get_array_index_len(si)
				t += (il if il > 0 else mi.mesh.surface_get_array_len(si)) / 3
		print("LEVELS weapon in hand ", id, ": ", parts.size(), " parts, ", t, " triangles")
		n.free()

## Veto sprints at the camera from 40 m to 2 m: the frame before and the frame after every change of body level,
## cut out around him and enlarged. The quay's own sun is 25 degrees up, so the last pair also shows his shadow.
func set_walkin() -> void:
	var a := actor("veto", "attack", QUAY + AHEAD * 40.0, FACING)
	a.st.sprinting = true
	a.move = -AHEAD * 7.6
	eye(QUAY, QUAY + AHEAD * 20.0 + Vector3(0, 1.0, 0), 90.0)
	var before: Image = null
	var level := -1
	while a.global_position.distance_to(QUAY) > 2.0:
		await RenderingServer.frame_post_draw
		var img := get_viewport().get_texture().get_image()
		if level >= 0 and a.avatar._level != level and before != null:
			var d := a.global_position.distance_to(QUAY)
			var c := cam.unproject_position(a.global_position + Vector3(0, 0.9, 0))
			var half := clampf(1100.0 / d, 40.0, 350.0)
			var box := Rect2i(Vector2i(c) - Vector2i(int(half * 0.6), int(half)), Vector2i(int(half * 1.2), int(half * 2.0))).intersection(Rect2i(Vector2i.ZERO, img.get_size()))
			var pair := [before.get_region(box), img.get_region(box)]
			for k in 2:
				(pair[k] as Image).resize(360, 600, Image.INTERPOLATE_NEAREST)
				(pair[k] as Image).save_png("%s/walkin_%02dm_level%d_%s.png" % [out_dir, int(d), a.avatar._level, "a_before" if k == 0 else "b_after"])
			print("WALKIN level %d -> %d at %.1f m, weapon shadow %s" % [level, a.avatar._level, d, a.avatar._level <= 1])
		level = a.avatar._level
		before = img
	clear()

## One run of proofs: glint at 60 m and behind a wall, the ash wall from 60 m and from a roof, a tracer against a
## sunlit wall, and the standing idle of each weapon class side-on.
func set_proof() -> void:
	Avatar.viewer_team = "attack"
	var far := actor("radar", "defense", QUAY + AHEAD * 60.0, FACING, "peregrine")
	far.treadmill = true
	far.st.ads = 1.0
	far.st.aim_pitch = 0.07
	cam.fov = 75.0
	cam.global_position = QUAY + Vector3(0, 6.0, 0)
	cam.look_at(far.global_position + Vector3(0, 1.4, 0))
	await wait(2.6)
	print("PROOF glint at 60 m: amount %.2f" % far.avatar._glint_now)
	await shot("proof_glint_60m")
	clear()
	var hid := actor("radar", "defense", INDOOR, 0.0, "peregrine")
	hid.treadmill = true
	hid.st.ads = 1.0
	var to_cam := (QUAY - INDOOR)
	hid.st.aim_yaw = atan2(-to_cam.x, -to_cam.z)
	eye(QUAY, INDOOR + Vector3(0, 1.4, 0), 75.0)
	await wait(2.6)
	print("PROOF glint behind a wall (%.0f m, aimed at the viewer): amount %.2f" % [to_cam.length(), hid.avatar._glint_now])
	clear()
	Avatar.viewer_team = ""
	var c := QUAY + AHEAD * 20.0
	fx.safe_area(c, 12.5)
	await wait(1.5)
	eye(c - AHEAD * 72.5, c + Vector3(0, 3, 0), 75.0)
	await shot("proof_ash_from_60m")
	cam.global_position = c + Vector3(-45, 16, 30)
	cam.look_at(c + Vector3(0, 2, 0))
	await wait(0.3)
	await shot("proof_ash_from_a_roof")
	fx.safe_area(c, 0.0)
	eye(QUAY + Vector3(18, 0, 9), QUAY + AHEAD * 22.0 + Vector3(0, 1.5, 0), 75.0)
	var from := QUAY + AHEAD * 46.0 + Vector3(0, 1.5, 0)
	fx.bullets([{"id": 1, "owner": "x", "weapon": "peregrine", "pos": from, "vel": -AHEAD * 700.0}], "")
	fx.bullets([{"id": 1, "owner": "x", "weapon": "peregrine", "pos": from - AHEAD * 24.0, "vel": -AHEAD * 7.0}], "")
	await wait(0.05)
	await shot("proof_tracer_sunlit_wall")
	fx.bullets([], "")
	var k := 0
	for w: String in ["peregrine", "shrike", "knife"]:
		for sk: Array in [["veto", "attack"], ["radar", "defense"]]:
			var a := actor(sk[0], sk[1], QUAY + AHEAD * 6.0 + Vector3(0, 0, -5.0 + 2.0 * k), -PI * 0.5, w)
			a.treadmill = true
			k += 1
	cam.fov = 40.0
	cam.global_position = QUAY + AHEAD * 6.0 + Vector3(0, 1.1, 10.0)
	cam.look_at(QUAY + AHEAD * 6.0 + Vector3(0, 0.95, 0))
	await wait(2.5)
	await shot("proof_idle_rifle_revolver_knife_side_on")
