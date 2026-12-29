class_name DressProps
extends RefCounted
## The things in the streets. Every one fills its collision box: a prop is a box to a bullet, so nothing here lets
## you see through a box you cannot shoot through, and nothing stands more than about 12 cm outside it.

const MODELS := "res://assets/models/props/"
## Models that are used when the file exists, in place of the hand-built version.
const GLB_KINDS: Array[String] = ["car", "bus", "tram", "container", "crate", "barrier", "sandbags", "fountain", "boat", "funicular", "market_stall", "generator",
	"drum_a", "drum_b", "bin", "cask", "lamp_post", "lamp_wall", "radio", "suitcase_a", "suitcase_b", "tyre", "jerrycan", "trashbag", "fern", "stove"]
## Small ready-made things that are placed many times, by size and not by box: drawn as instances.
const INSTANCED: Array[String] = ["crate", "sandbags", "drum_a", "drum_b", "bin", "cask", "lamp_post", "lamp_wall", "radio", "suitcase_a", "suitcase_b", "tyre", "jerrycan", "trashbag", "fern", "stove"]
static var _glb := {}
## Size of one copy of the things that come in stacks and rows: along its long side, high, across.
const NOMINAL := {
	"crate": Vector3(1.3, 0.43, 0.65),   # long wooden cases, four to each of the map's crate cubes
	"container": Vector3(6.06, 2.6, 2.44),
	"barrier": Vector3(1.8, 1.1, 0.9),
	"barrel": Vector3(0.7, 1.0, 0.7),
	"sacks": Vector3(0.9, 0.45, 0.6),
	"sandbags": Vector3(3.0, 1.1, 0.6),
}

# these stand on map boxes that stop shots: they are drawn at any distance, on every quality level
const COVER: Array[String] = ["crate", "sandbags", "barrier", "cask", "drum_a", "drum_b", "bin", "market_stall", "container", "lamp_post"]

const REAL_SIZE: Array[String] = ["fountain"]

const C_WOOD := Color(0.62, 0.55, 0.47)
const C_WOOD_DARK := Color(0.36, 0.31, 0.27)
const C_RUST := Color(0.78, 0.62, 0.52)
const C_IRON := Color(0.30, 0.31, 0.30)
const C_STONE := Color(0.82, 0.80, 0.74)
const C_BLUE := Color(0.50, 0.62, 0.70)
const C_GREEN := Color(0.44, 0.52, 0.42)
const C_CREAM := Color(0.86, 0.80, 0.66)
const C_SAND := Color(0.80, 0.74, 0.60)
const C_DARK := Color(0.07, 0.07, 0.065)

static func has(kind: String) -> bool:
	return _glb.has(kind)

static func size_of(kind: String) -> Vector3:
	return (_glb[kind]["aabb"] as AABB).size

const FAR_AT := 32.0

static func put(ctx: DressCtx, kind: String, foot: Vector3, yaw: float, scale := Vector3.ONE, tint := Color.WHITE, lean := Basis.IDENTITY) -> void:
	## Stands one ready-made model with the middle of its foot at `foot`.
	var ab: AABB = _glb[kind]["aabb"]
	var bs := lean * Basis(Vector3.UP, yaw) * Basis.from_scale(scale)
	var c := ab.get_center()
	ctx.mm_add("glb_" + kind, Transform3D(bs, foot - bs * Vector3(c.x, ab.position.y, c.z)), tint)

static func build(ctx: DressCtx) -> void:
	_glb = {}
	var glb := _glb
	var kinds := GLB_KINDS.duplicate()
	match ctx.map_id:
		"freight": kinds.append_array(["winch", "tug", "hauler"])
		"sandgate": kinds.append_array(["well", "dish"])
	for kind: String in kinds:
		var path := MODELS + kind + ".glb"
		if ResourceLoader.exists(path):
			var info := _load_glb(path)
			if not info.is_empty():
				var yard := ctx.map_id in ["freight", "sandgate"]
				if ctx.density < 0.6 and not (yard and kind in ["crate", "hauler"]):  # those two lose their lids and wheels
					info["mesh"] = _coarse(info["mesh"], 0.0 if yard and kind in ["well", "drum_a", "drum_b"] else 0.5)
				glb[kind] = info
				var m: StandardMaterial3D = null
				var src: Material = (info["mesh"] as Mesh).surface_get_material(0)
				if src is StandardMaterial3D:
					m = (src as StandardMaterial3D).duplicate()
					m.vertex_color_use_as_albedo = true
					m.vertex_color_is_srgb = true
					glb[kind]["mat"] = m
				if (info["mesh"] as Mesh).get_surface_count() > 1:
					m = null  # several materials: the model keeps its own
				var reach := 400.0 if kind in COVER else (0.0 if kind in ["lamp_wall", "fern", "radio"] else 40.0)
				if kind in ["winch", "tug", "hauler", "well", "dish"]:
					reach = 400.0  # solid cover or a skyline landmark
				ctx.mm_kind("glb_" + kind, info["mesh"], m, reach)  # shadows use ctx.shadow_box
	for p in ctx.props:
		var model: String = p["model"]
		var mn: Vector3 = p["min"]
		var mx: Vector3 = p["max"]
		var id: String = p["id"]
		var rng := ctx.rng_for("prop_" + id)
		if ctx.map_id == "freight" and model in ["container", "hauler"]:
			continue  # DressFreight builds the corrugated stacks and truck
		if ctx.map_id in ["freight", "sandgate"] and model in ["crate", "barrier"]:
			DressYard.cover(ctx, p, rng)
			continue
		if model == "tree":
			continue  # DressGrowth
		if model == "rubble":
			# the architecture builds the heap itself; only the loose stones round its foot are added here
			if ctx.map.get("arch") is Dictionary:
				DressRubble._skirt(ctx, mn, mx, rng, DressRubble.C_RUBBLE)
			else:
				DressRubble.heap(ctx, p, rng)
			continue
		if glb.has(model):
			var nominal: Vector3 = NOMINAL.get(model, Vector3.ZERO)
			if nominal == Vector3.ZERO:
				_place_glb(ctx, model, glb[model], mn, mx, rng, model in ["car", "bus", "tram"])
			else:
				for s in slots(mn, mx, nominal):
					_place_glb(ctx, model, glb[model], s[0], s[1], rng, false)
			continue
		match model:
			"barrel":
				for s in slots(mn, mx, NOMINAL["barrel"]):
					var kind := "cask" if id.contains("pipa") else (["drum_a", "drum_b", "drum_b", "bin"][rng.randi() % 4] as String)
					if has(kind):
						var a: Vector3 = s[0]
						var b: Vector3 = s[1]
						var ms := size_of(kind)
						var w := minf((b.x - a.x) / maxf(ms.x, ms.z), (b.z - a.z) / maxf(ms.x, ms.z)) * 0.97
						var v := rng.randf_range(0.7, 1.0)
						put(ctx, kind, Vector3((a.x + b.x) * 0.5, a.y, (a.z + b.z) * 0.5), rng.randf() * TAU, Vector3(w, (b.y - a.y) / ms.y, w), Color(v, v * 0.97, v * 0.92) * (Color.WHITE if kind == "cask" else Color(0.6, 0.55, 0.5)))
					elif id.contains("pipa"):
						_cask(ctx, s[0], s[1], rng)
					else:
						_drum(ctx, s[0], s[1], rng)
			"sandbags":
				_sandbags(ctx, mn, mx, rng, Vector3(0.62, 0.22, 0.32), C_SAND)
			"sacks":
				_sandbags(ctx, mn, mx, rng, Vector3(0.9, 0.3, 0.6), Color(0.78, 0.72, 0.62))
			"planter":
				_planter(ctx, mn, mx, rng)
			"bench":
				_bench(ctx, mn, mx, rng)
			"cart":
				_cart(ctx, mn, mx, rng)
			"kiosk":
				_kiosk(ctx, id, mn, mx, rng)
			"counter":
				if has("market_stall") and id.begins_with("mercado"):
					_place_glb(ctx, "market_stall", glb["market_stall"], mn, mx, rng, false)
				else:
					_counter(ctx, id, mn, mx, rng)
			"table":
				_table(ctx, mn, mx, rng)
			"shelf":
				_shelf(ctx, mn, mx, rng)
			"fountain":
				_fountain(ctx, mn, mx, rng)
			"boat":
				_boat(ctx, mn, mx, rng)
			"funicular":
				_funicular(ctx, mn, mx, rng)
			_:
				_wood(ctx).box_mm(mn, mx, C_WOOD)

# --- helpers ---------------------------------------------------------------------------------------------------

static func slots(mn: Vector3, mx: Vector3, nominal: Vector3) -> Array:
	## Cuts a box into whole copies of a thing of the given size, turned to lie along the box.
	var b := mx - mn
	var turn := (b.x >= b.z) != (nominal.x >= nominal.z)
	var fx := nominal.z if turn else nominal.x
	var fz := nominal.x if turn else nominal.z
	var nx := maxi(1, roundi(b.x / fx))
	var ny := maxi(1, roundi(b.y / nominal.y))
	var nz := maxi(1, roundi(b.z / fz))
	var out := []
	for i in nx:
		for j in ny:
			for k in nz:
				out.append([Vector3(mn.x + i * b.x / nx, mn.y + j * b.y / ny, mn.z + k * b.z / nz),
					Vector3(mn.x + (i + 1) * b.x / nx, mn.y + (j + 1) * b.y / ny, mn.z + (k + 1) * b.z / nz)])
	return out

static func _coarse(mesh: Mesh, which := 0.5) -> Mesh:
	## which: 0 = the importer's first (finest) reduced list, 0.5 = the middle one, 1 = the last.
	## Low quality: the same model drawn with one of the importer's reduced index lists, for every copy at any distance.
	var src := mesh as ArrayMesh
	if src == null:
		return mesh
	var out := ArrayMesh.new()
	for s in src.get_surface_count():
		var arr: Array = src.surface_get_arrays(s)
		var surf: Dictionary = RenderingServer.mesh_get_surface(src.get_rid(), s)
		var lods: Array = surf.get("lods", [])
		if not lods.is_empty():
			var raw: PackedByteArray = (lods[mini(int(lods.size() * which), lods.size() - 1)] as Dictionary)["index_data"]
			var idx := PackedInt32Array()
			if int(surf["vertex_count"]) <= 65535:
				for i in raw.size() / 2:
					idx.append(raw.decode_u16(i * 2))
			else:
				idx = raw.to_int32_array()
			arr[Mesh.ARRAY_INDEX] = idx
		out.add_surface_from_arrays(Mesh.PRIMITIVE_TRIANGLES, arr)
		out.surface_set_material(s, src.surface_get_material(s))
	return out

static func _load_glb(path: String) -> Dictionary:
	var ps := load(path) as PackedScene
	if ps == null:
		return {}
	var inst := ps.instantiate()
	var out := {}
	for n in inst.find_children("*", "MeshInstance3D", true, false):
		var mi := n as MeshInstance3D
		if mi.mesh != null:
			out["mesh"] = mi.mesh
			out["aabb"] = mi.mesh.get_aabb()
			break
	inst.free()
	return out

static func _place_glb(ctx: DressCtx, kind: String, info: Dictionary, mn: Vector3, mx: Vector3, rng: RandomNumberGenerator, sunk: bool) -> void:
	var ab: AABB = info["aabb"]
	var size := mx - mn
	var basis := Basis.IDENTITY
	var msize := ab.size
	if (msize.x >= msize.z) != (size.x >= size.z):
		basis = Basis(Vector3.UP, PI * 0.5)
		msize = Vector3(msize.z, msize.y, msize.x)
	if rng.randf() < 0.5:
		basis = basis.rotated(Vector3.UP, PI)
	ctx.shadow_box(mn, mx)
	var grow := 1.1 if sunk else 1.0  # flat tyres: the wreck has sunk a little into the street
	var sc := Vector3(size.x / maxf(msize.x, 0.01), size.y * grow / maxf(msize.y, 0.01), size.z / maxf(msize.z, 0.01))
	if kind in REAL_SIZE:
		# made to real size: fitted to the box on the ground, its own height kept (the map has a second box for the top)
		var u := minf(sc.x, sc.z)
		sc = Vector3(u, u, u)
	# scale is applied in box space, after the turn
	var local := Basis.from_scale(sc) * basis
	var c := ab.get_center()
	var foot := Vector3(c.x, ab.position.y, c.z)
	var origin := Vector3((mn.x + mx.x) * 0.5, mn.y - size.y * (grow - 1.0), (mn.z + mx.z) * 0.5) - local * foot
	var v := rng.randf_range(0.82, 1.0)
	var tint := Color(v, v * rng.randf_range(0.95, 1.0), v * rng.randf_range(0.88, 1.0))
	if kind == "car":
		var tints: Array[Color] = [Color(1, 1, 1), Color(0.78, 0.86, 0.92), Color(0.95, 0.84, 0.72), Color(0.74, 0.80, 0.72), Color(0.92, 0.90, 0.84), Color(0.70, 0.66, 0.62)]
		tint = tints[rng.randi() % tints.size()] * Color(v, v, v)
	if kind in INSTANCED:
		if kind == "crate":
			tint = tint * Color(0.80, 0.77, 0.70)   # twenty years of weather: greyed wood
		ctx.mm_add("glb_" + kind, Transform3D(local, origin), tint)
		return
	if kind == "funicular":
		# its windows are open but the box stops bullets: a dark core so nobody is seen through it
		ctx.buf("dark", ctx.mat_surface("metal", 0.6, 1.0, 0.0)).box_mm(mn + size * Vector3(0.09, 0.12, 0.05), mx - size * Vector3(0.09, 0.1, 0.05), Color(0.035, 0.035, 0.03))
	# big wrecks are their own nodes: culled one by one, and the importer's reduced copies take over with distance
	var mi := MeshInstance3D.new()
	mi.name = "wreck_" + kind
	mi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	mi.mesh = info["mesh"]
	mi.transform = Transform3D(local, origin)
	if info.has("mat"):
		var key := "glbtint_%s_%s" % [kind, tint.to_html(false)]
		var tm: Material = ctx.mat_get(key)
		if tm == null:
			var d: StandardMaterial3D = (info["mat"] as StandardMaterial3D).duplicate()
			d.vertex_color_use_as_albedo = false
			d.albedo_color = tint
			tm = ctx.mat_keep(key, d)
		mi.material_override = tm
	mi.lod_bias = 0.45 * lerpf(0.5, 1.0, ctx.density)
	ctx.root.add_child(mi, true)
	if ctx.density >= 0.6:
		# past FAR_AT a wreck is drawn from the importer's reduced index list: same outline, a fraction of the triangles
		var far := mi.duplicate() as MeshInstance3D
		if not info.has("far"):
			info["far"] = _coarse(info["mesh"], 1.0)
		far.mesh = info["far"]
		far.visibility_range_begin = FAR_AT
		mi.visibility_range_end = FAR_AT
		ctx.root.add_child(far, true)

static func _wood(ctx: DressCtx) -> DressMesh:
	return ctx.buf("wood", ctx.mat_surface("planks_old", 0.55))

static func _painted(ctx: DressCtx) -> DressMesh:
	return ctx.buf("painted", ctx.mat_surface("wood_painted", 0.5))

static func _rust(ctx: DressCtx) -> DressMesh:
	return ctx.buf("rust", ctx.mat_surface("rust", 0.45, 1.0, 0.25))

static func _metal(ctx: DressCtx) -> DressMesh:
	return ctx.buf("metal", ctx.mat_surface("metal", 0.6, 0.75, 0.6))

static func _stone(ctx: DressCtx) -> DressMesh:
	return ctx.buf("granite", ctx.mat_surface("granite", 0.45))

static func _concrete(ctx: DressCtx) -> DressMesh:
	return ctx.buf("concrete", ctx.mat_surface("concrete", 0.4))

static func _cloth(ctx: DressCtx) -> DressMesh:
	return ctx.buf("cloth", ctx.mat_surface("cloth", 1.4))

static func _earth(ctx: DressCtx) -> DressMesh:
	return ctx.buf("earth", ctx.mat_surface("earth", 0.5))

static func _tile(ctx: DressCtx) -> DressMesh:
	return ctx.buf("azulejo", ctx.mat_surface("azulejo_star", 0.9, 0.45))

static func _vary(c: Color, rng: RandomNumberGenerator, amount := 0.1) -> Color:
	var v := 1.0 + rng.randf_range(-amount, amount)
	return Color(c.r * v, c.g * v, c.b * v, c.a)

static func _long_x(mn: Vector3, mx: Vector3) -> bool:
	return (mx.x - mn.x) >= (mx.z - mn.z)

static func _frame(mn: Vector3, mx: Vector3) -> Transform3D:
	## A frame at the middle of the box's foot with X along its long side. Use with _dims.
	var o := Vector3((mn.x + mx.x) * 0.5, mn.y, (mn.z + mx.z) * 0.5)
	if _long_x(mn, mx):
		return Transform3D(Basis.IDENTITY, o)
	return Transform3D(Basis(Vector3.UP, PI * 0.5), o)

static func _dims(mn: Vector3, mx: Vector3) -> Vector3:
	## length, height, depth
	var s := mx - mn
	return Vector3(maxf(s.x, s.z), s.y, minf(s.x, s.z))

static func _lbox(m: DressMesh, f: Transform3D, lo: Vector3, hi: Vector3, col: Color) -> void:
	## Box given in the prop's own frame (x along, y up, z across).
	m.box(f * Transform3D(Basis.IDENTITY, (lo + hi) * 0.5), hi - lo, col)

# --- the props -------------------------------------------------------------------------------------------------

static func _cask(ctx: DressCtx, mn: Vector3, mx: Vector3, rng: RandomNumberGenerator) -> void:
	var r := minf(mx.x - mn.x, mx.z - mn.z) * 0.5
	var h := mx.y - mn.y
	var xf := Transform3D(Basis(Vector3.UP, rng.randf() * TAU), Vector3((mn.x + mx.x) * 0.5, mn.y, (mn.z + mx.z) * 0.5))
	var wood := _vary(Color(0.52, 0.42, 0.34), rng, 0.15)
	var prof := PackedVector2Array([Vector2(r * 0.80, 0), Vector2(r * 0.93, h * 0.2), Vector2(r * 0.99, h * 0.5), Vector2(r * 0.93, h * 0.8), Vector2(r * 0.80, h - 0.03), Vector2(r * 0.74, h - 0.03), Vector2(r * 0.74, h - 0.07)])
	_wood(ctx).lathe(xf, prof, 12, wood, PackedColorArray(), true)
	var hoop := _vary(Color(0.50, 0.36, 0.28), rng, 0.1)
	for hy: float in [0.08, 0.3, 0.7, 0.92]:
		var rr := r * (0.80 + 0.19 * sin(hy * PI)) + 0.012
		_rust(ctx).cyl(Transform3D(xf.basis, xf.origin + Vector3(0, hy * h - 0.025, 0)), rr, rr, 0.05, 12, hoop, false)

static func _drum(ctx: DressCtx, mn: Vector3, mx: Vector3, rng: RandomNumberGenerator) -> void:
	## A steel drum left out for twenty years: paint flaking to rust in patches, rusted hoops, a dark run from
	## the bung, green at the foot, one side stove in.
	var r := minf(mx.x - mn.x, mx.z - mn.z) * 0.5 * 0.92
	var h := mx.y - mn.y
	var xf := Transform3D(Basis(Vector3.UP, rng.randf() * TAU) * Basis(Vector3.RIGHT, rng.randf_range(-0.03, 0.03)), Vector3((mn.x + mx.x) * 0.5, mn.y, (mn.z + mx.z) * 0.5))
	var paints: Array[Color] = [Color(0.42, 0.56, 0.66), Color(0.42, 0.56, 0.66), Color(0.56, 0.52, 0.34), Color(0.40, 0.48, 0.38), Color(0.62, 0.36, 0.26)]
	var paint := _vary(paints[rng.randi() % paints.size()], rng, 0.1)
	var rust := Color(0.50, 0.29, 0.17)
	var worn := rng.randf_range(0.25, 0.75)           # how much of the paint is gone
	var seed := rng.randf() * 100.0
	var dent_a := rng.randf() * TAU
	var streak_a := rng.randf() * TAU
	var m := _rust(ctx)
	var ts: Array[float] = [0.0, 0.03, 0.17, 0.32, 0.34, 0.36, 0.5, 0.64, 0.66, 0.68, 0.84, 0.97, 1.0]
	var segs := 14
	var ring := func(t: float, a: float) -> Vector3:
		var rr := r + (0.02 if (t in [0.34, 0.66]) else 0.0)
		var da := absf(angle_difference(a, dent_a))
		rr -= 0.07 * r * maxf(0.0, 1.0 - da / 0.7) * maxf(0.0, 1.0 - absf(t - 0.55) / 0.3)
		return xf * Vector3(cos(a) * rr, t * h, sin(a) * rr)
	for j in ts.size() - 1:
		for i in segs:
			var a0 := TAU * float(i) / segs
			var a1 := TAU * float(i + 1) / segs
			var am := (a0 + a1) * 0.5
			var tm := (ts[j] + ts[j + 1]) * 0.5
			var nz := sin(am * 3.0 + seed) * 0.5 + sin(am * 7.0 + tm * 9.0 + seed * 1.7) * 0.3 + sin(tm * 13.0 + am * 2.0 + seed * 0.6) * 0.3
			var k := clampf((nz + worn * 2.0 - 1.0) * 1.6, 0.0, 1.0)
			if ts[j] in [0.32, 0.34, 0.64, 0.66] or tm > 0.95:
				k = maxf(k, 0.8)                       # hoops and rim rust first
			var col := paint.lerp(rust * rng.randf_range(0.8, 1.15), k)
			if absf(angle_difference(am, streak_a)) < 0.3:
				col = col.lerp(Color(0.12, 0.10, 0.09), 0.65 * (0.4 + 0.6 * tm))   # what ran down from the bung
			if tm < 0.1:
				col = col.lerp(Color(0.30, 0.36, 0.22), 0.6)                       # moss at the foot
			col = col * rng.randf_range(0.88, 1.05)
			var nrm := xf.basis * Vector3(cos(am), 0, sin(am))
			m.facing(ring.call(ts[j], a0), ring.call(ts[j], a1), ring.call(ts[j + 1], a1), ring.call(ts[j + 1], a0), col, nrm)
	# the lid, a little sunk inside the rim, rusted and stained, with its bung
	var lid := xf * Vector3(0, h - 0.025, 0)
	for i in segs:
		var a0 := TAU * float(i) / segs
		var a1 := TAU * float(i + 1) / segs
		m.tri_facing(lid, xf * Vector3(cos(a0) * (r - 0.015), h - 0.025, sin(a0) * (r - 0.015)), xf * Vector3(cos(a1) * (r - 0.015), h - 0.025, sin(a1) * (r - 0.015)),
			rust.lerp(Color(0.16, 0.13, 0.11), rng.randf_range(0.2, 0.7)), xf.basis.y)
	m.cyl(Transform3D(xf.basis, xf * Vector3(cos(streak_a) * r * 0.6, h - 0.025, sin(streak_a) * r * 0.6)), 0.035, 0.035, 0.02, 6, Color(0.2, 0.17, 0.15))

static func _sandbags(ctx: DressCtx, mn: Vector3, mx: Vector3, rng: RandomNumberGenerator, bag: Vector3, col: Color) -> void:
	var f := _frame(mn, mx)
	var d := _dims(mn, mx)
	var m := _cloth(ctx)
	# a dark core so no light shows between the bags
	_lbox(m, f, Vector3(-d.x * 0.5 + 0.05, 0, -d.z * 0.5 + 0.05), Vector3(d.x * 0.5 - 0.05, d.y - 0.05, d.z * 0.5 - 0.05), Color(0.30, 0.28, 0.24))
	var rows := maxi(1, roundi(d.y / bag.y))
	var deep := maxi(1, roundi(d.z / bag.z))
	var bh := d.y / rows
	var bz := d.z / deep
	for j in rows:
		var n := maxi(1, roundi(d.x / bag.x))
		var bl := d.x / n
		var shift := 0.5 * bl if (j % 2 == 1) else 0.0
		for k in deep:
			for i in range(0, n + (1 if shift > 0.0 else 0)):
				var x0 := -d.x * 0.5 + i * bl - shift
				var x1 := x0 + bl
				x0 = maxf(x0, -d.x * 0.5)
				x1 = minf(x1, d.x * 0.5)
				if x1 - x0 < 0.12:
					continue
				var c := Vector3((x0 + x1) * 0.5, (j + 0.5) * bh, -d.z * 0.5 + (k + 0.5) * bz)
				var sag := rng.randf_range(-0.012, 0.012)
				var tone := _vary(col, rng, 0.14)
				if j == 0:
					tone = tone.lerp(Color(0.36, 0.42, 0.28), rng.randf_range(0.15, 0.5))  # moss at the foot
				m.blob(f * (c + Vector3(0, sag, 0)), Vector3((x1 - x0) * 0.56, bh * 0.62, bz * 0.58), tone, rng, 0.06, f.basis, true)

static func _planter(ctx: DressCtx, mn: Vector3, mx: Vector3, rng: RandomNumberGenerator) -> void:
	var f := _frame(mn, mx)
	var d := _dims(mn, mx)
	var m := _stone(ctx)
	var col := _vary(C_STONE, rng, 0.08)
	var t := 0.12
	_lbox(m, f, Vector3(-d.x * 0.5 + 0.06, 0, -d.z * 0.5 + 0.06), Vector3(d.x * 0.5 - 0.06, d.y - 0.14, d.z * 0.5 - 0.06), col * Color(0.92, 0.92, 0.92))
	_lbox(m, f, Vector3(-d.x * 0.5, d.y - 0.14, -d.z * 0.5), Vector3(d.x * 0.5, d.y, -d.z * 0.5 + t), col)
	_lbox(m, f, Vector3(-d.x * 0.5, d.y - 0.14, d.z * 0.5 - t), Vector3(d.x * 0.5, d.y, d.z * 0.5), col)
	_lbox(m, f, Vector3(-d.x * 0.5, d.y - 0.14, -d.z * 0.5 + t), Vector3(-d.x * 0.5 + t, d.y, d.z * 0.5 - t), col)
	_lbox(m, f, Vector3(d.x * 0.5 - t, d.y - 0.14, -d.z * 0.5 + t), Vector3(d.x * 0.5, d.y, d.z * 0.5 - t), col)
	_lbox(m, f, Vector3(-d.x * 0.5 - 0.03, 0, -d.z * 0.5 - 0.03), Vector3(d.x * 0.5 + 0.03, 0.1, d.z * 0.5 + 0.03), col * Color(0.85, 0.87, 0.82))
	_lbox(_earth(ctx), f, Vector3(-d.x * 0.5 + t, d.y - 0.2, -d.z * 0.5 + t), Vector3(d.x * 0.5 - t, d.y - 0.05, d.z * 0.5 - t), Color(0.55, 0.5, 0.42))
	DressGrowth.tuft_patch(ctx, f * Vector3(0, d.y - 0.05, 0), d.x * 0.42, d.z * 0.3, 10, rng, f.basis, 0.24)

static func _bench(ctx: DressCtx, mn: Vector3, mx: Vector3, rng: RandomNumberGenerator) -> void:
	var f := _frame(mn, mx)
	var d := _dims(mn, mx)
	var m := _stone(ctx)
	var col := _vary(C_STONE, rng, 0.08)
	_lbox(m, f, Vector3(-d.x * 0.5, d.y - 0.12, -d.z * 0.5), Vector3(d.x * 0.5, d.y, d.z * 0.5), col)
	for sx: float in [-1.0, 1.0]:
		_lbox(m, f, Vector3(sx * d.x * 0.36 - 0.14, 0, -d.z * 0.5 + 0.04), Vector3(sx * d.x * 0.36 + 0.14, d.y - 0.12, d.z * 0.5 - 0.04), col * Color(0.86, 0.86, 0.84))
	# the middle is closed too: a bench is cover
	_lbox(m, f, Vector3(-d.x * 0.36, 0, -d.z * 0.22), Vector3(d.x * 0.36, d.y - 0.12, d.z * 0.22), col * Color(0.7, 0.7, 0.68))

static func _wheel(ctx: DressCtx, at: Vector3, axis: Vector3, r: float, rng: RandomNumberGenerator) -> void:
	var y := axis.normalized()
	var x := y.cross(Vector3.UP).normalized()
	var z := x.cross(y)
	var xf := Transform3D(Basis(x, y, z), at - y * 0.035)
	_rust(ctx).cyl(xf, r, r, 0.07, 12, Color(0.42, 0.34, 0.28), true, true)
	var w := _wood(ctx)
	for i in 4:
		var a := PI * float(i) / 4.0 + rng.randf() * 0.1
		var dir := x * cos(a) + z * sin(a)
		w.beam(at - dir * r * 0.95, at + dir * r * 0.95, 0.05, 0.05, C_WOOD_DARK)

static func _cart(ctx: DressCtx, mn: Vector3, mx: Vector3, rng: RandomNumberGenerator) -> void:
	var f := _frame(mn, mx)
	var d := _dims(mn, mx)
	var w := _wood(ctx)
	var col := _vary(C_WOOD, rng, 0.12)
	var bed := d.y * 0.42
	_lbox(w, f, Vector3(-d.x * 0.42, bed, -d.z * 0.42), Vector3(d.x * 0.42, bed + 0.08, d.z * 0.42), col)
	_lbox(w, f, Vector3(-d.x * 0.42, bed + 0.08, -d.z * 0.42), Vector3(d.x * 0.42, d.y, -d.z * 0.42 + 0.05), col * Color(0.9, 0.9, 0.9))
	_lbox(w, f, Vector3(-d.x * 0.42, bed + 0.08, d.z * 0.42 - 0.05), Vector3(d.x * 0.42, d.y, d.z * 0.42), col * Color(0.9, 0.9, 0.9))
	_lbox(w, f, Vector3(-d.x * 0.42, bed + 0.08, -d.z * 0.42), Vector3(-d.x * 0.42 + 0.05, d.y, d.z * 0.42), col)
	_lbox(w, f, Vector3(d.x * 0.42 - 0.05, bed + 0.08, -d.z * 0.42), Vector3(d.x * 0.42, d.y, d.z * 0.42), col)
	# load: sacks and a crate, so the cart stops a shot the way its box does
	_lbox(w, f, Vector3(-d.x * 0.38, 0.06, -d.z * 0.36), Vector3(d.x * 0.38, bed, d.z * 0.36), C_WOOD_DARK * Color(0.8, 0.8, 0.8))
	var c := _cloth(ctx)
	for i in 5:
		c.blob(f * Vector3(rng.randf_range(-d.x * 0.3, d.x * 0.3), bed + 0.2 + rng.randf() * (d.y - bed - 0.3), rng.randf_range(-d.z * 0.25, d.z * 0.25)),
			Vector3(0.36, 0.16, 0.26), _vary(Color(0.74, 0.68, 0.56), rng, 0.15), rng, 0.1, f.basis * Basis(Vector3.UP, rng.randf() * TAU), true)
	var wr := minf(bed + 0.12, d.y * 0.5)
	for sz: float in [-1.0, 1.0]:
		_wheel(ctx, f * Vector3(0, wr, sz * (d.z * 0.5 - 0.04)), f.basis.z, wr, rng)
	for sz: float in [-1.0, 1.0]:
		w.beam(f * Vector3(d.x * 0.40, bed + 0.03, sz * d.z * 0.34), f * Vector3(d.x * 0.5, bed * 0.55, sz * d.z * 0.34), 0.06, 0.06, col)
	w.beam(f * Vector3(d.x * 0.36, 0.0, 0), f * Vector3(d.x * 0.36, bed, 0), 0.07, 0.07, C_WOOD_DARK)

static func _kiosk(ctx: DressCtx, id: String, mn: Vector3, mx: Vector3, rng: RandomNumberGenerator) -> void:
	var c := Vector3((mn.x + mx.x) * 0.5, mn.y, (mn.z + mx.z) * 0.5)
	var s := mx - mn
	if id.contains("maquina"):
		# a ticket machine bank: steel cabinets with dark screens
		var f := _frame(mn, mx)
		var d := _dims(mn, mx)
		var body := _vary(Color(0.62, 0.66, 0.60), rng, 0.08)
		_lbox(_rust(ctx), f, Vector3(-d.x * 0.5, 0, -d.z * 0.5), Vector3(d.x * 0.5, d.y, d.z * 0.5), body)
		_lbox(_metal(ctx), f, Vector3(-d.x * 0.5 - 0.02, d.y - 0.12, -d.z * 0.5 - 0.02), Vector3(d.x * 0.5 + 0.02, d.y + 0.02, d.z * 0.5 + 0.02), C_IRON)
		var dark := ctx.buf("dark", _dark_mat(ctx))
		for sz: float in [-1.0, 1.0]:
			for i in 2:
				var x := (float(i) - 0.5) * d.x * 0.5
				_lbox(dark, f, Vector3(x - d.x * 0.17, d.y * 0.5, sz * (d.z * 0.5 + 0.012) - 0.004), Vector3(x + d.x * 0.17, d.y * 0.72, sz * (d.z * 0.5 + 0.012) + 0.004), C_DARK)
				_lbox(_metal(ctx), f, Vector3(x - d.x * 0.12, d.y * 0.28, sz * (d.z * 0.5 + 0.02) - 0.02), Vector3(x + d.x * 0.12, d.y * 0.36, sz * (d.z * 0.5 + 0.02) + 0.02), C_IRON)
		return
	if id.contains("guarita"):
		# the sentry box at the checkpoint: steel, slit windows welded shut
		var body := _vary(Color(0.46, 0.50, 0.42), rng, 0.08)
		_rust(ctx).box_mm(mn, Vector3(mx.x, mx.y - 0.1, mx.z), body)
		_metal(ctx).box_mm(Vector3(mn.x - 0.1, mx.y - 0.1, mn.z - 0.1), Vector3(mx.x + 0.1, mx.y, mx.z + 0.1), C_IRON)
		var dark := ctx.buf("dark", _dark_mat(ctx))
		dark.box_mm(Vector3(mn.x - 0.012, mn.y + 1.35, mn.z + 0.3), Vector3(mx.x + 0.012, mn.y + 1.6, mx.z - 0.3), C_DARK)
		dark.box_mm(Vector3(mn.x + 0.3, mn.y + 1.35, mn.z - 0.012), Vector3(mx.x - 0.3, mn.y + 1.6, mx.z + 0.012), C_DARK)
		for hy: float in [0.5, 1.15]:
			_metal(ctx).box_mm(Vector3(mn.x - 0.025, mn.y + hy, mn.z - 0.025), Vector3(mx.x + 0.025, mn.y + hy + 0.06, mx.z + 0.025), C_IRON)
		return
	# a newspaper kiosk: eight sides, a domed zinc roof, shutters down
	var r := minf(s.x, s.z) * 0.5
	var xf := Transform3D(Basis(Vector3.UP, PI / 8.0), c)
	var body := _vary(Color(0.22, 0.30, 0.27), rng, 0.1)
	var prof := PackedVector2Array([Vector2(r * 1.04, 0), Vector2(r * 1.04, 0.3), Vector2(r * 0.98, 0.34), Vector2(r * 0.98, s.y * 0.8)])
	ctx.buf("painted_flat", _flat_mat(ctx, "painted_flat", "wood_painted", 0.5)).lathe(xf, prof, 8, body, PackedColorArray(), false)
	var roof := PackedVector2Array([Vector2(r * 1.07, s.y * 0.78), Vector2(r * 1.07, s.y * 0.81), Vector2(r * 0.8, s.y * 0.92), Vector2(r * 0.3, s.y * 0.99), Vector2(0.05, s.y)])
	ctx.buf("rust_flat", _flat_mat(ctx, "rust_flat", "rust", 0.45)).lathe(xf, roof, 8, Color(0.50, 0.46, 0.40), PackedColorArray(), true)
	# each of the eight sides: a rolled-down shutter gone to rust, or boards, with a counter ledge under it
	var ap := r * 0.98 * cos(PI / 8.0)
	var half := r * 0.98 * sin(PI / 8.0) * 0.84
	var shut := ctx.buf("shutter", ctx.mat_surface("shutter", 0.9, 1.0, 0.3))
	var papers: Array[String] = ["p_evacuacao", "p_recolher", "p_procuro", "p_fechado", "p_agua"]
	for k in 8:
		var a := k * PI / 4.0
		var n := Vector3(cos(a), 0, sin(a))
		var t := Vector3(-n.z, 0, n.x)
		var fb := Basis(t, Vector3.UP, n)
		var mid := c + n * (ap + 0.012)
		if k % 2 == 0:
			shut.box(Transform3D(fb, mid + Vector3(0, 1.3, 0)), Vector3(half * 2.0, 0.85, 0.02), Color(0.62, 0.56, 0.5).lerp(C_RUST, rng.randf_range(0.2, 0.7)))
			_wood(ctx).box(Transform3D(fb, mid + Vector3(0, 0.84, 0) + n * 0.04), Vector3(half * 2.1, 0.04, 0.12), C_WOOD_DARK)
		else:
			for j in 3:
				_wood(ctx).box(Transform3D(fb * Basis(Vector3.BACK, rng.randf_range(-0.06, 0.06)), mid + Vector3(0, 0.95 + j * 0.3, 0)), Vector3(half * 2.0, 0.2, 0.02), _vary(C_WOOD, rng, 0.2))
			if rng.randf() < 0.8:
				DressSigns.put(ctx, papers[rng.randi() % papers.size()], mid + Vector3(0, 1.3, 0) + n * 0.015, n, 0.34, rng.randf_range(-0.08, 0.08), Color(0.9, 0.86, 0.78), 0.004)

static func _dark_mat(ctx: DressCtx) -> Material:
	var m: Material = ctx.mat_get("dark")
	if m == null:
		var sm := StandardMaterial3D.new()
		sm.vertex_color_use_as_albedo = true
		sm.vertex_color_is_srgb = true
		sm.roughness = 0.35
		sm.metallic = 0.2
		m = ctx.mat_keep("dark", sm)
	return m

static func _flat_mat(ctx: DressCtx, key: String, stem: String, scale: float) -> Material:
	var m: Material = ctx.mat_get(key)
	if m == null:
		m = ctx.mat_keep(key, ctx.mat_surface(stem, scale).duplicate())
	return m

static func _counter(ctx: DressCtx, id: String, mn: Vector3, mx: Vector3, rng: RandomNumberGenerator) -> void:
	var f := _frame(mn, mx)
	var d := _dims(mn, mx)
	if id.begins_with("mercado"):
		# a market stall: tiled front, stone top
		_lbox(_tile(ctx), f, Vector3(-d.x * 0.5 + 0.03, 0.08, -d.z * 0.5 + 0.03), Vector3(d.x * 0.5 - 0.03, d.y - 0.07, d.z * 0.5 - 0.03), Color(0.86, 0.88, 0.86))
		_lbox(_stone(ctx), f, Vector3(-d.x * 0.5, 0, -d.z * 0.5), Vector3(d.x * 0.5, 0.09, d.z * 0.5), C_STONE * Color(0.8, 0.8, 0.8))
		_lbox(_stone(ctx), f, Vector3(-d.x * 0.5 - 0.04, d.y - 0.07, -d.z * 0.5 - 0.04), Vector3(d.x * 0.5 + 0.04, d.y, d.z * 0.5 + 0.04), _vary(Color(0.9, 0.88, 0.84), rng, 0.05))
		return
	var w := _wood(ctx)
	var col := _vary(Color(0.50, 0.40, 0.32), rng, 0.12)
	_lbox(w, f, Vector3(-d.x * 0.5 + 0.03, 0, -d.z * 0.5 + 0.03), Vector3(d.x * 0.5 - 0.03, d.y - 0.06, d.z * 0.5 - 0.03), col)
	_lbox(w, f, Vector3(-d.x * 0.5 - 0.03, d.y - 0.06, -d.z * 0.5 - 0.04), Vector3(d.x * 0.5 + 0.03, d.y, d.z * 0.5 + 0.04), col * Color(1.25, 1.2, 1.15))
	var n := maxi(2, roundi(d.x / 0.9))
	for i in n + 1:
		var x := -d.x * 0.5 + 0.03 + (d.x - 0.06) * float(i) / float(n)
		_lbox(w, f, Vector3(x - 0.035, 0.0, -d.z * 0.5), Vector3(x + 0.035, d.y - 0.06, d.z * 0.5), col * Color(0.8, 0.8, 0.8))
	_lbox(w, f, Vector3(-d.x * 0.5, 0, -d.z * 0.5 - 0.01), Vector3(d.x * 0.5, 0.12, d.z * 0.5 + 0.01), col * Color(0.7, 0.7, 0.7))

static func _table(ctx: DressCtx, mn: Vector3, mx: Vector3, rng: RandomNumberGenerator) -> void:
	var f := _frame(mn, mx)
	var d := _dims(mn, mx)
	var w := _wood(ctx)
	var col := _vary(Color(0.56, 0.46, 0.36), rng, 0.12)
	_lbox(w, f, Vector3(-d.x * 0.5, d.y - 0.06, -d.z * 0.5), Vector3(d.x * 0.5, d.y, d.z * 0.5), col * Color(1.15, 1.12, 1.1))
	for sx: float in [-1.0, 1.0]:
		for sz: float in [-1.0, 1.0]:
			_lbox(w, f, Vector3(sx * (d.x * 0.5 - 0.07) - 0.045, 0, sz * (d.z * 0.5 - 0.07) - 0.045), Vector3(sx * (d.x * 0.5 - 0.07) + 0.045, d.y - 0.06, sz * (d.z * 0.5 - 0.07) + 0.045), col)
	# boxed in with planks: someone made a firing position of it
	_lbox(w, f, Vector3(-d.x * 0.5 + 0.04, 0.03, -d.z * 0.5 + 0.04), Vector3(d.x * 0.5 - 0.04, d.y - 0.06, d.z * 0.5 - 0.04), col * Color(0.72, 0.72, 0.72))

static func _shelf(ctx: DressCtx, mn: Vector3, mx: Vector3, rng: RandomNumberGenerator) -> void:
	var f := _frame(mn, mx)
	var d := _dims(mn, mx)
	var w := _wood(ctx)
	var col := _vary(Color(0.52, 0.44, 0.36), rng, 0.1)
	_lbox(w, f, Vector3(-d.x * 0.5, 0, -d.z * 0.1), Vector3(d.x * 0.5, d.y, d.z * 0.1), col * Color(0.6, 0.6, 0.6))
	var n := maxi(2, roundi(d.y / 0.45))
	for j in n + 1:
		var y := (d.y - 0.04) * float(j) / float(n)
		_lbox(w, f, Vector3(-d.x * 0.5, y, -d.z * 0.5), Vector3(d.x * 0.5, y + 0.04, d.z * 0.5), col)
	var nb := maxi(2, roundi(d.x / 1.0))
	for i in nb + 1:
		var x := -d.x * 0.5 + (d.x - 0.04) * float(i) / float(nb)
		_lbox(w, f, Vector3(x, 0, -d.z * 0.5), Vector3(x + 0.04, d.y, d.z * 0.5), col * Color(0.9, 0.9, 0.9))
	# what was left on it
	var rust := _rust(ctx)
	for j in n:
		var y := (d.y - 0.04) * float(j) / float(n) + 0.04
		var x := -d.x * 0.5 + 0.1
		while x < d.x * 0.5 - 0.3:
			var bw := rng.randf_range(0.14, 0.4)
			var bh := rng.randf_range(0.1, minf(0.36, d.y / n - 0.08))
			if rng.randf() < 0.55:
				for sz: float in [-1.0, 1.0]:
					var lo := Vector3(x, y, sz * d.z * 0.3 - d.z * 0.14)
					var hi := Vector3(x + bw, y + bh, sz * d.z * 0.3 + d.z * 0.14)
					if rng.randf() < 0.5:
						_lbox(w, f, lo, hi, _vary(Color(0.66, 0.6, 0.5), rng, 0.2))
					else:
						_lbox(rust, f, lo, hi, _vary(C_RUST, rng, 0.2))
			x += bw + rng.randf_range(0.05, 0.4)

static func _fountain(ctx: DressCtx, mn: Vector3, mx: Vector3, rng: RandomNumberGenerator) -> void:
	var r := minf(mx.x - mn.x, mx.z - mn.z) * 0.5
	var h := mx.y - mn.y
	var xf := Transform3D(Basis.IDENTITY, Vector3((mn.x + mx.x) * 0.5, mn.y, (mn.z + mx.z) * 0.5))
	var col := _vary(C_STONE, rng, 0.05)
	var m := _stone(ctx)
	var prof := PackedVector2Array([Vector2(r, 0), Vector2(r, 0.16), Vector2(r - 0.06, 0.2), Vector2(r - 0.06, h - 0.16), Vector2(r, h - 0.12), Vector2(r, h), Vector2(r - 0.26, h), Vector2(r - 0.3, h - 0.5), Vector2(0.5, h - 0.55)])
	var ring := PackedColorArray()
	for i in prof.size():
		ring.append(col * (Color(0.72, 0.78, 0.66) if i < 2 else Color.WHITE))
	m.lathe(xf, prof, 24, col, ring, false)
	# the middle: a low carved drum, kept inside the box so it hides nobody
	var mid := PackedVector2Array([Vector2(0.62, h - 0.6), Vector2(0.62, h - 0.42), Vector2(0.5, h - 0.36), Vector2(0.42, h - 0.14), Vector2(0.56, h - 0.08), Vector2(0.6, h - 0.02), Vector2(0.5, h), Vector2(0.12, h - 0.06)])
	m.lathe(xf, mid, 16, col * Color(0.94, 0.95, 0.9), PackedColorArray(), true)
	# solid under the rim line: the basin stops shots like its box
	m.cyl(Transform3D(Basis.IDENTITY, xf.origin), r - 0.28, r - 0.28, h - 0.52, 20, col * Color(0.5, 0.52, 0.46), true)
	DressGrowth.leaf_litter(ctx, xf.origin + Vector3(0, h - 0.5, 0), r - 0.5, 26, rng)

static func _boat(ctx: DressCtx, mn: Vector3, mx: Vector3, rng: RandomNumberGenerator) -> void:
	## An open river boat, clinker built: lapped strakes in peeling blue and white, ribs and thwarts inside, iron
	## straps round the hull, weed below the waterline. The hollow is shallow: the box it stands for is solid.
	var f := _frame(mn, mx)
	var d := _dims(mn, mx)
	var w := _painted(ctx)
	var wd := _wood(ctx)
	var rust := _rust(ctx)
	var paint: Color = [C_BLUE, Color(0.62, 0.36, 0.30), C_GREEN][rng.randi() % 3]
	var bare := Color(0.44, 0.41, 0.36)
	var white := Color(0.64, 0.62, 0.56)
	paint = paint.lerp(bare, 0.35)
	var bands: Array[Color] = [Color(0.26, 0.31, 0.22), Color(0.34, 0.36, 0.28), white, paint, white, paint]
	var n := 16
	var rows := 6          # strakes a side
	var well := 0.3        # how far the boards lie below the gunwale
	var secs: Array[PackedVector3Array] = []
	for i in n + 1:
		var t := float(i) / float(n)
		var x := (t - 0.5) * d.x
		var bw := d.z * 0.5 * (1.0 - pow(absf(t * 2.0 - 1.0), 2.6) * (0.97 if t > 0.5 else 0.6))
		var sheer := minf(d.y, d.y * (0.76 + 0.24 * pow(absf(t * 2.0 - 1.0), 2.0)))
		var keel := d.y * 0.02 + d.y * 0.55 * pow(maxf(0.0, t - 0.8) / 0.2, 2.0) + d.y * 0.25 * pow(maxf(0.0, 0.12 - t) / 0.12, 2.0)
		var sec := PackedVector3Array()
		for k in rows + 1:
			var v := float(k) / float(rows)
			# round bilge: out fast, then up
			sec.append(Vector3(x, lerpf(keel, sheer, pow(v, 1.5)), bw * pow(sin(v * PI * 0.5), 0.75)))
		sec.append(Vector3(x, sheer, maxf(0.0, bw - 0.09)))            # gunwale, inner edge
		sec.append(Vector3(x, sheer - well, maxf(0.0, bw - 0.14)))     # down the inside
		sec.append(Vector3(x, sheer - well, 0))                         # boards
		secs.append(sec)
	for i in n:
		for side: float in [-1.0, 1.0]:
			var flip := Vector3(1, 1, side)
			for k in rows + 3:
				var lap := Vector3(0, 0, 0.028 if k < rows else 0.0)   # each strake laps over the one below
				var a := f * ((secs[i][k] + lap) * flip)
				var b := f * ((secs[i + 1][k] + lap) * flip)
				var c := f * (secs[i + 1][k + 1] * flip)
				var e := f * (secs[i][k + 1] * flip)
				var col := Color(0.44, 0.40, 0.35)
				var out := f.basis * Vector3(0, 1, 0)
				if k < rows:
					out = f.basis * Vector3(0, 0.3, side)
					col = bands[k]
					if k >= 2 and rng.randf() < 0.5:
						col = col.lerp(bare, rng.randf_range(0.4, 1.0))   # paint gone to the wood
					if rng.randf() < 0.2:
						col = col * Color(0.72, 0.74, 0.66)               # damp and weed stains
				elif k == rows:
					col = bare * 1.15
				elif k == rows + 1:
					out = f.basis * Vector3(0, 0.2, -side)
				w.facing(a, b, c, e, _vary(col, rng, 0.14), out)
			# a rib up the inside at every station
			if i > 0:
				var foot := f * ((secs[i][rows + 2] + Vector3(0, 0.02, -0.03)) * flip)
				var head := f * ((secs[i][rows + 1] + Vector3(0, 0.0, -0.03)) * flip)
				wd.beam(foot, head, 0.07, 0.05, C_WOOD_DARK)
				wd.beam(foot, f * Vector3(secs[i][0].x, secs[i][rows + 2].y + 0.02, 0), 0.07, 0.04, C_WOOD_DARK)
	# stern board and the stem post
	for side: float in [-1.0, 1.0]:
		var flip := Vector3(1, 1, side)
		for k in rows:
			w.tri_facing(f * (secs[0][0] * flip), f * (secs[0][k] * flip), f * (secs[0][k + 1] * flip), paint * Color(0.8, 0.8, 0.8), -f.basis.x)
	wd.beam(f * (secs[n][0] + Vector3(0.02, -0.05, 0)), f * (secs[n][rows] + Vector3(0.06, 0.22, 0)), 0.16, 0.14, bare * 0.9)
	# iron straps round the hull, rusted through the paint
	for i: int in [3, 6, 10, 13]:
		for side: float in [-1.0, 1.0]:
			for k in rows:
				rust.beam(f * ((secs[i][k] + Vector3(0, 0, 0.035)) * Vector3(1, 1, side)), f * ((secs[i][k + 1] + Vector3(0, 0, 0.035)) * Vector3(1, 1, side)), 0.08, 0.02, C_RUST * rng.randf_range(0.55, 0.85))
	# thwarts, the stringers they sit on, and an oar left in the bottom
	for t: float in [-0.32, -0.12, 0.1, 0.3]:
		var i := clampi(roundi((t + 0.5) * n), 0, n)
		var half := secs[i][rows + 1].z
		_lbox(wd, f, Vector3(t * d.x - 0.15, secs[i][rows].y - 0.1, -half), Vector3(t * d.x + 0.15, secs[i][rows].y - 0.05, half), _vary(C_WOOD, rng, 0.1))
	var oar_a := f * Vector3(-d.x * 0.2, secs[n / 2][rows + 2].y + 0.05, d.z * 0.16)
	var oar_b := f * Vector3(d.x * 0.16, secs[n / 2][rows + 2].y + 0.05, -d.z * 0.05)
	wd.beam(oar_a, oar_b, 0.05, 0.05, C_WOOD * 0.9)
	wd.beam(oar_b, oar_b + (oar_b - oar_a).normalized() * 0.9, 0.16, 0.025, C_WOOD * 0.8)

static func _funicular(ctx: DressCtx, mn: Vector3, mx: Vector3, rng: RandomNumberGenerator) -> void:
	var f := _frame(mn, mx)
	var d := _dims(mn, mx)
	var body := ctx.buf("painted_flat", _flat_mat(ctx, "painted_flat", "wood_painted", 0.5))
	var rust := _rust(ctx)
	var dark := ctx.buf("dark", _dark_mat(ctx))
	var yellow := Color(0.86, 0.70, 0.34)
	var cream := Color(0.88, 0.84, 0.72)
	var hx := d.x * 0.5
	var hz := d.z * 0.5
	var floor_y := 0.55
	var sill := 1.25
	var head := d.y - 0.55
	# underframe and bogies
	_lbox(rust, f, Vector3(-hx + 0.25, 0.22, -hz + 0.2), Vector3(hx - 0.25, floor_y, hz - 0.2), Color(0.34, 0.30, 0.27))
	for sx: float in [-1.0, 1.0]:
		_lbox(rust, f, Vector3(sx * hx * 0.62 - 0.7, 0.0, -hz + 0.12), Vector3(sx * hx * 0.62 + 0.7, 0.3, hz - 0.12), Color(0.28, 0.25, 0.23))
		for sz: float in [-1.0, 1.0]:
			for wx: float in [-0.42, 0.42]:
				_wheel(ctx, f * Vector3(sx * hx * 0.62 + wx, 0.3, sz * (hz - 0.16)), f.basis.z, 0.3, rng)
	# lower body, waist band, window band, roof
	_lbox(body, f, Vector3(-hx, floor_y, -hz), Vector3(hx, sill, hz), yellow)
	_lbox(rust, f, Vector3(-hx - 0.02, sill - 0.08, -hz - 0.02), Vector3(hx + 0.02, sill, hz + 0.02), Color(0.5, 0.36, 0.28))
	_lbox(body, f, Vector3(-hx, head, -hz), Vector3(hx, d.y - 0.22, hz), cream)
	_lbox(dark, f, Vector3(-hx + 0.08, sill, -hz + 0.08), Vector3(hx - 0.08, head, hz - 0.08), C_DARK)
	_lbox(rust, f, Vector3(-hx - 0.08, d.y - 0.22, -hz - 0.08), Vector3(hx + 0.08, d.y - 0.1, hz + 0.08), Color(0.52, 0.56, 0.5))
	_lbox(rust, f, Vector3(-hx + 0.3, d.y - 0.1, -hz + 0.25), Vector3(hx - 0.3, d.y, hz - 0.25), Color(0.46, 0.52, 0.44))
	# pillars between the windows, doors at both ends of each side
	var bays := 5
	for i in bays + 1:
		var x := -hx + (d.x) * float(i) / float(bays)
		var pw := 0.16 if (i > 0 and i < bays) else 0.3
		for sz: float in [-1.0, 1.0]:
			_lbox(body, f, Vector3(clampf(x - pw * 0.5, -hx, hx - pw), sill, sz * hz - (0.09 if sz > 0.0 else 0.0)), Vector3(clampf(x + pw * 0.5, -hx + pw, hx), head, sz * hz + (0.09 if sz < 0.0 else 0.0)), cream)
	for sx: float in [-1.0, 1.0]:
		for z: float in [-hz, -hz * 0.33, hz * 0.33, hz]:
			var zz := clampf(z, -hz + 0.08, hz - 0.08)
			_lbox(body, f, Vector3(sx * hx - (0.09 if sx > 0.0 else 0.0), sill, zz - 0.08), Vector3(sx * hx + (0.09 if sx < 0.0 else 0.0), head, zz + 0.08), cream)
		_lbox(rust, f, Vector3(sx * (hx + 0.06) - 0.06, 0.3, -hz * 0.6), Vector3(sx * (hx + 0.06) + 0.06, 0.5, hz * 0.6), Color(0.3, 0.28, 0.26))
	# boarded windows on some bays
	var wd := _wood(ctx)
	for i in bays:
		for sz: float in [-1.0, 1.0]:
			if rng.randf() < 0.45:
				var x0 := -hx + d.x * float(i) / float(bays) + 0.1
				var x1 := -hx + d.x * float(i + 1) / float(bays) - 0.1
				for k in 2:
					var y := sill + 0.15 + k * 0.42 + rng.randf() * 0.1
					wd.beam(f * Vector3(x0, y, sz * (hz + 0.02)), f * Vector3(x1, y + rng.randf_range(-0.12, 0.12), sz * (hz + 0.02)), 0.03, 0.16, _vary(C_WOOD, rng, 0.15))
