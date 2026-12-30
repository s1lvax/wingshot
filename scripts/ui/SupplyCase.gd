class_name SupplyCase
extends Node3D
## Add to a UI SubViewport's 3D scene, then animate progress from 0 to 1.
## The cone is a single additive surface, with no light or shadow pass.
const SOURCE := "res://assets/models/ui/supply_case.glb"
const BEAM := preload("res://shaders/case_beam.gdshader")
var _lid: Node3D
var _beam: MeshInstance3D
var _material: ShaderMaterial
var rarity := Color("#ffa526"):
	set(value):
		rarity = value
		_pose()
var progress := 0.0:
	set(value):
		progress = clampf(value, 0, 1)
		_pose()
var prism := 0.0: # 1 = the light of a Prestige Vault, whatever the rarity
	set(value):
		prism = value
		_pose()

func _ready() -> void:
	var model := (load(SOURCE) as PackedScene).instantiate()
	add_child(model)
	_lid = model.find_child("lid", true, false)
	_beam = beam(.104, .224, .46)
	_material = _beam.material_override
	model.find_child("anchor_light", true, false).add_child(_beam)
	_pose()

## The cone of light, standing on its middle. Its shader takes `tint`, `prism` and `motion_scale`.
static func beam(foot: float, top: float, tall: float) -> MeshInstance3D:
	var cone := CylinderMesh.new()
	cone.bottom_radius = foot
	cone.top_radius = top
	cone.height = tall
	cone.radial_segments = 48
	cone.rings = 6
	cone.cap_bottom = false
	cone.cap_top = false
	var light := MeshInstance3D.new()
	light.mesh = cone
	light.material_override = ShaderMaterial.new()
	(light.material_override as ShaderMaterial).shader = BEAM
	light.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	return light

func _pose() -> void:
	if _lid == null:
		return
	_lid.rotation_degrees.x = -108.0 * progress
	var light := smoothstep(.29, .92, progress)
	_beam.visible = light > 0
	_beam.scale = Vector3(1.47, maxf(.01, light), .84)
	_beam.position.y = .23 * light
	_material.set_shader_parameter("tint", Color(rarity, light))
	_material.set_shader_parameter("prism", prism)
	_material.set_shader_parameter("motion_scale", 0.0 if Motion.still() else 1.0)
