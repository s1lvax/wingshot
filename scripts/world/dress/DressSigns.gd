class_name DressSigns
extends RefCounted
## Writing and stains. Street plates, warning plates and shop boards sit where the map says; notices, spray paint
## and stains are spread over free wall and floor. Everything is a flat quad a centimetre or two off its surface,
## so none of it hides anything.

const D_DRIP := 0
const D_BLOTCH := 1
const D_CRACK := 2
const D_TYRE := 3
const D_HOLES := 4
const D_RUST := 5
const D_ALGAE := 6
const D_DAMP := 7
const D_SOOT := 8
const D_OIL := 9
const D_PEEL := 10
const D_MOULD := 11
const D_LONGCRACK := 12
const D_SCRAPE := 13
const D_TIDE := 14
const D_LIME := 15

static var _index := {}

static func _sign_mat(ctx: DressCtx) -> Material:
	var m: Material = ctx.mat_get("signs")
	if m == null:
		var sm := StandardMaterial3D.new()
		sm.albedo_texture = ctx.tex(DressCtx.DTEX + "signs.png")
		sm.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA_DEPTH_PRE_PASS
		sm.roughness = 0.8
		sm.vertex_color_use_as_albedo = true
		sm.texture_filter = BaseMaterial3D.TEXTURE_FILTER_LINEAR_WITH_MIPMAPS_ANISOTROPIC
		m = ctx.mat_keep("signs", sm)
	return m

static func _paint_mat(ctx: DressCtx) -> Material:
	## Spray paint and stencils: soft-edged, blended into the wall.
	var m: Material = ctx.mat_get("paint")
	if m == null:
		var sm := StandardMaterial3D.new()
		sm.albedo_texture = ctx.tex(DressCtx.DTEX + "signs.png")
		sm.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
		sm.roughness = 0.9
		sm.vertex_color_use_as_albedo = true
		sm.render_priority = 1
		m = ctx.mat_keep("paint", sm)
	return m

static func _decal_mat(ctx: DressCtx) -> Material:
	var m: Material = ctx.mat_get("decals")
	if m == null:
		var sm := StandardMaterial3D.new()
		sm.albedo_texture = ctx.tex(DressCtx.DTEX + "decals.png")
		sm.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
		sm.roughness = 0.92
		sm.vertex_color_use_as_albedo = true
		m = ctx.mat_keep("decals", sm)
	return m

static func index() -> Dictionary:
	if _index.is_empty():
		var path := DressCtx.DTEX + "signs.json"
		if FileAccess.file_exists(path):
			var v: Variant = JSON.parse_string(FileAccess.get_file_as_string(path))
			if v is Dictionary:
				_index = v
	return _index

static func sign_rect(sign_name: String) -> Rect2:
	var e: Dictionary = index().get(sign_name, {})
	if e.is_empty():
		return Rect2()
	var uv: Array = e["uv"]
	return Rect2(float(uv[0]), float(uv[1]), float(uv[2]), float(uv[3]))

static func sign_size(sign_name: String) -> Vector2:
	var e: Dictionary = index().get(sign_name, {})
	if e.is_empty():
		return Vector2.ZERO
	var s: Array = e["size"]
	return Vector2(float(s[0]), float(s[1]))

static func put(ctx: DressCtx, sign_name: String, center: Vector3, normal: Vector3, width := 0.0, roll := 0.0, tint := Color.WHITE, off := 0.02) -> void:
	## A sign from the atlas, centred, facing `normal`. Width 0 = its own size.
	var uv := sign_rect(sign_name)
	if uv.size.x <= 0.0 or (ctx.near_story(center, 0.35) and not (sign_name in ["s_riscos_loja"])):
		return
	var size := sign_size(sign_name)
	if width > 0.0:
		size = Vector2(width, width * size.y / size.x)
	var n := normal.normalized()
	var right := Vector3.UP.cross(n).normalized() if absf(n.y) < 0.9 else Vector3.RIGHT
	var up := n.cross(right).normalized()
	if roll != 0.0:
		right = right.rotated(n, roll)
		up = up.rotated(n, roll)
	var c := center + n * off
	var ax := right * size.x * 0.5
	var ay := up * size.y * 0.5
	var painted := sign_name.begins_with("s_") or sign_name.begins_with("st_")
	var b := ctx.buf("paint" if painted else "signs", _paint_mat(ctx) if painted else _sign_mat(ctx), center, 70.0, false)
	b.quad(c - ax - ay, c + ax - ay, c + ax + ay, c - ax + ay, tint, uv, n)

static func decal(ctx: DressCtx, cell: int, center: Vector3, normal: Vector3, w: float, h: float, roll := 0.0, tint := Color.WHITE, off := 0.012) -> void:
	var n := normal.normalized()
	var right := Vector3.UP.cross(n).normalized() if absf(n.y) < 0.9 else Vector3.RIGHT
	var up := n.cross(right).normalized()
	if roll != 0.0:
		right = right.rotated(n, roll)
		up = up.rotated(n, roll)
	var c := center + n * off
	var ax := right * w * 0.5
	var ay := up * h * 0.5
	var uv := Rect2((cell % 4) * 0.25 + 0.002, (cell / 4) * 0.25 + 0.002, 0.246, 0.246)
	ctx.buf("decals", _decal_mat(ctx), center, 55.0, false).quad(c - ax - ay, c + ax - ay, c + ax + ay, c - ax + ay, tint, uv, n)

static func build(ctx: DressCtx) -> void:
	site_marks(ctx)
	_from_map(ctx)
	_shop_boards(ctx)
	_walls(ctx)
	_floors(ctx)

static func _from_map(ctx: DressCtx) -> void:
	var back := ctx.buf("metal", ctx.mat_surface("metal", 0.6, 0.75, 0.6))
	for d: Dictionary in ctx.data.get("decor", []):
		var id := str(d.get("id", ""))
		if sign_rect(id).size.x <= 0.0:
			continue
		var mn := DressCtx.v3(d["min"])
		var mx := DressCtx.v3(d["max"])
		var c := (mn + mx) * 0.5
		var s := mx - mn
		var n := Vector3(1, 0, 0) if s.x < s.z else Vector3(0, 0, 1)
		if not ctx.is_open(c + n * 0.3):
			n = -n
		var thick := minf(s.x, s.z)
		if str(d.get("look", "")) != "azulejo":
			# a steel plate on two brackets
			back.box_mm(mn, mx, Color(0.32, 0.30, 0.27))
			if bool(d.get("posts", false)):      # no wall behind it: it stands on two posts
				for e: float in [-0.42, 0.42]:
					var p := c - n * (thick * 0.5 + 0.02) + Vector3.UP.cross(n) * maxf(s.x, s.z) * e
					back.box_mm(Vector3(p.x - 0.02, ctx.floor_below(p), p.z - 0.02), Vector3(p.x + 0.02, mx.y + 0.05, p.z + 0.02), Color(0.27, 0.25, 0.22))
		put(ctx, id, c + n * thick * 0.5, n, maxf(s.x, s.z), 0.0, Color.WHITE, 0.006)

static func _shop_boards(ctx: DressCtx) -> void:
	var wood := ctx.buf("wood", ctx.mat_surface("planks_old", 0.55))
	var done := {}
	for w in ctx.walls:
		var bid: String = w["building"]
		var sname := "loja_" + bid
		if done.has(bid) or sign_rect(sname).size.x <= 0.0:
			continue
		var size := sign_size(sname)
		var width: float = w["width"]
		if width < size.x + 0.6:
			continue
		# over the first door of the wall if it has one, else in the middle
		var u := width * 0.5
		var v := 3.35
		for o: Dictionary in w["openings"]:
			var r: Rect2 = o["rect"]
			if str(o["kind"]) in ["door", "shopfront", "arch"]:
				u = clampf(r.position.x + r.size.x * 0.5, size.x * 0.5 + 0.2, width - size.x * 0.5 - 0.2)
				v = maxf(r.end.y + 0.25 + size.y * 0.5, 2.75)
				break
		var g := ctx.wall_ground(w, u)
		if g == INF:
			continue
		v = maxf(v, g + 2.75)
		if v + size.y * 0.5 > float(w["height"]) - 0.2 or not ctx.wall_free(w, Rect2(u - size.x * 0.5, v - size.y * 0.5, size.x, size.y), false, 0.05):
			continue
		done[bid] = true
		var n: Vector3 = w["normal"]
		var c := ctx.wall_point(w, u, v, 0.05)
		var r3: Vector3 = w["right"]
		wood.box(Transform3D(Basis(r3, Vector3.UP, n), c), Vector3(size.x + 0.12, size.y + 0.12, 0.08), Color(0.34, 0.3, 0.26))
		put(ctx, sname, c + n * 0.04, n, 0.0, 0.0, Color.WHITE, 0.004)

static func _walls(ctx: DressCtx) -> void:
	var papers: Array[String] = ["p_evacuacao", "p_evacuacao", "p_agua", "p_recolher", "p_travessia", "p_procuro", "p_fechado", "p_faisca"]
	var sprays: Array[String] = ["s_ninguem", "s_norte", "s_vazio", "s_agua", "s_ana", "s_deus", "s_voltamos", "s_mortos", "s_riscos", "s_riscos_2", "s_vazio", "s_seta", "s_seta_esq"]
	for w in ctx.walls:
		var rng := ctx.rng_for("signs_%s_%s" % [w["building"], w["side"]])
		var width: float = w["width"]
		var height: float = w["height"]
		var n: Vector3 = w["normal"]
		# stains: drips from the eaves, rust, peeled paint, cracks, damp and algae at the foot
		var u := rng.randf_range(0.5, 2.5)
		while u < width - 0.5:
			var g := ctx.wall_ground(w, u)
			if g != INF:
				var roll := rng.randf()
				if roll < 0.36:
					var dw := rng.randf_range(1.6, 3.4)
					var dh := minf(rng.randf_range(2.0, 4.5), height - g - 0.3)
					if dh > 1.0:
						decal(ctx, D_DRIP if rng.randf() < 0.75 else D_RUST, ctx.wall_point(w, u, height - dh * 0.5 - 0.1), n, dw, dh, 0.0, Color(1, 1, 1, rng.randf_range(0.5, 0.9)))
				elif roll < 0.52:
					var s := rng.randf_range(1.2, 2.6)
					decal(ctx, D_ALGAE if rng.randf() < 0.6 else D_DAMP, ctx.wall_point(w, u, g + s * 0.3), n, s * 1.4, s, 0.0, Color(1, 1, 1, rng.randf_range(0.5, 0.85)))
				elif roll < 0.64:
					var s := rng.randf_range(0.9, 2.2)
					var v := rng.randf_range(g + 0.6, maxf(g + 0.7, height - 1.0))
					if ctx.wall_free(w, Rect2(u - s * 0.5, v - s * 0.5, s, s), false, 0.0):
						decal(ctx, D_PEEL, ctx.wall_point(w, u, v), n, s, s, rng.randf() * TAU, Color(0.92, 0.9, 0.86, 0.9))
				elif roll < 0.76:
					var s := rng.randf_range(1.0, 2.4)
					var v := rng.randf_range(g + 0.4, maxf(g + 0.5, height - 0.8))
					if ctx.wall_free(w, Rect2(u - s * 0.5, v - s * 0.5, s, s), false, 0.0):
						decal(ctx, D_CRACK if rng.randf() < 0.5 else D_LONGCRACK, ctx.wall_point(w, u, v), n, s, s, rng.randf() * TAU, Color(1, 1, 1, 0.8))
				elif roll < 0.82:
					var v := rng.randf_range(g + 0.5, g + 2.2)
					if ctx.wall_free(w, Rect2(u - 0.5, v - 0.5, 1.0, 1.0), false, 0.0):
						decal(ctx, D_HOLES, ctx.wall_point(w, u, v), n, 1.0, 1.0, rng.randf() * TAU)
			u += rng.randf_range(1.6, 4.2)
		# the river's mark on walls that stand in it or near it
		if ctx.water_level > -50.0:
			var uu := 1.0
			while uu < width:
				var p := ctx.wall_point(w, uu, 0.0, 0.2)
				var g := ctx.wall_ground(w, uu)
				if g != INF and p.y + g < ctx.water_level + 0.5:
					decal(ctx, D_TIDE, ctx.wall_point(w, uu, g + 0.45), n, 2.0, 0.9, 0.0, Color(1, 1, 1, 0.8))
				uu += 2.0
		# paper and spray paint: one or two per wall, on plain wall only
		var tries := int(width / 7.0) + 1
		for i in tries:
			var uu := rng.randf_range(0.8, maxf(0.9, width - 0.8))
			var g := ctx.wall_ground(w, uu)
			if g == INF:
				continue
			if rng.randf() < 0.42:
				var pn := papers[rng.randi() % papers.size()]
				var v := g + rng.randf_range(1.25, 1.7)
				if ctx.wall_free(w, Rect2(uu - 0.3, v - 0.4, 0.6, 0.8), false, 0.1):
					put(ctx, pn, ctx.wall_point(w, uu, v), n, 0.0, rng.randf_range(-0.06, 0.06), Color(1, 1, 1).darkened(rng.randf() * 0.25), 0.012)
					if rng.randf() < 0.3:
						var pn2 := papers[rng.randi() % papers.size()]
						if ctx.wall_free(w, Rect2(uu + 0.2, v - 0.4, 0.6, 0.8), false, 0.1):
							put(ctx, pn2, ctx.wall_point(w, uu + 0.5, v + rng.randf_range(-0.1, 0.1)), n, 0.0, rng.randf_range(-0.08, 0.08), Color(0.9, 0.9, 0.88), 0.012)
			elif rng.randf() < 0.5:
				var sn := sprays[rng.randi() % sprays.size()]
				var size := sign_size(sn)
				var v := g + rng.randf_range(1.1, 1.9)
				if uu - size.x * 0.5 > 0.2 and uu + size.x * 0.5 < width - 0.2 and ctx.wall_free(w, Rect2(uu - size.x * 0.5, v - size.y * 0.5, size.x, size.y), false, 0.1):
					put(ctx, sn, ctx.wall_point(w, uu, v), n, 0.0, rng.randf_range(-0.05, 0.05), Color(1, 1, 1, rng.randf_range(0.65, 0.95)), 0.014)

static func _floors(ctx: DressCtx) -> void:
	var rng := ctx.rng_for("floor_decals")
	for g in ctx.grounds:
		if bool(g.get("stair", false)):
			continue
		var mn: Vector3 = g["min"]
		var mx: Vector3 = g["max"]
		var y := mx.y
		if y < ctx.water_level + 0.05:
			continue
		var area := (mx.x - mn.x) * (mx.z - mn.z)
		var count := int(area / 16.0) + (1 if rng.randf() < fmod(area / 16.0, 1.0) else 0)
		for i in count:
			var s := rng.randf_range(1.2, 3.4)
			var p := Vector3(rng.randf_range(mn.x + 0.2, mx.x - 0.2), y, rng.randf_range(mn.z + 0.2, mx.z - 0.2))
			var ok := true
			for o: Vector3 in [Vector3(s * 0.5, 0, 0), Vector3(-s * 0.5, 0, 0), Vector3(0, 0, s * 0.5), Vector3(0, 0, -s * 0.5)]:
				if ctx.floor_below(p + o + Vector3(0, 0.1, 0)) != y or not ctx.is_open(p + o + Vector3(0, 0.1, 0)):
					ok = false
			if not ok:
				continue
			var cells: Array[int] = [D_BLOTCH, D_BLOTCH, D_CRACK, D_LONGCRACK, D_DAMP, D_DAMP, D_MOULD, D_ALGAE, D_ALGAE, D_OIL, D_SCRAPE, D_LONGCRACK]
			var cell := cells[rng.randi() % cells.size()]
			if bool(g["indoor"]) and cell == D_LIME:
				cell = D_DAMP
			decal(ctx, cell, p, Vector3.UP, s, s, rng.randf() * TAU, Color(1, 1, 1, rng.randf_range(0.45, 0.85)), 0.008)
	# what the wrecks left: oil under them, tyre marks behind the cars
	for pr in ctx.props:
		var model: String = pr["model"]
		if not (model in ["car", "bus", "tram"]):
			continue
		var mn: Vector3 = pr["min"]
		var mx: Vector3 = pr["max"]
		var c := Vector3((mn.x + mx.x) * 0.5, mn.y, (mn.z + mx.z) * 0.5)
		var long_x := (mx.x - mn.x) > (mx.z - mn.z)
		var len := maxf(mx.x - mn.x, mx.z - mn.z)
		decal(ctx, D_OIL, c, Vector3.UP, len * 0.7, len * 0.7, rng.randf() * TAU, Color(1, 1, 1, 0.8), 0.009)
		if model == "car" and rng.randf() < 0.7:
			var dir := (Vector3(1, 0, 0) if long_x else Vector3(0, 0, 1)) * (1.0 if rng.randf() < 0.5 else -1.0)
			var tc := c + dir * (len * 0.5 + 2.2)
			if ctx.floor_below(tc + Vector3(0, 0.1, 0)) == mn.y and ctx.is_open(tc + Vector3(0, 0.1, 0)) and ctx.is_open(tc + dir * 2.0 + Vector3(0, 0.1, 0)):
				decal(ctx, D_TYRE, tc, Vector3.UP, 1.7, 4.4, (0.0 if not long_x else PI * 0.5) + rng.randf_range(-0.12, 0.12), Color(1, 1, 1, 0.75), 0.009)

static func _inward(before: Vector3, after: Vector3, mid: Vector3) -> Vector3:
	var along := (after - before).normalized()
	var n := Vector3(-along.z, 0, along.x)
	return n if n.dot(mid - before) > 0.0 else -n

static func site_marks(ctx: DressCtx) -> void:
	## The edge of each plant zone, painted on the paving by hand: one uneven closed loop, its outer side exactly on
	## the line the game tests (plantLoops in <map>.dress.json), and the letter inside.
	var pm: Material = ctx.mat_get("sitepaint")
	if pm == null:
		var sm := StandardMaterial3D.new()
		sm.vertex_color_use_as_albedo = true
		sm.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
		sm.roughness = 0.85
		sm.cull_mode = BaseMaterial3D.CULL_DISABLED
		sm.render_priority = 1
		pm = ctx.mat_keep("sitepaint", sm)
	for s: Dictionary in ctx.data.get("bombSites", []):
		var mn := DressCtx.v3(s["min"])
		var mx := DressCtx.v3(s["max"])
		var rng := ctx.rng_for("site_" + str(s.get("id", "")))
		var m := ctx.buf("sitepaint", pm, Vector3.INF, 0.0, false)   # one mesh for the map: a small flat one right on a floor gets occlusion-culled
		var loop: Array = Dressing.dress_data(str(ctx.data.get("id", ""))).get("plantLoops", {}).get(str(s.get("id", "")), [])
		var mid := (mn + mx) * 0.5
		# short steps along the loop, each with its own brush width; the dark first coat goes down before the yellow
		var pts: Array[Vector3] = []
		var wid := PackedFloat32Array()
		var w := 0.27
		for i in loop.size():
			var a := Vector3(loop[i][0], 0, loop[i][1])
			var b := Vector3(loop[(i + 1) % loop.size()][0], 0, loop[(i + 1) % loop.size()][1])
			var steps := maxi(1, int(a.distance_to(b) / 0.2))
			for k in steps:
				pts.append(a.lerp(b, float(k) / steps))
				w = clampf(w + rng.randf_range(-0.03, 0.03), 0.23, 0.32)
				wid.append(w)
		for coat in 2:
			for i in pts.size():
				var j := (i + 1) % pts.size()
				var h := (i + pts.size() - 1) % pts.size()
				var n0 := _inward(pts[h], pts[j], mid)
				var n1 := _inward(pts[i], pts[(j + 1) % pts.size()], mid)
				var c := pts[i] + n0 * 0.15
				var y := ctx.floor_below(Vector3(c.x, mn.y + 1.2, c.z))
				if y == -INF or absf(y - mn.y) > 0.6:
					continue
				var up := Vector3(0, y + 0.03, 0)
				if coat == 0:
					var dark := Color(0.05, 0.045, 0.04, 0.85)
					m.quad(pts[i] + n0 * (wid[i] + 0.08) + up, pts[j] + n1 * (wid[j] + 0.08) + up, pts[j] - n1 * 0.06 + up, pts[i] - n0 * 0.06 + up, dark, Rect2(0, 0, 1, 1), Vector3.UP)
				elif rng.randf() > 0.03:
					var col := Color(1.0, 0.7, 0.06) * rng.randf_range(0.88, 1.0)
					col.a = rng.randf_range(0.93, 1.0)
					m.quad(pts[i] + n0 * wid[i] + up, pts[j] + n1 * wid[j] + up, pts[j] + up, pts[i] + up, col, Rect2(0, 0, 1, 1), Vector3.UP)
		var fy := ctx.floor_below(Vector3(mid.x, mn.y + 1.2, mid.z))
		if fy != -INF:
			put(ctx, "st_site_" + str(s.get("id", "a")).to_lower(), Vector3(mid.x, fy, mid.z), Vector3.UP, 3.5, 0.0, Color.WHITE, 0.03)
