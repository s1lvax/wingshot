class_name PagePlay
extends Control
## The online preview never owns the map choice. Only Solo deploys with map_id.

signal deploy
signal find_lobby(mode: String, map_id: String)
signal host
signal tutorial
signal browse
signal changed

const LEFT := 432.0
const MODES := ["snd", "ffa", "oitc", "freeplay"]
const BRIEF := {"snd": "Strikers plant the charge. Sentinels defend the two sites.",
	"ffa": "Every operator for themselves. First to %d kills wins." % WeaponDB.FFA_KILLS_TO_WIN,
	"oitc": "One bullet. Three lives. Each kill earns another round."}

var mode := "snd"
var map_id := "ribeira"
var online := true
var bots := "targets"
var bot_count := 5
var intel := false
var _intel_map := "aftermath"
var _last_comp_mode := "snd"
var _online_btn := Tile.SubTab.new("Online")
var _solo_btn := Tile.SubTab.new("Solo")
var _modes := {}
var _maps := {}
var _map_row := UI.hbox(14)
var _hero := MapView.new()
var _level: Stepper
var _kind: Stepper
var _count: Stepper
var _go := Launch.new()
var _tutorial := Tile.new("Tutorial")
var _session := UI.hbox(14)
var _lobby := Tile.new("Lobby")
var _host := Tile.new("Host")
var _plan := Tile.SubTab.new("Tactical map")
var _options := UI.hbox(6)
var _caption := UI.label("", "cap", UI.TEXT)
var _vote_note := UI.label("Vote in the lobby", "body", UI.MUTED)

func is_online() -> bool:
	return online and mode != "freeplay" and not NetManager.is_hosting and not NetManager.is_connected_client

func _ready() -> void:
	mouse_filter = Control.MOUSE_FILTER_IGNORE
	var left := UI.vbox(0)
	add_child(left)
	left.set_anchors_and_offsets_preset(Control.PRESET_LEFT_WIDE)
	left.offset_right = LEFT
	left.offset_top = 56
	left.offset_bottom = -40
	var row := UI.hbox(24)
	row.custom_minimum_size.y = 48
	left.add_child(row)
	row.add_child(UI.eyebrow("Game mode"))
	row.add_child(UI.spacer(0, true))
	_online_btn.pressed.connect(func() -> void:
		online = true
		if mode == "freeplay":
			mode = _last_comp_mode
		refresh())
	_solo_btn.pressed.connect(func() -> void:
		online = false
		refresh())
	row.add_child(_online_btn)
	row.add_child(_solo_btn)
	left.add_child(UI.spacer(25))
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
	left.add_child(UI.spacer(0, true))
	_kind = Stepper.make("Targets", [["none", "None"], ["targets", "Still"], ["moving", "Moving"], ["fighting", "Fighting"]], bots)
	_kind.picked.connect(func(v: String) -> void:
		bots = v
		refresh())
	_count = Stepper.make("Count", range(1, 10).map(func(n: int) -> Array: return [n, str(n)]), bot_count)
	_count.picked.connect(func(v: int) -> void: bot_count = v)
	_level = Stepper.make("Bots", UI.bot_levels(), GameConfig.bot_difficulty)
	_level.picked.connect(func(v: String) -> void:
		GameConfig.bot_difficulty = v
		GameConfig.save_settings())
	left.add_child(_options)
	for option: Stepper in [_kind, _count, _level]:
		option.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		_options.add_child(option)
	left.add_child(UI.spacer(14))
	_go.pressed.connect(func() -> void:
		if is_online():
			find_lobby.emit(mode, "")
		else:
			deploy.emit())
	var launch := UI.hbox(14)
	left.add_child(launch)
	_go.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	launch.add_child(_go)
	_tutorial.custom_minimum_size.x = 148
	_tutorial.pressed.connect(tutorial.emit)
	launch.add_child(_tutorial)
	_session.custom_minimum_size.y = 68
	left.add_child(_session)
	for b: Tile in [_lobby, _host]:
		b.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		b.custom_minimum_size.y = 54
		b.size_flags_vertical = Control.SIZE_SHRINK_END
		b.icon = Glyphs.of("host" if b == _host else "friends")
		b.add_theme_constant_override("icon_max_width", 22)
		_session.add_child(b)
	_lobby.pressed.connect(browse.emit)
	_host.pressed.connect(host.emit)
	var right := UI.vbox(10)
	add_child(right)
	UI.inset(right, 566, 56, 0, 40)
	_hero.size_flags_vertical = Control.SIZE_EXPAND_FILL
	right.add_child(_hero)
	var label := UI.hbox(20)
	label.custom_minimum_size.y = 48
	right.add_child(label)
	label.add_child(_caption)
	label.add_child(_vote_note)
	label.add_child(UI.spacer(0, true))
	label.add_child(_plan)
	_plan.pressed.connect(toggle_intel)
	right.add_child(_map_row)
	for m: Dictionary in UI.MAPS:
		var t := MapTile.new(m["id"], m["name"])
		t.pressed.connect(func() -> void:
			if is_online():
				_intel_map = m["id"]
				intel = true
			else:
				map_id = m["id"]
			refresh())
		_map_row.add_child(t)
		_maps[m["id"]] = t
	NetManager.connection_lost.connect(func(_r: String) -> void: set_busy(false))
	NetManager.version_mismatch.connect(func(_v: String) -> void: set_busy(false))

func open() -> void:
	intel = false
	refresh()
	_go.grab_focus.call_deferred()

func preview_id() -> String:
	return _intel_map if is_online() else map_id

func toggle_intel() -> void:
	intel = not intel
	refresh()

func busy() -> bool:
	return _go.disabled

func set_busy(on: bool) -> void:
	for button: BaseButton in [_go, _tutorial, _host, _lobby, _online_btn, _solo_btn] + _modes.values():
		button.disabled = on
	refresh()

func refresh() -> void:
	var free := mode == "freeplay"
	var public := is_online()
	_online_btn.chosen = public
	_solo_btn.chosen = not public
	_kind.visible = free
	_count.visible = free and bots != "none"
	_level.visible = not public and (not free or bots == "fighting")
	_level.set_value(GameConfig.bot_difficulty)
	_options.visible = not public
	_session.visible = public
	_tutorial.visible = not public and not NetManager.is_hosting and not NetManager.is_connected_client
	_kind.title = "" if _level.visible else "TARGETS"
	_count.title = "" if _level.visible else "COUNT"
	_level.title = "" if free else "BOTS"
	var allowed := MatchManager.maps_for_mode(mode)
	if map_id not in allowed:
		map_id = allowed[0]
	if _intel_map not in allowed:
		_intel_map = allowed[0]
	for m: String in _modes:
		_modes[m].chosen = m == mode
	for m: String in _maps:
		var tile: MapTile = _maps[m]
		tile.visible = m in allowed
		tile.preview = public
		tile.chosen = m == preview_id() and (not public or intel)
		tile.custom_minimum_size.x = 216
		tile.size_flags_horizontal = Control.SIZE_EXPAND_FILL if allowed.size() == 4 else Control.SIZE_FILL
	_caption.text = "In rotation" if public else "Map"
	_vote_note.visible = public
	_plan.text = "CLOSE MAP" if intel else "TACTICAL MAP"
	_plan.chosen = intel
	_hero.show_map(preview_id(), mode, public, intel)
	_go.text = "JOINING..." if busy() else ("QUICK JOIN" if public else "DEPLOY")
	_go.queue_redraw()
	changed.emit()

func places() -> int:
	return {"snd": 10, "ffa": WeaponDB.FFA_PLAYERS, "oitc": WeaponDB.FFA_PLAYERS}.get(mode, 1 + (bot_count if bots != "none" else 0))

static func note(m: String) -> String:
	match m:
		"snd": return "5 V 5     FIRST TO %d" % MatchManager.ROUNDS_TO_WIN
		"ffa": return "%d PLAYERS     FIRST TO %d" % [WeaponDB.FFA_PLAYERS, WeaponDB.FFA_KILLS_TO_WIN]
		"oitc": return "1 BULLET     3 LIVES"
		"tutorial": return "%d STAGES" % TutorialFlow.STAGES.size()
	return "NO CLOCK     ALL WEAPONS"

## Draws a picture over a box, filling it; `at` says which part stays when it does not fit.
static func draw_cover(ci: CanvasItem, pic: Texture2D, r: Rect2, col: Color, at: Vector2 = Vector2(0.5, 0.5), zoom: float = 1.0) -> void:
	if pic == null:
		return
	var ps := pic.get_size()
	var k := maxf(r.size.x / ps.x, r.size.y / ps.y) * zoom
	ci.draw_texture_rect_region(pic, r, Rect2((ps - r.size / k) * at, r.size / k), col)

class Launch extends Tile:
	func _init() -> void:
		super("Quick join", true)
		alignment = HORIZONTAL_ALIGNMENT_LEFT
		custom_minimum_size.y = 78
		add_theme_font_size_override("font_size", 34)
		get_theme_stylebox("normal").content_margin_left = 28
	func _draw() -> void:
		if disabled:
			return
		if text == "QUICK JOIN":
			draw_rect(Rect2(210, 26, UI.hair, 26), Color(UI.ON_ACCENT, 0.4))
			Glyphs.draw(self, "signal", Vector2(238, 39), 19, UI.ON_ACCENT)
			UI.draw_text(self, "bold", Vector2(256, 45), "EU", 18, UI.ON_ACCENT)
		Glyphs.draw(self, "fast", Vector2(size.x - 42, 39), 29, UI.ON_ACCENT)

class ModeTile extends Tile:
	var id := ""
	func _init(p_id: String) -> void:
		super()
		id = p_id
		glass.hide()
		custom_minimum_size.y = 96
	func _draw() -> void:
		UI.rail(self, size, chosen, has_focus())
		var ink := UI.ACCENT if chosen else UI.MUTED
		_mark(Vector2(45, 48), ink)
		UI.draw_text(self, "head", Vector2(92, 45), UI.mode_name(id).to_upper(), 31, UI.TEXT if chosen or has_focus() else UI.MUTED)
		UI.draw_text(self, "body", Vector2(93, 72), PagePlay.note(id), 16, UI.MUTED)
		if chosen:
			Glyphs.draw(self, "next", Vector2(size.x - 25, 48), 20, ink)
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
	var preview := false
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
		if chosen and not preview:
			draw_chosen(24)
		elif preview:
			Glyphs.draw(self, "map", Vector2(size.x - 22, 21), 19, UI.TEXT)

# ------------------------------------------------------------------ the map, large: its picture, its name, its plan
class MapView extends Control:
	var _map: UIMap
	var _mode := ""
	var _online := false
	var _intel := false
	func _init() -> void:
		mouse_filter = Control.MOUSE_FILTER_IGNORE
	func show_map(id: String, mode: String, online: bool, intel: bool) -> void:
		_map = UIMap.of(id)
		_mode = mode
		_online = online
		_intel = intel
		queue_redraw()
	func _draw() -> void:
		if _map == null:
			return
		var h := size.y
		var w := size.x
		if _intel:
			draw_rect(Rect2(Vector2.ZERO, size), Color("#0b1219f5"))
			UI.outline(self, Rect2(Vector2.ZERO, size), UI.LINE_HI)
			UI.draw_text(self, "cond", Vector2(38, 65), _map.sector.to_upper(), 16, UI.ACCENT)
			UIData.draw_fit(self, "stencil", Vector2(36, 144), _map.title.to_upper(), 66, UI.TEXT, w * 0.45)
			draw_multiline_string(UI.font("body"), Vector2(38, 185), _map.description, HORIZONTAL_ALIGNMENT_LEFT, w * 0.41, 18, 5, UI.MUTED)
			var m := _map.bounds_max - _map.bounds_min
			UI.draw_text(self, "data", Vector2(38, h - 92), "%d x %d M" % [m.x, m.y], 15, UI.MUTED)
			if _mode == "snd":
				for i in _map.sites.size():
					UIData.draw_fit(self, "bold", Vector2(38 + i * w * 0.22, h - 49), str(_map.sites[i]["name"]), 16, UI.ACCENT, w * 0.21)
			_plan(Rect2(w * 0.5, 28, w * 0.46, h - 56))
		else:
			var title := UI.mode_name(_mode) if _online else _map.title
			var y := h - (70 if _online else 34)
			UI.draw_text_sh(self, "cond", Vector2(3, y - 120), "DECREE 09     /     EU OFFICIAL" if _online else _map.sector.to_upper(), 17, UI.ACCENT_HI)
			UIData.draw_fit(self, "stencil", Vector2(0, y), title.to_upper(), 106 if _online else 124, UI.TEXT, w - 4)
			if _online:
				UI.draw_text_sh(self, "body", Vector2(3, h - 25), BRIEF[_mode], 20, UI.TEXT)
		draw_rect(Rect2(0, h - UI.hair, w, UI.hair), UI.LINE_HI)
	func _plan(box: Rect2) -> void:
		if _map.plan == null:
			return
		var ps := _map.plan.get_size()
		var k := minf(box.size.x / ps.x, box.size.y / ps.y)
		var r := Rect2(box.get_center() - ps * k * 0.5, ps * k)
		draw_texture_rect(_map.plan, r, false)
		if _mode == "snd":
			for site: Dictionary in _map.sites:
				var pos := r.position + _map.to_plan(site["center"]) * k
				draw_circle(pos, 14, UI.ACCENT)
				UI.draw_text(self, "head", pos + Vector2(-14, 8), site["id"], 21, UI.ON_ACCENT, HORIZONTAL_ALIGNMENT_CENTER, 28)
