class_name DressGrowth
extends RefCounted
## Twenty years of growth. The fairness rules decide the shapes: ground growth stops at 0.5 m, hanging growth starts
## at 2.3 m, crowns start at 4 m, and between knee and head height a wall carries only bare stems.

const MAX_GROUND := 0.48
const MIN_HANG := 2.35
const MIN_CROWN := 4.1
# atlas cells
const GRASS := 0
const DRY := 1
const WEED := 2
const SPRIG := 3
const IVY := 4
const IVY_THIN := 5
const STRAND := 6
const CREEPER := 7
const LEAVES := 8
const LEAVES_THIN := 9
const LITTER := 10
const TWIGS := 11
const FLOWER := 12
const MOSS := 13
const SCATTER := 14
const REEDS := 15

static func cell_rect(cell: int) -> Rect2:
	return Rect2((cell % 4) * 0.25 + 0.003, (cell / 4) * 0.25 + 0.003, 0.244, 0.244)

static func _fol_mat(ctx: DressCtx, key: String, cells: bool, fade0: float, fade1: float, wind: float, up: float) -> ShaderMaterial:
	var m := ShaderMaterial.new()
	m.shader = load("res://shaders/dress_foliage.gdshader") as Shader
	m.set_shader_parameter("atlas", ctx.tex(DressCtx.DTEX + "foliage.png"))
	m.set_shader_parameter("use_cells", cells)
	m.set_shader_parameter("fade_start", fade0)
	m.set_shader_parameter("fade_end", fade1)
	m.set_shader_parameter("wind_strength", wind)
	m.set_shader_parameter("up_normal", up)
	ctx.mat_keep(key, m)
	return m

static func setup(ctx: DressCtx) -> void:
	# crossed upright cards for grass and weeds: 1 m wide and high, foot at the origin
	var cross := DressMesh.new()
	for a: float in [0.0, PI * 0.5]:
		var dx := Vector3(cos(a), 0, sin(a)) * 0.5
		cross.quad(-dx, dx, dx + Vector3.UP, -dx + Vector3.UP, Color.WHITE, Rect2(0, 0, 1, 1), Vector3.UP, 0.0, 1.0)
	ctx.mm_kind("grass", cross.commit(), _fol_mat(ctx, "fol_grass", true, 30.0, 44.0, 0.09, 0.85), 44.0, false)
	# flat cards lying on the ground
	var flat := DressMesh.new()
	flat.quad(Vector3(-0.5, 0, 0.5), Vector3(0.5, 0, 0.5), Vector3(0.5, 0, -0.5), Vector3(-0.5, 0, -0.5), Color.WHITE)
	ctx.mm_kind("flat", flat.commit(), _fol_mat(ctx, "fol_flat", true, 26.0, 40.0, 0.0, 1.0), 40.0, false)
	# free cards for crowns: 1 m square, centred
	var card := DressMesh.new()
	card.quad(Vector3(-0.5, -0.5, 0), Vector3(0.5, -0.5, 0), Vector3(0.5, 0.5, 0), Vector3(-0.5, 0.5, 0), Color.WHITE, Rect2(0, 0, 1, 1), Vector3.ZERO, 1.0, 1.0)
	var crown_mat := _fol_mat(ctx, "fol_crown", true, 400.0, 500.0, 0.13, 0.35)
	crown_mat.set_shader_parameter("under_dark", 0.45)
	ctx.mm_kind("crown", card.commit(), crown_mat, 110.0, true)
	_fol_mat(ctx, "fol_wall", false, 70.0, 95.0, 0.035, 0.25)
	_fol_mat(ctx, "fol_hang", false, 70.0, 95.0, 0.10, 0.3)

static func build(ctx: DressCtx) -> void:
	for p in ctx.props:
		if p["model"] == "tree":
			tree(ctx, p)
	walls(ctx)
	ground(ctx)

# --- small helpers used by other modules ------------------------------------------------------------------------

static func tuft(ctx: DressCtx, at: Vector3, h: float, w: float, cell: int, rng: RandomNumberGenerator, tint := Color.WHITE) -> void:
	h = minf(h, MAX_GROUND)
	var bs := Basis(Vector3.UP, rng.randf() * TAU).scaled(Vector3(w, h, w))
	var v := rng.randf_range(0.5, 0.88)
	# the drawn grass is a fresh spring green; this is late summer in a dead town
	ctx.mm_add("grass", Transform3D(bs, at), Color(tint.r * v * 0.98, tint.g * v * 0.86, tint.b * v * rng.randf_range(0.7, 0.9)), Color(float(cell), rng.randf(), rng.randf_range(0.6, 1.2), 0))

static func flat(ctx: DressCtx, at: Vector3, size: float, cell: int, rng: RandomNumberGenerator, tint := Color.WHITE) -> void:
	var bs := Basis(Vector3.UP, rng.randf() * TAU).scaled(Vector3(size, 1.0, size))
	var v := rng.randf_range(0.5, 0.78)
	ctx.mm_add("flat", Transform3D(bs, at + Vector3(0, 0.012 + rng.randf() * 0.01, 0)), Color(tint.r * v, tint.g * v, tint.b * v), Color(float(cell), 0, 0, 0))

static func tuft_patch(ctx: DressCtx, at: Vector3, rx: float, rz: float, n: int, rng: RandomNumberGenerator, basis: Basis, max_h: float) -> void:
	for i in n:
		var p := at + basis * Vector3(rng.randf_range(-rx, rx), 0, rng.randf_range(-rz, rz))
		var cells: Array[int] = [GRASS, DRY, DRY, WEED, TWIGS, FLOWER]
		tuft(ctx, p, rng.randf_range(max_h * 0.5, max_h), rng.randf_range(0.3, 0.5), cells[rng.randi() % cells.size()], rng)

static func leaf_litter(ctx: DressCtx, at: Vector3, r: float, n: int, rng: RandomNumberGenerator) -> void:
	for i in n:
		var a := rng.randf() * TAU
		var d := r * sqrt(rng.randf())
		flat(ctx, at + Vector3(cos(a) * d, 0, sin(a) * d), rng.randf_range(0.5, 1.1), LITTER if rng.randf() < 0.6 else SCATTER, rng)

# --- trees -------------------------------------------------------------------------------------------------------

static func tree(ctx: DressCtx, p: Dictionary) -> void:
	var mn: Vector3 = p["min"]
	var mx: Vector3 = p["max"]
	var rng := ctx.rng_for("tree_" + str(p["id"]))
	var base := Vector3((mn.x + mx.x) * 0.5, mn.y, (mn.z + mx.z) * 0.5)
	var top := mx.y - mn.y
	var half := minf(mx.x - mn.x, mx.z - mn.z) * 0.5
	var bark := ctx.buf("bark", ctx.mat_surface("bark", 0.55), base, 110.0, false)  # the trunk's shadow is its pillar, the crown casts its own
	var dead := rng.randf() < 0.16
	var tone := Color(0.86, 0.84, 0.76) * rng.randf_range(0.85, 1.05)
	# how high the crown must start: over 4 m, and over any roof the tree stands under
	var roof := ctx.ceiling_above(base + Vector3(half + 0.6, 1.0, 0))
	var crown_min := MIN_CROWN
	var fork_h := clampf(top * rng.randf_range(0.42, 0.52), 4.3, 6.0)
	if roof != INF and roof - base.y < top:
		crown_min = maxf(MIN_CROWN, roof - base.y - 2.6)
		fork_h = maxf(fork_h, minf(top - 3.0, roof - base.y - 3.0))
	# trunk: stays inside its collision pillar
	ctx.shadow_box(mn + Vector3(0.12, 0, 0.12), Vector3(mx.x - 0.12, mn.y + fork_h, mx.z - 0.12))
	var pts := PackedVector3Array()
	var rad := PackedFloat32Array()
	var lean := Vector3(rng.randf_range(-1, 1), 0, rng.randf_range(-1, 1)) * (half - 0.3)
	var segs := 7
	for i in segs + 1:
		var t := float(i) / float(segs)
		var wob := Vector3(sin(t * 5.0 + rng.randf() * 0.3), 0, cos(t * 4.0)) * 0.04
		pts.append(base + Vector3(0, -0.1 + t * (fork_h + 0.1), 0) + lean * sin(t * PI * 0.5) * 0.5 + wob)
		rad.append(lerpf(minf(half * 0.86, 0.36), minf(half * 0.6, 0.22), pow(t, 0.6)) * (1.35 if i == 0 else 1.0))
	bark.tube(pts, rad, 6, tone * Color(0.82, 0.86, 0.78), tone)
	# roots: low ridges running out over the paving
	for i: int in (rng.randi_range(4, 6) if ctx.density >= 0.6 else 0):
		var a := TAU * float(i) / 5.0 + rng.randf_range(-0.4, 0.4)
		var dir := Vector3(cos(a), 0, sin(a))
		var len := rng.randf_range(0.5, 1.0)
		var tip := base + dir * len
		if not ctx.is_open(tip + Vector3(0, 0.15, 0)):
			continue
		bark.tube(PackedVector3Array([base + dir * 0.12 + Vector3(0, 0.3, 0), base + dir * len * 0.5 + Vector3(0, 0.07, 0), tip + Vector3(0, -0.06, 0)]),
			PackedFloat32Array([0.13, 0.09, 0.04]), 4, tone * Color(0.8, 0.84, 0.74))
	# limbs
	var fork := pts[pts.size() - 1]
	var tips: Array[Vector3] = []
	var n_limbs := rng.randi_range(3, 5)
	for i in n_limbs:
		var a := TAU * float(i) / float(n_limbs) + rng.randf_range(-0.5, 0.5)
		var out := Vector3(cos(a), 0, sin(a))
		var reach := rng.randf_range(1.6, 3.2)
		var rise := clampf(top - fork_h - rng.randf_range(0.2, 1.4), 1.2, 6.0)
		var l_pts := PackedVector3Array()
		var l_rad := PackedFloat32Array()
		var ls := 5
		for k in ls + 1:
			var t := float(k) / float(ls)
			l_pts.append(fork + out * reach * pow(t, 0.8) + Vector3(0, rise * pow(t, 1.25), 0) + Vector3(rng.randf_range(-0.1, 0.1), 0, rng.randf_range(-0.1, 0.1)) * t)
			l_rad.append(lerpf(0.15, 0.035, t))
		bark.tube(l_pts, l_rad, 4, tone)
		for k in range(2, ls + 1):
			tips.append(l_pts[k])
			# a side branch
			var sa := a + rng.randf_range(-1.3, 1.3)
			var so := Vector3(cos(sa), rng.randf_range(0.1, 0.7), sin(sa)) * rng.randf_range(0.8, 1.7)
			bark.tube(PackedVector3Array([l_pts[k], l_pts[k] + so * 0.55 + Vector3(0, 0.1, 0), l_pts[k] + so]), PackedFloat32Array([0.05, 0.035, 0.015]), 3, tone)
			tips.append(l_pts[k] + so)
	# crown
	var hue := rng.randf()
	var leaf_tint := Color(0.92, 0.98, 0.82).lerp(Color(1.12, 0.96, 0.62), hue * 0.55)
	for tip in tips:
		var n := 3 if dead else rng.randi_range(9, 14)
		for i in n:
			var off := Vector3(rng.randf_range(-1, 1), rng.randf_range(-0.55, 0.8), rng.randf_range(-1, 1)) * rng.randf_range(0.3, 1.1)
			var c := tip + off
			var size := rng.randf_range(1.5, 2.5)   # big and close together: the cards overlap into one mass
			if c.y - size * 0.55 < base.y + crown_min:
				c.y = base.y + crown_min + size * 0.55 + rng.randf() * 0.4
			# half of them lie nearly flat, like boughs: from underneath a crown shows leaves, not the edges of cards
			var pitch := (PI * 0.5 + rng.randf_range(-0.45, 0.45)) if i % 2 == 0 else rng.randf_range(-0.9, 0.9)
			var bs := Basis.from_euler(Vector3(pitch, rng.randf() * TAU, rng.randf_range(-0.5, 0.5))).scaled(Vector3(size, size, size))
			var v := rng.randf_range(0.62, 1.05) * (0.62 + 0.38 * clampf((c.y - fork.y) / 3.5, 0.0, 1.0))
			var cell := TWIGS if dead else (LEAVES if rng.randf() < 0.7 else LEAVES_THIN)
			ctx.mm_add("crown", Transform3D(bs, c), Color(leaf_tint.r * v, leaf_tint.g * v, leaf_tint.b * v), Color(float(cell), rng.randf(), rng.randf_range(0.5, 1.0), 0))
	# what it dropped
	var floor_y := ctx.floor_below(base + Vector3(half + 0.5, 0.4, 0))
	if floor_y != -INF:
		for i in 46:
			var a := rng.randf() * TAU
			var d := 0.5 + 3.6 * sqrt(rng.randf())
			var q := Vector3(base.x + cos(a) * d, 0, base.z + sin(a) * d)
			var y := ctx.floor_below(Vector3(q.x, base.y + 0.4, q.z))
			if y == -INF or absf(y - base.y) > 0.6 or not ctx.is_open(Vector3(q.x, y + 0.1, q.z)):
				continue
			flat(ctx, Vector3(q.x, y, q.z), rng.randf_range(0.6, 1.3), LITTER if rng.randf() < 0.55 else SCATTER, rng)
		for i in 7:
			var a := rng.randf() * TAU
			var q := base + Vector3(cos(a), 0, sin(a)) * rng.randf_range(0.45, 0.9)
			if ctx.is_open(q + Vector3(0, 0.1, 0)):
				tuft(ctx, q, rng.randf_range(0.2, 0.45), rng.randf_range(0.4, 0.6), GRASS if rng.randf() < 0.6 else WEED, rng)

# --- walls -------------------------------------------------------------------------------------------------------

static func _wall_card(m: DressMesh, ctx: DressCtx, w: Dictionary, u: float, v: float, size: float, cell: int, rng: RandomNumberGenerator, tint: Color, d: float, sway := 0.5) -> void:
	var c := ctx.wall_point(w, u, v, d)
	var r: Vector3 = w["right"]
	var n: Vector3 = w["normal"]
	var a := rng.randf() * TAU
	var ax := (r * cos(a) + Vector3.UP * sin(a)) * size * 0.5
	var ay := (Vector3.UP * cos(a) - r * sin(a)) * size * 0.5
	var tilt := n * rng.randf_range(0.02, 0.22) * size
	m.quad(c - ax - ay, c + ax - ay + tilt * 0.4, c + ax + ay + tilt, c - ax + ay + tilt * 0.6, tint, cell_rect(cell), n, sway * 0.4, sway)

static func walls(ctx: DressCtx) -> void:
	var wi := 0
	for w in ctx.walls:
		wi += 1
		# one set of bins per wall square, so far walls drop their growth
		var mid := ctx.wall_point(w, float(w["width"]) * 0.5, 0.0)
		var leafs := ctx.buf("fol_wall", ctx.mat_get("fol_wall"), mid, 80.0, false)
		var hang := ctx.buf("fol_hang", ctx.mat_get("fol_hang"), mid, 80.0, false)
		var bark := ctx.buf("bark", ctx.mat_surface("bark", 0.55), mid, 110.0)
		var rng := ctx.rng_for("wall_%s_%s" % [w["building"], w["side"]])
		var width: float = w["width"]
		var height: float = w["height"]
		var n: Vector3 = w["normal"]
		var r: Vector3 = w["right"]
		# climbers: one every 6 to 14 m of wall, on about two walls in three
		var u := rng.randf_range(0.5, 6.0)
		while u < width - 0.5:
			var g := ctx.wall_ground(w, u)
			if g != INF and rng.randf() < 0.7 and ctx.wall_free(w, Rect2(u - 0.3, g, 0.6, 2.4), true, 0.3):
				_climber(ctx, w, u, g, rng, leafs, hang, bark)
			u += rng.randf_range(6.0, 14.0)
		# balconies: what grew in the pots has gone over the edge and hangs from the slab
		for o: Dictionary in w["openings"]:
			var rect: Rect2 = o["rect"]
			var bg := ctx.wall_ground(w, rect.position.x + rect.size.x * 0.5)
			if str(o["kind"]) != "blind_window" or rect.size.y < 1.9 or bg == INF or rect.position.y - bg < 2.8 or rng.randf() > 0.65:
				continue
			var slab := rect.position.y - 0.2
			for k in rng.randi_range(1, 3):
				var wid := rng.randf_range(0.45, 0.8)
				var bu := rng.randf_range(rect.position.x - 0.4, rect.end.x + 0.4 - wid)
				var len := minf(rng.randf_range(0.5, 1.7), slab - bg - MIN_HANG)
				if len < 0.3:
					continue
				var v := rng.randf_range(0.6, 1.0)
				var col := Color(v, v, v * 0.9) if rng.randf() > 0.2 else Color(0.8, 0.62, 0.4) * v
				var a := ctx.wall_point(w, bu, slab - len, rng.randf_range(0.26, 0.36))
				hang.quad(a, a + r * wid, a + r * wid + Vector3(0, len + 0.1, 0), a + Vector3(0, len + 0.1, 0), col, cell_rect(STRAND), n, 1.0, 0.0)
			# and a mat of it over the rail
			var c := ctx.wall_point(w, rect.position.x + rect.size.x * rng.randf_range(0.2, 0.8), slab + 0.55, 0.36)
			var sz := rng.randf_range(0.7, 1.1)
			leafs.quad(c - r * sz * 0.5 - Vector3(0, sz * 0.5, 0), c + r * sz * 0.5 - Vector3(0, sz * 0.5, 0), c + r * sz * 0.5 + Vector3(0, sz * 0.5, 0), c - r * sz * 0.5 + Vector3(0, sz * 0.5, 0), Color(0.8, 0.85, 0.75), cell_rect(IVY_THIN), n, 0.2, 0.4)
		# eaves: strands hanging down, saplings and grass in the gutter
		u = rng.randf_range(0.0, 3.0)
		while u < width - 0.4:
			var g := ctx.wall_ground(w, u)
			var roll := rng.randf()
			if g != INF and height - g > MIN_HANG + 1.0:
				var top_pt := ctx.wall_point(w, u, height, 0.12)
				if roll < 0.32:
					var len := minf(rng.randf_range(0.7, 2.4), height - g - MIN_HANG)
					var wid := rng.randf_range(0.9, 1.6)
					if len > 0.5 and ctx.wall_free(w, Rect2(u - wid * 0.5, height - len, wid, len), true, 0.1):
						var v := rng.randf_range(0.7, 1.0)
						var a := top_pt - r * wid * 0.5 + Vector3(0, -len, 0)
						hang.quad(a, a + r * wid, a + r * wid + Vector3(0, len + 0.15, 0), a + Vector3(0, len + 0.15, 0), Color(v, v, v * 0.9), cell_rect(STRAND), n, 1.0, 0.0)
				elif roll < 0.5 and str(w.get("roof", "")) != "flat":
					var q := ctx.wall_point(w, u, height + 0.05, 0.08)
					var h := rng.randf_range(0.5, 1.1)
					ctx.mm_add("grass", Transform3D(Basis(Vector3.UP, rng.randf() * TAU).scaled(Vector3(h * 0.7, h, h * 0.7)), q), Color(0.9, 0.95, 0.85) * rng.randf_range(0.7, 1.0),
						Color(float(SPRIG if rng.randf() < 0.6 else DRY), rng.randf(), 1.0, 0))
			u += rng.randf_range(1.2, 4.5)

static func _climber(ctx: DressCtx, w: Dictionary, u0: float, g: float, rng: RandomNumberGenerator, leafs: DressMesh, hang: DressMesh, bark: DressMesh) -> void:
	var height: float = w["height"]
	var width: float = w["width"]
	var red := rng.randf() < 0.28
	var dead := rng.randf() < 0.2          # one climber in five died years ago: stems and a few brown leaves
	var cell := CREEPER if red else IVY
	var tint := Color(1, 1, 1) if red else Color(0.92, 1.0, 0.9)
	var brown := Color(0.80, 0.60, 0.38)
	var reach := minf(height, g + rng.randf_range(4.5, 12.0))
	var stems := rng.randi_range(2, 4)
	for s in stems:
		var u := u0 + rng.randf_range(-0.25, 0.25)
		var v := g
		var pts := PackedVector3Array()
		var rad := PackedFloat32Array()
		var drift := rng.randf_range(-0.25, 0.25)
		while v < reach:
			pts.append(ctx.wall_point(w, u, v, 0.03))
			rad.append(lerpf(0.035, 0.012, (v - g) / maxf(reach - g, 0.1)))
			var step := rng.randf_range(0.35, 0.6)
			v += step
			drift = clampf(drift + rng.randf_range(-0.2, 0.2), -0.6, 0.6)
			u = clampf(u + drift * step, 0.15, width - 0.15)
			if not ctx.wall_free(w, Rect2(u - 0.1, v - 0.1, 0.2, 0.2), true, 0.12):
				break
			# leaves: a low skirt at the foot, the mass above head height, almost nothing between.
			# Small cards at different depths off the wall, thick near the stem and thinning out to nothing,
			# so the edge of the plant is ragged and the wall shows through.
			var hv := v - g
			if hv > MIN_HANG + 0.4:
				var top_t := (v - g) / maxf(reach - g, 0.1)
				for k in (rng.randi_range(0, 1) if dead else rng.randi_range(3, 5)):
					var off := rng.randfn(0.0, 0.5 + 0.35 * top_t)
					if absf(off) > 1.5:
						continue
					var size := rng.randf_range(0.5, 1.05) * (1.0 - 0.25 * minf(absf(off), 1.0))
					var cu := u + off
					var cv := v + rng.randf_range(-0.3, 0.4)
					if cv - size * 0.71 - g < MIN_HANG or cv + size * 0.3 > height + 0.35 or cu - size * 0.5 < -0.25 or cu + size * 0.5 > width + 0.25:
						continue
					if not ctx.wall_free(w, Rect2(cu - size * 0.4, cv - size * 0.4, size * 0.8, size * 0.8), true, 0.05):
						continue
					var sh := rng.randf_range(0.5, 1.0)
					var col := Color(tint.r * sh, tint.g * sh, tint.b * sh)
					var c := cell if (absf(off) < 0.45 and rng.randf() < 0.6) else IVY_THIN
					if dead or rng.randf() < 0.16:
						col = brown * rng.randf_range(0.6, 1.0)
						c = IVY_THIN
					elif rng.randf() < 0.25:
						col = col * Color(1.12, 1.05, 0.7)   # sun-yellowed
					var depth := rng.randf_range(0.04, 0.24)
					_wall_card(leafs, ctx, w, cu, cv, size, c, rng, col, depth)
					# trailing ends: a strand let go of the wall and hangs clear of it
					if not dead and rng.randf() < 0.22:
						var len := minf(rng.randf_range(0.5, 1.3), cv - g - MIN_HANG)
						var wid := rng.randf_range(0.45, 0.8)
						if len > 0.35 and ctx.wall_free(w, Rect2(cu - wid * 0.5, cv - len, wid, len), true, 0.05):
							var a := ctx.wall_point(w, cu - wid * 0.5, cv - len, depth + 0.06)
							var rr2: Vector3 = w["right"]
							hang.quad(a, a + rr2 * wid, a + rr2 * wid + Vector3(0, len, 0), a + Vector3(0, len, 0), col * Color(0.9, 0.9, 0.9), cell_rect(STRAND), w["normal"], 1.0, 0.0)
		if pts.size() >= 2:
			bark.tube(pts, rad, 4, Color(0.55, 0.5, 0.42))
	# the skirt at the foot: flat on the wall and under half a metre
	for k in rng.randi_range(2, 4):
		var size := rng.randf_range(0.5, 0.62)
		var cu := u0 + rng.randf_range(-0.8, 0.8)
		if cu < 0.3 or cu > width - 0.3 or not ctx.wall_free(w, Rect2(cu - 0.3, g, 0.6, 0.5), true, 0.05):
			continue
		var c := ctx.wall_point(w, cu, g + size * 0.36, 0.04)
		var rr: Vector3 = w["right"]
		var sh := rng.randf_range(0.55, 0.9)
		leafs.quad(c - rr * size * 0.5 - Vector3(0, size * 0.36, 0), c + rr * size * 0.5 - Vector3(0, size * 0.36, 0), c + rr * size * 0.5 + Vector3(0, size * 0.36, 0), c - rr * size * 0.5 + Vector3(0, size * 0.36, 0),
			Color(tint.r * sh, tint.g * sh, tint.b * sh), cell_rect(cell), w["normal"], 0.0, 0.3)

# --- ground ------------------------------------------------------------------------------------------------------

static func ground(ctx: DressCtx) -> void:
	var noise := FastNoiseLite.new()
	noise.seed = ctx.seed_base
	noise.frequency = 0.09
	noise.noise_type = FastNoiseLite.TYPE_SIMPLEX_SMOOTH
	var fine := FastNoiseLite.new()
	fine.seed = ctx.seed_base + 7
	fine.frequency = 0.45
	var sites: Array = ctx.data.get("bombSites", [])
	var step := 0.5
	for g in ctx.grounds:
		if bool(g.get("stair", false)):
			continue
		var mn: Vector3 = g["min"]
		var mx: Vector3 = g["max"]
		var y := mx.y
		if y < ctx.water_level + 0.02:
			continue
		var surface: String = g["surface"]
		var indoor: bool = g["indoor"]
		var base := 0.0
		match surface:
			"grass", "earth": base = 0.75
			"cobble", "calcada", "stone": base = 0.30
			"granite", "sand", "rubble": base = 0.24
			"concrete", "asphalt", "brick": base = 0.18
			"tilefloor", "wood", "metal": base = 0.05
			_: base = 0.15
		var rng := ctx.rng_for("ground_" + str(g["id"]))
		var x := mn.x + step * 0.5
		while x < mx.x:
			var z := mn.z + step * 0.5
			while z < mx.z:
				var px := x + rng.randf_range(-0.22, 0.22)
				var pz := z + rng.randf_range(-0.22, 0.22)
				z += step
				var p := Vector3(px, y, pz)
				if not ctx.is_open(p + Vector3(0, 0.08, 0)) or not ctx.is_open(p + Vector3(0, 0.4, 0)):
					continue
				if ctx.in_burn_zone(p):
					continue   # DressBurn plants these
				var blocked := 0
				for o: Vector3 in [Vector3(0.38, 0.25, 0), Vector3(-0.38, 0.25, 0), Vector3(0, 0.25, 0.38), Vector3(0, 0.25, -0.38)]:
					if not ctx.is_open(p + o):
						blocked += 1
				var shaft := ctx.in_breach_shaft(p)
				var dens := base
				if indoor and not shaft:
					dens *= 0.25
				if shaft:
					dens = maxf(dens, 0.6)
				var clump := noise.get_noise_2d(px, pz) * 0.5 + 0.5
				# cracks: thin wandering lines across the paving where the joints have opened
				var crack := 1.0 - smoothstep(0.0, 0.035, absf(noise.get_noise_2d(px * 0.55 + 91.0, pz * 0.55 - 37.0)))
				# open paving stays bare: growth keeps to the cracks, the wall feet and a few thick patches
				var chance := dens * (0.5 * pow(clump, 5.0) + 1.6 * crack) + (0.6 if blocked == 1 else (0.85 if blocked >= 2 else 0.0)) * (0.35 if indoor and not shaft else 1.0)
				for s: Dictionary in sites:
					var smn := DressCtx.v3(s["min"])
					var smx := DressCtx.v3(s["max"])
					if px > smn.x - 0.5 and px < smx.x + 0.5 and pz > smn.z - 0.5 and pz < smx.z + 0.5 and absf(y - smn.y) < 0.5:
						chance *= 0.2
				if rng.randf() > chance:
					continue
				var wet := y < ctx.water_level + 0.35
				var pick := rng.randf()
				var fine_v := fine.get_noise_2d(px, pz)
				if blocked >= 1 and DressProps.has("fern") and rng.randf() < 0.04 and (indoor or clump > 0.5):
					# ferns in the damp at the foot of a wall, under half a metre
					var fs := rng.randf_range(0.8, 1.5)
					var fv := rng.randf_range(0.55, 0.9)
					DressProps.put(ctx, "fern", p, rng.randf() * TAU, Vector3(fs, fs, fs), Color(fv, fv, fv * 0.9))
				elif blocked >= 2 and pick < 0.5:
					flat(ctx, p, rng.randf_range(0.7, 1.4), LITTER, rng)
				elif blocked >= 1 and pick < 0.22:
					flat(ctx, p, rng.randf_range(0.5, 1.1), MOSS, rng, Color(0.9, 1.0, 0.85))
				elif pick < 0.1 and not indoor:
					flat(ctx, p, rng.randf_range(0.5, 1.0), SCATTER, rng)
				elif pick < 0.16 and (clump > 0.55 or blocked >= 1):
					flat(ctx, p, rng.randf_range(0.6, 1.3), MOSS, rng, Color(0.85, 0.95, 0.8))
				else:
					var cell := GRASS
					var cr := rng.randf()
					if wet:
						cell = REEDS if cr < 0.6 else GRASS
					elif fine_v > 0.25:
						cell = DRY if cr < 0.7 else FLOWER
					elif cr < 0.14:
						cell = WEED
					elif cr < 0.2:
						cell = FLOWER
					elif cr < 0.24 and blocked >= 1:
						cell = SPRIG
					elif cr < 0.45:
						cell = DRY
					var big := rng.randf()
					var h := (0.10 + 0.38 * big * big) + 0.10 * clump + (0.08 if blocked >= 1 else 0.0)
					var tr := rng.randf()
					var tint := Color(0.50, 0.62, 0.50)                      # dark dull green
					if tr < 0.2 or fine_v > 0.3:
						tint = Color(0.86, 0.78, 0.60)                       # straw
					elif tr < 0.6:
						tint = Color(0.66, 0.74, 0.60)                       # grey green
					tuft(ctx, p, h, rng.randf_range(0.3, 0.5) + 0.5 * big, cell, rng, tint)
					# grass comes in clumps: a few smaller tufts round the first
					for k in rng.randi_range(1, 3 + int(clump * 3.0)):
						var q := p + Vector3(rng.randf_range(-0.4, 0.4), 0, rng.randf_range(-0.4, 0.4))
						if ctx.is_open(q + Vector3(0, 0.08, 0)) and ctx.floor_below(q + Vector3(0, 0.1, 0)) == y:
							tuft(ctx, q, h * rng.randf_range(0.5, 0.95), rng.randf_range(0.3, 0.55), cell if rng.randf() < 0.7 else DRY, rng, tint)
			x += step
