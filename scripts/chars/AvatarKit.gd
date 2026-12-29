class_name AvatarKit
extends RefCounted
## Loads the weapons a body carries and finds their anchor nodes and moving parts. Names follow CONTRACT-arms.md; the
## second and third names are the ones the first Godot build used, so both generations of model work.

const GRIP := ["anchor_grip", "RightHand", "GripMain"]
const SUPPORT := ["anchor_support", "SupportHand", "ForeGripWrap"]
const MUZZLE := ["anchor_muzzle", "Muzzle"]
const EYE := ["anchor_eye"]
const EJECT := ["anchor_eject", "Eject"]

static var _cache: Dictionary = {}

static func weapon(id: String, finish: String) -> Node3D:
	if WeaponDB.has_method(&"get_world_model"):
		return WeaponDB.call(&"get_world_model", id, finish if finish != "" else "carbon")
	var root := Node3D.new()
	root.name = "Weapon_" + id
	var path: String = WeaponDB.get_model_path(id)
	if id == "shrike" and finish != "":
		path = "res://assets/models/weapons/shrike_%s.glb" % finish
	if not _cache.has(path):
		_cache[path] = load(path) if ResourceLoader.exists(path) else null
	if _cache[path] != null:
		var inst: Node3D = (_cache[path] as PackedScene).instantiate()
		if id == "knife":
			# the first knife is a one-metre model lying along Z with the handle at the far end
			inst.scale = Vector3.ONE * 0.26
			inst.position = Vector3(0, -0.045, 0.02)
		root.add_child(inst)
	if id == "shrike" and anchor(root, GRIP) == null:
		var g := Node3D.new()
		g.name = "anchor_grip"
		g.position = Vector3(0, -0.035, 0.004)
		root.add_child(g)
	return root

static func anchor(w: Node3D, names: Array) -> Node3D:
	for n: String in names:
		var f := w.find_child(n, true, false)
		if f is Node3D:
			return f
	return null

## A weapon on a body, in the hands or put away: its models, where they are held, and what moves on them.
class Gun:
	static var _made: int = 0

	var id: String
	var stem: String                      ## whose moves and hands it has in the first-person view (ViewClip, Grip)
	var no: int                           ## its own number, for telling one from another
	var key: String                       ## id:finish
	var node: Node3D                      ## the close model; the far one hangs under it
	var far: Node3D
	var near: Array[Node]                 ## the close model's own meshes
	var muzzle: Node3D
	var eject: Node3D
	var hold: Dictionary                  ## its row of AvatarHolds
	var spec: Dictionary                  ## and of WeaponDB: the rules' and the first-person view's
	var view: Dictionary
	# in weapon space, metres
	var grip := Vector3.ZERO
	var support := Vector3.ZERO
	var butt := Vector3.ZERO
	var eye := Vector3.ZERO
	var behind: float = 0.0               ## how far back the left palm may be: just ahead of the magazine or the trigger guard
	var parts: Dictionary = {}            ## name -> [its transform at rest, its nodes: close and far]
	var at_rest: Dictionary = {}          ## name -> the same in weapon space
	var open: Dictionary = {}             ## how the last round of a magazine leaves them (ViewClip: stay)
	var props: Dictionary = {}            ## those a hand brings to it, out of sight until a move shows them (ViewClip: PROPS)
	var lit: Dictionary = {}              ## name -> materials of its own for the parts that glow (ViewClip: GLOW): close and far
	var folded: float = 0.0               ## how far it is folded up, 0..1
	var mover := AvatarArms.Mover.new()

	func _init() -> void:
		_made += 1
		no = _made

	## A moving part, `by` from its rest in weapon space (every part hangs straight off the model, or off the crane).
	func move(part: String, by: Transform3D) -> void:
		var p: Array = parts.get(part, [])
		for i in range(1, p.size()):
			(p[i] as Node3D).transform = by * (p[0] as Transform3D)

	## The same in the part's own axes: about its hinge, along its rail.
	func turn(part: String, by: Transform3D) -> void:
		var p: Array = parts.get(part, [])
		for i in range(1, p.size()):
			(p[i] as Node3D).transform = (p[0] as Transform3D) * by

	## How far a part is out of its place, in weapon space.
	func gone(part: String) -> Transform3D:
		return WeaponView.local_xform(node, parts[part][1]) * (at_rest[part] as Transform3D).affine_inverse()

	func show_part(part: String, on: bool) -> void:
		var p: Array = parts.get(part, [])
		for i in range(1, p.size()):
			(p[i] as Node3D).visible = on

	func rest() -> void:
		for part: String in parts:
			move(part, Transform3D.IDENTITY)
			show_part(part, not props.has(part))
		folded = 0.0

	func fold(far_: float) -> void:
		if far_ == folded or not hold.has("folds"):
			return
		folded = far_
		for part: String in hold["folds"]:
			turn(part, Transform3D(Basis(Vector3.UP, deg_to_rad(hold["folds"][part]) * far_), Vector3.ZERO))
		string()

	## A crossbow's string: a straight piece from each limb's wheel to the shuttle, wherever they are (as ViewmodelRig._pull_string has it).
	func string() -> void:
		if not parts.has("string_l"):
			return
		for side: String in ["l", "r"]:
			var end := Vector3(-0.0085 if side == "l" else 0.0085, 0, 0)
			var was: Vector3 = (parts["carriage"][0] as Transform3D) * end - (parts["string_" + side][0] as Transform3D).origin
			var from: Vector3 = (parts["limb_" + side][1] as Node3D).transform * (parts["cam_" + side][1] as Node3D).position
			var now: Vector3 = (parts["carriage"][1] as Node3D).transform * end - from
			var way := was.normalized()
			var more := way * (now.length() / was.length() - 1.0)
			var xf := Transform3D(Basis(Quaternion(way, now.normalized())) * Basis(Vector3.RIGHT + more * way.x, Vector3.UP + more * way.y, Vector3.BACK + more * way.z), from)
			for i in range(1, (parts["string_" + side] as Array).size()):
				(parts["string_" + side][i] as Node3D).transform = xf

	## How brightly a part shines: 1 as it is painted.
	func glow(part: String, how: float) -> void:
		for m: BaseMaterial3D in lit[part]:
			if m.emission_energy_multiplier != how:
				m.emission_energy_multiplier = how

static func gun(id: String, finish: String) -> Gun:
	var g := Gun.new()
	g.id = id
	g.stem = ViewClip.stem(WeaponDB.get_model_path(id, "carbon"))
	g.open = ViewClip.of(g.stem, "shot", true).get("stay", {})
	g.key = id + ":" + finish
	g.node = weapon(id, finish)
	g.props = ViewClip.tune(g.stem).get("PROPS", {})
	for p: String in g.props:
		var prop := (load("res://assets/models/weapons/%s.glb" % g.props[p]["file"]) as PackedScene).instantiate() as Node3D
		prop.name = "part_" + p
		prop.transform = Transform3D(ViewmodelRig._euler(g.props[p].get("rot", Vector3.ZERO)), g.props[p]["at"])
		prop.visible = false
		g.node.add_child(prop)
	g.near = g.node.find_children("*", "MeshInstance3D", true, false)
	g.far = WeaponDB.get_world_model(id, finish if finish != "" else "carbon", 1)
	g.far.transform = Transform3D.IDENTITY
	g.hold = AvatarHolds.of(id)
	g.spec = WeaponDB.get_spec(id)
	g.view = WeaponDB.get_view(id)
	g.muzzle = anchor(g.node, MUZZLE)
	g.eject = anchor(g.node, EJECT)
	var at := func(names: Array, otherwise: Vector3) -> Vector3:
		var n := anchor(g.node, names)
		return otherwise if n == null else local_pos(g.node, n)
	g.grip = at.call(GRIP, Vector3.ZERO)
	g.support = at.call(SUPPORT, g.grip + Vector3(0, 0.02, -0.30))
	g.butt = g.hold.get("butt", g.grip)
	for name_: String in AvatarHolds.HOLDS:      # a hold that leaves the left hand where the model has it
		var row: PackedFloat32Array = g.hold[name_]
		if row[AvatarHolds.FORE] == 0.0:
			row[AvatarHolds.FORE] = g.grip.z - g.support.z
			g.hold[name_] = row
	g.eye = at.call(EYE, g.grip + Vector3(0, 0.135, 0.05))
	for n: Node3D in g.node.find_children("part_*", "Node3D", true, false):
		var part := String(n.name).trim_prefix("part_")
		g.parts[part] = [n.transform, n]
		g.at_rest[part] = WeaponView.local_xform(g.node, n)
		var same := g.far.find_child(n.name, true, false) as Node3D
		if same != null:
			g.parts[part].append(same)
	for p: String in ViewClip.tune(g.stem).get("GLOW", []):
		g.lit[p] = []
		for i in range(1, (g.parts.get(p, []) as Array).size()):
			var skin := g.parts[p][i] as MeshInstance3D
			var m := skin.get_active_material(0).duplicate() as BaseMaterial3D
			skin.set_surface_override_material(0, m)
			g.lit[p].append(m)
	var mag := g.node.find_child("part_mag", true, false) as MeshInstance3D
	g.behind = g.grip.z - 0.12 if not g.parts.has("pump") else g.support.z + 0.06
	if mag != null and (g.at_rest["mag"] as Transform3D).origin.z < g.grip.z:
		g.behind = local_pos(g.node, mag).z + mag.get_aabb().position.z - 0.025
	g.node.add_child(g.far)      # after the anchors were read: it has the same ones
	return g

## Position of a node inside the weapon, in weapon space.
static func local_pos(w: Node3D, n: Node3D) -> Vector3:
	var t := Transform3D.IDENTITY
	var x: Node3D = n
	while x != null and x != w:
		t = x.transform * t
		x = x.get_parent() as Node3D
	return t.origin
