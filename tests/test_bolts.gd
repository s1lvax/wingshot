extends "res://tests/kit.gd"
## A crossbow's bolt stays where it struck, for twelve seconds and 24 of them at most: in a wall, or in whoever was hit,
## and goes along with them. (That a replay has its own: test_killcam_view.)

var fx: FXManager

func _world() -> Node3D:
	var w := Node3D.new()
	tree.root.add_child(w)
	var floor_ := StaticBody3D.new()
	var s := CollisionShape3D.new()
	s.shape = WorldBoundaryShape3D.new()
	floor_.add_child(s)
	w.add_child(floor_)
	fx = FXManager.new()
	w.add_child(fx)
	return w

func _shown() -> int:
	return fx._bolts.visible_instance_count

func _tip(i: int) -> Vector3:
	return fx._bolt_at(fx._bolt[i]).origin

## Until the effects have had their turn.
func _frame() -> void:
	await tree.process_frame
	await tree.process_frame

func _walk(av: Avatar, sec: float) -> void:
	while sec >= 0.0:
		sec -= tree.root.get_process_delta_time()
		av.apply(av.state)
		await tree.process_frame
	await _frame()

func test_bolts_stay_in_walls() -> void:
	var world := _world()
	for i in 30:
		fx.stick_bolt(Vector3(i, 1, -5), Vector3(0, 0, -1), Vector3(0, 0, 1), "plaster")
	fx.stick_bolt(Vector3(99, 0, 0), Vector3(0, -1, 0), Vector3(0, 1, 0), "water")
	await _frame()
	eq(_shown(), 24, "of thirty the last 24, and none in the water")
	eq((fx._bolt[0]["at"] as Transform3D).origin.x, 6.0, "the oldest went first")
	between(_tip(0).z, -5.2, -5.02, "its tip is in the wall")
	fx._clock += 11.5
	await _frame()
	eq(_shown(), 24, "all there after 11.5 s")
	fx.stick_bolt(Vector3(50, 1, -5), Vector3(0, 0, -1), Vector3(0, 0, 1), "wood")
	fx._clock += 0.6
	await _frame()
	eq(_shown(), 1, "after twelve only the new one")
	world.queue_free()

func test_a_bolt_stays_in_whoever_it_hit() -> void:
	var world := _world()
	var av := Avatar.create(world, "b1", "radar", "attack")
	await _walk(av, 0.5)
	var bones := {"head": AvatarPose.HEAD, "body": AvatarPose.UPPER, "arm": AvatarPose.LA_R, "leg": AvatarPose.LL_L}
	for zone: String in bones:
		# (the shot as the match has it, 0.2 m beside the limb)
		var at := av.limb(bones[zone]).origin + Vector3(0.0, 0.05, 0.2)
		fx._on_bullet_landed("x", "virote", at, {"hit_id": "b1", "zone": zone, "dir": Vector3(0.0, 0.0, 1.0)})
	fx._on_bullet_landed("x", "virote", Vector3.ONE, {"hit_id": "nobody", "zone": "body", "dir": Vector3(0, 0, 1)})
	fx._on_bullet_landed("x", "merlin", Vector3.ONE, {"hit_id": "b1", "zone": "body", "dir": Vector3(0, 0, 1)})
	await _walk(av, 0.0)
	if not eq(_shown(), 4, "four bolts"):
		return
	var near := func(when: String, far: float) -> void:
		for i in 4:
			var b: Dictionary = fx._bolt[i]
			var d := _tip(i).distance_to(av.limb(b["bone"]).origin)
			ok(d < far, "%s: the one in bone %d is %.2f m from it" % [when, b["bone"], d])
	near.call("standing", 0.45)
	av.position.x = 7.0
	av.state.velocity = Vector3(0, 0, -6)
	await _walk(av, 0.3)
	near.call("running elsewhere", 0.45)
	av.state.alive = false
	av.die(Vector3(0, 0, 1), "chest", "virote")
	await _walk(av, 2.0)
	near.call("fallen", 0.45)
	for i in 4:
		between(_tip(i).y, -0.1, 0.6, "it lies with the body: how high")
	av.state.alive = true
	await _walk(av, 0.1)
	eq(_shown(), 0, "somebody on their feet again has none")
	world.queue_free()
