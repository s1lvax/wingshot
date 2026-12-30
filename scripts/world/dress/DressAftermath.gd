extends RefCounted
## A ruined station under a seaside square. All large silhouettes use the simulation's boxes.
## Painted chevrons face the useful side of a run. Ochre is the parking level, teal the metro.
## Colours, light strengths and wear are all in AftermathTune.

const T := preload("res://scripts/world/AftermathTune.gd")
const OCHRE := T.OCHRE
const IVORY := T.IVORY
const TEAL := T.TEAL
const ENAMEL := T.ENAMEL
const RUST := T.RUST
const IRON := T.IRON
const GLASS := T.GLASS
const ASH := T.ASH
const LAMP := T.LAMP
const UP := Vector3.UP
const EAST := Vector3.RIGHT
const SOUTH := Vector3.BACK
const SHEET := DressCtx.DTEX + "aftermath_signs"    # tools/dress/gen_aftermath_signs.py
const PROUD := 0.13                                 # the stone courses of the houses stand out 0.125 m: a board clears them

static var _cells := {}
static var _boards: Array[Array] = []               # every route sign and notice: its middle, normal, width and height

static func build(ctx: DressCtx) -> void:
	_boards.clear()
	var unit := DressMesh.new()
	unit.box(Transform3D.IDENTITY, Vector3.ONE, Color.WHITE)
	var block := unit.commit()
	ctx.mm_kind("limestone", block, ctx.mat_surface("concrete", 0.6))
	ctx.mm_kind("enamel", block, ctx.mat_surface("plaster", 0.74, 0.82, 0.12))
	ctx.mm_kind("oxidized", block, ctx.mat_surface("rust", 0.52, 1.0, 0.3))
	_horizon(ctx)
	_fountain(ctx)
	_parking(ctx)
	_damage(ctx)
	_viaduct(ctx)
	_station(ctx)
	_wayfinding(ctx)
	_weather(ctx)
	_notices(ctx)
	_uncover_signs(ctx)
	_wither(ctx)

static func _panel(ctx: DressCtx, at: Vector3, size: Vector3, col: Color, bs := Basis.IDENTITY) -> void:
	DressYard.block(ctx, "enamel", at, size, col, bs)

## The sheet's index: a piece's place in it, and its size (route words in capital heights, the rest in metres).
static func cells() -> Dictionary:
	if _cells.is_empty():
		_cells = JSON.parse_string(FileAccess.get_file_as_string(SHEET + ".json"))
	return _cells

## How high the capitals of a word can be on a board: clear of its two strips and of its ends.
static func capital(word: String, width: float, height: float) -> float:
	var size: Array = cells()[word].size
	return minf((height - 0.12) / size[1], (width - 0.4) / size[0])

# A piece of the sheet laid on a surface. The writing, the notices and the ash are one mesh, so one draw for the whole
# map. It is drawn before every effect (FXManager starts at -9), or paint would show through the smoke in front of it.
static func _ink(ctx: DressCtx, piece: String, p: Vector3, normal: Vector3, scale: Vector2, col: Color, roll := 0.0) -> void:
	var mat := ctx.mat_get("ink")
	if mat == null:
		var sheet: StandardMaterial3D = DressSigns._decal_mat(ctx).duplicate()
		sheet.albedo_texture = ctx.tex(SHEET + ".png")
		sheet.render_priority = -10
		mat = ctx.mat_keep("ink", sheet)
	var cell: Dictionary = cells()[piece]
	var bs := DressYard.frame(normal).rotated(normal, roll)
	var x := bs.x * float(cell.size[0]) * scale.x * 0.5
	var y := bs.y * float(cell.size[1]) * scale.y * 0.5
	ctx.buf("ink", mat, Vector3.INF, 0.0, false).quad(p - x - y, p + x - y, p + x + y, p - x + y, col,
		Rect2(cell.uv[0], cell.uv[1], cell.uv[2], cell.uv[3]), normal)

static func _board(ctx: DressCtx, word: String, at: Vector3, n: Vector3, width: float, height: float, col: Color) -> void:
	var frame := DressYard.frame(n)
	_panel(ctx, at + n * PROUD * 0.5, Vector3(width, height, PROUD), col, frame)
	for sign_side: float in [-1, 1]:
		var edge := at + n * PROUD + frame.y * sign_side * (height * 0.5 - 0.045)
		_panel(ctx, edge, Vector3(width - 0.06, 0.025, 0.018), IVORY, frame)
		for side: float in [-1, 1]:
			DressYard.block(ctx, "yard_iron", edge + frame.x * side * (width * 0.5 - 0.08), Vector3.ONE * 0.04, IRON)
	_ink(ctx, word, at + n * (PROUD + 0.006), n, Vector2.ONE * capital(word, width, height), T.LETTERS)
	DressSigns.decal(ctx, DressSigns.D_RUST, at + n * PROUD, n, width, height, 0, T.BOARD_RUST)
	_boards.append([at, n, width, height])

# Weathered bands, broken up in the plane of the surface. The exposed concrete is the original floor.
static func _line(ctx: DressCtx, a: Vector3, b: Vector3, width: float, col: Color) -> void:
	var m := ctx.buf("roadpaint", ctx.mat_surface("plaster", 1.5))
	var rng := ctx.rng_for(str(a))
	var v := (b - a).normalized()
	var side := UP.cross(v) * width * 0.5
	var count := maxi(2, ceili(a.distance_to(b) * 2.5))
	var start := a + UP * 0.013
	for i in count:
		var end := a.lerp(b, (i + 1.0) / count) + UP * 0.013
		var fade := rng.randf_range(T.LINE_FADE.x, T.LINE_FADE.y)
		var inset := side * rng.randf_range(0.62, 1)
		var chip := v * rng.randf_range(0, 0.095) if rng.randf() < 0.25 else Vector3.ZERO
		if rng.randf() > T.LINE_LOST:
			m.facing(start - inset, end - side, end + inset, start + side + chip, col * fade, UP)
		start = end + chip

static func _ivy(ctx: DressCtx, top: Vector3, n: Vector3, width: float, length: float) -> void:
	var m := ctx.buf("cliff_ivy", ctx.mat_get("fol_hang"), top, 82.0, false)
	var rng := ctx.rng_for("hanging" + str(top))
	var right := UP.cross(n)
	for i in ceili(width * 3.2):
		var at := top + right * rng.randf_range(-width, width) * 0.5 + n * rng.randf_range(0.055, 0.17)
		var col := Color("#b1ba76") * rng.randf_range(0.55, 1.0)
		var span := right * rng.randf_range(0.35, 0.78)
		var foot := at - UP * length * rng.randf_range(0.4, 1.0)
		var uv := DressGrowth.cell_rect(DressGrowth.STRAND if i % 3 else DressGrowth.IVY)
		m.quad(foot - span, foot + span, at + span, at - span, col, uv, n, 1, 0)

static func _fountain(ctx: DressCtx) -> void:
	var stone := ctx.buf("pool", ctx.mat_surface("granite", 0.65))
	var trim := ctx.buf("pool_trim", ctx.mat_surface("granite_slab", 1.15))
	var tile := ctx.buf("pool_tile", ctx.mat_surface("azulejo_flower", 1.5))
	var rng := ctx.rng_for("basin")
	var base := Vector3(0, 0, 2)
	var xf := Transform3D(Basis.IDENTITY, base)
	var moss := Color("#8c9a71")
	var water := StandardMaterial3D.new()
	water.albedo_color = Color("#405f50")
	water.normal_enabled = true
	water.normal_texture = ctx.tex(DressCtx.TEX + "water_normal.jpg")
	water.normal_scale = 0.36
	water.roughness = 0.21
	water.metallic = 0.25
	var pool := ctx.buf("basin", water)
	pool.cyl(Transform3D(Basis.IDENTITY, base - UP * 0.27), 3.09, 3.09, 0.19, 64, Color.WHITE)
	# A dark tile lining, then individual coping stones. Four lost stones are low steps into the basin.
	tile.lathe(xf, PackedVector2Array([Vector2(3.13, -0.28), Vector2(3.13, 0.16), Vector2(3.02, 0.19), Vector2(3.02, -0.28)]), 64, Color.WHITE, PackedColorArray(), false)
	for i in 16:
		var block := ctx.boxes[ctx.box_ids.find("rim_%02d" % i)]
		var h := block.end.y
		var ang := -i * TAU / 16.0
		var axis := Basis(UP, ang)
		var p := base + axis.x * 3.65
		var col := ASH.lerp(moss, rng.randf() * 0.62)
		stone.box(Transform3D(axis, p + UP * (h * 0.5 - 0.13)), Vector3(1.02, h + 0.16, 1.38), col)
		var cap := axis.rotated(UP, rng.randf_range(-0.04, 0.04))
		trim.box(Transform3D(cap, p + UP * (h - 0.085)), Vector3(1.15, 0.17, 1.39), IVORY * rng.randf_range(0.77, 1.0))
		tile.box(Transform3D(axis, p + UP * h * 0.57), Vector3(1.06, h * 0.33, 1.34), Color.WHITE)
		if i % 3 == 0:
			DressSigns.decal(ctx, DressSigns.D_CRACK, p + UP * h, UP, 1, 1.2, ang)
		var bank := base + axis.x * 4.31
		DressGrowth.tuft_patch(ctx, bank, 0.25, 0.67, 16, rng, axis, rng.randf_range(0.25, 0.46))
		DressGrowth.tuft_patch(ctx, base + axis.x * 2.83 - UP * 0.11, 0.24, 0.55, 11, rng, axis, 0.43)
		DressGrowth.flat(ctx, base + axis.x * rng.randf_range(1.35, 2.4) - UP * 0.08, 0.8, DressGrowth.MOSS, rng)
	# Fluted limestone pedestal and two scalloped bowls. The top has lost its bronze finial.
	stone.lathe(xf, PackedVector2Array([Vector2(1.06, -0.28), Vector2(1.06, 0.09), Vector2(0.91, 0.19), Vector2(0.92, 0.31), Vector2(0.49, 0.43), Vector2(0.4, 1.02), Vector2(0.72, 1.14), Vector2(0.32, 1.28), Vector2(0.25, 2.3), Vector2(0.12, 2.44)]), 16, ASH)
	for h: float in [1.08, 1.93]:
		var rad := 1.19 if h < 1.5 else 0.72
		var dish := Transform3D(Basis.IDENTITY, base + UP * h)
		trim.lathe(dish, PackedVector2Array([Vector2(0.34, -0.18), Vector2(rad * 0.85, 0.02), Vector2(rad, 0.22), Vector2(rad, 0.3), Vector2(rad - 0.09, 0.3), Vector2(rad * 0.7, 0.11)]), 32, IVORY)
		for k in 20:
			var dir := EAST.rotated(UP, k * TAU / 20)
			stone.beam(dish.origin + dir * 0.25 - UP * 0.18, dish.origin + dir * rad + UP * 0.19, 0.09, 0.1, ASH)
			if k % 5 == 0:
				DressGrowth.tuft(ctx, dish.origin + dir * rad * 0.65 + UP * 0.11, 0.46, 0.58, DressGrowth.WEED, rng)
		_ivy(ctx, dish.origin + SOUTH * rad + UP * 0.31, SOUTH, rad * 0.7, 0.61)
	DressWater.puddle(ctx, Vector3(-3.8, 0, 6.1), 1.6, 0.7, 0.8)
	DressWater.puddle(ctx, Vector3(4.5, 0, -0.9), 0.85, 1.9, 0.78)

static func _parking(ctx: DressCtx) -> void:
	for i in 7:
		var x := 10.1 + i * 2.83
		if x > 20.0 and x < 28.0:
			continue
		_line(ctx, Vector3(x, 3.8, -32), Vector3(x, 3.8, -26.65), 0.12, T.OCHRE_WORN)
	for k in 5:
		var z := -31.3 + k * 2.86
		_line(ctx, Vector3(27.9, 3.8, z), Vector3(32.3, 3.8, z), 0.125, T.OCHRE_WORN)
	for x: float in [13.1, 16.1, 19.1]:
		_line(ctx, Vector3(x, 3.8, -12.64), Vector3(x, 3.8, -16.3), 0.13, T.OCHRE_WORN)
	# Hatched refuge beside the stairwell and a parking stencil that is legible from the overpass.
	for i in 6:
		var z := -16.46 + i * 0.57
		_line(ctx, Vector3(26.4, 3.8, z), Vector3(29.35, 3.8, z - 1.17), 0.13, T.OCHRE_WORN)
	var p := Vector3(20.8, 3.8, -20.72)
	_ink(ctx, "floor P", p + UP * 0.014, UP, Vector2(2.48, 2.48), T.LETTERS * T.LINE_FADE.y)
	for k in 4:
		var dir := EAST.rotated(UP, k * PI / 2)
		_line(ctx, p + (dir - UP.cross(dir)) * 1.49, p + (dir + UP.cross(dir)) * 1.49, 0.11, IVORY)
	for j in ctx.boxes.size():
		var b := ctx.boxes[j]
		var id := ctx.box_ids[j]
		var c := b.get_center()
		if id.begins_with("garage_pier"):
			for h: float in [0.25, 1.68, 2.66]:
				_panel(ctx, Vector3(c.x, h, c.z), Vector3(0.91, 0.23 if h < 2 else 0.43, 0.91), T.OCHRE_WORN if h > 1 else IRON)
			DressYard.sign_at(ctx, 1, Vector3(c.x, 1, c.z + 0.46), SOUTH, 0.78, 0.28)
		elif id.begins_with("parapet"):
			DressYard.block(ctx, "limestone", c + UP * (b.size.y * 0.5 - 0.045), Vector3(b.size.x + 0.035, 0.1, b.size.z + 0.035), ASH)
			var n := -SOUTH if b.size.x > b.size.z else -EAST
			var w := maxf(b.size.x, b.size.z)
			for s: float in [-1, 1]:
				var face := c + n * s * (minf(b.size.x, b.size.z) * 0.5 + 0.012)
				_panel(ctx, face + UP * 0.25, Vector3(w, 0.098, 0.022), T.OCHRE_WORN, DressYard.frame(n * s))
				DressSigns.decal(ctx, DressSigns.D_DRIP, face, n * s, minf(w, 4), b.size.y, 0, Color.WHITE, 0.032)
		elif id.begins_with("garage_") and id.right(2).is_valid_int() and ctx.box_kinds[j] == "floor":
			_line(ctx, Vector3(22.08, b.end.y, c.z + 0.19), Vector3(25.92, b.end.y, c.z + 0.19), 0.055, T.OCHRE_WORN)
	for x: float in [12.4, 21, 28]:
		var at := Vector3(x, 3.15, -18.3)
		DressYard.glow(ctx, at, Vector3(1.42, 0.055, 0.12), T.GARAGE_TUBE)
		DressYard.lamp(ctx, at - UP * 0.43, T.GARAGE_LIGHT, T.GARAGE_REACH, T.GARAGE_ENERGY)
	_board(ctx, "P / 01", Vector3(13.5, 6.25, -33), SOUTH, 4.5, 1.5, ENAMEL)
	_board(ctx, "A / GARAGEM", Vector3(18.9, 3.48, -12), SOUTH, 4.8, 0.78, RUST)

## A stone of eight faces, for those too small or too far to need the thirty-two of blob(). It takes as many random
## numbers as blob() does, so nothing that is built after it moves.
static func _pebble(m: DressMesh, at: Vector3, radii: Vector3, col: Color, rng: RandomNumberGenerator) -> void:
	var p: Array[Vector3] = []
	for v: Vector3 in [EAST, -EAST, UP, -UP, SOUTH, -SOUTH]:
		p.append(at + v * (1.15 + rng.randf_range(-0.25, 0.25)) * radii)
	for i in 8:
		var a := p[i & 1]
		var b := p[2 + (i >> 1 & 1)]
		var c := p[4 + (i >> 2)]
		var shade := rng.randf_range(0.88, 1.08)
		m.tri_facing(a, b, c, Color(col.r * shade, col.g * shade, col.b * shade, col.a), (a + b + c) / 3.0 - at)
	for i in 36:
		rng.randf()

# Fracture the lip from the actual pieces of floor. Each exposed edge has fallen aggregate,
# snapped steel and a different silhouette. Leave the centre of every shaft completely clear.
static func _fracture(ctx: DressCtx, a: Vector3, b: Vector3, inward: Vector3, depth: float) -> void:
	var rng := ctx.rng_for("fracture" + str(a))
	var rock := ctx.buf("aggregate", ctx.mat_surface("rubble", 0.7))
	var bar := ctx.buf("rebar", ctx.mat_surface("rust", 1.1, 0.8, 0.36))
	var length := a.distance_to(b)
	var dir := (b - a).normalized()
	var count := ceili(length * 3)
	for j in count:
		var p := a.lerp(b, (j + rng.randf_range(0.1, 0.9)) / count)
		var dy := rng.randf_range(0.05, 0.16)
		rock.blob(p - inward * 0.075 - UP * depth * 0.36, Vector3(0.23, depth * 0.56 + dy, 0.24), ASH * rng.randf_range(0.65, 1.11), rng)
		var rubble := p - inward * rng.randf_range(0.21, 0.85)
		if absf(ctx.floor_below(rubble + UP * 0.15) - p.y) < 0.025:
			_pebble(rock, rubble, Vector3(dy, dy * 0.65, dy * 1.25), ASH, rng)
			if j % 4 == 0:
				DressSigns.decal(ctx, DressSigns.D_CRACK, rubble - inward * 0.24, UP, 1.23, 1.4, rng.randf() * PI)
			if j % 3 == 0:
				DressGrowth.tuft(ctx, rubble, 0.28, 0.47, DressGrowth.WEED, rng)
		if j % 3 == 1:
			var start := p - UP * maxf(depth * 0.5, 0.07)
			var bend := start + inward * rng.randf_range(0.14, 0.32)
			bar.beam(start - inward * 0.35, bend, 0.026, 0.026, RUST)
			bar.beam(bend, bend - UP * rng.randf_range(0.06, 0.53) + dir * 0.19, 0.025, 0.025, IRON)
		if j % 5 == 3 and depth < 0.2:
			_ivy(ctx, p, inward, 0.8, rng.randf_range(0.75, 1.85))

static func _damage(ctx: DressCtx) -> void:
	for br in ctx.breaches:
		var id: String = br.id
		var lo: Vector3 = br.min
		var hi: Vector3 = br.max
		if id == "o1":
			_broken_wall_end(ctx, Vector3(34.5, 0, hi.z), -SOUTH)
			_broken_wall_end(ctx, Vector3(33.4, 0, lo.z), SOUTH)
			continue
		if id == "o4":
			for x: float in [lo.x, hi.x]:
				_fracture(ctx, Vector3(x, lo.y, lo.z), Vector3(x, lo.y, hi.z), EAST if x > 38 else -EAST, 0.42)
				_fracture(ctx, Vector3(x, hi.y, lo.z), Vector3(x, hi.y, hi.z), EAST if x > 38 else -EAST, 0.12)
			continue
		# Trace the ragged notches as well as the long sides, without dressing internal seams.
		for k in ctx.boxes.size():
			var name := ctx.box_ids[k]
			if not (name.begins_with("a_roof_") or name.begins_with("station_roof_") or name.begins_with("street_")):
				continue
			var b := ctx.boxes[k]
			if absf(b.end.y - hi.y) > 0.1:
				continue
			for n: Vector3 in [EAST, -EAST, SOUTH, -SOUTH]:
				var c := b.get_center() + n * b.size * 0.5
				var along := SOUTH if n.x != 0 else EAST
				var low := maxf(b.position.dot(along), lo.dot(along) - 0.5)
				var high := minf(b.end.dot(along), hi.dot(along) + 0.5)
				var anchor := c * n.abs() + UP * b.end.y
				var mid := anchor + along * (low + high) * 0.5
				if high <= low or mid.x < lo.x - 0.5 or mid.x > hi.x + 0.5 or mid.z < lo.z - 0.5 or mid.z > hi.z + 0.5:
					continue
				if ctx.floor_below(mid + UP * 0.1 + n * 0.05) < mid.y - 1:
					_fracture(ctx, anchor + along * low, anchor + along * high, n, minf(b.size.y, 0.48))
	for z: float in [-26.4, -24.8]:
		_fracture(ctx, Vector3(-0.4, 3.8, z), Vector3(2, 3.8, z), SOUTH if z < -25 else -SOUTH, 0.52)
	_fracture(ctx, Vector3(30, 3.8, -16.5), Vector3(32.9, 3.8, -16.5), SOUTH, 0.5)
	_fracture(ctx, Vector3(30, 0, -1.5), Vector3(34, 0, -1.5), -SOUTH, 0.65)
	var rng := ctx.rng_for("cliff")
	var cliff := ctx.buf("cliff", ctx.mat_surface("stone", 0.25))
	var steel := ctx.buf("viaduct_steel", ctx.mat_surface("rust", 0.48, 0.9, 0.25))
	# Remains of the fallen eastern span, all below the lethal depth.
	for i in 55:
		var p := Vector3(rng.randf_range(29.0, 49.0), rng.randf_range(-20, -14), rng.randf_range(-35, 1))
		cliff.blob(p, Vector3(rng.randf_range(1.7, 4), rng.randf_range(2, 5), 3.8), ASH * rng.randf_range(0.43, 0.88), rng)
	for i in 9:
		var p := Vector3(rng.randf_range(30, 42), rng.randf_range(-14, -10), rng.randf_range(-29, -2))
		cliff.box(Transform3D(Basis.from_euler(Vector3(rng.randf(), rng.randf(), 0.38)), p), Vector3(4, 0.64, 5), ASH)
		steel.beam(p, p + Vector3(4, 2, 1), 0.25, 0.38, IRON)
	for i in 3:
		var a := Vector3(34.85, 4.2 + i * 0.25, -7)
		var b := Vector3(33.83, 6.4 + i * 0.25, -12.8)
		var prev := a
		for j in 18:
			var t := (j + 1.0) / 18
			var q := a.lerp(b, t) - UP * (1.0 + i * 0.39) * 4.0 * t * (1.0 - t)
			steel.beam(prev, q, 0.028, 0.028, IRON)
			prev = q
	_ivy(ctx, Vector3(30, -0.8, -6.5), EAST, 8, 4.5)
	_ivy(ctx, Vector3(32, 3.31, -16.5), SOUTH, 2.2, 3)

static func _broken_wall_end(ctx: DressCtx, edge: Vector3, n: Vector3) -> void:
	# Keep the inside plane clear for the ride. The torn reinforcement curls out to sea.
	var rng := ctx.rng_for(str(edge))
	var rock := ctx.buf("aggregate", ctx.mat_surface("rubble", 0.7))
	var steel := ctx.buf("rebar", ctx.mat_surface("rust", 1.1, 0.8, 0.36))
	for row in 38:
		var c := edge + UP * (9.27 - row * 0.47)
		for side: float in [-1, 1]:
			var p := c + EAST * side * 0.23 + UP * rng.randf_range(-0.15, 0.15)
			rock.blob(p, Vector3(0.26, 0.36, rng.randf_range(0.11, 0.29)), ASH * rng.randf_range(0.56, 1.04), rng)
			if rng.randf() < 0.44:
				var elbow := p + n * rng.randf_range(0.23, 0.54)
				var end := elbow + Vector3(0.18, rng.randf_range(-0.58, 0.24), n.z * 0.13)
				steel.beam(p, elbow, 0.043, 0.043, RUST)
				steel.beam(elbow, end, 0.041, 0.041, IRON)
		if row % 6 == 1:
			DressSigns.decal(ctx, DressSigns.D_CRACK, c - EAST * 0.51 - n * 0.76, -EAST, 1.56, 2.54)
	_ivy(ctx, edge + UP * 9.5, n, 0.7, 2.15)

static func _viaduct(ctx: DressCtx) -> void:
	# Two independent lanes and a broken central reservation.
	for k in 9:
		var x := -37.5 + 4.75 * k
		for z: float in [-28.1, -22.85]:
			_line(ctx, Vector3(x, 3.8, z), Vector3(x + 2.8, 3.8, z), 0.13, IVORY)
	for z: float in [-25.06, -25.42]:
		_line(ctx, Vector3(-38, 3.8, z), Vector3(-4.3, 3.8, z), 0.092, OCHRE)
		_line(ctx, Vector3(2.42, 3.8, z), Vector3(9.8, 3.8, z), 0.092, OCHRE)
	for x: float in [-6, 4]:
		for z: float in [-28, -22.85]:
			DressYard.block(ctx, "limestone", Vector3(x, 3.05, z), Vector3(1.55, 0.42, 3.45), ASH)
	for z: float in [-29.85, -27.3, -23.8, -21.2]:
		DressYard.block(ctx, "oxidized", Vector3(-0.5, 3.12, z), Vector3(19, 0.28, 0.28), IRON)
	for id: String in ["bridge_spine", "bridge_rib"]:
		var divider := ctx.boxes[ctx.box_ids.find(id)]
		for n: Vector3 in [EAST, -EAST]:
			var at := divider.get_center() + n * (divider.size.x * 0.5 + 0.012)
			for j in 3:
				DressYard.sign_at(ctx, 1, at + UP * (j - 1) * 0.34, n, 0.67, 0.35)
		for n: Vector3 in [SOUTH, -SOUTH]:
			var at := divider.get_center() + n * (divider.size.z * 0.5 + 0.012)
			DressSigns.decal(ctx, DressSigns.D_DRIP, at, n, divider.size.x, divider.size.y)
			DressSigns.decal(ctx, DressSigns.D_HOLES, at, n, 0.94, 0.84, 0, Color.WHITE, 0.028)
	_ivy(ctx, Vector3(-7.3, 3.77, -20), SOUTH, 3.8, 1.45)
	_ivy(ctx, Vector3(2.8, 3.8, -20), SOUTH, 3, 1.42)
	_ivy(ctx, Vector3(11.9, 4.9, -12), SOUTH, 3.8, 2.1)
	_ivy(ctx, Vector3(20.8, 4.75, -12), SOUTH, 1.95, 1.53)
	# Paint belongs on a continuous, rideable plane. The second cliff panel rises to the landing.
	for i in ctx.boxes.size():
		if ctx.box_kinds[i] != "wallrun":
			continue
		var b := ctx.boxes[i]
		var east_run := b.position.x > 30
		var n := -EAST if east_run else EAST
		var bs := DressYard.frame(n)
		var center := b.get_center() + n * (b.size.x * 0.5 + 0.02)
		center.y = 4.32 if ctx.box_ids[i] == "wr_3_catch" else 1.86
		var width := b.size.z
		var panels := roundi(width / 1.76)
		var w := width / panels
		# Scars in the formwork and broken coping contrast with the continuous coloured run.
		var face_top := Vector3(center.x, b.end.y, center.z)
		var rng := ctx.rng_for(ctx.box_ids[i])
		for j in panels:
			var at := face_top + bs.x * (j - (panels - 1) * 0.5) * w
			# streaks from under the coping, no two neighbours alike
			var drop := 1.3 + 2.2 * fmod((j + i) * 0.618, 1.0)
			DressSigns.decal(ctx, DressSigns.D_DRIP if j % 3 else DressSigns.D_CRACK, at - UP * drop * 0.5, n, w * 1.2, drop, 0, T.STAIN)
			DressYard.block(ctx, "limestone", at - n * 0.33, Vector3(w - 0.035, rng.randf_range(0.14, 0.42), 0.81), ASH, bs)
			if j % 4 == 0:
				_ivy(ctx, at + UP * 0.12, n, w, minf(3.47, b.end.y - center.y - 1.41))
			if j % 3 == 1:
				for k in 5:
					var root := at - n * 0.29 + bs.x * (k * 0.18 - 0.4)
					ctx.buf("rebar", ctx.mat_surface("rust", 1.1, 0.8, 0.36)).beam(root, root + UP * rng.randf_range(0.4, 1.32) + bs.x * rng.randf_range(-0.2, 0.2), 0.036, 0.036, RUST)
		var shade := RUST if east_run else TEAL
		for j in panels:
			var p := center + bs.x * (j - (panels - 1) * 0.5) * w
			DressYard.block(ctx, "limestone", p, Vector3(w - 0.028, 2.32, 0.057), shade * (0.9 + 0.08 * (j % 3)), bs)
			DressSigns.decal(ctx, DressSigns.D_DRIP, p + UP * 0.18, n, w, 2.15, 0, Color.WHITE, 0.039)
			if j % 2 == 0:
				DressYard.sign_at(ctx, 3, p + n * 0.048, n, 1.46, 0.7, IVORY, PI if east_run else 0.0)
		for y: float in [-1.23, 1.23]:
			_panel(ctx, center + UP * y, Vector3(width, 0.09, 0.06), OCHRE, bs)
		if east_run:
			for z: float in [b.position.z + 0.24, b.end.z - 0.24]:
				var h := Vector3(center.x, center.y, z)
				DressYard.glow(ctx, h + n * 0.05, Vector3(0.064, 2.8, 0.064), LAMP)
				DressYard.sign_at(ctx, 1, h + UP * 1.5 + n * 0.05, n, 0.8, 0.32)

static func _station(ctx: DressCtx) -> void:
	var steel := ctx.buf("metro_rail", ctx.mat_surface("metal", 0.6, 0.75, 0.53))
	var rng := ctx.rng_for("metro")
	# Broken edge of the escalator vault, hung conduits and platform fascia.
	for x: float in [16.4, 26.3, 32.5, 37.2]:
		for offset: float in [0, 0.16, 0.32]:
			var first := 20.7 if x < 18 else 10.1
			var h := -0.23 if offset == 0 else -0.29
			steel.beam(Vector3(x + offset, h, first), Vector3(x + offset, h, 33.9), 0.11, 0.095, IRON)
		for z in range(21, 34, 3):
			steel.beam(Vector3(x - 0.08, -0.36, z), Vector3(x + 0.45, -0.36, z), 0.09, 0.07, RUST)
	for z: float in [21.95, 29.8]:
		DressYard.block(ctx, "limestone", Vector3(26, -0.23, z), Vector3(31.98, 0.46, 0.56), ASH)
		_panel(ctx, Vector3(26, -0.45, z), Vector3(31.98, 0.11, 0.64), ENAMEL)
	for j in 15:
		var z := 12.2 + j * 1.4
		var point := Vector3(31.4, -5.49, z)
		DressSigns.decal(ctx, DressSigns.D_SOOT if j % 2 else DressSigns.D_OIL, point, UP, 2.9, 2.1, rng.randf() * PI)
		var q := Vector3(32.79, -5.46, z)
		ctx.buf("aggregate", ctx.mat_surface("rubble", 0.7)).blob(q, Vector3(0.23, 0.16, 0.35), T.BALLAST, rng)
	DressYard.block(ctx, "limestone", Vector3(10.24, -0.3, 31), Vector3(0.54, 0.58, 6), ASH)
	_board(ctx, "M2 / METRO", Vector3(9.97, -0.28, 31), -EAST, 4.13, 0.73, ENAMEL)
	_board(ctx, "M2 / CENTRO", Vector3(32, -0.94, 27.5), -EAST, 3.24, 0.65, ENAMEL) # between the piers
	for z: float in [26.24, 28.76]:
		steel.beam(Vector3(32, 0, z), Vector3(32, -0.94, z), 0.049, 0.049, IRON)
	# The platform ends in a strip of warning tiles. The rails are sunk into the floor of the track.
	for z in range(11, 34):
		_panel(ctx, Vector3(31.95, -5.49, z + 0.5), Vector3(0.35, 0.027, 0.975), OCHRE)
		for j in 3:
			steel.box(Transform3D(Basis.IDENTITY, Vector3(31.85 + j * 0.1, -5.466, z + 0.5)), Vector3(0.046, 0.015, 0.9), OCHRE)
		for t: float in [0.2, 0.7]:
			DressYard.block(ctx, "oxidized", Vector3(34.6, -5.47, z + t), Vector3(2.4, 0.06, 0.21), IRON)
	for x: float in [33.86, 35.34]:
		DressYard.block(ctx, "yard_iron", Vector3(x, -5.417, 22.5), Vector3(0.09, 0.115, 23), IRON)
	_line(ctx, Vector3(31.48, -5.5, 11), Vector3(31.48, -5.5, 34), 0.16, IVORY)
	# Years of dirt on the platform, in soft drifts away from the foot of the escalator. One sheet each: they cover much
	# of the view, and two on every spot took 0.4 ms on ultra.
	var dirt := ctx.rng_for("platform dirt")
	var drifts: Array[Vector2] = [Vector2(12.6, 21.8), Vector2(15.4, 19.6), Vector2(17.6, 26.4), Vector2(19.2, 22.9), Vector2(20.4, 18.3),
		Vector2(20.9, 31.2), Vector2(22.8, 26.7), Vector2(24.6, 22.2), Vector2(26.6, 19.6), Vector2(26.9, 25.4), Vector2(28.4, 30.4),
		Vector2(29.4, 21.2), Vector2(22.4, 13.6), Vector2(16.2, 14.4)]
	for j in drifts.size():
		DressSigns.decal(ctx, DressSigns.D_OIL if j % 2 else DressSigns.D_MOULD,
			Vector3(drifts[j].x + dirt.randf_range(-0.7, 0.7), -5.5, drifts[j].y + dirt.randf_range(-0.7, 0.7)), UP,
			dirt.randf_range(2.4, 4.8), dirt.randf_range(2.2, 4.2), dirt.randf() * TAU, T.PLATFORM_DIRT)
	for i in ctx.boxes.size():
		var id := ctx.box_ids[i]
		var b := ctx.boxes[i]
		var c := b.get_center()
		if id.begins_with("metro_pier"):
			for h: float in [-5.25, -4.5, -2.35, -0.3]:
				_panel(ctx, Vector3(c.x, h, c.z), Vector3(1.05, 0.34 if h < -3 else 0.57, 1.05), TEAL if h > -5 else IRON)
			for n: Vector3 in [EAST, -EAST, SOUTH, -SOUTH]:
				DressSigns.decal(ctx, DressSigns.D_DAMP, c + n * 0.54 - UP * 1.21, n, 0.95, 2.4)
				DressYard.sign_at(ctx, 1, Vector3(c.x, -4.5, c.z) + n * 0.54, n, 0.96, 0.18)
		elif id.begins_with("ticket_"):
			_booth(ctx, b)
		elif id == "metro_train":
			_train(ctx, b)
		elif id.begins_with("escalator_") and not id.contains("rail"):
			# Striated moving treads and worn safety nosings.
			for z: float in [29.43, 32.57]:
				_panel(ctx, Vector3(c.x + 0.19, b.end.y + 0.009, z), Vector3(0.078, 0.023, 2.79), T.OCHRE_WORN)
				for s: float in [-1, 1]:
					_panel(ctx, Vector3(c.x, b.end.y + 0.016, z + s * 1.3), Vector3(0.48, 0.016, 0.083), T.OCHRE_WORN)
			_debris(ctx, Vector3(b.position.x, b.end.y, 31), ctx.rng_for("debris " + id))
	for x: float in [12.4, 20.7, 29.8]:
		for z: float in [13, 20.8, 27, 32]:
			var p := Vector3(x, -0.15, z)
			if (x < 14 and z < 22) or (x > 19 and z < 18):
				continue
			_strip(ctx, p, x > 29 or z > 30, rng)
	for p: Vector3 in [Vector3(24.4, -0.16, 13.2), Vector3(39.8, -0.16, 21), Vector3(14.5, -0.16, 12)]:
		_strip(ctx, p, true, rng)
	for z: float in [10.26, 33.74]:
		_panel(ctx, Vector3(18.4, -4.6, z), Vector3(16.8, 0.25, 0.08), TEAL)
		var ends: Array[float] = [10.0, 26.8] # of the upper band, which breaks off either side of the route sign on this wall
		for s: Dictionary in ctx.dress.get("signs", []):
			if s.pos.y < 0 and absf(s.pos.z - z) < 0.5:
				ends = [10.0, s.pos.x - s.w * 0.5 - 0.2, s.pos.x + s.w * 0.5 + 0.2, 26.8]
		for j in range(0, ends.size(), 2):
			_panel(ctx, Vector3((ends[j] + ends[j + 1]) * 0.5, -2.25, z), Vector3(ends[j + 1] - ends[j], 0.25, 0.08), TEAL)
		for y: float in [-0.5, -0.65, -0.84]:
			steel.beam(Vector3(10, y, z), Vector3(26.5, y, z), 0.11, 0.11, IRON)
	for z: float in [22, 24.5, 27, 29.5, 32.0]:
		var p := Vector3(10.4, -4.3, z)
		DressWater.puddle(ctx, p - UP * 1.2 + EAST * 1.2, 1.4, 1.1, 0.68)
	# Service, the station exit and the cold light under the midday breaches.
	for p: Vector3 in T.FILL_ENERGY:
		DressYard.lamp(ctx, p, T.FILL_LIGHT, T.FILL_REACH, T.FILL_ENERGY[p])

# What came down off the vault, on one tread of the escalator: broken stone against the riser, steel in front of it.
# `at` is the middle of the riser's foot. Every piece lies flat on the tread and has a strip of it to itself. None of it
# is solid, so it stays low and within 0.75 m of where its heap begins: a metre down the middle of each flight is clear.
static func _debris(ctx: DressCtx, at: Vector3, rng: RandomNumberGenerator) -> void:
	var stone := ctx.buf("fault", ctx.mat_surface("concrete", 0.34))
	var steel := ctx.buf("metro_rail", ctx.mat_surface("metal", 0.6, 0.75, 0.53))
	for s: float in [-1, 1]:
		for heap: Array in [[0.33, 1.0, 0.78], [2.81, -1.0, 0.46]]:       # by the rail, by the wall: where, which way, how often
			if rng.randf() > heap[2]:
				continue
			var z := 0.0
			var reach := rng.randf_range(0.25, 0.6)
			while z < reach:
				var half := Vector3(rng.randf_range(0.07, 0.125), 0, rng.randf_range(0.06, minf(0.2, (0.75 - z) * 0.5)))
				var foot := at + Vector3(0.012 + half.x, 0, s * (heap[0] + heap[1] * (z + half.z)))
				_chunk(stone, foot, Vector3(half.x, rng.randf_range(0.6, 1.25) * minf(half.x, half.z), half.z), T.DEBRIS * rng.randf_range(0.72, 1.08), rng)
				z += half.z * 2.0 + rng.randf_range(0.004, 0.06)
			if rng.randf() < 0.42:
				# a length of handrail or of bar, along the front of the tread
				var long := rng.randf_range(0.3, 0.75)
				var thick := Vector2(0.075, 0.05) if long > 0.62 else Vector2(0.026, 0.026)
				var p := at + Vector3(0.33, thick.y * 0.5, s * (heap[0] + heap[1] * long * 0.5))
				steel.box(Transform3D(Basis(UP, rng.randf_range(-0.06, 0.06)), p), Vector3(thick.x, thick.y, long), T.DEBRIS_STEEL if long > 0.62 else T.DEBRIS_RUST)
			DressSigns.decal(ctx, DressSigns.D_DAMP, at + Vector3(0.2, 0, s * (heap[0] + heap[1] * reach * 0.5)), UP, 0.4, reach + 0.3, 0, T.STAIN, 0.004)

# A broken piece of slab: flat below, so that it lies, and leaning to one side above. half.y is its height.
static func _chunk(m: DressMesh, foot: Vector3, half: Vector3, col: Color, rng: RandomNumberGenerator) -> void:
	var turn := rng.randf() * TAU
	var lean := Vector2.from_angle(rng.randf() * TAU) * rng.randf_range(0.1, 0.4)
	var small := rng.randf_range(0.62, 0.9)
	var low: Array[Vector3] = []
	var high: Array[Vector3] = []
	for k in 5:
		var p := Vector2.from_angle(turn + (k + rng.randf_range(-0.27, 0.27)) * TAU / 5.0) * rng.randf_range(0.86, 1.0)
		low.append(foot + Vector3(p.x * half.x, 0, p.y * half.z))
		high.append(foot + Vector3(p.x * half.x * small, half.y * (1.0 + lean.dot(p)), p.y * half.z * small))
	for k in 5:
		var j := (k + 1) % 5
		m.facing(low[k], low[j], high[j], high[k], col * rng.randf_range(0.7, 0.95), (low[k] + low[j]) * 0.5 - foot)
	for k in range(1, 4):
		m.tri_facing(high[0], high[k], high[k + 1], col, UP)

static func _strip(ctx: DressCtx, p: Vector3, damaged: bool, rng: RandomNumberGenerator) -> void:
	DressYard.block(ctx, "yard_iron", p, Vector3(0.4, 0.24, 2.88), IRON)
	var energy: float = T.TUBE_ENERGY[Vector2(p.x, p.z)]
	for x: float in [-0.1, 0.1]:
		var flicker := rng.randf_range(0.65, 1.72) if damaged and x > 0 else 0.0
		var phase := rng.randf()
		var at := p + Vector3(x, -0.121, 0)
		var size := Vector3(0.097, 0.069, 2.62)
		if energy > 0.0:
			DressYard.glow(ctx, at, size, T.TUBE_GLASS, Basis.IDENTITY, flicker, phase)
		else:
			_panel(ctx, at, size, T.TUBE_GLASS_DEAD)
	if energy > 0.0:
		DressYard.lamp(ctx, p - UP * 0.53, T.TUBE_LIGHT, T.TUBE_REACH, energy)

static func _booth(ctx: DressCtx, b: AABB) -> void:
	var c := b.get_center()
	_panel(ctx, c, b.size + Vector3(0.025, 0.02, 0.025), TEAL)
	_panel(ctx, c + UP * 0.29, Vector3(b.size.x + 0.045, 1.04, b.size.z + 0.045), GLASS)
	_panel(ctx, c - UP * 0.24, Vector3(b.size.x + 0.18, 0.09, b.size.z + 0.18), IVORY)
	_panel(ctx, c + UP * 1.36, Vector3(b.size.x + 0.19, 0.13, b.size.z + 0.19), IRON)
	for n: Vector3 in [EAST, -EAST, SOUTH, -SOUTH]:
		var bs := DressYard.frame(n)
		var p := c + n * (b.size * 0.5 + Vector3.ONE * 0.03)
		var width := b.size.dot(bs.x.abs())
		for j in 5:
			_panel(ctx, p + bs.x * (j - 2) * (width - 0.07) * 0.25 + UP * 0.3, Vector3(0.047, 1.1, 0.065), IVORY, bs)
		DressSigns.decal(ctx, DressSigns.D_SOOT, p - UP * 0.82, n, width, 1.08)
		if width > 2.3:
			_board(ctx, "BILHETES", p + UP * 1.08, n, width - 0.1, 0.48, ENAMEL)

# Burnt out and stripped: a thin steel shell just inside the simulation's box, buckled and stained by the heat, with a
# black void behind everything the fire opened. The box is solid, so no hole may look like a way in or a line of fire.
static func _train(ctx: DressCtx, b: AABB) -> void:
	const WIDE := 1.585     # half the width of the shell
	const LONG := 6.97      # half its length
	const EAVES := -2.5
	const SILL := -3.96     # the waist: corrugated below, plain steel above
	const FOOT := -5.06
	const ACROSS: Array[float] = [-WIDE, -1.45, -1.28, -0.95, -0.62, -0.34, -0.06, 0.06, 0.34, 0.62, 0.95, 1.28, 1.45, WIDE]
	const SKIRT: Array[float] = [FOOT, -4.82, -4.6, -4.38, -4.17, SILL]
	const BAY := 1.345
	var c := b.get_center()
	# burnt steel is dull: with the usual sheen its long sides shone like the sky when seen edge on
	var dull := ctx.mat_surface("corrugated", 0.83, 1.2)
	var dull_rust := ctx.mat_surface("rust", 0.8, 1.2)
	dull.metallic_specular = 0.08
	dull_rust.metallic_specular = 0.08
	var steel := ctx.buf("train_trim", dull)
	var rust := ctx.buf("train", dull_rust)
	var fire := FastNoiseLite.new()
	fire.seed = 204
	fire.frequency = 0.42
	# what the fire left at a point of the shell: pale where it burnt longest, rust in patches, soot towards the roof and
	# at the seat of the fire, the north end on the platform side
	var burnt := func(p: Vector3, metal: Color, pale: Color, patch: Color) -> Color:
		var heat := fire.get_noise_3dv(p) * 2.0
		var rot := fire.get_noise_3dv(p * 2.6 + UP * 90.0) * 2.4
		return metal.lerp(pale, clampf(heat - 0.25, 0.0, 0.6)).lerp(patch, clampf(rot + 0.3, 0.0, 0.85)) \
			.lerp(T.TRAIN_SOOT, clampf(0.3 + smoothstep(-3.6, -2.7, p.y) * 0.3 + smoothstep(1.0, 4.5, maxf(c.x - p.x, 0.0) / WIDE * (c.z - p.z)) * 0.5 - heat * 0.8, 0.0, 0.92))
	var on_steel := func(p: Vector3) -> Color: return burnt.call(p, T.TRAIN_STEEL, T.TRAIN_ASH, T.TRAIN_PATCH)
	var on_rust := func(p: Vector3) -> Color: return burnt.call(p, T.TRAIN_RUST, T.TRAIN_RUST, T.TRAIN_RUST * 0.55)
	var on_roof := func(p: Vector3) -> Color: return burnt.call(p, T.TRAIN_ROOF, T.TRAIN_STEEL, T.TRAIN_PATCH)
	var dent := func(p: Vector3) -> float: return 0.022 * (fire.get_noise_3dv(p * 2.3) - 0.25)
	# the roof beam gave way over the hottest bays
	var sag := func(u: float) -> float: return -0.05 * (1.0 - smoothstep(0.0, 3.4, absf(u + 0.9)))
	var crown := func(u: float) -> float: return EAVES + 0.34 * pow(maxf(0.0, 1.0 - u * u / (WIDE * WIDE)), 0.25)
	var top := func(u: float, v: float) -> Vector3:
		var p := Vector3(c.x + v, (crown.call(v) as float) + sag.call(u), c.z + u)
		var free := clampf(minf(LONG - absf(u), WIDE - absf(v)) * 3.0, 0.0, 1.0)
		return p + Vector3(fire.get_noise_3dv(p * 5.0) * 0.16, dent.call(p), fire.get_noise_3dv(p * 5.0 + UP * 40.0) * 0.3) * free
	var stations: Array[float] = []
	for j in 21:
		stations.append((j - 10) * LONG / 10.0)

	# the dark inside: a core, and leaves from it to the shell so that no hole looks through to another
	rust.box(Transform3D(Basis.IDENTITY, Vector3(c.x, -3.715, c.z)), Vector3(2.32, 2.27, 13.1), T.TRAIN_VOID)
	for side: float in [-1, 1]:
		for y: float in [-4.86, -2.57]:
			rust.facing(Vector3(c.x - 1.54, y, c.z - 6.92), Vector3(c.x + 1.54, y, c.z - 6.92), Vector3(c.x + 1.54, y, c.z + 6.92),
				Vector3(c.x - 1.54, y, c.z + 6.92), T.TRAIN_VOID, UP * side)
		for e: float in [-1, 1]:
			for turn: float in [-1, 1]:
				var core := Vector3(c.x + side * 1.16, -4.86, c.z + e * 6.55)
				var shell := Vector3(c.x + side * 1.54, -4.86, c.z + e * 6.92)
				rust.facing(core, shell, shell + UP * 2.29, core + UP * 2.29, T.TRAIN_VOID, Vector3(side, 0, -e) * turn)
	var along: Array[float] = [-LONG]
	for j in 10:
		for e: float in [0.0, 0.0875, 0.38, 0.6725, 0.965, 1.2575]:
			along.append((j - 5) * BAY + e)
	along.append_array([5 * BAY, LONG])

	for s: float in [-1, 1]:
		var n := EAST * s
		var torn := 0.5 * BAY if s < 0 else -1.5 * BAY      # the bay whose panel was cut away under the window
		var skin := func(u: float, v: float) -> Vector3:
			var p := Vector3(c.x + s * WIDE, v, c.z + u)
			var free := clampf(minf(minf(EAVES - v, v - FOOT), LONG - absf(u)) * 6.0, 0.0, 1.0)
			return p + n * (dent.call(p) as float) * free + UP * (sag.call(u) as float) * smoothstep(SILL, EAVES, v)
		var doorway := func(u: float, v: float) -> bool: return absf(u) > 2.7775 and absf(u) < 5.2925 and v > -4.82 and v < -2.74
		_plate(steel, along, SKIRT, n, skin, on_steel, func(u: float, v: float) -> bool:
			return doorway.call(u, v) or (v > -4.82 and absf(u - torn) < 0.585))
		_plate(rust, along, [SILL, -3.02, -2.74, EAVES], n, skin, on_rust, func(u: float, v: float) -> bool:
			return doorway.call(u, v) or (v < -3.02 and absf(fposmod(u, BAY) - BAY * 0.5) < 0.585))
		for k in 2:
			var at := Vector3(c.x + s * 1.5, -4.84, c.z + torn + (k - 0.5) * 0.5)
			rust.beam(at, at + Vector3(0, 0.92, 0.06 * (k * 2 - 1)), 0.05, 0.05, T.TRAIN_RUST)
		# the cut panel, peeled down over the skirt
		for turn: float in [-1, 1]:
			_plate(steel, [-0.56, -0.2, 0.2, 0.56], [0.0, 0.3, 0.65, 1.0], n * turn, func(u: float, v: float) -> Vector3:
				return Vector3(c.x + s * (1.6 + 0.09 * sin(v * 2.6) + 0.02 * u), -4.8 + 0.07 * sin(v * 5.0) - 0.42 * v * (1.0 + 0.3 * u), c.z + torn + u * (1.0 - 0.12 * v)),
				func(_p: Vector3) -> Color: return T.TRAIN_ROOF * 0.55)
		# sliding doors, stuck where they were when the power went
		for k in 4:
			var mid: float = [-4.664, -3.406, 3.406, 4.664][k] + (k % 2 * 2 - 1) * ([0.05, 0.07, 0.02, 0.06] if s < 0 else [0.03, 0.02, 0.08, 0.04])[k]
			var tilt := 0.03 if k == (3 if s < 0 else 0) else 0.0
			_plate(rust, [-0.629, -0.4, 0.0, 0.4, 0.629], [-4.84, -4.4, SILL, -3.02, -2.72], n, func(u: float, v: float) -> Vector3:
				return Vector3(c.x + s * 1.515, v - u * tilt, c.z + mid + u + (v + 3.8) * tilt), on_rust,
				func(u: float, v: float) -> bool: return absf(u) < 0.4 and v > SILL and v < -3.02, 0.03)
		# what is left of the glass, a rail and the seat frames in the dark behind it
		for j in 10:
			var u := (j - 4.5) * BAY
			if absf(u) > 2.7775 and absf(u) < 5.2925:
				continue
			_shards(steel, Vector3(c.x + s * 1.555, SILL, c.z + u - 0.58), Vector3(c.x + s * 1.555, SILL, c.z + u + 0.58), n, fire, j + s * 20.0)
			var seat := Vector3(c.x + s * 1.3, -4.06, c.z + u)
			rust.beam(seat - SOUTH * 0.4, seat + SOUTH * 0.4 + UP * 0.02, 0.05, 0.5, T.TRAIN_RUST * 0.45)
		rust.beam(Vector3(c.x + s * 1.3, -3.2, c.z - 6.5), Vector3(c.x + s * 1.3, -3.2, c.z + 6.5), 0.035, 0.035, T.TRAIN_RUST * 0.5)
		# running gear: the wheels stand on the floor of the track
		for z: float in [-5.4, -3.95, 3.95, 5.4]:
			rust.cyl(Transform3D(Basis(SOUTH, -s * PI * 0.5), Vector3(c.x + s * 1.2, -5.19, c.z + z)), 0.31, 0.31, 0.14, 16, T.TRAIN_ROOF)
		for z: float in [-4.675, 4.675]:
			rust.box(Transform3D(Basis.IDENTITY, Vector3(c.x + s * 1.44, -5.19, c.z + z)), Vector3(0.12, 0.16, 2.3), T.TRAIN_ROOF)

		# the end: windscreen and route box are holes, the lamps are dead
		var face := SOUTH * s
		var cab := func(u: float, v: float) -> Vector3:
			var p := Vector3(c.x + u, minf(v, crown.call(u)), c.z + s * LONG)
			return p + face * (dent.call(p) as float) * clampf(minf(minf(EAVES - v, v - FOOT), WIDE - absf(u)) * 6.0, 0.0, 1.0)
		_plate(steel, ACROSS, SKIRT, face, cab, on_steel)
		_plate(rust, ACROSS, [SILL, -3.02, -2.86, -2.62, -2.1], face, cab, on_rust, func(u: float, v: float) -> bool:
			return (absf(u) > 0.06 and absf(u) < 1.28 and v < -3.02) or (absf(u) < 0.62 and v > -2.86 and v < -2.62))
		# under the edge of the roof, or a player on top would look in through a burnt hole and out at the eaves
		var black := func(_p: Vector3) -> Color: return T.TRAIN_VOID
		_plate(rust, stations, [0.0, 1.0], -n, func(u: float, v: float) -> Vector3:
			return (top.call(u, s * 1.28) as Vector3).lerp(Vector3(c.x + s * 1.54, -2.57, c.z + clampf(u, -6.92, 6.92)), v), black)
		_plate(rust, ACROSS.slice(2, 12), [0.0, 1.0], -face, func(u: float, v: float) -> Vector3:
			return (top.call(s * 0.9 * LONG, u) as Vector3).lerp(Vector3(c.x + u * 1.54 / 1.28, -2.57, c.z + s * 6.92), v), black)
		rust.box(Transform3D(Basis(EAST, 0.12 * s), Vector3(c.x, -2.74, c.z + s * 6.87)), Vector3(1.2, 0.2, 0.02), T.TRAIN_ROOF * 0.6)
		rust.box(Transform3D(Basis.IDENTITY, Vector3(c.x, -5.0, c.z + s * 7.02)), Vector3(2.9, 0.13, 0.07), T.TRAIN_ROOF)
		for dx: float in [-1, 1]:
			steel.cyl(Transform3D(Basis(EAST, s * PI * 0.5), Vector3(c.x + dx * 1.02, -4.3, c.z + s * 6.98)), 0.14, 0.12, 0.05, 12, T.TRAIN_ROOF, true, false, T.TRAIN_LAMP_DEAD)
			_shards(steel, Vector3(c.x + dx * 0.67 - 0.6, SILL, c.z + s * 6.94), Vector3(c.x + dx * 0.67 + 0.6, SILL, c.z + s * 6.94), face, fire, dx + s * 40.0)

	# the roof: burnt through between the bows
	_plate(steel, stations, ACROSS, UP, top, on_roof, func(u: float, v: float) -> bool: return absf(v) < 1.28 and absf(u) < 5.8 and fire.get_noise_2d(u * 1.5 + 40.0, v * 1.5) > 0.24)
	for j in range(1, 14):
		rust.box(Transform3D(Basis.IDENTITY, Vector3(c.x, -2.36, c.z + (j - 7) * LONG / 7.0)), Vector3(2.4, 0.05, 0.05), T.TRAIN_ROOF)
	rust.box(Transform3D(Basis.IDENTITY, Vector3(c.x, -5.11, c.z)), Vector3(2.26, 0.4, 13.2), T.TRAIN_SOOT)

	# smoke that poured out along the platform and stayed on the ceiling, streaks that ran since
	var rng := ctx.rng_for("derailment")
	for s: float in [-1, 1]:
		for j in 10:
			var p := Vector3(c.x + s * 1.602, -2.78, c.z + (j - 4.5) * BAY)
			DressSigns.decal(ctx, DressSigns.D_SOOT, p, EAST * s, 1.5, 0.54, 0, Color(0.3, 0.27, 0.25, rng.randf_range(0.5, 0.95)), 0)
			if j in [3, 4, 6, 9]:
				DressSigns.decal(ctx, DressSigns.D_MOULD, p + Vector3(0, -1.74, rng.randf_range(-0.3, 0.3)), EAST * s,
					rng.randf_range(1.3, 2.1), rng.randf_range(0.8, 1.1), PI * (j % 2), Color(1.0, 0.72, 0.55), 0)
	for j in 8:
		DressSigns.decal(ctx, DressSigns.D_OIL, Vector3(32.6 + rng.randf() * 1.4, 0, 16.4 + j * 1.9), -UP, rng.randf_range(3.6, 5.0), rng.randf_range(3.4, 4.4),
			rng.randf() * TAU, Color(0.35, 0.32, 0.3, 0.85))
	DressWater.puddle(ctx, Vector3(31.9, -5.5, 15.1), 0.91, 1.8, 0.83)

# Jagged remains of a pane along the sill from a to b, higher towards the corners.
static func _shards(m: DressMesh, a: Vector3, b: Vector3, out: Vector3, fire: FastNoiseLite, tag: float) -> void:
	for k in 7:
		var t := (k + 0.5) / 7.0
		var h := fire.get_noise_2d(tag * 13.0, k * 9.0) + 0.5
		var foot := a.lerp(b, t)
		var tip := foot + UP * (0.02 + 0.17 * h * pow(absf(t - 0.5) * 2.0, 1.5)) + (b - a) * (h - 0.5) * 0.12
		m.tri_facing(foot - (b - a) * 0.0714, foot + (b - a) * 0.0714, tip, T.TRAIN_SHARD * (0.6 + h * 0.5), out)

# A sheet of burnt steel: the points `at(u, v)`, each stained by `tint(point)`, without the cells for which `gone(u, v)`
# holds at their middle. Every cut edge is turned in by `lip` metres, which gives the sheet its thickness.
static func _plate(m: DressMesh, us: Array[float], vs: Array[float], out: Vector3, at: Callable, tint: Callable, gone := Callable(), lip := 0.04) -> void:
	var nu := us.size()
	var nv := vs.size()
	var p := PackedVector3Array()
	var col := PackedColorArray()
	for u in us:
		for v in vs:
			var q: Vector3 = at.call(u, v)
			p.append(q)
			col.append(tint.call(q))
	var n := PackedVector3Array()
	for i in nu:
		for j in nv:
			var k := (p[mini(i + 1, nu - 1) * nv + j] - p[maxi(i - 1, 0) * nv + j]).cross(p[i * nv + mini(j + 1, nv - 1)] - p[i * nv + maxi(j - 1, 0)]).normalized()
			n.append(k if k.dot(out) > 0.0 else -k)
	var open := func(i: int, j: int) -> bool:
		return gone.is_valid() and gone.call((us[i] + us[i + 1]) * 0.5, (vs[j] + vs[j + 1]) * 0.5)
	for i in nu - 1:
		for j in nv - 1:
			var q: Array[int] = [i * nv + j, (i + 1) * nv + j, (i + 1) * nv + j + 1, i * nv + j + 1]
			if not open.call(i, j):
				m._tri_n(p[q[0]], p[q[1]], p[q[2]], n[q[0]], n[q[1]], n[q[2]], col[q[0]], col[q[1]], col[q[2]])
				m._tri_n(p[q[0]], p[q[2]], p[q[3]], n[q[0]], n[q[2]], n[q[3]], col[q[0]], col[q[2]], col[q[3]])
				continue
			for k in 4:
				var i2: int = i + [0, 1, 0, -1][k]
				var j2: int = j + [-1, 0, 1, 0][k]
				if i2 < 0 or j2 < 0 or i2 > nu - 2 or j2 > nv - 2 or open.call(i2, j2):
					continue
				var a := p[q[k]]
				var b := p[q[(k + 1) % 4]]
				m.facing(a, b, b - out * lip, a - out * lip, col[q[k]] * 0.7, p[q[(k + 2) % 4]] - b)

static func _wayfinding(ctx: DressCtx) -> void:
	for s: Dictionary in ctx.dress.get("signs", []):
		var pos := DressCtx.v3(s.pos)
		var normal := DressCtx.v3(s.normal)
		_board(ctx, s.text, pos, normal, s.w, s.h, Color(s.color))
	for i in ctx.boxes.size():
		var b := ctx.boxes[i]
		if not ctx.box_ids[i].begins_with("trunk_"):
			continue
		var rng := ctx.rng_for(ctx.box_ids[i])
		var bark := ctx.buf("roots", ctx.mat_surface("bark", 0.72))
		var p := Vector3(b.get_center().x, b.position.y, b.get_center().z)
		for j in 7:
			var dir := EAST.rotated(UP, rng.randf() * TAU)
			var knee := p + dir * 0.61 + UP * rng.randf_range(0.04, 0.15)
			var end := p + dir * rng.randf_range(0.83, 1.57)
			bark.beam(p + UP * 0.38, knee, 0.14, 0.12, ASH)
			bark.beam(knee, end, 0.093, 0.086, ASH)
		DressSigns.decal(ctx, DressSigns.D_CRACK, p, UP, 3.6, 3.6, rng.randf() * TAU)
		DressGrowth.tuft_patch(ctx, p, 0.91, 0.83, 38, rng, Basis.IDENTITY, 0.48)

# --- wear above ground -----------------------------------------------------------------------------------------

static func _weather(ctx: DressCtx) -> void:
	var deck := AABB(Vector3(9.2, 3.75, -32.4), Vector3(20.6, 0.3, 20.2))
	var garage := AABB(Vector3(-9.8, -0.05, -32.8), Vector3(39, 0.3, 20.6))
	var road := AABB(Vector3(-31, 3.75, -32.8), Vector3(21, 0.3, 12.6))
	var bridge := AABB(Vector3(-10, 3.75, -31), Vector3(19, 0.3, 11))
	var plaza := AABB(Vector3(-13, -0.05, -10), Vector3(23, 0.3, 21))
	var attack := AABB(Vector3(-42, -0.05, 15), Vector3(16, 0.3, 20))
	var defense := AABB(Vector3(18.5, -0.05, -1.5), Vector3(24, 0.3, 11))
	for floor_: Array in [
			# where, how many tries, what, from how wide to how wide
			[deck, 90, ["soot 0", DressSigns.D_OIL, "soot 1", DressSigns.D_TYRE], Vector2(2.4, 6.0)],
			[garage, 60, [DressSigns.D_OIL, DressSigns.D_DAMP, "ash 1"], Vector2(2.4, 5.0)],
			[road, 80, ["ash 1", DressSigns.D_OIL, "soot 0", DressSigns.D_TYRE, "ash 0"], Vector2(2.2, 5.4)],
			[bridge, 120, ["soot 0", DressSigns.D_TYRE, "soot 1", DressSigns.D_OIL], Vector2(1.8, 5.0)],
			[plaza, 70, ["soot 0", DressSigns.D_DAMP, "soot 1", DressSigns.D_BLOTCH], Vector2(2.2, 5.0)],
			[attack, 60, ["ash 0", "soot 1", DressSigns.D_OIL, "ash 1"], Vector2(2.4, 5.4)],
			[defense, 90, ["ash 1", "soot 0", DressSigns.D_OIL, "ash 0"], Vector2(2.2, 5.0)]]:
		_stain(ctx, floor_[0], floor_[1], floor_[2], floor_[3])
	for wall: Array in [["garage_north", SOUTH], ["garage_east", -EAST], ["garage_divider", EAST], ["garage_divider", -EAST],
			["garage_office", SOUTH], ["garage_office", EAST], ["garage_office", -EAST], ["cliff_return", SOUTH]]:
		_stain_wall(ctx, wall[0], wall[1])

# Stains, soot and ash thrown over a floor. Each stays only where the whole of it lies on one level, with nothing
# standing on it, and clear of the others: they cover much of the view, so one sheet to a spot.
static func _stain(ctx: DressCtx, area: AABB, tries: int, cells_: Array, size: Vector2) -> void:
	var rng := ctx.rng_for("stain" + str(area.position))
	var kept: Array[Vector3] = []       # x, z and radius
	for i in tries:
		var r := rng.randf_range(size.x, size.y) * 0.5
		var at := Vector3(rng.randf_range(area.position.x + r, area.end.x - r), area.end.y, rng.randf_range(area.position.z + r, area.end.z - r))
		var cell: Variant = cells_[i % cells_.size()]
		var roll := rng.randf() * TAU
		var y := ctx.floor_below(at)
		var free := y >= area.position.y
		for other in kept:
			free = free and Vector2(other.x - at.x, other.y - at.z).length() > (other.z + r) * 0.85
		for k in 8:
			var q := at + EAST.rotated(UP, k * TAU / 8.0) * r * 0.9
			free = free and absf(ctx.floor_below(q) - y) < 0.01 and ctx.is_open(Vector3(q.x, y + 0.05, q.z))
		if not free:
			continue
		kept.append(Vector3(at.x, at.z, r))
		at.y = y
		if cell is String:
			_ink(ctx, cell.replace("soot", "ash"), at + UP * 0.01, UP, Vector2(r, r) * 2.0, T.ASH_DRIFT if cell.begins_with("ash") else T.SOOT, roll)
		else:
			DressSigns.decal(ctx, cell, at, UP, r * 2.0, r * 2.0, roll, T.STAIN)

# Damp climbing from the foot of a wall and rust running down from its top, a pair to every three metres.
static func _stain_wall(ctx: DressCtx, id: String, n: Vector3) -> void:
	var b := ctx.boxes[ctx.box_ids.find(id)]
	var rng := ctx.rng_for("stain" + id + str(n))
	var along := DressYard.frame(n).x
	var width := b.size.dot(along.abs())
	var count := maxi(1, roundi(width / 3.1))
	var face := b.get_center() + n * b.size.dot(n.abs()) * 0.5
	for i in count:
		var at := face + along * ((i + 0.5) / count - 0.5) * width
		var w := width / count * rng.randf_range(0.7, 1.0)
		var low := rng.randf_range(0.9, 1.7)
		var high := rng.randf_range(1.1, 2.0)
		DressSigns.decal(ctx, [DressSigns.D_TIDE, DressSigns.D_MOULD, DressSigns.D_DAMP][rng.randi() % 3], Vector3(at.x, b.position.y + low * 0.5, at.z), n, w, low, 0, T.STAIN)
		DressSigns.decal(ctx, DressSigns.D_RUST if rng.randf() < 0.45 else DressSigns.D_DRIP, Vector3(at.x, b.end.y - high * 0.5, at.z), n, w, high, 0, T.STAIN)

# What the state put up before it left: painted on plain walls, on a bolted sheet where a house has its stone courses.
# At least two metres up, away from corners and from the signs, so that nobody stands unseen in front of one and none
# can be taken for a way to go.
const NOTICES: Array[Array] = [
	# what, the middle, which way it faces, how large, on a sheet
	["notice zona", Vector3(-42, 3.44, 17), EAST, 0.8, true],                 # attackers' spawn
	["notice zona", Vector3(33.8, 3.47, 10), -SOUTH, 0.71, true],             # defenders' spawn
	["notice controlo", Vector3(-13.1, 7.3, -33), SOUTH, 0.9, true],          # the road to the overpass
	["notice controlo", Vector3(32.9, 6.5, -19.3), -EAST, 1.1, false],        # A rooftop
	["notice ordem", Vector3(-7, 5.3, -5.9), EAST, 1.1, false],               # the square
	["notice ordem", Vector3(6.6, 4.15, 15.4), EAST, 1.0, false],             # B short
	["notice silencio", Vector3(10, -1.3, 21.8), EAST, 1.1, false],           # the station
	["notice silencio", Vector3(27.6, -2.8, 34), -SOUTH, 1.1, false],
]

static func _notices(ctx: DressCtx) -> void:
	for it in NOTICES:
		var at: Vector3 = it[1]
		var n: Vector3 = it[2]
		var size := Vector2(cells()[it[0]].size[0], cells()[it[0]].size[1]) * float(it[3])
		_boards.append([at, n, size.x, size.y])
		if it[4]:
			_panel(ctx, at + n * PROUD * 0.5, Vector3(size.x, size.y, PROUD), T.NOTICE_SHEET, DressYard.frame(n))
			at += n * PROUD
		_ink(ctx, it[0], at + n * 0.012, n, Vector2.ONE * float(it[3]), T.NOTICE)

# No route sign may hide behind a plant, nor may a notice. The climbers, strands and crowns were thrown about without
# knowing them, so whatever comes in front of one is taken away here. Stems run behind the boards and stay.
static func _uncover_signs(ctx: DressCtx) -> void:
	for board in _boards:
		var at: Vector3 = board[0]
		var n: Vector3 = board[1]
		var side := DressYard.frame(n).x.abs() * (float(board[2]) * 0.5 + 0.1) + UP * (float(board[3]) * 0.5 + 0.1)
		var clear := AABB(at - side, side * 2.0).expand(at + side + n * T.SIGN_CLEAR).expand(at - side + n * T.SIGN_CLEAR)
		for key: String in ctx._bufs:
			if key.get_slice("@", 0) in ["fol_wall", "fol_hang", "cliff_ivy"]:
				var chunk := key.get_slice("@", 1).split_floats(",")
				# a wall's plants are filed under the middle of the wall, a few under the whole map
				if chunk.size() < 2 or Vector2((chunk[0] + 0.5) * DressCtx.CHUNK - at.x, (chunk[1] + 0.5) * DressCtx.CHUNK - at.z).length() < 32.0:
					_cut_out(ctx._bufs[key]["buf"], clear)
		_clear_out(ctx, "crown", clear)
	# and nothing takes root in the steel treads of the escalator
	for kind: String in ["grass", "flat", "glb_fern"]:
		_clear_out(ctx, kind, AABB(Vector3(-1, -6, 28), Vector3(11, 6.5, 6)))

# The red creeper on the houses was the brightest thing left in the streets. It has gone the way of the rest.
static func _wither(ctx: DressCtx) -> void:
	var red := DressGrowth.cell_rect(DressGrowth.CREEPER).grow(0.001)
	for key: String in ctx._bufs:
		if key.get_slice("@", 0) == "fol_wall":
			var m: DressMesh = ctx._bufs[key]["buf"]
			var cols := m.cols
			for i in cols.size():
				if red.has_point(m.uvs[i]):
					cols[i] *= T.CREEPER
			m.cols = cols

# Takes the instances of a kind that reach into a box. They are cards turned every way, as large as their longest side.
static func _clear_out(ctx: DressCtx, kind: String, clear: AABB) -> void:
	for chunk: Dictionary in ctx._mm[kind]["chunks"].values():
		for i in range(chunk.xf.size() - 1, -1, -1):
			var card: Transform3D = chunk.xf[i]
			if clear.grow(card.basis.x.length() * 0.5).has_point(card.origin):
				for list: Array in chunk.values():
					list.remove_at(i)

# Takes the quads that reach into a box out of a mesh.
static func _cut_out(m: DressMesh, clear: AABB) -> void:
	var keep := PackedInt32Array()
	for i in range(0, m.verts.size(), 6):
		if not clear.intersects(AABB(m.verts[i], Vector3.ZERO).expand(m.verts[i + 1]).expand(m.verts[i + 2]).expand(m.verts[i + 4])):
			keep.append(i)
	if keep.size() * 6 == m.verts.size():
		return
	var old := [m.verts, m.norms, m.cols, m.uvs, m.uv2s]
	m.verts = PackedVector3Array()
	m.norms = PackedVector3Array()
	m.cols = PackedColorArray()
	m.uvs = PackedVector2Array()
	m.uv2s = PackedVector2Array()
	for i in keep:
		m.verts.append_array(old[0].slice(i, i + 6))
		m.norms.append_array(old[1].slice(i, i + 6))
		m.cols.append_array(old[2].slice(i, i + 6))
		m.uvs.append_array(old[3].slice(i, i + 6))
		m.uv2s.append_array(old[4].slice(i, i + 6))

# The neighbouring block across the ravine has stood empty since the fire: a sooty frame, some of its brick walls, dark
# rooms. All of this geometry is beyond the movement bounds. No false silhouettes on the playable deck.
static func _horizon(ctx: DressCtx) -> void:
	var rng := ctx.rng_for("fault")
	var ruin := ctx.rng_for("ruin")
	var block := ctx.buf("fault", ctx.mat_surface("concrete", 0.34))
	var rods := ctx.buf("rebar", ctx.mat_surface("rust", 1.1, 0.8, 0.36))
	for section: Array in [[Vector3(46, -12, -30), -EAST, 6, 8], [Vector3(51, -12, -12), -EAST, 5, 6], [Vector3(24, -2, -40.5), SOUTH, 8, 4], [Vector3(-1, -3, -48), SOUTH, 6, 6]]:
		var origin: Vector3 = section[0]
		var normal: Vector3 = section[1]
		var bs := DressYard.frame(normal)
		var bays: int = section[2]
		var levels: int = section[3]
		for i in bays:
			var foot := origin + bs.x * (i - (bays - 1) * 0.5) * 3.03
			var count := levels - (2 if i == 1 else rng.randi_range(0, 1))
			var tint := T.SHELL * lerpf(0.78, 1.1, rng.randf())
			for j in count:
				var p := foot + UP * 3.34 * j
				var last := j == count - 1
				var snapped := last and i % 2 == 1
				var height := rng.randf_range(0.7, 2.45) if snapped else 3.34
				var lean := bs.rotated(normal, -0.18 if snapped else 0.0)
				if last:                # only stumps are left under the open sky
					var stump := ruin.randf_range(0.4, 2.2)
					block.box(Transform3D(bs, p - normal * 6.5 + UP * stump * 0.5), Vector3(3.05, stump, 0.3), T.SHELL_BRICK)
				elif ruin.randf() < 0.72: # elsewhere one looks right through
					block.box(Transform3D(bs, p - normal * 6.5 + UP * 1.67), Vector3(3.05, 3.34, 0.3), T.SHELL_DARK)
				block.box(Transform3D(lean, p - normal * 2.9), Vector3(3.05, 0.33, 7.7), tint)
				block.box(Transform3D(bs, p - bs.x * 1.3 + UP * height * 0.5), Vector3(0.41, height, 0.58), tint)
				if i % 3 == 0:
					block.box(Transform3D(bs, p - bs.x * 1.3 + UP * height * 0.5 - normal * 3.2), Vector3(0.34, height, 6.7), T.SHELL_DARK.lerp(tint, 0.35))
				_shell_wall(ctx, block, p + normal * 0.62, bs, lean, tint, 0 if last else ruin.randi() % 6, ruin)
				if last or rng.randf() < 0.24:
					if ruin.randf() < 0.3:
						_ivy(ctx, p + normal * 0.99 + UP * 0.22, normal, 2.5, 3.35)
					DressGrowth.tuft_patch(ctx, p + UP * 0.17, 1.15, 0.62, 18, rng, bs, 0.46)
				if last:
					for k in 6:
						var r := p - bs.x * 1.32 + UP * height + normal * rng.randf_range(-0.2, 0.2)
						rods.beam(r, r + UP * rng.randf_range(0.3, 1.48) + bs.x * rng.randf_range(-0.31, 0.45), 0.045, 0.045, RUST)
					for k in 12:
						_pebble(block, p + bs.x * rng.randf_range(-1.3, 1.3) + UP * 0.24, Vector3(0.45, rng.randf_range(0.2, 0.7), 0.86), T.SHELL_BRICK, rng)
				if i == 2 and j == count - 2:
					rods.beam(p + UP * 0.22, p + bs.x * 3.55 + UP * 3.1, 0.24, 0.35, RUST)
	# Roots spill down the embankment, low canopy breaks up the bare skyline without covering the parapet.
	for i in 12:
		var x := 16.9 + i * 1.5
		var point := Vector3(x, -2.35, -36.8)
		DressGrowth.tree(ctx, {"id": "pines_%d" % i, "min": point, "max": point + Vector3(0.79, rng.randf_range(7.5, 12.5), 0.79)})

# One bay of its front, on a slab at `p`: 0 is a bare edge with a broken curb, the higher, the more of the wall is left.
static func _shell_wall(ctx: DressCtx, m: DressMesh, p: Vector3, bs: Basis, lean: Basis, tint: Color, kept: int, rng: RandomNumberGenerator) -> void:
	var brick := T.SHELL_BRICK * rng.randf_range(0.75, 1.1)
	var n := bs.z
	if kept == 0:
		m.box(Transform3D(lean, p + bs.x * 0.7 + UP * 0.32), Vector3(1.6, 0.5, 0.17), brick)
		return
	m.box(Transform3D(lean, p + UP * 0.6), Vector3(3.04, 0.93, 0.19), brick if kept > 2 else tint)
	if kept > 1:            # the window's jambs and what is above it
		m.box(Transform3D(bs, p - bs.x * 0.93 + UP * 1.87), Vector3(0.85, 1.61, 0.17), brick)
	if kept > 2:
		m.box(Transform3D(bs, p + bs.x * 1.05 + UP * 1.87), Vector3(0.9, 1.61, 0.17), brick)
		m.box(Transform3D(bs, p + UP * 2.92), Vector3(3.04, 0.5, 0.17), brick * 0.9)
		DressSigns.decal(ctx, DressSigns.D_SOOT, p + n * 0.1 + UP * 2.72, n, 2.1, 1.5, 0, T.SHELL_SOOT)
	else:
		DressSigns.decal(ctx, DressSigns.D_DRIP, p + n * 0.1 + UP * 0.45, n, 2.9, 1.25, 0, T.SHELL_SOOT)
