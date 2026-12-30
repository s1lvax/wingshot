extends "res://tests/match_kit.gd"
## The hands follow the match: keys go into the match, the real player controller passes them to the weapon view.

const HUMANS := [["att", "attack"], ["def", "defend"]]

var pc: PlayerController
var rig: ViewmodelRig

func _begin(slot: String) -> Dictionary:
	_setup("snd", {}, HUMANS)
	_arena()
	mm.local_id = "att"
	var c: Dictionary = mm.combatants["att"]
	c["money"] = 9000
	for n: String in ["flash", "flash", "smoke", "molly"]:
		mm.try_buy("att", n)
	c["flashes"] = 2
	c["smokes"] = 1
	c[mm.NADE_KEYS["molly"]] = 1
	_to_live()
	_place("att", Vector3(0, 0, 40))
	_place("def", Vector3(60, 0, -60))
	pc = PlayerController.new()
	tree.root.add_child(pc)
	rig = pc.viewmodel
	if slot != "secondary":
		_press("att", {"select_slot": slot})
	_go(1.5)
	return c

func _end() -> void:
	mm.throw_started.disconnect(pc._on_throw_started)
	mm.local_input_provider = Callable()
	mm.local_id = ""
	pc.free()
	mm.stop_match()

func _go(seconds: float) -> void:
	for i in roundi(seconds / T):
		_step()
		var c: Dictionary = mm.combatants["att"]
		pc.active_slot = c["active_slot"]                    # what the controller copies before it draws
		pc.primary_weapon = c["primary_weapon"]
		pc.secondary_weapon = c["secondary_weapon"]
		pc._drive_viewmodel(c, db.get_spec(mm.get_active_weapon(c)), T, 0.0, true)

func _key(keys: Dictionary, seconds: float) -> void:
	_press("att", keys)
	_go(seconds)

func _in_hand(type: String, what: String) -> void:
	if not ok(is_instance_valid(rig._nade) and rig._nade.visible, what + ": the %s shows" % type):
		return
	ok(not rig._model.visible, what + ": the weapon is away")
	var hand: Transform3D = rig._right.transform * Transform3D(Basis.IDENTITY, HandRig.PALM)
	ok(rig._nade.position.distance_to(hand.origin) < 0.12, what + ": it is at the palm (%.3f m)" % rig._nade.position.distance_to(hand.origin))
	var eye: Transform3D = rig._pivot.transform * rig._nade.transform
	ok(eye.basis.y.y > 0.75, what + ": its top is up (%.2f)" % eye.basis.y.y)
	ok(eye.origin.x > 0.05 and eye.origin.y < -0.05 and eye.origin.z < -0.2, what + ": low on the right (%s)" % str(eye.origin))
	ok(rig._nade.get_child_count() > 0 and rig.throw_hold, what + ": held")

func _weapon_back(id: String, what: String) -> void:
	eq([rig.current_weapon_id, rig._model.visible, is_instance_valid(rig._nade) and not rig._nade.is_queued_for_deletion(), rig._knife.owns_hands, rig.throw_hold],
		[id, true, false, id == "knife", false], what)

func _round_trip(slot: String, id: String) -> void:
	var c := _begin(slot)
	_weapon_back(id, id + " out")
	_key({"throw_grenade": "flash"}, 0.4)
	_in_hand("flash", id + ", flash picked")
	_key({"throw_grenade": "smoke"}, 0.4)
	_in_hand("smoke", id + ", straight on to the smoke")
	ok(rig._nade.scene_file_path.contains("smoke"), "it is the smoke that shows: " + rig._nade.scene_file_path)
	# Q: back to the flash (the last thing held), then a weapon key
	_key({"select_slot": slot}, 0.1)
	_weapon_back(id, id + ", its key puts the smoke away")
	eq(rig._knife.move if id == "knife" else rig._act, "draw", id + " is drawn again")
	_go(1.0)
	_key({"throw_grenade": "flash"}, 0.4)
	_key({"select_slot": "last"}, 0.1)
	_weapon_back(id, "Q from the flash back to the " + id)
	eq(rig._knife.move if id == "knife" else rig._act, "draw", id + " is drawn again after Q")
	_go(1.0)
	_key({"select_slot": "last"}, 0.4)
	_in_hand("flash", "Q again: the flash")
	# the right click does nothing
	_key({"ads": true}, 0.4)
	_in_hand("flash", id + ", the right button down")
	eq([mm.grenades.size(), c["flashes"], c["nade"]], [0, 2, "flash"], "nothing thrown, nothing spent")
	_key({}, 0.1)
	# hold left click: grenade winds back and stays in hand until release
	var shots := [0]
	var on_shot := func(_id: String, _w: String, _f: Vector3, _t: Vector3, _i: Dictionary) -> void: shots[0] += 1
	mm.shot_fired.connect(on_shot)
	_press("att", {"fire": true, "fire_pressed": true})
	_go(0.15)
	eq([c["nade"], mm.grenades.size(), c["flashes"]], ["flash", 0, 2], id + ", holding button keeps flash in hand")
	ok(float(c["nade_wind"]) > 0.5, id + ", holding winds throw back")
	ok(is_instance_valid(rig._nade) and rig._nade.visible and not rig._model.visible and rig.throw_hold and rig.throw_wind > 0.5, id + ", cocked throw still held in hand")
	# releasing left click throws it on the exact frame it leaves the hand
	_press("att", {})
	var gone := -1
	var flying := -1
	for i in 60:
		_go(T)
		if gone < 0 and not (is_instance_valid(rig._nade) and rig._nade.visible):
			gone = i
		if flying < 0 and mm.grenades.size() > 0:
			flying = i
	ok(gone > 0 and absi(gone - flying) <= 1, "%s: out of the hand at step %d, in the air at step %d" % [id, gone, flying])
	eq(c["flashes"], 1, "one flash spent")
	eq(shots[0], 0, "and releasing did not fire a shot")
	_go(0.6)
	_weapon_back(id, id + " back after the throw")
	_key({"fire": true, "fire_pressed": true}, 0.1)
	eq(shots[0], 1, "the next click is the %s's again" % id)
	mm.shot_fired.disconnect(on_shot)
	_end()

func test_throw_and_quick_switch_with_the_knife_out() -> void:
	_round_trip("melee", "knife")

func test_throw_and_quick_switch_with_the_revolver_out() -> void:
	_begin("secondary")
	var id: String = rig.current_weapon_id
	_end()
	_round_trip("secondary", id)

func test_a_throwable_picked_while_the_hands_are_busy_still_shows() -> void:
	for act: String in ["shot", "reload", "inspect"]:
		_begin("secondary")
		rig._start_action(act, 1.2)
		_go(0.1)
		_key({"throw_grenade": "molly"}, 0.4)
		_in_hand("molly", "during " + act)
		_end()

## A held throwable moves with the body like the weapons do, and never slips in the glove while it does.
func test_a_held_throwable_moves_with_the_body() -> void:
	_begin("secondary")
	_key({"throw_grenade": "molly"}, 0.6)
	var ref := _nade_to_wrist()
	var slip := 0.0
	var seen := {}
	for how: Array in [["standing", 0.0, 0.0, 1.0], ["walking", 4.5, 0.0, 1.0], ["sprinting", 7.5, 1.0, 1.0], ["landing", 0.0, 0.0, 0.15]]:
		if how[0] == "landing":
			for i in 40:
				rig.update_viewmodel(T, 0.0, 0.0, false, 0.0, false, false)
		var box := AABB()
		rig.game_sprinting = int(how[2])
		for i in 120:
			rig.update_viewmodel(T, 0.0, how[1], true, 0.0, false, false)
			var at := (rig._pivot.transform * rig._nade.transform).origin
			if i == 0 or (i == 60 and how[0] != "landing"):
				box = AABB(at, Vector3.ZERO)                      # (the first half second is the change of pace itself)
			box = box.expand(at)
			slip = maxf(slip, _nade_to_wrist().origin.distance_to(ref.origin))
		seen[how[0]] = box.size.length() * 100.0
	note("the bottle travels: %.1f cm standing, %.1f walking, %.1f sprinting, %.1f on landing; slips %.2f mm" % [seen["standing"], seen["walking"], seen["sprinting"], seen["landing"], slip * 1000.0])
	ok(seen["walking"] > 0.6 and seen["walking"] > seen["standing"] * 1.3, "walking sways it")
	ok(seen["sprinting"] > seen["walking"] * 1.8, "sprinting swings it further")
	ok(seen["landing"] > 2.0, "landing drops it")
	ok(seen["sprinting"] < 14.0 and seen["landing"] < 14.0, "but it stays in the picture")
	ok(slip < 0.0005, "it does not slip in the glove (%.2f mm)" % (slip * 1000.0))
	_end()

func _nade_to_wrist() -> Transform3D:
	var arm := rig._right
	return (arm.transform * arm.skeleton.get_bone_global_pose(arm._bone["wrist"])).affine_inverse() * rig._nade.transform

## The bottle's rag burns while it is held and goes dark with it the moment it leaves.
func test_the_rag_burns_until_the_bottle_leaves() -> void:
	_begin("secondary")
	_key({"throw_grenade": "smoke"}, 0.4)
	ok(rig._nade.find_child("RagFlame", true, false) == null, "a smoke has no flame")
	_key({"throw_grenade": "molly"}, 0.6)
	var flame := rig._nade.find_child("RagFlame", true, false) as Node3D
	var glow := rig._nade.find_child("RagGlow", true, false) as OmniLight3D
	if ok(flame != null and glow != null, "the rag is lit"):
		ok(flame.is_visible_in_tree() and glow.light_energy > 0.1 and not glow.shadow_enabled, "it burns, and casts no shadows")
		rig.release_throw(false)
		var gone := false
		for i in 40:
			_go(T)
			if not (is_instance_valid(rig._nade) and rig._nade.visible):
				gone = not is_instance_valid(flame) or not flame.is_visible_in_tree()
				break
		ok(gone, "gone in the same frame as the bottle")
	_end()

func _part(name: String) -> Node3D:
	return rig._nade.get_node_or_null(name) as Node3D if is_instance_valid(rig._nade) else null

func _shown(name: String) -> bool:
	return _part(name) != null and _part(name).visible

const JUMP := 0.19 # metres in a sixtieth of a second: the throw's own arm comes to 0.176, a missing blend to half a metre and more

## Steps on and says how far the free hand went in the quickest of the steps: a hand that jumps is a blend that is missing.
func _quickest(seconds: float, step: Callable) -> float:
	var most := 0.0
	for i in roundi(seconds / T):
		var was: Vector3 = (rig._seen["L"][0] as Transform3D).origin
		step.call()
		most = maxf(most, (rig._seen["L"][0] as Transform3D).origin.distance_to(was))
	return most

## Pin, spoon, lighter, rag: each throwable is made ready in its own way, in no more time than its throw takes.
func test_each_throwable_is_made_ready_in_its_own_way() -> void:
	var keep: bool = GameConfig.reduce_motion
	for still: bool in [false, true]:
		GameConfig.reduce_motion = still
		var ways := {}
		for type: String in ["flash", "smoke", "molly"]:
			_begin("secondary")
			_key({"throw_grenade": type}, T)
			var what := type + (", reduced motion" if still else "")
			var clip: Dictionary = rig._clip
			var how: Dictionary = clip["prime"]
			ok(float(clip["dur"]) <= 0.66 and float(clip["mix"]) >= 0.10, what + ": as short as ever, and eased into")
			ok(float(how["L"][-1][0]) <= 0.66 and float(how["do"][-1][0]) <= 0.66, what + ": ready in 0.66 s")
			var way: Array[String] = []
			var seen := {}
			var watch := func() -> void:
				_go(T)
				if way.is_empty() or way[-1] != rig._hand_l["b"]:
					way.append(rig._hand_l["b"])
				for part: String in ["pin", "spoon", "lighter", "lighter/Flame", "RagFlame"]:
					if _shown(part):
						seen[part] = true
			var most := _quickest(0.68, watch)
			between(most, 0.01, JUMP, what + ": the free hand moves, and never jumps (m in a step)")
			ways[str(way)] = type
			eq([rig._prime_did, rig._priming], [(how["do"] as Array).size(), true], what + ": all of it done")
			if type == "molly":
				eq([seen.has("lighter"), seen.has("lighter/Flame"), seen.has("RagFlame"), _shown("lighter"), _shown("RagFlame")],
					[true, true, true, false, true], what + ": a lighter is struck and put away, and the rag burns on")
				ok(_part("fuel") != null, what + ": the fuel is a thing of its own")
			else:
				eq([seen.has("pin"), _shown("pin"), _shown("spoon")], [true, false, true], what + ": the pin is out, the spoon is held down")
			eq(rig._hand_l["b"], "l_brace" if type == "smoke" else "l_away", what + (": the free hand under it" if type == "smoke" else ": one hand is enough"))
			_end()
		eq(ways.size(), 3, "three ways of doing it: " + str(ways))
	GameConfig.reduce_motion = keep

## What decides which shader a thing is drawn with: its mesh (for the vertex layout) and what it is painted with.
func _look(n: GeometryInstance3D) -> Array:
	return [(n as MultiMeshInstance3D).multimesh.mesh.surface_get_material(0)] if n is MultiMeshInstance3D else [n.get("mesh"), n.material_override]

## All that a throwable shows in the hands was drawn once while the match loaded: the first one picked waits for no shader.
func test_what_the_hands_show_was_warmed_up() -> void:
	_begin("secondary")
	rig.warm_up()
	var speck := rig._vm_cam.get_child(-1) as Node3D
	var warm: Array[Array] = []
	for n: GeometryInstance3D in speck.find_children("*", "GeometryInstance3D", true, false):
		warm.append(_look(n))
		eq(n.layers, ViewmodelRig.LAYER, "the hands' own lens sees it")
	var shown := {}
	for type: String in ["flash", "smoke", "molly"]:
		_key({"throw_grenade": type}, T)
		for i in 42:
			_go(T)
			for n: GeometryInstance3D in rig._nade.find_children("*", "GeometryInstance3D", true, false) + [rig._fx._sparks]:
				shown["%s, %s" % [type, n.name]] = _look(n)
	for what: String in shown:
		ok(shown[what] in warm, what + ": was drawn before")
	ok(shown.size() > 10, "all of them: " + ", ".join(shown.keys()))
	for file: String in ["flash", "flash_lod1", "flash_lod2", "smoke", "smoke_lod1", "smoke_lod2", "molly", "molly_lod1", "molly_lod2", "lighter"]:
		for mesh: ArrayMesh in [ThrowableVisual.whole(file)] + ThrowableVisual.pieces(file.get_slice("_", 0), file).values():
			for s in mesh.get_surface_count():
				ok(mesh.surface_get_format(s) & Mesh.ARRAY_FLAG_COMPRESS_ATTRIBUTES != 0, file + ": its corners are packed as the guns' are, or it would need pipelines of its own")
	await tree.process_frame
	ok(not is_instance_valid(speck) or speck.is_queued_for_deletion(), "and that is gone a frame later")
	_end()

## A throw, a wind-up, a run and a weapon key all have the free hand at once; what was not done yet is done as it leaves.
func test_the_free_hand_leaves_its_work_at_once() -> void:
	for type: String in ["flash", "smoke", "molly"]:
		for early: float in [0.10, 0.25, 0.36]:
			_begin("secondary")
			_key({"throw_grenade": type}, early)
			var what := "%s after %.2f s" % [type, early]
			ok(rig._priming, what + ": at work")
			_press("att", {"fire": true, "fire_pressed": true})
			var most := _quickest(T, _go.bind(T))
			ok(not rig._priming, what + ", clicked: the hand is off it in one step")
			eq([_shown("pin"), _shown("lighter"), _shown("spoon"), _shown("RagFlame")], [false, false, type != "molly", type == "molly"], what + ", clicked: ready to go")
			_press("att", {})
			var steps := 1
			while mm.grenades.is_empty() and steps < 60:
				most = maxf(most, _quickest(T, _go.bind(T)))
				steps += 1
			between(steps * T, 0.199, 0.217, what + ": it is let go of 0.20 s after the click, as ever")
			ok(most < JUMP, what + ": the free hand does not jump (%.3f m)" % most)
			_go(T)
			ok(not rig._nade.visible and not _shown("spoon"), what + ": gone from the hand, spoon and all")
			_end()
		_begin("secondary")
		_key({"throw_grenade": type}, 0.12)
		var run := func(fast: float) -> void:
			rig.game_sprinting = 1 if fast > 0.0 else 0
			rig.update_viewmodel(T, 0.0, fast, true, 0.0, false, false)
		run.call(7.5)
		ok(not rig._priming, type + ", running: the hand is off it")
		ok(_quickest(0.4, run.bind(7.5)) < JUMP, type + ", running: without a jump")
		ok(rig._nade.visible and rig.throw_hold, type + ", running: still in the hand")
		run.call(0.0)
		for i in 60:
			run.call(0.0)
		eq([rig._priming, rig._prime_did], [true, (rig._clip["prime"]["do"] as Array).size()], type + ", standing again: it is made ready after all")
		_end()
		_begin("secondary")
		var id: String = rig.current_weapon_id
		_key({"throw_grenade": type}, 0.25)
		_key({"select_slot": "secondary"}, T)
		_weapon_back(id, type + ", its hand half way: the weapon key")
		_end()

## The fuel stays level however the bottle is held, slops when it is jerked, and is never thrown out of the glass.
func test_the_fuel_slops() -> void:
	_begin("secondary")
	_key({"throw_grenade": "molly"}, T)
	var most := 0.0
	var tilt := func() -> Vector2: return ThrowableVisual.fuel_material().get_shader_parameter("tilt")
	for i in 60:
		_go(T)
		most = maxf(most, (tilt.call() as Vector2).length())
	between(most, 0.10, float(UtilityTunables.SLOSH["most"]) + 0.001, "it slops as the bottle comes up")
	_go(3.0)
	var up: Vector3 = rig._nade.global_basis.inverse() * Vector3.UP
	var level: Vector2 = tilt.call()
	ok(level.distance_to(Vector2(-up.x, -up.z) / up.y) < 0.03, "and comes to lie level: %s" % level)
	rig.update_viewmodel(0.0, 0.0, 0.0, true, 0.0, false, false)
	ok((tilt.call() as Vector2).is_finite(), "also when time stands still")
	_end()

## The line of the throw is there while its player has a throwable to aim, and at no other time.
func test_the_arc_shows_only_while_a_throwable_is_in_the_hand() -> void:
	var c := _begin("secondary")
	c["mollies"] = 1
	var arc: MeshInstance3D = pc._arc
	var shows := func() -> bool:
		pc._process(T)
		return arc.is_visible_in_tree()
	ok(not shows.call(), "a revolver in the hand: no line")
	eq([arc.global_transform, arc.layers, arc.cast_shadow], [Transform3D.IDENTITY, 1, GeometryInstance3D.SHADOW_CASTING_SETTING_OFF], "in the world, with no shadow")
	var keep: bool = GameConfig.reduce_motion
	for still: bool in [false, true]:
		GameConfig.reduce_motion = still
		for type: String in ["flash", "smoke", "molly"]:
			_key({"throw_grenade": type, "yaw": 0.6, "pitch": 0.1}, 0.1)
			pc.yaw = 0.6 # (the mouse; nothing else turns it here)
			pc.pitch = 0.1
			var what := type + (", reduced motion" if still else "")
			if not ok(shows.call(), what + ": the line shows"):
				continue
			var at: float = pc._arc._march
			pc._process(T)
			eq(pc._arc._march != at, not still, what + ": its dashes move, or stand still")
			var flight: Dictionary = mm.predict_throw("att", type, 0.6, 0.1)
			var box := arc.get_aabb()
			ok(box.grow(0.01).has_point(flight["end_pos"]) and box.grow(0.30).has_point(flight["points"][0]), what + ": from the hand to where it ends")
			eq(arc.mesh.get_surface_count(), 1 + flight["bounces"].size() + (2 if type != "flash" else 1), what + ": the line, a mark for each bounce, the end and its reach")
	GameConfig.reduce_motion = keep
	_key({"ads": true}, 0.2)
	ok(shows.call(), "the right button changes nothing")
	_key({"select_slot": "secondary"}, T)
	ok(not shows.call(), "put away: gone at once")
	_key({"throw_grenade": "flash"}, 0.1)
	ok(shows.call(), "in the hand again")
	_key({"fire": true, "fire_pressed": true}, T)
	eq([shows.call(), mm.grenades.size()], [true, 0], "held: line stays visible while winding")
	_key({}, T)
	eq([shows.call(), mm.grenades.size()], [false, 0], "released: gone before it has left the hand")
	_key({}, 1.0)
	var smoke := func() -> bool:
		_key({"throw_grenade": "smoke"}, 0.1)
		return shows.call()
	ok(smoke.call(), "a smoke in the hand")
	mm.outro["step"] = "result"
	ok(not shows.call(), "nobody plays any more: no line")
	mm.outro["step"] = ""
	ok(shows.call(), "(and it was only that)")
	mm.combatants["att"]["alive"] = false
	ok(not shows.call(), "dead: none")
	mm.combatants["att"]["alive"] = true
	ok(shows.call(), "(and it was only that)")
	mm.active = false
	ok(not shows.call(), "the match is over: none")
	mm.active = true
	_end()

func test_the_knife_strikes_right_after_a_throw() -> void:
	_begin("melee")
	rig.trigger_throw("flash")
	_go(0.35)
	rig.trigger_shot()
	_go(0.05)
	_weapon_back("knife", "a slash cuts the end of the throw")
	ok(rig._knife.move.begins_with("light"), "and it is a slash: " + rig._knife.move)
	_end()

func test_the_knife_closes_on_its_own_shape_after_other_weapons() -> void:
	_begin("melee")
	var first: PackedFloat32Array = rig._knife._grasp_fwd.duplicate()
	for id: String in ["shrike", "merlin", "knife"]:
		rig.equip_weapon(id)
		_go(0.1)
	eq(rig._knife._grasp_fwd, first, "same grip after going through two other weapons")
	_end()

## Where an arm's open far end is now, in the space of the weapon view.
func _sleeve_end(arm: HandRig) -> Vector3:
	var sk := arm.skeleton
	var bone: int = arm._bone["forearm"]
	var rest := arm.forearm_point(float(HandRig.rig()["armLength"]))
	return rig._pivot.transform * arm.transform * (sk.get_bone_global_pose(bone) * sk.get_bone_global_rest(bone).affine_inverse() * rest)

## The arm's far end (the open sleeve) must never come into the picture when a weapon is lifted.
func test_the_sleeve_end_stays_off_screen() -> void:
	_begin("secondary")
	var long := float(HandRig.rig()["armLength"])
	ok(long > 0.40, "a long sleeve: %.2f m" % long)
	for id: String in ["shrike", "merlin", "kestrel", "peregrine", "harrier"]:
		rig.equip_weapon(id)
		var half := tan(deg_to_rad(float(WeaponDB.get_view(id).get("fov", 68.0))) * 0.5)
		var worst := 9.0
		for f in 150:
			if f == 90 or f == 105:
				rig.aim_punch(2.5, Vector2(0.4, 1.0))
			rig.update_viewmodel(T, 0.0, 0.0, true, 0.0, false, false)
			for arm: HandRig in [rig._left, rig._right]:
				var end := _sleeve_end(arm)
				# below the bottom edge by the sleeve's own radius, or behind the eye
				worst = minf(worst, 9.0 if end.z > -0.02 else (-end.y - 0.055) / -end.z / half)
		ok(worst > 1.0, "%s: the end comes to %.2f of the way to the bottom edge" % [id, worst])
	_end()

func test_the_vapour_follows_whoever_is_watched() -> void:
	_begin("primary")
	ok(rig._draws_vapour("att", "harrier", {}), "my own shot")
	ok(not rig._draws_vapour("def", "harrier", {}), "not another player's")
	ok(not rig._draws_vapour("att", "harrier", {"replay": true}), "not a recorded shot seen from outside")
	ok(not rig._draws_vapour("att", "peregrine", {}), "only the Tormenta")
	mm.watched_id = "def"
	ok(rig._draws_vapour("def", "harrier", {"replay": true}), "the killcam: the killer's recorded shot")
	ok(not rig._draws_vapour("att", "harrier", {"replay": true}), "and not the victim's")
	mm.watched_id = ""
	_end()

func test_defuse_shows_equipped_butterfly_knife() -> void:
	for row: Array in [["primary", "butterfly"], ["melee", "butterfly"], ["melee", "knife"]]:
		var c := _begin(row[0])
		c["melee"] = row[1]
		pc.melee_weapon = row[1]
		c["team"] = "defense"
		mm.phase = "bomb_planted"
		mm.bomb = {"status": "planted", "pos": c["pos"], "carrier_id": "", "site": "A", "fuse": 30.0, "fuse_total": 40.0, "defuse_progress": 0.0, "defuser_id": ""}
		_key({"interact": true}, 0.25)
		ok(rig._work != null and rig._work._knife != null, "%s/%s: defuse spawns a knife" % row)
		if rig._work != null:
			eq(rig._work._knife_id, row[1], "%s/%s: defuse uses the equipped knife" % row)
			ok(rig._work._knife.visible, "%s/%s: defuse knife is visible" % row)
			if row[0] == "melee":
				ok(not rig._model.visible, "%s/%s: held knife model hides during defuse" % row)
		# Interrupting defuse via another action or respawn leaves zero orphaned BombWork nodes
		rig._start_action("draw", 0.3)
		eq(rig._work, null, "%s/%s: new action clears BombWork" % row)
		eq(rig.get_children().filter(func(ch: Node) -> bool: return ch is BombWork).size(), 0, "%s/%s: no orphaned BombWork after action" % row)
		_key({"interact": true}, 0.25)
		ok(rig._work != null, "%s/%s: defuse restarts cleanly" % row)
		_press("att", {})
		mm.combatants["att"]["defusing"] = 0.0
		pc._on_spawned("att")
		_go(0.05)
		eq(rig._work, null, "%s/%s: spawn clears BombWork" % row)
		eq(rig.get_children().filter(func(ch: Node) -> bool: return ch is BombWork).size(), 0, "%s/%s: no orphaned BombWork after spawn" % row)
		_key({}, 0.1)
		_end()

func test_empty_mag_does_not_auto_reload_while_holding_or_throwing_a_grenade() -> void:
	var c := _begin("secondary")
	c["ammo"] = 0
	c["reserve"] = 12
	_go(0.1)
	ok(c["reloading"], "empty magazine starts reloading")
	_key({"throw_grenade": "smoke"}, 0.4)
	eq([c["nade"], c["reloading"]], ["smoke", false], "picking smoke stops reload and keeps it stopped")
	_in_hand("smoke", "empty mag smoke picked")
	_key({"reload": true}, 0.2)
	eq([c["nade"], c["reloading"]], ["smoke", false], "manual reload ignored while holding smoke")
	_in_hand("smoke", "still holding smoke after reload press")
	_press("att", {"fire": true, "fire_pressed": true})
	_go(0.1)
	eq([c["nade"], c["reloading"]], ["smoke", false], "holding smoke does not throw or reload")
	_press("att", {})
	for i in 5:
		_go(T)
		eq(c["reloading"], false, "no reload while throw is in flight (step %d)" % i)
	_go(0.3)
	ok(c["reloading"], "empty magazine resumes reloading once smoke is thrown")
	_end()
