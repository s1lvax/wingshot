extends Node
## Plays a real Search and Destroy round with bots and reports what the effects did with the match's own state:
## bullets, wind, smoke, fire and dry patches, the safe area, the scope glint, the killcam and the final kill.
##   scripts/chars/tools/offscreen.sh godot --path . res://scripts/chars/dev/match_probe.tscn -- --host --mode snd --autoplay --probe <dir>

var out := "user://probe"
var fx: Node
var cam: Camera3D
var seen := {}
var t := 0.0
var shots_left := {"zone": 2, "smoke": 3, "fire": 2, "replay": 60, "glint": 2, "bullet": 3}
var killer := ""
var busy := false

func _ready() -> void:
	var args := OS.get_cmdline_user_args()
	if "--probe" in args:
		out = args[args.find("--probe") + 1]
	DirAccess.make_dir_recursive_absolute(out)
	MatchManager.config["zone_after_sec"] = 14.0
	MatchManager.config["zone_close_sec"] = 40.0
	if "--replay-only" in args:
		MatchManager.config["buy_time"] = 3.0
	add_child((load("res://scenes/Main.tscn") as PackedScene).instantiate())
	cam = Camera3D.new()
	cam.far = 500.0
	add_child(cam)
	MatchManager.kill_logged.connect(func(entry: Dictionary) -> void:
		if killer == "" and str(entry.get("weapon_id", entry.get("weapon", ""))) != "knife":
			killer = str(entry.get("killer_id", entry.get("killer", "")))
			note("kill", "first kill %s" % [entry]))
	get_tree().create_timer(float(args[args.find("--probe-sec") + 1]) if "--probe-sec" in args else 110.0).timeout.connect(func() -> void:
		print("PROBE_DONE ", seen.keys())
		get_tree().quit())

## A killcam and a final kill with real shots in 14 seconds of play: one enemy shoots the local player, then the last of
## the local player's team, both strafing 28 m away on open ground (searched from the players' own places, whatever the
## map). All three move by keys pressed here, no bot's mind. The rest is the match's own doing.
var _staged := 0.0
var _shooter := ""
var _last := ""
var _mine := MoveInput.new()
var _spots: Array[Vector3] = []

func _open_pair() -> Array[Vector3]:
	var mm := MatchManager
	for c: Dictionary in mm.combatants.values():
		var a: Vector3 = c["pos"]
		for k in 48:
			var b := a + Vector3(28, 0, 0).rotated(Vector3.UP, TAU * k / 48.0)
			var side := (b - a).normalized().cross(Vector3.UP)
			# flat ground under the whole footprint, or the victim ends up standing on the edge of a prop
			var open := true
			for q in 9:
				var foot := b + (Vector3.ZERO if q == 8 else Vector3(0.5, 0, 0).rotated(Vector3.UP, TAU * q / 8.0))
				open = open and mm.map.raycast(foot + Vector3(0, 1.5, 0), Vector3.DOWN, 2.0) and absf(mm.map.hit_dist - 1.5) < 0.1
			# room to run five metres to either side there, on the same flat ground and in plain view
			for w in range(-5, 6):
				var at := b + side * w
				open = open and mm.map.raycast(at + Vector3(0, 1.5, 0), Vector3.DOWN, 2.0) and absf(mm.map.hit_dist - 1.5) < 0.1
				open = open and mm.map.clear_line(a + Vector3(0, 1.5, 0), at + Vector3(0, 0.25, 0), 0.0)
			if open:
				return [a, b]
	return []

func _physics_process(delta: float) -> void:
	var mm := MatchManager
	if not "--replay-only" in OS.get_cmdline_user_args() or not (mm.phase == "live" or seen.has("staged")) or _staged > 16.0:
		return
	if _shooter == "":
		_spots = _open_pair()
		for id: String in mm.combatants:
			if mm.combatants[id]["team"] != mm.combatants[mm.local_id]["team"]:
				_shooter = id
			elif id != mm.local_id:
				_last = id
		note("spots", "%s" % [_spots])
	if _spots.is_empty():
		return
	if not seen.has("staged"):
		for id: String in mm.combatants.keys():
			if id not in [_last, _shooter, mm.local_id]:
				var by := _shooter if mm.combatants[id]["team"] == mm.combatants[mm.local_id]["team"] else _last
				mm._apply_damage(by, id, 500, "knife", {}, mm.combatants[by]["pos"], "chest")
		mm._priv[_shooter]["brain"] = null
		mm._priv[_last]["brain"] = null
		mm.local_input_provider = func() -> MoveInput: return _mine
		mm.get_body(_shooter).reset(_spots[0])
		mm.get_body(mm.local_id).reset(_spots[1])
		mm.give_weapon(_shooter, _gun())
		note("staged", "%s against %s, then %s: %s to %s with %s" % [_shooter, mm.local_id, _last, _spots[0], _spots[1], _gun()])
	_staged += delta
	var second := _staged > 7.0
	if second and not seen.has("second"):
		note("second", "%s steps out" % _last)
		mm.get_body(_last).reset(_spots[1])
	var prey: Dictionary = mm.combatants[_last if second else mm.local_id]
	# steps out, stops, scopes in at 3 s, follows the runner and fires a real bullet at 5 s; the same again 8 s later
	var u := _staged - (8.0 if second else 0.0)
	var eye: Vector3 = mm.combatants[_shooter]["pos"] + Vector3(0, MoveSim.EYE_HEIGHT, 0)
	var d: Vector3 = prey["pos"] + Vector3(0, 1.2, 0) - eye
	d += (prey["vel"] as Vector3) * (d.length() / maxf(float(WeaponDB.get_spec(_gun())["muzzle_speed"]), 1e4 if _gun() == "shrike" else 1.0) + delta)
	var look := {"yaw": atan2(-d.x, -d.z), "pitch": atan2(d.y, Vector2(d.x, d.z).length())}
	if u < 1.6:
		look["right"] = 1.0 if u < 0.8 else -1.0
	look["ads"] = u > 3.0 and u < 6.2
	if u > 5.0 and not seen.has("shot" + str(second)):
		note("shot" + str(second), "fired at %.2f s from %.1f m" % [_staged, d.length()])
		look["fire"] = true
		look["fire_pressed"] = true
	_press(_shooter, look)
	var runs := {"yaw": look["yaw"] + PI, "right": 1.0 if fmod(_staged, 2.0) < 1.0 else -1.0}
	if second:
		_press(_last, runs)
	_mine = _keys(runs)

func _gun() -> String:
	var args := OS.get_cmdline_user_args()
	return args[args.find("--gun") + 1] if "--gun" in args else "peregrine"

func _keys(pressed: Dictionary) -> MoveInput:
	var inp := MoveInput.new()
	for k: String in pressed:
		inp.set(k, pressed[k])
	return inp

var _seq := 100000
func _press(id: String, pressed: Dictionary) -> void:
	var inp := _keys(pressed)
	_seq += 1
	inp.seq = _seq
	MatchManager.receive_inputs(id, [inp.to_array()])

## Does the fallen body of a replay lie on the ground, the one that is drawn too? Five times a second.
var _corpse_at := -1.0
func _corpse(kind: String, since: float, id: String) -> void:
	if absf(since - _corpse_at) < 0.2:
		return
	_corpse_at = since
	var body := find_child("Ghost_" + id, true, false)
	var av: Avatar = body.get("avatar") if body != null else null
	if av == null or not av._ragdoll.active:
		note("corpse_" + kind, "no fallen body to be seen")
		return
	var low := INF
	var high := -INF
	for k in AvatarRagdoll.BONES.size():
		low = minf(low, av._ragdoll.point(k).y)
		high = maxf(high, av._ragdoll.point(k).y)
	var mid := av._ragdoll.point(AvatarRagdoll.P.PELVIS)
	var hit := av.get_world_3d().direct_space_state.intersect_ray(PhysicsRayQueryParameters3D.create(mid + Vector3(0, 2, 0), mid - Vector3(0, 6, 0), 1))
	print("CORPSE %s +%.1f s: joints %.2f to %.2f, hips at %s, floor %.2f, drawn ground %.2f, drawn %s" % [kind, since, low, high, mid,
		(hit["position"] as Vector3).y if not hit.is_empty() else -99.0, _drawn_ground(mid), av.is_visible_in_tree()])

## Height of the highest drawn surface under a point (what the eye takes for the ground there).
func _drawn_ground(at: Vector3) -> float:
	var best := -99.0
	for mi: MeshInstance3D in find_children("*", "MeshInstance3D", true, false):
		if mi.mesh == null or not mi.is_visible_in_tree() or mi.find_parent("Ghost_*") != null or mi.find_parent("Actor_*") != null or mi.find_parent("LocalPlayer") != null:
			continue
		var box := mi.global_transform * mi.get_aabb()
		if at.x < box.position.x or at.x > box.end.x or at.z < box.position.z or at.z > box.end.z or box.position.y > at.y + 0.3:
			continue
		var tri := mi.mesh.generate_triangle_mesh()
		if tri == null:
			continue
		var inv := mi.global_transform.affine_inverse()
		var hit := tri.intersect_segment(inv * (at + Vector3(0, 0.6, 0)), inv * (at - Vector3(0, 3, 0)))
		if not hit.is_empty():
			var y := (mi.global_transform * (hit["position"] as Vector3)).y
			if y > best:
				best = y
				if not seen.has("ground_" + mi.name):
					note("ground_" + mi.name, "%s at %.2f under %s" % [mi.get_path(), y, at])
	return best

func note(key: String, text: String) -> void:
	if not seen.has(key):
		seen[key] = true
		print("PROBE %.1fs %s: %s" % [t, key, text.substr(0, 260)])

func snap(kind: String, outside: Variant = null, label: String = "") -> void:
	if kind != "replay" and "--replay-only" in OS.get_cmdline_user_args():
		return
	if busy or shots_left[kind] <= 0 or DisplayServer.get_name() == "headless":
		return
	busy = true
	shots_left[kind] -= 1
	var prev := get_viewport().get_camera_3d()
	if outside is Array:
		cam.global_position = outside[0]
		cam.look_at(outside[1])
		cam.fov = outside[2] if outside.size() > 2 else 75.0
		for k in 8 if outside.size() > 2 else 2:      # bodies pick their level by this camera first
			cam.make_current()
			await RenderingServer.frame_post_draw
	else:
		await RenderingServer.frame_post_draw
	get_viewport().get_texture().get_image().save_png("%s/%s.png" % [out, label if label != "" else "%s_%02d_%03ds" % [kind, 50 - shots_left[kind], int(t)]])
	if outside is Array and is_instance_valid(prev):
		prev.make_current()
	busy = false

func _process(delta: float) -> void:
	t += delta
	if fx == null:
		fx = find_child("FXManager", true, false)
		return
	var mm := MatchManager
	if mm.phase == "buy":
		# everyone gets a rifle, so bullets fly and scopes glint in the first round
		var rifles := ["peregrine", "harrier", "kestrel", "merlin"]
		var k := 0
		for id: String in mm.combatants:
			mm.combatants[id]["primary_weapon"] = rifles[k % 4]
			k += 1
	if mm.phase == "live":
		mm.config["zone_after_sec"] = 6.0
		mm.config["zone_close_sec"] = 40.0
		note("live", "round live, zone due after %.0f s" % mm.config["zone_after_sec"])
	if not mm.bullets.is_empty():
		note("bullets", "match lists %d, effects draw %d, first %s" % [mm.bullets.size(), fx._bullet.size(), mm.bullets[0]])
		var b: Dictionary = mm.bullets[0]
		if str(b.get("owner", "")) != mm.local_id:
			var p: Vector3 = b["pos"]
			var side := (b["vel"] as Vector3).normalized().cross(Vector3.UP)
			snap("bullet", [p + side * 9.0 + Vector3(0, 0.5, 0), p])
	if mm.wind.length() > 0.01:
		note("wind", "match %s, effects %s" % [mm.wind, fx._wind])
	if not fx._zones.is_empty():
		note("zones", "%d dry patches known to the effects" % fx._zones.size())
	for s: Dictionary in fx._smokes:
		note("smoke", "cloud at %s radius %.1f" % [s["pos"], s["radius"]])
		if s["id"] != -1:
			note("smoke_bound", "cloud follows the match's smoke id %s, now at %s radius %.1f" % [s["id"], s["pos"], s["radius"]])
		if float(s["age"]) > 3.0:
			snap("smoke", [(s["pos"] as Vector3) + Vector3(9, 2, 9), s["pos"]])
	if not fx._fires.is_empty():
		var f: Dictionary = fx._fires.values()[0]
		var dry := 0
		for c: Dictionary in f["cells"]:
			dry += 1 if c.get("dry", false) else 0
		note("fire", "%d patches burning, %d on dry growth" % [(f["cells"] as Array).size(), dry])
		if not (f["cells"] as Array).is_empty():
			var fp: Vector3 = f["cells"][0]["pos"]
			snap("fire", [fp + Vector3(6, 3, 6), fp])
	if not mm.scorched.is_empty():
		note("scorched", "match %s, effects %s" % [mm.scorched, fx._zones_done.keys()])
	if mm.safe_zone.get("active", false):
		var c: Vector3 = mm.safe_zone["center"]
		var r: float = mm.safe_zone["radius"]
		note("safe_zone", "centre %s radius %.1f, wall shown %s" % [c, r, fx._ash.visible])
		if shots_left["zone"] == 2:
			snap("zone", [c + Vector3(r + 60.0, 14.0, 0), c + Vector3(0, 3, 0)])     # 60 m outside, from a roof's height
		else:
			snap("zone")
	var best := 0.0
	for id: String in mm.combatants:
		best = maxf(best, mm.glint_seen(mm.local_id, id))
	if best > 0.3:
		note("glint", "the match says %.2f for the local player" % best)
		snap("glint")
	# What the screen shows in a killcam and in the final kill: twice a second, ten times a second around the hit
	var pb: Dictionary = mm.playback
	if pb["active"]:
		var hit: float = pb.get("hit_t", float(pb["duration"]) - 1.5)
		note("play_" + str(pb["kind"]), "%.1f s through %s's eyes, the hit at %.2f s, camera %s" % [pb["duration"], pb["watch_id"], hit,
			get_viewport().get_camera_3d().get_path()])
		var rate := 10.0 if absf(float(pb["t"]) - hit) < 0.7 else 2.0
		if float(pb["t"]) > hit:
			_corpse(str(pb["kind"]), float(pb["t"]) - hit, str(pb.get("victim_id", "")))
		if int(float(pb["t"]) * rate) != int((float(pb["t"]) - delta) * rate):
			snap("replay", null, "%s_%04d" % [pb["kind"], int(float(pb["t"]) * 1000.0)])
	elif seen.has("play_final") and not seen.has("play_over"):
		seen["play_over"] = true
		get_tree().create_timer(0.5).timeout.connect(func() -> void:
			note("play_end", "half a second after the replay the camera is %s" % get_viewport().get_camera_3d().get_path())
			if "--replay-only" in OS.get_cmdline_user_args():
				print("PROBE_DONE ", seen.keys())
				get_tree().quit())
