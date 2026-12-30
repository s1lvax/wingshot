class_name PagePlay
extends Control
## What to play and where: four modes and who is in at the left, the map as large as it goes, and one amber button.

signal deploy
signal find_lobby(mode: String, map_id: String)

const LEFT := 420.0
const MODES := ["snd", "ffa", "oitc", "freeplay"]

var mode := "snd"
var map_id := "ribeira"
var online := true
var bots := "targets" # Free Play: what they do, and how many
var bot_count := 5

var _last_comp_mode := "snd"
var _scope_row: HBoxContainer
var _online_btn: Tile.SubTab
var _solo_btn: Tile.SubTab
var _modes: Dictionary = {}
var _maps: Dictionary = {}
var _map_row: HBoxContainer
var _hero := MapView.new()
var _level: Stepper
var _kind: Stepper
var _count: Stepper
var _who := Roster.new()
var _go := Tile.new("Find Lobby", true)
var _busy := false

func is_online() -> bool:
	return online and mode != "freeplay" and not NetManager.is_hosting and not NetManager.is_connected_client

func _ready() -> void:
	mouse_filter = Control.MOUSE_FILTER_IGNORE
	var left := UI.vbox(8)
	add_child(left)
	left.set_anchors_and_offsets_preset(Control.PRESET_LEFT_WIDE)
	left.offset_right = LEFT
	_scope_row = UI.hbox(8)
	left.add_child(_scope_row)
	_online_btn = Tile.SubTab.new("Online")
	_online_btn.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	_online_btn.custom_minimum_size.y = 44
	_online_btn.pressed.connect(func() -> void:
		online = true
		if mode == "freeplay":
			mode = _last_comp_mode
		refresh())
	_scope_row.add_child(_online_btn)
	_solo_btn = Tile.SubTab.new("Solo")
	_solo_btn.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	_solo_btn.custom_minimum_size.y = 44
	_solo_btn.pressed.connect(func() -> void:
		online = false
		refresh())
	_scope_row.add_child(_solo_btn)
	for m: String in MODES:
		var t := ModeTile.new(m)
		t.locked = not UI.has_mode(m)
		t.pressed.connect(func() -> void:
			if not t.locked:
				if m != "freeplay":
					_last_comp_mode = m
				mode = m
				refresh())
		left.add_child(t)
		_modes[m] = t
	left.add_child(UI.spacer(2))
	_kind = Stepper.make("Targets", [["none", "None"], ["targets", "Still"], ["moving", "Moving"], ["fighting", "Fighting"]], bots)
	_kind.picked.connect(func(v: String) -> void:
		bots = v
		refresh())
	left.add_child(_kind)
	_count = Stepper.make("Count", range(1, 10).map(func(n: int) -> Array: return [n, str(n)]), bot_count)
	_count.picked.connect(func(v: int) -> void:
		bot_count = v
		refresh())
	left.add_child(_count)
	_level = Stepper.make("Bots", UI.bot_levels(), GameConfig.bot_difficulty)
	_level.picked.connect(func(v: String) -> void:
		GameConfig.bot_difficulty = v
		GameConfig.save_settings())
	left.add_child(_level)
	_who.size_flags_vertical = Control.SIZE_EXPAND_FILL
	left.add_child(_who)
	var right := UI.vbox(12)
	add_child(right)
	UI.full(right)
	right.offset_left = LEFT + 20
	_hero.size_flags_vertical = Control.SIZE_EXPAND_FILL
	right.add_child(_hero)
	_map_row = UI.hbox(12)
	right.add_child(_map_row)
	for m: Dictionary in UI.MAPS:
		var t := MapTile.new(m["id"], m["name"])
		t.focus_entered.connect(func() -> void: _hero.show_map(m["id"], mode))
		t.focus_exited.connect(func() -> void:
			if is_online() or NetManager.is_connected_client:
				_hero.show_online(mode)
			else:
				_hero.show_map(map_id, mode))
		t.pressed.connect(func() -> void:
			map_id = m["id"]
			refresh())
		_map_row.add_child(t)
		_maps[m["id"]] = t
	_go.custom_minimum_size.y = 78
	_go.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	_go.add_theme_font_override("font", UI.font("stencil"))
	_go.add_theme_font_size_override("font_size", 42)
	_go.pressed.connect(func() -> void:
		if is_online():
			find_lobby.emit(mode, "")
		else:
			deploy.emit())
	right.add_child(_go)
	NetManager.peer_list_changed.connect(refresh)
	NetManager.connection_lost.connect(func(_r: String) -> void: set_busy(false))
	NetManager.version_mismatch.connect(func(_v: String) -> void: set_busy(false))

func open() -> void:
	refresh()
	if _scope_row.visible:
		Motion.enter(_scope_row, 0.02, Vector2(-26, 0))
	var i := 0
	for m: String in _modes:
		Motion.enter(_modes[m], 0.03 + 0.025 * i, Vector2(-26, 0))
		i += 1
	Motion.enter(_who, 0.14, Vector2(-26, 0))
	Motion.enter(_hero, 0.05, Vector2(0, 18))
	_hero.play_in()
	if _map_row.visible:
		i = 0
		for m: String in _maps:
			Motion.enter(_maps[m], 0.10 + 0.025 * i, Vector2(0, 18))
			i += 1
	Motion.enter(_go, 0.16, Vector2(0, 18))
	_go.grab_focus.call_deferred()

func set_busy(on: bool) -> void:
	_busy = on
	refresh()

func refresh() -> void:
	var free := mode == "freeplay"
	var on_mm := is_online()
	var net_client := NetManager.is_connected_client
	_scope_row.visible = not NetManager.is_hosting and not net_client
	_online_btn.chosen = on_mm
	_solo_btn.chosen = not on_mm
	_kind.visible = free
	_count.visible = free and bots != "none"
	_level.visible = (not on_mm and not net_client) and (not free or bots == "fighting")
	_level.set_value(GameConfig.bot_difficulty)
	_map_row.visible = not on_mm and not net_client
	var allowed := MatchManager.maps_for_mode(mode)
	if not map_id in allowed:
		map_id = allowed[0]
	for m: String in _modes:
		(_modes[m] as ModeTile).chosen = m == mode
	for m: String in _maps:
		(_maps[m] as MapTile).visible = m in allowed
		(_maps[m] as MapTile).chosen = m == map_id
	if on_mm or net_client:
		_hero.show_online(mode)
	else:
		_hero.show_map(map_id, mode)
	_who.online = on_mm
	_who.mode = mode
	_who.places = places()
	_who.queue_redraw()
	_go.text = "WAITING FOR HOST" if net_client else ("FINDING LOBBY..." if _busy else ("FIND LOBBY" if on_mm else "DEPLOY"))

func places() -> int:
	return {"snd": 10, "ffa": WeaponDB.FFA_PLAYERS, "oitc": WeaponDB.FFA_PLAYERS}.get(mode, 1 + (bot_count if bots != "none" else 0))

static func note(m: String) -> String:
	match m:
		"snd": return "5 V 5     FIRST TO %d" % MatchManager.ROUNDS_TO_WIN
		"ffa": return "%d PLAYERS     FIRST TO %d" % [WeaponDB.FFA_PLAYERS, WeaponDB.FFA_KILLS_TO_WIN]
		"oitc": return "1 BULLET     3 LIVES"
	return "NO CLOCK     ALL WEAPONS"

## Draws a picture over a box, filling it; `at` says which part stays when it does not fit.
static func draw_cover(ci: CanvasItem, pic: Texture2D, r: Rect2, col: Color, at: Vector2 = Vector2(0.5, 0.5), zoom: float = 1.0) -> void:
	if pic == null:
		return
	var ps := pic.get_size()
	var k := maxf(r.size.x / ps.x, r.size.y / ps.y) * zoom
	ci.draw_texture_rect_region(pic, r, Rect2((ps - r.size / k) * at, r.size / k), col)

# ------------------------------------------------------------------ a mode
class ModeTile extends Tile:
	var id := ""
	func _init(p_id: String) -> void:
		super()
		id = p_id
		custom_minimum_size.y = 74
	func _draw() -> void:
		var on := has_focus() or chosen
		var a := 0.4 if locked else 1.0
		_mark(Vector2(52, size.y * 0.5), Color(UI.TEXT, (1.0 if on else 0.6) * a))
		UI.draw_text(self, "head", Vector2(104, size.y * 0.5 + 2), UI.mode_name(id).to_upper(), 29, Color(UI.TEXT, (1.0 if on else 0.82) * a))
		UI.draw_text(self, "cond", Vector2(105, size.y * 0.5 + 24), PagePlay.note(id), 14, Color(UI.MUTED, a))
		if chosen:
			draw_rect(Rect2(0, 0, 4, size.y), UI.ACCENT)
	## Two fives facing each other; one against all; a single bullet; a road without an end.
	func _mark(c: Vector2, ink: Color) -> void:
		match id:
			"snd":
				for i in 5:
					var y := c.y - 22.0 + i * 11.0
					var x := 8.0 + absf(i - 2.0) * 5.0
					for s: Array in [[-1.0, UI.ATK], [1.0, UI.DEF]]:
						draw_colored_polygon(PackedVector2Array([Vector2(c.x + s[0] * x, y), Vector2(c.x + s[0] * (x + 11), y - 4), Vector2(c.x + s[0] * (x + 11), y + 4)]), Color(s[1], ink.a))
			"ffa":
				for i in 12:
					var d := Vector2.from_angle(TAU * i / 12.0)
					draw_line(c + d * 17.0, c + d * 25.0, ink, 2.0, true)
				draw_colored_polygon(PackedVector2Array([c + Vector2(0, -8), c + Vector2(7, 6), c + Vector2(0, 2), c + Vector2(-7, 6)]), ink)
			"oitc":
				draw_rect(Rect2(c.x - 6, c.y - 4, 12, 22), ink)
				draw_rect(Rect2(c.x - 7, c.y + 20, 14, 4), ink)
				draw_colored_polygon(PackedVector2Array([c + Vector2(-5, -6), c + Vector2(-3, -17), c + Vector2(0, -25), c + Vector2(3, -17), c + Vector2(5, -6)]), ink)
				for s: float in [-1.0, 1.0]:
					draw_rect(Rect2(c.x + s * 20.0 - 4, c.y - 4, 8, 28), Color(ink, 0.22 * ink.a))
			_:
				var road := PackedVector2Array()
				for i in 49:
					var t := TAU * i / 48.0
					var k := 25.0 / (1.0 + sin(t) * sin(t))
					road.append(c + Vector2(cos(t) * k, sin(t) * cos(t) * k * 1.2))
				draw_polyline(road, ink, 3.0, true)

# ------------------------------------------------------------------ a map, small
class MapTile extends Tile:
	var id := ""
	var title := ""
	func _init(p_id: String, p_title: String) -> void:
		super()
		id = p_id
		title = p_title.to_upper()
		custom_minimum_size.y = 104
		size_flags_horizontal = Control.SIZE_EXPAND_FILL
		texture_filter = CanvasItem.TEXTURE_FILTER_LINEAR_WITH_MIPMAPS
	func _draw() -> void:
		var on := has_focus()
		var lit := 1.0 if on else (0.85 if chosen else 0.65)
		PagePlay.draw_cover(self, UI.map_pic(id), Rect2(2, 2, size.x - 4, size.y - 4), Color(lit, lit, lit), Vector2(0.5, 0.45))
		UI.draw_fade_up(self, Rect2(2, size.y - 64, size.x - 4, 62), Color(0.02, 0.023, 0.028, 0.92))
		UI.draw_text(self, "head", Vector2(16, size.y - 15), title, 28, UI.TEXT if on or chosen else Color(UI.TEXT, 0.75))
		if chosen:
			draw_chosen(24)

# ------------------------------------------------------------------ the map, large: its picture, its name, its plan
class MapView extends Control:
	var _map: UIMap
	var _mode := ""
	var _online := false
	var _pic: Texture2D
	var _old: Texture2D
	var _t := 1.0:
		set(v):
			_t = v
			queue_redraw()
	func _init() -> void:
		mouse_filter = Control.MOUSE_FILTER_IGNORE
		texture_filter = CanvasItem.TEXTURE_FILTER_LINEAR_WITH_MIPMAPS
	func show_online(p_mode: String) -> void:
		if _online and _mode == p_mode:
			queue_redraw()
			return
		_online = true
		_mode = p_mode
		_map = null
		play_in()
	func show_map(id: String, mode: String) -> void:
		if not _online and _map != null and _map.id == id:
			_mode = mode
			queue_redraw()
			return
		_online = false
		_mode = mode
		_old = _pic
		_pic = UI.map_pic(id)
		_map = UIMap.of(id)
		play_in()
	func play_in() -> void:
		_t = 1.0
		if not Motion.still():
			_t = 0.0
			Motion.tween(self, "t").tween_property(self, "_t", 1.0, 0.42)
	func _draw() -> void:
		var w := size.x
		var h := size.y
		if _online:
			var allowed := MatchManager.maps_for_mode(_mode)
			var shown_maps: Array = UI.MAPS.filter(func(m: Dictionary) -> bool: return m["id"] in allowed)
			var count := shown_maps.size()
			var gap := 3.0
			var pw := (w - gap * float(count - 1)) / float(count)
			var deep := Color(0.018, 0.021, 0.026, 1.0)
			draw_rect(Rect2(Vector2.ZERO, size), deep)
			var a := clampf(_t * 2.5, 0.0, 1.0)
			var top_dark := Color(0.018, 0.021, 0.026, 0.72)
			var top_clear := Color(0.018, 0.021, 0.026, 0.0)
			for i in count:
				var m: Dictionary = shown_maps[i]
				var px := float(i) * (pw + gap)
				PagePlay.draw_cover(self, UI.map_pic(m["id"]), Rect2(px, 0, pw, h), Color(0.86, 0.86, 0.86, a), Vector2(0.5, 0.45))
			draw_polygon(PackedVector2Array([Vector2(0, 0), Vector2(w, 0), Vector2(w, 72), Vector2(0, 72)]), PackedColorArray([top_dark, top_dark, top_clear, top_clear]))
			for i in count:
				var m: Dictionary = shown_maps[i]
				var px := float(i) * (pw + gap)
				UIData.draw_fit(self, "cond", Vector2(px + 14, 28), "%02d   %s" % [i + 1, str(m["name"]).to_upper()], 14, Color(UI.TEXT, 0.82 * a), pw - 28)
			UI.draw_fade_up(self, Rect2(0, maxf(0.0, h - 270.0), w, minf(270.0, h)), Color(0.018, 0.021, 0.026, 0.96))
			UIData.draw_fit(self, "stencil", Vector2(24, h - 58), Motion.scramble(UI.mode_name(_mode).to_upper(), _t * 1.8), 116, UI.TEXT, w - 48)
			var online_sub := "ONLINE LOBBY   ·   MAP VOTED IN LOBBY   ·   AUTO-ROTATION"
			UIData.draw_fit(self, "cond", Vector2(28, h - 24), online_sub, 17, UI.ACCENT, w - 56)
			return
		if _map == null:
			return
		var sheet := Rect2(Vector2.ZERO, size)
		if _t < 1.0:
			PagePlay.draw_cover(self, _old, sheet, Color(0.92, 0.92, 0.92))
		PagePlay.draw_cover(self, _pic, sheet, Color(0.92, 0.92, 0.92, clampf(_t * 2.5, 0.0, 1.0)))
		var deep := Color(0.018, 0.021, 0.026, 0.94)
		UI.draw_fade_up(self, Rect2(0, h - 260, w, 260), deep)
		UI.draw_fade(self, Rect2(w * 0.52, 0, w * 0.48, h), Color(deep, 0.86), true)
		var name := _map.title.to_upper()
		if _map.sector != "":
			UI.draw_text(self, "cond", Vector2(28, h - 190), Motion.scramble(_map.sector, _t * 1.8), 15, UI.ACCENT)
		UI.draw_text(self, "stencil", Vector2(24, h - 58), Motion.scramble(name, _t * 1.8), 150, UI.TEXT)
		var m := _map.bounds_max - _map.bounds_min
		UI.draw_text(self, "cond", Vector2(30, h - 24), UI.mode_name(_mode).to_upper(), 19, UI.TEXT)
		UI.draw_text(self, "data", Vector2(46 + UI.text_w("cond", UI.mode_name(_mode).to_upper(), 19), h - 25), "%d X %d M" % [int(m.x), int(m.y)], 12, Color(UI.TEXT, 0.55))
		_plan(Rect2(w - 24 - w * 0.33, 24, w * 0.33, h - 48))
	## The ground plan comes in from the top behind a bright line; the bomb sites land on it.
	func _plan(box: Rect2) -> void:
		var ps := _map.plan.get_size()
		var k := minf(box.size.x / ps.x, box.size.y / ps.y)
		var r := Rect2(box.get_center() - ps * k * 0.5, ps * k)
		var in_t := clampf(_t * 1.4 - 0.2, 0.0, 1.0)
		var cut := ps.y * in_t
		draw_texture_rect_region(_map.plan, Rect2(r.position, Vector2(r.size.x, r.size.y * in_t)), Rect2(0, 0, ps.x, cut), Color(1.0, 0.98, 0.93, 0.8))
		if in_t < 1.0:
			draw_rect(Rect2(r.position.x, r.position.y + r.size.y * in_t, r.size.x, 2), Color(UI.ACCENT, 0.9))
		if _mode != "snd":
			return
		for s: Dictionary in _map.sites:
			var c := r.position + _map.to_plan(s["center"]) * k
			var land := clampf(_t * 4.0 - 3.0, 0.0, 1.0)
			var half := 15.0 + 14.0 * (1.0 - land)
			draw_rect(Rect2(c - Vector2(half, half), Vector2(half, half) * 2.0), Color(UI.INK, 0.85 * land))
			UI.draw_ticks(self, Rect2(c - Vector2(half, half), Vector2(half, half) * 2.0), Color(UI.TEXT, land), 7.0, 1.5)
			UI.draw_text(self, "head", Vector2(c.x - 15, c.y + 9), str(s["id"]), 25, Color(UI.TEXT, land), HORIZONTAL_ALIGNMENT_CENTER, 30)

# ------------------------------------------------------------------ who is in
class Roster extends Control:
	var places := 10
	var online := false
	var mode := "snd"
	var _glass := Glass.make(0, 0.74, 14.0)
	func _init() -> void:
		mouse_filter = Control.MOUSE_FILTER_IGNORE
		custom_minimum_size.y = 120
		_glass.show_behind_parent = true
		add_child(_glass)
		UI.full(_glass)
	func _draw() -> void:
		var w := size.x
		if online:
			UI.draw_text(self, "cond", Vector2(20, 30), "ONLINE LOBBY", 15, UI.MUTED)
			UI.draw_num(self, "num", Vector2(20, 31), "%d SLOTS" % places, 19, UI.TEXT, HORIZONTAL_ALIGNMENT_RIGHT, w - 40)
			draw_rect(Rect2(1, 44, w - 2, UI.hair), UI.LINE)
			var y := 44.0
			for r: Array in [["MAP", "LOBBY VOTE", UI.ACCENT], ["ROTATION", "AUTO AFTER MATCH", UI.TEXT], ["SERVERS", "EU OFFICIAL", UI.TEXT]]:
				if y + 32.0 > size.y:
					break
				UI.draw_text(self, "cond", Vector2(20, y + 27), r[0], 14, UI.MUTED)
				var val := str(r[1])
				var vw := minf(UI.text_w("cond", val, 15), w - 130.0)
				UIData.draw_fit(self, "cond", Vector2(w - 20.0 - vw, y + 27), val, 15, r[2], vw)
				y += 42.0
				draw_rect(Rect2(1, y, w - 2, UI.hair), UI.LINE)
			return
		var people: Array = [GameConfig.player_name]
		for id: int in NetManager.connected_peers:
			if id != 1 or not NetManager.is_hosting:
				people.append(str(NetManager.connected_peers[id].get("name", "Player")))
		UI.draw_text(self, "cond", Vector2(20, 30), "PLAYERS", 15, UI.MUTED)
		UI.draw_num(self, "num", Vector2(20, 31), str(places), 21, UI.TEXT, HORIZONTAL_ALIGNMENT_RIGHT, w - 40)
		draw_rect(Rect2(1, 44, w - 2, UI.hair), UI.LINE)
		var rows := int((size.y - 50.0) / 44.0)
		var y := 44.0
		for i in mini(people.size(), rows - 1):
			var me := i == 0
			if me:
				var r := UIData.level()
				UI.draw_fade(self, Rect2(1, y + 1, w - 2, 43), Color(UI.TEXT, 0.09), false)
				Badges.draw_tier(self, r["tier"], Vector2(38, y + 22), 17)
				UI.draw_text(self, "cond", Vector2(0, y + 28), "%s  %d" % [str(r["title"]).to_upper(), r["level"]], 15, Badges.TIERS[r["tier"]][2], HORIZONTAL_ALIGNMENT_RIGHT, w - 20)
			else:
				Icons.draw(self, "diamond", Vector2(33, y + 22), 10, UI.TEXT)
			UIData.draw_fit(self, "head", Vector2(66, y + 30), str(people[i]).to_upper(), 23, UI.TEXT, 192)
			y += 44.0
			draw_rect(Rect2(1, y, w - 2, UI.hair), UI.LINE)
		var bots := maxi(places - people.size(), 0)
		if bots > 0:
			for i in 3:
				Icons.draw(self, "diamond_o", Vector2(24 + i * 9.0, y + 22), 10, Color(UI.TEXT, 0.5))
			UI.draw_text(self, "head", Vector2(66, y + 30), "BOTS", 23, Color(UI.TEXT, 0.6))
			UI.draw_num(self, "num", Vector2(0, y + 30), str(bots), 21, Color(UI.TEXT, 0.6), HORIZONTAL_ALIGNMENT_RIGHT, w - 20)
