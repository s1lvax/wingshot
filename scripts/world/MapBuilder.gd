class_name MapBuilder
extends Node3D
## Builds a map from its JSON: collision from the gameplay boxes (they are the truth), then the architecture
## around them (scripts/world/arch/*), then hands over to the DRESS and LIGHT workstreams.
## What those two get is described in CONTRACT-map.md: `arch` and the `arch_*` helpers below.

# Parsed gameplay data exposed to MatchManager, Player, and BotAI
var map_id: String = "ribeira"
var map_name: String = "NEXUS // RIBEIRA"
var attack_spawns: Array[Vector3] = []
var defense_spawns: Array[Vector3] = []
var waypoints: Array[Vector3] = []
var bomb_sites: Dictionary = {} # "A" / "B" -> {"center": Vector3, "size": Vector3, "label": String}
var wall_run_boxes: Array[AABB] = []
var bounds_min: Vector3 = Vector3(-55, -3, -65)
var bounds_max: Vector3 = Vector3(55, 25, 65)

## For the dressers: walls, grounds, props, spots, breaches, water_level. See CONTRACT-map.md.
var arch: Dictionary = {}
var build_ms: int = 0
## The architecture standing now is the lighter one of the Low level.
var built_low: bool = false

## Prop models that fill the box they stand in, down to the ground.
const SEATED: Array[String] = ["car", "bus", "tram", "hauler", "container", "crate", "barrier", "barrel", "sandbags", "sacks", "planter",
	"kiosk", "counter", "fountain", "funicular"]

const AftermathTune := preload("res://scripts/world/AftermathTune.gd")
var _water_shader: Shader = preload("res://shaders/river_water.gdshader")
var _world_env: WorldEnvironment
var _sun_light: DirectionalLight3D
var _spatial: ArchSpatial
var _ground: ArchGround
var _surface: ArchSurface

func arch_is_open(p: Vector3) -> bool:
	return _spatial == null or _spatial.is_open(p)

func arch_floor_below(p: Vector3) -> float:
	return _spatial.floor_below(p.x, p.y, p.z) if _spatial != null else -INF

func arch_ceiling_above(p: Vector3) -> float:
	return _spatial.ceil_above(p.x, p.y, p.z) if _spatial != null else INF

func arch_place_at(p: Vector3) -> String:
	return _ground.place_at(p) if _ground != null else ""

## The grain on the surfaces, live: 0 is off (see ArchSurface.set_detail).
func set_surface_detail(amount: float) -> void:
	if _surface != null:
		_surface.set_detail(amount)

## The level was changed to or from Low since the map was built: it has to be built again to follow.
func is_stale() -> bool:
	return built_low != (GameConfig.graphics_quality == "low")

static func _class_script(cls: String) -> Script:
	for c: Dictionary in ProjectSettings.get_global_class_list():
		if str(c["class"]) == cls:
			return load(str(c["path"])) as Script
	return null

func build_map(p_map_id: String) -> void:
	var t0 := Time.get_ticks_msec()
	map_id = p_map_id
	built_low = GameConfig.graphics_quality == "low"
	for ch in get_children():
		remove_child(ch)
		ch.queue_free()
	attack_spawns.clear()
	defense_spawns.clear()
	waypoints.clear()
	bomb_sites.clear()
	wall_run_boxes.clear()
	arch = {}

	var json_path := "res://assets/maps/%s.json" % map_id
	if not FileAccess.file_exists(json_path):
		push_error("Map JSON not found: " + json_path)
		return
	var parsed: Variant = JSON.parse_string(FileAccess.get_file_as_string(json_path))
	if typeof(parsed) != TYPE_DICTIONARY:
		push_error("Invalid map JSON: " + json_path)
		return
	var data: Dictionary = parsed

	map_name = str(data.get("name", map_id.to_upper()))
	if data.has("bounds"):
		var bd: Dictionary = data["bounds"]
		bounds_min = _v3(bd["min"]) - Vector3(5, 1, 5)
		bounds_max = _v3(bd["max"]) + Vector3(5, 17, 5)
	_parse_spawns_and_sites(data)

	var atmosphere := _class_script("Atmosphere")
	var dressing := _class_script("Dressing")
	var dress_consts: Dictionary = dressing.get_script_constant_map() if dressing != null else {}
	var claimed: Array = dress_consts.get("PROPS", [])
	var water_level := float(data.get("waterLevel", -0.26 if map_id == "ribeira" else -1.2))

	_build_architecture(data, claimed, water_level, bool(dress_consts.get("DRAWS_SIGNS", false)))
	if atmosphere == null:
		_setup_environment()
		_build_camp_lights()
		_build_ambient_particles()
		_build_apocalyptic_surroundings(not bool(dress_consts.get("DRAWS_WATER", false)), water_level)
	build_ms = Time.get_ticks_msec() - t0
	print("MAP %s built in %d ms" % [map_id, build_ms])
	if atmosphere != null:
		atmosphere.call("setup", self, data)
	if dressing != null:
		dressing.call("build", self, data)

## Draws the map once from each place that needs something the graphics card has not prepared yet, for behind the loading
## picture. On Low with an empty shader cache, the map on its own, the first look at Aftermath's square took 1.7 s and at
## its overpass 0.5 s; the menu and the loading prepare a good part of that, not all. High and Ultra prepare in the
## background, and would have to begin their bounce light anew.
func draw_ahead() -> void:
	if map_id != "aftermath" or GameConfig.graphics_quality in ["high", "ultra"]: # (no other map has been measured)
		return
	var view := get_viewport()
	var before := view.get_camera_3d()
	var eye := Camera3D.new()
	eye.fov = 90.0
	view.add_child(eye)
	eye.current = true
	for place: Array in AftermathTune.WARM_VIEWS:
		eye.look_at_from_position(place[0], place[1])
		await get_tree().process_frame
	eye.queue_free()
	if is_instance_valid(before):
		before.current = true

## Older maps mark a house as a model squeezed into its box, which drew a cottage inside a block ten times its
## size and left the rest of the collision unseen. Each becomes a building of its own, drawn as the box it is.
func _houses_to_buildings(data: Dictionary) -> void:
	if data.has("buildings"):
		return
	var list: Array = []
	for b: Dictionary in data.get("boxes", []):
		if str(b.get("propModel", "")) != "house":
			continue
		b.erase("propModel")
		b["building"] = b["id"]
		b["look"] = "plaster"
		list.append({"id": b["id"], "min": b["min"], "max": b["max"], "style": "plaster-sand", "roof": "flat"})
	data["buildings"] = list

func _build_architecture(data: Dictionary, claimed: Array, water_level: float, signs_claimed: bool) -> void:
	_houses_to_buildings(data)
	if map_id == "ribeira":
		ArchStories.claim(data)
	var static_body := StaticBody3D.new()
	static_body.name = "MapCollision"
	static_body.collision_layer = 1
	static_body.collision_mask = 0
	add_child(static_body)
	var prop_root := Node3D.new()
	prop_root.name = "Props"
	add_child(prop_root)
	var geo_root := Node3D.new()
	geo_root.name = "Architecture"
	add_child(geo_root)

	_surface = ArchSurface.new()
	_surface.water_level = water_level
	_spatial = ArchSpatial.new()
	var boxes: Array = data.get("boxes", [])
	var solid_of := PackedInt32Array()
	solid_of.resize(boxes.size())
	for i in boxes.size():
		var b: Dictionary = boxes[i]
		var mn := _v3(b.get("min", {}))
		var mx := _v3(b.get("max", {}))
		var sz := mx - mn
		solid_of[i] = -1
		if sz.x <= 0.005 or sz.y <= 0.005 or sz.z <= 0.005:
			continue
		var kind := str(b.get("kind", "wall"))
		var look := str(b.get("look", "concrete"))
		var is_wallrun := bool(b.get("wallrun", false)) or bool(b.get("wallRun", false)) or kind == "wallrun" or str(b.get("id", "")).begins_with("wr_")
		# collision: every box, exactly
		if look != "water":
			var col_shape := CollisionShape3D.new()
			var shape := BoxShape3D.new()
			shape.size = sz
			col_shape.shape = shape
			col_shape.position = (mn + mx) * 0.5
			col_shape.set_meta("look", look)
			col_shape.set_meta("kind", kind)
			col_shape.set_meta("wall_run", is_wallrun)
			static_body.add_child(col_shape)
		if is_wallrun:
			wall_run_boxes.append(AABB(mn, sz))
		var model := str(b.get("propModel", ""))
		if kind == "glass":
			_spatial.add_glass(mn, mx)
		elif look != "water" and (model == "" or model == "rubble"):
			solid_of[i] = _spatial.add(mn, mx)

	var dress_path := "res://assets/maps/%s.dress.json" % map_id
	if FileAccess.file_exists(dress_path):
		var dp: Variant = JSON.parse_string(FileAccess.get_file_as_string(dress_path))
		if dp is Dictionary:
			for pc: Dictionary in dp.get("propColliders", []):
				var mn_a: Array = pc.get("min", [])
				var mx_a: Array = pc.get("max", [])
				if mn_a.size() != 3 or mx_a.size() != 3:
					continue
				var mn_p := Vector3(float(mn_a[0]), float(mn_a[1]), float(mn_a[2]))
				var mx_p := Vector3(float(mx_a[0]), float(mx_a[1]), float(mx_a[2]))
				var sz_p := mx_p - mn_p
				if sz_p.x <= 0.005 or sz_p.y <= 0.005 or sz_p.z <= 0.005:
					continue
				var col_p := CollisionShape3D.new()
				var box_p := BoxShape3D.new()
				box_p.size = sz_p
				col_p.shape = box_p
				col_p.position = (mn_p + mx_p) * 0.5
				col_p.set_meta("look", str(pc.get("look", "metal")))
				col_p.set_meta("kind", "prop_collider")
				col_p.set_meta("wall_run", false)
				static_body.add_child(col_p)

	_surface.detail = Atmosphere.surface_detail()

	var mesher := ArchMesher.new()
	mesher.lean = built_low
	_ground = ArchGround.new(map_id, data, _surface, mesher, _spatial)
	var props := ArchProps.new(_surface)
	var prop_list: Array[Dictionary] = []
	for i in boxes.size():
		var b: Dictionary = boxes[i]
		var model := str(b.get("propModel", ""))
		if model == "" or model == "rubble":
			continue
		var mn := _v3(b["min"])
		var mx := _v3(b["max"])
		var node: Node3D = null
		if not claimed.has(model):
			node = props.spawn(prop_root, model, mn, mx)
			if node != null:
				node.name = "Prop_%s_%s" % [model, str(b.get("id", i))]
		prop_list.append({"id": str(b.get("id", "")), "model": model, "min": mn, "max": mx, "look": str(b.get("look", "")), "color": Color(str(b.get("color", "#888888"))), "node": node})

	# the architecture itself: from the cache when this map and this builder were seen before, else built now
	var cache_path := "user://arch_cache/%s_%s.bin" % [map_id, _cache_key(data)]
	var baked: Dictionary = {}
	if FileAccess.file_exists(cache_path) and not OS.has_environment("ARCH_NO_CACHE"):
		var f := FileAccess.open_compressed(cache_path, FileAccess.READ, FileAccess.COMPRESSION_ZSTD)
		if f != null:
			var v: Variant = f.get_var()
			if typeof(v) == TYPE_DICTIONARY:
				baked = v
	if baked.is_empty():
		var buildings := ArchBuildings.new(data, _surface, mesher, _spatial)
		buildings.ads_max = 6 if map_id == "ribeira" else 0
		var landmarks := ArchLandmarks.new(map_id, data, _surface, mesher, _spatial, buildings)
		var stories: ArchStories = ArchStories.new(data, buildings, mesher, _surface, _spatial) if map_id == "ribeira" else null
		if stories != null:
			stories.reserve()
		var broken := ArchBreach.new(data, _surface, mesher, _spatial)
		buildings.plan()
		if stories != null:
			stories.tag()
		for i in boxes.size():
			var b: Dictionary = boxes[i]
			if str(b.get("kind", "")) == "glass":
				landmarks.glass(b)
				continue
			if solid_of[i] < 0:
				continue
			if map_id == "aftermath":
				# The train and fountain have fitted meshes. Keep the boxes for collision and shadow.
				if b.get("shape", "") in ["train", "fountain"]:
					continue
				if b["kind"] == "wallrun":
					# Concrete behind the painted run markers, including the two exposed broken ends.
					var facade := b.duplicate()
					facade["kind"] = "wall"
					facade.erase("wallrun")
					_ground.box(facade, solid_of[i])
					continue
			var owner_id := buildings.of(b)
			if owner_id != "":
				buildings.box(b, solid_of[i], owner_id)
			else:
				_ground.box(b, solid_of[i])
		buildings.dress()
		mesher.mending = true
		broken.build(buildings.shells)
		mesher.mending = false
		if stories != null:
			stories.build()
		landmarks.build(_ground)
		# props stand on the ground too: what is under and beside them is in their shade
		var solid_min := _spatial.mins.duplicate()
		var solid_max := _spatial.maxs.duplicate()
		for b: Dictionary in boxes:
			if str(b.get("propModel", "")) in SEATED and str(b.get("look", "")) != "water":
				solid_min.append(_v3(b["min"]))
				solid_max.append(_v3(b["max"]))
		var contact := ArchMesher.contact_volume(solid_min, solid_max)
		baked = {"mesh": mesher.dump(), "casters": mesher.casters(), "contact": contact, "panes": landmarks.pane_arrays(), "walls": buildings.walls, "spots": buildings.spots,
			"grounds": _ground.grounds, "breaches": buildings.breaches}
		DirAccess.make_dir_recursive_absolute("user://arch_cache")
		if OS.has_feature("template"): # a player's folder: the caches of earlier versions are of no use any more
			for old in DirAccess.get_files_at("user://arch_cache"):
				if old.begins_with(map_id + "_"):
					DirAccess.remove_absolute("user://arch_cache/" + old)
		var f := FileAccess.open_compressed(cache_path, FileAccess.WRITE, FileAccess.COMPRESSION_ZSTD)
		if f != null:
			f.store_var(baked)
			f.close()
	else:
		mesher.restore(baked["mesh"])
	_surface.contact = ArchMesher.contact_texture(baked.get("contact", {}))
	var tris := mesher.triangles
	var meshes := mesher.commit(geo_root, _surface)
	ArchLandmarks.commit(geo_root, baked["panes"])
	ArchMesher.commit_casters(geo_root, baked.get("casters", {}))
	var walls: Array[Dictionary] = []
	walls.assign(baked["walls"])
	var grounds: Array[Dictionary] = []
	grounds.assign(baked["grounds"])
	var spots: Array[Dictionary] = []
	spots.assign(baked["spots"])
	print("MAP %s: %d triangles in %d meshes, %d walls, %d grounds" % [map_id, tris, meshes, walls.size(), grounds.size()])

	# street plaques and notices from the map, and the lettering of the shop signs
	for d: Dictionary in data.get("decor", []):
		var mn := _v3(d["min"])
		var mx := _v3(d["max"])
		var sz := mx - mn
		var thin_x := sz.x < sz.z
		var c := (mn + mx) * 0.5
		var probe := c + (Vector3(0.2, 0, 0) if thin_x else Vector3(0, 0, 0.2))
		var sgn := 1.0 if _spatial.is_open(probe) else -1.0
		var nrm := Vector3(sgn, 0, 0) if thin_x else Vector3(0, 0, sgn)
		spots.append({"kind": "notice" if str(d.get("look", "")) == "metal" else "plaque", "wall": -1,
			"pos": c + nrm * (minf(sz.x, sz.z) * 0.5), "normal": nrm, "right": Vector3.UP.cross(nrm),
			"size": Vector2(maxf(sz.x, sz.z), sz.y), "text": str(d.get("label", "")), "seed": str(d.get("id", "")).hash()})
	if not signs_claimed:
		_build_signs(spots)
	for sp: Dictionary in spots:
		if str(sp["kind"]) == "ad_ghost":
			# what is left of an advertisement painted on the plaster: paint only, it lies in the wall's own skin
			var path := "res://assets/textures/world/ad_ghost_%s.png" % str(sp["text"])
			if ResourceLoader.exists(path):
				var ad := Decal.new()
				ad.name = "AdGhost%s" % str(sp["text"])
				ad.texture_albedo = load(path)
				var nrm: Vector3 = sp["normal"]
				var sz: Vector2 = sp["size"]
				ad.size = Vector3(sz.x, 0.1, sz.y)
				ad.transform = Transform3D(Basis(Vector3.UP.cross(nrm), nrm, Vector3.DOWN), (sp["pos"] as Vector3) - nrm * 0.02)
				ad.albedo_mix = 0.8
				ad.normal_fade = 0.5
				ad.distance_fade_enabled = true
				ad.distance_fade_begin = 70.0
				ad.distance_fade_length = 15.0
				geo_root.add_child(ad)
		if str(sp["kind"]) == "story_kitchen":
			# daylight from a back window nobody can see: the room is a hole in a solid wall and would be black
			var lamp := OmniLight3D.new()
			lamp.name = "StoryKitchenLight"
			lamp.light_color = Color("#ffe2b0")
			lamp.light_energy = 1.3 # retuned for the light rig's exposure: 0.4 did not show
			lamp.omni_range = 3.2
			lamp.shadow_enabled = false
			lamp.light_specular = 0.0
			lamp.position = (sp["pos"] as Vector3) + Vector3(0, 0.9, 0)
			geo_root.add_child(lamp)
	# Where the water stands when the tide is in (see CONTRACT-map.md). No floor had to move for it: the quay steps
	# and the cellar already lie low enough.
	var tide: Dictionary = {}
	if map_id == "ribeira":
		tide = {"river": -0.02, "pools": [{"id": "adega", "level": -0.85, "min": Vector3(15.7, -1.3, -16.3), "max": Vector3(29.3, -0.85, 5.1)}]}
	arch = {"walls": walls, "grounds": grounds, "props": prop_list, "spots": spots, "tide": tide,
		"breaches": baked["breaches"], "water_level": water_level}

## Changes whenever the map's data or the builder's code does, so a stale cache is never read.
func _cache_key(data: Dictionary) -> String:
	var parts := [JSON.stringify(data).hash(), str(ProjectSettings.get_setting("application/config/version", ""))]
	var dir := DirAccess.open("res://scripts/world/arch")
	if dir != null:
		for f in dir.get_files():
			parts.append(f)
			parts.append(FileAccess.get_modified_time("res://scripts/world/arch/" + f))
	parts.append(FileAccess.get_modified_time("res://scripts/world/MapBuilder.gd"))
	parts.append(FileAccess.get_modified_time("res://scripts/world/AftermathTune.gd"))
	parts.append(built_low)
	return "%x" % str(parts).hash()

func _build_signs(spots: Array[Dictionary]) -> void:
	var root := Node3D.new()
	root.name = "Signs"
	add_child(root)
	var plate_blue := StandardMaterial3D.new()
	plate_blue.albedo_color = Color(0.86, 0.85, 0.79)
	plate_blue.roughness = 0.25
	var plate_metal := StandardMaterial3D.new()
	plate_metal.albedo_color = Color(0.62, 0.58, 0.44)
	plate_metal.roughness = 0.6
	plate_metal.metallic = 0.4
	for s: Dictionary in spots:
		var text := str(s["text"])
		if text == "":
			continue
		var kind := str(s["kind"])
		var nrm: Vector3 = s["normal"]
		var size: Vector2 = s["size"]
		var holder := Node3D.new()
		holder.basis = Basis(s["right"], Vector3.UP, nrm)
		holder.position = (s["pos"] as Vector3) + nrm * (0.05 if kind == "shop" else 0.012)
		root.add_child(holder)
		if kind != "shop":
			var plate := MeshInstance3D.new()
			var pm := BoxMesh.new()
			pm.size = Vector3(size.x, size.y, 0.02)
			plate.mesh = pm
			plate.material_override = plate_metal if kind == "notice" else plate_blue
			holder.add_child(plate)
		var lbl := Label3D.new()
		lbl.text = text
		lbl.font_size = 64
		lbl.outline_size = 0
		lbl.shaded = true
		lbl.double_sided = false
		lbl.alpha_cut = Label3D.ALPHA_CUT_DISCARD
		lbl.pixel_size = minf(size.y * 0.55 / 64.0, (size.x * 0.86) / (maxf(1.0, text.length()) * 40.0))
		lbl.modulate = Color(0.83, 0.78, 0.66) if kind == "shop" else (Color(0.13, 0.12, 0.1) if kind == "notice" else Color(0.12, 0.22, 0.45))
		lbl.position = Vector3(0, 0, 0.014)
		holder.add_child(lbl)

func _setup_environment() -> void:
	_world_env = WorldEnvironment.new()
	var env := Environment.new()
	var sky := Sky.new()
	var sky_mat := ProceduralSkyMaterial.new()

	if map_id == "freight":
		# Overcast moody coastal port
		sky_mat.sky_top_color = Color(0.28, 0.34, 0.40)
		sky_mat.sky_horizon_color = Color(0.58, 0.62, 0.64)
		sky_mat.ground_bottom_color = Color(0.14, 0.16, 0.17)
		sky_mat.ground_horizon_color = Color(0.46, 0.50, 0.52)
		sky_mat.sun_curve = 0.08
	elif map_id == "sandgate":
		# Warm golden late-afternoon desert ruin
		sky_mat.sky_top_color = Color(0.24, 0.40, 0.58)
		sky_mat.sky_horizon_color = Color(0.84, 0.68, 0.48)
		sky_mat.ground_bottom_color = Color(0.28, 0.22, 0.16)
		sky_mat.ground_horizon_color = Color(0.68, 0.56, 0.40)
		sky_mat.sun_curve = 0.05
	else:
		# NEXUS // RIBEIRA: TLOU late-afternoon hazy golden melancholy
		sky_mat.sky_top_color = Color(0.24, 0.34, 0.44)
		sky_mat.sky_horizon_color = Color(0.76, 0.66, 0.52)
		sky_mat.ground_bottom_color = Color(0.15, 0.17, 0.15)
		sky_mat.ground_horizon_color = Color(0.55, 0.52, 0.44)
		sky_mat.sun_angle_max = 18.0
		sky_mat.sun_curve = 0.06

	sky.sky_material = sky_mat
	env.background_mode = Environment.BG_SKY
	env.sky = sky
	env.ambient_light_source = Environment.AMBIENT_SOURCE_SKY
	env.ambient_light_sky_contribution = 0.68
	env.ambient_light_energy = 0.72
	env.tonemap_mode = Environment.TONE_MAPPER_ACES
	env.tonemap_exposure = 1.06
	env.tonemap_white = 6.0

	# Volumetric Fog for golden sun shafts through ruined streets (crisp visibility, warm beams)
	env.volumetric_fog_enabled = true
	env.volumetric_fog_density = 0.0052 if map_id == "ribeira" else 0.0040
	env.volumetric_fog_albedo = Color(0.88, 0.81, 0.70) if map_id != "freight" else Color(0.74, 0.78, 0.80)
	env.volumetric_fog_anisotropy = 0.72
	env.volumetric_fog_length = 85.0
	env.volumetric_fog_detail_spread = 1.8

	# Distance atmospheric fog (subtle depth, never washes out skyline)
	env.fog_enabled = true
	env.fog_mode = Environment.FOG_MODE_EXPONENTIAL
	env.fog_light_color = Color(0.76, 0.68, 0.56) if map_id != "freight" else Color(0.56, 0.62, 0.66)
	env.fog_density = 0.0018
	env.fog_sky_affect = 0.30

	# Real-time Global Illumination & Ambient Occlusion (Forward+ RX 7700/7800 XT)
	var hi := GameConfig.graphics_quality in ["high", "ultra"]
	env.ssao_enabled = true
	env.ssao_radius = 1.4
	env.ssao_intensity = 1.85
	env.ssil_enabled = hi
	env.ssil_radius = 4.5
	env.ssil_intensity = 0.85
	env.sdfgi_enabled = hi
	env.sdfgi_use_occlusion = true
	env.sdfgi_bounce_feedback = 0.55
	env.sdfgi_energy = 0.95
	env.sdfgi_min_cell_size = 0.35

	# Subtle cinematic bloom + color grading
	env.glow_enabled = true
	env.glow_intensity = 0.45
	env.glow_bloom = 0.12
	env.glow_hdr_threshold = 1.15
	env.adjustment_enabled = true
	env.adjustment_contrast = 1.06
	env.adjustment_saturation = 0.94

	_world_env.environment = env
	add_child(_world_env)

	# Low late-afternoon sun casting crisp long shadows across the ruined town
	_sun_light = DirectionalLight3D.new()
	_sun_light.name = "SunLight"
	if map_id == "freight":
		_sun_light.light_color = Color(0.86, 0.91, 0.98)
		_sun_light.light_energy = 1.85
		_sun_light.rotation_degrees = Vector3(-42, 35, 0)
	else:
		_sun_light.light_color = Color(1.0, 0.84, 0.64)
		_sun_light.light_energy = 2.65
		_sun_light.rotation_degrees = Vector3(-24, -48, 0)
	_sun_light.shadow_enabled = true
	_sun_light.shadow_bias = 0.03
	_sun_light.shadow_normal_bias = 1.4
	_sun_light.shadow_blur = 1.6
	_sun_light.directional_shadow_mode = DirectionalLight3D.SHADOW_PARALLEL_4_SPLITS
	_sun_light.directional_shadow_max_distance = 160.0
	_sun_light.light_volumetric_fog_energy = 2.4
	add_child(_sun_light)

func _parse_spawns_and_sites(data: Dictionary) -> void:
	for s: Dictionary in data.get("attackSpawns", []):
		attack_spawns.append(_v3(s))
	for s: Dictionary in data.get("defenseSpawns", []):
		defense_spawns.append(_v3(s))
	for w: Dictionary in data.get("waypoints", []):
		waypoints.append(_v3(w["pos"] if w.has("pos") else w))
	if attack_spawns.is_empty():
		attack_spawns.append(Vector3(0, 0.1, 48))
	if defense_spawns.is_empty():
		defense_spawns.append(Vector3(0, 3.3, -48))
	if waypoints.is_empty():
		waypoints.append_array(attack_spawns)
		waypoints.append_array(defense_spawns)
	for site: Dictionary in data.get("bombSites", []):
		var sid := str(site.get("id", "A"))
		var mn := _v3(site.get("min", {"x": 0, "y": 0, "z": 0}))
		var mx := _v3(site.get("max", {"x": 4, "y": 3, "z": 4}))
		bomb_sites[sid] = {
			"center": (mn + mx) * 0.5,
			"min": mn,
			"max": mx,
			"size": mx - mn,
			"label": str(site.get("label", "SITE " + sid)),
		}

func _get_world_material(look: String, _tint: Color, _wallrun: bool) -> Material:
	return _surface.material(ArchSurface.layer_for_look(look, 1) + "|")

func _build_camp_lights() -> void:
	# Warm tactical camp floodlights at Bomb Sites A & B (the only working lights in the evacuated city!)
	var lights_root := Node3D.new()
	lights_root.name = "SiteCampLights"
	add_child(lights_root)

	var bulb_mat_a := StandardMaterial3D.new()
	bulb_mat_a.albedo_color = Color(0.75, 0.95, 1.0)
	bulb_mat_a.emission_enabled = true
	bulb_mat_a.emission = Color(0.30, 0.85, 0.95)
	bulb_mat_a.emission_energy_multiplier = 4.5

	var bulb_mat_b := StandardMaterial3D.new()
	bulb_mat_b.albedo_color = Color(1.0, 0.86, 0.65)
	bulb_mat_b.emission_enabled = true
	bulb_mat_b.emission = Color(1.0, 0.60, 0.24)
	bulb_mat_b.emission_energy_multiplier = 4.5

	for sid in bomb_sites.keys():
		var site: Dictionary = bomb_sites[sid]
		var c: Vector3 = site["center"]
		var is_a: bool = (sid == "A")

		# Floodlight tripod + glowing worklamp
		var pole := MeshInstance3D.new()
		var pm := CylinderMesh.new()
		pm.top_radius = 0.04; pm.bottom_radius = 0.06; pm.height = 2.6
		pole.mesh = pm
		pole.material_override = _get_world_material("metal", Color("#3a3d3c"), false)
		pole.position = Vector3(c.x + 1.8, site["min"].y + 1.3, c.z)
		lights_root.add_child(pole)

		var lamp := MeshInstance3D.new()
		var lm := BoxMesh.new()
		lm.size = Vector3(0.45, 0.24, 0.16)
		lamp.mesh = lm
		lamp.material_override = bulb_mat_a if is_a else bulb_mat_b
		lamp.position = Vector3(c.x + 1.8, site["min"].y + 2.65, c.z)
		lights_root.add_child(lamp)

		var light := OmniLight3D.new()
		light.position = Vector3(c.x + 1.6, site["min"].y + 2.8, c.z)
		light.light_color = Color(0.82, 0.94, 1.0) if is_a else Color(1.0, 0.72, 0.42)
		light.light_energy = 3.2
		light.omni_range = 16.0
		light.omni_attenuation = 1.4
		light.shadow_enabled = false
		lights_root.add_child(light)

		# Painted floor site marker
		var mark := Label3D.new()
		mark.text = "SITE " + sid
		mark.font_size = 96
		mark.pixel_size = 0.012
		mark.modulate = Color(0.18, 0.84, 0.92, 0.85) if is_a else Color(0.96, 0.50, 0.18, 0.85)
		mark.rotation_degrees = Vector3(-90, 0, 0)
		mark.position = Vector3(c.x, site["min"].y + 0.06, c.z)
		lights_root.add_child(mark)

func _build_apocalyptic_surroundings(with_water: bool, water_level: float) -> void:
	var sur := Node3D.new()
	sur.name = "Surroundings"
	add_child(sur)

	# Flooded river plane extending to the horizon south of the quay (and under Freight port)
	if with_water:
		_build_water(sur, water_level)
	_build_skyline(sur)

func _build_water(sur: Node3D, water_level: float) -> void:
	var water := MeshInstance3D.new()
	var wp := PlaneMesh.new()
	wp.size = Vector2(520, 520)
	water.mesh = wp
	var wm := ShaderMaterial.new()
	wm.shader = _water_shader
	wm.set_shader_parameter("water_normal", _surface.tex("water", "normal"))
	water.material_override = wm
	water.position = Vector3(0, water_level, 160 if map_id == "ribeira" else 0)
	sur.add_child(water)

func _build_skyline(sur: Node3D) -> void:
	# Distant ruined hillside & abandoned city skyline silhouettes so there is never an empty void
	var bg_mat := StandardMaterial3D.new()
	bg_mat.albedo_color = Color(0.28, 0.30, 0.28)
	bg_mat.roughness = 0.94
	var rng := RandomNumberGenerator.new()
	rng.seed = 40420
	for i in range(44):
		var ang := (float(i) / 44.0) * TAU
		var dist := rng.randf_range(95.0, 175.0)
		var b := MeshInstance3D.new()
		var bm := BoxMesh.new()
		var bw := rng.randf_range(12.0, 28.0)
		var bh := rng.randf_range(14.0, 44.0)
		var bd := rng.randf_range(12.0, 26.0)
		bm.size = Vector3(bw, bh, bd)
		b.mesh = bm
		b.material_override = bg_mat
		b.position = Vector3(cos(ang) * dist, bh * 0.5 - 4.0, sin(ang) * dist)
		b.rotation.y = rng.randf_range(0, PI)
		sur.add_child(b)

func _build_ambient_particles() -> void:
	# Floating golden dust motes & windblown seeds catching the late-day sun
	var gp := GPUParticles3D.new()
	gp.name = "DustMotes"
	gp.amount = 260
	gp.lifetime = 8.0
	gp.preprocess = 4.0
	gp.visibility_aabb = AABB(Vector3(-60, -2, -65), Vector3(120, 24, 130))

	var pm := ParticleProcessMaterial.new()
	pm.emission_shape = ParticleProcessMaterial.EMISSION_SHAPE_BOX
	pm.emission_box_extents = Vector3(52, 8, 56)
	pm.direction = Vector3(0.4, -0.15, 0.2)
	pm.spread = 35.0
	pm.initial_velocity_min = 0.35
	pm.initial_velocity_max = 1.15
	pm.gravity = Vector3(0.15, -0.08, 0.05)
	pm.scale_min = 0.03
	pm.scale_max = 0.08
	pm.color = Color(0.95, 0.86, 0.68, 0.42)
	gp.process_material = pm

	var qm := QuadMesh.new()
	qm.size = Vector2(0.09, 0.09)
	var qmat := StandardMaterial3D.new()
	qmat.billboard_mode = BaseMaterial3D.BILLBOARD_ENABLED
	qmat.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
	qmat.albedo_color = Color(1.0, 0.92, 0.74, 0.45)
	qmat.emission_enabled = true
	qmat.emission = Color(1.0, 0.85, 0.58)
	qmat.emission_energy_multiplier = 0.8
	qm.material = qmat
	gp.draw_pass_1 = qm
	gp.position = Vector3(0, 6.0, 0)
	add_child(gp)

func get_spawn_for_team(team: String, index: int) -> Vector3:
	if team == "attack":
		return attack_spawns[index % attack_spawns.size()] + Vector3(0, 0.08, 0)
	elif team == "defense":
		return defense_spawns[index % defense_spawns.size()] + Vector3(0, 0.08, 0)
	return waypoints[index % waypoints.size()] + Vector3(0, 0.08, 0)

func get_farthest_ffa_spawn(enemy_positions: Array[Vector3]) -> Vector3:
	if waypoints.is_empty():
		return Vector3(0, 1.0, 0)
	if enemy_positions.is_empty():
		return waypoints[randi() % waypoints.size()] + Vector3(0, 0.1, 0)
	var best_pt := waypoints[0]
	var best_min_d := -1.0
	for wp in waypoints:
		var min_d := 1e9
		for ep in enemy_positions:
			var d := wp.distance_squared_to(ep)
			if d < min_d:
				min_d = d
		if min_d > best_min_d:
			best_min_d = min_d
			best_pt = wp
	return best_pt + Vector3(0, 0.1, 0)

func _v3(d: Dictionary) -> Vector3:
	return Vector3(float(d.get("x", 0)), float(d.get("y", 0)), float(d.get("z", 0)))
