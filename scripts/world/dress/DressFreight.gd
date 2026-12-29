class_name DressFreight
extends RefCounted
## Atlantic terminal. The coloured hulls, machinery and truck exactly reuse the old stack volumes.
## All the other large silhouettes are seaward of the map.

const STEEL := Color("#40545b")
const PAINT := Color("#d28a2e")
const RUST := Color("#8d5139")
const HULLS := ["#37737a", "#b65530", "#415672", "#ab4533", "#ca892e", "#8d9588", "#386060"]

static func build(ctx: DressCtx) -> void:
	_cargo(ctx)
	_lanes(ctx)
	_quay(ctx)
	_floods(ctx)
	_clutter(ctx)

static func machinery(ctx: DressCtx, box: AABB) -> void:
	# Two steel lifting cages. A closed rear and side panels back the drum so no one
	# can see another player through a solid box. The two winches face opposite spawns.
	var c := box.get_center()
	var side := signf(c.z)
	DressYard.fit(ctx, "winch", box.grow(-0.035), Color.WHITE, side > 0)
	DressYard.block(ctx, "yard_iron", c - Vector3.BACK * side * 1.24, Vector3(2.58, 1.7, 0.1), STEEL)
	for s: float in [-1, 1]:
		var edge := c + Vector3.RIGHT * s * 1.25
		DressYard.block(ctx, "yard_iron", edge, Vector3(0.09, 1.69, 2.58), STEEL)
		DressYard.sign_at(ctx, 1, edge + Vector3(s * 0.05, 0.58, 0), Vector3.RIGHT * s, 2.5, 0.21)
		DressYard.sign_at(ctx, 2, edge + Vector3(s * 0.05, -0.07, 0), Vector3.RIGHT * s, 1.3, 0.48)
		for y: float in [-0.79, 0.79]:
			DressYard.block(ctx, "yard_iron", c + Vector3(0, y, s * 1.23), Vector3(2.6, 0.13, 0.14), PAINT)
	# The lid is a perch: chequer plate with a painted edge, its lifting eyes and its number.
	DressYard.block(ctx, "tread", c + Vector3.UP * 0.825, Vector3(2.5, 0.06, 2.5), STEEL * 1.25)
	for s: float in [-1, 1]:
		DressYard.sign_at(ctx, 1, c + Vector3(0, 0.858, s * 1.08), Vector3.UP, 2.4, 0.22)
		for z: float in [-0.86, 0.86]:
			DressYard.block(ctx, "yard_iron", c + Vector3(s * 0.98, 0.85, z), Vector3(0.05, 0.02, 0.2), RUST)
	DressYard.sign_at(ctx, 2, c + Vector3(0, 0.858, 0), Vector3.UP, 1.5, 0.56, Color(0.9, 0.88, 0.8), 0.0 if side > 0 else PI)

static func _cargo(ctx: DressCtx) -> void:
	# A 20-foot ISO box. Continuous UVs across the folded sheet let the lettering
	# follow the ribs at grazing angles. UV2.x is the tone of a rib, and 0 on the hardware.
	var m := DressMesh.new()
	m.box(Transform3D(Basis.IDENTITY, Vector3.DOWN * 0.0175), Vector3(5.89, 2.605, 2.25), Color(0.68, 0.68, 0.68))  # down to the roof of the one below
	for side: float in [-1, 1]:
		var fold := [0.0, 0.17, 0.5, 0.67, 1.0]
		for i in 18:
			for k in 4:
				var u0: float = (i + fold[k]) / 18.0
				var u1: float = (i + fold[k + 1]) / 18.0
				var a := Vector3((u0 - 0.5) * 5.78 * side, -1.2, (1.18 if k in [1, 2] else 1.13) * side)
				var b := Vector3((u1 - 0.5) * 5.78 * side, -1.2, (1.18 if k in [0, 1] else 1.13) * side)
				var tone := 1.0 if k == 1 else 0.77
				m.quad(a, b, b + Vector3.UP * 2.4, a + Vector3.UP * 2.4, Color.WHITE, Rect2(u0, 0, u1 - u0, 1), Vector3.ZERO, tone, tone)
		for s: float in [-1, 1]:
			m.box(Transform3D(Basis.IDENTITY, Vector3(0, s * 1.237, side * 1.145)), Vector3(5.98, 0.12, 0.105), Color.WHITE)
			m.box(Transform3D(Basis.IDENTITY, Vector3(s * 2.926, 0, side * 1.138)), Vector3(0.14, 2.59, 0.12), Color.WHITE)
			m.box(Transform3D(Basis.IDENTITY, Vector3(side * 2.95, 0, s * 0.535)), Vector3(0.04, 2.45, 1.05), Color(0.85, 0.85, 0.85))
			for z: float in [0.19, 0.85]:
				m.box(Transform3D(Basis.IDENTITY, Vector3(side * 2.982, 0, s * z)), Vector3(0.034, 2.54, 0.048), Color(0.32, 0.32, 0.32))
				m.box(Transform3D(Basis.IDENTITY, Vector3(side * 2.993, -0.42, s * (z + 0.11))), Vector3(0.015, 0.06, 0.28), Color(0.45, 0.45, 0.45))
	var mat := ShaderMaterial.new()
	mat.shader = load("res://shaders/freight_steel.gdshader")
	mat.set_shader_parameter("oxide", ctx.tex(DressCtx.TEX + "rust_albedo.jpg"))
	mat.set_shader_parameter("atlas", ctx.tex(DressCtx.DTEX + "yard.png"))
	ctx.mm_kind("iso", m.commit(), mat, 230.0)
	for p in ctx.props:
		var mn: Vector3 = p["min"]
		var mx: Vector3 = p["max"]
		if p["model"] == "hauler":
			DressYard.fit(ctx, "hauler", AABB(mn, mx - mn))
			ctx.shadow_box(mn, mx)
		if p["model"] != "container":
			continue
		var id: String = p["id"]
		var rng := ctx.rng_for(id)
		ctx.shadow_box(mn, mx)
		for slot in DressProps.slots(mn, mx, DressProps.NOMINAL["container"]):
			var a: Vector3 = slot[0]
			var b: Vector3 = slot[1]
			var size := DressProps._dims(a, b)
			var bs := DressProps._frame(a, b).basis * Basis.from_scale(size / Vector3(6, 2.6, 2.4))
			var c := (a + b) * 0.5
			var idx := rng.randi_range(0, HULLS.size() - 1)
			var ink := 2 if rng.randf() < 0.86 else 0
			if id.begins_with("a_") or id.begins_with("b_"):
				var east := id.begins_with("b_")
				if rng.randf() < 0.65:
					idx = 1 if east else 0
				if id.ends_with("divider_south") and c.z > 12 and a.y > 2:
					ink = 7 if east else 6
				if id.ends_with("perimeter") and c.z < -24 and a.y > 2:
					ink = 5 if east else 4
			if id.ends_with("shield") or id.begins_with("crown"):
				ink = 0 if absf(c.x) < 1 else 2
				idx = 2 if ink == 0 else 4
			ctx.mm_add("iso", Transform3D(bs, c), Color(HULLS[idx]), Color(ink, rng.randf(), 0, 0))

static func _lanes(ctx: DressCtx) -> void:
	var rng := ctx.rng_for("rain")
	# The wall-run route stays a continuous colour band. Bolted marine panels
	# sit flush over the tiled base material. The two sides use different paint.
	for i in ctx.boxes.size():
		if ctx.box_kinds[i] != "wallrun":
			continue
		var b := ctx.boxes[i]
		var east := b.get_center().x > 0.0
		var n := Vector3.LEFT if east else Vector3.RIGHT
		var bs := DressYard.frame(n)
		var c := b.get_center() + n * (b.size.x * 0.5 + 0.018)
		var finish := Color("#a35431") if east else Color("#297482")
		var count := roundi(b.size.z / 2.0)
		var width := b.size.z / count
		for j in count:
			var p := c + bs.x * ((j - (count - 1) * 0.5) * width)
			DressYard.block(ctx, "yard_iron", p - n * 0.013, Vector3(width - 0.008, b.size.y, 0.05), finish * rng.randf_range(0.82, 1.04), bs)
			if j % 3 == 1:
				DressYard.sign_at(ctx, 3, p + n * 0.02, n, 1.7, 0.75, Color(0.91, 0.83, 0.66), PI if n.x < 0 else 0.0)
			DressSigns.decal(ctx, DressSigns.D_DRIP, p + Vector3.UP * 0.46, n, width, 2.8, 0, Color(0.7, 0.43, 0.22, 0.85), 0.026)
		for y: float in [-1.76, 1.76]:
			DressYard.block(ctx, "yard_iron", c + Vector3.UP * y + n * 0.02, Vector3(b.size.z, 0.13, 0.04), PAINT, bs)
	# Paint in the tarmac, down both wheel tracks and around the loading bays.
	for side: float in [-1, 1]:
		var n := Vector3.BACK * side
		DressYard.sign_at(ctx, 0, Vector3(0, 5.69, side * 1.514), n, 3.6, 0.84)
		for x: float in [-4.02, 4.02]:
			DressYard.sign_at(ctx, 1, Vector3(x, 5.69, side * 1.514), n, 3.8, 0.48)
		for y: float in [5.21, 6.14]:
			DressYard.block(ctx, "yard_iron", Vector3(0, y, side * 1.519), Vector3(12.04, 0.09, 0.063), PAINT)
		# the walkway side of the same guard: stiffeners, a painted grab rail, stripes along the toe plate
		for i in 9:
			DressYard.block(ctx, "yard_iron", Vector3((i - 4) * 1.46, 5.7, side * 1.283), Vector3(0.075, 0.98, 0.036), STEEL)
		DressYard.block(ctx, "yard_iron", Vector3(0, 6.13, side * 1.277), Vector3(11.98, 0.055, 0.05), PAINT)
		for i in 6:
			DressYard.sign_at(ctx, 1, Vector3((i - 2.5) * 1.98, 5.31, side * 1.262), -n, 1.98, 0.19)
		for z: float in [-23.2, 23.2]:
			DressYard.sign_at(ctx, 6 if side < 0 else 7, Vector3(17.7 * side, 0.012, z), Vector3.UP, 4, 1.6)
			DressYard.sign_at(ctx, 1, Vector3(side * 4.5, 0.011, z * 1.09), Vector3.UP, 8.9, 0.64)
		for j in 8:
			var z := (j - 3.5) * 5.6
			DressYard.block(ctx, "yard_iron", Vector3(side * 0.16, 0.005, z), Vector3(0.135, 0.01, 3.1), PAINT)
			DressSigns.decal(ctx, DressSigns.D_TYRE, Vector3(side * 1.55, 0, z), Vector3.UP, 2.2, 5.7, rng.randf_range(-0.09, 0.09))
		for j in 13:
			DressYard.block(ctx, "yard_iron", Vector3(side * 13.28, 0.004, -20.0 + j * 3.2), Vector3(0.16, 0.008, 2.93), PAINT)
		DressYard.sign_at(ctx, 4 if side < 0 else 5, Vector3(20 * side, 5.09, -22.38), Vector3.BACK, 1.55, 0.18)
	# Dark core behind the truck's wheels. It still stops shots to the ground.
	DressYard.block(ctx, "yard_iron", Vector3(0, 0.53, 0), Vector3(6.32, 1.06, 1.76), Color("#1b2022"))
	DressYard.block(ctx, "yard_iron", Vector3(-0.275, 1.2, 0), Vector3(5.75, 0.4, 1.8), Color("#1b2022"))  # and its frame
	for k in 85:
		var p := Vector3(rng.randf_range(-29, 29), 0, rng.randf_range(-32, 32))
		if not ctx.is_open(p + Vector3.UP * 0.1) or (absf(p.x) > 10 and p.z < -9 and p.z > -28):
			continue  # keep the entire site, including the uneven painted loop, dry
		DressWater.puddle(ctx, p, rng.randf_range(1.1, 3.8), rng.randf_range(0.5, 1.45), 1.0, rng.randf_range(-0.4, 0.4))
		if k % 3 == 0:
			DressSigns.decal(ctx, DressSigns.D_OIL, p, Vector3.UP, 3.7, 2.1, rng.randf() * TAU)
	for s: float in [-1, 1]:
		for z: float in [-6.0, 5.0, 14.0, 21.0]:
			DressWater.puddle(ctx, Vector3(rng.randf_range(1, 4) * s, 0, z), 1.7, 3.4, 1.0, 0.32)
	_air(ctx)

static func _quay(ctx: DressCtx) -> void:
	var rng := ctx.rng_for("wharf")
	# Cast bollards and one low slatted pallet, modelled once each.
	var bollard := DressMesh.new()
	bollard.box(Transform3D(Basis.IDENTITY, Vector3(0, 0.036, 0)), Vector3(0.52, 0.072, 0.42), STEEL)
	bollard.cyl(Transform3D.IDENTITY, 0.17, 0.13, 0.31, 10, STEEL)
	bollard.cyl(Transform3D(Basis.IDENTITY, Vector3(0.04, 0.31, 0)), 0.22, 0.20, 0.085, 10, PAINT, true, true)
	ctx.mm_kind("bollard", bollard.commit(), ctx.mat_surface("metal", 0.7, 0.6, 0.32), 42.0)
	var slats := DressMesh.new()
	for i in 7:
		slats.box(Transform3D(Basis.IDENTITY, Vector3((i - 3) * 0.17, 0.123, 0)), Vector3(0.145, 0.034, 0.94), Color.WHITE)
	for z: float in [-0.4, 0, 0.4]:
		slats.box(Transform3D(Basis.IDENTITY, Vector3(0, 0.052, z)), Vector3(1.2, 0.105, 0.1), Color("#b2a288"))
	ctx.mm_kind("pallet", slats.commit(), ctx.mat_surface("planks_old", 0.54), 46.0)
	for side: float in [-1, 1]:
		for z: float in [-28, -8, 12, 21, 28]:
			var foot := Vector3(side * 29.53, 0, z)
			ctx.mm_add("bollard", Transform3D(Basis.IDENTITY, foot))
			ctx.mm_add("pallet", Transform3D(Basis(Vector3.UP, 1.46), foot + Vector3(-side * 0.22, 0, 1.1)))
			DressYard.item(ctx, "tyre", foot + Vector3(-side * 0.28, 0, -0.88), 0.21, rng.randf() * TAU)
		for z: float in [-30, -14, 3, 18, 30]:
			var p := Vector3(side * 35.6, 0, z)
			for i in 4:
				DressYard.item(ctx, "drum_b" if i % 2 == 0 else "drum_a", p + Vector3(i % 2, 0, floori(i / 2.0)), 1.06, rng.randf() * TAU)
		if DressProps.has("tug"):
			# alongside and light in the water, so wheelhouse, funnels and mast stand over the boxes from the yard
			var at := Vector3(47.9 * side, -4.9, -9.0 * side)
			var berth := Basis(Vector3.UP, (PI if side > 0 else 0.0) + 0.04).scaled(Vector3.ONE * 1.12)
			DressProps.put(ctx, "tug", at, (PI if side > 0 else 0.0) + 0.04, Vector3.ONE * 1.12)
			DressYard.glow(ctx, at + berth * Vector3(0.03, 18.84, -1.08), Vector3(0.2, 0.3, 0.2), Color(5.0, 0.45, 0.22), Basis.IDENTITY, 0.45, 0.3 * side)
			var line := ctx.buf("quay_line", ctx.mat_surface("cloth", 1.2), Vector3.INF, 0.0, false)
			for z: float in [-13.5, -5.0, 6.0, 13.0]:
				var rope := PackedVector3Array()
				var from := Vector3(side * 38.4, 0.3, at.z + z * 1.25)
				var to := Vector3(side * 42.6, 1.5, at.z + z)
				for k in 8:
					rope.append(from.lerp(to, k / 7.0) - Vector3.UP * sin(k / 7.0 * PI) * 0.7)
				line.tube(rope, PackedFloat32Array([0.05, 0.05, 0.05, 0.05, 0.05, 0.05, 0.05, 0.05]), 5, Color("#a08c62"))
				ctx.mm_add("bollard", Transform3D(Basis.IDENTITY.scaled(Vector3.ONE * 1.4), Vector3(from.x, 0, from.z)))
	_gantry(ctx)
	_fence(ctx)

static func _gantry(ctx: DressCtx) -> void:
	var m := DressMesh.new()
	# Cab, counterweight and tapered steel trestles. Cantilevered boom with a top stay.
	for s: float in [-1, 1]:
		for z: float in [-3.6, 3.6]:
			m.beam(Vector3(7.5 * s, 0, z), Vector3(4 * s, 16, z), 0.82, 0.85, RUST)
			m.beam(Vector3(6.6 * s, 5, z), Vector3(-4 * s, 16, z), 0.25, 0.3, RUST)
			m.beam(Vector3(4 * s, 16.4, z), Vector3(0, 25, z), 0.42, 0.42, PAINT)
			m.beam(Vector3(0, 25, z), Vector3(0, 16.7, 23 * s + 5), 0.088, 0.088, STEEL)
		m.beam(Vector3(4 * s, 16, -18), Vector3(4 * s, 16, 28), 0.87, 1.35, RUST)
		for j in 12:
			var z := j * 3.8 - 18.0
			m.beam(Vector3(3.9 * s, 16, z), Vector3(-3.9 * s, 16, z + 3.8), 0.23, 0.24, STEEL)
		m.beam(Vector3(1.5 * s, 16, 13), Vector3(1.5 * s, 10.1, 13), 0.08, 0.08, STEEL)
	m.beam(Vector3(0, 25, -3.6), Vector3(0, 25, 3.6), 0.52, 0.52, PAINT)
	m.box(Transform3D(Basis.IDENTITY, Vector3(0, 16, -12)), Vector3(9, 5.4, 7), STEEL)
	m.box(Transform3D(Basis.IDENTITY, Vector3(3.8, 14, 6)), Vector3(3.6, 3, 3.2), PAINT)
	m.box(Transform3D(Basis.IDENTITY, Vector3(3.8, 14.2, 6)), Vector3(3.68, 1.27, 3.3), Color("#22313a"))
	m.box(Transform3D(Basis.IDENTITY, Vector3(0, 10.1, 13)), Vector3(6.2, 0.55, 2.4), PAINT)
	ctx.mm_kind("gantry", m.commit(), ctx.mat_surface("metal", 0.27, 0.93, 0.24), 260.0)
	for x: float in [-18, 18]:
		ctx.mm_add("gantry", Transform3D(Basis(Vector3.UP, 0.18 * signf(x)), Vector3(x, -0.3, -37.5)))
	ctx.mm_add("gantry", Transform3D(Basis(Vector3.UP, PI + 0.22), Vector3(6, -0.3, 37.5)))

static func _floods(ctx: DressCtx) -> void:
	# Sodium lamps: four slim masts against the ends of the long stacks, where the lanes open, and taller ones on
	# the quay behind the boxes. The four in the yard are solid, each exactly as thick as its propCollider in
	# freight.dress.json.
	var m := DressMesh.new()
	m.box_mm(Vector3(-0.08, 0, -0.08), Vector3(0.08, 6.95, 0.08), STEEL, true)
	m.box_mm(Vector3(-0.084, 0, -0.084), Vector3(0.084, 1.1, 0.084), PAINT, true)
	m.box_mm(Vector3(-0.14, 0, -0.084), Vector3(0.14, 0.03, 0.14), STEEL, true)
	m.beam(Vector3(0, 6.9, 0), Vector3(0, 7.12, 1.15), 0.06, 0.06, STEEL)
	m.beam(Vector3(0, 6.2, 0.02), Vector3(0, 6.98, 0.6), 0.035, 0.035, STEEL)
	m.box(Transform3D(Basis(Vector3.RIGHT, 0.28), Vector3(0, 7.1, 1.32)), Vector3(0.46, 0.15, 0.64), STEEL * 0.8)
	ctx.mm_kind("mast", m.commit(), ctx.mat_surface("metal", 0.7, 0.8, 0.3))
	const SODIUM := Color(1.0, 0.60, 0.26)
	const GLASS := Color(4.4, 1.9, 0.42)
	for x: float in [-11.2, 11.2]:
		for z: float in [18.09, -23.09]:
			var bs := Basis(Vector3.UP, 0.0 if z > 0 else PI)
			var foot := Vector3(x, 0, z)
			ctx.mm_add("mast", Transform3D(bs, foot))
			DressYard.shade(ctx, foot, 0.09, 6.9, 4)
			DressYard.glow(ctx, foot + bs * Vector3(0, 7.015, 1.33), Vector3(0.36, 0.03, 0.5), GLASS, bs * Basis(Vector3.RIGHT, 0.28))
			if ctx.density >= 0.5:  # daylight carries the yard; on Low the lamps only glow
				DressYard.lamp(ctx, foot + bs * Vector3(0, 6.5, 1.5), SODIUM, 15.0, 7.0)
	for s: float in [-1, 1]:
		for z: float in [-26.0, 4.0, 24.0]:
			var bs := Basis(Vector3.UP, -s * PI * 0.5) * Basis.from_scale(Vector3.ONE * 1.75)
			var foot := Vector3(s * 35.4, 0, z * s)
			ctx.mm_add("mast", Transform3D(bs, foot))
			DressYard.glow(ctx, foot + bs * Vector3(0, 7.0, 1.33), Vector3(0.7, 0.09, 0.9), GLASS, bs.orthonormalized() * Basis(Vector3.RIGHT, 0.28))

static func _clutter(ctx: DressCtx) -> void:
	var rng := ctx.rng_for("yardwork")
	# Drains: iron channels let into the tarmac across the lanes, flush with it.
	for s: float in [-1, 1]:
		for z: float in [21.2, -8.9]:
			for i in 9:
				DressYard.block(ctx, "tread", Vector3(s * (13.4 + i * 1.02), 0.003, z), Vector3(1.0, 0.012, 0.34), Color("#3a4245") * rng.randf_range(0.8, 1.1))
		for z: float in [-15.5, 15.5]:
			for i in 7:
				DressYard.block(ctx, "tread", Vector3((i - 3) * 1.02, 0.003, z), Vector3(1.0, 0.012, 0.34), Color("#3a4245") * rng.randf_range(0.8, 1.1))
	# Cones, shin high, left against the things they were guarding.
	var cone := DressMesh.new()
	cone.box_mm(Vector3(-0.17, 0, -0.17), Vector3(0.17, 0.03, 0.17), Color("#2b2f31"), true)
	var tones := [Color("#d9622b"), Color("#d8d2c2"), Color("#d9622b")]
	for i in 3:
		cone.cyl(Transform3D(Basis.IDENTITY, Vector3.UP * (0.03 + i * 0.14)), 0.125 - i * 0.034, 0.091 - i * 0.034, 0.14, 9, tones[i], i == 2)
	ctx.mm_kind("cone", cone.commit(), ctx.mat_surface("concrete", 0.8), 45.0)
	for s: float in [-1, 1]:
		for p: Vector2 in [Vector2(-7.15, 9.4), Vector2(-7.2, 12.5), Vector2(-3.85, 12.6), Vector2(3.0, 7.7), Vector2(7.05, 5.3), Vector2(-9.0, 24.6), Vector2(9.0, 24.6), Vector2(4.9, -2.9), Vector2(-20.6, 17.9), Vector2(19.55, 10.8)]:
			var at := Vector3(p.x * s, 0, p.y * s)
			if ctx.clear_radius(at + Vector3.UP * 0.1, 0.15):
				var lean := Basis(Vector3.UP, rng.randf() * TAU)
				if rng.randf() < 0.22:  # knocked over
					lean = lean * Basis(Vector3.RIGHT, PI * 0.5 + 0.28)
					at.y = 0.14
				ctx.mm_add("cone", Transform3D(lean, at))
	# Beacons on the crane heads and the tips of their booms.
	for g: Array in [[Vector3(-18, -0.3, -37.5), -0.18], [Vector3(18, -0.3, -37.5), 0.18], [Vector3(6, -0.3, 37.5), PI + 0.22]]:
		var xf := Transform3D(Basis(Vector3.UP, g[1]), g[0])
		for p: Vector3 in [Vector3(0, 25.5, 0), Vector3(-4, 16.9, 27.6), Vector3(4, 16.9, 27.6)]:
			DressYard.glow(ctx, xf * p, Vector3.ONE * 0.36, Color(5.0, 0.45, 0.22), Basis.IDENTITY, 0.5, 0.0 if p.x == 0 else 0.5)
		for x: float in [-2.4, 2.4]:  # work lights under the trolley
			DressYard.glow(ctx, xf * Vector3(x, 9.78, 13), Vector3(0.6, 0.08, 0.4), Color(4.2, 3.6, 2.6), xf.basis)

static func _fence(ctx: DressCtx) -> void:
	var rail := DressMesh.new()
	for y: float in [0.2, 1.85]:
		rail.beam(Vector3(-2, y, 0), Vector3(2, y, 0), 0.055, 0.055, STEEL)
	rail.beam(Vector3(-2, 0, 0), Vector3(-2, 2.16, 0), 0.085, 0.085, STEEL)
	for s: float in [-1, 1]:
		for i in range(-8, 20):
			var x := i * 0.2
			var a := clampf(-x, 0, 1.65)
			var b := clampf(4 - x, 0, 1.65)
			rail.beam(Vector3((x + a - 2) * s, 0.2 + a, 0), Vector3((x + b - 2) * s, 0.2 + b, 0), 0.014, 0.014, STEEL)
	ctx.mm_kind("quay_fence", rail.commit(), ctx.mat_surface("metal"), 72.0)
	for s: float in [-1, 1]:
		for i in 16:
			ctx.mm_add("quay_fence", Transform3D(Basis(Vector3.UP, PI * 0.5), Vector3(s * 39, 0, i * 4 - 30)))

static func _air(ctx: DressCtx) -> void:
	var q := QuadMesh.new()
	var mat := ShaderMaterial.new()
	mat.shader = load("res://shaders/harbor_wind.gdshader")
	mat.set_shader_parameter("mist", ctx.tex(DressCtx.TEX + "rust_albedo.jpg"))
	ctx.mm_kind("salt_air", q, mat, 135.0)
	ctx.mm_kind("scraps", q, mat, 29.0)
	var rng := ctx.rng_for("crosswind")
	for s: float in [-1, 1]:
		for i in 8:
			var bs := Basis(Vector3.UP, PI * 0.5) * Basis.from_scale(Vector3(17, 4, 1))
			ctx.mm_add("salt_air", Transform3D(bs, Vector3(s * 41, 5, i * 10 - 35)), Color.WHITE, Color(1, rng.randf(), 0, 0))
	for i in 60:
		var p := Vector3(rng.randf_range(-28, 28), 0.1, rng.randf_range(-8, 31))
		if ctx.is_open(p):
			ctx.mm_add("scraps", Transform3D(Basis(Vector3.RIGHT, -1.32) * Basis.from_scale(Vector3(0.14, 0.09, 1)), p), Color.WHITE, Color(0, rng.randf(), 0, 0))
