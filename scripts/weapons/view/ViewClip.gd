class_name ViewClip
extends RefCounted

# The first-person moves of every weapon: keys against time, one file a weapon (sets/). ViewmodelRig plays them;
# whoever has to keep step with them (the bodies other players see) asks beats().
#
# A move is a dictionary:
#   dur     seconds as written. A shot, a reload and a draw are played faster or slower to last what the match gives.
#   gun     what the weapon does on top of the way it is carried: x y z metres (right, up, back), p t r degrees
#           (p + = muzzle up, t + = muzzle left, r - = the top leans right and the left side shows)
#   head    the eye with it, p t r degrees, small
#   parts   the weapon's own parts, away from where they rest: {"bolt": {"z": keys, "r": keys}}, the same letters
#   L, R    the hands: [[t, pose, how], ..]: at t the hand is there, in between it travels. how:
#             via   a bulge of its path, metres in the eye's space       open  0..1, how far the fingers open on the way
#             ease  "hit" lands at speed, "go" leaves at speed
#   finger  0..1, the trigger finger's squeeze
#   spin    the weapon alone turning about a point of it while the hands stay: {"about": Vector3, and letters as in gun}
#   do      [[t, what, ..], ..], see ViewmodelRig._do
#   stay    parts that are left standing where they are, until the next reload; {"gone": 1}: out of sight
#   hold    seconds the last pose is kept when the move is over, for a step of a reload the match has yet to follow up
#   mix     seconds in which whatever was going on before is blended away
#   index   how many pockets the move turns the part "drum" on: its r begins 45 degrees short for each, and ends at 0
#   glow    how brightly a part shines, 1 = as it is painted: {"fins": keys} (only the parts named in the set's GLOW)
#   beats   names for moments, for others: {"bolt_back": 0.24}
#   prime   (of a throw) what is done to a throwable that waits in the hand, on a clock of its own: "L" and "do" as above, and
#           "hand": what the hand that holds it does besides, letters as in gun
# A key is [time, value] (it comes to rest there) or [time, value, 1] (it passes through at speed).
# `<move>_dry` is the same move with the last round gone; shot_quick follows another shot at once, from the hip.
# CHARGE: a weapon that is charged by holding the trigger: gun, parts and finger as above and glow (keys for every part in
# GLOW), but with the charge, 0..1, for the time. The shot it lets go is shot_rail, with RECOIL_RAIL.
# A weapon fed round by round has reload_start (or reload_port), reload_shell and reload_end in reload's place; there
# `_dry` is the step taken with the action still open, and the one that follows a reload_port.
# PROPS: things a hand brings to the weapon: parts like its own ("round"), out of sight until a move shows them.
# THERMAL: the part "thermal" is a housing that stands open, and shuts over the optic while the weapon is at the eye (Tormenta).

const BODY := preload("res://scripts/weapons/view/sets/Body.gd")            # moves that are the same whatever is in the hands
const SETS := {
	"karambit": preload("res://scripts/weapons/view/sets/Karambit.gd"),      # (its moves are written otherwise: KnifeMoves)
	"shrike": preload("res://scripts/weapons/view/sets/Shrike.gd"),
	"estalo": preload("res://scripts/weapons/view/sets/Estalo.gd"),
	"fagulha": preload("res://scripts/weapons/view/sets/Fagulha.gd"),
	"peregrine": preload("res://scripts/weapons/view/sets/Kairos.gd"),
	"harrier": preload("res://scripts/weapons/view/sets/Tormenta.gd"),
	"merlin": preload("res://scripts/weapons/view/sets/Pilum.gd"),
	"kestrel": preload("res://scripts/weapons/view/sets/Velox.gd"),
	"acor": preload("res://scripts/weapons/view/sets/Acor.gd"),
	"brecha": preload("res://scripts/weapons/view/sets/Brecha.gd"),
	"virote": preload("res://scripts/weapons/view/sets/Virote.gd"),
}

static var _tunes: Dictionary = {}

# A weapon moves like the model it is drawn with, also when it borrows another's file
static func stem(path: String) -> String:
	return path.get_file().get_slice(".", 0).get_slice("_", 0)

# every table of a weapon's file: CLIPS, RECOIL, CARRY, WALK, RUN, AIM, POSES
static func tune(st: String) -> Dictionary:
	if not _tunes.has(st):
		_tunes[st] = (SETS[st] as GDScript).get_script_constant_map() if SETS.has(st) else {}
	return _tunes[st]

static func of(st: String, move: String, dry: bool = false) -> Dictionary:
	var clips: Dictionary = tune(st).get("CLIPS", {})
	return clips[move + "_dry"] if dry and clips.has(move + "_dry") else clips.get(move, BODY.CLIPS.get(move, {}))

# how long the match lets a move take
static func seconds(weapon_id: String, move: String) -> float:
	var spec := WeaponDB.get_spec(weapon_id)
	match move:
		"shot": return float(spec["cycle_time"]) - WeaponDB.FIRE_GRACE_SEC
		"reload": return float(spec["reload_time"])
		"draw": return float(spec["draw_block"])
	return float(of(stem(WeaponDB.get_model_path(weapon_id, "carbon")), move).get("dur", 0.0))

# When things happen in a move, in seconds from its start as the match plays it: {"hand_off": .., "bolt_back": .., "end": ..}.
# move: "shot", "reload", "draw" or "away"; empty: the magazine has run dry (another shot, another reload)
static func beats(weapon_id: String, move: String, empty: bool = false) -> Dictionary:
	var c := of(stem(WeaponDB.get_model_path(weapon_id, "carbon")), move, empty)
	var end := seconds(weapon_id, move)
	var out := {"end": end}
	for b: String in c.get("beats", {}):
		out[b] = float(c["beats"][b]) * end / float(c["dur"])
	return out

# ---- curves ------------------------------------------------------------------------------------------------------

static func _slope(keys: Array, i: int) -> float:
	if (keys[i] as Array).size() < 3:
		return 0.0
	var a: Array = keys[maxi(i - 1, 0)]
	var b: Array = keys[mini(i + 1, keys.size() - 1)]
	return (float(b[1]) - float(a[1])) / maxf(0.0001, float(b[0]) - float(a[0]))

static func ev(keys: Array, t: float) -> float:
	var n := keys.size()
	if t <= float(keys[0][0]):
		return keys[0][1]
	if t >= float(keys[n - 1][0]):
		return keys[n - 1][1]
	var i := 1
	while float(keys[i][0]) < t:
		i += 1
	var h: float = float(keys[i][0]) - float(keys[i - 1][0])
	var u := (t - float(keys[i - 1][0])) / h
	var u2 := u * u
	var u3 := u2 * u
	return (2.0 * u3 - 3.0 * u2 + 1.0) * float(keys[i - 1][1]) + (u3 - 2.0 * u2 + u) * _slope(keys, i - 1) * h \
		+ (-2.0 * u3 + 3.0 * u2) * float(keys[i][1]) + (u3 - u2) * _slope(keys, i) * h

# [place, turn in degrees] of a table with some of x y z p t r
static func at(tab: Dictionary, t: float) -> Array:
	return [Vector3(ev(tab["x"], t) if tab.has("x") else 0.0, ev(tab["y"], t) if tab.has("y") else 0.0, ev(tab["z"], t) if tab.has("z") else 0.0),
		Vector3(ev(tab["p"], t) if tab.has("p") else 0.0, ev(tab["t"], t) if tab.has("t") else 0.0, ev(tab["r"], t) if tab.has("r") else 0.0)]

# The same for a table of swings that go round with the stride: each letter [a, b, c, d] = a sin(phase + b) for the
# stride (left foot to left foot) + c sin(2 phase + d) for every footfall, which is where phase passes a whole pi.
# Legs are not a clock. The weight drops on to a foot in a third of the step and is lifted off it in the rest (LILT), and
# one foot is trodden harder than the other (LEAD): the figure of eight it draws leans, and its two loops differ.
const LILT := 0.22
const LEAD := 0.24

static func wave(tab: Dictionary, phase: float) -> Array:
	var foot := 1.0 + LEAD * cos(phase - 0.6)
	phase += LILT * sin(2.0 * phase + 1.2)
	var v: Array[float] = []
	for k: String in ["x", "y", "z", "p", "t", "r"]:
		var w: Array = tab.get(k, [0.0, 0.0, 0.0, 0.0])
		v.append(float(w[0]) * sin(phase + float(w[1])) + float(w[2]) * foot * sin(2.0 * phase + float(w[3])))
	return [Vector3(v[0], v[1], v[2]), Vector3(v[3], v[4], v[5])]
