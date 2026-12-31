class_name SettingsPanel
extends Control
## Settings, used as is by the main menu and the pause menu: the sections at the left, one row for each setting.
## Every change is applied and saved at once.

const SECTIONS := ["Video", "Controls", "Keys", "Audio", "Game", "Credits"]
const LEFT := 214.0
const CREDITS := [["ANNOUNCER", "MAJOR", ""], ["VOICES", "ENGLISH   PORTUGUÊS", ""], ["ENGINE", "GODOT", "MIT"],
		["TYPE", "BIG SHOULDERS   ARCHIVO   B612 MONO", "OFL"], ["OBJECTS", "POLY HAVEN   AMBIENTCG", "CC0"], ["SOUND", "BIGSOUNDBANK   PDSOUNDS", "CC0"]]

var _items: Array[NavItem] = []
var _pages: Array[Control] = []
var _current := -1
var _rebinding := ""
var _rebind_btn: KeyRow
var _keys_by: Dictionary = {}

func _ready() -> void:
	mouse_filter = Control.MOUSE_FILTER_IGNORE
	var list := UI.vbox(6)
	add_child(list)
	for i in SECTIONS.size():
		var b := NavItem.new(SECTIONS[i], true, LEFT)
		b.focus_entered.connect(func() -> void:
			if not b.by_mouse:
				show_section(i))
		b.pressed.connect(show_section.bind(i))
		list.add_child(b)
		_items.append(b)
	for build: Callable in [_video, _controls, _keys, _audio, _game, _credits]:
		var page := UI.vbox(5)
		add_child(page)
		page.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
		page.offset_left = LEFT + 24
		page.visible = false
		_pages.append(page)
		build.call(page)
	show_section(0)

func show_section(i: int) -> void:
	if i == _current:
		return
	_current = i
	for k in _pages.size():
		_pages[k].visible = k == i
		_items[k].chosen = k == i
	if is_visible_in_tree():
		play_in()

## The rows of the open section arrive one after the other.
func play_in() -> void:
	var first := _pages[_current].get_child(0)
	var rows: Control = first.get_child(0) if first is ScrollContainer and first.get_child_count() > 0 else (first if first is GridContainer else _pages[_current])
	Motion.cascade(rows, 0.0, 0.014, Vector2(22, 0))

func _credits(page: Control) -> void:
	page.add_child(UI.label("Wingshot", "h1"))
	page.add_child(UI.label("Decree 09   /   " + Boot.version(), "cap", UI.ACCENT))
	page.add_child(UI.spacer(26))
	for entry: Array in CREDITS:
		var row := UI.hbox(16)
		row.custom_minimum_size.y = 55
		var field := UI.label(entry[0], "cap")
		field.custom_minimum_size.x = 140
		row.add_child(field)
		row.add_child(UI.label(entry[1], "h3"))
		row.add_child(UI.spacer(0, true))
		row.add_child(UI.label(entry[2], "cap"))
		page.add_child(row)

func first_focus() -> Control:
	return _items[_current]

func _slider(page: Control, title: String, from: float, to: float, step: float, current: float, fmt: Callable, apply: Callable) -> void:
	var s := Slide.make(title, from, to, step, current, fmt)
	s.changed.connect(func(x: float) -> void:
		apply.call(x)
		GameConfig.save_settings())
	page.add_child(s)

func _choice(page: Control, title: String, options: Array, current: Variant, apply: Callable) -> void:
	var st := Choice.new()
	st.title = title.to_upper()
	st.options = options
	st.custom_minimum_size.y = 56
	st.set_value(current)
	st.picked.connect(func(x: Variant) -> void:
		apply.call(x)
		GameConfig.save_settings())
	page.add_child(st)

## One of a few, as a row of this panel: the same letters, height and right-hand column as the sliders beside it.
class Choice extends Stepper:
	func _zone() -> float:
		return size.x - Slide.WORDS - 18.0 - minf(Slide.RAIL, size.x * 0.42)
	func _draw() -> void:
		var on := has_focus()
		var y := size.y * 0.5
		var a := _zone()
		var b := size.x - 20.0
		UIData.draw_fit(self, "head", Vector2(20, y + 8), title, 23, UI.TEXT if on else Color(UI.TEXT, 0.78), a - 36.0)
		for side: float in [-1.0, 1.0]:
			var x := (a + 7.0 if side < 0.0 else b - 7.0) + (_kick * 4.0 if side * _kick > 0.0 else 0.0)
			draw_polyline(PackedVector2Array([Vector2(x, y - 7), Vector2(x + 7 * side, y), Vector2(x, y + 7)]), UI.ACCENT if on else UI.MUTED, 2, true)
		if not options.is_empty():
			UIData.draw_fit(self, "head", Vector2(a + 20, y + 8), str(options[index][1]).to_upper(), 23, UI.TEXT, b - a - 40.0, HORIZONTAL_ALIGNMENT_CENTER)

# ---------- the sections ----------

func _video(page: Control) -> void:
	var sharp := func(x: float) -> String: return "%d%%" % int(round(x * 100.0))
	var fine := Slide.make("Render scale", 0.5, 1.0, 0.01, GameConfig.render_scale, sharp)
	_choice(page, "Quality", Atmosphere.QUALITY_LEVELS.map(func(q: String) -> Array: return [q, q]), GameConfig.graphics_quality, func(x: String) -> void:
		GameConfig.graphics_quality = x
		GameConfig.render_scale = Atmosphere.preset_render_scale(x)
		fine.value = GameConfig.render_scale
		fine.queue_redraw())
	fine.changed.connect(func(x: float) -> void:
		GameConfig.render_scale = x
		GameConfig.save_settings())
	page.add_child(fine)
	_choice(page, "AMD FSR", [["off", "Off"], ["fsr2", "FSR 2.2"], ["fsr1", "FSR 1.0"]], GameConfig.upscaler, func(x: String) -> void:
		GameConfig.upscaler = x
		if x == "fsr1" and GameConfig.render_scale >= 0.99:
			GameConfig.render_scale = 0.77
			fine.value = GameConfig.render_scale
			fine.queue_redraw())
	_slider(page, "FSR sharpness", 0.0, 1.0, 0.05, GameConfig.fsr_sharpness, sharp, func(x: float) -> void: GameConfig.fsr_sharpness = x)
	_slider(page, "Field of view", 75, 110, 1, GameConfig.base_fov, func(x: float) -> String: return "%d°" % int(x), func(x: float) -> void: GameConfig.base_fov = x)
	var full := DisplayServer.window_get_mode() in [DisplayServer.WINDOW_MODE_FULLSCREEN, DisplayServer.WINDOW_MODE_EXCLUSIVE_FULLSCREEN]
	_choice(page, "Display", [[false, "Window"], [true, "Full screen"]], full, func(x: bool) -> void:
		DisplayServer.window_set_mode(DisplayServer.WINDOW_MODE_FULLSCREEN if x else DisplayServer.WINDOW_MODE_MAXIMIZED)
		UIPrefs.set_video("full", x))
	_choice(page, "FPS limit", [[60, "60"], [120, "120"], [144, "144"], [165, "165"], [240, "240"], [360, "360"], [0, "Unlimited"]], GameConfig.fps_limit, func(x: int) -> void: GameConfig.fps_limit = x)
	_choice(page, "V-sync", [[DisplayServer.VSYNC_DISABLED, "Off"], [DisplayServer.VSYNC_MAILBOX, "Fast"], [DisplayServer.VSYNC_ADAPTIVE, "Adaptive"], [DisplayServer.VSYNC_ENABLED, "On"]], DisplayServer.window_get_vsync_mode(), func(x: int) -> void:
		DisplayServer.window_set_vsync_mode(x)
		UIPrefs.set_video("vsync", x))
	_choice(page, "Reduce motion", [[false, "Off"], [true, "On"]], UIPrefs.reduce_motion, func(x: bool) -> void: UIPrefs.set_reduce_motion(x))
	_choice(page, "Static cosmetics", [[false, "Off"], [true, "On"]], UIPrefs.static_cosmetics, func(x: bool) -> void: UIPrefs.set_static_cosmetics(x))

func _controls(page: Control) -> void:
	var pct := func(x: float) -> String: return "%d%%" % int(round(x * 100.0))
	_slider(page, "Mouse sensitivity", 0.0006, 0.006, 0.0001, GameConfig.mouse_sensitivity, func(x: float) -> String: return "%.2f" % (x / 0.0022), func(x: float) -> void: GameConfig.mouse_sensitivity = x)
	_slider(page, "Scoped sensitivity", 0.2, 1.0, 0.01, GameConfig.ads_sensitivity_mult, pct, func(x: float) -> void: GameConfig.ads_sensitivity_mult = x)
	_slider(page, "Controller sens", 1.0, 7.0, 0.1, GameConfig.controller_sensitivity, func(x: float) -> String: return "%.1f" % x, func(x: float) -> void: GameConfig.controller_sensitivity = x)
	_slider(page, "Controller ADS", 0.2, 1.0, 0.01, GameConfig.controller_ads_mult, pct, func(x: float) -> void: GameConfig.controller_ads_mult = x)
	_slider(page, "Stick deadzone", 0.05, 0.35, 0.01, GameConfig.controller_deadzone, pct, func(x: float) -> void: GameConfig.controller_deadzone = x)
	_choice(page, "Invert look Y", [[false, "Off"], [true, "On"]], GameConfig.controller_invert_y, func(x: bool) -> void: GameConfig.controller_invert_y = x)
	_choice(page, "Vibration", [[true, "On"], [false, "Off"]], GameConfig.controller_vibration, func(x: bool) -> void: GameConfig.controller_vibration = x)

func _keys(page: Control) -> void:
	var scroll := ScrollContainer.new()
	scroll.size_flags_vertical = Control.SIZE_EXPAND_FILL
	scroll.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	scroll.horizontal_scroll_mode = ScrollContainer.SCROLL_MODE_DISABLED
	scroll.vertical_scroll_mode = ScrollContainer.SCROLL_MODE_AUTO
	scroll.follow_focus = true
	page.add_child(scroll)
	var grid := GridContainer.new()
	grid.columns = 2
	grid.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	grid.add_theme_constant_override("h_separation", 10)
	grid.add_theme_constant_override("v_separation", 6)
	scroll.add_child(grid)
	for b: Array in UIPrefs.BINDABLE:
		if not InputMap.has_action(b[0]):
			continue
		var row := KeyRow.new(b[1], b[0])
		row.pressed.connect(_start_rebind.bind(row))
		_keys_by[b[0]] = row
		grid.add_child(row)
	var reset := KeyRow.new("Reset all", "")
	reset.pressed.connect(func() -> void:
		UIPrefs.reset_keys()
		for k: KeyRow in _keys_by.values():
			k.queue_redraw())
	grid.add_child(reset)

func _audio(page: Control) -> void:
	var pct := func(x: float) -> String: return "%d" % int(round(x * 100.0))
	_slider(page, "Master", 0, 1, 0.01, GameConfig.master_volume, pct, func(x: float) -> void: GameConfig.master_volume = x)
	_slider(page, "Effects", 0, 1, 0.01, GameConfig.sfx_volume, pct, func(x: float) -> void: GameConfig.sfx_volume = x)
	_slider(page, "Voices", 0, 1, 0.01, GameConfig.voice_volume, pct, func(x: float) -> void: GameConfig.voice_volume = x)
	_slider(page, "Music", 0, 1, 0.01, GameConfig.music_volume, pct, func(x: float) -> void: GameConfig.music_volume = x)
	_choice(page, "Announcer radio", [[true, "On"], [false, "Off"]], not GameConfig.announcer_dry, func(x: bool) -> void: GameConfig.announcer_dry = not x)
	_choice(page, "Voice language", [["en", "English"], ["pt", "Português"]], GameConfig.language, func(x: String) -> void: GameConfig.language = x)

func _game(page: Control) -> void:
	page.add_child(NameRow.new())
	_choice(page, "Crosshair", [["dot", "Dot"], ["ticks", "Ticks"], ["off", "Off"]], UIPrefs.crosshair, func(x: String) -> void:
		UIPrefs.crosshair = x
		UIPrefs.save())
	_choice(page, "Bot difficulty", UI.bot_levels(), GameConfig.bot_difficulty, func(x: String) -> void: GameConfig.bot_difficulty = x)
	_choice(page, "Perf overlay", [["off", "Off"], ["fps", "FPS"], ["full", "Detailed"]], GameConfig.show_fps, func(x: String) -> void: GameConfig.show_fps = x)

## Account username, read-only (managed through the player's account).
class NameRow extends Glass:
	var _val: Label
	func _init() -> void:
		super()
		add_theme_stylebox_override("panel", StyleBoxEmpty.new())
		custom_minimum_size.y = 56
		mouse_filter = Control.MOUSE_FILTER_IGNORE
		var row := UI.hbox(0)
		add_child(row)
		var cap := UI.label("Account", "h3", Color(UI.TEXT, 0.78))
		cap.add_theme_font_size_override("font_size", 23)
		cap.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		row.add_child(UI.spacer(20))
		row.add_child(cap)
		_val = UI.label(UIData.player_name().to_upper(), "h3", UI.ACCENT)
		_val.add_theme_font_size_override("font_size", 25)
		_val.horizontal_alignment = HORIZONTAL_ALIGNMENT_RIGHT
		row.add_child(_val)
		row.add_child(UI.spacer(20))
		GameConfig.settings_changed.connect(func() -> void: _val.text = UIData.player_name().to_upper())

# ---------- keys ----------

class KeyRow extends Tile:
	var title := ""
	var action := ""
	var asks := false:
		set(v):
			asks = v
			queue_redraw()
	func _init(p_title: String, p_action: String) -> void:
		super()
		title = p_title.to_upper()
		action = p_action
		custom_minimum_size.y = 43
		size_flags_horizontal = Control.SIZE_EXPAND_FILL
	func _draw() -> void:
		var on := has_focus()
		UI.draw_text(self, "head", Vector2(18, size.y * 0.5 + 8), title, 21, UI.TEXT if on else Color(UI.TEXT, 0.78))
		if action == "":
			return
		var word := "PRESS A KEY" if asks else UI.action_key(action)
		var w := maxf(UI.text_w("cond", word, 16) + 22.0, 40.0)
		var r := Rect2(size.x - 14 - w, size.y * 0.5 - 15, w, 30)
		draw_rect(r, UI.ACCENT if asks else Color(1, 1, 1, 0.09))
		if on:
			UI.outline(self, r, UI.ACCENT)
		UI.draw_text(self, "cond", Vector2(r.position.x, size.y * 0.5 + 6), word, 16, UI.ON_ACCENT if asks else UI.TEXT, HORIZONTAL_ALIGNMENT_CENTER, w)

func _start_rebind(row: KeyRow) -> void:
	_finish_rebind()
	_rebinding = row.action
	_rebind_btn = row
	row.asks = true

func _input(event: InputEvent) -> void:
	if _rebinding == "" or not is_visible_in_tree():
		return
	var ev: InputEvent
	if event is InputEventKey and event.pressed and not event.echo:
		if event.physical_keycode != KEY_ESCAPE:
			ev = InputEventKey.new()
			ev.physical_keycode = event.physical_keycode
	elif event is InputEventMouseButton and event.pressed:
		ev = InputEventMouseButton.new()
		ev.button_index = event.button_index
	else:
		return
	if ev != null:
		UIPrefs.rebind(_rebinding, ev)
		for k: KeyRow in _keys_by.values():
			k.queue_redraw()
	_finish_rebind()
	get_viewport().set_input_as_handled()

func _finish_rebind() -> void:
	if _rebind_btn != null:
		_rebind_btn.asks = false
	_rebinding = ""
	_rebind_btn = null
