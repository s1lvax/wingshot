extends Node3D
## The scene: builds the world, the local player and the interface, keeps one actor per other player, and passes
## what happens in the match on to effects and sound. Rules live in MatchManager, never here.
##
## Command line (after `--`):
##   --server --port N [--mode snd|ffa] [--map ribeira] [--difficulty easy|medium|hard|elite] [--rounds N] [--kills N] [--lobby]
##   --join ADDRESS --port N [--name X] [--autoplay]      join a host (autoplay: a bot holds the keys, for tests)
##   --host --port N [--mode ..]                           host and play
##   --freeplay                                            straight into free play (offline)
##   --tutorial                                            straight into the training course (offline)
##   --sound-log (prints every sound event)   --net-log   --quit-on-match-end   --quit-after SECONDS   --bench SECONDS   --verify-shots DIR

var map_builder: MapBuilder
var fx_manager: FXManager
var player: PlayerController
var bots_root: Node3D
var ui: GameUI
var course: TutorialFlow # none on a server
var menu_camera: Camera3D
var _menu_orbit_angle: float = 0.0
var _paused: bool = false
var _arriving: bool = false # joined: the match is running, its loading picture is still coming up
var _buy_open: bool = false:
	set(v):
		_buy_open = v
		if course != null:
			course.buy_open = v
var _chat_open: bool = false
var _actors: Dictionary = {}       # id -> BotController
var _nade_nodes: Dictionary = {}   # grenade id -> MeshInstance3D
var _nade_mesh: SphereMesh
var _ghosts: Dictionary = {}       # id -> the BotController that shows them in a killcam
var _fire_nodes: Dictionary = {}   # grenade id -> Node3D
var _bolts := Node3D.new()         # the shafts in the walls, oldest first
var _last_blind: float = 0.0
var _args: PackedStringArray
var _log_tag: String = ""
var _status_t: float = 0.0
var _auto_brain: BotBrain
var _auto_bought_round: int = -1
var _auto_dead_t: float = 0.0
var _server_only: bool = false

func _arg(flag: String, default: String = "") -> String:
	var i := _args.find(flag)
	return _args[i + 1] if i >= 0 and i + 1 < _args.size() else default

func _ready() -> void:
	_args = OS.get_cmdline_user_args()
	if "--net-log" in _args:
		_log_tag = _arg("--name", "server" if "--server" in _args else "host")
		_wire_log()
	if "--quit-after" in _args:
		get_tree().create_timer(float(_arg("--quit-after", "60"))).timeout.connect(_quit)
	if "--quit-on-match-end" in _args:
		MatchManager.match_ended.connect(func(_w: String, _s: Array) -> void: get_tree().create_timer(1.0).timeout.connect(_quit))
	if "--server" in _args:
		_start_dedicated()
		return

	map_builder = MapBuilder.new()
	map_builder.name = "MapBuilder"
	add_child(map_builder)

	fx_manager = FXManager.new()
	fx_manager.name = "FXManager"
	add_child(fx_manager)

	bots_root = Node3D.new()
	bots_root.name = "Bots"
	add_child(bots_root)

	menu_camera = Camera3D.new()
	menu_camera.name = "MenuCamera"
	menu_camera.fov = 62.0
	menu_camera.near = 0.2
	menu_camera.far = 420.0
	add_child(menu_camera)

	player = PlayerController.new()
	player.name = "LocalPlayer"
	player.map_builder = map_builder
	player.fx_manager = fx_manager
	player.visible = false
	add_child(player)

	var bullet_cam := BulletCam.new()
	bullet_cam.name = "BulletCam"
	bullet_cam.player = player
	bullet_cam.fx = fx_manager
	bullet_cam.bodies = _ghosts
	add_child(bullet_cam)

	ui = GameUI.new()
	ui.name = "GameUI"
	add_child(ui)

	course = TutorialFlow.new()
	course.name = "TutorialFlow"
	add_child(course)
	var course_ui := TutorialOverlay.new()
	course_ui.name = "TutorialOverlay"
	course_ui.flow = course
	course_ui.main = self
	add_child(course_ui)
	course_ui.leave.connect(_return_to_lobby)
	course.finished.connect(_on_course_finished)
	course.stage_started.connect(func(_i: int) -> void:
		if _buy_open:
			_set_buy_open(false))

	ui.before_match = player.viewmodel.warm_up.bind(true)
	ui.before_play = map_builder.draw_ahead
	ui.deploy_requested.connect(_on_deploy)
	ui.buy_item_requested.connect(_on_buy_item)
	ui.resume_requested.connect(_toggle_pause)
	ui.quit_to_menu_requested.connect(_return_to_lobby)
	ui.change_sniper_requested.connect(_on_change_sniper)
	ui.chat_typing_changed.connect(func(on: bool) -> void:
		_chat_open = on
		_lock_input()
		if on:
			Input.mouse_mode = Input.MOUSE_MODE_VISIBLE
		elif not _paused and not _buy_open and not course.complete():
			Input.mouse_mode = Input.MOUSE_MODE_CAPTURED)
	ui.operator_changed.connect(func(_side: String, _id: String) -> void: NetManager.tell_look())
	if ui.has_signal("shrike_finish_changed"):
		ui.connect("shrike_finish_changed", func(_f: String) -> void: player.refresh_weapon_view())

	player.hud_updated.connect(ui.update_player_hud)
	player.hit_confirmed.connect(ui.trigger_hitmarker)
	fx_manager.flash_blind_applied.connect(ui.trigger_flash)
	fx_manager.screen_trauma_applied.connect(player.add_trauma)

	MatchManager.match_started.connect(_on_match_started)
	MatchManager.round_started.connect(_on_round_started)
	MatchManager.phase_changed.connect(_on_phase_changed)
	MatchManager.lobby_changed.connect(_on_lobby_changed)
	MatchManager.bomb_state_changed.connect(_on_bomb_state)
	MatchManager.local_player_died.connect(_on_local_player_died)
	MatchManager.shot_fired.connect(_on_shot_fired)
	MatchManager.bolt_stuck.connect(_on_bolt_stuck)
	MatchManager.player_hit.connect(_on_player_hit)
	MatchManager.explosion.connect(_on_explosion)
	MatchManager.fire_updated.connect(_on_fire_updated)
	MatchManager.streak_used.connect(_on_streak_used)
	MatchManager.match_ended.connect(_on_match_ended)
	# Ideas round: the pictures of what the match decides (LIGHT's calls; DRESS listens to the match by itself)
	MatchManager.wind_changed.connect(func(w: Vector3) -> void:
		if w.length() > 0.001:
			_static_call(Atmosphere, "set_wind", [rad_to_deg(atan2(w.x, -w.z)), 1.0]))
	MatchManager.map_changed.connect(_on_map_changed)
	AudioManager.wet_step.connect(func(pos: Vector3) -> void: _static_call(Dressing, "splash", [map_builder, pos, 1.0]))
	# The owner's profile counts real play only: not a server, not an automated or headless run
	if not _server_only:
		MatchManager.load_profile("user://wingshot_profile.cfg", not "--autoplay" in _args and DisplayServer.get_name() != "headless")
	NetManager.connection_lost.connect(_on_connection_lost)
	if "--autoplay" in _args: # the menu has an UPDATE button for this; a test run has nobody to press it
		NetManager.version_mismatch.connect(func(host_version: String) -> void:
			if Boot.can_update(host_version):
				Boot.update_and_rejoin(NetManager.last_address, NetManager.last_port))

	# The town is built at once so the menu has it behind
	map_builder.build_map("ribeira")
	menu_camera.current = true
	AudioManager.play_music("theme_menu_01", true)

	Boot.menu_up()

	var dev := OS.has_feature("editor") # the picture tools are not in the exported game: reached by path, never by name
	if dev and load("res://scripts/world/LightShots.gd").maybe_run(self):
		return
	if dev and "--arms-shots" in _args:
		load("res://scripts/weapons/view/ArmsShots.gd").run(self, _arg("--arms-shots", "/tmp/wingshot-arms-shots"), _args)
	elif dev and "--map-shots" in _args:
		load("res://scripts/world/arch/MapShots.gd").run(self, _arg("--map-shots", "/tmp/wingshot-map-shots"), "--bench" in _args)
	elif "--verify-shots" in _args:
		_run_verification_shots(_arg("--verify-shots", "/tmp/wingshot-godot-shots"))
	elif "--freeplay" in _args:
		_on_deploy("freeplay", _arg("--map", "ribeira"))
		if "--autoplay" in _args:
			_start_autoplay()
	elif "--tutorial" in _args:
		_on_deploy("tutorial", "ribeira")
	elif "--bench" in _args:
		_run_bench(float(_arg("--bench", "20")))
	elif "--join" in _args:
		GameConfig.player_name = _arg("--name", GameConfig.player_name)
		NetManager.join_game(_arg("--join", "127.0.0.1"), int(_arg("--port", str(NetManager.DEFAULT_PORT))))
		if "--autoplay" in _args:
			_start_autoplay()
	elif "--host" in _args:
		NetManager.host_game(int(_arg("--port", str(NetManager.DEFAULT_PORT))))
		if "--rounds" in _args: MatchManager.config["rounds_to_win"] = int(_arg("--rounds"))
		if "--kills" in _args: MatchManager.config["ffa_kills"] = int(_arg("--kills"))
		_on_deploy(_arg("--mode", "snd"), _arg("--map", "ribeira"))
		if "--autoplay" in _args:
			_start_autoplay()

func _quit() -> void:
	if _log_tag != "":
		_log("quitting")
	NetManager.close_network()
	get_tree().quit(0)

## A server with no screen and no player of its own. The match starts when the first player joins, or with --lobby when
## the lobby's seconds have run out.
func _start_dedicated() -> void:
	_server_only = true
	Engine.max_fps = 120 # no screen to wait for: the match needs its steps and no more
	# The server has the characters too (unseen), so shots are judged against the same shapes as in a hosted match
	bots_root = Node3D.new()
	bots_root.name = "Bots"
	add_child(bots_root)
	var port := int(_arg("--port", str(NetManager.DEFAULT_PORT)))
	MatchManager.config["mode"] = _arg("--mode", "snd") if _arg("--mode", "snd") in ["ffa", "oitc"] else "snd"
	MatchManager.config["map_id"] = _arg("--map", "ribeira")
	MatchManager.config["bot_difficulty"] = _arg("--difficulty", "medium")
	GameConfig.bot_difficulty = MatchManager.config["bot_difficulty"]
	if "--rounds" in _args: MatchManager.config["rounds_to_win"] = int(_arg("--rounds"))
	if "--kills" in _args: MatchManager.config["ffa_kills"] = int(_arg("--kills"))
	if "--buy-time" in _args: MatchManager.config["buy_time"] = float(_arg("--buy-time"))
	if "--coop" in _args: MatchManager.config["coop"] = true
	if "--no-friendly-bots" in _args: MatchManager.config["coop_friendly_bots"] = false
	MatchManager.mode = MatchManager.config["mode"]
	if not NetManager.host_game(port, true):
		push_error("WINGSHOT server: could not open port %d" % port)
		get_tree().quit(1)
		return
	if "--lobby" in _args:
		MatchManager.enter_lobby(MatchManager.config["mode"], MatchManager.config["map_id"])
	var dir_url := _arg("--directory", OS.get_environment("WINGSHOT_DIRECTORY_URL"))
	var dir_key := OS.get_environment("WINGSHOT_SERVER_KEY")
	if dir_url != "" and dir_key != "":
		_start_directory_heartbeat(dir_url, dir_key, port)
	print("WINGSHOT server listening on port %d, %s on %s" % [port, MatchManager.config["mode"], MatchManager.config["map_id"]])
	Boot.menu_up()

var _dir_http: HTTPRequest
var _match_http: HTTPRequest
var _dir_last_sent := -10.0
var _dir_match_started_ms := 0

## Builds a match history payload for POST /api/matches; returns {} for freeplay or bot-only matches.
static func build_match_report_payload(winner: String, summary: Array, mode_id: String, map_name: String, duration_s: int, server_id: String) -> Dictionary:
	if not mode_id in ["snd", "ffa", "oitc"]:
		return {}
	var humans := []
	var bots := []
	for row: Variant in summary:
		if not row is Dictionary:
			continue
		var entry := {
			"name": str(row.get("name", "")).left(24),
			"kills": maxi(0, int(row.get("kills", 0))),
			"deaths": maxi(0, int(row.get("deaths", 0))),
			"assists": maxi(0, int(row.get("assists", 0))),
			"score": maxi(0, int(row.get("kills", 0)) * 100),
			"team": str(row.get("team", "")).left(16),
		}
		if entry["name"] == "":
			continue
		if bool(row.get("is_bot", false)):
			bots.append(entry)
		else:
			humans.append(entry)
	if humans.is_empty():
		return {}
	var players := (humans + bots).slice(0, 20)
	return {
		"mode": mode_id,
		"map_id": map_name,
		"winner": winner.left(32),
		"duration_s": clampi(duration_s, 0, 7200),
		"server_id": server_id.left(48),
		"players": players,
	}

func _start_directory_heartbeat(dir_url: String, dir_key: String, port: int) -> void:
	var raw_id := _arg("--server-id", "%s-%d" % [_arg("--region", "EU").to_lower(), port])
	var sid := ""
	for i in raw_id.length():
		var code := raw_id.unicode_at(i)
		if (code >= 48 and code <= 57) or (code >= 65 and code <= 90) or (code >= 97 and code <= 122) or code in [45, 46, 95]:
			sid += raw_id[i]
	if sid == "":
		sid = "srv-%d" % port
	var sname := _arg("--server-name", "WINGSHOT %s %s" % [_arg("--region", "EU").to_upper(), str(MatchManager.config["mode"]).to_upper()])
	var region := _arg("--region", "EU").to_upper()
	var pub_addr := _arg("--public-addr", "eu.wingshot.online")
	var endpoint := dir_url.trim_suffix("/") + "/api/servers/heartbeat"
	var match_endpoint := dir_url.trim_suffix("/") + "/api/matches"
	var headers := PackedStringArray(["Content-Type: application/json", "X-Server-Key: " + dir_key])
	_dir_http = HTTPRequest.new()
	_dir_http.timeout = 6.0
	_dir_http.use_threads = true
	add_child(_dir_http)
	_match_http = HTTPRequest.new()
	_match_http.timeout = 8.0
	_match_http.use_threads = true
	add_child(_match_http)
	var send := func(force: bool) -> void:
		var now := Time.get_ticks_msec() * 0.001
		if not force and now - _dir_last_sent < 1.5:
			return
		if _dir_http.get_http_client_status() != HTTPClient.STATUS_DISCONNECTED:
			return
		_dir_last_sent = now
		var humans := 0
		var bots := 0
		var human_names: Array[String] = []
		for id: String in MatchManager.combatants:
			if MatchManager.combatants[id].get("is_bot", false):
				bots += 1
			else:
				humans += 1
				var pname := str(MatchManager.combatants[id].get("name", "")).strip_edges().left(24)
				if pname != "" and human_names.size() < 64:
					human_names.append(pname)
		if humans == 0 and not NetManager.connected_peers.is_empty():
			humans = NetManager.connected_peers.size()
		var body := {
			"id": sid.left(48),
			"name": sname.left(48),
			"region": region.left(16),
			"address": pub_addr,
			"port": port,
			"mode": str(MatchManager.mode if MatchManager.active else MatchManager.lobby_state.get("mode", MatchManager.config["mode"])),
			"map": str(MatchManager.map_id if MatchManager.active else MatchManager.lobby_state.get("map_id", MatchManager.config["map_id"])),
			"humans": humans,
			"bots": bots,
			"max_players": NetManager.MAX_CLIENTS,
			"status": "live" if MatchManager.active else str(MatchManager.lobby_state.get("status", "waiting")),
			"version": NetManager.version,
			"player_names": human_names,
		}
		_dir_http.request(endpoint, headers, HTTPClient.METHOD_POST, JSON.stringify(body))
	var timer := Timer.new()
	timer.wait_time = 10.0
	timer.autostart = true
	timer.timeout.connect(func() -> void: send.call(true))
	add_child(timer)
	NetManager.peer_list_changed.connect(func() -> void: send.call(false))
	MatchManager.lobby_changed.connect(func(_s: Dictionary) -> void: send.call(false))
	MatchManager.match_started.connect(func(_m: String, _map: String) -> void:
		_dir_match_started_ms = Time.get_ticks_msec()
		send.call(true)
	)
	MatchManager.match_ended.connect(func(winner: String, summary: Array) -> void:
		var dur_s := int((Time.get_ticks_msec() - _dir_match_started_ms) / 1000) if _dir_match_started_ms > 0 else 0
		var payload := build_match_report_payload(winner, summary, MatchManager.mode, MatchManager.map_id, dur_s, sid)
		if not payload.is_empty() and _match_http.get_http_client_status() == HTTPClient.STATUS_DISCONNECTED:
			_match_http.request(match_endpoint, headers, HTTPClient.METHOD_POST, JSON.stringify(payload))
	)
	send.call(true)

func _process(delta: float) -> void:
	if _log_tag != "":
		_status_line(delta)
	if _server_only:
		if MatchManager.active:
			_sync_actors()
		return
	if not MatchManager.active or _arriving:
		_menu_orbit_angle += delta * 0.10
		var pos := Vector3(sin(_menu_orbit_angle) * 44.0, 23.5, cos(_menu_orbit_angle) * 46.0 + 18.0)
		menu_camera.global_position = pos
		menu_camera.look_at(Vector3(0, 3.5, 4.0), Vector3.UP)
		return
	_sync_actors()
	_draw_grenades()
	if fx_manager.has_method("sync_dropped_weapons"):
		fx_manager.sync_dropped_weapons(MatchManager.dropped_weapons)
	ui.update_world_markers(player.camera, map_builder)
	var blind: float = MatchManager.local_combatant().get("flash_blind", 0.0)
	if blind > _last_blind + 0.05:
		ui.trigger_flash(blind)
	_last_blind = blind
	if _auto_brain != null:
		_autoplay_chores(delta)

# ---------------------------------------------------------------------------------------------
# One actor per other player
# ---------------------------------------------------------------------------------------------

func _sync_actors() -> void:
	var made := _server_only
	for id: String in MatchManager.combatants.keys():
		var c: Dictionary = MatchManager.combatants[id]
		c["node"] = player if id == MatchManager.local_id else _body(_actors, id, c, false)
		# Everyone's second body, for the killcams. One a frame: nobody notices, and all are there long before the first
		if not made and not (_ghosts.has(id) and _ghosts[id].fits(c)):
			_body(_ghosts, id, c, true)
			made = true
	for id: String in _actors.keys():
		if not MatchManager.combatants.has(id):
			_actors[id].queue_free()
			_actors.erase(id)
	for id: String in _ghosts.keys():
		if not MatchManager.combatants.has(id) and not MatchManager.recorded(id): # gone, and out of the recording too
			_ghosts[id].queue_free()
			_ghosts.erase(id)

func _body(of: Dictionary, id: String, c: Dictionary, ghost: bool) -> BotController:
	var body: BotController = of.get(id)
	if body != null and body.fits(c):
		return body
	if body != null:
		body.queue_free()
	body = BotController.new()
	body.name = ("Ghost_" if ghost else "Actor_") + id
	body.ghost = ghost
	body.setup(id, c["team"], map_builder, fx_manager)
	bots_root.add_child(body)
	of[id] = body
	return body

func _clear_actors() -> void:
	for of: Dictionary in [_actors, _ghosts]:
		for id: String in of.keys():
			of[id].queue_free()
		of.clear()
	for gid: int in _nade_nodes.keys():
		_nade_nodes[gid].queue_free()
	_nade_nodes.clear()
	for gid: int in _fire_nodes.keys():
		_fire_nodes[gid].queue_free()
	_fire_nodes.clear()

## Grenades in flight, where the match says they are.
## ponytail: a dark ball stands in for each grenade; CHARS' effects can take the grenade_thrown signal over.
func _draw_grenades() -> void:
	if fx_manager.has_method("grenade_model"):
		return # the effects show their own model at every grenade of the match
	var seen := {}
	for g: Dictionary in MatchManager.grenades:
		if g["active"]:
			continue
		seen[g["id"]] = true
		var node: MeshInstance3D = _nade_nodes.get(g["id"])
		if node == null:
			if _nade_mesh == null:
				_nade_mesh = SphereMesh.new()
				_nade_mesh.radius = 0.07
				_nade_mesh.height = 0.14
				var m := StandardMaterial3D.new()
				m.albedo_color = Color(0.13, 0.15, 0.12)
				m.metallic = 0.6
				m.roughness = 0.5
				_nade_mesh.material = m
			node = MeshInstance3D.new()
			node.mesh = _nade_mesh
			add_child(node)
			_nade_nodes[g["id"]] = node
			node.global_position = g["pos"]
		node.global_position = node.global_position.lerp(g["pos"], 0.5)
	for gid: int in _nade_nodes.keys():
		if not seen.has(gid):
			_nade_nodes[gid].queue_free()
			_nade_nodes.erase(gid)

# ---------------------------------------------------------------------------------------------
# Keys that belong to the scene: pause, buy menu, scoreboard
# ---------------------------------------------------------------------------------------------

func _unhandled_input(event: InputEvent) -> void:
	if _server_only or not MatchManager.active or _arriving:
		return
	if _chat_open:
		return
	if course.complete():
		if event.is_action_pressed("pause"):
			_return_to_lobby()
		return
	if course.running() and not _paused and event is InputEventKey and event.pressed and not event.echo and event.keycode in [KEY_F8, KEY_F9]:
		if event.keycode == KEY_F8:
			course.skip()
		else:
			course.restart()
		get_viewport().set_input_as_handled()
	elif event.is_action_pressed("pause"):
		if _buy_open:
			_set_buy_open(false)
		else:
			_toggle_pause()
	elif event.is_action_pressed("buy_menu"):
		if ((MatchManager.mode == "snd" and MatchManager.phase == "buy") or MatchManager.mode == "freeplay" or (MatchManager.mode == "ffa" and MatchManager.phase in ["buy", "live"])) and not _paused:
			_set_buy_open(not _buy_open)
	elif event.is_action_pressed("scoreboard"):
		ui.set_scoreboard_visible(true)
	elif event.is_action_released("scoreboard"):
		ui.set_scoreboard_visible(false)
	elif not _paused and not _buy_open:
		if event.is_action_pressed("chat_team"):
			ui.open_chat("team")
			get_viewport().set_input_as_handled()
		elif event.is_action_pressed("chat_all"):
			ui.open_chat("all")
			get_viewport().set_input_as_handled()
		elif event is InputEventKey and event.pressed and not event.echo and (event as InputEventKey).keycode in [KEY_ENTER, KEY_KP_ENTER]:
			ui.open_chat("team" if (event as InputEventKey).shift_pressed else "all")
			get_viewport().set_input_as_handled()

## Play: starts a match here (offline or as host). A client's match comes from its host instead.
func _on_deploy(mode: String, map_id: String) -> void:
	if NetManager.is_connected_client:
		return
	MatchManager.start_match(mode, map_id)

func _on_match_started(p_mode: String, map_id: String) -> void:
	if _arriving: # (a guest hears it twice: as it happens, and with the players' list)
		return
	# Not started from here, but by the host or by itself after the last one: the loading picture first, the match is made behind it
	if NetManager.is_connected_client or ui.scoreboard.visible or MatchManager.lobby_state["status"] == "countdown":
		_arriving = true
		await ui.cover(p_mode, map_id)
		_arriving = false
		ui.uncover()
		if not MatchManager.active: # (the host has gone in the meantime)
			return
	if map_builder.map_id != map_id or map_builder.is_stale():
		map_builder.build_map(map_id)
	player.viewmodel.warm_up()
	fx_manager.clear_all()
	_clear_actors()
	_paused = false
	_buy_open = false
	player.visible = true
	if MatchManager.local_combatant().get("alive", false):
		player.viewmodel.visible = true
		player.set_viewmodel_active(true)
	player.input_locked = false
	player.camera.current = true
	ui.show_hud()
	if p_mode == "ffa" and _auto_brain == null and not ("--autoplay" in _args or "--ui-shots" in _args or "--verify-shots" in _args or "--bench" in _args):
		_set_buy_open(true)

func _on_change_sniper() -> void:
	if _paused:
		_toggle_pause()
	if MatchManager.mode == "ffa" and MatchManager.phase in ["buy", "live"]:
		_set_buy_open(true)

func _on_round_started(_round_num: int) -> void:
	fx_manager.clear_all()
	for gid: int in _fire_nodes.keys():
		_fire_nodes[gid].queue_free()
	_fire_nodes.clear()
	if _buy_open:
		_set_buy_open(false)

func _on_phase_changed(phase: String) -> void:
	if phase in ["live", "round_end"] and _buy_open and MatchManager.mode != "freeplay": # (nor does it cover the final killcam)
		_set_buy_open(false)

func _on_match_ended(_winner: String, _summary: Array) -> void:
	pass # the result screen is the interface's, the sound is AudioManager's

func _on_buy_item(item_id: String) -> void:
	MatchManager.try_buy(MatchManager.local_id, item_id) # (the shop hears the answer itself: `buy_result`)

## River fog: what the match decided, shown (the rest of the way in for someone who joined late). DRESS draws
## the tide, the scorched patches and the birds from the same signals by itself.
func _on_map_changed(what: String, on: bool) -> void:
	var left: float = 1.0 - float(MatchManager.map_state[what])
	if what == "fog":
		_static_call(Atmosphere, "roll_river_fog", [1.0 if on else 0.0, left * float(MatchManager.config["fog_roll_sec"]) if on else 0.0])

## Calls a static function of another workstream's class if that class has it yet.
func _static_call(script: Script, method: String, args: Array) -> void:
	for m: Dictionary in script.get_script_method_list():
		if m["name"] == method:
			script.callv(method, args)
			return

func _on_local_player_died(_k: String, _w: String, _d: float, killer_pos: Vector3, _tags: Array) -> void:
	_set_buy_open(false)
	ui.trigger_damage_flash()
	player.start_killcam(killer_pos)

func _on_connection_lost(_reason: String) -> void:
	if not _server_only:
		_return_to_lobby()

func _lock_input() -> void:
	player.input_locked = _paused or _buy_open or _chat_open or course.complete()

## The course's last word has the screen: its two buttons need the mouse.
func _on_course_finished(_xp: int) -> void:
	if _paused: # (opened in the moment before)
		_toggle_pause()
	_lock_input()
	ui.hud_root.visible = false
	Input.mouse_mode = Input.MOUSE_MODE_VISIBLE

func _toggle_pause() -> void:
	_paused = not _paused
	_lock_input()
	ui.set_pause_visible(_paused)
	Input.mouse_mode = Input.MOUSE_MODE_VISIBLE if (_paused or _chat_open) else Input.MOUSE_MODE_CAPTURED

func _set_buy_open(open: bool) -> void:
	_buy_open = open
	_lock_input()
	ui.set_buy_menu_visible(_buy_open)
	Input.mouse_mode = Input.MOUSE_MODE_VISIBLE if (_buy_open or _chat_open) else Input.MOUSE_MODE_CAPTURED

func _return_to_lobby() -> void:
	if NetManager.is_hosting or NetManager.is_connected_client:
		NetManager.close_network()
	MatchManager.stop_match()
	_show_menu()

## The match is over and everybody waits for the next one in the lobby, still connected.
func _on_lobby_changed(state: Dictionary) -> void:
	if state["status"] in ["waiting", "countdown"] and player.visible:
		_show_menu()
		if "lobby" in ui.menu: # (the interface has the page)
			ui.menu.open_view("lobby")

func _show_menu() -> void:
	fx_manager.clear_all()
	_clear_actors()
	player.visible = false
	player._vm_hidden_by_death = true
	player.set_viewmodel_active(false)
	menu_camera.current = true
	ui.show_lobby()
	AudioManager.play_music("theme_menu_01", true)

# ---------------------------------------------------------------------------------------------
# What happens in the match, shown and heard
# ---------------------------------------------------------------------------------------------

func _on_shot_fired(shooter_id: String, weapon_id: String, from: Vector3, to: Vector3, info: Dictionary) -> void:
	var spec := WeaponDB.get_spec(weapon_id)
	# A killcam or replay shows the past: what is fired meanwhile in the match is not part of the picture
	if spec["slot"] == "melee" or (MatchManager.playback["active"] and not info.get("replay", false)):
		return
	if info.get("ridden", false):
		return # the bullet cam goes along with this one, and draws it, its flash and the walls it goes through
	# "mine" is whoever's eyes the screen looks through: their round leaves the weapon in the hands
	var mine := shooter_id == (MatchManager.watched_id if MatchManager.watched_id != "" else MatchManager.local_id)
	var dir := (to - from).normalized()
	var muzzle := from + dir * 0.6 - Vector3(0, 0.08, 0)
	if mine:
		muzzle = player.viewmodel.get_muzzle_offset_world(player.camera)
	elif (_ghosts if info.get("replay", false) else _actors).has(shooter_id):
		muzzle = (_ghosts if info.get("replay", false) else _actors)[shooter_id].muzzle_position(muzzle)
	if fx_manager.has_method("shot"):
		var up := Vector3.RIGHT if absf(dir.y) > 0.99 else Vector3.UP
		fx_manager.call("shot", weapon_id, Transform3D(Basis.looking_at(dir, up), muzzle), to, mine, shooter_id)
	else:
		fx_manager.spawn_tracer(muzzle, to, spec["tracer_color"])
	# Every wall it went through: a mark going in, a puff coming out
	for w: Dictionary in info.get("walls", []):
		_impact(w["enter"], -dir, w["look"], dir, weapon_id)
		if fx_manager.has_method("exit_puff"):
			fx_manager.call("exit_puff", w["exit"], dir, w["look"], dir)
		else:
			fx_manager.spawn_impact(w["exit"], dir, w["look"], false)
	if str(info.get("stop_look", "")) != "" and str(info.get("hit_id", "")) == "":
		var n: Vector3 = info.get("stop_normal", -dir)
		_impact(to, n if n != Vector3.ZERO else -dir, info["stop_look"], dir, weapon_id)

## A crossbow's bolt has gone into something and stays there for a while. The effects draw it once they have
## `stick_bolt(pos, dir, normal, look)`; until then a plain shaft.
const MAX_BOLTS := 24
func _on_bolt_stuck(_shooter_id: String, pos: Vector3, dir: Vector3, normal: Vector3, look: String) -> void:
	if not MatchManager.playback["active"]:
		_impact(pos, normal if normal != Vector3.ZERO else -dir, look, dir, "virote")
	if fx_manager.has_method("stick_bolt"):
		fx_manager.call("stick_bolt", pos, dir, normal, look)
		return
	var shaft := MeshInstance3D.new()
	var mesh := BoxMesh.new()
	mesh.size = Vector3(0.018, 0.018, 0.42)
	var dark := StandardMaterial3D.new()
	dark.albedo_color = Color(0.09, 0.085, 0.08)
	mesh.material = dark
	shaft.mesh = mesh
	if _bolts.get_parent() == null:
		add_child(_bolts)
	_bolts.add_child(shaft)
	shaft.global_transform = Transform3D(Basis.looking_at(dir, Vector3.RIGHT if absf(dir.y) > 0.99 else Vector3.UP), pos - dir * 0.15)
	shaft.create_tween().tween_callback(shaft.queue_free).set_delay(float(WeaponDB.WEAPONS["virote"]["stick_sec"]))
	if _bolts.get_child_count() > MAX_BOLTS:
		_bolts.get_child(0).queue_free()

func _impact(pos: Vector3, normal: Vector3, look: String, dir: Vector3, weapon_id: String) -> void:
	if fx_manager.has_method("impact"):
		fx_manager.call("impact", pos, normal, look, dir, weapon_id)
	else:
		fx_manager.spawn_impact(pos, normal, look, false)

func _on_player_hit(victim_id: String, _attacker_id: String, _amount: int, zone: String, dir: Vector3, _killed: bool, weapon_id: String) -> void:
	if not WeaponDB.WEAPONS.has(weapon_id) or not MatchManager.combatants.has(victim_id) or MatchManager.playback["active"]:
		return # (in a killcam the effects draw the recorded hits themselves)
	var h := 1.62 if zone == "head" else (0.45 if zone == "leg" else 1.15)
	var pos: Vector3 = MatchManager.get_view_pos(victim_id) + Vector3(0, h, 0)
	if fx_manager.has_method("blood"):
		fx_manager.call("blood", pos, dir, "chest" if zone == "body" else zone)
	else:
		fx_manager.spawn_impact(pos, -dir, "flesh", true)

func _on_bomb_state(state: String, pos: Vector3, _site: String, _time_left: float) -> void:
	fx_manager.update_bomb_visual(state, pos)

func _on_explosion(type: String, pos: Vector3, radius: float) -> void:
	if type == "bomb":
		if fx_manager.has_method("bomb_explode"):
			fx_manager.call("bomb_explode", pos)
		elif fx_manager.has_method("_spawn_explosion_flash"):
			fx_manager.call("_spawn_explosion_flash", pos)
		return
	if fx_manager.has_method("grenade_explode"):
		if type in ["flash", "smoke", "molly"]:
			fx_manager.call("grenade_explode", type, pos, radius)
		return
	if type.begins_with("molly"):
		return # its picture is the fire itself: see _on_fire_updated
	# The effects' own grenade pictures, driven from the match's grenade (see the hook list in docs/GAME-API.md)
	if type == "smoke" and fx_manager.has_method("_spawn_smoke_cloud"):
		fx_manager.call("_spawn_smoke_cloud", pos)
	elif type != "smoke" and fx_manager.has_method("_spawn_explosion_flash"):
		fx_manager.call("_spawn_explosion_flash", pos)

## A molly's fire. The effects draw it when they can (`fx.fire(id, cells, seconds)`); until then a glowing patch
## and a light per burning piece of ground, so it can be seen and avoided.
func _on_fire_updated(grenade_id: int, cells: PackedVector3Array, seconds_left: float) -> void:
	if fx_manager.has_method("fire"):
		fx_manager.call("fire", grenade_id, cells, seconds_left)
		return
	if _fire_nodes.has(grenade_id):
		_fire_nodes[grenade_id].queue_free()
		_fire_nodes.erase(grenade_id)
	if cells.is_empty():
		return
	var root := Node3D.new()
	add_child(root)
	_fire_nodes[grenade_id] = root
	var mat := StandardMaterial3D.new()
	mat.albedo_color = Color(1.0, 0.45, 0.08, 0.75)
	mat.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
	mat.emission_enabled = true
	mat.emission = Color(1.0, 0.4, 0.05)
	mat.emission_energy_multiplier = 3.0
	mat.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	var mesh := CylinderMesh.new()
	mesh.top_radius = 0.55
	mesh.bottom_radius = 0.95
	mesh.height = 0.5
	mesh.material = mat
	for cell in cells:
		var mi := MeshInstance3D.new()
		mi.mesh = mesh
		mi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
		root.add_child(mi)
		mi.global_position = cell + Vector3(0, 0.25, 0)
	var light := OmniLight3D.new()
	light.light_color = Color(1.0, 0.5, 0.15)
	light.light_energy = 2.5
	light.omni_range = 7.0
	root.add_child(light)
	light.global_position = cells[0] + Vector3(0, 1.0, 0)

func _on_streak_used(id: String, streak: String) -> void:
	var c: Dictionary = MatchManager.combatants.get(id, {})
	if c.is_empty():
		return
	if fx_manager.has_method("streak"):
		fx_manager.call("streak", streak, c["pos"], c["team"])

# ---------------------------------------------------------------------------------------------
# Test tools: a bot on the keys, a log, a frame-rate run, screenshots
# ---------------------------------------------------------------------------------------------

func _start_autoplay() -> void:
	_auto_brain = BotBrain.new("site_a", randi() % 5)
	player.input_override = func() -> MoveInput:
		var c: Dictionary = MatchManager.local_combatant()
		var b: MoveBody = MatchManager.get_body(MatchManager.local_id)
		if c.is_empty() or b == null or not c["alive"]:
			return null
		return _auto_brain.compute(MatchManager, c, b, MoveSim.TICK, MatchManager.phase == "buy")
	MatchManager.spawned.connect(func(id: String) -> void:
		if id == MatchManager.local_id:
			_auto_brain.on_spawn()
			_auto_brain._set_route(MatchManager))

func _autoplay_chores(delta: float) -> void:
	var c: Dictionary = MatchManager.local_combatant()
	if c.is_empty():
		return
	if MatchManager.phase == "buy" and _auto_bought_round != MatchManager.round_number and c["alive"]:
		_auto_bought_round = MatchManager.round_number
		for item: String in _auto_brain.choose_purchases(c):
			MatchManager.try_buy(MatchManager.local_id, item)
	if not c["alive"] and MatchManager.is_ffa():
		_auto_dead_t += delta
		if _auto_dead_t > 1.5 and not "--killcam" in _args: # with --killcam the whole killcam is watched
			_auto_dead_t = 0.0
			MatchManager.skip_local_killcam()
	else:
		_auto_dead_t = 0.0

func _log(text: String) -> void:
	print("[%s %7.2f] %s" % [_log_tag, Time.get_ticks_msec() / 1000.0, text])

func _wire_log() -> void:
	MatchManager.match_started.connect(func(m: String, map_id: String) -> void: _log("match started: %s on %s as %s" % [m, map_id, MatchManager.local_id]))
	MatchManager.round_started.connect(func(r: int) -> void: _log("round %d starts, score %d-%d, %d players" % [r, MatchManager.score_attack, MatchManager.score_defense, MatchManager.combatants.size()]))
	MatchManager.phase_changed.connect(func(p: String) -> void: _log("phase: %s%s" % [p, ("  (" + MatchManager.last_round_winner + ": " + MatchManager.last_round_reason + ")") if p == "round_end" else ""]))
	MatchManager.outro_step.connect(func(step: String, sec: float, i: Dictionary) -> void: _log("outro: %s %.1f s%s" % [step, sec, " (" + str(i.get("reason")) + ")" if step != "" else ""]))
	MatchManager.playback_started.connect(func(kind: String, id: String) -> void: _log("playback: %s through %s, %.2f s" % [kind, id, MatchManager.playback["duration"]]))
	MatchManager.playback_ended.connect(func(kind: String) -> void: _log("playback over: %s at %.2f s" % [kind, MatchManager.playback["t"]]))
	MatchManager.kill_logged.connect(func(e: Dictionary) -> void: _log("kill: %s -> %s with %s at %.0f m %s" % [e["killer"], e["victim"], e["weapon"], e["distance"], str(e["tags"])]))
	MatchManager.bomb_state_changed.connect(func(s: String, _p: Vector3, site: String, _t: float) -> void: _log("bomb: %s %s" % [s, site]))
	MatchManager.match_ended.connect(func(w: String, s: Array) -> void: _log("MATCH ENDED, winner %s; top: %s %d kills" % [w, s[0]["name"] if not s.is_empty() else "-", s[0]["kills"] if not s.is_empty() else 0]))
	MatchManager.player_joined.connect(func(id: String) -> void: _log("joined: %s (%s)" % [id, MatchManager.combatants.get(id, {}).get("name", "?")]))
	MatchManager.player_left.connect(func(id: String) -> void: _log("left: %s" % id))
	MatchManager.hit_confirmed.connect(func(t: String, d: int, k: bool, _s: Dictionary) -> void: _log("my hit on %s for %d%s" % [t, d, " (kill)" if k else ""]))
	NetManager.connection_status_changed.connect(func(s: String) -> void: _log("net: " + s))
	NetManager.connection_lost.connect(func(r: String) -> void: _log("CONNECTION LOST: " + r))

func _status_line(delta: float) -> void:
	_status_t -= delta
	if _status_t > 0.0:
		return
	_status_t = 5.0
	var c: Dictionary = MatchManager.local_combatant()
	var line := "tick %d %s %.0fs, %d players" % [MatchManager.tick, MatchManager.phase, MatchManager.phase_timer, MatchManager.combatants.size()]
	if not c.is_empty():
		line += ", me %s hp %d at (%.1f %.1f %.1f) $%d k%d d%d" % ["alive" if c["alive"] else "dead", c["hp"], c["pos"].x, c["pos"].y, c["pos"].z, c["money"], c["kills"], c["deaths"]]
	if NetManager.is_connected_client:
		line += ", snapshots %d, corrections %d (worst %.3f m), spawns moved by host %d, %d inputs unanswered" % [NetManager.snapshots_received, MatchManager.corrections, MatchManager.worst_correction, MatchManager.teleports, MatchManager._pending.size()]
	elif NetManager.is_hosting:
		line += ", snapshots sent %d, peers %d" % [NetManager.snapshots_sent, NetManager.connected_peers.size()]
		var shaped := 0
		for id: String in MatchManager.combatants:
			if MatchManager._priv[id].get("avatar_tick", -99) >= MatchManager.tick - 2:
				shaped += 1
		line += ", %d judged on their own hit shapes" % shaped
	_log(line)

func _measure(seconds: float) -> Dictionary:
	var frames: Array[float] = []
	var script_ms := 0.0
	var physics_ms := 0.0
	var t_end := Time.get_ticks_msec() + int(seconds * 1000.0)
	var last := Time.get_ticks_usec()
	while Time.get_ticks_msec() < t_end:
		await get_tree().process_frame
		var now := Time.get_ticks_usec()
		frames.append((now - last) / 1000.0)
		last = now
		script_ms += Performance.get_monitor(Performance.TIME_PROCESS) * 1000.0
		physics_ms += Performance.get_monitor(Performance.TIME_PHYSICS_PROCESS) * 1000.0
	frames.sort()
	var total := 0.0
	for f in frames:
		total += f
	var n := maxi(1, frames.size())
	return {"fps": 1000.0 * n / total, "low": 1000.0 / frames[int(n * 0.99)], "worst": frames[n - 1], "frames": n,
		"script": script_ms / n, "physics": physics_ms / n}

## Frame rate: first the menu (the town alone, nothing of the match running), then ten players on Ribeira with a
## bot on the local keys. The difference between the two is what the match costs.
func _run_bench(seconds: float) -> void:
	await get_tree().create_timer(4.0).timeout
	var size := get_viewport().get_visible_rect().size
	var menu: Dictionary = await _measure(6.0)
	print("BENCH %dx%d menu, town only: average %.1f fps, 1%% low %.1f; scripts %.2f ms a frame" % [int(size.x), int(size.y), menu["fps"], menu["low"], menu["script"]])
	MatchManager.config["buy_time"] = 1.0
	_on_deploy("snd", "ribeira")
	_start_autoplay()
	await get_tree().create_timer(3.0).timeout
	var m: Dictionary = await _measure(seconds)
	print("BENCH %dx%d match, %d players, %d frames: average %.1f fps, 1%% low %.1f fps, worst frame %.1f ms; all scripts %.2f ms a frame, all physics steps (the simulation is in here) %.2f ms a frame" % [int(size.x), int(size.y), MatchManager.combatants.size(), m["frames"], m["fps"], m["low"], m["worst"], m["script"], m["physics"]])
	_quit()

func _shot(path: String, wait: float = 0.45) -> void:
	await get_tree().create_timer(wait).timeout
	get_viewport().get_texture().get_image().save_png(path)

func _run_verification_shots(out_dir: String) -> void:
	DirAccess.make_dir_recursive_absolute(out_dir)
	await _shot(out_dir + "/01_lobby_ribeira.png", 1.2)

	_on_deploy("snd", "ribeira")
	await get_tree().create_timer(0.8).timeout
	var me := MatchManager.local_id
	player.input_locked = true
	player.yaw = 2.6 # at the spawn, turned to see the rest of the side
	await _shot(out_dir + "/01b_spawn_with_team.png")
	MatchManager.place(me, Vector3(-37.5, 0.0, 36.0))
	player.yaw = 0.0
	player.pitch = 0.04
	await _shot(out_dir + "/02_shrike_rua_do_mercado.png")

	MatchManager.give_weapon(me, "peregrine")
	MatchManager.place(me, Vector3(0.0, 0.0, 21.5))
	player.yaw = 0.0
	player.pitch = 0.10
	await _shot(out_dir + "/03_kairos_escadaria.png")

	MatchManager.give_weapon(me, "harrier")
	MatchManager.place(me, Vector3(-28.0, 3.2, -4.0))
	player.yaw = 0.3
	player.pitch = 0.02
	await _shot(out_dir + "/04_tormenta_largo_mercado.png")

	player.visible = false
	player._vm_hidden_by_death = true
	player.set_viewmodel_active(false)
	ui.hud_root.visible = false
	menu_camera.current = true
	menu_camera.global_position = Vector3(-42.0, 28.0, 52.0)
	menu_camera.look_at(Vector3(4.0, 2.0, -6.0), Vector3.UP)
	await _shot(out_dir + "/05_ribeira_aerial.png", 0.35)

	print("VERIFICATION_SHOTS_DONE:", out_dir)
	get_tree().quit(0)
