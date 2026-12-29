class_name DressSandgate
extends RefCounted
## Citadel at the edge of a dry salt lake. Keep the carved work on solid lintels
## and wall faces. All the hanging cloth belongs to an existing overhead slab.

const CLAY := Color("#af5332")
const IVORY := Color("#ebc991")
const TEAL := Color("#26646d")
const BRASS := Color("#b17a39")

static func build(ctx: DressCtx) -> void:
	var stone := DressMesh.new()
	stone.box(Transform3D.IDENTITY, Vector3.ONE, Color.WHITE)
	# Light kinds have no range: the whole map is then one draw, cheaper than a dozen chunks of a few triangles.
	ctx.mm_kind("adobe", stone.commit(), ctx.mat_surface("plaster", 0.41))
	_masonry(ctx)
	_relief(ctx)
	_market(ctx)
	_palms(ctx)
	_horizon(ctx)
	_sand(ctx)
	_paving(ctx)
	_roofs(ctx)
	_tunnel(ctx)
	_signals(ctx)

static func _masonry(ctx: DressCtx) -> void:
	# Arch stones surround a shallow recessed tympanum. The entire relief is
	# ABOVE the rectangular portal so the corners of a shot stay clear.
	var trim := DressMesh.new()
	for i in 23:
		var a := PI * i / 23
		var b := PI * (i + 1) / 23
		var p := Vector3(cos(a), sin(a), 0)
		var q := Vector3(cos(b), sin(b), 0)
		var inner := Vector3(0.90, 0.76, 1)
		var key := 1.0 if i != 11 else 1.08
		var c := IVORY if i % 2 == 0 else CLAY
		trim.tri_facing(Vector3.ZERO, p, q, TEAL, Vector3.BACK)
		trim.facing(p * inner + Vector3.BACK * 0.024, p * key + Vector3.BACK * 0.024, q * key + Vector3.BACK * 0.024, q * inner + Vector3.BACK * 0.024, c, Vector3.BACK)
		trim.facing(p * inner, q * inner, q * inner + Vector3.BACK * 0.024, p * inner + Vector3.BACK * 0.024, c.darkened(0.4), -p)
	ctx.mm_kind("voussoirs", trim.commit(), ctx.mat_surface("plaster", 0.45))
	var lantern := DressMesh.new()
	var dark := Color("#422f25")
	lantern.cyl(Transform3D.IDENTITY, 0.105, 0.16, 0.27, 8, Color("#ffc569"))
	for i in 8:
		var dir := Vector3(cos(i * PI / 4), 0, sin(i * PI / 4))
		lantern.beam(dir * 0.107, dir * 0.162 + Vector3.UP * 0.27, 0.021, 0.021, dark)
	lantern.cyl(Transform3D(Basis.IDENTITY, Vector3.UP * 0.27), 0.19, 0.03, 0.15, 8, BRASS)
	lantern.cyl(Transform3D(Basis.IDENTITY, Vector3.DOWN * 0.08), 0.03, 0.13, 0.08, 8, BRASS)
	lantern.beam(Vector3.UP * 0.42, Vector3.UP * 0.58, 0.022, 0.022, dark)
	lantern.beam(Vector3.UP * 0.58, Vector3(0, 0.58, -0.36), 0.05, 0.05, dark)
	ctx.mm_kind("lantern", lantern.commit(), ctx.mat_surface("metal", 1.0, 0.8, 0.18))
	for i in ctx.boxes.size():
		var id := ctx.box_ids[i]
		var b := ctx.boxes[i]
		var c := b.get_center()
		if id == "well" and DressProps.has("well"):
			DressYard.fit(ctx, "well", b)
			# The basin has eight sides and the map's box four: a slab under its chipped foot, and a water jar
			# standing in each corner, where the box stops shots.
			DressYard.block(ctx, "adobe", Vector3(c.x, 0.04, c.z), Vector3(4.14, 0.09, 4.14), Color("#a98f69"))
			var jar := DressMesh.new()
			jar.lathe(Transform3D.IDENTITY, PackedVector2Array([Vector2(0.17, 0), Vector2(0.27, 0.2), Vector2(0.335, 0.47), Vector2(0.29, 0.7), Vector2(0.17, 0.82), Vector2(0.19, 0.91), Vector2(0.15, 0.91), Vector2(0.13, 0.8)]), 16, Color.WHITE)
			jar.cyl(Transform3D(Basis.IDENTITY, Vector3.UP * 0.56), 0.335, 0.325, 0.04, 16, Color("#63442d"), false)
			ctx.mm_kind("jar", jar.commit(), ctx.mat_surface("plaster", 1.4))
			for k in 4:
				var corner := Vector3(1.0 if k % 2 else -1.0, 0, 1.0 if k > 1 else -1.0)
				var foot := Vector3(c.x, 0.08, c.z) + corner * 1.63
				ctx.mm_add("jar", Transform3D(Basis(Vector3.UP, k * 1.3), foot), CLAY if k % 3 else IVORY)
				DressYard.shade(ctx, foot, 0.15, 0.86)  # its neck and foot, then its belly: all of it stays inside the jar
				DressYard.shade(ctx, foot + Vector3.UP * 0.2, 0.25, 0.5)
			DressYard.shade(ctx, Vector3(c.x, 0, c.z), 2.0, 0.94, 8)
		elif id in ["long_arch", "mid_door_top", "a_gate_top", "b_gate_top", "b_door_top", "tunnel_front"]:
			var n := Vector3.BACK if b.size.x > b.size.z else Vector3.RIGHT
			var span := 4.32 if id == "mid_door_top" else maxf(b.size.x, b.size.z)
			var label := 14
			if id == "a_gate_top":
				label = 12
			elif id.begins_with("b_") or id == "tunnel_front":
				label = 13
			for s: float in [-1, 1]:
				var foot := Vector3(c.x, b.position.y, c.z) + s * n * (0.5 * minf(b.size.x, b.size.z) + 0.015)
				_portal(ctx, foot, s * n, span, b.size.y, label)
		elif ctx.box_kinds[i] == "wallrun":
			var n := Vector3.RIGHT if c.x < 0 else Vector3.LEFT
			var bs := DressYard.frame(n)
			var center := c + n * (b.size.x * 0.5 + 0.018)
			var tint := TEAL if c.x < 0 else CLAY
			DressYard.block(ctx, "adobe", center - n * 0.013, Vector3(b.size.z, b.size.y, 0.05), tint, bs)  # let into the lane, no slit at its ends
			var count := roundi(b.size.z / 1.7)
			for k in count:
				var p := center + bs.x * (b.size.z * ((k + 0.5) / count - 0.5)) + n * 0.022
				DressYard.sign_at(ctx, 11, p + Vector3.UP * 1.49, n, b.size.z / count, 0.42)
				if k % 3 == 1:
					DressYard.sign_at(ctx, 3, p, n, 2.0, 0.68, IVORY, PI if n.x < 0 else 0.0)
				elif k % 5 == 0:
					DressSigns.decal(ctx, DressSigns.D_DRIP, p - Vector3.UP * 0.24, n, 1.8, 3.1, 0, Color(0.6, 0.38, 0.21, 0.69))
		elif id == "mid_footbridge":
			for s: float in [-1, 1]:
				for j in 12:
					DressYard.sign_at(ctx, 11, Vector3(j * 1.5 - 8.25, c.y, c.z + s * 2.26), Vector3.BACK * s, 1.5, 0.34)
		elif id == "watchtower" or id.begins_with("roof_storey"):
			for n: Vector3 in [Vector3.BACK, Vector3.FORWARD, Vector3.RIGHT, Vector3.LEFT]:
				var bs := DressYard.frame(n)
				var width := b.size.x
				var p := Vector3(c.x, b.end.y - 0.37, c.z) + n * (width * 0.5 + 0.109)
				for k in roundi(width / 1.42):
					var tile := width / roundf(width / 1.42)
					DressYard.sign_at(ctx, 11, p + bs.x * ((k + 0.5) * tile - width * 0.5), n, tile, 0.4)
				DressYard.block(ctx, "adobe", p + Vector3.UP * 0.27, Vector3(width + 0.22, 0.15, 0.14), CLAY, bs)

static func _portal(ctx: DressCtx, foot: Vector3, n: Vector3, span: float, height: float, label: int) -> void:
	var bs := DressYard.frame(n)
	var rise := height * 0.87
	DressYard.block(ctx, "voussoirs", foot, Vector3(span * 0.495, rise, 1), Color.WHITE, bs)
	DressYard.sign_at(ctx, label, foot + Vector3.UP * rise * 0.35 + n * 0.04, n, minf(span * 0.48, rise * 1.56), rise * 0.58)
	for s: float in [-1, 1]:
		var edge := foot + bs.x * (span * 0.5 + 0.23) * s
		# The tunnel has a roof on one side at the lintel height. Leave the underside clear.
		if not ctx.is_open(edge + n * 0.32 - Vector3.UP * 0.35):
			continue
		if ctx.is_open(edge - n * 0.23 - Vector3.UP):
			continue
		for i in 9:
			var h := foot.y / 9
			var p := edge - Vector3.UP * ((i + 0.5) * h)
			DressYard.block(ctx, "adobe", p, Vector3(0.45, h - 0.012, 0.14), CLAY if i % 2 else IVORY, bs)
		DressYard.block(ctx, "adobe", edge - Vector3.UP * 0.06, Vector3(0.59, 0.18, 0.17), IVORY, bs)
		ctx.mm_add("lantern", Transform3D(bs, edge + n * 0.34 - Vector3.UP * 0.64))

static func _relief(ctx: DressCtx) -> void:
	# What stands out of the walls. Timber and cloth keep above 2.35 m: the band of wall a player is seen
	# against stays plain. The skyline teeth are only on the outer ring, ankle high.
	var wood := ctx.mat_surface("wood", 1.1)
	var toron := DressMesh.new()
	toron.box(Transform3D(Basis.IDENTITY, Vector3(0, 0, 0.17)), Vector3(0.125, 0.125, 0.40), Color.WHITE)
	ctx.mm_kind("toron", toron.commit(), wood)
	var tooth := DressMesh.new()
	tooth.box_mm(Vector3(-0.36, 0, -0.14), Vector3(0.36, 0.24, 0.14), Color.WHITE, true)
	tooth.box_mm(Vector3(-0.17, 0.24, -0.14), Vector3(0.17, 0.46, 0.14), Color.WHITE, true)
	ctx.mm_kind("merlon", tooth.commit(), ctx.mat_surface("plaster", 0.41))
	# a latticed oriel, 1.5 wide and 1.9 high: a dark room behind turned bars, a carved foot and a lean-to cap
	var oriel := DressMesh.new()
	var frame := Color(1.0, 1.0, 1.0)
	oriel.box_mm(Vector3(-0.68, 0.14, 0), Vector3(0.68, 1.62, 0.36), Color(0.10, 0.08, 0.07))
	for x: float in [-0.71, 0.71]:
		oriel.box_mm(Vector3(x - 0.05, 0.1, 0), Vector3(x + 0.05, 1.66, 0.45), frame)
		oriel.beam(Vector3(x * 0.8, 0.1, 0.36), Vector3(x * 0.8, -0.3, 0.02), 0.09, 0.09, frame * 0.8)
	for y: float in [0.1, 0.62, 1.66]:
		oriel.box_mm(Vector3(-0.76, y - 0.05, 0), Vector3(0.76, y + 0.05, 0.47), frame * 0.92)
	for i in 9:
		var x := (i - 4) * 0.147
		oriel.box_mm(Vector3(x - 0.018, 0.15, 0.37), Vector3(x + 0.018, 1.61, 0.41), frame * 0.84, true)
	for i in 6:
		var y := 0.27 + i * 0.24
		oriel.box_mm(Vector3(-0.66, y - 0.016, 0.385), Vector3(0.66, y + 0.016, 0.42), frame * 0.8, true)
	oriel.quad(Vector3(-0.86, 1.70, 0.56), Vector3(0.86, 1.70, 0.56), Vector3(0.80, 1.96, 0), Vector3(-0.80, 1.96, 0), frame * 0.75)
	oriel.box_mm(Vector3(-0.86, 1.66, 0), Vector3(0.86, 1.71, 0.56), frame * 0.7)
	ctx.mm_kind("oriel", oriel.commit(), wood)
	for w in ctx.walls:
		var n: Vector3 = w["normal"]
		var mid := ctx.wall_point(w, float(w["width"]) * 0.5, 2.0, 0.5)
		if absf(mid.x) > 61.5 or absf(mid.z) > 68.8:
			continue  # the backs of the outer houses
		var id: String = w["building"]
		var bs := DressYard.frame(n)
		var rng := ctx.rng_for("relief_%s_%s" % [id, w["side"]])
		var width: float = w["width"]
		var high: float = w["height"]
		var open := func(u: float, v: float) -> bool: return ctx.is_open(ctx.wall_point(w, u, v, 0.3))
		if id.begins_with("perimeter") or id.begins_with("corner"):
			var teeth := roundi(width / 1.2)
			for i in teeth:
				var u := (i + 0.5) * width / teeth
				if open.call(u, high - 0.5):
					DressYard.block(ctx, "merlon", ctx.wall_point(w, u, high, -0.06), Vector3.ONE, Color("#dcb27c") * rng.randf_range(0.88, 1.04), bs)
		else:
			_beam_ends(ctx, w, high - 0.46, rng)
		for o: Dictionary in w["openings"]:
			var r: Rect2 = o["rect"]
			var u := r.get_center().x
			if r.position.y > 3.3:
				var luck := rng.randf()
				if not open.call(u, r.position.y - 0.3) or ctx.near_story(ctx.wall_point(w, u, r.position.y)):
					continue
				if luck < 0.2 and r.size.y < 1.5:
					DressYard.block(ctx, "oriel", ctx.wall_point(w, u, r.position.y - 0.24, 0.02), Vector3.ONE, Color("#8b5f3c") * rng.randf_range(0.8, 1.05), bs)
				elif luck < 0.36 and r.position.y > 3.7:
					DressYard.rug(ctx, ctx.wall_point(w, u, r.position.y - 0.72, 0.15), n, Vector2(1.0, 1.46), 0.0, rng)  # airing on the sill
			elif r.position.y < 0.3 and r.size.y > 2.5 and rng.randf() < 0.22 and ctx.wall_free(w, Rect2(r.end.x + 0.2, 2.3, 0.5, 0.9), false, 0.0) and open.call(r.end.x + 0.45, 2.6):
				ctx.mm_add("lantern", Transform3D(bs, ctx.wall_point(w, r.end.x + 0.45, 2.52, 0.34)))
	# The high court walls are bare boxes in the map: give each face a run of blind arches between a dado of
	# pilasters and a mosaic course.
	for i in ctx.boxes.size():
		var id := ctx.box_ids[i]
		if not (id.begins_with("a_wall_") or id.begins_with("b_south_") or id in ["b_west_n", "b_west_m", "b_west_s"]):
			continue
		var b := ctx.boxes[i]
		var along_x := b.size.x > b.size.z
		for s: float in [-1, 1]:
			var n := (Vector3.BACK if along_x else Vector3.RIGHT) * s
			var bs := DressYard.frame(n)
			var width := b.size.x if along_x else b.size.z
			var foot := b.get_center() - Vector3.UP * b.size.y * 0.5 + n * (b.size.z if along_x else b.size.x) * 0.5
			var w := {"origin": foot - bs.x * width * 0.5, "right": bs.x, "normal": n, "width": width}
			var rng := ctx.rng_for("court_%s_%d" % [id, s])
			_beam_ends(ctx, w, 5.45, rng)
			DressYard.block(ctx, "adobe", foot + Vector3.UP * 5.9 + n * 0.03, Vector3(width + 0.12, 0.2, 0.2), IVORY, bs)
			var tiles := roundi(width / 1.42)
			for k in tiles:
				DressYard.sign_at(ctx, 11, ctx.wall_point(w, (k + 0.5) * width / tiles, 4.42, 0.02), n, width / tiles, 0.4)
			var arches := floori((width - 0.8) / 2.9)
			for k in arches:
				var u := (k + 0.5) * width / arches
				var clear := true
				for q: Vector2 in [Vector2(0, 0.6), Vector2(-1.1, 2.7), Vector2(1.1, 2.7), Vector2(0, 3.4)]:
					clear = clear and ctx.is_open(ctx.wall_point(w, u + q.x, q.y, 0.25))
				if not clear:
					continue
				DressYard.block(ctx, "adobe", ctx.wall_point(w, u, 1.27, 0.005), Vector3(1.72, 2.54, 0.02), Color("#a67a52"), bs)
				DressYard.block(ctx, "voussoirs", ctx.wall_point(w, u, 2.54, 0.018), Vector3(0.98, 0.98, 1), Color.WHITE, bs)
				for e: float in [-0.94, 0.94]:
					DressYard.block(ctx, "adobe", ctx.wall_point(w, u + e, 1.27, 0.02), Vector3(0.17, 2.54, 0.07), IVORY, bs)
					for v: float in [0.11, 2.47]:
						DressYard.block(ctx, "adobe", ctx.wall_point(w, u + e, v, 0.03), Vector3(0.25, 0.2, 0.1), CLAY, bs)
				if rng.randf() < 0.6:
					DressSigns.decal(ctx, DressSigns.D_DRIP, ctx.wall_point(w, u + rng.randf_range(-0.5, 0.5), 3.1, 0.0), n, 2.4, 2.3, 0, Color(0.56, 0.38, 0.23, 0.7), 0.024)

static func _beam_ends(ctx: DressCtx, w: Dictionary, v: float, rng: RandomNumberGenerator) -> void:
	var bs := DressYard.frame(w["normal"])
	var count := roundi(float(w["width"]) / 0.82)
	for i in count:
		var p := ctx.wall_point(w, (i + 0.5) * float(w["width"]) / count, v)
		if ctx.is_open(p + (w["normal"] as Vector3) * 0.3) and rng.randf() > 0.06:
			DressYard.block(ctx, "toron", p, Vector3(1, 1, rng.randf_range(0.75, 1.1)), Color("#7a5638") * rng.randf_range(0.75, 1.1), bs)

static func _roofs(ctx: DressCtx) -> void:
	# The flat roofs are part of the fight: rugs laid out to dry, a few water jars, blown sand. Nothing over shin height.
	for w in ctx.walls:
		if str(w["side"]) != "s" or not str(w["building"]).begins_with("block_"):
			continue
		var rng := ctx.rng_for("roof_" + str(w["building"]))
		for i in 26:
			var p := ctx.wall_point(w, rng.randf_range(1.2, float(w["width"]) - 1.2), float(w["height"]), -rng.randf_range(1.2, 32.0))
			if not ctx.clear_radius(p + Vector3.UP * 0.2, 1.1) or absf(ctx.floor_below(p + Vector3.UP * 0.1) - p.y) > 0.01 or absf(ctx.floor_below(p + Vector3(0.9, 0.1, 0.9)) - p.y) > 0.01:
				continue
			if i % 3 == 0:
				DressYard.rug(ctx, p + Vector3.UP * (0.016 + i * 0.0015), Vector3.UP, Vector2(1.3, 2.1), rng.randf() * PI, rng)  # one may lie over another
			elif i % 3 == 1:
				for k in 3:
					var q := p + Vector3(rng.randf_range(-0.35, 0.35), 0, rng.randf_range(-0.35, 0.35))
					ctx.mm_add("pitcher", Transform3D(Basis(Vector3.UP, rng.randf() * TAU).scaled(Vector3.ONE * rng.randf_range(0.8, 1.1)), q), CLAY if k else IVORY)
			else:
				DressYard.block(ctx, "drift", p, Vector3(rng.randf_range(2.5, 4.5), 0.35, rng.randf_range(1.0, 2.0)), Color("#f3e3c4"), Basis(Vector3.UP, rng.randf() * TAU))

static func _tunnel(ctx: DressCtx) -> void:
	# The covered street was black at midday. Lanterns on the joists, each with a small shadowless light.
	for p: Vector3 in [Vector3(45, 0, 42), Vector3(43.4, 0, 32), Vector3(46.4, 0, 22), Vector3(48, 0, 13), Vector3(46, 0, 4.6), Vector3(36, 0, 5.4), Vector3(26, 0, 4.4)]:
		var at := p + Vector3.UP * 2.74
		ctx.mm_add("lantern", Transform3D(Basis.IDENTITY, at))
		DressYard.glow(ctx, at + Vector3.UP * 0.13, Vector3(0.17, 0.24, 0.17), Color(3.4, 1.9, 0.75), Basis(Vector3.UP, 0.4))
		DressYard.lamp(ctx, at - Vector3.UP * 0.12, Color(1.0, 0.78, 0.53), 9.5, 2.0)

static func _signals(ctx: DressCtx) -> void:
	# The garrison's radio masts in the north yard, and the line poles either side of mid's mouth. These are solid:
	# they stand outside the map's boxes, each exactly as thick as its propCollider in sandgate.dress.json.
	var drab := Color("#74775a")
	var mast := DressMesh.new()
	mast.box_mm(Vector3(-0.08, 0, -0.08), Vector3(0.08, 6.4, 0.08), drab, true)
	mast.box_mm(Vector3(-0.05, 6.4, -0.05), Vector3(0.05, 9.4, 0.05), drab)
	for y: float in [0.0, 3.2, 6.36]:
		mast.box_mm(Vector3(-0.11, y, -0.08), Vector3(0.11, y + 0.07, 0.11), drab * 0.6)
	mast.beam(Vector3(-0.95, 8.5, 0), Vector3(0.95, 8.5, 0), 0.05, 0.05, drab)
	for x: float in [-0.92, -0.34, 0.34, 0.92]:
		mast.cyl(Transform3D(Basis.IDENTITY, Vector3(x, 8.5, 0)), 0.018, 0.007, 1.8, 4, Color("#34362f"))
	mast.cyl(Transform3D(Basis(Vector3.RIGHT, PI * 0.5), Vector3(0, 7.4, 0.05)), 0.38, 0.38, 0.24, 14, drab, true, true, drab * 1.3)
	for x: float in [-1.5, 1.5]:
		mast.beam(Vector3(0, 8.3, -0.05), Vector3(x, 6.0, -2.6), 0.014, 0.014, Color("#34362f"))
	ctx.mm_kind("radio_mast", mast.commit(), ctx.mat_surface("metal", 0.8, 0.95, 0.15))
	var pole := DressMesh.new()
	var timber := Color("#b09a7c")
	pole.box_mm(Vector3(-0.09, 0, -0.09), Vector3(0.09, 6.9, 0.09), timber, true)
	pole.box_mm(Vector3(-0.14, 6.0, -0.03), Vector3(-0.09, 6.78, 0.03), Color("#4a4640"))
	for y: float in [6.1, 6.36, 6.62]:
		pole.cyl(Transform3D(Basis.IDENTITY, Vector3(-0.17, y - 0.045, 0)), 0.05, 0.05, 0.09, 8, Color("#e9e2cf"), true, true)
	ctx.mm_kind("line_pole", pole.commit(), ctx.mat_surface("wood", 1.0))
	var wire := ctx.buf("line_wire", ctx.mat_surface("metal", 1.0), Vector3.INF, 0.0, false)
	var hang := func(from: Vector3, to: Vector3, sag: float) -> void:
		var pts := PackedVector3Array()
		var radii := PackedFloat32Array()
		for k in 9:
			pts.append(from.lerp(to, k / 8.0) - Vector3.UP * sin(k / 8.0 * PI) * sag)
			radii.append(0.013)
		wire.tube(pts, radii, 4, Color("#2f2a26"))
	for s: float in [-1, 1]:
		ctx.mm_add("radio_mast", Transform3D(Basis.IDENTITY, Vector3(18.26 * s, 0, -53.91)))
		DressYard.shade(ctx, Vector3(18.26 * s, 0, -53.91), 0.07, 9.3, 4)
		DressYard.glow(ctx, Vector3(18.26 * s, 9.48, -53.91), Vector3(0.11, 0.16, 0.11), Color(5.0, 0.4, 0.2), Basis.IDENTITY, 0.5, 0.25 * s)
		var foot := Vector3(9.11 * s, 0, 46.9)
		ctx.mm_add("line_pole", Transform3D(Basis(Vector3.UP, 0.0 if s > 0 else PI), foot))
		DressYard.shade(ctx, foot, 0.09, 6.8, 4)
		var at := foot + Vector3(0, 2.72, 0.45)
		ctx.mm_add("lantern", Transform3D(Basis.IDENTITY, at))
		DressYard.glow(ctx, at + Vector3.UP * 0.13, Vector3(0.17, 0.24, 0.17), Color(3.4, 1.9, 0.75), Basis(Vector3.UP, 0.4))
	for y: float in [6.1, 6.36, 6.62]:
		hang.call(Vector3(-8.94, y, 46.9), Vector3(8.94, y, 46.9), 0.42)
	hang.call(Vector3(9.2, 6.7, 46.92), Vector3(15.2, 9.6, 46.86), 0.3)
	hang.call(Vector3(-9.2, 6.2, 46.92), Vector3(-17.6, 5.72, 46.9), 0.22)
	hang.call(Vector3(-17.6, 5.72, 46.9), Vector3(-24.75, 4.3, 46.95), 0.2)

static func _market(ctx: DressCtx) -> void:
	var pot := DressMesh.new()
	pot.lathe(Transform3D.IDENTITY, PackedVector2Array([Vector2(0.09, 0), Vector2(0.17, 0.17), Vector2(0.16, 0.26), Vector2(0.075, 0.36), Vector2(0.09, 0.4), Vector2(0.06, 0.4), Vector2(0.05, 0.31)]), 10, Color.WHITE)
	pot.cyl(Transform3D(Basis.IDENTITY, Vector3.UP * 0.235), 0.167, 0.165, 0.032, 10, Color("#63442d"), false)
	ctx.mm_kind("pitcher", pot.commit(), ctx.mat_surface("plaster", 2.0), 35.0)
	var rag := DressMesh.new()
	var cloth := ShaderMaterial.new()
	cloth.shader = load("res://shaders/dress_cloth.gdshader")
	cloth.set_shader_parameter("wind", 0.055)
	var rng := ctx.rng_for("silk")
	for i in 24:
		var x := i / 24.0 - 0.5
		var u := x + 1.0 / 24.0
		var h := rng.randf_range(0.57, 0.97)
		var col := Color.WHITE if i % 6 < 5 else Color(0.38, 0.38, 0.38)
		rag.quad(Vector3(x, -h, 0), Vector3(u, -h, 0), Vector3(u, 0, 0), Vector3(x, 0, 0), col, Rect2(x + 0.5, 0, 1.0 / 24, 1), Vector3.BACK, 1, 0)
		rag.tri(Vector3(x, -h, 0), Vector3(x + 0.024, -1.0, 0), Vector3(u, -h, 0), col * 0.8, Vector2.ZERO, Vector2.ONE, Vector2.RIGHT, Vector3.BACK, 0.7)
	ctx.mm_kind("valance", rag.commit(), cloth)
	var canvas := ctx.mat_surface("cloth", 1.1)
	var roll := DressMesh.new()
	roll.cyl(Transform3D(Basis(Vector3.RIGHT, PI / 2), Vector3(0, 0, -0.45)), 0.11, 0.11, 0.9, 10, Color.WHITE, true, true)
	ctx.mm_kind("bolt", roll.commit(), canvas, 38.0)
	var hues: Array[Color] = [CLAY, TEAL, IVORY, Color("#b78938"), Color("#763941")]
	DressYard.sign_at(ctx, 15, Vector3(-24.75, 3.62, 46.94), Vector3.BACK, 3.4, 1.24)
	for i in ctx.boxes.size():
		var b := ctx.boxes[i]
		var id := ctx.box_ids[i]
		if id.ends_with("awning") or id in ["short_canopy", "b_window_shade"]:
			var bs := DressProps._frame(b.position, b.end).basis
			var d := DressProps._dims(b.position, b.end)
			var shade := CLAY if id.contains("red") else (BRASS if id.contains("gold") else TEAL)
			var mid := b.get_center()
			# The lowest lintel is 2.70. Even at full deflection the hems stay above 2.45.
			for s: float in [-1, 1]:
				var edge := mid + bs.z * (d.z * 0.5 + 0.03) * s
				DressYard.block(ctx, "valance", edge, Vector3(d.x, 0.24, 1), shade, bs)
				for j in 6:
					var p := edge + bs.x * ((j - 2.5) * d.x / 6) - Vector3.UP * 0.09
					if j % 2 == 0:
						DressYard.sign_at(ctx, 11, p + bs.z * s * 0.044, bs.z * s, d.x / 6, 0.12)
			for j in 14:
				var p := mid + bs.x * ((j - 6.5) * d.x / 14)
				DressYard.block(ctx, "canvas", p, Vector3(d.x / 14, d.y + 0.024, d.z), IVORY if j % 4 == 0 else shade, bs)
		if not id.ends_with("_counter"):
			continue
		var n := Vector3.FORWARD if id.contains("gold") else Vector3.BACK
		var bs := DressYard.frame(n)
		var center := b.get_center()
		var label := 8 if id.contains("red") else (9 if id.contains("blue") else 10)
		DressYard.sign_at(ctx, label, center + n * (b.size.z * 0.5 + 0.014), n, 2.6, 0.88)
		for s: float in [-1, 1]:
			var p := center + bs.x * s * 4.30
			ctx.mm_add("lantern", Transform3D(bs.scaled(Vector3.ONE * 0.59), Vector3(p.x, 2.50, p.z) + n * 3.63))
		for j in 19:
			var p := center + bs.x * ((j - 9) * 0.39) + n * rng.randf_range(0.31, 0.84)
			p.y = b.end.y
			if label == 9 or j in [3, 4, 5, 6, 14]:
				for k in 2:
					ctx.mm_add("bolt", Transform3D(bs, p + Vector3.UP * (0.11 + 0.22 * k)), hues[(j + k) % hues.size()])
			elif j % 5 != 0:
				ctx.mm_add("pitcher", Transform3D(bs.scaled(Vector3.ONE * rng.randf_range(0.61, 1.04)), p), CLAY if j % 3 else TEAL)

static func _palms(ctx: DressCtx) -> void:
	# Feathered fronds: an arching rib with separate tapered leaflets, in two ranks, over a skirt of dead ones.
	# Crown origins are at least 5.4 m off the street and nothing hangs lower than 4 m.
	var crown := DressMesh.new()
	var rng := ctx.rng_for("oasis")
	var frond := func(dir: Vector3, length: float, rise: float, fall: float, hue: Color, pairs: int, reach: float) -> void:
		var side := dir.cross(Vector3.UP)
		var rib := func(t: float) -> Vector3: return dir * length * t * (1.0 - 0.18 * t) + Vector3.UP * (rise * t - fall * t * t)
		for j in 7:
			var a: Vector3 = rib.call(j / 7.0)
			var b: Vector3 = rib.call((j + 1) / 7.0)
			var w := side * lerpf(0.035, 0.008, j / 7.0)
			crown.quad(a - w, a + w, b + w, b - w, hue.lerp(Color("#b99b5e"), 0.5))
		for j in pairs:
			var t := lerpf(0.12, 1.0, float(j) / (pairs - 1))
			var at: Vector3 = rib.call(t)
			var fwd := ((rib.call(minf(t + 0.05, 1.05)) as Vector3) - at).normalized()
			var l := reach * pow(sin(PI * (0.14 + 0.78 * t)), 0.7)
			for s: float in [-1, 1]:
				var out := (side * s * 0.9 + fwd * 0.62 + Vector3.DOWN * (0.16 + 0.2 * rng.randf())).normalized()
				crown.tri(at - fwd * 0.034, at + fwd * 0.034, at + out * l * rng.randf_range(0.86, 1.08), hue * rng.randf_range(0.72, 1.18))
	for i in 19:
		var dir := Vector3.RIGHT.rotated(Vector3.UP, i * 2.4)
		var hue := Color("#8a9448").lerp(Color("#4c6a38"), rng.randf())
		if i % 6 == 0:
			hue = Color("#b3954f")
		if i % 2 == 0:
			frond.call(dir, rng.randf_range(2.3, 2.9), 2.5, 2.9, hue, 20, 0.62)
		else:
			frond.call(dir, rng.randf_range(2.7, 3.3), 1.35, 2.35, hue, 22, 0.66)
	for i in 9:
		frond.call(Vector3.RIGHT.rotated(Vector3.UP, i * 0.71), 0.85, 0.12, 1.25, Color("#9a7a4a") * rng.randf_range(0.8, 1.1), 9, 0.34)
	for i in 5:  # dates
		var hang := Vector3(0.34, -0.28, 0).rotated(Vector3.UP, i * 1.3)
		crown.blob(hang, Vector3(0.12, 0.22, 0.12), Color("#a9572a"), rng, 0.2, Basis.IDENTITY, true)
	var mat := ctx.mat_surface("plaster", 1.2).duplicate() as StandardMaterial3D
	mat.cull_mode = BaseMaterial3D.CULL_DISABLED
	ctx.mm_kind("date_palm", crown.commit(), mat, 165.0, true)
	# The trunk, a metre high here and stretched to its box: leaf bases lapping upwards, a boss of them under the crown.
	var trunk := DressMesh.new()
	const RINGS := 26
	for i in RINGS:
		var t := float(i) / RINGS
		var r := lerpf(0.222, 0.165, minf(t * 1.6, 1.0)) if i < RINGS - 3 else 0.225
		var tone := Color("#8f7857").lerp(Color("#6a553f"), rng.randf())
		trunk.cyl(Transform3D(Basis(Vector3.UP, i * 0.9), Vector3.UP * t), r * 0.78, r, 1.18 / RINGS, 9, tone * 0.55, true, false, tone)
	ctx.mm_kind("palm_trunk", trunk.commit(), ctx.mat_surface("wood", 1.4), 165.0)
	for i in ctx.boxes.size():
		if ctx.box_ids[i].contains("palm"):
			var b := ctx.boxes[i]
			var foot := b.get_center() - Vector3.UP * b.size.y * 0.5
			var turn := Basis(Vector3.UP, rng.randf() * TAU)
			ctx.mm_add("date_palm", Transform3D(turn, foot + Vector3.UP * b.size.y))
			ctx.mm_add("palm_trunk", Transform3D(turn * Basis.from_scale(Vector3(1, b.size.y, 1)), foot))
			DressYard.shade(ctx, foot, 0.12, b.size.y)

static func _horizon(ctx: DressCtx) -> void:
	# Domes and the radar station are outside the perimeter. Even a player on
	# the upper route can see every other roof without looking through props.
	var dome := DressMesh.new()
	var profile := PackedVector2Array([Vector2(1, 0), Vector2(1, 0.15), Vector2(0.96, 0.37), Vector2(0.81, 0.59), Vector2(0.6, 0.77), Vector2(0.35, 0.9), Vector2(0.05, 1.02)])
	dome.lathe(Transform3D.IDENTITY, profile, 24, Color.WHITE)
	dome.cyl(Transform3D(Basis.IDENTITY, Vector3.UP), 0.043, 0.012, 0.3, 10, BRASS)
	ctx.mm_kind("cupola", dome.commit(), ctx.mat_surface("plaster", 0.4))
	var base := DressMesh.new()
	base.box(Transform3D(Basis.IDENTITY, Vector3(0, 0.5, 0)), Vector3.ONE, IVORY)
	base.box(Transform3D(Basis.IDENTITY, Vector3(0, 0.94, 0)), Vector3(1.09, 0.055, 1.09), CLAY)
	base.box(Transform3D(Basis.IDENTITY, Vector3(0, 0.77, 0)), Vector3(1.02, 0.085, 1.02), TEAL)
	for i in 4:
		var bs := Basis(Vector3.UP, i * PI * 0.5)
		for j in 4:
			base.box(Transform3D(bs, bs * Vector3((j - 1.5) * 0.22, 0.66, 0.502)), Vector3(0.08, 0.14, 0.02), Color("#473426"))
	ctx.mm_kind("citadel", base.commit(), ctx.mat_surface("plaster", 0.18))
	for tower: Vector3 in [Vector3(-73, 16, -35), Vector3(-71, 10, 20), Vector3(-35, 14, -86), Vector3(-23, 21, -86), Vector3(72, 12, 15), Vector3(52, 18, -86), Vector3(29, 13, 82), Vector3(-6, 18, 83)]:
		var w := 7.0 if tower.y > 15.0 else 13.0
		var at := Vector3(tower.x, -3, tower.z)
		DressYard.block(ctx, "citadel", at, Vector3(w, tower.y + 3, w), Color.WHITE)
		DressYard.block(ctx, "cupola", tower, Vector3(w, w * 0.81, w) * 0.5, TEAL if w > 8 else IVORY)
	if DressProps.has("dish"):
		DressYard.block(ctx, "citadel", Vector3(8, -3, -82), Vector3(18, 14, 18), Color.WHITE)
		DressProps.put(ctx, "dish", Vector3(8, 11, -82), -1.05, Vector3.ONE * 1.72)
		DressYard.block(ctx, "citadel", Vector3(-76, -3, 56), Vector3(15, 14, 15), Color.WHITE)
		DressProps.put(ctx, "dish", Vector3(-76, 11, 56), -0.5)
		for d: Array in [[Vector3(8, 11, -82), -1.05, 1.72], [Vector3(-76, 11, 56), -0.5, 1.0]]:  # a warning light on each rim
			DressYard.glow(ctx, d[0] + Basis(Vector3.UP, d[1]) * Vector3(-3.4, 15.72, 1.1) * d[2], Vector3.ONE * 0.3 * d[2], Color(5.0, 0.4, 0.2), Basis.IDENTITY, 0.4)

static func _sand(ctx: DressCtx) -> void:
	var rng := ctx.rng_for("sirocco")
	# Low shoulders of blown sand at the foot of the buildings. The outer edge runs under the floor,
	# avoiding a straight seam on the paving.
	var drift := DressMesh.new()
	var lump := PackedFloat32Array()
	for i in 13:
		lump.append(rng.randf_range(0.78, 1.0))
	var skin := func(i: int, k: int) -> Vector3:
		var t := i / 12.0
		var body := sin(t * PI) * lump[i]
		var f := k / 5.0
		return Vector3(t - 0.5, body * 0.2 * (0.5 + 0.5 * cos(f * PI)) - 0.022, body * f - 0.1)
	var tilt := func(i: int, k: int) -> Vector3:
		var dx := (skin.call(mini(i + 1, 12), k) as Vector3) - (skin.call(maxi(i - 1, 0), k) as Vector3)
		var dz := (skin.call(i, mini(k + 1, 5)) as Vector3) - (skin.call(i, maxi(k - 1, 0)) as Vector3)
		return dz.cross(dx * Vector3(4, 1, 1)).normalized()
	for i in 12:
		for k in 5:
			for c: Array in [[0, 0, 0, 1, 1, 1], [0, 0, 1, 1, 1, 0]]:
				var p: Array[Vector3] = []
				var n: Array[Vector3] = []
				for q in 3:
					p.append(skin.call(i + c[q * 2], k + c[q * 2 + 1]))
					n.append(tilt.call(i + c[q * 2], k + c[q * 2 + 1]))
				drift._tri_n(p[0], p[1], p[2], n[0], n[1], n[2], Color.WHITE, Color.WHITE, Color.WHITE)
	ctx.mm_kind("drift", drift.commit(), ctx.mat_surface("sand", 0.36), 46.0)
	var chip := DressMesh.new()
	chip.blob(Vector3(0, 0.3, 0), Vector3(0.6, 0.42, 0.5), Color.WHITE, rng, 0.4)
	ctx.mm_kind("chip", chip.commit(), ctx.mat_surface("stone", 1.6), 40.0)
	for w in ctx.walls:
		var n: Vector3 = w["normal"]
		var bs := DressYard.frame(n)
		var u := 1.7
		while u < float(w["width"]) - 1.6:
			var p := ctx.wall_point(w, u, 0, 0.095)
			u += rng.randf_range(3.2, 6.0)
			if absf(p.x) > 61.2 or absf(p.z) > 68.4 or absf(p.y) > 0.1 or not ctx.is_open(p + Vector3.UP * 0.2):
				continue
			if _near_site(p):
				continue
			var reach := rng.randf_range(0.62, 1.6)
			DressYard.block(ctx, "drift", p, Vector3(rng.randf_range(2.6, 5.2), 1, reach), Color("#f3e3c4"), bs)
			DressSigns.decal(ctx, DressSigns.D_MOULD, p + Vector3.UP * 0.5, n, 3.6, 1.5, 0, Color(1.0, 0.86, 0.62, 0.5))
			for k in rng.randi_range(2, 6):  # what has come off the wall above
				var q := p + bs.x * rng.randf_range(-1.8, 1.8) + n * rng.randf_range(0.05, 1.5)
				if ctx.is_open(q + Vector3.UP * 0.12):
					DressYard.block(ctx, "chip", q, Vector3.ONE * rng.randf_range(0.05, 0.17), Color(1.5, 1.3, 1.02) * rng.randf_range(0.7, 1.0), Basis(Vector3.UP, rng.randf() * TAU))
			if rng.randf() < 0.58:
				for k in 6:
					var q := p + bs.x * rng.randf_range(-0.62, 0.62) + n * reach * rng.randf_range(0.52, 1.2)
					if ctx.is_open(q + Vector3.UP * 0.12):
						DressGrowth.tuft(ctx, q, rng.randf_range(0.2, 0.445), rng.randf_range(0.35, 0.68), DressGrowth.DRY if k < 5 else DressGrowth.SPRIG, rng, Color("#fbcd80"))
	# army lorries went in by both gates
	for track: Array in [[Vector3(26, 0, 58), Vector3(44.4, 0, 52)], [Vector3(-26, 0, 60), Vector3(-49, 0, 50)], [Vector3(-50.2, 0, 47), Vector3(-50.6, 0, 11)]]:
		var from: Vector3 = track[0]
		var way: Vector3 = (track[1] as Vector3) - from
		for i in ceili(way.length() / 4.8):
			DressSigns.decal(ctx, DressSigns.D_TYRE, from + way.normalized() * (i + 0.5) * 4.8, Vector3.UP, 2.7, 5.0, atan2(way.x, way.z), Color(0.72, 0.55, 0.36, 0.75), 0.016)
	for i in 130:
		var p := Vector3(rng.randf_range(-60, 60), 0, rng.randf_range(-68, 68))
		if ctx.is_open(p + Vector3.UP * 0.1) and not _near_site(p):
			DressSigns.decal(ctx, DressSigns.D_BLOTCH if i % 3 else DressSigns.D_CRACK, p, Vector3.UP, 4.1, 3.6, rng.randf() * PI, Color(0.85, 0.57, 0.25, 0.52))

static func _near_site(p: Vector3) -> bool:
	return (p.x < -26 and p.z < -25) or (p.x > 29 and p.z < -12 and p.z > -48)

static func _paving(ctx: DressCtx) -> void:
	# The older map already specifies the extents of the paved courts. These are
	# flush patches below all paint, without another surface for the physics ray.
	var slab := PlaneMesh.new()
	slab.size = Vector2.ONE
	var mat := ShaderMaterial.new()
	mat.shader = load("res://shaders/sandgate_paving.gdshader")
	mat.set_shader_parameter("flags", ctx.tex(DressCtx.TEX + "granite_albedo.jpg"))
	mat.set_shader_parameter("grain", ctx.tex(DressCtx.TEX + "sand_albedo.jpg"))
	mat.set_shader_parameter("mosaic", ctx.tex(DressCtx.TEX + "azulejo_star_albedo.jpg"))
	ctx.mm_kind("paving", slab, mat)
	for d: Dictionary in ctx.data.decor:
		var id := str(d["id"])
		if not id.begins_with("cobble") and not id in ["flags_tunnel", "plaza_inlay"]:
			continue
		var a := DressCtx.v3(d["min"])
		var b := DressCtx.v3(d["max"])
		var size := Vector3(b.x - a.x, 1, b.z - a.z)
		var c := Vector3((a.x + b.x) * 0.5, 0.005, (a.z + b.z) * 0.5)
		ctx.mm_add("paving", Transform3D(Basis.from_scale(size), c), Color.WHITE, Color(size.x, size.z, 0, 0))
	for patch: Vector4 in [Vector4(0, 12, 11.6, 61), Vector4(-50.4, 22.1, 12, 7.4), Vector4(19.8, 51.5, 9.0, 7.4), Vector4(-24.6, 51.6, 24.5, 7.6)]:
		var bs := Basis.from_scale(Vector3(patch.z, 1, patch.w))
		ctx.mm_add("paving", Transform3D(bs, Vector3(patch.x, 0.006, patch.y)), Color.WHITE, Color(patch.z, patch.w, 0, 0))
