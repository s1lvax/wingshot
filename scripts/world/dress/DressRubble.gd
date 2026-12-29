class_name DressRubble
extends RefCounted
## Rubble that matches its collision box: a solid core the size of the box, broken up with chunks, fallen plaster,
## tile shards and timbers that never rise more than about 12 cm over it, and a low skirt of small stones round it.

const C_RUBBLE := Color(0.80, 0.77, 0.70)
const PLASTERS: Array[Color] = [Color(0.86, 0.83, 0.76), Color(0.62, 0.72, 0.78), Color(0.84, 0.72, 0.50), Color(0.80, 0.62, 0.56), Color(0.9, 0.9, 0.86)]

static func heap(ctx: DressCtx, p: Dictionary, rng: RandomNumberGenerator) -> void:
	var mn: Vector3 = p["min"]
	var mx: Vector3 = p["max"]
	var s := mx - mn
	var m := ctx.buf("rubble", ctx.mat_surface("rubble", 0.45))
	var plaster := ctx.buf("plaster", ctx.mat_surface("plaster", 0.5))
	var tile := ctx.buf("rooftile", ctx.mat_surface("rooftile", 0.8))
	var wood := ctx.buf("wood", ctx.mat_surface("planks_old", 0.55))
	var tone := C_RUBBLE * Color(rng.randf_range(0.82, 1.0), rng.randf_range(0.82, 1.0), rng.randf_range(0.8, 0.95))
	var tall := s.y > 1.3 and maxf(s.x, s.z) < 2.6
	if tall:
		_wall_stump(ctx, mn, mx, rng)
	else:
		m.box_mm(mn + Vector3(0.03, 0, 0.03), mx - Vector3(0.03, 0.02, 0.03), tone * Color(0.8, 0.8, 0.8), true)
		var area := s.x * s.z
		var count := int(clampf(area * 3.2, 6.0, 60.0))
		for i in count:
			var r := rng.randf_range(0.07, 0.2)
			var edge := rng.randf() < 0.45
			var x := rng.randf_range(mn.x + r * 0.5, mx.x - r * 0.5)
			var z := rng.randf_range(mn.z + r * 0.5, mx.z - r * 0.5)
			if edge:
				if rng.randf() < s.x / (s.x + s.z):
					z = mn.z if rng.randf() < 0.5 else mx.z
				else:
					x = mn.x if rng.randf() < 0.5 else mx.x
			var ry := minf(r * rng.randf_range(0.5, 0.9), 0.13)
			var col := tone * Color(rng.randf_range(0.8, 1.15), rng.randf_range(0.8, 1.12), rng.randf_range(0.78, 1.08))
			if rng.randf() < 0.14:
				col = col.lerp(Color(0.40, 0.46, 0.30), 0.6)  # moss
			m.blob(Vector3(x, mx.y - ry * 0.1, z), Vector3(r, ry, r * rng.randf_range(0.6, 1.0)), col, rng, 0.3, Basis(Vector3.UP, rng.randf() * TAU))
		# fallen plaster and tile, lying nearly flat
		var slabs := int(clampf(area * 0.5, 1.0, 9.0))
		for i in slabs:
			var w := rng.randf_range(0.3, minf(1.1, maxf(0.35, s.x * 0.7)))
			var d := rng.randf_range(0.25, minf(0.8, maxf(0.3, s.z * 0.7)))
			var c := Vector3(rng.randf_range(mn.x + w * 0.4, mx.x - w * 0.4), mx.y + 0.045, rng.randf_range(mn.z + d * 0.4, mx.z - d * 0.4))
			var bs := Basis(Vector3.UP, rng.randf() * TAU) * Basis(Vector3.RIGHT, rng.randf_range(-0.07, 0.07))
			if rng.randf() < 0.3:
				tile.box(Transform3D(bs, c), Vector3(w * 0.6, 0.05, d * 0.6), Color(0.86, 0.6, 0.46) * rng.randf_range(0.8, 1.05))
			else:
				plaster.box(Transform3D(bs, c), Vector3(w, 0.06, d), PLASTERS[rng.randi() % PLASTERS.size()] * rng.randf_range(0.78, 1.0))
		if area > 2.5 and rng.randf() < 0.75:
			var len := minf(maxf(s.x, s.z) * 0.8, rng.randf_range(1.4, 3.2))
			var a := rng.randf() * TAU
			var c := Vector3((mn.x + mx.x) * 0.5 + rng.randf_range(-0.2, 0.2) * s.x, mx.y + 0.06, (mn.z + mx.z) * 0.5 + rng.randf_range(-0.2, 0.2) * s.z)
			var dir := Vector3(cos(a), 0, sin(a)) * len * 0.5
			var a0 := (c - dir).clamp(mn, Vector3(mx.x, c.y, mx.z))
			var a1 := (c + dir).clamp(mn, Vector3(mx.x, c.y, mx.z))
			wood.beam(a0, a1, 0.14, 0.11, Color(0.42, 0.37, 0.32) * rng.randf_range(0.8, 1.1))
	_skirt(ctx, mn, mx, rng, tone)

static func _wall_stump(ctx: DressCtx, mn: Vector3, mx: Vector3, rng: RandomNumberGenerator) -> void:
	## A standing piece of fallen wall: masonry core, plaster still on part of it, a broken top.
	var m := ctx.buf("rubble", ctx.mat_surface("rubble", 0.45))
	var stone := ctx.buf("stone", ctx.mat_surface("stone", 0.4))
	var plaster := ctx.buf("plaster", ctx.mat_surface("plaster", 0.5))
	var s := mx - mn
	stone.box_mm(mn, mx - Vector3(0, 0.1, 0), Color(0.78, 0.76, 0.7))
	var pc := PLASTERS[rng.randi() % PLASTERS.size()] * 0.92
	# plaster skin on the lower part of two faces, 2 cm proud
	var hcut := s.y * rng.randf_range(0.45, 0.8)
	plaster.box_mm(Vector3(mn.x - 0.02, mn.y, mn.z + 0.1), Vector3(mn.x, mn.y + hcut, mx.z - 0.1), pc)
	plaster.box_mm(Vector3(mn.x + 0.1, mn.y, mx.z), Vector3(mx.x - 0.15, mn.y + hcut * 0.8, mx.z + 0.02), pc * Color(0.95, 0.95, 0.95))
	for i in int(s.x * s.z * 10.0) + 6:
		var r := rng.randf_range(0.08, 0.2)
		m.blob(Vector3(rng.randf_range(mn.x + r * 0.6, mx.x - r * 0.6), mx.y - 0.1 + rng.randf_range(-0.04, 0.04), rng.randf_range(mn.z + r * 0.6, mx.z - r * 0.6)),
			Vector3(r, minf(r, 0.12), r * 0.8), C_RUBBLE * rng.randf_range(0.75, 1.05), rng, 0.3, Basis(Vector3.UP, rng.randf() * TAU))

static func _skirt(ctx: DressCtx, mn: Vector3, mx: Vector3, rng: RandomNumberGenerator, tone: Color) -> void:
	var m := ctx.buf("rubble", ctx.mat_surface("rubble", 0.45))
	var per := 2.0 * ((mx.x - mn.x) + (mx.z - mn.z))
	var n := int(clampf(per * 0.9, 3.0, 26.0))
	for i in n:
		var t := rng.randf() * per
		var out := rng.randf_range(0.08, 0.55)
		var p: Vector3
		var w := mx.x - mn.x
		var d := mx.z - mn.z
		if t < w:
			p = Vector3(mn.x + t, 0, mn.z - out)
		elif t < w + d:
			p = Vector3(mx.x + out, 0, mn.z + (t - w))
		elif t < 2.0 * w + d:
			p = Vector3(mn.x + (t - w - d), 0, mx.z + out)
		else:
			p = Vector3(mn.x - out, 0, mn.z + (t - 2.0 * w - d))
		var y := ctx.floor_below(Vector3(p.x, mn.y + 0.25, p.z))
		if y == -INF or y < mn.y - 0.45 or not ctx.is_open(Vector3(p.x, y + 0.1, p.z)):
			continue
		var r := rng.randf_range(0.05, 0.17) * (1.0 - out * 0.6)
		m.blob(Vector3(p.x, y + r * 0.3, p.z), Vector3(r, r * 0.7, r * 0.85), tone * rng.randf_range(0.75, 1.1), rng, 0.3, Basis(Vector3.UP, rng.randf() * TAU))

static func breach_spill(ctx: DressCtx) -> void:
	## Under each hole in a roof or floor, what came down: a low spill of rubble on the floor below, at most
	## 0.3 m high so it hides nobody, with tile shards and plaster round it.
	for br in ctx.breaches:
		var mn: Vector3 = br["min"]
		var mx: Vector3 = br["max"]
		var rng := ctx.rng_for("spill_" + str(br["id"]))
		var s := mx - mn
		if s.y > 1.0:
			continue  # a hole in a wall, not a roof
		var m := ctx.buf("rubble", ctx.mat_surface("rubble", 0.45))
		var tile := ctx.buf("rooftile", ctx.mat_surface("rooftile", 0.8))
		var n := int(clampf(s.x * s.z * 2.2, 12.0, 90.0))
		for i in n:
			var p := Vector3(rng.randf_range(mn.x - 0.6, mx.x + 0.6), 0, rng.randf_range(mn.z - 0.6, mx.z + 0.6))
			var y := ctx.floor_below(Vector3(p.x, mn.y - 0.3, p.z))
			if y == -INF or mn.y - y > 12.0 or not ctx.is_open(Vector3(p.x, y + 0.12, p.z)):
				continue
			var r := rng.randf_range(0.05, 0.2)
			if rng.randf() < 0.3:
				tile.box(Transform3D(Basis(Vector3.UP, rng.randf() * TAU) * Basis(Vector3.RIGHT, rng.randf_range(-0.2, 0.2)), Vector3(p.x, y + 0.03, p.z)),
					Vector3(rng.randf_range(0.12, 0.3), 0.025, rng.randf_range(0.1, 0.22)), Color(0.86, 0.6, 0.46) * rng.randf_range(0.75, 1.05))
			else:
				m.blob(Vector3(p.x, y + r * 0.35, p.z), Vector3(r, r * 0.7, r * 0.9), C_RUBBLE * rng.randf_range(0.7, 1.05), rng, 0.3, Basis(Vector3.UP, rng.randf() * TAU))
