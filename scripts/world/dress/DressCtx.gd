class_name DressCtx
extends RefCounted
## What every dressing module shares: the map's boxes and walls, a repeatable random source, the materials, and the
## bins that turn thousands of small things into a few draw calls.

const CELL := 4.0          # spatial hash cell, metres
const CHUNK := 20.0        # small things are grouped in squares this size so they can fade out with distance
const TEX := "res://assets/textures/world/"
const DTEX := "res://assets/textures/dress/"

var root: Node3D
var map: Node3D
var data: Dictionary
var map_id := "ribeira"
var water_level := -100.0
var seed_base := 40420
var dress := {}            # <map>.dress.json: burnZones, birdPerches
var redirect := ""         # while set, instanced things go to a copy of their kind with this name: a group that can be switched
var density := 1.0         # GameConfig.detail_density: Low places fewer small things and drops them sooner

# small things that thin out with the quality level; all else is cover or a landmark and always stands
const THINNED: Array[String] = ["grass", "flat", "glb_fern", "glb_suitcase_a", "glb_suitcase_b", "glb_tyre", "glb_trashbag", "glb_jerrycan", "crown"]

var boxes: Array[AABB] = []
var box_ids: PackedStringArray = []
var box_kinds: PackedStringArray = []
var walls: Array[Dictionary] = []
var grounds: Array[Dictionary] = []
var props: Array[Dictionary] = []
var breaches: Array[Dictionary] = []
var places: Array[Dictionary] = []

var _grid := {}
var _mats := {}
var _bufs := {}            # key -> {"buf": DressMesh, "mat": Material, "range": float, "shadow": bool, "origin": Vector3}
var _mm := {}              # key -> {"mesh": Mesh, "mat": Material, "range": float, "shadow": bool, "xf": Array, "col": PackedColorArray, "cus": PackedColorArray}
var _tex := {}

func setup(p_map: Node3D, p_data: Dictionary) -> void:
	map = p_map
	data = p_data
	var mid: Variant = map.get("map_id")
	if mid != null:
		map_id = str(mid)
	water_level = float(data.get("waterLevel", -100.0))
	dress = Dressing.dress_data(map_id)
	density = clampf(GameConfig.detail_density, 0.0, 1.0)
	if OS.has_environment("DRESS_DENSITY"):   # tools: measure a quality level without the menu
		density = float(OS.get_environment("DRESS_DENSITY"))
	root = Node3D.new()
	root.name = "Dressing"
	map.add_child(root)
	for b: Dictionary in data.get("boxes", []):
		var mn := v3(b.get("min", {}))
		var mx := v3(b.get("max", {}))
		var sz := mx - mn
		if sz.x <= 0.005 or sz.y <= 0.005 or sz.z <= 0.005 or str(b.get("look", "")) == "water":
			continue
		var idx := boxes.size()
		boxes.append(AABB(mn, sz))
		box_ids.append(str(b.get("id", "")))
		box_kinds.append(str(b.get("kind", "")))
		for cx in range(int(floor(mn.x / CELL)), int(floor(mx.x / CELL)) + 1):
			for cz in range(int(floor(mn.z / CELL)), int(floor(mx.z / CELL)) + 1):
				var k := Vector2i(cx, cz)
				if not _grid.has(k):
					_grid[k] = []
				(_grid[k] as Array).append(idx)
		var pm := str(b.get("propModel", ""))
		if pm != "":
			props.append({"id": str(b.get("id", "")), "model": pm, "min": mn, "max": mx, "look": str(b.get("look", "")),
				"color": Color.html(str(b.get("color", "#808080"))), "shape": str(b.get("shape", ""))})
	for p: Dictionary in data.get("places", []):
		places.append({"id": str(p.get("id", "")), "name": str(p.get("name", "")), "min": v3(p["min"]), "max": v3(p["max"])})
	for br: Dictionary in data.get("breaches", []):
		breaches.append({"id": str(br.get("id", "")), "min": v3(br["min"]), "max": v3(br["max"]), "building": str(br.get("building", ""))})
	var arch: Variant = map.get("arch")
	if arch is Dictionary and (arch as Dictionary).has("walls"):
		for w: Dictionary in (arch as Dictionary)["walls"]:
			walls.append(w)
		for g: Dictionary in (arch as Dictionary).get("grounds", []):
			grounds.append(g)
	else:
		_derive_walls()
		_derive_grounds()

# --- reading the map -------------------------------------------------------------------------------------------

static func v3(d: Variant) -> Vector3:
	if d is Vector3:
		return d
	var dd: Dictionary = d
	return Vector3(float(dd.get("x", 0)), float(dd.get("y", 0)), float(dd.get("z", 0)))

func rng_for(tag: String) -> RandomNumberGenerator:
	var r := RandomNumberGenerator.new()
	r.seed = hash(tag) ^ seed_base
	return r

func _cell_boxes(x: float, z: float) -> Array:
	var k := Vector2i(int(floor(x / CELL)), int(floor(z / CELL)))
	if _grid.has(k):
		return _grid[k]
	return []

func is_open(p: Vector3) -> bool:
	## No gameplay box contains p.
	for i: int in _cell_boxes(p.x, p.z):
		if boxes[i].has_point(p):
			return false
	return true

func floor_below(p: Vector3) -> float:
	var best := -INF
	for i: int in _cell_boxes(p.x, p.z):
		var b := boxes[i]
		if p.x >= b.position.x and p.x <= b.end.x and p.z >= b.position.z and p.z <= b.end.z and b.end.y <= p.y + 0.01 and b.end.y > best:
			best = b.end.y
	return best

func ceiling_above(p: Vector3) -> float:
	var best := INF
	for i: int in _cell_boxes(p.x, p.z):
		var b := boxes[i]
		if p.x >= b.position.x and p.x <= b.end.x and p.z >= b.position.z and p.z <= b.end.z and b.position.y >= p.y - 0.01 and b.position.y < best:
			best = b.position.y
	return best

func is_outdoor(p: Vector3) -> bool:
	return ceiling_above(p + Vector3(0, 0.3, 0)) == INF

func in_breach_shaft(p: Vector3) -> bool:
	## Under a hole in a roof: light and rain come in here.
	for br in breaches:
		var mn: Vector3 = br["min"]
		var mx: Vector3 = br["max"]
		if p.x >= mn.x and p.x <= mx.x and p.z >= mn.z and p.z <= mx.z and p.y < mn.y:
			return true
	return false

func in_burn_zone(p: Vector3) -> bool:
	for z: Dictionary in dress.get("burnZones", []):
		var mn := v3(z["min"])
		var mx := v3(z["max"])
		if p.x >= mn.x and p.x <= mx.x and p.z >= mn.z and p.z <= mx.z and absf(p.y - mn.y) < 0.4:
			return true
	return false

func spot(kind: String) -> Dictionary:
	## One of the places the architecture marks on its walls (see CONTRACT-map.md), or {}.
	var arch: Variant = map.get("arch")
	if arch is Dictionary:
		for sp: Dictionary in (arch as Dictionary).get("spots", []):
			if str(sp.get("kind", "")) == kind:
				return sp
	return {}

func near_story(p: Vector3, margin := 0.6) -> bool:
	## True beside one of the story pieces built into the walls: nothing of ours goes over them.
	var arch: Variant = map.get("arch")
	if arch is Dictionary:
		for sp: Dictionary in (arch as Dictionary).get("spots", []):
			if not str(sp.get("kind", "")).begins_with("story_"):
				continue
			var c: Vector3 = sp["pos"]
			var sz: Vector2 = sp.get("size", Vector2(1, 1))
			if Vector2(p.x - c.x, p.z - c.z).length() < sz.x * 0.5 + margin and absf(p.y - c.y) < sz.y * 0.5 + margin + 0.6:
				return true
	return false

func clear_radius(p: Vector3, r: float) -> bool:
	## Open at p and at four points r away: room for something r wide.
	return is_open(p) and is_open(p + Vector3(r, 0, 0)) and is_open(p - Vector3(r, 0, 0)) and is_open(p + Vector3(0, 0, r)) and is_open(p - Vector3(0, 0, r))

func place_name(p: Vector3) -> String:
	for pl in places:
		var mn: Vector3 = pl["min"]
		var mx: Vector3 = pl["max"]
		if p.x >= mn.x and p.x <= mx.x and p.z >= mn.z and p.z <= mx.z and p.y >= mn.y - 0.2 and p.y <= mx.y + 0.2:
			return pl["name"]
	return ""

func _derive_walls() -> void:
	var opens: Array = data.get("openings", [])
	for b: Dictionary in data.get("buildings", []):
		var mn := v3(b["min"])
		var mx := v3(b["max"])
		for side: String in b.get("faces", []):
			var w := {"building": str(b.get("id", "")), "style": str(b.get("style", "")), "side": side, "roof": str(b.get("roof", "")),
				"height": mx.y - mn.y, "tint": Color(0.8, 0.78, 0.72), "ruin": 0.5, "openings": []}
			match side:
				"s":
					w["normal"] = Vector3(0, 0, 1); w["right"] = Vector3(1, 0, 0); w["origin"] = Vector3(mn.x, mn.y, mx.z); w["width"] = mx.x - mn.x
				"n":
					w["normal"] = Vector3(0, 0, -1); w["right"] = Vector3(-1, 0, 0); w["origin"] = Vector3(mx.x, mn.y, mn.z); w["width"] = mx.x - mn.x
				"e":
					w["normal"] = Vector3(1, 0, 0); w["right"] = Vector3(0, 0, -1); w["origin"] = Vector3(mx.x, mn.y, mx.z); w["width"] = mx.z - mn.z
				_:
					w["normal"] = Vector3(-1, 0, 0); w["right"] = Vector3(0, 0, 1); w["origin"] = Vector3(mn.x, mn.y, mn.z); w["width"] = mx.z - mn.z
			var o: Vector3 = w["origin"]
			var r: Vector3 = w["right"]
			var n: Vector3 = w["normal"]
			for op: Dictionary in opens:
				var omn := v3(op["min"])
				var omx := v3(op["max"])
				var oc := (omn + omx) * 0.5
				if absf((oc - o).dot(n)) > 0.8:
					continue
				var ua := (omn - o).dot(r)
				var ub := (omx - o).dot(r)
				var u0 := minf(ua, ub)
				var u1 := maxf(ua, ub)
				if u1 < 0.0 or u0 > float(w["width"]) or omx.y < mn.y or omn.y > mx.y:
					continue
				(w["openings"] as Array).append({"kind": str(op.get("kind", "door")), "rect": Rect2(u0, omn.y - o.y, u1 - u0, omx.y - omn.y), "real": true})
			walls.append(w)

func _derive_grounds() -> void:
	for b: Dictionary in data.get("boxes", []):
		if str(b.get("kind", "")) != "floor" or b.has("propModel"):
			continue
		var mn := v3(b["min"])
		var mx := v3(b["max"])
		var c := Vector3((mn.x + mx.x) * 0.5, mx.y, (mn.z + mx.z) * 0.5)
		var narrow := minf(mx.x - mn.x, mx.z - mn.z) < 1.2
		grounds.append({"id": str(b.get("id", "")), "min": mn, "max": mx, "surface": str(b.get("look", "")), "place": place_name(c + Vector3(0, 0.1, 0)),
			"indoor": not is_outdoor(c), "stair": narrow})

func wall_point(w: Dictionary, u: float, v: float, d := 0.0) -> Vector3:
	return (w["origin"] as Vector3) + (w["right"] as Vector3) * u + Vector3.UP * v + (w["normal"] as Vector3) * d

func wall_free(w: Dictionary, r: Rect2, real_only := false, margin := 0.25) -> bool:
	## True when the rectangle (u, v, metres) on the wall touches no opening.
	for o: Dictionary in w["openings"]:
		if real_only and not bool(o.get("real", true)):
			continue
		if (o["rect"] as Rect2).grow(margin).intersects(r):
			return false
	return true

func street_level(x: float, z: float, y_lo: float, y_hi: float) -> float:
	## The lowest walkable top at (x, z) between y_lo and y_hi with standing room over it, or INF.
	var best := INF
	for i: int in _cell_boxes(x, z):
		var b := boxes[i]
		if x >= b.position.x and x <= b.end.x and z >= b.position.z and z <= b.end.z:
			var t := b.end.y
			if t >= y_lo - 0.6 and t <= y_hi and t < best and is_open(Vector3(x, t + 0.3, z)) and is_open(Vector3(x, t + 1.3, z)):
				best = t
	return best

func wall_ground(w: Dictionary, u: float) -> float:
	## Height (v) of the street at the foot of the wall at u, or INF when there is no street there.
	var p := wall_point(w, u, 0.0, 0.3)
	var t := street_level(p.x, p.z, p.y, p.y + float(w["height"]) - 2.0)
	if t == INF:
		return INF
	return t - p.y

# --- materials -------------------------------------------------------------------------------------------------

func tex(path: String) -> Texture2D:
	if _tex.has(path):
		return _tex[path]
	var t: Texture2D = null
	if ResourceLoader.exists(path):
		t = load(path) as Texture2D
	_tex[path] = t
	return t

func mat_surface(stem: String, scale := 0.5, rough_mul := 1.0, metallic := 0.0) -> StandardMaterial3D:
	## A world-space triplanar surface from one of the map's texture sets; vertex colour tints it.
	var key := "surf_%s_%.2f_%.2f_%.2f" % [stem, scale, rough_mul, metallic]
	if _mats.has(key):
		return _mats[key]
	var m := StandardMaterial3D.new()
	m.albedo_texture = tex(TEX + stem + "_albedo.jpg")
	var nt := tex(TEX + stem + "_normal.jpg")
	if nt != null:
		m.normal_enabled = true
		m.normal_texture = nt
		m.normal_scale = 1.0
	m.vertex_color_use_as_albedo = true
	m.vertex_color_is_srgb = true
	m.uv1_triplanar = true
	m.uv1_world_triplanar = true
	m.uv1_scale = Vector3(scale, scale, scale)
	m.roughness = clampf(0.85 * rough_mul, 0.05, 1.0)
	m.metallic = metallic
	m.metallic_specular = 0.35
	_mats[key] = m
	return m

func mat_keep(key: String, m: Material) -> Material:
	_mats[key] = m
	return m

func mat_get(key: String) -> Material:
	return _mats.get(key)

# --- bins ------------------------------------------------------------------------------------------------------

static func chunk_of(p: Vector3) -> Vector2i:
	return Vector2i(int(floor(p.x / CHUNK)), int(floor(p.z / CHUNK)))

func buf(mat_key: String, mat: Material, at := Vector3.INF, vis_range := 0.0, shadow := true) -> DressMesh:
	## The triangle bin for a material. Give `at` and `vis_range` for small things that should vanish with distance.
	var key := mat_key
	# a few flat quads each: one mesh for the whole map costs less than a draw per square
	if at != Vector3.INF and not (mat_key in ["signs", "paint", "decals", "puddle"]):
		var c := chunk_of(at)
		key = "%s@%d,%d" % [mat_key, c.x, c.y]
	if not _bufs.has(key):
		_bufs[key] = {"buf": DressMesh.new(), "mat": mat, "range": vis_range if key != mat_key else 0.0, "shadow": shadow}
	return (_bufs[key] as Dictionary)["buf"]

func shadow_box(mn: Vector3, mx: Vector3) -> void:
	## The sun shadow of a prop, cast by its gameplay box instead of its model: twelve triangles per shadow pass.
	## Nothing on Low, nothing shorter than 1 m (1.8 m below High): the same heights LIGHT uses for small casters.
	if density < 0.5 or mx.y - mn.y < (1.0 if density >= 0.9 else 1.8):
		return
	var m: Material = mat_get("shadowbox")
	if m == null:
		m = mat_keep("shadowbox", StandardMaterial3D.new())
	var inset := Vector3(minf(0.08, (mx.x - mn.x) * 0.2), 0, minf(0.08, (mx.z - mn.z) * 0.2))
	buf("shadowbox", m, (mn + mx) * 0.5, 400.0).box_mm(mn + inset, mx - inset - Vector3(0, 0.05, 0), Color.WHITE, true)

func mm_kind(kind: String, mesh: Mesh, mat: Material, vis_range := 0.0, shadow := false) -> void:
	_mm[kind] = {"mesh": mesh, "mat": mat, "range": vis_range, "shadow": shadow, "chunks": {}}

func mm_add(kind: String, xf: Transform3D, col := Color.WHITE, custom := Color(0, 0, 0, 0)) -> void:
	if redirect != "":
		var k2 := kind + "--" + redirect
		if not _mm.has(k2):
			var src: Dictionary = _mm[kind]
			_mm[k2] = {"mesh": src["mesh"], "mat": src["mat"], "range": 0.0, "shadow": false, "chunks": {}}
		kind = k2
	var k: Dictionary = _mm[kind]
	if density < 1.0 and kind in THINNED and float(hash(xf.origin) % 1000) / 1000.0 >= (sqrt(density) if kind == "crown" else density):
		return
	var ck := chunk_of(xf.origin) if float(k["range"]) > 0.0 else Vector2i.ZERO
	var chunks: Dictionary = k["chunks"]
	if not chunks.has(ck):
		chunks[ck] = {"xf": [], "col": [], "cus": []}
	var c: Dictionary = chunks[ck]
	(c["xf"] as Array).append(xf)
	(c["col"] as Array).append(col)
	(c["cus"] as Array).append(custom)

func commit_all() -> Dictionary:
	var stats := {"meshes": 0, "tris": 0, "instances": 0, "multimeshes": 0}
	var reach := lerpf(0.4, 1.0, density)
	var holder := Node3D.new()
	holder.name = "Baked"
	root.add_child(holder)
	for key: String in _bufs:
		var e: Dictionary = _bufs[key]
		var b: DressMesh = e["buf"]
		if b.is_empty():
			continue
		var mi := MeshInstance3D.new()
		mi.name = key.replace("@", "_").replace(",", "_")
		mi.mesh = b.commit()
		mi.material_override = e["mat"]
		# every shadow caster is drawn again for each shadow pass: only the big things earn that
		var casts := bool(e["shadow"]) and density >= 0.5 and (key.get_slice("@", 0) in ["wood", "painted", "painted_flat", "rust_flat", "stone", "dark"])
		mi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_ON if casts else GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
		if mi.get_aabb().size.y < 0.1:
			mi.ignore_occlusion_culling = true   # a flat sheet lying on a floor occluder is culled by mistake
		if key.begins_with("shadowbox"):
			mi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_SHADOWS_ONLY
		if float(e["range"]) > 0.0:
			mi.visibility_range_end = float(e["range"]) * reach + CHUNK * 0.75
			mi.visibility_range_end_margin = 6.0
			mi.visibility_range_fade_mode = GeometryInstance3D.VISIBILITY_RANGE_FADE_DISABLED
		holder.add_child(mi)
		stats["meshes"] += 1
		stats["tris"] += b.verts.size() / 3
	for kind: String in _mm:
		var k: Dictionary = _mm[kind]
		var chunks: Dictionary = k["chunks"]
		for ck: Vector2i in chunks:
			var c: Dictionary = chunks[ck]
			var xfs: Array = c["xf"]
			if xfs.is_empty():
				continue
			var mm := MultiMesh.new()
			mm.transform_format = MultiMesh.TRANSFORM_3D
			mm.use_colors = true
			mm.use_custom_data = true
			mm.mesh = k["mesh"]
			mm.instance_count = xfs.size()
			var center := Vector3.ZERO
			if float(k["range"]) > 0.0:
				center = Vector3((float(ck.x) + 0.5) * CHUNK, 0.0, (float(ck.y) + 0.5) * CHUNK)
				var ysum := 0.0
				for xf: Transform3D in xfs:
					ysum += xf.origin.y
				center.y = ysum / float(xfs.size())
			for i in xfs.size():
				var xf: Transform3D = xfs[i]
				xf.origin -= center
				mm.set_instance_transform(i, xf)
				mm.set_instance_color(i, (c["col"] as Array)[i])
				mm.set_instance_custom_data(i, (c["cus"] as Array)[i])
			var mmi := MultiMeshInstance3D.new()
			mmi.name = "%s_%d_%d" % [kind, ck.x, ck.y]
			mmi.multimesh = mm
			mmi.position = center
			mmi.material_override = k["mat"]
			mmi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_ON if bool(k["shadow"]) and density >= 0.5 else GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
			if float(k["range"]) > 0.0:
				mmi.visibility_range_end = float(k["range"]) * reach + CHUNK * 0.75
				mmi.visibility_range_end_margin = 6.0
			holder.add_child(mmi)
			stats["multimeshes"] += 1
			stats["instances"] += xfs.size()
	_bufs.clear()
	_mm.clear()
	return stats
