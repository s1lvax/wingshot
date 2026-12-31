class_name Atmosphere
extends Node3D

# The light and the final image of a map: sky, sun, bounce light, fog, the defenders' camp lights,
# the far world around the playable area, dust, exposure, grade and the quality presets.
#
# Entry point: Atmosphere.setup(map_root, data) once the map's geometry is in the tree.
# It reads only the map data (id, bounds, bombSites, breaches, buildings, openings, waterLevel, env.backdrop),
# never the geometry, so the map can be rebuilt freely.
#
# Quality: GameConfig.graphics_quality, one of GameConfig-independent QUALITY_LEVELS below.
# Changing it and emitting GameConfig.settings_changed re-applies everything live.

const AftermathTune := preload("res://scripts/world/AftermathTune.gd")
const QUALITY_LEVELS: Array[String] = ["low", "medium", "high", "ultra"]

# Brightness convention: a white wall facing the sun gets `sun.energy`, level ground under open sky about 1.
const LOOKS := {
	# Cold Atlantic overcast: a pale slate sun low over the river, silver mist in the valley, shade that stays cold too
	# ("fill" is the colour mixed into the sky's light where the sun does not reach). Lighter and mistier than Aftermath.
	"ribeira": {
		"sun_bearing": 160.0, "sun_elevation": 25.0, "sun_color": Color(0.86, 0.92, 1.0), "sun_energy": 3.4,
		"sun_angle": 0.9, "sun_disc": 0.8, "sun_glow": 0.40,
		"zenith": Color(0.40, 0.47, 0.54), "horizon": Color(0.70, 0.76, 0.80), "haze": Color(0.74, 0.80, 0.84),
		"ground": Color(0.23, 0.26, 0.27), "haze_height": 0.20, "sky_energy": 1.08,
		"cloud_cover": 0.70, "cloud_lit": Color(0.85, 0.89, 0.93), "cloud_dark": Color(0.55, 0.60, 0.65),
		"ridges": 1.0, "ridge_color": Color(0.27, 0.32, 0.35),
		"ambient": 0.86, "bounce": 1.32, "fill": Color(0.76, 0.85, 0.93), "fog_color": Color(0.69, 0.76, 0.81), "fog_density": 0.0036, "fog_sun": 0.15,
		"vol_density": 0.0030, "vol_albedo": Color(0.83, 0.89, 0.94), "vol_sun": 0.28,
		"exposure": 1.32, "white": 6.0, "glow": 0.32,
		"grade": {"contrast": 1.07, "saturation": 0.92, "greens": -0.32, "shadow_tint": Color(0.39, 0.50, 0.59),
			"highlight_tint": Color(0.94, 0.98, 1.0), "tint_amount": 0.33, "vignette": 0.20},
		"dust": Color(0.84, 0.89, 0.94), "birds": 16, "wetness": 0.55,
		"far_ground": Color(0.25, 0.27, 0.26), "far_roof": Color(0.33, 0.235, 0.20), "far_scrub": Color(0.15, 0.18, 0.15),
		# fog off the river: full up to `top` metres (the quay and Rua de Baixo lie at 0, the upper town at 3.2),
		# gone `soft` x 5 above that; `sight` is where a body is lost at eye height (still readable at 60 m);
		# the quarter metre right over the water and the wet stone is thicker again
		"river_fog": {"top": 2.3, "soft": 0.45, "sight": 75.0},
	},
	# Overcast and cold after the fire, ash still in the air. The numbers are with the rest of what makes this map.
	"aftermath": AftermathTune.LOOK,
	# Dead port under a breaking sky: cold, wet, grey, sea mist between the stacks. The overcast has torn open to the
	# south-east and a pale sun rakes down the container alleys: one side of every lane is lit, the other lies in shade.
	"freight": {
		"sun_bearing": 131.0, "sun_elevation": 33.0, "sun_color": Color(0.92, 0.95, 1.0), "sun_energy": 2.3,
		"sun_angle": 1.0, "sun_disc": 0.6, "sun_glow": 0.25,
		"zenith": Color(0.42, 0.47, 0.52), "horizon": Color(0.66, 0.70, 0.73), "haze": Color(0.70, 0.74, 0.76),
		"ground": Color(0.22, 0.24, 0.25), "haze_height": 0.16, "sky_energy": 1.15,
		"cloud_cover": 0.84, "cloud_lit": Color(0.84, 0.86, 0.88), "cloud_dark": Color(0.56, 0.59, 0.62),
		"ridges": 0.35, "ridge_color": Color(0.22, 0.26, 0.28),
		"ambient": 0.80, "bounce": 1.25, "fog_color": Color(0.66, 0.71, 0.74), "fog_density": 0.0050, "fog_sun": 0.15,
		"vol_density": 0.006, "vol_albedo": Color(0.86, 0.90, 0.92), "vol_sun": 0.4,
		"exposure": 1.05, "white": 5.0, "glow": 0.30,
		"grade": {"contrast": 1.10, "saturation": 0.82, "greens": -0.12, "shadow_tint": Color(0.42, 0.52, 0.56),
			"highlight_tint": Color(0.95, 0.98, 1.0), "tint_amount": 0.32, "vignette": 0.24},
		"dust": Color(0.85, 0.90, 0.95), "birds": 22, "wetness": 0.9,
	},
	# Dry fortress under a cold high haze: bleached ash daylight on sandstone, dusty slate distance, hard shadows. No damp here.
	"sandgate": {
		"sun_bearing": 235.0, "sun_elevation": 54.0, "sun_color": Color(0.88, 0.93, 0.98), "sun_energy": 4.3,
		"sun_angle": 0.5, "sun_disc": 5.0, "sun_glow": 0.35,
		"zenith": Color(0.36, 0.43, 0.51), "horizon": Color(0.67, 0.71, 0.74), "haze": Color(0.73, 0.74, 0.73),
		"ground": Color(0.39, 0.37, 0.34), "haze_height": 0.09, "sky_energy": 1.0,
		"cloud_cover": 0.38, "cloud_lit": Color(0.86, 0.88, 0.90), "cloud_dark": Color(0.55, 0.59, 0.64),
		"ridges": 0.6, "ridge_color": Color(0.37, 0.36, 0.35),
		"ambient": 0.72, "bounce": 1.3, "fog_color": Color(0.70, 0.72, 0.73), "fog_density": 0.0018, "fog_sun": 0.2,
		"vol_density": 0.002, "vol_albedo": Color(0.87, 0.88, 0.88), "vol_sun": 0.45,
		"exposure": 0.79, "white": 7.0, "glow": 0.26,
		"grade": {"contrast": 1.10, "saturation": 0.72, "greens": -0.32, "shadow_tint": Color(0.42, 0.50, 0.58),
			"highlight_tint": Color(0.88, 0.95, 1.0), "tint_amount": 0.45, "vignette": 0.18},
		"dust": Color(0.86, 0.87, 0.87), "birds": 5,
		"far_ground": Color(0.50, 0.47, 0.42), "far_roof": Color(0.52, 0.48, 0.42), "far_scrub": Color(0.40, 0.38, 0.33),
	},
}

# What each quality level switches on. Measured numbers: see LIGHT_REPORT.md.
#   low    = laptops with integrated graphics: no fog volumes, no bounce-light pass, two short hard shadow
#            cascades, 67% render scale upscaled with FSR, a third of the grass and dust, one-sample water.
#            Same sun, sky, haze, grade and camp lights: the same game.
#   splits / shadow_dist = sun shadow cascades and how far they reach (each cascade draws its casters again)
#   caster_min  = a dressing or prop mesh shorter than this (m) throws no sun shadow
#   small_range = factor on the distance at which small meshes stop being drawn
#   scale   = default render scale for the level (GameConfig.render_scale is what is used; the slider owns it)
#   bias, bias_n = the sun shadow's offsets: as small as each level's shadow map allows, so feet, sills and posts stay attached
#   thin    = a mesh shorter than this (m) and thinner than 25 cm throws no sun shadow
#   trims   = how far (m) sills, cornices, balconies and posts throw one (ArchMesher.commit_casters), 0 = not at all
#   surface = grain and broken edges on the walls: 0 off, 1 out to 15 m (world_surface.gdshader)
#   density = GameConfig.detail_density: how much grass, litter and particles the other systems should place
const QUALITY := {
	"low": {"surface": 0.0, "gi": "none", "volfog": 0, "ssao": false, "ssil": false, "ssr": false, "shadow_size": 2048, "splits": 1,
		"shadow_dist": 30.0, "caster_min": 3.0, "thin": 3.0, "trims": 0.0, "bias": 0.035, "bias_n": 1.2, "small_range": 0.6, "soft": RenderingServer.SHADOW_QUALITY_HARD, "msaa": Viewport.MSAA_DISABLED,
		"ssaa": Viewport.SCREEN_SPACE_AA_FXAA, "glow": false, "dust": 0, "post": true, "auto_exposure": false,
		"camp_shadows": false, "speed_fx": false, "scale": 0.67, "density": 0.35, "sharpen": 0.0, "water_detail": 0.0, "probes": false},
	"medium": {"surface": 0.7, "gi": "none", "volfog": 64, "ssao": true, "ssil": false, "ssr": false, "shadow_size": 4096, "splits": 2,
		"shadow_dist": 50.0, "caster_min": 1.3, "thin": 1.8, "trims": 22.0, "bias": 0.028, "bias_n": 1.0, "small_range": 0.8, "soft": RenderingServer.SHADOW_QUALITY_SOFT_LOW, "msaa": Viewport.MSAA_2X,
		"ssaa": Viewport.SCREEN_SPACE_AA_DISABLED, "glow": true, "dust": 120, "post": true, "auto_exposure": true,
		"camp_shadows": true, "scale": 1.0, "density": 0.7, "sharpen": 0.3, "water_detail": 1.0, "probes": true},
	"high": {"surface": 1.0, "gi": "sdfgi", "volfog": 64, "ssao": true, "ssil": false, "ssr": false, "shadow_size": 4096, "splits": 2,
		"shadow_dist": 70.0, "caster_min": 0.7, "thin": 1.3, "trims": 30.0, "bias": 0.024, "bias_n": 0.95, "small_range": 1.0, "soft": RenderingServer.SHADOW_QUALITY_SOFT_MEDIUM, "msaa": Viewport.MSAA_2X,
		"ssaa": Viewport.SCREEN_SPACE_AA_SMAA, "glow": true, "dust": 220, "post": true, "auto_exposure": true,
		"camp_shadows": true, "scale": 1.0, "density": 1.0, "sharpen": 0.35, "water_detail": 1.0, "probes": true},
	"ultra": {"surface": 1.4, "gi": "sdfgi", "volfog": 96, "ssao": true, "ssil": true, "ssr": true, "shadow_size": 8192, "splits": 4,
		"shadow_dist": 110.0, "caster_min": 0.45, "thin": 0.9, "trims": 38.0, "bias": 0.022, "bias_n": 0.95, "small_range": 1.4, "soft": RenderingServer.SHADOW_QUALITY_SOFT_HIGH, "msaa": Viewport.MSAA_4X,
		"ssaa": Viewport.SCREEN_SPACE_AA_SMAA, "glow": true, "dust": 320, "post": true, "auto_exposure": true,
		"camp_shadows": true, "scale": 1.0, "density": 1.0, "sharpen": 0.35, "water_detail": 1.0, "probes": true},
}

static var current: Atmosphere
static var _vm_env: Environment
static var _vm_sun: DirectionalLight3D
static var _vm_fill: DirectionalLight3D
static var _vm_lit := 1.0   # 1 the player stands in the sun, 0 in shade
static var _vm_roof := 0.0  # 1 under a roof

## The wind of the round: where it blows TO over the ground (x, z), length = strength (1 is a steady breeze).
## Also the global shader value `ws_wind` (vec3, y = 0), for anything that sways or drifts. Set by set_wind().
static var wind := Vector3(0.9, 0.0, 0.35)
## River fog in the lower streets, 0 none .. 1 fully in. Moves toward `river_fog_target` (see roll_river_fog()).
static var river_fog := 0.0
static var river_fog_target := 0.0
static var _fog_rate := 1.0 / 60.0
## The screen at speed, 0 .. 1 (read only): 0 up to a sprint, 1 at twice that.
static var screen_speed := 0.0

var map_id: String = "ribeira"
var look: Dictionary = {}
var env: Environment
var sun: DirectionalLight3D
var sun_dir: Vector3 = Vector3.UP # unit vector toward the sun
var world_env: WorldEnvironment

var _data: Dictionary = {}
var _map_root: Node3D
var _sky_mat: ShaderMaterial
var _voxel_gi: VoxelGI
var _dust: GPUParticles3D
var _post_rect: ColorRect
var _camp_spots: Array[SpotLight3D] = []
var _attrs: CameraAttributesPractical
var _noise_tex: ImageTexture
var _far_water: ShaderMaterial
var _probes: Node3D
var _density_built := -1.0
var _spills: Node3D

# ---------------------------------------------------------------------------------------------------------------
# Public
# ---------------------------------------------------------------------------------------------------------------

static func setup(map_root: Node3D, data: Dictionary) -> void:
	var old := map_root.get_node_or_null("Atmosphere")
	if old != null:
		map_root.remove_child(old)
		old.queue_free()
	var a := Atmosphere.new()
	a.name = "Atmosphere"
	a._map_root = map_root
	a._data = data
	a.map_id = str(data.get("id", "ribeira"))
	a.look = LOOKS.get(a.map_id, LOOKS["ribeira"])
	current = a
	map_root.add_child(a)

## Cheap environment for the first-person weapon viewport: same tone curve and sky light, no fog, GI or effects.
## The weapon's camera should set `environment = Atmosphere.viewmodel_environment()`.
static func viewmodel_environment() -> Environment:
	if _vm_env == null:
		_vm_env = Environment.new()
		_vm_env.background_mode = Environment.BG_CLEAR_COLOR
		_vm_env.ambient_light_source = Environment.AMBIENT_SOURCE_COLOR
		_vm_env.reflected_light_source = Environment.REFLECTION_SOURCE_SKY
	if current != null and current.env != null:
		var l: Dictionary = current.look
		_vm_env.sky = current.env.sky
		_vm_env.ambient_light_color = (l["horizon"] as Color).lerp(l["zenith"], 0.35)
		_vm_env.ambient_light_energy = float(l["ambient"]) * 1.08
		_vm_env.tonemap_mode = current.env.tonemap_mode
		_vm_env.tonemap_exposure = current.env.tonemap_exposure
		_vm_env.tonemap_white = current.env.tonemap_white
	return _vm_env

## One wind for the round. `bearing_deg` is where it blows to (0 = north, -z; 90 = east, +x), `strength` 0 .. 2.
## Clouds, dust in the air and the fog banks follow it here; grass, seeds, wires and smoke read `Atmosphere.wind`
## or the shader global `ws_wind`. The match calls this at the start of each round, with the same value for everyone.
static func set_wind(bearing_deg: float, strength: float = 1.0) -> void:
	var a := deg_to_rad(bearing_deg)
	wind = Vector3(sin(a), 0.0, -cos(a)) * clampf(strength, 0.0, 2.0)
	RenderingServer.global_shader_parameter_set("ws_wind", wind)
	if current != null:
		current._apply_wind()

## River fog rolls in (or out) over `seconds`. `target` 1 = a body on the quay still readable at 60 m and lost at about 75 m, 0 = none. Only maps whose
## look has "river_fog" show anything. The match calls this at its fixed moment, with the same value for everyone;
## pass seconds = 0 for someone joining late.
static func roll_river_fog(target: float, seconds: float = 60.0) -> void:
	river_fog_target = clampf(target, 0.0, 1.0)
	if seconds <= 0.0:
		river_fog = river_fog_target
	else:
		_fog_rate = 1.0 / seconds

## The two lights of the first-person weapon view. Handed over once; from then on the weapon is lit like the place
## the player stands in: the sun from where the sun is when it reaches them, and only the fill when it does not.
static func viewmodel_lights(key: DirectionalLight3D, fill: DirectionalLight3D) -> void:
	_vm_sun = key
	_vm_fill = fill

func _light_weapon(dt: float) -> void:
	var cam := get_viewport().get_camera_3d()
	if cam == null or not is_instance_valid(_vm_sun) or not is_instance_valid(_vm_fill):
		return
	var space := get_world_3d().direct_space_state
	var eye := cam.global_position
	var to_sun := PhysicsRayQueryParameters3D.create(eye, eye + sun_dir * 150.0, 1)
	var up := PhysicsRayQueryParameters3D.create(eye, eye + Vector3.UP * 14.0, 1)
	_vm_lit = move_toward(_vm_lit, 1.0 if space.intersect_ray(to_sun).is_empty() else 0.0, dt * 5.0)
	_vm_roof = move_toward(_vm_roof, 0.0 if space.intersect_ray(up).is_empty() else 1.0, dt * 3.0)
	# the weapon's camera follows the player's, so the sun comes from where the sun is
	_vm_sun.global_basis = Basis.looking_at(-sun_dir, Vector3.UP)
	_vm_sun.light_color = look["sun_color"]
	_vm_sun.light_energy = lerpf(0.0, float(look["sun_energy"]) * 0.33, _vm_lit)
	var fill: Color = look.get("fill", (look["horizon"] as Color))
	_vm_fill.light_color = (look["zenith"] as Color).lerp(fill, 0.35 + 0.65 * _vm_roof)
	_vm_fill.light_energy = lerpf(0.5, 0.26, _vm_roof)
	if _vm_env != null:
		_vm_env.ambient_light_color = (look["horizon"] as Color).lerp(look["zenith"], 0.35).lerp(fill, _vm_roof)
		_vm_env.ambient_light_energy = float(look["ambient"]) * lerpf(lerpf(0.84, 1.08, _vm_lit), 0.57, _vm_roof)

## True on the OpenGL renderer (old or integrated GPUs): no fog volumes, SDFGI, SSAO, SSR, FSR or auto exposure there.
static func is_compatibility() -> bool:
	return RenderingServer.get_current_rendering_method() == "gl_compatibility"

## First run: choose a level from the graphics card. Integrated or software graphics and the OpenGL renderer get
## "low", a discrete card "high"; anything unknown "medium".
static func auto_pick() -> String:
	if is_compatibility():
		return "low"
	var adapter := RenderingServer.get_video_adapter_name().to_lower()
	for weak: String in ["llvmpipe", "swiftshader", "intel", "uhd", "iris", "vega", "radeon graphics", "adreno", "mali", "apple m1"]:
		if adapter.contains(weak) and not adapter.contains("arc"):
			return "low"
	match RenderingServer.get_video_adapter_type():
		RenderingDevice.DEVICE_TYPE_DISCRETE_GPU:
			return "high"
		RenderingDevice.DEVICE_TYPE_INTEGRATED_GPU, RenderingDevice.DEVICE_TYPE_CPU:
			return "low"
	return "medium"

## Default render scale of a level: what the slider should jump to when the player picks that level.
static func preset_render_scale(level: String) -> float:
	return float((QUALITY.get(level, QUALITY["high"]) as Dictionary)["scale"])

## Grain and relief of the map's surfaces on this level (ArchSurface.set_detail).
static func surface_detail() -> float:
	return float(quality()["surface"])

static func preset_density(level: String) -> float:
	return float((QUALITY.get(level, QUALITY["high"]) as Dictionary)["density"])

static func quality() -> Dictionary:
	var q: Dictionary = QUALITY.get(GameConfig.graphics_quality, QUALITY["high"]).duplicate()
	if is_compatibility():
		for k: String in ["volfog", "dust"]:
			q[k] = 0
		for k: String in ["ssao", "ssil", "ssr", "auto_exposure"]:
			q[k] = false
		q["gi"] = "none"
		q["ssaa"] = Viewport.SCREEN_SPACE_AA_DISABLED
		if int(q["msaa"]) == Viewport.MSAA_DISABLED and GameConfig.graphics_quality != "low":
			q["msaa"] = Viewport.MSAA_2X
		q["soft"] = mini(int(q["soft"]), RenderingServer.SHADOW_QUALITY_SOFT_LOW)
	# bench overrides: -- --light-set gi=voxel,volfog=0
	var args := OS.get_cmdline_user_args()
	var i := args.find("--light-set")
	if i >= 0 and i + 1 < args.size():
		for pair in args[i + 1].split(","):
			var kv := pair.split("=")
			if kv.size() == 2 and q.has(kv[0]):
				var cur: Variant = q[kv[0]]
				if cur is bool:
					q[kv[0]] = kv[1] in ["1", "true"]
				elif cur is int:
					q[kv[0]] = int(kv[1])
				elif cur is float:
					q[kv[0]] = float(kv[1])
				else:
					q[kv[0]] = kv[1]
	return q

# ---------------------------------------------------------------------------------------------------------------
# Build
# ---------------------------------------------------------------------------------------------------------------

func _ready() -> void:
	var b := deg_to_rad(float(look["sun_bearing"]))
	var e := deg_to_rad(float(look["sun_elevation"]))
	sun_dir = Vector3(sin(b) * cos(e), sin(e), -cos(b) * cos(e)).normalized()
	_noise_tex = _make_noise()
	RenderingServer.global_shader_parameter_set("ws_wetness", float(look.get("wetness", 0.0)))
	_build_environment()
	_build_sun()
	_build_far_world()
	_build_camp_lights()
	_build_fog_volumes()
	_build_dust()
	_build_birds()
	_build_post()
	_build_solids()
	_build_fill_lights()
	_build_shafts()
	_build_river_fog()
	_apply_wind()
	RenderingServer.global_shader_parameter_set("ws_wind", wind)
	apply_quality()
	if not GameConfig.settings_changed.is_connected(apply_quality):
		GameConfig.settings_changed.connect(apply_quality)
	viewmodel_environment()

func _exit_tree() -> void:
	if GameConfig.settings_changed.is_connected(apply_quality):
		GameConfig.settings_changed.disconnect(apply_quality)
	if current == self:
		current = null

func _process(_dt: float) -> void:
	_light_weapon(_dt)
	_fog_and_speed(_dt)
	if _dust != null and _dust.emitting:
		var cam := get_viewport().get_camera_3d()
		if cam != null:
			_dust.global_position = cam.global_position + Vector3(0, 1.0, 0)

var _fog_quad: MeshInstance3D
var _speed_fx := true
static var force_speed := -1.0 # shot tool only
var _fog_mat: ShaderMaterial
var _fog_drift := Vector2.ZERO
var _last_eye := Vector3.ZERO
var _cloud_wind := Vector2(0.004, 0.0015)
var _cloud_shift := Vector2.ZERO

func _apply_wind() -> void:
	# clouds: keep them where they are now, then let them go the new way
	var now := float(Time.get_ticks_msec()) / 1000.0
	var w2 := Vector2(wind.x, wind.z)
	var next := (w2.normalized() if w2.length() > 0.01 else Vector2(0.94, 0.34)) * 0.0043 * clampf(w2.length(), 0.3, 2.0)
	_cloud_shift += (_cloud_wind - next) * now
	_cloud_wind = next
	if _sky_mat != null:
		_sky_mat.set_shader_parameter("cloud_wind", _cloud_wind)
		_sky_mat.set_shader_parameter("cloud_shift", _cloud_shift)
	if _dust != null:
		var pm := _dust.process_material as ParticleProcessMaterial
		pm.direction = Vector3(wind.x, -0.1, wind.z)
		pm.gravity = Vector3(wind.x * 0.03, -0.015, wind.z * 0.03)

func _build_river_fog() -> void:
	if not look.has("river_fog"):
		return
	_fog_mat = ShaderMaterial.new()
	_fog_mat.shader = preload("res://shaders/atmo/river_fog.gdshader")
	_fog_mat.render_priority = 100 # last: puddles, decals and smoke lie in the fog too, not on top of it
	_fog_mat.set_shader_parameter("noise_tex", _noise_tex)
	_fog_mat.set_shader_parameter("fog_color", look["fog_color"])
	_fog_mat.set_shader_parameter("sun_color", look["sun_color"])
	_fog_mat.set_shader_parameter("sun_dir", sun_dir)
	var rf: Dictionary = look["river_fog"]
	_fog_mat.set_shader_parameter("top", rf["top"])
	_fog_mat.set_shader_parameter("soft", rf["soft"])
	_fog_mat.set_shader_parameter("thickness", 3.0 / float(rf["sight"]))
	var quad := QuadMesh.new()
	quad.size = Vector2(1, 1)
	_fog_quad = MeshInstance3D.new()
	_fog_quad.name = "RiverFog"
	_fog_quad.mesh = quad
	_fog_quad.material_override = _fog_mat
	_fog_quad.custom_aabb = AABB(Vector3.ONE * -2000.0, Vector3.ONE * 4000.0)
	_fog_quad.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	_fog_quad.visible = false
	add_child(_fog_quad)

func _fog_and_speed(dt: float) -> void:
	if _fog_quad != null:
		river_fog = move_toward(river_fog, river_fog_target, dt * _fog_rate)
		_fog_quad.visible = river_fog > 0.001
		if _fog_quad.visible:
			_fog_drift += Vector2(wind.x, wind.z) * dt * 0.6
			# eased, so it creeps in and then closes
			_fog_mat.set_shader_parameter("amount", smoothstep(0.0, 1.0, river_fog))
			_fog_mat.set_shader_parameter("drift", _fog_drift)
	# the screen at speed: how fast the eye moves over the ground, above a sprint
	var cam := get_viewport().get_camera_3d()
	if cam == null or dt <= 0.0:
		return
	var eye := cam.global_position
	var v := Vector2(eye.x - _last_eye.x, eye.z - _last_eye.z).length() / dt
	_last_eye = eye
	var want := 0.0
	if v < 40.0 and not UIPrefs.reduce_motion and _speed_fx: # a jump of the camera is not speed
		want = smoothstep(MoveSim.SPRINT_SPEED + 0.6, MoveSim.SPRINT_SPEED * 2.0, v)
	if force_speed >= 0.0:
		want = force_speed
	screen_speed = lerpf(screen_speed, want, 1.0 - exp(-6.0 * dt))
	if _post_rect != null:
		(_post_rect.material as ShaderMaterial).set_shader_parameter("speed", screen_speed if screen_speed > 0.01 else 0.0)

func _make_noise() -> ImageTexture:
	var img := Image.create(512, 512, true, Image.FORMAT_RGB8)
	var chans: Array[Image] = []
	for c in range(3):
		var n := FastNoiseLite.new()
		n.seed = 4042 + c * 17
		n.noise_type = FastNoiseLite.TYPE_SIMPLEX_SMOOTH
		n.frequency = 0.008
		n.fractal_type = FastNoiseLite.FRACTAL_FBM
		n.fractal_octaves = 5
		chans.append(n.get_seamless_image(512, 512, false, false, 0.2, true))
	var r := chans[0].get_data()
	var g := chans[1].get_data()
	var bl := chans[2].get_data()
	var out := PackedByteArray()
	out.resize(512 * 512 * 3)
	var px := r.size() / (512 * 512)
	for i in range(512 * 512):
		out[i * 3] = r[i * px]
		out[i * 3 + 1] = g[i * px]
		out[i * 3 + 2] = bl[i * px]
	img = Image.create_from_data(512, 512, false, Image.FORMAT_RGB8, out)
	img.generate_mipmaps()
	return ImageTexture.create_from_image(img)

func _build_environment() -> void:
	env = Environment.new()
	var sky := Sky.new()
	_sky_mat = ShaderMaterial.new()
	_sky_mat.shader = preload("res://shaders/atmo/sky.gdshader")
	for k: String in ["zenith", "horizon", "haze", "ground"]:
		_sky_mat.set_shader_parameter(k + "_color", look[k])
	_sky_mat.set_shader_parameter("haze_height", look["haze_height"])
	_sky_mat.set_shader_parameter("sky_energy", look["sky_energy"])
	_sky_mat.set_shader_parameter("sun_dir", sun_dir)
	_sky_mat.set_shader_parameter("sun_color", look["sun_color"])
	_sky_mat.set_shader_parameter("sun_disc", look["sun_disc"])
	_sky_mat.set_shader_parameter("sun_size", deg_to_rad(float(look["sun_angle"])) * 0.5 + 0.008)
	_sky_mat.set_shader_parameter("sun_glow", look["sun_glow"])
	_sky_mat.set_shader_parameter("cloud_noise", _noise_tex)
	_sky_mat.set_shader_parameter("cloud_cover", look["cloud_cover"])
	_sky_mat.set_shader_parameter("cloud_lit", look["cloud_lit"])
	_sky_mat.set_shader_parameter("cloud_dark", look["cloud_dark"])
	_sky_mat.set_shader_parameter("ridge_amount", look["ridges"])
	_sky_mat.set_shader_parameter("ridge_color", look["ridge_color"])
	sky.sky_material = _sky_mat
	sky.radiance_size = Sky.RADIANCE_SIZE_128
	sky.process_mode = Sky.PROCESS_MODE_INCREMENTAL
	env.background_mode = Environment.BG_SKY
	env.sky = sky
	env.ambient_light_source = Environment.AMBIENT_SOURCE_SKY
	# shade is lit by the sky, which is blue-grey; where a map names a fill colour, half of that light takes it
	env.ambient_light_sky_contribution = 0.5 if look.has("fill") else 1.0
	env.ambient_light_color = look.get("fill", Color.WHITE)
	env.ambient_light_energy = float(look["ambient"])
	env.reflected_light_source = Environment.REFLECTION_SOURCE_SKY

	env.tonemap_mode = Environment.TONE_MAPPER_AGX
	env.tonemap_exposure = float(look["exposure"])
	env.tonemap_white = float(look["white"])

	# Distance haze: depth, never a wall. At 40 m a player keeps about nine tenths of their contrast.
	env.fog_enabled = true
	env.fog_mode = Environment.FOG_MODE_EXPONENTIAL
	env.fog_light_color = look["fog_color"]
	env.fog_light_energy = 1.0
	env.fog_density = float(look["fog_density"])
	env.fog_sun_scatter = float(look["fog_sun"])
	env.fog_aerial_perspective = 0.5
	env.fog_sky_affect = 0.0
	env.fog_height = 14.0
	env.fog_height_density = 0.0

	# Volumetric dust near the eye: shafts through doors, windows and roof holes.
	env.volumetric_fog_density = float(look["vol_density"])
	env.volumetric_fog_albedo = look["vol_albedo"]
	env.volumetric_fog_anisotropy = 0.45
	env.volumetric_fog_length = 56.0
	env.volumetric_fog_detail_spread = 2.0
	env.volumetric_fog_ambient_inject = 0.0
	env.volumetric_fog_gi_inject = 0.25
	env.volumetric_fog_sky_affect = 0.0
	env.volumetric_fog_temporal_reprojection_enabled = true
	env.volumetric_fog_temporal_reprojection_amount = 0.9

	env.ssao_radius = 1.0
	env.ssao_intensity = 2.0
	env.ssao_power = 1.5
	env.ssao_detail = 0.5
	env.ssao_light_affect = 0.2   # a little grounding in direct light too: contact shadow under small things
	env.ssao_ao_channel_affect = 0.45
	env.ssil_radius = 4.0
	env.ssil_intensity = 0.9

	env.sdfgi_use_occlusion = true
	env.sdfgi_read_sky_light = true
	env.sdfgi_bounce_feedback = 0.75
	env.sdfgi_cascades = 4
	env.sdfgi_min_cell_size = 0.3
	env.sdfgi_y_scale = Environment.SDFGI_Y_SCALE_75_PERCENT
	env.sdfgi_energy = float(look.get("bounce", 1.6)) # the sky in the shade, on the levels that have it
	env.sdfgi_normal_bias = 1.1
	env.sdfgi_probe_bias = 1.1

	# Bloom: only what is truly brighter than a sunlit white wall (lamps, sun glints, muzzle flash).
	env.glow_intensity = float(look["glow"])
	env.glow_strength = 0.9
	env.glow_bloom = 0.0
	env.glow_blend_mode = Environment.GLOW_BLEND_MODE_ADDITIVE
	env.glow_hdr_threshold = 3.0
	env.glow_hdr_scale = 1.2
	env.glow_hdr_luminance_cap = 10.0
	env.set_glow_level(0, 0.0)
	env.set_glow_level(1, 0.6)
	env.set_glow_level(2, 1.0)
	env.set_glow_level(3, 0.7)
	env.set_glow_level(4, 0.3)
	env.set_glow_level(5, 0.0)
	env.set_glow_level(6, 0.0)

	env.ssr_max_steps = 64
	env.ssr_fade_in = 0.12
	env.ssr_fade_out = 2.5

	_attrs = CameraAttributesPractical.new()
	_attrs.auto_exposure_scale = 0.4
	_attrs.auto_exposure_speed = 1.2
	_attrs.auto_exposure_min_sensitivity = 80.0
	_attrs.auto_exposure_max_sensitivity = 400.0

	world_env = WorldEnvironment.new()
	world_env.name = "WorldEnvironment"
	world_env.environment = env
	world_env.camera_attributes = _attrs
	add_child(world_env)

func _build_sun() -> void:
	sun = DirectionalLight3D.new()
	sun.name = "SunLight"
	add_child(sun)
	sun.look_at_from_position(Vector3.ZERO, -sun_dir, Vector3.UP)
	sun.light_color = look["sun_color"]
	sun.light_energy = float(look["sun_energy"])
	sun.light_angular_distance = float(look["sun_angle"])
	sun.light_volumetric_fog_energy = float(look["vol_sun"])
	sun.light_specular = 0.9 # wet stone, glaze and bare steel answer to it; old window glass is kept dull by its own material
	sun.light_cull_mask = 1 # the world; the first-person weapon has its own rig
	sun.shadow_caster_mask = 1 # or the weapon view draws the whole weapon into every cascade for a light that never reaches it
	sun.shadow_enabled = true
	sun.shadow_blur = 0.8 # (the bias goes with the level: see QUALITY)
	sun.directional_shadow_blend_splits = true
	sun.directional_shadow_fade_start = 0.85
	sun.directional_shadow_pancake_size = 20.0
	sun.sky_mode = DirectionalLight3D.SKY_MODE_LIGHT_ONLY # the sky shader draws its own disc

# ---------------------------------------------------------------------------------------------------------------
# Quality
# ---------------------------------------------------------------------------------------------------------------

func apply_quality() -> void:
	var q := quality()
	var vp := get_viewport()
	if vp == null:
		return
	vp.msaa_3d = q["msaa"]
	vp.screen_space_aa = q["ssaa"]
	vp.use_taa = false # ghosting on a strafing target at range costs more than it buys
	vp.use_debanding = true
	# Render scale & AMD FSR upscaling: FSR 2.2 (temporal) replaces MSAA/SSAA for crisp edges and high frame rates.
	var scale := clampf(GameConfig.render_scale, 0.5, 1.0)
	vp.scaling_3d_scale = scale
	if not is_compatibility() and GameConfig.upscaler == "fsr2":
		vp.scaling_3d_mode = Viewport.SCALING_3D_MODE_FSR2
		vp.fsr_sharpness = clampf((1.0 - GameConfig.fsr_sharpness) * 2.0, 0.0, 2.0)
		vp.msaa_3d = Viewport.MSAA_DISABLED
		vp.screen_space_aa = Viewport.SCREEN_SPACE_AA_DISABLED
	elif not is_compatibility() and GameConfig.upscaler == "fsr1" and scale < 0.99:
		vp.scaling_3d_mode = Viewport.SCALING_3D_MODE_FSR
		vp.fsr_sharpness = clampf((1.0 - GameConfig.fsr_sharpness) * 2.0, 0.0, 2.0)
	else:
		vp.scaling_3d_mode = Viewport.SCALING_3D_MODE_BILINEAR
		vp.fsr_sharpness = 0.35
	GameConfig.detail_density = float(q["density"])
	# the dressing reads the density when it scatters: a change of level lays it out again
	if _density_built >= 0.0 and not is_equal_approx(_density_built, float(q["density"])) and _map_root.has_node("Dressing"):
		_relay_dressing.call_deferred()
	_density_built = float(q["density"])

	RenderingServer.directional_shadow_atlas_set_size(int(q["shadow_size"]), true)
	RenderingServer.directional_soft_shadow_filter_set_quality(q["soft"])
	RenderingServer.positional_soft_shadow_filter_set_quality(mini(int(q["soft"]), RenderingServer.SHADOW_QUALITY_SOFT_LOW))
	sun.directional_shadow_mode = (DirectionalLight3D.SHADOW_PARALLEL_4_SPLITS if int(q["splits"]) >= 4
		else DirectionalLight3D.SHADOW_PARALLEL_2_SPLITS if int(q["splits"]) >= 2 else DirectionalLight3D.SHADOW_ORTHOGONAL)
	# No occlusion culling: measured in a live match it cost the CPU 0.4 to 1.2 ms a frame and the GPU 0.4 ms, and saved
	# less than that (docs/PERF.md)
	vp.use_occlusion_culling = false
	_tune_casters.call_deferred(float(q["caster_min"]), float(q["small_range"]), float(q["thin"]), float(q["trims"])) # deferred: the dressing is built after us
	sun.directional_shadow_max_distance = float(q["shadow_dist"])
	sun.shadow_bias = float(q["bias"])
	sun.shadow_normal_bias = float(q["bias_n"])
	if _map_root.has_method("set_surface_detail"):
		_map_root.call("set_surface_detail", float(q["surface"]))
	# two cascades: a sharp one to about 11 m, one soft one beyond (a hazy sun's far shadows are soft anyway)
	sun.directional_shadow_split_1 = 0.07 if int(q["splits"]) >= 4 else 0.12
	sun.directional_shadow_split_2 = 0.19
	sun.directional_shadow_split_3 = 0.46
	sun.directional_shadow_blend_splits = GameConfig.graphics_quality != "low"

	var gi: String = q["gi"]
	env.sdfgi_enabled = gi == "sdfgi"
	RenderingServer.gi_set_use_half_resolution(GameConfig.graphics_quality != "ultra")
	RenderingServer.environment_set_sdfgi_ray_count(RenderingServer.ENV_SDFGI_RAY_COUNT_16 if GameConfig.graphics_quality != "ultra"
		else RenderingServer.ENV_SDFGI_RAY_COUNT_32)
	RenderingServer.environment_set_sdfgi_frames_to_converge(RenderingServer.ENV_SDFGI_CONVERGE_IN_20_FRAMES)
	RenderingServer.environment_set_sdfgi_frames_to_update_light(RenderingServer.ENV_SDFGI_UPDATE_LIGHT_IN_4_FRAMES)
	_set_voxel_gi(gi == "voxel")
	# With no bounce light the sky is unoccluded: hold it back a little so rooms are not flat grey.
	env.ambient_light_energy = float(look["ambient"]) * (1.0 if gi != "none" else 0.8)

	var vf := int(q["volfog"])
	env.volumetric_fog_enabled = vf > 0
	if vf > 0:
		RenderingServer.environment_set_volumetric_fog_volume_size(vf, vf)
		RenderingServer.environment_set_volumetric_fog_filter_active(true)

	env.ssao_enabled = q["ssao"]
	RenderingServer.environment_set_ssao_quality(RenderingServer.ENV_SSAO_QUALITY_MEDIUM if GameConfig.graphics_quality != "ultra"
		else RenderingServer.ENV_SSAO_QUALITY_HIGH, true, 0.5, 2, 50.0, 300.0)
	env.ssil_enabled = q["ssil"]
	env.ssr_enabled = q["ssr"]
	env.glow_enabled = q["glow"]
	_attrs.auto_exposure_enabled = q["auto_exposure"]

	if _dust != null:
		_dust.emitting = int(q["dust"]) > 0
		_dust.visible = int(q["dust"]) > 0
		if int(q["dust"]) > 0:
			_dust.amount = int(q["dust"])
	if _post_rect != null:
		_post_rect.visible = q["post"]
		(_post_rect.material as ShaderMaterial).set_shader_parameter("sharpen", q["sharpen"])
	_speed_fx = bool(q.get("speed_fx", true))
	if _fog_mat != null:
		var cheap := GameConfig.graphics_quality == "low"
		_fog_mat.set_shader_parameter("steps", 4 if cheap else 8)
		_fog_mat.set_shader_parameter("billow", 0.0 if cheap else 1.0)
	if _far_water != null:
		_far_water.set_shader_parameter("detail", q["water_detail"])
	if _probes != null:
		_probes.visible = q["probes"]
	if _spills != null:
		_spills.visible = GameConfig.graphics_quality != "low"
	for i in range(_camp_spots.size()):
		_camp_spots[i].shadow_enabled = bool(q["camp_shadows"])

func _relay_dressing() -> void:
	if is_inside_tree() and current == self:
		Dressing.build(_map_root, _data)

## Frame budget, part one: who throws a sun shadow and how far small things are drawn. Every caster is drawn again
## for each cascade, so the buildings cast through one plain mesh of their collision boxes (_build_solids) instead
## of their detailed walls, their sills and balconies near the eye through one more a square (ArchMesher.commit_casters),
## and dressing or props shorter than `caster_min` cast nothing (SSAO grounds them).
## Bodies and weapons are not under the map and are left alone.
func _tune_casters(caster_min: float, small_range: float, thin: float, trims: float) -> void:
	# the market hall and the station keep their own shadows: the bars of their iron roofs are what the light falls through
	var halls: Array[AABB] = []
	for b: Dictionary in _data.get("buildings", []):
		var bid := str(b.get("id", ""))
		if bid.contains("mercado") or bid.contains("estacao"):
			halls.append(AABB(_v3(b.get("min", {})), _v3(b.get("max", {})) - _v3(b.get("min", {}))).grow(2.5))
	for n: Node in _map_root.find_children("*", "MeshInstance3D", true, false):
		var mi := n as MeshInstance3D
		if is_ancestor_of(mi):
			continue
		if mi.has_meta("trim_shadow"):
			mi.visible = trims > 0.0
			mi.visibility_range_end = trims
			continue
		if not mi.has_meta("ws_cast"):
			mi.set_meta("ws_cast", mi.cast_shadow)
			mi.set_meta("ws_range", mi.visibility_range_end)
		var cast: int = mi.get_meta("ws_cast")
		var size := (mi.global_transform.basis * mi.get_aabb().size).abs()
		var longest := maxf(size.x, maxf(size.y, size.z))
		if cast == GeometryInstance3D.SHADOW_CASTING_SETTING_ON:
			var arch := str(mi.get_parent().name) == "Architecture"
			for h: AABB in halls:
				arch = arch and not h.encloses(mi.global_transform * mi.get_aabb())
			var small := longest < caster_min or (longest < thin and minf(size.x, minf(size.y, size.z)) < 0.25)
			mi.cast_shadow = (GeometryInstance3D.SHADOW_CASTING_SETTING_OFF if arch or small
				else GeometryInstance3D.SHADOW_CASTING_SETTING_ON)
		# small things stop being drawn where haze and distance have already taken them
		if float(mi.get_meta("ws_range")) <= 0.0 and longest < 2.5:
			mi.visibility_range_end = (38.0 if longest < 1.0 else 65.0) * small_range
			mi.visibility_range_end_margin = 4.0

## Frame budget, part two. The map is streets between solid blocks, and its collision boxes say where the solid
## matter is: one shadow-only mesh made of them casts the sun shadow of all the architecture at 12 triangles a box.
func _build_solids() -> void:
	var st := SurfaceTool.new()
	st.begin(Mesh.PRIMITIVE_TRIANGLES)
	var box := BoxMesh.new()
	for b: Dictionary in _data.get("boxes", []):
		if str(b.get("propModel", "")) != "" or str(b.get("kind", "")) == "glass" or str(b.get("look", "")) == "water":
			continue
		if str(b.get("shape", "")) == "palm" or str(b.get("id", "")) == "well":
			continue  # round things in a square box: the dressing casts their shadow (DressYard.shade)
		var mn := _v3(b.get("min", {}))
		var size := _v3(b.get("max", {})) - mn
		if minf(size.x, minf(size.y, size.z)) <= 0.01:
			continue
		var c := mn + size * 0.5
		box.size = size
		st.append_from(box, 0, Transform3D(Basis.IDENTITY, c))
	var proxy := MeshInstance3D.new()
	proxy.name = "ShadowProxy"
	proxy.mesh = st.commit()
	proxy.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_SHADOWS_ONLY
	proxy.gi_mode = GeometryInstance3D.GI_MODE_DISABLED
	add_child(proxy)
	print("Atmosphere: shadow mesh of %d triangles" % [proxy.mesh.get_faces().size() / 3])

func _set_voxel_gi(on: bool) -> void:
	if not on:
		if _voxel_gi != null:
			_voxel_gi.queue_free()
			_voxel_gi = null
		return
	if _voxel_gi != null:
		return
	var b := _bounds()
	_voxel_gi = VoxelGI.new()
	_voxel_gi.name = "VoxelGI"
	_voxel_gi.subdiv = VoxelGI.SUBDIV_256
	_voxel_gi.size = b.size + Vector3(8, 6, 8)
	_voxel_gi.position = b.get_center()
	add_child(_voxel_gi)
	_bake_voxels.call_deferred()

func _bake_voxels() -> void:
	await get_tree().process_frame
	await get_tree().process_frame
	if _voxel_gi == null:
		return
	var t := Time.get_ticks_msec()
	_voxel_gi.bake(_map_root)
	if _voxel_gi.data != null:
		_voxel_gi.data.energy = 1.0
		_voxel_gi.data.propagation = 0.75
		_voxel_gi.data.use_two_bounces = true
		_voxel_gi.data.interior = false
	print("Atmosphere: VoxelGI baked in %d ms" % (Time.get_ticks_msec() - t))

# ---------------------------------------------------------------------------------------------------------------
# Data helpers
# ---------------------------------------------------------------------------------------------------------------

func _v3(d: Variant) -> Vector3:
	if d is Dictionary:
		return Vector3(float(d.get("x", 0)), float(d.get("y", 0)), float(d.get("z", 0)))
	return Vector3.ZERO

func _bounds() -> AABB:
	var b: Dictionary = _data.get("bounds", {})
	var mn := _v3(b.get("min", {"x": -50, "y": -2, "z": -60}))
	var mx := _v3(b.get("max", {"x": 50, "y": 10, "z": 60}))
	return AABB(mn, mx - mn)

# ---------------------------------------------------------------------------------------------------------------
# Camp lights: the only artificial light in the city
# ---------------------------------------------------------------------------------------------------------------

func _build_camp_lights() -> void:
	var root := Node3D.new()
	root.name = "CampLights"
	add_child(root)
	var metal := StandardMaterial3D.new()
	metal.albedo_color = Color(0.16, 0.17, 0.16)
	metal.metallic = 0.7
	metal.roughness = 0.55
	_spills = Node3D.new()
	root.add_child(_spills)
	var body := StaticBody3D.new()
	body.collision_layer = 1
	body.collision_mask = 0
	root.add_child(body)

	var idx := 0
	for site: Dictionary in _data.get("bombSites", []):
		if map_id == "aftermath" and not str(site["id"]) in AftermathTune.WORK_LAMP_SITES:
			idx += 1
			continue
		var mn := _v3(site.get("min", {}))
		var mx := _v3(site.get("max", {}))
		var c := (mn + mx) * 0.5
		c.y = mn.y
		# Site A: old halogen work lamps, warm. Site B: a colder battery flood. Told apart at a glance from far off.
		var warm := idx % 2 == 0
		var col := Color(1.0, 0.74, 0.46) if warm else Color(0.80, 0.92, 1.0)
		if map_id == "aftermath":
			col = AftermathTune.WORK_LAMP
		var corners := [Vector3(mn.x + 0.5, mn.y, mn.z + 0.5), Vector3(mx.x - 0.5, mn.y, mx.z - 0.5)]
		for ci in range(corners.size()):
			var p: Vector3 = corners[ci]
			var head_pos := p + Vector3(0, 2.35, 0)
			var aim := c + Vector3(0, 0.6, 0)
			_camp_tripod(root, body, p, head_pos, aim, col, metal)
			var spot := SpotLight3D.new()
			root.add_child(spot)
			spot.look_at_from_position(head_pos + (aim - head_pos).normalized() * 0.15, aim, Vector3.UP)
			spot.light_color = col
			spot.light_energy = AftermathTune.WORK_LAMP_ENERGY if map_id == "aftermath" else 17.0
			spot.light_indirect_energy = 1.4
			spot.light_volumetric_fog_energy = 0.8
			spot.spot_range = 17.0
			spot.spot_angle = 52.0
			spot.spot_angle_attenuation = 0.7
			spot.spot_attenuation = 1.1
			spot.light_size = 0.08
			spot.light_specular = 0.5
			spot.light_cull_mask = 1
			spot.shadow_caster_mask = 1
			spot.shadow_enabled = ci == 0
			spot.shadow_bias = 0.03
			spot.shadow_normal_bias = 0.8
			spot.distance_fade_enabled = true
			spot.distance_fade_begin = 60.0
			spot.distance_fade_shadow = 45.0
			spot.distance_fade_length = 12.0
			if ci == 0:
				_camp_spots.append(spot)
			# spill around the lamp itself so the tripod and the ground under it are lit
			var spill := OmniLight3D.new()
			spill.position = head_pos + Vector3(0, 0.1, 0)
			spill.light_color = col
			spill.light_energy = AftermathTune.WORK_LAMP_SPILL if map_id == "aftermath" else 2.0
			spill.omni_range = 5.0
			spill.omni_attenuation = 1.6
			spill.light_cull_mask = 1
			spill.shadow_enabled = false
			spill.distance_fade_enabled = true
			spill.distance_fade_begin = 50.0
			_spills.add_child(spill)
		idx += 1
	# all the stands as one mesh per material: they are thin, so they throw no shadow either
	var merged := {}
	for n: Node in root.find_children("*", "MeshInstance3D", true, false):
		var mi := n as MeshInstance3D
		if not merged.has(mi.material_override):
			merged[mi.material_override] = SurfaceTool.new()
			(merged[mi.material_override] as SurfaceTool).begin(Mesh.PRIMITIVE_TRIANGLES)
		(merged[mi.material_override] as SurfaceTool).append_from(mi.mesh, 0, mi.global_transform)
		mi.queue_free()
	for mat: Material in merged:
		var mi := MeshInstance3D.new()
		mi.mesh = (merged[mat] as SurfaceTool).commit()
		mi.material_override = mat
		mi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
		root.add_child(mi)

func _camp_tripod(root: Node3D, body: StaticBody3D, p: Vector3, head_pos: Vector3, aim: Vector3, col: Color, metal: Material) -> void:
	var t := Node3D.new()
	t.position = p
	root.add_child(t)
	var mast := MeshInstance3D.new()
	var cm := CylinderMesh.new()
	cm.top_radius = 0.022
	cm.bottom_radius = 0.03
	cm.height = 2.3
	cm.radial_segments = 8
	mast.mesh = cm
	mast.material_override = metal
	mast.position = Vector3(0, 1.15, 0)
	t.add_child(mast)
	for i in range(3):
		var leg := MeshInstance3D.new()
		var lm := CylinderMesh.new()
		lm.top_radius = 0.016
		lm.bottom_radius = 0.016
		lm.height = 1.05
		lm.radial_segments = 6
		leg.mesh = lm
		leg.material_override = metal
		var a := TAU * float(i) / 3.0 + 0.4
		leg.position = Vector3(cos(a) * 0.3, 0.42, sin(a) * 0.3)
		leg.rotation = Vector3(sin(a) * -0.62, 0, cos(a) * 0.62)
		t.add_child(leg)
	# twin lamp heads on a crossbar
	var bar := MeshInstance3D.new()
	var bm := BoxMesh.new()
	bm.size = Vector3(0.7, 0.03, 0.03)
	bar.mesh = bm
	bar.material_override = metal
	t.add_child(bar)
	bar.look_at_from_position(head_pos, Vector3(aim.x, head_pos.y - 1.4, aim.z), Vector3.UP)
	var glass := StandardMaterial3D.new()
	glass.albedo_color = Color(0.1, 0.1, 0.1)
	glass.emission_enabled = true
	glass.emission = col
	glass.emission_energy_multiplier = AftermathTune.WORK_LAMP_LENS if map_id == "aftermath" else 9.0
	for sx: float in [-0.2, 0.2]:
		var housing := MeshInstance3D.new()
		var hm := BoxMesh.new()
		hm.size = Vector3(0.26, 0.19, 0.11)
		housing.mesh = hm
		housing.material_override = metal
		housing.position = Vector3(sx, 0.02, 0)
		bar.add_child(housing)
		var lens := MeshInstance3D.new()
		var qm := QuadMesh.new()
		qm.size = Vector2(0.22, 0.15)
		lens.mesh = qm
		lens.material_override = glass
		lens.position = Vector3(0, 0, -0.057)
		lens.rotation.y = PI
		lens.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
		housing.add_child(lens)
	var cs := CollisionShape3D.new()
	var shape := CylinderShape3D.new()
	shape.radius = 0.1
	shape.height = 2.4
	cs.shape = shape
	cs.position = p + Vector3(0, 1.2, 0)
	cs.set_meta("look", "metal")
	cs.set_meta("kind", "prop")
	body.add_child(cs)

# ---------------------------------------------------------------------------------------------------------------
# Dust in the air where light falls into buildings
# ---------------------------------------------------------------------------------------------------------------

func _build_fog_volumes() -> void:
	var root := Node3D.new()
	root.name = "DustVolumes"
	add_child(root)
	_probes = Node3D.new()
	_probes.name = "RoomLight"
	add_child(_probes)
	var fog_ok := not is_compatibility() # no fog volumes on the OpenGL renderer
	var fm: FogMaterial = FogMaterial.new() if fog_ok else null
	var hall: FogMaterial = FogMaterial.new() if fog_ok else null
	if fog_ok:
		fm.density = float(look["vol_density"]) * 0.6
		fm.albedo = look["vol_albedo"]
		fm.edge_fade = 0.5
		hall.density = float(look["vol_density"]) * 6.0
		hall.albedo = look["vol_albedo"]
		hall.edge_fade = 0.5
	# every building you can walk into (one that has an opening or a breach) holds a little more dust
	var enterable := {}
	for o: Dictionary in _data.get("openings", []):
		enterable[str(o.get("building", ""))] = true
	for o: Dictionary in _data.get("breaches", []):
		enterable[str(o.get("building", ""))] = true
	for b: Dictionary in _data.get("buildings", []):
		if not enterable.has(str(b.get("id", "-"))):
			continue
		var mn := _v3(b.get("min", {}))
		var mx := _v3(b.get("max", {}))
		if fog_ok:
			var fv := FogVolume.new()
			fv.shape = RenderingServer.FOG_VOLUME_SHAPE_BOX
			fv.size = (mx - mn) - Vector3(0.6, 0.3, 0.6)
			fv.position = (mn + mx) * 0.5
			fv.material = fm
			# the market hall and the station stand under open iron roofs: the sun comes down through them in bars
			var bid := str(b.get("id", ""))
			if bid.contains("mercado") or bid.contains("estacao"):
				fv.material = hall
			root.add_child(fv)
		# The room's own light: a floor of soft warm bounce so nobody in there is a black shape on black,
		# and reflections of the room instead of the open sky on its wet floor.
		var probe := ReflectionProbe.new()
		# inside faces only: the box stops short of the outer wall and roof skin, and reaches under the floor
		probe.size = (mx - mn) + Vector3(-0.4, 0.6, -0.4)
		probe.position = (mn + mx) * 0.5 + Vector3(0, -0.5, 0)
		probe.origin_offset = Vector3(0, -probe.size.y * 0.5 + 2.4, 0)
		probe.interior = true
		probe.box_projection = true
		probe.ambient_mode = ReflectionProbe.AMBIENT_COLOR
		probe.ambient_color = look.get("fill", (look["sun_color"] as Color).lerp(look["horizon"], 0.6))
		probe.ambient_color_energy = float(look["ambient"]) * INTERIOR_FLOOR
		probe.update_mode = ReflectionProbe.UPDATE_ONCE
		probe.cull_mask = 1
		probe.reflection_mask = 1
		probe.max_distance = 60.0
		probe.blend_distance = 0.25
		probe.enable_shadows = false
		_probes.add_child(probe)
	if not fog_ok:
		return
	# and a thick column under each hole in a roof or floor, where the shaft comes down
	var shaft := FogMaterial.new()
	shaft.density = float(look["vol_density"]) * 5.0
	shaft.albedo = look["vol_albedo"]
	shaft.edge_fade = 0.8
	for o: Dictionary in _data.get("breaches", []):
		var mn := _v3(o.get("min", {}))
		var mx := _v3(o.get("max", {}))
		var fv := FogVolume.new()
		fv.shape = RenderingServer.FOG_VOLUME_SHAPE_BOX
		var drop := minf(mn.y - _bounds().position.y, 9.0)
		fv.size = Vector3(mx.x - mn.x + 3.0, drop, mx.z - mn.z + 3.0)
		# the shaft leans away from the sun
		var lean := -Vector3(sun_dir.x, 0, sun_dir.z) / maxf(sun_dir.y, 0.2) * drop * 0.5
		fv.position = Vector3((mn.x + mx.x) * 0.5, mn.y - drop * 0.5, (mn.z + mx.z) * 0.5) + lean
		fv.material = shaft
		root.add_child(fv)

## Covered passages no daylight reaches: named places of the map that get a row of soft warm lights with no shadow
## and no highlight, as if the day came in round the corner. Enough to tell a body from the wall at the far end.
const FILL_PLACES := {"adega": 1.0, "arcada": 0.7, "viela": 0.6, "arco": 0.7, "beco_do_eletrico": 0.5, "a_garage": 0.75}
## The same for covered places no map names, or where one row is not enough: Drydock's two spawn sheds, black inside
## against the open yard, and the west end of Aftermath's garage.
const FILL_SPOTS := {"freight": [[Vector3(-4.5, 2.4, 30.5), 0.7], [Vector3(4.5, 2.4, 30.5), 0.7], [Vector3(-4.5, 2.4, -30.5), 0.7], [Vector3(4.5, 2.4, -30.5), 0.7]],
	"aftermath": [[Vector3(-5, 2.3, -28.5), 0.8], [Vector3(4, 2.3, -29.5), 0.8]]}

func _build_fill_lights() -> void:
	var root := Node3D.new()
	root.name = "FillLights"
	add_child(root)
	for p: Dictionary in _data.get("places", []):
		var id := str(p.get("id", ""))
		if not FILL_PLACES.has(id):
			continue
		var mn := _v3(p.get("min", {}))
		var mx := _v3(p.get("max", {}))
		var along_x := mx.x - mn.x > mx.z - mn.z
		var length := maxf(mx.x - mn.x, mx.z - mn.z)
		var n := maxi(1, roundi(length / 7.0))
		for i in n:
			var t := (float(i) + 0.5) / float(n)
			_fill_light(root, Vector3(lerpf(mn.x, mx.x, t) if along_x else (mn.x + mx.x) * 0.5,
				mn.y + minf((mx.y - mn.y) * 0.75, 2.3), (mn.z + mx.z) * 0.5 if along_x else lerpf(mn.z, mx.z, t)), float(FILL_PLACES[id]))
	for spot: Array in FILL_SPOTS.get(map_id, []):
		_fill_light(root, spot[0], spot[1])

func _fill_light(root: Node3D, at: Vector3, energy: float) -> void:
	var lamp := OmniLight3D.new()
	lamp.position = at
	lamp.light_color = look.get("fill", Color(0.80, 0.87, 0.94) if map_id == "freight" else Color(1.0, 0.88, 0.72))
	lamp.light_energy = energy
	lamp.omni_range = 8.5
	lamp.omni_attenuation = 0.8
	lamp.light_specular = 0.0
	lamp.light_cull_mask = 1
	lamp.shadow_enabled = false
	lamp.light_volumetric_fog_energy = 0.0
	lamp.distance_fade_enabled = true
	lamp.distance_fade_begin = 55.0
	root.add_child(lamp)

## Bars of sunlight in the dusty air of the halls with open iron roofs (market, station): slanted sheets of light
## from the roof line down along the sun's direction, one mesh a hall. The fog volumes alone cannot draw them, their
## grid is too coarse for the bars of a roof. Drawn on every level; they cost one draw call.
func _build_shafts() -> void:
	if sun_dir.y < 0.1 or float(look.get("vol_sun", 0.0)) <= 0.0:
		return
	var mat := ShaderMaterial.new()
	mat.shader = preload("res://shaders/atmo/shaft.gdshader")
	mat.set_shader_parameter("noise_tex", _noise_tex)
	mat.set_shader_parameter("tint", (look["sun_color"] as Color) * 1.6)
	mat.set_shader_parameter("strength", 0.05)
	var rng := RandomNumberGenerator.new()
	rng.seed = 7
	var down := -sun_dir
	for b: Dictionary in _data.get("buildings", []):
		var bid := str(b.get("id", ""))
		if not (bid.contains("mercado") or bid.contains("estacao")) or str(b.get("roof", "")) != "none":
			continue
		var mn := _v3(b.get("min", {}))
		var mx := _v3(b.get("max", {}))
		var st := SurfaceTool.new()
		st.begin(Mesh.PRIMITIVE_TRIANGLES)
		# rows start along the roof, from the wall the sun comes over; each row is broken into a few bars
		var step_dir := -1.0 if sun_dir.z > 0.0 else 1.0
		var z := (mx.z if sun_dir.z > 0.0 else mn.z) + step_dir * 0.4
		while z > mn.z + 5.0 and z < mx.z - 0.2 if sun_dir.z > 0.0 else z < mx.z - 5.0 and z > mn.z + 0.2:
			var reach := (mx.y - mn.y) / sun_dir.y
			if absf(down.z) > 0.01:
				reach = minf(reach, ((mn.z if down.z < 0.0 else mx.z) - z) / down.z)
			var x := mn.x + rng.randf_range(0.5, 3.0)
			while x < mx.x - 2.0:
				var w := minf(rng.randf_range(1.2, 3.6), mx.x - 1.0 - x)
				var top_a := Vector3(x, mx.y, z)
				var top_b := Vector3(x + w, mx.y, z)
				var corners := [top_a, top_b, top_b + down * reach, top_a + down * reach]
				var uvs := [Vector2(0, 0), Vector2(1, 0), Vector2(1, 1), Vector2(0, 1)]
				for k: int in [0, 1, 2, 0, 2, 3]:
					st.set_uv(uvs[k])
					st.set_uv2(Vector2(x + w * (uvs[k] as Vector2).x, 0.0))
					st.add_vertex(corners[k])
				x += w + rng.randf_range(1.0, 4.0)
			z += step_dir * rng.randf_range(1.8, 3.2)
		var mi := MeshInstance3D.new()
		mi.name = "SunShafts"
		mi.mesh = st.commit()
		mi.material_override = mat
		mi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
		mi.gi_mode = GeometryInstance3D.GI_MODE_DISABLED
		add_child(mi)

func _build_dust() -> void:
	_dust = GPUParticles3D.new()
	_dust.name = "DustMotes"
	_dust.amount = 220
	_dust.lifetime = 9.0
	_dust.preprocess = 9.0
	_dust.local_coords = false
	_dust.visibility_aabb = AABB(Vector3(-16, -8, -16), Vector3(32, 16, 32))
	_dust.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	var pm := ParticleProcessMaterial.new()
	pm.emission_shape = ParticleProcessMaterial.EMISSION_SHAPE_BOX
	pm.emission_box_extents = Vector3(11, 3.2, 11)
	pm.direction = Vector3(0.6, -0.1, 0.3)
	pm.spread = 60.0
	pm.initial_velocity_min = 0.05
	pm.initial_velocity_max = 0.28
	pm.gravity = Vector3(0.02, -0.015, 0.01)
	pm.turbulence_enabled = true
	pm.turbulence_noise_strength = 0.25
	pm.turbulence_noise_scale = 3.0
	pm.scale_min = 0.6
	pm.scale_max = 1.6
	var fade := Gradient.new()
	fade.set_color(0, Color(1, 1, 1, 0))
	fade.add_point(0.15, Color(1, 1, 1, 1))
	fade.add_point(0.8, Color(1, 1, 1, 1))
	fade.set_color(fade.get_point_count() - 1, Color(1, 1, 1, 0))
	var ramp := GradientTexture1D.new()
	ramp.gradient = fade
	pm.color_ramp = ramp
	pm.color = look["dust"]
	_dust.process_material = pm
	var qm := QuadMesh.new()
	qm.size = Vector2(0.022, 0.022)
	var mat := ShaderMaterial.new()
	mat.shader = preload("res://shaders/atmo/dust.gdshader")
	qm.material = mat
	_dust.draw_pass_1 = qm
	add_child(_dust)

func _build_birds() -> void:
	var n := int(look.get("birds", 0))
	if n <= 0:
		return
	# one bird: two thin wing triangles, 1.2 m across
	var st := SurfaceTool.new()
	st.begin(Mesh.PRIMITIVE_TRIANGLES)
	for v: Vector3 in [Vector3(0, 0, 0.18), Vector3(-0.6, 0, -0.05), Vector3(0, 0, -0.12),
			Vector3(0, 0, 0.18), Vector3(0, 0, -0.12), Vector3(0.6, 0, -0.05)]:
		st.add_vertex(v)
	var mm := MultiMesh.new()
	mm.transform_format = MultiMesh.TRANSFORM_3D
	mm.use_custom_data = true
	mm.mesh = st.commit()
	mm.instance_count = n
	var rng := RandomNumberGenerator.new()
	rng.seed = 77
	var b := _bounds()
	var south := Vector3(b.get_center().x, 0, b.end.z)
	for i in range(n):
		var flock := i % 3
		var centre := south + Vector3(-120.0 + flock * 130.0, 0, 90.0 + flock * 40.0)
		mm.set_instance_transform(i, Transform3D(Basis(), centre))
		mm.set_instance_custom_data(i, Color(rng.randf_range(18, 60), rng.randf_range(38, 75), rng.randf(), rng.randf_range(0.12, 0.26)))
	var mi := MultiMeshInstance3D.new()
	mi.name = "Birds"
	mi.multimesh = mm
	var mat := ShaderMaterial.new()
	mat.shader = preload("res://shaders/atmo/birds.gdshader")
	mi.material_override = mat
	mi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	mi.custom_aabb = AABB(Vector3(-500, 0, -500), Vector3(1000, 120, 1000))
	add_child(mi)

func _build_post() -> void:
	var layer := CanvasLayer.new()
	layer.name = "PostProcess"
	layer.layer = 2 # above the world and the weapon (1), below the interface (5)
	add_child(layer)
	_post_rect = ColorRect.new()
	_post_rect.set_anchors_preset(Control.PRESET_FULL_RECT)
	_post_rect.mouse_filter = Control.MOUSE_FILTER_IGNORE
	var mat := ShaderMaterial.new()
	mat.shader = preload("res://shaders/atmo/post.gdshader")
	var g: Dictionary = look["grade"]
	for k: String in g.keys():
		mat.set_shader_parameter(k, g[k])
	_post_rect.material = mat
	layer.add_child(_post_rect)

# ---------------------------------------------------------------------------------------------------------------
# The far world: valley, hills, the dead city, the river. One mesh, one material, no shadows.
# ---------------------------------------------------------------------------------------------------------------

const FAR_RADIUS := 330.0
## Light in a closed room as a share of open shade outside. 0.4 keeps a dark-clad player readable at 40 m.
const INTERIOR_FLOOR := 0.49

var _hn: FastNoiseLite

func _far_height(backdrop: String, x: float, z: float, b: AABB) -> float:
	# distance outside the playable box
	var dx := maxf(maxf(b.position.x - x, x - b.end.x), 0.0)
	var dz := maxf(maxf(b.position.z - z, z - b.end.z), 0.0)
	var d := Vector2(dx, dz).length()
	var n := _hn.get_noise_2d(x, z) * 0.5 + 0.5
	var n2 := _hn.get_noise_2d(x * 3.1 + 40.0, z * 3.1) * 0.5 + 0.5
	match backdrop:
		"river":
			if map_id == "aftermath" and x > b.end.x:
				# The retaining wall has gone. Continue the ravine beyond the playable edge.
				return -21.0 + smoothstep(6.0, 148.0, d) * (45.0 + n * 68.0)
			var south := z - b.end.z
			if south > -1.0:
				# the river, then the far bank climbing to the dead city
				var bank := smoothstep(170.0, 250.0, south)
				return lerpf(-5.0, 18.0 + n * 46.0 + n2 * 8.0, bank * bank)
			# our own bank: the town climbs the hill behind the map
			var rise := smoothstep(4.0, 240.0, d)
			return -3.0 + rise * (32.0 + n * 62.0) + n2 * 5.0 * rise
		"port":
			# open water, a breakwater and a low far shore
			var shore := smoothstep(200.0, 300.0, d) * (6.0 + n * 16.0)
			var pier := 2.0 if (absf(z - b.position.z + 60.0) < 9.0 and d > 20.0) else -6.0
			return maxf(pier, -6.0 + shore)
		_:
			# desert: dunes rolling up into rock
			var rise := smoothstep(6.0, 260.0, d)
			return -1.0 + rise * (8.0 + n * 44.0) + sin(x * 0.045 + n * 5.0) * 3.0 * rise + n2 * 3.0 * rise
	return 0.0

func _build_far_world() -> void:
	var backdrop := str((_data.get("env", {}) as Dictionary).get("backdrop", "river"))
	var b := _bounds()
	var c := b.get_center()
	_hn = FastNoiseLite.new()
	_hn.seed = 9101
	_hn.frequency = 0.006
	_hn.fractal_octaves = 3

	var root := Node3D.new()
	root.name = "FarWorld"
	add_child(root)

	var ground_col := AftermathTune.FAR_GROUND if map_id == "aftermath" else Color(0.30, 0.30, 0.22)
	var palette := [Color(0.72, 0.68, 0.60), Color(0.66, 0.56, 0.46), Color(0.60, 0.62, 0.58), Color(0.74, 0.70, 0.56),
		Color(0.56, 0.50, 0.46), Color(0.68, 0.60, 0.52)]
	var roof := AftermathTune.FAR_ROOF if map_id == "aftermath" else Color(0.42, 0.24, 0.17)
	if backdrop == "desert":
		ground_col = Color(0.62, 0.50, 0.34)
		palette = [Color(0.74, 0.64, 0.48), Color(0.68, 0.58, 0.44), Color(0.78, 0.70, 0.56)]
		roof = Color(0.62, 0.52, 0.38)
	elif backdrop == "port":
		ground_col = Color(0.28, 0.29, 0.28)
		palette = [Color(0.46, 0.30, 0.22), Color(0.26, 0.36, 0.42), Color(0.50, 0.48, 0.44), Color(0.34, 0.40, 0.30)]
		roof = Color(0.30, 0.31, 0.32)
	ground_col = look.get("far_ground", ground_col)
	roof = look.get("far_roof", roof)

	var st := SurfaceTool.new()
	st.begin(Mesh.PRIMITIVE_TRIANGLES)

	# --- terrain: a ring from just outside the playable box to FAR_RADIUS
	var na := 144
	var nr := 22
	var hx := b.size.x * 0.5 + 3.0
	var hz := b.size.z * 0.5 + 3.0
	var grid: Array[Vector3] = []
	for j in range(nr + 1):
		var t := pow(float(j) / float(nr), 1.7)
		for i in range(na):
			var a := TAU * float(i) / float(na)
			var ca := cos(a)
			var sa := sin(a)
			var r_in := minf(hx / maxf(absf(ca), 0.0001), hz / maxf(absf(sa), 0.0001))
			var r := lerpf(r_in, FAR_RADIUS, t)
			var x := c.x + ca * r
			var z := c.z + sa * r
			grid.append(Vector3(x, _far_height(backdrop, x, z, b), z))
	st.set_uv2(Vector2(0, 0))
	st.set_color(ground_col)
	for j in range(nr):
		for i in range(na):
			var i2 := (i + 1) % na
			var p00 := grid[j * na + i]
			var p01 := grid[j * na + i2]
			var p10 := grid[(j + 1) * na + i]
			var p11 := grid[(j + 1) * na + i2]
			for tri: Array in [[p00, p01, p10], [p01, p11, p10]]:
				var ta: Vector3 = tri[0]
				var tb: Vector3 = tri[1]
				var tc: Vector3 = tri[2]
				var nrm: Vector3 = (tc - ta).cross(tb - ta).normalized()
				if nrm.y < 0.0:
					nrm = -nrm
					tri = [ta, tc, tb]
				for v: Vector3 in tri:
					st.set_normal(nrm)
					st.add_vertex(v)

	# --- the dead city
	var rng := RandomNumberGenerator.new()
	rng.seed = 40420 + map_id.hash() % 1000
	var want := 620 if backdrop == "river" else (110 if backdrop == "desert" else 180)
	var placed := 0
	var tries := 0
	while placed < want and tries < want * 8:
		tries += 1
		var a := rng.randf() * TAU
		var r_in := minf(hx / maxf(absf(cos(a)), 0.0001), hz / maxf(absf(sin(a)), 0.0001))
		var r := lerpf(r_in + 38.0, FAR_RADIUS - 12.0, pow(rng.randf(), 0.8)) # nothing close enough to be read as a real building
		var x := c.x + cos(a) * r
		var z := c.z + sin(a) * r
		var h0 := _far_height(backdrop, x, z, b)
		if h0 < -0.5 and backdrop != "desert":
			continue # water
		var district := _hn.get_noise_2d(x * 2.0 + 300.0, z * 2.0) * 0.5 + 0.5
		if district < (0.36 if backdrop == "river" else 0.5):
			continue
		var far_bank := backdrop == "river" and z - b.end.z > 150.0
		var w := rng.randf_range(8.0, 20.0)
		var dpt := rng.randf_range(8.0, 18.0)
		var h := rng.randf_range(7.0, 17.0)
		if far_bank and rng.randf() < 0.3:
			h = rng.randf_range(26.0, 64.0) # towers of the dead city
			w = rng.randf_range(12.0, 22.0)
			dpt = rng.randf_range(12.0, 22.0)
		elif backdrop == "port":
			h = rng.randf_range(5.0, 13.0) * (1.0 + float(rng.randi() % 3) * 0.5)
		elif backdrop == "desert":
			h = rng.randf_range(4.0, 10.0)
		var yaw := snappedf(rng.randf() * PI, PI * 0.125) + _hn.get_noise_2d(x, z)
		var tint: Color = palette[rng.randi() % palette.size()]
		tint = tint.darkened(rng.randf_range(0.0, 0.3))
		var gable := h < 18.0 and backdrop == "river" and rng.randf() < 0.75
		var ruined := rng.randf() < 0.18
		_far_box(st, Vector3(x, h0 - 3.0, z), Vector3(w, h + 3.0, dpt), yaw, tint, 1.0, gable, ruined, rng)
		placed += 1

	if backdrop == "river":
		# a broken road bridge over the river, east of town: the landmark on the water
		var bx := c.x + 150.0
		var z0 := b.end.z - 20.0
		var grey := Color(0.46, 0.45, 0.42)
		for k in range(8):
			var pz := z0 + 14.0 + k * 30.0
			_far_box(st, Vector3(bx, -6.0, pz), Vector3(5.0, 21.0, 4.0), 0.0, grey, 0.5, false, false, rng)
			if k == 3 or k == 4:
				continue # the fallen spans
			_far_box(st, Vector3(bx, 14.6, pz + 15.0), Vector3(11.0, 1.8, 31.0), 0.0, grey, 0.5, false, false, rng)
		_far_box(st, Vector3(bx + 2.0, 6.0, z0 + 122.0), Vector3(11.0, 1.8, 24.0), 0.0, grey, 0.5, false, true, rng)
	elif backdrop == "port":
		# gantry cranes on the far quay
		var steel := Color(0.40, 0.25, 0.18)
		for k in range(5):
			var cx := c.x - 180.0 + k * 90.0
			var cz := b.position.z - 150.0
			for sx: float in [-9.0, 9.0]:
				_far_box(st, Vector3(cx + sx, 1.0, cz), Vector3(2.0, 44.0, 2.0), 0.0, steel, 0.5, false, false, rng)
			_far_box(st, Vector3(cx, 43.0, cz + 14.0), Vector3(22.0, 3.0, 64.0), 0.0, steel, 0.5, false, false, rng)
			_far_box(st, Vector3(cx, 46.0, cz), Vector3(6.0, 12.0, 6.0), 0.0, steel, 0.5, false, false, rng)

	var mi := MeshInstance3D.new()
	mi.name = "FarCity"
	mi.mesh = st.commit()
	var mat := ShaderMaterial.new()
	mat.shader = preload("res://shaders/atmo/far_world.gdshader")
	mat.set_shader_parameter("noise_tex", _noise_tex)
	mat.set_shader_parameter("roof_color", roof)
	mat.set_shader_parameter("scrub_color", AftermathTune.FAR_SCRUB if map_id == "aftermath" else
		look.get("far_scrub", Color(0.15, 0.21, 0.10) if backdrop != "desert" else Color(0.50, 0.42, 0.28)))
	mi.material_override = mat
	mi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	mi.gi_mode = GeometryInstance3D.GI_MODE_DISABLED
	root.add_child(mi)

	if backdrop != "desert":
		var water := MeshInstance3D.new()
		water.name = "FarWater"
		# a frame around the map, not a sheet under it: the sheet showed as a floor in the cellar, which lies lower
		var hole := b.grow(-4.0)
		var far := FAR_RADIUS * 1.1
		var wst := SurfaceTool.new()
		wst.begin(Mesh.PRIMITIVE_TRIANGLES)
		wst.set_normal(Vector3.UP)
		for r: Rect2 in [Rect2(-far, -far, far * 2.0, far + hole.position.z - c.z), Rect2(-far, hole.end.z - c.z, far * 2.0, far - (hole.end.z - c.z)),
				Rect2(-far, hole.position.z - c.z, far + hole.position.x - c.x, hole.size.z), Rect2(hole.end.x - c.x, hole.position.z - c.z, far - (hole.end.x - c.x), hole.size.z)]:
			for k: Vector2 in [Vector2(0, 0), Vector2(1, 0), Vector2(1, 1), Vector2(0, 0), Vector2(1, 1), Vector2(0, 1)]:
				wst.add_vertex(Vector3(r.position.x + r.size.x * k.x, 0.0, r.position.y + r.size.y * k.y))
		water.mesh = wst.commit()
		var wm := ShaderMaterial.new()
		wm.shader = preload("res://shaders/atmo/far_water.gdshader")
		wm.set_shader_parameter("water_normal", load("res://assets/textures/world/water_normal.jpg"))
		wm.set_shader_parameter("deep_color", Color(0.07, 0.10, 0.08) if backdrop == "river" else Color(0.05, 0.08, 0.09))
		water.material_override = wm
		_far_water = wm
		var level := float(_data.get("waterLevel", -0.12 if backdrop == "river" else -1.1))
		water.position = Vector3(c.x, level - 0.14, c.z)
		water.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
		water.gi_mode = GeometryInstance3D.GI_MODE_DISABLED
		root.add_child(water)

## One far building: an upright box (centre of base at `base`), optional gable roof, optionally with a bite out of the top.
func _far_box(st: SurfaceTool, base: Vector3, size: Vector3, yaw: float, tint: Color, kind: float, gable: bool, ruined: bool, rng: RandomNumberGenerator) -> void:
	var bx := Basis(Vector3.UP, yaw)
	var hw := size.x * 0.5
	var hd := size.z * 0.5
	var h := size.y
	var tilt := Basis()
	if ruined:
		tilt = Basis(Vector3(1, 0, 0), rng.randf_range(-0.05, 0.05)) * Basis(Vector3(0, 0, 1), rng.randf_range(-0.05, 0.05))
		h *= rng.randf_range(0.55, 0.85)
	bx = bx * tilt
	var corners := [Vector3(-hw, 0, -hd), Vector3(hw, 0, -hd), Vector3(hw, 0, hd), Vector3(-hw, 0, hd)]
	st.set_color(tint)
	# walls
	for i in range(4):
		var p0: Vector3 = corners[i]
		var p1: Vector3 = corners[(i + 1) % 4]
		var nrm: Vector3 = bx * Vector3(p1.z - p0.z, 0, p0.x - p1.x).normalized()
		var q := [p0, p1, p1 + Vector3(0, h, 0), p0 + Vector3(0, h, 0)]
		for idx: int in [0, 1, 2, 0, 2, 3]:
			var v: Vector3 = q[idx]
			st.set_normal(nrm)
			st.set_uv2(Vector2(kind, v.y))
			st.add_vertex(base + bx * v)
	# roof
	var top := Vector3(0, h, 0)
	if gable:
		var rh := minf(hw, hd) * 0.55
		var along_x := hw >= hd
		var r0 := top + (Vector3(-hw, rh, 0) if along_x else Vector3(0, rh, -hd))
		var r1 := top + (Vector3(hw, rh, 0) if along_x else Vector3(0, rh, hd))
		var c0: Vector3 = corners[0] + top
		var c1: Vector3 = corners[1] + top
		var c2: Vector3 = corners[2] + top
		var c3: Vector3 = corners[3] + top
		var faces: Array = []
		if along_x:
			faces = [[c0, r0, r1, c1], [c2, r1, r0, c3]]
			_far_tri(st, bx, base, [c3, r0, c0], kind, true)
			_far_tri(st, bx, base, [c1, r1, c2], kind, true)
		else:
			faces = [[c1, r0, r1, c2], [c3, r1, r0, c0]]
			_far_tri(st, bx, base, [c0, r0, c1], kind, true)
			_far_tri(st, bx, base, [c2, r1, c3], kind, true)
		for f: Array in faces:
			_far_tri(st, bx, base, [f[0], f[1], f[2]], kind, false)
			_far_tri(st, bx, base, [f[0], f[2], f[3]], kind, false)
	else:
		var q := [corners[0] + top, corners[1] + top, corners[2] + top, corners[3] + top]
		_far_tri(st, bx, base, [q[0], q[2], q[1]], kind, false)
		_far_tri(st, bx, base, [q[0], q[3], q[2]], kind, false)

func _far_tri(st: SurfaceTool, bx: Basis, base: Vector3, tri: Array, kind: float, wall: bool) -> void:
	var a: Vector3 = tri[0]
	var b: Vector3 = tri[1]
	var c: Vector3 = tri[2]
	var nrm: Vector3 = (c - a).cross(b - a).normalized()
	var out := (a + b + c) / 3.0
	if (not wall and nrm.y < 0.0) or (wall and nrm.dot(Vector3(out.x, 0, out.z)) < 0.0):
		nrm = -nrm
		var tmp := b
		b = c
		c = tmp
	for v: Vector3 in [a, b, c]:
		st.set_normal(bx * nrm)
		st.set_uv2(Vector2(kind, v.y))
		st.add_vertex(base + bx * v)
