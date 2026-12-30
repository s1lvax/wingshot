class_name DressStory
extends RefCounted
## The small things of the street stories and the Portuguese-history finds (idea 18). The pieces built into the walls
## are the architecture's (CONTRACT-map.md); these are what lies on and beside them, and the finds that need no wall
## work. Nothing here is solid and nothing stands where it could hide anybody: flat on a wall, on top of a box of the
## map, under half a metre, or tight in a corner.

static func build(ctx: DressCtx) -> void:
	if ctx.map_id != "ribeira":
		return
	_kitchen(ctx)
	_statue(ctx)
	_notice_foot(ctx)
	_barricade(ctx)
	_carnation(ctx)
	_rooster(ctx)
	_wall_paper(ctx, "c_fado", "LARGO DO MERCADO", 1.25, 0.72, 0.5)
	_wall_paper(ctx, "c_desenho", "VIELA", 1.15, 0.21, 0.3)
	_cafe_table(ctx)
	_portrait(ctx)
	banner_at = Vector3.INF
	_banner(ctx)

static func _iron(ctx: DressCtx) -> DressMesh:
	return ctx.buf("rust", ctx.mat_surface("rust", 0.45, 1.0, 0.25))

static func _china(ctx: DressCtx) -> DressMesh:
	return ctx.buf("china", ctx.mat_surface("plaster", 0.5, 0.5))

static func _cloth(ctx: DressCtx) -> DressMesh:
	return ctx.buf("cloth", ctx.mat_surface("cloth", 0.7))

static func _place(ctx: DressCtx, place: String) -> AABB:
	for pl in ctx.places:
		if str(pl["name"]) == place:
			var mn: Vector3 = pl["min"]
			return AABB(mn, (pl["max"] as Vector3) - mn)
	return AABB()

static func _log(what: String, at: Vector3) -> void:
	if OS.has_environment("DRESS_STATS"):
		print("DRESS_STORY %s %s" % [what, at])

# --- beside the architecture's pieces ----------------------------------------------------------------------------------

static func _kitchen(ctx: DressCtx) -> void:
	## The table left in the middle of a meal: two plates, cutlery, a pan, a bottle, a cup on its side.
	var sp := ctx.spot("story_kitchen")
	if sp.is_empty():
		return
	var c: Vector3 = sp["pos"]
	var r: Vector3 = sp.get("right", Vector3.RIGHT)
	var n: Vector3 = sp["normal"]
	var china := _china(ctx)
	var iron := _iron(ctx)
	for side: float in [-1.0, 1.0]:
		var p := c + r * side * 0.32 + n * 0.08 * side
		china.cyl(Transform3D(Basis.IDENTITY, p), 0.11, 0.13, 0.018, 12, Color(0.86, 0.84, 0.78))
		china.cyl(Transform3D(Basis.IDENTITY, p + Vector3(0, 0.018, 0)), 0.075, 0.08, 0.008, 10, Color(0.42, 0.33, 0.22))   # what was on it
		iron.box(Transform3D(Basis(Vector3.UP, 0.2 * side), p + r * 0.17 + Vector3(0, 0.006, 0)), Vector3(0.016, 0.006, 0.19), Color(0.6, 0.6, 0.58))
	iron.cyl(Transform3D(Basis.IDENTITY, c - n * 0.12), 0.13, 0.12, 0.07, 12, Color(0.12, 0.12, 0.12), false)                # pan
	iron.box(Transform3D(Basis(Vector3.UP, 0.6), c - n * 0.12 + Vector3(0.2, 0.06, 0.1)), Vector3(0.24, 0.02, 0.03), Color(0.12, 0.12, 0.12))
	china.cyl(Transform3D(Basis.IDENTITY, c + r * 0.05 + n * 0.2), 0.04, 0.038, 0.2, 8, Color(0.2, 0.32, 0.2))                 # bottle
	china.cyl(Transform3D(Basis.IDENTITY, c + r * 0.05 + n * 0.2 + Vector3(0, 0.2, 0)), 0.014, 0.022, 0.09, 6, Color(0.2, 0.32, 0.2))
	china.cyl(Transform3D(Basis(Vector3.FORWARD, PI * 0.5), c - r * 0.1 + n * 0.22 + Vector3(0, 0.04, 0)), 0.035, 0.04, 0.08, 8, Color(0.84, 0.82, 0.76))
	_log("kitchen", c)

static func _statue(ctx: DressCtx) -> void:
	## At the foot of the plinth with only the boots left: a dried wreath and the stubs of candles.
	# the plinth is the box that used to be a planter; the offerings lie at the foot of its long side, towards the town
	var foot := Vector3.INF
	var n := Vector3(0, 0, 1)
	for i in ctx.boxes.size():
		if ctx.box_ids[i] == "miradouro_floreira_1":
			var bx := ctx.boxes[i]
			foot = Vector3(bx.get_center().x, bx.position.y, bx.end.z + 0.3)
	if foot == Vector3.INF or not ctx.is_open(foot + Vector3(0, 0.15, 0)):
		return
	var r := Vector3.UP.cross(n).normalized()
	var rng := ctx.rng_for("story_statue")
	var bark := ctx.buf("wood", ctx.mat_surface("planks_old", 0.55))
	# wreath leaning on the stone
	var ring := PackedVector3Array()
	var rad := PackedFloat32Array()
	var wc := foot - r * 0.35 - n * 0.2 + Vector3(0, 0.26, 0)
	for i in 13:
		var a := TAU * float(i) / 12.0
		ring.append(wc + r * cos(a) * 0.22 + (Vector3.UP * 0.96 + n * 0.28) * sin(a) * 0.22)
		rad.append(0.04 + 0.012 * sin(a * 3.0))
	bark.tube(ring, rad, 6, Color(0.34, 0.33, 0.2), Color(0.42, 0.34, 0.2))
	var cloth := _cloth(ctx)
	cloth.box(Transform3D(Basis(n, 0.5), wc - Vector3(0, 0.16, 0) + n * 0.05), Vector3(0.05, 0.22, 0.01), Color(0.5, 0.12, 0.12))
	var china := _china(ctx)
	for i in 6:
		var p := foot + r * rng.randf_range(-0.05, 0.6) + n * rng.randf_range(-0.12, 0.12)
		var h := rng.randf_range(0.03, 0.14)
		if i % 2 == 0:
			china.cyl(Transform3D(Basis.IDENTITY, p), 0.035, 0.035, 0.11, 8, Color(0.5, 0.1, 0.1))       # red glass
		else:
			china.cyl(Transform3D(Basis.IDENTITY, p), 0.022, 0.026, h, 7, Color(0.86, 0.82, 0.7))
			china.blob(p + Vector3(0, 0.008, 0), Vector3(0.05, 0.008, 0.05), Color(0.84, 0.8, 0.68), rng, 0.3)   # run wax
	_log("statue", foot)

static func _notice_foot(ctx: DressCtx) -> void:
	## Under the evacuation notices: what a child put down to read them and never picked up again.
	var sp := ctx.spot("story_avisos")
	if sp.is_empty():
		return
	var n: Vector3 = sp["normal"]
	var c: Vector3 = (sp["pos"] as Vector3) + n * 0.45
	c.y = ctx.floor_below(c + Vector3(0, 0.3, 0))
	if not ctx.is_open(c + Vector3(0, 0.15, 0)):
		return
	var r := Vector3.UP.cross(n).normalized()
	var rng := ctx.rng_for("story_notice")
	var cloth := _cloth(ctx)
	# a cloth rabbit sat against the wall, and a pair of small shoes
	var at := c - n * 0.3 - r * 0.3
	cloth.blob(at + Vector3(0, 0.09, 0), Vector3(0.08, 0.09, 0.07), Color(0.62, 0.56, 0.46), rng, 0.15, Basis.IDENTITY, true)
	cloth.blob(at + Vector3(0, 0.21, 0), Vector3(0.06, 0.055, 0.055), Color(0.62, 0.56, 0.46), rng, 0.12)
	for sx: float in [-1.0, 1.0]:
		cloth.box(Transform3D(Basis(n, 0.25 * sx), at + r * sx * 0.03 + Vector3(0, 0.31, 0)), Vector3(0.025, 0.12, 0.012), Color(0.58, 0.52, 0.44))
	var iron := _iron(ctx)
	for sx: float in [-0.05, 0.05]:
		iron.box(Transform3D(Basis(Vector3.UP, 0.3 + sx * 3.0), c + r * (0.2 + sx) + Vector3(0, 0.025, 0)), Vector3(0.06, 0.05, 0.15), Color(0.42, 0.12, 0.1))
	if DressProps.has("suitcase_a"):
		DressProps.put(ctx, "suitcase_a", c + r * 0.75 - n * 0.2, 0.3, Vector3.ONE * 0.8, Color(0.7, 0.66, 0.6))
	_log("notice", c)

static func _barricade(ctx: DressCtx) -> void:
	## Beside the shop shut from the inside: the days counted in chalk, and then no more.
	var sp := ctx.spot("story_barricade")
	if sp.is_empty():
		return
	var n: Vector3 = sp["normal"]
	var r: Vector3 = sp.get("right", Vector3.UP.cross(n).normalized())
	var sz: Vector2 = sp.get("size", Vector2(2, 2))
	var c: Vector3 = sp["pos"]
	for side: float in [1.0, -1.0]:
		var p := c + r * side * (sz.x * 0.5 + 0.95) + Vector3(0, -0.1, 0)
		if not ctx.is_open(p - n * 0.2) and ctx.is_open(p + n * 0.3):
			DressSigns.put(ctx, "s_riscos_loja", p, n, 1.5, 0.0, Color.WHITE, 0.06)
			_log("tally", p)
			return

static var banner_at := Vector3.INF     # where the banner hangs and which way it faces, for the shot tool
static var banner_normal := Vector3.ZERO

static func _portrait(ctx: DressCtx) -> void:
	## The regulars round the fire, painted and framed on the café wall behind the counter (the owner's own photograph).
	var tex := ctx.tex("res://assets/textures/dress/easter_friends.jpg")
	var i := ctx.box_ids.find("cafe_w_2")
	if tex == null or i < 0:
		return
	var bx: AABB = ctx.boxes[i]
	var w := 1.5
	var h := w * tex.get_height() / float(tex.get_width())
	var c := Vector3(bx.end.x + 0.03, bx.position.y + 1.8, bx.position.z + bx.size.z * 0.5)
	var m := StandardMaterial3D.new()
	m.albedo_texture = tex
	m.roughness = 0.55     # old varnish
	ctx.buf("easter_painting", m, c, 40.0, false).quad(c + Vector3(0, -h * 0.5, w * 0.5), c + Vector3(0, -h * 0.5, -w * 0.5), c + Vector3(0, h * 0.5, -w * 0.5), c + Vector3(0, h * 0.5, w * 0.5), Color.WHITE)
	var wood := ctx.buf("wood", ctx.mat_surface("planks_old", 0.55))
	var dark := Color(0.3, 0.22, 0.15)
	var t := 0.08
	for sy: float in [-1.0, 1.0]:
		wood.box_mm(c + Vector3(-0.03, sy * (h * 0.5 + t * 0.5) - t * 0.5, -w * 0.5 - t), c + Vector3(0.03, sy * (h * 0.5 + t * 0.5) + t * 0.5, w * 0.5 + t), dark)
		wood.box_mm(c + Vector3(-0.03, -h * 0.5, sy * (w * 0.5 + t * 0.5) - t * 0.5), c + Vector3(0.03, h * 0.5, sy * (w * 0.5 + t * 0.5) + t * 0.5), dark)
	DressSigns.put(ctx, "p_sempre", c + Vector3(-0.02, -h * 0.5 - t - 0.09, 0), Vector3(1, 0, 0), 0.3)
	# a picture light over the frame: small, warm, no shadow
	var lamp := OmniLight3D.new()
	lamp.name = "EasterPictureLight"
	lamp.light_color = Color(1.0, 0.86, 0.66)
	lamp.light_energy = 0.45
	lamp.omni_range = 2.6
	lamp.shadow_enabled = false
	lamp.light_specular = 0.0      # no white spot on the varnish
	lamp.position = c + Vector3(0.3, h * 0.5 + 0.55, 0)
	ctx.root.add_child(lamp)
	wood.box_mm(c + Vector3(0.0, h * 0.5 + t + 0.04, -0.3), c + Vector3(0.16, h * 0.5 + t + 0.09, 0.3), Color(0.5, 0.4, 0.2))
	_log("portrait", c)

static func _banner(ctx: DressCtx) -> void:
	## The same picture printed on cloth, five metres wide, hung flat on a front over the square: bleached, stained,
	## sagging between its ropes, one corner torn away. Flat on the wall and over head height: it hides nobody.
	var tex := ctx.tex("res://assets/textures/dress/easter_friends_banner.jpg")
	if tex == null:
		return
	var bw := 5.0
	var bh := bw * tex.get_height() / float(tex.get_width())
	for place: String in ["PRAÇA DA FONTE", "LARGO DO MERCADO", "RUA DO MERCADO"]:
		var area := _place(ctx, place)
		for w in ctx.walls:
			var u := float(w["width"]) * 0.5
			if float(w["width"]) < bw + 1.0:
				continue
			# not behind a tree: the crown would hang in front of it
			var clear := true
			for p in ctx.props:
				if p["model"] == "tree" and Vector2((p["min"] as Vector3).x - ctx.wall_point(w, u, 0.0, 5.0).x, (p["min"] as Vector3).z - ctx.wall_point(w, u, 0.0, 5.0).z).length() < 9.0:
					clear = false
			if not clear:
				continue
			var g := ctx.wall_ground(w, u)
			if g == INF or float(w["height"]) < g + 2.5 + bh + 0.2:
				continue
			var front := ctx.wall_point(w, u, g + 0.5, 0.5)
			var mid := ctx.wall_point(w, u, g + 2.5 + bh * 0.5, 0.0)
			if not area.has_point(front) or not ctx.is_open(front) or ctx.near_story(mid, 3.2):
				continue
			var n: Vector3 = w["normal"]
			var r: Vector3 = w["right"]
			# as high as the front allows, so its foot clears the doorway
			var foot := clampf(float(w["height"]) - g - bh - 0.7, 2.5, 3.9)
			mid = ctx.wall_point(w, u, g + foot + bh * 0.5, 0.0)
			# nothing of ours grows in front of the cloth
			var lo := mid - r * (bw * 0.5 + 0.5) - Vector3(0, bh * 0.5 + 0.8, 0) - n * 0.3
			var hi := mid + r * (bw * 0.5 + 0.5) + Vector3(0, bh * 0.5 + 0.9, 0) + n * 1.5
			var keep_out := AABB(Vector3(minf(lo.x, hi.x), lo.y, minf(lo.z, hi.z)), Vector3(absf(hi.x - lo.x), hi.y - lo.y, absf(hi.z - lo.z)))
			for key: String in ctx._bufs:
				if key.begins_with("fol_") or key.begins_with("bark"):
					((ctx._bufs[key] as Dictionary)["buf"] as DressMesh).cut(keep_out)
			var m := StandardMaterial3D.new()
			m.albedo_texture = tex
			m.vertex_color_use_as_albedo = true
			m.roughness = 0.95
			m.cull_mode = BaseMaterial3D.CULL_DISABLED
			var cloth := ctx.buf("easter_banner", m, mid, 150.0, false)
			var rng := ctx.rng_for("easter_banner")
			var nx := 20
			var ny := 10
			var fray: Array[Vector3] = []
			for k in (nx + 1) * (ny + 1):
				fray.append(r * rng.randf_range(-0.035, 0.035) + Vector3.UP * rng.randf_range(-0.035, 0.035))
			var at := func(i: int, j: int) -> Vector3:
				var fu := float(i) / nx
				var fv := float(j) / ny
				var sag := (0.2 + 0.2 * fv) * sin(PI * fu)                      # hung by its top corners: the top edge is a curve
				var fold := 0.03 * cos(fu * TAU * 5.0)                           # it was folded in five before it was hung
				var bulge := 0.2 + 0.12 * sin(PI * fu) * sin(PI * fv) + fold + 0.02 * sin(fu * 19.0 + fv * 3.0)
				var p := mid + r * (fu - 0.5) * bw * (1.0 - 0.03 * sin(PI * fv)) + Vector3.UP * ((fv - 0.5) * bh - sag) + n * bulge
				if i == 0 or i == nx or j == 0:
					p += fray[j * (nx + 1) + i]                                   # frayed edges
				return p
			var torn := func(i: int, j: int) -> bool:
				var fu := (i + 0.5) / nx
				var fv := (j + 0.5) / ny
				return fu > 0.72 and fv < 0.42 and (fu - 0.72) / 0.28 + (0.42 - fv) / 0.42 > 0.95
			var streaks: Array[float] = []
			for i in nx:
				streaks.append(rng.randf_range(0.25, 0.9) if rng.randf() < 0.45 else 0.0)   # how far down each stain ran
			for j in ny:
				for i in nx:
					if torn.call(i, j):
						continue                                                 # the corner the wind took
					var fv := (j + 0.5) / ny
					var col := Color.WHITE
					if i % 4 == 0:
						col = col * 0.9                                          # the fold lines, grimed
					if 1.0 - fv < streaks[i]:
						col = col.lerp(Color(0.74, 0.66, 0.52), 0.3 * (1.0 - (1.0 - fv) / streaks[i]) + 0.08)   # rain off the eaves
					var uv := Rect2(float(i) / nx, 1.0 - float(j + 1) / ny, 1.0 / nx, 1.0 / ny)
					cloth.quad(at.call(i, j), at.call(i + 1, j), at.call(i + 1, j + 1), at.call(i, j + 1), col, uv, n)
			var iron := _iron(ctx)
			var hemp := Color(0.62, 0.55, 0.42)   # drawn in the iron bin, which is known to show here
			for side: int in [0, nx]:
				# a rope from each top corner up to an iron ring in the wall
				var corner: Vector3 = at.call(side, ny)
				var ring := mid + r * (bw * 0.5 + 0.45) * (1.0 if side == nx else -1.0) + Vector3(0, bh * 0.5 + 0.45, 0) + n * 0.04
				iron.beam(corner, ring, 0.05, 0.05, hemp)
				iron.box(Transform3D(Basis.IDENTITY, ring), Vector3(0.09, 0.09, 0.09), Color(0.25, 0.2, 0.17))
			# and a lighter line from the lower left corner, still tied
			var low: Vector3 = at.call(0, 0)
			iron.beam(low, mid - r * (bw * 0.5 + 0.4) - Vector3(0, bh * 0.5 + 0.3, 0) + n * 0.04, 0.04, 0.04, hemp)
			for i in range(1, nx, 2):   # eyelets along the top hem
				var e: Vector3 = (at.call(i, ny) as Vector3) + n * 0.012 - Vector3(0, 0.07, 0)
				iron.box(Transform3D(Basis.IDENTITY, e), Vector3(0.045, 0.045, 0.01) if absf(n.z) > 0.5 else Vector3(0.01, 0.045, 0.045), Color(0.2, 0.17, 0.15))
			banner_at = mid
			banner_normal = n
			_log("banner " + place, mid)
			return

# --- the finds ---------------------------------------------------------------------------------------------------------

static func _carnation(ctx: DressCtx) -> void:
	## An old rifle laid on a windowsill with a red carnation in the muzzle, and "25 de Abril, sempre" in chalk by it.
	var area := _place(ctx, "RUA DE TRÁS")
	for w in ctx.walls:
		var n: Vector3 = w["normal"]
		var r: Vector3 = w["right"]
		for o: Dictionary in w["openings"]:
			var rect: Rect2 = o["rect"]
			var u := rect.position.x + rect.size.x * 0.5
			var g := ctx.wall_ground(w, u)
			if g == INF or not str(o["kind"]).contains("window") or rect.size.x < 0.9 or rect.position.y - g < 0.8 or rect.position.y - g > 1.35:
				continue
			var front := ctx.wall_point(w, u, g + 0.5, 0.6)
			if not area.grow(0.5).has_point(front) or not ctx.is_open(front) or not ctx.is_outdoor(front) or ctx.near_story(front, 1.5):
				continue
			var a := ctx.wall_point(w, u - 0.42, rect.position.y + 0.05, 0.07)
			var wood := ctx.buf("wood", ctx.mat_surface("planks_old", 0.55))
			var iron := _iron(ctx)
			wood.beam(a, a + r * 0.34 + Vector3(0, 0.02, 0), 0.05, 0.1, Color(0.34, 0.24, 0.16))                    # butt
			wood.beam(a + r * 0.34 + Vector3(0, 0.02, 0), a + r * 0.78 + Vector3(0, 0.02, 0), 0.04, 0.05, Color(0.34, 0.24, 0.16))
			iron.beam(a + r * 0.3 + Vector3(0, 0.05, 0), a + r * 0.52 + Vector3(0, 0.05, 0), 0.035, 0.04, Color(0.16, 0.16, 0.17))
			iron.beam(a + r * 0.5 + Vector3(0, 0.045, 0), a + r * 1.02 + Vector3(0, 0.045, 0), 0.02, 0.02, Color(0.16, 0.16, 0.17))   # barrel
			var muzzle := a + r * 1.03 + Vector3(0, 0.045, 0)
			var rng := ctx.rng_for("story_carnation")
			var cloth := _cloth(ctx)
			cloth.beam(muzzle, muzzle + r * 0.07 + Vector3(0, 0.03, 0), 0.008, 0.008, Color(0.2, 0.36, 0.16))
			cloth.blob(muzzle + r * 0.09 + Vector3(0, 0.04, 0), Vector3(0.04, 0.035, 0.04), Color(0.72, 0.06, 0.08), rng, 0.35)
			var side := rect.end.x + 0.85
			if not ctx.wall_free(w, Rect2(side - 0.6, rect.position.y + 0.4, 1.2, 0.4), false, 0.05):
				side = rect.position.x - 0.85
			DressSigns.put(ctx, "s_abril", ctx.wall_point(w, side, rect.position.y + 0.6), n, 1.05)
			_log("carnation", muzzle)
			return

static func _rooster(ctx: DressCtx) -> void:
	## A Barcelos rooster, the painted clay one from every kitchen, still on the counter of the café.
	for p in ctx.props:
		if str(p["id"]) != "cafe_balcao":
			continue
		var mn: Vector3 = p["min"]
		var mx: Vector3 = p["max"]
		var rng := ctx.rng_for("story_rooster")
		var c := Vector3((mn.x + mx.x) * 0.5, mn.y, (mn.z + mx.z) * 0.5)
		# the side of the counter that faces the room
		var out := Vector3.ZERO
		for d: Vector3 in [Vector3(1, 0, 0), Vector3(-1, 0, 0), Vector3(0, 0, 1), Vector3(0, 0, -1)]:
			if ctx.is_open(c + d * 0.9 + Vector3(0, 0.5, 0)) and ctx.is_open(c + d * 1.6 + Vector3(0, 0.5, 0)):
				out = d
				break
		if out == Vector3.ZERO:
			return
		var at := Vector3(c.x, mx.y, mn.z + 0.45) + out * 0.1
		var side := Vector3.UP.cross(out)
		var china := _china(ctx)
		var black := Color(0.06, 0.06, 0.07)
		var red := Color(0.74, 0.08, 0.08)
		china.cyl(Transform3D(Basis.IDENTITY, at), 0.06, 0.07, 0.03, 10, Color(0.16, 0.3, 0.6))                     # base
		china.blob(at + Vector3(0, 0.11, 0), Vector3(0.055, 0.075, 0.075), black, rng, 0.05, Basis.looking_at(side, Vector3.UP))       # body
		china.blob(at + side * 0.045 + Vector3(0, 0.2, 0), Vector3(0.03, 0.05, 0.035), black, rng, 0.05)                 # neck and head
		china.blob(at - side * 0.07 + Vector3(0, 0.19, 0), Vector3(0.03, 0.075, 0.05), black, rng, 0.05)                 # tail, held high
		china.blob(at + side * 0.05 + Vector3(0, 0.26, 0), Vector3(0.012, 0.028, 0.03), red, rng, 0.2)                   # comb
		china.blob(at + side * 0.075 + Vector3(0, 0.2, 0), Vector3(0.01, 0.022, 0.012), red, rng, 0.2)                   # wattle
		china.blob(at + side * 0.085 + Vector3(0, 0.225, 0), Vector3(0.016, 0.008, 0.008), Color(0.86, 0.7, 0.1), rng, 0.0)   # beak
		for k in 5:   # the painted hearts and dots
			var col: Color = [red, Color(0.9, 0.76, 0.1), Color(0.2, 0.42, 0.74), Color(0.9, 0.9, 0.86), red][k]
			china.blob(at + out * 0.056 + side * (-0.04 + k * 0.02) + Vector3(0, 0.09 + 0.02 * (k % 2), 0), Vector3(0.008, 0.008, 0.008), col, rng, 0.0)
		for sx: float in [-1.0, 1.0]:
			china.cyl(Transform3D(Basis.IDENTITY, at + out * sx * 0.02 + Vector3(0, 0.03, 0)), 0.006, 0.006, 0.04, 5, Color(0.86, 0.7, 0.1))
		_log("rooster", at)

static func _wall_paper(ctx: DressCtx, sign_name: String, place: String, v: float, h: float, width: float) -> void:
	## One sheet from the atlas on the first free bit of outside wall in the named place, its middle v above the ground.
	var area := _place(ctx, place)
	for w in ctx.walls:
		var u := 1.0
		while u < float(w["width"]) - 1.0:
			var g := ctx.wall_ground(w, u)
			var front := ctx.wall_point(w, u, g + 0.5, 0.5) if g != INF else Vector3.INF
			if g != INF and area.has_point(front) and ctx.is_open(front) and not ctx.near_story(front, 1.0) \
					and ctx.wall_free(w, Rect2(u - width * 0.5 - 0.15, g + v - h * 0.5 - 0.1, width + 0.3, h + 0.2), false, 0.1):
				DressSigns.put(ctx, sign_name, ctx.wall_point(w, u, g + v), w["normal"], width, 0.03)
				_log(sign_name, ctx.wall_point(w, u, g + v))
				return
			u += 0.7

static func _cafe_table(ctx: DressCtx) -> void:
	## A round café table tight in a corner with one chair, one cup, a pair of round glasses and a folded paper:
	## somebody sat here every afternoon. In the corner nobody can get behind it.
	var area := _place(ctx, "CAFÉ")
	if area.size == Vector3.ZERO:
		return
	var y := area.position.y
	for dx: float in [-1.0, 1.0]:
		for dz: float in [-1.0, 1.0]:
			var x := area.position.x + 0.3
			while x < area.end.x:
				var z := area.position.z + 0.3
				while z < area.end.z:
					var c := Vector3(x, y, z)
					z += 0.3
					if absf(ctx.floor_below(c + Vector3(0, 0.3, 0)) - y) > 0.05 or not ctx.clear_radius(c + Vector3(0, 0.4, 0), 0.38):
						continue
					if ctx.is_open(c + Vector3(dx * 0.62, 0.4, 0)) or ctx.is_open(c + Vector3(0, 0.4, dz * 0.62)) or ctx.is_open(c + Vector3(dx * 0.62, 1.5, 0)) or ctx.is_open(c + Vector3(0, 1.5, dz * 0.62)):
						continue   # not a corner of two full walls
					if not ctx.is_open(c - Vector3(dx, 0, dz) * 1.2 + Vector3(0, 0.4, 0)):
						continue
					_table(ctx, c, Vector3(-dx, 0, -dz).normalized())
					return
				x += 0.3

static func _table(ctx: DressCtx, c: Vector3, room: Vector3) -> void:
	var iron := _iron(ctx)
	var china := _china(ctx)
	var rng := ctx.rng_for("story_table")
	var dark := Color(0.12, 0.12, 0.12)
	iron.cyl(Transform3D(Basis.IDENTITY, c), 0.2, 0.03, 0.04, 10, dark)
	iron.cyl(Transform3D(Basis.IDENTITY, c), 0.025, 0.025, 0.7, 6, dark, false)
	china.cyl(Transform3D(Basis.IDENTITY, c + Vector3(0, 0.7, 0)), 0.3, 0.3, 0.03, 14, Color(0.8, 0.79, 0.75))       # marble top
	var top := c + Vector3(0, 0.73, 0)
	var side := Vector3.UP.cross(room)
	china.cyl(Transform3D(Basis.IDENTITY, top + room * 0.1), 0.06, 0.06, 0.008, 10, Color(0.86, 0.84, 0.8))          # saucer
	china.cyl(Transform3D(Basis.IDENTITY, top + room * 0.1 + Vector3(0, 0.008, 0)), 0.03, 0.036, 0.05, 8, Color(0.86, 0.84, 0.8), false)
	china.cyl(Transform3D(Basis.IDENTITY, top + room * 0.1 + Vector3(0, 0.04, 0)), 0.03, 0.03, 0.004, 8, Color(0.1, 0.07, 0.05))   # the dregs
	ctx.buf("cloth", ctx.mat_surface("cloth", 0.7)).box(Transform3D(Basis(Vector3.UP, 0.4), top - room * 0.08 + side * 0.08 + Vector3(0, 0.008, 0)), Vector3(0.16, 0.014, 0.22), Color(0.74, 0.7, 0.6))   # folded paper
	for sx: float in [-1.0, 1.0]:   # round glasses
		var gc := top - room * 0.02 - side * 0.13 + side * sx * 0.03
		for k in 6:
			var a0 := TAU * float(k) / 6.0
			var a1 := TAU * float(k + 1) / 6.0
			iron.beam(gc + Vector3(cos(a0), 0, sin(a0)) * 0.022 + Vector3(0, 0.004, 0), gc + Vector3(cos(a1), 0, sin(a1)) * 0.022 + Vector3(0, 0.004, 0), 0.004, 0.004, dark)
	# the chair, pushed back a little, its back to the room
	var seat := c + room * 0.5 + Vector3(0, 0.44, 0)
	var wood := ctx.buf("wood", ctx.mat_surface("planks_old", 0.55))
	var bs := Basis.looking_at(room, Vector3.UP)
	wood.box(Transform3D(bs, seat), Vector3(0.38, 0.03, 0.38), Color(0.3, 0.22, 0.16))
	for sx: float in [-1.0, 1.0]:
		for sz: float in [-1.0, 1.0]:
			var leg := seat + side * sx * 0.16 + room * sz * 0.16
			wood.beam(Vector3(leg.x, c.y, leg.z), leg + Vector3(0, 0.44 if sz > 0 else 0.0, 0), 0.03, 0.03, Color(0.26, 0.19, 0.14))
	wood.beam(seat + room * 0.16 - side * 0.17 + Vector3(0, 0.4, 0), seat + room * 0.16 + side * 0.17 + Vector3(0, 0.4, 0), 0.03, 0.09, Color(0.3, 0.22, 0.16))
	_log("cafe_table", c)
