class_name ArchLandmarks
extends RefCounted
## The parts of a map that are one of a kind: the iron-and-glass roofs of the market hall and the station (partly
## fallen), and the street furniture set into the ground: tram rails, kerb stones, drains, the quay edge.

var _map_id: String
var _data: Dictionary
var _sf: ArchSurface
var _m: ArchMesher
var _sp: ArchSpatial
var _b: ArchBuildings
var _glass_boxes: Array = []
var _panes := SurfaceTool.new()
var _pane_count := 0

func _init(map_id: String, data: Dictionary, surface: ArchSurface, mesher: ArchMesher, spatial: ArchSpatial, buildings: ArchBuildings) -> void:
	_map_id = map_id
	_data = data
	_sf = surface
	_m = mesher
	_sp = spatial
	_b = buildings
	_panes.begin(Mesh.PRIMITIVE_TRIANGLES)

func glass(b: Dictionary) -> void:
	_glass_boxes.append(b)

func build(_ground: ArchGround) -> void:
	for b: Dictionary in _glass_boxes:
		_glass_roof(ArchBuildings.v3(b["min"]), ArchBuildings.v3(b["max"]), str(b["id"]))
	_kerbs()
	_arches()
	if _map_id == "ribeira":
		_ribeira()
	_m.ground = -1000.0
	_m.ledge = 1000.0
	_m.detail = false

# --- helpers -----------------------------------------------------------------------------------------------------

## A bar from a to b, `w` wide and `h` deep.
func _beam(a: Vector3, b: Vector3, w: float, h: float, skin: ArchSkin) -> void:
	var x := b - a
	var length := x.length()
	if length < 0.01:
		return
	x /= length
	var side := x.cross(Vector3.UP)
	if side.length() < 0.01:
		side = Vector3.RIGHT
	side = side.normalized()
	var upv := side.cross(x).normalized()
	_m.framed_box((a + b) * 0.5, Vector3(length, h, w), Basis(x, upv, side), skin)

## A flat strip let into the ground, drawn only where the ground is there and nothing stands on it.
## A piece of different paving laid on a floor, cut into squares; each square only where the floor is really
## there at that height with nothing standing on it. `lift` is millimetres: nothing to trip on.
func _paving(x0: float, x1: float, z0: float, z1: float, y: float, lift: float, skin: ArchSkin) -> void:
	_m.ground = -1000.0
	_m.ledge = 1000.0
	var x := x0
	while x < x1 - 0.001:
		var xe := minf(x1, x + 2.0)
		var z := z0
		while z < z1 - 0.001:
			var ze := minf(z1, z + 2.0)
			var ok := true
			for px: float in [x + 0.02, xe - 0.02]:
				for pz: float in [z + 0.02, ze - 0.02]:
					if absf(_sp.floor_below(px, y + 0.4, pz) - y) > 0.01 or _sp.solid_at(px, y + 0.05, pz) >= 0:
						ok = false
			if ok:
				_m.rect(1, 1, y + lift, x, xe, z, ze, skin)
			z = ze
		x = xe

## Two big floors that were one flat sheet of slabs, the quay and the viewpoint: a pavement of white mosaic at
## the foot of the houses, a kerb and a gutter with iron drain covers, setts along the water, and the patches of
## forty years of repairs before anyone left.
func _ground_breakup() -> void:
	var r := ArchSurface.rng("paving")
	var mosaic := _sf.skin("calcada", Color.WHITE, 0.31)
	var dark := _sf.skin("calcada_dark", Color.WHITE, 0.52)
	var kerb := _sf.skin("granite", Color(1.12, 1.1, 1.05), 0.36, {"damp": 0.6})
	var setts := _sf.skin("cobble", Color(0.96, 0.94, 0.9), 0.63, {"damp": 0.7})
	var grate := _sf.skin("metal_tread", Color("#3c403e"), 0.4, {"wear": 0.8})
	var mends: Array[ArchSkin] = [
		_sf.skin("cracked", Color("#8b8880"), 0.2), _sf.skin("asphalt", Color.WHITE, 0.7),
		_sf.skin("cobble", Color(0.82, 0.8, 0.77), 0.15, {"damp": 0.8}), _sf.skin("concrete", Color("#a6a297"), 0.45),
	]
	# --- the quay (y 0, x -44..44, z 44..54): pavement, kerb, gutter, roadway, setts at the water
	_paving(-44.0, 44.0, 44.0, 45.6, 0.0, 0.006, mosaic)
	_paving(-44.0, 44.0, 45.6, 45.9, 0.0, 0.012, kerb)
	_paving(-44.0, 44.0, 45.9, 46.2, 0.0, 0.004, dark)
	_paving(-44.0, 44.0, 51.6, 53.3, 0.0, 0.005, setts)
	var gx := -40.0
	while gx < 42.0:
		_paving(gx, gx + 0.62, 45.86, 46.24, 0.0, 0.016, grate)
		gx += 11.0 + r.randf() * 3.0
	for i in 16:
		var px := -42.0 + r.randf() * 82.0
		var pz := 46.6 + r.randf() * 3.6
		_paving(px, px + 1.2 + r.randf() * 2.6, pz, pz + 0.8 + r.randf() * 1.4, 0.0, 0.007 + 0.001 * float(i % 3), mends[i % mends.size()])
	# --- the viewpoint (y 3.2, x -34..42, z -59.6..-45): a mosaic border with a dark line, a cross-walk of setts,
	# a gutter along the houses, repairs
	var y := 3.2
	_paving(-34.0, 42.0, -46.5, -45.0, y, 0.006, mosaic)
	_paving(-34.0, 42.0, -46.8, -46.5, y, 0.012, kerb)
	_paving(-34.0, 42.0, -47.1, -46.8, y, 0.004, dark)
	_paving(-34.0, 42.0, -59.6, -58.2, y, 0.006, mosaic)
	_paving(-34.0, 42.0, -58.2, -57.95, y, 0.007, dark)
	for cx: float in [-22.0, -3.0, 16.0, 33.0]:
		_paving(cx, cx + 1.6, -57.95, -47.1, y, 0.005, setts)
	gx = -30.0
	while gx < 40.0:
		_paving(gx, gx + 0.62, -47.14, -46.76, y, 0.016, grate)
		gx += 12.0 + r.randf() * 3.0
	for i in 14:
		var px := -32.0 + r.randf() * 70.0
		var pz := -57.4 + r.randf() * 8.6
		_paving(px, px + 1.2 + r.randf() * 2.4, pz, pz + 0.8 + r.randf() * 1.3, y, 0.008 + 0.001 * float(i % 3), mends[(i + 1) % mends.size()])

func _strip(x0: float, x1: float, z0: float, z1: float, y: float, lift: float, skin: ArchSkin) -> void:
	var along_x := x1 - x0 > z1 - z0
	var a := x0 if along_x else z0
	var b := x1 if along_x else z1
	_m.ground = -1000.0
	_m.ledge = 1000.0
	var u := a
	while u < b - 0.001:
		var e := minf(b, u + 1.0)
		var cx := (u + e) * 0.5 if along_x else (x0 + x1) * 0.5
		var cz := (z0 + z1) * 0.5 if along_x else (u + e) * 0.5
		if absf(_sp.floor_below(cx, y + 0.4, cz) - y) < 0.02 and _sp.solid_at(cx, y + 0.1, cz) < 0:
			if along_x:
				_m.rect(1, 1, y + lift, u, e, z0, z1, skin)
			else:
				_m.rect(1, 1, y + lift, x0, x1, u, e, skin)
		u = e

## A lattice girder from a to b (level), `depth` deep below them: the iron of the market and the station.
func _girder(a: Vector3, b: Vector3, depth: float, skin: ArchSkin, gap0: float = 1.0, gap1: float = 0.0) -> void:
	var length := (b - a).length()
	var dirv := (b - a) / length
	var dn := Vector3(0, depth, 0)
	var n := maxi(2, int(round(length / 1.6)))
	if _m.lean:
		# the two booms in one piece each, up to the stretch that is gone
		for part: Vector2 in ([Vector2(0, gap0), Vector2(gap1, 1)] if gap1 > gap0 else [Vector2(0, 1)]):
			if part.y - part.x > 0.02:
				_beam(a + dirv * (length * part.x), a + dirv * (length * part.y), 0.1, 0.1, skin)
				_beam(a + dirv * (length * part.x) - dn, a + dirv * (length * part.y) - dn, 0.1, 0.08, skin)
	for k in n:
		var t0 := float(k) / float(n)
		var t1 := float(k + 1) / float(n)
		# a stretch lost in the fall
		if gap1 > gap0 and (t0 + t1) * 0.5 > gap0 and (t0 + t1) * 0.5 < gap1:
			continue
		var p0 := a + dirv * (length * t0)
		var p1 := a + dirv * (length * t1)
		if not _m.lean:
			_beam(p0, p1, 0.1, 0.1, skin)
			_beam(p0 - dn, p1 - dn, 0.1, 0.08, skin)
		_m.detail = true
		_beam(p0, p0 - dn, 0.05, 0.05, skin)
		if k % 2 == 0:
			_beam(p0 - dn, p1, 0.045, 0.045, skin)
		else:
			_beam(p0, p1 - dn, 0.045, 0.045, skin)
		_m.detail = false

## The masonry between an arch and the square head of its opening. axis 0: the wall is a plane of x between
## p0 and p1, the opening runs along z from u0 to u1. Stays in the top corners, above head height.
func _arch_fill(axis: int, p0: float, p1: float, u0: float, u1: float, spring: float, top: float, skin: ArchSkin) -> void:
	var n := 8 if _m.lean else 10
	_m.ground = -1000.0
	_m.ledge = 1000.0
	var rise := top - spring
	for k in n:
		var ta := float(k) / float(n)
		var tb := float(k + 1) / float(n)
		if _m.lean:
			# fewer pieces, spread evenly round the curve: never more than 4 cm off it
			ta = 0.5 - 0.5 * cos(PI * ta)
			tb = 0.5 - 0.5 * cos(PI * tb)
		var ua := lerpf(u0, u1, ta)
		var ub := lerpf(u0, u1, tb)
		var ya := spring + rise * sqrt(maxf(0.0, 1.0 - pow(2.0 * ta - 1.0, 2.0)))
		var yb := spring + rise * sqrt(maxf(0.0, 1.0 - pow(2.0 * tb - 1.0, 2.0)))
		# the faces follow the curve at both ends of each piece: no gap on the falling half
		if axis == 0:
			_m.quad(Vector3(p1, yb, ub), Vector3(p1, ya, ua), Vector3(p1, top, ua), Vector3(p1, top, ub), skin)
			_m.quad(Vector3(p0, ya, ua), Vector3(p0, yb, ub), Vector3(p0, top, ub), Vector3(p0, top, ua), skin)
			_m.quad(Vector3(p0, ya, ua), Vector3(p1, ya, ua), Vector3(p1, yb, ub), Vector3(p0, yb, ub), skin)
		else:
			_m.quad(Vector3(ua, ya, p1), Vector3(ub, yb, p1), Vector3(ub, top, p1), Vector3(ua, top, p1), skin)
			_m.quad(Vector3(ub, yb, p0), Vector3(ua, ya, p0), Vector3(ua, top, p0), Vector3(ub, top, p0), skin)
			_m.quad(Vector3(ub, yb, p0), Vector3(ub, yb, p1), Vector3(ua, ya, p1), Vector3(ua, ya, p0), skin)

## A barrel vault under a flat ceiling: brick, springing from the walls. The vault runs along z between z0 and z1.
func _vault(x0: float, x1: float, z0: float, z1: float, spring: float, crown: float, skin: ArchSkin) -> void:
	var n := _m.pieces(12)
	_m.ground = -1000.0
	_m.ledge = 1000.0
	for k in n:
		var a0 := PI * float(k) / float(n)
		var a1 := PI * float(k + 1) / float(n)
		var xa := (x0 + x1) * 0.5 - cos(a0) * (x1 - x0) * 0.5
		var xb := (x0 + x1) * 0.5 - cos(a1) * (x1 - x0) * 0.5
		var ya := spring + sin(a0) * (crown - spring)
		var yb := spring + sin(a1) * (crown - spring)
		var z := z0
		while z < z1 - 0.001:
			var e := minf(z1, z + 2.4)
			_m.quad(Vector3(xa, ya, z), Vector3(xb, yb, z), Vector3(xb, yb, e), Vector3(xa, ya, e), skin)
			z = e
		# the ends: the wall carried up to the curve
		for zz: float in [z0, z1]:
			var top := crown + 0.02
			if zz == z0:
				_m.quad(Vector3(xa, ya, zz), Vector3(xb, yb, zz), Vector3(xb, top, zz), Vector3(xa, top, zz), skin)
			else:
				_m.quad(Vector3(xb, yb, zz), Vector3(xa, ya, zz), Vector3(xa, top, zz), Vector3(xb, top, zz), skin)

# --- every map ---------------------------------------------------------------------------------------------------

## A band of granite slabs along the foot of every house front, with an iron drain here and there.
func _kerbs() -> void:
	var slab := _sf.skin("granite_slab", Color(1.12, 1.1, 1.05) if not _sf.arid else Color(1.45, 1.22, 0.88), 0.31)
	var grate := _sf.skin("metal_tread", Color("#3c3d3a"), 0.6, {"wear": 0.8})
	for s: ArchBuildings.Shell in _b.shells.values():
		for side: String in s.fronts:
			var f: ArchBuildings.Front = s.fronts[side]
			var w := f.wall
			var u := w.u0
			var k := 0
			while u < w.u1 - 0.01:
				var e := minf(w.u1, u + 1.0)
				var um := (u + e) * 0.5
				var p := w.at(um, 0.0, 0.3)
				var g := _sp.street(p.x, p.z, w.y0, w.y1)
				k += 1
				if not is_nan(g) and absf(_sp.floor_below(p.x, g + 0.3, p.z) - g) < 0.02 and _sp.solid_at(p.x, g + 0.15, p.z) < 0:
					var q := w.at(um, 0.0, 0.52)
					if absf(_sp.floor_below(q.x, g + 0.3, q.z) - g) < 0.02:
						var a := w.at(u, g + 0.004, 0.05)
						var c := w.at(e, g + 0.004, 0.55)
						_m.ground = -1000.0
						_m.rect(1, 1, g + 0.004, minf(a.x, c.x), maxf(a.x, c.x), minf(a.z, c.z), maxf(a.z, c.z), slab)
						if k % 11 == 5:
							var ga := w.at(u + 0.25, 0.0, 0.14)
							var gc := w.at(e - 0.25, 0.0, 0.46)
							_m.rect(1, 1, g + 0.007, minf(ga.x, gc.x), maxf(ga.x, gc.x), minf(ga.z, gc.z), maxf(ga.z, gc.z), grate)
				u = e

## Real arch openings get their curve: masonry in the top corners of the square hole.
func _arches() -> void:
	for o: Dictionary in _data.get("openings", []):
		if str(o.get("kind", "")) != "arch":
			continue
		var mn := ArchBuildings.v3(o["min"])
		var mx := ArchBuildings.v3(o["max"])
		if mx.y - mn.y < 2.75 and not o.has("rise"):
			continue
		var s: ArchBuildings.Shell = _b.shells.get(str(o.get("building", "")))
		var skin := s.trim if s != null else _sf.skin("granite", Color.WHITE, 0.5)
		var rise := minf(0.55, mx.y - mn.y - 2.35)
		# a round arch says how high it rises: its corners are then real stone in the map's boxes, and the masonry
		# drawn here lies a hair outside them
		var out := 0.0
		if o.has("rise"):
			rise = float(o["rise"])
			out = 0.004
		if mx.x - mn.x < mx.z - mn.z:
			_arch_fill(0, mn.x - out, mx.x + out, mn.z, mx.z, mx.y - rise, mx.y, skin)
		else:
			_arch_fill(2, mn.z - out, mx.z + out, mn.x, mx.x, mx.y - rise, mx.y, skin)

# --- Ribeira -----------------------------------------------------------------------------------------------------

func _ribeira() -> void:
	_ground_breakup()
	var steel := _sf.skin("metal", Color("#55524c"), 0.2, {"wear": 0.85})
	var setts := _sf.skin("granite_slab", Color(0.95, 0.93, 0.9), 0.77)
	# the tram line: up the alley, through the arch and out along the quay
	for rx: float in [32.25, 33.25]:
		_strip(rx - 0.24, rx + 0.24, 6.5, 53.4, 0.0, 0.003, setts)
		_strip(rx - 0.045, rx - 0.012, 6.5, 53.4, 0.0, 0.012, steel)
		_strip(rx + 0.012, rx + 0.045, 6.5, 53.4, 0.0, 0.012, steel)
	# the quay: a coping of long stones at the water's edge, and iron rings to tie up to
	var coping := _sf.skin("granite", Color(1.15, 1.13, 1.08), 0.52, {"damp": 0.8})
	_strip(-44.0, 44.0, 53.3, 54.0, 0.0, 0.006, coping)
	var iron := _sf.skin("rust", Color.WHITE, 0.3)
	_m.detail = true
	var rxp := -40.0
	while rxp < 42.0:
		if absf(_sp.floor_below(rxp, 0.4, 53.65) - 0.0) < 0.02 and _sp.solid_at(rxp, 0.1, 53.65) < 0:
			var c := Vector3(rxp, 0.03, 53.68)
			for k in 10:
				var a0 := TAU * float(k) / 10.0
				var a1 := TAU * float(k + 1) / 10.0
				_beam(c + Vector3(cos(a0), 0, sin(a0)) * 0.12, c + Vector3(cos(a1), 0, sin(a1)) * 0.12, 0.028, 0.028, iron)
			_m.box(c + Vector3(-0.05, -0.03, -0.17), c + Vector3(0.05, 0.05, -0.09), iron)
		rxp += 7.3
	_m.detail = false
	# the arcade: arches between the piers, where the roof still stands
	var piers: Array[float] = []
	for b: Dictionary in _data.get("boxes", []):
		if str(b["id"]).begins_with("arcada_pilar") and float(b["max"]["y"]) >= 2.7:
			piers.append(float(b["min"]["z"]))
	piers.sort()
	var gran := _sf.skin("granite", Color(1.1, 1.08, 1.03), 0.41)
	for i in piers.size() - 1:
		var za := piers[i] + 0.7
		var zb := piers[i + 1]
		if zb - za > 6.0 or _sp.ceil_above(-33.65, 2.0, (za + zb) * 0.5) > 3.0:
			continue
		_arch_fill(0, -34.0, -33.3, za, zb, 2.28, 2.7, gran)
	# the cellar: brick vaults over the tunnel and the chamber
	var brick := _sf.skin("brick", Color.WHITE, 0.23, {"damp": 0.75, "dry": 1.0})
	_vault(18.5, 21.5, -9.0, 5.4, 1.15, 2.0, brick)
	_vault(16.0, 23.0, -16.0, -9.0, 1.1, 2.0, brick)
	_cellar()
	# the market hall: lattice girders across under the glass, broken where the roof came down
	var green := _sf.skin("metal", Color("#5f7468"), 0.44, {"wear": 0.7})
	for gx: float in [-43.0, -40.0, -37.0, -34.0, -31.0, -28.0, -25.0, -22.0, -19.0]:
		var broken := gx > -41.6 and gx < -32.4
		_girder(Vector3(gx, 11.58, -36.0), Vector3(gx, 11.58, -12.0), 0.95, green, (9.0 / 24.0) if broken else 1.0, (19.0 / 24.0) if broken else 0.0)
	for gz: float in [-36.0 + 0.1, -12.0 - 0.1]:
		_beam(Vector3(-46.0, 10.55, gz), Vector3(-16.0, 10.55, gz), 0.14, 0.2, green)
	# brackets from the columns up to the gallery
	for b: Dictionary in _data.get("boxes", []):
		var id := str(b["id"])
		if id.begins_with("mercado_coluna") or id.begins_with("estacao_coluna"):
			var mn := ArchBuildings.v3(b["min"])
			var mx := ArchBuildings.v3(b["max"])
			var c := Vector3((mn.x + mx.x) * 0.5, mx.y, (mn.z + mx.z) * 0.5)
			_m.detail = true
			for d: Vector3 in [Vector3(1, 0, 0), Vector3(-1, 0, 0), Vector3(0, 0, 1), Vector3(0, 0, -1)]:
				if _sp.ceil_above(c.x + d.x * 0.8, mx.y - 0.3, c.z + d.z * 0.8) < mx.y + 0.3 or id.begins_with("estacao"):
					_beam(c + Vector3(0, -0.75, 0) + d * 0.12, c + Vector3(0, -0.06, 0) + d * 0.8, 0.05, 0.06, green)
					_beam(c + Vector3(0, -0.06, 0) + d * 0.1, c + Vector3(0, -0.06, 0) + d * 0.8, 0.05, 0.05, green)
			_m.detail = false
	# the station: girders over the platform from the columns to the back wall
	var blue := _sf.skin("metal", Color("#566a7c"), 0.61, {"wear": 0.7})
	_beam(Vector3(37.2, 9.8, -36.0), Vector3(37.2, 9.8, -6.0), 0.16, 0.26, blue)
	for gz: float in [-34.0, -30.0, -26.0, -22.0, -17.5, -13.0, -9.5]:
		var broken := gz > -22.3 and gz < -12.7
		_girder(Vector3(37.2, 9.88, gz), Vector3(47.0, 9.88, gz), 0.8, blue, 0.02 if broken else 1.0, 0.7 if broken else 0.0)
	_market_stalls(green)
	_station_fittings(steel, coping)
	_ticket_office_band()

## The wine cellar: stone ribs under the vault every few metres, a brick floor falling to a drain down the middle,
## and between the ribs the arched bays where the casks lie, three to a bay. The bays are a hand deep at most:
## nobody stands in one, nothing stops a shot.
func _cellar() -> void:
	var rib := _sf.skin("granite", Color(1.06, 1.04, 0.99), 0.4, {"damp": 0.6})
	var arch := _sf.skin("brick", Color(0.92, 0.88, 0.84), 0.61, {"damp": 0.6, "dry": 1.0})
	var dark := _sf.skin("stone", Color(0.2, 0.19, 0.18), 0.8, {"damp": 1.0})
	var oak := _sf.skin("wood", Color("#6a4a2e"), 0.35, {"wear": 0.5, "damp": 0.4})
	var end_grain := _sf.skin("wood", Color("#7d5c3a"), 0.72, {"wear": 0.7, "damp": 0.3})
	var hoop := _sf.skin("rust", Color(0.8, 0.78, 0.76), 0.5)
	var floor_brick := _sf.skin("brick", Color(0.78, 0.72, 0.68), 0.87, {"damp": 0.9})
	var gutter := _sf.skin("granite_slab", Color(0.7, 0.7, 0.68), 0.14, {"damp": 1.0})
	var grate := _sf.skin("metal_tread", Color("#3c403e"), 0.4, {"wear": 0.8})
	_paving(18.5, 21.5, -9.0, 3.9, -1.0, 0.003, floor_brick)
	_paving(16.0, 23.0, -16.0, -9.0, -1.0, 0.003, floor_brick)
	_strip(19.84, 20.16, -14.6, 3.9, -1.0, 0.006, gutter)
	for gz: float in [-11.2, -4.0, 2.2]:
		_paving(19.78, 20.22, gz, gz + 0.5, -1.0, 0.009, grate)
	_m.ground = -1.0
	_m.ledge = 1000.0
	_m.detail = true
	for z: float in [-7.2, -3.6, 0.0, 3.6]:
		_rib(18.5, 21.5, z, -1.0, 1.15, 2.0, rib)
	_rib(16.0, 23.0, -12.0, -1.0, 1.1, 2.0, rib)
	for z: float in [-5.4, -1.8, 1.8]:
		_cask_bay(18.5, 1.0, z, arch, dark, oak, end_grain, hoop)
		_cask_bay(21.5, -1.0, z, arch, dark, oak, end_grain, hoop)
	_m.detail = false

## A stone rib across a vault at z, standing on a flat pier either side.
func _rib(x0: float, x1: float, zc: float, foot: float, spring: float, crown: float, skin: ArchSkin) -> void:
	var hw := 0.2
	var proud := 0.07
	_m.box(Vector3(x0, foot, zc - hw), Vector3(x0 + proud, spring, zc + hw), skin, "XzZ")
	_m.box(Vector3(x1 - proud, foot, zc - hw), Vector3(x1, spring, zc + hw), skin, "xzZ")
	var cx := (x0 + x1) * 0.5
	var rx := (x1 - x0) * 0.5
	var ry := crown - spring
	var n := _m.pieces(12)
	for k in n:
		var a0 := PI * float(k) / float(n)
		var a1 := PI * float(k + 1) / float(n)
		var pa := Vector3(cx - cos(a0) * (rx - proud), spring + sin(a0) * (ry - proud), zc)
		var pb := Vector3(cx - cos(a1) * (rx - proud), spring + sin(a1) * (ry - proud), zc)
		var qa := Vector3(cx - cos(a0) * rx, spring + sin(a0) * ry, zc)
		var qb := Vector3(cx - cos(a1) * rx, spring + sin(a1) * ry, zc)
		var f := Vector3(0, 0, hw)
		_m.quad(pa - f, pb - f, pb + f, pa + f, skin)
		_m.quad(pa + f, pb + f, qb + f, qa + f, skin)
		_m.quad(pb - f, pa - f, qa - f, qb - f, skin)

## A point on the face of a wall that runs north to south: the face is the plane x and looks to `dir`; `d` is how
## far it stands off the wall, and the angle goes anticlockwise as you look at the wall.
func _on_wall(x: float, dir: float, d: float, cy: float, cz: float, ry: float, rz: float, a: float) -> Vector3:
	return Vector3(x + dir * d, cy + sin(a) * ry, cz - dir * cos(a) * rz)

func _disc(x: float, dir: float, d: float, cy: float, cz: float, ry: float, rz: float, skin: ArchSkin, n: int, sweep: float = TAU) -> void:
	var c := Vector3(x + dir * d, cy, cz)
	for k in n:
		_m.tri(c, _on_wall(x, dir, d, cy, cz, ry, rz, sweep * float(k) / float(n)), _on_wall(x, dir, d, cy, cz, ry, rz, sweep * float(k + 1) / float(n)), skin)

func _ring(x: float, dir: float, d: float, cy: float, cz: float, ry: float, rz: float, width: float, skin: ArchSkin, n: int, sweep: float = TAU) -> void:
	for k in n:
		var a0 := sweep * float(k) / float(n)
		var a1 := sweep * float(k + 1) / float(n)
		_m.quad(_on_wall(x, dir, d, cy, cz, ry, rz, a0), _on_wall(x, dir, d, cy, cz, ry + width, rz + width, a0),
			_on_wall(x, dir, d, cy, cz, ry + width, rz + width, a1), _on_wall(x, dir, d, cy, cz, ry, rz, a1), skin)

func _cask(x: float, dir: float, cy: float, cz: float, r: float, head: ArchSkin, hoop: ArchSkin, dark: ArchSkin) -> void:
	_disc(x, dir, 0.02, cy, cz, r, r, head, _m.pieces(14))
	_ring(x, dir, 0.026, cy, cz, r - 0.035, r - 0.035, 0.035, hoop, _m.pieces(14))
	_ring(x, dir, 0.024, cy, cz, r * 0.62, r * 0.62, 0.022, hoop, _m.pieces(14))
	_disc(x, dir, 0.026, cy - r * 0.55, cz, 0.03, 0.03, dark, 6)

func _cask_bay(x: float, dir: float, zc: float, arch: ArchSkin, dark: ArchSkin, oak: ArchSkin, head: ArchSkin, hoop: ArchSkin) -> void:
	var half := 1.2
	var foot := -1.0
	var jamb := 0.2
	var rise := 0.6
	var band := 0.22
	var proud := 0.05
	# the dark of the bay
	_m.rect(0, int(dir), x + dir * 0.006, zc - half, zc + half, foot, jamb, dark)
	_disc(x, dir, 0.006, jamb, zc, rise, half, dark, _m.pieces(10), PI)
	# the brick arch round it, with its own thickness
	for side: float in [-1.0, 1.0]:
		var za := zc + side * half
		var zb := zc + side * (half + band)
		_m.box(Vector3(minf(x, x + dir * proud), foot, minf(za, zb)), Vector3(maxf(x, x + dir * proud), jamb, maxf(za, zb)), arch, ("X" if dir > 0.0 else "x") + "zZ")
	_ring(x, dir, proud, jamb, zc, rise, half, band, arch, _m.pieces(10), PI)
	var n := _m.pieces(10)
	for k in n:
		var a0 := PI * float(k) / float(n)
		var a1 := PI * float(k + 1) / float(n)
		_m.quad(_on_wall(x, dir, 0.0, jamb, zc, rise, half, a1), _on_wall(x, dir, 0.0, jamb, zc, rise, half, a0),
			_on_wall(x, dir, proud, jamb, zc, rise, half, a0), _on_wall(x, dir, proud, jamb, zc, rise, half, a1), arch)
		_m.quad(_on_wall(x, dir, 0.0, jamb, zc, rise + band, half + band, a0), _on_wall(x, dir, 0.0, jamb, zc, rise + band, half + band, a1),
			_on_wall(x, dir, proud, jamb, zc, rise + band, half + band, a1), _on_wall(x, dir, proud, jamb, zc, rise + band, half + band, a0), arch)
	# the stand and the casks: two below, one in the saddle between them
	_m.box(Vector3(minf(x, x + dir * 0.03), -0.92, zc - 1.1), Vector3(maxf(x, x + dir * 0.03), -0.8, zc + 1.1), oak, ("X" if dir > 0.0 else "x") + "Y")
	_cask(x, dir, -0.3, zc - 0.58, 0.5, head, hoop, dark)
	_cask(x, dir, -0.3, zc + 0.58, 0.5, head, hoop, dark)
	_cask(x, dir, 0.25, zc, 0.3, head, hoop, dark)

## The ticket office: a course of blue tiles under the roof slab on the two sides people see, and on the slab's
## edge the name of the station in paint that has mostly gone.
func _ticket_office_band() -> void:
	var tiles := _sf.skin("azulejo_diamond", Color("#1d3a86"), 0.3, {"wear": 0.3})
	var rim := _sf.skin("granite", Color(1.1, 1.08, 1.03), 0.47)
	_m.ground = 3.2
	_m.ledge = 6.4
	_m.box(Vector3(32.0, 5.62, -15.95), Vector3(32.012, 5.9, -5.7), tiles, "X")
	_m.box(Vector3(22.05, 5.62, -5.7), Vector3(32.0, 5.9, -5.688), tiles, "Z")
	_m.detail = true
	_m.box(Vector3(32.0, 5.57, -15.95), Vector3(32.03, 5.62, -5.67), rim, "XyYzZ")
	_m.box(Vector3(22.05, 5.57, -5.7), Vector3(32.03, 5.62, -5.67), rim, "ZyYx")
	_m.box(Vector3(32.0, 6.34, -16.0), Vector3(32.05, 6.4, -5.65), rim, "XyYzZ")
	_m.box(Vector3(22.0, 6.34, -5.7), Vector3(32.05, 6.4, -5.65), rim, "ZyYx")
	_m.detail = false
	_b.spots.append({"kind": "ad_ghost", "wall": -1, "pos": Vector3(32.0, 6.12, -10.85), "normal": Vector3(1, 0, 0), "right": Vector3(0, 0, -1), "size": Vector2(6.4, 0.4), "text": "estacao", "seed": 1})
	_b.spots.append({"kind": "ad_ghost", "wall": -1, "pos": Vector3(27.0, 6.12, -5.7), "normal": Vector3(0, 0, 1), "right": Vector3(1, 0, 0), "size": Vector2(6.4, 0.4), "text": "estacao", "seed": 2})

## Iron market stalls along the hall's south wall: four posts, a rail, what is left of the awning, the trade painted
## on a board. Posts are a finger thick and everything else is above head height, so nobody hides behind one.
func _market_stalls(iron: ArchSkin) -> void:
	var trades := ["PEIXE FRESCO", "FRUTAS", "TALHO", "PADARIA", "FLORES", "QUEIJOS"]
	var r := ArchSurface.rng("stalls")
	var y := 3.2
	var zw := -12.0
	var depth := 1.9
	var x := -45.6
	var n := 0
	while x < -20.0:
		var ok := true
		for px: float in [x + 0.1, x + 1.5, x + 2.9]:
			if _sp.solid_at(px, y + 0.6, zw + 0.15) < 0 or _sp.solid_at(px, y + 2.6, zw + 0.15) < 0:
				ok = false
			if _sp.solid_at(px, y + 1.0, zw - 1.0) >= 0 or _sp.solid_at(px, y + 2.7, zw - depth) >= 0 or absf(_sp.floor_below(px, y + 0.4, zw - depth) - y) > 0.02:
				ok = false
		if not ok:
			x += 0.5
			continue
		var cloth := _sf.skin("cloth", [Color("#b04a34"), Color("#3f7a5c"), Color("#c9972f"), Color("#3f6aa0")][n % 4], r.randf(), {"damp": 0.35})
		var pale := _sf.skin("cloth", Color("#e6dcc0"), r.randf(), {"damp": 0.5})
		var board := _sf.skin("wood_painted", [Color("#3b5a45"), Color("#6f342c"), Color("#34506f")][n % 3], r.randf(), {"wear": 0.5 + 0.3 * r.randf()})
		_m.ground = y
		_m.detail = true
		for px: float in [x, x + 3.0]:
			_m.box(Vector3(px - 0.03, y, zw - depth - 0.03), Vector3(px + 0.03, y + 2.45, zw - depth + 0.03), iron, "xXzZ")
			_beam(Vector3(px, y + 2.45, zw - depth), Vector3(px, y + 2.95, zw), 0.05, 0.05, iron)
		_beam(Vector3(x, y + 2.45, zw - depth), Vector3(x + 3.0, y + 2.45, zw - depth), 0.05, 0.05, iron)
		_m.detail = false
		# the awning in strips: some whole, some torn short, some gone
		_m.ground = -1000.0
		# striped, colour and cream, pitched steeply enough to show its face to someone on the hall floor, with a
		# scalloped valance along the front (its points stay above 2.1 m: nothing to hide behind)
		for k in 8:
			var keep := r.randf()
			if keep < 0.16:
				continue
			var a := x - 0.2 + 0.425 * float(k)
			var b := a + 0.425
			var whole := keep > 0.42
			var t := 1.0 if whole else 0.4 + r.randf() * 0.4
			var stripe := cloth if k % 2 == 0 else pale
			var top := Vector3(0, y + 3.05, zw - 0.02)
			var low := top.lerp(Vector3(0, y + 2.42, zw - depth - 0.45), t)
			var p := [Vector3(a, top.y, top.z), Vector3(b, top.y, top.z), Vector3(b, low.y, low.z), Vector3(a, low.y, low.z)]
			_m.quad(p[3], p[2], p[1], p[0], stripe)
			_m.quad(p[0], p[1], p[2], p[3], stripe)
			if not whole:
				continue
			var v0 := Vector3(a, low.y - 0.2, low.z)
			var v1 := Vector3(b, low.y - 0.2, low.z)
			var tip := Vector3((a + b) * 0.5, low.y - 0.31, low.z)
			_m.quad(v1, v0, p[3], p[2], stripe)
			_m.quad(v0, v1, p[2], p[3], stripe)
			_m.tri(v1, tip, v0, stripe)
			_m.tri(v0, tip, v1, stripe)
		# the board with the trade on it, hung from the front rail
		_m.box(Vector3(x + 0.5, y + 2.5, zw - depth - 0.05), Vector3(x + 2.5, y + 2.86, zw - depth - 0.03), board)
		_b.spots.append({"kind": "shop", "wall": -1, "pos": Vector3(x + 1.5, y + 2.68, zw - depth - 0.05), "normal": Vector3(0, 0, -1), "right": Vector3(-1, 0, 0), "size": Vector2(1.9, 0.3), "text": trades[n % trades.size()], "seed": r.randi()})
		n += 1
		x += 3.2

## The station: coping stones and the worn line along the platform edge, rails and sleepers in the weeds of the
## track bed, a shelf and a board at each ticket window.
func _station_fittings(steel: ArchSkin, coping: ArchSkin) -> void:
	_strip(41.42, 42.0, -33.0, -9.0, 4.0, 0.012, coping)
	_strip(37.0, 37.45, -33.0, -9.0, 4.0, 0.012, coping)
	_strip(41.12, 41.26, -33.0, -9.0, 4.0, 0.005, _sf.skin("plaster", Color("#d8c98a"), 0.3, {"wear": 0.75, "under": "concrete", "damp": 0.2}))
	_m.ground = 3.2
	_m.ledge = 1000.0
	_m.box(Vector3(42.0, 3.84, -33.0), Vector3(42.07, 4.012, -9.0), coping, "XyY")
	var sleeper := _sf.skin("planks_old", Color.WHITE, 0.6, {"damp": 0.8})
	for rx: float in [43.08, 44.52]:
		_m.box(Vector3(rx - 0.035, 3.2, -35.9), Vector3(rx + 0.035, 3.33, -6.1), steel, "xXY")
	var z := -35.6
	while z < -6.3:
		_m.box(Vector3(42.75, 3.2, z - 0.11), Vector3(44.85, 3.25, z + 0.11), sleeper, "xXzZY")
		z += 0.68
	var wood := _sf.skin("wood_painted", Color("#3b5a45"), 0.5, {"wear": 0.55, "dry": 1.0})
	var labels := ["BILHETES", "INFORMAÇÕES"]
	var k := 0
	for o: Dictionary in _data.get("openings", []):
		if not str(o["id"]).begins_with("bilheteira_e_window"):
			continue
		var mn := ArchBuildings.v3(o["min"])
		var mx := ArchBuildings.v3(o["max"])
		_m.ground = 3.2
		_m.box(Vector3(mx.x, mn.y - 0.06, mn.z - 0.12), Vector3(mx.x + 0.24, mn.y, mx.z + 0.12), wood, "XzZyY")
		for bz: float in [mn.z + 0.12, mx.z - 0.12]:
			_beam(Vector3(mx.x + 0.02, mn.y - 0.32, bz), Vector3(mx.x + 0.2, mn.y - 0.06, bz), 0.04, 0.04, wood)
		_m.box(Vector3(mn.x + 0.1, mn.y, mn.z), Vector3(mn.x + 0.16, mx.y, mn.z + 0.05), wood)
		_m.box(Vector3(mn.x + 0.1, mn.y, mx.z - 0.05), Vector3(mn.x + 0.16, mx.y, mx.z), wood)
		_m.box(Vector3(mn.x + 0.1, mx.y - 0.05, mn.z + 0.05), Vector3(mn.x + 0.16, mx.y, mx.z - 0.05), wood)
		_m.box(Vector3(mx.x + 0.1, mx.y + 0.02, mn.z - 0.05), Vector3(mx.x + 0.13, mx.y + 0.3, mx.z + 0.05), wood)
		_b.spots.append({"kind": "shop", "wall": -1, "pos": Vector3(mx.x + 0.13, mx.y + 0.16, (mn.z + mx.z) * 0.5), "normal": Vector3(1, 0, 0), "right": Vector3(0, 0, -1), "size": Vector2(mx.z - mn.z, 0.26), "text": labels[k % 2], "seed": k})
		k += 1

func _near_breach(x: float, y: float, z: float, pad: float) -> bool:
	for h: Dictionary in _b.breaches:
		var a: Vector3 = h["min"]
		var c: Vector3 = h["max"]
		if x > a.x - pad and x < c.x + pad and z > a.z - pad and z < c.z + pad and absf(y - c.y) < 1.5:
			return true
	return false

## A flat roof light: iron glazing bars on rolled joists, panes dirty, cracked or gone, more of them near the fall.
func _glass_roof(mn: Vector3, mx: Vector3, id: String) -> void:
	var r := ArchSurface.rng("glass:" + id)
	var iron := _sf.skin("metal", Color("#5f7468"), r.randf(), {"wear": 0.7, "dry": 0.0})
	_m.ground = -1000.0
	_m.ledge = 1000.0
	var y0 := mn.y
	var y1 := mx.y
	# joists across the short way every 2.5 m or so, deep ones; glazing bars the other way, light
	var along_x := mx.x - mn.x >= mx.z - mn.z
	var l0 := mn.x if along_x else mn.z
	var l1 := mx.x if along_x else mx.z
	var t0 := mn.z if along_x else mn.x
	var t1 := mx.z if along_x else mx.x
	var nj := maxi(1, int(round((l1 - l0) / 2.5)))
	var nb := maxi(1, int(round((t1 - t0) / 0.9)))
	for i in nj + 1:
		var l := l0 + (l1 - l0) * float(i) / float(nj)
		var a := Vector3(l - 0.05, y0 - 0.16, t0) if along_x else Vector3(t0, y0 - 0.16, l - 0.05)
		var c := Vector3(l + 0.05, y1, t1) if along_x else Vector3(t1, y1, l + 0.05)
		_m.box(a, c, iron)
	_m.detail = true
	for j in nb + 1:
		var t := t0 + (t1 - t0) * float(j) / float(nb)
		var a := Vector3(l0, y1 - 0.07, t - 0.02) if along_x else Vector3(t - 0.02, y1 - 0.07, l0)
		var c := Vector3(l1, y1 + 0.02, t + 0.02) if along_x else Vector3(t + 0.02, y1 + 0.02, l1)
		_m.box(a, c, iron)
	_m.detail = false
	for i in nj:
		for j in nb:
			var la := l0 + (l1 - l0) * float(i) / float(nj) + 0.05
			var lb := l0 + (l1 - l0) * float(i + 1) / float(nj) - 0.05
			var ta := t0 + (t1 - t0) * float(j) / float(nb) + 0.02
			var tb := t0 + (t1 - t0) * float(j + 1) / float(nb) - 0.02
			var cx := (la + lb) * 0.5 if along_x else (ta + tb) * 0.5
			var cz := (ta + tb) * 0.5 if along_x else (la + lb) * 0.5
			var gone := 0.3 + (0.45 if _near_breach(cx, y1, cz, 2.5) else 0.0)
			var fate := r.randf()
			if fate < gone:
				continue
			var dirt := 0.25 + 0.6 * r.randf()
			var col := Color(0.42, 0.5, 0.44, 0.22 + 0.5 * dirt)
			var p: Array[Vector3] = []
			if along_x:
				p = [Vector3(la, y1 - 0.03, tb), Vector3(lb, y1 - 0.03, tb), Vector3(lb, y1 - 0.03, ta), Vector3(la, y1 - 0.03, ta)]
			else:
				p = [Vector3(ta, y1 - 0.03, lb), Vector3(tb, y1 - 0.03, lb), Vector3(tb, y1 - 0.03, la), Vector3(ta, y1 - 0.03, la)]
			for q: int in [0, 2, 1, 0, 3, 2]:
				_panes.set_color(col)
				_panes.set_normal(Vector3.UP)
				_panes.add_vertex(p[q])
			_pane_count += 1

## The glass as plain mesh arrays (for the load cache); `commit` takes them back.
func pane_arrays() -> Array:
	return _panes.commit_to_arrays() if _pane_count > 0 else []

static func commit(parent: Node3D, arrays: Array) -> void:
	if arrays.is_empty():
		return
	var mesh := ArrayMesh.new()
	mesh.add_surface_from_arrays(Mesh.PRIMITIVE_TRIANGLES, arrays)
	var mat := StandardMaterial3D.new()
	mat.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
	mat.vertex_color_use_as_albedo = true
	mat.cull_mode = BaseMaterial3D.CULL_DISABLED
	mat.roughness = 0.25
	mat.metallic_specular = 0.6
	var mi := MeshInstance3D.new()
	mi.name = "GlassRoofs"
	mi.mesh = mesh
	mi.material_override = mat
	mi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	mi.add_to_group("map_glass")
	parent.add_child(mi)
