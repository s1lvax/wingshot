extends Node
## What smoke and streaks cost a frame, in a real match with bots, in about a minute.
##   scripts/chars/tools/offscreen.sh godot --path . res://scripts/chars/dev/fx_bench.tscn -- --host --mode snd --autoplay
## Every case is measured in three short windows, each next to a window without it, so a busy machine weighs on both.
## Medians, in ms: "fx" the effects' own script, "step" all game script of the frame, "cpu" and "gpu" the drawing.
## "first" is the call plus the slowest effects step of the three frames after it: the very first time, then the
## middle of three. "compiled" is shader pipelines built because of it.
## The last case is the live round: three clouds of the host's own, with the bots looking through them.

const FRAMES := 30
var fx: Node
var rid: RID
var fx_ms := 0.0
var step_ms := 0.0
var t0 := 0

func _ready() -> void:
	MatchManager.config["buy_time"] = 300.0
	add_child((load("res://scenes/Main.tscn") as PackedScene).instantiate())
	DisplayServer.window_set_vsync_mode(DisplayServer.VSYNC_DISABLED)
	Engine.max_fps = 0
	rid = get_viewport().get_viewport_rid()
	RenderingServer.viewport_set_measure_render_time(rid, true)
	while MatchManager.combatants.is_empty() or MatchManager.local_combatant().is_empty():
		await get_tree().process_frame
	fx = find_child("FXManager", true, false)
	fx.set_process(false)       # stepped by hand below, so it can be timed
	get_tree().process_frame.connect(func() -> void: t0 = Time.get_ticks_usec())
	RenderingServer.frame_pre_draw.connect(func() -> void: step_ms = (Time.get_ticks_usec() - t0) / 1000.0)
	await get_tree().create_timer(4.0).timeout
	var here: Vector3 = MatchManager.local_combatant()["pos"]
	var ahead: Vector3 = -get_viewport().get_camera_3d().global_basis.z
	ahead = Vector3(ahead.x, 0, ahead.z).normalized()
	var side := ahead.cross(Vector3.UP)
	if "--first-use" in OS.get_cmdline_user_args():
		# only what the very first use of each costs: run it with empty shader caches (XDG_DATA_HOME, MESA_SHADER_CACHE_DIR)
		for id: String in ["smoke", "kite", "stoop", "eyrie", "molly", "flash"]:
			await _first_use(id, here + ahead * 6.0)
		print("FXB_DONE")
		get_tree().quit()
		return
	await _case("inside 1 smoke", [["smoke", here]])
	await _case("inside 3 smokes", [["smoke", here], ["smoke", here + side * 3.0 + ahead * 2.0], ["smoke", here - side * 3.0 + ahead * 2.0]])
	await _case("1 smoke 9 m ahead", [["smoke", here + ahead * 9.0]])
	for turn in 2:
		for id: String in ["kite", "stoop", "eyrie"]:
			await _case("%s, run %d" % [id, turn + 1], [[id, here + ahead * 5.0]])
	# the live round, ten players: the match drifts the clouds and every sight line asks about them
	MatchManager.phase_timer = 0.05
	await get_tree().create_timer(1.0).timeout
	await _case("live, 3 host smokes", [["host", here + ahead * 8.0], ["host", here + ahead * 12.0 + side * 4.0], ["host", here + ahead * 12.0 - side * 4.0]])
	print("FXB_DONE")
	get_tree().quit()

func _process(delta: float) -> void:
	if fx != null and not fx.is_processing():
		var t := Time.get_ticks_usec()
		fx._process(delta)
		fx_ms = (Time.get_ticks_usec() - t) / 1000.0

func _first_use(id: String, at: Vector3) -> void:
	var quiet: Array[float] = []
	var worst := 0.0
	var last := Time.get_ticks_usec()
	var pipes := _pipes()
	var call_ms := 0.0
	var fx_worst := 0.0
	for k in 80:
		if k > 60:
			fx_worst = maxf(fx_worst, fx_ms)
		if k == 60:
			pipes = _pipes()
			call_ms = Time.get_ticks_usec()
			if id in ["kite", "stoop", "eyrie"]:
				fx.streak(id, at, "attack")
			else:
				fx.grenade_explode(id, at, 4.8)
			call_ms = (Time.get_ticks_usec() - call_ms) / 1000.0
		await get_tree().process_frame
		var now := Time.get_ticks_usec()
		if k < 60:
			quiet.append((now - last) / 1000.0)
		else:
			worst = maxf(worst, (now - last) / 1000.0)
		last = now
	quiet.sort()
	print("FXB first %-6s frame %.1f ms (usual %.1f, one in twenty %.1f), effects script: call %.2f, worst step %.2f, compiled %d" % [id, worst, quiet[30], quiet[57], call_ms, fx_worst, _pipes() - pipes])
	await get_tree().create_timer(0.3).timeout

func _case(label: String, things: Array) -> void:
	var off := {"fx": [], "step": [], "cpu": [], "gpu": []}
	var on := {"fx": [], "step": [], "cpu": [], "gpu": []}
	var first: Array[float] = []
	var smoke: bool = things[0][0] != "kite" and things[0][0] != "stoop" and things[0][0] != "eyrie"
	var pipes := _pipes()
	for turn in 3:
		fx.clear_all()
		if things[0][0] == "host":
			MatchManager.grenades.clear()
		for k in 6:
			await get_tree().process_frame
		await _window(off)
		var t := Time.get_ticks_usec()
		for th: Array in things:
			if th[0] == "host":
				var g := {"id": 9000 + randi() % 900, "type": "smoke", "owner": MatchManager.local_id, "team": "attack", "pos": th[1] + Vector3(0, 0.3, 0),
					"vel": Vector3.ZERO, "resting": true, "remaining": 0.0, "active": false, "radius": 0.0}
				MatchManager.grenades.append(g)
				MatchManager._detonate_grenade(g)
			elif smoke:
				fx.grenade_explode("smoke", th[1], 4.8)
			else:
				fx.streak(th[0], th[1], "attack")
		var call_ms := (Time.get_ticks_usec() - t) / 1000.0
		var worst := 0.0
		for k in 3:
			await get_tree().process_frame
			await RenderingServer.frame_pre_draw
			worst = maxf(worst, fx_ms)
		first.append(call_ms + worst)
		if smoke:
			for k in 40:
				fx._process(0.05)     # two seconds on: grown, veil settled
		await _window(on)
	fx.clear_all()
	var ever := first[0]
	first.sort()
	var row := "FXB %-20s first ever %.2f, then %.2f, compiled %d |" % [label, ever, first[1], _pipes() - pipes]
	for key: String in ["fx", "step", "cpu", "gpu"]:
		row += " %s %.2f -> %.2f |" % [key, _mid(off[key]), _mid(on[key])]
	print(row)

func _pipes() -> int:
	var n := 0
	for m: int in [Performance.PIPELINE_COMPILATIONS_CANVAS, Performance.PIPELINE_COMPILATIONS_MESH, Performance.PIPELINE_COMPILATIONS_SURFACE,
			Performance.PIPELINE_COMPILATIONS_DRAW, Performance.PIPELINE_COMPILATIONS_SPECIALIZATION]:
		n += int(Performance.get_monitor(m))
	return n

func _window(into: Dictionary) -> void:
	for k in FRAMES:
		await get_tree().process_frame
		await RenderingServer.frame_pre_draw
		into["fx"].append(fx_ms)
		into["step"].append(step_ms)
		into["cpu"].append(RenderingServer.viewport_get_measured_render_time_cpu(rid) + RenderingServer.get_frame_setup_time_cpu())
		into["gpu"].append(RenderingServer.viewport_get_measured_render_time_gpu(rid))

func _mid(a: Array) -> float:
	a.sort()
	return a[a.size() / 2]
