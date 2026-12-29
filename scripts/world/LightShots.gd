class_name LightShots
extends RefCounted

# Eye-height screenshots and frame-time measurements for the light workstream.
#   godot --path . -- --light-shots <dir> [--map ribeira] [--quality high]
#   godot --path . -- --light-bench <file.json> [--map ribeira]
#   godot --path . -- --cost-report <file.md> [--map ribeira] [--quality high]   (what each owner costs in each view)

# name, position (feet), then either yaw and pitch or the point looked at
const PLACES := {
	"ribeira": [
		["01_cais", Vector3(-8, 0, 53), Vector3(-22, 4.5, 40)],
		["02_rua_do_mercado", Vector3(-37.6, 0, 41), Vector3(-38.4, 2.6, 10)],
		["03_arcada", Vector3(-32.2, 0, 29), Vector3(-32.4, 1.6, 8)],
		["04_escadaria", Vector3(0.6, 0, 28.5), Vector3(-0.4, 3.4, 6)],
		["05_armazem", Vector3(9.0, 0, 37.0), Vector3(-10, 2.6, 37.0)],
		["06_largo_do_mercado", Vector3(-27, 3.2, 3.5), Vector3(-33, 6, -12)],
		["07_mercado", Vector3(-31, 3.2, -14), Vector3(-31, 5.4, -40)],
		["08_praca", Vector3(8.5, 3.2, 2.5), Vector3(-3, 5.2, -16)],
		["09_estacao", Vector3(40.5, 4.0, -11), Vector3(43.5, 4.6, -30)],
		["10_rua_de_tras", Vector3(18, 3.2, -24.5), Vector3(-12, 5.5, -25)],
		["11_miradouro", Vector3(6, 3.2, -53), Vector3(-6, 5.5, -30)],
		["12_beco_do_eletrico", Vector3(32.6, 0, 41), Vector3(32.9, 2.4, 15)],
		["13_cais_rio", Vector3(0.0, 0, 55.0), Vector3(-30, 3.0, 140)],
		["14_adega", Vector3(19.4, -1, 2), Vector3(19.4, 0.4, -14)],
		["15_viela", Vector3(-9.5, 0, 15.9), Vector3(-30, 3.0, 15.6)],
		["16_arco", Vector3(0, 3.2, -13), Vector3(0.6, 4.6, -30)],
	],
	"freight": [
		["01_spawn", Vector3(0.0, 0.1, 28.0), 0.0, 0.05],
		["02_yard_a", Vector3(-21.5, 0.1, -8.0), 0.0, 0.05],
		["03_mid", Vector3(0.0, 0.1, 0.0), 3.1416, 0.05],
	],
	"sandgate": [
		["01_spawn", Vector3(0.0, 0.1, 60.0), 0.0, 0.05],
		["02_court_a", Vector3(-43.0, 0.1, -20.0), 0.0, 0.05],
		["03_mid", Vector3(0.0, 0.1, 0.0), 3.1416, 0.05],
	],
}

static func arg(key: String, fallback: String = "") -> String:
	var args := OS.get_cmdline_user_args()
	var i := args.find(key)
	return args[i + 1] if i >= 0 and i + 1 < args.size() else fallback

static func maybe_run(main: Node) -> bool:
	if "--bench" in OS.get_cmdline_user_args() and arg("--quality") != "":
		GameConfig.graphics_quality = arg("--quality") # Main's own bench, at a level that is not the saved one
		GameConfig.render_scale = Atmosphere.preset_render_scale(arg("--quality"))
		GameConfig.settings_changed.emit()
	var args := OS.get_cmdline_user_args()
	if "--light-shots" in args:
		_shots(main, arg("--light-shots"))
		return true
	if "--light-bench" in args:
		_bench(main, arg("--light-bench"))
		return true
	if "--cpu-ablate" in args:
		_cpu_ablate(main, arg("--cpu-ablate"))
		return true
	if "--fx-bench" in args:
		_fx_bench(main, arg("--fx-bench"))
		return true
	if "--cost-report" in args:
		_cost(main, arg("--cost-report"))
		return true
	return false

static var _cam: Camera3D
static var _mount: Node3D

# Our own camera at the player's eye, so a bot killing the player cannot spoil a shot or a measurement.
# It hangs on a mount that carries the aim: the weapon rig writes its recoil onto the rotation of whichever camera
# is current, which would turn a bare camera back to face north every frame.
static func _place(main: Node, p: Array) -> void:
	if _cam == null:
		_mount = Node3D.new()
		main.add_child(_mount)
		_cam = Camera3D.new()
		_cam.fov = GameConfig.base_fov
		_cam.near = 0.08
		_cam.far = 420.0
		_cam.cull_mask = 1
		_mount.add_child(_cam)
		# a respawn or a new round hands the view back to the player: take it again every frame
		main.get_tree().process_frame.connect(func() -> void: _cam.current = true)
	_mount.global_position = (p[1] as Vector3) + Vector3(0, 1.62, 0)
	if p[2] is Vector3:
		_mount.look_at(p[2], Vector3.UP)
	else:
		_mount.rotation = Vector3(p[3], p[2], 0)
	_cam.current = true

static func _deploy(main: Node, map_id: String) -> void:
	var q := arg("--quality")
	if q != "":
		GameConfig.graphics_quality = q
		GameConfig.render_scale = float(arg("--scale", str(Atmosphere.preset_render_scale(q))))
		GameConfig.settings_changed.emit()
		(main.get("map_builder") as MapBuilder).build_map(map_id) # the dressing reads the level when it is built
	main.call("_on_deploy", "snd", map_id)
	if arg("--fog") != "":
		Atmosphere.roll_river_fog(float(arg("--fog")), 0.0)
	if arg("--speed") != "":
		Atmosphere.force_speed = float(arg("--speed"))
	if arg("--wind") != "":
		Atmosphere.set_wind(float(arg("--wind")))
	main.get("player").set("input_locked", true)

static func _shots(main: Node, out_dir: String) -> void:
	var tree := main.get_tree()
	var map_id := arg("--map", "ribeira")
	DirAccess.make_dir_recursive_absolute(out_dir)
	await tree.create_timer(1.0).timeout
	_deploy(main, map_id)
	var hud: CanvasItem = main.get("ui").get("hud_root")
	var clean := not ("--hud" in OS.get_cmdline_user_args())
	await tree.create_timer(2.5).timeout
	if not ("--live" in OS.get_cmdline_user_args()):
		(main.get("bots_root") as Node).process_mode = Node.PROCESS_MODE_DISABLED
		MatchManager.set_process(false)
	var only := arg("--only")
	for p: Array in PLACES.get(map_id, []):
		if only != "" and not (str(p[0]).substr(0, 2) in only.split(",")):
			continue
		_place(main, p)
		if clean:
			hud.visible = false
			main.get("player").call("set_viewmodel_active", false)
		await tree.create_timer(float(arg("--wait", "1.6"))).timeout
		await RenderingServer.frame_post_draw
		main.get_viewport().get_texture().get_image().save_png("%s/%s.png" % [out_dir, p[0]])
	print("LIGHT_SHOTS_DONE:", out_dir)
	_quit(tree)

static func _bench(main: Node, out_file: String) -> void:
	var tree := main.get_tree()
	var map_id := arg("--map", "ribeira")
	await tree.create_timer(1.0).timeout
	_deploy(main, map_id)
	var vp := main.get_viewport()
	var rid := vp.get_viewport_rid()
	RenderingServer.viewport_set_measure_render_time(rid, true)
	await tree.create_timer(4.0).timeout
	main.get("player").call("set_viewmodel_active", true) # count the weapon viewport too
	var rows := []
	var quick := "--quick" in OS.get_cmdline_user_args()
	for p: Array in PLACES.get(map_id, []):
		if quick and not (str(p[0]).substr(0, 2) in ["02", "05", "07", "08", "10", "13"]):
			continue
		_place(main, p)
		await tree.create_timer(1.0).timeout
		var proc := 0.0
		var phys := 0.0
		var gpu := 0.0
		var cpu := 0.0
		var n := 0
		var t0 := Time.get_ticks_usec()
		while n < 240:
			await tree.process_frame
			gpu += RenderingServer.viewport_get_measured_render_time_gpu(rid)
			cpu += RenderingServer.viewport_get_measured_render_time_cpu(rid) + RenderingServer.get_frame_setup_time_cpu()
			proc += Performance.get_monitor(Performance.TIME_PROCESS) * 1000.0
			phys += Performance.get_monitor(Performance.TIME_PHYSICS_PROCESS) * 1000.0
			n += 1
		var wall := float(Time.get_ticks_usec() - t0) / 1000.0 / float(n)
		var row := {
			"place": p[0], "gpu_ms": snappedf(gpu / n, 0.01), "cpu_render_ms": snappedf(cpu / n, 0.01),
			"frame_ms": snappedf(wall, 0.01),
			"process_ms": snappedf(proc / n, 0.01), "physics_ms": snappedf(phys / n, 0.01), "fps": snappedf(1000.0 / wall, 0.1),
			"draws": RenderingServer.get_rendering_info(RenderingServer.RENDERING_INFO_TOTAL_DRAW_CALLS_IN_FRAME),
			"prims": RenderingServer.get_rendering_info(RenderingServer.RENDERING_INFO_TOTAL_PRIMITIVES_IN_FRAME),
		}
		rows.append(row)
		print("BENCH ", row)
	var size := vp.get_visible_rect().size
	var f := FileAccess.open(out_file, FileAccess.WRITE)
	f.store_string(JSON.stringify({"map": map_id, "quality": GameConfig.graphics_quality, "size": [size.x, size.y],
		"tag": arg("--tag"), "rows": rows}, "  "))
	f.close()
	print("LIGHT_BENCH_DONE:", out_file)
	_quit(tree)

# ---------------------------------------------------------------------------------------------
# Cost report: who puts how many triangles and draw calls into each view
# ---------------------------------------------------------------------------------------------

const _SKIP := ["MapCollision", "WorldEnvironment", "SunLight", "RoomLight", "VoxelGI", "PostProcess", "Occluders", "ShadowProxy", "FillLights"]

static func _strip(n: String) -> String:
	var rx := RegEx.create_from_string("[@_\\-0-9]+$|^@+")
	var out := rx.sub(n, "", true)
	var at := out.find("@")
	return (out.substr(0, at) if at > 0 else out).to_lower()

## owner name -> nodes that belong to it. Lights, the sky and collision are in no group: they stay on throughout.
static func _owners(main: Node) -> Dictionary:
	var g := {}
	var put := func(owner: String, n: Node) -> void:
		if n is Node3D and not (n is Light3D):
			if not g.has(owner):
				g[owner] = []
			(g[owner] as Array).append(n)
	var props: Array = Dressing.PROPS
	var mb: Node = main.get("map_builder")
	for ch in mb.get_children():
		var nm := str(ch.name)
		if nm in _SKIP:
			continue
		if nm == "Atmosphere":
			for c in ch.get_children():
				var cn := str(c.name)
				if cn == "FarWorld":
					put.call("far world", c)
				elif cn == "CampLights":
					put.call("camp lights", c)
				elif not (cn in _SKIP):
					put.call("effects: air (dust, birds, fog)", c)
		elif nm == "Dressing":
			for c in ch.get_children():
				if str(c.name) == "Baked":
					for m in c.get_children():
						var key := _strip(str(m.name))
						put.call("dressing: " + ("merged " + key if m is MeshInstance3D else key), m)
				else:
					var key := _strip(str(c.name))
					put.call("props" if key in props else "dressing: " + key, c)
		elif nm == "Props":
			put.call("props", ch)
		else:
			put.call("architecture", ch)
	put.call("characters", main.get("bots_root"))
	put.call("characters", main.get("player"))
	put.call("effects: combat", main.get("fx_manager"))
	return g

static func _info(rid: RID, type: int) -> Vector2i:
	return Vector2i(RenderingServer.viewport_get_render_info(rid, type, RenderingServer.VIEWPORT_RENDER_INFO_DRAW_CALLS_IN_FRAME),
		RenderingServer.viewport_get_render_info(rid, type, RenderingServer.VIEWPORT_RENDER_INFO_PRIMITIVES_IN_FRAME))

## [draws, triangles, shadow draws, shadow triangles] of the main view, after the picture has settled
static func _read(tree: SceneTree, rid: RID) -> Array:
	for i in 3:
		await RenderingServer.frame_post_draw
	var v := _info(rid, RenderingServer.VIEWPORT_RENDER_INFO_TYPE_VISIBLE)
	var s := _info(rid, RenderingServer.VIEWPORT_RENDER_INFO_TYPE_SHADOW)
	return [v.x, v.y, s.x, s.y]

static func _cost(main: Node, out_file: String) -> void:
	var tree := main.get_tree()
	var map_id := arg("--map", "ribeira")
	await tree.create_timer(1.0).timeout
	_deploy(main, map_id)
	await tree.create_timer(3.0).timeout
	var bots: Node3D = main.get("bots_root")
	bots.process_mode = Node.PROCESS_MODE_DISABLED
	MatchManager.set_process(false)
	main.get("player").call("set_viewmodel_active", true)
	var rid := main.get_viewport().get_viewport_rid()
	var vm_rid: RID = (main.get("player").get("vm_viewport") as SubViewport).get_viewport_rid()
	var groups := _owners(main)
	var names: Array = groups.keys()
	names.sort()
	var places: Array = []
	var only := arg("--only")
	for p: Array in PLACES.get(map_id, []):
		if only == "" or str(p[0]).substr(0, 2) in only.split(","):
			places.append(p)
	var totals := []          # per view: [draws, tris, shadow draws, shadow tris, weapon draws, weapon tris, ui draws, frame draws, frame tris]
	var cells := {}           # owner -> per view [draws, tris, shadow draws, shadow tris]
	for p: Array in places:
		_place(main, p)
		# the worst case is asked for: all the other players stand in this view, 6 m to 24 m ahead
		var fwd := -_mount.global_transform.basis.z
		fwd.y = 0.0
		fwd = fwd.normalized()
		var side := fwd.cross(Vector3.UP)
		var i := 0
		for b in bots.get_children():
			(b as Node3D).global_position = (p[1] as Vector3) + fwd * (6.0 + 2.0 * i) + side * ((i % 3) - 1) * 1.6
			i += 1
		await tree.create_timer(0.5).timeout
		var all: Array = await _read(tree, rid)
		var vm := _info(vm_rid, RenderingServer.VIEWPORT_RENDER_INFO_TYPE_VISIBLE)
		var ui := _info(rid, RenderingServer.VIEWPORT_RENDER_INFO_TYPE_CANVAS)
		var vms := _info(vm_rid, RenderingServer.VIEWPORT_RENDER_INFO_TYPE_SHADOW)
		all.append_array([vm.x, vm.y, ui.x,
			RenderingServer.get_rendering_info(RenderingServer.RENDERING_INFO_TOTAL_DRAW_CALLS_IN_FRAME),
			RenderingServer.get_rendering_info(RenderingServer.RENDERING_INFO_TOTAL_PRIMITIVES_IN_FRAME), vms.x, vms.y])
		totals.append(all)
		print("COST %s all %s" % [p[0], str(all)])
		for nm: String in names:
			for other: String in names:
				for n: Node3D in groups[other]:
					n.visible = other == nm
			var r: Array = await _read(tree, rid)
			if not cells.has(nm):
				cells[nm] = []
			(cells[nm] as Array).append(r)
		for nm: String in names:
			for n: Node3D in groups[nm]:
				n.visible = true
	# --- the report ---
	var size := main.get_viewport().get_visible_rect().size
	var md: PackedStringArray = []
	md.append("## %s, %s, %dx%d, %d players" % [map_id, GameConfig.graphics_quality, int(size.x), int(size.y), bots.get_child_count() + 1])
	md.append("")
	md.append("Whole frame, per view. \"Frame\" is everything the engine drew (view, shadows, weapon view); the targets are set against it.")
	md.append("")
	md.append("| view | frame draws | frame triangles | view draws | view triangles | shadow draws | shadow triangles | weapon draws | weapon triangles | weapon shadow draws | weapon shadow triangles | UI draws |")
	md.append("|---|---:|---:|---:|---:|---:|---:|---:|---:|---:|---:|---:|")
	for vi in places.size():
		var t: Array = totals[vi]
		md.append("| %s | %d | %d | %d | %d | %d | %d | %d | %d | %d | %d | %d |" % [places[vi][0], t[7], t[8], t[0], t[1], t[2], t[3], t[4], t[5], t[9], t[10], t[6]])
	var worst := 0
	for vi in places.size():
		if int(totals[vi][7]) > int(totals[worst][7]):
			worst = vi
	md.append("")
	md.append("Per owner, each drawn alone (the rest hidden, lights left on). Cell: view draws + shadow draws / view triangles + shadow triangles, triangles in thousands.")
	md.append("Sorted by cost in the worst view (%s). Alone, an owner is not hidden behind walls, so the rows add up to more than the frame." % places[worst][0])
	md.append("")
	var head := "| owner |"
	var rule := "|---|"
	for p: Array in places:
		head += " %s |" % str(p[0]).substr(0, 2)
		rule += "---:|"
	md.append(head)
	md.append(rule)
	names.sort_custom(func(a: String, b: String) -> bool:
		return int(cells[a][worst][0]) + int(cells[a][worst][2]) > int(cells[b][worst][0]) + int(cells[b][worst][2]))
	for nm: String in names:
		var line := "| %s |" % nm
		var any := false
		for vi in places.size():
			var c: Array = cells[nm][vi]
			any = any or int(c[0]) + int(c[2]) > 0
			line += " %d+%d / %d+%dk |" % [c[0], c[2], roundi(c[1] / 1000.0), roundi(c[3] / 1000.0)]
		if any:
			md.append(line)
	md.append("")
	var f := FileAccess.open(out_file, FileAccess.WRITE)
	f.store_string("\n".join(md))
	f.close()
	print("\n".join(md))
	print("COST_REPORT_DONE:", out_file)
	_quit(tree)

# ---------------------------------------------------------------------------------------------
# What a smoke and a scorestreak cost: frame time and counts before, and while one is on screen
# ---------------------------------------------------------------------------------------------

static func _sample(tree: SceneTree, rid: RID, frames: int) -> Dictionary:
	var gpu := 0.0
	var cpu := 0.0
	var worst := 0.0
	var draws := 0
	var prims := 0
	var t0 := Time.get_ticks_usec()
	var last := t0
	for i in frames:
		await tree.process_frame
		var now := Time.get_ticks_usec()
		worst = maxf(worst, float(now - last) / 1000.0)
		last = now
		gpu += RenderingServer.viewport_get_measured_render_time_gpu(rid)
		cpu += RenderingServer.viewport_get_measured_render_time_cpu(rid) + RenderingServer.get_frame_setup_time_cpu()
		draws = maxi(draws, RenderingServer.get_rendering_info(RenderingServer.RENDERING_INFO_TOTAL_DRAW_CALLS_IN_FRAME))
		prims = maxi(prims, RenderingServer.get_rendering_info(RenderingServer.RENDERING_INFO_TOTAL_PRIMITIVES_IN_FRAME))
	var frame := float(Time.get_ticks_usec() - t0) / 1000.0 / float(frames)
	return {"frame_ms": snappedf(frame, 0.01), "worst_frame_ms": snappedf(worst, 0.01), "gpu_ms": snappedf(gpu / frames, 0.01),
		"cpu_render_ms": snappedf(cpu / frames, 0.01), "process_ms": snappedf(Performance.get_monitor(Performance.TIME_PROCESS) * 1000.0, 0.01),
		"draws": draws, "prims": prims, "nodes": int(Performance.get_monitor(Performance.OBJECT_NODE_COUNT))}

static func _fx_bench(main: Node, out_file: String) -> void:
	var tree := main.get_tree()
	await tree.create_timer(1.0).timeout
	_deploy(main, arg("--map", "ribeira"))
	var rid := main.get_viewport().get_viewport_rid()
	RenderingServer.viewport_set_measure_render_time(rid, true)
	await tree.create_timer(4.0).timeout
	(main.get("bots_root") as Node).process_mode = Node.PROCESS_MODE_DISABLED
	MatchManager.set_process(false)
	main.get("player").call("set_viewmodel_active", true)
	var fx: Node = main.get("fx_manager")
	var rows := {}
	var feet := Vector3(8.5, 3.2, 2.5)
	_place(main, ["praca", feet, Vector3(-3, 5.2, -16)])
	await tree.create_timer(1.5).timeout
	rows["before"] = await _sample(tree, rid, 180)
	fx.call("grenade_explode", "smoke", feet, 4.8)
	rows["smoke, first second"] = await _sample(tree, rid, 60)
	await tree.create_timer(3.0).timeout
	rows["inside one smoke, settled"] = await _sample(tree, rid, 180)
	fx.call("grenade_explode", "smoke", feet + Vector3(3, 0, -4), 4.8)
	fx.call("grenade_explode", "smoke", feet + Vector3(-4, 0, -3), 4.8)
	await tree.create_timer(3.0).timeout
	rows["inside three smokes"] = await _sample(tree, rid, 180)
	await tree.create_timer(18.0).timeout
	rows["smokes gone"] = await _sample(tree, rid, 120)
	for sid: String in ["kite", "stoop", "eyrie"]:
		fx.call("streak", sid, feet + Vector3(-2, 0, -5), "attack")
		rows["streak %s, first second" % sid] = await _sample(tree, rid, 60)
		rows["streak %s, next three seconds" % sid] = await _sample(tree, rid, 180)
		await tree.create_timer(6.0).timeout
	var f := FileAccess.open(out_file, FileAccess.WRITE)
	f.store_string(JSON.stringify(rows, "  "))
	f.close()
	for k: String in rows:
		print("FX ", k, " ", rows[k])
	print("FX_BENCH_DONE")
	_quit(tree)

# quit() sometimes hangs in the off-screen compositor; these are tools, so make sure the process ends
static func _quit(_tree: SceneTree) -> void:
	OS.kill(OS.get_process_id())


# ---------------------------------------------------------------------------------------------
# What each part of the game costs the main thread: a live ten-player match with that part switched off and on again
# in short windows. The unit is the thread's own working time as the kernel counts it, so a busy PC does not show.
# ---------------------------------------------------------------------------------------------

## Main thread: [ns it worked, ns it waited for a core].
static func _sched() -> PackedInt64Array:
	var p := FileAccess.open("/proc/self/schedstat", FileAccess.READ).get_line().split(" ")
	return [int(p[0]), int(p[1])]

static func _median(a: Array) -> float:
	a.sort()
	return a[a.size() / 2] if not a.is_empty() else 0.0

static func _casters(under: Node, on: bool) -> void:
	for g: GeometryInstance3D in under.find_children("*", "GeometryInstance3D", true, false):
		if not on and g.cast_shadow == GeometryInstance3D.SHADOW_CASTING_SETTING_ON:
			g.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
			g.set_meta("ablate_cast", true)
		elif on and g.has_meta("ablate_cast"):
			g.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_ON
			g.remove_meta("ablate_cast")

static func _cpu_ablate(main: Node, out_file: String) -> void:
	var tree := main.get_tree()
	await tree.create_timer(1.0).timeout
	MatchManager.config["buy_time"] = 1.0
	MatchManager.config["round_time"] = 900.0
	if arg("--join") != "": # as a client of a hosted game (quality then comes from the saved settings or --quality)
		if arg("--quality") != "":
			GameConfig.graphics_quality = arg("--quality")
			GameConfig.render_scale = Atmosphere.preset_render_scale(arg("--quality"))
			GameConfig.settings_changed.emit()
		NetManager.join_game(arg("--join"), int(arg("--port", "7860")))
		while not MatchManager.active: await tree.process_frame
	else:
		_deploy(main, arg("--map", "ribeira"))
	main.get("player").set("input_locked", false)
	main.call("_start_autoplay")
	await tree.create_timer(12.0).timeout
	var vp := main.get_viewport()
	RenderingServer.viewport_set_measure_render_time(vp.get_viewport_rid(), true)
	var mb: Node3D = main.get("map_builder")
	var ui: Node = main.get("ui")
	var player: Node = main.get("player")
	var bots: Node3D = main.get("bots_root")
	var fx: Node = main.get("fx_manager")
	var dress: Node3D = mb.find_child("Dressing", true, false)
	var air: Node3D = Atmosphere.current
	var hud: CanvasItem = ui.get("hud_root")
	var arch: Array[Node3D] = []
	for c in mb.get_children():
		if c is Node3D and c != dress and c != air:
			arch.append(c)
	var on_off := func(n: Node, on: bool) -> void: n.process_mode = Node.PROCESS_MODE_INHERIT if on else Node.PROCESS_MODE_DISABLED
	# name -> what switches it (true = as in the game)
	var parts := {
		"nothing (check: should be 0)": func(_on: bool) -> void: pass,
		"occlusion culling": func(on: bool) -> void: vp.use_occlusion_culling = on,
		"occlusion culling, 512 rays instead of 128": func(on: bool) -> void: RenderingServer.viewport_set_occlusion_rays_per_thread(512 if on else 128),
		"occlusion culling, 512 rays instead of 32": func(on: bool) -> void: RenderingServer.viewport_set_occlusion_rays_per_thread(512 if on else 32),
		"occlusion culling, medium tree instead of low": func(on: bool) -> void: RenderingServer.viewport_set_occlusion_culling_build_quality(RenderingServer.VIEWPORT_OCCLUSION_BUILD_QUALITY_HIGH if on else RenderingServer.VIEWPORT_OCCLUSION_BUILD_QUALITY_LOW),
		"sun shadows, two splits instead of one": func(on: bool) -> void: (air.get("sun") as DirectionalLight3D).directional_shadow_mode = DirectionalLight3D.SHADOW_PARALLEL_2_SPLITS if on else DirectionalLight3D.SHADOW_ORTHOGONAL,
		"camp light shadows": func(on: bool) -> void:
			for l: Light3D in air.get("_camp_spots"): l.shadow_enabled = on,
		"shadows of the dressing": func(on: bool) -> void: _casters(dress, on),
		"shadows of the bodies": func(on: bool) -> void: _casters(bots, on),
		"other players: bodies and animation": func(on: bool) -> void: on_off.call(bots, on); bots.visible = on,
		"other players: drawing only": func(on: bool) -> void: bots.visible = on,
		"match simulation (bots, bullets, movement)": func(on: bool) -> void: MatchManager.auto_tick = on,
		"first-person weapon view: drawing": func(on: bool) -> void:
			(player.get("vm_viewport") as SubViewport).render_target_update_mode = SubViewport.UPDATE_ALWAYS if on else SubViewport.UPDATE_DISABLED,
		"local player and weapon rig: script": func(on: bool) -> void: on_off.call(player, on),
		"interface": func(on: bool) -> void: on_off.call(ui, on); hud.visible = on,
		"dressing: drawing": func(on: bool) -> void: dress.visible = on,
		"dressing: life and script": func(on: bool) -> void: on_off.call(dress, on),
		"architecture: drawing": func(on: bool) -> void:
			for a in arch: a.visible = on,
		"atmosphere: script": func(on: bool) -> void: on_off.call(air, on),
		"sun shadows": func(on: bool) -> void: (air.get("sun") as Light3D).shadow_enabled = on,
		"effects": func(on: bool) -> void: on_off.call(fx, on); fx.set("visible", on),
		"sound": func(on: bool) -> void: on_off.call(AudioManager, on),
		"physics server": func(on: bool) -> void: PhysicsServer3D.set_active(on),
		"all 3D drawing of the world": func(on: bool) -> void: vp.disable_3d = not on,
	}
	var only := arg("--only")
	var rows := {}
	for part: String in parts:
		var wanted := only == "" or part.begins_with("nothing")
		for o in only.split(",", false):
			wanted = wanted or part.contains(o)
		if not wanted:
			continue
		var work := {true: [], false: []}
		var wall := {true: [], false: []}
		var gpu := {true: [], false: []}
		for i in 8:
			var on := i % 2 == 0
			(parts[part] as Callable).call(on)
			var last := _sched()
			var t := Time.get_ticks_usec()
			var end := t + 1500000
			var n := 0
			while Time.get_ticks_usec() < end:
				await tree.process_frame
				var now := _sched()
				var t2 := Time.get_ticks_usec()
				n += 1
				if n > 12: # the switch itself is not what is measured
					work[on].append(float(now[0] - last[0]) / 1.0e6)
					wall[on].append(float(t2 - t) / 1.0e3)
					gpu[on].append(RenderingServer.viewport_get_measured_render_time_gpu(vp.get_viewport_rid()))
				last = now
				t = t2
				for id: String in MatchManager.combatants: # everybody stays in the fight
					if MatchManager.combatants[id]["alive"]: MatchManager.combatants[id]["hp"] = 100
		(parts[part] as Callable).call(true)
		rows[part] = {"with": _median(work[true]), "without": _median(work[false]), "wall_with": _median(wall[true]), "wall_without": _median(wall[false]),
			"gpu_with": _median(gpu[true]), "gpu_without": _median(gpu[false])}
		var r: Dictionary = rows[part]
		print("ABLATE %-46s costs %5.2f ms of work a frame (%.2f with, %.2f without; frame %.2f -> %.2f, GPU %.2f -> %.2f)  phase %s" % [part, r["with"] - r["without"], r["with"], r["without"], r["wall_with"], r["wall_without"], r["gpu_with"], r["gpu_without"], MatchManager.phase])
	var f := FileAccess.open(out_file, FileAccess.WRITE)
	f.store_string(JSON.stringify(rows, "  "))
	f.close()
	print("ABLATE_DONE")
	_quit(tree)
