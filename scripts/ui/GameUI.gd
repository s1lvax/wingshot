class_name GameUI
extends CanvasLayer
## The whole interface. Owns one scaled root with the WINGSHOT theme and one script per screen under it,
## and is the only thing the rest of the game talks to. The base layout is 1600x900; the root is scaled to
## the window, so everything keeps its proportions from 1280x720 to 4K and widens on ultrawide.

signal deploy_requested(mode: String, map_id: String)
signal buy_item_requested(item_id: String)
signal resume_requested
signal quit_to_menu_requested
signal shrike_finish_changed(finish: String)
## New, for the other workstreams to listen to if they want:
signal operator_changed(side: String, id: String)
signal scope_changed(scoped: bool, scope_type: String)
signal buy_close_requested
signal change_sniper_requested
signal chat_typing_changed(on: bool)

var root: Control
var menu: MainMenu
var hud: Hud
var buy: BuyMenu
var scoreboard: Scoreboard
var pause: PauseMenu
var loading: LoadingScreen
var outro: Outro # the end of a round and the killcams
var before_match := Callable() # what is slow the first time: awaited behind the loading picture
var before_play := Callable()  # the same once the map stands
var _mode := "snd"
var _map := "ribeira"
var _bound_player: Node

# Names the first build used; Main.gd still reads these.
var hud_root: Control:
	get: return hud
var lobby_panel: Control:
	get: return menu
var buy_panel: Control:
	get: return buy
var pause_panel: Control:
	get: return pause
var scoreboard_panel: Control:
	get: return scoreboard
var match_end_panel: Control:
	get: return scoreboard

func _ready() -> void:
	layer = 5
	UIPrefs.load_all()
	root = Control.new()
	root.name = "Root"
	root.theme = UI.make_theme()
	root.texture_repeat = CanvasItem.TEXTURE_REPEAT_ENABLED
	root.mouse_filter = Control.MOUSE_FILTER_IGNORE
	add_child(root)
	get_viewport().size_changed.connect(_fit)
	_fit()

	outro = Outro.new()
	root.add_child(outro)
	menu = MainMenu.new()
	root.add_child(menu)
	hud = Hud.new()
	root.add_child(hud)
	scoreboard = Scoreboard.new()
	root.add_child(scoreboard)
	buy = BuyMenu.new()
	root.add_child(buy)
	outro.hud = hud
	outro.board = scoreboard
	root.add_child(outro.frame)
	pause = PauseMenu.new()
	root.add_child(pause)
	loading = LoadingScreen.new()
	root.add_child(loading)

	menu.deploy.connect(_begin_deploy)
	menu.finish_changed.connect(func(f: String) -> void: shrike_finish_changed.emit(f))
	menu.operator_changed.connect(func(s: String, id: String) -> void: operator_changed.emit(s, id))
	buy.buy_requested.connect(func(id: String) -> void: buy_item_requested.emit(id))
	buy.close_requested.connect(_close_buy)
	buy.finish_changed.connect(func(f: String) -> void: shrike_finish_changed.emit(f))
	pause.resume.connect(func() -> void: resume_requested.emit())
	pause.leave.connect(func() -> void: quit_to_menu_requested.emit())
	pause.change_sniper.connect(func() -> void: change_sniper_requested.emit())
	scoreboard.play_again.connect(func() -> void: _begin_deploy(_mode, MatchManager.next_rotation_map()))
	scoreboard.to_menu.connect(func() -> void: quit_to_menu_requested.emit())
	hud.scope_changed.connect(func(a: bool, b: String) -> void: scope_changed.emit(a, b))
	hud.chat.typing_changed.connect(func(on: bool) -> void: chat_typing_changed.emit(on))
	loading.covered.connect(func() -> void:
		menu.visible = false
		scoreboard.close()
		hud.away = true) # it comes on as the picture leaves
	loading.leaves.connect(func() -> void:
		if not buy.is_open:
			hud.away = false)

	NetManager.connection_lost.connect(func(_why: String) -> void: menu.open_view.call_deferred("multiplayer")) # there it says why, and the address still stands

	MatchManager.match_ended.connect(_on_match_ended)
	MatchManager.local_player_died.connect(_on_local_died)
	MatchManager.local_player_respawn_requested.connect(_on_respawn)
	MatchManager.round_started.connect(_on_round_started)
	MatchManager.phase_changed.connect(_on_phase)

	show_lobby()
	_bind_world.call_deferred()
	var args := OS.get_cmdline_user_args()
	if "--ui-shots" in args and OS.has_feature("editor"): # the picture tools are not in the exported game: by path, never by name
		var step := args[args.find("--ui-only") + 1] if "--ui-only" in args and args.find("--ui-only") + 1 < args.size() else ""
		var shots: Node = load("res://scripts/ui/%s.gd" % ("UITour" if step.begins_with("tour") else "UIShots")).new()
		shots.set("ui", self)
		shots.set("out_dir", args[args.find("--ui-shots") + 1])
		shots.set("only", step)
		add_child(shots)

func _fit() -> void:
	var vp := Vector2(get_viewport().get_visible_rect().size)
	var s := UI.fit_scale(vp)
	UI.set_scale(s)
	root.scale = Vector2(s, s)
	root.position = Vector2.ZERO
	root.size = vp / s

## Finds the player the game made, for the things the HUD needs straight from it. The lead can call
## bind_world() instead; this only saves an edit in Main.gd.
func _bind_world() -> void:
	var p: Variant = get_parent().get("player") if get_parent() != null else null
	if p is Node:
		bind_world(p)

func bind_world(player: Node) -> void:
	if _bound_player == player:
		return
	_bound_player = player
	if player.has_signal("damage_taken"):
		player.connect("damage_taken", func(from_pos: Vector3, _amount: int) -> void: hud.damage(from_pos))

# ---------- what Main.gd calls ----------

func show_lobby() -> void:
	hud.visible = false
	buy.close(true)
	pause.visible = false
	scoreboard.close()
	hud.covered = false
	outro.clear()
	menu.visible = true
	menu.modulate.a = 1.0
	menu.open_home()
	Input.mouse_mode = Input.MOUSE_MODE_VISIBLE

func show_hud() -> void:
	menu.visible = false
	buy.close(true)
	pause.visible = false
	scoreboard.close()
	hud.covered = false
	outro.clear()
	hud.visible = true
	hud.set_dead(false)
	hud.open(UIMap.of(_map), loading.visible)
	Input.mouse_mode = Input.MOUSE_MODE_CAPTURED

func set_buy_menu_visible(vis: bool) -> void:
	if vis == buy.is_open:
		return
	hud.away = vis
	if vis:
		buy.open()
		AudioManager.play_2d("ui_open", -10.0)
	else:
		buy.close()
		AudioManager.play_2d("ui_close", -10.0)

func set_pause_visible(vis: bool) -> void:
	if vis == pause.visible:
		return
	if vis:
		# A held scoreboard key can otherwise keep the HUD hidden on resume.
		if hud.covered:
			set_scoreboard_visible(false)
		pause.open()
	else:
		pause.visible = false

func set_scoreboard_visible(vis: bool) -> void:
	if vis and (pause.visible or buy.is_open or loading.visible):
		return
	hud.covered = vis
	if vis:
		scoreboard.open_tab()
	else:
		scoreboard.close_tab()

func trigger_hitmarker(killed: bool, headshot: bool) -> void:
	hud.hit(killed, headshot)

func trigger_flash(intensity: float) -> void:
	hud.flash(intensity)

func trigger_damage_flash() -> void:
	hud.damage()

func update_player_hud(s: Dictionary) -> void:
	if not hud.visible:
		return
	hud.watching = s["watch_kind"] != ""
	hud.update_player(s)

func update_world_markers(cam: Camera3D, _map_builder: Variant = null) -> void:
	hud.set_camera(cam)

func open_chat(scope: String = "all") -> void:
	if hud.visible:
		hud.chat.open_chat(scope)

func close_chat() -> void:
	hud.chat.close_chat()

func chat_typing() -> bool:
	return hud.chat.typing

## One spoken line at the bottom of the screen. For whoever plays voices: call this with the words.
func show_subtitle(speaker: String, text: String) -> void:
	hud.subtitle(speaker, text)

# ---------- flow ----------

func _begin_deploy(mode: String, map_id: String) -> void:
	if loading.visible or NetManager.is_connected_client: # a client's match comes from its host
		return
	await cover(mode, map_id)
	deploy_requested.emit(mode, map_id)
	uncover()

## The loading picture comes up over everything. For a client Main asks for it, before it builds the host's map.
func cover(mode: String, map_id: String) -> void:
	_mode = mode
	_map = map_id
	if not loading.visible:
		await loading.run(mode, map_id)
		await buy.warm()
		if before_match.is_valid():
			await before_match.call()

func uncover() -> void:
	await get_tree().process_frame
	await get_tree().process_frame
	if before_play.is_valid():
		await before_play.call()
	if not MatchManager.active and not menu.visible:
		show_lobby()
	loading.finish()

## Free Play: B opens the buy menu at any time (the menu closes itself on B).
func _close_buy() -> void:
	buy_close_requested.emit()
	# Main.gd only toggles the menu during the buy phase; this lets B and the round going live close it.
	var p := get_parent()
	if buy.is_open and p != null and p.has_method("_set_buy_open"):
		p.call("_set_buy_open", false)

func _on_phase(phase: String) -> void:
	if phase == "live" and buy.is_open and not UI.freeplay():
		_close_buy()

func _on_round_started(_n: int) -> void:
	hud.set_dead(false)

func _on_local_died(_killer: String, _weapon: String, _dist_m: float, _pos: Vector3, _tags: Array) -> void:
	hud.set_dead(true)

func _on_respawn() -> void:
	hud.set_dead(false)

func _on_match_ended(winner: String, _summary: Array) -> void:
	Input.mouse_mode = Input.MOUSE_MODE_VISIBLE
	buy.close(true)
	pause.visible = false
	hud.visible = false # nothing of it shows through the final table
	scoreboard.open_end(winner)
