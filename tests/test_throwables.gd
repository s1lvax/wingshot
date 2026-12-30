extends "res://tests/match_kit.gd"
## What is thrown, as it is seen: on the floor and neither in it nor over it, rolling as far as the match moves it, drawn as
## finely as its distance and the quality ask, and a bottle that has broken is a bottle no more.

const TYPES: Array[String] = ["flash", "smoke", "molly"]

var fx: FXManager
var keep: String

func _begin() -> void:
	keep = GameConfig.graphics_quality
	GameConfig.graphics_quality = "ultra"
	_setup("snd", {}, [["att", "attack"], ["def", "defend"]])
	_arena()
	_to_live()
	fx = FXManager.new()
	tree.root.add_child(fx)

func _end() -> void:
	GameConfig.graphics_quality = keep
	fx.free()
	mm.stop_match()

## One in the air: the match steps it from here on.
func _launch(type: String, pos: Vector3, vel: Vector3, id: int = 9000) -> Dictionary:
	var g := {"id": id, "type": type, "owner": "att", "team": "attack", "pos": pos, "vel": vel, "resting": false, "remaining": 30.0, "active": false, "radius": 0.0}
	mm.grenades.append(g)
	return g

## From the floor (at 0 here) up to the lowest corner of what is drawn.
func _gap(node: ThrowableVisual) -> float:
	var low := INF
	for p: Vector3 in node._near.mesh.get_faces():
		low = minf(low, (node._near.global_transform * p).y)
	return low

func test_the_lowest_point_is_where_the_model_says() -> void:
	var chance := seeded(7)
	for type in TYPES:
		for file: String in [type + "_lod1", type + "_lod2"]:
			var mesh: Mesh = ThrowableVisual.whole(file) if type == "molly" else ThrowableVisual.pieces(type, file)["body"]
			var corners := {}
			for p: Vector3 in mesh.get_faces():
				corners[p] = true
			var over := 0.0
			var under := 0.0
			for i in 200:
				var turn := Basis(Vector3(chance.call() - 0.5, chance.call() - 0.5, chance.call() - 0.5).normalized(), chance.call() * TAU)
				var real := 0.0
				for p: Vector3 in corners:
					real = maxf(real, -(turn * p).y)
				var off := ThrowableVisual.lowest(type, turn) - real
				over = maxf(over, off)
				under = maxf(under, -off)
			note("%s: at most %.1f mm over the floor, %.1f mm into it" % [file, over * 1000.0, under * 1000.0])
			var most := 0.010 if type == "molly" else 0.004
			ok(over < most and under < most, file + ": near enough however it is turned (this is while it flies past)")

## Thrown in the match and followed to where it lies: never through the floor on the way, and exactly on it at the end.
func test_flash_and_smoke_roll_and_come_to_lie_on_the_floor() -> void:
	for type: String in ["flash", "smoke"]:
		for turn: float in [0.0, 0.7, 2.1, 4.0]:
			_begin()
			var way := Vector3(sin(turn), 0, cos(turn))
			var g := _launch(type, Vector3(0, 1.6, 20), way * 7.0 + Vector3(0, 2.0, 0))
			var what := "%s, towards %.1f" % [type, turn]
			var deepest := 0.0
			var rolled := 0.0
			var spun := 0.0
			var node: ThrowableVisual = null
			for i in 600:
				var was := node._turn if node != null else Basis.IDENTITY
				var was_lying := node != null and node._lying >= 1.0
				_step()
				fx._update_thrown(T)
				node = fx._thrown[g["id"]]
				deepest = minf(deepest, _gap(node))
				var turned := was.get_rotation_quaternion().angle_to(node._turn.get_rotation_quaternion())
				if was_lying:
					rolled += turned
				elif i > 0:
					spun += turned
				if g["resting"]:
					break
			for i in 60:                                        # (and what little it still rocks)
				fx._update_thrown(T)
			ok(g["resting"], what + ": it comes to rest")
			ok(spun > 1.0 and rolled > 1.0, what + ": it tumbles (%.1f rad), then rolls (%.1f rad)" % [spun, rolled])
			ok(deepest > -0.004, what + ": never into the floor (%.1f mm)" % (deepest * 1000.0))
			ok(absf(_gap(node)) < 0.00002, what + ": it lies on the floor (gap %.6f m)" % _gap(node))
			ok(absf(node._display.position.y - float(UtilityTunables.REST_OFFSET[type])) < 0.00002, what + ": at its offset (%.6f m)" % node._display.position.y)
			var side: float = TAU / float(UtilityTunables.REST_SIDES[type])
			ok(absf(node._turn.y.y) < 0.001 and absf(wrapf(node._roll, -side * 0.5, side * 0.5)) < 0.02, what + ": along the floor, a good side up")
			ok(node.global_position.distance_to(g["pos"]) < 0.0001, what + ": where the match has it")
			_end()

## A guest hears only of places, a few times a second: it has to turn and lie there all the same.
func test_a_guest_sees_it_turn_and_lie_too() -> void:
	_begin()
	var g := _launch("smoke", Vector3(0, 1.6, 20), Vector3(5, 2, 3))
	var guest := ThrowableVisual.new("smoke")
	tree.root.add_child(guest)
	var turned := 0.0
	var told: Vector3 = g["pos"]
	for i in 420:
		_step()
		if i % 2 == 0:
			told = g["pos"]
		var was := guest._turn
		guest.follow(told, 0.0, T, 5)
		turned += was.get_rotation_quaternion().angle_to(guest._turn.get_rotation_quaternion())
	ok(turned > 3.0, "it turned: %.1f rad" % turned)
	ok(absf(_gap(guest)) < 0.0001, "and lies on the floor: %.6f m" % _gap(guest))
	guest.free()
	_end()

func test_how_finely_it_is_drawn() -> void:
	keep = GameConfig.graphics_quality
	for type in TYPES:
		var v := ThrowableVisual.new(type)
		# quality, metres: the fine one, the coarse one, the one that only casts a shadow
		for row: Array in [["ultra", 5.0, true, false, true], ["ultra", 5.1, true, false, false], ["ultra", 20.0, false, true, false], ["high", 5.0, true, false, true], ["high", 11.9, true, false, false], ["high", 12.1, false, true, false],
				["medium", 5.0, true, false, false], ["medium", 20.0, false, true, false], ["low", 1.0, false, true, false], ["low", 20.0, false, true, false],
				["ultra", 45.1, false, false, false], ["low", 45.1, false, false, false]]:
			GameConfig.graphics_quality = row[0]
			v._detail(row[1])
			eq([v._near.visible, v._far.visible, v._shadow.visible], [row[2], row[3], row[4]], "%s, %s at %.1f m" % [type, row[0], row[1]])
		v._detail(40.0)
		between(v._far.transparency, 0.499, 0.501, type + ": half gone at 40 m")
		v._detail(35.0)
		eq(v._far.transparency, 0.0, type + ": all there at 35 m")
		eq([v._near.cast_shadow, v._far.cast_shadow, v._shadow.cast_shadow], [0, 0, GeometryInstance3D.SHADOW_CASTING_SETTING_SHADOWS_ONLY], type + ": one casts the shadow")
		for part: Array in [[v._near, 800], [v._far, 250], [v._shadow, 60]]:
			var tris: int = (part[0] as MeshInstance3D).mesh.get_faces().size() / 3
			ok(tris > 0 and tris <= part[1], "%s: %d triangles of %d" % [type, tris, part[1]])
		v.free()
	GameConfig.graphics_quality = keep

## The match says a bottle broke, and in that very step there is glass and fire where there was a bottle.
func test_a_broken_bottle_leaves_glass_and_no_bottle() -> void:
	for quality: String in ["ultra", "low"]:
		_begin()
		GameConfig.graphics_quality = quality
		var g := _launch("molly", Vector3(0, 1.6, 20), Vector3(6, 2, 0), 9001)
		var other := _launch("molly", Vector3(0, 30.0, -20), Vector3(0, 3, 0), 9002)
		var broke := [Vector3.INF]
		var on := func(type: String, pos: Vector3, _r: float) -> void:
			if type == "molly":
				broke[0] = pos
				fx.grenade_explode(type, pos, _r)               # (what Main does)
		mm.explosion.connect(on)
		var bottle: ThrowableVisual = null
		for i in 200:
			_step()
			if broke[0] != Vector3.INF:
				break
			fx._update_thrown(T)
			bottle = fx._thrown[9001]
			ok(bottle.visible, quality + ": whole while it flies")
		if ok(broke[0] != Vector3.INF, quality + ": it breaks on the floor"):
			eq(bottle.visible, false, quality + ": no bottle from the very step it breaks in")
			eq(fx._shard.size(), UtilityTunables.SHARDS_LOW if quality == "low" else UtilityTunables.SHARDS, quality + ": its glass")
			ok((fx._thrown[9002] as ThrowableVisual).visible, quality + ": the one still in the air is whole")
			fx._update_thrown(T)
			ok(not fx._thrown.has(9001), quality + ": and it is gone for good")
			fx._update_shards(T)
			eq(fx._shards.visible_instance_count, fx._shard.size(), quality + ": every piece is drawn")
			var flew := 0.0
			for c: Dictionary in fx._shard:
				flew = maxf(flew, (c["p"] as Vector3).distance_to(broke[0]))
			ok(flew > 0.02 and not fx._fire_script.is_empty(), quality + ": pieces fly, and it burns at once")
			for i in 120:
				fx._update_shards(T)
			eq([fx._shard.size(), fx._shards.visible_instance_count], [0, 0], quality + ": the glass is swept up")
		mm.explosion.disconnect(on)
		other["active"] = true
		_end()

## The match says "explosion" and then "fire": one bottle, one fire.
func test_one_bottle_burns_once() -> void:
	_begin()
	var cells := PackedVector3Array([Vector3(0, 0, 20)])
	fx.grenade_explode("molly", cells[0], 3.2)
	fx.fire(9005, cells, 7.0)
	fx._update_fires(T)
	eq(fx._fires.keys(), [9005], "only the match's fire")
	fx.fire(9005, PackedVector3Array(), 0.0)
	fx.molly_explode(cells[0])                              # (the lab's own: begun before the match's word comes)
	fx._update_fires(T)
	fx.fire(9006, cells, 7.0)
	var burning := 0
	for f: Dictionary in fx._fires.values():
		burning += FXManager._cells_of(f).size()
	eq([burning, fx._fire_script.size()], [1, 0], "and it takes over from one that burns already")
	_end()

func test_a_bottle_put_out_breaks_too() -> void:
	_begin()
	_launch("molly", Vector3(3, 8.0, 20), Vector3(0, 1, 0), 9003)
	_step()
	fx._update_thrown(T)
	mm.explosion.emit("molly_fizzle", mm.grenades[-1]["pos"], 0.0)
	eq([(fx._thrown[9003] as ThrowableVisual).visible, fx._shard.size(), fx._fire_script.is_empty()], [false, UtilityTunables.SHARDS, true], "glass, no bottle, no fire")
	_end()

## Every bounce of a match is seen: dust or water or leaves, whatever is there, and the can turns another way.
func test_a_bounce_changes_how_it_turns() -> void:
	_begin()
	var g := _launch("smoke", Vector3(0, 1.2, 20), Vector3(4, 0, 0), 9004)
	var bounces := [0]
	var count := func(_id: int, _p: Vector3, _s: float) -> void: bounces[0] += 1
	mm.grenade_bounced.connect(count)
	var before := Vector3.ZERO
	var after := Vector3.ZERO
	for i in 90:
		var had: int = bounces[0]
		_step()
		if bounces[0] == 1 and had == 0:
			before = (fx._thrown[9004] as ThrowableVisual)._spin
			await tree.process_frame                             # (the effects hear of it at the end of the frame)
			fx._update_thrown(T)
			after = (fx._thrown[9004] as ThrowableVisual)._spin
			break
		fx._update_thrown(T)
	ok(bounces[0] == 1 and before != Vector3.ZERO, "it flew turning, and bounced")
	ok(before.distance_to(after) > 1.0, "from %s to %s" % [before, after])
	mm.grenade_bounced.disconnect(count)
	_end()
