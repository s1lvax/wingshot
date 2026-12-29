extends SceneTree
## Draws every weapon as lines: the edges where its surface turns by more than 30 degrees, one line mesh each, in the
## weapon's own space. Run again when a weapon's model changes: tools/ui/weapons_changed.sh

const TURN := 30.0
const SHORT := 0.003 # m; shorter edges are only noise at this size

func _initialize() -> void:
	await process_frame
	var db := root.get_node("WeaponDB")
	for id: String in db.WEAPONS:
		if db.model_of(id) != id: # still borrows its model, and the drawing with it
			continue
		var gun: Node3D = db.get_world_model(id, "carbon")
		var mesh := lines_of(gun)
		var out := "res://assets/ui/wire/%s.res" % id
		if mesh.get_surface_count() > 0:
			ResourceSaver.save(mesh, out, ResourceSaver.FLAG_COMPRESS)
			print("WIRE %s: %d lines" % [id, mesh.surface_get_array_len(0) / 2])
		gun.free()
	quit()

static func lines_of(n: Node3D) -> ArrayMesh:
	var edges := {} # "a b" -> [from, to, normal of the first face, keep]
	for mi: MeshInstance3D in n.find_children("*", "MeshInstance3D", true, false):
		var xf := Transform3D.IDENTITY
		var at: Node = mi
		while at != n:
			xf = (at as Node3D).transform * xf
			at = at.get_parent()
		var f := mi.mesh.get_faces()
		for i in range(0, f.size(), 3):
			var v := [xf * f[i], xf * f[i + 1], xf * f[i + 2]]
			var normal: Vector3 = (v[1] - v[0]).cross(v[2] - v[0])
			if normal.length_squared() < 1e-14:
				continue
			normal = normal.normalized()
			for e in 3:
				var a: Vector3 = v[e]
				var b: Vector3 = v[(e + 1) % 3]
				var ka := Vector3i((a * 4000.0).round())
				var kb := Vector3i((b * 4000.0).round())
				if ka == kb:
					continue
				var key := [ka, kb] if ka < kb else [kb, ka]
				if not edges.has(key):
					edges[key] = [a, b, normal, true]
				else:
					var known: Array = edges[key]
					known[3] = (known[2] as Vector3).dot(normal) < cos(deg_to_rad(TURN))
	var pts := PackedVector3Array()
	for e: Array in edges.values():
		if e[3] and (e[0] as Vector3).distance_to(e[1]) >= SHORT:
			pts.append(e[0])
			pts.append(e[1])
	var mesh := ArrayMesh.new()
	if pts.is_empty():
		return mesh
	var arrays := []
	arrays.resize(Mesh.ARRAY_MAX)
	arrays[Mesh.ARRAY_VERTEX] = pts
	mesh.add_surface_from_arrays(Mesh.PRIMITIVE_LINES, arrays)
	return mesh
