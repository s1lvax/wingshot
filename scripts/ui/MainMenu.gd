class_name MainMenu
extends Control
## Play is home. A single foreground page owns the keys until a drawer or a gate takes focus.

signal deploy(mode: String, map_id: String)
signal finish_changed(finish: String)
signal operator_changed(side: String, id: String)

const PAGES := {"play": "Play", "loadout": "Loadout", "operators": "Operators", "packs": "Vault", "career": "Career"}
const DRAWERS := {"multiplayer": "Lobby", "settings": "Settings", "quit": "Quit game?"}

var beacon := LanBeacon.new()
var view := Backstage.new()
var play := PagePlay.new()
var operators := PageOperators.new()
var loadout := PageLoadout.new()
var packs := PagePacks.new()
var career := PageCareer.new()
var multi := PageMulti.new()
var lobby := LobbyRoom.new()
var settings := SettingsPanel.new()
var account := AccountModal.new()
var update_modal := UpdateModal.new()

var _view := ""
var _back_to := ""
var _pending_lobby_mode := ""
var _career: Dictionary
var _flat := Control.new()
var _scenery := Scenery.new()
var _frame := Control.new()
var _tabs: Dictionary = {}
var _chip := Profile.new()
var _area := Control.new()
var _pages := {"play": play, "operators": operators, "loadout": loadout, "packs": packs, "career": career, "lobby": lobby}
var _hints := UI.hbox()
var _first := Glass.make(18, 0.9) # a new player is shown the course, once a session and never in the way
var _first_off := false
var _overlay := ColorRect.new()
var _panel := ColorRect.new()
var _drawer := ""
var _heading := UI.label("", "h1")
var _return_focus: Control
var _quit := UI.hbox(16)
var _cancel := Tile.new("Cancel")
var _settings := Tool.new("gear", "Settings")
var _friends := Tool.new("friends", "Friends")

func _ready() -> void:
	UI.full(self)
	add_child(beacon)
	for layer: Control in [view, _scenery, _flat]:
		layer.mouse_filter = Control.MOUSE_FILTER_IGNORE
		add_child(layer)
		UI.full(layer)
	_flat.add_child(_frame)
	UI.full(_frame)
	_frame.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_build_frame()
	_build_drawer()
	_connect_room()
	account.required = _accounts_required()
	add_child(account)
	add_child(update_modal)
	Boot.update_available.connect(_on_update_available)
	account.closed.connect(_account_closed)
	if UIData.account() != null:
		UIData.account().connect("sync_finished", func(_ok: bool, _msg: String) -> void:
			if not account.is_open:
				_look_again())
		UIData.account().connect("auth_changed", _on_auth)
	visibility_changed.connect(func() -> void:
		get_viewport().disable_3d = is_visible_in_tree()
		if is_visible_in_tree():
			_bar()
		else:
			view.put(null))
	get_viewport().disable_3d = is_visible_in_tree()

func _build_frame() -> void:
	var bar := UI.hbox(30)
	_frame.add_child(bar)
	bar.set_anchors_and_offsets_preset(Control.PRESET_TOP_WIDE)
	bar.offset_left = UI.EDGE
	bar.offset_right = -UI.EDGE
	bar.offset_bottom = UI.TOP
	var brand := Brand.new()
	brand.pressed.connect(open_view.bind("play"))
	bar.add_child(brand)
	bar.add_child(_divider())
	for id: String in PAGES:
		var tab := Tile.SubTab.new(PAGES[id])
		tab.add_theme_font_size_override("font_size", 24)
		tab.pressed.connect(open_view.bind(id))
		bar.add_child(tab)
		_tabs[id] = tab
	bar.add_child(UI.spacer(0, true))
	bar.add_child(_chip)
	_chip.pressed.connect(open_account)
	bar.add_child(_divider())
	var actions := UI.hbox(8)
	bar.add_child(actions)
	actions.add_child(_friends)
	actions.add_child(_settings)
	_friends.pressed.connect(func() -> void:
		open_view("career")
		career.select("Friends"))
	_settings.pressed.connect(open_view.bind("settings"))
	_frame.add_child(_area)
	_area.mouse_filter = Control.MOUSE_FILTER_IGNORE
	UI.inset(_area, UI.EDGE, UI.TOP, UI.EDGE, UI.FOOT)
	operators.view = view
	operators.operator_changed.connect(func(side: String, id: String) -> void: operator_changed.emit(side, id))
	loadout.finish_changed.connect(func(f: String) -> void: finish_changed.emit(f))
	career.inspect_weapon.connect(func(id: String) -> void:
		open_view("loadout")
		loadout.open_slot(UIData.slot_of(id))
		loadout._show(id))
	career.join_friend.connect(func(address: String) -> void:
		open_view("multiplayer")
		multi._join(address))
	for page: Control in _pages.values():
		page.hide()
		_area.add_child(page)
		UI.full(page)
	_build_first()
	_frame.add_child(_hints)
	_hints.set_anchors_and_offsets_preset(Control.PRESET_BOTTOM_WIDE)
	_hints.offset_left = UI.EDGE
	_hints.offset_right = -UI.EDGE
	_hints.offset_top = -UI.FOOT

func _build_first() -> void:
	_area.add_child(_first)
	_first.set_anchors_and_offsets_preset(Control.PRESET_TOP_RIGHT)
	_first.offset_left = -430
	_first.offset_top = 56
	_first.offset_bottom = 148
	var row := UI.hbox(16)
	_first.add_child(row)
	var words := UI.vbox(2)
	words.alignment = BoxContainer.ALIGNMENT_CENTER
	words.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	row.add_child(words)
	words.add_child(UI.label("First time?", "cap", UI.ACCENT))
	words.add_child(UI.label("+%d XP" % MatchManager.TUTORIAL_XP, "h2"))
	var start := Tile.new("Tutorial", true)
	start.custom_minimum_size = Vector2(150, 52)
	start.size_flags_vertical = Control.SIZE_SHRINK_CENTER
	start.pressed.connect(_deploy_tutorial)
	row.add_child(start)
	var close := Tool.new("close", "Close")
	close.pressed.connect(func() -> void:
		_first_off = true
		_first.hide()
		_restore_focus())
	row.add_child(close)
	_first.hide()

func _first_time() -> bool:
	var played: Variant = MatchManager.profile.get("matches")
	return played is Dictionary and played.values().all(func(n: Variant) -> bool: return int(n) == 0) \
		and not MatchManager.profile.get("tutorial_done", false)

func _divider() -> ColorRect:
	var rule := ColorRect.new()
	rule.color = UI.LINE_HI
	rule.custom_minimum_size = Vector2(UI.hair, 36)
	rule.size_flags_vertical = Control.SIZE_SHRINK_CENTER
	return rule

func _connect_room() -> void:
	play.deploy.connect(_deploy)
	play.find_lobby.connect(_find_lobby)
	play.browse.connect(open_view.bind("multiplayer"))
	play.host.connect(_host)
	play.tutorial.connect(_deploy_tutorial)
	play.changed.connect(_refresh_play)
	multi.beacon = beacon
	multi.chosen = play
	multi.lobby.connect(open_view.bind("lobby"))
	multi.quick_join.connect(_quick_start)
	beacon.found_changed.connect(multi.fill)
	lobby.chosen = play
	lobby.loadout.connect(open_view.bind("loadout"))
	lobby.leave.connect(_exit_room)
	lobby.map_changed.connect(func(id: String) -> void:
		if _view == "lobby":
			_scenery.show_map(id))
	NetManager.joined_host.connect(func() -> void:
		play.set_busy(false)
		var want := _pending_lobby_mode
		_pending_lobby_mode = ""
		if is_visible_in_tree() and not MatchManager.active:
			open_view("lobby")
			if want != "":
				NetManager.send_lobby_config(want, ""))
	NetManager.connection_lost.connect(func(_r: String) -> void: _pending_lobby_mode = "")
	NetManager.version_mismatch.connect(func(v: String) -> void:
		_pending_lobby_mode = ""
		Boot.flag_update(v))

func _build_drawer() -> void:
	add_child(_overlay)
	UI.full(_overlay)
	_overlay.color = Color(UI.INK, 0.68)
	_overlay.hide()
	_overlay.gui_input.connect(func(event: InputEvent) -> void:
		if event is InputEventMouseButton and event.pressed and event.button_index == MOUSE_BUTTON_LEFT:
			_close_drawer())
	_overlay.add_child(_panel)
	_panel.color = Color("#10171d")
	_panel.set_anchors_and_offsets_preset(Control.PRESET_RIGHT_WIDE)
	_panel.add_child(_heading)
	_heading.position = Vector2(48, 36)
	var close := Tool.new("close", "Close")
	_panel.add_child(close)
	close.set_anchors_and_offsets_preset(Control.PRESET_TOP_RIGHT)
	close.offset_left = -94
	close.offset_right = -48
	close.offset_top = 44
	close.offset_bottom = 90
	close.pressed.connect(_close_drawer)
	_quit.add_child(_cancel)
	_cancel.pressed.connect(_close_drawer)
	var confirm := Tile.new("Quit game", true)
	confirm.pressed.connect(func() -> void: get_tree().quit())
	_quit.add_child(confirm)
	for action: Tile in [_cancel, confirm]:
		action.custom_minimum_size = Vector2(190, 56)
	for page: Control in [settings, multi, _quit]:
		_panel.add_child(page)
		UI.inset(page, 48, 132, 48, 60)
		page.hide()
	_quit.offset_bottom = -712

func _open_drawer(id: String) -> void:
	if _drawer == "":
		_return_focus = get_viewport().gui_get_focus_owner()
	_frame.focus_behavior_recursive = Control.FOCUS_BEHAVIOR_DISABLED
	_drawer = id
	_heading.text = DRAWERS[id]
	_panel.offset_left = -float({"multiplayer": 736, "settings": 1140, "quit": 520}[id])
	multi.visible = id == "multiplayer"
	settings.visible = id == "settings"
	_quit.visible = id == "quit"
	_overlay.show()
	Motion.enter(_panel, 0, Vector2(32, 0))
	beacon.listen(multi.visible)
	if multi.visible:
		multi.open()
	elif settings.visible:
		settings.play_in()
		settings.first_focus().grab_focus.call_deferred()
	else:
		_cancel.grab_focus.call_deferred()

func _close_drawer(restore: bool = true) -> void:
	if _drawer == "":
		return
	_drawer = ""
	beacon.listen(false)
	settings._finish_rebind()
	_overlay.hide()
	_frame.focus_behavior_recursive = Control.FOCUS_BEHAVIOR_INHERITED
	if restore:
		if _view == "play":
			play.refresh()
		_restore_focus()
	_return_focus = null

func _restore_focus() -> void:
	if is_instance_valid(_return_focus) and _return_focus.is_visible_in_tree():
		_return_focus.grab_focus.call_deferred()
	elif _view == "play":
		play._go.grab_focus.call_deferred()
	elif _view != "":
		_tabs[_tab_id()].grab_focus.call_deferred()

func _tab_id() -> String:
	return "play" if _view == "lobby" else _view

func _refresh_play() -> void:
	if _view == "play":
		_scenery.show_map(play.preview_id())
		_footer()

func _footer() -> void:
	_first.visible = _view == "play" and not play.intel and not play.busy() and not _first_off and _first_time() \
		and not NetManager.is_hosting and not NetManager.is_connected_client
	for child in _hints.get_children():
		_hints.remove_child(child)
		child.queue_free()
	var pairs := ["Q / E", "Tabs"]
	match _view:
		"play": pairs.append_array(["M", "Close map" if play.intel else "Tactical map", "F", "Quick join" if play.is_online() else "Deploy"])
		"lobby":
			pairs.append_array(["M", "Tactical map"])
			if lobby.leads():
				pairs.append_array(["F", "Start now"])
		"loadout": pairs.append_array(["1 - 5", "Class", "ENTER", "Equip", "R", "Inspect"])
		"operators": pairs.append_array(["ENTER", "Select", "V", "Voice", "DRAG", "Turn"])
		"packs": pairs.append_array(["ENTER", "Select"])
	pairs.append_array(["ESC", "Quit" if _view == "play" else ("Lobby" if _back_to == "lobby" else "Back")])
	_hints.add_child(UI.key_hints(pairs))
	_hints.add_child(UI.spacer(0, true))
	_hints.add_child(UI.label("DECREE 09     /     " + Boot.version(), "cap", UI.DIM))

func open_home() -> void:
	_close_drawer(false)
	_back_to = ""
	if _bar():
		_clear_page()
		_leave_lobby.call_deferred()
		return
	open_view("play")

func _clear_page() -> void:
	for page: Control in _pages.values():
		page.hide()
	_view = ""
	view.hide()
	_first.hide()

func open_view(id: String) -> void:
	if _bar() or account.is_open:
		return
	if id == "credits":
		settings.show_section(SettingsPanel.SECTIONS.find("Credits"))
		id = "settings"
	if id in DRAWERS:
		_open_drawer(id)
		return
	if id not in _pages:
		return
	_close_drawer(false)
	if id == "play" and (_back_to == "lobby" or NetManager.is_hosting or NetManager.is_connected_client):
		id = "lobby"
	if id == _view:
		if id == "play":
			play.refresh()
		return
	var from := _view
	if id in ["loadout", "operators"] and (from == "lobby" or _back_to == "lobby"):
		_back_to = "lobby"
	else:
		_back_to = ""
	_leave_lobby.call_deferred()
	_clear_page()
	_career = MatchManager.profile
	_view = id
	for key: String in _tabs:
		_tabs[key].chosen = key == _tab_id()
	view.visible = id == "operators"
	if view.visible:
		_post()
	_scenery.route = id
	_scenery.queue_redraw()
	var page: Control = _pages[id]
	Motion.enter(page, 0, Vector2(0, 7))
	page.call("open")
	_footer()
	AudioManager.play_2d("ui_open", -10.0)

func _post() -> PostStage:
	if view.stage == null or view.stage.low != (GameConfig.graphics_quality == "low"):
		view.put(PostStage.new())
	view.stage.still = true
	return view.stage

func _exit_room() -> void:
	if NetManager.is_connected_client or NetManager.is_hosting:
		NetManager.close_network()
	open_home()

func _leave_lobby() -> void:
	if _view != "lobby" and _back_to != "lobby" and not NetManager.is_hosting and not NetManager.is_connected_client and MatchManager.lobby_state["status"] == "countdown":
		MatchManager.stop_match()

func back() -> bool:
	if _drawer != "":
		_close_drawer()
	elif _view == "play" and play.intel:
		play.toggle_intel()
	elif _view == "lobby" and lobby.intel:
		lobby.toggle_intel()
	elif _view == "play":
		_open_drawer("quit")
	elif _view == "lobby":
		_exit_room()
	elif _back_to == "lobby":
		open_view("lobby")
	else:
		open_home()
	return true

func _accounts_required() -> bool:
	return DisplayServer.get_name() != "headless" and UIData.account() != null

func _bar() -> bool:
	if update_modal.holds():
		if not update_modal.is_open:
			_close_drawer(false)
			_flat.focus_behavior_recursive = Control.FOCUS_BEHAVIOR_DISABLED
			update_modal.open_for(Boot.latest_version)
		return true
	if not account.holds():
		return false
	if not account.is_open:
		open_account()
	return true

func _on_update_available(_latest: String) -> void:
	if is_visible_in_tree():
		open_home()

func _on_auth(inside: bool, _who: String) -> void:
	if not inside and account.required and is_visible_in_tree():
		open_home()

func open_account() -> void:
	_close_drawer(false)
	_return_focus = get_viewport().gui_get_focus_owner()
	_flat.focus_behavior_recursive = Control.FOCUS_BEHAVIOR_DISABLED
	account.open()

func _account_closed() -> void:
	if update_modal.holds():
		return
	_flat.focus_behavior_recursive = Control.FOCUS_BEHAVIOR_INHERITED
	if _view == "":
		open_home()
	_look_again()
	_restore_focus()
	_return_focus = null

func _look_again() -> void:
	_chip.queue_redraw()
	if is_same(_career, MatchManager.profile) or not is_visible_in_tree():
		return
	_career = MatchManager.profile
	if _view in _pages:
		_pages[_view].call("open")

func _shortcut_input(event: InputEvent) -> void:
	if _drawer != "" and is_visible_in_tree():
		if event.is_action_pressed("ui_cancel"):
			_close_drawer()
		get_viewport().set_input_as_handled()

func _unhandled_input(event: InputEvent) -> void:
	if not is_visible_in_tree() or _drawer != "" or account.is_open or update_modal.is_open:
		return
	var key := 0
	if event.is_action_pressed("ui_cancel"):
		back()
	elif event is InputEventJoypadButton and event.pressed:
		key = {JOY_BUTTON_LEFT_SHOULDER: KEY_Q, JOY_BUTTON_RIGHT_SHOULDER: KEY_E, JOY_BUTTON_X: KEY_F, JOY_BUTTON_BACK: KEY_TAB}.get(event.button_index, 0)
	elif event is InputEventKey and event.pressed and not event.echo:
		key = event.physical_keycode if event.physical_keycode != 0 else event.keycode
	else:
		return
	if key in [KEY_Q, KEY_E]:
		var routes := PAGES.keys()
		open_view(routes[posmod(routes.find(_tab_id()) + (1 if key == KEY_E else -1), routes.size())])
	elif key == KEY_F and _view == "play":
		_quick_start()
	elif key == KEY_F and _view == "lobby":
		lobby.start()
	elif key == KEY_M and _view in ["play", "lobby"]:
		_pages[_view].toggle_intel()
	elif key == KEY_V and _view == "operators":
		operators.toggle_voice()
	elif key == KEY_TAB and event is InputEventJoypadButton:
		open_account()
	elif not event.is_action_pressed("ui_cancel"):
		return
	get_viewport().set_input_as_handled()

func _host() -> void:
	if not _bar() and not play.busy():
		multi._show_name()
		multi._host()
		if not NetManager.is_hosting:
			open_view("multiplayer")

func _find_lobby(want_mode: String, _want_map: String) -> void:
	if _bar() or play.busy():
		return
	_close_drawer(false)
	if NetManager.is_connected_client:
		open_view("lobby")
		return
	if want_mode == "freeplay" or NetManager.is_hosting:
		_deploy()
		return
	if UIData.signed_in():
		GameConfig.player_name = UIData.player_name()
	elif GameConfig.player_name.strip_edges() == "":
		var fallback := UIData.player_name()
		GameConfig.player_name = fallback if fallback != "" else "Operator"
		GameConfig.save_settings()
	var acc := UIData.account()
	if DisplayServer.get_name() == "headless" or acc == null or not acc.has_method("fetch_servers"):
		if MatchManager.get("lobby_state") is Dictionary:
			MatchManager.call("enter_lobby", want_mode, "")
		open_view("lobby")
		return
	play.set_busy(true)
	acc.call("fetch_servers", func(servers: Array) -> void:
		play.set_busy(false)
		if _bar() or not is_visible_in_tree() or _view != "play" or not play.is_online() or play.mode != want_mode:
			return
		var best: Dictionary = {}
		var best_score := -1
		var best_empty := false
		for s: Variant in servers:
			if not (s is Dictionary):
				continue
			var humans := int(s.get("humans", 0))
			var cap := int(s.get("max_players", 15))
			var ver := str(s.get("version", ""))
			if ver != "" and Boot.newer(ver, Boot.version()):
				Boot.flag_update(ver)
				return
			if humans >= cap or (ver != "" and ver != NetManager.version):
				continue
			var same_mode := str(s.get("mode", "")) == want_mode
			var empty_wait := humans == 0 and str(s.get("status", "")) == "waiting"
			var score := -1
			if same_mode:
				score = 2000 + humans * 10
			elif empty_wait:
				score = 1000
			if score > best_score:
				best_score = score
				best = s
				best_empty = empty_wait
		if not best.is_empty():
			play.set_busy(true)
			if best_empty:
				_pending_lobby_mode = want_mode
			else:
				_pending_lobby_mode = ""
			NetManager.join_game(str(best.get("address", "")), int(best.get("port", NetManager.DEFAULT_PORT)))
		else:
			if MatchManager.get("lobby_state") is Dictionary:
				MatchManager.call("enter_lobby", want_mode, "")
			open_view("lobby"))

func _quick_start() -> void:
	if play.is_online():
		_find_lobby(play.mode, "")
	else:
		_deploy()

## Free Play's choices ride along in the match settings, for the match code to read.
func _deploy() -> void:
	if _bar():
		return
	if NetManager.is_connected_client: # the host starts the match
		open_view("lobby")
		return
	if play.mode == "freeplay":
		MatchManager.config["freeplay_bots"] = play.bots
		MatchManager.config["freeplay_bot_count"] = play.bot_count if play.bots != "none" else 0
	deploy.emit(play.mode, play.map_id)

func _deploy_tutorial() -> void:
	if not _bar() and not play.busy() and not NetManager.is_hosting and not NetManager.is_connected_client:
		deploy.emit("tutorial", "ribeira")


class Tool extends Button:
	var glyph: String
	func _init(id: String, hint: String) -> void:
		glyph = id
		tooltip_text = hint
		flat = true
		custom_minimum_size = Vector2(46, 46)
		size_flags_vertical = Control.SIZE_SHRINK_CENTER
		mouse_default_cursor_shape = Control.CURSOR_POINTING_HAND
	func _draw() -> void:
		Glyphs.draw(self, glyph, size * 0.5, 26, UI.ACCENT_HI if is_hovered() or has_focus() else UI.MUTED)

class Brand extends Button:
	func _init() -> void:
		flat = true
		mouse_default_cursor_shape = Control.CURSOR_POINTING_HAND
		custom_minimum_size = Vector2(238, 58)
		size_flags_vertical = Control.SIZE_SHRINK_CENTER
	func _draw() -> void:
		draw_texture_rect(UI.icon("res://assets/ui/eagle.png"), Rect2(0, 3, 54, 51), false)
		UI.draw_text(self, "brand", Vector2(66, 43), "WINGSHOT", 37, UI.ACCENT_HI if has_focus() or is_hovered() else UI.TEXT)

class Profile extends Button:
	func _init() -> void:
		flat = true
		mouse_default_cursor_shape = Control.CURSOR_POINTING_HAND
		custom_minimum_size = Vector2(252, 60)
		size_flags_vertical = Control.SIZE_SHRINK_CENTER
		tooltip_text = "Account"
	func _draw() -> void:
		var level := UIData.level()
		Badges.draw_tier(self, level["tier"], Vector2(28, 30), 23)
		var who := UIData.player_name().to_upper() if UIData.signed_in() else "SIGN IN"
		UIData.draw_fit(self, "head", Vector2(63, 26), who, 22, UI.TEXT, 183)
		var line := "LV %02d   /   %s" % [level["level"], str(level["title"]).to_upper()]
		UIData.draw_fit(self, "data", Vector2(63, 48), line, 13, UI.MUTED, 165)
		draw_circle(Vector2(242, 43), 4, UIData.sync_state()[1])

class Scenery extends Control:
	var route := ""
	var map_id := "aftermath"
	func show_map(id: String) -> void:
		map_id = id
		queue_redraw()
	func _draw() -> void:
		var w := size.x
		var h := size.y
		var room := route in ["play", "lobby"]
		if route != "operators":
			draw_rect(Rect2(Vector2.ZERO, size), Color("#0b1015") if room else Color("#1d262e"))
			PagePlay.draw_cover(self, UI.map_pic(map_id if room else "ribeira"), Rect2(w * 0.13, 0, w * 0.87, h),
					Color(0.9, 0.94, 1, 1.0 if room else 0.075), Vector2(0.49, 0.62))
		var ink := Color("#090e12")
		draw_rect(Rect2(0, 0, 344, h), Color(ink, 0.97 if room else 0.69))
		UI.draw_fade(self, Rect2(344, 0, 615, h), Color(ink, 0.97 if room else 0.69), false)
		UI.draw_fade(self, Rect2(w * 0.69, 0, w * 0.31, h), Color(ink, 0.26 if room else 0.58), true)
		Icons.put(self, "rise", Rect2(0, 0, w, h * 0.32), ink, false, true)
		UI.draw_fade_up(self, Rect2(0, h * 0.46, w, h * 0.54), ink)
		draw_rect(Rect2(UI.EDGE, UI.TOP, w - UI.EDGE * 2, UI.hair), UI.LINE_HI)
		draw_rect(Rect2(UI.EDGE, h - UI.FOOT, w - UI.EDGE * 2, UI.hair), UI.LINE)
