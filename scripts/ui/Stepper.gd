class_name Stepper
extends Tile
## One choice out of a few on one row: its name, and the value between two arrows with a mark for each choice under it.
## Left and right change it, a press steps on.

signal picked(value: Variant)

var title := ""
var options: Array = [] # [[value, "Label"], ...]
var index := 0
var _kick := 0.0: # the arrow that was used, on its way back
	set(v):
		_kick = v
		queue_redraw()

static func make(p_title: String, p_options: Array, current: Variant) -> Stepper:
	var s := Stepper.new()
	s.title = p_title.to_upper()
	s.options = p_options
	s.custom_minimum_size.y = 56
	s.set_value(current)
	return s

func set_value(v: Variant) -> void:
	for i in options.size():
		if options[i][0] == v:
			index = i
	queue_redraw()

func step(dir: int) -> void:
	if options.size() < 2:
		return
	index = posmod(index + dir, options.size())
	AudioManager.play_2d("ui_tab", -10.0)
	if not Motion.still():
		_kick = float(dir)
		Motion.to(self, "_kick", 0.0, 0.2)
	picked.emit(options[index][0])

func _zone() -> float:
	return size.x - minf(330.0, size.x * 0.60)

func _gui_input(event: InputEvent) -> void:
	if event.is_action_pressed("ui_left", true):
		step(-1)
		accept_event()
	elif event.is_action_pressed("ui_right", true) or event.is_action_pressed("ui_accept"):
		step(1)
		accept_event()
	elif event is InputEventMouseButton and event.pressed and event.button_index == MOUSE_BUTTON_LEFT:
		step(-1 if event.position.x > _zone() and event.position.x < (_zone() + size.x) * 0.5 else 1)
		accept_event()

func _draw() -> void:
	var on := has_focus()
	var y := size.y * 0.5
	UI.draw_text(self, "head", Vector2(20, y + 8), title, 23, UI.TEXT if on else Color(UI.TEXT, 0.78))
	var a := _zone() + 14.0
	var b := size.x - 18.0
	var ink := UI.ACCENT if on else Color(UI.TEXT, 0.5)
	for side: float in [-1.0, 1.0]:
		var x := (a if side < 0.0 else b) + (_kick * 5.0 if side * _kick > 0.0 else 0.0)
		draw_colored_polygon(PackedVector2Array([Vector2(x, y - 7), Vector2(x + 8.0 * side, y), Vector2(x, y + 7)]), ink)
	UI.draw_text(self, "head", Vector2(a + 10 + _kick * 8.0, y + 5), str(options[index][1]).to_upper(), 24, UI.TEXT, HORIZONTAL_ALIGNMENT_CENTER, b - a - 20)
	var n := options.size()
	var w := minf(16.0, (b - a - 60.0) / n)
	for i in n:
		draw_rect(Rect2((a + b - w * n) * 0.5 + i * w + 1.5, y + 14, w - 3.0, 2), ink if i == index else Color(1, 1, 1, 0.18))
