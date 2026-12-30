class_name LoadingScreen
extends Control
## Between the menu and the match: the picture of where you are going, its name as large as it goes, the plan drawing
## itself with the load, and three keys worth knowing.

signal covered # it hides everything: what was on the screen can go
signal leaves # the world stands, the picture begins to fade

const EDGE := 64.0
const CELLS := 72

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
	_pic.offset_transform_enabled = true
	_pic.offset_transform_pivot_ratio = Vector2(0.6, 0.4)
	add_child(_face)
	UI.full(_face)
	visible = false
	UI.only_when_shown(self)

func set_progress(p: float) -> void:
	_progress = clampf(p, 0.0, 1.0)

func _process(delta: float) -> void:
	_face.done = move_toward(_face.done, _progress, delta * 2.5)
	if not Motion.still():
		_pic.offset_transform_scale += Vector2.ONE * delta * 0.012 # a slow push in, as long as it takes

## Shows the screen and loads what the match needs. Returns when it is safe to build the map.
func run(mode: String, map_id: String) -> void:
	_pic.texture = UI.map_pic(map_id)
	_pic.offset_transform_scale = Vector2.ONE * 1.03
	_face.start(mode, map_id)
	set_progress(0.0)
	if _keys != null:
		_keys.queue_free()
	_keys = UI.key_hints(_worth_knowing())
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

## Three pairs of a key and what it does, the ones people miss.
static func _worth_knowing() -> Array:
	var all := [["jump", "Thrust"], ["crouch", "Slide"], ["quick_switch", "Last weapon"], ["streak_use", "Streak"], ["inspect", "Inspect"], ["scoreboard", "Scores"], ["buy_menu", "Buy"], ["interact", "Plant / defuse"], ["drop_bomb", "Drop bomb"]]
	all.shuffle()
	var out: Array = []
	for a: Array in all.slice(0, 3):
		out.append_array([UI.action_key(a[0]), a[1]])
	return out

## Everything flat on the picture.
class Face extends Control:
	var done := 0.0:
		set(v):
			done = v
			queue_redraw()
	var _mode := ""
	var _map: UIMap
	var _t := 1.0:
		set(v):
			_t = v
			queue_redraw()
	func _init() -> void:
		mouse_filter = Control.MOUSE_FILTER_IGNORE
	func start(mode: String, map_id: String) -> void:
		_mode = mode
		_map = UIMap.of(map_id)
		done = 0.0
		_t = 0.0
		Motion.tween(self, "t").tween_property(self, "_t", 1.0, 0.1 if Motion.still() else 0.45).set_delay(0.08)
	func _draw() -> void:
		if _map == null:
			return
		var w := size.x
		var h := size.y
		draw_rect(Rect2(Vector2.ZERO, size), Color(0.018, 0.021, 0.026, 0.30))
		UI.draw_fade_up(self, Rect2(0, h * 0.42, w, h * 0.58), Color(0.018, 0.021, 0.026, 0.96))
		UI.draw_fade(self, Rect2(w * 0.55, 0, w * 0.45, h), Color(0.018, 0.021, 0.026, 0.80), true)
		var x := EDGE
		var name := _map.title.to_upper()
		if _map.sector != "":
			UI.draw_text(self, "cond", Vector2(x, h - 384), Motion.scramble(_map.sector, _t * 1.4), 17, UI.ACCENT)
		UI.draw_text(self, "stencil", Vector2(x - 6, h - 168), Motion.scramble(name, _t * 1.4), 250, UI.TEXT)
		UI.draw_text(self, "head", Vector2(x, h - 126), Motion.scramble(UI.mode_name(_mode).to_upper(), _t), 34, UI.TEXT)
		if _mode != "freeplay":
			UI.draw_text(self, "cond", Vector2(x + 20 + UI.text_w("head", UI.mode_name(_mode).to_upper(), 34), h - 129), PagePlay.note(_mode), 17, UI.MUTED)
		# the rail
		var rail := w - EDGE * 2.0
		var cell := rail / CELLS
		var on := done * CELLS
		for i in CELLS:
			var full := clampf(on - i, 0.0, 1.0)
			draw_rect(Rect2(x + i * cell, h - 104, cell - 3.0, 12), Color(1, 1, 1, 0.13))
			if full > 0.0:
				draw_rect(Rect2(x + i * cell, h - 104, (cell - 3.0) * full, 12), UI.ACCENT)
		UI.draw_num(self, "digit", Vector2(x, h - 122), "%d%%" % int(round(done * 100.0)), 64, UI.TEXT, HORIZONTAL_ALIGNMENT_RIGHT, rail)
		# the plan fills with the load
		var box := Rect2(w - EDGE - w * 0.30, 64, w * 0.30, h * 0.60)
		var ps := _map.plan.get_size()
		var k := minf(box.size.x / ps.x, box.size.y / ps.y)
		var r := Rect2(Vector2(box.end.x - ps.x * k, box.position.y), ps * k)
		draw_texture_rect(_map.plan, r, false, Color(1, 1, 1, 0.16 * _t))
		draw_texture_rect_region(_map.plan, Rect2(r.position, Vector2(r.size.x, r.size.y * done)), Rect2(0, 0, ps.x, ps.y * done), Color(1.0, 0.98, 0.93, 0.85))
		if done < 1.0:
			draw_rect(Rect2(r.position.x, r.position.y + r.size.y * done, r.size.x, 2), UI.ACCENT)
		if _mode == "snd":
			for s: Dictionary in _map.sites:
				var c := r.position + _map.to_plan(s["center"]) * k
				draw_rect(Rect2(c - Vector2(16, 16), Vector2(32, 32)), Color(UI.INK, 0.85 * _t))
				UI.draw_ticks(self, Rect2(c - Vector2(16, 16), Vector2(32, 32)), Color(UI.TEXT, _t), 8.0, 1.5)
				UI.draw_text(self, "head", Vector2(c.x - 16, c.y + 10), str(s["id"]), 27, Color(UI.TEXT, _t), HORIZONTAL_ALIGNMENT_CENTER, 32)
