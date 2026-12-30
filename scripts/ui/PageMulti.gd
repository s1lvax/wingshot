class_name PageMulti
extends Control
## Games with people: the ones on this network and the ones you have been in at the left, your own at the right.

signal lobby # in a game: on to where everybody waits

signal quick_join

var beacon: LanBeacon
var chosen: PagePlay # the match picked on the play page: the one that would be hosted

var _list := UI.vbox(8)
var _none := UI.label("No servers found. Enter an address to join directly.", "body", UI.MUTED)
var _name_row: Glass
var _name := LineEdit.new()
var _pending_join := ""
var _row := UI.hbox(12)
var _addr := LineEdit.new()
var _join_btn := Tile.new("Join")
var _quick_btn := Tile.new("EU Quick Join", true)
var _host_btn := Tile.new("Host")
var _stop_btn := Tile.new("Stop")
var _lobby_btn := Tile.new("Lobby", true)
var _update_btn := Tile.new("Update", true)
var _room := Room.new()
var _public_servers: Array = []

func _ready() -> void:
	mouse_filter = Control.MOUSE_FILTER_IGNORE
	var left := UI.vbox(16)
	add_child(left)
	UI.full(left)
	left.add_child(_room)
	var actions := UI.hbox(14)
	left.add_child(actions)
	for pair: Array in [[_update_btn, _update], [_lobby_btn, lobby.emit], [_quick_btn, quick_join.emit], [_host_btn, _host], [_stop_btn, _stop]]:
		var button: Tile = pair[0]
		button.custom_minimum_size.y = 56
		button.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		button.pressed.connect(pair[1])
		actions.add_child(button)
	left.add_child(UI.header("Servers  /  Recent"))
	var field := Control.new()
	field.size_flags_vertical = Control.SIZE_EXPAND_FILL
	field.mouse_filter = Control.MOUSE_FILTER_IGNORE
	left.add_child(field)
	_none.vertical_alignment = VERTICAL_ALIGNMENT_CENTER
	field.add_child(_none)
	UI.full(_none)
	var scroll := ScrollContainer.new()
	scroll.horizontal_scroll_mode = ScrollContainer.SCROLL_MODE_DISABLED
	scroll.follow_focus = true
	field.add_child(scroll)
	UI.full(scroll)
	_list.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	scroll.add_child(_list)
	_name_row = Glass.make(0, 0.74, 12.0)
	_name_row.custom_minimum_size.y = 56
	_name_row.mouse_filter = Control.MOUSE_FILTER_PASS
	left.add_child(_name_row)
	var nrow := UI.hbox(0)
	_name_row.add_child(nrow)
	var ncap := UI.label("Account", "h3", Color(UI.TEXT, 0.78))
	ncap.add_theme_font_size_override("font_size", 23)
	ncap.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	nrow.add_child(UI.spacer(20))
	nrow.add_child(ncap)
	_name.editable = false
	_name.focus_mode = Control.FOCUS_NONE
	_name.placeholder_text = "OPERATOR"
	_name.max_length = 18
	_name.alignment = HORIZONTAL_ALIGNMENT_RIGHT
	_name.custom_minimum_size.x = 340
	_name.add_theme_font_override("font", UI.font("head"))
	_name.add_theme_font_size_override("font_size", 27)
	for st: String in ["normal", "focus", "read_only"]:
		var npad := StyleBoxEmpty.new()
		npad.content_margin_right = 20
		_name.add_theme_stylebox_override(st, npad)
	GameConfig.settings_changed.connect(_show_name) # an account may bring one
	nrow.add_child(_name)
	left.add_child(_row)
	var box := Glass.make(0, 0.74, 12.0)
	box.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	box.custom_minimum_size.y = 72
	box.mouse_filter = Control.MOUSE_FILTER_PASS
	_row.add_child(box)
	_addr.placeholder_text = "DIRECT CONNECT   /   EU.WINGSHOT.ONLINE"
	_addr.add_theme_font_override("font", UI.font("num"))
	_addr.add_theme_font_size_override("font_size", 22)
	for st: String in ["normal", "focus", "read_only"]:
		var pad := StyleBoxEmpty.new()
		pad.content_margin_left = 22
		_addr.add_theme_stylebox_override(st, pad)
	_addr.focus_entered.connect(func() -> void: Motion.to(box, "glow", 1.0, 0.12))
	_addr.focus_exited.connect(func() -> void: Motion.to(box, "glow", 0.0, 0.12))
	_addr.text_submitted.connect(func(_t: String) -> void: _join(_addr.text))
	box.add_child(_addr)
	_join_btn.custom_minimum_size.x = 122
	_join_btn.add_theme_font_size_override("font_size", 24)
	_join_btn.pressed.connect(func() -> void: _join(_addr.text))
	_row.add_child(_join_btn)
	NetManager.connection_status_changed.connect(func(text: String) -> void:
		_room.say = text.to_upper()
		refresh())
	NetManager.peer_list_changed.connect(refresh)
	MatchManager.state_changed.connect(func() -> void: # joined: who else is there comes with the host's list
		if NetManager.is_connected_client and is_visible_in_tree():
			_room.queue_redraw()
			_none.queue_redraw())
	NetManager.version_mismatch.connect(func(theirs: String) -> void:
		_room.versions = [theirs, NetManager.version]
		refresh())

func _show_name() -> void:
	var n := UIData.player_name()
	_name.text = n if n.strip_edges() != "" else "Operator"

func open() -> void:
	_show_name()
	_pending_join = ""
	fill()
	if DisplayServer.get_name() != "headless":
		refresh_directory()
	Motion.enter(_room, 0.06, Vector2(26, 0))
	for b: Tile in [_quick_btn, _host_btn, _stop_btn, _lobby_btn]:
		if b.visible:
			Motion.enter(b, 0.12, Vector2(26, 0))
	Motion.enter(_name_row, 0.08, Vector2(0, 18))
	Motion.enter(_row, 0.10, Vector2(0, 18))
	(_list.get_child(0) if _list.visible and _list.get_child_count() > 0 else (_lobby_btn if _lobby_btn.visible else (_quick_btn if _quick_btn.visible else _stop_btn))).grab_focus.call_deferred()

func refresh_directory() -> void:
	var acc := UIData.account()
	if acc == null or not acc.has_method("fetch_servers"):
		return
	acc.call("fetch_servers", Callable(self, "set_public_servers"))

func set_public_servers(list: Array) -> void:
	_public_servers = list.duplicate(true)
	for s: Variant in _public_servers:
		if s is Dictionary:
			var ver := str(s.get("version", ""))
			if ver != "" and Boot.newer(ver, Boot.version()):
				Boot.flag_update(ver)
				break
	fill()

func refresh() -> void:
	_room.game = chosen
	var on := NetManager.is_hosting or NetManager.is_connected_client
	if on:
		_room.versions = []
	_quick_btn.visible = not on
	_host_btn.visible = not on
	_stop_btn.visible = on
	_stop_btn.text = "STOP" if NetManager.is_hosting else "LEAVE"
	_lobby_btn.visible = NetManager.is_hosting or (NetManager.is_connected_client and not _room.say.begins_with("CONNECTING"))
	_update_btn.visible = not _room.versions.is_empty() and Boot.can_update(_room.versions[0])
	_name_row.visible = not on
	_row.visible = not on
	_list.visible = not on
	_none.visible = not on and _list.get_child_count() == 0
	_room.queue_redraw()
	_none.queue_redraw()
	if is_visible_in_tree() and get_viewport().gui_get_focus_owner() == null: # (what had it has just gone)
		(_update_btn if _update_btn.visible else (_lobby_btn if _lobby_btn.visible else (_stop_btn if on else _quick_btn))).grab_focus.call_deferred()

func _submit_name() -> void:
	var uname := _name.text.strip_edges()
	if uname == "":
		_room.say = "ENTER A CALLSIGN"
		_room.queue_redraw()
		_name.grab_focus()
		return
	if uname != GameConfig.player_name:
		GameConfig.player_name = uname
		GameConfig.save_settings()
	if _room.say == "ENTER A CALLSIGN":
		_room.say = ""
		_room.queue_redraw()
	if _pending_join != "":
		var target := _pending_join
		_pending_join = ""
		_join(target)
	elif _addr.text.strip_edges() != "":
		_join(_addr.text)
	else:
		_addr.grab_focus()

func _host() -> void:
	var uname := UIData.player_name().strip_edges()
	if uname != "" and uname != GameConfig.player_name:
		GameConfig.player_name = uname
		GameConfig.save_settings()
	var open := NetManager.host_game()
	refresh()
	if open:
		lobby.emit()

func _stop() -> void:
	NetManager.close_network()
	_room.say = ""
	refresh()

func _update() -> void:
	Boot.update_and_rejoin(NetManager.last_address, NetManager.last_port)

func _join(address: String) -> void:
	var a := address.strip_edges()
	if a == "":
		_join_btn.refuse()
		_addr.grab_focus()
		return
	var uname := UIData.player_name().strip_edges()
	if uname == "":
		uname = "Operator"
	if uname != GameConfig.player_name:
		GameConfig.player_name = uname
		GameConfig.save_settings()
	_pending_join = ""
	var port := NetManager.DEFAULT_PORT
	if ":" in a:
		port = int(a.get_slice(":", 1))
		a = a.get_slice(":", 0)
	UIPrefs.remember_server(address.strip_edges())
	_room.versions = []
	NetManager.join_game(a, port)
	refresh()

## Public directory servers first, then games heard on this network, then addresses you have used.
func fill() -> void:
	var had := ""
	for ch: Node in _list.get_children():
		if (ch as GameTile).has_focus():
			had = (ch as GameTile).address
		_list.remove_child(ch)
		ch.queue_free()
	var rows: Array = []
	var seen := {}
	for s: Variant in _public_servers:
		if not (s is Dictionary):
			continue
		var addr := str(s.get("address", ""))
		var port := int(s.get("port", NetManager.DEFAULT_PORT))
		var target := "%s:%d" % [addr, port]
		seen[target] = true
		seen[addr] = true
		var mode_txt := UI.mode_name(str(s.get("mode", "ffa"))).to_upper()
		var map_id := str(s.get("map", "ribeira"))
		var map_txt := UIMap.of(map_id).title.to_upper()
		var meta := "%s  ·  %s  ·  %s" % [str(s.get("region", "EU")).to_upper(), mode_txt, map_txt]
		rows.append([str(s.get("name", target)), target, int(s.get("humans", 0)), int(s.get("max_players", 15)), meta, true])
	for ip: String in beacon.found:
		if not seen.has(ip):
			seen[ip] = true
			rows.append([str(beacon.found[ip]["name"]), ip, int(beacon.found[ip]["players"]), 15, ip, false])
	for a: Variant in UIPrefs.servers:
		var sa := str(a)
		if not seen.has(sa) and not beacon.found.has(sa.get_slice(":", 0)):
			rows.append(["", sa, 0, 15, "", false])
	for r: Array in rows:
		var t := GameTile.new(r[0], r[1], r[2], r[3], r[4], r[5])
		t.pressed.connect(func() -> void:
			_addr.text = r[1]
			_join(r[1]))
		_list.add_child(t)
		if r[1] == had:
			t.grab_focus.call_deferred()
	refresh()

## Who is in this game: [name, is it you] each.
static func people() -> Array:
	var all: Dictionary = NetManager.connected_peers if NetManager.is_hosting else MatchManager.combatants
	var me: Variant = 1 if NetManager.is_hosting else MatchManager.local_id
	var out := []
	for id: Variant in all:
		if not all[id].get("is_bot", false):
			out.append([str(all[id]["name"]).to_upper(), id == me])
	return out

# ------------------------------------------------------------------ one game
class GameTile extends Tile:
	var host := ""
	var address := ""
	var players := 0
	var max_players := 15
	var meta := ""
	var is_public := false
	func _init(p_host: String, p_address: String, p_players: int, p_max: int = 15, p_meta: String = "", p_public: bool = false) -> void:
		super()
		host = p_host.to_upper()
		address = p_address
		players = p_players
		max_players = maxi(1, p_max)
		meta = p_meta
		is_public = p_public
		custom_minimum_size.y = 78
		size_flags_horizontal = Control.SIZE_EXPAND_FILL
	func _draw() -> void:
		var live := players > 0 or is_public
		var y := size.y * 0.5
		UI.rail(self, size, false, has_focus())
		UIData.draw_fit(self, "head", Vector2(18, y - 1 if live else y + 9), host if live else address, 25, UI.TEXT, size.x - 156)
		if live:
			UIData.draw_fit(self, "data", Vector2(18, y + 23), meta if meta != "" else address, 13, UI.MUTED, size.x - 140)
			UI.draw_text(self, "num", Vector2(size.x - 136, y + 8), "%d / %d" % [players, max_players], 22, UI.TEXT)
		Glyphs.draw(self, "next", Vector2(size.x - 26, y), 22, UI.ACCENT if has_focus() else UI.DIM)

class Room extends Control:
	var game: PagePlay
	var say := ""
	var versions: Array = [] # [the host's, yours] when they differ
	func _init() -> void:
		mouse_filter = Control.MOUSE_FILTER_IGNORE
		custom_minimum_size.y = 52
	func _draw() -> void:
		if game == null:
			return
		var status := say if say != "" else "EU OFFICIAL     /     " + UI.mode_name(game.mode).to_upper()
		if not versions.is_empty():
			status = "HOST  %s      /      LOCAL  %s" % versions
		UIData.draw_fit(self, "cond", Vector2(0, 29), status, 17, UI.ACCENT, size.x)
