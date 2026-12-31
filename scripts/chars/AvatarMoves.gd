class_name AvatarMoves
extends RefCounted
## Plays a weapon's first-person moves (ViewClip, scripts/weapons/view/sets/) on the body that holds it, on the same clock,
## so the one who shoots and everybody else see the same thing at the same moment: what the parts of the weapon do, how it is
## turned and jolted, what falls out of it, and which hold each hand is in or on its way to.

var clip: Dictionary = {}          ## the move, {} when the weapon has none of that name
var name: String = ""              ## "shot", "shot_quick", "shot_rail", "reload", "reload_shell" and the other steps of a tube, "draw", "" nothing
var t: float = 0.0                 ## where it is, in the seconds it is written in
var turn := Vector3.ZERO           ## the weapon turned by it, radians: muzzle up, muzzle left, top to the left
var jolt_at := Vector3.ZERO        ## knocked about by the hands: metres (right, up, back)
var jolt_turn := Vector3.ZERO      ## and radians
var arc := Vector3.ZERO            ## its way to the eye and back is not a straight one, radians
var spin := Transform3D.IDENTITY   ## the weapon alone turned about a finger, in its own space, see spins()
var out: Array[Array] = []         ## what has left the weapon since somebody last emptied this: rows of a `do` list

const APART := 64                  ## more keys than any hand has
var no: int = 0                    ## counts the moves begun

var _gun: AvatarKit.Gun
var _far: float = 0.0
var _was: float = 0.0
var _dry: bool = false
var _fed: bool = false             # the reload is done, the news of its rounds may still be on its way
var _open: bool = false            # it stands as the last round left it
var _coil: float = 0.0             # how far a held trigger has charged it
var _moved: bool = false
var _spun: float = 0.0
var _now := Vector3.ZERO
var _over := Spring3.new(2.6, 1.0)               # what is left of a move that was broken off
var _jolt_at := Spring3.new(9.0, 0.75)           # ViewmodelRig's
var _jolt_turn := Spring3.new(9.0, 0.75)
var _ads: float = 0.0
var _rising: float = 0.0
var _burn: float = 0.0
var _wall: float = 0.0
var _lit: bool = false
var _on_wall: bool = false

## `far`: how much of the move is done, 0..1. `rounds`: what the magazine holds. `charge`: how far the trigger has charged it.
func play(gun: AvatarKit.Gun, move: String, far: float, rounds: int, ads: float, charge: float, dt: float) -> void:
	var fresh := dt >= 0.9
	if gun != _gun or move != name or far < _far - 0.001:
		if _gun != null and is_instance_valid(_gun.node):
			_gun.rest()
		_fed = (_fed or name == "reload" and _far > 0.95) and not move.begins_with("shot") and gun == _gun
		_spun = 0.0
		no += 1
		_gun = gun
		# a tube is filled with the action as the last shot left it, until a round has gone straight in
		_dry = _open if move.begins_with("reload_") else rounds == 0 and not _fed
		_open = _open and name != "reload_port"
		name = move
		clip = ViewClip.of(gun.stem, move, _dry)
		_was = -1.0
		_over.snap(_now + _over.value - _turn_at(far * float(clip.get("dur", 0.0))))
	if rounds > 0:
		_fed = false
	if not move.begins_with("reload_"):
		_open = rounds == 0 and not _fed
	_coil = charge if not move.begins_with("shot") else 0.0
	if move.begins_with("shot") and _dry != (rounds == 0):      # the count may come in a moment after the shot
		_dry = rounds == 0
		clip = ViewClip.of(gun.stem, move, _dry)
	_far = far
	t = far * float(clip.get("dur", 0.0))
	_now = _turn_at(t)
	if fresh:
		_over.snap(Vector3.ZERO)
		_jolt_at.snap(Vector3.ZERO)
		_jolt_turn.snap(Vector3.ZERO)
		_was = t
		_ads = ads
	for e: Array in clip.get("do", []):
		if float(e[0]) > _was and float(e[0]) <= t:
			match e[1]:
				"kick":
					_jolt_at.punch((e[2] as Vector3) * (1.0 - 0.75 * ads))
					_jolt_turn.punch((e[3] as Vector3) * (1.0 - 0.75 * ads))
				"case", "brass", "fall", "spill", "vent":
					out.append(e)
	_was = t
	turn = _over.step(Vector3.ZERO, dt)
	turn = (turn + _now) * (PI / 180.0)
	jolt_at = _jolt_at.step(Vector3.ZERO, dt) * 0.01
	jolt_turn = _jolt_turn.step(Vector3.ZERO, dt) * (PI / 180.0)
	arc = Vector3.ZERO
	_rising = move_toward(_rising, 1.0 if ads > _ads else 0.0, dt / 0.06)
	_ads = ads
	if ads > 0.0 and ads < 1.0:
		var aim: Dictionary = ViewClip.tune(gun.stem).get("AIM", {})
		if not aim.is_empty():
			arc = (_angles(aim["out"], ads).lerp(_angles(aim["in"], ads), _rising)) * (PI / 180.0)
	_work_parts()

## What the body goes through knocks the weapon about as well. `burn`: the jets, 0..1, rising as they light; `wall`: -1..1, the
## wall it runs along. At the eye it stays where it is aimed.
func feels(burn: float, wall: float, ads: float) -> void:
	var lit := burn > _burn or burn >= 1.0
	var on := absf(wall) > absf(_wall) or absf(wall) >= 1.0
	var free := 1.0 - ads
	if lit != _lit:      # the push comes from below: the arms sink, then float up as it goes out
		_jolt_at.punch((Vector3(0, -3.2, 1.4) if lit else Vector3(0, 2.2, -0.6)) * free)
		_jolt_turn.punch((Vector3(-6.0, 0, 3.0) if lit else Vector3(4.0, 0, -1.5)) * free)
	if on != _on_wall:
		var side := signf(wall if wall != 0.0 else _wall)
		_jolt_at.punch((Vector3(-1.6 * side, -1.8, 0.8) if on else Vector3(-2.2 * side, 1.6, 0.0)) * free)
		_jolt_turn.punch((Vector3(-3.0, 0, 4.0 * side) if on else Vector3(3.5, 0, -4.0 * side)) * free)
	_lit = lit
	_on_wall = on
	_burn = burn
	_wall = wall

## Whether it is twirled now; then `spin` is how. `starts`: it has only just left the holster, so whatever is left of the
## twirl by the clock is stretched to whole turns.
func spins(starts: bool) -> bool:
	if not clip.has("spin"):
		return false
	var a: float = ViewClip.at(clip["spin"], t)[1].x
	if starts:
		_spun = snappedf(a, 360.0) / a if absf(a) > 180.0 else 0.0
	if a * _spun == 0.0:
		return false
	var b := Basis(Vector3.RIGHT, deg_to_rad(a * _spun))
	var c: Vector3 = (clip["spin"]["about"] as Vector3) / float(_gun.view.get("size", 1.0))
	spin = Transform3D(b, c - b * c)
	return true

func _turn_at(at: float) -> Vector3:
	return _angles(clip.get("gun", {}), at)

static func _angles(tab: Dictionary, at: float) -> Vector3:
	return Vector3(ViewClip.ev(tab["p"], at) if tab.has("p") else 0.0, ViewClip.ev(tab["t"], at) if tab.has("t") else 0.0, ViewClip.ev(tab["r"], at) if tab.has("r") else 0.0)

func _work_parts() -> void:
	var tabs: Dictionary = clip.get("parts", {})
	var stay: Dictionary = _gun.open if _open else {}
	var held: Dictionary = ViewClip.tune(_gun.stem).get("CHARGE", {}) if _coil > 0.0 else {}
	for part: String in _gun.lit:
		var keys: Array = (clip.get("glow", {}) as Dictionary).get(part, held.get("glow", []))
		_gun.glow(part, 1.0 if keys.is_empty() else ViewClip.ev(keys, t if clip.get("glow", {}).has(part) else _coil))
	if tabs.is_empty() and stay.is_empty() and held.is_empty():
		if _moved:
			_gun.rest()
		_moved = false
		return
	_moved = true
	for part: String in _gun.parts:
		var tab: Dictionary = tabs.get(part, stay.get(part, {}))
		var by := Transform3D.IDENTITY
		if tab.has("gone"):
			_gun.show_part(part, false)
		elif not tab.is_empty() or not held.is_empty() and (held["parts"] as Dictionary).has(part):
			var m := ViewClip.at(tab, t) if not tab.is_empty() else ViewClip.at(held["parts"][part], _coil)
			by = Transform3D(ViewmodelRig._euler(m[1]), m[0])
		_gun.turn(part, by)
	_gun.string()
	for e: Array in clip.get("do", []):
		if (e[1] == "fall" or e[1] == "spill" or e[1] == "hide" or e[1] == "show") and float(e[0]) <= t:
			_gun.show_part(e[2], e[1] == "show")

## Which hold a hand ("L" or "R") is in or on its way to: [its name, how far on the way 0..1, a number of this stretch's
## own, how it goes (see ViewClip), the hold it comes from]; empty while the move leaves the hand alone.
func hand(side: String) -> Array:
	var keys: Array = clip.get(side, [])
	if keys.is_empty():
		return []
	var i := keys.size() - 1
	while i >= 0 and t < float(keys[i][0]):
		i -= 1
	if i < 0:
		return []
	var a: Array = keys[i]
	var b: Array = keys[mini(i + 1, keys.size() - 1)]
	return [b[1], clampf((t - float(a[0])) / maxf(0.0001, float(b[0]) - float(a[0])), 0.0, 1.0), no * APART + i, b[2] if b != a and b.size() > 2 else {}, a[1]]
