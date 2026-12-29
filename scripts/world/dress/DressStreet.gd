class_name DressStreet
extends RefCounted
## What people left in the streets and what hangs over them: lamps on the walls, wires sagging from house to
## house with growth on them, ragged awnings over the shop doors, the army's checkpoint, the defenders' camps at the
## two sites and the luggage nobody came back for. Fairness: everything here is thinner than a hand, lower than
## half a metre, higher than 2.35 m, or wrapped tight round a box the map already has.

const HIGH := 2.4
const LAMP_TURN := 0.0     # which way the wall lamp model faces
const C_IRON := Color(0.28, 0.33, 0.33)
const C_RUST := Color(0.50, 0.29, 0.17)
const CLOTHS: Array[Color] = [Color(0.56, 0.30, 0.24), Color(0.34, 0.44, 0.52), Color(0.62, 0.56, 0.40), Color(0.36, 0.44, 0.34), Color(0.70, 0.68, 0.62)]

static func build(ctx: DressCtx) -> void:
	var cloth := ShaderMaterial.new()
	cloth.shader = load("res://shaders/dress_cloth.gdshader") as Shader
	ctx.mat_keep("cloth_sway", cloth)
	_walls(ctx)
	_checkpoint(ctx)
	_camps(ctx)
	_luggage(ctx)

static func _iron(ctx: DressCtx) -> DressMesh:
	return ctx.buf("rust", ctx.mat_surface("rust", 0.45, 1.0, 0.25))

static func _rag(ctx: DressCtx) -> DressMesh:
	return ctx.buf("cloth_sway", ctx.mat_get("cloth_sway"), Vector3.INF, 0.0, false)

# --- on and between the walls --------------------------------------------------------------------------------------

static func _walls(ctx: DressCtx) -> void:
	for w in ctx.walls:
		var rng := ctx.rng_for("street_%s_%s" % [w["building"], w["side"]])
		var width: float = w["width"]
		var height: float = w["height"]
		# awnings over doors and shopfronts
		for o: Dictionary in w["openings"]:
			var rect: Rect2 = o["rect"]
			if not bool(o.get("real", true)) or not (str(o["kind"]) in ["door", "shopfront", "arch"]) or rect.size.x < 0.9 or rect.size.x > 4.5:
				continue
			var g := ctx.wall_ground(w, rect.position.x + rect.size.x * 0.5)
			if g == INF or absf(rect.position.y - g) > 0.3 or rng.randf() > 0.4:
				continue
			var top := maxf(rect.end.y + 0.3, g + HIGH + 0.75)
			if top > height - 0.2 or not ctx.wall_free(w, Rect2(rect.position.x - 0.3, rect.end.y + 0.1, rect.size.x + 0.6, top - rect.end.y), true, 0.0):
				continue
			_awning(ctx, w, rect.position.x - 0.3, rect.end.x + 0.3, top, g, rng)
		# a lamp on an iron bracket every so often
		var u := rng.randf_range(3.0, 12.0)
		while u < width - 1.0:
			var g := ctx.wall_ground(w, u)
			if g != INF and ctx.near_story(ctx.wall_point(w, u, g + 3.0), 1.2):
				pass   # the architecture has a panel here
			elif g != INF and height - g > 4.2 and ctx.is_outdoor(ctx.wall_point(w, u, g + 0.5, 0.8)) and ctx.wall_free(w, Rect2(u - 0.4, g + 2.7, 0.8, 1.3), false, 0.15):
				if DressProps.has("lamp_wall"):
					# model: x across, z out from the wall
					var ab := DressProps.size_of("lamp_wall")
					var n: Vector3 = w["normal"]
					DressProps.put(ctx, "lamp_wall", ctx.wall_point(w, u, g + 2.75, ab.z * 0.5), atan2(n.x, n.z) + LAMP_TURN, Vector3.ONE, Color.WHITE)
				else:
					_bracket_lamp(ctx, w, u, g + 3.55, rng)
			elif g != INF and DressProps.has("lamp_post") and rng.randf() < 0.5 and ctx.wall_free(w, Rect2(u - 0.7, g, 1.4, 2.3), false, 0.3):
				# a post on the pavement, tight to the wall: thinner than an arm, it hides nobody
				var foot := ctx.wall_point(w, u, g, 0.4)
				if ctx.is_outdoor(foot + Vector3(0, 0.5, 0)) and ctx.clear_radius(foot + Vector3(0, 0.5, 0), 0.3) and ctx.is_open(foot + Vector3(0, 3.5, 0)):
					DressProps.put(ctx, "lamp_post", foot, rng.randf() * TAU, Vector3.ONE, Color.WHITE, Basis(Vector3(1, 0, 0.4).normalized(), rng.randf_range(-0.05, 0.05)))
			u += rng.randf_range(13.0, 22.0)
		# wires across to the house opposite
		u = rng.randf_range(2.0, 9.0)
		while u < width - 1.0:
			var g := ctx.wall_ground(w, u)
			var v := g + rng.randf_range(4.6, 6.2)
			if g != INF and v < height - 0.2 and (str(w["side"]) in ["e", "s"]):
				_wire(ctx, w, u, v, g, rng)
			u += rng.randf_range(9.0, 17.0)

static func _awning(ctx: DressCtx, w: Dictionary, u0: float, u1: float, top: float, g: float, rng: RandomNumberGenerator) -> void:
	## An iron frame with what is left of the cloth: strips of different lengths, some gone, tatters at the hem.
	var n: Vector3 = w["normal"]
	var r: Vector3 = w["right"]
	var out := rng.randf_range(0.8, 1.15)
	var drop := minf(0.45, top - (g + HIGH) - 0.28)
	var iron := _iron(ctx)
	var rag := _rag(ctx)
	var a0 := ctx.wall_point(w, u0, top, 0.03)
	var a1 := ctx.wall_point(w, u1, top, 0.03)
	var b0 := a0 + n * out - Vector3(0, drop, 0)
	var b1 := a1 + n * out - Vector3(0, drop, 0)
	for p: Array in [[a0, b0], [a1, b1], [b0, b1], [a0, a1]]:
		iron.beam(p[0], p[1], 0.03, 0.03, C_RUST * rng.randf_range(0.7, 1.0))
	var col := CLOTHS[rng.randi() % CLOTHS.size()]
	var stripe := col.lerp(Color(0.8, 0.78, 0.7), 0.75)
	var strips := maxi(4, int((u1 - u0) / 0.3))
	for i in strips:
		if rng.randf() < 0.22:
			continue  # torn away
		var t0 := float(i) / strips
		var t1 := float(i + 1) / strips
		var keep := rng.randf_range(0.45, 1.0)   # how far down the slope this strip still reaches
		var c := (col if i % 2 == 0 else stripe) * rng.randf_range(0.7, 1.0)
		var p0 := a0.lerp(a1, t0) + Vector3(0, 0.02, 0)
		var p1 := a0.lerp(a1, t1) + Vector3(0, 0.02, 0)
		var q0 := p0.lerp(b0.lerp(b1, t0) + Vector3(0, 0.02, 0), keep)
		var q1 := p1.lerp(b0.lerp(b1, t1) + Vector3(0, 0.02, 0), keep)
		rag.quad(q0, q1, p1, p0, c, Rect2(t0, 0, t1 - t0, keep), Vector3.ZERO, 0.25, 0.0)
		if keep > 0.97:
			# the hem hangs loose, never below head height
			var len := minf(rng.randf_range(0.08, 0.26), q0.y - (g + ctx.wall_point(w, 0, 0).y - ctx.wall_point(w, 0, 0).y) - 0.0)
			var tip := (q0 + q1) * 0.5 - Vector3(0, len, 0)
			if tip.y > ctx.wall_point(w, 0, g + HIGH).y:
				rag.tri(q0, q1, tip, c * 0.9, Vector2(t0, 1), Vector2(t1, 1), Vector2(t0, 1.1), Vector3.ZERO, 1.0)

static func _bracket_lamp(ctx: DressCtx, w: Dictionary, u: float, v: float, rng: RandomNumberGenerator) -> void:
	## A cast-iron bracket and an empty lantern cage, blue-green paint gone to rust. All of it above head height.
	var n: Vector3 = w["normal"]
	var r: Vector3 = w["right"]
	var iron := _iron(ctx)
	var paint := C_IRON.lerp(C_RUST, rng.randf_range(0.2, 0.8))
	var a := ctx.wall_point(w, u, v, 0.0)
	var tip := a + n * 0.75 + Vector3(0, 0.12, 0)
	iron.beam(a, tip, 0.04, 0.05, paint)
	iron.beam(a - Vector3(0, 0.45, 0), a + n * 0.5 + Vector3(0, 0.06, 0), 0.03, 0.03, paint)     # the stay under it
	iron.box(Transform3D(Basis.IDENTITY, a - Vector3(0, 0.2, 0) + n * 0.015), Vector3(0.12, 0.6, 0.03).rotated(Vector3.UP, 0.0) if absf(n.z) > 0.5 else Vector3(0.03, 0.6, 0.12), paint * 0.9)
	# lantern: four posts, a cap, a floor; no glass, no light
	var c := tip - Vector3(0, 0.1, 0)
	var s := 0.13
	var hang := rng.randf_range(-0.12, 0.12)       # hangs a little crooked
	var lb := Basis(n, hang)
	for sx: float in [-1.0, 1.0]:
		for sz: float in [-1.0, 1.0]:
			iron.beam(c + lb * Vector3(sx * s, 0, sz * s), c + lb * Vector3(sx * s * 0.75, -0.42, sz * s * 0.75), 0.018, 0.018, paint)
	iron.box(Transform3D(lb, c + lb * Vector3(0, 0.02, 0)), Vector3(s * 2.5, 0.04, s * 2.5), paint * 0.85)
	iron.box(Transform3D(lb, c + lb * Vector3(0, -0.43, 0)), Vector3(s * 1.7, 0.025, s * 1.7), paint * 0.8)
	iron.cyl(Transform3D(lb, c + lb * Vector3(0, 0.04, 0)), 0.09, 0.02, 0.1, 6, paint)

static func _wire(ctx: DressCtx, w: Dictionary, u: float, v: float, g: float, rng: RandomNumberGenerator) -> void:
	## A wire to the wall across the street, sagging, with creeper that has travelled along it and hangs.
	var n: Vector3 = w["normal"]
	var a := ctx.wall_point(w, u, v, 0.0)
	var best := INF
	for o in ctx.walls:
		var on: Vector3 = o["normal"]
		if on.dot(n) > -0.9:
			continue
		var oo: Vector3 = o["origin"]
		var dist := (oo - a).dot(n)
		if dist < 3.5 or dist > 15.0 or dist >= best:
			continue
		var hit := a + n * dist
		var ou := (hit - oo).dot(o["right"] as Vector3)
		if ou < 0.3 or ou > float(o["width"]) - 0.3 or hit.y > oo.y + float(o["height"]) - 0.2 or hit.y < oo.y + 3.0:
			continue
		best = dist
	if best == INF:
		return
	for k in range(1, 8):
		if not ctx.is_open(a + n * best * (k / 8.0) - Vector3(0, best * 0.07, 0)):
			return  # something stands in the way: a bridge, a roof
	var b := a + n * best + Vector3(0, rng.randf_range(-0.6, 0.6), 0)
	var sag := best * rng.randf_range(0.04, 0.085)
	var wire := ctx.buf("wire", _wire_mat(ctx), Vector3.INF, 0.0, false)
	var hang := ctx.buf("fol_hang", ctx.mat_get("fol_hang"), Vector3.INF, 0.0, false)
	var floor_y := ctx.wall_point(w, u, g).y
	var segs := 10
	var prev := a
	var grown := rng.randf() < 0.6
	for i in range(1, segs + 1):
		var t := float(i) / segs
		var p := a.lerp(b, t) - Vector3(0, sag * 4.0 * t * (1.0 - t), 0)
		wire.beam(prev, p, 0.022, 0.022, Color(0.1, 0.1, 0.1))
		if grown and i < segs and rng.randf() < 0.55:
			var len := minf(rng.randf_range(0.5, 1.6), p.y - floor_y - DressGrowth.MIN_HANG)
			if len > 0.3:
				var wid := rng.randf_range(0.5, 0.9)
				var q := prev.lerp(p, 0.5) - n * wid * 0.5 - Vector3(0, len, 0)
				var sh := rng.randf_range(0.55, 1.0)
				var col := Color(sh, sh, sh * 0.9) if rng.randf() > 0.25 else Color(0.8, 0.6, 0.38) * sh
				hang.quad(q, q + n * wid, q + n * wid + Vector3(0, len + 0.05, 0), q + Vector3(0, len + 0.05, 0), col, DressGrowth.cell_rect(DressGrowth.STRAND), Vector3.ZERO, 1.0, 0.0)
		prev = p

static func _wire_mat(ctx: DressCtx) -> Material:
	var m: Material = ctx.mat_get("wire")
	if m == null:
		var sm := StandardMaterial3D.new()
		sm.albedo_color = Color(0.06, 0.06, 0.06)
		sm.roughness = 0.9
		sm.vertex_color_use_as_albedo = false
		m = ctx.mat_keep("wire", sm)
	return m

# --- the checkpoint ------------------------------------------------------------------------------------------------

static func _prop(ctx: DressCtx, id: String) -> Dictionary:
	for p in ctx.props:
		if p["id"] == id:
			return p
	return {}

static func _checkpoint(ctx: DressCtx) -> void:
	var rng := ctx.rng_for("checkpoint")
	var iron := _iron(ctx)
	var hut := _prop(ctx, "posto_guarita")
	if not hut.is_empty():
		var mn: Vector3 = hut["min"]
		var mx: Vector3 = hut["max"]
		# boom gate, left raised: a squat post tight against the sentry box, the arm up out of the way
		var foot := Vector3(mx.x + 0.22, mn.y, (mn.z + mx.z) * 0.5)
		if ctx.is_open(foot + Vector3(0, 0.5, 0)):
			ctx.buf("concrete", ctx.mat_surface("concrete", 0.5)).box_mm(foot - Vector3(0.2, 0, 0.2), foot + Vector3(0.2, 0.14, 0.2), Color(0.72, 0.7, 0.66))
			iron.box_mm(foot + Vector3(-0.1, 0.14, -0.1), foot + Vector3(0.1, 1.0, 0.1), Color(0.40, 0.52, 0.60).lerp(C_RUST, 0.45))
			var pivot := foot + Vector3(0, 1.0, 0)
			var dir := Vector3(0.36, 0.93, 0.0).normalized()
			var bands := 9
			for i in bands:
				var c := (Color(0.82, 0.80, 0.72) if i % 2 == 0 else Color(0.66, 0.34, 0.20)) * rng.randf_range(0.75, 1.0)
				iron.beam(pivot + dir * (4.0 * i / bands), pivot + dir * (4.0 * (i + 1) / bands), 0.09, 0.09, c)
			iron.beam(pivot - dir * 0.6, pivot, 0.09, 0.09, C_RUST)
			iron.box(Transform3D(Basis.IDENTITY, pivot - dir * 0.5), Vector3(0.22, 0.26, 0.22), C_RUST * 0.8)   # counterweight
		# a rag of a flag on a pole on the roof
		var pole := Vector3(mn.x + 0.25, mx.y, mn.z + 0.25)
		iron.beam(pole, pole + Vector3(0, 1.7, 0), 0.03, 0.03, Color(0.3, 0.3, 0.3))
		var rag := _rag(ctx)
		var fc := Color(0.36, 0.42, 0.30)
		for i in 5:
			var x0 := i * 0.16
			var ragged := rng.randf_range(0.0, 0.14) if i == 4 else 0.0
			rag.quad(pole + Vector3(x0, 1.15 + ragged, 0), pole + Vector3(x0 + 0.16, 1.15 + rng.randf_range(0.0, 0.1) * i * 0.3, 0), pole + Vector3(x0 + 0.16, 1.65, 0), pole + Vector3(x0, 1.65, 0),
				fc * rng.randf_range(0.8, 1.0), Rect2(i * 0.2, 0, 0.2, 1), Vector3.ZERO, (i + 1) * 0.5, (i + 1) * 0.5)
	# concertina wire along the tops of the sandbags and the block
	for id: String in ["posto_sacos_w", "posto_sacos_e", "posto_bloco", "escadaria_sacos"]:
		var p := _prop(ctx, id)
		if p.is_empty():
			continue
		_concertina(ctx, p["min"], p["max"], rng)

static func _concertina(ctx: DressCtx, mn: Vector3, mx: Vector3, rng: RandomNumberGenerator) -> void:
	var wire := ctx.buf("wire_coil", ctx.mat_surface("metal", 0.6, 0.8, 0.5), mn, 55.0, false)
	var along_x := (mx.x - mn.x) >= (mx.z - mn.z)
	var len := (mx.x - mn.x) if along_x else (mx.z - mn.z)
	var rad := 0.15
	var c0 := Vector3(mn.x, mx.y + rad * 0.9, (mn.z + mx.z) * 0.5) if along_x else Vector3((mn.x + mx.x) * 0.5, mx.y + rad * 0.9, mn.z)
	var axis := Vector3.RIGHT if along_x else Vector3.BACK
	var side := Vector3.BACK if along_x else Vector3.RIGHT
	var turns := int(len / 0.22)
	var prev := Vector3.INF
	for i in turns * 8 + 1:
		var t := float(i) / 8.0
		var a := t * TAU
		var rr := rad * (1.0 + 0.12 * sin(t * 1.7))
		var p := c0 + axis * (t * len / turns) + side * cos(a) * rr + Vector3.UP * sin(a) * rr * 0.85
		if prev != Vector3.INF:
			wire.beam(prev, p, 0.012, 0.012, Color(0.42, 0.36, 0.30) * rng.randf_range(0.7, 1.1))
		prev = p

# --- the defenders' camps ------------------------------------------------------------------------------------------

static func _camps(ctx: DressCtx) -> void:
	var rng := ctx.rng_for("camps")
	# the generator at the station (a model when there is one, see DressProps)
	for i in ctx.boxes.size():
		if ctx.box_ids[i] == "estacao_gerador" and not ResourceLoader.exists(DressProps.MODELS + "generator.glb"):
			_generator(ctx, ctx.boxes[i].position, ctx.boxes[i].end, rng)
	var table := _prop(ctx, "estacao_mesa_do_radio")
	if not table.is_empty():
		var mn: Vector3 = table["min"]
		var mx: Vector3 = table["max"]
		if DressProps.has("radio"):
			DressProps.put(ctx, "radio", Vector3(mn.x + 0.45, mx.y, (mn.z + mx.z) * 0.5), rng.randf_range(-0.3, 0.3), Vector3.ONE * 1.5)
		else:
			_radio(ctx, Vector3(mn.x + 0.45, mx.y, (mn.z + mx.z) * 0.5), rng)
	for s: Dictionary in ctx.data.get("bombSites", []):
		var smn := DressCtx.v3(s["min"])
		var smx := DressCtx.v3(s["max"])
		var mid := (smn + smx) * 0.5
		var best := Vector3.INF
		var x := smn.x - 7.0
		while x <= smx.x + 7.0:
			var z := smn.z - 7.0
			while z <= smx.z + 7.0:
				var q := Vector3(x, smn.y, z)
				z += 0.5
				if q.x > smn.x - 1.5 and q.x < smx.x + 1.5 and q.z > smn.z - 1.5 and q.z < smx.z + 1.5:
					continue   # the plant zone itself stays clear
				q.y = ctx.floor_below(q + Vector3(0, 0.1, 0))
				if absf(q.y - smn.y) > 0.05 or not ctx.clear_radius(q + Vector3(0, 0.2, 0), 1.6) or ctx.clear_radius(q + Vector3(0, 0.2, 0), 3.2):
					continue   # room for the fire and a bed, with a wall or a stack at its back
				if best == Vector3.INF or q.distance_to(mid) < best.distance_to(mid):
					best = q
			x += 0.5
		if best != Vector3.INF:
			_camp(ctx, best, ctx.rng_for("camp_" + str(s.get("id", ""))))
			if OS.has_environment("DRESS_STATS"):
				print("DRESS_CAMP ", s.get("id", ""), " ", best)
	# tarps over the stores, pulled tight: the crate underneath is the cover, the tarp adds nothing to hide behind
	var cloth := ctx.buf("cloth", ctx.mat_surface("cloth", 0.7))
	for s: Dictionary in ctx.data.get("bombSites", []):
		var smn := DressCtx.v3(s["min"]) - Vector3(7, 0.5, 7)
		var smx := DressCtx.v3(s["max"]) + Vector3(7, 3.0, 7)
		for p in ctx.props:
			var mn: Vector3 = p["min"]
			var mx: Vector3 = p["max"]
			if p["model"] != "crate" or mn.x < smn.x or mx.x > smx.x or mn.z < smn.z or mx.z > smx.z or mn.y < smn.y or mn.y > smx.y:
				continue
			if ctx.is_open(Vector3((mn.x + mx.x) * 0.5, mx.y + 0.2, (mn.z + mx.z) * 0.5)) and rng.randf() < 0.6:
				if ctx.map_id in ["freight", "sandgate"]:
					DressYard.tarp(cloth, mn, mx, rng, ctx.map_id == "sandgate")
				else:
					_tarp(cloth, mn, mx, rng)
			# what stands about a camp, none of it higher than a shin
			for k in rng.randi_range(1, 3):
				var a := rng.randf() * TAU
				var q := Vector3((mn.x + mx.x) * 0.5 + cos(a) * ((mx.x - mn.x) * 0.5 + 0.35), mn.y, (mn.z + mx.z) * 0.5 + sin(a) * ((mx.z - mn.z) * 0.5 + 0.35))
				if ctx.clear_radius(q + Vector3(0, 0.2, 0), 0.3) and ctx.floor_below(q + Vector3(0, 0.1, 0)) == mn.y:
					_camp_item(ctx, q, rng)

static func _tarp(cloth: DressMesh, mn: Vector3, mx: Vector3, rng: RandomNumberGenerator) -> void:
	## A weathered sheet thrown over the stack: creased where it was folded, sagging in the middle where rain has
	## stood and left its ring, hanging in pleats to a ragged, dirty hem.
	var c: Color = [Color(0.30, 0.34, 0.26), Color(0.30, 0.35, 0.38), Color(0.44, 0.39, 0.30)][rng.randi() % 3] * rng.randf_range(0.7, 0.95)
	var e := 0.04
	var n := 8
	var lo := Vector3(mn.x - e, 0, mn.z - e)
	var sz := Vector3(mx.x - mn.x + e * 2.0, 0, mx.z - mn.z + e * 2.0)
	var ph := rng.randf() * 10.0
	var pool := Vector2(rng.randf_range(0.3, 0.7), rng.randf_range(0.3, 0.7))   # where the rain stood
	var crease_u := rng.randf_range(0.3, 0.7)                                    # the old folds, one each way
	var crease_v := rng.randf_range(0.3, 0.7)
	var top: Array[Vector3] = []
	var hang: Array[float] = []
	for i in n * n:
		var u := float(i % n) / float(n - 1)
		var v := float(i / n) / float(n - 1)
		var edge := u == 0.0 or u == 1.0 or v == 0.0 or v == 1.0
		var y := 0.035 if edge else 0.02 + 0.012 * sin(u * 9.0 + ph) * sin(v * 7.0 + ph * 1.3)
		if not edge:
			y += 0.02 * maxf(0.0, 1.0 - absf(u - crease_u) * 9.0) + 0.02 * maxf(0.0, 1.0 - absf(v - crease_v) * 9.0)
			y -= 0.03 * maxf(0.0, 1.0 - Vector2(u, v).distance_to(pool) * 4.0)
		top.append(lo + Vector3(sz.x * u, mx.y + y, sz.z * v))
		hang.append((mx.y - mn.y) * (0.45 + 0.25 * sin(float(i) * 0.9 + ph) + rng.randf_range(-0.08, 0.08)))
	for j in n - 1:
		for i in n - 1:
			var k := j * n + i
			var uv := Vector2((i + 0.5) / float(n - 1), (j + 0.5) / float(n - 1))
			# shade from the shape, not from dice: dark in the hollow and its tide ring, pale along the folds, blotched by damp
			var d := uv.distance_to(pool)
			var shade := 0.92 + 0.08 * sin(uv.x * 5.0 + ph) * sin(uv.y * 4.0 + ph * 0.7)
			shade *= 1.0 - 0.3 * maxf(0.0, 1.0 - d * 4.5) - 0.22 * maxf(0.0, 1.0 - absf(d - 0.27) * 14.0)
			shade *= 1.0 + 0.14 * maxf(0.0, 1.0 - absf(uv.x - crease_u) * 9.0) + 0.14 * maxf(0.0, 1.0 - absf(uv.y - crease_v) * 9.0)
			var col := (c * shade).lerp(Color(0.2, 0.24, 0.14), 0.35 * maxf(0.0, sin(uv.x * 3.0 + ph * 2.0) * sin(uv.y * 3.5 + ph) - 0.35))
			cloth.quad(top[k + n], top[k + n + 1], top[k + 1], top[k], col, Rect2(0, 0, 1, 1), Vector3.UP)
	# skirts: every point hangs to its own length and stands in or out of line, so the cloth falls in pleats
	var rim: Array[int] = []
	for i in n: rim.append(i)
	for j in range(1, n): rim.append(j * n + n - 1)
	for i in range(n - 2, -1, -1): rim.append((n - 1) * n + i)
	for j in range(n - 2, 0, -1): rim.append(j * n)
	var mid := Vector3((mn.x + mx.x) * 0.5, 0, (mn.z + mx.z) * 0.5)
	var foot := func(r: int, f: float) -> Vector3:
		var a := top[rim[r % rim.size()]]
		var out := Vector3(a.x - mid.x, 0, a.z - mid.z).normalized()
		var pleat := 0.035 if r % 2 == 0 else 0.0
		return Vector3(a.x, maxf(mn.y + 0.04, a.y - hang[rim[r % rim.size()]] * f), a.z) + out * pleat * f
	for r in rim.size():
		var a := top[rim[r]]
		var b2 := top[rim[(r + 1) % rim.size()]]
		var out := (b2 - a).cross(Vector3.UP).normalized()
		var a_mid: Vector3 = foot.call(r, 0.55)
		var b_mid: Vector3 = foot.call(r + 1, 0.55)
		var a_lo: Vector3 = foot.call(r, 1.0)
		var b_lo: Vector3 = foot.call(r + 1, 1.0)
		var sh := 0.78 + 0.12 * sin(float(r) * 1.7 + ph)
		cloth.facing(a_mid, b_mid, b2, a, c * sh, -out)
		cloth.facing(a_lo, b_lo, b_mid, a_mid, (c * sh * 0.72).lerp(Color(0.16, 0.14, 0.1), 0.3), -out)   # the hem: splashed and mouldy
		cloth.facing(a_lo, b_lo, b2, a, c * 0.5, out)

static func _camp(ctx: DressCtx, c: Vector3, rng: RandomNumberGenerator) -> void:
	## Where the defenders slept: a fire place, beds round it, water, a case for a table. All of it under half a
	## metre and none of it solid, so it neither hides nor stops anybody.
	var iron := _iron(ctx)
	var cloth := ctx.buf("cloth", ctx.mat_surface("cloth", 0.7))
	var stone := ctx.buf("stone", ctx.mat_surface("stone", 0.4))
	var wood := ctx.buf("wood", ctx.mat_surface("planks_old", 0.55))
	# the fire place: ash, a ring of stones, burnt ends, a pot
	iron.cyl(Transform3D(Basis.IDENTITY, c), 0.46, 0.5, 0.012, 12, Color(0.09, 0.085, 0.08))
	for i in 9:
		var a := TAU * float(i) / 9.0 + rng.randf_range(-0.15, 0.15)
		stone.blob(c + Vector3(cos(a) * 0.42, 0.05, sin(a) * 0.42), Vector3(0.1, 0.07, 0.08) * rng.randf_range(0.8, 1.2), Color(0.42, 0.40, 0.37) * rng.randf_range(0.6, 1.0), rng, 0.3)
	for i in 4:
		var a := rng.randf() * TAU
		var d := Vector3(cos(a), 0, sin(a))
		wood.beam(c - d * 0.3 + Vector3(0, 0.04, 0), c + d * 0.25 + Vector3(0, 0.07, 0), 0.05, 0.05, Color(0.08, 0.07, 0.06), rng.randf())
	if DressProps.has("stove"):
		var k := 0.47 / DressProps.size_of("stove").y
		DressProps.put(ctx, "stove", c + Vector3(0.75, 0, -0.3), rng.randf() * TAU, Vector3(k, k, k), Color(0.8, 0.76, 0.7))
	else:
		iron.cyl(Transform3D(Basis.IDENTITY, c + Vector3(0, 0.1, 0)), 0.13, 0.15, 0.16, 10, Color(0.1, 0.1, 0.1), false)
	# beds
	var beds := 0
	for i in 5:
		var a := TAU * float(i) / 5.0 + rng.randf_range(-0.2, 0.2)
		var out := Vector3(cos(a), 0, sin(a))
		var q := c + out * 1.75
		if beds >= 3 or not ctx.clear_radius(q + Vector3(0, 0.2, 0), 0.95) or ctx.floor_below(q + Vector3(0, 0.1, 0)) != c.y:
			continue
		beds += 1
		var bs := Basis(Vector3.UP, atan2(-out.z, out.x) + PI * 0.5 + rng.randf_range(-0.25, 0.25))
		var tick := Color(0.62, 0.58, 0.50) * rng.randf_range(0.6, 0.9)
		cloth.box(Transform3D(bs, q + Vector3(0, 0.05, 0)), Vector3(0.72, 0.1, 1.85), tick)
		var blanket := CLOTHS[rng.randi() % CLOTHS.size()] * rng.randf_range(0.45, 0.7)
		var bb := bs.rotated(Vector3.UP, rng.randf_range(-0.12, 0.12))
		cloth.box(Transform3D(bb, q + bs.z * 0.32 + Vector3(0, 0.115, 0)), Vector3(0.8, 0.035, 1.15), blanket)
		cloth.box(Transform3D(bb, q - bs.z * 0.2 + Vector3(0, 0.14, 0)), Vector3(0.8, 0.05, 0.22), blanket * 0.8)   # turned back
		cloth.box(Transform3D(bs, q - bs.z * 0.7 + Vector3(0, 0.13, 0)), Vector3(0.44, 0.07, 0.26), Color(0.56, 0.54, 0.48))
		# what each one kept by the bed
		var side := q + bs.x * 0.58
		match rng.randi() % 4:
			0:  # boots
				for sx: float in [-0.07, 0.07]:
					iron.box(Transform3D(bs, side + bs.x * sx + Vector3(0, 0.09, 0)), Vector3(0.1, 0.18, 0.12), Color(0.12, 0.10, 0.08))
					iron.box(Transform3D(bs, side + bs.x * sx + bs.z * 0.1 + Vector3(0, 0.04, 0)), Vector3(0.1, 0.08, 0.16), Color(0.12, 0.10, 0.08))
			1:  # a book and a tin mug
				cloth.box(Transform3D(bs.rotated(Vector3.UP, 0.4), side + Vector3(0, 0.02, 0)), Vector3(0.14, 0.035, 0.2), Color(0.42, 0.2, 0.16))
				iron.cyl(Transform3D(bs, side + bs.z * 0.22), 0.04, 0.04, 0.08, 8, Color(0.5, 0.5, 0.48), false)
			2:  # rucksack
				cloth.blob(side + Vector3(0, 0.16, 0), Vector3(0.2, 0.18, 0.16), Color(0.26, 0.30, 0.22) * rng.randf_range(0.7, 1.0), rng, 0.25, bs, true)
			_:  # ammunition tin with a lantern on it
				iron.box(Transform3D(bs, side + Vector3(0, 0.09, 0)), Vector3(0.3, 0.18, 0.15), Color(0.3, 0.34, 0.25))
				iron.cyl(Transform3D(bs, side + Vector3(0, 0.18, 0)), 0.045, 0.05, 0.13, 8, Color(0.45, 0.2, 0.14))
	# water and a case for a table
	for i in 3:
		var a := rng.randf() * TAU
		var q := c + Vector3(cos(a), 0, sin(a)) * rng.randf_range(0.9, 1.2)
		if not ctx.clear_radius(q + Vector3(0, 0.2, 0), 0.25):
			continue
		if i == 0:
			var bs := Basis(Vector3.UP, rng.randf() * TAU)
			wood.box(Transform3D(bs, q + Vector3(0, 0.16, 0)), Vector3(0.55, 0.32, 0.4), Color(0.5, 0.45, 0.38))
			iron.cyl(Transform3D(bs, q + bs.x * 0.12 + Vector3(0, 0.32, 0)), 0.07, 0.075, 0.07, 8, Color(0.5, 0.5, 0.48), false)
			iron.cyl(Transform3D(bs, q - bs.x * 0.14 + Vector3(0, 0.32, 0)), 0.1, 0.1, 0.012, 10, Color(0.62, 0.62, 0.58))
		elif DressProps.has("jerrycan"):
			DressProps.put(ctx, "jerrycan", q, rng.randf() * TAU)
			DressProps.put(ctx, "jerrycan", q + Vector3(0.3, 0, 0.12), rng.randf() * TAU, Vector3.ONE, Color(0.7, 0.75, 0.9))

static func _camp_item(ctx: DressCtx, at: Vector3, rng: RandomNumberGenerator) -> void:
	var iron := _iron(ctx)
	var bs := Basis(Vector3.UP, rng.randf() * TAU)
	var pick := rng.randi() % 4
	if pick == 0 and DressProps.has("jerrycan"):
		DressProps.put(ctx, "jerrycan", at, rng.randf() * TAU)
		return
	match pick:
		0:  # jerrycan
			var c := Color(0.36, 0.42, 0.30).lerp(C_RUST, rng.randf_range(0.1, 0.6))
			iron.box(Transform3D(bs, at + Vector3(0, 0.22, 0)), Vector3(0.34, 0.44, 0.16), c)
			iron.box(Transform3D(bs, at + Vector3(0, 0.455, 0)), Vector3(0.16, 0.03, 0.05), c * 0.7)
		1:  # ammunition tin
			var c := Color(0.34, 0.38, 0.28) * rng.randf_range(0.7, 1.0)
			iron.box(Transform3D(bs, at + Vector3(0, 0.09, 0)), Vector3(0.3, 0.18, 0.15), c)
			iron.box(Transform3D(bs, at + Vector3(0, 0.19, 0)), Vector3(0.31, 0.02, 0.16), c * 0.8)
		2:  # bedroll
			var m := ctx.buf("cloth", ctx.mat_surface("cloth", 0.7))
			m.cyl(Transform3D(bs * Basis(Vector3.RIGHT, PI * 0.5), at + Vector3(0, 0.11, 0) - bs.z * 0.3), 0.11, 0.11, 0.6, 8, CLOTHS[rng.randi() % CLOTHS.size()] * 0.8, true, true)
		_:  # mess tins and a bottle
			iron.cyl(Transform3D(bs, at), 0.07, 0.075, 0.09, 8, Color(0.5, 0.5, 0.48))
			iron.cyl(Transform3D(bs, at + bs.x * 0.2), 0.035, 0.03, 0.24, 6, Color(0.24, 0.34, 0.24))

static func _generator(ctx: DressCtx, mn: Vector3, mx: Vector3, rng: RandomNumberGenerator) -> void:
	## A field generator filling its box: skid with fork pockets, a housing of bolted panels, two doors with
	## louvres, lifting lugs, fuel cap and a bent exhaust. Army green gone to rust at every edge.
	var iron := _iron(ctx)
	var pm := ctx.buf("painted_metal", ctx.mat_surface("metal", 0.6, 1.0, 0.0))   # paint, not bare iron
	var green := Color(0.33, 0.40, 0.30)
	var edge := green.lerp(C_RUST, 0.7) * 0.8
	var dark := Color(0.06, 0.06, 0.055)
	var f := DressProps._frame(mn, mx)
	var d := DressProps._dims(mn, mx)
	var hx := d.x * 0.5
	var hz := d.z * 0.5
	var skid := 0.2
	var top := d.y - 0.1
	# skid: two rails, cross members, fork pockets as dark slots
	for sz: float in [-1.0, 1.0]:
		DressProps._lbox(pm, f, Vector3(-hx, 0, sz * hz - (0.14 if sz > 0 else 0.0)), Vector3(hx, skid, sz * hz + (0.14 if sz < 0 else 0.0)), green.lerp(C_RUST, 0.45))
		for px: float in [-0.45, 0.45]:
			DressProps._lbox(iron, f, Vector3(px * hx - 0.16, 0.05, sz * hz - 0.004), Vector3(px * hx + 0.16, 0.14, sz * hz + 0.004), dark)
	for px: float in [-0.9, 0.0, 0.9]:
		DressProps._lbox(iron, f, Vector3(px * hx - 0.05, 0.03, -hz + 0.1), Vector3(px * hx + 0.05, skid - 0.02, hz - 0.1), C_RUST * 0.6)
	# housing, set in from the skid, with a frame of corner posts and rails standing proud of the panels
	var bx := hx - 0.07
	var bz := hz - 0.07
	DressProps._lbox(pm, f, Vector3(-bx, skid, -bz), Vector3(bx, top, bz), green * rng.randf_range(0.9, 1.0))
	for sx: float in [-1.0, 1.0]:
		for sz: float in [-1.0, 1.0]:
			DressProps._lbox(iron, f, Vector3(sx * bx - 0.035, skid, sz * bz - 0.035), Vector3(sx * bx + 0.035, top + 0.01, sz * bz + 0.035), edge)
			# lifting lug on each corner
			DressProps._lbox(iron, f, Vector3(sx * (bx - 0.1) - 0.05, top, sz * (bz - 0.03) - 0.012), Vector3(sx * (bx - 0.1) + 0.05, top + 0.1, sz * (bz - 0.03) + 0.012), C_RUST * 0.7)
	for sz: float in [-1.0, 1.0]:
		DressProps._lbox(iron, f, Vector3(-bx, top - 0.04, sz * bz - 0.03), Vector3(bx, top + 0.012, sz * bz + 0.03), edge)
		DressProps._lbox(iron, f, Vector3(-bx, skid, sz * bz - 0.03), Vector3(bx, skid + 0.05, sz * bz + 0.03), C_RUST * 0.7)
		# two doors a side: panel, louvres in two banks, hinges, handle
		for door in 2:
			var x0 := -bx + 0.06 + door * (bx - 0.03)
			var x1 := x0 + bx - 0.09
			var z := sz * (bz + 0.012)
			DressProps._lbox(pm, f, Vector3(x0, skid + 0.09, z - 0.012), Vector3(x1, top - 0.08, z + 0.012), green.lerp(C_RUST, rng.randf_range(0.05, 0.3)))
			for bank: float in [0.3, 0.72]:
				var yc := lerpf(skid + 0.09, top - 0.08, bank)
				for col in 2:
					var lx := lerpf(x0, x1, 0.14 + col * 0.4)
					for sl in 5:
						DressProps._lbox(iron, f, Vector3(lx, yc - 0.1 + sl * 0.045, z + sz * 0.012 - 0.008), Vector3(lx + (x1 - x0) * 0.3, yc - 0.1 + sl * 0.045 + 0.022, z + sz * 0.012 + 0.008), (dark if sl % 2 == 0 else green * 0.7))
			for hy: float in [0.2, 0.8]:
				DressProps._lbox(iron, f, Vector3(x0 - 0.02, lerpf(skid + 0.09, top - 0.08, hy) - 0.04, z + sz * 0.01 - 0.012), Vector3(x0 + 0.03, lerpf(skid + 0.09, top - 0.08, hy) + 0.04, z + sz * 0.01 + 0.012), C_RUST * 0.55)
			DressProps._lbox(iron, f, Vector3(x1 - 0.1, (skid + top) * 0.5 - 0.05, z + sz * 0.01 - 0.014), Vector3(x1 - 0.03, (skid + top) * 0.5 + 0.05, z + sz * 0.01 + 0.014), Color(0.3, 0.3, 0.29))
			# rust running down from the bottom edge
			DressProps._lbox(iron, f, Vector3(x0, skid + 0.09, z + sz * 0.012 - 0.004), Vector3(x1, skid + 0.09 + rng.randf_range(0.04, 0.14), z + sz * 0.012 + 0.004), C_RUST * rng.randf_range(0.6, 0.9))
	# ends: louvres in four banks
	for sx: float in [-1.0, 1.0]:
		for bank in 4:
			var zc := (-0.5 + 0.5 * (bank % 2)) * bz + 0.08
			var yc := lerpf(skid + 0.1, top - 0.1, 0.3 + 0.42 * (bank / 2))
			for sl in 5:
				DressProps._lbox(iron, f, Vector3(sx * (bx + 0.006) - 0.008, yc - 0.1 + sl * 0.045, zc), Vector3(sx * (bx + 0.006) + 0.008, yc - 0.1 + sl * 0.045 + 0.022, zc + bz * 0.5 - 0.16), (dark if sl % 2 == 0 else green * 0.7))
	# on top: fuel cap, vent grille, exhaust with a bend
	iron.cyl(f * Transform3D(Basis.IDENTITY, Vector3(-hx * 0.2, top, 0)), 0.075, 0.075, 0.045, 10, Color(0.42, 0.42, 0.4))
	for sl in 6:
		DressProps._lbox(iron, f, Vector3(hx * 0.45 + sl * 0.035, top, -bz * 0.5), Vector3(hx * 0.45 + sl * 0.035 + 0.016, top + 0.012, bz * 0.1), dark)
	var ex := f * Vector3(hx * 0.5, top, bz * 0.55)
	iron.tube(PackedVector3Array([ex, ex + Vector3(0, 0.09, 0), ex + Vector3(0, 0.095, 0) + f.basis.x * 0.07]), PackedFloat32Array([0.035, 0.035, 0.038]), 7, C_RUST * 0.5)
	# rust eating in from the corners and the roof
	for k in 14:
		var q := Vector3(rng.randf_range(-bx, bx), top + 0.002, rng.randf_range(-bz, bz))
		DressProps._lbox(iron, f, q - Vector3(rng.randf_range(0.04, 0.16), 0, rng.randf_range(0.03, 0.1)), q + Vector3(rng.randf_range(0.04, 0.16), 0.004, rng.randf_range(0.03, 0.1)), C_RUST * rng.randf_range(0.6, 1.0))

static func _radio(ctx: DressCtx, at: Vector3, rng: RandomNumberGenerator) -> void:
	## A field radio in its open case on the table: dials, switches, a dead screen. 40 cm high, behind nobody's head.
	var iron := _iron(ctx)
	var green := Color(0.34, 0.42, 0.30)
	var bs := Basis(Vector3.UP, rng.randf_range(-0.2, 0.2))
	iron.box(Transform3D(bs, at + Vector3(0, 0.2, 0)), Vector3(0.6, 0.4, 0.38), green.lerp(C_RUST, 0.2))
	var f := at + bs.z * 0.191 + Vector3(0, 0.2, 0)
	iron.box(Transform3D(bs, f), Vector3(0.54, 0.34, 0.012), Color(0.22, 0.25, 0.2))
	iron.box(Transform3D(bs, f + bs.x * 0.14 + Vector3(0, 0.06, 0.004)), Vector3(0.2, 0.14, 0.012), Color(0.05, 0.07, 0.06))    # screen
	for i in 3:
		iron.cyl(Transform3D(bs * Basis(Vector3.RIGHT, PI * 0.5), f + bs.x * (-0.2 + i * 0.11) + Vector3(0, 0.07, 0)), 0.04, 0.035, 0.03, 8, Color(0.12, 0.12, 0.12))
	for i in 5:
		iron.box(Transform3D(bs, f + bs.x * (-0.22 + i * 0.07) + Vector3(0, -0.08, 0.012)), Vector3(0.015, 0.045, 0.02), Color(0.6, 0.6, 0.56))
	for sx: float in [-1.0, 1.0]:
		iron.box(Transform3D(bs, at + bs.x * sx * 0.31 + Vector3(0, 0.22, 0)), Vector3(0.02, 0.12, 0.14), Color(0.15, 0.15, 0.15))  # handles

# --- luggage -------------------------------------------------------------------------------------------------------

static func _luggage(ctx: DressCtx) -> void:
	## Cases and bundles dropped on the way to the boats: beside the cars in the queue and in a drift at the
	## evacuation point. Nothing over 45 cm.
	var rng := ctx.rng_for("luggage")
	var spots: Array[Vector3] = []
	for p in ctx.props:
		if p["model"] in ["car", "bus"]:
			var mn: Vector3 = p["min"]
			var mx: Vector3 = p["max"]
			for k in rng.randi_range(0, 3):
				var a := rng.randf() * TAU
				spots.append(Vector3((mn.x + mx.x) * 0.5 + cos(a) * ((mx.x - mn.x) * 0.5 + 0.45), mn.y, (mn.z + mx.z) * 0.5 + sin(a) * ((mx.z - mn.z) * 0.5 + 0.45)))
	for d: Dictionary in ctx.data.get("decor", []):
		if str(d.get("id", "")) == "aviso_evacuacao":
			var c := (DressCtx.v3(d["min"]) + DressCtx.v3(d["max"])) * 0.5
			for k in 16:
				spots.append(Vector3(c.x + rng.randfn(0.0, 2.2), 0.0, c.z + 0.6 + absf(rng.randfn(0.0, 2.0))))
	var m := ctx.buf("luggage", ctx.mat_surface("cloth", 0.9), Vector3.INF, 0.0, true)
	var cols: Array[Color] = [Color(0.42, 0.30, 0.22), Color(0.30, 0.36, 0.44), Color(0.50, 0.24, 0.20), Color(0.26, 0.30, 0.24), Color(0.56, 0.50, 0.40), Color(0.18, 0.18, 0.19)]
	for s in spots:
		var y := ctx.floor_below(s + Vector3(0, 0.3, 0))
		var q := Vector3(s.x, y, s.z)
		if y == -INF or absf(y - s.y) > 0.3 or not ctx.clear_radius(q + Vector3(0, 0.2, 0), 0.35):
			continue
		var col := cols[rng.randi() % cols.size()] * rng.randf_range(0.7, 1.0)
		var bs := Basis(Vector3.UP, rng.randf() * TAU)
		var roll := rng.randf()
		if roll < 0.6 and DressProps.has("suitcase_a"):
			var v := rng.randf_range(0.6, 1.0)
			DressProps.put(ctx, "suitcase_a" if rng.randf() < 0.5 else "suitcase_b", q, rng.randf() * TAU, Vector3.ONE * rng.randf_range(0.8, 1.0), Color(v, v, v))
		elif roll < 0.72 and DressProps.has("tyre"):
			DressProps.put(ctx, "tyre", q, rng.randf() * TAU)
		elif roll < 0.84 and DressProps.has("trashbag"):
			DressProps.put(ctx, "trashbag", q, rng.randf() * TAU, Vector3.ONE * rng.randf_range(0.8, 1.0))
		elif roll < 0.45:    # a suitcase on its side
			var sz := Vector3(rng.randf_range(0.5, 0.7), rng.randf_range(0.16, 0.24), rng.randf_range(0.34, 0.44))
			m.box(Transform3D(bs, q + Vector3(0, sz.y * 0.5, 0)), sz, col)
			m.box(Transform3D(bs, q + Vector3(0, sz.y * 0.5, 0)), Vector3(sz.x + 0.01, 0.02, sz.z + 0.01), col * 0.6)
			if rng.randf() < 0.35:   # burst open, clothes out
				m.box(Transform3D(bs * Basis(Vector3.FORWARD, 0.9), q + bs.x * sz.x * 0.55 + Vector3(0, sz.y + 0.1, 0)), Vector3(sz.x, 0.03, sz.z), col * 0.85)
				m.blob(q + bs.z * 0.4 + Vector3(0, 0.04, 0), Vector3(0.3, 0.05, 0.22), CLOTHS[rng.randi() % CLOTHS.size()], rng, 0.4, bs, true)
		elif roll < 0.7:   # standing
			var sz := Vector3(rng.randf_range(0.4, 0.52), rng.randf_range(0.34, 0.44), rng.randf_range(0.16, 0.2))
			m.box(Transform3D(bs, q + Vector3(0, sz.y * 0.5, 0)), sz, col)
			m.box(Transform3D(bs, q + Vector3(0, sz.y + 0.02, 0)), Vector3(0.14, 0.03, 0.03), col * 0.5)
		else:              # a bundle or a rucksack slumped over
			m.blob(q + Vector3(0, 0.16, 0), Vector3(0.26, 0.18, 0.2), col, rng, 0.25, bs, true)
