class_name PageOperators
extends Control
## Who you play as, on each side. The operator stands before the wall with the callsign on it (PostStage, behind this
## page); the file at the left says who that is, the strip along the bottom holds all four. One press picks.

signal operator_changed(side: String, id: String)

const STRIP := 136.0
const FILE := 420.0

var view: Backstage
var cards: Dictionary = {} # id -> Card

var _shown := ""
var _want := ""
var _file := File.new()
var _voice := Voice.new()
var _go: Tile
var _yes: Glass
var _drag := false

func _ready() -> void:
	mouse_filter = Control.MOUSE_FILTER_STOP
	gui_input.connect(func(event: InputEvent) -> void:
		if event is InputEventMouseButton and event.button_index == MOUSE_BUTTON_LEFT:
			_drag = event.pressed
		elif event is InputEventMouseMotion and _drag:
			(view.stage as PostStage).turn(event.relative))
	add_child(_file)
	_file.position = Vector2(0, 18)
	_file.size = Vector2(FILE, 376)
	var acts := UI.vbox(12)
	add_child(acts)
	acts.position = Vector2(0, 408)
	acts.custom_minimum_size.x = FILE
	acts.add_child(_voice)
	_voice.pressed.connect(func() -> void: _voice.speak(_shown))
	_go = Tile.new("Select", true)
	_go.add_theme_font_size_override("font_size", 36)
	_go.custom_minimum_size.y = 66
	_go.pressed.connect(func() -> void: _pick(_shown))
	acts.add_child(_go)
	_yes = Glass.make(16, 0.8, 14.0)
	_yes.custom_minimum_size.y = 66
	acts.add_child(_yes)
	var row := UI.hbox(12)
	_yes.add_child(row)
	row.add_child(Icons.rect("check", 20, UI.ACCENT))
	row.add_child(UI.label("Selected", "h2"))
	var strip := UI.hbox(36)
	add_child(strip)
	strip.set_anchors_and_offsets_preset(Control.PRESET_BOTTOM_WIDE)
	strip.offset_top = -STRIP
	for side: Array in [["attack", "Attack"], ["defense", "Defence"]]:
		var box := UI.vbox(6)
		box.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		strip.add_child(box)
		box.add_child(UI.header(side[1], UI.team_color(side[0])))
		var set := UI.hbox(8)
		set.size_flags_vertical = Control.SIZE_EXPAND_FILL
		box.add_child(set)
		for id: String in UI.OPERATORS[side[0]]:
			var c := Card.new(id, side[0])
			c.focus_entered.connect(func() -> void: _want = id)
			c.focus_exited.connect(func() -> void: _want = _shown)
			c.pressed.connect(_pick.bind(id))
			set.add_child(c)
			cards[id] = c
	UI.only_when_shown(self)

func open() -> void:
	_shown = ""
	var first: String = UIPrefs.operators["attack"]
	_refresh()
	_show(first)
	Motion.enter(_go.get_parent(), 0.08, Vector2(-26, 0))
	var i := 0
	for id: String in cards:
		Motion.enter(cards[id], 0.06 + 0.018 * i, Vector2(0, 24))
		i += 1
	(cards[first] as Card).grab_focus.call_deferred()

## The room goes dark behind the faces.
func _draw() -> void:
	UI.draw_fade_up(self, Rect2(-64, size.y - STRIP - 96, size.x + 128, STRIP + 170), Color(0.016, 0.018, 0.022, 0.92))

static func side_of(id: String) -> String:
	return "defense" if id in UI.OPERATORS["defense"] else "attack"

## On the way across the strip the wall does not change: the mouse has to slow down on a card.
func _process(delta: float) -> void:
	if _want != _shown and _want != "" and Input.get_last_mouse_velocity().length() < 700.0:
		_show(_want)
	if is_visible_in_tree() and view != null and view.stage is PostStage:
		var pads := Input.get_connected_joypads()
		if not pads.is_empty():
			var stick := Vector2(Input.get_joy_axis(pads[0], JOY_AXIS_RIGHT_X), Input.get_joy_axis(pads[0], JOY_AXIS_RIGHT_Y))
			if stick.length() > GameConfig.controller_deadzone:
				(view.stage as PostStage).turn(stick * 420.0 * delta)

func _show(id: String) -> void:
	_want = id
	if id == _shown:
		return
	_shown = id
	(view.stage as PostStage).show_operator(id, side_of(id))
	_file.show_operator(id)
	_voice.quiet()
	_refresh()

func _refresh() -> void:
	for id: String in cards:
		(cards[id] as Card).chosen = UIPrefs.operators[side_of(id)] == id
	var mine: bool = _shown != "" and UIPrefs.operators[side_of(_shown)] == _shown
	_go.visible = not mine
	_yes.visible = mine

func _pick(id: String) -> void:
	_show(id)
	if UIPrefs.operators[side_of(id)] != id:
		UIPrefs.set_operator(side_of(id), id)
		AudioManager.play_2d("ui_operator_select", -6.0)
		operator_changed.emit(side_of(id), id)
	_refresh()
	_voice.speak(id)

# ------------------------------------------------------------------ one face of the strip
class Card extends Tile:
	var id := ""
	var side := ""
	func _init(p_id: String, p_side: String) -> void:
		super()
		id = p_id
		side = p_side
		size_flags_horizontal = Control.SIZE_EXPAND_FILL
		size_flags_vertical = Control.SIZE_EXPAND_FILL
		texture_filter = CanvasItem.TEXTURE_FILTER_LINEAR_WITH_MIPMAPS
	func _draw() -> void:
		var col := UI.team_color(side)
		var on := has_focus()
		var lit := 1.12 if on else (0.95 if chosen else 0.55)
		var r := Rect2(2, 2, size.x - 4, size.y - 4)
		var face := UI.icon("res://assets/icons/op-%s.jpg" % id)
		if face != null:
			var ps := face.get_size()
			var k := maxf(r.size.x / ps.x, r.size.y / ps.y)
			draw_texture_rect_region(face, r, Rect2((ps - r.size / k) * Vector2(0.5, 0.24), r.size / k), Color(lit, lit, lit))
		UI.draw_fade_up(self, Rect2(2, size.y - 62, size.x - 4, 60), Color(0.02, 0.023, 0.028, 0.95))
		UI.draw_text(self, "head", Vector2(14, size.y - 14), UIMap.operator_callsign(id), 22, UI.TEXT if (on or chosen) else Color(UI.TEXT, 0.7))
		if chosen:
			draw_rect(Rect2(0, size.y - 4, size.x - 14, 4), col)
			draw_colored_polygon(PackedVector2Array([Vector2(size.x - 34, 0), Vector2(size.x, 0), Vector2(size.x, 23), Vector2(size.x - 21, 23)]), col)
			Icons.draw(self, "check", Vector2(size.x - 20, 11.5), 14, UI.ON_ACCENT)

# ------------------------------------------------------------------ the operator's file: the name, the age, where from
class File extends Control:
	var _who: Dictionary = {}
	var _side := "attack"
	var _t := 1.0:
		set(v):
			_t = v
			queue_redraw()
	func _init() -> void:
		mouse_filter = Control.MOUSE_FILTER_IGNORE
	func show_operator(id: String) -> void:
		_who = UIMap.operator_profile(id)
		_side = PageOperators.side_of(id)
		_t = 1.0
		if not Motion.still():
			_t = 0.0
			Motion.tween(self, "t").tween_property(self, "_t", 1.0, 0.26).set_delay(0.06)
	func _draw() -> void:
		if _who.is_empty():
			return
		var col := UI.team_color(_side)
		var lang := GameConfig.language if GameConfig.language in ["en", "pt"] else "en"
		var role := str((_who.get("role", {}) as Dictionary).get(lang, (_who.get("role", {}) as Dictionary).get("en", "")))
		var header_txt := "%s  ·  %s" % [UI.team_name(_side), role.to_upper()] if role != "" else UI.team_name(_side)
		draw_rect(Rect2(0, 0, 10, 10), col)
		UI.draw_text(self, "cond", Vector2(20, 11), header_txt, 16, col)
		var words := str(_who.get("name", "")).to_upper().split(" ", true, 1)
		var y := 92.0
		for w: String in words:
			var s := mini(84, int(84.0 * size.x / maxf(UI.text_w("stencil", w, 84), 1.0)))
			UI.draw_text(self, "stencil", Vector2(-3, y), Motion.scramble(w, clampf(_t * 1.6, 0.0, 1.0)), s, UI.TEXT)
			y += 90.0 # room for the accent of a second word
		y -= 60.0
		draw_rect(Rect2(0, y, size.x * _t, UI.hair), UI.LINE_HI)
		var from := str(_who.get("from", "")).to_upper().split(", ")
		UI.draw_text(self, "cond", Vector2(0, y + 26), "AGE", 14, UI.MUTED)
		UI.draw_num(self, "num", Vector2(0, y + 66), str(int(float(_who.get("age", 0)) * _t)), 44, UI.TEXT)
		UI.draw_text(self, "cond", Vector2(96, y + 26), "FROM", 14, UI.MUTED)
		UI.draw_text(self, "head", Vector2(96, y + 53), Motion.scramble(from[0], _t), 27, UI.TEXT)
		if from.size() > 1:
			UI.draw_text(self, "cond", Vector2(96, y + 73), from[1], 15, UI.MUTED)
		var bio := str((_who.get("bio", {}) as Dictionary).get(lang, (_who.get("bio", {}) as Dictionary).get("en", "")))
		if bio != "":
			draw_rect(Rect2(0, y + 88, size.x * _t, UI.hair), UI.LINE)
			draw_multiline_string(UI.font("body"), Vector2(0, y + 106), bio, HORIZONTAL_ALIGNMENT_LEFT, size.x, 15, 4, Color(UI.MUTED, clampf(_t * 1.4 - 0.2, 0.0, 1.0)))

# ------------------------------------------------------------------ the voice: press to hear the line they are picked with
class Voice extends Tile:
	const BARS := 46
	var _player := AudioStreamPlayer.new()
	var _words := ""
	var _id := ""
	func _init() -> void:
		super()
		custom_minimum_size.y = 58
	func _ready() -> void:
		super()
		add_child(_player)
		_player.finished.connect(queue_redraw)
		UI.only_when_shown(self)
	func quiet() -> void:
		_player.stop()
		_words = ""
		queue_redraw()
	## In the voice language of the settings; the words under it in English.
	func speak(id: String) -> void:
		_id = id
		var lang := GameConfig.language if GameConfig.language in ["en", "pt"] else "en"
		var lines: Array = UIMap.manifest().get("events", {}).get("voice/%s/%s/pick" % [lang, id], {}).get("lines", [])
		if lines.is_empty():
			return
		var line: Dictionary = lines[randi() % lines.size()]
		var path := "res://assets/audio/" + str(line.get("file", ""))
		if ResourceLoader.exists(path):
			_player.stream = load(path)
			_player.volume_db = linear_to_db(maxf(0.001, GameConfig.voice_volume * GameConfig.master_volume))
			_player.play()
		_words = str(line.get("text" if lang == "en" else "other", ""))
		queue_redraw()
	func _process(_delta: float) -> void:
		if _player.playing:
			queue_redraw()
	func _draw() -> void:
		var on := _player.playing
		UI.draw_text(self, "head", Vector2(18, size.y * 0.5 + 9), "VOICE", 25, UI.TEXT)
		var at := _player.get_playback_position() / maxf(_player.stream.get_length(), 0.1) if on else 0.0
		var x := 104.0
		var step := (size.x - x - 24.0) / BARS
		for i in BARS:
			var share := float(i) / BARS
			var h := 5.0 + 26.0 * absf(sin(i * 1.7 + _id.length()) * sin(i * 0.53)) * (0.55 + 0.45 * sin(PI * share))
			if on:
				h *= 0.7 + 0.5 * absf(sin(Time.get_ticks_msec() * 0.013 + i * 0.9))
			draw_rect(Rect2(x + i * step, size.y * 0.5 - h * 0.5, step - 2.5, h), UI.ACCENT if on and share <= at else Color(UI.TEXT, 0.75 if has_focus() else 0.4))
		if _words != "":
			UI.draw_text_sh(self, "bold", Vector2(0, -14), _words, 17, UI.TEXT)
