class_name ArchMesher
extends RefCounted
## Collects every static surface of a map and turns it into a few big meshes: one per material per square of
## ground (64 m for what always shows, 32 m for what comes and goes with distance; little-used materials get one
## mesh for the whole map). Textures are laid in world space, so a wall built from several boxes reads as one wall.
## Corners of a quad are given anticlockwise as seen from its front: bottom-left, bottom-right, top-right, top-left.

const CHUNK := 64.0
const CHUNK_NEAR := 32.0
const NEAR_END := 60.0     # small parts stop here, their flat stand-ins start
const MID_END := 110.0     # glass, shutters and the stand-ins stop here: the far side of the map is bare walls
const WHOLE_MAP := 2500    # a material with fewer triangles than this is not cut into squares
const NEAR_END_LOW := 25.0 # on Low, small parts and all relief stop here, in squares of 16 m
const CHUNK_LOW := 16.0
const JOIN_BELOW := 3000   # a 64 m square of a distance tier with fewer triangles than this is one mesh, not four

class Buf:
	var v: PackedVector3Array = []
	var n: PackedVector3Array = []
	var t: PackedFloat32Array = []
	var c: PackedColorArray = []
	var uv: PackedVector2Array = []
	var uv2: PackedVector2Array = []
	var cu: PackedFloat32Array = []
	var idx: PackedInt32Array = []

## Height of the ground the surfaces being added stand on, and of the ledge over them: decides where dirt gathers.
var ground: float = -1000.0
var ledge: float = 1000.0
## Small parts (bars, frames) go to meshes that stop drawing far away.
var detail: bool = false
## Flat stand-ins for small parts, drawn only from far away (wins over `detail`).
var far: bool = false
## Parts that read across a square but not across the map: drawn up to MID_END.
var mid: bool = false
## The Low level: relief goes with the small parts, their stand-ins are always there, curves have fewer pieces.
var lean: bool = false
var triangles: int = 0
## What stands out of the walls and is in no collision box: sills, cornices, balconies, posts, bars. Eight corners a piece,
## by square of CHUNK_CAST metres. They throw the sun's shadow through one plain mesh a square (commit_casters), whatever
## materials they are made of; the walls themselves throw it through the collision boxes (Atmosphere._build_solids).
var _cast_bufs: Dictionary = {}
var casting: bool = true
const CHUNK_CAST := 16.0
const CAST_LONG := 0.35    # a piece shorter than this, or thinner than CAST_THICK in two directions, throws none
const CAST_THICK := 0.045
var _bufs: Dictionary = {}

func _buf(key: String, at: Vector3) -> Buf:
	var tier := 2 if far else (1 if detail else (3 if mid else 0))
	var size := CHUNK if tier == 0 else (CHUNK_LOW if lean and tier == 1 else CHUNK_NEAR)
	var k := "%s@%d_%d@%d" % [key, int(floorf(at.x / size)), int(floorf(at.z / size)), tier]
	var b: Buf = _bufs.get(k)
	if b == null:
		b = Buf.new()
		_bufs[k] = b
	return b

## How many pieces a curve gets.
func pieces(n: int) -> int:
	return maxi(5, int(ceilf(n * 0.6))) if lean else n

## How large the pieces are that a plain wall is cut into.
func patch(size: float) -> float:
	return size * 2.0 if lean else size

func quad(a: Vector3, b: Vector3, c: Vector3, d: Vector3, s: ArchSkin, uvs: PackedVector2Array = PackedVector2Array(), g: PackedFloat32Array = PackedFloat32Array()) -> void:
	var nrm := (b - a).cross(d - a)
	if nrm.length_squared() < 1e-12:
		nrm = (c - a).cross(d - a)
		if nrm.length_squared() < 1e-12:
			return
	nrm = nrm.normalized()
	var right := Vector3.RIGHT if absf(nrm.y) > 0.92 else Vector3.UP.cross(nrm).normalized()
	var upv := nrm.cross(right)
	var bf := _buf(s.key, (a + c) * 0.5)
	var base := bf.v.size()
	var pts: Array[Vector3] = [a, b, c, d]
	for i in 4:
		var p := pts[i]
		bf.v.append(p)
		bf.n.append(nrm)
		bf.t.append(right.x); bf.t.append(right.y); bf.t.append(right.z); bf.t.append(1.0)
		bf.c.append(s.color)
		bf.uv.append(uvs[i] if uvs.size() == 4 else Vector2(p.dot(right), -p.dot(upv)))
		var gr := g[i] if g.size() == 4 else ground
		bf.uv2.append(Vector2(p.y - gr, ledge - p.y))
		bf.cu.append(s.damp); bf.cu.append(s.seed); bf.cu.append(s.dry); bf.cu.append(0.0)
	bf.idx.append(base); bf.idx.append(base + 2); bf.idx.append(base + 1)
	bf.idx.append(base); bf.idx.append(base + 3); bf.idx.append(base + 2)
	triangles += 2

## A triangle, anticlockwise as seen from its front.
func tri(a: Vector3, b: Vector3, c: Vector3, s: ArchSkin, uvs: PackedVector2Array = PackedVector2Array()) -> void:
	var nrm := (b - a).cross(c - a)
	if nrm.length_squared() < 1e-12:
		return
	nrm = nrm.normalized()
	var right := Vector3.RIGHT if absf(nrm.y) > 0.92 else Vector3.UP.cross(nrm).normalized()
	var upv := nrm.cross(right)
	var bf := _buf(s.key, (a + b + c) / 3.0)
	var base := bf.v.size()
	var pts: Array[Vector3] = [a, b, c]
	for i in 3:
		var p := pts[i]
		bf.v.append(p)
		bf.n.append(nrm)
		bf.t.append(right.x); bf.t.append(right.y); bf.t.append(right.z); bf.t.append(1.0)
		bf.c.append(s.color)
		bf.uv.append(uvs[i] if uvs.size() == 3 else Vector2(p.dot(right), -p.dot(upv)))
		bf.uv2.append(Vector2(p.y - ground, ledge - p.y))
		bf.cu.append(s.damp); bf.cu.append(s.seed); bf.cu.append(s.dry); bf.cu.append(0.0)
	bf.idx.append(base); bf.idx.append(base + 2); bf.idx.append(base + 1)
	triangles += 1

## Strips of wall that `rect` leaves out, because the broken edge of a breach is built there instead (ArchBreach).
var _torn: Array[Dictionary] = []
var mending: bool = false

func tear(strips: Array[AABB]) -> void:
	if strips.is_empty():
		return
	var all := strips[0]
	for a: AABB in strips:
		all = all.merge(a)
	_torn.append({"all": all.grow(0.01), "strips": strips})

## Draws what is left of a rectangle round the torn strips lying in its plane; false when none does.
func _tear_rect(axis: int, dir: int, plane: float, u0: float, u1: float, v0: float, v1: float, s: ArchSkin, g: PackedFloat32Array) -> bool:
	var ua := 2 if axis == 0 else 0
	var va := 2 if axis == 1 else 1
	var gone: Array[Rect2] = []
	for t: Dictionary in _torn:
		var all: AABB = t["all"]
		if plane < all.position[axis] or plane > all.end[axis] or u1 < all.position[ua] or u0 > all.end[ua] or v1 < all.position[va] or v0 > all.end[va]:
			continue
		for a: AABB in t["strips"]:
			# the ground under a jamb stays
			if plane < a.position[axis] + (0.02 if axis == 1 and a.size.y > 0.15 else -0.005) or plane > a.end[axis] + 0.005:
				continue
			var r := Rect2(a.position[ua], a.position[va], a.size[ua], a.size[va])
			if r.position.x < u1 - 0.001 and r.end.x > u0 + 0.001 and r.position.y < v1 - 0.001 and r.end.y > v0 + 0.001:
				gone.append(r)
	if gone.is_empty():
		return false
	var us: Array[float] = [u0, u1]
	var vs: Array[float] = [v0, v1]
	for r: Rect2 in gone:
		for e: float in [r.position.x, r.end.x]:
			if e > u0 + 0.001 and e < u1 - 0.001:
				us.append(e)
		for e: float in [r.position.y, r.end.y]:
			if e > v0 + 0.001 and e < v1 - 0.001:
				vs.append(e)
	us.sort()
	vs.sort()
	# the heights of the ground at the corners, in the order `quad` wants them, are read back along u
	var flip := (axis == 0) == (dir > 0)
	mending = true
	for i in us.size() - 1:
		for j in vs.size() - 1:
			var c := Vector2(us[i] + us[i + 1], vs[j] + vs[j + 1]) * 0.5
			var out := false
			for r: Rect2 in gone:
				out = out or r.has_point(c)
			if out:
				continue
			var gg := g
			if g.size() == 4:
				var g0 := g[1] if flip else g[0]
				var g1 := g[0] if flip else g[1]
				var ga := lerpf(g0, g1, (us[i] - u0) / (u1 - u0))
				var gb := lerpf(g0, g1, (us[i + 1] - u0) / (u1 - u0))
				gg = PackedFloat32Array([gb, ga, ga, gb]) if flip else PackedFloat32Array([ga, gb, gb, ga])
			rect(axis, dir, plane, us[i], us[i + 1], vs[j], vs[j + 1], s, gg)
	mending = false
	return true

## An axis-aligned rectangle. axis 0: plane x, (u, v) = (z, y). axis 1: plane y, (u, v) = (x, z). axis 2: plane z, (u, v) = (x, y).
func rect(axis: int, dir: int, plane: float, u0: float, u1: float, v0: float, v1: float, s: ArchSkin, g: PackedFloat32Array = PackedFloat32Array()) -> void:
	if u1 - u0 < 0.0005 or v1 - v0 < 0.0005:
		return
	if not _torn.is_empty() and not mending and _tear_rect(axis, dir, plane, u0, u1, v0, v1, s, g):
		return
	if axis == 0:
		if dir > 0:
			quad(Vector3(plane, v0, u1), Vector3(plane, v0, u0), Vector3(plane, v1, u0), Vector3(plane, v1, u1), s, PackedVector2Array(), g)
		else:
			quad(Vector3(plane, v0, u0), Vector3(plane, v0, u1), Vector3(plane, v1, u1), Vector3(plane, v1, u0), s, PackedVector2Array(), g)
	elif axis == 2:
		if dir > 0:
			quad(Vector3(u0, v0, plane), Vector3(u1, v0, plane), Vector3(u1, v1, plane), Vector3(u0, v1, plane), s, PackedVector2Array(), g)
		else:
			quad(Vector3(u1, v0, plane), Vector3(u0, v0, plane), Vector3(u0, v1, plane), Vector3(u1, v1, plane), s, PackedVector2Array(), g)
	else:
		if dir > 0:
			quad(Vector3(u0, plane, v1), Vector3(u1, plane, v1), Vector3(u1, plane, v0), Vector3(u0, plane, v0), s, PackedVector2Array(), g)
		else:
			quad(Vector3(u0, plane, v0), Vector3(u1, plane, v0), Vector3(u1, plane, v1), Vector3(u0, plane, v1), s, PackedVector2Array(), g)

## Square -> the corners of its pieces, as plain data for the load cache and for commit_casters().
func casters() -> Dictionary:
	var out := {}
	for k: Vector2i in _cast_bufs:
		out[k] = (_cast_bufs[k] as Buf).v
	return out

func _cast(p: PackedVector3Array) -> void:
	if far or lean or mending or not casting:
		return
	var a := p[0].distance_to(p[1])
	var b := p[0].distance_to(p[2])
	var c := p[0].distance_to(p[4])
	var longest := maxf(a, maxf(b, c))
	var thick := a + b + c - longest - minf(a, minf(b, c))
	if longest < CAST_LONG or thick < CAST_THICK or minf(a, minf(b, c)) > 1.6:
		return
	var mid_at := (p[0] + p[7]) * 0.5
	var k := Vector2i(floori(mid_at.x / CHUNK_CAST), floori(mid_at.z / CHUNK_CAST))
	var b8: Buf = _cast_bufs.get(k)
	if b8 == null:
		b8 = Buf.new()
		_cast_bufs[k] = b8
	b8.v.append_array(p)

## A box. `faces` names the sides to draw: x X y Y z Z (small letter = the low side).
func box(mn: Vector3, mx: Vector3, s: ArchSkin, faces: String = "xXyYzZ") -> void:
	_cast(PackedVector3Array([mn, Vector3(mn.x, mn.y, mx.z), Vector3(mn.x, mx.y, mn.z), Vector3(mn.x, mx.y, mx.z),
		Vector3(mx.x, mn.y, mn.z), Vector3(mx.x, mn.y, mx.z), Vector3(mx.x, mx.y, mn.z), mx]))
	if faces.contains("X"): rect(0, 1, mx.x, mn.z, mx.z, mn.y, mx.y, s)
	if faces.contains("x"): rect(0, -1, mn.x, mn.z, mx.z, mn.y, mx.y, s)
	if faces.contains("Z"): rect(2, 1, mx.z, mn.x, mx.x, mn.y, mx.y, s)
	if faces.contains("z"): rect(2, -1, mn.z, mn.x, mx.x, mn.y, mx.y, s)
	if faces.contains("Y"): rect(1, 1, mx.y, mn.x, mx.x, mn.z, mx.z, s)
	if faces.contains("y"): rect(1, -1, mn.y, mn.x, mx.x, mn.z, mx.z, s)

## Timber joists under a floor that is seen from below, one every 62 cm across the shorter way, wherever there is
## room to walk underneath. They hang a hand below the collision ceiling and are only looked at.
func joists(sp: ArchSpatial, bi: int, mn: Vector3, mx: Vector3, s: ArchSkin) -> void:
	var along_x := mx.x - mn.x > mx.z - mn.z
	if minf(mx.x - mn.x, mx.z - mn.z) < 1.4:
		return
	ground = -1000.0
	ledge = 1000.0
	var was := detail
	detail = was or lean
	casting = false   # indoors, under a floor that throws its own
	var x := mn.x
	while x < mx.x - 0.01:
		var x1 := minf(mx.x, (floorf(x / 4.0 + 0.001) + 1.0) * 4.0)
		var z := mn.z
		while z < mx.z - 0.01:
			var z1 := minf(mx.z, (floorf(z / 4.0 + 0.001) + 1.0) * 4.0)
			var gap := mn.y - sp.floor_below((x + x1) * 0.5, mn.y - 0.3, (z + z1) * 0.5)
			if gap > 2.3 and gap < 7.0 and not sp.face_hidden(bi, 1, -1, mn.y, x, x1, z, z1):
				var lo := x if along_x else z
				var hi := x1 if along_x else z1
				var c := ceilf((lo + 0.07) / 0.62) * 0.62
				while c < hi - 0.07:
					if along_x:
						box(Vector3(c - 0.07, mn.y - 0.17, z), Vector3(c + 0.07, mn.y, z1), s, "xXy")
					else:
						box(Vector3(x, mn.y - 0.17, c - 0.07), Vector3(x1, mn.y, c + 0.07), s, "zZy")
					c += 0.62
			z = z1
		x = x1
	detail = was
	casting = true

## A box given in a frame of its own (basis columns = its right, up and front), textured in that frame.
func framed_box(center: Vector3, size: Vector3, basis: Basis, s: ArchSkin, faces: String = "xXyYzZ") -> void:
	var h := size * 0.5
	var l: Array[Vector3] = []
	for sx: float in [-1.0, 1.0]:
		for sy: float in [-1.0, 1.0]:
			for sz: float in [-1.0, 1.0]:
				l.append(Vector3(sx * h.x, sy * h.y, sz * h.z))
	var corners := PackedVector3Array()
	for p: Vector3 in l:
		corners.append(center + basis * p)
	_cast(corners)
	var sets := {"X": [5, 4, 6, 7], "x": [0, 1, 3, 2], "Z": [1, 5, 7, 3], "z": [4, 0, 2, 6], "Y": [3, 7, 6, 2], "y": [0, 4, 5, 1]}
	for f: String in sets:
		if not faces.contains(f):
			continue
		var q: Array = sets[f]
		var la: Vector3 = l[q[0]]
		var lb: Vector3 = l[q[1]]
		var ld: Vector3 = l[q[3]]
		var ln := (lb - la).cross(ld - la).normalized()
		var lr := Vector3.RIGHT if absf(ln.y) > 0.92 else Vector3.UP.cross(ln).normalized()
		var lu := ln.cross(lr)
		var wr := basis * lr
		var wu := basis * lu
		var uvs := PackedVector2Array()
		var wp: Array[Vector3] = []
		for i in 4:
			var p: Vector3 = center + basis * (l[q[i]] as Vector3)
			wp.append(p)
			uvs.append(Vector2(p.dot(wr), -p.dot(wu)))
		quad(wp[0], wp[1], wp[2], wp[3], s, uvs)

## An upright cylinder (or cone frustum) with `n` sides, capped on top.
func column(base: Vector3, r0: float, r1: float, height: float, n: int, s: ArchSkin, cap: bool = true) -> void:
	var top := base + Vector3(0, height, 0)
	var e0 := r0 * 0.66   # a square post inside the round one: a corner standing out would shade the post itself
	var e1 := r1 * 0.66
	_cast(PackedVector3Array([base + Vector3(-e0, 0, -e0), base + Vector3(-e0, 0, e0), top + Vector3(-e1, 0, -e1), top + Vector3(-e1, 0, e1),
		base + Vector3(e0, 0, -e0), base + Vector3(e0, 0, e0), top + Vector3(e1, 0, -e1), top + Vector3(e1, 0, e1)]))
	for i in n:
		var a0 := TAU * float(i) / float(n)
		var a1 := TAU * float(i + 1) / float(n)
		var d0 := Vector3(cos(a0), 0, -sin(a0))
		var d1 := Vector3(cos(a1), 0, -sin(a1))
		var circ := TAU * maxf(r0, r1)
		var ua := circ * float(i) / float(n)
		var ub := circ * float(i + 1) / float(n)
		quad(base + d0 * r0, base + d1 * r0, top + d1 * r1, top + d0 * r1, s,
			PackedVector2Array([Vector2(ua, -base.y), Vector2(ub, -base.y), Vector2(ub, -top.y), Vector2(ua, -top.y)]))
		if cap:
			tri(top, top + d0 * r1, top + d1 * r1, s)

## Everything collected so far, as plain data (for the load cache), and back.
func dump() -> Dictionary:
	var out := {}
	for k: String in _bufs:
		var b: Buf = _bufs[k]
		out[k] = [b.v, b.n, b.t, b.c, b.uv, b.uv2, b.cu, b.idx]
	return out

func restore(d: Dictionary) -> void:
	for k: String in d:
		var a: Array = d[k]
		var b := Buf.new()
		b.v = a[0]; b.n = a[1]; b.t = a[2]; b.c = a[3]; b.uv = a[4]; b.uv2 = a[5]; b.cu = a[6]; b.idx = a[7]
		_bufs[k] = b
		triangles += b.idx.size() / 3

## Always-drawn materials used on only a few surfaces become one mesh each instead of one per square.
func _join_small() -> void:
	var total: Dictionary = {}
	for k: String in _bufs:
		var p := k.split("@")
		if p[2] == "0":
			total[p[0]] = int(total.get(p[0], 0)) + (_bufs[k] as Buf).idx.size() / 3
	for k: String in _bufs.keys():
		var p := k.split("@")
		if p[2] != "0" or int(total[p[0]]) >= WHOLE_MAP:
			continue
		var to := "%s@all@0" % p[0]
		var src: Buf = _bufs[k]
		var dst: Buf = _bufs.get(to)
		_bufs.erase(k)
		if dst == null:
			_bufs[to] = src
			continue
		_append(dst, src)
	# the tiers that come and go with distance: where a material has only a little in the four 32 m squares of a
	# 64 m one, they are drawn as one piece
	var sums: Dictionary = {}
	var parents: Dictionary = {}
	for k: String in _bufs:
		var p := k.split("@")
		if p[2] == "0" or p[1] == "all" or (lean and p[2] == "1"):
			continue
		var c := p[1].split("_")
		var to := "%s@p%d_%d@%s" % [p[0], floori(float(int(c[0])) / 2.0), floori(float(int(c[1])) / 2.0), p[2]]
		parents[k] = to
		sums[to] = int(sums.get(to, 0)) + (_bufs[k] as Buf).idx.size() / 3
	for k: String in parents:
		var to: String = parents[k]
		if int(sums[to]) >= JOIN_BELOW:
			continue
		var src: Buf = _bufs[k]
		_bufs.erase(k)
		if _bufs.has(to):
			_append(_bufs[to], src)
		else:
			_bufs[to] = src

func _append(dst: Buf, src: Buf) -> void:
	var base := dst.v.size()
	dst.v.append_array(src.v)
	dst.n.append_array(src.n)
	dst.t.append_array(src.t)
	dst.c.append_array(src.c)
	dst.uv.append_array(src.uv)
	dst.uv2.append_array(src.uv2)
	dst.cu.append_array(src.cu)
	for i in src.idx:
		dst.idx.append(i + base)

## The shadows of the small parts, near the eye only: how near is the level's business (Atmosphere._tune_casters).
static func commit_casters(parent: Node3D, of: Dictionary) -> void:
	if of.is_empty():
		return
	var six := PackedInt32Array([0, 1, 3, 0, 3, 2, 4, 6, 7, 4, 7, 5, 0, 4, 5, 0, 5, 1, 2, 3, 7, 2, 7, 6, 0, 2, 6, 0, 6, 4, 1, 5, 7, 1, 7, 3])
	var most := 0
	for p: PackedVector3Array in of.values():
		most = maxi(most, p.size() / 8)
	var idx := PackedInt32Array()
	idx.resize(most * 36)
	for i in most:
		for j in 36:
			idx[i * 36 + j] = i * 8 + six[j]
	var mat := StandardMaterial3D.new()
	mat.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	mat.cull_mode = BaseMaterial3D.CULL_DISABLED
	for k: Vector2i in of:
		var pts: PackedVector3Array = of[k]
		var arr: Array = []
		arr.resize(Mesh.ARRAY_MAX)
		arr[Mesh.ARRAY_VERTEX] = pts
		arr[Mesh.ARRAY_INDEX] = idx.slice(0, pts.size() / 8 * 36)
		var mesh := ArrayMesh.new()
		mesh.add_surface_from_arrays(Mesh.PRIMITIVE_TRIANGLES, arr)
		var mi := MeshInstance3D.new()
		mi.name = "TrimShadow_%d_%d" % [k.x, k.y]
		mi.mesh = mesh
		mi.material_override = mat
		mi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_SHADOWS_ONLY
		mi.gi_mode = GeometryInstance3D.GI_MODE_DISABLED
		mi.set_meta("trim_shadow", true)
		parent.add_child(mi)

const CONTACT_CELL := 0.5

## How much of the space round every point of the map is solid, for the shader's contact shade: a small 3D picture
## (x, z, height) of the boxes, half a metre a cell, blurred over about a metre. Drawn with Image fills and halved with
## Image.resize, both native: a script loop over the cells took over a second.
static func contact_volume(mins: PackedVector3Array, maxs: PackedVector3Array) -> Dictionary:
	if mins.is_empty():
		return {}
	var lo := mins[0]
	var hi := maxs[0]
	for i in mins.size():
		lo = lo.min(mins[i])
		hi = hi.max(maxs[i])
	lo = (lo / 2.0).floor() * 2.0 - Vector3.ONE * 2.0
	hi = (hi / 2.0).ceil() * 2.0 + Vector3.ONE * 2.0
	var fine := CONTACT_CELL * 0.5
	var n := Vector3i(((hi - lo) / fine).round())
	var layers: Array[Image] = []
	for y in n.y:
		layers.append(Image.create_empty(n.x, n.z, false, Image.FORMAT_L8))
	for i in mins.size():
		var a := Vector3i(((mins[i] - lo) / fine).round())
		var b := Vector3i(((maxs[i] - lo) / fine).round())
		var r := Rect2i(a.x, a.z, maxi(b.x - a.x, 1), maxi(b.z - a.z, 1))
		for y in range(a.y, maxi(b.y, a.y + 1)):
			layers[y].fill_rect(r, Color.WHITE)
	var all := PackedByteArray()
	for img: Image in layers:
		img.resize(n.x / 2, n.z / 2, Image.INTERPOLATE_BILINEAR)
		img.resize(n.x / 4, n.z / 4, Image.INTERPOLATE_BILINEAR)
		img.resize(n.x / 2, n.z / 2, Image.INTERPOLATE_BILINEAR)
		all.append_array(img.get_data())
	# the same up and down: every layer as one row of a picture
	var row := n.x / 2 * (n.z / 2)
	var stack := Image.create_from_data(row, n.y, false, Image.FORMAT_L8, all)
	stack.resize(row, n.y / 2, Image.INTERPOLATE_BILINEAR)
	stack.resize(row, n.y / 4, Image.INTERPOLATE_BILINEAR)
	stack.resize(row, n.y / 2, Image.INTERPOLATE_BILINEAR)
	return {"bytes": stack.get_data(), "size": Vector3i(n.x / 2, n.z / 2, n.y / 2), "min": lo, "inv": Vector3.ONE / (hi - lo)}

## The same as a texture for ArchSurface.contact.
static func contact_texture(vol: Dictionary) -> Dictionary:
	if vol.is_empty():
		return {}
	var size: Vector3i = vol["size"]
	var bytes: PackedByteArray = vol["bytes"]
	var layers: Array[Image] = []
	for y in size.z:
		layers.append(Image.create_from_data(size.x, size.y, false, Image.FORMAT_L8, bytes.slice(y * size.x * size.y, (y + 1) * size.x * size.y)))
	var tex := ImageTexture3D.new()
	tex.create(Image.FORMAT_L8, size.x, size.y, size.z, false, layers)
	return {"tex": tex, "min": vol["min"], "inv": vol["inv"]}

## Builds the meshes under `parent`. Returns how many were made.
func commit(parent: Node3D, surface: ArchSurface) -> int:
	var made := 0
	_join_small()
	for k: String in _bufs:
		var bf: Buf = _bufs[k]
		if bf.idx.is_empty():
			continue
		var arr: Array = []
		arr.resize(Mesh.ARRAY_MAX)
		arr[Mesh.ARRAY_VERTEX] = bf.v
		arr[Mesh.ARRAY_NORMAL] = bf.n
		arr[Mesh.ARRAY_TANGENT] = bf.t
		arr[Mesh.ARRAY_COLOR] = bf.c
		arr[Mesh.ARRAY_TEX_UV] = bf.uv
		arr[Mesh.ARRAY_TEX_UV2] = bf.uv2
		arr[Mesh.ARRAY_CUSTOM0] = bf.cu
		arr[Mesh.ARRAY_INDEX] = bf.idx
		var mesh := ArrayMesh.new()
		mesh.add_surface_from_arrays(Mesh.PRIMITIVE_TRIANGLES, arr, [], {},
			Mesh.ARRAY_CUSTOM_RGBA_FLOAT << Mesh.ARRAY_FORMAT_CUSTOM0_SHIFT)
		var parts := k.split("@")
		var mi := MeshInstance3D.new()
		mi.name = k.replace("|", "_").replace("@", "_")
		mi.mesh = mesh
		mi.material_override = surface.material(parts[0])
		mi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_ON
		if parts[2] != "0":
			mi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
			mi.visibility_range_fade_mode = GeometryInstance3D.VISIBILITY_RANGE_FADE_DISABLED
			if parts[2] == "1":
				mi.visibility_range_end = NEAR_END_LOW if lean else NEAR_END
				mi.visibility_range_end_margin = 3.0 if lean else 6.0
			else:
				if parts[2] == "2" and not lean:
					mi.visibility_range_begin = NEAR_END
					mi.visibility_range_begin_margin = 6.0
				mi.visibility_range_end = MID_END
				mi.visibility_range_end_margin = 8.0
		parent.add_child(mi)
		made += 1
	_bufs.clear()
	return made
