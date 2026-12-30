class_name LoadingScreen
extends Control
## Map briefing, shortcut reminders and one continuous progress line.

signal covered # it hides everything: what was on the screen can go
signal leaves # the world stands, the picture begins to fade

const EDGE := UI.EDGE

var _pic := TextureRect.new()
var _face := Face.new()
var _keys: HBoxContainer
var _progress := 0.0
var _held: Array[Resource] = [] # what it loaded, until the match has taken it: let go sooner, it would all be read again

func _ready() -> void:
	UI.full(self)
	mouse_filter = Control.MOUSE_FILTER_STOP
	var bg := ColorRect.new()
	bg.color = UI.INK
	add_child(bg)
	UI.full(bg)
	_pic.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
	_pic.stretch_mode = TextureRect.STRETCH_KEEP_ASPECT_COVERED
	add_child(_pic)
	UI.full(_pic)
	add_child(_face)
	UI.full(_face)
	visible = false
	UI.only_when_shown(self)

func set_progress(p: float) -> void:
	_progress = clampf(p, 0.0, 1.0)

func _process(delta: float) -> void:
	_face.done = move_toward(_face.done, _progress, delta * 2.5)

## Shows the screen and loads what the match needs. Returns when it is safe to build the map.
func run(mode: String, map_id: String) -> void:
	_pic.texture = UI.map_pic(map_id)
	_face.start(mode, map_id)
	set_progress(0.0)
	if _keys != null:
		_keys.queue_free()
	_keys = UI.key_hints(_worth_knowing(mode))
	add_child(_keys)
	_keys.set_anchors_and_offsets_preset(Control.PRESET_BOTTOM_LEFT)
	_keys.offset_left = EDGE
	_keys.offset_top = -50
	Motion.enter(self, 0.0, Vector2.ZERO)
	await get_tree().create_timer(0.16).timeout
	covered.emit()
	get_viewport().disable_3d = true # the picture covers everything: the old world behind it need not be drawn
	var paths: Array[String] = []
	for wid: String in WeaponDB.WEAPONS:
		paths.append(WeaponDB.get_model_path(wid))
	for who in ["veto", "radar"]:
		paths.append("res://assets/models/characters/%s.glb" % who)
	paths = paths.filter(func(p: String) -> bool: return ResourceLoader.exists(p) and not ResourceLoader.has_cached(p))
	for p in paths:
		ResourceLoader.load_threaded_request(p)
	var began := Time.get_ticks_msec()
	while true:
		var done := 0.0
		for p in paths:
			var pr: Array = []
			var st := ResourceLoader.load_threaded_get_status(p, pr)
			done += 1.0 if st != ResourceLoader.THREAD_LOAD_IN_PROGRESS else float(pr[0])
		var f := 1.0 if paths.is_empty() else done / paths.size() # (nothing left to load at a second match)
		set_progress(0.7 * f)
		if f >= 1.0 and Time.get_ticks_msec() - began > 500:
			break
		await get_tree().process_frame
	for p in paths:
		_held.append(ResourceLoader.load_threaded_get(p))
	get_viewport().disable_3d = false
	set_progress(0.82)
	await get_tree().process_frame
	await get_tree().process_frame

func finish() -> void:
	set_progress(1.0)
	_face.done = 1.0
	await get_tree().create_timer(0.2).timeout
	_held.clear()
	leaves.emit()
	await Motion.to(self, "modulate:a", 0.0, 0.3).finished
	visible = false

static func _worth_knowing(mode: String) -> Array:
	var keys := [UI.action_key("jump"), "Thrust", UI.action_key("crouch"), "Slide"]
	if mode == "snd":
		keys.append_array([UI.action_key("interact"), "Plant / defuse"])
	elif mode == "freeplay":
		keys.append_array([UI.action_key("buy_menu"), "Buy"])
	else:
		keys.append_array([UI.action_key("scoreboard"), "Scores"])
	return keys

## Everything flat on the picture.
class Face extends Control:
	var done := 0.0:
		set(v):
			done = v
			queue_redraw()
	var _mode := ""
	var _map: UIMap

	func _init() -> void:
		mouse_filter = Control.MOUSE_FILTER_IGNORE

	func start(mode: String, map_id: String) -> void:
		_mode = mode
		_map = UIMap.of(map_id)
		done = 0.0

	func _draw() -> void:
		if _map == null:
			return
		var w := size.x - EDGE * 2.0
		var h := size.y
		draw_rect(Rect2(Vector2.ZERO, size), Color(UI.INK, 0.26))
		UI.draw_fade_up(self, Rect2(0, h * 0.35, size.x, h * 0.65), Color(UI.INK, 0.97))
		UI.draw_fade(self, Rect2(0, 0, size.x * 0.66, h), Color(UI.INK, 0.76), false)
		UI.draw_text(self, "brand", Vector2(EDGE, 68), "WINGSHOT", 36, UI.TEXT)
		UI.draw_text_sh(self, "cond", Vector2(EDGE, 65), "DECREE 09", 15, UI.MUTED, HORIZONTAL_ALIGNMENT_RIGHT, w)
		draw_rect(Rect2(EDGE, UI.TOP, w, UI.hair), UI.LINE_HI)
		UI.draw_text(self, "cond", Vector2(EDGE, h - 338), _map.sector.to_upper(), 16, UI.ACCENT)
		UIData.draw_fit(self, "stencil", Vector2(EDGE - 3, h - 198), _map.title.to_upper(), 152, UI.TEXT, w - 480)
		UI.draw_text(self, "head", Vector2(EDGE, h - 144), UI.mode_name(_mode).to_upper(), 32, UI.TEXT)
		UI.draw_text(self, "cond", Vector2(EDGE, h - 114), PagePlay.note(_mode), 17, UI.MUTED)
		var box := Rect2(size.x - EDGE - 384, h - 512, 384, 384)
		draw_rect(box, Color(UI.INK, 0.64))
		var ps := _map.plan.get_size()
		var k := minf(box.size.x / ps.x, box.size.y / ps.y) * 0.90
		var r := Rect2(box.get_center() - ps * k * 0.5, ps * k)
		draw_texture_rect(_map.plan, r, false, Color(UI.TEXT, 0.86))
		if _mode == "snd":
			for site: Dictionary in _map.sites:
				var c := r.position + _map.to_plan(site["center"]) * k
				draw_rect(Rect2(c - Vector2(14, 14), Vector2(28, 28)), UI.ACCENT)
				UI.draw_text(self, "head", c + Vector2(-14, 8), str(site["id"]), 22, UI.ON_ACCENT, HORIZONTAL_ALIGNMENT_CENTER, 28)
		draw_rect(Rect2(EDGE, h - 80, w, 4), UI.LINE_HI)
		draw_rect(Rect2(EDGE, h - 80, w * done, 4), UI.ACCENT)
		UI.draw_text(self, "cond", Vector2(EDGE, h - 31), "LOADING", 16, UI.MUTED, HORIZONTAL_ALIGNMENT_RIGHT, w - 90)
		UI.draw_num(self, "num", Vector2(EDGE, h - 29), "%d%%" % roundi(done * 100), 28, UI.TEXT, HORIZONTAL_ALIGNMENT_RIGHT, w)
