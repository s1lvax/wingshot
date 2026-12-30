class_name FXPools
extends Node3D
## Every particle in the game comes out of the eleven systems made here. Each is one GPU particle node with a
## fixed budget; asking for more than the budget recycles the oldest particles, so the cost has a ceiling
## no matter how many players fire.

enum { DUST, HAZE, CLOUD, FIRE, FIREBALL, FLASH, SPARK, CHUNK, DROP, LEAF, EMBER }

# kind: [budget, lifetime s, gravity, damping, lit, additive, grow (end scale / start scale), mesh]
const SPEC := {
	DUST: [320, 1.3, -0.6, 2.6, true, false, 2.6, "puff"],
	HAZE: [220, 3.6, 0.25, 1.4, true, false, 3.2, "puff"],
	CLOUD: [200, 17.0, 0.0, 1.0, true, false, 1.35, "puff"],
	FIRE: [520, 0.42, 1.5, 3.0, false, true, 1.6, "flame"],
	FIREBALL: [180, 1.05, 2.5, 1.6, false, true, 2.6, "puff"],
	FLASH: [48, 0.07, 0.0, 0.0, false, true, 1.5, "star"],
	SPARK: [400, 0.45, -11.0, 1.2, false, true, 0.3, "streak"],
	CHUNK: [400, 1.1, -16.0, 0.5, true, false, 0.9, "box"],
	DROP: [256, 0.6, -14.0, 0.6, true, false, 0.6, "puff"],
	LEAF: [128, 2.0, -2.2, 2.4, true, false, 1.0, "leaf"],
	EMBER: [260, 1.9, 0.9, 0.9, false, true, 0.4, "streak"],
}
const FLAGS := GPUParticles3D.EMIT_FLAG_POSITION | GPUParticles3D.EMIT_FLAG_VELOCITY | GPUParticles3D.EMIT_FLAG_COLOR \
	| GPUParticles3D.EMIT_FLAG_ROTATION_SCALE | GPUParticles3D.EMIT_FLAG_CUSTOM

const PROCESS := preload("res://shaders/fx_particles.gdshader")
const SMOKE := preload("res://shaders/fx_smoke.gdshader")

var _sys: Array[GPUParticles3D] = []
var _puff_tex: Texture2D
var _star_tex: Texture2D
var _flame_tex: Texture2D

func _ready() -> void:
	_puff_tex = _make_tex(0)
	_star_tex = _make_tex(1)
	_flame_tex = _make_tex(2)
	for kind: int in SPEC:
		var s: Array = SPEC[kind]
		var p := GPUParticles3D.new()
		p.amount = s[0]
		p.lifetime = s[1]
		p.one_shot = false
		p.explosiveness = 0.0
		p.local_coords = false
		p.fixed_fps = 0
		p.interpolate = false
		p.draw_order = GPUParticles3D.DRAW_ORDER_VIEW_DEPTH if not s[5] else GPUParticles3D.DRAW_ORDER_INDEX
		p.visibility_aabb = AABB(Vector3(-400, -50, -400), Vector3(800, 200, 800))
		p.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
		var pm := ShaderMaterial.new()
		pm.shader = PROCESS
		pm.set_shader_parameter(&"gravity", s[2])
		pm.set_shader_parameter(&"damping", s[3])
		pm.set_shader_parameter(&"grow_from", 1.0 / maxf(s[6], 1.0))
		pm.set_shader_parameter(&"grow_to", minf(s[6], 1.0))
		pm.set_shader_parameter(&"life_rand", 0.0 if kind == CLOUD or kind == FLASH else 0.35)
		pm.set_shader_parameter(&"mode", 1 if s[7] == "streak" else (2 if s[7] == "box" or s[7] == "leaf" else 0))
		pm.set_shader_parameter(&"upright", s[7] == "flame")
		pm.set_shader_parameter(&"spin", 9.0 if s[7] == "box" or s[7] == "leaf" else 0.5)
		if kind == CLOUD:
			pm.set_shader_parameter(&"fade_in", 0.04)
			pm.set_shader_parameter(&"fade_out", 0.86)
		elif s[5]:
			pm.set_shader_parameter(&"fade_out", 0.0)
			pm.set_shader_parameter(&"cool", 0.0 if kind == FLASH else 1.0)
		elif s[7] == "puff":
			pm.set_shader_parameter(&"fade_in", 0.1)
			pm.set_shader_parameter(&"fade_out", 0.1)
		else:
			pm.set_shader_parameter(&"fade_out", 0.8)
		p.process_material = pm
		p.draw_pass_1 = _mesh(s[7], s[4], s[5], 0.11 if kind == CLOUD else 0.0)
		# the system stays awake but emits nothing of its own: every particle is asked for by code
		p.amount_ratio = 0.0
		p.emitting = true
		add_child(p)
		_sys.append(p)

func emit(kind: int, pos: Vector3, vel: Vector3, color: Color, size: float) -> void:
	_sys[kind].emit_particle(Transform3D(Basis.IDENTITY, pos), vel, color, Color(randf() * TAU, size, 0, 0), FLAGS)

## A cone of particles around `dir`.
func burst(kind: int, count: int, pos: Vector3, dir: Vector3, spread: float, speed_min: float, speed_max: float,
		color: Color, size_min: float, size_max: float, jitter: float = 0.0) -> void:
	var sys := _sys[kind]
	var x := dir.cross(Vector3.UP if absf(dir.y) < 0.95 else Vector3.RIGHT).normalized()
	var y := dir.cross(x)
	for i in count:
		var a := randf() * TAU
		var r := sqrt(randf()) * spread
		var d := (dir + (x * cos(a) + y * sin(a)) * r).normalized()
		var shade := randf_range(0.82, 1.1)
		var p := pos
		if jitter > 0.0:
			p += Vector3(randf_range(-jitter, jitter), randf_range(-jitter, jitter), randf_range(-jitter, jitter))
		sys.emit_particle(Transform3D(Basis.IDENTITY, p),
			d * randf_range(speed_min, speed_max), Color(color.r * shade, color.g * shade, color.b * shade, color.a),
			Color(randf() * TAU, randf_range(size_min, size_max), 0, 0), FLAGS)

## The smoke puff as a mesh of its own (for clouds that are moved by code, not by the particle system).
func puff_mesh() -> Mesh:
	var lumps := FastNoiseLite.new()
	lumps.noise_type = FastNoiseLite.TYPE_CELLULAR
	lumps.cellular_return_type = FastNoiseLite.RETURN_DISTANCE
	lumps.frequency = 0.018
	lumps.fractal_octaves = 3
	var mat := ShaderMaterial.new()
	mat.shader = SMOKE
	mat.set_shader_parameter(&"puff_tex", _puff_tex)
	for relief: bool in [false, true]:
		var tex := NoiseTexture2D.new()
		tex.width = 256
		tex.height = 256
		tex.seamless = true
		tex.generate_mipmaps = true
		tex.invert = true                # round lumps with narrow creases between them
		tex.as_normal_map = relief
		tex.bump_strength = 10.0
		tex.noise = lumps
		mat.set_shader_parameter(&"billow_normal" if relief else &"billow_tex", tex)
	var quad := QuadMesh.new()
	quad.material = mat
	return quad

func clear() -> void:
	for p in _sys:
		p.restart()
		p.emitting = true

func _mesh(shape: String, lit: bool, additive: bool, glow_floor: float = 0.0) -> Mesh:
	var mat := StandardMaterial3D.new()
	mat.vertex_color_use_as_albedo = true
	mat.shading_mode = BaseMaterial3D.SHADING_MODE_PER_VERTEX if lit else BaseMaterial3D.SHADING_MODE_UNSHADED
	mat.cull_mode = BaseMaterial3D.CULL_DISABLED
	if shape == "box":
		var bm := BoxMesh.new()
		bm.size = Vector3(1.0, 0.7, 0.55)
		mat.roughness = 0.9
		bm.material = mat
		return bm
	mat.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
	mat.depth_draw_mode = BaseMaterial3D.DEPTH_DRAW_DISABLED
	if additive and (shape == "star" or shape == "streak"):
		mat.blend_mode = BaseMaterial3D.BLEND_MODE_ADD
		mat.albedo_color = Color(3.0, 3.0, 3.0)
	elif additive:
		# flames: drawn over what is behind, brighter than white, so they read against a sunlit wall too
		mat.albedo_color = Color(1.9, 1.9, 1.9)
	if shape == "streak":
		# two crossed blades along Y so a spark is a line from any angle
		var st := SurfaceTool.new()
		st.begin(Mesh.PRIMITIVE_TRIANGLES)
		for q in 2:
			var w := Vector3(0.12, 0, 0) if q == 0 else Vector3(0, 0, 0.12)
			var pts := [-w + Vector3(0, -0.5, 0), w + Vector3(0, -0.5, 0), w + Vector3(0, 0.5, 0), -w + Vector3(0, 0.5, 0)]
			for i: int in [0, 1, 2, 0, 2, 3]:
				st.set_color(Color.WHITE)
				st.add_vertex(pts[i])
		st.set_material(mat)
		return st.commit()
	var qm := QuadMesh.new()
	qm.size = Vector2.ONE
	mat.billboard_mode = BaseMaterial3D.BILLBOARD_PARTICLES
	mat.billboard_keep_scale = true
	if shape == "flame":
		qm.size = Vector2(0.7, 1.5)
		mat.albedo_texture = _flame_tex
	elif shape == "leaf":
		qm.size = Vector2(1.0, 0.55)
	else:
		mat.albedo_texture = _star_tex if shape == "star" else _puff_tex
		if lit:
			var is_puff := shape == "puff"
			mat.proximity_fade_enabled = not is_puff
			if not is_puff:
				mat.proximity_fade_distance = 0.35
				# smoke puffs skip proximity depth-read and backlight for smooth FPS in smoke clouds
				mat.backlight_enabled = true
				mat.backlight = Color(0.25, 0.25, 0.25)
			else:
				mat.disable_receive_shadows = true
			if glow_floor > 0.0:
				# a smoke cloud in an unlit room is still grey to the eye, never a black hole
				mat.emission_enabled = true
				mat.emission = Color(glow_floor, glow_floor, glow_floor * 1.03)
	qm.material = mat
	return qm

func _make_tex(kind: int) -> Texture2D:
	var n := 64
	var img := Image.create(n, n, false, Image.FORMAT_RGBA8)
	var noise := FastNoiseLite.new()
	noise.frequency = 0.06
	noise.seed = 7
	for y in n:
		for x in n:
			var u := (x + 0.5) / n * 2.0 - 1.0
			var v := (y + 0.5) / n * 2.0 - 1.0
			var r := sqrt(u * u + v * v)
			var a: float
			if kind == 2:
				# a tongue of flame: wide at the foot, drawn to a point at the top
				var up := 1.0 - (y + 0.5) / n
				var wide := lerpf(0.9, 0.28, pow(up, 0.8)) * (0.8 + 0.3 * noise.get_noise_2d(x * 3.0, y * 1.5))
				a = clampf(smoothstep(1.0, 0.1, absf(u) / maxf(wide, 0.02)) * smoothstep(0.0, 0.12, up) * smoothstep(1.0, 0.75, up), 0.0, 1.0)
			elif kind == 1:
				var spike := maxf(0.0, 1.0 - absf(u) * 9.0) * (1.0 - absf(v)) + maxf(0.0, 1.0 - absf(v) * 9.0) * (1.0 - absf(u))
				a = clampf(pow(maxf(0.0, 1.0 - r), 2.0) * 1.6 + spike * 0.6, 0.0, 1.0)
			else:
				var lump := 0.8 + 0.2 * noise.get_noise_2d(x * 2.0, y * 2.0)
				a = clampf(smoothstep(1.0, 0.45, r / lump), 0.0, 1.0)
			img.set_pixel(x, y, Color(1, 1, 1, a))
	img.generate_mipmaps()
	return ImageTexture.create_from_image(img)
