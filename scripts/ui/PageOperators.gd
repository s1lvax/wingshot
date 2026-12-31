class_name PageOperators
extends Control
## Who you play as, on each side. The operator stands before the wall with the callsign on it (PostStage, behind this
## page); the file at the left says who that is, the strip along the bottom holds all four. One press picks.

signal operator_changed(side: String, id: String)

const STRIP := 136.0
const FILE := 596.0

var view: Backstage
var cards: Dictionary = {} # id -> Card

var _shown := ""
var _want := ""
var _file := File.new()
var _voice := Voice.new()
var _quote := UI.label("", "body", UI.MUTED)
var _sides := {}
var _drag := false

func _ready() -> void:
	mouse_filter = Control.MOUSE_FILTER_STOP
	gui_input.connect(func(event: InputEvent) -> void:
		if event is InputEventMouseButton and event.button_index == MOUSE_BUTTON_LEFT:
			_drag = event.pressed
		elif event is InputEventMouseMotion and _drag:
			(view.stage as PostStage).turn(event.relative))
	var sides := UI.hbox(25)
	add_child(sides)
	sides.position = Vector2(0, 36)
	for side: String in UI.OPERATORS:
		var tab := Tile.SubTab.new(UI.team_name(side))
		sides.add_child(tab)
		tab.pressed.connect(func() -> void: _show(UIPrefs.operators[side]))
		_sides[side] = tab
	add_child(_file)
	_file.position = Vector2(0, 116)
	_file.size = Vector2(FILE, 344)
	add_child(_quote)
	_quote.position = Vector2(0, 552)
	_quote.size = Vector2(FILE, 32)
	_quote.clip_text = true
	_voice.caption = _quote
	add_child(_voice)
	_voice.position = Vector2(0, 481)
	_voice.size = Vector2(288, 54)
	_voice.pressed.connect(toggle_voice)
	var standard := UI.label("Operator skin   /   Standard", "cap")
	add_child(standard)
	standard.position = Vector2(317, 502)
	var strip := UI.hbox(18)
	add_child(strip)
	strip.set_anchors_and_offsets_preset(Control.PRESET_BOTTOM_WIDE)
	strip.offset_top = -STRIP
	strip.offset_bottom = -38
	for side: String in UI.OPERATORS:
		for id: String in UI.OPERATORS[side]:
			var c := Card.new(id, side)
			c.focus_entered.connect(func() -> void: _want = id)
			c.focus_exited.connect(func() -> void: _want = _shown)
			c.pressed.connect(_pick.bind(id))
			strip.add_child(c)
			cards[id] = c
	visibility_changed.connect(func() -> void:
		if not is_visible_in_tree():
			_voice.quiet())
	UI.only_when_shown(self)

func open() -> void:
	_shown = ""
	var first: String = UIPrefs.operators["attack"]
	_refresh()
	_show(first)
	Motion.enter(_file, 0.04, Vector2(-12, 0))
	var i := 0
	for id: String in cards:
		Motion.enter(cards[id], 0.06 + 0.018 * i, Vector2(0, 24))
		i += 1
	(cards[first] as Card).grab_focus.call_deferred()

func toggle_voice() -> void:
	if _voice._player.playing:
		_voice.quiet()
	else:
		_voice.speak(_shown)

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
	for side: String in _sides:
		_sides[side].chosen = side == side_of(_shown)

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
		var r := Rect2(0, 0, 98, size.y)
		PagePlay.draw_cover(self, UI.icon("res://assets/icons/op-%s.jpg" % id), r, Color(lit, lit, lit), Vector2(0.5, 0.2))
		UI.draw_text(self, "cond", Vector2(118, 34), UI.team_name(side), 14, col)
		UI.draw_text(self, "head", Vector2(118, 70), UIMap.operator_callsign(id), 30, UI.TEXT if on or chosen else UI.MUTED)
		if chosen:
			draw_rect(Rect2(0, size.y - 3, size.x, 3), col)
			Icons.draw(self, "check", Vector2(size.x - 39, 49), 20, col)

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
		var title := str(_who.get("callsign", "")).to_upper()
		UIData.draw_fit(self, "stencil", Vector2(0, 121), title, 112, UI.TEXT, size.x)
		var identity := "%s     /     %s     /     %s" % [_who.get("name", ""), int(_who.get("age", 0)), _who.get("from", "")]
		UIData.draw_fit(self, "bold", Vector2(2, 168), identity, 20, UI.TEXT, size.x - 6)
		draw_rect(Rect2(0, 192, size.x * _t, UI.hair), UI.LINE_HI)
		var bio := str((_who.get("bio", {}) as Dictionary).get(lang, (_who.get("bio", {}) as Dictionary).get("en", "")))
		if bio != "":
			draw_multiline_string(UI.font("body"), Vector2(0, 228), bio, HORIZONTAL_ALIGNMENT_LEFT, size.x, 19, 5, Color(UI.MUTED, clampf(_t * 1.4 - 0.2, 0.0, 1.0)))

# ------------------------------------------------------------------ the voice: press to hear the line they are picked with
class Voice extends Tile:
	const BARS := 22
	var _player := AudioStreamPlayer.new()
	var caption: Label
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
		caption.text = ""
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
		caption.text = str(line.get("text", ""))
		queue_redraw()
	func _process(_delta: float) -> void:
		if _player.playing:
			queue_redraw()
	func _draw() -> void:
		var on := _player.playing
		UI.draw_text(self, "head", Vector2(18, size.y * 0.5 + 9), "STOP" if on else "VOICE / " + GameConfig.language.to_upper(), 21, UI.TEXT)
		var at := _player.get_playback_position() / maxf(_player.stream.get_length(), 0.1) if on else 0.0
		var x := 128.0
		var step := (size.x - x - 24.0) / BARS
		for i in BARS:
			var share := float(i) / BARS
			var h := 5.0 + 26.0 * absf(sin(i * 1.7 + _id.length()) * sin(i * 0.53)) * (0.55 + 0.45 * sin(PI * share))
			if on and not Motion.still():
				h *= 0.7 + 0.5 * absf(sin(Time.get_ticks_msec() * 0.013 + i * 0.9))
			draw_rect(Rect2(x + i * step, size.y * 0.5 - h * 0.5, step - 2.5, h), UI.ACCENT if on and share <= at else Color(UI.TEXT, 0.75 if has_focus() else 0.4))
