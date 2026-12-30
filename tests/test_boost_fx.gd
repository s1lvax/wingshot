extends "res://tests/match_kit.gd"
## The thrusters: what a boost does to the weapon in the hands, what is heard of it and what others see of it. Small and
## damped at the hip, next to nothing with the sights at the eye, and no sound that outlives the burn, whatever ends it.

const BODY := preload("res://scripts/weapons/view/sets/Body.gd")
const BURST := 0.6          # seconds the thrusters burn in these tests, a full one

# ------------------------------------------------------------------ the weapon

## The boost by itself: a body hanging in the air, burning for BURST and hanging on, less the same body that does not burn.
## Every sixtieth of a second [roll, pitch (degrees), up, back (millimetres)].
func _burn(id: String, ads: float) -> Array:
	var rigs: Array[ViewmodelRig] = []
	for i in 2:
		var rig := ViewmodelRig.new()
		tree.root.add_child(rig)
		rig.debug_rounds = 5
		rig.equip_weapon(id, true)
		rigs.append(rig)
	var rows: Array = []
	for i in roundi((1.5 + BURST + 0.8) / T):
		for r in 2:
			rigs[r]._still = 99.0         # (no idle habits in between)
			rigs[r].update_viewmodel(T, ads, 0.0, false, 0.0, false, r == 0 and i >= 90 and i < 90 + roundi(BURST / T))
		if i >= 90:
			var a: Transform3D = rigs[0]._pivot.transform
			var b: Transform3D = rigs[1]._pivot.transform
			var ea := a.basis.get_euler(EULER_ORDER_YXZ)
			var eb := b.basis.get_euler(EULER_ORDER_YXZ)
			rows.append([rad_to_deg(ea.z - eb.z), rad_to_deg(ea.x - eb.x), (a.origin.y - b.origin.y) * 1000.0, (a.origin.z - b.origin.z) * 1000.0])
	for rig in rigs:
		rig.free()
	return rows

## [lowest, highest] of one column between two moments
func _span(rows: Array, col: int, from: float, to: float) -> Array:
	var v: Array = rows.slice(roundi(from / T), roundi(to / T)).map(func(r: Array) -> float: return r[col])
	return [v.min(), v.max()]

func test_the_weapon_rolls_three_to_four_degrees_as_the_thrusters_light_and_floats_until_they_go_out() -> void:
	for id: String in ["knife", "shrike", "merlin", "peregrine", "harrier"]:
		var rows := _burn(id, 0.0)
		var roll := _span(rows, 0, 0.0, 0.3)
		var pitch := _span(rows, 1, 0.0, 0.3)
		var up := _span(rows, 2, 0.0, 0.3)
		between(roll[1], 3.0, 4.0, id + ": the roll into the shoulder")
		ok(roll[0] > -0.6 and pitch[0] > -1.5 and pitch[1] < 0.6, "%s: nothing swings past it (roll %.2f, pitch %.2f to %.2f)" % [id, roll[0], pitch[0], pitch[1]])
		ok(up[0] > -10.0, "%s: it settles by a centimetre at the most (%.1f mm)" % [id, up[0]])
		var hum := _span(rows, 0, 0.42, BURST)
		between(hum[1] - hum[0], 0.05, 0.25, id + ": the hum of the burn, in degrees")
		var high := _span(rows, 2, 0.42, BURST)
		ok(high[0] > 2.5 and high[1] < 6.0, "%s: it floats a little higher (%.1f to %.1f mm)" % [id, high[0], high[1]])
		ok(_span(rows, 2, BURST, BURST + 0.2)[0] < 0.0, id + ": its weight comes back as they go out")
		var worst := 0.0
		for i in range(1, rows.size()):
			worst = maxf(worst, maxf(absf(rows[i][0] - rows[i - 1][0]), absf(rows[i][1] - rows[i - 1][1])))
		ok(worst < 1.0, "%s: no jerk (%.2f degrees from one picture to the next)" % [id, worst])
		var last: Array = rows[roundi((BURST + 0.4) / T)]
		ok(absf(last[0]) < 0.1 and absf(last[1]) < 0.1 and absf(last[2]) < 0.3 and absf(last[3]) < 0.3, "%s: still again after 0.4 s (%s)" % [id, last])
		note("%-9s roll %.2f, settle %.1f mm, hum %.2f degrees, worst step %.2f" % [id, roll[1], up[0], hum[1] - hum[0], worst])

func test_with_the_sights_at_the_eye_a_boost_moves_next_to_nothing() -> void:
	for id: String in ["shrike", "acor", "peregrine", "harrier"]:
		var rows := _burn(id, 1.0)
		for col in 2:
			var s := _span(rows, col, 0.0, BURST + 0.8)
			ok(s[0] > -0.25 and s[1] < 0.25, "%s: %s %.2f to %.2f degrees" % [id, ["roll", "pitch"][col], s[0], s[1]])
		for col: int in [2, 3]:
			var s := _span(rows, col, 0.0, BURST + 0.8)
			ok(s[0] > -1.0 and s[1] < 1.0, "%s: %s %.2f to %.2f mm" % [id, ["", "", "up", "back"][col], s[0], s[1]])

func test_reduce_motion_leaves_a_smaller_answer_and_no_hum() -> void:
	GameConfig.reduce_motion = true
	var rows := _burn("peregrine", 0.0)
	GameConfig.reduce_motion = false
	between(_span(rows, 0, 0.0, 0.3)[1], 1.0, 2.0, "the roll")
	var hum := _span(rows, 0, 0.45, BURST)
	ok(hum[1] - hum[0] < 0.01, "nothing trembles (%.3f degrees)" % (hum[1] - hum[0]))
	between(_span(rows, 2, 0.45, BURST)[1], 2.5, 5.0, "it still floats, in mm")

func test_what_happens_to_the_body_starts_and_ends_at_nothing_and_a_ledge_is_not_a_boost() -> void:
	for name: String in BODY.JOLTS:
		for k: String in ["x", "y", "z", "p", "t", "r"]:
			var keys: Array = BODY.JOLTS[name].get(k, [[0.0, 0.0]])
			ok(keys[0][1] == 0.0 and keys[-1][1] == 0.0 and keys[-1][0] <= 1.0, "%s, %s: from nothing to nothing within a second" % [name, k])
	var rig := ViewmodelRig.new()
	tree.root.add_child(rig)
	rig.equip_weapon("merlin", true)
	rig._act = "reload"
	rig._over_a_ledge()
	eq(rig._jolts[-1][0], BODY.JOLTS["ledge"], "hands that are busy as the body goes over a ledge")
	rig.free()

# ------------------------------------------------------------------ the sound

var am: Node

## A match with a listener and somebody four metres off whose thrusters have burnt for a third of a second.
func _heard(burner: String = "b") -> Dictionary:
	am = tree.root.get_node("AudioManager")
	_setup("snd", {"buy_time": 0.1}, [["a", "attack"], ["b", "defense"]])
	mm.local_id = "a"
	mm.combatants["a"]["pos"] = Vector3(0, 0, 0)
	mm.combatants["b"]["pos"] = Vector3(4, 2, 0)
	_listen(0.1)
	am.reset_log()
	var c: Dictionary = mm.combatants[burner]
	c["move_state"] = "airborne"
	c["vel"] = Vector3(0, 6, 0)
	c["thrusting"] = true
	_listen(0.35)
	return c

func _listen(seconds: float) -> void:
	for i in roundi(seconds / T):
		am.track(T)

func _over() -> void:
	mm.stop_match()
	am.stop_loops()
	am._tracks.clear()
	mm.local_id = "local"

func _burning() -> Array:
	return am._loops.keys().filter(func(n: String) -> bool: return n.begins_with("thrust:"))

func test_a_burn_is_heard_from_the_valve_to_the_vent() -> void:
	for id: String in ["a", "b"]:
		var c := _heard(id)
		eq([am.fired.get("exo_burst", 0), am.fired.get("exo_thrust_loop", 0), am.fired.get("exo_thrust_stop", 0)], [1, 1, 0], id + ": it lights once and burns")
		eq(_burning(), ["thrust:" + id], id + ": one loop")
		var p: Node = am._loops["thrust:" + id]
		ok(p is AudioStreamPlayer if id == "a" else p is AudioStreamPlayer3D, id + ": your own in your ears, another's where they are")
		var strong: Array = [p.get("volume_db"), p.get("pitch_scale")]
		c["vel"] = Vector3(0, 1, 0)
		_listen(0.2)
		ok(p.get("volume_db") < strong[0] - 1.0 and p.get("pitch_scale") < strong[1] - 0.05, id + ": it follows the climb down")
		c["thrusting"] = false
		var before: float = p.get("volume_db")
		_listen(T)
		eq(am.fired.get("exo_thrust_stop", 0), 1, id + ": the vent as it is let go")
		ok(_burning().size() == 1 and p.get("volume_db") < before, id + ": it fades, it is not cut")
		_listen(0.15)
		eq(_burning(), [], id + ": and is gone")
		_over()

func test_a_tap_lights_it_and_has_no_vent() -> void:
	var c := _heard()
	c["thrusting"] = false
	_listen(0.3)
	am.reset_log()
	c["thrusting"] = true
	_listen(0.05)
	c["thrusting"] = false
	_listen(0.3)
	eq([am.fired.get("exo_burst", 0), am.fired.get("exo_thrust_stop", 0)], [1, 0], "a click, and nothing to let out")
	_over()

func test_nothing_leaves_a_thruster_running() -> void:
	var ends := {
		"death": func(c: Dictionary) -> void: c["alive"] = false,
		"a lost player": func(_c: Dictionary) -> void: mm.combatants.erase("b"),
		"the effects turned off": func(_c: Dictionary) -> void: GameConfig.sfx_volume = 0.0,
		"out of earshot": func(c: Dictionary) -> void: c["pos"] = Vector3(90, 0, 0),
		"the end of the match": func(_c: Dictionary) -> void:
			am._on_match_ended("attack", [])
			mm.combatants["b"]["thrusting"] = false,
		"the match gone": func(_c: Dictionary) -> void:
			mm.stop_match()
			am._process(T),
	}
	var volume: float = GameConfig.sfx_volume
	for why: String in ends:
		var c := _heard()
		eq(_burning().size(), 1, "it burns before " + why)
		(ends[why] as Callable).call(c)
		if mm.active:
			_listen(0.2)
		eq(_burning(), [], "after " + why)
		GameConfig.sfx_volume = volume
		_over()
	# A line that goes dead in the middle of a burn: the last that was told stays true for as long as it takes to notice
	_heard()
	_listen(1.0)
	eq(_burning().size(), 1, "a killcam may draw a burn out")
	_listen(1.5)
	eq(_burning(), [], "but nobody burns for ever")
	am.reset_log()
	_listen(1.0)
	eq(am.fired.get("exo_thrust_loop", 0), 0, "nor lights again by itself")
	_over()

func test_a_round_that_ends_puts_the_thrusters_out() -> void:
	am = tree.root.get_node("AudioManager")
	_setup("snd", {"buy_time": 0.1}, [["a", "attack"], ["b", "defense"]])
	_arena()
	_to_live()
	_place("a", Vector3.ZERO)
	_place("b", Vector3(5, 0, 0))
	mm.local_id = "a"
	_press("b", {"jump": true, "jump_pressed": true})
	_step()
	_press("b", {})
	for i in 15:
		_step()
	_press("b", {"jump": true, "jump_pressed": true})
	for i in 12:
		_step()
		am.track(T)
	ok(mm.combatants["b"]["thrusting"] and _burning() == ["thrust:b"], "burning as the round ends")
	mm._end_round("defense", "Time ran out", 0, "time")
	for i in 20:
		_step()
		am.track(T)
	eq(mm.phase, "round_end", "the round is over")
	eq(_burning(), [], "and so is the burn")
	_over()

func test_the_recordings_are_listed_do_not_clip_and_the_loop_has_no_seam() -> void:
	var listed: Dictionary = JSON.parse_string(FileAccess.get_file_as_string("res://assets/audio/manifest.json"))["events"]
	for e: Array in [["exo_burst", 3, 0.35], ["exo_thrust_loop", 1, 3.0], ["exo_thrust_stop", 1, 0.35]]:
		var entry: Dictionary = listed.get("sfx/" + str(e[0]), {})
		var files: Array = entry.get("files", [])
		eq(files.size(), e[1], str(e[0]) + " in the manifest")
		eq(entry.get("loop", null), e[0] == "exo_thrust_loop", str(e[0]) + ": a loop or not")
		for f: String in files:
			var stream: AudioStreamOggVorbis = load("res://assets/audio/" + f)
			ok(stream != null and stream.get_length() < e[2], f + " is there, and short")
			var most := 0.0
			for v in _mix(stream, false, ceili(stream.get_length() * 44100.0)):
				most = maxf(most, absf(v.x))
			between(most, 0.4, 0.9, f + ": its peak")
	# Three times round in the engine's own mixer: what is over 5 kHz in a click stands far out of what a whisper has there
	var loop: AudioStreamOggVorbis = load("res://assets/audio/sfx/exo_thrust_loop_01.ogg")
	var once := roundi(loop.get_length() * 44100.0)
	var out := _mix(loop, true, once * 3)
	var edge := 0.0
	var usual := 0.0
	for i in range(2, out.size()):
		var bend := absf(out[i].x - 2.0 * out[i - 1].x + out[i - 2].x)
		var far := mini(i % once, once - i % once)
		if i > once / 2 and far < 64:
			edge = maxf(edge, bend)
		elif far > 2000:
			usual = maxf(usual, bend)
	ok(edge > 0.0 and edge < usual, "the seam (%.4f) is lost in the whisper (%.4f)" % [edge, usual])

func _mix(stream: AudioStreamOggVorbis, round_and_round: bool, frames: int) -> PackedVector2Array:
	stream.loop = round_and_round
	var play := stream.instantiate_playback()
	play.start(0.0)
	return play.mix_audio(1.0, frames)

# ------------------------------------------------------------------ what others see

class NoPuffs extends FXPools:
	var asked := 0
	func emit(_kind: int, _pos: Vector3, _vel: Vector3, _color: Color, _size: float) -> void:
		asked += 1
	func burst(_kind: int, count: int, _pos: Vector3, _dir: Vector3, _spread: float, _speed_min: float, _speed_max: float,
			_color: Color, _size_min: float, _size_max: float, _jitter: float = 0.0) -> void:
		asked += count

func test_others_see_two_flames_that_leave_nothing_in_the_air_and_nobody_sees_their_own() -> void:
	var fx := FXManager.new()
	tree.root.add_child(fx)
	fx.pools.free()
	fx.pools = NoPuffs.new()
	fx.add_child(fx.pools)
	var cones: Shader = Avatar.JET_SHADER      # (read off the constant itself, `code` is what it was when this was compiled)
	ok(cones.code == FXManager.JET, "the cones on the pack wear the ion flame")
	Avatar.movie_dt = T      # (a sixtieth of a second for every picture, however fast they come)
	var seen: Array[Avatar] = []
	for own: bool in [false, true]:
		var av := Avatar.create(fx, "jet", "veto", "attack", own)
		av.state.alive = true
		av.state.on_floor = false
		av.position = Vector3(0, 1.0, 0)      # (near the ground, where dust used to rise)
		seen.append(av)
	for thrusting: bool in [true, false]:
		for av in seen:
			av.state.thrusting = thrusting
		for i in 30:
			for av in seen:
				av.apply(av.state)
			await tree.process_frame
		eq(seen[0]._jets.visible, thrusting, "another's flame, thrusters %s" % ("on" if thrusting else "off for half a second"))
		ok(not seen[1]._jets.visible, "never one's own")
	eq((fx.pools as NoPuffs).asked, 0, "no smoke, no dust, no sparks")
	Avatar.movie_dt = -1.0
	fx.free()
