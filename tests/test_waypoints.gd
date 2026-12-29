extends "res://tests/kit.gd"
## Every link between two waypoints of Ribeira, walked both ways with the steering the bots use. A wall moved in
## front of a link, or a doorway cut where no link goes through it, shows up here by name.

func test_every_waypoint_link_in_ribeira_can_be_walked() -> void:
	var m := MapData.load_map("ribeira")
	var walked := 0
	var bad: Array[String] = []
	for i in m.wp_pos.size():
		for j in m.wp_nb[i]:
			walked += 1
			if not _walk(m, m.wp_pos[i], m.wp_pos[j]):
				bad.append("%s to %s" % [m.wp_id[i], m.wp_id[j]])
	note("%d links walked" % walked)
	ok(bad.is_empty(), "links a bot cannot walk: %s" % str(bad))

func _walk(m: MapData, from: Vector3, to: Vector3) -> bool:
	var brain := BotBrain.new("entry", 0)
	var b := MoveBody.new()
	b.reset(Vector3(from.x, from.y + 0.02, from.z))
	var c := {"pos": from, "yaw": atan2(-(to.x - from.x), -(to.z - from.z)), "pitch": 0.0}
	var inp := MoveInput.new()
	var time := from.distance_to(to) / MoveSim.WALK_SPEED * 2.0 + 2.0
	for k in int(time / DT):
		c["pos"] = b.pos()
		if Vector2(to.x - b.px, to.z - b.pz).length() < 1.4 and absf(to.y - b.py) < 1.0:
			return true
		inp.dt = DT
		brain._move_toward(inp, c, b, m, to, DT, false)
		c["yaw"] = inp.yaw
		c["pitch"] = inp.pitch
		MoveSim.step(b, inp, m, 1.0, false)
	return false
