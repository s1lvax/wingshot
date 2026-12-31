class_name TutorialOverlay
extends CanvasLayer
## What the training course shows: the stage and its tasks beside the minimap, the places to go, and the last word when it
## is complete. It lies under GameUI, so the shop, the pause menu, a scope and the loading picture cover it by themselves.

signal leave

var flow: TutorialFlow
var main: Node # for its camera, and for the panels of the display that the marks keep clear of

var _root := Control.new()
var _marks := Marks.new()
var _panel := Glass.make(18, 0.84)
var _count := UI.label("", "num", UI.MUTED)
var _bar := Progress.new()
var _title := UI.label("", "h2")
var _list := UI.vbox(10)
var _rows := {}
var _end := Control.new()
var _paid := UI.label("", "big", UI.ACCENT)
var _replay := Tile.new("Replay")
var _menu := Tile.new("Return to menu", true)

func _ready() -> void:
	layer = 4
	_root.theme = UI.make_theme()
	_root.mouse_filter = Control.MOUSE_FILTER_IGNORE
	add_child(_root)
	get_viewport().size_changed.connect(_fit)
	_fit()
	_root.add_child(_marks)
	UI.full(_marks)
	_build_panel()
	_build_end()
	flow.stage_started.connect(_show_stage)
	flow.task_done.connect(func(id: String) -> void:
		(_rows[id] as Row).tick()
		AudioManager.play_2d("ui_ready"))
	flow.stage_done.connect(func(i: int) -> void:
		_bar.at = i + 1
		AudioManager.play_2d("streak_ready"))
	flow.missed.connect(func() -> void:
		AudioManager.play_2d("buy_fail")
		(_rows["land"] as Row).say("MISSED"))
	flow.finished.connect(_show_end)
	visible = false

func _fit() -> void:
	var vp := get_viewport().get_visible_rect().size
	var s := UI.fit_scale(vp)
	_root.scale = Vector2(s, s)
	_root.size = vp / s

func _build_panel() -> void:
	_root.add_child(_panel)
	_panel.position = Vector2(28, 288) # under the minimap and its words
	_panel.custom_minimum_size.x = 336
	var box := UI.vbox(10)
	_panel.add_child(box)
	var head := UI.hbox(8)
	box.add_child(head)
	head.add_child(UI.eyebrow("Tutorial"))
	head.add_child(UI.spacer(0, true))
	head.add_child(_count)
	box.add_child(_bar)
	box.add_child(_title)
	box.add_child(_list)
	box.add_child(UI.key_hints(["F8", "Skip", "F9", "Restart"]))

func _build_end() -> void:
	_root.add_child(_end)
	UI.full(_end)
	_end.mouse_filter = Control.MOUSE_FILTER_STOP
	_end.add_child(UI.full(UI.backdrop(0.6)))
	var box := UI.vbox(18)
	_end.add_child(box)
	UI.full(box)
	box.alignment = BoxContainer.ALIGNMENT_CENTER
	var title := UI.label("Tutorial complete", "title")
	for l: Label in [title, _paid]:
		l.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
		box.add_child(l)
	var row := UI.hbox(14)
	row.alignment = BoxContainer.ALIGNMENT_CENTER
	box.add_child(row)
	for b: Tile in [_menu, _replay]:
		b.custom_minimum_size = Vector2(230, 60)
		row.add_child(b)
	_menu.pressed.connect(leave.emit)
	_replay.pressed.connect(flow.restart)
	_end.visible = false

func _process(_delta: float) -> void:
	visible = MatchManager.active and MatchManager.tutorial and flow.stage >= 0
	if not visible:
		main.ui.hud.orders_floor_y = 0.0
		return
	main.ui.hud.orders_floor_y = _panel.position.y + _panel.size.y + 10.0 if _panel.visible else 0.0
	_marks.show_places(flow.places(), main.player.camera, main.ui.hud.markers.solid + [_panel.get_rect().grow(24)])
	for id: String in _rows:
		(_rows[id] as Row).value = flow.value(id)

func _show_stage(i: int) -> void:
	_end.visible = false
	_panel.visible = flow.running()
	if not flow.running():
		return
	var s := flow.current()
	_count.text = "%d / %d" % [i + 1, TutorialFlow.STAGES.size()]
	_bar.at = i
	_title.text = s["title"]
	for old in _list.get_children():
		_list.remove_child(old)
		old.queue_free()
	_rows.clear()
	for t: Array in s["tasks"]:
		var row := Row.new(t[1], t[2])
		_list.add_child(row)
		_rows[t[0]] = row
	_panel.reset_size()
	Motion.enter(_panel, 0.0, Vector2(-26, 0))

func _show_end(xp: int) -> void:
	_rows.clear()
	_paid.text = "+%d XP" % xp
	_paid.visible = xp > 0
	Motion.enter(_end, 0.0, Vector2.ZERO)
	AudioManager.play_2d("match_win")
	_menu.grab_focus.call_deferred()

# ------------------------------------------------------------------ one task: its mark, what to do, its keys or its count
class Row extends HBoxContainer:
	var value := "":
		set(v):
			if v != value:
				value = v
				_val.text = v
	var _check := Check.new()
	var _text: Label
	var _val := UI.label("", "num", UI.TEXT)
	func _init(text: String, actions: Array) -> void:
		add_theme_constant_override("separation", 8)
		custom_minimum_size.y = 26
		add_child(_check)
		_text = UI.label(text, "bold")
		add_child(_text)
		add_child(UI.spacer(0, true))
		add_child(_val)
		for a: String in actions:
			add_child(UI.kbd(UI.action_key(a)))
	func tick() -> void:
		_text.add_theme_color_override("font_color", UI.MUTED)
		_check.on = true
		Motion.to(_check, "t", 1.0, 0.35)
		Motion.pop(_check, 1.5, 0.3)
	## A word over the keys for a moment.
	func say(word: String) -> void:
		var l := UI.label(word, "cap", UI.LOSS)
		add_child(l)
		move_child(l, _val.get_index())
		Motion.tween(l, "say").tween_callback(l.queue_free).set_delay(1.4)

class Check extends Control:
	var on := false:
		set(v):
			on = v
			queue_redraw()
	var t := 0.0: # how much of the tick is drawn
		set(v):
			t = v
			queue_redraw()
	func _init() -> void:
		mouse_filter = Control.MOUSE_FILTER_IGNORE
		custom_minimum_size = Vector2(20, 20)
		size_flags_vertical = Control.SIZE_SHRINK_CENTER
	func _draw() -> void:
		var box := Rect2(Vector2.ZERO, size)
		if on:
			draw_rect(box, UI.ACCENT)
		else:
			UI.outline(self, box, UI.LINE_HI, 2.0)
		var a := Vector2(4.5, 10.5)
		var b := Vector2(8.5, 14.5)
		var c := Vector2(15.5, 6.0)
		if t > 0.0:
			draw_line(a, a.lerp(b, minf(1.0, t * 3.0)), UI.ON_ACCENT, 2.5, true)
		if t > 1.0 / 3.0:
			draw_line(b, b.lerp(c, (t - 1.0 / 3.0) * 1.5), UI.ON_ACCENT, 2.5, true)

## Eight pieces: those behind you, the one you are on, those to come.
class Progress extends Control:
	var at := 0:
		set(v):
			at = v
			queue_redraw()
	func _init() -> void:
		mouse_filter = Control.MOUSE_FILTER_IGNORE
		custom_minimum_size.y = 4
	func _draw() -> void:
		var n := TutorialFlow.STAGES.size()
		var w := (size.x - 4.0 * (n - 1)) / n
		for i in n:
			draw_rect(Rect2(i * (w + 4.0), 0, w, size.y), UI.ACCENT if i < at else (UI.TEXT if i == at else UI.LINE_HI))

## The same marks the bomb sites have in Search & Destroy.
class Marks extends HudParts.Markers:
	func show_places(places: Array, camera: Camera3D, panels: Array) -> void:
		cam = camera
		solid.assign(panels)
		var n := 0
		for p: Array in places:
			n += int(_mark(n, p[0], p[1], UI.ACCENT, 1.5))
		for i in range(n, _marks.size()):
			_marks[i].visible = false
