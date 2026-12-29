class_name Stage3D
extends Control
## A small dark studio in its own world: one weapon in the air over a measuring floor. Drawn at the real pixel size of
## the control and only while it is on screen. Clear where nothing stands, so large type can lie behind the weapon.

const PARTS := {"scope": "anchor_eye", "muzzle": "anchor_muzzle", "mag": "anchor_mag", "bolt": "part_bolt", "grip": "anchor_grip"}
const THROWABLES := ["flash", "smoke", "molly"]

var fill := 0.86 # how much of the control's width a weapon takes
var length_mm := 0

var _vp: SubViewport
var _view: TextureRect
var _pivot: Node3D
var _cam: Camera3D
var _rim: DirectionalLight3D
var _ground: MeshInstance3D
var _ground_mat: ShaderMaterial
var _wire: MeshInstance3D
var _wire_mat: ShaderMaterial
var _model: Node3D
var _old: Node3D # the finish before this one, while the lines go over it
var _box := AABB()
var _path := ""
var _id := ""
var _yaw := 0.0
var _yaw_v := 0.0
var _tilt := 0.0
var _idle := 9.0
var _clock := 0.0
var _cache: Dictionary = {}

func _ready() -> void:
	mouse_filter = Control.MOUSE_FILTER_IGNORE
	_vp = SubViewport.new()
	_vp.own_world_3d = true
	_vp.transparent_bg = true
	_vp.msaa_3d = Viewport.MSAA_4X
	_vp.render_target_update_mode = SubViewport.UPDATE_DISABLED
	add_child(_vp)
	var sky := Sky.new()
	var sky_mat := ShaderMaterial.new()
	sky_mat.shader = load("res://assets/ui/studio.gdshader")
	sky.sky_material = sky_mat
	sky.radiance_size = Sky.RADIANCE_SIZE_256
	sky.process_mode = Sky.PROCESS_MODE_QUALITY
	var env := Environment.new()
	env.background_mode = Environment.BG_COLOR
	env.background_color = Color(0, 0, 0, 0)
	env.sky = sky
	env.ambient_light_source = Environment.AMBIENT_SOURCE_SKY
	env.ambient_light_energy = 1.0
	env.reflected_light_source = Environment.REFLECTION_SOURCE_SKY
	env.tonemap_mode = Environment.TONE_MAPPER_FILMIC
	env.tonemap_white = 1.6
	var we := WorldEnvironment.new()
	we.environment = env
	_vp.add_child(we)
	_sun(Vector3(-42, 28, 0), Color(1.0, 0.93, 0.84), 2.1, true)
	_sun(Vector3(-8, -62, 0), Color(0.72, 0.80, 0.92), 0.35)
	_rim = _sun(Vector3(-22, 158, 0), UI.ACCENT, 2.6)
	_cam = Camera3D.new()
	_cam.fov = 24.0
	_vp.add_child(_cam)
	_pivot = Node3D.new()
	_vp.add_child(_pivot)
	_ground = MeshInstance3D.new()
	var plane := PlaneMesh.new()
	plane.size = Vector2(2, 2)
	_ground.mesh = plane
	_ground_mat = ShaderMaterial.new()
	_ground_mat.shader = load("res://assets/ui/floor.gdshader")
	_ground.material_override = _ground_mat
	_ground.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	_vp.add_child(_ground)
	_wire = MeshInstance3D.new()
	_wire_mat = ShaderMaterial.new()
	_wire_mat.shader = load("res://assets/ui/wire.gdshader")
	_wire.material_override = _wire_mat
	_wire.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	_wire.visible = false
	_pivot.add_child(_wire)
	_view = TextureRect.new()
	_view.texture = _vp.get_texture()
	_view.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
	_view.stretch_mode = TextureRect.STRETCH_SCALE
	_view.mouse_filter = Control.MOUSE_FILTER_IGNORE
	add_child(_view)
	UI.full(_view)
	resized.connect(_fit)
	visibility_changed.connect(_fit)
	_fit()
	UI.only_when_shown(self)

func _sun(turned: Vector3, color: Color, energy: float, shadow: bool = false) -> DirectionalLight3D:
	var l := DirectionalLight3D.new()
	l.rotation_degrees = turned
	l.light_color = color
	l.light_energy = energy
	l.shadow_enabled = shadow
	_vp.add_child(l)
	return l

func _fit() -> void:
	var px := Vector2i((size * UI.scale).max(Vector2(16, 16)))
	if _vp.size != px:
		_vp.size = px
	var on := is_visible_in_tree()
	_vp.render_target_update_mode = SubViewport.UPDATE_ALWAYS if on else SubViewport.UPDATE_DISABLED
	_vp.process_mode = Node.PROCESS_MODE_INHERIT if on else Node.PROCESS_MODE_DISABLED
	if _model != null:
		_frame()

static func _aabb(node: Node3D, xf: Transform3D = Transform3D.IDENTITY) -> AABB:
	var out := AABB()
	var first := true
	for mi: MeshInstance3D in node.find_children("*", "MeshInstance3D", true, false):
		var at: Node = mi
		var m := Transform3D.IDENTITY
		while at != node:
			m = (at as Node3D).transform * m
			at = at.get_parent()
		var b := xf * m * mi.get_aabb()
		out = b if first else out.merge(b)
		first = false
	return out

func _swap(path: String) -> bool:
	if path == _path:
		return _model != null
	_path = path
	if _model != null:
		_model.queue_free()
		_model = null
	_wire.visible = false
	if not ResourceLoader.exists(path):
		return false
	if not _cache.has(path):
		_cache[path] = load(path)
	return _cache[path] != null

## A weapon, side on with its muzzle to the right, or a throwable. Drawn in lines first, a new finish over the old one.
func show_weapon(id: String, finish: String = "") -> void:
	var path := "res://assets/models/weapons/%s.glb" % id if id in THROWABLES else WeaponDB.get_model_path(id, finish)
	if path == _path:
		return
	var fresh := id != _id
	if is_instance_valid(_old):
		_old.queue_free()
	_old = null
	if not fresh and _model != null: # another finish: the old one stays until the lines have gone over it
		_old = _model
		_old.visible = true
		_model = null
	if not _swap(path):
		return
	_pivot.position = Vector3.ZERO
	_model = (_cache[path] as PackedScene).instantiate()
	_pivot.add_child(_model)
	_box = _aabb(_model)
	length_mm = int(round(maxf(_box.size.z, _box.size.y) * 1000.0))
	_model.position = -_box.get_center()
	_rim.light_color = UI.ACCENT
	_id = id
	if fresh:
		_yaw = 0.0
		_tilt = 0.0
		_idle = 9.0
	_draw_in()
	_frame()

func _draw_in() -> void:
	var lines := "res://assets/ui/wire/%s.res" % WeaponDB.model_of(_id)
	if Motion.still() or not ResourceLoader.exists(lines):
		if _old != null:
			_old.queue_free()
		return
	_wire.mesh = load(lines)
	_wire.position = _model.position
	_wire_mat.set_shader_parameter("muzzle", _box.position.z)
	_wire_mat.set_shader_parameter("butt", _box.end.z)
	_wire.visible = true
	var m := _model
	m.visible = false
	var tw := Motion.tween(self, "wire")
	tw.tween_method(func(v: float) -> void:
		_wire_mat.set_shader_parameter("sweep", v)
		_wire_mat.set_shader_parameter("fade", 1.0), -0.1, 1.1, 0.14)
	tw.tween_callback(func() -> void:
		if is_instance_valid(_old):
			_old.queue_free()
		if is_instance_valid(m):
			m.visible = true)
	tw.tween_method(func(v: float) -> void: _wire_mat.set_shader_parameter("fade", v), 1.0, 0.0, 0.14)
	tw.tween_callback(func() -> void: _wire.visible = false)

## The camera stands so that the weapon takes `fill` of the width, or most of the height if it is a tall thing.
func _frame() -> void:
	var tall := tan(deg_to_rad(_cam.fov) * 0.5)
	var wide := tall * maxf(size.x, 1.0) / maxf(size.y, 1.0) # (asked before it has a size: far away, but not infinitely)
	var away := maxf(_box.size.z * 0.5 / (wide * fill), _box.size.y * 0.5 / (tall * 0.62)) + _box.size.x * 0.5
	_cam.position = Vector3(0, away * 0.16, away * 0.987)
	_cam.look_at(Vector3.ZERO)
	var r := maxf(_box.size.z * 0.86, _box.size.y * 1.1)
	_ground.position.y = -_box.size.y * 0.5 - _box.size.z * 0.10
	_ground.scale = Vector3(r, 1, r)
	_ground_mat.set_shader_parameter("radius", 1.0)
	_ground.visible = true

## Pixels of mouse movement: turns what is on show.
func turn(delta: Vector2) -> void:
	_idle = 0.0
	_yaw_v = delta.x * 0.008
	_yaw += _yaw_v
	_tilt = clampf(_tilt + delta.y * 0.005, -0.5, 0.5)

## Where the named parts of the weapon are on this control, those it has.
func anchors() -> Dictionary:
	var out := {}
	if _model == null:
		return out
	for k: String in PARTS:
		var n := _model.find_child(PARTS[k], true, false) as Node3D
		if n == null:
			continue
		var at := n.global_position
		if k == "scope":
			at += _model.global_basis * Vector3(0, 0.0, -0.17) # from the eye forward into the glass
		out[k] = _cam.unproject_position(at) / UI.scale
	var low := -_box.size.y * 0.5
	out["front"] = _cam.unproject_position(_pivot.global_transform * Vector3(0, low, -_box.size.z * 0.5)) / UI.scale
	out["back"] = _cam.unproject_position(_pivot.global_transform * Vector3(0, low, _box.size.z * 0.5)) / UI.scale
	return out

## Which way it is turned, in degrees: 0 to 360 round, and up or down.
func bearing() -> float:
	return wrapf(rad_to_deg(_yaw + 0.22), 0.0, 360.0)

func pitch() -> float:
	return rad_to_deg(_tilt)

func _process(delta: float) -> void:
	if _model == null:
		return
	_clock += delta
	_idle += delta
	_yaw_v *= exp(-5.0 * delta)
	if _idle > 0.05:
		_yaw += _yaw_v
	if _idle > 2.5: # let go: it drifts back to its best side
		_yaw = lerpf(wrapf(_yaw, -PI, PI), 0.0, 1.0 - exp(-1.2 * delta))
		_tilt = lerpf(_tilt, 0.0, 1.0 - exp(-1.2 * delta))
	var sway := 0.0 if Motion.still() else 1.0
	_pivot.basis = Basis(Vector3.RIGHT, _tilt + sin(_clock * 0.41) * 0.03 * sway) * Basis(Vector3.UP, -PI * 0.5 + 0.22 + _yaw + sin(_clock * 0.33) * 0.13 * sway)
	_ground_mat.set_shader_parameter("turned", _yaw)
