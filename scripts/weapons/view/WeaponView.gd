class_name WeaponView
extends RefCounted

# One loader for every weapon model, new (anchor_* / part_* nodes, weapon space) or old stand-in.
# After ensure_contract() a model always has every anchor the rig asks for, so a new file drops in by name.

const ANCHORS := ["grip", "trigger", "support", "muzzle", "eject", "eye", "mag"]
# Older stand-in files used these names
const OLD_NAMES := {"muzzle": "Muzzle", "support": "SupportHand", "grip": "RightHand", "eject": "Eject", "eye": "Eye", "mag": "Magazine"}
const OLD_PARTS := {"part_bolt": "Bolt", "part_mag": "Magazine", "part_hammer": "Hammer", "part_cylinder": "Cylinder", "part_trigger": "Trigger"}

# Where an anchor goes when a model has none (weapon space), by kind of weapon
const DEFAULTS := {
	"rifle": {"grip": Vector3(0, -0.045, 0.012), "trigger": Vector3(0, -0.018, -0.068), "support": Vector3(0, -0.012, -0.34),
		"muzzle": Vector3(0, 0.045, -0.80), "eject": Vector3(0.03, 0.05, -0.10), "eye": Vector3(0, 0.105, 0.06), "mag": Vector3(0, -0.06, -0.14)},
	"pistol": {"grip": Vector3(0, -0.033, 0.001), "trigger": Vector3(0, -0.010, -0.072), "support": Vector3(0, -0.036, -0.026),
		"muzzle": Vector3(0, 0.032, -0.265), "eject": Vector3(0.022, 0.033, -0.043), "eye": Vector3(0, 0.072, 0.21), "mag": Vector3(0, 0.026, -0.072)},
	"knife": {"grip": Vector3(0, -0.02, 0.0), "trigger": Vector3(0, 0.0, -0.03), "support": Vector3(-0.1, -0.1, 0.0),
		"muzzle": Vector3(0, 0.0, -0.18), "eject": Vector3.ZERO, "eye": Vector3(0, 0.1, 0.2), "mag": Vector3.ZERO},
}

static func kind_of(weapon_id: String) -> String:
	if weapon_id == "knife" or weapon_id == "butterfly":
		return "knife"
	return "pistol" if weapon_id == "shrike" or WeaponDB.get_spec(weapon_id).get("slot", "") == "secondary" else "rifle"

static func ensure_contract(model: Node3D, weapon_id: String) -> void:
	var defaults: Dictionary = DEFAULTS[kind_of(weapon_id)]
	for a: String in ANCHORS:
		var n := "anchor_" + a
		if model.find_child(n, true, false) != null:
			continue
		var node := Node3D.new()
		node.name = n
		model.add_child(node)
		var old := model.find_child(OLD_NAMES.get(a, "-"), true, false) as Node3D
		node.transform = Transform3D(Basis.IDENTITY, _pos_in(model, old) if old != null else defaults[a])
	for p: String in OLD_PARTS:
		if model.find_child(p, true, false) == null:
			var old_part := model.find_child(OLD_PARTS[p], true, false)
			if old_part != null:
				old_part.name = p

static func _pos_in(model: Node3D, n: Node3D) -> Vector3:
	var t := n.transform
	var p := n.get_parent()
	while p != null and p != model:
		if p is Node3D:
			t = (p as Node3D).transform * t
		p = p.get_parent()
	return t.origin

static func anchor(model: Node3D, a: String) -> Node3D:
	return model.find_child("anchor_" + a, true, false) as Node3D

static func part(model: Node3D, p: String) -> Node3D:
	return model.find_child("part_" + p, true, false) as Node3D

# Transform of a node relative to the model root (works before the model is in the tree)
static func local_xform(model: Node3D, n: Node3D) -> Transform3D:
	var t := n.transform
	var p := n.get_parent()
	while p != null and p != model:
		if p is Node3D:
			t = (p as Node3D).transform * t
		p = p.get_parent()
	return t

# ---- first-person loading ----------------------------------------------------------------------------------------

# A new instance of the first-person model, wrapped so its root is weapon space and it honours the contract.
static func load_view(weapon_id: String, path: String, cache: Dictionary) -> Node3D:
	if not cache.has(path):
		cache[path] = load(path) if ResourceLoader.exists(path) else null
	var root := Node3D.new()
	root.name = "Weapon_" + weapon_id
	var packed: PackedScene = cache[path]
	if packed != null:
		var inst: Node3D = packed.instantiate()
		root.add_child(inst)
		# the old knife file was made to another scale and axis
		if weapon_id == "knife" and inst.find_child("anchor_grip", true, false) == null:
			inst.scale = Vector3(0.32, 0.32, 0.32)
			inst.rotation_degrees = Vector3(0, 90, 0)
	ensure_contract(root, weapon_id)
	return root

static func _mesh_nodes(root: Node, under: Node = null) -> Array:
	var from := under if under != null else root
	var out: Array = []
	if from is MeshInstance3D:
		out.append(from)
	out.append_array(from.find_children("*", "MeshInstance3D", true, false))
	return out

# Every triangle of the model in weapon space, for the hand solver (the reduced file when there is one would do
# as well; this runs once per model and is cached by the rig)
# First thing met going from a to b, or {}. (TriangleMesh.intersect_segment misses short segments on a real mesh;
# a ray with the length checked does not.)
static func seg_hit(mesh: TriangleMesh, a: Vector3, b: Vector3) -> Dictionary:
	var d := b - a
	var l := d.length()
	if mesh == null or l < 0.000001:
		return {}
	var h := mesh.intersect_ray(a, d / l)
	if h.is_empty() or a.distance_to(h["position"]) > l:
		return {}
	return h

static func collision_mesh(model: Node3D) -> TriangleMesh:
	var faces := PackedVector3Array()
	for mi: MeshInstance3D in _mesh_nodes(model):
		if mi.mesh == null:
			continue
		var xf := local_xform(model, mi)
		var f := mi.mesh.get_faces()
		var stride := 1
		var i := 0
		while i + 2 < f.size():
			faces.append(xf * f[i]); faces.append(xf * f[i + 1]); faces.append(xf * f[i + 2])
			i += 3 * stride
	if faces.is_empty():
		return null
	var tm := TriangleMesh.new()
	tm.create_from_faces(faces)
	return tm

# Bounds of a part in weapon space
static func bounds(model: Node3D, part_node: Node3D) -> AABB:
	var box := AABB()
	var first := true
	for mi: MeshInstance3D in _mesh_nodes(model, part_node):
		if mi.mesh == null:
			continue
		var b := local_xform(model, mi) * mi.mesh.get_aabb()
		box = b if first else box.merge(b)
		first = false
	if first:
		box = AABB(local_xform(model, part_node).origin, Vector3.ZERO)
	return box
