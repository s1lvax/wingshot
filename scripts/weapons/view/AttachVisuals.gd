class_name AttachVisuals
extends Node3D
## Cosmetic modules. The magazine shoe follows the detachable part through a
## reload. Only the laser creates a ticking node, with one world ray per tick.
const MODELS := "res://assets/models/weapons/attach_%s.glb"
const RANGE_M := 100.0
const LIGHT := """shader_type spatial;
render_mode unshaded, blend_add, cull_disabled, depth_draw_never, shadows_disabled;
uniform bool spot = false;
void fragment() {
	vec2 uv = UV * 2.0 - 1.0;
	float r = spot ? length(uv) : abs(uv.x);
	float core = 1.0 - smoothstep(0.10, 0.29, r);
	float halo = pow(max(1.0 - r, 0.0), 2.0);
	ALBEDO = vec3(1.0, 0.028, 0.009) * (spot ? 1.9 : 0.78);
	ALBEDO += vec3(0.6, 0.48, 0.36) * core * (spot ? 1.0 : 0.18);
	ALPHA = (core + halo * 0.68) * (spot ? 1.0 : 0.62);
}"""
static var _shader: Shader
var _rig: ViewmodelRig
var _source: Node3D
var _beam: MeshInstance3D
var _dot: MeshInstance3D
var _ray := PhysicsRayQueryParameters3D.new()
var _distance := RANGE_M
var _contact := false

## Call once after _bind, and again with the complete loadout if it changes.
## Optional anchor_laser / anchor_floorplate transforms take precedence over
## fitting the module to the standard muzzle, grip and part_mag nodes.
static func mount(rig: ViewmodelRig, equipped: Array) -> void:
	var model := rig._model
	if not is_instance_valid(model):
		return
	for old: Node in model.find_children("Attachment_*", "Node3D", true, false):
		old.get_parent().remove_child(old)
		old.queue_free()
	if equipped.is_empty() or rig._kind == "knife":
		return
	if "ext_mag" in equipped or "fast_mag" in equipped:
		var shoe := _add("ext_mag" if "ext_mag" in equipped else "fast_mag")
		var anchor := WeaponView.anchor(model, "floorplate")
		var mag := WeaponView.part(model, "mag")
		if anchor != null:
			anchor.add_child(shoe)
		elif mag != null:
			var bounds := WeaponView.bounds(model, mag)
			mag.add_child(shoe)
			var base := bounds.get_center()
			base.y = bounds.position.y
			var size := Vector3(clampf(bounds.size.x / .032, .6, 1.35), 1.0, clampf(bounds.size.z / .062, .55, 1.45))
			shoe.transform = WeaponView.local_xform(model, mag).affine_inverse() * Transform3D(Basis.from_scale(size), base)
		else:
			# Integral magazine or cylinder. Seat the module on the grip heel.
			var at := rig._apos("grip")
			var h := WeaponView.seg_hit(rig._mesh, at + Vector3.DOWN * .18, at)
			model.add_child(shoe)
			shoe.position = h.get("position", at + Vector3.DOWN * .061)
			shoe.scale = Vector3(.89, .78, .65)
	if "laser" not in equipped:
		return
	var unit := _add("laser")
	var socket := WeaponView.anchor(model, "laser")
	if socket != null:
		socket.add_child(unit)
	else:
		var muzzle := rig._apos("muzzle")
		var at := muzzle + Vector3.BACK * clampf(-muzzle.z * .37, .064, .36)
		var surface := WeaponView.seg_hit(rig._mesh, at + Vector3.LEFT * .16, at)
		model.add_child(unit)
		unit.position = surface.get("position", at + Vector3.LEFT * .014)
		unit.rotation.z = -PI * .5
		if rig._kind == "pistol":
			unit.scale *= .72
	var light := new()
	light._rig = rig
	light._source = WeaponView.anchor(unit, "emitter")
	unit.add_child(light)

static func _add(id: String) -> Node3D:
	var module := (load(MODELS % id) as PackedScene).instantiate() as Node3D
	module.name = "Attachment_" + id
	for surface: MeshInstance3D in module.find_children("*", "MeshInstance3D", true, false):
		surface.layers = ViewmodelRig.LAYER
		surface.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	return module

func _ready() -> void:
	_ray.collision_mask = 1 # world only (player bodies use 2)
	if _shader == null:
		_shader = Shader.new()
		_shader.code = LIGHT
	_beam = _quad(false)
	_dot = _quad(true)
	process_priority = 10

func _quad(spot: bool) -> MeshInstance3D:
	var m := MeshInstance3D.new()
	m.mesh = QuadMesh.new()
	var mat := ShaderMaterial.new()
	mat.shader = _shader
	mat.set_shader_parameter("spot", spot)
	m.material_override = mat
	m.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	m.layers = 1
	m.visible = false
	add_child(m)
	m.top_level = true
	return m

func _active() -> bool:
	return is_visible_in_tree() and is_instance_valid(_rig._world_cam) and is_instance_valid(_rig._vm_cam) \
			and _rig._act not in ["away", "throw", "bomb", "inspect", "draw", "shot", "dry"] and not _rig._act.begins_with("reload") \
			and _rig._sprint <= 0.12 and _rig._stance == "" and _rig._ads <= 0.55

func _physics_process(_delta: float) -> void:
	if not _active():
		_contact = false
		return
	var cam := _rig._world_cam
	_ray.from = cam.global_position
	_ray.to = _ray.from - cam.global_basis.z * RANGE_M
	var hit := cam.get_world_3d().direct_space_state.intersect_ray(_ray)
	_contact = not hit.is_empty()
	_distance = _ray.from.distance_to(hit["position"]) if _contact else RANGE_M

func _process(_delta: float) -> void:
	_dot.visible = false
	_beam.visible = false
	if not _active():
		return
	var cam := _rig._world_cam
	var vm := _rig._vm_cam
	var lens := vm.to_local(_source.global_position)
	if lens.z > -.025:
		return
	var em_fwd := (vm.global_basis.inverse() * (-_source.global_basis.z)).normalized()
	if em_fwd.dot(Vector3.FORWARD) < 0.90:
		return
	# Match the emitter's screen projection across the two fields of view onto a close near plane.
	# Redraw to the current sightline between physics steps, without another ray.
	const ORIGIN_Z := 0.22
	var depth := -lens.z
	var ratio := tan(deg_to_rad(cam.fov) * .5) / tan(deg_to_rad(vm.fov) * .5)
	var s := ORIGIN_Z / depth
	var origin := cam.to_global(Vector3(lens.x * ratio * s, lens.y * ratio * s, -ORIGIN_Z))
	var target := cam.global_position - cam.global_basis.z * _distance
	if _contact:
		var width := clampf(.021 + .014 * _distance, .021, 1.2)
		_dot.global_transform = Transform3D(cam.global_basis.scaled(Vector3.ONE * width), target + cam.global_basis.z * .004)
		_dot.visible = true
	if _distance <= ORIGIN_Z + 0.04:
		return
	var line := target - origin
	var side := line.cross(cam.global_position - origin).normalized()
	if side.is_zero_approx():
		return
	_beam.global_transform = Transform3D(Basis(side * .0026, line, side.cross(line).normalized()), (origin + target) * .5)
	_beam.visible = true
