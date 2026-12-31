class_name ViewFx
extends Node3D

# First-person effects that live with the weapon on the viewmodel layer: the muzzle flash and its light on the
# hands, the smoke that hangs at the muzzle, brass tipped out of the revolver; and the materials of the arms.

const LAYER := 2
const FLASH_SHADER := "
shader_type spatial;
render_mode unshaded, blend_add, cull_disabled, depth_draw_never, shadows_disabled;
uniform float life = 0.0;      // 1 at the shot, 0 when gone
uniform float seed = 0.0;
uniform float spikes = 5.0;
uniform vec3 tint : source_color = vec3(1.0, 0.72, 0.36);
void fragment() {
	vec2 p = UV * 2.0 - 1.0;
	float r = length(p);
	float a = atan(p.y, p.x);
	float star = pow(abs(cos(a * spikes * 0.5 + seed)), 6.0) * 0.75 + pow(abs(cos(a * (spikes + 2.0) * 0.5 + seed * 2.7)), 14.0) * 0.5;
	float core = smoothstep(0.42, 0.0, r);
	float rays = smoothstep(1.0, 0.05, r / (0.25 + star)) * 0.9;
	float v = (core * 1.6 + rays) * life * life;
	ALBEDO = mix(tint, vec3(1.0, 0.97, 0.88), core) * v * 3.2;
	ALPHA = clamp(v, 0.0, 1.0);
}
"
const SMOKE_SHADER := "
shader_type spatial;
render_mode blend_mix, cull_disabled, depth_draw_never, shadows_disabled, diffuse_lambert_wrap, specular_disabled;
varying flat float seed;       // every puff has an outline of its own: all alike they look like leaves
void vertex() {
	MODELVIEW_MATRIX = VIEW_MATRIX * mat4(INV_VIEW_MATRIX[0], INV_VIEW_MATRIX[1], INV_VIEW_MATRIX[2], MODEL_MATRIX[3]);
	MODELVIEW_MATRIX = MODELVIEW_MATRIX * mat4(vec4(length(MODEL_MATRIX[0].xyz), 0.0, 0.0, 0.0), vec4(0.0, length(MODEL_MATRIX[1].xyz), 0.0, 0.0), vec4(0.0, 0.0, length(MODEL_MATRIX[2].xyz), 0.0), vec4(0.0, 0.0, 0.0, 1.0));
	MODELVIEW_NORMAL_MATRIX = mat3(MODELVIEW_MATRIX);
	seed = float(INSTANCE_ID);
}
void fragment() {
	vec2 p = UV * 2.0 - 1.0;
	float r = length(p);
	float a = atan(p.y, p.x);
	float wob = sin(a * 2.0 + seed * 2.4) * 0.08 + sin(a * 3.0 + seed * 4.1 + COLOR.r * 4.0) * 0.04;
	ALBEDO = vec3(0.62, 0.60, 0.57);
	ALPHA = smoothstep(1.0, 0.15, r + wob) * COLOR.a * 0.34;
}
"

var _muzzle: Node3D
var _flash: Array[MeshInstance3D] = []
var _flash_mat: Array[ShaderMaterial] = []
var _light: OmniLight3D
var _smoke: CPUParticles3D
var _life := 0.0
var _power := 1.0
var _lit := 1.0
var _brass: Array = []

func _ready() -> void:
	var sh := Shader.new()
	sh.code = FLASH_SHADER
	for i in 3:
		var mi := MeshInstance3D.new()
		var q := QuadMesh.new()
		q.size = Vector2(0.34, 0.34) if i < 2 else Vector2(0.20, 0.20)
		mi.mesh = q
		var m := ShaderMaterial.new()
		m.shader = sh
		m.set_shader_parameter("spikes", [5.0, 3.0, 7.0][i])
		mi.material_override = m
		mi.layers = LAYER
		mi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
		mi.visible = false
		add_child(mi)
		_flash.append(mi)
		_flash_mat.append(m)
	_light = OmniLight3D.new()
	_light.light_color = Color(1.0, 0.74, 0.42)
	_light.omni_range = 2.2
	_light.omni_attenuation = 1.4
	_light.light_energy = 0.0
	_light.light_cull_mask = LAYER
	_light.layers = LAYER
	_light.shadow_enabled = false
	add_child(_light)
	_smoke = CPUParticles3D.new()
	_smoke.emitting = false
	_smoke.one_shot = true
	_smoke.amount = 14
	_smoke.lifetime = 1.3
	_smoke.explosiveness = 0.82
	_smoke.local_coords = false
	_smoke.direction = Vector3(0, 0.25, -1)
	_smoke.spread = 24.0
	_smoke.initial_velocity_min = 0.25
	_smoke.initial_velocity_max = 1.1
	_smoke.gravity = Vector3(0, 0.22, 0)
	_smoke.damping_min = 1.6
	_smoke.damping_max = 2.6
	_smoke.scale_amount_min = 0.09                       # (wide enough to run into each other, and so thin that they hide no more than small ones)
	_smoke.scale_amount_max = 0.17
	_smoke.color = Color(1, 1, 1, 0.42)
	var grow := Curve.new()
	grow.add_point(Vector2(0, 0.35)); grow.add_point(Vector2(1, 1.9))
	_smoke.scale_amount_curve = grow
	var fade := Gradient.new()
	fade.set_color(0, Color(1, 1, 1, 0.0)); fade.add_point(0.08, Color(0.6, 1, 1, 0.9)); fade.set_color(2, Color(0.2, 1, 1, 0.0))
	_smoke.color_ramp = fade
	var qm := QuadMesh.new()
	var sm := ShaderMaterial.new()
	var ssh := Shader.new()
	ssh.code = SMOKE_SHADER
	sm.shader = ssh
	qm.material = sm
	_smoke.mesh = qm
	_smoke.layers = LAYER
	_smoke.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	add_child(_smoke)
	_build_sparks()
	_build_rag()

# ---- the molly's burning rag and the lighter: the fire's own flame shader on a small sheet, and a warm glow without shadows ------

var _rag_mat: ShaderMaterial
var _rag_glow: OmniLight3D
var _rag_t := 0.0                                        # the flames' clock
var _rag_from := 0.0                                     # when the rag caught

func _build_rag() -> void:
	var fn := FastNoiseLite.new()
	fn.noise_type = FastNoiseLite.TYPE_SIMPLEX_SMOOTH
	fn.frequency = 0.028
	fn.fractal_octaves = 3
	var noise := NoiseTexture2D.new()
	noise.width = 128
	noise.height = 128
	noise.seamless = true
	noise.noise = fn
	_rag_mat = ShaderMaterial.new()
	_rag_mat.shader = load("res://shaders/fx_flame.gdshader")
	_rag_mat.set_shader_parameter("noise_tex", noise)
	_rag_mat.set_shader_parameter("bright", UtilityTunables.FLAME_BRIGHT)

# A small flame, its foot at `at`. It hangs on `on`, so it is hidden and freed with it. `ago`: how long it has burned already
func flame(on: Node3D, called: String, at: Vector3, size: Vector2, ago: float) -> void:
	var quad := QuadMesh.new()
	quad.material = _rag_mat
	var sheet := MultiMesh.new()                         # one sheet; the shader reads its times from the instance
	sheet.transform_format = MultiMesh.TRANSFORM_3D
	sheet.use_custom_data = true
	sheet.mesh = quad
	sheet.instance_count = 1
	sheet.set_instance_transform(0, Transform3D(Basis.from_scale(Vector3(size.x, size.y, 1.0)), Vector3.ZERO))
	sheet.set_instance_custom_data(0, Color(0.37, _rag_t - ago, _rag_t + 60000.0, 0.0))     # seed, catches at, dies at
	var mi := MultiMeshInstance3D.new()
	mi.name = called
	mi.multimesh = sheet
	mi.position = at
	mi.layers = LAYER
	mi.extra_cull_margin = 1.0
	mi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	on.add_child(mi)

# Flame and sparks, as a throwable will want them, on a speck that is drawn once (ViewmodelRig.warm_up)
func warm_up(speck: Node3D) -> void:
	flame(speck, "Flame", Vector3.ZERO, Vector2.ONE * 0.1, 0.3)
	var mi := MeshInstance3D.new()
	mi.mesh = _sparks.mesh
	mi.layers = LAYER
	speck.add_child(mi)

# The rag is several tongues in one sheet: they stand on each other, and bend over away from wherever the bottle is carried
func light_rag(bottle: Node3D) -> void:
	flame(bottle, "RagFlame", UtilityTunables.RAG_AT, Vector2.ONE, 0.20)
	_rag = bottle.get_node("RagFlame") as MultiMeshInstance3D
	_rag.multimesh.instance_count = UtilityTunables.TONGUES.size()
	for i in UtilityTunables.TONGUES.size():
		_rag.multimesh.set_instance_custom_data(i, Color(UtilityTunables.TONGUES[i][3], _rag_t - 0.20 + 0.05 * i, _rag_t + 60000.0, 0.0))
	_rag_glow = _small_light(bottle, "RagGlow", UtilityTunables.RAG_AT + Vector3(-0.024, 0.022, 0.0), 0.34)
	_rag_from = _rag_t
	_rag_was = Vector3.ZERO
	draught.snap(Vector3.ZERO)
	_burn(0.0)

# the flame of a lighter, and its light on the thumb
func light_lighter(lighter: Node3D) -> void:
	flame(lighter, "Flame", UtilityTunables.LIGHTER_FLAME, UtilityTunables.LIGHTER_SIZE, 0.3)
	_small_light(lighter.get_node("Flame") as Node3D, "Glow", Vector3(0.0, 0.016, 0.0), 0.16).light_energy = 0.55

func _small_light(on: Node3D, called: String, at: Vector3, reach: float) -> OmniLight3D:
	var l := OmniLight3D.new()
	l.name = called
	l.position = at
	l.light_color = Color(1.0, 0.50, 0.16)
	l.omni_range = reach
	l.light_energy = 0.0
	l.shadow_enabled = false
	l.light_cull_mask = LAYER
	l.layers = LAYER
	on.add_child(l)
	return l

var draught := Spring3.new(UtilityTunables.DRAUGHT_BACK[0], UtilityTunables.DRAUGHT_BACK[1])      # how far the top of the flame is off, in the world
var flare := 0.0                                         # 1 when the rag catches, gone in a moment
var _rag: MultiMeshInstance3D
var _rag_was := Vector3.ZERO
var _embers: CPUParticles3D

func _burn(delta: float) -> void:
	var since := _rag_t - _rag_from
	flare = smoothstep(0.0, 0.05, since) * exp(-maxf(0.0, since - 0.05) / UtilityTunables.FLARE_SEC)
	# two lamps' worth of flicker out of one: a slow breath and a quick gutter, never in step
	var gutter := 0.78 + 0.14 * sin(_rag_t * 21.0) * sin(_rag_t * 8.3 + 1.0) + 0.08 * sin(_rag_t * 37.0)
	_rag_glow.light_energy = (0.62 * smoothstep(0.0, 0.3, since) + 0.95 * flare) * gutter
	if not is_instance_valid(_rag) or not _rag.is_inside_tree():
		return
	var at := _rag.global_position
	if delta > 0.0:
		var v := ((at - _rag_was) / delta).limit_length(9.0) if _rag_was != Vector3.ZERO and at.distance_to(_rag_was) < 1.0 else Vector3.ZERO
		_rag_was = at
		draught.step((-v * UtilityTunables.DRAUGHT).limit_length(UtilityTunables.DRAUGHT_MOST), delta)
	var into := _rag.global_basis.inverse()
	var bent := draught.value.limit_length(UtilityTunables.DRAUGHT_MOST * 1.3)
	var big := 1.0 + UtilityTunables.FLARE * flare
	for i in UtilityTunables.TONGUES.size():
		var t: Array = UtilityTunables.TONGUES[i]
		var high := float(t[0]) * big
		var share := clampf(float(t[0]) / 0.046, 0.0, 1.0) * 0.75 + (0.35 if i == 3 else 0.0)
		var low := 1.0 - 4.0 * bent.length() * (1.0 - 0.5 * share)      # (blown over, it is no longer as tall)
		_rag.multimesh.set_instance_transform(i, Transform3D(Basis.from_scale(Vector3(float(t[1]) * lerpf(1.0, big, 0.7), float(t[2]) * big * low, 1.0)), into * (bent * share + Vector3(0.0, high * low, 0.0))))
	var on := _rag.is_visible_in_tree()
	if _embers.emitting != on:
		_embers.emitting = on
	if on:
		_embers.global_transform = Transform3D(Basis.IDENTITY, at + bent * 0.4 + Vector3(0.0, 0.03, 0.0))

# how brightly a rag burns now, 0: none does
func rag_light() -> float:
	return _rag_glow.light_energy if is_instance_valid(_rag_glow) else 0.0

func attach(muzzle: Node3D) -> void:
	_muzzle = muzzle

# `aside`: metres to the right of the muzzle's middle; `lit`: how much of its light falls on weapon and hands, from `ahead`
# metres in front of the muzzle (over the end of a barrel; between open rails that burns their faces white)
func flash(power: float, aside: float = 0.0, lit: float = 1.0, ahead: float = -0.02) -> void:
	if _muzzle == null or not is_instance_valid(_muzzle) or power <= 0.0:
		return
	_power = power
	_lit = lit
	_life = 1.0
	var at := _muzzle_xf() * Transform3D(Basis.IDENTITY, Vector3(aside, 0, 0))
	for i in _flash.size():
		var mi := _flash[i]
		mi.visible = true
		var size := power * randf_range(0.85, 1.25)
		# two crossed sheets along the barrel and one facing the eye
		var b := Basis(Vector3.BACK, randf() * TAU)
		if i == 0:
			b = Basis(Vector3.UP, PI * 0.5) * Basis(Vector3.BACK, randf_range(-0.4, 0.4))
		elif i == 1:
			b = Basis(Vector3.RIGHT, PI * 0.5) * Basis(Vector3.BACK, randf_range(-0.4, 0.4))
		mi.transform = at * Transform3D(b.scaled(Vector3.ONE * size), Vector3(0, 0, -0.05 * power if i < 2 else -0.02))
		_flash_mat[i].set_shader_parameter("seed", randf() * 10.0)
	_light.transform = at * Transform3D(Basis.IDENTITY, Vector3(0, 0.03, -ahead))
	_smoke.transform = at
	_smoke.amount = int(10 + 8 * power)
	_smoke.restart()
	_smoke.emitting = true

func _muzzle_xf() -> Transform3D:
	# the muzzle in this node's parent space (the weapon pivot)
	var t := _muzzle.transform
	var p := _muzzle.get_parent()
	while p != null and p != get_parent():
		if p is Node3D:
			t = (p as Node3D).transform * t
		p = p.get_parent()
	return t

# the revolver's empties, out of their chambers together. `cylinder`: its place in the rig's space
func drop_brass(cylinder: Transform3D, count: int) -> void:
	for i in count:
		var a := TAU * i / 6.0
		_case("case", Transform3D(cylinder.basis, cylinder * Vector3(cos(a) * 0.014, sin(a) * 0.014, 0.034)),
			cylinder.basis.z.normalized() * randf_range(0.45, 0.75) + Vector3(randf_range(-0.12, 0.10), randf_range(-0.05, 0.10), randf_range(-0.05, 0.10)))

# a rifle's, thrown out by the bolt at about `v`
func eject_case(model: Node3D, at: Vector3, size: float = 1.45, v: Vector3 = Vector3(0.85, 1.35, -0.05), kind: String = "case_rifle") -> void:
	var rig := get_parent().get_parent() as Node3D
	_case(kind, rig.global_transform.affine_inverse() * model.global_transform * Transform3D(Basis.from_scale(Vector3.ONE * size), at),
		v * randf_range(0.85, 1.15) + Vector3(randf_range(-0.1, 0.1), randf_range(-0.1, 0.1), randf_range(-0.12, 0.12)))

# an empty magazine: the part itself stays with the weapon, what falls is a copy of it
func drop_part(part: Node3D, v: Vector3, spin: Vector3 = Vector3.ZERO) -> void:
	var copy := part.duplicate() as Node3D
	get_parent().get_parent().add_child(copy)
	copy.global_transform = part.global_transform
	_brass.append({"node": copy, "v": v, "spin": spin if spin != Vector3.ZERO else Vector3(randf_range(-5, -2), randf_range(-2, 2), randf_range(1, 4)), "t": 0.0})

# two shells modelled as one part: each half of it flies on its own, a little apart
func spill(part: Node3D, v: Vector3) -> void:
	var pair := (part as MeshInstance3D).mesh
	for side: float in [-1.0, 1.0]:
		var key := "%d %d" % [pair.get_instance_id(), side]
		if not _case_mesh.has(key):
			_case_mesh[key] = _half(pair, side)
		var mi := MeshInstance3D.new()
		mi.mesh = _case_mesh[key]
		mi.layers = LAYER
		get_parent().get_parent().add_child(mi)
		mi.global_transform = part.global_transform * Transform3D(Basis.IDENTITY, pair.get_aabb().get_center() + Vector3(side * pair.get_aabb().size.x * 0.25, 0, 0))
		_brass.append({"node": mi, "v": v * randf_range(0.88, 1.12) + Vector3(side * randf_range(0.25, 0.45), randf_range(-0.1, 0.1), 0), "spin": Vector3(randf_range(9, 17), randf_range(-5, 5), -side * randf_range(2, 7)), "t": 0.0})

# what lies on one side of a mesh's middle, about its own centre
static func _half(whole: Mesh, side: float) -> Mesh:
	var a := whole.surface_get_arrays(0)
	var box := whole.get_aabb()
	var mid := box.get_center()
	var v: PackedVector3Array = a[Mesh.ARRAY_VERTEX]
	var keep := PackedInt32Array()
	for i: int in a[Mesh.ARRAY_INDEX]:
		if (v[i].x - mid.x) * side > 0.0:
			keep.append(i)
	a[Mesh.ARRAY_INDEX] = keep
	a[Mesh.ARRAY_VERTEX] = Transform3D(Basis.IDENTITY, -mid - Vector3(side * box.size.x * 0.25, 0, 0)) * v
	var out := ArrayMesh.new()
	out.add_surface_from_arrays(Mesh.PRIMITIVE_TRIANGLES, a)
	out.surface_set_material(0, whole.surface_get_material(0))
	return out

# ---- a weapon with coils: their light on the hands, and the heat they blow off --------------------------------------

var _warmth: OmniLight3D
var _steam: CPUParticles3D
var _sparks: CPUParticles3D

# `at`: in the weapon pivot's space. how: 0 = nothing
func warm(at: Vector3, how: float) -> void:
	if _warmth == null:
		if how <= 0.0:
			return
		_warmth = OmniLight3D.new()
		_warmth.light_color = Color(1.0, 0.56, 0.16)
		_warmth.omni_range = 0.34
		_warmth.light_cull_mask = LAYER
		_warmth.shadow_enabled = false
		add_child(_warmth)
	_warmth.visible = how > 0.02
	_warmth.position = at + Vector3(0, 0.045, 0.03)
	_warmth.light_energy = minf(0.32 * how, 1.6)

func vent(at: Transform3D, how: float) -> void:
	if _steam == null:
		_steam = _smoke.duplicate()
		_steam.explosiveness = 0.55
		_steam.direction = Vector3(0, 1, 0)
		_steam.gravity = Vector3(0, 0.5, 0)
		_steam.damping_min = 0.7
		_steam.damping_max = 1.4
		_steam.scale_amount_min = 0.045
		_steam.emission_shape = CPUParticles3D.EMISSION_SHAPE_BOX
		add_child(_steam)
	# never so thick that the hands' work is lost behind it
	_steam.transform = at
	_steam.amount = int(6 + 22 * how)
	_steam.lifetime = 0.42 + 0.28 * how
	_steam.spread = 16.0 + 32.0 * how
	_steam.scale_amount_max = 0.060 + 0.045 * how
	_steam.color = Color(1, 1, 1, 0.45 + 0.2 * how)
	_steam.emission_box_extents = Vector3(0.010, 0.006, 0.010 + 0.03 * how)
	_steam.initial_velocity_min = 0.10 + 0.15 * how
	_steam.initial_velocity_max = 0.15 + how
	_steam.restart()
	_steam.emitting = true
	if how >= 1.0:                                       # (a wisp has no sparks in it)
		spark(at)

const SPARK := Color(1.0, 0.72, 0.30)

func _build_sparks() -> void:
	_sparks = CPUParticles3D.new()
	_sparks.emitting = false
	_sparks.one_shot = true
	_sparks.amount = 16
	_sparks.lifetime = 0.34
	_sparks.explosiveness = 0.95
	_sparks.local_coords = false
	_sparks.direction = Vector3(0, 1, 0)
	_sparks.spread = 80.0
	_sparks.gravity = Vector3(0, -6.0, 0)
	_sparks.particle_flag_align_y = true
	_sparks.scale_amount_min = 0.5
	var q := QuadMesh.new()
	q.size = Vector2(0.0016, 0.011)
	var m := StandardMaterial3D.new()
	m.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	m.cull_mode = BaseMaterial3D.CULL_DISABLED
	m.albedo_color = SPARK
	q.material = m
	_sparks.mesh = q
	_sparks.layers = LAYER
	_sparks.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	add_child(_sparks)
	_embers = _sparks.duplicate() as CPUParticles3D      # what a burning rag sheds: few, slow, and they rise
	_embers.one_shot = false
	_embers.explosiveness = 0.0
	_embers.randomness = 0.8
	_embers.amount = 9
	_embers.lifetime = 0.62
	_embers.spread = 34.0
	_embers.gravity = Vector3(0, 0.55, 0)
	_embers.initial_velocity_min = 0.10
	_embers.initial_velocity_max = 0.34
	_embers.scale_amount_min = 0.35
	_embers.scale_amount_max = 0.75
	_embers.emission_shape = CPUParticles3D.EMISSION_SHAPE_SPHERE
	_embers.emission_sphere_radius = 0.012
	add_child(_embers)

# `at`: in the weapon pivot's space
func spark(at: Transform3D, count: int = 16, hard: float = 1.0, tint: Color = SPARK) -> void:
	((_sparks.mesh as QuadMesh).material as StandardMaterial3D).albedo_color = tint
	_sparks.transform = at
	_sparks.amount = count
	_sparks.initial_velocity_min = 0.7 * hard
	_sparks.initial_velocity_max = 2.3 * hard
	_sparks.restart()
	_sparks.emitting = true

static var _case_mesh: Dictionary[String, Mesh] = {}

# `at`: in the rig's space, where the empties fall: with the eye, not with the weapon
func _case(kind: String, at: Transform3D, v: Vector3) -> void:
	if not _case_mesh.has(kind):
		var one := (load("res://assets/models/weapons/%s.glb" % kind) as PackedScene).instantiate()
		_case_mesh[kind] = (one.find_children("*", "MeshInstance3D", true, false)[0] as MeshInstance3D).mesh
		one.free()
	var mi := MeshInstance3D.new()
	mi.mesh = _case_mesh[kind]
	mi.layers = LAYER
	get_parent().get_parent().add_child(mi)
	mi.transform = at
	_brass.append({"node": mi, "v": v, "spin": Vector3(randf_range(-14, 14), randf_range(-14, 14), randf_range(-14, 14)), "t": 0.0})

func update(delta: float) -> void:
	if _life > 0.0:
		_life = maxf(0.0, _life - delta / 0.055)
		for i in _flash.size():
			_flash_mat[i].set_shader_parameter("life", _life)
			_flash[i].visible = _life > 0.0
	_light.light_energy = move_toward(_light.light_energy, 0.0, delta * 60.0) if _life <= 0.0 else 5.5 * _power * _lit
	for b: Dictionary in _brass:
		var n: Node3D = b["node"]
		b["t"] += delta
		b["v"] += Vector3(0, -6.5, 0) * delta
		n.position += (b["v"] as Vector3) * delta
		n.rotate_object_local((b["spin"] as Vector3).normalized(), (b["spin"] as Vector3).length() * delta)
		if b["t"] > 1.1:
			n.queue_free()
	if not _brass.is_empty():
		_brass = _brass.filter(func(b: Dictionary) -> bool: return b["t"] <= 1.1)
	_rag_t += delta
	_rag_mat.set_shader_parameter("now", _rag_t)
	if is_instance_valid(_rag_glow):
		_burn(delta)
	elif _embers.emitting:
		_embers.emitting = false

# ---- the lens' own environment: the world's light and sky without the passes a weapon at arm's length cannot use --

static func lens_environment(world: Environment) -> Environment:
	var e: Environment = world.duplicate()
	e.fog_enabled = false
	e.volumetric_fog_enabled = false
	e.ssao_enabled = false
	e.ssil_enabled = false
	e.ssr_enabled = false
	e.sdfgi_enabled = false
	e.glow_enabled = false
	return e

# ---- arm materials ----------------------------------------------------------------------------------------------

const SUIT := preload("res://scripts/weapons/view/arm_suit.gdshader")
const SIDE_COLOUR := {"attack": Color(0.02, 0.30, 0.38), "defend": Color(0.62, 0.21, 0.025)}      # the stripe on the sleeve
# Each operator's dyes (linear light, and low: the sun on the arms is strong)
const LOOKS := {
	"veto": {"glove": Color(0.034, 0.037, 0.042), "sleeve": Color(0.066, 0.073, 0.082), "strap": Color(0.020, 0.022, 0.025), "plate": Color(0.055, 0.062, 0.070)},
	"radar": {"glove": Color(0.105, 0.062, 0.033), "sleeve": Color(0.250, 0.185, 0.105), "strap": Color(0.060, 0.038, 0.022), "plate": Color(0.100, 0.082, 0.062), "wear": 0.6},
	"auditor": {"glove": Color(0.070, 0.078, 0.042), "sleeve": Color(0.480, 0.460, 0.410), "strap": Color(0.060, 0.066, 0.034), "plate": Color(0.050, 0.052, 0.045)},
	"diesel": {"glove": Color(0.024, 0.025, 0.028), "sleeve": Color(0.050, 0.078, 0.125), "strap": Color(0.022, 0.022, 0.024), "plate": Color(0.085, 0.090, 0.098), "plate_metal": 0.5},
	"eclipse": {"glove": Color(0.040, 0.034, 0.028), "sleeve": Color(0.230, 0.180, 0.110), "strap": Color(0.030, 0.027, 0.024), "plate": Color(0.045, 0.042, 0.038), "patch": Color(0.075, 0.060, 0.038), "patches": 1.0},
	"nitro": {"glove": Color(0.026, 0.030, 0.036), "sleeve": Color(0.044, 0.056, 0.074), "strap": Color(0.022, 0.026, 0.032), "plate": Color(0.340, 0.410, 0.480)},
	"tundra": {"glove": Color(0.230, 0.215, 0.185), "sleeve": Color(0.500, 0.470, 0.400), "strap": Color(0.090, 0.082, 0.070), "plate": Color(0.150, 0.145, 0.135)},
	"vertigo": {"glove": Color(0.014, 0.014, 0.016), "sleeve": Color(0.018, 0.018, 0.021), "strap": Color(0.012, 0.012, 0.013), "plate": Color(0.030, 0.030, 0.034), "gloss": 0.75, "plate_metal": 0.4},
}
const HOUSE := {"attack": "veto", "defend": "radar"}            # who a side's arms belong to when no operator is named

static var _suits: Dictionary[String, ShaderMaterial] = {}

# One material for the whole arm: the operator's dyes, and the side's stripe
static func suit_material(skin: String, team: String) -> ShaderMaterial:
	var key := skin + "/" + team
	if _suits.has(key):
		return _suits[key]
	var look: Dictionary = LOOKS.get(skin, LOOKS[HOUSE.get(team, "veto")])
	var m := ShaderMaterial.new()
	m.shader = SUIT
	for t: String in ["detail", "normal", "orm"]:
		m.set_shader_parameter(t + "_tex", load("res://assets/models/hands/arm_%s.jpg" % t))
	for k: String in look:
		m.set_shader_parameter(k, look[k])
	m.set_shader_parameter("trim", SIDE_COLOUR.get(team, SIDE_COLOUR["attack"]))
	_suits[key] = m
	return m
