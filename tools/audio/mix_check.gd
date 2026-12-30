extends SceneTree
## Records what the game's mixer puts out for each kind of sound, through the same calls the game makes, so levels can be
## measured next to each other (the run is silent: Dummy driver). tools/audio/mix_check.py runs it and prints the table.
##   godot --headless --audio-driver Dummy --path . -s tools/audio/mix_check.gd -- <out dir> [nolimit: without the limiter and 12 dB down, to see how hard it works]
##     [part=<n>/<of>: every <of>th sound from the <n>th on] [only=<words, comma between>: sounds with one of them in the name]

const GUNS: Array[String] = ["shrike", "merlin", "kestrel", "harrier", "peregrine", "acor", "brecha", "virote", "estalo", "fagulha", "rail"]
## What the hands of a player 5 m away are heard doing, and what else is heard of the newer weapons.
const WORKS: Array[String] = ["acor_lever", "acor_shell", "brecha_pump", "brecha_shell", "virote_crank", "virote_bolt", "estalo_open", "estalo_close",
	"fagulha_cell_out", "fagulha_cell_in", "rail_vent", "bolt", "mag_out", "revolver_reload"]

func _initialize() -> void:
	_run.call_deferred()

func _run() -> void:
	var out: String = OS.get_cmdline_user_args()[0]
	var am: Node = root.get_node("AudioManager")
	var mm: Node = root.get_node("MatchManager")
	var cam := Camera3D.new()
	root.add_child(cam)
	cam.make_current()
	mm.local_id = "me"
	var rec := AudioEffectRecord.new()
	var args := OS.get_cmdline_user_args()
	var bare := "nolimit" in args
	var part := [0, 1]
	var only: PackedStringArray = []
	for a in args:
		if a.begins_with("part="):
			part = [int(a.get_slice("=", 1).get_slice("/", 0)), int(a.get_slice("/", 1))]
		elif a.begins_with("only="):
			only = a.get_slice("=", 1).split(",")
	if bare:
		AudioServer.set_bus_effect_enabled(0, 0, false)
		var down := AudioEffectAmplify.new()
		down.volume_db = -12.0
		AudioServer.add_bus_effect(0, down)
	AudioServer.add_bus_effect(0, rec)
	var shot := func(who: String, gun: String, dist: float) -> void:
		am._on_shot_fired(who, "fagulha" if gun == "rail" else gun, Vector3(0, 0, -dist), Vector3(60, 0, -dist), {"charge": float(gun == "rail"), "silent": gun == "virote"})
	var step := func(dist: float) -> void:
		for i in 4:
			create_timer(0.35 * i).timeout.connect(func() -> void:
				if dist == 0.0: am.play_2d("footstep_concrete")
				else: am.play_3d("footstep_concrete", Vector3(0, 0, -dist), am.FOE_FEET, 28.0))
	var cases := {}
	for g in GUNS:
		cases["own " + g] = shot.bind("me", g, 0.0)
	for g in GUNS:
		cases["enemy %s 12 m" % g] = shot.bind("foe", g, 12.0)
	for d: float in [40.0, 100.0]:
		cases["enemy merlin %d m" % int(d)] = shot.bind("foe", "merlin", d)
		cases["enemy harrier %d m" % int(d)] = shot.bind("foe", "harrier", d)
	for g: String in ["shrike", "peregrine", "acor", "brecha", "estalo", "fagulha", "rail"]:
		cases["enemy %s 100 m" % g] = shot.bind("foe", g, 100.0)
	for w in WORKS:
		cases[w + " 5 m"] = func() -> void: am.play_3d(w, Vector3(0, 0, -5), 0.0, 22.0)
	cases["bolt sticks 12 m"] = func() -> void: am.play_3d("bolt_stick", Vector3(0, 0, -12), 0.0, 40.0)
	cases["bullet hits 12 m"] = func() -> void: am.play_3d("impact", Vector3(0, 0, -12), 0.0, 45.0)
	cases["own coils to full"] = func() -> void:
		for i in 60: # as the game does it: louder and higher as they fill, then held
			create_timer(i / 60.0).timeout.connect(func() -> void:
				var charge := minf(1.0, i / 33.0)
				am.loop("charge:me", "coil_charge", true, lerpf(-10.0, 0.0, charge), null, lerpf(0.8, 2.0, charge)))
	cases["announcer"] = func() -> void: am.play_announcer("match_start", true)
	cases["own steps"] = step.bind(0.0)
	cases["enemy steps 6 m"] = step.bind(6.0)
	cases["enemy steps 15 m"] = step.bind(15.0)
	cases["birds take off 12 m"] = func() -> void: am.play_3d("birds_flush", Vector3(0, 0, -12), 0.0, 70.0)
	cases["own exo kick"] = func() -> void: am.play_2d("exo_burst")
	cases["own exo jet"] = func() -> void: am.loop("jet", "thrust", true)
	cases["own wall-run"] = func() -> void: am.loop("servo", "exo_servo_loop", true)
	cases["hit marker"] = func() -> void: am.play_2d("hit")
	cases["bomb beep 10 m"] = func() -> void: am.play_3d("bomb_beep", Vector3(0, 0, -10), -2.0, 70.0)
	cases["mix: jet, announcer, own harrier at 1.2 s"] = func() -> void:
		am.loop("jet", "thrust", true)
		am.play_announcer("match_start", true)
		create_timer(1.2).timeout.connect(shot.bind("me", "harrier", 0.0))
	cases["mix: the same without the shot"] = func() -> void:
		am.loop("jet", "thrust", true)
		am.play_announcer("match_start", true)
	var i := -1
	for name: String in cases:
		if bare and not "harrier" in name and not "peregrine" in name and not "brecha" in name and not "rail" in name:
			continue
		if not only.is_empty() and not Array(only).any(func(w: String) -> bool: return w in name):
			continue
		i += 1
		if i % int(part[1]) != int(part[0]):
			continue
		seed(7) # the same takes every run
		am._last_take.clear()
		rec.set_recording_active(true)
		await create_timer(0.1).timeout
		(cases[name] as Callable).call()
		await create_timer(2.6).timeout
		rec.set_recording_active(false)
		rec.get_recording().save_to_wav("%s/%s.wav" % [out, name.replace(":", "").replace(",", "").replace(" ", "_")])
		am.stop_loops()
		am.stop_announcer()
		await create_timer(0.9).timeout
	quit()
