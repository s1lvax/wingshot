class_name UIPrefs
extends RefCounted
## What the interface remembers that GameConfig has no field for yet: operator picks, key bindings,
## saved servers. Kept in its own file so nothing else has to change.

const PATH := "user://wingshot_ui.cfg"
const BINDABLE := [
	["move_forward", "Move forward"], ["move_back", "Move back"], ["move_left", "Move left"], ["move_right", "Move right"],
	["jump", "Jump / thrust"], ["sprint", "Sprint"], ["crouch", "Crouch / slide"],
	["fire", "Fire"], ["ads", "Scope"], ["reload", "Reload"], ["inspect", "Inspect weapon"],
	["weapon_primary", "Rifle"], ["weapon_secondary", "Sidearm"], ["weapon_melee", "Knife"], ["quick_switch", "Last weapon"],
	[UI.MOLLY_ACTION, "Molly"], ["grenade_flash", "Flashbang"], ["grenade_smoke", "Smoke grenade"],
	["streak_use", "Use streak"], ["interact", "Plant / defuse"], ["drop_bomb", "Drop bomb"], ["buy_menu", "Buy menu"], ["scoreboard", "Scoreboard"], ["team_orders", "Team orders"],
]

const LEGACY_OPERATORS := {"attack": {"diesel": "veto", "nitro": "vertigo"}, "defense": {"eclipse": "radar", "auditor": "tundra"}}

static var operators := {"attack": "veto", "defense": "radar"}

static func normalize_operator(side: String, op_id: String) -> String:
	if op_id in UI.OPERATORS.get(side, []):
		return op_id
	return str((LEGACY_OPERATORS.get(side, {}) as Dictionary).get(op_id, ""))
static var video := {} # "full": bool, "vsync": int, only once the player has chosen
static var crosshair := "dot" # dot, ticks, off
static var reticles := {} # rifle id -> "mildot" | "cross" | "chevron" | "post", or a Mythic one (MythicCatalog.RETICLES)
static var reduce_motion := false
static var static_cosmetics := false
static var servers: Array = [] # ["192.168.1.20", ...] most recent first
static var _defaults: Dictionary = {}
static var _loaded := false
static var _first_run := false

static func load_all() -> void:
	if _loaded:
		return
	_loaded = true
	for b: Array in BINDABLE:
		if InputMap.has_action(b[0]):
			_defaults[b[0]] = InputMap.action_get_events(b[0]).duplicate()
	var cfg := ConfigFile.new()
	var found := cfg.load(PATH) == OK
	if int(cfg.get_value("game", "defaults", 1)) < 2:
		GameConfig.bot_difficulty = "easy"
		GameConfig.save_settings()
		_first_run = true
	if not found:
		save()
		return
	for side: String in operators:
		var v := str(cfg.get_value("operators", side, operators[side]))
		var mapped := normalize_operator(side, v)
		if mapped != "":
			operators[side] = mapped
	servers = cfg.get_value("net", "servers", [])
	crosshair = str(cfg.get_value("hud", "crosshair", "dot"))
	reticles = cfg.get_value("loadout", "reticles", {})
	reduce_motion = bool(cfg.get_value("video", "reduce_motion", false))
	static_cosmetics = bool(cfg.get_value("video", "static_cosmetics", false))
	_push_choices()
	if cfg.has_section_key("video", "full"):
		video["full"] = bool(cfg.get_value("video", "full"))
		DisplayServer.window_set_mode(DisplayServer.WINDOW_MODE_FULLSCREEN if video["full"] else DisplayServer.WINDOW_MODE_MAXIMIZED)
	if cfg.has_section_key("video", "vsync"):
		video["vsync"] = int(cfg.get_value("video", "vsync"))
		DisplayServer.window_set_vsync_mode(video["vsync"])
	for action: String in cfg.get_section_keys("keys") if cfg.has_section("keys") else PackedStringArray():
		var ev: Variant = cfg.get_value("keys", action)
		if ev is InputEvent and not (ev is InputEventJoypadButton or ev is InputEventJoypadMotion) and InputMap.has_action(action):
			_set_non_joy_event(action, ev)
	UI.keys.clear()
	_push_operators()
	if _first_run:
		save()

static func save() -> void:
	var cfg := ConfigFile.new()
	for side: String in operators:
		cfg.set_value("operators", side, operators[side])
	cfg.set_value("net", "servers", servers)
	cfg.set_value("hud", "crosshair", crosshair)
	cfg.set_value("loadout", "reticles", reticles)
	cfg.set_value("video", "reduce_motion", reduce_motion)
	cfg.set_value("video", "static_cosmetics", static_cosmetics)
	cfg.set_value("game", "defaults", 2)
	for k: String in video:
		cfg.set_value("video", k, video[k])
	for action: String in _defaults:
		var now := _non_joy_events(InputMap.action_get_events(action))
		var was := _non_joy_events(_defaults[action])
		if now.size() == 1 and (was.is_empty() or not now[0].is_match(was[0])):
			cfg.set_value("keys", action, now[0])
	cfg.save(PATH)

static func set_video(key: String, value: Variant) -> void:
	video[key] = value
	save()

## The scope picture chosen for a rifle. The heavy mil-dot unless the player picked another.
static func reticle(rifle_id: String) -> String:
	return MythicCatalog.reticle(MatchManager.profile, str(reticles.get(rifle_id, "mildot")))

static func set_reticle(rifle_id: String, id: String) -> void:
	set_reticles([rifle_id], id)

static func set_reticles(rifle_ids: Array, id: String) -> void:
	for r: String in rifle_ids:
		reticles[r] = id
	_push_choices()
	save()

static func set_reduce_motion(on: bool) -> void:
	reduce_motion = on
	_push_choices()
	save()

static func set_static_cosmetics(on: bool) -> void:
	static_cosmetics = on
	UI.tell_surfaces("moving", 0.0 if on else 1.0)
	_push_choices()
	SkinCatalog._hold_still()
	save()

static func _push_choices() -> void:
	GameConfig.reticles = reticles.duplicate()
	GameConfig.reduce_motion = reduce_motion
	GameConfig.static_cosmetics = static_cosmetics
	GameConfig.settings_changed.emit()

static func set_operator(side: String, id: String) -> void:
	operators[side] = id
	_push_operators()
	save()

static func _push_operators() -> void:
	for side: String in operators:
		GameConfig.set("operator_" + side, operators[side])

static func _non_joy_events(list: Array) -> Array:
	return list.filter(func(e: InputEvent) -> bool: return not (e is InputEventJoypadButton or e is InputEventJoypadMotion))

static func _set_non_joy_event(action: String, ev: InputEvent) -> void:
	var keep := InputMap.action_get_events(action).filter(func(e: InputEvent) -> bool: return e is InputEventJoypadButton or e is InputEventJoypadMotion)
	InputMap.action_erase_events(action)
	InputMap.action_add_event(action, ev)
	for j: InputEvent in keep:
		InputMap.action_add_event(action, j)

static func rebind(action: String, ev: InputEvent) -> void:
	if ev is InputEventJoypadButton or ev is InputEventJoypadMotion:
		return
	_set_non_joy_event(action, ev)
	UI.keys.clear()
	save()

static func reset_keys() -> void:
	for action: String in _defaults:
		InputMap.action_erase_events(action)
		for ev: InputEvent in _defaults[action]:
			InputMap.action_add_event(action, ev)
	UI.keys.clear()
	save()

static func remember_server(address: String) -> void:
	servers.erase(address)
	servers.push_front(address)
	if servers.size() > 8:
		servers.resize(8)
	save()
