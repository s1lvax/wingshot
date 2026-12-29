extends Node3D

# Light test scene: one of everything the game is made of (plaster, tile, wet cobble, metal, foliage, a character
# in shade and against the sky at sniper range, a weapon, a dark room with a door and a hole in its roof,
# a defenders' camp) under the same Atmosphere the maps use.
#   godot --path . res://scenes/LightLab.tscn -- --lab-shots <dir> [--map ribeira|freight|sandgate] [--quality high]

const WORLD := preload("res://shaders/world_pbr.gdshader")

const SHOTS := [
	["lab_01_street", Vector3(0.5, 1.64, 14.0), 0.0, 0.0],
	["lab_02_range_40m", Vector3(0.5, 1.64, 12.0), 0.0, 0.02, 22.0],   # fov 22: what a scope sees
	["lab_03_room_from_door", Vector3(-2.5, 1.64, -1.0), 1.5708, 0.0],
	["lab_04_room_inside", Vector3(-7.5, 1.64, 2.6), 0.9, 0.05],
	["lab_05_wet_toward_sun", Vector3(0.0, 1.64, -24.0), 3.1416, -0.08],
	["lab_06_character_weapon", Vector3(2.2, 1.64, 6.5), -0.45, -0.12],
	["lab_07_materials", Vector3(-1.0, 1.64, -30.0), -0.6, 0.05],
]

func _ready() -> void:
	var map_id := LightShots.arg("--map", "ribeira")
	var q := LightShots.arg("--quality")
	if q != "":
		GameConfig.graphics_quality = q
		GameConfig.render_scale = Atmosphere.preset_render_scale(q)
	_build()
	var data := {
		"id": map_id,
		"bounds": {"min": {"x": -20, "y": -1, "z": -50}, "max": {"x": 20, "y": 14, "z": 20}},
		"bombSites": [{"id": "A", "min": {"x": -14, "y": 0, "z": -4}, "max": {"x": -8, "y": 0, "z": 2}}],
		"buildings": [{"id": "room", "min": {"x": -16, "y": 0, "z": -6}, "max": {"x": -6, "y": 4.4, "z": 4}}],
		"openings": [{"id": "door", "building": "room"}],
		"breaches": [{"id": "hole", "building": "room", "min": {"x": -12.5, "y": 4.0, "z": -2.5}, "max": {"x": -10.5, "y": 4.4, "z": -0.5}}],
		"env": {"backdrop": {"ribeira": "river", "freight": "port", "sandgate": "desert"}.get(map_id, "river")},
		"waterLevel": -0.4,
	}
	Atmosphere.setup(self, data)
	var cam := Camera3D.new()
	cam.fov = GameConfig.base_fov
	cam.near = 0.08
	cam.far = 420.0
	add_child(cam)
	cam.current = true
	cam.position = SHOTS[0][1]
	var out := LightShots.arg("--lab-shots")
	if out != "":
		_shoot(cam, out)

func _shoot(cam: Camera3D, out: String) -> void:
	DirAccess.make_dir_recursive_absolute(out)
	await get_tree().create_timer(3.0).timeout
	for s: Array in SHOTS:
		cam.position = s[1]
		cam.rotation = Vector3(s[3], s[2], 0)
		cam.fov = s[4] if s.size() > 4 else GameConfig.base_fov
		await get_tree().create_timer(2.2).timeout
		await RenderingServer.frame_post_draw
		get_viewport().get_texture().get_image().save_png("%s/%s.png" % [out, s[0]])
	print("LAB_SHOTS_DONE:", out)
	LightShots._quit(get_tree())

func _mat(look: String, tint: Color = Color.WHITE, glaze: float = 0.0) -> ShaderMaterial:
	var m := ShaderMaterial.new()
	m.shader = WORLD
	for part: String in ["albedo", "normal", "orm"]:
		m.set_shader_parameter(part + "_tex", load("res://assets/textures/world/%s_%s.jpg" % [look, part]))
	m.set_shader_parameter("moss_tex", load("res://assets/textures/world/moss_albedo.jpg"))
	m.set_shader_parameter("albedo_tint", tint)
	m.set_shader_parameter("glaze_coat", glaze)
	m.set_shader_parameter("wetness_height", -5.0)
	return m

func _box(mn: Vector3, mx: Vector3, mat: Material) -> MeshInstance3D:
	var mi := MeshInstance3D.new()
	var bm := BoxMesh.new()
	bm.size = mx - mn
	mi.mesh = bm
	mi.material_override = mat
	mi.position = (mn + mx) * 0.5
	add_child(mi)
	return mi

func _model(path: String, pos: Vector3, yaw: float, height: float) -> void:
	if not ResourceLoader.exists(path):
		return
	var inst: Node3D = (load(path) as PackedScene).instantiate()
	add_child(inst)
	var first := true
	var box := AABB()
	for mi: MeshInstance3D in inst.find_children("*", "MeshInstance3D", true, false):
		var b := inst.global_transform.affine_inverse() * mi.global_transform * mi.get_aabb()
		box = b if first else box.merge(b)
		first = false
	var sc := height / maxf(box.size.y, 0.01) if height > 0.0 else 1.0
	inst.scale = Vector3.ONE * sc
	inst.rotation.y = yaw
	inst.position = pos - Vector3(0, box.position.y * sc, 0)

func _build() -> void:
	# wet cobble street
	var ground := ShaderMaterial.new()
	ground.shader = preload("res://shaders/atmo/lab_ground.gdshader")
	for part: String in ["albedo", "normal", "orm"]:
		ground.set_shader_parameter(part + "_tex", load("res://assets/textures/world/cobble_%s.jpg" % part))
	_box(Vector3(-20, -1, -50), Vector3(20, 0, 20), ground)

	var plaster := _mat("plaster", Color(0.86, 0.80, 0.68))
	var plaster_pink := _mat("plaster", Color(0.80, 0.62, 0.56))
	var stone := _mat("granite")
	# tall east wall: throws the street into shade
	_box(Vector3(6, 0, -40), Vector3(7, 12, 12), plaster)
	_box(Vector3(6, 12, -40), Vector3(7.4, 12.4, 12), _mat("rooftile"))
	# far end: tiled facade with a tile roof, and a low wall to stand on against the sky
	_box(Vector3(-6, 0, -46), Vector3(6, 7, -45), _mat("azulejo_run", Color.WHITE, 0.85))
	_box(Vector3(-6.4, 7, -46.4), Vector3(6.4, 7.5, -44.6), _mat("rooftile"))
	_box(Vector3(-5, 0, -29), Vector3(-1, 3.6, -28), stone)
	# the dark room, west of the street: door to the east, hole in the roof
	var x0 := -16.0; var x1 := -6.0; var z0 := -6.0; var z1 := 4.0; var h := 4.0
	_box(Vector3(x0, 0, z0), Vector3(x1, h, z0 + 0.4), plaster_pink)
	_box(Vector3(x0, 0, z1 - 0.4), Vector3(x1, h, z1), plaster_pink)
	_box(Vector3(x0, 0, z0), Vector3(x0 + 0.4, h, z1), plaster_pink)
	_box(Vector3(x1 - 0.4, 0, z0), Vector3(x1, h, -2.0), plaster_pink)
	_box(Vector3(x1 - 0.4, 0, 0.0), Vector3(x1, h, z1), plaster_pink)
	_box(Vector3(x1 - 0.4, 2.3, -2.0), Vector3(x1, h, 0.0), plaster_pink)
	var roof := _mat("concrete")
	_box(Vector3(x0, h, z0), Vector3(-12.5, h + 0.4, z1), roof)
	_box(Vector3(-10.5, h, z0), Vector3(x1, h + 0.4, z1), roof)
	_box(Vector3(-12.5, h, z0), Vector3(-10.5, h + 0.4, -2.5), roof)
	_box(Vector3(-12.5, h, -0.5), Vector3(-10.5, h + 0.4, z1), roof)
	_box(Vector3(x0 + 0.4, 0, z0 + 0.4), Vector3(x1 - 0.4, 0.02, z1 - 0.4), _mat("tilefloor"))
	# metal, rust, wood
	_box(Vector3(-4.5, 0, -8), Vector3(-2.5, 2.4, -3), _mat("rust"))
	_box(Vector3(2.6, 0, 4.4), Vector3(3.8, 0.9, 5.6), _mat("wood"))
	_box(Vector3(-3.2, 0, -31.5), Vector3(-2.2, 1.0, -30.5), _mat("metal"))
	# foliage: a crown above 4 m and ground growth under 0.5 m
	var leaf := StandardMaterial3D.new()
	leaf.albedo_texture = load("res://assets/textures/world/leaves_albedo.jpg")
	leaf.albedo_color = Color(0.75, 0.85, 0.6)
	leaf.roughness = 0.8
	leaf.backlight_enabled = true
	leaf.backlight = Color(0.35, 0.45, 0.12)
	for i in range(5):
		var s := MeshInstance3D.new()
		var sm := SphereMesh.new()
		sm.radius = 1.3 + 0.2 * i
		sm.height = sm.radius * 1.6
		s.mesh = sm
		s.material_override = leaf
		s.position = Vector3(-12.5 + i * 0.9, 5.2 + (i % 2) * 0.7, -36.0 + (i % 3) * 0.8)
		add_child(s)
	_box(Vector3(-11.3, 0, -36.2), Vector3(-10.9, 5.0, -35.8), _mat("bark"))
	_box(Vector3(3.5, 0, -20), Vector3(5.9, 0.35, -12), leaf)

	_model("res://assets/models/props/car.glb", Vector3(3.0, 0, -9.0), 0.4, 1.45)
	# characters: in shade at 22 m and 40 m, in sun at 40 m, against the sky at 40 m, one near the camera
	var veto := "res://assets/models/characters/veto.glb"
	var radar := "res://assets/models/characters/radar.glb"
	_model(veto, Vector3(4.0, 0, -10.0), 0.0, 1.8)
	_model(veto, Vector3(3.5, 0, -28.0), 0.0, 1.8)
	_model(radar, Vector3(-8.0, 0, -28.0), 0.0, 1.8)
	_model(radar, Vector3(-3.0, 3.6, -28.5), 0.0, 1.8)
	_model(veto, Vector3(-10.0, 0.02, 1.5), -1.5708, 1.8)   # in the dark room
	_model(radar, Vector3(4.0, 0, 3.0), 2.4, 1.8)
	_model(WeaponDB.get_model_path("peregrine"), Vector3(3.2, 1.0, 5.0), 1.2, 0.0)
