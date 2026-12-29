class_name DressWater
extends RefCounted
## The risen river, the wet line it leaves on the quay, and puddles in the streets.

static func build(ctx: DressCtx) -> void:
	if ctx.water_level < -50.0:
		return
	var bmin := DressCtx.v3(ctx.data.get("bounds", {}).get("min", {"x": -50, "y": 0, "z": -60}))
	var bmax := DressCtx.v3(ctx.data.get("bounds", {}).get("max", {"x": 50, "y": 0, "z": 60}))
	# where the river starts: the first floor that lies under the water line, going out from the town
	var shore := bmax.z
	for g in ctx.grounds:
		var gmx: Vector3 = g["max"]
		var gmn: Vector3 = g["min"]
		if gmx.y < ctx.water_level and gmn.z > (bmin.z + bmax.z) * 0.5 and gmn.z < shore:
			shore = gmn.z
	var mat := ShaderMaterial.new()
	mat.shader = load("res://shaders/dress_water.gdshader") as Shader
	mat.set_shader_parameter("water_normal", ctx.tex(DressCtx.TEX + "water_normal.jpg"))
	var far := 700.0
	var m := DressMesh.new()
	# near sheet in strips so the depth precision stays good; far sheet as one quad
	m.quad(Vector3(-far, 0, far), Vector3(far, 0, far), Vector3(far, 0, shore - 0.05), Vector3(-far, 0, shore - 0.05), Color.WHITE)
	var mi := MeshInstance3D.new()
	mi.name = "River"
	mi.mesh = m.commit()
	mi.material_override = mat
	mi.position = Vector3(0, ctx.water_level, 0)
	mi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	ctx.root.add_child(mi)
	# a bed under the open river so the water has something dark to stand on
	var bed := MeshInstance3D.new()
	var pm := PlaneMesh.new()
	pm.size = Vector2(far * 2.0, far)
	bed.mesh = pm
	var bm := StandardMaterial3D.new()
	bm.albedo_color = Color(0.09, 0.10, 0.08)
	bm.roughness = 1.0
	bed.material_override = bm
	bed.position = Vector3(0, ctx.water_level - 2.2, bmax.z + far * 0.5 - 0.1)
	bed.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	ctx.root.add_child(bed)
	# the quay mirrors in it
	var probe := ReflectionProbe.new()
	probe.name = "RiverProbe"
	probe.update_mode = ReflectionProbe.UPDATE_ONCE
	probe.size = Vector3(bmax.x - bmin.x + 40.0, 30.0, 60.0)
	probe.position = Vector3((bmin.x + bmax.x) * 0.5, ctx.water_level + 1.2, bmax.z + 8.0)
	probe.origin_offset = Vector3(0, 0.3, -6.0)
	probe.box_projection = false
	probe.max_distance = 200.0
	probe.ambient_mode = ReflectionProbe.AMBIENT_DISABLED
	probe.enable_shadows = false
	probe.intensity = 0.9
	ctx.root.add_child(probe)
	_puddles(ctx, shore)

static func _puddle_mat(ctx: DressCtx) -> ShaderMaterial:
	var m: ShaderMaterial = ctx.mat_get("puddle")
	if m == null:
		m = ShaderMaterial.new()
		m.shader = load("res://shaders/dress_puddle.gdshader") as Shader
		var nt := NoiseTexture2D.new()
		var fn := FastNoiseLite.new()
		fn.frequency = 0.02
		fn.seed = 11
		nt.noise = fn
		nt.width = 256
		nt.height = 256
		nt.seamless = true
		m.set_shader_parameter("mask_noise", nt)
		ctx.mat_keep("puddle", m)
	return m

static func puddle(ctx: DressCtx, at: Vector3, rx: float, rz: float, wet := 1.0, yaw := 0.0) -> void:
	var b := ctx.buf("puddle", _puddle_mat(ctx), at, 60.0, false)
	var bs := Basis(Vector3.UP, yaw)
	var ax := bs.x * rx
	var az := bs.z * rz
	var p := at + Vector3(0, 0.012, 0)
	b.quad(p - ax + az, p + ax + az, p + ax - az, p - ax - az, Color(1, 1, 1, wet))

static func _puddles(ctx: DressCtx, shore: float) -> void:
	var rng := ctx.rng_for("puddles")
	var noise := FastNoiseLite.new()
	noise.seed = ctx.seed_base + 3
	noise.frequency = 0.06
	for g in ctx.grounds:
		if bool(g.get("stair", false)):
			continue
		var mn: Vector3 = g["min"]
		var mx: Vector3 = g["max"]
		var y := mx.y
		var surface: String = g["surface"]
		if y < ctx.water_level:
			continue
		# wet stone just above the water line
		if y < ctx.water_level + 0.35 and mn.z > shore - 6.0:
			var x := mn.x + 1.5
			while x < mx.x - 1.0:
				puddle(ctx, Vector3(x, y, (mn.z + mx.z) * 0.5), 2.4, maxf((mx.z - mn.z) * 0.9, 0.5), 0.35)
				x += 3.0
			continue
		if not (surface in ["cobble", "calcada", "granite", "stone", "concrete", "asphalt", "tilefloor"]):
			continue
		var indoor: bool = g["indoor"]
		var area := (mx.x - mn.x) * (mx.z - mn.z)
		var tries := int(area / 22.0) + (1 if rng.randf() < fmod(area / 22.0, 1.0) else 0)
		for i in tries:
			var p := Vector3(rng.randf_range(mn.x, mx.x), y, rng.randf_range(mn.z, mx.z))
			var shaft := ctx.in_breach_shaft(p)
			if indoor and not shaft:
				continue
			if noise.get_noise_2d(p.x, p.z) < 0.05 and not shaft:
				continue
			var rx := rng.randf_range(0.7, 2.0)
			var rz := rng.randf_range(0.6, 1.6)
			var ok := true
			for o: Vector3 in [Vector3(rx, 0, 0), Vector3(-rx, 0, 0), Vector3(0, 0, rz), Vector3(0, 0, -rz), Vector3.ZERO]:
				var q := p + o
				if not ctx.is_open(q + Vector3(0, 0.1, 0)) or ctx.floor_below(q + Vector3(0, 0.1, 0)) != y:
					ok = false
					break
			if ok:
				puddle(ctx, p, rx, rz, 1.0, rng.randf() * TAU)
