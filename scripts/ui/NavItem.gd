class_name NavItem
extends Button
## One line of a menu: large stencil words, and what the item holds beside them while it has the focus. The amber slab
## under the one in focus is the list's (Slab.go).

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
	var s := 54 if big else 26
	var ink := UI.ON_ACCENT if on else Color(UI.TEXT, 1.0 if chosen else (0.92 if big else 0.6))
	if chosen and not on:
		draw_rect(Rect2(0, 8, 4, size.y - 16), UI.ACCENT)
	UI.draw_text(self, "stencil" if big else "head", Vector2(20, size.y * 0.5 + s * 0.40), title, s, ink)
	if on and value != "":
		var x := 34 + UI.text_w("stencil" if big else "head", title, s)
		UIData.draw_fit(self, "head", Vector2(x, size.y * 0.5 + 8), value, 20, Color(UI.ON_ACCENT, 0.8), size.x - x - 68, HORIZONTAL_ALIGNMENT_RIGHT)
