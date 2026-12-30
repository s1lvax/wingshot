class_name Stepper
extends Tile
## One choice out of a few on one row: its name, and the value between two arrows.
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
	s.custom_minimum_size.y = 50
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
	return 0.0 if title == "" else size.x - minf(330.0, size.x * 0.60)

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
	var a := _zone() + 14.0
	var b := size.x - 18.0
	UIData.draw_fit(self, "bold", Vector2(14, y + 6), title, 16, UI.TEXT if on else UI.MUTED, a - 36)
	var ink := UI.ACCENT if on else UI.MUTED
	for side: float in [-1.0, 1.0]:
		var x := (a if side < 0.0 else b) + (_kick * 4.0 if side * _kick > 0.0 else 0.0)
		draw_polyline(PackedVector2Array([Vector2(x, y - 6), Vector2(x + 6 * side, y), Vector2(x, y + 6)]), ink, 2, true)
	if not options.is_empty():
		UIData.draw_fit(self, "head", Vector2(a + 8, y + 8), str(options[index][1]).to_upper(), 22, UI.TEXT, b - a - 16, HORIZONTAL_ALIGNMENT_CENTER)
