class_name DressMesh
extends RefCounted
## A growing triangle soup for one material. Everything static in the dressing is poured into a handful of these,
## so a street of benches, stalls and rubble costs one draw call per material and chunk.
## Vertex colour = tint. UV2.x = how much the wind moves the vertex (0 for anything rigid).

var verts := PackedVector3Array()
var norms := PackedVector3Array()
var cols := PackedColorArray()
var uvs := PackedVector2Array()
var uv2s := PackedVector2Array()

func is_empty() -> bool:
	return verts.is_empty()

func tri(a: Vector3, b: Vector3, c: Vector3, col: Color, ua := Vector2.ZERO, ub := Vector2.ZERO, uc := Vector2.ZERO, n := Vector3.ZERO, sway := 0.0) -> void:
	## a, b, c counter-clockwise seen from the front.
	if n == Vector3.ZERO:
		n = (b - a).cross(c - a).normalized()
	verts.append(a); verts.append(c); verts.append(b)
	uvs.append(ua); uvs.append(uc); uvs.append(ub)
	for _i in 3:
		norms.append(n)
		cols.append(col)
		uv2s.append(Vector2(sway, 0.0))

func quad(a: Vector3, b: Vector3, c: Vector3, d: Vector3, col: Color, uv := Rect2(0, 0, 1, 1), n := Vector3.ZERO, sway_bottom := 0.0, sway_top := 0.0) -> void:
	## a bottom-left, b bottom-right, c top-right, d top-left, seen from the front.
	if n == Vector3.ZERO:
		n = (b - a).cross(d - a).normalized()
	var u0 := uv.position.x
	var u1 := uv.end.x
	var v0 := uv.end.y  # image bottom
	var v1 := uv.position.y
	verts.append(a); verts.append(c); verts.append(b)
	verts.append(a); verts.append(d); verts.append(c)
	uvs.append(Vector2(u0, v0)); uvs.append(Vector2(u1, v1)); uvs.append(Vector2(u1, v0))
	uvs.append(Vector2(u0, v0)); uvs.append(Vector2(u0, v1)); uvs.append(Vector2(u1, v1))
	uv2s.append(Vector2(sway_bottom, 0)); uv2s.append(Vector2(sway_top, 0)); uv2s.append(Vector2(sway_bottom, 0))
	uv2s.append(Vector2(sway_bottom, 0)); uv2s.append(Vector2(sway_top, 0)); uv2s.append(Vector2(sway_top, 0))
	for _i in 6:
		norms.append(n)
		cols.append(col)

func box(xf: Transform3D, size: Vector3, col: Color, skip_bottom := false) -> void:
	## Box centred on xf.origin, axes from xf.basis.
	var h := size * 0.5
	var c: Array[Vector3] = []
	for sx: float in [-1.0, 1.0]:
		for sy: float in [-1.0, 1.0]:
			for sz: float in [-1.0, 1.0]:
				c.append(xf * Vector3(sx * h.x, sy * h.y, sz * h.z))
	# index = x*4 + y*2 + z
	facing(c[1], c[5], c[7], c[3], col, xf.basis.z)
	facing(c[4], c[0], c[2], c[6], col, -xf.basis.z)
	facing(c[5], c[4], c[6], c[7], col, xf.basis.x)
	facing(c[0], c[1], c[3], c[2], col, -xf.basis.x)
	facing(c[3], c[7], c[6], c[2], col, xf.basis.y)
	if not skip_bottom:
		facing(c[0], c[4], c[5], c[1], col, -xf.basis.y)

func facing(a: Vector3, b: Vector3, c: Vector3, d: Vector3, col: Color, outward: Vector3, uv := Rect2(0, 0, 1, 1)) -> void:
	## A quad whose front is turned to `outward`, whatever order the corners came in.
	if (b - a).cross(d - a).dot(outward) < 0.0:
		quad(b, a, d, c, col, uv)
	else:
		quad(a, b, c, d, col, uv)

func tri_facing(a: Vector3, b: Vector3, c: Vector3, col: Color, outward: Vector3) -> void:
	if (b - a).cross(c - a).dot(outward) < 0.0:
		tri(a, c, b, col)
	else:
		tri(a, b, c, col)

func box_mm(mn: Vector3, mx: Vector3, col: Color, skip_bottom := false) -> void:
	box(Transform3D(Basis.IDENTITY, (mn + mx) * 0.5), mx - mn, col, skip_bottom)

func beam(a: Vector3, b: Vector3, w: float, h: float, col: Color, roll := 0.0) -> void:
	## A box running from a to b, w wide and h high.
	var d := b - a
	var l := d.length()
	if l < 0.001:
		return
	var z := d / l
	var up := Vector3.UP if absf(z.y) < 0.95 else Vector3.RIGHT
	var x := up.cross(z).normalized()
	var y := z.cross(x)
	var bs := Basis(x, y, z).rotated(z, roll)
	box(Transform3D(bs, (a + b) * 0.5), Vector3(w, h, l), col)

func cyl(xf: Transform3D, r0: float, r1: float, h: float, segs: int, col: Color, cap_top := true, cap_bottom := false, col_top := Color(-1, 0, 0)) -> void:
	## Cylinder standing on xf.origin along xf's Y, r0 at the foot and r1 at the top.
	if col_top.r < 0.0:
		col_top = col
	for i in segs:
		var a0 := TAU * float(i) / float(segs)
		var a1 := TAU * float(i + 1) / float(segs)
		var d0 := Vector3(cos(a0), 0, sin(a0))
		var d1 := Vector3(cos(a1), 0, sin(a1))
		var p0 := xf * (d0 * r0)
		var p1 := xf * (d1 * r0)
		var p2 := xf * (d1 * r1 + Vector3(0, h, 0))
		var p3 := xf * (d0 * r1 + Vector3(0, h, 0))
		var n0 := (xf.basis * d0).normalized()
		var n1 := (xf.basis * d1).normalized()
		# smooth shaded side: two triangles with per-vertex normals
		_tri_n(p1, p0, p3, n1, n0, n0, col, col, col_top)
		_tri_n(p1, p3, p2, n1, n0, n1, col, col_top, col_top)
		if cap_top and r1 > 0.001:
			tri_facing(xf * Vector3(0, h, 0), p2, p3, col_top, xf.basis.y)
		if cap_bottom:
			tri_facing(xf * Vector3.ZERO, p0, p1, col, -xf.basis.y)

func _tri_n(a: Vector3, b: Vector3, c: Vector3, na: Vector3, nb: Vector3, nc: Vector3, ca: Color, cb: Color, cc: Color) -> void:
	if (b - a).cross(c - a).dot(na + nb + nc) < 0.0:
		verts.append(a); verts.append(b); verts.append(c)
		norms.append(na); norms.append(nb); norms.append(nc)
		cols.append(ca); cols.append(cb); cols.append(cc)
	else:
		verts.append(a); verts.append(c); verts.append(b)
		norms.append(na); norms.append(nc); norms.append(nb)
		cols.append(ca); cols.append(cc); cols.append(cb)
	for _i in 3:
		uvs.append(Vector2.ZERO)
		uv2s.append(Vector2.ZERO)

func tube(pts: PackedVector3Array, radii: PackedFloat32Array, segs: int, col: Color, col_end := Color(-1, 0, 0)) -> void:
	## A bent tube through pts (trunks, branches, pipes, cables). Smooth shaded, open ends.
	if pts.size() < 2:
		return
	if col_end.r < 0.0:
		col_end = col
	var rings: Array[PackedVector3Array] = []
	var ring_n: Array[PackedVector3Array] = []
	var ref := Vector3.RIGHT
	for i in pts.size():
		var dir: Vector3
		if i == 0:
			dir = pts[1] - pts[0]
		elif i == pts.size() - 1:
			dir = pts[i] - pts[i - 1]
		else:
			dir = pts[i + 1] - pts[i - 1]
		if dir.length_squared() < 0.0000001:
			dir = Vector3.UP
		dir = dir.normalized()
		if absf(dir.dot(ref)) > 0.85:
			# pick the axis the tube runs least along, so the frame never collapses
			ref = Vector3.FORWARD if absf(dir.z) < absf(dir.y) else Vector3.UP
			if absf(dir.dot(ref)) > 0.85:
				ref = Vector3.RIGHT
		var x := dir.cross(ref).normalized()
		var y := x.cross(dir).normalized()
		var ring := PackedVector3Array()
		var rn := PackedVector3Array()
		for s in segs:
			var a := TAU * float(s) / float(segs)
			var n := x * cos(a) + y * sin(a)
			ring.append(pts[i] + n * radii[i])
			rn.append(n)
		rings.append(ring)
		ring_n.append(rn)
	for i in pts.size() - 1:
		var t0 := float(i) / float(pts.size() - 1)
		var t1 := float(i + 1) / float(pts.size() - 1)
		var c0 := col.lerp(col_end, t0)
		var c1 := col.lerp(col_end, t1)
		for s in segs:
			var s1 := (s + 1) % segs
			_tri_n(rings[i][s], rings[i][s1], rings[i + 1][s1], ring_n[i][s], ring_n[i][s1], ring_n[i + 1][s1], c0, c0, c1)
			_tri_n(rings[i][s], rings[i + 1][s1], rings[i + 1][s], ring_n[i][s], ring_n[i + 1][s1], ring_n[i + 1][s], c0, c1, c1)

func blob(center: Vector3, radii: Vector3, col: Color, rng: RandomNumberGenerator, rough := 0.25, basis := Basis.IDENTITY, smooth := false) -> void:
	## A lumpy low-poly stone or sack: an octahedron subdivided once with jittered corners. Flat shaded.
	var p: Array[Vector3] = [Vector3(1, 0, 0), Vector3(-1, 0, 0), Vector3(0, 1, 0), Vector3(0, -1, 0), Vector3(0, 0, 1), Vector3(0, 0, -1)]
	var faces: Array = [[0, 2, 4], [4, 2, 1], [1, 2, 5], [5, 2, 0], [4, 3, 0], [1, 3, 4], [5, 3, 1], [0, 3, 5]]
	var mid := {}
	var out: Array[Vector3] = []
	for v in p:
		out.append(v)
	var tris: Array = []
	for f: Array in faces:
		var m: Array[int] = []
		for e in 3:
			var i0: int = f[e]
			var i1: int = f[(e + 1) % 3]
			var key := Vector2i(mini(i0, i1), maxi(i0, i1))
			if not mid.has(key):
				mid[key] = out.size()
				out.append(((out[i0] + out[i1]) * 0.5).normalized())
			m.append(mid[key])
		tris.append([f[0], m[0], m[2]])
		tris.append([m[0], f[1], m[1]])
		tris.append([m[2], m[1], f[2]])
		tris.append([m[0], m[1], m[2]])
	for i in out.size():
		out[i] = center + basis * (out[i] * (1.0 + rng.randf_range(-rough, rough)) * radii)
	if smooth:
		for t: Array in tris:
			var a: Vector3 = out[t[0]]
			var b: Vector3 = out[t[1]]
			var c: Vector3 = out[t[2]]
			_tri_n(a, b, c, (a - center).normalized(), (b - center).normalized(), (c - center).normalized(), col, col, col)
		return
	for t: Array in tris:
		var shade := rng.randf_range(0.88, 1.08)
		tri_facing(out[t[0]], out[t[1]], out[t[2]], Color(col.r * shade, col.g * shade, col.b * shade, col.a), (out[t[0]] + out[t[1]] + out[t[2]]) / 3.0 - center)

func lathe(xf: Transform3D, profile: PackedVector2Array, segs: int, col: Color, cols_ring: PackedColorArray = PackedColorArray(), cap_top := true) -> void:
	## Turned shape standing on xf.origin: profile is (radius, height) from the foot up. Smooth round, hard between rings.
	for i in profile.size() - 1:
		var a := profile[i]
		var b := profile[i + 1]
		var ca := cols_ring[i] if cols_ring.size() > i else col
		var cb := cols_ring[i + 1] if cols_ring.size() > i + 1 else col
		var slope := Vector2(b.y - a.y, a.x - b.x).normalized()  # outward-up normal in (r, y)
		for s in segs:
			var a0 := TAU * float(s) / float(segs)
			var a1 := TAU * float(s + 1) / float(segs)
			var d0 := Vector3(cos(a0), 0, sin(a0))
			var d1 := Vector3(cos(a1), 0, sin(a1))
			var n0 := (xf.basis * (d0 * slope.x + Vector3.UP * slope.y)).normalized()
			var n1 := (xf.basis * (d1 * slope.x + Vector3.UP * slope.y)).normalized()
			var p0 := xf * (d0 * a.x + Vector3.UP * a.y)
			var p1 := xf * (d1 * a.x + Vector3.UP * a.y)
			var p2 := xf * (d1 * b.x + Vector3.UP * b.y)
			var p3 := xf * (d0 * b.x + Vector3.UP * b.y)
			if a.x > 0.0005:
				_tri_n(p0, p1, p2, n0, n1, n1, ca, ca, cb)
			if b.x > 0.0005:
				_tri_n(p0, p2, p3, n0, n1, n0, ca, cb, cb)
	if cap_top:
		var top := profile[profile.size() - 1]
		if top.x > 0.001:
			var ct := cols_ring[profile.size() - 1] if cols_ring.size() >= profile.size() else col
			for s in segs:
				var a0 := TAU * float(s) / float(segs)
				var a1 := TAU * float(s + 1) / float(segs)
				tri_facing(xf * Vector3(0, top.y, 0), xf * Vector3(cos(a0) * top.x, top.y, sin(a0) * top.x), xf * Vector3(cos(a1) * top.x, top.y, sin(a1) * top.x), ct, xf.basis.y)

func cut(box: AABB) -> void:
	## Drops every triangle with a corner inside the box.
	var keep := PackedInt32Array()
	for t in verts.size() / 3:
		if not (box.has_point(verts[t * 3]) or box.has_point(verts[t * 3 + 1]) or box.has_point(verts[t * 3 + 2])):
			keep.append(t)
	if keep.size() * 3 == verts.size():
		return
	var v := PackedVector3Array(); var n := PackedVector3Array(); var c := PackedColorArray(); var u := PackedVector2Array(); var u2 := PackedVector2Array()
	for t in keep:
		for k in 3:
			v.append(verts[t * 3 + k]); n.append(norms[t * 3 + k]); c.append(cols[t * 3 + k]); u.append(uvs[t * 3 + k]); u2.append(uv2s[t * 3 + k])
	verts = v; norms = n; cols = c; uvs = u; uv2s = u2

func commit() -> ArrayMesh:
	var arr := []
	arr.resize(Mesh.ARRAY_MAX)
	arr[Mesh.ARRAY_VERTEX] = verts
	arr[Mesh.ARRAY_NORMAL] = norms
	arr[Mesh.ARRAY_COLOR] = cols
	arr[Mesh.ARRAY_TEX_UV] = uvs
	arr[Mesh.ARRAY_TEX_UV2] = uv2s
	var m := ArrayMesh.new()
	m.add_surface_from_arrays(Mesh.PRIMITIVE_TRIANGLES, arr)
	return m
