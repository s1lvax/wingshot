extends Control
## The window: which version, how far the download is, and one word when something is wrong. It stays until the game
## shows its menu. All the work is in updater.gd.

# The colours of scripts/ui/UI.gd; the ground is the clear colour in project.godot
const TEXT := Color("#f2efe7")
const MUTED := Color("#aeaba2")
const EDGE := Color(0.95, 0.9, 0.8, 0.14)
const CORNER := Color(0.95, 0.9, 0.8, 0.5)
const ACCENT := Color("#ffae2e")
const ON_ACCENT := Color("#14100a")
const DANGER := Color("#ec4a55")
const CELLS := 52         # of the bar: 9 px each and 3 between them
const EAGLE := preload("res://eagle.png")
const STENCIL := preload("res://bigshoulders-stencil-var.ttf")
const ARCHIVO := preload("res://archivo-latin-var.woff2")

var updater := Updater.new()
var _label := Label.new()
var _value := Label.new()
var _amount := Label.new()
var _button := Button.new()
var _share := -1.0       # of the download, -1: no bar

func _ready() -> void:
	var fine := updater.setup()
	_build()
	if "--self-test" in OS.get_cmdline_user_args():
		get_tree().quit(Updater.WORKS if fine and updater.address.begins_with("http") else 1)
		return
	updater.said.connect(func(label: String, value: String) -> void:
		_show(label, value, TEXT)
		_share = -1.0
		_amount.text = ""
		_button.hide()
		queue_redraw())
	updater.moved.connect(func(done: int, total: int) -> void:
		_share = clampf(float(done) / maxf(1.0, total), 0.0, 1.0)
		_amount.text = "%d / %d MB" % [int(done / 1e6), ceili(total / 1e6)]
		if not updater.now.is_empty():
			_offer("PLAY")
		queue_redraw())
	updater.trouble.connect(func(label: String, value: String) -> void:
		_show(label, value, DANGER)
		_share = -1.0
		_amount.text = ""
		var stuck := label == "START" or updater.now.is_empty()
		_offer("RETRY" if stuck else "PLAY")
		if stuck and DisplayServer.get_name() == "headless":
			get_tree().quit(1)
		queue_redraw())
	updater.finished.connect(func(code: int) -> void: get_tree().quit(code))
	add_child(updater)
	updater.run()

func _show(label: String, value: String, colour: Color) -> void:
	_label.text = label
	_value.text = value
	_value.add_theme_color_override("font_color", colour)

func _offer(text: String) -> void:
	_button.text = text
	_button.show()

func _press() -> void:
	if _button.text == "RETRY":
		_button.hide()
		updater.run()
	else:
		updater.skip = true

func _unhandled_key_input(event: InputEvent) -> void:
	if event.is_action_pressed("ui_cancel"):
		get_tree().quit()

func _build() -> void:
	set_anchors_and_offsets_preset(PRESET_FULL_RECT)
	# as large on a 4K screen as on a 1080p one; a desktop that lays its windows out by itself gives its own size
	var window := get_window()
	window.size = Vector2i(Vector2(window.size) * maxf(1.0, DisplayServer.screen_get_size().y / 1080.0))
	window.move_to_center()
	var bird := TextureRect.new()
	bird.texture = EAGLE
	bird.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
	bird.stretch_mode = TextureRect.STRETCH_KEEP_ASPECT_CENTERED
	bird.texture_filter = TEXTURE_FILTER_LINEAR_WITH_MIPMAPS
	_put(bird, Rect2(44, 70, 140, 140))
	var name_font := _cut(STENCIL, {"wght": 800, "opsz": 72}, 1)
	var small := _cut(ARCHIVO, {"wdth": 76, "wght": 680}, 1)
	var title := Label.new()
	title.text = "WINGSHOT"
	_type(title, name_font, 92, TEXT)
	_put(title, Rect2(208, 84, 480, 110))
	_type(_label, small, 14, MUTED)
	_put(_label, Rect2(48, 312, 160, 20))
	_type(_value, name_font, 24, TEXT)
	_put(_value, Rect2(48, 330, 420, 30))
	_type(_amount, small, 14, MUTED)
	_amount.horizontal_alignment = HORIZONTAL_ALIGNMENT_RIGHT
	_put(_amount, Rect2(369, 236, 300, 20))
	_type(_button, small, 16, ON_ACCENT)
	for s: String in ["normal", "hover", "pressed", "focus"]:
		var box := StyleBoxFlat.new()
		box.bg_color = ACCENT if s != "hover" else ACCENT.lightened(0.15)
		_button.add_theme_stylebox_override(s, box)
	for s: String in ["font_hover_color", "font_pressed_color", "font_focus_color"]:
		_button.add_theme_color_override(s, ON_ACCENT)
	_button.pressed.connect(_press)
	_put(_button, Rect2(549, 326, 120, 36))
	_button.hide()

func _draw() -> void:
	draw_rect(Rect2(0.5, 0.5, size.x - 1, size.y - 1), EDGE, false, 1.0)
	for c: Vector2 in [Vector2(12, 12), Vector2(size.x - 12, 12), Vector2(12, size.y - 12), Vector2(size.x - 12, size.y - 12)]:
		var in_x := 14.0 if c.x < size.x * 0.5 else -14.0
		var in_y := 14.0 if c.y < size.y * 0.5 else -14.0
		draw_line(c, c + Vector2(in_x, 0), CORNER, 1.0)
		draw_line(c, c + Vector2(0, in_y), CORNER, 1.0)
	if _share < 0.0:
		return
	for i in CELLS:          # as in the game's own loading screen
		draw_rect(Rect2(48 + i * 12, 268, 9, 10), Color(1, 1, 1, 0.13))
		draw_rect(Rect2(48 + i * 12, 268, 9 * clampf(_share * CELLS - i, 0.0, 1.0), 10), ACCENT)

func _put(what: Control, where: Rect2) -> void:
	add_child(what)
	what.position = where.position
	what.size = where.size

func _type(what: Control, font: Font, points: int, colour: Color) -> void:
	what.add_theme_font_override("font", font)
	what.add_theme_font_size_override("font_size", points)
	what.add_theme_color_override("font_color", colour)

static func _cut(file: FontFile, axes: Dictionary, spacing: int) -> FontVariation:
	var f := FontVariation.new()
	f.base_font = file
	var coords := {}
	for k: String in axes:
		coords[TextServerManager.get_primary_interface().name_to_tag(k)] = axes[k]
	f.variation_opentype = coords
	f.spacing_glyph = spacing
	return f
