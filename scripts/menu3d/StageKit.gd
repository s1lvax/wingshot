class_name StageKit
extends RefCounted
## What the sets behind the menus are built from: the town's own walls and leaves, plus the equipment of a field post.
## Fill the bins, then finish(root). Works outside the tree, so a set can be built in a thread.

const SET := 2          # render layers: 1 bodies and weapons, 2 the set, 4 what lies outdoors, 8 rough-hewn stone
const OUTDOORS := 4
const STONE := 8        # kept out of light that only grazes it: its relief turns to white specks
const BLACK := Color(0.13, 0.133, 0.13)
const DARK := Color(0.28, 0.285, 0.28)
const OLIVE := Color(0.44, 0.44, 0.33)
const GREY := Color(0.55, 0.56, 0.55)
const BONE := Color(0.74, 0.71, 0.63)
const HOT := Color(1.0, 0.28, 0.016)      # linear, for what shines: the interface's amber once the tone curve has paled it
const WARM := Color(1.0, 0.60, 0.26)

var low := false
var ctx := DressCtx.new()          # only for its materials and texture cache
var surf := ArchSurface.new()
var walls := ArchMesher.new()
var outside := ArchMesher.new()
var gear := DressMesh.new()        # painted cases, frames, cables
var steel := DressMesh.new()       # bare metal
var glow := DressMesh.new()        # lamps, strips, status lights
var screens := DressMesh.new()
var bay := DressMesh.new()         # the engraved black plates
var leaves := DressMesh.new()
var hanging := DressMesh.new()
var bark := DressMesh.new()
var cloth := DressMesh.new()
var rng := RandomNumberGenerator.new()
var lights: Dictionary = {}        # name -> [[light, full energy], ...]

func _init(p_low: bool, seed_text: String) -> void:
	low = p_low
	walls.lean = low
	outside.lean = low
	rng.seed = seed_text.hash()

## Fills `root` with the set. Runs in a thread, outside the tree.
func build(_root: Node3D) -> void:
	pass

# ------------------------------------------------------------------ shapes

static func at(pos: Vector3, yaw := 0.0, pitch := 0.0, roll := 0.0) -> Transform3D:
	return Transform3D(Basis.from_euler(Vector3(deg_to_rad(pitch), deg_to_rad(yaw), deg_to_rad(roll))), pos)

## A box with its edges taken off, so they catch the light. Centred on xf.
static func slab(m: DressMesh, xf: Transform3D, size: Vector3, b: float, col: Color) -> void:
	var h := size * 0.5
	b = minf(b, minf(h.x, minf(h.y, h.z)) * 0.8)
	var i := h - Vector3(b, b, b)
	for ax in 3:
		var u := (ax + 1) % 3
		var v := (ax + 2) % 3
		for s: float in [-1.0, 1.0]:
			var q: Array[Vector3] = []
			for uv: Vector2 in [Vector2(-1, -1), Vector2(1, -1), Vector2(1, 1), Vector2(-1, 1)]:
				var p := Vector3.ZERO
				p[ax] = s * h[ax]
				p[u] = uv.x * i[u]
				p[v] = uv.y * i[v]
				q.append(xf * p)
			var n := Vector3.ZERO
			n[ax] = s
			m.facing(q[0], q[1], q[2], q[3], col, xf.basis * n)
			for t: float in [-1.0, 1.0]:
				var e: Array[Vector3] = []
				for k in 4:
					var p := Vector3.ZERO
					p[ax] = s * (h[ax] if k < 2 else i[ax])
					p[u] = t * (i[u] if k < 2 else h[u])
					p[v] = i[v] * (-1.0 if k == 0 or k == 3 else 1.0)
					e.append(xf * p)
				n = Vector3.ZERO
				n[ax] = s
				n[u] = t
				m.facing(e[0], e[1], e[2], e[3], col, xf.basis * n)
	for sx: float in [-1.0, 1.0]:
		for sy: float in [-1.0, 1.0]:
			for sz: float in [-1.0, 1.0]:
				m.tri_facing(xf * Vector3(sx * h.x, sy * i.y, sz * i.z), xf * Vector3(sx * i.x, sy * h.y, sz * i.z), xf * Vector3(sx * i.x, sy * i.y, sz * h.z), col, xf.basis * Vector3(sx, sy, sz))

func light(at_: Vector3, size: float, col: Color, blink := 0.0) -> void:
	## A status light: a small cube that shines.
	var from := glow.verts.size()
	glow.box(Transform3D(Basis.IDENTITY, at_), Vector3(size, size, size), col)
	for i in range(from, glow.verts.size()):
		glow.uv2s[i] = Vector2(blink, 0)

func strip(a: Vector3, b: Vector3, w: float, col: Color) -> void:
	glow.beam(a, b, w, w, col)

## A cable that sags between two points.
func cable(a: Vector3, b: Vector3, sag: float, r: float, col := BLACK) -> void:
	var pts := PackedVector3Array()
	var rad := PackedFloat32Array()
	var n := 6 if low else 10
	for i in n + 1:
		var t := float(i) / n
		pts.append(a.lerp(b, t) - Vector3(0, sag * 4.0 * t * (1.0 - t), 0))
		rad.append(r)
	gear.tube(pts, rad, 5, col)

func pipe(pts: Array[Vector3], r: float, col := BLACK, bin: DressMesh = null) -> void:
	var rad := PackedFloat32Array()
	for _p in pts:
		rad.append(r)
	(gear if bin == null else bin).tube(PackedVector3Array(pts), rad, 6, col)

## A moulded transport case: ribs, two latches, a handle, one status light if `lit`.
func hard_case(xf: Transform3D, size: Vector3, col := OLIVE, lit := false) -> void:
	slab(gear, xf, size, 0.02, col)
	for t: float in [-0.32, 0.0, 0.32]:
		slab(gear, xf * at(Vector3(size.x * t, 0, 0)), Vector3(0.05, size.y + 0.014, size.z + 0.014), 0.006, col * 0.86)
	gear.box(xf * at(Vector3(0, size.y * 0.12, 0)), Vector3(size.x + 0.006, 0.012, size.z + 0.006), col * 0.45)
	for t: float in [-0.2, 0.2]:
		slab(steel, xf * at(Vector3(size.x * t, size.y * 0.12, size.z * 0.5 + 0.012)), Vector3(0.05, 0.07, 0.014), 0.004, GREY)
	slab(gear, xf * at(Vector3(0, -size.y * 0.05, size.z * 0.5 + 0.02)), Vector3(size.x * 0.24, 0.026, 0.03), 0.008, BLACK)
	if lit:
		light(xf * Vector3(size.x * 0.42, size.y * 0.3, size.z * 0.5 + 0.012), 0.012, HOT * 1.4, 0.4)

## A screen in a thick frame, facing +Z of xf. kind: see screen.gdshader.
func monitor(xf: Transform3D, w: float, h: float, kind: float) -> void:
	slab(gear, xf, Vector3(w + 0.05, h + 0.05, 0.05), 0.008, BLACK)
	slab(gear, xf * at(Vector3(0, 0, -0.045)), Vector3(w * 0.7, h * 0.7, 0.06), 0.012, BLACK * 0.8)
	var z := 0.0262
	screens.quad(xf * Vector3(-w * 0.5, -h * 0.5, z), xf * Vector3(w * 0.5, -h * 0.5, z), xf * Vector3(w * 0.5, h * 0.5, z), xf * Vector3(-w * 0.5, h * 0.5, z), Color(kind, 0, 0))
	light(xf * Vector3(w * 0.5 - 0.01, -h * 0.5 - 0.013, z + 0.001), 0.006, HOT * 1.4)

## A rack unit with a row of small lights and a few buttons, facing +Z.
func rack_unit(xf: Transform3D, w: float, h: float, leds: int) -> void:
	slab(gear, xf, Vector3(w, h, 0.4), 0.006, BLACK)
	slab(gear, xf * at(Vector3(0, 0, 0.2)), Vector3(w * 0.96, h * 0.82, 0.012), 0.003, DARK)
	for i in leds:
		var x := -w * 0.42 + i * 0.026
		light(xf * Vector3(x, h * 0.16, 0.209), 0.007, (HOT * 1.4) if rng.randf() < 0.75 else Color(0.85, 0.8, 0.68) * 2.4, rng.randf_range(0.1, 1.0) if rng.randf() < 0.6 else 0.0)
	for i in 4:
		steel.cyl(xf * at(Vector3(w * (0.16 + i * 0.08), -h * 0.1, 0.206), 0, 90), 0.009, 0.008, 0.014, 8, GREY)
	for s: float in [-1.0, 1.0]:
		pipe([xf * Vector3(s * w * 0.46, -h * 0.3, 0.206), xf * Vector3(s * w * 0.46, -h * 0.3, 0.235), xf * Vector3(s * w * 0.46, h * 0.3, 0.235), xf * Vector3(s * w * 0.46, h * 0.3, 0.206)], 0.005, GREY, steel)

# ------------------------------------------------------------------ growth: cards from the dressing's leaf atlas

func leaf(m: DressMesh, c: Vector3, right: Vector3, up: Vector3, size: float, cell: int, tint: Color, sway := 0.5) -> void:
	var a := rng.randf() * TAU
	var ax := (right * cos(a) + up * sin(a)) * size * 0.5
	var ay := (up * cos(a) - right * sin(a)) * size * 0.5
	var n := right.cross(up).normalized()
	var tilt := n * rng.randf_range(0.02, 0.25) * size
	m.quad(c - ax - ay, c + ax - ay + tilt * 0.4, c + ax + ay + tilt, c - ax + ay + tilt * 0.6, tint, DressGrowth.cell_rect(cell), n, sway * 0.4, sway)

## Ivy over an upright wall that faces `out`, between two points: thick at `a`, thinning toward `b`.
func ivy(a: Vector3, b: Vector3, spread: float, count: int, size := 0.42, out := Vector3.BACK) -> void:
	for i in (count / 2 if low else count):
		var t := pow(rng.randf(), 1.4)
		var side := (b - a).normalized().cross(out)
		var c := a.lerp(b, t) + side * rng.randfn(0.0, spread * (1.0 - 0.55 * t)) + out * rng.randf_range(0.01, 0.16)
		var v := rng.randf_range(0.45, 0.95)
		var tint := Color(v * 0.92, v, v * 0.86) if rng.randf() > 0.16 else Color(0.80, 0.60, 0.38) * v
		leaf(leaves, c, Vector3.UP.cross(out), Vector3.UP, size * rng.randf_range(0.7, 1.25) * (1.0 - 0.35 * t), DressGrowth.IVY if rng.randf() < 0.55 * (1.0 - t) else DressGrowth.IVY_THIN, tint)

## A strand let go of the edge above it. Its foot moves in the wind.
func strand(top: Vector3, width: float, length: float) -> void:
	var v := rng.randf_range(0.6, 1.0)
	var a := top + Vector3(-width * 0.5, -length, rng.randf_range(-0.05, 0.05))
	var r := Vector3(width, 0, rng.randf_range(-0.1, 0.1))
	hanging.quad(a, a + r, a + r + Vector3(0, length, 0), a + Vector3(0, length, 0), Color(v * 0.95, v, v * 0.85), DressGrowth.cell_rect(DressGrowth.STRAND), Vector3.BACK, 1.0, 0.0)

func tuft(foot: Vector3, h: float, cell: int) -> void:
	var v := rng.randf_range(0.5, 0.85)
	var turn := rng.randf() * PI
	for k in 2:
		var d := Vector3(cos(turn + k * PI * 0.5), 0, sin(turn + k * PI * 0.5)) * h * 0.55
		leaves.quad(foot - d, foot + d, foot + d + Vector3(0, h, 0), foot - d + Vector3(0, h, 0), Color(v, v * 0.92, v * 0.72), DressGrowth.cell_rect(cell), Vector3.UP, 0.0, 0.7)

func litter(c: Vector3, size: float, cell: int) -> void:
	var a := rng.randf() * TAU
	var x := Vector3(cos(a), 0, sin(a)) * size * 0.5
	var z := Vector3(-sin(a), 0, cos(a)) * size * 0.5
	var p := c + Vector3(0, 0.008 + rng.randf() * 0.01, 0)
	var v := rng.randf_range(0.45, 0.8)
	leaves.quad(p - x + z, p + x + z, p + x - z, p - x - z, Color(v, v * 0.95, v * 0.9), DressGrowth.cell_rect(cell), Vector3.UP)

# ------------------------------------------------------------------ ready-made models

## One of the town's props, by the middle of its foot.
func prop(root: Node3D, kind: String, foot: Vector3, yaw := 0.0, scale := 1.0, layer := SET) -> MeshInstance3D:
	var info := DressProps._load_glb(DressProps.MODELS + kind + ".glb")
	if info.is_empty():
		return null
	var box: AABB = info["aabb"]
	var basis := Basis(Vector3.UP, deg_to_rad(yaw)).scaled(Vector3.ONE * scale)
	var mi := MeshInstance3D.new()
	mi.name = kind
	mi.mesh = info["mesh"]
	mi.transform = Transform3D(basis, foot - basis * Vector3(box.get_center().x, box.position.y, box.get_center().z))
	mi.layers = layer
	root.add_child(mi, true)
	return mi

# ------------------------------------------------------------------ houses

## A house front on a lane that runs along -z of f, `half` its half width: side -1 left, 1 right; from z0 to z1 along it.
func house(m: ArchMesher, f: Transform3D, half: float, side: float, z0: float, z1: float, foot: float, h: float, skin: ArchSkin) -> void:
	var x := side * half
	var granite := surf.skin("granite", Color.WHITE, rng.randf())
	var dark := surf.flat("void", Color(0.05, 0.055, 0.06))
	var paint := surf.skin("louvre", Color(str(["#33503f", "#5a2f28", "#3a4a58"][rng.randi() % 3])), rng.randf())
	var faces := "XZ" if side < 0.0 else "xZ"
	m.ground = foot
	m.ledge = foot + h
	m.framed_box(f * Vector3(x + side * 0.6, foot + h * 0.5 - 1.0, -(z0 + z1) * 0.5), Vector3(1.2, h + 2.0, z1 - z0), f.basis, skin, faces)
	m.framed_box(f * Vector3(x + side * 0.57, foot + 0.1, -(z0 + z1) * 0.5), Vector3(1.2, 0.9, z1 - z0), f.basis, granite, faces + "Y")
	m.framed_box(f * Vector3(x + side * 0.35, foot + h + 0.05, -(z0 + z1) * 0.5), Vector3(1.4, 0.14, z1 - z0 + 0.1), f.basis, surf.skin("rooftile", Color.WHITE, 0.5), faces + "y")
	var n := maxi(1, int((z1 - z0) / 1.75))
	for s in int(h / 2.7):
		for i in n:
			var z := -(z0 + (i + 0.5) * (z1 - z0) / n)
			var door := s == 0 and i == n / 2
			var c := Vector3(x, foot + (1.25 if door else 1.75 + s * 2.7), z)
			var tall := 2.1 if door else 1.4
			m.framed_box(f * (c - Vector3(side * 0.02, 0, 0)), Vector3(0.10, tall + 0.24, 1.12), f.basis, granite, faces + "Yyz")
			m.framed_box(f * (c - Vector3(side * 0.045, 0, 0)), Vector3(0.10, tall, 0.86), f.basis, dark, faces)
			if not door and rng.randf() < 0.8:
				for t: float in [-1.0, 1.0]:
					if rng.randf() < 0.75:
						m.framed_box(f * (c + Vector3(-side * 0.05, 0, t * 0.70)), Vector3(0.05, tall, 0.44), f.basis, paint, faces + "Yyz")

# ------------------------------------------------------------------ light and air

func _add(root: Node3D, group: String, l: Light3D, pos: Vector3, to: Vector3, col: Color, energy: float, mask: int, shadow := false) -> void:
	l.position = pos
	if pos.distance_to(to) > 0.01:
		var d := (to - pos).normalized()
		l.basis = Basis.looking_at(d, Vector3.UP if absf(d.y) < 0.99 else Vector3.FORWARD)
	l.light_color = col
	l.light_energy = energy
	l.light_cull_mask = mask
	l.shadow_enabled = shadow
	l.light_volumetric_fog_energy = 0.0
	if not lights.has(group):
		lights[group] = []
	(lights[group] as Array).append([l, energy])
	root.add_child(l)

func _spot(angle: float, reach: float, soft := 0.7) -> SpotLight3D:
	var s := SpotLight3D.new()
	s.spot_angle = angle
	s.spot_range = reach
	s.spot_angle_attenuation = soft
	return s

func _glow(reach: float) -> OmniLight3D:
	var o := OmniLight3D.new()
	o.omni_range = reach
	return o

func _area(size: Vector2, reach: float) -> AreaLight3D:
	var a := AreaLight3D.new()
	a.area_size = size
	a.area_range = reach
	return a

## What every set shares by graphics level: tone, shine, contact shadows. The set adds its own sky and mist.
func air(root: Node3D, sky_mat: ShaderMaterial) -> Environment:
	var env := Environment.new()
	env.sky = Sky.new()
	env.sky.sky_material = sky_mat
	env.sky.radiance_size = Sky.RADIANCE_SIZE_128 if low else Sky.RADIANCE_SIZE_256
	env.ambient_light_source = Environment.AMBIENT_SOURCE_COLOR
	env.reflected_light_source = Environment.REFLECTION_SOURCE_SKY
	env.tonemap_mode = Environment.TONE_MAPPER_AGX
	env.tonemap_exposure = 1.15
	env.tonemap_agx_contrast = 1.4
	env.adjustment_enabled = true
	env.adjustment_contrast = 1.05
	env.adjustment_saturation = 0.96
	if not low:
		env.glow_enabled = true
		env.glow_intensity = 0.45
		env.glow_bloom = 0.02
		env.glow_hdr_threshold = 1.1
		env.glow_blend_mode = Environment.GLOW_BLEND_MODE_SCREEN
		env.ssao_enabled = true
		env.ssao_radius = 0.7
		env.ssao_intensity = 2.2
		env.volumetric_fog_enabled = true
		env.volumetric_fog_ambient_inject = 0.0
		env.volumetric_fog_sky_affect = 0.0
		env.volumetric_fog_anisotropy = 0.45
	if GameConfig.graphics_quality in ["high", "ultra"]:
		env.ssil_enabled = true
		env.ssil_radius = 2.5
		env.ssil_intensity = 0.8
		env.ssr_enabled = true
	var we := WorldEnvironment.new()
	we.environment = env
	root.add_child(we)
	return env

## Dust, seen where light falls on it. Not on Low.
func dust(root: Node3D, middle: Vector3, half: Vector3, amount: int) -> void:
	if low:
		return
	var d := GPUParticles3D.new()
	d.name = "Dust"
	d.amount = amount
	d.lifetime = 12.0
	d.preprocess = 12.0
	d.position = middle
	d.visibility_aabb = AABB(half * -2.0, half * 4.0)
	d.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	var pm := ParticleProcessMaterial.new()
	pm.emission_shape = ParticleProcessMaterial.EMISSION_SHAPE_BOX
	pm.emission_box_extents = half
	pm.direction = Vector3(-0.5, 0.1, 0.6)
	pm.spread = 60.0
	pm.initial_velocity_min = 0.01
	pm.initial_velocity_max = 0.05
	pm.gravity = Vector3(0, -0.002, 0)
	pm.scale_min = 0.4
	pm.scale_max = 1.2
	var fade := Gradient.new()
	fade.set_color(0, Color(1, 1, 1, 0))
	fade.add_point(0.2, Color.WHITE)
	fade.add_point(0.8, Color.WHITE)
	fade.set_color(fade.get_point_count() - 1, Color(1, 1, 1, 0))
	var ramp := GradientTexture1D.new()
	ramp.gradient = fade
	pm.color_ramp = ramp
	d.process_material = pm
	var qm := QuadMesh.new()
	qm.size = Vector2(0.010, 0.010)
	var dm := ShaderMaterial.new()
	dm.shader = load("res://shaders/atmo/dust.gdshader")
	qm.material = dm
	d.draw_pass_1 = qm
	root.add_child(d)

## Gulls circling around `middle`, one per path (birds.gdshader: r radius, g height, b phase, a speed). Not on Low.
func gulls(root: Node3D, middle: Vector3, paths: Array[Color], size := 1.0) -> void:
	if low:
		return
	var wing := DressMesh.new()
	for s: float in [-1.0, 1.0]:
		wing.tri(Vector3(0, 0, 0.18) * size, Vector3(0, 0, -0.12) * size, Vector3(s * 0.6, 0, -0.05) * size, Color.WHITE)
	var mm := MultiMesh.new()
	mm.transform_format = MultiMesh.TRANSFORM_3D
	mm.use_custom_data = true
	mm.mesh = wing.commit()
	mm.instance_count = paths.size()
	for i in paths.size():
		mm.set_instance_transform(i, Transform3D(Basis.IDENTITY, middle))
		mm.set_instance_custom_data(i, paths[i])
	var birds := MultiMeshInstance3D.new()
	birds.name = "Gulls"
	birds.multimesh = mm
	birds.layers = OUTDOORS
	birds.material_override = ShaderMaterial.new()
	(birds.material_override as ShaderMaterial).shader = load("res://shaders/atmo/birds.gdshader")
	(birds.material_override as ShaderMaterial).set_shader_parameter("color", Color(0.10, 0.11, 0.13))
	birds.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	birds.custom_aabb = AABB(middle - Vector3(40, 5, 40), Vector3(80, 60, 80))
	root.add_child(birds)

# ------------------------------------------------------------------ materials and the end

func paint_mat(rough: float, metallic: float) -> StandardMaterial3D:
	var m := ctx.mat_surface("metal", 0.9, rough, metallic)
	m.normal_scale = 0.35
	m.roughness_texture = ctx.tex(DressCtx.TEX + "metal_orm.jpg")
	m.roughness_texture_channel = BaseMaterial3D.TEXTURE_CHANNEL_GREEN
	return m

func shader_mat(file: String, params: Dictionary = {}) -> ShaderMaterial:
	var m := ShaderMaterial.new()
	m.shader = load("res://shaders/menu/%s.gdshader" % file)
	for k: String in params:
		m.set_shader_parameter(k, params[k])
	return m

func mesh(root: Node3D, name_: String, m: DressMesh, mat: Material, shadow := false, layer := SET) -> MeshInstance3D:
	if m.is_empty():
		return null
	var mi := MeshInstance3D.new()
	mi.name = name_
	mi.mesh = m.commit()
	mi.material_override = mat
	mi.layers = layer
	mi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_ON if shadow else GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	root.add_child(mi)
	return mi

## Standing water on a floor at y = 0; `pool` is its middle x, z and half sizes, `tile` the metres one copy
## of the paving covers, `broken` how much its edge wanders.
func puddle(root: Node3D, pool: Vector4, paving: String, tile: float, tint: Color, broken := 1.5) -> void:
	var m := DressMesh.new()
	var a := Vector2(pool.x - pool.z * 2.0, pool.y - pool.w * 1.6)
	var b := Vector2(pool.x + pool.z * 2.0, pool.y + pool.w * 1.6)
	m.quad(Vector3(a.x, 0.004, b.y), Vector3(b.x, 0.004, b.y), Vector3(b.x, 0.004, a.y), Vector3(a.x, 0.004, a.y), Color.WHITE)
	mesh(root, "Pool", m, shader_mat("puddle", {"tiles": ctx.tex(DressCtx.TEX + paving + "_albedo.jpg"), "masks": ctx.tex(DressCtx.TEX + "decay_masks.png"), "tint": tint, "pool": pool, "tile": tile, "broken": broken}))

func finish(root: Node3D, plan: Texture2D = null) -> void:
	var w := Node3D.new()
	w.name = "Walls"
	walls.commit(w, surf)
	root.add_child(w)
	var o := Node3D.new()
	o.name = "Outside"
	outside.commit(o, surf)
	root.add_child(o)
	for mi: MeshInstance3D in w.get_children():
		mi.layers = STONE if str(mi.name).begins_with("granite") else SET
		mi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	for mi: MeshInstance3D in o.get_children():
		mi.layers = OUTDOORS
		mi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	mesh(root, "Gear", gear, paint_mat(0.62, 0.15), true)
	mesh(root, "Steel", steel, paint_mat(0.42, 0.9), true)
	mesh(root, "Glow", glow, shader_mat("glow"))
	mesh(root, "Screens", screens, shader_mat("screen", {"plan": plan, "energy": 2.0}))
	mesh(root, "Bay", bay, shader_mat("bay"))
	mesh(root, "Bark", bark, ctx.mat_surface("bark", 0.55))
	var cm := ShaderMaterial.new()
	cm.shader = load("res://shaders/dress_cloth.gdshader")
	cm.set_shader_parameter("wind", 0.05)
	mesh(root, "Cloth", cloth, cm, true)
	mesh(root, "Leaves", leaves, DressGrowth._fol_mat(ctx, "menu_leaves", false, 60.0, 80.0, 0.035, 0.2))
	mesh(root, "Strands", hanging, DressGrowth._fol_mat(ctx, "menu_strands", false, 60.0, 80.0, 0.10, 0.2))

## The town as thin lines (r) over faint floors (g), drawn from the map's own boxes.
static func plan(map_id: String, px := 1024) -> ImageTexture:
	var data: Dictionary = JSON.parse_string(FileAccess.get_file_as_string("res://assets/maps/%s.json" % map_id))
	var b: Dictionary = data["bounds"]
	var mn := DressCtx.v3(b["min"])
	var size := DressCtx.v3(b["max"]) - mn
	var k := px / maxf(size.x, size.z)
	var off := Vector2((size.x - maxf(size.x, size.z)) * 0.5, (size.z - maxf(size.x, size.z)) * 0.5)
	var img := Image.create(px, px, false, Image.FORMAT_RGB8)
	var full := Rect2i(0, 0, px, px)
	var of := func(d: Dictionary) -> Rect2i:
		var a := DressCtx.v3(d["min"]) - mn
		var s := DressCtx.v3(d["max"]) - DressCtx.v3(d["min"])
		return Rect2i(int((a.x - off.x) * k), int((a.z - off.y) * k), maxi(2, int(s.x * k)), maxi(2, int(s.z * k))).intersection(full)
	for bx: Dictionary in data["boxes"]:
		if str(bx.get("kind", "")) in ["floor", "platform"]:
			img.fill_rect(of.call(bx), Color(0, 0.6, 0))
	for bx: Dictionary in data["boxes"]:
		var tall := float(bx["max"]["y"]) - float(bx["min"]["y"])
		if str(bx.get("kind", "")) in ["floor", "platform"] or tall < 1.2:
			continue
		_outline(img, of.call(bx), Color(0.45 if tall < 2.5 else 0.7, 0, 0), 1)
	for bd: Dictionary in data.get("buildings", []):
		_outline(img, of.call(bd), Color(1, 0.2, 0), 2)
	img.generate_mipmaps()
	return ImageTexture.create_from_image(img)

static func _outline(img: Image, r: Rect2i, c: Color, w: int) -> void:
	img.fill_rect(Rect2i(r.position, Vector2i(r.size.x, w)), c)
	img.fill_rect(Rect2i(r.position.x, r.end.y - w, r.size.x, w), c)
	img.fill_rect(Rect2i(r.position, Vector2i(w, r.size.y)), c)
	img.fill_rect(Rect2i(r.end.x - w, r.position.y, w, r.size.y), c)
