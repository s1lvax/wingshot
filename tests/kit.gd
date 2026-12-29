extends RefCounted
## What every test file shares: checks that record instead of stopping, and a body driven by held keys.

const DT := 1.0 / 60.0
## Every multiplier a player can have on foot: each weapon, and each weapon during the Stoop streak.
const MULTS: Array[float] = [0.86, 0.94, 0.95, 1.0, 1.03, 1.09, 0.86 * 1.2, 1.2, 1.09 * 1.2]

var failures: Array[String] = []
var notes: Array[String] = []
var full: bool = false
var tree: SceneTree

func ok(cond: bool, what: String) -> bool:
	if not cond:
		failures.append(what)
	return cond

func eq(got: Variant, want: Variant, what: String) -> bool:
	return ok(got == want, "%s: got %s, wanted %s" % [what, str(got), str(want)])

func between(got: float, lo: float, hi: float, what: String) -> bool:
	return ok(got >= lo and got <= hi, "%s: %.4f is not within %s to %s" % [what, got, str(lo), str(hi)])

func note(text: String) -> void:
	notes.append(text)

## Seeded random numbers in 0..1, so a failing random test fails the same way every run.
static func seeded(p_seed: int) -> Callable:
	var rng := RandomNumberGenerator.new()
	rng.seed = p_seed
	return func() -> float: return rng.randf()

static func flat(half: float = 120.0, max_y: float = 40.0) -> MapData:
	return MapData.flat(half, max_y)

static func box(m: MapData, id: String, mn: Array, mx: Array, kind: String = "platform") -> void:
	var tall: bool = (kind == "wall" or kind == "pillar") and float(mx[1]) - float(mn[1]) >= 2.6
	m.add_box_f(mn[0], mn[1], mn[2], mx[0], mx[1], mx[2], tall, id)

## A staircase climbing toward -Z, first riser at z = z0. Each step is a full block from the ground. Returns the top.
static func stairs(m: MapData, z0: float, steps: int, riser: float = 0.2, tread: float = 0.3, half_width: float = 0.8, landing: float = 6.0) -> float:
	for i in steps:
		var far := z0 - i * tread - landing if i == steps - 1 else z0 - (i + 1) * tread
		box(m, "stair_%d" % i, [-half_width, 0.0, far], [half_width, (i + 1) * riser, z0 - i * tread])
	return steps * riser

## A long wall along Z with its face at x = 0.5, on the right of a body running toward -Z at x = 0.
static func wall_map() -> MapData:
	var m := flat()
	box(m, "wall_east", [0.5, 0.0, -110.0], [1.5, 12.0, 110.0], "wall")
	return m

class Sim:
	var map: MapData
	var body := MoveBody.new()
	var mult: float = 1.0
	var time: float = 0.0
	var _held_jump: bool = false
	var _boosted: bool = false
	var _held_crouch: bool = false

	func _init(p_map: MapData, pos: Vector3 = Vector3.ZERO, p_mult: float = 1.0) -> void:
		map = p_map
		mult = p_mult
		body.px = pos.x; body.py = pos.y; body.pz = pos.z

	func place(x: float, y: float, z: float) -> Sim:
		body.px = x; body.py = y; body.pz = z
		return self

	func make_input(keys: Dictionary) -> MoveInput:
		var inp := MoveInput.new()
		inp.dt = keys.get("dt", 1.0 / 60.0)
		inp.forward = keys.get("forward", 0.0)
		inp.right = keys.get("right", 0.0)
		inp.yaw = keys.get("yaw", 0.0)
		inp.jump = keys.get("jump", false)
		# A held jump means "jump, then boost": the key comes up for one step in the air and goes down again,
		# the quickest second press a player can make. `plain_hold` keeps the key down as given.
		if body.state != MoveBody.AIRBORNE:
			_boosted = false
		elif inp.jump and _held_jump and not _boosted and not keys.has("jump_pressed") and not keys.get("plain_hold", false) and body.thrust_cut:
			inp.jump = false # once per airtime
			_boosted = true
		inp.crouch = keys.get("crouch", false)
		inp.sprint = keys.get("sprint", false)
		inp.ads = keys.get("ads", false)
		inp.jump_pressed = keys["jump_pressed"] if keys.has("jump_pressed") else (inp.jump and not _held_jump)
		inp.crouch_pressed = keys["crouch_pressed"] if keys.has("crouch_pressed") else (inp.crouch and not _held_crouch)
		_held_jump = inp.jump
		_held_crouch = inp.crouch
		return inp

	func step(keys: Dictionary = {}) -> MoveBody:
		var inp := make_input(keys)
		MoveSim.step(body, inp, map, mult, false)
		time += inp.dt
		return body

	## Holds the keys for `seconds`. `each` runs after every step; returning true stops early.
	func run(seconds: float, keys: Dictionary = {}, each: Callable = Callable()) -> MoveBody:
		var steps := roundi(seconds / float(keys.get("dt", 1.0 / 60.0)))
		for i in steps:
			step(keys)
			if each.is_valid() and each.call(body) == true:
				break
		return body

	func speed() -> float:
		return body.speed_xz()

	func grounded() -> bool:
		return body.on_ground()
