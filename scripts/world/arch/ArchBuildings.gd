class_name ArchBuildings
extends RefCounted
## Finishes buildings from the map's data: the shell boxes get the facade outside and old rooms inside, and around
## them goes what makes a wall a house front: a granite plinth, corner stones, stone surrounds round the real
## openings, windows set back into the blank stretches (boarded, shuttered or smashed), string courses, a cornice,
## balconies, downpipes and the roof. Twenty years on: shutters hang from one hinge, roofs sag and have lost
## tiles, plaster is off the brick.
##
## Everything here stays within 15 cm of a box face or above anyone's reach: the boxes are still the truth.

const STOREY := 3.2
const RECESS := 0.16
const FRAMES := ["#3b5a45", "#34506f", "#6f342c", "#d6d0c0", "#4b4f52"]
const ROOMS := ["#dccfa8", "#c8cdb0", "#e0c79c", "#d9bfa6"]
const TILE_PATTERNS := ["azulejo_star", "azulejo_flower", "azulejo_petal", "azulejo_point", "azulejo_knot", "azulejo_facet"]
const STYLES := {
	"plaster-white": {"look": "plaster", "wall": "plaster", "tints": ["#e6e0d2", "#ded7c6", "#e9e4da"]},
	"plaster-sand": {"look": "plaster", "wall": "plaster", "tints": ["#d9bd8c", "#cfae7a", "#e0c99b", "#d6b98f"]},
	"plaster-ochre": {"look": "plaster", "wall": "plaster", "tints": ["#d6b068", "#cda35c", "#dcbb7c"]},
	"plaster-rose": {"look": "plaster", "wall": "plaster", "tints": ["#d3a195", "#c9968c", "#d9ada1"]},
	"plaster-blue": {"look": "plaster", "wall": "plaster", "tints": ["#a5b8c8", "#98aec2", "#b1c2cf"]},
	"plaster-green": {"look": "plaster", "wall": "plaster", "tints": ["#a6bba2", "#9bb298", "#b2c4ab"]},
	"azulejo-blue": {"look": "azulejo", "wall": "plaster", "upper": "tiles", "base": "#d9d2c2", "tints": ["#3d5f92", "#46668f", "#4a6f9c"], "frames": ["#d6d0c0", "#34506f", "#3b5a45"]},
	"azulejo-green": {"look": "azulejo", "wall": "plaster", "upper": "tiles", "base": "#d9d2c2", "tints": ["#3f7460", "#477a66"], "frames": ["#d6d0c0", "#3b5a45", "#6f342c"]},
	"azulejo-yellow": {"look": "azulejo", "wall": "plaster", "upper": "tiles", "base": "#d9d2c2", "tints": ["#b3924a", "#aa8a48"], "frames": ["#d6d0c0", "#6f342c", "#34506f"]},
	"granite": {"look": "granite", "wall": "granite", "tints": ["#ffffff"], "frames": ["#4b4f52", "#3b5a45", "#6f342c"]},
	"market": {"look": "metal", "wall": "brick", "upper": "metal", "tints": ["#6a8173", "#70857a"], "frames": ["#3d5a4c"], "inside": ["#d8d3c4"], "dado": true},
	"station": {"look": "concrete", "wall": "plaster", "tints": ["#d9cfb6", "#d4c8ac"], "frames": ["#3a4f66"], "inside": ["#dcd5c2"], "dado": true},
	"warehouse": {"look": "brick", "wall": "brick", "tints": ["#ffffff"], "frames": ["#5b4a3a", "#44505a"], "inside": ["#cfc8b8"]},
}

class Wall:
	var axis: int      # 0: the wall is a plane of x and u runs along z. 2: a plane of z, u runs along x.
	var dir: int       # which way it faces along that axis
	var plane: float
	var u0: float
	var u1: float
	var y0: float
	var y1: float
	var flip: float    # +1 when u runs to the right as you look at the wall, -1 when to the left
	var normal: Vector3
	var right: Vector3
	var basis: Basis
	func at(u: float, y: float, d: float) -> Vector3:
		return Vector3(plane + dir * d, y, u) if axis == 0 else Vector3(u, y, plane + dir * d)

class Front:
	var wall: Wall
	var side: String
	var whole: bool = false
	var cornice: float = 0.0     # underside of the cornice
	var holes: Array = []        # real openings: {ua, ub, ya, yb, kind}
	var gaps: Array = []         # breaches
	var bands: Array = []        # wall-run tile bands set into the wall
	var blinds: Array = []       # windows and doors built on the blank wall
	var index: int = -1          # in the list handed to the dressers

class Shell:
	var id: String
	var mn: Vector3
	var mx: Vector3
	var style: String
	var def: Dictionary
	var roof: String
	var label: String
	var faces: Array
	var h: float
	var ruin: float
	var tint: Color
	var ground: ArchSkin
	var upper: ArchSkin
	var trim: ArchSkin
	var broken: ArchSkin
	var inside: ArchSkin
	var inside_wet: ArchSkin
	var dado: ArchSkin
	var ceiling: ArchSkin
	var sheltered: ArchSkin   # the street wall under an arcade or a passage: limewash the rain never reached
	var floor: ArchSkin
	var roof_top: ArchSkin
	var frame_tint: Color
	var shutter_tint: Color
	var bay: float
	var win_w: float
	var win_h: float
	var sag: float
	var fronts: Dictionary = {}

var shells: Dictionary = {}
var walls: Array[Dictionary] = []   # for the dressers, see CONTRACT-map.md
var spots: Array[Dictionary] = []
var breaches: Array = []
var _openings: Array = []
var _bands: Array = []
var reserved: Array = []     # stretches of wall kept clear of windows and doors (see ArchStories.gd)
var ads_max := 0             # painted advertisements allowed on this map (the builder sets it)
var _trees: Array[Vector3] = []
var _sf: ArchSurface
var _m: ArchMesher
var _sp: ArchSpatial
var _glass: ArchSkin
var _glass_dusty: ArchSkin
var _void: ArchSkin
var _rust: ArchSkin
var _joist: ArchSkin

static func v3(d: Dictionary) -> Vector3:
	return Vector3(float(d.get("x", 0)), float(d.get("y", 0)), float(d.get("z", 0)))

var _citadel := false

func _init(data: Dictionary, surface: ArchSurface, mesher: ArchMesher, spatial: ArchSpatial) -> void:
	_citadel = data.get("id") == "sandgate"
	_sf = surface
	_m = mesher
	_sp = spatial
	_glass = _sf.flat("glass", Color(0.07, 0.09, 0.10))
	_glass_dusty = _sf.flat("glass", Color(0.22, 0.21, 0.17))
	_void = _sf.flat("void", Color(0.035, 0.035, 0.04))
	_rust = _sf.skin("rust", Color.WHITE, 0.4)
	_joist = _sf.skin("wood", Color("#77664f"), 0.3, {"dry": 1.0})
	for o: Dictionary in data.get("openings", []):
		_openings.append({"min": v3(o["min"]), "max": v3(o["max"]), "kind": str(o.get("kind", "door")), "building": str(o.get("building", "")), "low_max": bool(o.get("low_max", false))})
	for o: Dictionary in data.get("breaches", []):
		breaches.append({"id": str(o.get("id", "")), "min": v3(o["min"]), "max": v3(o["max"]), "kind": "breach", "building": str(o.get("building", ""))})
	for b: Dictionary in data.get("boxes", []):
		if bool(b.get("wallrun", false)) or str(b.get("kind", "")) == "wallrun":
			_bands.append({"min": v3(b["min"]), "max": v3(b["max"]), "kind": "band", "building": ""})
	for b: Dictionary in data.get("boxes", []):
		if str(b.get("propModel", "")) == "tree":
			_trees.append((v3(b["min"]) + v3(b["max"])) * 0.5)
	for b: Dictionary in data.get("buildings", []):
		shells[str(b["id"])] = _shell(b)

func _pick(list: Array, r: float) -> String:
	return str(list[mini(list.size() - 1, int(r * list.size()))])

func _shell(b: Dictionary) -> Shell:
	var s := Shell.new()
	s.id = str(b["id"])
	s.mn = v3(b["min"])
	s.mx = v3(b["max"])
	s.style = str(b.get("style", "plaster-white"))
	s.def = STYLES.get(s.style, STYLES["plaster-white"])
	s.roof = str(b.get("roof", "none"))
	s.label = str(b.get("label", ""))
	s.faces = b.get("faces", ["n", "s", "e", "w"])
	var r := ArchSurface.rng("building:" + s.id)
	s.h = ArchSurface.hash01(s.id, 11)
	s.ruin = 0.35 + 0.65 * r.randf()
	var d := s.def
	var tiles: bool = str(d.get("upper", "")) == "tiles"
	s.tint = ArchSurface.faded(Color(_pick(d["tints"], r.randf())), 0.3 if tiles else 0.5)
	var wear := 0.4 + 0.3 * s.ruin
	# Thick earthen walls have fewer openings. Leave broad stretches of limewash
	# between the shutters for the citadel's tile courses and market awnings.
	if _citadel:
		s.tint = Color(_pick(["#cd834f", "#e7b87e", "#d59966", "#efd4a3"], s.h))
		wear = 0.22 + 0.26 * s.ruin
	var wall_layer: String = d["wall"]
	var ground_tint := Color.WHITE
	if wall_layer == "plaster":
		ground_tint = ArchSurface.faded(Color(str(d["base"])), 0.2) if d.has("base") else s.tint
	s.ground = _sf.skin(wall_layer, ground_tint, s.h, {"wear": wear} if wall_layer == "plaster" else {})
	if wall_layer == "plaster":
		s.sheltered = _sf.skin("plaster", Color("#ece6d6").lerp(ground_tint, 0.3), s.h, {"wear": 0.2, "dry": 1.0})
	if tiles:
		s.upper = _sf.skin(_pick(TILE_PATTERNS, r.randf()), s.tint, s.h, {"wear": 0.4 + 0.3 * s.ruin})
	elif d.has("upper"):
		s.upper = _sf.skin(str(d["upper"]), s.tint, s.h, {"wear": 0.35 + 0.4 * s.ruin})
	else:
		s.upper = s.ground
	var inside_tint := ArchSurface.faded(Color(_pick(d.get("inside", ROOMS), r.randf())), 0.2)
	var core: String = ("brick" if s.h < 0.68 else "stone") if wall_layer == "plaster" else wall_layer
	s.trim = _sf.skin("granite", Color(1.0, 0.98, 0.93) * 1.18, s.h, {"damp": 0.45})
	if _citadel:
		s.trim = _sf.skin("stone", Color(1.32, 1.12, 0.84), s.h)  # frames and copings cut from the desert's own sandstone
	s.broken = _sf.skin(core, Color.WHITE, s.h, {"damp": 0.7})
	s.inside = _sf.skin("plaster", inside_tint, s.h, {"wear": 0.3 + 0.25 * s.ruin, "damp": 0.5, "dry": 1.0})
	s.inside_wet = _sf.skin("plaster", inside_tint, s.h, {"wear": 0.4 + 0.3 * s.ruin, "damp": 0.7})
	if bool(d.get("dado", false)):
		s.dado = _sf.skin(_pick(TILE_PATTERNS, r.randf()), Color("#2d5a4a"), s.h, {"wear": 0.3 + 0.3 * s.ruin, "dry": 1.0})
		s.floor = _sf.skin("tilefloor", Color.WHITE, s.h, {"dry": 1.0})
	else:
		s.dado = _sf.skin("plaster", inside_tint * 0.72, s.h, {"wear": 0.3 + 0.25 * s.ruin, "damp": 0.7, "dry": 1.0})
		s.floor = _sf.skin("wood", Color("#9a8468"), s.h, {"dry": 1.0})
	s.ceiling = _sf.skin("wood_painted", Color("#e4dfd0"), s.h, {"wear": 0.2 + 0.2 * s.ruin, "under": "planks_old", "damp": 0.7, "dry": 1.0})
	if s.roof == "flat":
		s.roof_top = _sf.skin("terracotta", Color.WHITE, s.h, {"wear": 0.25 + 0.3 * s.ruin, "damp": 0.7})
		if _citadel:  # rammed clay screed, limewashed against the sun
			s.roof_top = _sf.skin("plaster", Color("#dcbd90"), s.h, {"wear": 0.26, "under": "sand"})
	elif s.roof == "tile":
		s.roof_top = _sf.skin("planks_old", Color.WHITE, s.h)
	else:
		s.roof_top = s.trim
	var frames: Array = d.get("frames", FRAMES)
	s.frame_tint = ArchSurface.faded(Color(_pick(frames, r.randf())), 0.18)
	s.shutter_tint = ArchSurface.faded(Color(_pick(frames, r.randf())), 0.18)
	s.bay = 2.15 + 0.7 * r.randf()
	if _citadel:
		s.bay *= 1.65
		s.shutter_tint = Color(_pick(["#235963", "#83442e", "#33655a"], s.h))
	s.win_w = 0.95 + 0.25 * r.randf()
	s.win_h = 1.75 + 0.35 * r.randf()
	s.sag = 0.12 + 0.4 * r.randf() * s.ruin
	return s

## The building whose shell this box is part of, or "".
func of(b: Dictionary) -> String:
	if not b.has("building") or b.has("propModel") or b.has("shape"):
		return ""
	if str(b.get("kind", "")) in ["glass", "wallrun"] or bool(b.get("wallrun", false)):
		return ""
	var s: Shell = shells.get(str(b["building"]))
	if s == null:
		return ""
	# a part in a finish of its own (a rusted roller gate in a station wall) keeps it
	return s.id if str(b.get("look", s.def["look"])) == str(s.def["look"]) else ""

# --- wall helpers ------------------------------------------------------------------------------------------------

func _wall(axis: int, dir: int, plane: float, u0: float, u1: float, y0: float, y1: float) -> Wall:
	var w := Wall.new()
	w.axis = axis; w.dir = dir; w.plane = plane; w.u0 = u0; w.u1 = u1; w.y0 = y0; w.y1 = y1
	w.normal = Vector3(dir, 0, 0) if axis == 0 else Vector3(0, 0, dir)
	w.right = Vector3.UP.cross(w.normal)
	w.flip = (w.right.z if axis == 0 else w.right.x)
	w.basis = Basis(w.right, Vector3.UP, w.normal)
	return w

func _solid(w: Wall, u: float, y: float) -> bool:
	var p := w.at(u, y, -0.1)
	return _sp.solid_at(p.x, p.y, p.z) >= 0

func _open(w: Wall, u: float, y: float) -> bool:
	var p := w.at(u, y, 0.3)
	return _sp.solid_at(p.x, p.y, p.z) < 0

func _street(w: Wall, u: float) -> float:
	var p := w.at(u, 0.0, 0.3)
	return _sp.street(p.x, p.z, w.y0, w.y1)

func _top_at(w: Wall, u: float, from: float) -> float:
	var p := w.at(u, 0.0, -0.1)
	return _sp.floor_below(p.x, from, p.z)

## Stretches of the wall, at height y, that exist and face open air.
func _runs(w: Wall, y: float) -> Array:
	var out: Array = []
	var step := 0.1
	var start := NAN
	var u := w.u0 + step * 0.5
	while u < w.u1 + step:
		var ok := u < w.u1 and _solid(w, u, y) and _open(w, u, y)
		if ok and is_nan(start):
			start = u - step * 0.5
		if not ok and not is_nan(start):
			var e := minf(w.u1, u - step * 0.5)
			if e - start > 0.25:
				out.append(Vector2(start, e))
			start = NAN
		u += step
	return out

## A block on the wall between distances d0 and d1 from its face. Local faces: x left, X right, y, Y, z back, Z front.
func _wbox(w: Wall, ua: float, ub: float, ya: float, yb: float, d0: float, d1: float, skin: ArchSkin, faces: String = "xXyYZ") -> void:
	if ub - ua < 0.004 or yb - ya < 0.004:
		return
	_m.framed_box(w.at((ua + ub) * 0.5, (ya + yb) * 0.5, (d0 + d1) * 0.5), Vector3(ub - ua, yb - ya, d1 - d0), w.basis, skin, faces)

## The same, turned by `angle` in the plane of the wall about its centre: a shutter hanging from one hinge.
func _wpanel(w: Wall, uc: float, yc: float, width: float, height: float, d0: float, d1: float, skin: ArchSkin, angle: float = 0.0) -> void:
	var bs := w.basis * Basis(Vector3(0, 0, 1), angle)
	_m.framed_box(w.at(uc, yc, (d0 + d1) * 0.5), Vector3(width, height, d1 - d0), bs, skin, "xXyYZ")

func _wquad(w: Wall, ua: float, ub: float, ya: float, yb: float, d: float, skin: ArchSkin) -> void:
	var l := ua if w.flip > 0 else ub
	var r := ub if w.flip > 0 else ua
	_m.quad(w.at(l, ya, d), w.at(r, ya, d), w.at(r, yb, d), w.at(l, yb, d), skin)

func _holes(s: Shell, w: Wall, list: Array, own_only: bool = true) -> Array:
	var out: Array = []
	for o: Dictionary in list:
		if own_only and o["building"] != "" and o["building"] != s.id:
			continue
		var mn: Vector3 = o["min"]
		var mx: Vector3 = o["max"]
		var a0 := mn.x if w.axis == 0 else mn.z
		var a1 := mx.x if w.axis == 0 else mx.z
		if w.plane < a0 - 0.35 or w.plane > a1 + 0.35:
			continue
		var ua := mn.z if w.axis == 0 else mn.x
		var ub := mx.z if w.axis == 0 else mx.x
		if ub < w.u0 or ua > w.u1 or mx.y < w.y0 or mn.y > w.y1:
			continue
		out.append({"ua": ua, "ub": ub, "ya": mn.y, "yb": mx.y, "kind": o["kind"], "low_max": o.get("low_max", false)})
	return out

## Is this stretch of wall there, facing open air and clear of every opening?
func _free(w: Wall, holes: Array, ua: float, ub: float, ya: float, yb: float) -> bool:
	if ua < w.u0 + 0.3 or ub > w.u1 - 0.3 or yb > w.y1:
		return false
	for o: Dictionary in holes:
		if ua < o["ub"] + 0.3 and ub > o["ua"] - 0.3 and ya < o["yb"] + 0.3 and yb > o["ya"] - 0.3:
			return false
	for fu: float in [0.04, 0.5, 0.96]:
		for fy: float in [0.04, 0.5, 0.96]:
			var u := ua + (ub - ua) * fu
			var y := ya + (yb - ya) * fy
			if not _solid(w, u, y) or not _open(w, u, y):
				return false
	return true

# --- planning ----------------------------------------------------------------------------------------------------

## Decides, for every street side of every building, where the windows and doors of the blank wall go.
## Must run before the boxes are meshed: the facade is cut round them.
func plan() -> void:
	for s: Shell in shells.values():
		var sides := {
			"e": _wall(0, 1, s.mx.x, s.mn.z, s.mx.z, s.mn.y, s.mx.y),
			"w": _wall(0, -1, s.mn.x, s.mn.z, s.mx.z, s.mn.y, s.mx.y),
			"s": _wall(2, 1, s.mx.z, s.mn.x, s.mx.x, s.mn.y, s.mx.y),
			"n": _wall(2, -1, s.mn.z, s.mn.x, s.mx.x, s.mn.y, s.mx.y),
		}
		for side: String in sides:
			if not s.faces.has(side):
				continue
			var w: Wall = sides[side]
			if w.u1 - w.u0 < 1.0 or w.y1 - w.y0 < 2.0:
				continue
			var f := _plan_front(s, w, side)
			if f != null:
				s.fronts[side] = f

func _plan_front(s: Shell, w0: Wall, side: String) -> Front:
	# how high the wall really stands along this side: most of it at one height, unless it is a ruin
	var counts: Dictionary = {}
	var standing := 0
	var u := w0.u0 + 0.125
	while u < w0.u1:
		var t := snappedf(_top_at(w0, u, w0.y1 + 0.5), 0.1)
		if t >= w0.y0 + 1.5:
			standing += 1
			counts[t] = int(counts.get(t, 0)) + 1
		u += 0.25
	var wall_top := 0.0
	var most := 0
	for t: float in counts:
		var n: int = counts[t]
		if n > most or (n == most and t > wall_top):
			wall_top = t
			most = n
	if most == 0:
		return null
	var w := _wall(w0.axis, w0.dir, w0.plane, w0.u0, w0.u1, w0.y0, wall_top)
	var length := w.u1 - w.u0
	var mid := (w.u0 + w.u1) * 0.5
	var seen := 0
	for k in 9:
		var uu := w.u0 + (float(k) + 0.5) / 9.0 * length
		var y := w.y0 + 2.4
		while y < w.y1:
			if _solid(w, uu, y) and _open(w, uu, y):
				seen += 1
			y += STOREY
	if seen == 0:
		return null
	var f := Front.new()
	f.wall = w
	f.side = side
	f.whole = most >= 0.6 * standing
	f.cornice = w.y1 - 0.34
	f.holes = _holes(s, w, _openings)
	f.gaps = _holes(s, w, breaches)
	f.bands = _holes(s, w, _bands, false)
	var r := ArchSurface.rng("front:%s:%s" % [s.id, side])
	var all: Array = f.holes + f.gaps + f.bands + _holes(s, w, reserved, false)
	var n := maxi(1, int(floorf((length - 1.0) / s.bay)))
	var first := mid - (float(n) - 1.0) * 0.5 * s.bay
	var floor_y := s.mn.y
	var forced := int(ArchSurface.hash01(s.id + side, 11) * float(n))
	while floor_y < w.y1 - 2.2:
		var last := floor_y + STOREY >= w.y1 - 2.2
		for i in n:
			var uc := first + float(i) * s.bay
			var g := _street(w, uc)
			if is_nan(g) or floor_y < g - 0.5:
				continue
			var level := 0 if floor_y - g < 1.2 else 1
			var top := ((f.cornice - 0.25) if f.whole else (w.y1 - 0.4)) if last else floor_y + STOREY - 0.3
			# under an arcade the ceiling is lower than a storey: doors and windows are cut to fit under it
			var out := w.at(uc, 0.0, 0.3)
			var head := _sp.ceil_above(out.x, g + 1.0, out.z)
			var low := level == 0 and head < g + 3.25
			if low:
				top = minf(top, head - 0.45)
			var sill := floor_y + (1.0 if level == 0 else 0.8)
			var wh := minf(s.win_h, top - sill)
			var fate := r.randf()
			var skip := r.randf() < 0.1
			var seed := r.randi()
			if level == 0 and s.style != "market" and s.style != "station":
				# street level: a door every few bays (one a front at least), a shop window here and there
				var pick := ArchSurface.hash01("%s%s%d" % [s.id, side, i], 9)
				var dtop := minf(floor_y + STOREY - 0.3, g + 2.78)
				if low:
					dtop = minf(dtop, head - 0.4)
				if (pick < 0.3 or i == forced or (low and pick < 0.62)) and dtop - g > (2.1 if low else 2.3):
					var dw := 1.05 + 0.3 * fmod(pick * 37.0, 1.0)
					if _free(w, all, uc - dw * 0.5 - 0.3, uc + dw * 0.5 + 0.3, g + 0.2, dtop + (0.12 if low else 0.3)):
						f.blinds.append({"ua": uc - dw * 0.5, "ub": uc + dw * 0.5, "ya": g + 0.12, "yb": dtop, "kind": "blind_door", "level": 0, "fate": fate, "seed": seed, "g": g, "balcony": false})
						continue
				elif pick < 0.58 and s.style != "warehouse" and dtop - g > 2.6:
					var sw := minf(s.bay - 0.7, 2.1)
					if _free(w, all, uc - sw * 0.5 - 0.3, uc + sw * 0.5 + 0.3, g + 0.95, dtop + 0.1):
						f.blinds.append({"ua": uc - sw * 0.5, "ub": uc + sw * 0.5, "ya": g + 0.92, "yb": dtop - 0.55, "kind": "blind_shop", "level": 0, "fate": fate, "seed": seed, "g": g, "balcony": false})
						continue
			if wh < 0.9 or skip:
				continue
			# a tall window down to the floor with a balcony, upstairs, on some
			var tall := level > 0 and floor_y - g > 2.7 and ArchSurface.hash01("%s%s%d" % [s.id, side, i], 5) < 0.38 and s.style != "warehouse" and s.style != "market"
			if tall and _free(w, all, uc - s.win_w * 0.5 - 0.55, uc + s.win_w * 0.5 + 0.55, floor_y + 0.02, floor_y + 0.2 + wh + 0.95):
				f.blinds.append({"ua": uc - s.win_w * 0.5, "ub": uc + s.win_w * 0.5, "ya": floor_y + 0.2, "yb": minf(top, floor_y + 0.2 + wh + 0.55), "kind": "blind_window", "level": level, "fate": fate, "seed": seed, "g": g, "balcony": true})
				continue
			if not _free(w, all, uc - s.win_w * 0.5 - 0.3, uc + s.win_w * 0.5 + 0.3, sill - 0.15, sill + wh + 0.25):
				continue
			f.blinds.append({"ua": uc - s.win_w * 0.5, "ub": uc + s.win_w * 0.5, "ya": sill, "yb": sill + wh, "kind": "blind_window", "level": level, "fate": fate, "seed": seed, "g": g, "balcony": false})
		floor_y += STOREY
	return f

# --- boxes -------------------------------------------------------------------------------------------------------

func _breached(x: float, y: float, z: float, pad: float) -> bool:
	for h: Dictionary in breaches:
		var a: Vector3 = h["min"]
		var b: Vector3 = h["max"]
		if x > a.x - pad and x < b.x + pad and y > a.y - pad and y < b.y + pad and z > a.z - pad and z < b.z + pad:
			return true
	return false

func _cuts(lo: float, hi: float, extra: Array, grid: float) -> PackedFloat32Array:
	var c: Array = [lo, hi]
	var k := floorf(lo / grid) + 1.0
	while k * grid < hi - 0.001:
		c.append(k * grid)
		k += 1.0
	for e: float in extra:
		if e > lo + 0.001 and e < hi - 0.001:
			c.append(e)
	c.sort()
	var out := PackedFloat32Array()
	for v: float in c:
		if out.is_empty() or v - out[out.size() - 1] > 0.001:
			out.append(v)
	return out

func _g4(axis: int, dir: int, ga: float, gc: float) -> PackedFloat32Array:
	if (axis == 0) == (dir > 0):
		return PackedFloat32Array([gc, ga, ga, gc])
	return PackedFloat32Array([ga, gc, gc, ga])

## Draws one box of a building's shell: facade on the faces that lie on the outside, old rooms on the others.
func box(b: Dictionary, bi: int, id: String) -> void:
	var s: Shell = shells[id]
	var mn := v3(b["min"])
	var mx := v3(b["max"])
	var split := s.mn.y + STOREY
	var cx := (mn.x + mx.x) * 0.5
	var cz := (mn.z + mx.z) * 0.5
	var probe_y := mn.y + minf(1.2, (mx.y - mn.y) * 0.5)
	for face in 4:
		var axis := 0 if face < 2 else 2
		var dir := 1 if face % 2 == 0 else -1
		var plane := (mx.x if dir > 0 else mn.x) if axis == 0 else (mx.z if dir > 0 else mn.z)
		var hull := (s.mx.x if dir > 0 else s.mn.x) if axis == 0 else (s.mx.z if dir > 0 else s.mn.z)
		var lo := mn.z if axis == 0 else mn.x
		var hi := mx.z if axis == 0 else mx.x
		var px := plane + dir * 0.15 if axis == 0 else cx
		var pz := plane + dir * 0.15 if axis == 2 else cz
		var narrow := hi - lo <= 0.65
		var on_hull := absf(plane - hull) <= 0.03
		if on_hull or (not narrow and not _sp.roofed(px, probe_y, pz)):
			# the street side, or a court open to the sky
			var side := ("e" if dir > 0 else "w") if axis == 0 else ("s" if dir > 0 else "n")
			var f: Front = s.fronts.get(side) if on_hull else null
			_facade(s, f, bi, axis, dir, plane, lo, hi, mn.y, mx.y, split)
		elif narrow:
			# the thickness of a wall seen in an opening: dressed stone, or broken masonry where it was knocked through
			var skin := s.broken if _breached(px, probe_y, pz, 0.25) else s.trim
			_plain(bi, axis, dir, plane, lo, hi, mn.y, mx.y, skin)
		else:
			_room(s, bi, axis, dir, plane, lo, hi, mn.y, mx.y)
	var thin := minf(mx.x - mn.x, mx.z - mn.z) <= 1.3
	var slab := mx.y - mn.y <= 0.6
	var top: ArchSkin
	if mx.y >= s.mx.y - (0.45 if s.roof == "flat" else 0.05):
		top = s.broken if (thin and s.roof == "none" and not _sp.roofed(cx, mx.y + 0.05, cz)) else s.roof_top
	elif thin:
		var above := _sp.ceil_above(cx, mx.y + 0.05, cz)
		top = s.trim if (above < INF and above - mx.y < 3.3 and not _breached(cx, mx.y + 0.1, cz, 0.15)) else s.broken
	else:
		top = s.floor if slab else _sf.skin("granite_slab", Color.WHITE, s.h)
	_flat(bi, 1, mx.y, mn, mx, top)
	var bottom := (s.broken if _breached(cx, mn.y - 0.1, cz, 0.15) else s.trim) if thin else s.ceiling
	_flat(bi, -1, mn.y, mn, mx, bottom)
	if not thin:
		_m.joists(_sp, bi, mn, mx, _joist)

func _flat(bi: int, dir: int, plane: float, mn: Vector3, mx: Vector3, skin: ArchSkin) -> void:
	var xs := _cuts(mn.x, mx.x, [], 4.0)
	var zs := _cuts(mn.z, mx.z, [], 4.0)
	_m.ground = -1000.0
	_m.ledge = 1000.0
	for i in xs.size() - 1:
		for j in zs.size() - 1:
			if _sp.face_hidden(bi, 1, dir, plane, xs[i], xs[i + 1], zs[j], zs[j + 1]):
				continue
			_m.rect(1, dir, plane, xs[i], xs[i + 1], zs[j], zs[j + 1], skin)

func _plain(bi: int, axis: int, dir: int, plane: float, lo: float, hi: float, y0: float, y1: float, skin: ArchSkin) -> void:
	var us := _cuts(lo, hi, [], _m.patch(2.0))
	var ys := _cuts(y0, y1, [], _m.patch(1.6))
	_m.ledge = 1000.0
	for i in us.size() - 1:
		for j in ys.size() - 1:
			var um := (us[i] + us[i + 1]) * 0.5
			if _sp.face_hidden(bi, axis, dir, plane, us[i], us[i + 1], ys[j], ys[j + 1]):
				continue
			_m.ground = y0
			_m.rect(axis, dir, plane, us[i], us[i + 1], ys[j], ys[j + 1], skin)

func _room(s: Shell, bi: int, axis: int, dir: int, plane: float, lo: float, hi: float, y0: float, y1: float) -> void:
	var us := _cuts(lo, hi, [], 2.0)
	var lines: Array = []
	var f := s.mn.y
	while f < y1:
		lines.append(f)
		lines.append(f + 1.1)
		f += STOREY
	var ys := _cuts(y0, y1, lines, _m.patch(1.6))
	_m.ledge = 1000.0
	for i in us.size() - 1:
		var um := (us[i] + us[i + 1]) * 0.5
		var rx := plane + dir * 0.3 if axis == 0 else um
		var rz := um if axis == 0 else plane + dir * 0.3
		for j in ys.size() - 1:
			var ym := (ys[j] + ys[j + 1]) * 0.5
			if _sp.face_hidden(bi, axis, dir, plane, us[i], us[i + 1], ys[j], ys[j + 1]):
				continue
			var storey := s.mn.y + floorf((ym - s.mn.y) / STOREY) * STOREY
			var fl := _sp.floor_below(rx, storey + 0.4, rz)
			var dado := ym - storey < 1.1 and absf(fl - storey) < 0.25
			var wet := not _sp.roofed(rx, ym, rz)
			_m.ground = fl if fl > -INF else y0
			_m.rect(axis, dir, plane, us[i], us[i + 1], ys[j], ys[j + 1], s.dado if dado else (s.inside_wet if wet else s.inside))

func _facade(s: Shell, f: Front, bi: int, axis: int, dir: int, plane: float, lo: float, hi: float, y0: float, y1: float, split: float) -> void:
	var cut: Array = []
	if f != null:
		cut = f.blinds + f.bands
	var extra: Array = []
	for c: Dictionary in cut:
		extra.append(c["ua"])
		extra.append(c["ub"])
	var us := _cuts(lo, hi, extra, _m.patch(2.0))
	var gs := PackedFloat32Array()
	for u: float in us:
		var px := plane + dir * 0.3 if axis == 0 else u
		var pz := u if axis == 0 else plane + dir * 0.3
		var g := _sp.street(px, pz, s.mn.y, y1)
		gs.append(y0 if is_nan(g) else g)
	var top_ledge := (f.cornice if (f != null and f.whole) else s.mx.y - 0.3)
	for i in us.size() - 1:
		var um := (us[i] + us[i + 1]) * 0.5
		var gi := (gs[i] + gs[i + 1]) * 0.5
		var low_roof := s.sheltered != null and _sp.ceil_above(plane + dir * 0.3 if axis == 0 else um, gi + 1.0, um if axis == 0 else plane + dir * 0.3) < gi + 3.3
		var col: Array = []
		var yx: Array = [split]
		for c: Dictionary in cut:
			if um > c["ua"] and um < c["ub"]:
				col.append(c)
				yx.append(c["ya"])
				yx.append(c["yb"])
		var ys := _cuts(y0, y1, yx, _m.patch(1.6))
		for j in ys.size() - 1:
			var ya := ys[j]
			var yb := ys[j + 1]
			var ym := (ya + yb) * 0.5
			var inside := false
			var ledge := top_ledge
			for c: Dictionary in col:
				if ym > c["ya"] and ym < c["yb"]:
					inside = true
				elif c["kind"] != "band" and float(c["ya"]) >= yb - 0.01 and float(c["ya"]) < ledge:
					ledge = float(c["ya"]) - 0.08
			if inside or _sp.face_hidden(bi, axis, dir, plane, us[i], us[i + 1], ya, yb):
				continue
			_m.ledge = ledge
			_m.rect(axis, dir, plane, us[i], us[i + 1], ya, yb, (s.sheltered if low_roof else s.ground) if ym < split else s.upper, _g4(axis, dir, gs[i], gs[i + 1]))
	_m.ledge = 1000.0

# --- dressing ----------------------------------------------------------------------------------------------------

## Dresses every building. Call once, after all boxes are drawn.
func dress() -> void:
	for s: Shell in shells.values():
		var labelled := false
		for side: String in ["s", "e", "w", "n"]:
			var f: Front = s.fronts.get(side)
			if f == null:
				continue
			labelled = _front(s, f, not labelled) or labelled
			_fill_blank(s, f)
		for side: String in ["s", "e", "w", "n"]:
			if not s.fronts.has(side):
				_fill_gable(s, side)
		if s.roof == "tile":
			_tile_roof(s)
	_m.ground = -1000.0
	_m.ledge = 1000.0
	_m.detail = false

## What a side wall in this town has where the plan left it bare: a window shut behind its louvres for twenty
## years, a doorway bricked up long before that, the ghost of an advertisement painted on the plaster.
## All of it lies on the wall, a few centimetres proud at most.
var _ads := 0
func _fill_blank(s: Shell, f: Front) -> void:
	if s.style in ["market", "warehouse"]:
		return
	var w := f.wall
	var taken: Array = f.holes + f.gaps + f.bands + f.blinds + _holes(s, w, reserved, false)
	for sp: Dictionary in spots:
		if int(sp["wall"]) == f.index:
			var p: Vector3 = sp["pos"]
			var su := p.z if w.axis == 0 else p.x
			var sz: Vector2 = sp["size"]
			taken.append({"ua": su - sz.x * 0.5, "ub": su + sz.x * 0.5, "ya": p.y - sz.y * 0.5, "yb": p.y + sz.y * 0.5})
	_fill(s, w, f.side, taken, f.index, (f.cornice - 0.35) if f.whole else (w.y1 - 0.45), 0.5)

## The sides the plan never looked at (gable ends, walls on a back lane): the same, and the first choice for an
## advertisement, since nothing was ever built against them.
func _fill_gable(s: Shell, side: String) -> void:
	if s.style in ["market", "warehouse", "station"]:
		return
	var w: Wall
	match side:
		"e": w = _wall(0, 1, s.mx.x, s.mn.z, s.mx.z, s.mn.y, s.mx.y)
		"w": w = _wall(0, -1, s.mn.x, s.mn.z, s.mx.z, s.mn.y, s.mx.y)
		"s": w = _wall(2, 1, s.mx.z, s.mn.x, s.mx.x, s.mn.y, s.mx.y)
		_: w = _wall(2, -1, s.mn.z, s.mn.x, s.mx.x, s.mn.y, s.mx.y)
	if w.u1 - w.u0 < 3.0:
		return
	_fill(s, w, side, _holes(s, w, _openings) + _holes(s, w, breaches) + _holes(s, w, _bands, false) + _holes(s, w, reserved, false), -1, w.y1 - 0.6, 0.9)

func _fill(s: Shell, w: Wall, side: String, taken: Array, index: int, limit: float, ad_chance: float) -> void:
	var r := ArchSurface.rng("blank:%s:%s" % [s.id, side])
	var ad_here := false
	var floor_y := s.mn.y
	if s.style == "granite":
		_granite_foot(s, w, taken, r)
	while floor_y < w.y1 - 2.4:
		var u := w.u0 + 1.0
		while u < w.u1 - 2.1:
			var g := _street(w, u + 0.55)
			if is_nan(g) or floor_y < g - 0.5:
				u += 0.5
				continue
			# a smaller house built into this one's front has corners of its own: nothing is put across them
			if _lodger(s, w, u - 0.3, u + 1.5, floor_y + 1.0):
				u += 0.5
				continue
			var at_street := floor_y - g < 1.2
			# only where somebody can stand and look at it: a wall on the outside of the town stays bare
			var seen := w.at(u + 0.55, 0.0, 2.0)
			if _sp.floor_below(seen.x, floor_y + 1.5, seen.z) < g - 8.0:
				u += 0.5
				continue
			var out := w.at(u + 0.55, 0.0, 0.3)
			var head := minf(limit, _sp.ceil_above(out.x, (g if at_street else floor_y) + 1.0, out.z) - 0.4)
			# the painted advertisement wants a long clear stretch upstairs
			if not at_street and not ad_here and _ads < ads_max and s.sheltered != null and u + 3.7 < w.u1 and head - floor_y > 2.5 and r.randf() < ad_chance \
					and _clear(taken, u - 0.3, u + 3.8, floor_y + 0.8, floor_y + 2.3) and _free(w, [], u, u + 3.5, floor_y + 0.95, floor_y + 2.2) \
					and not _behind_tree(w.at(u + 1.75, floor_y + 1.6, 0.0), w.normal):
				taken.append({"ua": u, "ub": u + 3.5, "ya": floor_y + 0.95, "yb": floor_y + 2.2})
				spots.append({"kind": "ad_ghost", "wall": index, "pos": w.at(u + 1.75, floor_y + 1.575, 0.0), "normal": w.normal, "right": w.right, "size": Vector2(3.5, 1.25), "text": str(_ads % 6), "seed": r.randi()})
				_ads += 1
				ad_here = true
				u += 5.0
				continue
			var door := at_street and r.randf() < 0.4
			var ya := g if door else ((g + 1.0) if at_street else floor_y + 0.9)
			var yb := minf(head, (g + 2.25) if door else ya + minf(s.win_h, 1.5))
			if yb - ya < (2.0 if door else 1.0) or not _clear(taken, u - 1.1, u + 2.2, ya - 0.3, yb + 0.4) or not _free(w, [], u - 0.25, u + 1.35, ya + (0.1 if door else 0.0), yb + 0.28):
				u += 0.5
				continue
			var ua := u
			var ub := u + (1.15 if door else minf(s.win_w, 1.1))
			taken.append({"ua": ua, "ub": ub, "ya": ya, "yb": yb})
			_m.ground = g
			_m.ledge = 1000.0
			_surround(s, w, ua, ub, ya, yb, not door)
			if door:
				var brick := _sf.skin("brick", Color(0.93, 0.9, 0.86), r.randf(), {"damp": 0.55})
				# flush with the plinth below, a finger back from the jambs above
				_wbox(w, ua, ub, ya, ya + 0.88, 0.0, 0.078, brick, "xXYZ")
				_wquad(w, ua, ub, ya + 0.88, yb, 0.014, brick)
			else:
				var uc := (ua + ub) * 0.5
				_m.mid = true
				for leaf: Array in [[ua, uc - 0.008], [uc + 0.008, ub]]:
					if r.randf() < 0.1:
						_wquad(w, float(leaf[0]), float(leaf[1]), ya, yb, 0.004, _void)
						continue
					_wbox(w, float(leaf[0]), float(leaf[1]), ya, yb - r.randf() * 0.03, 0.0, 0.03, _shutter_skin(s, r), "xXyYZ")
				_m.mid = false
			u += 3.0 + r.randf() * 1.4
		floor_y += STOREY

func _lodger(s: Shell, w: Wall, ua: float, ub: float, y: float) -> bool:
	for o: Shell in shells.values():
		if o == s or (o.mx.x - o.mn.x) * (o.mx.z - o.mn.z) >= (s.mx.x - s.mn.x) * (s.mx.z - s.mn.z):
			continue
		for u: float in [ua, ub]:
			var p := w.at(u, y, -0.15)
			if p.x > o.mn.x and p.x < o.mx.x and p.y > o.mn.y and p.y < o.mx.y and p.z > o.mn.z and p.z < o.mx.z:
				return true
	return false

func _behind_tree(p: Vector3, normal: Vector3) -> bool:
	for t: Vector3 in _trees:
		var d := Vector3(t.x - p.x, 0.0, t.z - p.z)
		var out := d.dot(normal)
		if out > 0.0 and out < 11.0 and (d - normal * out).length() < 4.0:
			return true
	return false

## What a long granite wall has between its windows, at the foot: a buttress leaning on it, a narrow arched doorway
## walled up with rubble, an iron ring to tie a mule to, and all along it the dark of rising damp. Nothing stands
## more than a hand proud of the wall.
func _granite_foot(s: Shell, w: Wall, taken: Array, r: RandomNumberGenerator) -> void:
	var damp := _sf.skin("concrete", Color("#454d3f"), s.h, {"damp": 1.0, "wear": 0.45, "under": "granite"})
	var pale := _pale_granite()
	var u := w.u0 + 0.3
	while u < w.u1 - 0.8:
		var g := _street(w, u + 0.25)
		if not is_nan(g) and absf(g - s.mn.y) < 0.5 and _clear(taken, u, u + 0.5, g + 0.3, g + 1.5) and _free(w, [], u, u + 0.5, g + 0.9, g + 1.4):
			_m.ground = g
			_m.ledge = 1000.0
			_wquad(w, u, u + 0.5, g + 0.86, g + 1.12 + r.randf() * 0.22, 0.004, damp)
		u += 0.5
	var kind := 0
	u = w.u0 + 0.5
	while u < w.u1 - 1.8:
		var g := _street(w, u + 0.65)
		if is_nan(g) or absf(g - s.mn.y) > 0.5 or not _clear(taken, u, u + 1.3, g, g + 3.0) or not _free(w, [], u, u + 1.3, g + 0.1, g + 2.9):
			u += 0.1
			continue
		var out := w.at(u + 0.65, 0.0, 0.3)
		if _sp.ceil_above(out.x, g + 1.0, out.z) < g + 3.4:
			u += 0.5
			continue
		taken.append({"ua": u, "ub": u + 1.3, "ya": g, "yb": g + 2.9})
		_m.ground = g
		_m.ledge = 1000.0
		var uc := u + 0.65
		match kind % 4:
			0, 2:
				# a wide foot, a narrower shaft, a sloped head
				_m.detail = true
				_wbox(w, uc - 0.27, uc + 0.27, g + 0.86, g + 1.9, 0.0, 0.11, pale)
				_wbox(w, uc - 0.22, uc + 0.22, g + 1.9, g + 2.6, 0.0, 0.08, pale)
				_wbox(w, uc - 0.17, uc + 0.17, g + 2.6, g + 2.86, 0.0, 0.045, pale)
				_m.detail = false
				_m.far = true
				_wquad(w, uc - 0.25, uc + 0.25, g + 0.86, g + 2.7, 0.05, pale)
				_m.far = false
			1:
				_blind_arch(s, w, uc, 0.42, g, r)
			_:
				# the ring: a staple and a hoop hanging from it
				_m.detail = true
				_wbox(w, uc - 0.03, uc + 0.03, g + 1.34, g + 1.4, 0.0, 0.05, _rust, "xXyYZ")
				for k in 8:
					var am := TAU * (float(k) + 0.5) / 8.0
					_wpanel(w, uc + cos(am) * 0.085, g + 1.27 + sin(am) * 0.085, 0.07, 0.018, 0.03, 0.048, _rust, (am + PI * 0.5) * w.flip)
				_m.detail = false
		kind += 1
		u += 1.3

## Dressed stone, sawn smooth, against the rough wall it is set in: the arch and the buttress read from across a square.
func _pale_granite() -> ArchSkin:
	return _sf.skin("granite_slab", Color.WHITE, 0.9, {"damp": 0.15})

func _blind_arch(s: Shell, w: Wall, uc: float, rad: float, g: float, r: RandomNumberGenerator) -> void:
	var ua := uc - rad
	var ub := uc + rad
	var spring := g + 1.75
	var pale := _pale_granite()
	var rubble := _sf.skin("stone", Color(0.82, 0.79, 0.74), r.randf(), {"damp": 0.75})
	# the walling-up, a finger back from the arch stones
	_wquad(w, ua, ub, g + 0.86, spring, 0.012, rubble)
	var n := 7
	for k in n:
		var a0 := PI * float(k) / float(n)
		var a1 := PI * float(k + 1) / float(n)
		_m.tri(w.at(uc, spring, 0.012), w.at(uc - w.flip * cos(a1) * rad, spring + sin(a1) * rad, 0.012), w.at(uc - w.flip * cos(a0) * rad, spring + sin(a0) * rad, 0.012), rubble)
	_m.detail = true
	_wbox(w, ua - 0.17, ua, g + 0.86, spring, 0.0, 0.06, pale)
	_wbox(w, ub, ub + 0.17, g + 0.86, spring, 0.0, 0.06, pale)
	for k in n:
		var a := PI * (float(k) + 0.5) / float(n)
		var key := k == n / 2
		var long := 0.3 if key else (0.24 if k % 2 == 0 else 0.2)
		var rr := rad + long * 0.5
		_wpanel(w, uc - cos(a) * rr, spring + sin(a) * rr, PI * (rad + 0.1) / float(n) - 0.012, long, 0.0, 0.085 if key else 0.06, pale, (PI * 0.5 - a) * w.flip)
	_m.detail = false
	_m.far = true
	_wquad(w, ua - 0.17, ub + 0.17, spring + rad, spring + rad + 0.22, 0.03, pale)
	_m.far = false

func _clear(taken: Array, ua: float, ub: float, ya: float, yb: float) -> bool:
	for o: Dictionary in taken:
		if ua < float(o["ub"]) and ub > float(o["ua"]) and ya < float(o["yb"]) and yb > float(o["ya"]):
			return false
	return true

func _front(s: Shell, f: Front, want_sign: bool) -> bool:
	var w := f.wall
	var length := w.u1 - w.u0
	var mid := (w.u0 + w.u1) * 0.5
	var r := ArchSurface.rng("dress:%s:%s" % [s.id, f.side])
	_m.ledge = f.cornice if f.whole else 1000.0

	# what the dressers get
	var ops: Array[Dictionary] = []
	for o: Dictionary in f.holes + f.gaps + f.blinds:
		var left := (float(o["ua"]) - w.u0) if w.flip > 0 else (w.u1 - float(o["ub"]))
		ops.append({"kind": o["kind"], "rect": Rect2(left, float(o["ya"]) - w.y0, float(o["ub"]) - float(o["ua"]), float(o["yb"]) - float(o["ya"])), "real": not str(o["kind"]).begins_with("blind")})
	f.index = walls.size()
	walls.append({
		"building": s.id, "style": s.style, "side": f.side, "normal": w.normal, "right": w.right,
		"origin": w.at(w.u0 if w.flip > 0 else w.u1, w.y0, 0.0), "width": length, "height": w.y1 - w.y0,
		"tint": s.tint, "ruin": s.ruin, "roof": s.roof, "openings": ops,
	})

	# plinth: granite to knee height, following the street as it climbs, broken by the doors
	var plinth := 0.8
	var step := 0.25
	var start := 0.0
	var level := NAN
	var u := w.u0
	while u < w.u1 + step:
		var ok := false
		var lv := NAN
		if u < w.u1 - 0.0001:
			var um := minf(w.u1, u + step * 0.5)
			lv = _street(w, um)
			ok = not is_nan(lv) and _solid(w, um, lv + 0.4) and _open(w, um, lv + 0.4)
			for o: Dictionary in f.blinds:
				if o["kind"] == "blind_door" and um > float(o["ua"]) - 0.16 and um < float(o["ub"]) + 0.16:
					ok = false
		if not ok or is_nan(level) or absf(lv - level) > 0.03:
			var end := minf(u, w.u1)
			if not is_nan(level) and end - start > 0.2 and level + plinth < w.y1:
				_m.ground = level
				_wbox(w, start, end, level, level + plinth, 0.0, 0.05, s.trim)
				_m.detail = _m.lean
				_wbox(w, start, end, level + plinth, level + plinth + 0.06, 0.0, 0.075, s.trim)
				_m.detail = false
			level = NAN
			if ok:
				start = u
				level = lv
		u += step
	# corner stones, long and short
	var near_corner: Array = f.holes + f.gaps + f.blinds
	for e in 2:
		var a := w.u0 if e == 0 else w.u1 - 0.42
		var b := a + 0.42
		var uc := (a + b) * 0.5
		var g := _street(w, uc)
		if is_nan(g) or g + 2.4 > f.cornice or not _open(w, uc, g + 2.0) or not _solid(w, uc, g + 2.0):
			continue
		var top := minf(f.cornice, _top_at(w, uc, w.y1 + 0.5) - 0.05)
		var y := g + 1.0
		while y < top:
			if not _solid(w, uc, y) or not _open(w, uc, y):
				top = y - 0.4
				break
			y += 0.4
		_m.ground = g
		y = g + plinth + 0.06
		var k := 0
		var y_first := y
		_m.detail = true
		while y < top - 0.1:
			var hh := minf(0.38, top - y)
			var long := k % 2 == 0
			var ia := a if e == 0 else (a - (0.16 if long else 0.0))
			var ib := (b + (0.16 if long else 0.0)) if e == 0 else b
			# never over a window that sits close to the corner
			if _clear(near_corner, ia - 0.17, ib + 0.17, y, y + hh):
				_wbox(w, ia, ib, y, y + hh - 0.015, 0.0, 0.04, s.trim, "xXZ" if _m.lean else "xXyYZ")
			y += hh
			k += 1
		_m.detail = false
		if y > y_first:
			# from far off: one band of stone up the corner
			_m.far = true
			if _clear(near_corner, a - 0.17, b + 0.17, y_first, y):
				_wquad(w, a - (0.08 if e == 1 else 0.0), b + (0.08 if e == 0 else 0.0), y_first, y, 0.02, s.trim)
			_m.far = false
	# string course at every floor line, cornice at the top
	var gm := _street(w, mid)
	_m.ground = w.y0 if is_nan(gm) else gm
	var cy := s.mn.y + STOREY
	_m.detail = _m.lean
	while cy < w.y1 - 1.2:
		for run: Vector2 in _runs(w, cy - 0.05):
			_wbox(w, run.x, run.y, cy - 0.08, cy + 0.07, 0.0, 0.05, s.trim)
			_wbox(w, run.x, run.y, cy + 0.07, cy + 0.11, 0.0, 0.03, s.trim)
		cy += STOREY
	_m.detail = false
	if f.whole:
		_m.ledge = 1000.0
		for run: Vector2 in _runs(w, w.y1 - 0.2):
			_m.detail = _m.lean
			_wbox(w, run.x, run.y, f.cornice - 0.1, f.cornice, 0.0, 0.035, s.trim)
			_wbox(w, run.x, run.y, f.cornice, w.y1 - 0.14, 0.0, 0.08, s.trim)
			_m.detail = false
			_wbox(w, run.x - 0.04, run.y + 0.04, w.y1 - 0.14, w.y1 + 0.02, 0.0, 0.15, s.trim)
			if s.roof == "flat":
				# the coping of the parapet: a low kerb along the edge of the terrace
				var kerb := minf(0.15, maxf(0.065, s.mx.y - w.y1))
				_wbox(w, run.x - 0.04, run.y + 0.04, w.y1 + 0.02, w.y1 + kerb, -0.32, 0.15, s.trim, "xXyYzZ")
		_m.ledge = f.cornice

	# real openings: a stone frame, and what is left of what once closed them
	for o: Dictionary in f.holes:
		_frame(s, w, o, r)
	# the tile bands of the wall-run lanes: a stone border round each
	for o: Dictionary in f.bands:
		var ua: float = maxf(o["ua"], w.u0)
		var ub: float = minf(o["ub"], w.u1)
		_m.ground = -1000.0
		_m.detail = _m.lean
		_wbox(w, ua - 0.07, ub + 0.07, float(o["yb"]), float(o["yb"]) + 0.07, 0.0, 0.045, s.trim)
		_wbox(w, ua - 0.07, ub + 0.07, float(o["ya"]) - 0.07, float(o["ya"]), 0.0, 0.045, s.trim)
		_wbox(w, ua - 0.07, ua, float(o["ya"]), float(o["yb"]), 0.0, 0.045, s.trim)
		_wbox(w, ub, ub + 0.07, float(o["ya"]), float(o["yb"]), 0.0, 0.045, s.trim)
		_m.detail = false
	# the windows of the blank wall
	for o: Dictionary in f.blinds:
		_blind_window(s, w, o)

	# a downpipe from the eaves, rusted, sometimes broken off half way
	var all: Array = f.holes + f.gaps + f.bands + f.blinds
	if f.whole and length > 4.0 and s.roof == "tile":
		var pu := (w.u0 + 0.62) if r.randf() < 0.5 else (w.u1 - 0.62)
		var g := _street(w, pu)
		if not is_nan(g) and _free(w, all, pu - 0.25, pu + 0.25, g + 0.2, f.cornice - 0.05):
			var from := g + 0.12
			if r.randf() < 0.35 * s.ruin + 0.1:
				from = g + (f.cornice - g) * (0.35 + 0.4 * r.randf())
			_m.ground = g
			_m.detail = true
			var pipe := _sf.skin("metal", Color("#5d6660"), r.randf(), {"wear": 0.75})
			_m.column(w.at(pu, from, 0.085), 0.048, 0.048, f.cornice - from, 6, pipe, false)
			var by := from + 0.3
			while by < f.cornice - 0.2:
				_wbox(w, pu - 0.075, pu + 0.075, by, by + 0.035, 0.0, 0.14, _rust)
				by += 1.5
			_m.detail = false

	# the shop sign goes over the first real door when there is one
	var signed := false
	if want_sign and s.label != "":
		var door: Dictionary = {}
		for o: Dictionary in f.holes:
			if o["kind"] != "window" and float(o["yb"]) - float(o["ya"]) > 1.8 and _open(w, (float(o["ua"]) + float(o["ub"])) * 0.5, float(o["ya"]) + 1.0):
				door = o
				break
		var uc := mid
		if not door.is_empty():
			uc = clampf((float(door["ua"]) + float(door["ub"])) * 0.5, w.u0 + 1.6, w.u1 - 1.6)
		var g := _street(w, uc)
		var y := (float(door["yb"]) + 0.62) if not door.is_empty() else ((w.y0 if is_nan(g) else g) + 2.95)
		var width := minf(length - 1.0, maxf(1.8, 0.34 * (s.label.length() + 2)))
		if y + 0.3 < w.y1 and (not door.is_empty() or _free(w, all, uc - width * 0.5, uc + width * 0.5, y - 0.3, y + 0.3)):
			_spot(f, "shop", uc, y, width, 0.52, s.label, r.randi())
			# the board itself: a painted plank in a frame
			_m.ground = -1000.0
			var board := _sf.skin("wood_painted", ArchSurface.faded(s.shutter_tint.darkened(0.35), 0.1), r.randf(), {"wear": 0.45})
			_wbox(w, uc - width * 0.5, uc + width * 0.5, y - 0.26, y + 0.26, 0.0, 0.045, board)
			var edge := _sf.skin("wood_painted", ArchSurface.faded(s.frame_tint, 0.1), r.randf(), {"wear": 0.6})
			_wbox(w, uc - width * 0.5 - 0.04, uc + width * 0.5 + 0.04, y + 0.26, y + 0.31, 0.0, 0.065, edge)
			_wbox(w, uc - width * 0.5 - 0.04, uc + width * 0.5 + 0.04, y - 0.31, y - 0.26, 0.0, 0.065, edge)
			signed = true

	# growth and the notices of the evacuation: places only, the dressers draw them
	var count := int(round((length / 9.0) * (0.4 + s.ruin) * r.randf() * 2.0))
	for i in count:
		var uc := w.u0 + 0.8 + r.randf() * maxf(0.1, length - 1.6)
		var g := _street(w, uc)
		var hgt := 3.0 + r.randf() * 6.0
		if is_nan(g) or not _solid(w, uc, g + 2.6) or not _open(w, uc, g + 2.6):
			continue
		hgt = minf(w.y1 - g - 0.3, hgt)
		_spot(f, "creeper", uc, g + hgt * 0.5, 1.6 + r.randf() * 2.4, hgt, "", r.randi())
	if f.whole and length > 5.0:
		_spot(f, "hanging", mid, f.cornice - 0.6, length - 1.0, 1.2, "", r.randi())
	if r.randf() < 0.35 and length > 4.0:
		var uc := w.u0 + 1.2 + r.randf() * (length - 2.4)
		var g := _street(w, uc)
		if not is_nan(g) and _free(w, all, uc - 0.4, uc + 0.4, g + 1.3, g + 2.0):
			_spot(f, "notice", uc, g + 1.65, 0.62, 0.46, "", r.randi())
	return signed

func _spot(f: Front, kind: String, u: float, y: float, width: float, height: float, text: String, seed: int) -> void:
	var w := f.wall
	spots.append({"kind": kind, "wall": f.index, "pos": w.at(u, y, 0.0), "normal": w.normal, "right": w.right, "size": Vector2(width, height), "text": text, "seed": seed})

func _surround(s: Shell, w: Wall, ua: float, ub: float, ya: float, yb: float, sill: bool) -> void:
	var j := 0.15
	var was := _m.detail
	_m.detail = true
	var jamb := "xXZ" if _m.lean else "xXyYZ"
	_wbox(w, ua - j, ua, ya, yb, 0.0, 0.055, s.trim, jamb)
	_wbox(w, ub, ub + j, ya, yb, 0.0, 0.055, s.trim, jamb)
	_wbox(w, ua - j - 0.04, ub + j + 0.04, yb, yb + 0.2, 0.0, 0.07, s.trim)
	_wbox(w, ua - j - 0.07, ub + j + 0.07, yb + 0.2, yb + 0.25, 0.0, 0.1, s.trim)
	if sill:
		_wbox(w, ua - j - 0.06, ub + j + 0.06, ya - 0.1, ya, 0.0, 0.12, s.trim)
	_m.detail = was
	# from far off the same stones are flat bands
	_m.far = true
	_wquad(w, ua - j, ua, ya, yb, 0.03, s.trim)
	_wquad(w, ub, ub + j, ya, yb, 0.03, s.trim)
	_wquad(w, ua - j - 0.06, ub + j + 0.06, yb, yb + 0.25, 0.04, s.trim)
	if sill:
		_wquad(w, ua - j - 0.06, ub + j + 0.06, ya - 0.1, ya, 0.05, s.trim)
	_m.far = false

func _shutter_skin(s: Shell, r: RandomNumberGenerator) -> ArchSkin:
	return _sf.skin("louvre", s.shutter_tint, r.randf(), {"wear": 0.35 + 0.5 * r.randf()})

func _boards(w: Wall, ua: float, ub: float, ya: float, yb: float, r: RandomNumberGenerator, d: float) -> void:
	var count := maxi(2, int(round((yb - ya) / 0.42)))
	var skin := _sf.skin("planks_old", Color.WHITE, r.randf(), {"damp": 0.4})
	var was := _m.detail
	_m.detail = true
	for i in count:
		if r.randf() < 0.14:
			continue
		var y := ya + (float(i) + 0.5) / float(count) * (yb - ya) + (r.randf() - 0.5) * 0.08
		var width := ub - ua + 0.24 + r.randf() * 0.14
		_wpanel(w, (ua + ub) * 0.5 + (r.randf() - 0.5) * 0.06, y, width, 0.16 + r.randf() * 0.05, d, d + 0.024, skin, (r.randf() - 0.5) * 0.14)
	_m.detail = was
	# from far off: one sheet of boards
	_m.far = true
	_wquad(w, ua - 0.1, ub + 0.1, ya + 0.04, yb - 0.04, d + 0.01, skin)
	_m.far = false

## Shutters thrown open against the wall either side of a window: one may be gone, one may hang from its top hinge.
func _shutters(s: Shell, w: Wall, ua: float, ub: float, ya: float, yb: float, r: RandomNumberGenerator, keep: float) -> void:
	var height := yb - ya
	var lw := (ub - ua) * 0.5
	for side_sign: float in [-1.0, 1.0]:
		var fate := r.randf()
		var skin := _shutter_skin(s, r)
		var a := r.randf()
		if fate < keep:
			continue
		var c := (ua - 0.15 - lw * 0.5 - 0.03) if side_sign < 0.0 else (ub + 0.15 + lw * 0.5 + 0.03)
		if c - lw * 0.5 < w.u0 + 0.05 or c + lw * 0.5 > w.u1 - 0.05:
			continue
		if not _solid(w, c, ya + height * 0.5) or not _open(w, c, ya + height * 0.5):
			continue
		var hangs := fate > 0.78
		var hang := ((0.12 + a * 0.3) * side_sign * w.flip) if hangs else (a - 0.5) * 0.04
		_m.mid = true
		_wpanel(w, c + (side_sign * 0.08 if hangs else 0.0), ya + height * 0.5 - (0.12 if hangs else 0.0), lw, height, 0.006, 0.042, skin, hang)
		_m.mid = false

## Stone frame round a real opening, and the remains of its shutters or door, flat against the wall beside it.
func _frame(s: Shell, w: Wall, o: Dictionary, r: RandomNumberGenerator) -> void:
	var ua: float = o["ua"]
	var ub: float = o["ub"]
	var ya: float = o["ya"]
	var uc := (ua + ub) * 0.5
	if not _open(w, uc, (ya + float(o["yb"])) * 0.5):
		return
	var g := _street(w, uc)
	_m.ground = ya if is_nan(g) else g
	var kind: String = o["kind"]
	var window := kind == "window" or kind == "shopfront"
	var yb := minf(float(o["yb"]), w.y1 - 0.3)
	if kind == "fallen":
		# the lintel came down at one end and lies across the doorway: the jambs, and the beam where it stopped
		var drop := (yb - ya) * 0.3
		var slope := atan2(drop, ub - ua) * (-1.0 if bool(o.get("low_max", false)) else 1.0)
		_m.detail = true
		_wbox(w, ua - 0.15, ua, ya, yb - (0.0 if slope < 0.0 else drop), 0.0, 0.055, s.trim)
		_wbox(w, ub, ub + 0.15, ya, yb - (drop if slope < 0.0 else 0.0), 0.0, 0.055, s.trim)
		_m.detail = false
		_wpanel(w, (ua + ub) * 0.5, yb - drop * 0.5 + 0.13, Vector2(ub - ua + 0.7, drop).length(), 0.28, -0.4, 0.09, _sf.skin("wood", Color("#5a4632"), r.randf(), {"wear": 0.6, "damp": 0.5}), slope * w.flip)
		return
	_surround(s, w, ua, ub, ya, yb, window)
	var width := ub - ua
	var height := yb - ya
	if kind == "arch":
		# keystone, and the springers either side
		_wbox(w, uc - 0.15, uc + 0.15, yb - 0.04, yb + 0.33, 0.0, 0.11, s.trim)
		_wbox(w, ua - 0.2, ua + 0.02, yb - 0.32, yb - 0.2, 0.0, 0.085, s.trim)
		_wbox(w, ub - 0.02, ub + 0.2, yb - 0.32, yb - 0.2, 0.0, 0.085, s.trim)
	if kind == "window" and width < 2.2:
		_shutters(s, w, ua, ub, ya, yb, r, 0.3)
	elif kind == "door" and r.randf() < 0.6:
		var c := (ua - 0.15 - width * 0.5 - 0.04) if r.randf() < 0.5 else (ub + 0.15 + width * 0.5 + 0.04)
		if c - width * 0.5 > w.u0 + 0.05 and c + width * 0.5 < w.u1 - 0.05 and _solid(w, c, ya + 1.0) and _open(w, c, ya + 1.0) and _solid(w, c - width * 0.5 + 0.05, ya + 1.0) and _solid(w, c + width * 0.5 - 0.05, ya + 1.0):
			_wpanel(w, c, ya + height * 0.5 + 0.01, width, height - 0.04, 0.006, 0.05, _sf.skin("door", s.frame_tint, r.randf(), {"wear": 0.4 + 0.4 * r.randf()}), (r.randf() - 0.5) * 0.03)
	elif kind == "shopfront":
		# the box of a roller shutter over the opening, rusted where it stopped
		_wbox(w, ua - 0.1, ub + 0.1, yb + 0.25, yb + 0.55, 0.0, 0.13, _sf.skin("metal", Color("#6c6f6b"), r.randf(), {"wear": 0.7}))

## A window that was never a hole: set back into the wall in a stone surround, then boarded, shuttered or left
## smashed. `o` comes from the plan, so the wall was cut round it.
func _blind_window(s: Shell, w: Wall, o: Dictionary) -> void:
	if o["kind"] == "blind_door":
		_blind_door(s, w, o)
		return
	if o["kind"] == "blind_shop":
		_blind_shop(s, w, o)
		return
	if str(o.get("story", "")) == "kitchen":
		_kitchen(s, w, o)
		return
	var ua: float = o["ua"]
	var ub: float = o["ub"]
	var sill: float = o["ya"]
	var top: float = o["yb"]
	var level: int = o["level"]
	var balcony: bool = o["balcony"]
	var r := RandomNumberGenerator.new()
	r.seed = int(o["seed"])
	var width := ub - ua
	var height := top - sill
	var uc := (ua + ub) * 0.5
	var yc := (sill + top) * 0.5
	_m.ground = float(o["g"])
	_surround(s, w, ua, ub, sill, top, not balcony)
	# the reveal: the thickness of the wall round the window
	_m.detail = false
	var rs := s.trim
	_m.ground = -1000.0
	_reveal(w, ua, ub, sill, top, rs)
	_m.ground = float(o["g"])
	# at street level nothing dark and sharp: boards or closed shutters; higher up the smashed glass shows
	var fate: float = o["fate"]
	var closed := (fate < 0.45) if level == 0 else (fate < 0.22)
	var boarded := not closed and (true if level == 0 else fate < 0.5)
	if closed:
		var skin := _shutter_skin(s, r)
		var droop := (r.randf() - 0.5) * 0.12 if r.randf() < 0.3 else 0.0
		_wquad(w, ua, ub, sill, top, -RECESS, _void)
		_wpanel(w, uc - width * 0.25, yc, width * 0.5 - 0.012, height - 0.02, -0.085, -0.05, skin)
		_wpanel(w, uc + width * 0.25, yc - absf(droop) * 0.3, width * 0.5 - 0.012, height - 0.02, -0.08, -0.045, skin, droop)
	elif boarded and level == 0:
		# boards over a sheet of old ply: nothing dark at the height of a head
		_wquad(w, ua, ub, sill, top, -0.05, _sf.skin("planks_old", Color("#b3a894"), r.randf(), {"damp": 0.3}))
		_boards(w, ua, ub, sill, top, r, 0.056)
	else:
		_window_glass(s, w, ua, ub, sill, top, r)
		if boarded:
			_boards(w, ua, ub, sill, top, r, 0.056)
		elif not balcony:
			_shutters(s, w, ua, ub, sill, top, r, 0.45)
	if balcony:
		_balcony(s, w, ua, ub, sill - 0.2, r)
	elif level > 0 and not closed and r.randf() < 0.22:
		# a narrow iron guard across the window, rusted through
		_m.detail = true
		_wbox(w, ua - 0.2, ub + 0.2, sill + 0.78, sill + 0.82, 0.08, 0.125, _rust)
		_wbox(w, ua - 0.2, ub + 0.2, sill - 0.05, sill - 0.015, 0.08, 0.125, _rust)
		for i in 9:
			if r.randf() < 0.15:
				continue
			var bu := ua - 0.18 + (width + 0.36) * float(i) / 8.0
			_wbox(w, bu - 0.008, bu + 0.008, sill - 0.015, sill + 0.78, 0.095, 0.111, _rust, "xXZ")
		_m.detail = false

## The thickness of the wall round an opening that is set back into it.
func _reveal(w: Wall, ua: float, ub: float, ya: float, yb: float, skin: ArchSkin) -> void:
	var l := ua if w.flip > 0 else ub
	var rr := ub if w.flip > 0 else ua
	_m.quad(w.at(l, ya, 0.0), w.at(l, ya, -RECESS), w.at(l, yb, -RECESS), w.at(l, yb, 0.0), skin)
	_m.quad(w.at(rr, ya, -RECESS), w.at(rr, ya, 0.0), w.at(rr, yb, 0.0), w.at(rr, yb, -RECESS), skin)
	_m.quad(w.at(l, yb, 0.0), w.at(l, yb, -RECESS), w.at(rr, yb, -RECESS), w.at(rr, yb, 0.0), skin)
	_m.quad(w.at(l, ya, -RECESS), w.at(l, ya, 0.0), w.at(rr, ya, 0.0), w.at(rr, ya, -RECESS), skin)

## A street door that leads nowhere: a stone step, panelled leaves shut for twenty years, a fanlight over them.
## Some have lost a leaf to a sheet of ply, some are nailed across.
func _blind_door(s: Shell, w: Wall, o: Dictionary) -> void:
	var ua: float = o["ua"]
	var ub: float = o["ub"]
	var ya: float = o["ya"]
	var yb: float = o["yb"]
	var g: float = o["g"]
	var fate: float = o["fate"]
	var r := RandomNumberGenerator.new()
	r.seed = int(o["seed"])
	_m.ground = g
	_surround(s, w, ua, ub, ya, yb, false)
	_wbox(w, ua - 0.22, ub + 0.22, g - 0.05, ya, 0.0, 0.2, s.trim, "xXYZ")
	_m.ground = -1000.0
	_reveal(w, ua, ub, ya, yb, s.trim)
	_m.ground = g
	_wquad(w, ua, ub, ya, yb, -RECESS, _void)
	var wood := _sf.skin("door", s.frame_tint, r.randf(), {"wear": 0.35 + 0.45 * r.randf()})
	var d := -0.11
	var top := yb
	if yb - ya > 2.5:
		top = yb - 0.42
		_wbox(w, ua, ub, top - 0.04, top + 0.05, d - 0.02, d + 0.06, wood, "yYZ")
		_m.detail = true
		for k in range(1, 3):
			var bu := ua + (ub - ua) * float(k) / 3.0
			_wbox(w, bu - 0.015, bu + 0.015, top + 0.05, yb, d, d + 0.03, wood, "xXZ")
		_m.detail = false
		for k in 3:
			var pane := r.randf()
			if pane > 0.3:
				_wquad(w, ua + (ub - ua) * float(k) / 3.0, ua + (ub - ua) * float(k + 1) / 3.0, top + 0.05, yb, d + 0.01, _glass_dusty if pane > 0.55 else _glass)
	var leaves := 2 if ub - ua > 1.0 else 1
	var lw := (ub - ua) / float(leaves)
	var lost := r.randi() % leaves if fate > 0.8 else -1
	for k in leaves:
		var a := ua + lw * float(k)
		if k == lost:
			_wquad(w, a, a + lw, ya, top - 0.04, d + 0.01, _sf.skin("planks_old", Color("#b3a894"), r.randf(), {"damp": 0.3}))
			continue
		_wbox(w, a + 0.006, a + lw - 0.006, ya + 0.01, top - 0.04, d, d + 0.04, wood, "xXZ")
		_m.detail = true
		for p: Vector2 in [Vector2(0.07, 0.4), Vector2(0.47, 0.93)]:
			_wbox(w, a + 0.09, a + lw - 0.09, ya + (top - ya) * p.x, ya + (top - ya) * p.y, d + 0.04, d + 0.055, wood)
		_m.detail = false
	if fate > 0.5:
		_boards(w, ua, ub, ya + 0.55, top - 0.25, r, 0.056)

## A shop window on the plinth, under what is left of its fascia board: the roller shutter down and rusted,
## boarded over, or the glass still in and blind with dust.
func _blind_shop(s: Shell, w: Wall, o: Dictionary) -> void:
	var ua: float = o["ua"]
	var ub: float = o["ub"]
	var ya: float = o["ya"]
	var yb: float = o["yb"]
	var fate: float = o["fate"]
	var r := RandomNumberGenerator.new()
	r.seed = int(o["seed"])
	_m.ground = float(o["g"])
	_surround(s, w, ua, ub, ya, yb, true)
	_m.ground = -1000.0
	_reveal(w, ua, ub, ya, yb, s.trim)
	var fascia := _sf.skin("wood_painted", ArchSurface.faded(s.shutter_tint.darkened(0.3), 0.15), r.randf(), {"wear": 0.55 + 0.3 * r.randf()})
	_wbox(w, ua - 0.2, ub + 0.2, yb + 0.28, yb + 0.6, 0.0, 0.05, fascia)
	_wbox(w, ua - 0.24, ub + 0.24, yb + 0.6, yb + 0.645, 0.0, 0.085, fascia)
	_m.ground = float(o["g"])
	_wquad(w, ua, ub, ya, yb, -RECESS, _void)
	if str(o.get("story", "")) == "barricade":
		# shut from the inside in a hurry: roofing sheets behind, a door laid across, beams nailed over the lot
		var sheet := _sf.skin("corrugated", Color("#7d8a86"), r.randf(), {"wear": 0.6})
		_wquad(w, ua, ub, ya, yb, -0.07, sheet)
		_wpanel(w, (ua + ub) * 0.5 - 0.1, ya + 0.48, minf(ub - ua - 0.1, 1.9), 0.8, -0.06, -0.02, _sf.skin("door", s.frame_tint, r.randf(), {"wear": 0.6}), 0.04)
		var beam := _sf.skin("planks_old", Color.WHITE, r.randf(), {"damp": 0.4})
		for bm: Array in [[0.62, 0.5], [-0.55, 0.52], [0.03, 0.2], [-0.05, 0.82]]:
			_wpanel(w, (ua + ub) * 0.5, ya + (yb - ya) * float(bm[1]), (ub - ua) * (1.25 if absf(float(bm[0])) > 0.3 else 1.0) + 0.3, 0.2, 0.056, 0.1, beam, float(bm[0]))
		spots.append({"kind": "story_barricade", "wall": -1, "pos": w.at((ua + ub) * 0.5, (ya + yb) * 0.5, 0.0), "normal": w.normal, "right": w.right, "size": Vector2(ub - ua, yb - ya), "text": "", "seed": 0})
	elif fate < 0.4:
		_wquad(w, ua, ub, ya, yb, -0.08, _sf.skin("shutter", Color.WHITE, r.randf(), {"under": "rust", "wear": 0.35 + 0.4 * r.randf()}))
		_wbox(w, ua, ub, yb - 0.2, yb, -0.14, 0.0, _sf.skin("metal", Color("#6c6f6b"), r.randf(), {"wear": 0.7}), "yZ")
	elif fate < 0.72:
		_wquad(w, ua, ub, ya, yb, -0.05, _sf.skin("planks_old", Color("#b3a894"), r.randf(), {"damp": 0.3}))
		_boards(w, ua, ub, ya, yb, r, 0.056)
	else:
		var wood := _sf.skin("wood_painted", s.frame_tint, r.randf(), {"wear": 0.45 + 0.4 * r.randf()})
		var uc := (ua + ub) * 0.5
		_wbox(w, ua, ua + 0.06, ya, yb, -0.13, -0.08, wood, "XZ")
		_wbox(w, ub - 0.06, ub, ya, yb, -0.13, -0.08, wood, "xZ")
		_wbox(w, ua + 0.06, ub - 0.06, yb - 0.06, yb, -0.13, -0.08, wood, "yZ")
		_wbox(w, ua + 0.06, ub - 0.06, ya, ya + 0.09, -0.13, -0.08, wood, "YZ")
		_wbox(w, uc - 0.03, uc + 0.03, ya + 0.09, yb - 0.06, -0.13, -0.075, wood, "xXZ")
		_wquad(w, ua + 0.06, uc - 0.03, ya + 0.09, yb - 0.06, -0.11, _glass_dusty)
		_wquad(w, uc + 0.03, ub - 0.06, ya + 0.09, yb - 0.06, -0.11, _glass_dusty)
		_boards(w, ua, ub, ya + 0.15, ya + 0.15 + 0.5 * (yb - ya), r, 0.056)

## A window with the glass gone and an iron grille over it, and behind it a kitchen left in the middle of a meal:
## tiled wall, table, a chair pushed back, shelves, a lamp. The room is inside the wall's own collision box, so
## nobody can be in it; the dressers lay the table (see the spot "story_kitchen").
func _kitchen(s: Shell, w: Wall, o: Dictionary) -> void:
	var ua: float = o["ua"]
	var ub: float = o["ub"]
	var sill: float = o["ya"]
	var top: float = o["yb"]
	var uc := (ua + ub) * 0.5
	_m.ground = float(o["g"])
	_surround(s, w, ua, ub, sill, top, true)
	_m.ground = -1000.0
	_m.ledge = 1000.0
	_reveal(w, ua, ub, sill, top, s.trim)
	var depth := 2.1
	var half := 1.45
	var fl := sill - 0.95
	var ce := fl + 2.75
	var l := (uc - half) if w.flip > 0 else (uc + half)
	var rr := (uc + half) if w.flip > 0 else (uc - half)
	var paint := _sf.skin("plaster", Color("#e3d6ae"), 0.37, {"wear": 0.3, "damp": 0.6, "dry": 1.0})
	var tiles := _sf.skin("azulejo_petal", Color("#3f7460"), 0.52, {"wear": 0.18, "dry": 1.0})
	var floor_skin := _sf.skin("tilefloor", Color.WHITE, 0.4, {"dry": 1.0})
	var wood := _sf.skin("wood", Color("#8a6f4e"), 0.3, {"dry": 1.0})
	var white := _sf.skin("wood_painted", Color("#d8d2c0"), 0.6, {"wear": 0.4, "dry": 1.0})
	_wquad(w, uc - half, uc + half, fl + 1.45, ce, -depth, paint)
	_wquad(w, uc - half, uc + half, fl, fl + 1.45, -depth, tiles)
	_m.quad(w.at(l, fl, -RECESS), w.at(l, fl, -depth), w.at(l, ce, -depth), w.at(l, ce, -RECESS), paint)
	_m.quad(w.at(rr, fl, -depth), w.at(rr, fl, -RECESS), w.at(rr, ce, -RECESS), w.at(rr, ce, -depth), paint)
	_m.quad(w.at(l, fl, -depth), w.at(l, fl, -RECESS), w.at(rr, fl, -RECESS), w.at(rr, fl, -depth), floor_skin)
	_m.quad(w.at(l, ce, -RECESS), w.at(l, ce, -depth), w.at(rr, ce, -depth), w.at(rr, ce, -RECESS), s.ceiling)
	# the inside of the front wall either side of the window, seen at a slant
	_m.quad(w.at(rr, fl, -RECESS), w.at(l, fl, -RECESS), w.at(l, ce, -RECESS), w.at(rr, ce, -RECESS), paint)
	var all := "xXyYzZ"
	# table, with a chair pushed back from it and another fallen
	var tu := uc - 0.1
	_wbox(w, tu - 0.6, tu + 0.6, fl + 0.72, fl + 0.76, -1.5, -0.75, wood, all)
	for lu: float in [tu - 0.54, tu + 0.5]:
		for ld: float in [-1.45, -0.84]:
			_wbox(w, lu, lu + 0.05, fl, fl + 0.72, ld, ld + 0.05, wood, "xXzZ")
	_wbox(w, tu + 0.75, tu + 1.15, fl + 0.43, fl + 0.46, -1.3, -0.9, wood, all)
	_wbox(w, tu + 1.11, tu + 1.15, fl + 0.46, fl + 0.92, -1.3, -0.9, wood, all)
	for lu: float in [tu + 0.75, tu + 1.11]:
		for ld: float in [-1.3, -0.94]:
			_wbox(w, lu, lu + 0.04, fl, fl + 0.43, ld, ld + 0.04, wood, "xXzZ")
	_wpanel(w, tu - 0.95, fl + 0.22, 0.9, 0.42, -1.1, -1.06, wood, 1.5)
	# a dresser against the back wall: cupboard below, two shelves above
	_wbox(w, uc - 1.3, uc - 0.2, fl, fl + 0.85, -depth, -depth + 0.42, white, "xXYZ")
	for sy: float in [fl + 1.3, fl + 1.68]:
		_wbox(w, uc - 1.3, uc - 0.2, sy, sy + 0.03, -depth, -depth + 0.24, white, all)
	_wbox(w, uc - 1.3, uc - 1.27, fl + 0.85, fl + 2.0, -depth, -depth + 0.24, white, all)
	_wbox(w, uc - 0.23, uc - 0.2, fl + 0.85, fl + 2.0, -depth, -depth + 0.24, white, all)
	# the stove and its pipe
	var iron := _sf.skin("metal", Color("#2e2e30"), 0.5, {"wear": 0.45, "dry": 1.0})
	_wbox(w, uc + 0.45, uc + 1.25, fl, fl + 0.8, -depth, -depth + 0.55, iron, "xXYZ")
	_m.column(w.at(uc + 0.85, fl + 0.8, -depth + 0.2), 0.06, 0.06, ce - fl - 0.8, 8, iron, false)
	# the lamp over the table
	_wbox(w, tu - 0.006, tu + 0.006, ce - 0.75, ce, -1.13, -1.118, iron, "xXzZ")
	_m.column(w.at(tu, ce - 0.93, -1.125), 0.2, 0.05, 0.18, 10, _sf.skin("metal", Color("#c9c2a8"), 0.3, {"wear": 0.3, "dry": 1.0}), false)
	# the window: its frame with the glass gone, and the grille that says nobody goes through
	var frame := _sf.skin("wood_painted", s.frame_tint, 0.4, {"wear": 0.6})
	_m.detail = true
	_wbox(w, ua, ua + 0.055, sill, top, -0.13, -0.085, frame, "XzZ")
	_wbox(w, ub - 0.055, ub, sill, top, -0.13, -0.085, frame, "xzZ")
	_wbox(w, ua + 0.055, ub - 0.055, top - 0.055, top, -0.13, -0.085, frame, "yzZ")
	_wbox(w, ua + 0.055, ub - 0.055, sill, sill + 0.07, -0.13, -0.085, frame, "YzZ")
	for gy: float in [sill + 0.12, top - 0.12, (sill + top) * 0.5]:
		_wbox(w, ua, ub, gy - 0.012, gy + 0.012, -0.045, -0.02, _rust, "yYzZ")
	var n := int(round((ub - ua) / 0.13))
	for i in range(1, n):
		var bu := ua + (ub - ua) * float(i) / float(n)
		_wbox(w, bu - 0.008, bu + 0.008, sill, top, -0.04, -0.024, _rust, "xXzZ")
	_m.detail = false
	spots.append({"kind": "story_kitchen", "wall": -1, "pos": w.at(tu, fl + 0.76, -1.125), "normal": w.normal, "right": w.right, "size": Vector2(1.2, 0.75), "text": "", "seed": 0})

## The sash itself: a wooden frame with glazing bars, panes dusty, cracked out or gone, the dark of the room behind.
func _window_glass(s: Shell, w: Wall, ua: float, ub: float, ya: float, yb: float, r: RandomNumberGenerator) -> void:
	var wood := _sf.skin("wood_painted", s.frame_tint, r.randf(), {"wear": 0.45 + 0.4 * r.randf()})
	var d0 := -0.13
	var d1 := -0.085
	_wquad(w, ua, ub, ya, yb, -RECESS, _void)
	var fw := 0.055
	_m.detail = true
	_wbox(w, ua, ua + fw, ya, yb, d0, d1, wood, "XZ")
	_wbox(w, ub - fw, ub, ya, yb, d0, d1, wood, "xZ")
	_wbox(w, ua + fw, ub - fw, yb - fw, yb, d0, d1, wood, "yZ")
	_wbox(w, ua + fw, ub - fw, ya, ya + fw + 0.02, d0, d1, wood, "YZ")
	var uc := (ua + ub) * 0.5
	_wbox(w, uc - 0.03, uc + 0.03, ya + fw, yb - fw, d0, d1 + 0.01, wood, "xXZ")
	var rows := 3 if yb - ya < 1.9 else 4
	var ph := (yb - ya - 2.0 * fw) / float(rows)
	for k in range(1, rows):
		var by := ya + fw + ph * float(k)
		_wbox(w, ua + fw, uc - 0.03, by - 0.014, by + 0.014, d0 + 0.01, d1 - 0.005, wood, "yYZ")
		_wbox(w, uc + 0.03, ub - fw, by - 0.014, by + 0.014, d0 + 0.01, d1 - 0.005, wood, "yYZ")
	_m.detail = false
	_m.mid = true
	for k in rows:
		for c in 2:
			var fate := r.randf()
			if fate < 0.34:
				continue  # the pane is gone
			var pa := (ua + fw) if c == 0 else (uc + 0.03)
			var pb := (uc - 0.03) if c == 0 else (ub - fw)
			var py := ya + fw + ph * float(k)
			_wquad(w, pa, pb, py + 0.014, py + ph - 0.014, -0.11, _glass if fate < 0.72 else _glass_dusty)
	_m.mid = false

## A stone slab on two corbels with a wrought-iron rail, out of reach: bars missing, the rail rusted.
func _balcony(s: Shell, w: Wall, ua: float, ub: float, floor_y: float, r: RandomNumberGenerator) -> void:
	var a := ua - 0.42
	var b := ub + 0.42
	var depth := 0.32
	_m.ledge = 1000.0
	_wbox(w, a, b, floor_y + 0.04, floor_y + 0.15, 0.0, depth, s.trim)
	_m.detail = _m.lean
	_wbox(w, a + 0.04, b - 0.04, floor_y - 0.02, floor_y + 0.04, 0.0, depth - 0.05, s.trim)
	for cu: float in [a + 0.22, b - 0.22]:
		_wbox(w, cu - 0.07, cu + 0.07, floor_y - 0.3, floor_y - 0.02, 0.0, 0.14, s.trim)
		_wbox(w, cu - 0.07, cu + 0.07, floor_y - 0.16, floor_y - 0.02, 0.14, 0.25, s.trim)
	_m.detail = true
	var rail := floor_y + 0.15 + 0.95
	var d := depth - 0.035
	# top and bottom rails round three sides
	for y: float in [rail, floor_y + 0.24]:
		_wbox(w, a + 0.02, b - 0.02, y - 0.016, y + 0.016, d - 0.018, d + 0.018, _rust, "xXyYzZ")
		_wbox(w, a + 0.02, a + 0.056, y - 0.016, y + 0.016, 0.0, d - 0.018, _rust, "xXyY")
		_wbox(w, b - 0.056, b - 0.02, y - 0.016, y + 0.016, 0.0, d - 0.018, _rust, "xXyY")
	var n := int(round((b - a - 0.08) / 0.115))
	for i in n + 1:
		if r.randf() < 0.1 * (1.0 + s.ruin):
			continue
		var bu := a + 0.038 + (b - a - 0.076) * float(i) / float(n)
		_wbox(w, bu - 0.008, bu + 0.008, floor_y + 0.24, rail, d - 0.008, d + 0.008, _rust, "xXZ" if _m.lean else "xXzZ")
		if i % 2 == 0 and not _m.lean:
			# a scroll of flat iron between the bars: two short crossed strips
			_wpanel(w, bu + 0.058, floor_y + 0.24 + 0.36, 0.1, 0.012, d - 0.004, d + 0.004, _rust, 0.9)
			_wpanel(w, bu + 0.058, floor_y + 0.24 + 0.36, 0.1, 0.012, d - 0.004, d + 0.004, _rust, -0.9)
	for dd: float in [0.11, 0.22]:
		_wbox(w, a + 0.03, a + 0.046, floor_y + 0.24, rail, dd - 0.008, dd + 0.008, _rust, "xXzZ")
		_wbox(w, b - 0.046, b - 0.03, floor_y + 0.24, rail, dd - 0.008, dd + 0.008, _rust, "xXzZ")
	_m.detail = false
	# from far off: the handrail and its two end posts
	_m.far = true
	_wbox(w, a + 0.02, b - 0.02, rail - 0.025, rail + 0.025, d - 0.02, d + 0.02, _rust, "yYZ")
	for pu: float in [a + 0.04, b - 0.04]:
		_wbox(w, pu - 0.02, pu + 0.02, floor_y + 0.15, rail, d - 0.02, d + 0.02, _rust, "xXZ")
	_m.far = false

# --- roofs -------------------------------------------------------------------------------------------------------

func _roof_tri(a: Vector3, b: Vector3, c: Vector3, skin: ArchSkin, up: bool, uvs: PackedVector2Array = PackedVector2Array()) -> void:
	var ny := (b - a).cross(c - a).y
	if (ny > 0.0) == up:
		_m.tri(a, b, c, skin, uvs)
	else:
		_m.tri(a, c, b, skin, PackedVector2Array([uvs[0], uvs[2], uvs[1]]) if uvs.size() == 3 else uvs)

static func _cloud(x: float, z: float, size: float, salt: float) -> float:
	# soft 0..1 field over the ground plan: where roofs lost their tiles
	var a := sin(x / size * 1.7 + salt) * cos(z / size * 1.3 - salt * 0.7)
	var b := sin((x + z) / size * 2.9 + salt * 1.9) * 0.5
	return clampf(0.5 + 0.33 * (a + b), 0.0, 1.0)

## A hipped or gabled roof of clay tile, out of reach: sagging along the ridge, with tiles gone and holes through.
func _tile_roof(s: Shell) -> void:
	var r := ArchSurface.rng("roof:" + s.id)
	var over := 0.42 if s.mx.y - s.mn.y >= 6.0 else 0.16
	var x0 := s.mn.x - over
	var x1 := s.mx.x + over
	var z0 := s.mn.z - over
	var z1 := s.mx.z + over
	var along_x := x1 - x0 >= z1 - z0
	var length := (x1 - x0) if along_x else (z1 - z0)
	var span := (z1 - z0) if along_x else (x1 - x0)
	var half := span * 0.5
	var rise := minf(3.2, half * (0.42 + 0.14 * r.randf()))
	var can_hip := length > span * 1.2
	var h0r := r.randf()
	var h1r := r.randf()
	var hip0 := half if (can_hip and s.faces.has("w" if along_x else "n") and h0r < 0.5) else 0.0
	var hip1 := half if (can_hip and s.faces.has("e" if along_x else "s") and h1r < 0.5) else 0.0
	var eave := s.mx.y + 0.03
	var n := maxi(2, int(round(half / _m.patch(1.05))))
	var d_t := half / float(n)
	var ls: Array[float] = [0.0]
	if hip0 > 0.0:
		for i in range(1, n + 1):
			ls.append(float(i) * d_t)
	var mid_len := length - hip0 - hip1
	var k := maxi(1, int(round(mid_len / _m.patch(1.15))))
	for i in range(1, k + 1):
		ls.append(hip0 + mid_len * float(i) / float(k))
	if hip1 > 0.0:
		for i in range(1, n + 1):
			ls.append(length - hip1 + float(i) * d_t)
	var slope := Vector2(1.0, rise / half).length()
	var world := func(l: float, t: float, y: float) -> Vector3:
		return Vector3(x0 + l, y, z0 + half + t) if along_x else Vector3(x0 + half + t, y, z0 + l)
	var height := func(l: float, t: float) -> float:
		var fr := 1.0 - absf(t) / half
		if hip0 > 0.0:
			fr = minf(fr, l / hip0)
		if hip1 > 0.0:
			fr = minf(fr, (length - l) / hip1)
		fr = maxf(0.0, fr)
		var p: Vector3 = world.call(l, t, 0.0)
		var sagging := s.sag * pow(sin(PI * l / length), 2.0) * pow(fr, 0.7)
		return eave + rise * fr - sagging + (_cloud(p.x, p.z, 4.0, 31.0) - 0.5) * 0.1 * minf(1.0, fr * 3.0)
	var tiles := _sf.skin("rooftile", Color.WHITE, s.h, {"damp": 0.5 + 0.4 * s.ruin})
	var battens := _sf.skin("wood", Color("#5c4a3a"), s.h, {"damp": 0.6})
	var under := _sf.skin("wood", Color("#4a3d31"), s.h, {"damp": 0.3, "dry": 1.0})
	var hole_level := 0.74 - 0.2 * s.ruin
	var fallen: Array = []
	for b: Dictionary in breaches:
		var bn: Vector3 = b["min"]
		var bx: Vector3 = b["max"]
		if bx.y >= s.mx.y - 0.7 and bx.x > s.mn.x and bn.x < s.mx.x and bx.z > s.mn.z and bn.z < s.mx.z:
			fallen.append(b)
	var through := func(x: float, z: float) -> bool:
		for b: Dictionary in fallen:
			var bn: Vector3 = b["min"]
			var bx: Vector3 = b["max"]
			if x > bn.x - 0.3 and x < bx.x + 0.3 and z > bn.z - 0.3 and z < bx.z + 0.3:
				return true
		return false
	_m.ground = -1000.0
	_m.ledge = 1000.0
	for i in ls.size() - 1:
		for j in range(-n, n):
			var l0 := ls[i]
			var l1 := ls[i + 1]
			var t0 := float(j) * d_t
			var t1 := float(j + 1) * d_t
			var c: Vector3 = world.call((l0 + l1) * 0.5, (t0 + t1) * 0.5, 0.0)
			var lost := _cloud(c.x, c.z, 5.5, 77.0 + s.h * 40.0) + (ArchSurface.hash01("%s:%d:%d" % [s.id, i, j]) - 0.5) * 0.16
			var edge := i == 0 or i == ls.size() - 2 or j == -n or j == n - 1
			if through.call(c.x, c.z) or (lost > hole_level + 0.07 and not edge):
				continue
			var bare := lost > hole_level
			var skin := battens if bare else tiles
			var drop := 0.07 if bare else 0.0
			var h00: float = height.call(l0, t0) - drop
			var h10: float = height.call(l1, t0) - drop
			var h01: float = height.call(l0, t1) - drop
			var h11: float = height.call(l1, t1) - drop
			var near_start := hip0 > 0.0 and l1 <= hip0 + 0.000001
			var near_end := hip1 > 0.0 and l0 >= length - hip1 - 0.000001
			var diagonal := (j < 0) if near_start else ((j >= 0) if near_end else (j < 0))
			var tris: Array = [[Vector3(l0, t0, h00), Vector3(l1, t1, h11), Vector3(l1, t0, h10)], [Vector3(l0, t0, h00), Vector3(l0, t1, h01), Vector3(l1, t1, h11)]] if diagonal else [[Vector3(l0, t0, h00), Vector3(l0, t1, h01), Vector3(l1, t0, h10)], [Vector3(l1, t0, h10), Vector3(l0, t1, h01), Vector3(l1, t1, h11)]]
			var show_under := not fallen.is_empty() or i == 0 or i == ls.size() - 2
			for t: Array in tris:
				var p: Array[Vector3] = []
				var uv := PackedVector2Array()
				var lm := ((t[0] as Vector3).x + (t[1] as Vector3).x + (t[2] as Vector3).x) / 3.0
				var tm := ((t[0] as Vector3).y + (t[1] as Vector3).y + (t[2] as Vector3).y) / 3.0
				var side_f := 1.0 - absf(tm) / half
				var on_hip := (hip0 > 0.0 and lm / hip0 < side_f) or (hip1 > 0.0 and (length - lm) / hip1 < side_f)
				for q: Vector3 in t:
					p.append(world.call(q.x, q.y, q.z))
					uv.append(Vector2(q.y, -minf(q.x, length - q.x) * slope) if on_hip else Vector2(q.x, -(half - absf(q.y)) * slope))
				_roof_tri(p[0], p[1], p[2], skin, true, uv)
				if show_under:
					var dn := Vector3(0, 0.08, 0)
					_roof_tri(p[0] - dn, p[1] - dn, p[2] - dn, under, false)
	# the ridge: a row of half-round tiles bedded in mortar
	var ridge := _sf.skin("rooftile", Color(0.86, 0.8, 0.74), s.h, {"damp": 0.8})
	var rl := hip0
	while rl < length - hip1 - 0.01:
		var re := minf(rl + _m.patch(1.15), length - hip1)
		var ca: Vector3 = world.call(rl, 0.0, height.call(rl, 0.0))
		var cb: Vector3 = world.call(re, 0.0, height.call(re, 0.0))
		var cm := (ca + cb) * 0.5
		if not through.call(cm.x, cm.z):
			var side := Vector3(0, 0, 0.13) if along_x else Vector3(0.13, 0, 0)
			var upv := Vector3(0, 0.07, 0)
			var lowv := Vector3(0, -0.05, 0)
			var pa := [ca - side + lowv, ca - side * 0.5 + upv, ca + side * 0.5 + upv, ca + side + lowv]
			var pb := [cb - side + lowv, cb - side * 0.5 + upv, cb + side * 0.5 + upv, cb + side + lowv]
			for q in 3:
				var a0: Vector3 = pa[q]; var a1: Vector3 = pa[q + 1]; var b0: Vector3 = pb[q]; var b1: Vector3 = pb[q + 1]
				if ((b0 - a0).cross(a1 - a0)).y > 0.0:
					_m.quad(a0, b0, b1, a1, ridge)
				else:
					_m.quad(a1, b1, b0, a0, ridge)
		rl = re
	# the edge of the eaves: a board along it and the boarding under the overhang
	var board := func(a: Vector3, b: Vector3, inward: Vector3) -> void:
		var drop := Vector3(0, 0.13, 0)
		var lift := Vector3(0, 0.02, 0)
		if (b - a).cross(Vector3.UP).dot(-inward) > 0.0:
			_m.quad(a - drop, b - drop, b + lift, a + lift, under)
		else:
			_m.quad(b - drop, a - drop, a + lift, b + lift, under)
		var ia := a + inward * over - drop
		var ib := b + inward * over - drop
		if (b - a).cross(ia - (a - drop)).y < 0.0:
			_m.quad(a - drop, b - drop, ib, ia, under)
		else:
			_m.quad(b - drop, a - drop, ia, ib, under)
	var in_t := func(sgn: float) -> Vector3:
		return Vector3(0, 0, -sgn) if along_x else Vector3(-sgn, 0, 0)
	var in_l := func(sgn: float) -> Vector3:
		return Vector3(-sgn, 0, 0) if along_x else Vector3(0, 0, -sgn)
	board.call(world.call(0.0, -half, eave), world.call(length, -half, eave), in_t.call(-1.0))
	board.call(world.call(0.0, half, eave), world.call(length, half, eave), in_t.call(1.0))
	if hip0 > 0.0:
		board.call(world.call(0.0, -half, eave), world.call(0.0, half, eave), in_l.call(-1.0))
	if hip1 > 0.0:
		board.call(world.call(length, -half, eave), world.call(length, half, eave), in_l.call(1.0))
	# gable ends: the wall carried up to the roof
	for e in 2:
		var hip := hip0 if e == 0 else hip1
		if hip > 0.0:
			continue
		var l := over if e == 0 else length - over
		var sgn := -1.0 if e == 0 else 1.0
		var a: Vector3 = world.call(l, -half + over, s.mx.y)
		var b: Vector3 = world.call(l, half - over, s.mx.y)
		var top: Vector3 = world.call(l, 0.0, eave + rise * (1.0 - over / half) - 0.05)
		var inward: Vector3 = in_l.call(sgn)
		_m.ground = s.mn.y
		if (b - a).cross(top - a).dot(-inward) > 0.0:
			_m.tri(a, b, top, s.upper)
		else:
			_m.tri(b, a, top, s.upper)
	# dormers on the long slopes that face a street: a little gabled window house, its glass gone
	if length > 8.5 and rise > 1.9 and s.style != "warehouse":
		var dn := 1 + int(r.randf() * 2.0) if length > 12.0 else 1
		for q in dn:
			var l := length * ((float(q) + 0.5) / float(dn)) + (r.randf() - 0.5) * 1.2
			var sgn := -1.0 if r.randf() < 0.5 else 1.0
			if not s.faces.has((("n" if sgn < 0.0 else "s") if along_x else ("w" if sgn < 0.0 else "e"))):
				sgn = -sgn
			if l < hip0 + 1.2 or l > length - hip1 - 1.2:
				continue
			var tf := sgn * half * 0.62
			var tb := sgn * half * 0.2
			var fy: float = height.call(l, tf)
			var topy := fy + 1.0
			var c0: Vector3 = world.call(l, tf, 0.0)
			if through.call(c0.x, c0.z):
				continue
			var hw := 0.5
			var lo: Vector3 = world.call(l - hw, minf(tf, tb), fy - 0.25)
			var hi: Vector3 = world.call(l + hw, maxf(tf, tb), topy)
			var bmn := Vector3(minf(lo.x, hi.x), fy - 0.25, minf(lo.z, hi.z))
			var bmx := Vector3(maxf(lo.x, hi.x), topy, maxf(lo.z, hi.z))
			_m.ground = -1000.0
			_m.ledge = topy
			_m.box(bmn, bmx, s.ground, "xXzZ")
			_m.ledge = 1000.0
			# its own little roof: two slopes along the dormer
			var e := 0.12
			var a0: Vector3 = world.call(l - hw - e, tf + sgn * e, topy - 0.02)
			var a1: Vector3 = world.call(l - hw - e, tb, topy - 0.02)
			var m0: Vector3 = world.call(l, tf + sgn * e, topy + 0.36)
			var m1: Vector3 = world.call(l, tb, topy + 0.36)
			var b0: Vector3 = world.call(l + hw + e, tf + sgn * e, topy - 0.02)
			var b1: Vector3 = world.call(l + hw + e, tb, topy - 0.02)
			for qd: Array in [[a0, m0, m1, a1], [m0, b0, b1, m1]]:
				if ((qd[1] as Vector3) - (qd[0] as Vector3)).cross((qd[3] as Vector3) - (qd[0] as Vector3)).y > 0.0:
					_m.quad(qd[0], qd[1], qd[2], qd[3], tiles)
				else:
					_m.quad(qd[3], qd[2], qd[1], qd[0], tiles)
			# the gable and the dark window in the front
			var fo := Vector3(0, 0, sgn) if along_x else Vector3(sgn, 0, 0)
			var g0: Vector3 = world.call(l - hw, tf, topy)
			var g1: Vector3 = world.call(l + hw, tf, topy)
			var gm: Vector3 = world.call(l, tf, topy + 0.3)
			if (g1 - g0).cross(gm - g0).dot(fo) > 0.0:
				_m.tri(g0, g1, gm, s.ground)
			else:
				_m.tri(g1, g0, gm, s.ground)
			var w0: Vector3 = world.call(l - 0.3, tf, fy + 0.22) + fo * 0.012
			var w1: Vector3 = world.call(l + 0.3, tf, fy + 0.22) + fo * 0.012
			var up := Vector3(0, 0.66, 0)
			if (w1 - w0).cross(up).dot(fo) > 0.0:
				_m.quad(w0, w1, w1 + up, w0 + up, _void)
			else:
				_m.quad(w1, w0, w0 + up, w1 + up, _void)
			var fb := Basis(Vector3.UP.cross(fo), Vector3.UP, fo)
			var wc := (w0 + w1) * 0.5 + up * 0.5 + fo * 0.02
			_m.framed_box(wc + Vector3(0, 0.36, 0), Vector3(0.74, 0.07, 0.05), fb, s.trim)
			_m.framed_box(wc - Vector3(0, 0.36, 0), Vector3(0.78, 0.07, 0.07), fb, s.trim)
			_m.framed_box(wc, Vector3(0.04, 0.66, 0.03), fb, s.trim)
	# a chimney or two near the ridge
	var stacks := (1 + int(r.randf() * 2.0)) if length > 7.0 else (1 if r.randf() < 0.6 else 0)
	for q in stacks:
		var l := length * ((0.22 + 0.12 * r.randf()) if q == 0 else (0.66 + 0.12 * r.randf()))
		var t := (-1.0 if r.randf() < 0.5 else 1.0) * half * 0.28
		var c: Vector3 = world.call(l, t, 0.0)
		if through.call(c.x, c.z):
			continue
		var base: float = height.call(l, t) - 0.4
		var top := eave + rise + 0.5 + 0.5 * r.randf()
		_m.ground = base
		_m.ledge = top
		_m.box(Vector3(c.x - 0.33, base, c.z - 0.33), Vector3(c.x + 0.33, top, c.z + 0.33), s.ground, "xXzZ")
		_m.ledge = 1000.0
		_m.box(Vector3(c.x - 0.4, top, c.z - 0.4), Vector3(c.x + 0.4, top + 0.1, c.z + 0.4), s.trim)
		_m.box(Vector3(c.x - 0.3, top + 0.1, c.z - 0.3), Vector3(c.x + 0.3, top + 0.32, c.z + 0.3), _sf.skin("rooftile", Color(0.8, 0.74, 0.7), s.h), "xXzZY")
