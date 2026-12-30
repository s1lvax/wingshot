extends Node

signal settings_changed

const SETTINGS_PATH := "user://wingshot_settings.cfg"

var mouse_sensitivity: float = 0.0022
var ads_sensitivity_mult: float = 0.48
var controller_sensitivity: float = 3.2
var controller_ads_mult: float = 0.45
var controller_deadzone: float = 0.14
var controller_invert_y: bool = false
var controller_vibration: bool = true
static var using_controller: bool = false
var base_fov: float = 90.0
var master_volume: float = 0.85
var sfx_volume: float = 0.90
var voice_volume: float = 0.85
var music_volume: float = 0.40
var language: String = "en" # "en" or "pt"
var announcer_dry: bool = false # true: the announcer without the loudspeaker effect
var shrike_finish: String = "carbon" # "carbon", "gilt", "ember"
var graphics_quality: String = "high" # one of Atmosphere.QUALITY_LEVELS: "low", "medium", "high", "ultra"
var render_scale: float = 1.0 # 0.5 .. 1.0, the render-scale slider; below 1 the 3D picture is upscaled (FSR)
var upscaler: String = "off" # "off", "fsr2" (AMD FSR 2.2), "fsr1" (AMD FSR 1.0)
var fsr_sharpness: float = 0.70 # 0.0 (soft) .. 1.0 (sharp)
var fps_limit: int = 0 # 0 = Unlimited, or 60 / 120 / 144 / 165 / 240 / 360
var show_fps: String = "off" # "off", "fps", "full"
var detail_density: float = 1.0 # 0 .. 1, set by the quality level: how much grass, litter and particles to place
var crosshair_color: Color = Color(0.92, 0.98, 0.94, 0.92)
var reticles: Dictionary = {} # rifle id -> "mildot" (default), "cross", "chevron", "post"
var finishes: Dictionary = {} # weapon id -> "carbon" (default), "gilt", "ember"; the Shrike's is shrike_finish
var operator_attack: String = "veto" # who this player is on each side; the interface fills and keeps these (UIPrefs)
var operator_defense: String = "radar"
var reduce_motion: bool = false # no speed streaks, no widening view, no lean
var static_cosmetics: bool = false # true: freeze animated Mythic skins, trails, kills, reticles and pack reveals
var player_name: String = "Operator"
var bot_difficulty: String = "easy" # "easy", "medium", "hard", "elite"

func _ready() -> void:
	# Q: the last thing held. 2: the sidearm. Made here so they exist before saved key bindings are read; rebindable like the rest.
	for key: Array in [["quick_switch", KEY_Q], ["weapon_secondary", KEY_2], ["drop_bomb", KEY_G], ["chat_all", KEY_Y], ["chat_team", KEY_U]]:
		if not InputMap.has_action(key[0]):
			InputMap.add_action(key[0])
			var ev := InputEventKey.new()
			ev.physical_keycode = key[1]
			InputMap.action_add_event(key[0], ev)
	if not InputMap.has_action("team_orders"):
		InputMap.add_action("team_orders")
		var mev := InputEventMouseButton.new()
		mev.button_index = MOUSE_BUTTON_MIDDLE
		InputMap.action_add_event("team_orders", mev)
	if not InputMap.action_get_events("quick_switch").any(func(e: InputEvent) -> bool: return e is InputEventJoypadButton):
		var je := InputEventJoypadButton.new()
		je.button_index = JOY_BUTTON_Y
		InputMap.action_add_event("quick_switch", je)
	load_settings()
	apply_audio_volumes()
	apply_video_settings()

## What the others see of this player: the operator of each side, the finishes earned and put on, the Mythic trail, kill
## effect and banner, the level and the class.
func look() -> Dictionary:
	var worn := {}
	for id: String in WeaponDB.WEAPONS:
		var fin: String = WeaponDB.local_finish(id)
		if fin != "carbon":
			worn[id] = fin
	var out := {"attack": operator_attack, "defense": operator_defense, "finishes": worn}
	var p: Dictionary = MatchManager.profile
	var mythic := MythicCatalog.worn(p)
	if not mythic.is_empty():
		out["mythic"] = mythic
	if p.has("classes"):
		out["level"] = Progression.level_info(p)["level"]
		out["class"] = LoadoutDB.sanitize_class(LoadoutDB.get_active_class(p), p)
	return out

func load_settings() -> void:
	var cfg := ConfigFile.new()
	var found := cfg.load(SETTINGS_PATH) == OK
	if not found or not cfg.has_section_key("video", "quality"):
		# first run: choose a quality level from the graphics card
		graphics_quality = Atmosphere.auto_pick()
		render_scale = Atmosphere.preset_render_scale(graphics_quality)
	detail_density = Atmosphere.preset_density(graphics_quality)
	if not found:
		return
	mouse_sensitivity = cfg.get_value("controls", "sensitivity", mouse_sensitivity)
	ads_sensitivity_mult = cfg.get_value("controls", "ads_mult", ads_sensitivity_mult)
	controller_sensitivity = clampf(float(cfg.get_value("controls", "controller_sens", controller_sensitivity)), 0.5, 10.0)
	controller_ads_mult = clampf(float(cfg.get_value("controls", "controller_ads_mult", controller_ads_mult)), 0.15, 1.0)
	controller_deadzone = clampf(float(cfg.get_value("controls", "controller_deadzone", controller_deadzone)), 0.02, 0.45)
	controller_invert_y = bool(cfg.get_value("controls", "controller_invert_y", controller_invert_y))
	controller_vibration = bool(cfg.get_value("controls", "controller_vibration", controller_vibration))
	base_fov = cfg.get_value("video", "fov", base_fov)
	graphics_quality = cfg.get_value("video", "quality", graphics_quality)
	render_scale = cfg.get_value("video", "render_scale", render_scale)
	if cfg.has_section_key("video", "upscaler"):
		upscaler = str(cfg.get_value("video", "upscaler", upscaler))
	elif graphics_quality == "low" or render_scale < 0.99:
		upscaler = "fsr2"
	fsr_sharpness = clampf(float(cfg.get_value("video", "fsr_sharpness", fsr_sharpness)), 0.0, 1.0)
	fps_limit = int(cfg.get_value("video", "fps_limit", fps_limit))
	show_fps = str(cfg.get_value("hud", "show_fps", show_fps))
	detail_density = Atmosphere.preset_density(graphics_quality)
	master_volume = cfg.get_value("audio", "master", master_volume)
	sfx_volume = cfg.get_value("audio", "sfx", sfx_volume)
	voice_volume = cfg.get_value("audio", "voice", voice_volume)
	music_volume = cfg.get_value("audio", "music", music_volume)
	language = cfg.get_value("game", "language", language)
	announcer_dry = cfg.get_value("audio", "announcer_dry", announcer_dry)
	finishes = cfg.get_value("loadout", "finishes", finishes)
	shrike_finish = cfg.get_value("game", "shrike_finish", shrike_finish)
	player_name = cfg.get_value("game", "player_name", player_name)
	bot_difficulty = cfg.get_value("game", "bot_level", bot_difficulty) # new key: levels saved before the retune start again on easy
	crosshair_color = cfg.get_value("hud", "crosshair_color", crosshair_color)
	apply_video_settings()

func save_settings() -> void:
	var cfg := ConfigFile.new()
	cfg.set_value("controls", "sensitivity", mouse_sensitivity)
	cfg.set_value("controls", "ads_mult", ads_sensitivity_mult)
	cfg.set_value("controls", "controller_sens", controller_sensitivity)
	cfg.set_value("controls", "controller_ads_mult", controller_ads_mult)
	cfg.set_value("controls", "controller_deadzone", controller_deadzone)
	cfg.set_value("controls", "controller_invert_y", controller_invert_y)
	cfg.set_value("controls", "controller_vibration", controller_vibration)
	cfg.set_value("video", "fov", base_fov)
	cfg.set_value("video", "quality", graphics_quality)
	cfg.set_value("video", "render_scale", render_scale)
	cfg.set_value("video", "upscaler", upscaler)
	cfg.set_value("video", "fsr_sharpness", fsr_sharpness)
	cfg.set_value("video", "fps_limit", fps_limit)
	cfg.set_value("hud", "show_fps", show_fps)
	cfg.set_value("audio", "master", master_volume)
	cfg.set_value("audio", "sfx", sfx_volume)
	cfg.set_value("audio", "voice", voice_volume)
	cfg.set_value("audio", "music", music_volume)
	cfg.set_value("game", "language", language)
	cfg.set_value("audio", "announcer_dry", announcer_dry)
	cfg.set_value("loadout", "finishes", finishes)
	cfg.set_value("game", "shrike_finish", shrike_finish)
	cfg.set_value("game", "player_name", player_name)
	cfg.set_value("game", "bot_level", bot_difficulty)
	cfg.set_value("hud", "crosshair_color", crosshair_color)
	cfg.save(SETTINGS_PATH)
	apply_audio_volumes()
	apply_video_settings()
	settings_changed.emit()

func apply_video_settings() -> void:
	if DisplayServer.get_name() != "headless" and not MatchManager.dedicated:
		Engine.max_fps = fps_limit

func apply_audio_volumes() -> void:
	var master_idx := AudioServer.get_bus_index("Master")
	if master_idx >= 0:
		AudioServer.set_bus_volume_db(master_idx, linear_to_db(maxf(0.0001, master_volume)))

static func rumble(weak: float, strong: float, duration: float) -> void:
	if not using_controller or DisplayServer.get_name() == "headless":
		return
	var cfg: Node = Engine.get_main_loop().root.get_node_or_null("GameConfig") if Engine.get_main_loop() is SceneTree else null
	if cfg != null and not bool(cfg.controller_vibration):
		return
	for id: int in Input.get_connected_joypads():
		Input.start_joy_vibration(id, clampf(weak, 0.0, 1.0), clampf(strong, 0.0, 1.0), duration)
