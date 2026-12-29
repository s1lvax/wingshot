extends "res://tests/kit.gd"
## The Low level's architecture: what a camera at each of the bench's eye-height views would be given to draw stays
## under the budget. Counted from the meshes, their boxes and their distance limits; what hides behind a block
## still counts, so the frame itself is never heavier than this.

const BUDGET := 120000

func test_low_architecture_stays_in_budget() -> void:
	var cfg: Node = tree.root.get_node("GameConfig")
	var data: Dictionary = JSON.parse_string(FileAccess.get_file_as_string("res://assets/maps/ribeira.json"))
	var was: String = cfg.get("graphics_quality")
	var totals := {}
	for low: bool in [false, true]:
		var mb := MapBuilder.new()
		mb.map_id = "ribeira"
		mb.built_low = low
		tree.root.add_child(mb)
		mb._build_architecture(data.duplicate(true), Dressing.PROPS, -0.26, true)
		var worst := 0
		var where := ""
		for p: Array in LightShots.PLACES["ribeira"]:
			var n := _seen(mb.get_node("Architecture"), (p[1] as Vector3) + Vector3(0, 1.62, 0), p[2], float(cfg.get("base_fov")))
			if n > worst:
				worst = n
				where = p[0]
		totals[low] = worst
		note("%s: worst view %s, %d triangles" % ["Low" if low else "High", where, worst])
		mb.free()
	eq(cfg.get("graphics_quality"), was, "the level is left alone")
	ok(int(totals[true]) < BUDGET, "Low draws %d triangles of architecture in its worst view, more than %d" % [totals[true], BUDGET])
	ok(int(totals[true]) < int(totals[false]) * 0.6, "Low is hardly lighter than High: %d against %d" % [totals[true], totals[false]])

func _seen(geo: Node, eye: Vector3, at: Vector3, fov: float) -> int:
	var b := Basis.looking_at(at - eye, Vector3.UP)
	var ty := tan(deg_to_rad(fov * 0.5))
	var tx := ty * 16.0 / 9.0
	var out: Array[Vector3] = [] # the four sides of the view, pointing out of it
	for n: Vector3 in [Vector3(1, 0, tx), Vector3(-1, 0, tx), Vector3(0, 1, ty), Vector3(0, -1, ty)]:
		out.append(b * n)
	var sum := 0
	for ch: Node in geo.get_children():
		var mi := ch as MeshInstance3D
		if mi == null or not mi.mesh is ArrayMesh:
			continue
		var box := mi.get_aabb()
		var far := box.get_center().distance_to(eye)
		if (mi.visibility_range_end > 0.0 and far > mi.visibility_range_end) or far < mi.visibility_range_begin:
			continue
		if out.all(func(n: Vector3) -> bool: return (box.get_support(-n) - eye).dot(n) <= 0.0):
			sum += (mi.mesh as ArrayMesh).surface_get_array_index_len(0) / 3
	return sum
