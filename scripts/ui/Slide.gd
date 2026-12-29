class_name Slide
extends Tile
## A number on one row: its name, a rail of cells and the value. Left and right move it by a cell, the mouse drags it.

signal changed(value: float)

const CELLS := 30
const RAIL := 330.0
const WORDS := 92.0 # room for the value

var title := ""
var low := 0.0
var high := 1.0
var step := 0.01
var value := 0.0
var write: Callable # value -> its words
var _drag := false

static func make(p_title: String, from: float, to: float, p_step: float, current: float, p_write: Callable) -> Slide:
	var s := Slide.new()
	s.title = p_title.to_upper()
	s.low = from
	s.high = to
	s.step = p_step
	s.value = current
	s.write = p_write
	s.custom_minimum_size.y = 56
	return s

func _put(v: float) -> void:
	v = clampf(low + snappedf(v - low, step), low, high)
	if is_equal_approx(v, value):
		return
	value = v
	changed.emit(v)
	queue_redraw()

func _rail() -> Vector2: # from, to
	var b := size.x - WORDS - 18.0
	return Vector2(b - minf(RAIL, size.x * 0.42), b)

func _gui_input(event: InputEvent) -> void:
	var cell := maxf(step, snappedf((high - low) / CELLS, step))
	if event.is_action_pressed("ui_left", true) or event.is_action_pressed("ui_right", true):
		_put(value + (cell if event.is_action_pressed("ui_right", true) else -cell))
		AudioManager.play_2d("ui_tab", -16.0)
		accept_event()
	elif event is InputEventMouseButton and event.button_index == MOUSE_BUTTON_LEFT:
		_drag = event.pressed and event.position.x > _rail().x - 12.0
		if _drag:
			_at(event.position.x)
		accept_event()
	elif event is InputEventMouseMotion and _drag:
		_at(event.position.x)
		accept_event()

func _at(x: float) -> void:
	_put(lerpf(low, high, inverse_lerp(_rail().x, _rail().y, x)))

func _draw() -> void:
	var on := has_focus()
	var y := size.y * 0.5
	UI.draw_text(self, "head", Vector2(20, y + 8), title, 23, UI.TEXT if on else Color(UI.TEXT, 0.78))
	var r := _rail()
	var w := (r.y - r.x) / CELLS
	var full := inverse_lerp(low, high, value) * CELLS
	for i in CELLS:
		draw_rect(Rect2(r.x + i * w, y - 9, w - 3.0, 18), Color(1, 1, 1, 0.10))
		if full > i:
			draw_rect(Rect2(r.x + i * w, y - 9, (w - 3.0) * minf(full - i, 1.0), 18), UI.ACCENT if on else Color(UI.TEXT, 0.82))
	UI.draw_text(self, "num", Vector2(0, y + 9), write.call(value), 25, UI.TEXT, HORIZONTAL_ALIGNMENT_RIGHT, size.x - 20)
