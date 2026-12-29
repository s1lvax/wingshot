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
	# the right click: it leaves the hand on the frame it is in the air
	_press("att", {"ads": true})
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
	_press("att", {})
	_go(0.6)
	_weapon_back(id, id + " back after the throw")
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
