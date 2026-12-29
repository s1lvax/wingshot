extends "res://tests/kit.gd"

const STEP := 1.0 / 120.0
const BUTTERFLY := preload("res://scripts/weapons/view/sets/Butterfly.gd")

func test_pins_match_across_finishes_and_distance() -> void:
	for finish: String in ["carbon", "gilt", "ember"]:
		for suffix: String in ["", "_lod", "_far"]:
			var path := "res://assets/models/weapons/butterfly_%s%s.glb" % [finish, suffix]
			var knife := (load(path) as PackedScene).instantiate()
			for part: String in ["blade", "handle_safe", "handle_bite"]:
				var n := knife.find_child(part, true, false) as MeshInstance3D
				if ok(n != null, path + " has " + part):
					var pin := ButterflyMoves.BITE if part == "handle_bite" else ButterflyMoves.SAFE
					ok(n.position.distance_to(pin) < .00001, part + " pivot at pin")
			knife.free()

func test_knife_moves_and_sprint() -> void:
	var rig := ViewmodelRig.new()
	tree.root.add_child(rig)
	rig.debug_freeze = true
	rig.equip_weapon("butterfly", true)
	# Exercise the integration contract even before the gameplay branch registers this melee slot.
	rig._view = BUTTERFLY.VIEW
	rig._kind = "knife"
	var moves := ButterflyMoves.new()
	rig._knife = moves
	moves.owns_hands = true
	for clip: String in ["draw","light_a","light_b","light_c","heavy","inspect_a","inspect_b"]:
		rig.game_sprinting = int(clip.begins_with("inspect"))
		moves.start(rig, clip.get_slice("_", 0))
		eq(moves.move, clip, "next move in sequence")
		var separation := 0.0
		var largest_fold := 0.0
		var duration: float = moves._clip.dur
		for i in ceili(duration / STEP) + 2:
			rig.update_viewmodel(STEP, 0, 7, true, 0, false, false)
			var pin := moves._blade.transform * (ButterflyMoves.BITE - ButterflyMoves.SAFE)
			separation = maxf(separation, pin.distance_to(moves._bite.position))
			separation = maxf(separation, moves._blade.position.distance_to(moves._safe.position))
			largest_fold = maxf(largest_fold, moves._safe.basis.z.angle_to(moves._blade.basis.z))
			if i == roundi(duration * .5 / STEP):
				eq(moves.move, clip, "no early cancellation")
		ok(separation < .00001, clip + " keeps both pins together")
		if rig.game_sprinting == 1 or clip == "draw":
			ok(largest_fold > .8, clip + " opens the handles")
		eq(moves.move, "", "returns to rest")
		ok(moves._bite.basis.is_equal_approx(Basis.IDENTITY), "bite handle home")
		ok(moves._safe.basis.is_equal_approx(Basis.IDENTITY), "safe handle home")
	rig.free()

func test_magazine_reload_and_unmount() -> void:
	var rig := ViewmodelRig.new()
	tree.root.add_child(rig)
	rig.equip_weapon("peregrine", true)
	for id: String in ["ext_mag", "fast_mag"]:
		AttachVisuals.mount(rig, ["laser", id])
		var mag := WeaponView.part(rig._model, "mag")
		ok(mag.find_child("Attachment_" + id, true, false) != null, id + " follows magazine")
		eq(rig._model.find_children("Attachment_*", "Node3D", true, false).size(), 2, "one laser and one magazine shoe")
	AttachVisuals.mount(rig, [])
	eq(rig._model.find_children("Attachment_*", "Node3D", true, false).size(), 0, "unequipped")
	rig.free()

func test_supply_case_hinge() -> void:
	var crate := SupplyCase.new()
	tree.root.add_child(crate)
	var hinge := crate._lid.position
	ok(not crate._beam.visible, "closed case is dark")
	crate.progress = 1.0
	ok(crate._beam.visible, "light appears")
	ok(crate._lid.position.is_equal_approx(hinge), "hinge remains fixed")
	ok((crate._lid.transform * (Vector3.BACK * .3)).y > hinge.y + .2, "front of lid rises")
	crate.progress = 0.0
	ok(crate._lid.basis.is_equal_approx(Basis.IDENTITY), "lid closes")
	crate.free()

func test_laser_stops_at_world_geometry() -> void:
	var cam := Camera3D.new()
	tree.root.add_child(cam)
	var rig := ViewmodelRig.new()
	cam.add_child(rig)
	rig.equip_weapon("peregrine", true)
	rig._world_cam = cam
	AttachVisuals.mount(rig, ["laser"])
	var unit := rig._model.find_child("Attachment_laser", true, false)
	var light := unit.get_child(-1) as AttachVisuals
	var wall := StaticBody3D.new()
	wall.position.z = -12.1
	var shape := CollisionShape3D.new()
	var box_shape := BoxShape3D.new()
	box_shape.size = Vector3(8, 8, .2)
	shape.shape = box_shape
	wall.add_child(shape)
	tree.root.add_child(wall)
	await tree.physics_frame
	await tree.physics_frame
	light._process(STEP)
	ok(light._beam.visible and light._dot.visible, "beam and contact beyond the viewmodel camera")
	between(light._distance, 11.99, 12.01, "nearest face")
	wall.free()
	await tree.physics_frame
	await tree.physics_frame
	light._process(STEP)
	ok(light._beam.visible and not light._dot.visible, "no spot on a miss")
	cam.free()
	# Give the dummy audio driver time to release the default weapon draw.
	await tree.process_frame
	await tree.create_timer(.15).timeout
