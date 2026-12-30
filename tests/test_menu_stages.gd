extends "res://tests/kit.gd"
## The sets behind the menus: every function the interface calls works, the subject is where the interface expects it
## in the picture, nothing is left behind when a set is freed, and each set stays inside its triangle and draw budget.

const TRIS := 150000
const DRAWS := 250

func _wait(sig: Signal, seconds: float) -> bool:
	var done := [false]
	sig.connect(func() -> void: done[0] = true, CONNECT_ONE_SHOT)
	var until := Time.get_ticks_msec() + int(seconds * 1000.0)
	while not done[0] and Time.get_ticks_msec() < until:
		await tree.process_frame
	return done[0]

## Where a point lands in a 16:9 picture: parts from the left and from the top.
func _seen_at(st: MenuStage, p: Vector3) -> Vector2:
	var l := st.camera.global_transform.affine_inverse() * p
	var h := -l.z * tan(deg_to_rad(st.camera.fov) * 0.5) * 2.0
	return Vector2(0.5 + l.x / h / MenuStage.WIDE, 0.5 - l.y / h)

func _near(got: Vector2, want: Vector2, by: float, what: String) -> void:
	ok(got.distance_to(want) < by, "%s is at %.2f, %.2f of the picture, wanted %.2f, %.2f" % [what, got.x, got.y, want.x, want.y])

## What is in view, shadows not counted; for a far rifle the few hundred triangles it is drawn with.
func _load(st: Node3D) -> Dictionary:
	var out := {"tris": 0, "draws": 0}
	for g: GeometryInstance3D in st.find_children("*", "GeometryInstance3D", true, false):
		var mesh: Mesh = null
		var times := 1
		if g is MeshInstance3D:
			mesh = (g as MeshInstance3D).mesh
		elif g is MultiMeshInstance3D and (g as MultiMeshInstance3D).multimesh != null:
			mesh = (g as MultiMeshInstance3D).multimesh.mesh
			times = (g as MultiMeshInstance3D).multimesh.instance_count
		if mesh == null or not g.is_visible_in_tree() or g.layers == 0 or g.cast_shadow == GeometryInstance3D.SHADOW_CASTING_SETTING_SHADOWS_ONLY:
			continue
		for s in mesh.get_surface_count():
			var n := 0
			if mesh is ArrayMesh:
				var am := mesh as ArrayMesh
				n = am.surface_get_array_index_len(s) if am.surface_get_array_index_len(s) > 0 else am.surface_get_array_len(s)
			else:
				n = (mesh.surface_get_arrays(s)[Mesh.ARRAY_INDEX] as PackedInt32Array).size()
			out["tris"] += mini(n / 3 * times, 1500 if g.lod_bias < 0.5 else 1 << 30)
			out["draws"] += 1
	return out

## A lamp draws its shadow anew only when something it lights has moved: one that does not light the bodies and the
## weapon (layer 1) keeps the shadow they had when it was first drawn.
func _shadows_follow(st: Node3D) -> void:
	for l: Light3D in st.find_children("*", "Light3D", true, false):
		if l.shadow_enabled and not l is DirectionalLight3D:
			ok(l.light_cull_mask & 1 == 1, "a lamp at %s casts shadows of bodies it does not light" % str(l.position))

func test_command_post() -> void:
	var cfg: Node = tree.root.get_node("GameConfig")
	var was: String = cfg.get("graphics_quality")
	for level: String in ["high", "low"]:
		cfg.set("graphics_quality", level)
		var st := PostStage.new()
		st.still = true
		tree.root.add_child(st)
		st.show_home("veto", "attack")
		var t0 := Time.get_ticks_msec()
		if not ok(await _wait(st.ready_to_show, 60.0), level + ": the command post is ready"):
			st.free()
			continue
		note("%s: ready after %d ms" % [level, Time.get_ticks_msec() - t0])
		_shadows_follow(st)
		_near(_seen_at(st, Vector3(PostStage.HOME_SPOT.x, st.head().y + PostStage.HELMET, PostStage.HOME_SPOT.z)), Vector2(0.62, 0.14), 0.02, level + " home: the operator's head")
		ok(Vector2(st.head().x, st.head().z).distance_to(Vector2(PostStage.HOME_SPOT.x, PostStage.HOME_SPOT.z)) < 0.35, "%s home: the head is over the spot: %s" % [level, str(st.head())])
		var home := _load(st)
		note("%s home: %d triangles, %d draws" % [level, home["tris"], home["draws"]])
		ok(home["tris"] < TRIS and home["draws"] < DRAWS, "%s home is over budget" % level)
		st.show_operator("radar", "defense")
		var by := Time.get_ticks_msec() + 20000
		while (st._body_key != "radar:defense" or st._body.position != PostStage.WALL_SPOT) and Time.get_ticks_msec() < by:
			await tree.process_frame
		await tree.process_frame
		for i in 6:
			await tree.process_frame
		note("the head joint of %s is %.2f m up" % [st._body.skin, st.head().y])
		_near(_seen_at(st, Vector3(PostStage.WALL_SPOT.x, st.head().y + PostStage.HELMET, PostStage.WALL_SPOT.z)), Vector2(0.64, 0.09), 0.02, level + ": the operator's head")
		eq(st._body.skin, "radar", "the body on show")
		for id: String in ["shrike", "merlin", "kestrel", "harrier", "peregrine", "knife", "flash", "smoke", "molly"]:
			st.show_weapon(id, "carbon")
			var until := Time.get_ticks_msec() + 20000
			while st._gun_key != st._gun_name() and Time.get_ticks_msec() < until:
				await tree.process_frame
			await tree.process_frame
			await tree.process_frame
			var c := st._gun.global_transform * st._gun_box.get_center()
			_near(_seen_at(st, c), Vector2(0.61, 0.40), 0.04, "%s %s" % [level, id])
			var a := st.anchors()
			if id in ["merlin", "kestrel", "harrier", "peregrine"]:
				ok(a.has_all(["scope", "muzzle", "mag", "bolt", "grip"]), "%s has all five anchors: %s" % [id, str(a.keys())])
			if PostSet.RESTS.has(id):
				st.set_finish("gilt")
				until = Time.get_ticks_msec() + 20000
				while st._gun_key != st._gun_name() and Time.get_ticks_msec() < until:
					await tree.process_frame
				ok(st._gun_key.begins_with(id + ":gilt"), "%s changes its finish: %s" % [id, st._gun_key])
		st.turn(Vector2(40, 10))
		var bay := _load(st)
		note("%s bay: %d triangles, %d draws" % [level, bay["tris"], bay["draws"]])
		ok(bay["tris"] < TRIS and bay["draws"] < DRAWS, "%s bay is over budget" % level)
		st.show_home("")
		await tree.process_frame
		await tree.process_frame
		eq(st.head(), Vector3.INF, "nobody there, no head")
		st.free()
	cfg.set("graphics_quality", was)

## Closed again while a thread is still building the set.
func test_left_early() -> void:
	for st: MenuStage in [PostStage.new(), LineupStage.new()]:
		tree.root.add_child(st)
		OS.delay_msec(30)      # the thread is at work by now
		st.free()
		ok(not is_instance_valid(st), "a stage can be freed while it loads")

func test_line_up() -> void:
	var cfg: Node = tree.root.get_node("GameConfig")
	var was: String = cfg.get("graphics_quality")
	for level: String in ["high", "low"]:
		cfg.set("graphics_quality", level)
		var st := LineupStage.new()
		st.still = true
		tree.root.add_child(st)
		var list := []
		for s: String in ["veto", "vertigo", "veto", "vertigo", "veto"]:
			list.append({"name": s, "skin": s, "side": "attack", "weapon_id": "peregrine", "finish": "carbon", "kills": 3})
		st.show_players(list, true)
		if ok(await _wait(st.ready_to_show, 60.0), level + ": the line-up is ready"):
			await tree.process_frame
			_shadows_follow(st)
			var h := st.heads()
			eq(h.size(), 5, "one point over each head")
			_near(_seen_at(st, LineupStage.SPOTS[0]), Vector2(0.5, 0.80), 0.05, level + ": the best player's feet")
			for p in h:
				var at := _seen_at(st, p)
				ok(at.x > 0.05 and at.x < 0.95 and at.y > 0.2 and at.y < 0.6, "%s: a head at %.2f, %.2f of the picture" % [level, at.x, at.y])
			ok(h[0].y > 1.65 and h[0].y < 2.0, "%s: the point over the best player's head is %.2f m up" % [level, h[0].y])
			var l := _load(st)
			note("%s line-up: %d triangles, %d draws" % [level, l["tris"], l["draws"]])
			ok(l["tris"] < TRIS and l["draws"] < DRAWS, "%s line-up is over budget" % level)
			# the same stage takes another team, and three instead of five
			st.show_players(list.slice(0, 3), false)
			var until := Time.get_ticks_msec() + 20000
			while not st._complete() and Time.get_ticks_msec() < until:
				await tree.process_frame
			eq(st.heads().size(), 3, "three after a free for all")
			for i in 4:
				await tree.process_frame
			ok(st.heads()[0].y < h[0].y - 0.05, "%s: the beaten do not hold their heads as high: %.2f against %.2f m" % [level, st.heads()[0].y, h[0].y])
		st.free()
	cfg.set("graphics_quality", was)

## Every way to stand, on every body, with every kind of weapon: both hands get to what they hold, the feet are on the
## ground and the weapon is not in it, they face where the stage says, the winners look up and the beaten down, and no two in a line-up stand alike.
func test_poses() -> void:
	var floor_ := Node3D.new()
	tree.root.add_child(floor_)
	var n := 0
	for skin: String in PostStage.STANCE:
		var b := Avatar.showcase(floor_, skin, Color.WHITE, "peregrine")
		var m := MenuPose.give(b, "ease")
		for weapon: String in ["peregrine", "harrier", "kestrel", "shrike", "knife"]:
			b.state.weapon_id = weapon
			for i in 3:
				await tree.process_frame
			var stood: Array[PackedVector3Array] = []
			for pose: String in LineupStage.PROUD + LineupStage.BEATEN + ["ease"] as Array[String]:
				m.take_up(pose)
				for i in 2:
					await tree.process_frame
				var who := "%s, %s, %s: " % [pose, skin, weapon]
				if not ok(m._gun == b._weapon and b._weapon != null, who + "is posed"):
					continue
				n += 1
				ok(b._skeleton.global_basis.z.normalized().dot(-b.global_basis.z) > 0.99, who + "does not face where the stage has it look")
				ok(m.missed[0] < 0.01 and m.missed[1] < 0.01, who + "hands short of what they hold by %.2f and %.2f m" % [m.missed[0], m.missed[1]])
				for toe: int in [MenuPose.TO_L, MenuPose.TO_R]:
					ok(absf(m.gp[toe].y - m._rp[toe].y) < 0.02, who + "a foot is %.2f m off the ground" % (m.gp[toe].y - m._rp[toe].y))
				var low := 9.0
				for c in 8:
					low = minf(low, (m.gun_at * m._box.get_endpoint(c)).y)
				ok(low > -0.03, who + "the weapon is %.2f m under the ground" % -low)
				var head := m.gp[MenuPose.HEAD]
				ok(Vector2(head.x, head.z).length() < 0.4, who + "the head is not over the spot: %s" % str(head))
				var look := (m.gb[MenuPose.HEAD] * m._rg[MenuPose.HEAD].transposed() * Vector3(0, 0, 1)).y
				ok(look < -0.4 if pose in LineupStage.BEATEN else look > -0.2 and head.y > 1.5, who + "looks %.2f, head at %.2f m" % [look, head.y])
				stood.append(PackedVector3Array([m.gp[MenuPose.HA_L], m.gp[MenuPose.HA_R], m.gun_at * Vector3(0, 0, m._box.position.z)]))
			for i in stood.size() - 1:
				for j in range(i + 1, stood.size() - 1):
					var apart := 0.0
					for k in 3:
						apart = maxf(apart, stood[i][k].distance_to(stood[j][k]))
					ok(apart > 0.1 or (i < 5) != (j < 5), "%s, %s: %s and %s stand alike" % [skin, weapon, (LineupStage.PROUD + LineupStage.BEATEN)[i], (LineupStage.PROUD + LineupStage.BEATEN)[j]])
		b.free()
	note("%d poses looked at" % n)
	floor_.free()

## Opening and closing the menus again and again must not fill the memory: from the second time on, nodes and
## resources are back where they were. (The engine keeps a ticket of a few hundred bytes for each file loaded in a
## thread, about 40 KB for one stage; those are not counted.)
func test_freed_again() -> void:
	var seen: Array[Vector2i] = []
	for i in 4:
		var post := PostStage.new()
		tree.root.add_child(post)
		post.show_operator("radar", "defense")
		var line := LineupStage.new()
		tree.root.add_child(line)
		line.show_players([{"skin": "veto", "weapon_id": "merlin"}, {"skin": "radar", "weapon_id": "shrike"}], true)
		ok(await _wait(line.ready_to_show, 60.0), "both stages are up, time %d" % (i + 1))
		var until := Time.get_ticks_msec() + 20000
		while (not post.is_loaded() or post._gun_key != post._gun_name()) and Time.get_ticks_msec() < until:      # a load nobody collects would still count
			await tree.process_frame
		post.free()
		line.free()
		for k in 5:
			await tree.process_frame
		seen.append(Vector2i(int(Performance.get_monitor(Performance.OBJECT_NODE_COUNT)), int(Performance.get_monitor(Performance.OBJECT_RESOURCE_COUNT))))
	note("nodes and resources after each time: %s" % str(seen))
	eq(seen[3].x, seen[1].x, "nodes after the fourth time, against the second")
	ok(seen[3].y <= maxi(seen[0].y, seen[1].y) + 10, "resources grow: %s" % str(seen))      # a file both sets load at once may stay for one round more
