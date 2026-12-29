class_name ArchStories
extends RefCounted
## Things built into the walls of Ribeira that are there to be found, not to be fought over: the tile panel of
## the caravels leaving the river, the station clock stopped at the hour of the last train, the evacuation notice
## board, a verse of Camões on a plaque, the plinth of a statue of which only the boots are left, a shop barricaded
## from the inside and a kitchen seen through a window. None of it changes a collision box.
## Pictures: tools/gen_story.py. The list and positions for the dressers: CONTRACT-map.md.

const HOUR := 6.0 + 40.0 / 60.0   # 06h40, the last train out
const PLINTH := "miradouro_floreira_1"
# wall pieces: id, layer, axis, dir, plane, u0, u1, y0, y1
const WALL: Array = [
	["story_caravelas", 2, 1, -16.0, 3.6, 7.52, 4.25, 6.21],
	["story_relogio", 2, 1, -5.7, 35.69, 36.81, 7.3, 8.42],
	["story_avisos", 2, 1, -5.7, 38.9, 40.7, 4.25, 5.45],
	["story_placa", 2, -1, -45.0, -5.2, -4.3, 4.6, 5.2],
]
# where to look for the shop to barricade and the window with the kitchen behind it: building, side
const BARRICADE: Array = [["viela_predio_sw", "s"], ["frente_ocre", "s"], ["frente_branca", "s"], ["adega_predio_sw", "s"]]
const KITCHEN: Array = [["adega_predio_sw", "n"], ["viela_predio_se", "n"], ["viela_predio_ne", "s"], ["adega_predio_se", "n"]]

var _b: ArchBuildings
var _m: ArchMesher
var _sf: ArchSurface
var _sp: ArchSpatial
var _data: Dictionary

## The statue's plinth is one of the map's stone planters: the dressers must not plant it.
static func claim(data: Dictionary) -> void:
	for b: Dictionary in data.get("boxes", []):
		if str(b.get("id", "")) == PLINTH:
			b.erase("propModel")
			b["look"] = "granite"

func _init(data: Dictionary, buildings: ArchBuildings, mesher: ArchMesher, surface: ArchSurface, spatial: ArchSpatial) -> void:
	_data = data
	_b = buildings
	_m = mesher
	_sf = surface
	_sp = spatial

## Before the fronts are planned: keep windows and doors off the wall the pictures hang on.
func reserve() -> void:
	for p: Array in WALL:
		var lo := Vector3(float(p[4]) - 0.3, float(p[6]) - 0.3, float(p[3]) - 0.2)
		var hi := Vector3(float(p[5]) + 0.3, float(p[7]) + 0.3, float(p[3]) + 0.2)
		_b.reserved.append({"min": lo, "max": hi, "kind": "reserved", "building": ""})

## After the plan: choose the shop and the window from what the plan put on those fronts.
func tag() -> void:
	_tag(BARRICADE, "blind_shop", "barricade", 0.0)
	_tag(KITCHEN, "blind_window", "kitchen", 2.3)

func _tag(where: Array, kind: String, story: String, room: float) -> void:
	# the fronts named first, then any other in the town
	var fronts: Array = []
	for c: Array in where:
		var s: ArchBuildings.Shell = _b.shells.get(str(c[0]))
		if s != null and s.fronts.has(str(c[1])):
			fronts.append(s.fronts[str(c[1])])
	for id: String in _b.shells:
		fronts.append_array((_b.shells[id] as ArchBuildings.Shell).fronts.values())
	for f: ArchBuildings.Front in fronts:
		for o: Dictionary in f.blinds:
			if o["kind"] != kind or int(o["level"]) != 0 or bool(o["balcony"]):
				continue
			var uc := (float(o["ua"]) + float(o["ub"])) * 0.5
			var ok := true
			if room > 0.0:
				# the room behind must fit inside the building
				for du: float in [-1.5, 0.0, 1.5]:
					for dy: float in [-0.8, 1.5]:
						var q := f.wall.at(uc + du, float(o["ya"]) + dy, -room)
						if _sp.solid_at(q.x, q.y, q.z) < 0:
							ok = false
			if ok:
				o["story"] = story
				return

func build() -> void:
	_m.detail = false
	for p: Array in WALL:
		var w := _b._wall(int(p[1]), int(p[2]), float(p[3]), float(p[4]), float(p[5]), float(p[6]), float(p[7]))
		var mid := w.at((w.u0 + w.u1) * 0.5, (w.y0 + w.y1) * 0.5, 0.0)
		if _sp.solid_at(mid.x - w.normal.x * 0.1, mid.y, mid.z - w.normal.z * 0.1) < 0 or _sp.solid_at(mid.x + w.normal.x * 0.3, mid.y, mid.z + w.normal.z * 0.3) >= 0:
			push_warning("story piece %s has no wall behind it" % str(p[0]))
			continue
		match str(p[0]):
			"story_caravelas": _panel(w, str(p[0]), Color("#1d3a86"), 0.06, true)
			"story_relogio": _clock(w)
			"story_avisos": _board(w)
			"story_placa": _plaque(w)
		_b.spots.append({"kind": str(p[0]), "wall": -1, "pos": mid, "normal": w.normal, "right": w.right, "size": Vector2(w.u1 - w.u0, w.y1 - w.y0), "text": "", "seed": 0})
	_statue()

## A picture laid on the wall, one copy exactly, `d` proud of it.
func _picture(w: ArchBuildings.Wall, skin: ArchSkin, d: float) -> void:
	var l := w.u0 if w.flip > 0 else w.u1
	var r := w.u1 if w.flip > 0 else w.u0
	var wd := w.u1 - w.u0
	var hg := w.y1 - w.y0
	_m.ground = -1000.0
	_m.ledge = 1000.0
	_m.quad(w.at(l, w.y0, d), w.at(r, w.y0, d), w.at(r, w.y1, d), w.at(l, w.y1, d), skin,
		PackedVector2Array([Vector2(0, hg), Vector2(wd, hg), Vector2(wd, 0), Vector2(0, 0)]))

func _border(w: ArchBuildings.Wall, t: float, d: float, skin: ArchSkin) -> void:
	_m.ground = -1000.0
	_b._wbox(w, w.u0 - t, w.u1 + t, w.y1, w.y1 + t, 0.0, d, skin)
	_b._wbox(w, w.u0 - t, w.u1 + t, w.y0 - t, w.y0, 0.0, d, skin)
	_b._wbox(w, w.u0 - t, w.u0, w.y0, w.y1, 0.0, d, skin)
	_b._wbox(w, w.u1, w.u1 + t, w.y0, w.y1, 0.0, d, skin)

func _panel(w: ArchBuildings.Wall, layer: String, pigment: Color, wear: float, sill: bool) -> void:
	var stone := _sf.skin("granite", Color(1.0, 0.98, 0.93) * 1.18, 0.6, {"damp": 0.45})
	_picture(w, _sf.skin(layer, pigment, 0.21, {"wear": wear, "under": "concrete", "damp": 0.3}), 0.018)
	_border(w, 0.09, 0.05, stone)
	if sill:
		_b._wbox(w, w.u0 - 0.16, w.u1 + 0.16, w.y0 - 0.17, w.y0 - 0.09, 0.0, 0.1, stone)

## The station clock: a tile face in a stone ring, its iron hands rusted fast at the hour the last train left.
func _clock(w: ArchBuildings.Wall) -> void:
	_panel(w, "story_relogio", Color("#2f4f93"), 0.1, false)
	var iron := _sf.skin("metal", Color("#2a2a2c"), 0.4, {"wear": 0.6})
	var uc := (w.u0 + w.u1) * 0.5
	var yc := (w.y0 + w.y1) * 0.5
	for hand: Array in [[HOUR / 12.0 * TAU, 0.27, 0.045], [fmod(HOUR, 1.0) * TAU, 0.4, 0.03]]:
		var a: float = hand[0]
		var ln: float = hand[1]
		_b._wpanel(w, uc + w.flip * sin(a) * ln * 0.42, yc + cos(a) * ln * 0.42, float(hand[2]), ln, 0.03, 0.045, iron, -a * w.flip)
	_b._wbox(w, uc - 0.04, uc + 0.04, yc - 0.04, yc + 0.04, 0.03, 0.06, iron)

## The notice board of the evacuation: a pine frame, a little roof against the rain, the notices under it.
func _board(w: ArchBuildings.Wall) -> void:
	var wood := _sf.skin("wood_painted", Color("#3b5a45"), 0.5, {"wear": 0.6})
	_picture(w, _sf.skin("story_avisos", Color.WHITE, 0.3, {"damp": 0.2}), 0.03)
	_m.ground = -1000.0
	_b._wbox(w, w.u0, w.u1, w.y0, w.y1, 0.0, 0.029, wood, "xXyY")
	_border(w, 0.07, 0.06, wood)
	_b._wbox(w, w.u0 - 0.14, w.u1 + 0.14, w.y1 + 0.07, w.y1 + 0.1, 0.0, 0.2, wood, "xXyYZ")

func _plaque(w: ArchBuildings.Wall) -> void:
	_picture(w, _sf.skin("story_placa", Color.WHITE, 0.4, {"damp": 0.5}), 0.03)
	_m.ground = -1000.0
	_b._wbox(w, w.u0, w.u1, w.y0, w.y1, 0.0, 0.029, _sf.skin("granite_slab", Color.WHITE, 0.4), "xXyY")

## The plinth at the viewpoint. Whoever stood on it was cut off at the shins and carried away; the boots stayed.
func _statue() -> void:
	for b: Dictionary in _data.get("boxes", []):
		if str(b.get("id", "")) != PLINTH:
			continue
		var mn := ArchBuildings.v3(b["min"])
		var mx := ArchBuildings.v3(b["max"])
		var stone := _sf.skin("granite", Color(1.0, 0.98, 0.93) * 1.1, 0.33, {"damp": 0.6})
		var bronze := _sf.skin("metal", Color("#3f5a4c"), 0.8, {"wear": 0.35})
		_m.ground = mn.y
		_m.ledge = 1000.0
		# mouldings: a base and a cap a finger proud (the box itself is the collision)
		_m.box(mn - Vector3(0.04, 0, 0.04), Vector3(mx.x + 0.04, mn.y + 0.16, mx.z + 0.04), stone, "xXzZY")
		_m.box(Vector3(mn.x - 0.04, mx.y - 0.1, mn.z - 0.04), Vector3(mx.x + 0.04, mx.y + 0.012, mx.z + 0.04), stone)
		var c := (mn + mx) * 0.5
		for side: float in [-1.0, 1.0]:
			var fx := c.x + side * 0.27
			# a boot half as big again as a man's: sole and toe, the heel, the shaft, cut through at the shin
			_m.box(Vector3(fx - 0.11, mx.y + 0.012, c.z - 0.3), Vector3(fx + 0.11, mx.y + 0.15, c.z + 0.16), bronze)
			_m.box(Vector3(fx - 0.1, mx.y + 0.15, c.z - 0.12), Vector3(fx + 0.1, mx.y + 0.21, c.z + 0.16), bronze)
			_m.column(Vector3(fx, mx.y + 0.15, c.z + 0.03), 0.125, 0.105, 0.36 + 0.08 * side, 10, bronze, true)
		var w := _b._wall(2, -1, mn.z, c.x - 0.4, c.x + 0.4, mn.y + 0.5, mn.y + 0.8)
		_picture(w, _sf.skin("story_estatua", Color.WHITE, 0.5, {"damp": 0.3}), 0.02)
		_b._wbox(w, w.u0, w.u1, w.y0, w.y1, 0.0, 0.019, bronze, "xXyY")
		_b.spots.append({"kind": "story_estatua", "wall": -1, "pos": Vector3(c.x, mx.y, c.z), "normal": Vector3(0, 0, -1), "right": Vector3(-1, 0, 0), "size": Vector2(mx.x - mn.x, mx.z - mn.z), "text": "", "seed": 0})
