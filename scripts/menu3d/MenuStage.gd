class_name MenuStage
extends Node3D
## A small set behind a full-screen menu: its own ground, light and air, and one camera. The interface puts it in a
## viewport with a world of its own and draws everything flat on top of it; queue_free() ends it.
## Functions and frames: g/CONTRACT-stages.md.

signal ready_to_show   ## loaded and lit: safe to put on screen
signal settled         ## the camera has come to rest after a move

const WIDE := 16.0 / 9.0

var camera: Camera3D
## No drift, no parallax, cuts instead of moves (the reduce-motion setting).
var still := false
var low := false

var _task := -1
var _made: Node3D
var _wait := -1          # frames until ready_to_show
var _clock := 0.0
var _look := Vector2.ZERO    # the mouse, -1..1 from the middle of the window: a degree of turn and a few centimetres of travel
var _from: Dictionary = {}
var _to: Dictionary = {}
var _t := 1.0
var _seconds := 1.0
var _rest := true
var _loaded: Dictionary = {}

## A shot: `target` is seen at the part `at` of a 16:9 picture (from the left, from the top), where the picture is
## `tall` metres high; the camera looks along `yaw` and `pitch` (degrees; yaw 0 = -Z, negative = to the right).
static func shot(target: Vector3, at: Vector2, tall: float, fov: float, yaw: float, pitch: float) -> Dictionary:
	return {"target": target, "at": at, "tall": tall, "fov": fov, "yaw": yaw, "pitch": pitch}

static func place(s: Dictionary) -> Transform3D:
	var basis := Basis(Vector3.UP, deg_to_rad(s["yaw"])) * Basis(Vector3.RIGHT, deg_to_rad(s["pitch"]))
	var at: Vector2 = s["at"]
	var tall: float = s["tall"]
	var p := Vector3((at.x - 0.5) * tall * WIDE, (0.5 - at.y) * tall, -tall * 0.5 / tan(deg_to_rad(s["fov"]) * 0.5))
	return Transform3D(basis, (s["target"] as Vector3) - basis * p)

static func between(a: Dictionary, b: Dictionary, k: float) -> Dictionary:
	var out := {}
	for key: String in a:
		out[key] = lerp(a[key], b[key], k)
	return out

func _ready() -> void:
	low = GameConfig.graphics_quality == "low"
	camera = Camera3D.new()
	camera.near = 0.05
	camera.far = 120.0
	add_child(camera)
	camera.current = true
	_made = Node3D.new()
	_made.name = "Set"
	# the set builds itself: a thread at work inside the stage would keep it from being freed
	_task = WorkerThreadPool.add_task(_make().build.bind(_made), false, "menu stage")

func _exit_tree() -> void:
	if _task >= 0:   # left while loading: the thread must be done with the nodes before they go
		WorkerThreadPool.wait_for_task_completion(_task)
		_task = -1
		_made.free()

## The set this stage shows, still empty.
func _make() -> StageKit:
	return null

## The set is in the tree; loading of bodies and weapons can start.
func _arrived() -> void:
	pass

## True once everything the first picture needs is there.
func _complete() -> bool:
	return true

func _animate(_delta: float) -> void:
	pass

## Starts the opening move again.
func play_in() -> void:
	pass

func is_loaded() -> bool:
	return _task < 0 and _wait == 0

func _go(s: Dictionary, seconds: float) -> void:
	_from = _now() if not _to.is_empty() else s
	_to = s
	_t = 0.0
	_seconds = maxf(seconds, 0.001)
	_rest = false
	if still or _wait != 0:
		_t = 1.0

## Cuts to `a` and moves on to `b`: for a push-in while the light is down.
func _push_in(a: Dictionary, b: Dictionary, seconds: float) -> void:
	_to = a
	_t = 1.0
	_go(b, seconds)

func _now() -> Dictionary:
	var k := clampf(_t, 0.0, 1.0)
	return between(_from, _to, k * k * (3.0 - 2.0 * k)) if k < 1.0 else _to

func _process(delta: float) -> void:
	if _task >= 0:
		if not WorkerThreadPool.is_task_completed(_task):
			return
		WorkerThreadPool.wait_for_task_completion(_task)
		_task = -1
		add_child(_made)
		_arrived()
	if _wait < 0 and _complete():
		_wait = 3     # shadows, air and reflections need a few frames before the first picture is the right one
	_clock += delta
	_animate(delta)
	if not _to.is_empty():
		_t += delta / _seconds
		var xf := place(_now())
		if still:
			_look = Vector2.ZERO
		else:
			var win := get_tree().root
			var mouse := win.get_mouse_position() / win.get_visible_rect().size.max(Vector2.ONE) * 2.0 - Vector2.ONE
			_look = _look.lerp(mouse.clampf(-1.0, 1.0), 1.0 - exp(-5.0 * delta))
			var near: float = (_now()["tall"] as float) / 3.0
			xf.origin += xf.basis * (Vector3(_look.x * 0.05 + sin(_clock * 0.21) * 0.035, -_look.y * 0.03 + sin(_clock * 0.16 + 1.0) * 0.015, 0) * near)
			xf.basis = xf.basis * Basis(Vector3.UP, deg_to_rad(-_look.x + sin(_clock * 0.13) * 0.25)) * Basis(Vector3.RIGHT, deg_to_rad(-_look.y * 0.6))
		camera.transform = xf
		camera.fov = _now()["fov"]
		if not _rest and _t >= 1.0:
			_rest = true
			settled.emit()
	if _wait > 0:
		_wait -= 1
		if _wait == 0:
			ready_to_show.emit()

# ------------------------------------------------------------------ for the stages with people in them

## A resource loaded in a thread; null until it is there.
func _fetch(path: String) -> Resource:
	if _loaded.has(path):
		return _loaded[path]
	match ResourceLoader.load_threaded_get_status(path):
		ResourceLoader.THREAD_LOAD_LOADED:
			_loaded[path] = ResourceLoader.load_threaded_get(path)
			return _loaded[path]
		ResourceLoader.THREAD_LOAD_INVALID_RESOURCE:
			ResourceLoader.load_threaded_request(path)
	return null

## The held weapon's model, as WeaponDB.get_world_model() will ask for it.
static func held_path(id: String, finish: String) -> String:
	var path := WeaponDB.get_model_path(id, finish)
	var lod := path.replace(".glb", "_lod.glb")
	return lod if ResourceLoader.exists(lod) else path

## Tells `got` where the head joint is each time the body is drawn. head_position() does not know the stance: it is 13 cm too high.
static func watch_head(b: Avatar, got: Callable) -> void:
	var bones := b.find_children("*", "Skeleton3D", true, false)[0] as Skeleton3D
	var head := bones.find_bone("Head")
	bones.skeleton_updated.connect(func() -> void: got.call((bones.global_transform * bones.get_bone_global_pose(head)).origin))
