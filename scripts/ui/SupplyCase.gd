class_name SupplyCase
extends Node3D
## Add to a UI SubViewport's 3D scene, then animate progress from 0 to 1.
## The cone is a single additive surface, with no light or shadow pass.
const SOURCE := "res://assets/models/ui/supply_case.glb"
const BEAM := """shader_type spatial;
render_mode unshaded, blend_add, depth_draw_never, shadows_disabled;
uniform vec4 tint : source_color;
void fragment() {
	float h = 1.0 - UV.y;
	float shaft = pow(0.5 + 0.5 * cos(UV.x * 87.9646), 8.0);
	float falloff = (1.0 - h) * (1.0 - h);
	ALBEDO = tint.rgb * 2.0;
	ALPHA = tint.a * falloff * (0.50 + 0.45 * shaft);
}"""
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

func _ready() -> void:
	var model := (load(SOURCE) as PackedScene).instantiate()
	add_child(model)
	_lid = model.find_child("lid", true, false)
	var cone := CylinderMesh.new()
	cone.bottom_radius = .104
	cone.top_radius = .224
	cone.height = .46
	cone.radial_segments = 24
	cone.rings = 1
	cone.cap_bottom = false
	cone.cap_top = false
	_material = ShaderMaterial.new()
	_material.shader = Shader.new()
	_material.shader.code = BEAM
	_beam = MeshInstance3D.new()
	_beam.mesh = cone
	_beam.material_override = _material
	_beam.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	model.find_child("anchor_light", true, false).add_child(_beam)
	_pose()

func _pose() -> void:
	if _lid == null:
		return
	_lid.rotation_degrees.x = -108.0 * progress
	var light := smoothstep(.29, .92, progress)
	_beam.visible = light > 0
	_beam.scale = Vector3(1.47, maxf(.01, light), .84)
	_beam.position.y = .23 * light
	_material.set_shader_parameter("tint", Color(rarity, light))
