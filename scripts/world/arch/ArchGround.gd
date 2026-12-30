class_name ArchGround
extends RefCounted
## Everything that is not a building's shell: streets and squares, stairs, free-standing walls, piers and iron
## columns, platforms, the tile bands of the wall-run lanes, heaps of rubble.

const AftermathTune := preload("res://scripts/world/AftermathTune.gd")

var grounds: Array[Dictionary] = []   # for the dressers, see CONTRACT-map.md
var _sf: ArchSurface
var _m: ArchMesher
var _sp: ArchSpatial
var _places: Array = []
var _map_id: String

func _init(map_id: String, data: Dictionary, surface: ArchSurface, mesher: ArchMesher, spatial: ArchSpatial) -> void:
	_map_id = map_id
	_sf = surface
	_sf.arid = map_id == "sandgate"
	_m = mesher
	_sp = spatial
	for p: Dictionary in data.get("places", []):
		_places.append({"name": str(p.get("name", "")), "min": ArchBuildings.v3(p["min"]), "max": ArchBuildings.v3(p["max"])})

func place_at(p: Vector3) -> String:
	var best := ""
	var best_vol := INF
	for pl: Dictionary in _places:
		var a: Vector3 = pl["min"]
		var b: Vector3 = pl["max"]
		if p.x >= a.x and p.x <= b.x and p.z >= a.z and p.z <= b.z and p.y >= a.y - 0.3 and p.y <= b.y + 0.3:
			var vol := (b.x - a.x) * (b.z - a.z)
			if vol < best_vol:
				best_vol = vol
				best = pl["name"]
	return best

func _cuts(lo: float, hi: float, grid: float) -> PackedFloat32Array:
	var out := PackedFloat32Array([lo])
	var k := floorf(lo / grid) + 1.0
	while k * grid < hi - 0.001:
		if k * grid > lo + 0.001:
			out.append(k * grid)
		k += 1.0
	out.append(hi)
	return out

func _skins(b: Dictionary, dry: float) -> Array[ArchSkin]:
	var id := str(b["id"])
	var look := str(b.get("look", ""))
	var kind := str(b.get("kind", "wall"))
	var color := Color(str(b.get("color", "#8a867c")))
	var wallrun := bool(b.get("wallrun", false)) or kind == "wallrun"
	var out: Array[ArchSkin] = []
	if wallrun and _map_id in ["freight", "sandgate"]:
		# the dressing panels the face players run along: the ends and the top carry the same paint, not Ribeira's tile
		var east := float(b["min"]["x"]) > 0.0
		var steel := _map_id == "freight"
		var paint := Color(("#a35431" if east else "#297482") if steel else ("#af5332" if east else "#26646d"))
		var lane := _sf.skin("metal" if steel else "plaster", paint, 0.4, {"wear": 0.22})
		return [lane, lane, lane]
	if look == "" and not wallrun:
		# older maps: no look, only a kind and a colour
		var h := ArchSurface.hash01(id)
		var top := "cracked"
		var side := "concrete"
		var fade := 0.45
		if kind in ["cover", "crate", "platform"]:
			top = "metal_tread"
			side = "metal"
			fade = 0.35
		elif kind == "floor" and _map_id == "sandgate":
			top = "sand"
		elif _map_id == "sandgate":
			top = "granite_slab"
			side = "plaster"
		var tint := ArchSurface.faded(color, fade)
		for layer: String in [top, side, side]:
			out.append(_sf.skin(layer, tint if int((ArchSurface.LAYERS[layer] as Dictionary)["tint"]) != 0 else Color.WHITE, h, {"dry": dry}))
		return out
	for facing in 3:
		out.append(_sf.box_skin(look, color, wallrun, id, facing, dry))
	return out

## Draws one plain box.
func box(b: Dictionary, bi: int) -> void:
	var mn := ArchBuildings.v3(b["min"])
	var mx := ArchBuildings.v3(b["max"])
	var kind := str(b.get("kind", "wall"))
	var look := str(b.get("look", ""))
	var id := str(b["id"])
	var wallrun := bool(b.get("wallrun", false)) or kind == "wallrun"
	var c := (mn + mx) * 0.5
	var indoor := _sp.roofed(c.x, mx.y + 0.1, c.z)
	var sk := _skins(b, 1.0 if indoor else 0.0)
	var h01 := ArchSurface.hash01(id)
	if id.begins_with("adega_") and look in ["stone", "brick"] and kind == "wall":
		# the wine cellar was limewashed every spring: white over stone and over the brick of the vault, so the
		# little light that comes down the stairs carries
		sk[1] = _sf.skin("plaster", Color("#ece7d8"), h01, {"wear": 0.5, "under": "stone", "damp": 0.5, "dry": 1.0})
		sk[2] = _sf.skin("plaster", Color("#e6e0cf"), h01, {"wear": 0.62, "under": "brick", "damp": 0.4, "dry": 1.0})
	elif (kind == "floor" and mx.y - mn.y > 2.2 and look in ["cobble", "calcada", "stone"]) or id.begins_with("muro_"):
		# the high walls that hold the upper town up were rendered like the houses; twenty years have had half of it off
		var long_wall := id.begins_with("muro_")
		sk[1] = _sf.skin("plaster", ArchSurface.faded(Color("#dccaa2" if long_wall else ["#e2d6b8", "#d9c49c", "#ddd3c2"][int(h01 * 2.99)]), 0.3),
			0.41 if long_wall else h01, {"wear": 0.58, "under": "stone", "damp": 0.6, "dry": 1.0 if indoor else 0.0})
	if _map_id == "aftermath" and id == "platform":
		sk[0] = _sf.skin("tilefloor", AftermathTune.PLATFORM_TINT, h01, AftermathTune.PLATFORM)
	elif _map_id == "aftermath" and id.begins_with("metro_") and look == "azulejo":
		var worn := {"wear": lerpf(AftermathTune.AZULEJO_WEAR.x, AftermathTune.AZULEJO_WEAR.y, h01)}
		worn.merge(AftermathTune.AZULEJO_WET)
		sk[1] = _sf.skin("azulejo_star", ArchSurface.faded(AftermathTune.AZULEJO, AftermathTune.AZULEJO_FADE), h01, worn)
	elif _map_id == "aftermath" and id.begins_with("garage_") and look == "concrete":
		sk[1] = _tinted(sk[1], AftermathTune.GARAGE_WALL)
	elif _map_id == "aftermath" and id.begins_with("escalator_"):
		sk[1] = _sf.skin("metal", ArchSurface.faded(Color(str(b["color"]))), h01, {"wear": AftermathTune.ESCALATOR_RUST})
	if _map_id == "sandgate" and (id == "well" or str(b.get("shape", "")) == "palm"):
		return  # DressSandgate fits the carved basin and the palm trunks to these boxes
	if id in Dressing.BOX_IDS:
		return  # DRESS hook: these boxes are drawn by the dressing (fountain column, generator)
	if str(b.get("propModel", "")) == "rubble":
		_rubble(mn, mx, id)
		return
	if look == "cloth" and id.ends_with("lona"):
		_tarp(mn, mx, sk[1], id)
		return
	if str(b.get("shape", "")) == "cylinder":
		_m.ground = mn.y
		_m.ledge = mx.y
		var rad := minf(mx.x - mn.x, mx.z - mn.z) * 0.5
		_m.column(Vector3(c.x, mn.y, c.z), rad, rad, mx.y - mn.y, 20, sk[1])
		return
	var w := mx.x - mn.x
	var d := mx.z - mn.z
	var hgt := mx.y - mn.y
	if kind == "pillar" and look == "metal" and maxf(w, d) <= 0.9 and hgt > 2.0:
		_iron_column(mn, mx, sk[1])
		return
	# the top
	var top := sk[0]
	var place := place_at(Vector3(c.x, mx.y, c.z))
	if kind == "floor" or kind == "platform":
		if look == "calcada":
			var pat := "calcada"
			if place.begins_with("PRAÇA") or place == "MIRADOURO":
				pat = "calcada_wave"
			elif place.begins_with("LARGO") or place.begins_with("ADRO"):
				pat = "calcada_fan"
			top = _sf.skin(pat, Color.WHITE, ArchSurface.hash01(id), {"dry": 1.0 if indoor else 0.0})
		if _map_id == "aftermath":
			for part: String in AftermathTune.FLOOR_TINT:
				if id.begins_with(part):
					top = _tinted(top, AftermathTune.FLOOR_TINT[part])
		var stair := minf(w, d) <= 0.45
		if mx.y - mn.y > 0.0 and _sp.ceil_above(c.x, mx.y + 0.05, c.z) > mx.y + 1.6:
			grounds.append({"id": id, "min": mn, "max": mx, "surface": look if look != "" else "concrete", "place": place, "indoor": indoor, "stair": stair})
	# seen from below with room to walk under: boards on joists, not a bare slab
	var gap := mn.y - _sp.floor_below(c.x, mn.y - 0.3, c.z)
	if gap > 2.3 and gap < 7.0 and minf(w, d) >= 1.4 and not wallrun and not look in ["metal", "concrete", "glass", "water", "rooftile"]:
		sk[2] = _sf.skin("wood_painted", Color("#e4dfd0"), ArchSurface.hash01(id), {"wear": 0.42, "under": "planks_old", "dry": 1.0})
		_m.joists(_sp, bi, mn, mx, _sf.skin("wood", Color("#77664f"), 0.3, {"dry": 1.0}))
	_m.ground = -1000.0
	_m.ledge = 1000.0
	var xs := _cuts(mn.x, mx.x, 4.0)
	var zs := _cuts(mn.z, mx.z, 4.0)
	for i in xs.size() - 1:
		for j in zs.size() - 1:
			# face_hidden() looks at five points of a patch. In this corner of the station all five lie under other boxes
			# and a strip of 1.6 by 2 metres between them does not: without the patch one sees the sky through it.
			var seam := _map_id == "aftermath" and id in ["platform", "station_roof_11"] and xs[i] == 36.0 and zs[j] == 32.0
			if seam or not _sp.face_hidden(bi, 1, 1, mx.y, xs[i], xs[i + 1], zs[j], zs[j + 1]):
				_m.rect(1, 1, mx.y, xs[i], xs[i + 1], zs[j], zs[j + 1], top)
			if mn.y > -1.9 and (seam or not _sp.face_hidden(bi, 1, -1, mn.y, xs[i], xs[i + 1], zs[j], zs[j + 1])):
				_m.rect(1, -1, mn.y, xs[i], xs[i + 1], zs[j], zs[j + 1], sk[2])
	# the sides. A wall-run band stands a finger proud of the wall it is set in, so the two never fight.
	var proud := 0.015 if wallrun else 0.0
	var skip := -2 if wallrun else bi
	var ys := _cuts(mn.y, mx.y, _m.patch(1.6))
	for face in 4:
		var axis := 0 if face < 2 else 2
		var dir := 1 if face % 2 == 0 else -1
		var plane := (mx.x if dir > 0 else mn.x) if axis == 0 else (mx.z if dir > 0 else mn.z)
		var lo := mn.z if axis == 0 else mn.x
		var hi := mx.z if axis == 0 else mx.x
		var us := _cuts(lo, hi, _m.patch(2.0))
		for i in us.size() - 1:
			var um := (us[i] + us[i + 1]) * 0.5
			var px := plane + dir * 0.25 if axis == 0 else um
			var pz := um if axis == 0 else plane + dir * 0.25
			var g := _sp.floor_below(px, mn.y + minf(hgt, 0.6), pz)
			_m.ground = g if g > mn.y - 2.0 else mn.y
			_m.ledge = mx.y if (kind == "wall" or kind == "pillar" or hgt > 1.2) else 1000.0
			for j in ys.size() - 1:
				if wallrun:
					if _sp.solid_at(px, (ys[j] + ys[j + 1]) * 0.5, pz, bi) >= 0:
						continue
				elif _sp.face_hidden(skip, axis, dir, plane, us[i], us[i + 1], ys[j], ys[j + 1]):
					continue
				_m.rect(axis, dir, plane + dir * proud, us[i], us[i + 1], ys[j], ys[j + 1], sk[1])
	if kind == "cover" and look == "metal" and minf(w, d) <= 0.25 and hgt > 0.85 and hgt < 1.25 and str(b.get("propModel", "")) == "":
		_parapet(mn, mx)
	if id == "estacao_galeria_fora":
		_stub_beams(mn, mx, sk[1])
	if kind == "pillar" and hgt > 2.0 and maxf(w, d) <= 1.6 and look != "wood":
		_pier_bands(mn, mx, sk[1])

## The same finish under a tint. Finishes are shared between boxes, so never change one in place.
func _tinted(s: ArchSkin, by: Color) -> ArchSkin:
	return _sf.skin(s.layer, (s.color * by).linear_to_srgb(), s.seed, {"under": s.key.get_slice("|", 1), "wear": s.color.a, "damp": s.damp, "dry": s.dry})

## What carries the end of the station gallery that sticks out through the breach: its own beams, running on inside,
## and a strut down to the wall. All of it hangs above 5 m, clear of any head in the street.
func _stub_beams(mn: Vector3, mx: Vector3, iron: ArchSkin) -> void:
	_m.ground = -1000.0
	_m.ledge = 1000.0
	for z: float in [mn.z + 0.95, (mn.z + mx.z) * 0.5 + 0.45, mx.z - 0.12]:
		_m.box(Vector3(mn.x + 0.06, mn.y - 0.17, z - 0.05), Vector3(mx.x + 2.2, mn.y, z + 0.05), iron, "xXyzZ")
	var a := Vector3(mn.x + 0.35, mn.y - 0.04, mn.z + 0.12)
	var b := Vector3(mx.x, mn.y - 1.0, mn.z + 0.12)
	_m.framed_box((a + b) * 0.5, Vector3(a.distance_to(b), 0.09, 0.09), Basis(Vector3(0, 0, 1), atan2(b.y - a.y, b.x - a.x)), iron)

## Something stacked and left under a tarpaulin: the sheet sags over the corners, hangs in folds down the sides
## and is roped down. Drawn inside the box that is its collision, bar a few centimetres of hem.
func _tarp(mn: Vector3, mx: Vector3, cloth: ArchSkin, id: String) -> void:
	var r := ArchSurface.rng("tarp:" + id)
	_m.ground = mn.y
	_m.ledge = 1000.0
	var inset := 0.16
	var drop := 0.13
	var c := (mn + mx) * 0.5
	# the top, a little hollow where rain has stood
	var t := [Vector3(mn.x + inset, mx.y, mn.z + inset), Vector3(mx.x - inset, mx.y, mn.z + inset), Vector3(mx.x - inset, mx.y, mx.z - inset), Vector3(mn.x + inset, mx.y, mx.z - inset)]
	var hollow := Vector3(c.x + (r.randf() - 0.5) * 0.3, mx.y - 0.07, c.z + (r.randf() - 0.5) * 0.3)
	for i in 4:
		_m.tri(t[i], hollow, t[(i + 1) % 4], cloth)
	# round the four sides: shoulder, then the skirt in folds to a ragged hem
	var corners := [Vector3(mn.x, 0, mn.z), Vector3(mx.x, 0, mn.z), Vector3(mx.x, 0, mx.z), Vector3(mn.x, 0, mx.z)]
	var ring: Array = []   # [top inner, shoulder, hem]
	for i in 4:
		var a: Vector3 = corners[i]
		var b: Vector3 = corners[(i + 1) % 4]
		var n := maxi(2, int(round(a.distance_to(b) / 0.3)))
		var outward: Vector3 = (b - a).normalized().cross(Vector3.UP) * -1.0
		for k in n:
			var f := float(k) / float(n)
			var p := a.lerp(b, f)
			var o: Vector3 = outward if k > 0 else (outward + ((a - (corners[(i + 3) % 4] as Vector3)).normalized().cross(Vector3.UP) * -1.0)).normalized()
			var fold: float = ((0.045 if k % 2 == 0 else -0.035) * (0.6 + 0.8 * r.randf())) if k > 0 else 0.03
			var inner := Vector3(clampf(p.x, mn.x + inset, mx.x - inset), mx.y, clampf(p.z, mn.z + inset, mx.z - inset))
			ring.append([inner, Vector3(p.x, mx.y - drop, p.z) - o * 0.02, Vector3(p.x, mn.y + 0.02 + r.randf() * 0.14, p.z) + o * fold])
	for i in ring.size():
		var p0: Array = ring[i]
		var p1: Array = ring[(i + 1) % ring.size()]
		_m.quad(p1[1], p0[1], p0[0], p1[0], cloth)
		_m.quad(p1[2], p0[2], p0[1], p1[1], cloth)
	# two ropes over the top and down the long sides
	var rope := _sf.skin("wood", Color("#6b5d45"), 0.6)
	var along_x := mx.x - mn.x > mx.z - mn.z
	for f: float in [0.3, 0.72]:
		if along_x:
			var x := lerpf(mn.x, mx.x, f)
			_m.box(Vector3(x - 0.012, mx.y - 0.01, mn.z + 0.02), Vector3(x + 0.012, mx.y + 0.014, mx.z - 0.02), rope, "xXY")
			_m.box(Vector3(x - 0.012, mn.y + 0.1, mn.z - 0.012), Vector3(x + 0.012, mx.y - 0.05, mn.z + 0.012), rope, "xXz")
			_m.box(Vector3(x - 0.012, mn.y + 0.1, mx.z - 0.012), Vector3(x + 0.012, mx.y - 0.05, mx.z + 0.012), rope, "xXZ")
		else:
			var z := lerpf(mn.z, mx.z, f)
			_m.box(Vector3(mn.x + 0.02, mx.y - 0.01, z - 0.012), Vector3(mx.x - 0.02, mx.y + 0.014, z + 0.012), rope, "zZY")
			_m.box(Vector3(mn.x - 0.012, mn.y + 0.1, z - 0.012), Vector3(mn.x + 0.012, mx.y - 0.05, z + 0.012), rope, "zZx")
			_m.box(Vector3(mx.x - 0.012, mn.y + 0.1, z - 0.012), Vector3(mx.x + 0.012, mx.y - 0.05, z + 0.012), rope, "zZX")

## A sheet-iron guard made to look built: a handrail along the top, a rail at the foot, a post every stride.
func _parapet(mn: Vector3, mx: Vector3) -> void:
	var iron := _sf.skin("metal", Color("#4c5a52"), 0.7, {"wear": 0.8})
	var along_x := mx.x - mn.x > mx.z - mn.z
	var p := Vector3(0, 0, 0.03) if along_x else Vector3(0.03, 0, 0)
	_m.ground = mn.y
	_m.ledge = 1000.0
	_m.box(Vector3(mn.x, mx.y - 0.03, mn.z) - p, Vector3(mx.x, mx.y + 0.03, mx.z) + p, iron)
	_m.box(Vector3(mn.x, mn.y, mn.z) - p * 0.6, Vector3(mx.x, mn.y + 0.07, mx.z) + p * 0.6, iron, "xXzZY")
	var length := (mx.x - mn.x) if along_x else (mx.z - mn.z)
	var n := maxi(1, int(round(length / 1.1)))
	for i in n + 1:
		var t := float(i) / float(n)
		var c := Vector3(lerpf(mn.x + 0.025, mx.x - 0.025, t), 0, (mn.z + mx.z) * 0.5) if along_x else Vector3((mn.x + mx.x) * 0.5, 0, lerpf(mn.z + 0.025, mx.z - 0.025, t))
		var h := (Vector3(0.025, 0, (mx.z - mn.z) * 0.5 + 0.018) if along_x else Vector3((mx.x - mn.x) * 0.5 + 0.018, 0, 0.025))
		_m.box(Vector3(c.x - h.x, mn.y + 0.07, c.z - h.z), Vector3(c.x + h.x, mx.y - 0.03, c.z + h.z), iron, "xXzZ")

## A base and an impost round a masonry pier, a hand proud.
func _pier_bands(mn: Vector3, mx: Vector3, skin: ArchSkin) -> void:
	var e := 0.045
	_m.ground = mn.y
	_m.ledge = 1000.0
	var g := _sp.floor_below((mn.x + mx.x) * 0.5 + (mx.x - mn.x), mn.y + 0.5, (mn.z + mx.z) * 0.5)
	var base := g if (g > mn.y and g < mn.y + 4.0) else mn.y
	_m.box(Vector3(mn.x - e, base, mn.z - e), Vector3(mx.x + e, base + 0.42, mx.z + e), skin, "xXzZY")
	_m.box(Vector3(mn.x - e, mx.y - 0.34, mn.z - e), Vector3(mx.x + e, mx.y - 0.16, mx.z + e), skin, "xXzZYy")

## A cast-iron column: square foot, fluted shaft, a flared head with brackets.
func _iron_column(mn: Vector3, mx: Vector3, skin: ArchSkin) -> void:
	var c := (mn + mx) * 0.5
	var half := minf(mx.x - mn.x, mx.z - mn.z) * 0.5
	var r := half * 0.86
	_m.ground = mn.y
	_m.ledge = 1000.0
	_m.box(Vector3(c.x - half, mn.y, c.z - half), Vector3(c.x + half, mn.y + 0.28, c.z + half), skin, "xXzZY")
	_m.column(Vector3(c.x, mn.y + 0.28, c.z), r * 1.25, r, 0.22, _m.pieces(10), skin, false)
	_m.column(Vector3(c.x, mn.y + 0.5, c.z), r, r * 0.86, mx.y - mn.y - 1.05, _m.pieces(10), skin, false)
	_m.column(Vector3(c.x, mx.y - 0.55, c.z), r * 0.86, r * 1.35, 0.3, _m.pieces(10), skin, false)
	_m.column(Vector3(c.x, mn.y + 1.05, c.z), r * 1.08, r * 1.08, 0.07, _m.pieces(10), skin, true)
	_m.column(Vector3(c.x, mx.y - 0.68, c.z), r * 1.02, r * 1.02, 0.06, _m.pieces(10), skin, true)
	_m.box(Vector3(c.x - half, mx.y - 0.25, c.z - half), Vector3(c.x + half, mx.y, c.z + half), skin, "xXzZy")

## A heap of fallen masonry filling a box: a mound with broken blocks lying on it.
func _rubble(mn: Vector3, mx: Vector3, id: String) -> void:
	var r := ArchSurface.rng("rubble:" + id)
	var heap := _sf.skin("rubble", Color.WHITE, r.randf(), {"damp": 0.6})
	var sz := mx - mn
	var inset := minf(0.35, minf(sz.x, sz.z) * 0.18)
	var g := mn.y
	_m.ground = g
	_m.ledge = 1000.0
	# the mound: sloping sides up to a flat top that matches the box (you can stand on it)
	var b0 := [Vector3(mn.x, mn.y, mx.z), Vector3(mx.x, mn.y, mx.z), Vector3(mx.x, mn.y, mn.z), Vector3(mn.x, mn.y, mn.z)]
	var t0 := [Vector3(mn.x + inset, mx.y, mx.z - inset), Vector3(mx.x - inset, mx.y, mx.z - inset), Vector3(mx.x - inset, mx.y, mn.z + inset), Vector3(mn.x + inset, mx.y, mn.z + inset)]
	_m.quad(t0[0], t0[1], t0[2], t0[3], heap)
	for i in 4:
		var j := (i + 1) % 4
		_m.quad(b0[i], b0[j], t0[j], t0[i], heap)
	# blocks: pieces of wall, lying where they fell, inside the box
	var kinds := ["brick", "stone", "plaster", "granite"]
	var n := clampi(int(sz.x * sz.z * 1.6), 3, 14)
	for i in n:
		var layer: String = kinds[r.randi() % kinds.size()]
		var skin := _sf.skin(layer, Color("#cfc6b4") if layer == "plaster" else Color.WHITE, r.randf(), {"damp": 0.6, "wear": 0.6})
		var s := Vector3(0.25 + r.randf() * 0.5, 0.14 + r.randf() * 0.25, 0.2 + r.randf() * 0.4)
		var reach := s.length() * 0.5
		if sz.x < reach * 2.0 + 0.1 or sz.z < reach * 2.0 + 0.1:
			continue
		var p := Vector3(mn.x + reach + r.randf() * (sz.x - reach * 2.0), 0.0, mn.z + reach + r.randf() * (sz.z - reach * 2.0))
		# on the top, or part way down a side
		var edge := minf(minf(p.x - mn.x, mx.x - p.x), minf(p.z - mn.z, mx.z - p.z))
		p.y = mn.y + sz.y * clampf(edge / maxf(inset, 0.01), 0.25, 1.0) - s.y * 0.2
		p.y = minf(p.y, mx.y - reach * 0.35)
		var bs := Basis.from_euler(Vector3((r.randf() - 0.5) * 0.7, r.randf() * TAU, (r.randf() - 0.5) * 0.7))
		_m.framed_box(p, s, bs, skin)
