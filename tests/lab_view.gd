extends SceneTree
## Dev tool: the first-person weapon rig alone in an empty yard with the street's light, for quick looks at motion (the
## whole game takes half a minute to load, this three seconds). Same strips as ArmsStrips, same arguments:
##   godot --audio-driver Dummy --path . -s tests/lab_view.gd -- --out DIR --arms-strip "merlin:reload,knife:light"
##       [--arms-crop 0.25,0.25,0.75,0.75] [--cell 320] [--cols 8] [--team attack] [--skin veto] [--finish gilt]
## --hold "merlin,shrike": how each weapon is held: the player's own view, and both hands from the side, below and front
## --freeze "kestrel:reload@0.4/1.3,merlin:shot:dry@0.2": the same looks at the left hand (--side r: the right) in the middle of a move
## --hands bend: the arm alone in eight poses from three sides (does it bend cleanly); --hands looks: every operator's.

class Man extends Node3D:
	var camera: Camera3D
	var viewmodel: Node3D
	var speed_fx := 0.0

class Yard extends Node:
	var player: Man

func _initialize() -> void:
	_go.call_deferred()

func _arg(k: String, d: String) -> String:
	var a := OS.get_cmdline_user_args()
	return a[a.find(k) + 1] if a.has(k) else d

func _go() -> void:
	var out := _arg("--out", "/tmp")
	DirAccess.make_dir_recursive_absolute(out)
	var yard := Yard.new()
	root.add_child(yard)
	current_scene = yard
	var we := WorldEnvironment.new()
	var e := Environment.new()
	var sky := Sky.new()
	var sm := ProceduralSkyMaterial.new()
	sm.sky_top_color = Color(0.45, 0.55, 0.66)
	sm.sky_horizon_color = Color(0.86, 0.80, 0.70)
	sm.ground_horizon_color = Color(0.45, 0.42, 0.38)
	sm.ground_bottom_color = Color(0.22, 0.21, 0.20)
	sky.sky_material = sm
	e.sky = sky
	e.background_mode = Environment.BG_SKY
	e.tonemap_mode = Environment.TONE_MAPPER_AGX
	we.environment = e
	yard.add_child(we)
	var sun := DirectionalLight3D.new()
	sun.rotation_degrees = Vector3(-34, -40, 0)
	sun.light_color = Color(1.0, 0.87, 0.72)
	yard.add_child(sun)
	for box: Array in [[Vector3(60, 0.2, 60), Vector3(0, -0.1, 0), Color(0.30, 0.29, 0.27)], [Vector3(0.4, 7, 40), Vector3(7, 3.5, -12), Color(0.40, 0.34, 0.29)],
			[Vector3(0.4, 7, 40), Vector3(-7, 3.5, -12), Color(0.46, 0.41, 0.35)], [Vector3(30, 5, 0.4), Vector3(0, 2.5, -30), Color(0.36, 0.33, 0.30)]]:
		var mi := MeshInstance3D.new()
		var bm := BoxMesh.new()
		bm.size = box[0]
		var m := StandardMaterial3D.new()
		m.albedo_color = box[2]
		bm.material = m
		mi.mesh = bm
		mi.position = box[1]
		yard.add_child(mi)
	var man := Man.new()
	man.position = Vector3(0, 1.62, 0)
	yard.add_child(man)
	yard.player = man
	man.camera = Camera3D.new()
	man.camera.cull_mask = 1
	man.camera.current = true
	man.add_child(man.camera)
	# the weapon's own view, put together as the player controller does it
	var canvas := CanvasLayer.new()
	man.add_child(canvas)
	var box := SubViewportContainer.new()
	box.set_anchors_preset(Control.PRESET_FULL_RECT)
	box.stretch = true
	canvas.add_child(box)
	var view := SubViewport.new()
	view.transparent_bg = true
	view.msaa_3d = Viewport.MSAA_4X
	view.render_target_update_mode = SubViewport.UPDATE_ALWAYS
	box.add_child(view)
	var eye := Camera3D.new()
	eye.fov = 68.0
	eye.cull_mask = 2
	var ve := Environment.new()
	ve.background_mode = Environment.BG_CLEAR_COLOR
	ve.ambient_light_source = Environment.AMBIENT_SOURCE_COLOR
	ve.ambient_light_color = Color(0.72, 0.72, 0.70)
	ve.ambient_light_energy = 1.3
	ve.reflected_light_source = Environment.REFLECTION_SOURCE_SKY
	ve.sky = sky
	ve.tonemap_mode = Environment.TONE_MAPPER_AGX
	eye.environment = ve
	view.add_child(eye)
	for l: Array in [[Color(1.0, 0.87, 0.72), 1.10, Vector3(-34, -40, 0)], [Color(0.58, 0.70, 0.84), 0.48, Vector3(28, 135, 0)]]:
		var d := DirectionalLight3D.new()
		d.layers = 2
		d.light_color = l[0]
		d.light_energy = l[1]
		d.rotation_degrees = l[2]
		view.add_child(d)
	if _arg("--hands", "") != "":
		await _hands(eye, out, _arg("--hands", ""))
		quit(0)
		return
	# (loaded here, not named: a script run with -s is read before the autoloads exist)
	var rig: Node3D = load("res://scripts/weapons/ViewmodelRig.gd").new()
	rig.finish = _arg("--finish", "")
	eye.add_child(rig)
	man.viewmodel = rig
	rig.set_operator(_arg("--team", "attack"), _arg("--skin", ""))
	for i in 3:
		await process_frame
	var c := _arg("--arms-crop", "0.0,0.0,1.0,1.0").split_floats(",")
	var st := {"ads": 0.0, "speed": 0.0, "grounded": true, "wall": 0.0, "slide": false}
	if _arg("--hold", "") != "":
		await _hold(yard, view, eye, rig, out)
		quit(0)
		return
	if "--knife" in OS.get_cmdline_user_args():                  # the wrist in every written pose; no finger through the knife
		rig.equip_weapon("knife", true)
		for line in rig._knife.poses(rig):
			print("POSE ", line)
		rig._knife.self_check(rig, func(line: String) -> void: print("CHECK ", line))
		quit(0)
		return
	if _arg("--freeze", "") != "":
		await _freeze(yard, view, eye, rig, out)
		quit(0)
		return
	if _arg("--still", "") != "":
		for id in _arg("--still", "").split(","):
			rig.equip_weapon(id.get_slice(":", 0))
			if id.contains(":"):
				st["ads"] = float(id.get_slice(":", 1))
			for i in 90:
				rig.update_viewmodel(1.0 / 60.0, st["ads"], 0.0, true, 0.0, false, false)
				if i % 30 == 0:
					await process_frame
			await process_frame
			await process_frame
			root.get_texture().get_image().save_png(out.path_join("still_%s.png" % id.replace(":", "_")))
		print("LAB stills done")
		quit(0)
		return
	var t0 := Time.get_ticks_msec()
	await load("res://scripts/weapons/view/ArmsStrips.gd").run(yard, out, _arg("--arms-strip", "merlin:shot"), st, Rect2(c[0], c[1], c[2], c[3]), int(_arg("--cell", "320")), int(_arg("--cols", "8")))
	print("LAB DONE %.1f s" % ((Time.get_ticks_msec() - t0) / 1000.0))
	quit(0)

# name, 20 angles, where the elbow is from the wrist (hand space), degrees the elbow end is rolled
const BENDS := [
	["open", [-8, 0, 0, -6, 0, 0, -6, 0, 0, -6, 0, 0, -6, 0, 0, -8, 9, 0, 8, 14], Vector3(0, 1, 0), 0.0],
	["loose", [6, 12, 14, 24, 30, 16, 28, 34, 18, 32, 38, 20, 36, 40, 22], Vector3(0, 1, 0), 0.0],
	["grip", [18, 24, 30, 48, 62, 36, 50, 64, 38, 52, 64, 38, 54, 62, 36, 30], Vector3(0.12, 1, 0), 0.0],
	["fist", [26, 40, 50, 86, 102, 60, 88, 102, 62, 88, 102, 62, 88, 100, 60, 34], Vector3(0, 1, 0), 0.0],
	["point", [20, 44, 50, 4, 6, 4, 86, 100, 62, 88, 100, 62, 88, 100, 60, 30], Vector3(0, 1, 0), 0.0],
	["back", [6, 12, 14, 24, 30, 16, 28, 34, 18, 32, 38, 20, 36, 40, 22], Vector3(1.7, 1, 0), 0.0],
	["down", [6, 12, 14, 24, 30, 16, 28, 34, 18, 32, 38, 20, 36, 40, 22], Vector3(-1.7, 1, 0), 0.0],
	["rolled", [18, 24, 30, 48, 62, 36, 50, 64, 38, 52, 64, 38, 54, 62, 36, 30], Vector3(0, 1, 0.7), 78.0]]

func _hands(eye: Camera3D, out: String, what: String) -> void:
	var rig_script: GDScript = load("res://scripts/weapons/view/HandRig.gd")
	var fx: GDScript = load("res://scripts/weapons/view/ViewFx.gd")
	eye.projection = Camera3D.PROJECTION_ORTHOGONAL
	eye.size = 0.84
	var skins: Array = (fx.LOOKS as Dictionary).keys()
	for col in 8:
		for row in 3:
			var pose: Array = BENDS[col] if what == "bend" else BENDS[[1, 2, 3][row]]
			var arm: Node3D = rig_script.new(what != "bend" and row == 2)
			eye.add_child(arm)
			arm.set_layers(2)
			var skin: String = _arg("--skin", "veto") if what == "bend" else str(skins[col])
			arm.set_material(fx.suit_material(skin, _arg("--team", "attack") if what == "bend" else ("attack" if col % 2 == 0 else "defend")))
			var turn := Basis(Vector3.UP, deg_to_rad([20.0, 200.0, 110.0][row] if what == "bend" else [20.0, 160.0, 20.0][row]))
			var hand := Transform3D(turn * Basis(Vector3(0, 0, 1), Vector3(0, -1, 0), Vector3(1, 0, 0)), Vector3((col - 3.5) * 0.183, 0.24 - row * 0.27, -1.0 + row * 0.3))
			if arm.mirrored:
				hand.origin.x *= -1.0
			var elbow: Vector3 = hand * (arm.forearm_point(0.0) + (pose[2] as Vector3).normalized() * 0.3)
			if arm.mirrored:
				elbow.x *= -1.0
			var line := (pose[2] as Vector3).normalized()
			arm.apply(hand, rig_script.curl_deg(pose[1]), elbow, hand.basis * (Basis(line, deg_to_rad(pose[3])) * Vector3.RIGHT))
	for i in 12:
		await process_frame
	root.get_texture().get_image().save_png(out.path_join("hands_%s.png" % what))
	print("LAB hands ", what)

func _freeze(yard: Node, view: SubViewport, eye: Camera3D, rig: Node3D, out: String) -> void:
	var eyes := _eyes(yard, view, eye, 3)
	var n := 0
	for item in _arg("--freeze", "").split(","):
		var p := item.get_slice("@", 0).split(":")
		rig.debug_freeze = true
		rig.debug_rounds = 0 if p.size() > 2 else 5
		rig.equip_weapon(p[0], true)
		if p.size() > 2 and p[1] != "shot":
			rig._stay = load("res://scripts/weapons/view/ViewClip.gd").of(rig._stem, "shot", true).get("stay", {})
		for i in 60:
			rig.update_viewmodel(1.0 / 60.0, 0.0, 0.0, true, 0.0, false, false)
		var spec: Dictionary = root.get_node("WeaponDB").get_spec(p[0])
		rig.set_bomb_work(false)
		var by_knife: bool = p[0] == "knife" and rig._knife.CLIPS.has(p[1])
		if by_knife:
			rig._knife._begin(p[1])
		match p[1] if not by_knife else "knife":
			"knife": pass                               # (already going)
			"plant", "defuse": rig.set_bomb_work(true, 0.0, p[1] == "defuse")
			"shot": rig.trigger_shot()
			"reload": rig.trigger_reload(float(spec["reload_time"]))
			"draw": rig._take_out(float(spec["draw_block"]))
			_: rig._start_action(p[1], 0.0)
		var t := 0.0
		for at in item.get_slice("@", 1).split("/"):
			while t < float(at) - 0.0001:
				rig.update_viewmodel(1.0 / 240.0, 0.0, 0.0, true, 0.0, false, false)
				t += 1.0 / 240.0
			for i in 2:
				await process_frame
			var pv: Transform3D = rig._pivot.global_transform
			var arm: Node3D = rig._right if _arg("--side", "l") == "r" else rig._left
			var hand: Vector3 = arm.global_transform * Vector3(-0.02, -0.04, -0.01)
			var k := 1.0 if arm == rig._left else -1.0
			for i in 3:
				var from: Vector3 = hand + pv.basis * ([Vector3(-k, 0.25, 0.35), Vector3(-0.35 * k, -0.9, -0.45), Vector3(0.2 * k, 0.5, -1.0)][i] as Vector3).normalized() * 0.80
				(eyes[i] as Camera3D).look_at_from_position(from, hand, pv.basis.y if i != 1 else -pv.basis.z)
			for i in 3:
				await process_frame
			root.get_texture().get_image().save_png(out.path_join("fz_%02d_eye.png" % n))
			for i in 3:
				(eyes[i] as Camera3D).get_viewport().get_texture().get_image().save_png(out.path_join("fz_%02d_%d.png" % [n, i]))
			print("LAB freeze %02d %s at %.2f" % [n, item.get_slice("@", 0), t])
			n += 1
	print("LAB freeze done")

# extra cameras on the weapon's own picture
func _eyes(yard: Node, view: SubViewport, eye: Camera3D, count: int) -> Array:
	var eyes: Array = []
	for i in count:
		var v := SubViewport.new()
		v.size = Vector2i(640, 540)
		v.world_3d = view.find_world_3d()
		v.msaa_3d = Viewport.MSAA_4X
		v.render_target_update_mode = SubViewport.UPDATE_ALWAYS
		yard.add_child(v)
		var c := Camera3D.new()
		c.fov = 24.0
		c.cull_mask = 2
		c.near = 0.05
		var e: Environment = eye.environment.duplicate()
		e.background_mode = Environment.BG_COLOR
		e.background_color = Color(0.30, 0.32, 0.34)
		c.environment = e
		v.add_child(c)
		c.current = true
		eyes.append(c)
	return eyes

func _hold(yard: Node, view: SubViewport, eye: Camera3D, rig: Node3D, out: String) -> void:
	var eyes := _eyes(yard, view, eye, 6)
	for id in _arg("--hold", "merlin").split(","):
		rig.debug_freeze = true
		rig.equip_weapon(id)
		for i in 80:
			rig.update_viewmodel(1.0 / 60.0, 0.0, 0.0, true, 0.0, false, false)
		for i in 3:
			await process_frame
		var pv: Transform3D = rig._pivot.global_transform
		var r_at: Vector3 = rig._right.global_transform * Vector3(0.0, -0.03, 0.0)
		var l_at: Vector3 = rig._left.global_transform * Vector3(0.0, -0.03, 0.0)
		# [what to look at, from where (weapon space), up]
		var looks := [[r_at, Vector3(-1, 0.25, 0.3)], [r_at, Vector3(1, 0.2, 0.3)], [r_at, Vector3(0.0, 0.7, 1.0)], [l_at, Vector3(-1, 0.25, 0.3)], [l_at, Vector3(1, 0.1, -0.2)], [l_at, Vector3(-0.35, -1.0, -0.35)]]
		if _arg("--looks", "") == "wrist":
			var rw: Vector3 = rig._right.global_transform * Vector3(0.012, 0.030, 0.008)
			var lw: Vector3 = rig._left.global_transform * Vector3(0.012, 0.030, 0.008)
			looks = [[rw, Vector3(-1, 0.3, 0.3)], [rw, Vector3(1, 0.2, 0.3)], [rw, Vector3(0.2, 1.0, 0.4)], [lw, Vector3(-1, 0.25, 0.3)], [lw, Vector3(0.1, 1.0, 0.5)], [lw, Vector3(-0.35, -1.0, -0.35)]]
			for c: Camera3D in eyes:
				c.fov = 11.0
		if _arg("--parts", "") != "":                      # each piece in its own colour, seen from behind: magenta
			var sh := Shader.new()
			sh.code = "shader_type spatial; render_mode unshaded, cull_disabled; void fragment() { ALBEDO = FRONT_FACING ? mix(vec3(0.05, 0.25, 0.05), COLOR.rgb, max(COLOR.r, max(COLOR.g, COLOR.b))) : vec3(1.0, 0.0, 1.0); }"
			var flat := ShaderMaterial.new()
			flat.shader = sh
			rig._right.set_material(flat)
			rig._left.set_material(flat)
		for i in 6:
			var from: Vector3 = looks[i][0] + pv.basis * ((looks[i][1] as Vector3).normalized() * 0.80)
			(eyes[i] as Camera3D).look_at_from_position(from, looks[i][0], pv.basis.y if i != 5 else -pv.basis.z)
		for i in 4:
			await process_frame
		root.get_texture().get_image().save_png(out.path_join("hold_%s_eye.png" % id))
		for i in 6:
			(eyes[i] as Camera3D).get_viewport().get_texture().get_image().save_png(out.path_join("hold_%s_%d.png" % [id, i]))
	print("LAB hold done")
