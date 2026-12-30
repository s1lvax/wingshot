class_name ArmsStrips
extends RefCounted
## Dev tool: plays first-person moves in the running game and lays the frames out as strips, 30 a second, eight to a
## row. --arms-shots DIR --arms-set strip --arms-strip "merlin:shot,harrier:reload_dry,knife:light"  (weapon:move[:ads])

const STEP := 1.0 / 60.0

static func run(main: Node, out_dir: String, list: String, st: Dictionary, crop: Rect2, w: int = 320, cols: int = 8) -> void:
	var tree := main.get_tree()
	var player: Node3D = main.get("player")
	var cam: Camera3D = player.get("camera")
	var rig: ViewmodelRig = player.get("viewmodel")
	var home := player.position
	rig.debug_freeze = false
	var before := ""
	var h := 0
	for item in list.split(",", false):
		var p := item.split(":")
		var id := p[0]
		var move := p[1]
		var aimed: bool = p.size() > 2 and p[2] == "ads"
		if id != before:
			rig.equip_weapon(id, true)
			before = id
		for k: String in ["speed", "ads", "wall"]:
			st[k] = 0.0
		st["grounded"] = true
		st["slide"] = false
		st["boost"] = false
		rig.game_sprinting = 0
		var spec := WeaponDB.get_spec(id)
		rig.debug_rounds = 0 if move.ends_with("_dry") else 5
		rig._still = 99.0                                    # no idle habits in between
		var one := func(ads_on: bool) -> void:
			st["ads"] = minf(1.0, st["ads"] + STEP / float(spec["ads_time"])) if ads_on else maxf(0.0, st["ads"] - STEP / (float(spec["ads_time"]) * 0.5))
			cam.fov = lerpf(GameConfig.base_fov, float(spec["ads_fov"]), smoothstep(0.0, 1.0, st["ads"]))
			rig.update_viewmodel(STEP, st["ads"], st["speed"], st["grounded"], st["wall"], st["slide"], st.get("boost", false))
		for i in 90:
			one.call(aimed)
		var plan := _plan(rig, st, player, home, move, spec, aimed)
		var every: int = plan.get("every", 2)
		var steps := int(float(plan["dur"]) / STEP)
		var shots: Array[Image] = []
		var acts: Array = plan["at"]
		var next := 0
		for i in steps:
			var t := i * STEP
			while next < acts.size() and t >= float(acts[next][0]) - 0.0001:
				(acts[next][1] as Callable).call()
				next += 1
			if plan.has("each"):
				(plan["each"] as Callable).call(t)
			one.call(plan["ads"].call(t) if plan.has("ads") else aimed)
			if i % every == 0:
				await RenderingServer.frame_post_draw
				var img := main.get_viewport().get_texture().get_image()
				var size := Vector2(img.get_size())
				img = img.get_region(Rect2i(Rect2(crop.position * size, crop.size * size)))
				img.convert(Image.FORMAT_RGB8)
				h = roundi(w * float(img.get_height()) / img.get_width())
				img.resize(w, h, Image.INTERPOLATE_LANCZOS)
				shots.append(img)
		var sheet := Image.create(cols * w, ceili(shots.size() / float(cols)) * h, false, Image.FORMAT_RGB8)
		for i in shots.size():
			sheet.blit_rect(shots[i], Rect2i(0, 0, w, h), Vector2i((i % cols) * w, (i / cols) * h))
		var file := "%s/%s_%s%s.jpg" % [out_dir, id, move, "_ads" if aimed else ""]
		sheet.save_jpg(file, 0.86)
		print("STRIP %s: %d frames, %.2f s" % [file.get_file(), shots.size(), plan["dur"]])
		player.position = home
		if plan.has("after"):
			(plan["after"] as Callable).call()
		rig.debug_rounds = 5
		rig.equip_weapon(id, true)

# What happens when: {dur, at: [[time, Callable], ..], each: Callable(t), ads: Callable(t) -> bool, every: steps a frame}
static func _plan(rig: ViewmodelRig, st: Dictionary, player: Node3D, home: Vector3, move: String, spec: Dictionary, aimed: bool) -> Dictionary:
	var sets := func(k: String, v: Variant) -> Callable:
		return func() -> void: st[k] = v
	if move.begins_with("reload") and spec.has("reload_shell"):
		return _fed(rig, spec, move.ends_with("_dry"))
	match move:
		"idle":
			return {"dur": 4.8, "every": 9, "at": []}
		"walk":
			return {"dur": 1.6, "at": [[0.0, sets.call("speed", 4.5)]]}
		"sprint":
			return {"dur": 2.1, "at": [[0.1, sets.call("speed", 7.5)], [0.1, func() -> void: rig.game_sprinting = 1],
				[1.5, sets.call("speed", 0.0)], [1.5, func() -> void: rig.game_sprinting = 0]]}
		"jump":
			return {"dur": 1.6, "at": [[0.1, sets.call("grounded", false)], [0.8, sets.call("grounded", true)]],
				"each": func(t: float) -> void:
					var u := clampf((t - 0.1) / 0.7, 0.0, 1.0)
					player.position = home + Vector3(0, 4.0 * 1.2 * u * (1.0 - u), 0)}
		"slide":
			return {"dur": 1.5, "at": [[0.0, sets.call("speed", 7.5)], [0.1, sets.call("speed", 10.0)], [0.1, sets.call("slide", true)],
				[0.9, sets.call("slide", false)], [0.9, sets.call("speed", 4.5)]]}
		"scope":
			var up := float(spec["ads_time"]) + 0.45
			return {"dur": up + 0.5, "at": [], "ads": func(t: float) -> bool: return t > 0.05 and t < up}
		"shot", "shot_dry":
			return {"dur": float(spec["cycle_time"]) + 0.25, "at": [[0.05, rig.trigger_shot]]}
		"string":                                              # two, one right after the other
			return {"dur": 2.0 * float(spec["cycle_time"]) + 0.1, "at": [[0.05, rig.trigger_shot], [0.05 + float(spec["cycle_time"]), rig.trigger_shot]]}
		"charge":                                              # held until it is full, and let go
			return {"dur": 1.6, "at": [[0.80, rig.trigger_shot.bind(1.0)]], "each": func(t: float) -> void: rig.charge = clampf((t - 0.05) / 0.55, 0.0, 1.0) if t < 0.80 else 0.0}
		"thermal":                                             # to the eye, held still until the thermal is warm, and down again
			var warm := float(spec["ads_time"]) + 0.1
			return {"dur": warm + 1.6, "every": 3, "at": [], "ads": func(t: float) -> bool: return t < warm + 0.9,
				"each": func(t: float) -> void: rig.thermal_charge = clampf(minf((t - warm) / 0.6, (warm + 1.15 - t) / 0.25), 0.0, 1.0)}
		"reload":
			return {"dur": float(spec["reload_time"]) + 0.2, "every": 3, "at": [[0.05, rig.trigger_reload.bind(float(spec["reload_time"]))]]}
		"reload_dry":
			return {"dur": float(spec["reload_time"]) + 0.2, "every": 3, "at": [[0.0, func() -> void: rig._stay = ViewClip.of(rig._stem, "shot", true).get("stay", {})],
				[0.05, rig.trigger_reload.bind(float(spec["reload_time"]))]]}
		"draw":
			return {"dur": 0.95, "at": [[0.03, rig.equip_weapon.bind(rig.current_weapon_id)]]}
		"swap":                                                # it goes, and the next one comes
			return {"dur": 0.95, "at": [[0.03, rig.equip_weapon.bind("merlin" if rig.current_weapon_id != "merlin" else "shrike")]]}
		"light_a", "light_b", "light_c", "heavy", "inspect_a", "inspect_b", "idle_a", "idle_b" when rig._kind == "knife":
			var long := float(KnifeMoves.CLIPS[move]["dur"])
			return {"dur": long + 0.15, "every": 2 if long < 1.5 else 4, "at": [[0.05, func() -> void: rig._knife._begin(move)]]}
		"hit", "heavy_hit":
			return {"dur": 1.0 if move == "hit" else 1.4, "at": [[0.05, rig.trigger_shot if move == "hit" else rig.trigger_heavy_attack], [0.06, rig.notify_melee.bind(true, move != "hit")]]}
		"idle_a", "idle_b":
			return {"dur": float(ViewClip.of(rig._stem, move).get("dur", 1.0)) + 0.1, "every": 4, "at": [[0.02, rig._start_action.bind(move, 0.0)]]}
		"inspect":
			return {"dur": 4.6, "every": 6, "at": [[0.05, rig.trigger_inspect]]}
		"flash", "smoke", "molly":
			return {"dur": 1.5, "at": [[0.05, rig.hold_throw.bind(move)], [0.55, rig.release_throw.bind(false)]]}
		"plant", "defuse":
			var work := func(t: float) -> void:
				rig.set_bomb_work(t > 0.1 and t < 3.3, clampf((t - 0.1) / 3.2, 0.0, 1.0), move == "defuse")
			return {"dur": 3.7, "every": 4, "at": [], "each": work}
		"mantle":                                              # a quarter of a second up and over
			return {"dur": 0.9, "at": [[0.0, sets.call("speed", 5.0)], [0.1, func() -> void: rig.mantling = true], [0.1, sets.call("grounded", false)], [0.35, func() -> void: rig.mantling = false], [0.35, sets.call("grounded", true)]],
				"each": func(t: float) -> void: player.position = home + Vector3(0, 1.1 * smoothstep(0.1, 0.3, t), 0)}
		"boost":
			return {"dur": 1.6, "at": [[0.1, sets.call("grounded", false)], [0.35, sets.call("boost", true)], [0.65, sets.call("boost", false)], [1.1, sets.call("grounded", true)]],
				"each": func(t: float) -> void:
					var u := clampf((t - 0.1) / 1.0, 0.0, 1.0)
					player.position = home + Vector3(0, 4.0 * 2.0 * u * (1.0 - u), 0)}
		"wall_l", "wall_r":
			return {"dur": 1.6, "at": [[0.0, sets.call("speed", 8.5)], [0.1, sets.call("wall", -1.0 if move == "wall_l" else 1.0)], [0.1, sets.call("grounded", false)],
				[1.1, sets.call("wall", 0.0)], [1.3, sets.call("grounded", true)], [1.3, sets.call("speed", 4.5)]]}
		"light":
			return {"dur": 2.3, "at": [[0.05, rig.trigger_shot], [0.60, rig.trigger_shot], [1.15, rig.trigger_shot]]}
	push_error("no such move: " + move)
	return {"dur": 0.2, "at": []}

# A weapon fed round by round: two rounds, each step as the match would tell of it
static func _fed(rig: ViewmodelRig, spec: Dictionary, dry: bool) -> Dictionary:
	var at: Array = [[0.0, func() -> void: rig._stay = ViewClip.of(rig._stem, "shot", dry).get("stay", {})]]
	var t := 0.05
	for stage: String in ["port" if dry and spec.get("port_load", false) else "start", "shell", "shell", "end"]:
		var seconds := float(spec["reload_start" if stage == "port" else "reload_" + stage])
		at.append([t, rig.reload_stage.bind(stage, seconds)])
		t += seconds
	return {"dur": t + 0.15, "every": 3, "at": at}
