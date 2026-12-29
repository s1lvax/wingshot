class_name ArchBreach
extends RefCounted
## The broken edge of a hole knocked through a wall. The map's boxes end in big square steps; what is seen is
## masonry: the clean edge is cut back a hand (see ArchMesher.torn) and rebuilt brick by brick with an uneven line
## that leans across each step, some bricks hanging out, some gone, the plaster round them fallen off, and what
## came down lying at the foot. Nothing seen is ever more than REACH from the box that stops a player or a bullet.

const REACH := 0.1
const COURSE := 0.075

var _m: ArchMesher
var _sf: ArchSurface
var _sp: ArchSpatial
var _holes: Array[Dictionary] = []

func _init(data: Dictionary, surface: ArchSurface, mesher: ArchMesher, spatial: ArchSpatial) -> void:
	_m = mesher
	_sf = surface
	_sp = spatial
	for h: Dictionary in data.get("breaches", []):
		var mn := ArchBuildings.v3(h["min"])
		var mx := ArchBuildings.v3(h["max"])
		var axis := 0 if mx.x - mn.x < mx.z - mn.z else 2
		if (mx.x - mn.x if axis == 0 else mx.z - mn.z) > 0.65 or mx.y - mn.y < 1.0:
			continue # a hole in a floor or a roof
		var t0 := mn.x if axis == 0 else mn.z
		var t1 := mx.x if axis == 0 else mx.z
		var walls: Array[Rect2] = []
		for b: Dictionary in data.get("boxes", []):
			if str(b.get("kind", "")) != "wall":
				continue
			var a := ArchBuildings.v3(b["min"])
			var c := ArchBuildings.v3(b["max"])
			if absf((a.x if axis == 0 else a.z) - t0) > 0.01 or absf((c.x if axis == 0 else c.z) - t1) > 0.01:
				continue
			var u0 := a.z if axis == 0 else a.x
			var u1 := c.z if axis == 0 else c.x
			if u1 < (mn.z if axis == 0 else mn.x) - 0.5 or u0 > (mx.z if axis == 0 else mx.x) + 0.5 or c.y < mn.y - 0.5 or a.y > mx.y + 0.5:
				continue
			walls.append(Rect2(u0, a.y, u1 - u0, c.y - a.y))
		var hole := {"id": str(h["id"]), "building": str(h.get("building", "")), "axis": axis, "t0": t0, "t1": t1, "walls": walls,
			"open": Rect2(mn.z if axis == 0 else mn.x, mn.y, (mx.z - mn.z) if axis == 0 else (mx.x - mn.x), mx.y - mn.y)}
		hole["edges"] = _edges(hole)
		_holes.append(hole)
		var strips: Array[AABB] = []
		for e: Dictionary in hole["edges"]:
			strips.append(_strip(hole, e))
		_m.tear(strips)

func _solid(h: Dictionary, u: float, y: float) -> bool:
	for r: Rect2 in h["walls"]:
		if u > r.position.x and u < r.end.x and y > r.position.y and y < r.end.y:
			return true
	return false

## Every straight run where the wall meets the hole: along y at u = at ("up") or along u at y = at, `side` the way
## from the wall into the hole, and at each end whether the wall turns into the hole (+1: the hole is filled there)
## or away from it (-1: the corner is knocked off) or simply stops (0).
func _edges(h: Dictionary) -> Array[Dictionary]:
	var open: Rect2 = h["open"]
	var us := [open.position.x, open.end.x]
	var ys := [open.position.y, open.end.y]
	for r: Rect2 in h["walls"]:
		us.append_array([r.position.x, r.end.x])
		ys.append_array([r.position.y, r.end.y])
	us.sort()
	ys.sort()
	var out: Array[Dictionary] = []
	for upright: bool in [true, false]:
		var lines: Array = us if upright else ys
		var cuts: Array = ys if upright else us
		var done := -INF
		for at: float in lines:
			if at - done < 0.005:
				continue
			done = at
			for side: float in [-1.0, 1.0]:
				var from := NAN
				for i in cuts.size():
					var live := false
					if i < cuts.size() - 1 and cuts[i + 1] - cuts[i] > 0.001:
						var mid: float = (cuts[i] + cuts[i + 1]) * 0.5
						var hole := Vector2(at + side * 0.02, mid) if upright else Vector2(mid, at + side * 0.02)
						var wall := Vector2(at - side * 0.02, mid) if upright else Vector2(mid, at - side * 0.02)
						live = open.has_point(hole) and not _solid(h, hole.x, hole.y) and _solid(h, wall.x, wall.y)
					elif i < cuts.size() - 1:
						continue
					if live and is_nan(from):
						from = cuts[i]
					elif not live and not is_nan(from):
						out.append({"up": upright, "at": at, "side": side, "a": from, "b": cuts[i],
							"ca": _corner(h, upright, at, side, from, -1.0), "cb": _corner(h, upright, at, side, cuts[i], 1.0)})
						from = NAN
	return out

func _corner(h: Dictionary, upright: bool, at: float, side: float, end: float, way: float) -> float:
	var beyond := end + way * 0.02
	var ahead := _solid(h, at + side * 0.02, beyond) if upright else _solid(h, beyond, at + side * 0.02)
	var behind := _solid(h, at - side * 0.02, beyond) if upright else _solid(h, beyond, at - side * 0.02)
	if ahead:
		return 1.0
	return 0.0 if behind else (0.6 if upright and way < 0.0 else -1.0)

## The hand's breadth of clean wall behind an edge that is not drawn.
func _strip(h: Dictionary, e: Dictionary) -> AABB:
	var lo: float = minf(e["at"], e["at"] - e["side"] * REACH)
	var a := Vector3(0, e["a"], 0) if e["up"] else Vector3(0, lo, 0)
	var s := Vector3(0, e["b"] - e["a"], 0) if e["up"] else Vector3(0, REACH, 0)
	var u: float = lo if e["up"] else e["a"]
	var w: float = REACH if e["up"] else e["b"] - e["a"]
	if h["axis"] == 0:
		return AABB(Vector3(h["t0"], a.y, u), Vector3(h["t1"] - h["t0"], s.y, w))
	return AABB(Vector3(u, a.y, h["t0"]), Vector3(w, s.y, h["t1"] - h["t0"]))

## A block between u0..u1, y0..y1 through the whole wall, standing `d0` and `d1` proud of its two faces.
func _block(h: Dictionary, u0: float, u1: float, y0: float, y1: float, d0: float, d1: float, skin: ArchSkin, turn: float = 0.0) -> void:
	var t0: float = h["t0"] - d0
	var t1: float = h["t1"] + d1
	var c := Vector3((t0 + t1) * 0.5, (y0 + y1) * 0.5, (u0 + u1) * 0.5)
	var s := Vector3(t1 - t0, y1 - y0, u1 - u0)
	if h["axis"] == 2:
		c = Vector3(c.z, c.y, c.x)
		s = Vector3(s.z, s.y, s.x)
	if turn == 0.0:
		_m.box(c - s * 0.5, c + s * 0.5, skin)
	else:
		_m.framed_box(c, s, Basis(Vector3(1, 0, 0) if h["axis"] == 0 else Vector3(0, 0, 1), turn), skin)

func build(shells: Dictionary) -> void:
	for h: Dictionary in _holes:
		var r := ArchSurface.rng("breach:" + str(h["id"]))
		var shell: ArchBuildings.Shell = shells.get(h["building"])
		var core := shell.broken if shell != null else _sf.skin("granite", Color(0.92, 0.9, 0.86), r.randf(), {"damp": 0.7})
		var brick := shell == null or core.key.begins_with("granite") == false
		var skins: Array[ArchSkin] = [core, core, core, _sf.skin("brick" if brick else "stone", Color(0.86, 0.82, 0.78), r.randf(), {"damp": 0.6})]
		_m.ledge = 1000.0
		_m.ground = (h["open"] as Rect2).position.y
		for e: Dictionary in h["edges"]:
			_edge(h, e, skins, r)
			if e["up"] and absf(float(e["a"]) - _m.ground) < 0.05 and not _m.lean:
				_fallen(h, e, skins, r)

func _edge(h: Dictionary, e: Dictionary, skins: Array[ArchSkin], r: RandomNumberGenerator) -> void:
	var length: float = e["b"] - e["a"]
	var wave := r.randf() * TAU
	# On Low the edge is a plain band of masonry, and only what sticks out of it is built, near by
	var least := -REACH + 0.005
	if _m.lean:
		least = -0.02
		var lo: float = minf(e["at"] - e["side"] * 0.02, e["at"] - e["side"] * REACH)
		var hi: float = maxf(e["at"] - e["side"] * 0.02, e["at"] - e["side"] * REACH)
		if e["up"]:
			_block(h, lo, hi, e["a"], e["b"], 0.0, 0.0, skins[0])
		else:
			_block(h, e["a"], e["b"], lo, hi, 0.0, 0.0, skins[0])
		_m.detail = true
	var at: float = e["a"]
	while at < float(e["b"]) - 0.001:
		# brick, or on a wall of cut granite the broken ends of its blocks
		var size := COURSE if e["up"] else 0.1 + r.randf() * 0.13
		if h["building"] == "":
			size = 0.13 + r.randf() * 0.17
		var to := minf(e["b"], at + size)
		if float(e["b"]) - to < 0.03:
			to = e["b"]
		var t: float = ((at + to) * 0.5 - float(e["a"])) / length
		# the line leans from one corner to the other, wanders on a long run, and no two bricks agree
		var lean := lerpf(e["ca"], e["cb"], smoothstep(0.0, 1.0, t)) * 0.075
		if length > 0.9:
			lean = lean * absf(t * 2.0 - 1.0) + sin(wave + (at - float(e["a"])) * 4.3) * 0.055
		var reach := clampf(lean + (r.randf() - 0.5) * 0.09, least, REACH)
		var tip: float = e["at"] + e["side"] * reach
		# how far back the plaster is off: teeth of brick running into the wall
		var root: float = e["at"] - e["side"] * (REACH + 0.02 + r.randf() * r.randf() * 0.42)
		var lo := minf(tip, root)
		var hi := maxf(tip, root)
		var d0 := 0.004 + r.randf() * 0.014
		var d1 := 0.004 + r.randf() * 0.014
		var skin := skins[r.randi() % skins.size()]
		if e["up"]:
			_block(h, lo, hi, at, to, d0, d1, skin)
		else:
			_block(h, at, to, lo, hi, d0, d1, skin)
		# here and there a half brick turned in its bed
		if r.randf() < 0.16:
			var c: float = e["at"] + e["side"] * minf(reach + 0.01, REACH - 0.05)
			var mid := (at + to) * 0.5
			var deep: float = (float(h["t1"]) - float(h["t0"])) * (0.2 + r.randf() * 0.35)
			var q := h.duplicate()
			if r.randf() < 0.5:
				q["t1"] = float(h["t0"]) + deep
			else:
				q["t0"] = float(h["t1"]) - deep
			var half := Vector2(0.06, 0.034)
			var turn := (r.randf() - 0.5) * 0.9
			if e["up"]:
				_block(q, c - half.x, c + half.x, mid - half.y, mid + half.y, 0.012, 0.012, skins[3], turn)
			else:
				_block(q, mid - half.y, mid + half.y, c - half.x, c + half.x, 0.012, 0.012, skins[3], turn)
		at = to
	_m.detail = false

## What came out of the hole: a low spill of rubble round the foot of the jamb, through the opening and out on both
## sides of the wall, with broken bricks lying on it and rolled off it. Shin high at the most: nothing to hide
## behind or trip on.
func _fallen(h: Dictionary, e: Dictionary, skins: Array[ArchSkin], r: RandomNumberGenerator) -> void:
	var g := _m.ground
	var plaster := _sf.skin("plaster", Color("#d8cdb6"), r.randf(), {"wear": 0.7})
	var foot: float = e["at"] - e["side"] * 0.1
	var mid := (float(h["t0"]) + float(h["t1"])) * 0.5
	var wide := 0.72                                              # along the wall
	var deep := (float(h["t1"]) - float(h["t0"])) * 0.5 + 0.5      # out from it
	var high := 0.24
	var at := func(u: float, t: float, y: float) -> Vector3:
		return Vector3(t, y, u) if h["axis"] == 0 else Vector3(u, y, t)
	var heap := _sf.skin("rubble", Color.WHITE, r.randf(), {"damp": 0.6})
	var n := 10
	var rim: Array[Vector3] = []
	var ring: Array[Vector3] = []
	for i in n:
		var a := TAU * (float(i) + (r.randf() - 0.5) * 0.5) / float(n)
		var far := 0.8 + r.randf() * 0.3
		var p: Vector3 = at.call(foot + cos(a) * wide * far, mid + sin(a) * deep * far, g)
		while far > 0.2 and absf(_sp.floor_below(p.x, g + 0.4, p.z) - g) > 0.02 and _sp.solid_at(p.x, g + 0.08, p.z) < 0:
			far -= 0.2
			p = at.call(foot + cos(a) * wide * far, mid + sin(a) * deep * far, g)
		rim.append(p + Vector3(0, 0.002, 0))
		ring.append(at.call(foot + cos(a) * wide * far * 0.5, mid + sin(a) * deep * far * 0.5, g + high * (0.5 + r.randf() * 0.3)))
	var top: Vector3 = at.call(foot, mid, g + high)
	for i in n:
		var j := (i + 1) % n
		for t: Array in [[top, ring[i], ring[j]], [ring[i], rim[i], rim[j]], [ring[i], rim[j], ring[j]]]:
			if ((t[1] as Vector3) - (t[0] as Vector3)).cross((t[2] as Vector3) - (t[0] as Vector3)).y > 0.0:
				_m.tri(t[0], t[1], t[2], heap)
			else:
				_m.tri(t[0], t[2], t[1], heap)
	for i in 22:
		var near := r.randf() * r.randf()
		var u: float = e["at"] + e["side"] * (near * 0.9 - 0.25)
		var out := 0.06 + r.randf() * r.randf() * 0.75
		var t: float = (h["t1"] + out) if r.randf() < 0.5 else (h["t0"] - out)
		if e["side"] * (u - float(e["at"])) > 0.12 and r.randf() < 0.4:
			t = lerpf(h["t0"], h["t1"], r.randf())
		var p: Vector3 = at.call(u, t, g)
		if absf(_sp.floor_below(p.x, g + 0.4, p.z) - g) > 0.02 or _sp.solid_at(p.x, g + 0.08, p.z) >= 0:
			continue
		var s := Vector3(0.09 + r.randf() * 0.13, 0.05 + r.randf() * 0.05, 0.07 + r.randf() * 0.06)
		var skin := plaster if r.randf() < 0.25 else skins[r.randi() % skins.size()]
		p.y = g + s.y * 0.4 + high * 0.8 * maxf(0.0, 1.0 - Vector2((u - foot) / wide, (t - mid) / deep).length())
		_m.framed_box(p, s, Basis.from_euler(Vector3((r.randf() - 0.5) * 0.5, r.randf() * TAU, (r.randf() - 0.5) * 0.5)), skin)
