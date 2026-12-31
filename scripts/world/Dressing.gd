class_name Dressing
extends RefCounted
## Everything that makes the map look abandoned for twenty years and lived in before that: growth, wrecks, the
## evacuation, rubble, the river, signs, small life and stains. One call from MapBuilder, after the walls exist.
## Nothing here makes collision, so nothing here may hide a player: ground growth stays under 0.5 m, hanging
## growth over 2.3 m, tree crowns over 4 m, and every solid-looking prop sits inside a collision box of the map.

const DressAftermath := preload("res://scripts/world/dress/DressAftermath.gd")
const DRAWS_WATER := true
const DRAWS_SIGNS := true
const PROPS: Array[String] = ["car", "bus", "tram", "hauler", "container", "crate", "barrier", "tree", "rubble", "barrel", "sandbags",
	"sacks", "planter", "bench", "cart", "kiosk", "counter", "table", "shelf", "fountain", "boat", "funicular"]

## The lamps still burning on the port's poles and in the market lanes hold their pool against the raking sun: factor on
## their energy. Aftermath sets every lamp of its own (AftermathTune).
const LAMP_GAIN := {"freight": 1.35, "sandgate": 1.5}

## Boxes without a propModel that the dressing draws as a model (the map keeps their collision).
const BOX_IDS: Array[String] = ["fonte_coluna", "estacao_gerador"]

static func build(map_root: Node3D, data: Dictionary) -> void:
	var t0 := Time.get_ticks_msec()
	var old := map_root.get_node_or_null("Dressing")
	if old != null:
		old.name = "DressingOld"
		old.queue_free()
	if OS.has_environment("DRESS_OFF"):
		return  # for measuring: the map without its dressing
	var ctx := DressCtx.new()
	ctx.setup(map_root, data)
	DressGrowth.setup(ctx)
	if ctx.map_id in ["freight", "sandgate", "aftermath"]:
		DressYard.register(ctx)
	DressProps.build(ctx)
	DressRubble.breach_spill(ctx)
	if ctx.map_id == "sandgate":
		# Dry wall skirts and fabric shades take the place of ivy and street lamps.
		DressSigns.site_marks(ctx)
		DressStreet._camps(ctx)
	else:
		DressGrowth.build(ctx)
		DressWater.build(ctx)
		DressSigns.build(ctx)
		DressStreet.build(ctx)
	DressBurn.build(ctx)
	DressStory.build(ctx)
	DressLife.build(ctx)
	match ctx.map_id:
		"aftermath": DressAftermath.build(ctx)
		"freight": DressFreight.build(ctx)
		"sandgate": DressSandgate.build(ctx)
	for lamp: Node in ctx.root.find_children("*", "OmniLight3D", true, false):
		(lamp as OmniLight3D).light_energy *= float(LAMP_GAIN.get(ctx.map_id, 1.0))
	var stats := ctx.commit_all()
	DressBurn.apply(ctx.root, "", false)
	print("Dressing: %d ms, %s" % [Time.get_ticks_msec() - t0, str(stats)])
	if OS.has_environment("DRESS_STATS"):
		print_stats(ctx.root)

# --- what the game drives (all safe to call on any map, on host and clients alike) -------------------------------

static var _dress_cache := {}

static func dress_data(map_id: String) -> Dictionary:
	## assets/maps/<map>.dress.json: burnZones and birdPerches, fixed per map. {} when the map has none.
	if not _dress_cache.has(map_id):
		var out := {}
		var path := "res://assets/maps/%s.dress.json" % map_id
		if FileAccess.file_exists(path):
			var parsed: Variant = JSON.parse_string(FileAccess.get_file_as_string(path))
			if parsed is Dictionary:
				out = parsed
		_dress_cache[map_id] = out
	return _dress_cache[map_id]

static func burn_zones(map_id: String) -> Array[Dictionary]:
	## [{id: String, box: AABB}]: dry growth a molly spreads across. Floor of each zone is at box.position.y.
	var out: Array[Dictionary] = []
	for z: Dictionary in dress_data(map_id).get("burnZones", []):
		var mn := DressCtx.v3(z["min"])
		out.append({"id": str(z["id"]), "box": AABB(mn, DressCtx.v3(z["max"]) - mn)})
	return out

static func set_scorched(map_root: Node, zone_id: String, scorched := true) -> void:
	## Draws a burn zone burnt out (black stubble and ash) or grown again. zone_id "" = all of them.
	var root := map_root.get_node_or_null("Dressing")
	if root != null:
		DressBurn.apply(root, zone_id, scorched)

static func bird_perches(map_id: String) -> PackedVector3Array:
	## Where the flocks sit, in the order birds_lift counts them.
	var out := PackedVector3Array()
	for p: Dictionary in dress_data(map_id).get("birdPerches", []):
		out.append(DressCtx.v3(p["pos"]))
	return out

static func birds_lift(map_root: Node, perch: int, from := Vector3.INF) -> void:
	## The flock on that perch takes off, away from `from` when given, and is back after DressLife.RETURN_AFTER seconds.
	## The first call turns off the dressing's own stand-in trigger (a camera coming close), for good.
	var life := _life(map_root)
	if life != null:
		life.lift(perch, from, true)

static func tide_zones(map_root: Node) -> Array[Dictionary]:
	## [{id: String, level: float, box: AABB}]: where the tide stands. Feet inside a box and below `level` are in water.
	var life := _life(map_root)
	if life == null:
		return []
	return life.tide_zones

static func set_tide(map_root: Node, tide_in: bool, seconds := 20.0) -> void:
	## Raises the river and the cellar pool to the tide level over `seconds` (0 = at once), or lets them fall again.
	var life := _life(map_root)
	if life != null:
		life.set_tide(tide_in, seconds)

static func splash(map_root: Node, at: Vector3, size := 1.0) -> void:
	## One splash on the water at `at` (a step, a landing, a shot into the river). Picture only: the sound is the game's.
	var life := _life(map_root)
	if life != null:
		life.splash(at, size)

static func reset_round(map_root: Node) -> void:
	## New round: burnt zones grow back, flocks sit again. The tide is left as the game last set it.
	set_scorched(map_root, "", false)
	var life := _life(map_root)
	if life != null:
		life.settle_all()

static func _life(map_root: Node) -> DressLife:
	var root := map_root.get_node_or_null("Dressing")
	return (root.get_node_or_null("Life") as DressLife) if root != null else null

## Cost table, printed when DRESS_STATS is set: what every kind of dressing puts in the scene if all of it were in
## view at once (triangles, nodes = draw calls before materials split them, and whether it casts shadows).
## With a camera: only what that camera would draw (inside its view and its own distance limit), one line.
static func print_stats(root: Node, cam: Camera3D = null, tag := "") -> void:
	var rows := {}
	var planes: Array[Plane] = cam.get_frustum() if cam != null else ([] as Array[Plane])
	var todo: Array[Node] = [root]
	while not todo.is_empty():
		var n: Node = todo.pop_back()
		for c in n.get_children():
			todo.append(c)
		var mesh: Mesh = null
		var count := 1
		if n is MultiMeshInstance3D:
			var mm := (n as MultiMeshInstance3D).multimesh
			mesh = mm.mesh
			count = mm.instance_count
		elif n is MeshInstance3D:
			mesh = (n as MeshInstance3D).mesh
		if mesh == null:
			continue
		if cam != null:
			var gi := n as GeometryInstance3D
			var box := gi.global_transform * gi.get_aabb()
			var seen := gi.is_visible_in_tree()
			if gi.visibility_range_end > 0.0 and box.get_center().distance_to(cam.global_position) > gi.visibility_range_end + box.size.length() * 0.5:
				seen = false
			if gi.visibility_range_begin > 0.0 and gi.global_position.distance_to(cam.global_position) < gi.visibility_range_begin:
				seen = false
			for pl in planes:
				if pl.is_point_over(box.get_support(-pl.normal)):
					seen = false
			if not seen:
				continue
		var tris := 0
		for s in mesh.get_surface_count():
			var arr: Array = mesh.surface_get_arrays(s)
			var idx: Variant = arr[Mesh.ARRAY_INDEX]
			var n_idx: int = (idx as PackedInt32Array).size() if idx != null else (arr[Mesh.ARRAY_VERTEX] as PackedVector3Array).size()
			tris += n_idx / 3
		var key := str(n.name).rstrip("0123456789-_").rstrip("_")
		while key.length() > 0 and (key[-1] == "_" or key[-1] == "-" or key[-1].is_valid_int()):
			key = key.substr(0, key.length() - 1)
		if not rows.has(key):
			rows[key] = {"tris": 0, "nodes": 0, "inst": 0, "surf": 0, "shadow": false}
		var r: Dictionary = rows[key]
		r["tris"] += tris * count
		r["nodes"] += 1
		r["inst"] += count
		r["surf"] += mesh.get_surface_count()
		if (n as GeometryInstance3D).cast_shadow != GeometryInstance3D.SHADOW_CASTING_SETTING_OFF:
			r["shadow"] = true
	var keys := rows.keys()
	keys.sort_custom(func(a: String, b: String) -> bool: return int(rows[a]["tris"]) > int(rows[b]["tris"]))
	var tt := 0
	var tn := 0
	var ts := 0
	for k: String in keys:
		var r: Dictionary = rows[k]
		if k != "shadowbox":   # shadow-only boxes are never drawn in the view: they count under shadow_tris alone
			tt += int(r["tris"])
			tn += int(r["surf"])
		if bool(r["shadow"]):
			ts += int(r["tris"])
		if cam != null and tag != OS.get_environment("DRESS_STATS"):
			continue
		print("DRESS_STAT %-22s tris=%7d nodes=%4d draws=%4d instances=%6d shadow=%s" % [k, r["tris"], r["nodes"], r["surf"], r["inst"], str(r["shadow"])])
	print("DRESS_%s TOTAL tris=%d draws=%d shadow_tris=%d" % ["VIEW " + tag if cam != null else "STAT", tt, tn, ts])
