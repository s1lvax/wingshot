class_name ArchProps
extends RefCounted
## Plain stand-ins for the boxes that are things rather than architecture (cars, crates, trees...). The DRESS
## workstream replaces them: any propModel it lists in Dressing.PROPS is left to it.

const PROP_TO_GLB := {
	"car": "res://assets/models/props/car.glb",
	"bus": "res://assets/models/props/bus.glb",
	"tram": "res://assets/models/props/tram.glb",
	"container": "res://assets/models/props/container.glb",
	"crate": "res://assets/models/props/crate.glb",
	"barrier": "res://assets/models/props/barrier.glb",
	"hauler": "res://assets/models/props/hauler.glb",
	"house": "res://assets/models/props/house.glb",
}

var _model_cache: Dictionary = {}
var _sf: ArchSurface

func _init(surface: ArchSurface) -> void:
	_sf = surface

func _get_world_material(look: String, tint: Color, _wallrun: bool) -> Material:
	var layer := ArchSurface.layer_for_look(look, 1)
	var m: ShaderMaterial = (_sf.material(layer + "|") as ShaderMaterial).duplicate()
	if int((ArchSurface.LAYERS[layer] as Dictionary)["tint"]) != 0:
		m.set_shader_parameter("paint_mul", ArchSurface.faded(tint, 0.3))
	return m

## Makes the stand-in for one prop box under `parent`; returns it (or null when there is nothing to show).
func spawn(parent: Node3D, model: String, mn: Vector3, mx: Vector3) -> Node3D:
	var before := parent.get_child_count()
	if model == "tree":
		_spawn_overgrown_tree(parent, Vector3((mn.x + mx.x) * 0.5, mn.y, (mn.z + mx.z) * 0.5), mx.y - mn.y)
	elif PROP_TO_GLB.has(model):
		_spawn_prop_glb(parent, model, mn, mx)
	else:
		_spawn_crafted_prop(parent, model, mn, mx)
	return parent.get_child(parent.get_child_count() - 1) as Node3D if parent.get_child_count() > before else null

func _spawn_prop_glb(parent: Node3D, prop_type: String, mn: Vector3, mx: Vector3) -> void:
	var path: String = PROP_TO_GLB[prop_type]
	if not _model_cache.has(path):
		if ResourceLoader.exists(path):
			_model_cache[path] = load(path)
		else:
			_model_cache[path] = null
	var packed = _model_cache[path]
	if packed == null:
		return
	var inst: Node3D = packed.instantiate()
	var holder := Node3D.new()
	holder.name = "Prop_" + prop_type
	holder.add_child(inst)
	parent.add_child(holder)

	# Compute bounding box of imported GLB meshes to fit cleanly inside [mn, mx]
	var aabb := _compute_hierarchy_aabb(inst)
	var target_sz := mx - mn
	var target_center := (mn + mx) * 0.5
	if aabb.size.length() > 0.01:
		# Rotate 90 deg if long axis doesn't match target box's long axis
		var glb_long_x := aabb.size.x >= aabb.size.z
		var box_long_x := target_sz.x >= target_sz.z
		if glb_long_x != box_long_x:
			inst.rotation.y = PI * 0.5
			aabb = _compute_hierarchy_aabb(inst)
		var sx := target_sz.x / maxf(aabb.size.x, 0.05)
		var sy := target_sz.y / maxf(aabb.size.y, 0.05)
		var sz := target_sz.z / maxf(aabb.size.z, 0.05)
		var uniform := minf(sx, minf(sy, sz))
		var s_vec := Vector3(lerpf(uniform, sx, 0.35), lerpf(uniform, sy, 0.35), lerpf(uniform, sz, 0.35))
		inst.scale = s_vec
		var scaled_center := aabb.get_center() * s_vec
		var scaled_min_y := aabb.position.y * s_vec.y
		inst.position = Vector3(-scaled_center.x, -scaled_min_y, -scaled_center.z)
	holder.position = Vector3(target_center.x, mn.y, target_center.z)

func _compute_hierarchy_aabb(node: Node3D) -> AABB:
	var first := true
	var res := AABB()
	for ch in node.find_children("*", "MeshInstance3D", true, false):
		var mi := ch as MeshInstance3D
		if mi.mesh == null:
			continue
		var lb := mi.mesh.get_aabb()
		var xf := node.global_transform.affine_inverse() * mi.global_transform
		# Transform all 8 corners
		for ix in range(2):
			for iy in range(2):
				for iz in range(2):
					var pt := xf * (lb.position + Vector3(lb.size.x * ix, lb.size.y * iy, lb.size.z * iz))
					if first:
						res = AABB(pt, Vector3.ZERO)
						first = false
					else:
						res = res.expand(pt)
	return res

func _spawn_crafted_prop(parent: Node3D, prop_type: String, mn: Vector3, mx: Vector3) -> void:
	var sz := mx - mn
	var c := (mn + mx) * 0.5
	var mi := MeshInstance3D.new()
	match prop_type:
		"barrel":
			var m := CylinderMesh.new()
			m.top_radius = minf(sz.x, sz.z) * 0.42
			m.bottom_radius = m.top_radius * 1.04
			m.height = sz.y
			mi.mesh = m
			mi.material_override = _get_world_material("rust", Color("#7b4a33"), false)
		"sandbags", "sacks":
			var m := BoxMesh.new()
			m.size = sz * Vector3(0.96, 0.94, 0.96)
			mi.mesh = m
			mi.material_override = _get_world_material("cloth", Color("#8a8068"), false)
		"boat":
			var m := BoxMesh.new()
			m.size = sz * Vector3(0.95, 0.85, 0.92)
			mi.mesh = m
			mi.material_override = _get_world_material("wood", Color("#5c4b3b"), false)
		"fountain":
			var m := CylinderMesh.new()
			m.top_radius = minf(sz.x, sz.z) * 0.48
			m.bottom_radius = m.top_radius * 1.05
			m.height = sz.y
			mi.mesh = m
			mi.material_override = _get_world_material("granite", Color("#8c8980"), false)
		_:
			var m := BoxMesh.new()
			m.size = sz
			mi.mesh = m
			var look := "wood" if prop_type in ["bench", "table", "counter", "shelf", "cart"] else "stone"
			mi.material_override = _get_world_material(look, Color("#7a6852"), false)
	mi.position = c
	parent.add_child(mi)

func _spawn_overgrown_tree(parent: Node3D, base_pos: Vector3, height: float) -> void:
	# Apocalyptic gnarled tree: bare lower trunk so nobody hides in a bush, sparse sunlit canopy high up
	var tree := Node3D.new()
	tree.position = base_pos
	parent.add_child(tree)

	var h := clampf(height, 4.5, 7.5)
	var bark_mat := _get_world_material("wood", Color("#4e4236"), false)
	var leaf_mat := StandardMaterial3D.new()
	leaf_mat.vertex_color_use_as_albedo = false
	leaf_mat.albedo_color = Color(0.32, 0.40, 0.22)
	leaf_mat.roughness = 0.86

	var trunk := MeshInstance3D.new()
	var cm := CylinderMesh.new()
	cm.top_radius = 0.14
	cm.bottom_radius = 0.28
	cm.height = h * 0.72
	trunk.mesh = cm
	trunk.material_override = bark_mat
	trunk.position = Vector3(0, cm.height * 0.5, 0)
	trunk.rotation_degrees = Vector3(randf_range(-4, 4), randf_range(0, 360), randf_range(-4, 4))
	tree.add_child(trunk)

	# 4 sparse upper branches + leaf puffs (all above 3.0m so sightlines stay clean!)
	for i in range(4):
		var ang := i * TAU * 0.25 + randf_range(-0.35, 0.35)
		var branch := MeshInstance3D.new()
		var bm := CylinderMesh.new()
		bm.top_radius = 0.05
		bm.bottom_radius = 0.11
		bm.height = 2.0
		branch.mesh = bm
		branch.material_override = bark_mat
		var by := h * 0.62 + i * 0.22
		branch.position = Vector3(cos(ang) * 0.65, by, sin(ang) * 0.65)
		branch.rotation = Vector3(sin(ang) * 0.75, ang, -cos(ang) * 0.75)
		tree.add_child(branch)

		var puff := MeshInstance3D.new()
		var sm := SphereMesh.new()
		sm.radius = randf_range(0.85, 1.35)
		sm.height = sm.radius * 1.15
		sm.radial_segments = 10
		sm.rings = 6
		puff.mesh = sm
		puff.material_override = leaf_mat
		puff.position = Vector3(cos(ang) * 1.35, by + 0.75, sin(ang) * 1.35)
		tree.add_child(puff)

