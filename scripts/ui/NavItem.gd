class_name NavItem
extends Button
## A navigation row with a fixed leading rule. Hover only moves focus.

var title := "":
	set(v):
		title = v.to_upper()
		queue_redraw()
var value := "":
	set(v):
		value = v
		queue_redraw()
var big := true
var chosen := false: # its page is the open one, wherever the focus is
	set(v):
		chosen = v
		queue_redraw()
var by_mouse := false # while the focus it gets comes from the mouse passing over

func _init(p_title: String, p_big: bool = true, wide: float = 486.0) -> void:
	title = p_title
	big = p_big
	focus_mode = Control.FOCUS_ALL
	mouse_default_cursor_shape = Control.CURSOR_POINTING_HAND
	custom_minimum_size = Vector2(wide, 62 if big else 36)
	for st: String in ["normal", "hover", "pressed", "focus", "disabled", "hover_pressed"]:
		add_theme_stylebox_override(st, StyleBoxEmpty.new())
	mouse_entered.connect(func() -> void:
		if is_visible_in_tree():
			by_mouse = true
			grab_focus()
			by_mouse = false)
	focus_entered.connect(func() -> void: AudioManager.play_2d("ui_hover", -14.0))
	pressed.connect(func() -> void: AudioManager.play_2d("ui_click", -8.0))

func _draw() -> void:
	var on := has_focus()
	UI.rail(self, size, chosen, on)
	var s := 32 if big else 22
	UI.draw_text(self, "head", Vector2(20, size.y * 0.5 + s * 0.38), title, s, UI.ACCENT_HI if on else (UI.TEXT if chosen else UI.MUTED))
	if value != "":
		UIData.draw_fit(self, "cond", Vector2(size.x * 0.5, size.y * 0.5 + 6), value, 15, UI.MUTED, size.x * 0.5 - 16, HORIZONTAL_ALIGNMENT_RIGHT)
