extends "res://tests/kit.gd"
## The look of the four maps: grain on every surface, shade where things touch, a sun that throws real shadows, and
## none of it on Low. Headless runs do read the shaders here, so a mistake in one fails the run as well.

const MAPS: Array[String] = ["ribeira", "freight", "sandgate", "aftermath"]
const FAMILIES: Array[String] = ["stone", "plaster", "metal", "ceramic"]
const SURFACE := "res://shaders/world_surface.gdshader"

func _uniforms(path: String) -> Array:
	return (load(path) as Shader).get_shader_uniform_list().map(func(u: Dictionary) -> String: return u.name)

func test_shaders_are_read_and_have_their_values() -> void:
	var have := _uniforms(SURFACE)
	for u: String in ["detail", "detail_a", "detail_b", "detail_tile", "detail_gain", "rough_gain", "normal_gain", "shine", "relief",
			"contact", "contact_min", "contact_inv", "albedo_a", "albedo_b", "masks", "has_under"]:
		ok(have.has(u), "world_surface has %s" % u)
	for f in DirAccess.get_files_at("res://shaders/atmo"):
		if f.ends_with(".gdshader"):
			ok((load("res://shaders/atmo/" + f) as Shader).get_mode() >= 0 and not _uniforms("res://shaders/atmo/" + f).is_empty() or f == "birds.gdshader",
				f + " is read")

func test_grain_loads_lossless_and_averages_to_nothing() -> void:
	for fam in FAMILIES:
		var t := ArchSurface.grain(fam)
		if not ok(t != null, fam + " loads"):
			continue
		eq(t.get_size(), Vector2(512, 512), fam + " size")
		var img := t.get_image()
		ok(img.has_mipmaps(), fam + " has mipmaps, or it shimmers far away")
		ok(not img.is_compressed(), fam + " is lossless")
		# the last mipmap is what is seen from far off: flat, no change of polish or height
		img.convert(Image.FORMAT_RGBA8)
		var data := img.get_data()
		var last := data.slice(data.size() - 4)
		for c in 4:
			between(last[c] / 255.0, 0.46, 0.54, "%s channel %d from far away" % [fam, c])

func test_every_layer_has_a_finish() -> void:
	for layer: String in ArchSurface.LAYERS:
		var f := ArchSurface.finish(layer)
		eq(f.size(), 7, layer + " finish")
		ok(f[0] in FAMILIES, layer + " grain")
		if f[2] > 0.0:
			between(f[1], 0.35, 0.75, layer + " metres of grain")
		elif not layer.begins_with("story_"):
			ok(false, layer + " has no grain")
	var rough := func(l: String) -> float: return ArchSurface.finish(l)[3]
	ok(rough.call("azulejo_star") < rough.call("plaster"), "glaze is sharper than chalk")

func test_grain_switches_live_and_is_off_on_low() -> void:
	var sf := ArchSurface.new()
	sf.detail = 1.0
	var m := sf.material("plaster|brick") as ShaderMaterial
	eq(m.get_shader_parameter("detail"), 1.0, "a new material takes the level's")
	sf.set_detail(0.0)
	eq([m.get_shader_parameter("detail"), (sf.material("metal|rust") as ShaderMaterial).get_shader_parameter("detail")], [0.0, 0.0], "off everywhere")
	var last := -1.0
	for q in Atmosphere.QUALITY_LEVELS:
		var amount := float(Atmosphere.QUALITY[q]["surface"])
		ok(amount > last, q + " shows more than the level under it")
		last = amount
	eq(Atmosphere.QUALITY["low"]["surface"], 0.0, "Low has none")
	eq(Atmosphere.QUALITY["low"]["trims"], 0.0, "nor shadows of sills")

func test_shade_where_things_touch() -> void:
	# a floor with a wall on it, the wall's west face at x = 4
	var vol := ArchMesher.contact_volume(PackedVector3Array([Vector3(-8, -1, -8), Vector3(4, 0, -8)]), PackedVector3Array([Vector3(8, 0, 8), Vector3(5, 5, 8)]))
	var size: Vector3i = vol["size"]
	eq((vol["bytes"] as PackedByteArray).size(), size.x * size.y * size.z, "one byte a cell")
	var occ := func(p: Vector3) -> float:
		var at: Vector3 = (p - (vol["min"] as Vector3)) * (vol["inv"] as Vector3)
		return vol["bytes"][int(at.y * size.z) * size.x * size.y + int(at.z * size.y) * size.x + int(at.x * size.x)] / 255.0
	var open_floor: float = occ.call(Vector3(-3, 0.6, 0))
	var foot: float = occ.call(Vector3(3.8, 0.6, 0))
	note("solid round the open floor %.2f, at the foot of the wall %.2f" % [open_floor, foot])
	ok(open_floor < 0.12, "the open floor is not shaded")
	ok(foot > 0.2, "the foot of the wall is")
	ok(ArchMesher.contact_texture(vol)["tex"] is ImageTexture3D and ArchMesher.contact_volume([], []).is_empty(), "a texture, or nothing for an empty map")

func test_sun_and_shade_on_every_map() -> void:
	for id in MAPS:
		var l: Dictionary = Atmosphere.LOOKS[id]
		ok(float(l["sun_energy"]) / float(l["ambient"]) > 2.6, "%s: the sun stands well over the shade" % id)
		between(l["sun_angle"], 0.3, 1.2, id + " crisp edges")
		ok(l.has("bounce"), id + " names its light in the shade")
		# still the cold day of Decree 09
		var sun: Color = l["sun_color"]
		ok(sun.b > sun.r, id + " sun is cold")
	between(Atmosphere.LOOKS["freight"]["sun_energy"], 2.1, 2.4, "Drydock has a sun")

func test_built_maps_on_low_and_ultra() -> void:
	var cfg: Node = tree.root.get_node("GameConfig")
	var was: String = cfg.graphics_quality
	for id in MAPS:
		for q: String in ["ultra", "low"]:
			cfg.graphics_quality = q
			var mb := MapBuilder.new()
			tree.root.add_child(mb)
			mb.build_map(id)
			await tree.process_frame
			await tree.process_frame
			var tag := "%s on %s" % [id, q]
			var air := Atmosphere.current
			var lv: Dictionary = Atmosphere.QUALITY[q]
			ok(air.sun.shadow_enabled and is_equal_approx(air.sun.shadow_bias, lv["bias"]) and is_equal_approx(air.sun.shadow_normal_bias, lv["bias_n"]), tag + ": the shadow stays at the feet")
			between(air.sun.light_specular, 0.85, 0.95, tag + ": highlights")
			var trims := 0
			var surfaces := 0
			for mi: MeshInstance3D in mb.get_node("Architecture").find_children("*", "MeshInstance3D", true, false):
				if mi.has_meta("trim_shadow"):
					trims += 1
					ok(mi.cast_shadow == GeometryInstance3D.SHADOW_CASTING_SETTING_SHADOWS_ONLY and mi.visible and mi.visibility_range_end > 0.0, tag + ": a sill throws a shadow and is not drawn twice")
					continue
				var m := mi.material_override as ShaderMaterial
				if m == null or m.shader.resource_path != SURFACE:
					continue
				surfaces += 1
				eq(m.get_shader_parameter("detail"), lv["surface"], tag + ": grain on " + mi.name)
				ok(m.get_shader_parameter("contact") is ImageTexture3D and (m.get_shader_parameter("contact_inv") as Vector3).x > 0.0, tag + ": contact shade on " + mi.name)
			ok(surfaces > 3, tag + ": surfaces")
			eq(trims > 0, q == "ultra" and id != "freight", tag + ": %d squares of sill shadows (Drydock has no houses)" % trims)
			mb.free()
	cfg.graphics_quality = was
