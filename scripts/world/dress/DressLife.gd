class_name DressLife
extends Node3D
## The little that still moves: pigeons and crows on the wrecks that lift off when someone comes near, seeds on
## the air, water dripping through the holes in the roofs, flies over the old sacks. One node and one script for
## all of it; nothing here has collision and nothing is big enough to hide behind.

const SIT := 0
const FLY := 1
const GONE := 2
const SCARE := 11.0      # metres at which a flock takes off
const RETURN_AFTER := 20.0

var _flocks: Array[Dictionary] = []
var _seeds: GPUParticles3D
var _zone_ids: Array[String] = []

static func build(ctx: DressCtx) -> void:
	var life := DressLife.new()
	life.name = "Life"
	ctx.root.add_child(life)
	life._make(ctx)

func _make(ctx: DressCtx) -> void:
	var rng := ctx.rng_for("life")
	# --- birds
	var bm := DressMesh.new()
	var c := Color(1, 1, 1)
	# a plump body on its feet, a head held up, a beak, a tail and two folded wings (the script spreads them in flight)
	bm.blob(Vector3(0, 0.075, 0), Vector3(0.036, 0.05, 0.085), c, rng, 0.0, Basis(Vector3.RIGHT, -0.35), true)
	bm.blob(Vector3(0, 0.15, 0.075), Vector3(0.024, 0.026, 0.03), c * 0.85, rng, 0.0, Basis.IDENTITY, true)
	bm.tri(Vector3(-0.008, 0.15, 0.1), Vector3(0.008, 0.15, 0.1), Vector3(0, 0.14, 0.135), Color(0.75, 0.6, 0.3))
	bm.tri(Vector3(-0.02, 0.06, -0.07), Vector3(0.02, 0.06, -0.07), Vector3(0, 0.03, -0.17), c * 0.7)
	for side: float in [-1.0, 1.0]:
		bm.tri(Vector3(side * 0.037, 0.11, 0.04), Vector3(side * 0.085, 0.07, -0.11), Vector3(side * 0.037, 0.05, -0.05), c * 0.7)
		bm.tri(Vector3(side * 0.012, 0.03, 0.0), Vector3(side * 0.012, 0.0, 0.0), Vector3(side * 0.012, 0.0, 0.02), Color(0.6, 0.3, 0.25))
	var bird_mesh := bm.commit()
	var bird_mat := StandardMaterial3D.new()
	bird_mat.vertex_color_use_as_albedo = true
	bird_mat.cull_mode = BaseMaterial3D.CULL_DISABLED
	bird_mat.roughness = 0.8
	bird_mat.albedo_color = Color(0.55, 0.55, 0.6)
	# a flock on each fixed perch of the map (<map>.dress.json): the same on every quality level, they are part of the game
	var box_of := {}
	for i in ctx.boxes.size():
		box_of[ctx.box_ids[i]] = ctx.boxes[i]
	for pd: Dictionary in ctx.dress.get("birdPerches", []):
		var perch := DressCtx.v3(pd["pos"])
		var mn := perch - Vector3(0.7, 0, 0.7)
		var mx := perch + Vector3(0.7, 0, 0.7)
		if box_of.has(str(pd.get("on", ""))) and absf((box_of[str(pd["on"])] as AABB).end.y - perch.y) < 0.05:
			var bx: AABB = box_of[str(pd["on"])]
			mn = Vector3(bx.position.x, perch.y, bx.position.z)
			mx = Vector3(bx.end.x, perch.y, bx.end.z)
		var n := rng.randi_range(3, 6)
		var crows := rng.randf() < 0.4
		var mm := MultiMesh.new()
		mm.transform_format = MultiMesh.TRANSFORM_3D
		mm.use_colors = true
		mm.mesh = bird_mesh
		mm.instance_count = n
		var homes: Array[Transform3D] = []
		var along_x := (mx.x - mn.x) >= (mx.z - mn.z)
		for b in n:
			var t := (b + rng.randf_range(0.2, 0.8)) / n
			var at := Vector3(lerpf(mn.x + 0.2, mx.x - 0.2, t), mx.y + 0.03, (mn.z + mx.z) * 0.5 + rng.randf_range(-0.3, 0.3)) if along_x \
				else Vector3((mn.x + mx.x) * 0.5 + rng.randf_range(-0.3, 0.3), mx.y + 0.03, lerpf(mn.z + 0.2, mx.z - 0.2, t))
			var s := 1.5 if crows else 1.2
			var xf := Transform3D(Basis(Vector3.UP, rng.randf() * TAU).scaled(Vector3(s, s, s)), at)
			homes.append(xf)
			mm.set_instance_transform(b, xf)
			var v := rng.randf_range(0.05, 0.1) if crows else rng.randf_range(0.22, 0.4)
			mm.set_instance_color(b, Color(v, v, v * 1.08))
		var mmi := MultiMeshInstance3D.new()
		mmi.multimesh = mm
		mmi.material_override = bird_mat
		mmi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
		mmi.custom_aabb = AABB(Vector3(mn.x - 60, mn.y, mn.z - 60), Vector3(120 + mx.x - mn.x, 60, 120 + mx.z - mn.z))
		add_child(mmi)
		# the ways out that are open air, so a flock never flies into a wall
		var ways: Array[Vector3] = []
		for k in 8:
			var d := Vector3(sin(k * TAU / 8.0), 0, cos(k * TAU / 8.0))
			if ctx.is_open((mn + mx) * 0.5 + d * 3.0 + Vector3(0, 2.0, 0)) and ctx.is_open((mn + mx) * 0.5 + d * 7.0 + Vector3(0, 4.5, 0)):
				ways.append(d)
		_flocks.append({"mm": mm, "node": mmi, "homes": homes, "state": SIT, "t": 0.0, "center": (mn + mx) * 0.5, "dirs": [], "seed": rng.randf() * 10.0, "ways": ways})
	for z: Dictionary in ctx.dress.get("burnZones", []):
		_zone_ids.append(str(z["id"]))
	_build_tide(ctx)
	# --- seeds and dust on the air, round whoever is looking
	_seeds = _particles(maxi(4, int(40.0 * ctx.density)), 9.0, Vector3(9, 3, 9), Vector3(0.25, -0.02, 0.1), 0.016, Color(0.95, 0.92, 0.8, 0.3), 0.6)
	add_child(_seeds)
	# --- water coming through the roof holes
	var drips := 0
	for br in ctx.breaches:
		var mn: Vector3 = br["min"]
		var mx: Vector3 = br["max"]
		if mx.y - mn.y > 1.0 or drips >= 5:
			continue
		var d := _particles(4, 1.3, Vector3((mx.x - mn.x) * 0.5, 0.02, (mx.z - mn.z) * 0.5), Vector3(0, -9.8, 0), 0.02, Color(0.75, 0.8, 0.82, 0.7), 0.0)
		d.position = Vector3((mn.x + mx.x) * 0.5, mn.y - 0.05, (mn.z + mx.z) * 0.5)
		d.visibility_range_end = 30.0
		add_child(d)
		drips += 1
	# --- flies
	var flies := 0
	for p in ctx.props:
		if p["model"] == "sacks" and flies < 4:
			var mn: Vector3 = p["min"]
			var mx: Vector3 = p["max"]
			var f := _particles(9, 2.5, Vector3(0.5, 0.25, 0.5), Vector3.ZERO, 0.014, Color(0.05, 0.05, 0.04, 0.9), 3.0)
			f.position = Vector3((mn.x + mx.x) * 0.5, mx.y + 0.35, (mn.z + mx.z) * 0.5)
			f.visibility_range_end = 18.0
			add_child(f)
			flies += 1

# --- driven by the game (see Dressing) -------------------------------------------------------------------------

var driven := false                       # true once the game has sent a lift: the camera stand-in is then off
var tide_zones: Array[Dictionary] = []
var _tide_nodes: Array[Dictionary] = []   # {node, low, high}
var _tide := 0.0
var _tide_to := 0.0
var _tide_rate := 0.0
var _wet: Node3D
var _splashes: Array[GPUParticles3D] = []
var _splash_next := 0

func lift(i: int, from := Vector3.INF, by_game := true) -> void:
	if by_game:
		driven = true
	if i < 0 or i >= _flocks.size() or int(_flocks[i]["state"]) != SIT:
		return
	var f: Dictionary = _flocks[i]
	var center: Vector3 = f["center"]
	f["state"] = FLY
	f["t"] = 0.0
	var away := Vector3(center.x - from.x, 0, center.z - from.z).normalized() if from != Vector3.INF else Vector3(sin(float(f["seed"])), 0, cos(float(f["seed"])))
	var best := -2.0
	for d: Vector3 in f["ways"]:
		if d.dot(away) > best:
			best = d.dot(away)
			away = d
	var dirs: Array[Vector3] = []
	for k in (f["homes"] as Array).size():
		var jit := Vector3(sin(k * 12.9 + float(f["seed"])), 0, cos(k * 7.3 + float(f["seed"]))) * 0.5
		dirs.append((away + jit + Vector3(0, 0.75, 0)).normalized() * (6.0 + 2.0 * fposmod(k * 0.37, 1.0)))
	f["dirs"] = dirs

func settle(i: int) -> void:
	if i < 0 or i >= _flocks.size():
		return
	var f: Dictionary = _flocks[i]
	var homes: Array = f["homes"]
	for k in homes.size():
		(f["mm"] as MultiMesh).set_instance_transform(k, homes[k])
	(f["node"] as Node3D).visible = true
	f["state"] = SIT

func settle_all() -> void:
	for i in _flocks.size():
		settle(i)

func _ready() -> void:
	# the game's synced events (docs/GAME-API.md, ideas 5, 15, 16) drive the pictures directly
	var mm := get_node_or_null("/root/MatchManager")
	if mm == null or not mm.has_signal("birds_flushed"):
		return
	mm.connect("map_changed", func(what: String, on: bool) -> void:
		if what == "tide":
			set_tide(on))
	mm.connect("zone_scorched", func(zone: int) -> void:
		if zone >= 0 and zone < _zone_ids.size():
			DressBurn.apply(get_parent(), _zone_ids[zone], true))
	mm.connect("birds_flushed", func(perch: int, pos: Vector3, _by: String) -> void: lift(perch, pos, true))
	mm.connect("birds_returned", func(perch: int) -> void:
		driven = true
		settle(perch))
	mm.connect("round_started", func(_n: int) -> void:
		DressBurn.apply(get_parent(), "", false)
		settle_all())

func set_tide(tide_in: bool, seconds := 20.0) -> void:
	_tide_to = 1.0 if tide_in else 0.0
	_tide_rate = 1.0 / maxf(seconds, 0.001)
	if seconds <= 0.0:
		_tide = _tide_to
		_apply_tide()
	set_process(true)

func splash(at: Vector3, size := 1.0) -> void:
	if _splashes.is_empty():
		return
	var p := _splashes[_splash_next]
	_splash_next = (_splash_next + 1) % _splashes.size()
	p.global_position = at
	p.scale = Vector3.ONE * size
	p.restart()
	p.emitting = true

func _apply_tide() -> void:
	var k := smoothstep(0.0, 1.0, _tide)
	for t in _tide_nodes:
		var n: Node3D = t["node"]
		n.position.y = lerpf(float(t["low"]), float(t["high"]), k)
		n.visible = bool(t.get("always", false)) or _tide > 0.0
	if _wet != null:
		_wet.visible = _tide > 0.6

func _build_tide(ctx: DressCtx) -> void:
	## The river and the cellar pool at the levels the architecture gives (map.arch.tide), a wet strip along the
	## quay edge for when it is in, and a few splash emitters to hand out.
	var arch: Variant = ctx.map.get("arch")
	var tide: Dictionary = (arch as Dictionary).get("tide", {}) if arch is Dictionary else {}
	var river := ctx.root.get_node_or_null("River") as Node3D
	if tide.is_empty() or river == null:
		return
	var high := float(tide.get("river", ctx.water_level))
	_tide_nodes.append({"node": river, "low": ctx.water_level, "high": high, "always": true})
	# what floods: the floors of the river side that lie between the two levels
	var bmin := DressCtx.v3(ctx.data.get("bounds", {}).get("min", {"x": -50, "y": 0, "z": -60}))
	var bmax := DressCtx.v3(ctx.data.get("bounds", {}).get("max", {"x": 50, "y": 0, "z": 60}))
	var shore := bmax.z
	for g in ctx.grounds:
		var gmn: Vector3 = g["min"]
		var gmx: Vector3 = g["max"]
		if gmx.y < high and gmn.z > (bmin.z + bmax.z) * 0.5 and gmn.z < shore:
			shore = gmn.z
	tide_zones.append({"id": "cais", "level": high, "box": AABB(Vector3(bmin.x, -3.0, shore), Vector3(bmax.x - bmin.x, 3.0 + high, bmax.z - shore))})
	for pool: Dictionary in tide.get("pools", []):
		var mn: Vector3 = pool["min"] if pool["min"] is Vector3 else DressCtx.v3(pool["min"])
		var mx: Vector3 = pool["max"] if pool["max"] is Vector3 else DressCtx.v3(pool["max"])
		var level := float(pool["level"])
		tide_zones.append({"id": str(pool.get("id", "pool")), "level": level, "box": AABB(mn, Vector3(mx.x - mn.x, level - mn.y, mx.z - mn.z))})
		var m := DressMesh.new()
		m.quad(Vector3(mn.x, 0, mx.z), Vector3(mx.x, 0, mx.z), Vector3(mx.x, 0, mn.z), Vector3(mn.x, 0, mn.z), Color.WHITE)
		var mi := MeshInstance3D.new()
		mi.name = "TidePool"
		mi.mesh = m.commit()
		# indoors and dark: a still black sheet that mirrors what light there is
		var pm := StandardMaterial3D.new()
		pm.albedo_color = Color(0.035, 0.045, 0.03, 0.9)
		pm.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
		pm.roughness = 0.04      # still water: a mirror for the vault and the light at the end
		pm.metallic = 0.6
		pm.cull_mode = BaseMaterial3D.CULL_DISABLED
		pm.metallic_specular = 0.9
		pm.normal_enabled = true
		pm.normal_texture = ctx.tex(DressCtx.TEX + "water_normal.jpg")
		pm.normal_scale = 0.25
		pm.uv1_triplanar = true
		pm.uv1_world_triplanar = true
		pm.uv1_scale = Vector3(0.25, 0.25, 0.25)
		mi.material_override = pm
		mi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
		mi.ignore_occlusion_culling = true  # a flat sheet just over a floor occluder gets culled by mistake
		mi.visible = false
		ctx.root.add_child(mi)
		_tide_nodes.append({"node": mi, "low": mn.y - 0.05, "high": level})
		# what makes it read as water: a dark wet line up the walls at its edge, and what floats on it.
		# Children of the sheet: they rise, fall and hide with it.
		var extra := DressMesh.new()
		var rng := ctx.rng_for("tide_pool")
		var wet := Color(0.05, 0.05, 0.04, 0.75)
		for g in ctx.grounds:
			var gmn: Vector3 = g["min"]
			var gmx: Vector3 = g["max"]
			if gmx.y >= level or gmx.x < mn.x or gmn.x > mx.x or gmx.z < mn.z or gmn.z > mx.z:
				continue
			# the rim of each flooded floor, a metre at a time, wherever a wall stands behind it
			for e: Array in [[Vector3(gmn.x, 0, gmn.z), Vector3(gmx.x, 0, gmn.z), Vector3(0, 0, -1)], [Vector3(gmx.x, 0, gmx.z), Vector3(gmn.x, 0, gmx.z), Vector3(0, 0, 1)],
					[Vector3(gmn.x, 0, gmx.z), Vector3(gmn.x, 0, gmn.z), Vector3(-1, 0, 0)], [Vector3(gmx.x, 0, gmn.z), Vector3(gmx.x, 0, gmx.z), Vector3(1, 0, 0)]]:
				var a: Vector3 = e[0]
				var b: Vector3 = e[1]
				var out: Vector3 = e[2]
				var steps := maxi(1, int(a.distance_to(b)))
				for k in steps:
					var p0 := a.lerp(b, float(k) / steps)
					var p1 := a.lerp(b, float(k + 1) / steps)
					if ctx.is_open((p0 + p1) * 0.5 + out * 0.15 + Vector3(0, level + 0.15, 0)):
						continue
					var h := rng.randf_range(0.05, 0.09)
					extra.facing(p0 - out * 0.012, p1 - out * 0.012, p1 - out * 0.012 + Vector3(0, h, 0), p0 - out * 0.012 + Vector3(0, h, 0), wet, -out)
			# leaves, a stave, a cork: drifted into the still corners
			for k in int((gmx.x - gmn.x) * (gmx.z - gmn.z) * 0.5):
				var c := Vector3(rng.randf_range(gmn.x + 0.2, gmx.x - 0.2), 0.004, rng.randf_range(gmn.z + 0.2, gmx.z - 0.2))
				if c.x < mn.x or c.x > mx.x or c.z < mn.z or c.z > mx.z:
					continue
				var yaw := Basis(Vector3.UP, rng.randf() * TAU)
				var sx := 0.04 if k % 7 != 0 else 0.3      # mostly leaves, now and then a stave
				var sz := 0.03 if k % 7 != 0 else 0.045
				var col := Color(0.34, 0.27, 0.14, 1.0) if k % 7 != 0 else Color(0.3, 0.22, 0.14, 1.0)
				extra.quad(c + yaw * Vector3(-sx, 0, sz), c + yaw * Vector3(sx, 0, sz), c + yaw * Vector3(sx, 0, -sz), c + yaw * Vector3(-sx, 0, -sz), col * rng.randf_range(0.7, 1.2), Rect2(0, 0, 1, 1), Vector3.UP)
		if not extra.is_empty():
			var ei := MeshInstance3D.new()
			ei.name = "TidePoolEdge"
			ei.mesh = extra.commit()
			var em := StandardMaterial3D.new()
			em.vertex_color_use_as_albedo = true
			em.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
			em.roughness = 0.5
			em.render_priority = 1
			ei.material_override = em
			ei.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
			ei.ignore_occlusion_culling = true
			mi.add_child(ei)
	# wet stone along the edge the water has just reached
	var wm := DressMesh.new()
	var x := bmin.x + 2.0
	while x < bmax.x - 2.0:
		var p := Vector3(x, 0, shore - 1.0)
		var y := ctx.floor_below(p + Vector3(0, 0.5, 0))
		if y > high and y < high + 0.2 and ctx.is_open(p + Vector3(0, 0.1, 0)):
			var q := Vector3(x, y + 0.012, shore - 1.0)
			wm.quad(q + Vector3(-1.9, 0, 1.0), q + Vector3(1.9, 0, 1.0), q + Vector3(1.9, 0, -1.2), q + Vector3(-1.9, 0, -1.2), Color(1, 1, 1, 0.55))
		x += 3.6
	if not wm.is_empty():
		var wi := MeshInstance3D.new()
		wi.name = "TideWet"
		wi.mesh = wm.commit()
		wi.material_override = DressWater._puddle_mat(ctx)
		wi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
		wi.ignore_occlusion_culling = true
		wi.visible = false
		ctx.root.add_child(wi)
		_wet = wi
	for i in 6:
		var sp := _particles(16, 0.55, Vector3(0.18, 0.02, 0.18), Vector3(0, -9.8, 0), 0.05, Color(0.86, 0.9, 0.9, 0.75), 0.0)
		var pm := sp.process_material as ParticleProcessMaterial
		pm.direction = Vector3.UP
		pm.spread = 38.0
		pm.initial_velocity_min = 1.6
		pm.initial_velocity_max = 3.2
		sp.one_shot = true
		sp.explosiveness = 0.95
		sp.preprocess = 0.0
		sp.emitting = false
		add_child(sp)
		_splashes.append(sp)

## Round with a soft edge. Without a picture a particle close to the camera is a bare square.
func _dot() -> GradientTexture2D:
	var g := Gradient.new()
	g.offsets = PackedFloat32Array([0.0, 0.5, 1.0])
	g.colors = PackedColorArray([Color.WHITE, Color.WHITE, Color(1, 1, 1, 0)])
	var t := GradientTexture2D.new()
	t.gradient = g
	t.width = 32
	t.height = 32
	t.fill = GradientTexture2D.FILL_RADIAL
	t.fill_from = Vector2(0.5, 0.5)
	t.fill_to = Vector2(1.0, 0.5)
	return t

func _particles(amount: int, life: float, extents: Vector3, gravity: Vector3, size: float, col: Color, turbulence: float) -> GPUParticles3D:
	var p := GPUParticles3D.new()
	p.amount = amount
	p.lifetime = life
	p.preprocess = life
	p.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	var pm := ParticleProcessMaterial.new()
	pm.emission_shape = ParticleProcessMaterial.EMISSION_SHAPE_BOX
	pm.emission_box_extents = extents
	pm.gravity = gravity
	pm.initial_velocity_min = 0.0
	pm.initial_velocity_max = 0.05
	if turbulence > 0.0:
		pm.turbulence_enabled = true
		pm.turbulence_noise_strength = turbulence
		pm.turbulence_noise_scale = 2.0
	p.process_material = pm
	var q := QuadMesh.new()
	q.size = Vector2(size, size * (4.0 if gravity.y < -5.0 else 1.0))
	var m := StandardMaterial3D.new()
	m.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	m.billboard_mode = BaseMaterial3D.BILLBOARD_PARTICLES
	m.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
	m.albedo_color = col
	m.albedo_texture = _dot()
	m.distance_fade_mode = BaseMaterial3D.DISTANCE_FADE_PIXEL_ALPHA    # gone before one fills the view
	m.distance_fade_min_distance = 0.4
	m.distance_fade_max_distance = 1.2
	q.material = m
	p.draw_pass_1 = q
	p.visibility_aabb = AABB(-extents - Vector3(2, 12, 2), extents * 2.0 + Vector3(4, 14, 4))
	return p

func _process(delta: float) -> void:
	if _tide != _tide_to:
		_tide = move_toward(_tide, _tide_to, delta * _tide_rate)
		_apply_tide()
	var cam := get_viewport().get_camera_3d()
	if cam == null:
		return
	var eye := cam.global_position
	_seeds.global_position = eye + Vector3(0, 0.6, 0)
	for f in _flocks:
		var state: int = f["state"]
		var center: Vector3 = f["center"]
		var near := Vector2(eye.x - center.x, eye.z - center.z).length()
		if state == SIT:
			if not driven and near < SCARE and absf(eye.y - center.y) < 6.0:
				lift(_flocks.find(f), eye, false)
			continue
		f["t"] = float(f["t"]) + delta
		var t: float = f["t"]
		var mm: MultiMesh = f["mm"]
		if state == FLY:
			var homes: Array = f["homes"]
			var dirs: Array = f["dirs"]
			for i in homes.size():
				var home: Transform3D = homes[i]
				var v: Vector3 = dirs[i]
				var flap := sin(t * 22.0 + i * 1.7)
				var fwd := v.normalized()
				var bs := Basis.looking_at(-fwd, Vector3.UP).scaled(Vector3(3.2, 1.0 + flap * 0.5, 1.2))
				mm.set_instance_transform(i, Transform3D(bs, home.origin + v * t * minf(1.0, 0.3 + t) + Vector3(0, 0.6, 0) * minf(t, 1.0)))
			if t > 7.0:
				f["state"] = GONE
				(f["node"] as Node3D).visible = false
		elif t > RETURN_AFTER and (driven or near > 28.0):
			var homes: Array = f["homes"]
			for i in homes.size():
				mm.set_instance_transform(i, homes[i])
			(f["node"] as Node3D).visible = true
			f["state"] = SIT
