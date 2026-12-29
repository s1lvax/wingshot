class_name LineupStage
extends MenuStage
## The end of a match: the winners stand together on the terrace over the river (LineupSet), the best player in
## front, while the camera comes round and in to them.

const MOVE := 5.0
# the best player first, then left and right of them, a step back each time
const SPOTS: Array[Vector3] = [Vector3(0, 0, 0), Vector3(-1.1, 0, -1.1), Vector3(1.1, 0, -1.1), Vector3(-2.15, 0, -1.9), Vector3(2.15, 0, -1.9)]
const TURN: Array[float] = [0.0, 0.16, -0.16, 0.3, -0.3]
const LEAST: Array[int] = [0, 1, 1, 2, 2]      # how fine each body may be drawn: one in full, or five cost 300,000 triangles
# how each of them stands (MenuPose): the winners, and the beaten
const PROUD: Array[String] = ["proud", "shouldered", "folded", "low", "planted"]
const BEATEN: Array[String] = ["spent", "propped", "undone", "kneeling", "stricken"]
const TAG := 0.34                              # from the head joint to where a name can stand

var won := true
var _list: Array = []
var _next := 0                                 # who steps in next
var _bodies: Array[Avatar] = []
var _heads: Dictionary = {}                    # body -> the head joint as last drawn
var _dirty := false
var _set: LineupSet

## Best player first, one to five of {name, skin, side, weapon_id, finish, kills}.
func show_players(list: Array, p_won: bool = true) -> void:
	_list = list.slice(0, SPOTS.size())
	won = p_won
	_next = 0
	_dirty = true

## The point over each head, in the order of the list.
func heads() -> Array[Vector3]:
	var out: Array[Vector3] = []
	for b in _bodies:
		out.append(_heads.get(b, b.head_position()) + Vector3(0, TAG, 0))
	return out

func play_in() -> void:
	_push_in(_opening(), shot(SPOTS[0], Vector2(0.5, 0.80), 3.5, 30.0, 0.0, 1.0), MOVE)

func _opening() -> Dictionary:
	return shot(Vector3(0.5, 0.0, -0.3), Vector2(0.42, 0.88), 4.3, 30.0, 28.0, 4.0)

func _arrived() -> void:
	camera.far = 400.0
	_to = _opening()
	ready_to_show.connect(play_in)

func _complete() -> bool:
	return not _dirty and not _bodies.is_empty()

func _animate(_delta: float) -> void:
	if not _dirty:
		return
	for p: Dictionary in _list:
		for path: String in ["res://assets/models/characters/%s.glb" % p["skin"], held_path(_weapon(p), _finish(p))]:
			if ResourceLoader.exists(path) and _fetch(path) == null:
				return
	if _next == 0:
		for b in _bodies:
			b.queue_free()
		_bodies.clear()
		_heads.clear()
	if _next < _list.size():      # one a frame: five at once would stop the picture for a moment
		_step_in(_next)
		_next += 1
		return
	_dirty = false
	_set.mood(won)
	if is_loaded():
		play_in()

func _step_in(i: int) -> void:
	var p: Dictionary = _list[i]
	var b := Avatar.showcase(self, p["skin"], UI.team_color(str(p.get("side", "attack"))), _weapon(p))
	b.state.weapon_finish = _finish(p)
	b.least_level = 2 if low and i > 0 else LEAST[i]
	b.position = SPOTS[i]
	b.rotation.y = PI + TURN[i]
	MenuPose.give(b, (PROUD if won else BEATEN)[i], i * 0.83)      # not all five breathing as one
	watch_head(b, func(at: Vector3) -> void: _heads[b] = at)
	_bodies.append(b)

func _weapon(p: Dictionary) -> String:
	return str(p.get("weapon_id", "shrike"))

func _finish(p: Dictionary) -> String:
	var f := str(p.get("finish", ""))
	return f if f != "" else "carbon"

func _make() -> StageKit:
	_set = LineupSet.new(low, "lineup")
	return _set
