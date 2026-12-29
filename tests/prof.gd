extends SceneTree
func _initialize() -> void:
	_go.call_deferred()
func _go() -> void:
	var mm: Node = root.get_node("MatchManager")
	mm.auto_tick = false
	mm.dedicated = true
	mm.start_match("ffa", "ribeira", {"fill_bots": true, "ffa_kills": 9999})
	for i in 600:
		mm.step(1.0 / 60.0)
	var ids: Array = mm.combatants.keys()
	var t0 := Time.get_ticks_usec()
	var n := 0
	for rep in 200:
		for id: String in ids:
			var c: Dictionary = mm.combatants[id]
			if c["alive"]:
				mm._priv[id]["brain"].compute(mm, c, mm.get_body(id), 1.0 / 60.0, false)
				n += 1
	var brain_us := float(Time.get_ticks_usec() - t0) / n
	t0 = Time.get_ticks_usec()
	var inp := MoveInput.new()
	inp.forward = 1.0
	for rep in 200:
		for id: String in ids:
			MoveSim.step(mm.get_body(id), inp, mm.map, 1.0, false)
	var move_us := float(Time.get_ticks_usec() - t0) / (200 * ids.size())
	t0 = Time.get_ticks_usec()
	for rep in 200:
		mm.step(1.0 / 60.0)
	var step_us := float(Time.get_ticks_usec() - t0) / 200
	t0 = Time.get_ticks_usec()
	for rep in 2000:
		mm.build_snapshot()
	var snap_us := float(Time.get_ticks_usec() - t0) / 2000
	var eye := Vector3(0, 1.6, 40)
	t0 = Time.get_ticks_usec()
	for rep in 20000:
		mm.map.raycast(eye, Vector3(0.3, 0.0, -0.95).normalized(), 60.0)
	var ray_us := float(Time.get_ticks_usec() - t0) / 20000
	t0 = Time.get_ticks_usec()
	for rep in 200:
		for id: String in ids:
			var c: Dictionary = mm.combatants[id]
			if c["alive"]:
				mm._step_player(id, c, mm.get_body(id), mm._priv[id], inp, 1.0 / 60.0, false, true)
	print("PROF step_player %.1f us" % (float(Time.get_ticks_usec() - t0) / (200 * ids.size())))
	t0 = Time.get_ticks_usec()
	for rep in 200:
		for id: String in ids:
			mm._record_history(mm.combatants[id], mm._priv[id])
	print("PROF history %.1f us" % (float(Time.get_ticks_usec() - t0) / (200 * ids.size())))
	t0 = Time.get_ticks_usec()
	for rep in 200:
		mm._step_grenades(1.0 / 60.0)
		mm._update_phase(1.0 / 60.0)
	print("PROF grenades+phase %.1f us" % (float(Time.get_ticks_usec() - t0) / 200))
	var b0: Object = mm._priv[ids[0]]["brain"]
	t0 = Time.get_ticks_usec()
	for rep in 300:
		b0._scan(mm, mm.combatants[ids[0]], eye, {"fov": 1.1})
	print("PROF scan %.1f us" % (float(Time.get_ticks_usec() - t0) / 300))
	t0 = Time.get_ticks_usec()
	for rep in 300:
		mm._pick_ffa_spawn(ids[0])
	print("PROF ffa spawn pick %.1f us" % (float(Time.get_ticks_usec() - t0) / 300))
	t0 = Time.get_ticks_usec()
	for rep in 100:
		b0._build_path(mm.map, mm.combatants[ids[0]]["pos"], Vector3(30, 3.2, -25), [], {})
	print("PROF build path %.1f us" % (float(Time.get_ticks_usec() - t0) / 100))
	print("PROF brain %.1f us, move %.1f us, whole step (15 bots) %.0f us, snapshot %.1f us, long ray %.1f us" % [brain_us, move_us, step_us, snap_us, ray_us])
	quit()
