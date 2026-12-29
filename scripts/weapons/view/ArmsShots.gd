class_name ArmsShots
extends RefCounted

# Screenshots of the first-person weapons from the player's eye, for review:
#   godot --path . -- --arms-shots <dir> [--arms-set hands|all|strip|icons|far] [--arms-weapons shrike,peregrine]
# Drives the rig directly (no input), on a lit street of Ribeira.

static func run(main: Node, out_dir: String, args: PackedStringArray) -> void:
	DirAccess.make_dir_recursive_absolute(out_dir)
	var tree := main.get_tree()
	var what := _arg(args, "--arms-set", "all")
	var weapons := _arg(args, "--arms-weapons", "shrike,peregrine,harrier,kestrel,merlin,knife").split(",")
	await tree.create_timer(1.0).timeout
	if what == "icons" or what == "far":
		await _icons(main, out_dir, what == "far", weapons if "--arms-weapons" in args else PackedStringArray(["shrike", "merlin", "kestrel", "harrier", "peregrine", "knife", "flash", "smoke", "molly"]))
		print("ARMS_SHOTS_DONE:", out_dir)
		tree.quit(0)
		return
	main.call("_on_deploy", "snd", "ribeira")
	await tree.create_timer(0.8).timeout
	var player: Node3D = main.get("player")
	var ui: Node = main.get("ui")
	player.set_process(false)
	player.set_physics_process(false)
	player.set_process_unhandled_input(false)
	player.set_process_input(false)
	var spot := _arg(args, "--arms-spot", "-37.5,1.0,36.0,0").split(",")
	MatchManager.place(MatchManager.local_id, Vector3(float(spot[0]), float(spot[1]) - 1.0, float(spot[2])))
	await tree.create_timer(0.3).timeout
	# the match stands still from here: nobody moves, nobody shoots the camera
	MatchManager.set_process(false)
	MatchManager.set_physics_process(false)
	player.call("set_viewmodel_active", true)
	player.global_position = Vector3(float(spot[0]), float(spot[1]), float(spot[2]))
	player.rotation.y = deg_to_rad(float(spot[3]))
	var head: Node3D = player.get("head")
	var cam: Camera3D = player.get("camera")
	head.rotation = Vector3(0.03, 0, 0)
	var rig: ViewmodelRig = player.get("viewmodel")
	rig.debug_freeze = true
	if what == "hands":
		rig.fill.light_energy = 6.0
		rig.fill.omni_range = 6.0
		rig.fill.position = Vector3(-0.2, 0.5, 0.6)
	if ui != null and ui.get("hud_root") != null and "--arms-hud" not in args:
		(ui.get("hud_root") as CanvasItem).visible = false
	var st := {"ads": 0.0, "speed": 0.0, "grounded": true, "wall": 0.0, "slide": false}
	var step := func(frames: int) -> void:
		for i in frames:
			var spec := WeaponDB.get_spec(rig.current_weapon_id)
			cam.fov = lerpf(GameConfig.base_fov, float(spec["ads_fov"]), st["ads"])
			rig.update_viewmodel(1.0 / 60.0, st["ads"], st["speed"], st["grounded"], st["wall"], st["slide"], false)
			await tree.process_frame
	var snap := func(name: String) -> void:
		await tree.process_frame
		await RenderingServer.frame_post_draw
		main.get_viewport().get_texture().get_image().save_png(out_dir + "/" + name + ".png")
	if what == "strip":
		var c := _arg(args, "--arms-crop", "0.25,0.25,0.75,0.75").split_floats(",")
		await ArmsStrips.run(main, out_dir, _arg(args, "--arms-strip", "merlin:shot"), st, Rect2(c[0], c[1], c[2], c[3]), int(_arg(args, "--arms-wide", "320")))
		print("ARMS_SHOTS_DONE:", out_dir)
		tree.quit(0)
		return
	if what == "arms":
		# the arms on the street: --arms-list "merlin:veto:attack,knife:radar:defend"  -> arms_<weapon>_<operator>.png
		if "--arms-sky" in args:
			rig._vm_cam.environment.background_energy_multiplier = float(_arg(args, "--arms-sky", "1.0"))
		print("ARMS lens: exposure %.2f ambient %.2f sky %.2f" % [rig._vm_cam.environment.tonemap_exposure, rig._vm_cam.environment.ambient_light_energy, rig._vm_cam.environment.background_energy_multiplier])
		for a in _arg(args, "--arms-list", "merlin:veto:attack,knife:radar:defend").split(","):
			var w := a.split(":")
			rig.set_operator(w[2], w[1])
			rig.equip_weapon(w[0])
			await step.call(80)
			await snap.call("arms_%s_%s" % [w[0], w[1]])
		print("ARMS_SHOTS_DONE:", out_dir)
		tree.quit(0)
		return
	if what == "scope":
		# the four reticles, the scope through a long hold, and the Tormenta's vapour: scope_<...>.png
		var base_rot := head.rotation
		for shot: Array in [["peregrine", "mildot"], ["peregrine", "cross"], ["peregrine", "chevron"], ["peregrine", "post"], ["harrier", "chevron"]]:
			rig.equip_weapon(shot[0])
			rig._scope.debug_kind = shot[1]
			rig._scope.debug_state = {"scope_time": 0.3, "breath": 1.0, "breath_state": ""}
			st["ads"] = 1.0
			await step.call(40)
			await snap.call("scope_reticle_%s_%s" % [shot[0], shot[1]])
		rig.equip_weapon("peregrine")
		rig._scope.debug_kind = "mildot"
		rig.debug_freeze = false
		for f: Array in [["1_steady", 0.3, 1.0, ""], ["2_sway_a", 4.4, 1.0, ""], ["3_sway_b", 5.0, 1.0, ""], ["4_sway_c", 5.6, 1.0, ""], ["5_hold", 6.0, 0.45, "holding"], ["6_spent_a", 8.2, 0.2, "recovering"], ["7_spent_b", 8.8, 0.6, "recovering"]]:
			var state := {"scope_time": f[1], "breath": f[2], "breath_state": f[3]}
			rig._scope.debug_state = state
			var sway: Vector2 = MatchManager.sway_of(state)
			head.rotation = base_rot + Vector3(sway.y, sway.x, 0.0)
			await step.call(30)
			await snap.call("scope_hold_" + str(f[0]))
		head.rotation = base_rot
		rig._scope.debug_state = {}
		rig.debug_freeze = true
		st["ads"] = 0.0
		rig.equip_weapon("harrier")
		await step.call(60)
		var eye := cam.global_position
		rig.trigger_shot()
		MatchManager.shot_fired.emit(MatchManager.local_id, "harrier", eye, eye - cam.global_transform.basis.z * 90.0, {})
		await step.call(8)
		await snap.call("scope_tormenta_vapour")
		print("ARMS_SHOTS_DONE:", out_dir)
		tree.quit(0)
		return
	if what == "draw":
		# each weapon coming out: draw_<id>_<frame>.png
		for wid: String in ["shrike", "merlin", "kestrel", "peregrine", "harrier"]:
			rig.equip_weapon(wid)
			var at := 0
			for f: int in [8, 16, 24, 34]:
				await step.call(f - at)
				at = f
				await snap.call("draw_%s_%02d" % [wid, f])
			await step.call(30)
		rig.aim_punch(2.0, Vector2(0.4, 1.0))
		await step.call(3)
		await snap.call("punch_harrier")
		print("ARMS_SHOTS_DONE:", out_dir)
		tree.quit(0)
		return
	if what == "batch":
		# throwables held and thrown (rifle out, then the knife), and the moves that lift the left sleeve
		for w: String in ["peregrine", "knife"]:
			rig.equip_weapon(w)
			await step.call(80)
			for type: String in (["flash", "smoke", "molly"] if w != "knife" else ["molly"]):
				rig.hold_throw(type)
				await step.call(30)
				await snap.call("b_%s_%s_0held" % [w, type])
				rig.release_throw(false)
				await step.call(4)
				await snap.call("b_%s_%s_1back" % [w, type])
				await step.call(7)
				await snap.call("b_%s_%s_2over" % [w, type])
				await step.call(60)
		rig.equip_weapon("peregrine")
		await step.call(12)
		await snap.call("b_sleeve_cap_a")
		await step.call(8)
		await snap.call("b_sleeve_cap_b")
		rig.equip_weapon("harrier")
		await step.call(90)
		rig.aim_punch(2.5, Vector2(0.4, 1.0))
		await step.call(3)
		await snap.call("b_sleeve_punch_a")
		await step.call(4)
		await snap.call("b_sleeve_punch_b")
		print("ARMS_SHOTS_DONE:", out_dir)
		tree.quit(0)
		return
	if what == "carry":
		# the held bottle: lit, walking, in a run, on landing, and the frame it has left the hand
		rig.debug_freeze = false
		rig.equip_weapon("merlin")
		await step.call(60)
		rig.hold_throw("molly")
		await step.call(9)
		await snap.call("carry_0catching")
		await step.call(45)
		await snap.call("carry_1lit")
		for pace: Array in [["2walk", 4.5, 0], ["3run", 7.5, 1]]:
			st["speed"] = pace[1]
			rig.game_sprinting = pace[2]
			await step.call(50)
			await snap.call("carry_%s_a" % pace[0])
			await step.call(9)
			await snap.call("carry_%s_b" % pace[0])
		st["speed"] = 0.0
		rig.game_sprinting = 0
		st["grounded"] = false
		await step.call(40)
		st["grounded"] = true
		await step.call(5)
		await snap.call("carry_4land")
		await step.call(60)
		rig.release_throw(false)
		await step.call(8)
		await snap.call("carry_5back")
		await step.call(5)
		await snap.call("carry_6left")
		print("ARMS_SHOTS_DONE:", out_dir)
		tree.quit(0)
		return
	if what == "throw":
		# each throwable: held in the hand, then the throw: throw_<type>_<held|frame after the click>.png
		rig.equip_weapon("shrike")
		await step.call(60)
		for type: String in ["flash", "molly", "smoke"]:
			rig.hold_throw(type)
			await step.call(30)
			await snap.call("throw_%s_0held" % type)
			rig.release_throw(false)
			var at := 0
			for f: int in [5, 9, 12, 16]:
				await step.call(f - at)
				at = f
				await snap.call("throw_%s_%02d" % [type, f])
			await step.call(40)
		print("ARMS_SHOTS_DONE:", out_dir)
		tree.quit(0)
		return
	for wid: String in weapons:
		var finishes := ["carbon", "gilt", "ember"] if ((wid in ["shrike", "peregrine"] and what == "all") or what == "skins") else ["carbon"]
		for fin: String in finishes:
			rig.finish = fin
			rig.equip_weapon(wid)
			st.merge({"ads": 0.0, "speed": 0.0, "grounded": true, "wall": 0.0, "slide": false}, true)   # same dictionary: step() holds it
			await step.call(70)
			var tag := "%s_%s" % [wid, fin]
			await snap.call(tag + "_1_idle")
			print("TRIS %s %d" % [tag, RenderingServer.viewport_get_render_info(rig._vm_cam.get_viewport().get_viewport_rid(), RenderingServer.VIEWPORT_RENDER_INFO_TYPE_VISIBLE, RenderingServer.VIEWPORT_RENDER_INFO_PRIMITIVES_IN_FRAME)])
			if what == "hands":
				# the hold from other sides: the whole rig turned in front of the eye
				for v: Array in [["left", Vector3(0, 70, 0)], ["right", Vector3(0, -75, 0)], ["under", Vector3(-70, 20, 0)], ["top", Vector3(60, 0, 0)], ["front", Vector3(0, 150, 0)]]:
					var hip: Vector3 = WeaponDB.get_view(wid)["hip"]
					var e: Vector3 = v[1]
					var centre := hip + Vector3(0, 0.0, -0.12 if wid != "shrike" and wid != "knife" else -0.04)
					rig.transform = Transform3D(Basis.IDENTITY, Vector3(0, 0.0, -0.42 if wid == "shrike" or wid == "knife" else -0.75)) * Transform3D(Basis.from_euler(Vector3(deg_to_rad(e.x), deg_to_rad(e.y), deg_to_rad(e.z))), Vector3.ZERO) * Transform3D(Basis.IDENTITY, -centre)
					await step.call(3)
					await snap.call(tag + "_hold_" + str(v[0]))
				rig.transform = Transform3D.IDENTITY
				continue
			if fin != "carbon" or what == "skins":
				continue
			var spec := WeaponDB.get_spec(wid)
			# firing: the frame of the flash, then the recoil at its peak, then the action being worked
			rig.trigger_shot()
			await step.call(1)
			await snap.call(tag + "_2_fire")
			await step.call(4)
			await snap.call(tag + "_2_recoil")
			var cyc: float = float(spec["cycle_time"])
			await step.call(int(cyc * 0.5 * 60.0) - 5)
			await snap.call(tag + "_3_cycle")
			await step.call(int(cyc * 0.6 * 60.0))
			if float(spec["reload_time"]) > 0.0:
				var T: float = float(spec["reload_time"])
				rig.trigger_reload(T)
				var done := 0
				for u: float in [0.22, 0.34, 0.50, 0.66, 0.86]:
					var f := int(u * T * 60.0)
					await step.call(f - done)
					done = f
					await snap.call(tag + "_4_reload_%02d" % int(u * 100.0))
				await step.call(int(T * 60.0) - done + 20)
			rig.trigger_inspect()
			await step.call(55)
			await snap.call(tag + "_5_inspect_a")
			await step.call(75)
			await snap.call(tag + "_5_inspect_b")
			await step.call(110)
			st["speed"] = 7.4
			rig.debug_freeze = false
			await step.call(47)
			await snap.call(tag + "_6_sprint")
			await step.call(9)
			await snap.call(tag + "_6_sprint_b")
			rig.debug_freeze = true
			st["speed"] = 0.0
			st["slide"] = true
			await step.call(30)
			await snap.call(tag + "_7_slide")
			st["slide"] = false
			st["wall"] = 1.0
			st["grounded"] = false
			await step.call(30)
			await snap.call(tag + "_7_wallrun")
			st["wall"] = 0.0
			st["grounded"] = true
			await step.call(20)
			if wid != "knife":
				for i in 30:
					st["ads"] = minf(1.0, st["ads"] + 1.0 / 20.0)
					await step.call(1)
					if i == 11:
						await snap.call(tag + "_8_aiming_in")
				await step.call(20)
				await snap.call(tag + "_8_scoped")
				rig.trigger_shot()
				await step.call(3)
				await snap.call(tag + "_8_scoped_fire")
				await step.call(60)
				st["ads"] = 0.0
	print("ARMS_SHOTS_DONE:", out_dir)
	tree.quit(0)

static func _arg(args: PackedStringArray, name: String, fallback: String) -> String:
	var i := args.find(name)
	return args[i + 1] if i >= 0 and i + 1 < args.size() else fallback


# Buy-menu pictures from the models themselves: side-on, muzzle to the right, clear background, 1024 wide.
#   godot --path . -- --arms-shots res://assets/icons --arms-set icons [--arms-weapons acor,brecha]
static func _icons(main: Node, out_dir: String, far: bool, weapons: PackedStringArray) -> void:
	# weapon-<name>.png (Carbon, and the three throwables) and weapon-<name>-<finish>.png for every finish
	var jobs: Array = []
	for w: String in weapons:
		if w in ["flash", "smoke", "molly"]:
			jobs.append([w, "", ""])
			continue
		jobs.append([w, "carbon", ""])
		for f: String in ["carbon", "gilt", "ember"]:
			jobs.append([w, f, "-" + f])
	for job: Array in jobs:
		var wid: String = job[0]
		var prop := wid in ["flash", "smoke", "molly"]
		var vp := SubViewport.new()
		vp.own_world_3d = true
		vp.transparent_bg = true
		vp.msaa_3d = Viewport.MSAA_4X
		vp.render_target_update_mode = SubViewport.UPDATE_ALWAYS
		main.add_child(vp)
		var model: Node3D = WeaponDB.get_world_model(wid, job[1], 1) if far and not prop else ((load("res://assets/models/weapons/%s.glb" % wid if prop else WeaponDB.get_model_path(wid, job[1])) as PackedScene).instantiate() as Node3D)
		vp.add_child(model)
		var box := WeaponView.bounds(model, model)
		var pad := 1.06
		var size := Vector2i(1024, maxi(64, int(ceil(1024.0 * box.size.y / box.size.z))))
		if prop:
			model.rotation.y = deg_to_rad(-55.0)               # the spoon to one side, not square on
			size = Vector2i(512, 512)                      # upright things: a square, filled top to bottom
		vp.size = size
		var cam := Camera3D.new()
		cam.projection = Camera3D.PROJECTION_ORTHOGONAL
		cam.keep_aspect = Camera3D.KEEP_WIDTH
		cam.size = box.size.z * pad
		if prop:
			cam.keep_aspect = Camera3D.KEEP_HEIGHT
			cam.size = box.size.y * pad
		cam.near = 0.01
		cam.far = 4.0
		vp.add_child(cam)
		# from the weapon's right side, so the muzzle (-Z) is on the right of the picture
		cam.global_transform = Transform3D(Basis.IDENTITY, box.get_center() + Vector3(1.5, 0, 0)).looking_at(box.get_center(), Vector3.UP)
		var env := Environment.new()
		env.background_mode = Environment.BG_COLOR
		env.background_color = Color(0, 0, 0, 0)
		env.ambient_light_source = Environment.AMBIENT_SOURCE_COLOR
		env.ambient_light_color = Color(0.78, 0.82, 0.9)
		env.ambient_light_energy = 0.6 if job[1] == "gilt" else 0.9
		env.tonemap_mode = Environment.TONE_MAPPER_FILMIC
		cam.environment = env
		for l: Array in [[Vector3(-40, 55, 0), 2.2, Color(1.0, 0.97, 0.92)], [Vector3(-10, 130, 0), 0.9, Color(0.75, 0.85, 1.0)], [Vector3(35, 80, 0), 0.5, Color(1, 1, 1)]]:
			var sun := DirectionalLight3D.new()
			sun.rotation_degrees = l[0]
			sun.light_energy = l[1] * (0.55 if job[1] == "gilt" else 1.0)   # the ivory parts blow out under the full light
			sun.light_color = l[2]
			vp.add_child(sun)
		for i in 4:
			await main.get_tree().process_frame
		await RenderingServer.frame_post_draw
		var name := "karambit" if wid == "knife" else wid
		vp.get_texture().get_image().save_png(out_dir + "/weapon-" + name + str(job[2]) + ".png")
		vp.queue_free()
