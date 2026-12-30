class_name MapData
extends RefCounted
## The map as the simulation sees it: axis-aligned boxes, a grid over them, rays, thrown balls, and the
## waypoint graph bots walk. No nodes, no physics server: it is the same on the host, on a client, on a
## headless server and in a test. Ported from the browser game's shared/src/physics.ts.

const RAY_PAD := 1e-6
const BALL_RADIUS := 0.07
const BALL_GRAVITY := 18.0
const BALL_BOUNCE := 0.42
const BALL_GRIP := 0.74
const BALL_SETTLE_SPEED := 1.3
const BALL_ROLL_DECEL := 3.5
const BALL_REST_SPEED := 0.25
const BALL_SKIN := 1e-5

var id: String = ""
var display_name: String = ""
var raw: Dictionary = {}

# Boxes, one entry per box in every array
var n: int = 0
var x0 := PackedFloat64Array()
var y0 := PackedFloat64Array()
var z0 := PackedFloat64Array()
var x1 := PackedFloat64Array()
var y1 := PackedFloat64Array()
var z1 := PackedFloat64Array()
var runnable := PackedByteArray()
var box_id := PackedStringArray()
var box_look := PackedStringArray()

var bmin := Vector3(-50, -2, -60)
var bmax := Vector3(50, 20, 60)

var attack_spawns: Array[Vector3] = []
var defense_spawns: Array[Vector3] = []
## Each: {"id": String, "name": String, "min": Vector3, "max": Vector3, "center": Vector3}
var bomb_sites: Array[Dictionary] = []
## Lethal volumes test feet. They do not block shots or movement.
var kill_zones: Array[AABB] = []

# Waypoint graph
var wp_id := PackedStringArray()
var wp_pos := PackedVector3Array()
var wp_nb: Array[PackedInt32Array] = []
var wp_tag := PackedStringArray()
var wp_radius := PackedFloat32Array()
var _wp_index: Dictionary = {}

## Old maps: four single hold points. Keys lurk, mid, siteA, siteB.
var bot_holds: Dictionary = {}
## New maps (Ribeira): routes, holds, postPlant, plant, lurk. Empty when the map has none.
var bot_plan: Dictionary = {}
var ledges: Array[Dictionary] = []
var sightlines: Array[Dictionary] = []
## Patches of dry growth a molly spreads across: {id, min, max}. From <map>.dress.json.
var burn_zones: Array[Dictionary] = []
## Where birds sit until someone loud comes near. From <map>.dress.json.
var perches := PackedVector3Array()
## Where the tide stands when it is in: {id, low, high, min, max} (water level out and in, and the box it fills).
var tide_zones: Array[Dictionary] = []
## River fog reaches up to this height (0 = this map has none).
var fog_top: float = 0.0

# Grid over X and Z
var _cell: float = 3.0
var _inv: float = 1.0 / 3.0
var _gx0: float = 0.0
var _gz0: float = 0.0
var _gx1: float = 1.0
var _gz1: float = 1.0
var _nx: int = 1
var _nz: int = 1
var _cells: Array[PackedInt32Array] = []
var _stamp := PackedInt32Array()
var _query: int = 0

# Result of the last raycast()
var hit_dist: float = 0.0
var hit_exit: float = 0.0
var hit_nx: float = 0.0
var hit_ny: float = 0.0
var hit_nz: float = 0.0
var hit_box: int = -1

# Result of the last trace_bullet()
var tr_stop: float = 0.0
var tr_stop_box: int = -1
var tr_walls := PackedFloat64Array()
var tr_exits := PackedFloat64Array()
var tr_wall_boxes := PackedInt32Array()

static var _cache: Dictionary = {}

static func load_map(map_id: String) -> MapData:
	if _cache.has(map_id):
		return _cache[map_id]
	var path := "res://assets/maps/%s.json" % map_id
	var txt := FileAccess.get_file_as_string(path)
	var data: Variant = JSON.parse_string(txt) if txt != "" else null
	if not (data is Dictionary):
		push_error("MapData: cannot read %s" % path)
		data = {"id": map_id, "boxes": []}
	var m := MapData.from_dict(data)
	# What the dressing marks for the rules (fixed per map, so it can be learned): dry growth that burns, bird perches, solid prop colliders
	var dress: Variant = JSON.parse_string(FileAccess.get_file_as_string("res://assets/maps/%s.dress.json" % map_id)) \
		if FileAccess.file_exists("res://assets/maps/%s.dress.json" % map_id) else null
	if dress is Dictionary:
		var added_colliders := false
		for pc: Dictionary in dress.get("propColliders", []):
			var mn_a: Array = pc.get("min", [])
			var mx_a: Array = pc.get("max", [])
			if mn_a.size() == 3 and mx_a.size() == 3:
				m.add_box(Vector3(float(mn_a[0]), float(mn_a[1]), float(mn_a[2])), Vector3(float(mx_a[0]), float(mx_a[1]), float(mx_a[2])), false, str(pc.get("id", "prop")), str(pc.get("look", "metal")), false)
				added_colliders = true
		if added_colliders:
			m.rebuild_index()
		for z: Dictionary in dress.get("burnZones", []):
			m.burn_zones.append({"id": str(z.get("id", "")), "min": _v(z.get("min")), "max": _v(z.get("max"))})
		for q: Dictionary in dress.get("birdPerches", []):
			m.perches.append(_v(q.get("pos")))
		# More ways in for the bots than the map file lists (through the openings cut later)
		for id: String in dress.get("attackRoutes", {}):
			(m.bot_plan.get("routes", {}).get(id, []) as Array).append_array(dress["attackRoutes"][id])
		# The painted loop round each site IS the plant area (the box in the map file is only its rough size)
		var loops: Dictionary = dress.get("plantLoops", {})
		for s: Dictionary in m.bomb_sites:
			var pts := PackedVector2Array()
			for q: Array in loops.get(s["id"], []):
				pts.append(Vector2(q[0], q[1]))
			if pts.size() >= 3:
				s["loop"] = pts
	if map_id == "ribeira":
		# The tide (MAP's numbers, CONTRACT-map.md): the river off the quay edge, and the cellar's own pool
		m.tide_zones = [
			{"id": "cais", "low": -0.12, "high": -0.02, "min": Vector3(-200, -3, 54), "max": Vector3(200, 0, 200)},
			{"id": "adega", "low": -1.3, "high": -0.85, "min": Vector3(15.7, -1.3, -16.3), "max": Vector3(29.3, -0.85, 5.1)},
		]
		# River fog lies on the lower streets: below this height it limits how far anyone sees
		m.fog_top = 4.0
	_cache[map_id] = m
	return m

static func _v(d: Variant) -> Vector3:
	if d is Dictionary:
		return Vector3(float(d.get("x", 0)), float(d.get("y", 0)), float(d.get("z", 0)))
	return Vector3.ZERO

static func from_dict(data: Dictionary) -> MapData:
	var m := MapData.new()
	m.raw = data
	m.id = str(data.get("id", "map"))
	m.display_name = str(data.get("name", m.id))
	var b: Dictionary = data.get("bounds", {})
	if not b.is_empty():
		m.bmin = _v(b.get("min"))
		m.bmax = _v(b.get("max"))
	for bx: Dictionary in data.get("boxes", []):
		var mn: Dictionary = bx["min"]
		var mx: Dictionary = bx["max"]
		var kind := str(bx.get("kind", "wall"))
		var h := float(mx["y"]) - float(mn["y"])
		var run: bool = bool(bx.get("wallrun", false)) or kind == "wallrun" or ((kind == "wall" or kind == "pillar") and h >= 2.6)
		m.add_box(Vector3(mn["x"], mn["y"], mn["z"]), Vector3(mx["x"], mx["y"], mx["z"]), run, str(bx.get("id", "")), str(bx.get("look", "concrete")), false)
		# Vector3 is single precision: keep the exact numbers of the file
		var i := m.n - 1
		m.x0[i] = float(mn["x"]); m.y0[i] = float(mn["y"]); m.z0[i] = float(mn["z"])
		m.x1[i] = float(mx["x"]); m.y1[i] = float(mx["y"]); m.z1[i] = float(mx["z"])
	for zone: Dictionary in data.get("killZones", data.get("kill_zones", [])):
		var lower := _v(zone["min"])
		m.kill_zones.append(AABB(lower, _v(zone["max"]) - lower))
	for s: Variant in data.get("attackSpawns", []):
		m.attack_spawns.append(_v(s))
	for s: Variant in data.get("defenseSpawns", []):
		m.defense_spawns.append(_v(s))
	for s: Dictionary in data.get("bombSites", []):
		var mn2 := _v(s.get("min"))
		var mx2 := _v(s.get("max"))
		m.bomb_sites.append({"id": str(s.get("id", "A")), "name": str(s.get("name", "")), "min": mn2, "max": mx2, "center": _v(s["center"]) if s.has("center") else (mn2 + mx2) * 0.5})
	var wps: Array = data.get("waypoints", [])
	for i in wps.size():
		var w: Dictionary = wps[i]
		m._wp_index[str(w["id"])] = i
		m.wp_id.append(str(w["id"]))
		m.wp_pos.append(_v(w["pos"]))
		m.wp_tag.append(str(w.get("tag", "")))
		m.wp_radius.append(float(w.get("radius", 1.1)))
	for i in wps.size():
		var nb := PackedInt32Array()
		for nid: Variant in wps[i].get("neighbors", []):
			if m._wp_index.has(str(nid)):
				nb.append(int(m._wp_index[str(nid)]))
		m.wp_nb.append(nb)
	for k: String in data.get("botHolds", {}).keys():
		m.bot_holds[k] = _v(data["botHolds"][k])
	m.bot_plan = data.get("bot", {})
	for l: Dictionary in data.get("ledges", []):
		m.ledges.append({"name": str(l.get("name", "")), "pos": _v(l.get("pos")), "from": _v(l.get("from"))})
	for s: Dictionary in data.get("sightlines", []):
		m.sightlines.append({"name": str(s.get("name", "")), "a": _v(s.get("a")), "b": _v(s.get("b"))})
	m.rebuild_index()
	return m

## A flat floor at y = 0 with whatever boxes are put on it (tests).
static func flat(half: float = 120.0, max_y: float = 40.0) -> MapData:
	var m := MapData.new()
	m.id = "test"
	m.bmin = Vector3(-half, -2, -half)
	m.bmax = Vector3(half, max_y, half)
	m.add_box(Vector3(-half, -1, -half), Vector3(half, 0, half), false, "floor")
	return m

## Adds a box. Anything that should stop a player or a bullet and is not in the map file goes through here.
func add_box(mn: Vector3, mx: Vector3, wall_runnable: bool = false, p_id: String = "", look: String = "concrete", reindex: bool = true) -> int:
	x0.append(mn.x); y0.append(mn.y); z0.append(mn.z)
	x1.append(mx.x); y1.append(mx.y); z1.append(mx.z)
	runnable.append(1 if wall_runnable else 0)
	box_id.append(p_id if p_id != "" else "box_%d" % n)
	box_look.append(look)
	n += 1
	if reindex:
		rebuild_index()
	return n - 1

## Exact numbers for a test box (Vector3 would round them to single precision).
func add_box_f(ax0: float, ay0: float, az0: float, ax1: float, ay1: float, az1: float, wall_runnable: bool = false, p_id: String = "") -> int:
	var i := add_box(Vector3.ZERO, Vector3.ZERO, wall_runnable, p_id, "concrete", false)
	x0[i] = ax0; y0[i] = ay0; z0[i] = az0
	x1[i] = ax1; y1[i] = ay1; z1[i] = az1
	rebuild_index()
	return i

func rebuild_index() -> void:
	var ax0 := INF
	var az0 := INF
	var ax1 := -INF
	var az1 := -INF
	for i in n:
		ax0 = minf(ax0, x0[i]); az0 = minf(az0, z0[i])
		ax1 = maxf(ax1, x1[i]); az1 = maxf(az1, z1[i])
	if not (ax1 >= ax0) or not (az1 >= az0):
		ax0 = 0.0; az0 = 0.0; ax1 = 1.0; az1 = 1.0
	var w := maxf(1e-3, ax1 - ax0)
	var d := maxf(1e-3, az1 - az0)
	_cell = maxf(3.0, sqrt((w * d) / 4096.0))
	_inv = 1.0 / _cell
	_gx0 = ax0; _gz0 = az0; _gx1 = ax1; _gz1 = az1
	_nx = maxi(1, ceili(w * _inv))
	_nz = maxi(1, ceili(d * _inv))
	_cells.clear()
	_cells.resize(_nx * _nz)
	for c in _nx * _nz:
		_cells[c] = PackedInt32Array()
	for i in n:
		var cx0 := clampi(floori((x0[i] - _gx0) * _inv), 0, _nx - 1)
		var cx1 := clampi(floori((x1[i] - _gx0) * _inv), 0, _nx - 1)
		var cz0 := clampi(floori((z0[i] - _gz0) * _inv), 0, _nz - 1)
		var cz1 := clampi(floori((z1[i] - _gz0) * _inv), 0, _nz - 1)
		for cz in range(cz0, cz1 + 1):
			for cx in range(cx0, cx1 + 1):
				_cells[cx + cz * _nx].append(i)
	_stamp.resize(n)
	_stamp.fill(0)
	_query = 0

func _next_query() -> int:
	if _query >= 0x3fffffff:
		_stamp.fill(0)
		_query = 0
	_query += 1
	return _query

## Box numbers, ascending, of every box whose footprint may touch the rectangle.
func query_xz(ax0: float, ax1: float, az0: float, az1: float, out: PackedInt32Array) -> PackedInt32Array:
	out.clear()
	var cx0 := clampi(floori((ax0 - _gx0) * _inv), 0, _nx - 1)
	var cx1 := clampi(floori((ax1 - _gx0) * _inv), 0, _nx - 1)
	var cz0 := clampi(floori((az0 - _gz0) * _inv), 0, _nz - 1)
	var cz1 := clampi(floori((az1 - _gz0) * _inv), 0, _nz - 1)
	if cx0 == cx1 and cz0 == cz1:
		out.append_array(_cells[cx0 + cz0 * _nx])
		return out
	var q := _next_query()
	for cz in range(cz0, cz1 + 1):
		for cx in range(cx0, cx1 + 1):
			var list := _cells[cx + cz * _nx]
			for k in list.size():
				var i := list[k]
				if _stamp[i] != q:
					_stamp[i] = q
					out.append(i)
	out.sort()
	return out

# ---- Ray walk: the grid columns under a ray, nearest first. One walk at a time. ----
var _ray_cand := PackedInt32Array()
var _w_use_x: bool = true
var _w_o: float = 0.0
var _w_d: float = 0.0
var _w_po: float = 0.0
var _w_pd: float = 0.0
var _w_t0: float = 0.0
var _w_t1: float = 0.0
var _w_c: int = 0
var _w_c_end: int = 0
var _w_step: int = 1
var _w_pad: float = RAY_PAD
var _w_q: int = 0
var _w_done: bool = true

func _ray_start(ox: float, oz: float, dx: float, dz: float, max_dist: float, pad: float) -> bool:
	_ray_cand.clear()
	_w_done = true
	var t0 := 0.0
	var t1 := max_dist
	if absf(dx) < 1e-12:
		if ox < _gx0 - pad or ox > _gx1 + pad:
			return false
	else:
		var a := (_gx0 - pad - ox) / dx
		var b := (_gx1 + pad - ox) / dx
		if a > b:
			var tmp := a; a = b; b = tmp
		t0 = maxf(t0, a)
		t1 = minf(t1, b)
	if absf(dz) < 1e-12:
		if oz < _gz0 - pad or oz > _gz1 + pad:
			return false
	else:
		var a2 := (_gz0 - pad - oz) / dz
		var b2 := (_gz1 + pad - oz) / dz
		if a2 > b2:
			var tmp2 := a2; a2 = b2; b2 = tmp2
		t0 = maxf(t0, a2)
		t1 = minf(t1, b2)
	if not (t0 <= t1):
		return false
	var use_x := absf(dx) >= absf(dz)
	var o := ox if use_x else oz
	var d := dx if use_x else dz
	var g0 := _gx0 if use_x else _gz0
	var cn := _nx if use_x else _nz
	var dir := 1 if d >= 0.0 else -1
	_w_use_x = use_x
	_w_o = o
	_w_d = d
	_w_po = oz if use_x else ox
	_w_pd = dz if use_x else dx
	_w_t0 = t0
	_w_t1 = t1
	_w_c = clampi(floori((o + d * t0 - dir * pad - g0) * _inv), 0, cn - 1)
	_w_c_end = clampi(floori((o + d * t1 + dir * pad - g0) * _inv), 0, cn - 1)
	_w_step = dir
	_w_pad = pad
	_w_q = _next_query()
	_w_done = false
	return true

## Adds the boxes of the next column to _ray_cand; returns the distance covered so far (INF after the last), -1 when over.
func _ray_next() -> float:
	if _w_done:
		return -1.0
	var g0 := _gx0 if _w_use_x else _gz0
	var pg0 := _gz0 if _w_use_x else _gx0
	var pn := _nz if _w_use_x else _nx
	var ta := _w_t0
	var tb := _w_t1
	var c := _w_c
	if absf(_w_d) >= 1e-12:
		var a := (g0 + c * _cell - _w_pad - _w_o) / _w_d
		var b := (g0 + (c + 1) * _cell + _w_pad - _w_o) / _w_d
		if a > b:
			var tmp := a; a = b; b = tmp
		ta = maxf(ta, a)
		tb = minf(tb, b)
	if ta <= tb:
		var pa := _w_po + _w_pd * ta
		var pb := _w_po + _w_pd * tb
		var p0 := clampi(floori((minf(pa, pb) - _w_pad - pg0) * _inv), 0, pn - 1)
		var p1 := clampi(floori((maxf(pa, pb) + _w_pad - pg0) * _inv), 0, pn - 1)
		for p in range(p0, p1 + 1):
			var list := _cells[(c + p * _nx) if _w_use_x else (p + c * _nx)]
			for k in list.size():
				var i := list[k]
				if _stamp[i] != _w_q:
					_stamp[i] = _w_q
					_ray_cand.append(i)
	if c == _w_c_end:
		_w_done = true
		return INF
	_w_c = c + _w_step
	return tb

# Result of the last _ray_box()
var _rb_t: float = 0.0
var _rb_exit: float = 0.0
var _rb_nx: float = 0.0
var _rb_ny: float = 0.0
var _rb_nz: float = 0.0

## Slab test of a ray against box i. Entry in _rb_t (0 when it starts inside), exit in _rb_exit.
func _ray_box(i: int, ox: float, oy: float, oz: float, dx: float, dy: float, dz: float, max_dist: float) -> bool:
	var tmin := 0.0
	var tmax := max_dist
	var nx := 0.0
	var ny := 1.0
	var nz := 0.0
	if absf(dx) < 1e-8:
		if ox < x0[i] or ox > x1[i]:
			return false
	else:
		var t1 := (x0[i] - ox) / dx
		var t2 := (x1[i] - ox) / dx
		var s := -1.0
		if t1 > t2:
			var tmp := t1; t1 = t2; t2 = tmp
			s = 1.0
		if t1 > tmin:
			tmin = t1; nx = s; ny = 0.0; nz = 0.0
		if t2 < tmax:
			tmax = t2
		if tmin > tmax:
			return false
	if absf(dy) < 1e-8:
		if oy < y0[i] or oy > y1[i]:
			return false
	else:
		var t3 := (y0[i] - oy) / dy
		var t4 := (y1[i] - oy) / dy
		var s2 := -1.0
		if t3 > t4:
			var tmp2 := t3; t3 = t4; t4 = tmp2
			s2 = 1.0
		if t3 > tmin:
			tmin = t3; nx = 0.0; ny = s2; nz = 0.0
		if t4 < tmax:
			tmax = t4
		if tmin > tmax:
			return false
	if absf(dz) < 1e-8:
		if oz < z0[i] or oz > z1[i]:
			return false
	else:
		var t5 := (z0[i] - oz) / dz
		var t6 := (z1[i] - oz) / dz
		var s3 := -1.0
		if t5 > t6:
			var tmp3 := t5; t5 = t6; t6 = tmp3
			s3 = 1.0
		if t5 > tmin:
			tmin = t5; nx = 0.0; ny = 0.0; nz = s3
		if t6 < tmax:
			tmax = t6
		if tmin > tmax:
			return false
	_rb_t = tmin
	_rb_exit = tmax
	_rb_nx = nx; _rb_ny = ny; _rb_nz = nz
	return true

## The nearest box a ray enters within max_dist. True on a hit; the details are in hit_*.
func raycast(origin: Vector3, dir: Vector3, max_dist: float) -> bool:
	var ox: float = origin.x
	var oy: float = origin.y
	var oz: float = origin.z
	var dx: float = dir.x
	var dy: float = dir.y
	var dz: float = dir.z
	var best := max_dist
	var best_i := -1
	if _ray_start(ox, oz, dx, dz, max_dist, RAY_PAD):
		var seen := 0
		var reached := _ray_next()
		while reached >= 0.0:
			while seen < _ray_cand.size():
				var i := _ray_cand[seen]
				seen += 1
				if _ray_box(i, ox, oy, oz, dx, dy, dz, best) and (_rb_t < best or (best_i >= 0 and _rb_t == best and i < best_i)):
					best = _rb_t
					best_i = i
					hit_nx = _rb_nx; hit_ny = _rb_ny; hit_nz = _rb_nz
			if best_i >= 0 and best < reached - RAY_PAD:
				break
			reached = _ray_next()
	if best_i < 0:
		hit_box = -1
		return false
	hit_box = best_i
	hit_dist = best
	hit_exit = best
	if _ray_box(best_i, ox, oy, oz, dx, dy, dz, max_dist):
		hit_exit = _rb_exit
	return true

## True when nothing stands between two points (stops `margin` short of the far one).
func clear_line(a: Vector3, b: Vector3, margin: float = 0.3) -> bool:
	var d := b - a
	var dist := d.length()
	if dist <= margin + 0.01:
		return true
	return not raycast(a, d / dist, dist - margin)

func hit_point(origin: Vector3, dir: Vector3) -> Vector3:
	return origin + dir * hit_dist

func hit_normal() -> Vector3:
	return Vector3(hit_nx, hit_ny, hit_nz)

var _pend_enter := PackedFloat64Array()
var _pend_exit := PackedFloat64Array()
var _pend_box := PackedInt32Array()

## Bullet trace with wallbangs: any box no thicker along the ray than the penetration left is shot through.
## tr_stop is where the bullet stopped; tr_walls / tr_exits are the entry and exit distance of every wall passed.
func trace_bullet(origin: Vector3, dir: Vector3, max_dist: float, penetration: float) -> void:
	var ox: float = origin.x
	var oy: float = origin.y
	var oz: float = origin.z
	var dx: float = dir.x
	var dy: float = dir.y
	var dz: float = dir.z
	tr_walls.clear()
	tr_exits.clear()
	tr_wall_boxes.clear()
	tr_stop = max_dist
	tr_stop_box = -1
	_pend_enter.clear()
	_pend_exit.clear()
	_pend_box.clear()
	# Every crossing along the ray: a bullet is rare next to a line-of-sight check, so no early exit here
	if _ray_start(ox, oz, dx, dz, max_dist, RAY_PAD):
		var seen := 0
		var reached := _ray_next()
		while reached >= 0.0:
			while seen < _ray_cand.size():
				var i := _ray_cand[seen]
				seen += 1
				if _ray_box(i, ox, oy, oz, dx, dy, dz, max_dist):
					_pend_enter.append(_rb_t)
					_pend_exit.append(_rb_exit)
					_pend_box.append(i)
			if reached == INF:
				break
			reached = _ray_next()
	var order: Array = range(_pend_enter.size())
	order.sort_custom(func(a: int, b: int) -> bool:
		return _pend_enter[a] < _pend_enter[b] or (_pend_enter[a] == _pend_enter[b] and _pend_box[a] < _pend_box[b]))
	var budget := penetration
	for k: int in order:
		var thickness := _pend_exit[k] - _pend_enter[k]
		if thickness > budget:
			tr_stop = _pend_enter[k]
			tr_stop_box = _pend_box[k]
			return
		budget -= thickness
		tr_walls.append(_pend_enter[k])
		tr_exits.append(_pend_exit[k])
		tr_wall_boxes.append(_pend_box[k])

## Which patch of dry growth a point on the ground is in (-1: none).
func burn_zone_at(p: Vector3) -> int:
	for i in burn_zones.size():
		var mn: Vector3 = burn_zones[i]["min"]
		var mx: Vector3 = burn_zones[i]["max"]
		if p.x >= mn.x and p.x <= mx.x and p.z >= mn.z and p.z <= mx.z and p.y >= mn.y - 0.6 and p.y <= mx.y + 0.6:
			return i
	return -1

## Metres of water over a pair of feet with the tide `tide` of the way in (0 to 1). 0 = dry.
func water_depth(feet: Vector3, tide: float) -> float:
	if tide <= 0.0:
		return 0.0
	for z: Dictionary in tide_zones:
		var mn: Vector3 = z["min"]
		var mx: Vector3 = z["max"]
		if feet.x >= mn.x and feet.x <= mx.x and feet.z >= mn.z and feet.z <= mx.z and feet.y >= mn.y - 0.2:
			return maxf(0.0, lerpf(z["low"], z["high"], tide) - feet.y)
	return 0.0

## Walls passed before `dist` on the last trace.
func walls_before(dist: float) -> int:
	var c := 0
	for w in tr_walls:
		if w < dist:
			c += 1
	return c

# ---- Thrown things: a small ball that bounces off the face it hits, rolls, and comes to rest ----
var _en_nx: float = 0.0
var _en_ny: float = 0.0
var _en_nz: float = 0.0

func _enter_distance(i: int, pad: float, ox: float, oy: float, oz: float, dx: float, dy: float, dz: float, max_dist: float) -> float:
	var t_enter := -INF
	var t_exit := INF
	var axis := -1
	var sgn := 0.0
	var lo := x0[i] - pad
	var hi := x1[i] + pad
	if absf(dx) < 1e-12:
		if ox <= lo or ox >= hi:
			return -1.0
	else:
		var a := (lo - ox) / dx
		var b := (hi - ox) / dx
		var t1 := minf(a, b)
		var t2 := maxf(a, b)
		if t1 > t_enter:
			t_enter = t1; axis = 0; sgn = -1.0 if a < b else 1.0
		if t2 < t_exit:
			t_exit = t2
	lo = y0[i] - pad
	hi = y1[i] + pad
	if absf(dy) < 1e-12:
		if oy <= lo or oy >= hi:
			return -1.0
	else:
		var a2 := (lo - oy) / dy
		var b2 := (hi - oy) / dy
		var t3 := minf(a2, b2)
		var t4 := maxf(a2, b2)
		if t3 > t_enter:
			t_enter = t3; axis = 1; sgn = -1.0 if a2 < b2 else 1.0
		if t4 < t_exit:
			t_exit = t4
	lo = z0[i] - pad
	hi = z1[i] + pad
	if absf(dz) < 1e-12:
		if oz <= lo or oz >= hi:
			return -1.0
	else:
		var a3 := (lo - oz) / dz
		var b3 := (hi - oz) / dz
		var t5 := minf(a3, b3)
		var t6 := maxf(a3, b3)
		if t5 > t_enter:
			t_enter = t5; axis = 2; sgn = -1.0 if a3 < b3 else 1.0
		if t6 < t_exit:
			t_exit = t6
	if axis < 0 or t_enter > t_exit or t_exit <= 1e-9 or t_enter > max_dist or t_enter < -1e-7:
		return -1.0
	_en_nx = sgn if axis == 0 else 0.0
	_en_ny = sgn if axis == 1 else 0.0
	_en_nz = sgn if axis == 2 else 0.0
	return maxf(t_enter, 0.0)

## Nearest face of any box (grown by pad) that a point moving along dir meets within max_dist. Fills hit_*.
func sweep_point(ox: float, oy: float, oz: float, dx: float, dy: float, dz: float, max_dist: float, pad: float) -> bool:
	var best := max_dist
	var best_i := -1
	if _ray_start(ox, oz, dx, dz, max_dist, pad + RAY_PAD):
		var seen := 0
		var reached := _ray_next()
		while reached >= 0.0:
			while seen < _ray_cand.size():
				var i := _ray_cand[seen]
				seen += 1
				var t := _enter_distance(i, pad, ox, oy, oz, dx, dy, dz, best)
				if t >= 0.0 and (t < best or (best_i >= 0 and t == best and i < best_i) or (best_i < 0 and t <= best)):
					best = t
					best_i = i
					hit_nx = _en_nx; hit_ny = _en_ny; hit_nz = _en_nz
			if best_i >= 0 and best < reached - pad - RAY_PAD:
				break
			reached = _ray_next()
	if best_i < 0:
		return false
	hit_dist = best
	hit_box = best_i
	return true

var _ball_cand := PackedInt32Array()

func _push_out(ball: Dictionary, pad: float) -> void:
	var p: Vector3 = ball["pos"]
	var px: float = p.x
	var py: float = p.y
	var pz: float = p.z
	for _round in 4:
		var moved := false
		query_xz(px - pad, px + pad, pz - pad, pz + pad, _ball_cand)
		for i in _ball_cand:
			var dx0 := px - (x0[i] - pad)
			var dx1 := x1[i] + pad - px
			var dy0 := py - (y0[i] - pad)
			var dy1 := y1[i] + pad - py
			var dz0 := pz - (z0[i] - pad)
			var dz1 := z1[i] + pad - pz
			var mm := minf(minf(minf(dx0, dx1), minf(dy0, dy1)), minf(dz0, dz1))
			if mm <= 0.0:
				continue
			moved = true
			if mm == dy1: py = y1[i] + pad
			elif mm == dx0: px = x0[i] - pad
			elif mm == dx1: px = x1[i] + pad
			elif mm == dz0: pz = z0[i] - pad
			elif mm == dz1: pz = z1[i] + pad
			else: py = y0[i] - pad
		if not moved:
			break
	ball["pos"] = Vector3(px, py, pz)

## One step of a thrown ball: {"pos": Vector3, "vel": Vector3, "resting": bool}. It is swept along its path, so it
## cannot pass through a thin wall however fast it flies. Returns the speed of the hardest bounce this step (0 = none).
func step_ball(ball: Dictionary, dt: float, radius: float = BALL_RADIUS) -> float:
	if ball.get("resting", false):
		return 0.0
	_push_out(ball, radius)
	var p: Vector3 = ball["pos"]
	var v: Vector3 = ball["vel"]
	var px: float = p.x
	var py: float = p.y
	var pz: float = p.z
	var vx: float = v.x
	var vy: float = v.y - BALL_GRAVITY * dt
	var vz: float = v.z
	var left := dt
	var on_floor := false
	var hardest := 0.0
	for _bounce in 4:
		if left <= 1e-7:
			break
		var speed := sqrt(vx * vx + vy * vy + vz * vz)
		if speed < 1e-6:
			break
		var dx := vx / speed
		var dy := vy / speed
		var dz := vz / speed
		if not sweep_point(px, py, pz, dx, dy, dz, speed * left, radius):
			px += vx * left
			py += vy * left
			pz += vz * left
			left = 0.0
			break
		px += dx * hit_dist + hit_nx * BALL_SKIN
		py += dy * hit_dist + hit_ny * BALL_SKIN
		pz += dz * hit_dist + hit_nz * BALL_SKIN
		left -= hit_dist / speed
		var into := vx * hit_nx + vy * hit_ny + vz * hit_nz
		vx -= into * hit_nx
		vy -= into * hit_ny
		vz -= into * hit_nz
		if -into > BALL_SETTLE_SPEED:
			hardest = maxf(hardest, -into)
			vx = vx * BALL_GRIP - into * BALL_BOUNCE * hit_nx
			vy = vy * BALL_GRIP - into * BALL_BOUNCE * hit_ny
			vz = vz * BALL_GRIP - into * BALL_BOUNCE * hit_nz
		elif hit_ny > 0.5:
			on_floor = true
		if hit_ny > 0.5:
			ball["floor_hit"] = true
	if on_floor:
		var sp := sqrt(vx * vx + vz * vz)
		var slower := sp - BALL_ROLL_DECEL * dt
		if slower <= BALL_REST_SPEED:
			vx = 0.0; vy = 0.0; vz = 0.0
			ball["resting"] = true
		else:
			vx *= slower / sp
			vz *= slower / sp
	ball["pos"] = Vector3(px, py, pz)
	ball["vel"] = Vector3(vx, vy, vz)
	return hardest

# ---- Places ----

func in_kill_zone(feet: Vector3) -> bool:
	for zone in kill_zones:
		if zone.has_point(feet):
			return true
	return false

## The bomb site a pair of feet stands in ({} when none). Same slack as the browser game: 0.5 m below, 1.5 m above.
func site_at(p: Vector3) -> Dictionary:
	for s in bomb_sites:
		var mn: Vector3 = s["min"]
		var mx: Vector3 = s["max"]
		if p.y < mn.y - 0.5 or p.y > mx.y + 1.5:
			continue
		if s.has("loop"):
			if Geometry2D.is_point_in_polygon(Vector2(p.x, p.z), s["loop"]):
				return s
		elif p.x >= mn.x and p.x <= mx.x and p.z >= mn.z and p.z <= mx.z:
			return s
	return {}

func site(site_id: String) -> Dictionary:
	for s in bomb_sites:
		if s["id"] == site_id:
			return s
	return bomb_sites[0] if not bomb_sites.is_empty() else {}

## Top of the highest box under a point, or -INF.
func floor_below(p: Vector3) -> float:
	query_xz(p.x, p.x, p.z, p.z, _ball_cand)
	var best := -INF
	for i in _ball_cand:
		if p.x >= x0[i] and p.x <= x1[i] and p.z >= z0[i] and p.z <= z1[i] and y1[i] <= p.y + 1e-6 and y1[i] > best:
			best = y1[i]
	return best

## What the ground under a point is made of ("" over nothing).
func floor_look(p: Vector3) -> String:
	query_xz(p.x, p.x, p.z, p.z, _ball_cand)
	var best := -INF
	var look := ""
	for i in _ball_cand:
		if p.x >= x0[i] and p.x <= x1[i] and p.z >= z0[i] and p.z <= z1[i] and y1[i] <= p.y + 0.05 and y1[i] > best:
			best = y1[i]
			look = box_look[i]
	return look

# ---- Waypoints ----

func wp_index(p_id: String) -> int:
	return int(_wp_index.get(p_id, -1))

## Nearest waypoint; a storey of height counts like eight metres along the ground, so a bot under a balcony
## does not pick the waypoint on it.
func nearest_wp(p: Vector3) -> int:
	var best := -1
	var best_d := INF
	for i in wp_pos.size():
		var w := wp_pos[i]
		var dy := absf(w.y - p.y)
		var d := Vector2(w.x - p.x, w.z - p.z).length() + (dy * 2.5 if dy > 0.6 else 0.0)
		if d < best_d:
			best_d = d
			best = i
	return best

var _ways: Dictionary = {} # goal -> for every waypoint, the next one on the shortest way there (-1: no way)

## Every waypoint's next step towards `goal`, worked out once per goal and kept.
func _ways_to(goal: int) -> PackedInt32Array:
	if _ways.has(goal):
		return _ways[goal]
	var cnt := wp_pos.size()
	if _wp_rev.size() != cnt:
		_wp_rev.clear()
		for i in cnt:
			_wp_rev.append(PackedInt32Array())
		for i in cnt:
			for nb in wp_nb[i]:
				_wp_rev[nb].append(i)
	var dist := PackedFloat32Array()
	dist.resize(cnt)
	dist.fill(INF)
	var next := PackedInt32Array()
	next.resize(cnt)
	next.fill(-1)
	var done := PackedByteArray()
	done.resize(cnt)
	dist[goal] = 0.0
	while true:
		var cur := -1
		var cur_d := INF
		for i in cnt:
			if done[i] == 0 and dist[i] < cur_d:
				cur_d = dist[i]
				cur = i
		if cur < 0:
			break
		done[cur] = 1
		for from in _wp_rev[cur]:
			if done[from] == 1:
				continue
			var d := cur_d + wp_pos[cur].distance_to(wp_pos[from])
			if d < dist[from]:
				dist[from] = d
				next[from] = cur
	_ways[goal] = next
	return next

var _wp_rev: Array[PackedInt32Array] = []

## Shortest way through the waypoint graph by distance. Returns waypoint numbers from start to goal ([goal] when cut off).
func find_path(start: int, goal: int, avoid: Dictionary = {}) -> PackedInt32Array:
	var out := PackedInt32Array()
	if start < 0 or goal < 0:
		return out
	if start == goal:
		out.append(goal)
		return out
	if avoid.is_empty():
		# The usual case: follow the remembered way to this goal
		var next := _ways_to(goal)
		var at := start
		out.append(at)
		while at != goal:
			at = next[at]
			if at < 0 or out.size() > wp_pos.size():
				return PackedInt32Array([goal])
			out.append(at)
		return out
	var cnt := wp_pos.size()
	var dist := PackedFloat32Array()
	dist.resize(cnt)
	dist.fill(INF)
	var came := PackedInt32Array()
	came.resize(cnt)
	came.fill(-1)
	var done := PackedByteArray()
	done.resize(cnt)
	dist[start] = 0.0
	# ponytail: plain Dijkstra with a linear scan, fine for a few hundred waypoints; a heap if maps grow past ~2000
	while true:
		var cur := -1
		var cur_d := INF
		for i in cnt:
			if done[i] == 0 and dist[i] < cur_d:
				cur_d = dist[i]
				cur = i
		if cur < 0 or cur == goal:
			break
		done[cur] = 1
		for nb in wp_nb[cur]:
			if done[nb] == 1:
				continue
			var step := wp_pos[cur].distance_to(wp_pos[nb]) + float(avoid.get(nb, 0.0))
			if cur_d + step < dist[nb]:
				dist[nb] = cur_d + step
				came[nb] = cur
	if came[goal] < 0:
		out.append(goal)
		return out
	var c := goal
	while c >= 0:
		out.append(c)
		c = came[c]
	out.reverse()
	return out
