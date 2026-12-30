class_name PageMulti
extends Control
## Games with people: the ones on this network and the ones you have been in at the left, your own at the right.

signal lobby # in a game: on to where everybody waits

const RIGHT := 440.0

var beacon: LanBeacon
var chosen: PagePlay # the match picked on the play page: the one that would be hosted

var _list := UI.vbox(8)
var _none := Sweep.new()
var _name_row: Glass
var _name := LineEdit.new()
var _pending_join := ""
var _row := UI.hbox(12)
var _addr := LineEdit.new()
var _join_btn := Tile.new("Join")
var _quick_btn := Tile.new("Quick Play", true)
var _host_btn := Tile.new("Host")
var _stop_btn := Tile.new("Stop")
var _lobby_btn := Tile.new("Lobby", true)
var _update_btn := Tile.new("Update", true)
var _room := Room.new()
var _public_servers: Array = []
var _quick_pending := false

func _ready() -> void:
	mouse_filter = Control.MOUSE_FILTER_IGNORE
	var left := UI.vbox(12)
	add_child(left)
	UI.full(left)
	left.offset_right = -RIGHT - 20
	var field := Control.new()
	field.size_flags_vertical = Control.SIZE_EXPAND_FILL
	field.mouse_filter = Control.MOUSE_FILTER_IGNORE
	left.add_child(field)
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
	var ncap := UI.label("Callsign", "h3", Color(UI.TEXT, 0.78))
	ncap.add_theme_font_size_override("font_size", 23)
	ncap.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	nrow.add_child(UI.spacer(20))
	nrow.add_child(ncap)
	_name.placeholder_text = "ENTER USERNAME"
	_name.max_length = 18
	_name.alignment = HORIZONTAL_ALIGNMENT_RIGHT
	_name.custom_minimum_size.x = 340
	_name.add_theme_font_override("font", UI.font("head"))
	_name.add_theme_font_size_override("font_size", 27)
	for st: String in ["normal", "focus", "read_only"]:
		var npad := StyleBoxEmpty.new()
		npad.content_margin_right = 20
		_name.add_theme_stylebox_override(st, npad)
	_name.text_changed.connect(func(t: String) -> void:
		var clean := t.strip_edges()
		if clean != "":
			GameConfig.player_name = clean
			GameConfig.save_settings())
	GameConfig.settings_changed.connect(_show_name) # an account may bring one
	_name.text_submitted.connect(func(_t: String) -> void: _submit_name())
	_name.focus_entered.connect(func() -> void: Motion.to(_name_row, "glow", 1.0, 0.12))
	_name.focus_exited.connect(func() -> void: Motion.to(_name_row, "glow", 0.0, 0.12))
	nrow.add_child(_name)
	left.add_child(_row)
	var box := Glass.make(0, 0.74, 12.0)
	box.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	box.custom_minimum_size.y = 72
	box.mouse_filter = Control.MOUSE_FILTER_PASS
	_row.add_child(box)
	_addr.placeholder_text = "DIRECT CONNECT   /   EU.WINGSHOT.ONLINE"
	_addr.add_theme_font_override("font", UI.font("num"))
	_addr.add_theme_font_size_override("font_size", 26)
	for st: String in ["normal", "focus", "read_only"]:
		var pad := StyleBoxEmpty.new()
		pad.content_margin_left = 22
		_addr.add_theme_stylebox_override(st, pad)
	_addr.focus_entered.connect(func() -> void: Motion.to(box, "glow", 1.0, 0.12))
	_addr.focus_exited.connect(func() -> void: Motion.to(box, "glow", 0.0, 0.12))
	_addr.text_submitted.connect(func(_t: String) -> void: _join(_addr.text))
	box.add_child(_addr)
	_join_btn.custom_minimum_size.x = 200
	_join_btn.add_theme_font_size_override("font_size", 34)
	_join_btn.pressed.connect(func() -> void: _join(_addr.text))
	_row.add_child(_join_btn)
	var right := UI.vbox(12)
	add_child(right)
	right.set_anchors_and_offsets_preset(Control.PRESET_RIGHT_WIDE)
	right.offset_left = -RIGHT
	_room.size_flags_vertical = Control.SIZE_EXPAND_FILL
	right.add_child(_room)
	for b: Array in [[_update_btn, _update], [_lobby_btn, func() -> void: lobby.emit()], [_quick_btn, _quick_play], [_host_btn, _host], [_stop_btn, _stop]]:
		var t: Tile = b[0]
		t.custom_minimum_size.y = 72
		t.add_theme_font_size_override("font_size", 34)
		t.pressed.connect(b[1])
		right.add_child(t)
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
	if not _name.has_focus(): # (whoever is writing one is not disturbed)
		_name.text = "" if GameConfig.player_name.strip_edges() in ["", "Operator"] else GameConfig.player_name

func open() -> void:
	_show_name()
	_pending_join = ""
	_quick_pending = false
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
	if _quick_pending:
		_quick_pending = false
		_join_best_public()

func _quick_play() -> void:
	var uname := _name.text.strip_edges()
	if uname == "":
		uname = GameConfig.player_name.strip_edges()
		if uname == "":
			uname = "Operator"
		_name.text = uname
		GameConfig.player_name = uname
		GameConfig.save_settings()
	if _public_servers.is_empty():
		if DisplayServer.get_name() != "headless" and UIData.account() != null and UIData.account().has_method("fetch_servers"):
			_quick_pending = true
			_room.say = "SEARCHING SERVERS..."
			_room.queue_redraw()
			refresh_directory()
			return
		_quick_btn.refuse()
		_room.say = "NO PUBLIC SERVERS"
		_room.queue_redraw()
		return
	_join_best_public()

func _join_best_public() -> void:
	var best: Dictionary = {}
	var best_score := -1
	for s: Variant in _public_servers:
		if not (s is Dictionary):
			continue
		var humans := int(s.get("humans", 0))
		var cap := int(s.get("max_players", 15))
		var ver := str(s.get("version", ""))
		if humans >= cap or (ver != "" and ver != NetManager.version):
			continue
		var score := (1000 + humans) if humans > 0 else 0
		if chosen != null and str(s.get("mode", "")) == chosen.mode:
			score += 500
		if score > best_score:
			best_score = score
			best = s
	if best.is_empty():
		_quick_btn.refuse()
		_room.say = "NO PUBLIC SERVERS"
		_room.queue_redraw()
		return
	var target := "%s:%d" % [str(best.get("address", "")), int(best.get("port", NetManager.DEFAULT_PORT))]
	_addr.text = target
	_join(target)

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
	_none.visible = on or _list.get_child_count() == 0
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
	var uname := _name.text.strip_edges()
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
	var uname := _name.text.strip_edges()
	if uname == "":
		_pending_join = a
		_join_btn.refuse()
		_room.say = "ENTER A CALLSIGN"
		_room.queue_redraw()
		_name.grab_focus()
		return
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
		var on := has_focus()
		var live := players > 0 or is_public
		var y := size.y * 0.5
		draw_rect(Rect2(0, 0, 4, size.y), UI.ACCENT if is_public else (UI.TEXT if live else Color(1, 1, 1, 0.14)))
		UI.draw_text(self, "head", Vector2(26, y + 11), host if live else address, 30, UI.TEXT if live or on else Color(UI.TEXT, 0.6))
		if live:
			UI.draw_text(self, "data", Vector2(size.x * 0.42, y + 5), meta if meta != "" else address, 13, Color(UI.ACCENT if is_public else UI.TEXT, 0.78 if is_public else 0.6))
			var slots := mini(max_players, 16)
			for i in slots:
				Icons.put(self, "slant", Rect2(size.x - 330 + i * 9.0, y - 9, 8, 18), UI.ACCENT if (is_public and i < players) else (UI.TEXT if i < players else Color(1, 1, 1, 0.13)))
			var count_txt := "%d/%d" % [players, max_players] if is_public else str(players)
			UI.draw_num(self, "num", Vector2(size.x - 180, y + 10), count_txt, 24 if is_public else 28, UI.TEXT)
		if on:
			UI.draw_text(self, "head", Vector2(0, y + 9), "JOIN", 26, UI.ACCENT, HORIZONTAL_ALIGNMENT_RIGHT, size.x - 42)
			draw_colored_polygon(PackedVector2Array([Vector2(size.x - 32, y - 7), Vector2(size.x - 23, y), Vector2(size.x - 32, y + 7)]), UI.ACCENT)

# ------------------------------------------------------------------ nobody there: it keeps listening. In a game: the others in it
class Sweep extends Control:
	func _init() -> void:
		mouse_filter = Control.MOUSE_FILTER_IGNORE
		var g := Glass.make(0, 0.74, 18.0)
		g.show_behind_parent = true
		add_child(g)
		UI.full(g)
	func _ready() -> void:
		UI.only_when_shown(self)
	func _process(_delta: float) -> void:
		if not Motion.still():
			queue_redraw()
	func _draw() -> void:
		var on := NetManager.is_hosting or NetManager.is_connected_client
		var c := size * 0.5 - Vector2(0, 0 if on else 26)
		var r := minf(size.y * 0.36, size.x * 0.3)
		for i in range(1, 5):
			draw_arc(c, r * i / 4.0, 0, TAU, 96, Color(UI.TEXT, 0.10 + 0.05 * i), 1.0, true)
		for i in 72:
			var d := Vector2.from_angle(TAU * i / 72.0)
			draw_line(c + d * r * 1.03, c + d * r * (1.08 if i % 6 == 0 else 1.05), Color(UI.TEXT, 0.5 if i % 6 == 0 else 0.25), 1.0, true)
		draw_line(c - Vector2(r, 0), c + Vector2(r, 0), Color(UI.TEXT, 0.12), 1.0)
		draw_line(c - Vector2(0, r), c + Vector2(0, r), Color(UI.TEXT, 0.12), 1.0)
		var at := Time.get_ticks_msec() * 0.0011
		for i in 26:
			var a := at - i * 0.028
			draw_colored_polygon(PackedVector2Array([c, c + Vector2.from_angle(a) * r, c + Vector2.from_angle(a - 0.03) * r]), Color(UI.TEXT, 0.20 * pow(1.0 - i / 26.0, 2.0)))
		draw_line(c, c + Vector2.from_angle(at) * r, Color(UI.TEXT, 0.8), 1.5, true)
		if not on:
			UI.draw_text(self, "head", Vector2(0, size.y - 32), "NO GAMES", 30, Color(UI.TEXT, 0.7), HORIZONTAL_ALIGNMENT_CENTER, size.x)
			return
		var names := PageMulti.people().filter(func(p: Array) -> bool: return not p[1])
		if names.is_empty() and NetManager.is_connected_client:
			names = [["HOST"]] # (in its menu it is not among the players yet)
		for i in names.size():
			var a := 0.7 + i * 2.4
			var p := c + Vector2.from_angle(a) * r * (0.42 + 0.36 * fposmod(i * 0.62, 1.0))
			var lit := 1.0 if Motion.still() else exp(-fposmod(at - a, TAU) * 0.9) # the hand has just gone over it
			draw_circle(p, 5.0, Color(UI.ACCENT, 0.45 + 0.55 * lit))
			draw_arc(p, 9.0 + 16.0 * (1.0 - lit), 0, TAU, 40, Color(UI.ACCENT, 0.7 * lit), 1.5, true)
			UI.draw_text(self, "head", p + Vector2(18, 7), names[i][0], 20, Color(UI.TEXT, 0.45 + 0.55 * lit))

# ------------------------------------------------------------------ your own end of the line
class Room extends Control:
	var game: PagePlay
	var say := ""
	var versions: Array = [] # [the host's, yours] when they differ
	func _init() -> void:
		mouse_filter = Control.MOUSE_FILTER_IGNORE
		texture_filter = CanvasItem.TEXTURE_FILTER_LINEAR_WITH_MIPMAPS
		var g := Glass.make(0, 0.80, 18.0)
		g.show_behind_parent = true
		add_child(g)
		UI.full(g)
	func _draw() -> void:
		var w := size.x
		var on := NetManager.is_hosting
		var joined := NetManager.is_connected_client
		var joining := joined and say.begins_with("CONNECTING")
		var lost: String = {"CONNECTION FAILED": "NO ANSWER", "THE HOST CLOSED THE MATCH": "HOST LEFT"}.get(say, "")
		var word := "HOSTING" if on else ("JOINING" if joining else ("JOINED" if joined else (lost if lost != "" else "OFFLINE")))
		UI.draw_text(self, "stencil", Vector2(22, 66), word, 56, UI.TEXT if on or joined else (UI.DANGER if lost != "" else Color(UI.TEXT, 0.55)))
		draw_rect(Rect2(1, 88, w - 2, UI.hair), UI.LINE)
		if not versions.is_empty():
			for i in 2:
				var x := 22.0 + i * (w - 44.0) * 0.5
				UI.draw_text(self, "cond", Vector2(x, 122), ["HOST", "YOU"][i], 15, UI.MUTED)
				UI.draw_text(self, "num", Vector2(x, 160), str(versions[i]), 36, UI.DANGER if i == 1 else UI.TEXT)
			return
		if not on and not joined:
			_would_host(w)
			return
		UI.draw_text(self, "cond", Vector2(22, 118), "ADDRESS", 15, UI.MUTED)
		UI.draw_text(self, "num", Vector2(22, 158), NetManager.get_local_lan_ip() if on else NetManager.last_address, 40, UI.TEXT, HORIZONTAL_ALIGNMENT_LEFT, w - 44)
		if joining:
			return
		var people := PageMulti.people()
		var y := 184.0
		UI.draw_text(self, "cond", Vector2(22, y + 26), "PLAYERS", 15, UI.MUTED)
		UI.draw_num(self, "num", Vector2(22, y + 27), str(people.size()), 21, UI.TEXT, HORIZONTAL_ALIGNMENT_RIGHT, w - 44)
		y += 40.0
		for p: Array in people:
			if y > size.y - 90.0:
				break
			draw_rect(Rect2(1, y, w - 2, UI.hair), UI.LINE)
			if p[1]:
				Badges.draw_tier(self, UIData.level()["tier"], Vector2(38, y + 21), 16)
			else:
				Icons.draw(self, "diamond", Vector2(33, y + 21), 10, UI.TEXT)
			UI.draw_text(self, "head", Vector2(66, y + 29), p[0], 23, UI.TEXT)
			y += 42.0
		if joined:
			draw_rect(Rect2(1, size.y - 48.0, w - 2, UI.hair), UI.LINE)
			UI.draw_text(self, "cond", Vector2(22, size.y - 18.0), "WAITING FOR HOST", 16, UI.ACCENT)
	func _would_host(w: float) -> void:
		var pr := Rect2(2, 90, w - 4, 200)
		PagePlay.draw_cover(self, UI.map_pic(game.map_id), pr, Color(0.8, 0.8, 0.8), Vector2(0.5, 0.45))
		UI.draw_fade_up(self, Rect2(2, 150, w - 4, 140), Color(0.022, 0.025, 0.03, 0.96))
		UIData.draw_fit(self, "stencil", Vector2(20, 262), "CUSTOM LOBBY", 54, UI.TEXT, w - 40)
		UIData.draw_fit(self, "cond", Vector2(22, 284), "%s   ·   MAP VOTED IN LOBBY" % UI.mode_name(game.mode).to_upper(), 16, UI.MUTED, w - 44)
		var y := 298.0
		for r: Array in [["PLAYERS", str(game.places())], ["BOTS", GameConfig.bot_difficulty.to_upper()], ["ADDRESS", NetManager.get_local_lan_ip()]]:
			draw_rect(Rect2(1, y, w - 2, UI.hair), UI.LINE)
			UI.draw_text(self, "cond", Vector2(22, y + 30), r[0], 15, UI.MUTED)
			UI.draw_text(self, "num", Vector2(22, y + 32), r[1], 23, UI.TEXT, HORIZONTAL_ALIGNMENT_RIGHT, w - 44)
			y += 46.0
		draw_rect(Rect2(1, y, w - 2, UI.hair), UI.LINE)
		if say.begins_with("COULD NOT") or say.begins_with("NO PUBLIC"):
			UI.draw_text(self, "cond", Vector2(22, y + 28), say, 16, UI.DANGER, HORIZONTAL_ALIGNMENT_LEFT, w - 44)
