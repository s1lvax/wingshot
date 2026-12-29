class_name DressYard
extends RefCounted
## Shared kit for the port and citadel. Whole boxes get one shadow proxy regardless of stack size.

static func fit(ctx: DressCtx, kind: String, box: AABB, tint := Color.WHITE, turn := false) -> void:
	var size := DressProps.size_of(kind)
	var yaw := PI if turn else 0.0
	var dims := box.size
	if (dims.x > dims.z) != (size.x > size.z):
		yaw += PI * 0.5
		dims = Vector3(dims.z, dims.y, dims.x)
	DressProps.put(ctx, kind, box.get_center() - Vector3.UP * box.size.y * 0.5, yaw, dims / size, tint)

static func cover(ctx: DressCtx, p: Dictionary, rng: RandomNumberGenerator) -> void:
	var mn: Vector3 = p["min"]
	var mx: Vector3 = p["max"]
	var id: String = p["id"]
	var desert := ctx.map_id == "sandgate"
	var jersey: bool = p["model"] == "barrier" and (not desert or id == "long_car")
	ctx.shadow_box(mn, mx - Vector3.UP * (0.2 if jersey else 0.0))  # (its earth lies lower than the box and must see the sun)
	if not desert and id in ["mid_crates_south", "mid_crates_north"] and DressProps.has("winch"):
		DressFreight.machinery(ctx, AABB(mn, mx - mn))
		return
	if p["model"] == "barrier":
		var long_x := mx.x - mn.x > mx.z - mn.z
		if jersey:
			var tint := Color(1.0, 0.94, 0.81) if desert else Color(0.82, 0.87, 0.9)
			for s in DressProps.slots(mn, mx, Vector3(2.1, 1.15, 0.9)):
				var off: Vector3 = s[0] + s[1] - mn - mx
				# the steep side out: it fills the corner of the box, the slope leaves it open
				fit(ctx, "barrier", AABB(s[0], s[1] - s[0]), tint * rng.randf_range(0.86, 1.04), (off.z if long_x else off.x) < 0.0)
			# earth between the rows, from the middle of the first to the middle of the last
			var deep := mx.z - mn.z if long_x else mx.x - mn.x
			var row := 0.48 * deep / maxf(1.0, roundf(deep / 0.9))
			_core(ctx, mn, mx, Vector3(0.1, 0.17, row) if long_x else Vector3(row, 0.17, 0.1), Color("#e9dcc4") if desert else Color("#8b8578"))
			return
		_core(ctx, mn, mx, Vector3(0.25, 0.13, 0.25), Color("#5b4c38"))
		if id != "plaza_cart":
			# fuel drums on a pallet hold one end of the row, inside the original cover box
			var end := Vector3(mn.x + 1.12, mx.y, mx.z) if long_x else Vector3(mx.x, mx.y, mn.z + 1.12)
			var foot := Vector3(0, 0.14, 0)
			block(ctx, "yard_oak", (mn + end) * Vector3(0.5, 0, 0.5) + Vector3.UP * (mn.y + 0.07), Vector3(end.x - mn.x, 0.14, end.z - mn.z), Color("#a48859"))
			for drum in DressProps.slots(mn + foot, end, Vector3(0.56, 1.0, 0.56)):
				fit(ctx, "drum_a" if rng.randf() < 0.33 else "drum_b", AABB(drum[0], drum[1] - drum[0]), Color("#d4ad82"))
			mn = Vector3(end.x, mn.y, mn.z) if long_x else Vector3(mn.x, mn.y, end.z)
		if id in ["mid_barrier", "plaza_cart"]:
			_bags(ctx, mn, mx, rng)
		else:
			_baskets(ctx, mn, mx, rng)
		return
	# Large desert stores mix wide shipping cases with roped bales. Omit what is completely buried in a stack.
	var nominal := Vector3(1.64, 0.55, 0.84) if desert else DressProps.NOMINAL["crate"] as Vector3
	var phase := rng.randf() * TAU
	_core(ctx, mn, mx, Vector3(0.16, 0.1, 0.16))
	for s in DressProps.slots(mn, mx, nominal):
		var a: Vector3 = s[0]
		var b: Vector3 = s[1]
		if a.x > mn.x + 0.01 and b.x < mx.x - 0.01 and a.z > mn.z + 0.01 and b.z < mx.z - 0.01 and b.y < mx.y - 0.01:
			continue
		if desert and sin(a.x * 1.9 + a.z * 2.6 + a.y * 3.1 + phase) > 0.42:
			# bales lie across their slot, a hand narrower than the cases so the rows read
			var turn := Basis(Vector3.UP, PI * 0.5) if b.z - a.z > b.x - a.x else Basis.IDENTITY
			var dims := turn.inverse() * (b - a)
			ctx.mm_add("bale", Transform3D(turn * Basis.from_scale(dims.abs() * Vector3(0.98, 1.0, 0.97)), Vector3((a.x + b.x) * 0.5, a.y, (a.z + b.z) * 0.5)), BALES[rng.randi() % BALES.size()] * rng.randf_range(0.8, 1.0))
			continue
		var tint := Color(1.32, 1.22, 1.02) if desert else Color(0.72, 0.8, 0.81)
		fit(ctx, "crate", AABB(a, b - a), tint * rng.randf_range(0.74, 1.0), rng.randf() < 0.5)
	if desert:
		# a rug thrown over one edge: half on the lid, half down the side
		var along := rng.randf() < 0.5
		var n := (Vector3.RIGHT if along else Vector3.BACK) * (1.0 if rng.randf() < 0.5 else -1.0)
		var half := (mx - mn) * 0.5
		var edge := Vector3((mn.x + mx.x) * 0.5, mx.y, (mn.z + mx.z) * 0.5) + n * absf(half.dot(n.abs()))
		edge += n.cross(Vector3.UP) * rng.randf_range(-0.5, 0.5) * (half.dot(n.cross(Vector3.UP).abs()) - 0.9)
		rug(ctx, edge - n * 0.74 + Vector3.UP * 0.022, Vector3.UP, Vector2(1.36, 1.5), atan2(n.x, n.z), rng)
		rug(ctx, edge + n * 0.03 - Vector3.UP * 0.42, n, Vector2(1.36, 0.88), 0.0, rng, true)

## Cover is solid: where its box stops a shot, no daylight may show. This fills the inside, `inset` short of the sides and the top.
static func _core(ctx: DressCtx, mn: Vector3, mx: Vector3, inset: Vector3, tint := Color("#33281f")) -> void:
	block(ctx, "fill", (mn + mx - Vector3.UP * inset.y) * 0.5, mx - mn - inset * Vector3(2, 1, 2), tint)

const BALES: Array[Color] = [Color(1.3, 1.2, 1.05), Color(1.25, 1.0, 0.8), Color(1.12, 0.72, 0.56), Color(0.78, 0.9, 0.98), Color(1.45, 1.38, 1.25)]  # over the sand texture
const RUGS: Array[Color] = [Color(1.0, 1.0, 1.0), Color(0.92, 0.80, 0.70), Color(0.78, 0.92, 0.95), Color(1.0, 0.86, 0.62)]

## A woven rug, face along `normal`, `size` wide and long. `again` keeps the dye of the last one (the same rug, folded).
static func rug(ctx: DressCtx, at: Vector3, normal: Vector3, size: Vector2, roll: float, rng: RandomNumberGenerator, again := false) -> void:
	if not again:
		_dye = RUGS[rng.randi() % RUGS.size()]
	ctx.mm_add("rug", Transform3D(frame(normal).rotated(normal, roll) * Basis.from_scale(Vector3(size.x, size.y, 1)), at), _dye)

static var _dye := Color.WHITE

## Sandbags laid like brick round the filling: a shell four courses high under a full top course.
static func _bags(ctx: DressCtx, mn: Vector3, mx: Vector3, rng: RandomNumberGenerator) -> void:
	const COURSES := 5
	var size := mx - mn
	var h := size.y / COURSES
	var nx := roundi(size.x / 0.74)
	var nz := roundi(size.z / 0.42)
	for j in COURSES:
		for i in nx + j % 2:
			for k in nz:
				if j < COURSES - 1 and i > 0 and i < nx + j % 2 - 1 and k > 0 and k < nz - 1:
					continue
				var l := size.x / nx
				var x0 := maxf(i * l - (j % 2) * l * 0.5, 0.0)
				var x1 := minf((i + 1) * l - (j % 2) * l * 0.5, size.x)
				var at := Vector3(mn.x + (x0 + x1) * 0.5, mn.y + j * h - 0.01, mn.z + (k + 0.5) * size.z / nz)
				var bs := Basis(Vector3.UP, rng.randf_range(-0.05, 0.05)) * Basis.from_scale(Vector3((x1 - x0) * 1.03, h * rng.randf_range(1.03, 1.12), size.z / nz * 1.06))
				var dust := rng.randf_range(0.82, 1.06)
				ctx.mm_add("bag", Transform3D(bs, at), Color(1.36, 1.30, 1.20) * dust if rng.randf() < 0.8 else Color(1.06, 1.10, 1.0) * dust)

## Earth-filled wire baskets, shoulder to shoulder.
static func _baskets(ctx: DressCtx, mn: Vector3, mx: Vector3, rng: RandomNumberGenerator) -> void:
	for s in DressProps.slots(mn, mx, Vector3(1.08, 1.15, 1.11)):
		var size: Vector3 = s[1] - s[0]
		ctx.mm_add("gabion", Transform3D(Basis(Vector3.UP, PI * 0.5 * (rng.randi() % 4)) * Basis.from_scale(size), (s[0] + s[1]) * 0.5 - Vector3.UP * size.y * 0.5), Color("#e0c79b") * rng.randf_range(0.82, 1.0))

## A stuffed shape on a 1 m cube standing at 0: e 0.25 a swollen box, 0.7 a cushion. Smooth shaded.
static func stuffed(m: DressMesh, segs: int, bands: int, e: float) -> void:
	var bow := func(w: float, k: float) -> float: return signf(w) * pow(absf(w), k)
	var spot := func(u: float, v: float, k: float) -> Vector3:
		return Vector3(bow.call(cos(v), k) * bow.call(cos(u), k), bow.call(sin(v), k), bow.call(cos(v), k) * bow.call(sin(u), k))
	for i in segs:
		for j in bands:
			var p: Array[Vector3] = []
			var n: Array[Vector3] = []
			for c: Vector2i in [Vector2i(0, 0), Vector2i(1, 0), Vector2i(1, 1), Vector2i(0, 1)]:
				var u := TAU * (i + c.x + 0.5) / segs
				var v := PI * (float(j + c.y) / bands - 0.5)
				p.append((spot.call(u, v, e) as Vector3) * 0.5 + Vector3.UP * 0.5)
				n.append((spot.call(u, v, 2.0 - e) as Vector3).normalized())
			if j > 0:
				m._tri_n(p[0], p[1], p[2], n[0], n[1], n[2], Color.WHITE, Color.WHITE, Color.WHITE)
			if j < bands - 1:
				m._tri_n(p[0], p[2], p[3], n[0], n[2], n[3], Color.WHITE, Color.WHITE, Color.WHITE)

## The sun shadow of a post, a jar or a trunk, on every quality level: a prism that casts and is never drawn.
static func shade(ctx: DressCtx, foot: Vector3, radius: float, height: float, sides := 6) -> void:
	if ctx.mat_get("shadowbox") == null:
		ctx.mat_keep("shadowbox", StandardMaterial3D.new())
	ctx.buf("shadowbox", ctx.mat_get("shadowbox"), foot, 400.0).cyl(Transform3D(Basis(Vector3.UP, PI / sides), foot), radius, radius, height, sides, Color.WHITE)

## A small light without shadows that is dropped with distance, and its glowing glass.
static func lamp(ctx: DressCtx, at: Vector3, col: Color, reach: float, energy: float) -> void:
	var l := OmniLight3D.new()
	l.position = at
	l.light_color = col
	l.light_energy = energy
	l.omni_range = reach
	l.light_cull_mask = 1
	l.light_volumetric_fog_energy = 0.0
	l.distance_fade_enabled = true
	l.distance_fade_begin = 50.0
	l.distance_fade_length = 12.0
	ctx.root.add_child(l)

static func glow(ctx: DressCtx, at: Vector3, size: Vector3, col: Color, basis := Basis.IDENTITY, flash := 0.0, phase := 0.0) -> void:
	ctx.mm_add("glow", Transform3D(basis * Basis.from_scale(size), at), col, Color(flash, phase, 0, 0))

const TARPS: Array[Color] = [Color(0.30, 0.34, 0.26), Color(0.30, 0.35, 0.38), Color(0.44, 0.39, 0.30)]
const SAILCLOTH: Array[Color] = [Color(0.60, 0.48, 0.32), Color(0.50, 0.27, 0.19), Color(0.47, 0.44, 0.30)]

static func tarp(cloth: DressMesh, mn: Vector3, mx: Vector3, rng: RandomNumberGenerator, sail: bool) -> void:
	## A weathered sheet roped over the stack: creased where it was folded, sagging in the middle where rain has
	## stood and left its ring, hanging in soft folds to a stained, uneven hem. Smooth shaded.
	var c := (SAILCLOTH if sail else TARPS)[rng.randi() % 3] * rng.randf_range(0.8, 1.0)
	var e := 0.04
	var ph := rng.randf() * 10.0
	var sz := mx - mn + Vector3(e, 0, e) * 2.0
	var pool := Vector2(rng.randf_range(0.3, 0.7), rng.randf_range(0.3, 0.7))   # where the rain stood
	var crease := Vector2(rng.randf_range(0.3, 0.7), rng.randf_range(0.3, 0.7))   # the old folds, one each way
	var n := 12
	var sheet := func(u: float, v: float) -> Vector3:
		var rim := smoothstep(0.0, 0.12, minf(minf(u, 1.0 - u), minf(v, 1.0 - v)))
		var y := 0.03 + rim * (0.012 * sin(u * 9.0 + ph) * sin(v * 7.0 + ph * 1.3) - 0.03 * maxf(0.0, 1.0 - Vector2(u, v).distance_to(pool) * 4.0))
		y += rim * 0.016 * (maxf(0.0, 1.0 - absf(u - crease.x) * 14.0) + maxf(0.0, 1.0 - absf(v - crease.y) * 14.0))
		return Vector3(mn.x - e + sz.x * u, mx.y + y, mn.z - e + sz.z * v)
	var shade := func(u: float, v: float) -> Color:
		var d := Vector2(u, v).distance_to(pool)
		var k := 0.94 + 0.08 * sin(u * 5.0 + ph) * sin(v * 4.0 + ph * 0.7)
		k *= 1.0 - 0.24 * maxf(0.0, 1.0 - d * 4.5) - 0.16 * maxf(0.0, 1.0 - absf(d - 0.27) * 14.0)
		return c * k
	var bend := func(u: float, v: float) -> Vector3:
		var dx := (sheet.call(minf(u + 0.04, 1.0), v) as Vector3) - (sheet.call(maxf(u - 0.04, 0.0), v) as Vector3)
		var dz := (sheet.call(u, minf(v + 0.04, 1.0)) as Vector3) - (sheet.call(u, maxf(v - 0.04, 0.0)) as Vector3)
		return dz.cross(dx).normalized()
	for j in n:
		for i in n:
			for t: Array in [[0, 0, 1, 0, 1, 1], [0, 0, 1, 1, 0, 1]]:
				var at: Array[Vector3] = []
				var nm: Array[Vector3] = []
				var col: Array[Color] = []
				for q in 3:
					var u := float(i + t[q * 2]) / n
					var v := float(j + t[q * 2 + 1]) / n
					at.append(sheet.call(u, v))
					nm.append(bend.call(u, v))
					col.append(shade.call(u, v))
				cloth._tri_n(at[0], at[1], at[2], nm[0], nm[1], nm[2], col[0], col[1], col[2])
	# the skirts, all the way round: folds open towards the hem and gather at the corners
	var rim: Array[Vector3] = []      # x, z on the edge of the sheet; y = distance along it
	var out: Array[Vector3] = []
	var run := 0.0
	const RING := [Vector2(0, 0), Vector2(1, 0), Vector2(1, 1), Vector2(0, 1)]
	const OUT: Array[Vector3] = [Vector3.FORWARD, Vector3.RIGHT, Vector3.BACK, Vector3.LEFT]
	for k in 4:
		var length := sz.x if k % 2 == 0 else sz.z
		var m := maxi(4, roundi(length / 0.14))
		for i in m:
			var f: Vector2 = (RING[k] as Vector2).lerp(RING[(k + 1) % 4], float(i) / m)
			var at: Vector3 = sheet.call(f.x, f.y)
			rim.append(Vector3(at.x, run + length * i / m, at.z))
			out.append(OUT[k] if i > 0 else (OUT[k] + OUT[(k + 3) % 4]).normalized())
		run += length
	var drop := func(s0: float) -> float: return minf((mx.y - mn.y) * (0.40 + 0.05 * sin(s0 * 2.1 + ph) + 0.03 * sin(s0 * 5.3 + ph * 2.0)), mx.y - mn.y - 0.05)
	var fold := func(s0: float) -> float: return 0.6 * sin(s0 * 15.0 + ph + sin(s0 * 3.7) * 1.4) + 0.4 * sin(s0 * 27.0 + ph * 1.7)
	var hang := func(i: int, f: float) -> Vector3:
		var r := rim[i % rim.size()]
		return Vector3(r.x, mx.y + 0.03 - (drop.call(r.y) as float) * f, r.z) + out[i % rim.size()] * (0.012 + 0.05 * f + 0.032 * f * (fold.call(r.y) as float))
	const ROWS := [0.0, 0.12, 0.45, 0.86, 1.0]
	for i in rim.size():
		for j in ROWS.size() - 1:
			var at: Array[Vector3] = []
			var nm: Array[Vector3] = []
			var col: Array[Color] = []
			for q: Vector2i in [Vector2i(0, 0), Vector2i(1, 0), Vector2i(1, 1), Vector2i(0, 1)]:
				var k := (i + q.x) % rim.size()
				var f: float = ROWS[j + q.y]
				at.append(hang.call(k, f))
				var along := (hang.call((k + 1) % rim.size(), f) as Vector3) - (hang.call((k + rim.size() - 1) % rim.size(), f) as Vector3)
				var face := along.cross(Vector3.UP).normalized()
				nm.append((face * signf(face.dot(out[k])) + Vector3.UP * (0.7 if f == 0.0 else 0.0)).normalized())
				var deep := 0.86 + 0.14 * (fold.call(rim[k].y) as float) * f
				col.append((c * deep).lerp(Color(0.2, 0.17, 0.12), 0.45 if f == 1.0 else 0.0))
			cloth._tri_n(at[0], at[1], at[2], nm[0], nm[1], nm[2], col[0], col[1], col[2])
			cloth._tri_n(at[0], at[2], at[3], nm[0], nm[2], nm[3], col[0], col[2], col[3])
		cloth.facing(hang.call(i, 1.0), hang.call(i + 1, 1.0), hang.call(i + 1, 0.0), hang.call(i, 0.0), c * 0.4, -out[i])   # its inner side
	# two ropes over the top, tied off low on the sides
	for f: float in [0.27, 0.74]:
		var x := lerpf(mn.x, mx.x, f)
		cloth.beam(Vector3(x, mx.y + 0.05, mn.z - 0.07), Vector3(x, mx.y + 0.05, mx.z + 0.07), 0.022, 0.022, Color("#8d7a55"))
		for z: float in [mn.z - 0.085, mx.z + 0.085]:
			cloth.beam(Vector3(x, mx.y + 0.05, z), Vector3(x, mn.y + (mx.y - mn.y) * 0.32, z), 0.022, 0.022, Color("#8d7a55"))

static func _desert_kit(ctx: DressCtx) -> void:
	var bag := DressMesh.new()
	stuffed(bag, 8, 5, 0.62)
	ctx.mm_kind("bag", bag.commit(), ctx.mat_surface("sand", 0.9), 400.0)
	var bale := DressMesh.new()
	stuffed(bale, 12, 6, 0.26)
	for x: float in [-0.27, 0.27]:
		bale.box(Transform3D(Basis.IDENTITY, Vector3(x, 0.5, 0)), Vector3(0.02, 1.008, 1.008), Color(0.42, 0.34, 0.28))
	ctx.mm_kind("bale", bale.commit(), ctx.mat_surface("sand", 0.8), 400.0)
	# one basket: four sides pressed out by the sand, the fill heaped a little in the open top
	var gabion := DressMesh.new()
	for i in 4:
		var turn := Basis(Vector3.UP, i * PI * 0.5)
		var swell := func(u: float, v: float) -> Vector3:
			return turn * Vector3((u - 0.5) * 0.95, v, 0.475 + 0.024 * sin(u * PI) * sin(v * PI))
		for x in 4:
			for y in 3:
				var r := Rect2(x / 4.0, y / 3.0, 0.25, 1.0 / 3.0)
				var a: Vector3 = swell.call(r.position.x, r.position.y)
				var b: Vector3 = swell.call(r.end.x, r.position.y)
				var c: Vector3 = swell.call(r.end.x, r.end.y)
				var d: Vector3 = swell.call(r.position.x, r.end.y)
				gabion.quad(a, b, c, d, Color.WHITE, Rect2(r.position.x, r.end.y, 0.25, -1.0 / 3.0))
	var heap := func(x: int, z: int) -> Vector3:
		var rim := x in [0, 4] or z in [0, 4]
		return Vector3(x * 0.234 - 0.468, 0.95 if rim else 0.985 + 0.014 * sin(x * 2.1 + z * 4.7), z * 0.234 - 0.468)
	for x in 4:
		for z in 4:
			gabion.quad(heap.call(x, z + 1), heap.call(x + 1, z + 1), heap.call(x + 1, z), heap.call(x, z), Color.WHITE, Rect2(0, 0, 1, 1), Vector3.ZERO, 1.0, 1.0)
	var mat := ShaderMaterial.new()
	mat.shader = load("res://shaders/gabion.gdshader")
	mat.set_shader_parameter("liner", ctx.tex(DressCtx.TEX + "cloth_albedo.jpg"))
	mat.set_shader_parameter("grain", ctx.tex(DressCtx.TEX + "sand_albedo.jpg"))
	ctx.mm_kind("gabion", gabion.commit(), mat)
	ctx.mm_kind("rug", _weave().commit(), ctx.mat_surface("cloth", 1.6))

## One rug, 1 x 1, face +Z: a madder field between banded ends, three stepped medallions, saw-tooth edges, a fringe.
static func _weave() -> DressMesh:
	var m := DressMesh.new()
	var madder := Color("#8a2f26")
	var indigo := Color("#2a4358")
	var ivory := Color("#e3d2ac")
	var ochre := Color("#c08a35")
	var strip := func(x0: float, x1: float, y0: float, y1: float, z: float, col: Color) -> void:
		m.quad(Vector3(x0, y0, z), Vector3(x1, y0, z), Vector3(x1, y1, z), Vector3(x0, y1, z), col, Rect2(0, 0, 1, 1), Vector3.BACK)
	strip.call(-0.5, 0.5, -0.33, 0.33, 0.0, madder)
	for s: float in [-1, 1]:
		var y := 0.33
		for band: Array in [[0.03, ivory], [0.045, indigo], [0.02, ochre], [0.045, madder], [0.03, ivory]]:
			var y1: float = y + band[0]
			strip.call(-0.5, 0.5, minf(y * s, y1 * s), maxf(y * s, y1 * s), 0.0, band[1])
			y = y1
		for i in 16:  # the fringe
			var x := (i + 0.5) / 16.0 - 0.5
			strip.call(x - 0.011, x + 0.011, minf(0.496 * s, 0.53 * s), maxf(0.496 * s, 0.53 * s), 0.0, ivory)
		for i in 11:
			var v := (i - 5.5) * 0.06
			m.tri_facing(Vector3(0.5 * s, v, 0.003), Vector3(0.5 * s, v + 0.06, 0.003), Vector3(0.40 * s, v + 0.03, 0.003), indigo if i % 2 else ivory, Vector3.BACK)
	for k in 3:
		var c := Vector3(0, (k - 1) * 0.215, 0)
		var z := 0.003
		for ring: Array in [[0.30, 0.105, ivory], [0.25, 0.085, indigo], [0.17, 0.057, ochre], [0.08, 0.028, madder]]:
			z += 0.0015
			var rx: float = ring[0]
			var ry: float = ring[1]
			m.facing(c + Vector3(-rx, 0, z), c + Vector3(0, -ry, z), c + Vector3(rx, 0, z), c + Vector3(0, ry, z), ring[2], Vector3.BACK)
	return m

static func register(ctx: DressCtx) -> void:
	var panel := DressMesh.new()
	panel.quad(Vector3(-0.5, -0.5, 0), Vector3(0.5, -0.5, 0), Vector3(0.5, 0.5, 0), Vector3(-0.5, 0.5, 0), Color.WHITE)
	var ink := ShaderMaterial.new()
	ink.shader = load("res://shaders/yard_ink.gdshader")
	ink.set_shader_parameter("atlas", ctx.tex(DressCtx.DTEX + "yard.png"))
	ink.set_shader_parameter("wear", ctx.tex(DressCtx.TEX + "metal_albedo.jpg"))
	ctx.mm_kind("yard_ink", panel.commit(), ink)
	var unit := DressMesh.new()
	unit.box(Transform3D.IDENTITY, Vector3.ONE, Color.WHITE)
	var block := unit.commit()
	ctx.mm_kind("yard_iron", block, ctx.mat_surface("metal", 0.65, 0.84, 0.28), 85.0)
	var shine := ShaderMaterial.new()
	shine.shader = load("res://shaders/yard_glow.gdshader")
	ctx.mm_kind("glow", block, shine)
	ctx.mm_kind("fill", block, ctx.mat_surface("sand" if ctx.map_id == "sandgate" else "earth", 0.6))
	ctx.mm_kind("tread", block, ctx.mat_surface("metal_tread", 0.85, 0.8, 0.35), 60.0)
	if ctx.map_id == "sandgate":
		_desert_kit(ctx)
		ctx.mm_kind("yard_oak", block, ctx.mat_surface("planks_old", 0.5))
		ctx.mm_kind("canvas", block, ctx.mat_surface("cloth", 1.1))

static func frame(normal: Vector3) -> Basis:
	var right := Vector3.UP.cross(normal) if absf(normal.y) < 0.9 else Vector3.RIGHT
	return Basis(right, normal.cross(right), normal)

## The 4 x 4 atlas shares one material for stencils, gate mosaics and painted boards.
static func sign_at(ctx: DressCtx, cell: int, center: Vector3, normal: Vector3, width: float, height: float, tint := Color.WHITE, roll := 0.0) -> void:
	var basis := frame(normal).rotated(normal, roll) * Basis.from_scale(Vector3(width, height, 1))
	ctx.mm_add("yard_ink", Transform3D(basis, center), tint, Color(cell % 4, cell / 4, 0, 0))

static func block(ctx: DressCtx, kind: String, at: Vector3, size: Vector3, tint: Color, basis := Basis.IDENTITY) -> void:
	ctx.mm_add(kind, Transform3D(basis * Basis.from_scale(size), at), tint)

static func item(ctx: DressCtx, kind: String, foot: Vector3, height: float, yaw: float, tint := Color.WHITE) -> void:
	DressProps.put(ctx, kind, foot, yaw, Vector3.ONE * (height / DressProps.size_of(kind).y), tint)
