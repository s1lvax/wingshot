class_name Tile
extends Button
## Anything you can choose. A sheet of glass (or, for the one main action of a screen, an amber slab): it takes an
## amber edge under the focus, gives way under a press, and keeps a mark while it is the chosen one.
## A subclass paints what is on it in _draw; `text` alone makes it a plain button.

var glass: Glass
var slab: Slab
var chosen := false:
	set(v):
		chosen = v
		_light()
		queue_redraw()
var locked := false:
	set(v):
		locked = v
		queue_redraw()

func _init(label_text: String = "", primary: bool = false) -> void:
	text = label_text.to_upper()
	focus_mode = Control.FOCUS_ALL
	mouse_default_cursor_shape = Control.CURSOR_POINTING_HAND
	var pad := StyleBoxEmpty.new()
	pad.content_margin_left = 14
	pad.content_margin_right = 14
	pad.content_margin_top = 6
	pad.content_margin_bottom = 6
	for s: String in ["normal", "hover", "pressed", "focus", "disabled", "hover_pressed"]:
		add_theme_stylebox_override(s, pad)
	add_theme_font_override("font", UI.font("head"))
	add_theme_font_size_override("font_size", 24)
	var ink := UI.ON_ACCENT if primary else UI.TEXT
	for s: String in ["font_color", "font_hover_color", "font_focus_color", "font_pressed_color", "font_hover_pressed_color"]:
		add_theme_color_override(s, ink)
	add_theme_color_override("font_disabled_color", UI.DIM)
	var back: Control
	if primary:
		slab = Slab.new()
		back = slab
	else:
		glass = Glass.make(0, 0.54)
		back = glass
	back.show_behind_parent = true
	add_child(back, false, Node.INTERNAL_MODE_FRONT)
	UI.full(back)

func _ready() -> void:
	focus_entered.connect(_on_focus)
	focus_exited.connect(_light)
	mouse_entered.connect(func() -> void:
		if not disabled and get_focus_mode_with_override() != Control.FOCUS_NONE and is_visible_in_tree():
			grab_focus())
	button_down.connect(func() -> void:
		if not Motion.still():
			_hold_scale(0.975, 0.05))
	button_up.connect(func() -> void: _hold_scale(1.0, 0.16))
	pressed.connect(_on_pressed)

func _on_focus() -> void:
	AudioManager.play_2d("ui_hover", -14.0)
	_light()
	if slab != null:
		slab.land()

func _on_pressed() -> void:
	AudioManager.play_2d("ui_back" if locked else "ui_click", -8.0)
	if locked:
		refuse()
	else:
		hit()

func _light() -> void:
	if slab != null:
		slab.queue_redraw()
	if glass != null:
		Motion.to(glass, "glow", 1.0 if has_focus() else (0.45 if chosen else 0.0), 0.12)
	queue_redraw()

func _hold_scale(k: float, sec: float) -> void:
	offset_transform_enabled = true
	offset_transform_pivot_ratio = Vector2(0.5, 0.5)
	Motion.to(self, "offset_transform_scale", Vector2.ONE * k, sec)

func assemble(delay: float = 0.0) -> void:
	if glass != null:
		glass.assemble(delay)

## A flash of light over the glass: it took.
var hit_light := 0.0:
	set(v):
		hit_light = v
		self_modulate = Color(1.0 + v * 0.9, 1.0 + v * 0.75, 1.0 + v * 0.5)
func hit() -> void:
	hit_light = 1.0
	Motion.tween(self, "hit").tween_property(self, "hit_light", 0.0, 0.25)

## Not now: a short shake.
func refuse() -> void:
	if Motion.still():
		return
	offset_transform_enabled = true
	var tw := Motion.tween(self, "offset_transform_position")
	for x: float in [7.0, -5.0, 3.0, 0.0]:
		tw.tween_property(self, "offset_transform_position", Vector2(x, 0), 0.04)

## The corner mark of the chosen one.
func draw_chosen(size_px: float = 24.0) -> void:
	draw_colored_polygon(PackedVector2Array([Vector2(size.x - size_px * 1.5, 0), Vector2(size.x, 0), Vector2(size.x, size_px), Vector2(size.x - size_px * 0.9, size_px)]), UI.ACCENT)
	Icons.draw(self, "check", Vector2(size.x - size_px * 0.86, size_px * 0.5), size_px * 0.6, UI.ON_ACCENT)

## Secondary navigation. An underline marks the view, leaving the slab for the primary action.
class SubTab extends Button:
	var chosen := false:
		set(v):
			chosen = v
			add_theme_color_override("font_color", UI.TEXT if v else UI.MUTED)
			queue_redraw()
	func _init(title: String) -> void:
		text = title.to_upper()
		custom_minimum_size = Vector2(72, 42)
		mouse_default_cursor_shape = Control.CURSOR_POINTING_HAND
		add_theme_font_override("font", UI.font("head"))
		add_theme_font_size_override("font_size", 22)
		var pad := StyleBoxEmpty.new()
		pad.content_margin_left = 5
		pad.content_margin_right = 5
		for st in ["normal", "hover", "pressed", "focus", "disabled", "hover_pressed"]:
			add_theme_stylebox_override(st, pad)
		for st in ["font_hover_color", "font_focus_color", "font_pressed_color"]:
			add_theme_color_override(st, UI.TEXT)
		chosen = false
		pressed.connect(func() -> void: AudioManager.play_2d("ui_tab", -8.0))
	func _draw() -> void:
		if has_focus() or is_hovered():
			UI.draw_fade_up(self, Rect2(Vector2.ZERO, size), Color(UI.ACCENT, 0.12))
		if chosen:
			draw_rect(Rect2(0, size.y - 3, size.x, 3), UI.ACCENT)
		elif has_focus():
			draw_rect(Rect2(0, size.y - 2, size.x, 2), UI.LINE_HI)
