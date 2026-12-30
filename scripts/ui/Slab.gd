class_name Slab
extends Control
## Solid primary action with two opposing cuts. No overdraw outside the button.

var flash := 0.0:
	set(v):
		flash = v
		queue_redraw()

func _init() -> void:
	mouse_filter = Control.MOUSE_FILTER_IGNORE

func _draw() -> void:
	var cut := minf(13.0, size.y * 0.22)
	var owner_button := get_parent() as BaseButton
	var tint := UI.ACCENT.lerp(UI.ACCENT_HI, flash)
	if owner_button != null:
		if owner_button.disabled:
			tint = UI.PLATE
		elif owner_button.has_focus() or owner_button.is_hovered():
			tint = UI.ACCENT_HI
	draw_colored_polygon(PackedVector2Array([Vector2.ZERO, Vector2(size.x - cut, 0),
		Vector2(size.x, cut), size, Vector2(cut, size.y), Vector2(0, size.y - cut)]), tint)

func land() -> void:
	if Motion.still():
		return
	flash = 1.0
	Motion.tween(self, "flash").tween_property(self, "flash", 0.0, 0.32)
