extends SceneTree
## Times the first-person weapon view inside a running match with the whole map built, and says which mesh file is in
## the hands for every weapon and finish. Run: godot --headless --audio-driver Dummy --path . -s tests/prof_view.gd -- --freeplay
## (Main reads --freeplay itself and starts the match.)

const T := 1.0 / 60.0
var pc: Node
var rig: Node
var mm: Node

func _initialize() -> void:
	_go.call_deferred()

func _tris(n: Node) -> int:
	var t := 0
	for m: MeshInstance3D in n.find_children("*", "MeshInstance3D", true, false):
		if m.mesh is ArrayMesh:
			for s in m.mesh.get_surface_count():
				t += (m.mesh as ArrayMesh).surface_get_array_index_len(s) / 3
	return t

func _time(what: String, reps: int, before: Callable, ads: float, speed: float, ground := true) -> void:
	var sum := 0
	var worst := 0
	var at := 0
	var all: Array[int] = []
	for i in reps:
		if before.is_valid():
			before.call(i)
		var t0 := Time.get_ticks_usec()
		rig.update_viewmodel(T, ads, speed, ground, 0.0, false, false)
		var us := Time.get_ticks_usec() - t0
		sum += us
		all.append(us)
		if us > worst:
			worst = us
			at = i
	all.sort()
	print("VIEW %-26s mean %5.0f us   median %5d   99th %5d   worst %6d (frame %d)" % [what, float(sum) / reps, all[reps / 2], all[reps * 99 / 100], worst, at])

func _go() -> void:
	var main: Node = load("res://scenes/Main.tscn").instantiate()
	root.add_child(main)
	for i in 120:
		await process_frame
	mm = root.get_node("MatchManager")
	pc = main.get("player")
	rig = pc.get("viewmodel")
	var db: Node = root.get_node("WeaponDB")
	var cfg: Node = root.get_node("GameConfig")
	var id: String = mm.local_id
	print("MATCH ", mm.mode, " phase ", mm.phase, " nodes ", get_node_count())
	print("READY when the match has loaded: ", rig._pose_cache.keys().map(func(p: String) -> String: return p.get_file()))
	var took := ""
	for type: String in ["flash", "smoke", "molly"]:
		var t0 := Time.get_ticks_usec()
		rig.hold_throw(type)
		took += "%s %.2f ms  " % [type, (Time.get_ticks_usec() - t0) / 1000.0]
	rig.cancel_throw()
	print("TAKE OUT a throwable, first time in the match: ", took)
	# which file is in the hands, through the match's own path (nothing is saved)
	mm.profile["mastery"] = {}
	for w: String in db.WEAPONS:
		mm.profile["mastery"][w] = 1.0e9
	for w: String in ["shrike", "merlin", "kestrel", "peregrine", "harrier", "knife"]:
		for f: String in ["carbon", "gilt", "ember"]:
			if w == "shrike":
				cfg.shrike_finish = f
			else:
				cfg.finishes[w] = f
			if f == "carbon":
				mm.give_weapon(id, w)
			else:
				pc.refresh_weapon_view()                     # what the menu's finish change calls
			for i in 6:
				await process_frame
			var inst: Node = rig._model.get_child(0)
			print("FILE %-10s %-7s %-60s weapon %6d arms %6d sum %6d" % [w, f, inst.scene_file_path, _tris(rig._model), _tris(rig._left) + _tris(rig._right), _tris(rig._model) + _tris(rig._left) + _tris(rig._right)])
	# the clock
	mm.set_process(false)
	mm.set_physics_process(false)
	pc.set_process(false)
	pc.set_physics_process(false)
	var none := Callable()
	for pass_n in 2:
		var line := ""
		if pass_n == 0:
			rig._pose_cache.clear()
		for w: String in ["shrike", "merlin", "kestrel", "peregrine", "harrier", "knife"]:
			var t0 := Time.get_ticks_usec()
			rig.equip_weapon(w)
			line += "%s %.1f ms  " % [w, (Time.get_ticks_usec() - t0) / 1000.0]
		print("SWITCH ", "first time: " if pass_n == 0 else "again:      ", line)
	for w: String in ["shrike", "harrier"]:
		cfg.finishes[w] = "carbon"
		rig.equip_weapon(w)
		_time(w + " draw", 40, none, 0.0, 0.0)
		_time(w + " standing", 720, none, 0.0, 0.0)
		_time(w + " walking", 720, none, 0.0, 4.5)
		_time(w + " aiming", 720, none, 1.0, 0.0)
		_time(w + " firing", 720, func(i: int) -> void:
			if i % 90 == 0:
				rig.trigger_shot(), 0.0, 4.5)
	rig.equip_weapon("knife")
	rig.update_viewmodel(T, 0.0, 0.0, true, 0.0, false, false)  # (the pass above emptied the cache: solve it again)
	rig.equip_weapon("knife")
	_time("knife draw", 40, none, 0.0, 0.0)
	_time("knife running", 720, none, 0.0, 7.0)
	rig.equip_weapon("shrike")
	_time("settle", 60, none, 0.0, 0.0)
	rig.hold_throw("molly")
	_time("molly held, walking", 720, none, 0.0, 4.5)
	rig.cancel_throw()
	quit()
