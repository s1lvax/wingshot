class_name FXKit
extends RefCounted
## The three streak machines, built from plain shapes in the weapons' design language: dark angular
## panels, bare steel hardware, thin amber lines, everything scuffed. No glow beyond one small lamp.

static var _mats: Dictionary = {}

static func _mat(kind: String) -> StandardMaterial3D:
	if _mats.has(kind):
		return _mats[kind]
	var m := StandardMaterial3D.new()
	# wear: one noise sheet laid over every part from three sides, read as scuffs in the finish
	var wear := NoiseTexture2D.new()
	wear.width = 256
	wear.height = 256
	wear.seamless = true
	var fn := FastNoiseLite.new()
	fn.frequency = 0.035
	fn.fractal_octaves = 4
	wear.noise = fn
	m.roughness_texture = wear
	m.uv1_triplanar = true
	m.uv1_scale = Vector3.ONE * 1.7
	match kind:
		"panel":
			m.albedo_color = Color(0.055, 0.065, 0.085)
			m.metallic = 0.55
			m.roughness = 0.75
		"steel":
			m.albedo_color = Color(0.42, 0.44, 0.46)
			m.metallic = 0.9
			m.roughness = 0.7
		"amber":
			m.albedo_color = Color(0.82, 0.5, 0.12)
			m.metallic = 0.75
			m.roughness = 0.6
		"lens":
			m.albedo_color = Color(0.02, 0.07, 0.08)
			m.metallic = 0.3
			m.roughness = 0.12
			m.roughness_texture = null
		"blur":
			# a spinning rotor: a dark see-through disc
			m.albedo_color = Color(0.05, 0.05, 0.06, 0.28)
			m.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
			m.cull_mode = BaseMaterial3D.CULL_DISABLED
			m.roughness_texture = null
	_mats[kind] = m
	return m

static func _box(parent: Node3D, size: Vector3, pos: Vector3, kind: String = "panel", rot: Vector3 = Vector3.ZERO) -> MeshInstance3D:
	var mesh := BoxMesh.new()
	mesh.size = size
	return _add(parent, mesh, pos, kind, rot)

static func _cyl(parent: Node3D, radius: float, height: float, pos: Vector3, kind: String = "panel", sides: int = 8, rot: Vector3 = Vector3.ZERO, top: float = -1.0) -> MeshInstance3D:
	var mesh := CylinderMesh.new()
	mesh.bottom_radius = radius
	mesh.top_radius = radius if top < 0.0 else top
	mesh.height = height
	mesh.radial_segments = sides
	mesh.rings = 1
	return _add(parent, mesh, pos, kind, rot)

static func _add(parent: Node3D, mesh: Mesh, pos: Vector3, kind: String, rot: Vector3) -> MeshInstance3D:
	var mi := MeshInstance3D.new()
	mi.mesh = mesh
	mi.material_override = _mat(kind)
	mi.position = pos
	mi.rotation = rot
	mi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	parent.add_child(mi)
	return mi

static func _lamp(parent: Node3D, pos: Vector3, color: Color) -> void:
	var mesh := SphereMesh.new()
	mesh.radius = 0.035
	mesh.height = 0.07
	mesh.radial_segments = 8
	mesh.rings = 4
	var mi := _add(parent, mesh, pos, "lens", Vector3.ZERO)
	var m := StandardMaterial3D.new()
	m.albedo_color = color
	m.emission_enabled = true
	m.emission = color
	m.emission_energy_multiplier = 2.0
	mi.material_override = m

static func build(id: String, color: Color) -> Node3D:
	var root := Node3D.new()
	match id:
		"kite":
			_kite(root, color)
		"eyrie":
			_eyrie(root, color)
		"emp":
			_emp(root, color)
		_:
			_stoop(root, color)
	return root

## Recon drone: a flat dark hull with swept wings, a sensor ball under the nose, a pusher rotor. Nose is -Z.
static func _kite(r: Node3D, color: Color) -> void:
	_box(r, Vector3(0.42, 0.2, 1.7), Vector3.ZERO)
	_box(r, Vector3(0.3, 0.13, 0.6), Vector3(0, -0.015, -1.05), "panel", Vector3(0.09, 0, 0))       # nose, drooped
	_box(r, Vector3(0.24, 0.07, 0.9), Vector3(0, 0.13, 0.1))                                        # spine hump
	_box(r, Vector3(0.03, 0.012, 1.1), Vector3(0, 0.171, 0.1), "amber")
	for side: float in [-1.0, 1.0]:
		var wing := _box(r, Vector3(1.75, 0.05, 0.62), Vector3(side * 1.02, 0.02, 0.22), "panel", Vector3(0, side * -0.38, side * 0.05))
		_box(wing, Vector3(1.7, 0.02, 0.035), Vector3(0, 0.02, -0.3), "amber")                     # leading edge line
		_box(wing, Vector3(0.5, 0.012, 0.3), Vector3(side * 0.2, 0.03, 0.05), "steel")             # access plate
		_box(wing, Vector3(0.05, 0.3, 0.4), Vector3(side * 0.87, 0.13, 0.06), "panel", Vector3(0, 0, side * -0.2))  # winglet
		_box(r, Vector3(0.05, 0.42, 0.36), Vector3(side * 0.2, 0.22, 0.74), "panel", Vector3(-0.3, 0, side * -0.55))  # tail fin
		_box(r, Vector3(0.1, 0.12, 0.5), Vector3(side * 0.26, -0.02, -0.2), "steel")                # intake
	_cyl(r, 0.13, 0.05, Vector3(0, -0.12, -0.85), "steel", 10)
	var ball := SphereMesh.new()
	ball.radius = 0.13
	ball.height = 0.26
	ball.radial_segments = 12
	ball.rings = 6
	_add(r, ball, Vector3(0, -0.2, -0.85), "lens", Vector3.ZERO)
	_cyl(r, 0.07, 0.22, Vector3(0, 0, 0.95), "steel", 8, Vector3(PI * 0.5, 0, 0))
	_cyl(r, 0.34, 0.012, Vector3(0, 0, 1.08), "blur", 16, Vector3(PI * 0.5, 0, 0))
	_lamp(r, Vector3(0, -0.11, 0.3), color)

## Sensor pod on four rotors: an eight-sided dark drum, steel caps, a lens looking down, a scanning bar on a mast.
static func _eyrie(r: Node3D, color: Color) -> void:
	_cyl(r, 0.34, 0.36, Vector3.ZERO, "panel", 8)
	_cyl(r, 0.28, 0.06, Vector3(0, 0.21, 0), "steel", 8)
	_cyl(r, 0.345, 0.03, Vector3(0, 0.1, 0), "amber", 8)
	_cyl(r, 0.2, 0.12, Vector3(0, -0.24, 0), "steel", 10, Vector3.ZERO, 0.28)
	var eye := SphereMesh.new()
	eye.radius = 0.16
	eye.height = 0.32
	eye.radial_segments = 12
	eye.rings = 6
	_add(r, eye, Vector3(0, -0.3, 0), "lens", Vector3.ZERO)
	_cyl(r, 0.03, 0.34, Vector3(0, 0.4, 0), "steel", 6)
	_box(r, Vector3(0.78, 0.07, 0.12), Vector3(0, 0.58, 0))
	_box(r, Vector3(0.74, 0.012, 0.03), Vector3(0, 0.62, 0), "amber")
	for i in 4:
		var a := PI * 0.25 + i * PI * 0.5
		var d := Vector3(cos(a), 0, sin(a))
		_box(r, Vector3(0.62, 0.05, 0.08), d * 0.6 + Vector3(0, 0.02, 0), "panel", Vector3(0, -a, 0))
		_cyl(r, 0.06, 0.12, d * 0.9 + Vector3(0, 0.05, 0), "steel", 8)
		_cyl(r, 0.3, 0.012, d * 0.9 + Vector3(0, 0.12, 0), "blur", 16)
		_box(r, Vector3(0.1, 0.2, 0.02), Vector3(cos(a - PI * 0.25), 0, sin(a - PI * 0.25)) * 0.335, "steel", Vector3(0, -(a - PI * 0.25) + PI * 0.5, 0))
	_lamp(r, Vector3(0, -0.12, 0.35), color)

## Overdrive cell: a six-sided dark canister with steel ends, two amber bands and a carry loop.
static func _stoop(r: Node3D, color: Color) -> void:
	_cyl(r, 0.11, 0.34, Vector3.ZERO, "panel", 6)
	for y: float in [-0.19, 0.19]:
		_cyl(r, 0.095, 0.05, Vector3(0, y, 0), "steel", 6)
	for y: float in [-0.1, 0.1]:
		_cyl(r, 0.114, 0.022, Vector3(0, y, 0), "amber", 6)
	_box(r, Vector3(0.03, 0.14, 0.012), Vector3(0, 0, 0.1), "steel")
	_cyl(r, 0.03, 0.05, Vector3(0, -0.235, 0), "steel", 6)
	for x: float in [-0.06, 0.06]:
		_box(r, Vector3(0.015, 0.07, 0.015), Vector3(x, 0.245, 0), "steel")
	_box(r, Vector3(0.135, 0.015, 0.015), Vector3(0, 0.28, 0), "steel")
	_lamp(r, Vector3(0, 0.03, 0.105), color)

## EMP emitter: an octagonal pulse drum with two crossed coil rings and a hot emitter core.
static func _emp(r: Node3D, color: Color) -> void:
	_cyl(r, 0.30, 0.26, Vector3.ZERO, "panel", 8)
	_cyl(r, 0.38, 0.05, Vector3(0, 0.08, 0), "steel", 12)
	_cyl(r, 0.38, 0.05, Vector3(0, -0.08, 0), "steel", 12)
	_cyl(r, 0.42, 0.025, Vector3.ZERO, "amber", 16)
	_cyl(r, 0.03, 0.62, Vector3(0, 0.38, 0), "steel", 6)
	_box(r, Vector3(0.76, 0.025, 0.04), Vector3(0, 0.56, 0), "amber")
	_box(r, Vector3(0.04, 0.025, 0.76), Vector3(0, 0.56, 0), "amber")
	_lamp(r, Vector3(0, 0.68, 0), color)
