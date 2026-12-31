class_name AvatarArms
extends RefCounted
## The weapons and both arms of a body, worked out on the reference body after its spine: how the weapon is held, what each
## hand is at, and what moves on the weapon meanwhile. Metres, in the shooter's own level axes from the middle of the
## shoulders: x to the right, y up, z back, so a weapon held level at the target has no turn at all.
## What the hands and the weapon do in a shot, a reload and a draw is the first-person view's (AvatarMoves).

const HA_L := AvatarPose.HA_L
const HA_R := AvatarPose.HA_R
const UA_L := AvatarPose.UA_L
const UA_R := AvatarPose.UA_R
enum { HELD, SWUNG, ASIDE, AWAY }        # a weapon is in its hold | goes with the swinging arm | hangs in the left hand | is on the back or the hip
enum { GRIP, WORK, FORE, BELT, WALL, LEDGE, ARM, THROW, GUARD, STROKE, SIDE }      # what a hand is at; WORK: a part of the weapon; ARM: where the clip has it; SIDE: by the hip

# how a hand lies on a weapon: [where the fingers point, where the palm faces], in weapon space
const ON_GRIP := [Vector3(0, -0.30, -1), Vector3(-1, 0, 0)]
const ON_KNIFE := [Vector3(0, -1, 0), Vector3(1, 0, 0)]
const UNDER_FORE := [Vector3(0.60, 0.22, -0.77), Vector3(0.25, 0.95, 0.1)]
const ROUND_GRIP := [Vector3(0.75, -0.25, -0.6), Vector3(0.75, 0.25, 0.6)]
# the Karambit held out in a reverse grip: the fist up, the ring over the first finger, the blade out of the bottom, and this way its edge
const EDGE := Vector3(-0.15, 0.42, -0.9)
# across the back, butt over the right shoulder, and at the right hip, muzzle down: [its turn, where it is from the bone, which point of it is there]
const ON_BACK := [Basis(Vector3(0, 0, 1), Vector3(0.766, -0.643, 0), Vector3(0.643, 0.766, 0)), Vector3(-0.02, 0.05, 0.19), Vector3(0, 0.02, -0.23)]
const AT_HIP := [Basis(Vector3(1, 0, 0), Vector3(0, -0.25, -0.97), Vector3(0, 0.97, -0.25)), Vector3(0.20, 0.0, 0.02), Vector3(0, 0.0, -0.04)]
const IN_FRONT := Vector3(0.0, -0.46, -0.30)            # what both hands carry to the ground, from the shoulders
const ROUND_THE_LEFT := Vector3(-0.40, -0.06, 0.0)      # a rifle goes to the back and comes from it past the left arm, the left hand on it
const MOVES := 1 << 20                                  # numbers from here on are stretches of moves, below are weapons
const ON_WALL := Vector3(0.30, -0.40, -0.12)            # where a hand feels its way along a wall, from its shoulder: the body leans 30 degrees away, so this is at the ribs
const SHRUGS := 0.07                                    # metres a shoulder goes up, ahead or back to the butt of a rifle at the eye
const FLAT_ON_WALL := Vector3(0.15, 0.30, -0.94)        # and its fingers
# How each throwable is held and thrown: [seconds, palm from the shoulder, where the fingers point, where the palm faces]; it
# leaves the hand at 0.20 s whichever it is. The flash is snapped from behind the ear, the smoke slung underarm from beside the
# hip, the bottle held out upright and lobbed over the top. "turn" and "lean" are the chest's, degrees to the right and radians
# ahead; they are nothing again when the throw is over. "prime": what a free left hand does to it: [seconds, how far it is there].
const THROWS := {
	"flash": {"keys": [
		[0.0, Vector3(0.09, 0.0, -0.17), Vector3(-0.15, 1.0, -0.05), Vector3(-0.35, -0.05, -1.0)],
		[0.10, Vector3(0.15, 0.12, 0.05), Vector3(-0.15, 0.85, 0.52), Vector3(-0.35, 0.52, -0.85)],
		[0.20, Vector3(0.0, 0.20, -0.48), Vector3(-0.15, 0.66, -0.75), Vector3(-0.35, -0.75, -0.66)],
		[0.34, Vector3(-0.20, -0.10, -0.42), Vector3(-0.15, -0.13, -0.99), Vector3(-0.35, -0.99, 0.13)]],
		"turn": [[0.0, 12.0], [0.10, 34.0], [0.21, -22.0], [0.29, -18.0], [0.42, 0.0]], "lean": [[0.0, 0.0], [0.10, -0.06], [0.22, 0.13], [0.42, 0.0]],
		"pole": [[0.0, -0.6], [0.09, 0.35], [0.20, 0.1], [0.36, -0.6]],
		"prime": [[0.05, 0.0], [0.20, 1.0], [0.29, 1.0], [0.36, 0.0]], "at": Vector3(-0.055, 0.045, -0.02), "off": Vector3(-0.15, -0.02, 0.05)},
	"smoke": {"keys": [
		[0.0, Vector3(0.07, -0.27, -0.24), Vector3(-0.35, 0.10, -0.95), Vector3(-1.0, 0.0, 0.3)],
		[0.10, Vector3(0.15, -0.42, 0.13), Vector3(0.05, -0.92, 0.35), Vector3(-1.0, -0.1, -0.2)],
		[0.20, Vector3(0.02, -0.06, -0.50), Vector3(-0.10, -0.05, -1.0), Vector3(-0.75, 0.65, -0.05)],
		[0.34, Vector3(-0.10, 0.17, -0.40), Vector3(-0.25, 0.75, -0.60), Vector3(-0.60, 0.45, 0.65)]],
		"turn": [[0.0, 6.0], [0.10, 28.0], [0.21, -12.0], [0.30, -9.0], [0.42, 0.0]], "lean": [[0.0, 0.0], [0.10, 0.12], [0.24, 0.05], [0.42, 0.0]],
		"pole": [[0.0, -0.8], [0.10, -0.2], [0.20, -0.7], [0.36, -0.8]],
		"prime": [[0.08, 0.0], [0.24, 1.0], [0.36, 1.0], [0.45, 0.0]], "at": Vector3(-0.055, 0.060, -0.01), "off": Vector3(-0.16, -0.12, 0.10)},
	"molly": {"keys": [
		[0.0, Vector3(0.17, -0.02, -0.25), Vector3(-0.25, 0.20, -0.95), Vector3(-1.0, 0.0, 0.2)],
		[0.10, Vector3(0.20, 0.17, 0.09), Vector3(-0.15, 0.66, 0.75), Vector3(-0.45, 0.75, -0.60)],
		[0.20, Vector3(0.0, 0.32, -0.38), Vector3(-0.15, 0.90, -0.40), Vector3(-0.40, -0.40, -0.90)],
		[0.34, Vector3(-0.30, -0.26, -0.36), Vector3(-0.20, -0.45, -0.90), Vector3(-0.35, -0.90, 0.45)]],
		"turn": [[0.0, 16.0], [0.10, 44.0], [0.22, -30.0], [0.30, -24.0], [0.42, 0.0]], "lean": [[0.0, 0.0], [0.10, -0.11], [0.24, 0.20], [0.42, 0.0]],
		"pole": [[0.0, -0.7], [0.09, 0.45], [0.20, 0.3], [0.36, -0.6]],
		"prime": [[0.10, 0.0], [0.28, 1.0], [0.50, 1.0], [0.66, 0.0]], "at": Vector3(-0.075, 0.105, -0.03), "off": Vector3(-0.05, -0.20, 0.04)},
}
const COUNTERS := [[0.0, Vector3.ZERO], [0.10, Vector3(-0.05, 0.12, -0.16)], [0.21, Vector3(0.02, -0.06, 0.10)], [0.42, Vector3.ZERO]]      # and a free left hand to the throw: out at the target, then in to the ribs
const HALF_ROUND := Basis(Vector3(-1, 0, 0), Vector3(0, 1, 0), Vector3(0, 0, -1))      # a bone's axes (left, up, ahead) seen as (right, up, back)

## Goes from one place to the next without a jump: told where it should be and what keeps it there, it leaves from where
## it was whenever that changes, and has arrived `sec` later.
class Mover:
	var at := Vector3.ZERO
	var turn := Quaternion.IDENTITY
	var bend: float = 0.0                ## of a hand: how far its elbow is turned about the arm from where it hangs by itself, radians
	var by: int = -1
	var left: float = 0.0                ## of the way, 1 at the start
	var _v := Vector3.ZERO
	var _t: float = 1.0
	var _sec: float = 1.0
	var _off := Vector3.ZERO
	var _off_v := Vector3.ZERO
	var _off_turn := Quaternion.IDENTITY
	var _off_bend: float = 0.0
	var _arc := Vector3.ZERO
	var _timed: bool = false

	## `far`: how much of the way is done, when something else keeps the time; `ease`: ViewClip's.
	func go(keeper: int, to: Vector3, to_turn: Quaternion, sec: float, dt: float, to_bend := 0.0, arc := Vector3.ZERO, far := -1.0, ease := "") -> void:
		var was := at
		if keeper != by:
			_t = 1.0
			if by >= 0 and dt < 0.9:
				_t = 0.0
				_sec = maxf(sec, 0.02)
				_off = at - to
				_off_v = Vector3.ZERO if far >= 0.0 or (_timed and left < 0.02) else _v.limit_length(4.0)
				_off_turn = turn * to_turn.inverse()
				_off_bend = wrapf(bend - to_bend, -PI, PI)
				_arc = arc
			by = keeper
			_timed = far >= 0.0
		at = to
		turn = to_turn
		bend = to_bend
		left = 0.0
		if _t < 1.0:
			_t = minf(1.0, _t + dt / _sec) if far < 0.0 else far
			match ease:
				"hit": left = 1.0 - pow(_t, 2.4)
				"go": left = pow(1.0 - _t, 2.4)
				_: left = 1.0 - smoothstep(0.0, 1.0, _t)
			at += _off * left + _off_v * (_sec * _t * (1.0 - _t) * (1.0 - _t)) + _arc * sin(PI * (1.0 - left))
			turn = (_off_turn * to_turn).slerp(to_turn, 1.0 - left)
			bend += _off_bend * left
		_v = (at - was) / maxf(dt, 0.00001)

	## The next place is reached from down by the right thigh: something new in the hands.
	func come_from_below() -> void:
		by = AWAY
		at = Vector3(0.22, -0.55, -0.12)
		turn = Quaternion(Vector3.RIGHT, -1.0)
		_v = Vector3.ZERO

# --- fed by Avatar ---
var gun: AvatarKit.Gun                   ## the one in use
var old: AvatarKit.Gun                   ## the one being put away for it, null if it was left behind
var guns: Array[AvatarKit.Gun] = []      ## all the body carries
var goal: PackedFloat32Array             ## the hold wanted (a row of AvatarHolds)
var quick: float = 20.0
var rounds: int = 99                     ## in its magazine
var shot: float = -1.0                   ## seconds since the last shot, -1 when all of it is over
var cycle: float = 1.0                   ## how long until the next one
var fans: bool = false                   ## it came right after another one, from the hip
var railed: bool = false                 ## it was a charged one
var charge: float = 0.0                  ## how far a held trigger has charged the weapon, 0..1
var reload: float = -1.0                 ## seconds into a reload, -1 none
var reload_sec: float = 2.0
var reload_move: String = "reload"       ## a tube is filled in steps: reload_start or reload_port, reload_shell for each round, reload_end
var swap: float = 9.0                    ## seconds since this weapon was asked for
var swap_sec: float = 0.5
var fetches: bool = false                ## it was put away for something else and is taken out again
var nade: Node3D                         ## the throwable in the right hand
var bomb: Node3D                         ## what both hands set down on the ground
var bench := Vector3.ZERO                ## where on the ground they work, metres from between the feet: left, up, ahead
var throw_at: float = -1.0               ## seconds since the arm went forward
var stroke: float = -1.0                 ## seconds into a stroke of the knife
var backhand: bool = false
var heavy: float = 0.0                   ## over 0 for the heavy cut: seconds until its blade lands
var step: float = 0.0                    ## where a running body is in its pair of steps, 0 the left foot under it
var going: float = 0.0                   ## 0 standing, 1 running, 1.5 flat out
var feels_wall: float = 0.0              ## a hand on the wall it runs along: -1 the left one, 1 the right one
var one_hand: bool = false               ## flat out with a weapon that is then carried in one hand

# --- read by AvatarPose and Avatar ---
var chest_turn: float = 0.0              ## the chest turned to the right, radians
var chest_lean: float = 0.0              ## and leaned ahead
var glance: float = 0.0                  ## 0..1 the eyes on the hands' work
var moves := AvatarMoves.new()

var _p: AvatarPose
var _thrown := "flash"                   # the last throwable in the hand
var _primed: float = 0.0                 # for how long it has been there
var _held_turn: float = 0.0              # how far the chest is turned for it, degrees
var _h := PackedFloat32Array()           # the hold as it is, and how fast it changes
var _hv := PackedFloat32Array()
var _flat := Basis()                     # the shooter's axes in the skeleton
var _mid := Vector3.ZERO
var _hands: Array[Mover] = [Mover.new(), Mover.new()]
var _palm: Array[Vector3] = [Vector3.ZERO, Vector3.ZERO]      # wrist to the middle of the palm, in the hand
var _ahead: Array[Quaternion] = [Quaternion.IDENTITY, Quaternion.IDENTITY]     # a hand held out ahead, thumb up
var _along: Array[Vector3] = [Vector3.ZERO, Vector3.ZERO]     # the way its fingers point, in the hand
# each hand's roll about its fingers and the rest of its turn, from its natural one: now, when it left for where it is going, and the roll there
var _roll: Array[float] = [0.0, 0.0]
var _roll_from: Array[float] = [0.0, 0.0]
var _roll_to: Array[float] = [0.0, 0.0]
var _swing: Array[Quaternion] = [Quaternion.IDENTITY, Quaternion.IDENTITY]
var _swing_from: Array[Quaternion] = [Quaternion.IDENTITY, Quaternion.IDENTITY]
var _lay: Dictionary = {}                # the constants above as hand turns
var _knife_out := Basis()
var _in_hand := Transform3D()            # the weapon from the right hand's bone, at the moment its owner died
var _spare: float = 0.0                  # how much further back along the fore-end the left hand could be, metres
var _on_fore := Vector3.ZERO             # where the left palm is on a rifle, from its grip, in weapon space
var _loose: String = ""                  # the part that is off the weapon, how far off, and how far the hand is on its way to the belt with it, 0..1
var _off_by: float = 0.0
var _to_belt: float = 0.0
var _belt_goal: float = 0.0
var _brings: String = ""                 # the part a hand has with it, and the hold it has it in
var _brought: String = ""
var _busy_for: float = 0.0               # how long they have been at it, where the thing is, and where the take has the right hand, about its middle
var _thing := Vector3.ZERO
var _idle := Vector3.ZERO
var _fiddle := Vector3.ZERO
var _holds: Dictionary = {}              # the first-person view's holds as this body has them, by weapon model and name, see _hold

func bind(pose: AvatarPose) -> void:
	_p = pose
	for s in 2:
		_palm[s] = pose._rest_hand[s].transposed() * Vector3(0.085 if s == 0 else -0.085, -0.02, 0.0)
		_along[s] = pose._rest_hand[s].transposed() * Vector3(1 if s == 0 else -1, 0, 0)
		_ahead[s] = pose._hand_basis(s, Vector3.FORWARD, Vector3(1 if s == 0 else -1, 0, 0)).get_rotation_quaternion()
		_hands[s] = Mover.new()
	for row: Array in [["grip", 1, ON_GRIP], ["knife", 1, ON_KNIFE], ["fore", 0, UNDER_FORE], ["round", 0, ROUND_GRIP]]:
		_lay[row[0]] = pose._hand_basis(row[1], row[2][0], row[2][1])
	var edge := EDGE.normalized()
	var side := (Vector3.LEFT - edge * edge.dot(Vector3.LEFT)).normalized()
	_knife_out = Basis(side, -edge, edge.cross(side))

## Where a hold is on its way to. Runs before the spine, which turns under the weapon.
func settle(dt: float) -> void:
	var busy := cycle - WeaponDB.FIRE_GRACE_SEC
	if reload >= 0.0:
		moves.play(gun, reload_move, reload / reload_sec, rounds, _p.ads, 0.0, dt)
	elif shot >= 0.0 and shot < busy:
		var other := "shot_rail" if railed else ("shot_quick" if fans and rounds > 0 else "shot")
		moves.play(gun, other if not ViewClip.of(gun.stem, other).is_empty() else "shot", shot / busy, rounds, _p.ads, 0.0, dt)
	elif swap < swap_sec:
		moves.play(gun, "draw", clampf((swap - 0.08) / (swap_sec - 0.08), 0.0, 1.0), rounds, _p.ads, 0.0, dt)
	else:
		moves.play(gun, "", 0.0, rounds, _p.ads, charge, dt)
	moves.feels(_p.thrust, _p.wall, _p.ads)
	if _h.is_empty() or dt >= 0.9:
		_h = goal.duplicate()
		_hv.resize(_h.size())
		_hv.fill(0.0)
	else:
		var e := exp(-quick * dt)
		for i in AvatarHolds.COUNT:
			var d := _h[i] - goal[i]
			var b := _hv[i] + quick * d
			_h[i] = goal[i] + (d + b * dt) * e
			_hv[i] = (_hv[i] - quick * b * dt) * e
	var hold := gun.hold
	var kick := kicks()
	chest_turn = lerpf(_h[AvatarHolds.BLADE] - 0.3 * moves.turn.y, deg_to_rad(hold["aim"][0]), _aimed()) + deg_to_rad(kick[2]) * _p.recoil
	chest_lean = -deg_to_rad(kick[3]) * _p.recoil
	if throw_at >= 0.0:
		_held_turn = float(THROWS[_what()]["turn"][0][1])
		chest_turn += deg_to_rad(ViewmodelRig.curve(THROWS[_what()]["turn"], throw_at))
		chest_lean += ViewmodelRig.curve(THROWS[_what()]["lean"], throw_at)
		if throw_at > 0.1:
			_held_turn = 0.0
	else:
		_held_turn = lerpf(_held_turn, float(THROWS[_what()]["turn"][0][1]) if nade != null else 0.0, 1.0 - exp(-14.0 * dt))
		chest_turn += deg_to_rad(_held_turn)
	if stroke >= 0.0:
		chest_turn += deg_to_rad(ViewmodelRig.curve([[0.0, 0.0], [0.07, -42.0], [0.21, 24.0], [0.29, 26.0], [0.50, 0.0]] if backhand
			else [[0.0, 0.0], [0.05, 22.0], [0.19, -46.0], [0.27, -48.0], [0.50, 0.0]], stroke))
		chest_lean += ViewmodelRig.curve([[0.0, 0.0], [0.15, 0.12], [0.50, 0.0]], stroke)
	var haul := moves.hand("L")
	if not haul.is_empty() and haul[0] == "l_draw" and haul[4] == "l_draw":      # a crossbow's string is drawn with the back, harder the further it comes
		var pull := haul[1] * haul[1] * (1.0 - smoothstep(0.93, 1.0, haul[1])) as float
		chest_turn -= 0.30 * pull
		chest_lean -= 0.12 * pull
	# the eyes are on the work, and up again while the hand is at the belt for the next magazine
	var look := 0.0
	if reload >= 0.0:
		for side: String in ["L", "R"]:
			var h := moves.hand(side)
			if not h.is_empty() and not _is_grip(h[0]):
				look = maxf(look, {"l_support": 0.0, "l_pouch": 0.3, "l_quiver": 0.3}.get(h[0], 1.0))
	glance = lerpf(glance, look, 1.0 - exp(-8.0 * dt))
	chest_lean += 0.10 * glance

## The row of the hold for the last shot.
func kicks() -> Array:
	return gun.hold["rail"] if railed and gun.hold.has("rail") else gun.hold["kick"]

## How far the sight is at the eye.
func _aimed() -> float:
	return 0.0 if gun.hold["kind"] == &"knife" else smoothstep(0.0, 1.0, _p.ads)

func solve(dt: float) -> void:
	var rp := _p.rp
	var yaw := Basis(Vector3.UP, _p.twist)
	_flat = Basis(yaw * Vector3(-1, 0, 0), Vector3.UP, yaw * Vector3(0, 0, -1))
	_mid = (rp[UA_R] + rp[UA_L]) * 0.5
	var inv := _flat.transposed()
	var aimed := _aimed()
	# this body holds the weapon at its own shoulder and its own eye, a little off the reference body's, and clear of its own chest
	var own := (_p.gp[UA_R] * _p.unit - rp[UA_R]).lerp(_p.gp[AvatarPose.HEAD] * _p.unit - rp[AvatarPose.HEAD], aimed)
	own -= _p.chest.z * _p.thick
	_p._own = own
	var sh_r := inv * (rp[UA_R] - _mid)
	var sh_l := -sh_r
	var kind: StringName = gun.hold["kind"]
	var id := 16 * gun.no
	var busy := nade != null or throw_at >= 0.0                     # the right hand has a throwable
	_primed = _primed + dt if nade != null and throw_at < 0.0 else 0.0
	var let_go := maxf(0.34 * swap_sec, 0.10) if old != null else 0.0      # until then the old weapon is still in a hand: a rifle in the left, others in the right
	var slung: bool = old != null and old.hold["kind"] == &"rifle"
	var changes := old != null or fetches
	var picked := maxf((0.28 if slung and kind != &"rifle" else 0.46) * swap_sec, 0.14) if changes else 0.0      # from then on the new one comes along

	# --- the weapon in use
	var b: Basis
	var at: Vector3
	var place := HELD
	var sec := 0.16
	var arc := Vector3.ZERO
	if _p.free_arms or swap < picked or (busy and kind != &"rifle"):
		place = AWAY
		sec = 0.2
		if _p.free_arms:
			sec = 0.4
			arc = ROUND_THE_LEFT if kind == &"rifle" else Vector3(0.05, 0, 0)
	elif busy or (feels_wall > 0.5 and kind == &"rifle"):
		place = ASIDE
	elif stroke >= 0.0 or (one_hand and gun.hold["one"] == "swing"):
		place = SWUNG
		sec = 0.06 if stroke >= 0.0 else 0.2
	if place != AWAY and stroke < 0.0 and gun.mover.by == AWAY:
		sec = maxf(0.12, (swap_sec - swap) * 0.85)
		arc = Vector3(0.05, 0, 0) if kind != &"rifle" else (ROUND_THE_LEFT if changes else Vector3(0.10, 0.10, 0))
	if place == AWAY:
		var a := _away(gun, inv)
		b = a.basis
		at = a.origin
	elif place != SWUNG:
		var held := _held(sh_r, kind)
		b = held.basis
		at = held.origin
	elif stroke >= 0.0:
		var cut := _cut(sh_r)
		b = cut.basis
		at = cut.origin
	else:
		var hb := inv * _p.gb[HA_R]
		at = inv * (rp[HA_R] - _mid) + hb * _palm[1]
		b = hb * (_lay["knife" if kind == &"knife" else "grip"] as Basis).transposed()
	gun.mover.go(place, at, b.get_rotation_quaternion(), sec, dt, 0.0, arc)
	at = gun.mover.at
	b = Basis(gun.mover.turn)
	if place == HELD and kind == &"rifle" and aimed > 0.0:      # behind a sight the shoulder comes to the butt, wherever the head has put that
		var gap := at + b * (gun.butt - gun.grip) - (sh_r + inv * _p.chest * AvatarHolds.POCKET)
		_p._shrug(AvatarPose.SH_R, _flat * gap.limit_length(SHRUGS) * aimed)
		sh_r = inv * (_p.rp[UA_R] - _mid)
	_place(gun.node, at - b * gun.grip, b)
	var spins := place != AWAY and moves.spins(gun.mover.left > 0.95)
	if spins:
		gun.node.transform *= moves.spin
	for g in guns:
		if g != gun:
			var a := _away(g, inv)
			g.mover.go(AWAY, a.origin, a.basis.get_rotation_quaternion(), maxf(let_go, 0.24), dt, 0.0, ROUND_THE_LEFT if g.hold["kind"] == &"rifle" else Vector3(0.05, 0, 0))
			var turn := Basis(g.mover.turn)
			_place(g.node, g.mover.at - turn * g.grip, turn)
			g.fold(1.0 - g.mover.left)

	var bare := own * (1.0 - _p.at_work)      # what lies on the ground is in one place for every body
	if _p.free_arms:
		_p._own = bare
		_bring(dt, inv)
		_p._own = own
	else:
		_busy_for = 0.0

	# --- the right hand
	_brings = ""
	var what := GRIP + id
	var palm := at
	var hand: Basis = b * (_lay["knife" if kind == &"knife" else "grip"] as Basis)
	var pole := Vector3.ZERO
	var curl := Vector2(0.95, 0.9 if kind == &"knife" else 0.35)
	sec = 0.14
	var way: Array = []                                             # the stretch of a move it is in, see AvatarMoves.hand
	var doing := moves.hand("R")
	if _p.free_arms and (kind == &"rifle" or gun.mover.left < 0.1):      # (a sidearm it takes to the hip first)
		var w := _at_work(1)
		what = w[0]
		palm = w[1]
		hand = w[2]
		curl = w[3]
		sec = 0.24
		_p._own = bare
	elif place == SWUNG and stroke < 0.0:
		what = ARM
		sec = 0.2
		hand = inv * _p.gb[HA_R]
		palm = inv * (rp[HA_R] - _mid) + hand * _palm[1]
		pole = _swinging(1, palm - sh_r, inv)
	elif busy:
		var s := _throwing(sh_r)
		what = THROW
		hand = s.basis
		palm = s.origin
		pole = Vector3(0.8, ViewmodelRig.curve(THROWS[_what()]["pole"], throw_at), 0.25)
		curl = Vector2(0.75, 0.6) if throw_at < 0.19 else Vector2(0.15, 0.1)
	elif old != null and swap < let_go and not slung:
		what = GRIP + 16 * old.no
		palm = old.mover.at
		hand = Basis(old.mover.turn) * (_lay["knife" if old.hold["kind"] == &"knife" else "grip"] as Basis)
	elif changes and swap < picked + 0.3 * (swap_sec - picked) and kind == &"rifle":      # it waits by the hip until the rifle is round
		what = SIDE
		palm = sh_r + Vector3(0.06, -0.40, -0.14)
		hand = _p._hand_basis(1, Vector3(-0.1, -0.6, -0.8), Vector3(-1, 0, 0))
		curl = Vector2(0.4, 0.3)
	elif changes and swap < swap_sec:
		sec = (picked if slung else maxf(let_go, 0.12)) if kind != &"rifle" else maxf(0.12, 0.6 * (swap_sec - picked))
	elif stroke >= 0.0:
		what = STROKE
		sec = 0.05
	elif place == ASIDE:
		what = WALL
		palm = _on_wall(sh_r + ON_WALL, inv)
		hand = _p._hand_basis(1, FLAT_ON_WALL, Vector3(0.87, -0.5, 0))
		curl = Vector2(0.15, 0.1)
		_p._own = own * (1.0 - feels_wall)
	elif not doing.is_empty() and moves.name != "draw" and not (_is_grip(doing[0]) and _is_grip(doing[4])):
		var r := _on_the_way(1, doing, at, b, dt)
		what = r[0]
		palm = r[1]
		hand = r[2]
		curl = r[4]
		way = doing
	_reach(1, what, palm, hand, pole, sec, dt, curl if not spins else Vector2(0.25, 0.5), way)
	_carry(1)
	_p._own = own
	if nade != null:
		var hb := Basis(_hands[1].turn) * _p._rest_hand[1].transposed()      # its fingers are -x, its palm faces -y, its thumb is z
		_place(nade, _hands[1].at - hb.y * 0.018, Basis(hb.x, hb.z, -hb.y))
	_find_loose(dt)

	# --- the left hand
	sec = 0.16
	curl = Vector2(0.8, 0.8)
	way = []
	doing = moves.hand("L")
	if moves.name == "draw":
		doing = []                                                 # a weapon comes off the back in its own way
	var edge := Vector3.DOWN                                        # of the ledge it climbs, a hand's width to the left of the body, from its shoulder
	if _p.mantle_edge != Vector3.ZERO:
		edge = inv * (_p.get_skeleton().global_transform.affine_inverse() * _p.mantle_edge * _p.unit - _mid) + Vector3(-0.2, 0.02, -0.15) - sh_l
	if feels_wall < -0.5 and doing.is_empty():
		what = WALL
		palm = _on_wall(sh_l + ON_WALL * Vector3(-1, 1, 1), inv)
		hand = _p._hand_basis(0, FLAT_ON_WALL * Vector3(-1, 1, 1), Vector3(-0.87, -0.5, 0))
		curl = Vector2(0.15, 0.1)
		_p._own = own * (1.0 + feels_wall)
	elif doing.is_empty() and (edge.y > -0.05 or edge.length() < 0.62):
		# held out for it as it comes, flat on top of it, and it pushes the body up until the arm is straight
		what = LEDGE
		palm = sh_l + Vector3(edge.x, minf(edge.y, -0.05), maxf(edge.z, -0.52)).limit_length(0.53)
		if _hands[0].by == LEDGE and _hands[0].left == 0.0:      # the game shoots the body up from one frame to the next
			palm = _hands[0].at.lerp(palm, 1.0 - exp(-dt * 50.0))
		hand = _p._hand_basis(0, Vector3(0.35, 0.2, -1), Vector3(0, -1, 0))
		curl = Vector2(0.25, 0.25)
		_p._own = own * (1.0 - _p.mantle)
	elif _p.free_arms and (kind != &"rifle" or gun.mover.left < 0.5 or not _reaches(gun, sh_l)):      # (a rifle it swings round to the back first)
		var w := _at_work(0)
		sec = 0.24
		what = w[0]
		palm = w[1]
		hand = w[2]
		curl = w[3]
		_p._own = bare
	elif _p.free_arms:
		what = FORE + id
		hand = Basis(gun.mover.turn) * (_lay["fore"] as Basis)
		palm = gun.mover.at + Basis(gun.mover.turn) * _on_fore
		sec = 0.08
	elif one_hand and place != ASIDE and stroke < 0.0:
		what = ARM
		sec = 0.2
		hand = inv * _p.gb[HA_L]
		palm = inv * (rp[HA_L] - _mid) + hand * _palm[0]
	elif slung and swap < let_go and _reaches(old, sh_l):
		what = FORE + 16 * old.no
		hand = Basis(old.mover.turn) * (_lay["fore"] as Basis)
		palm = old.mover.at + Basis(old.mover.turn) * _on_fore
		sec = 0.08
	elif changes and kind == &"rifle" and (swap < picked or (fetches and gun.mover.left > 0.6)):      # back past the hip for it
		what = SIDE
		palm = sh_l + Vector3(-0.10, -0.42, 0.04)
		hand = _p._hand_basis(0, Vector3(0.1, -0.7, 0.3), Vector3(0.9, 0, 0.3))
		curl = Vector2(0.3, 0.2)
	elif kind == &"knife" or place == AWAY or swap < maxf(picked, 0.5 * swap_sec) and kind != &"rifle":
		what = GUARD
		palm = sh_l + (Vector3(0.07, -0.05, -0.33) if kind == &"knife" else Vector3(0.13, -0.19, -0.23))
		if stroke >= 0.0:      # it comes in to cover the chin while the other one cuts
			palm += Vector3(0.05, 0.02, 0.14) * ViewmodelRig.curve([[0.0, 0.0], [0.12, 1.0], [0.27, 1.0], [0.50, 0.0]], stroke)
		if busy:
			palm = _free_hand(palm)
		hand = _p._hand_basis(0, Vector3(0.25, 0.75, -0.5), Vector3(0.95, -0.1, 0.0)) if kind == &"knife" else _p._hand_basis(0, Vector3(0.8, 0.35, -0.5), Vector3(0.5, 0.0, 0.85))
		curl = Vector2(0.35, 0.3)
	else:
		var r: Array = _left_on_gun(at, b) if doing.is_empty() else _on_the_way(0, doing, at, b, dt)
		what = r[0]
		palm = r[1]
		hand = r[2]
		sec = r[3]
		curl = r[4]
		way = doing
	pole = _swinging(0, palm - sh_l, inv) if what == ARM else Vector3.ZERO
	_reach(0, what, palm, hand, pole, sec, dt, curl, way)
	_p._own = own
	_carry(0)

## What a hand takes to the belt and back lies in it as it did when it took hold of it.
func _carry(s: int) -> void:
	if _brings != "":
		var turn := Basis(gun.mover.turn)
		gun.move(_brings, Transform3D(turn, gun.mover.at - turn * gun.grip).affine_inverse() * Transform3D(Basis(_hands[s].turn), _hands[s].at)
			* Transform3D(_hold(_brought)["turn"], _hold(_brought)["at"]).affine_inverse())

## Where the hold has the weapon now: its trigger hand's palm, and its turn.
func _held(shoulder: Vector3, kind: StringName) -> Transform3D:
	var look := Basis(Vector3.RIGHT, _p.pitch * (1.0 - _h[AvatarHolds.LEVEL]))
	var aimed := _aimed()
	var b := look * Basis.from_euler(Vector3(_h[AvatarHolds.RAISE], _h[AvatarHolds.LEFT], _h[AvatarHolds.TIP]), EULER_ORDER_YXZ) * Basis.from_euler(moves.turn, EULER_ORDER_YXZ)
	var chest := _flat.transposed() * _p.chest
	var at := chest * Vector3(_h[AvatarHolds.SIDE], _h[AvatarHolds.HIGH], -_h[AvatarHolds.AHEAD])
	if _h[AvatarHolds.SEAT] > 0.001:      # the butt in the shoulder, however the chest leans and turns under it
		at = at.lerp(chest * AvatarHolds.POCKET - b * (gun.butt - gun.grip), _h[AvatarHolds.SEAT])
	at += shoulder
	if aimed > 0.0:
		# the sight at the right eye, wherever the head is
		var line := Basis(Vector3.RIGHT, _p.pitch) * Basis(Vector3.BACK, -_p.level)
		var head := _flat.transposed() * (_p.rp[AvatarPose.HEAD] - _mid)
		var eye := head + line * Basis(Vector3.BACK, -deg_to_rad(gun.hold["aim"][1])) * Vector3(0.032, 0.075, -0.09)
		at = at.lerp(eye - line * (gun.eye - gun.grip + Vector3(0, 0, gun.hold["aim"][2])), aimed)
		b = Basis(b.get_rotation_quaternion().slerp(line.get_rotation_quaternion(), aimed))
	var calm := 1.0 - 0.92 * aimed
	var off := moves.jolt_at      # right, up, back
	var ang := moves.jolt_turn + moves.arc + moves.turn * 0.35 * aimed      # raised, to the left, tipped to the left
	if going > 0.01:
		var s: Array = gun.hold["step"]
		var a := TAU * (step - float(s[4]))
		off += Vector3(-cos(a) * float(s[1]), -cos(a * 2.0) * float(s[0]), 0.0) * going * calm
		ang += Vector3(-cos(a * 2.0 - 0.6) * deg_to_rad(s[3]), cos(a + 0.75) * deg_to_rad(s[2]), -cos(a) * deg_to_rad(s[2]) * 0.6) * going * calm
		# the shoulders pump it as they go round over the legs: ahead and up with the left foot, back and down with the right
		var arm := cos(a + 0.75)
		# carried in one hand it goes with the arm; in both it is never nearer to the chest than the hold has it. From one to the other goes with the hold
		var one := _h[AvatarHolds.ONE] * minf(going, 1.0)
		off += Vector3(0.0, 0.045 * arm, -0.085 * arm) * one + Vector3(0.0, 0.5 * float(s[0]) * arm, -0.7 * float(s[1]) * (1.0 + arm)) * (going * (1.0 - aimed) * (1.0 - one))
		ang.x += 0.22 * arm * one
	if _p.still > 0.0:
		off.y += sin(_p.clock * 1.9 - 0.5) * 0.004 * _p.still * calm
		ang += Vector3(sin(_p.clock * 1.9 - 0.9) * 0.012, sin(_p.clock * 0.7) * 0.014, 0.0) * _p.still * calm
	var kick := kicks()
	if absf(_p.recoil) > 0.001:
		off += Vector3(0.0, 0.0025 * float(kick[1]) * (1.0 if kind == &"pistol" else 0.4), kick[0]) * _p.recoil
		ang.x += deg_to_rad(kick[1]) * _p.recoil
	ang += Vector3(_p.hurt.x, _p.hurt.z, _p.hurt.y) * 0.75      # a hit that throws the chest about throws the weapon about
	b = b * Basis.from_euler(ang, EULER_ORDER_YXZ)
	return Transform3D(b * _knife_out if kind == &"knife" else b, at + look * off)

## The left hand where the weapon is held: [what it is at, palm, turn, how long the way there takes, curl].
func _left_on_gun(at: Vector3, b: Basis) -> Array:
	var id := 16 * gun.no
	var sh_l := _flat.transposed() * (_p.rp[UA_L] - _mid)
	if gun.hold["kind"] != &"rifle":
		return [FORE + id, at + b * Vector3(-0.022, -0.035, -0.005), b * (_lay["round"] as Basis), 0.22, Vector2(0.9, 0.9)]
	var fore := gun.support
	fore.z = lerpf(gun.grip.z - _h[AvatarHolds.FORE], gun.support.z, _aimed() * 0.7)
	var hold: Basis = b * (_lay["fore"] as Basis)
	var palm := at + b * (fore + Vector3(-0.008, 0.012, 0) - gun.grip)
	# an arm is only so long: the hand slides back along the fore-end until it reaches, as far as the magazine
	var far := (_p._ref[HA_L - 1].length() + _p._ref[HA_L].length()) * AvatarPose.ARM_EASY + AvatarPose.SHOULDER_GIVES
	_spare = maxf(gun.behind - fore.z, 0.0)
	var back := minf(_too_far(palm - hold * _palm[0] - sh_l, b.z, far), _spare)
	_spare -= back
	palm += b.z * back
	if gun.parts.has("pump"):
		palm += b * gun.gone("pump").origin
	_on_fore = b.transposed() * (palm - at)
	return [FORE + id, palm, hold, 0.16, Vector2(0.8, 0.8)]

## How far a hand at `to` from its shoulder has to come back along `back` for an arm as long as `far`.
static func _too_far(to: Vector3, back: Vector3, far: float) -> float:
	if to.length_squared() <= far * far:
		return 0.0
	var along := to.dot(back)
	return maxf(0.0, -along - sqrt(maxf(along * along - to.length_squared() + far * far, 0.0)))

## A hand at the pouches on its side of the belt.
func _belt(s: int) -> Array:
	var side := -1.0 if s == 0 else 1.0
	var hips := _flat.transposed() * (_p.rp[AvatarPose.HIPS] - _mid)
	return [BELT, hips + Vector3(0.19 * side, 0.03, -0.11), _p._hand_basis(s, Vector3(-0.30 * side, -0.75, -0.55), Vector3(-side, 0.15, 0.1)), 0.0, Vector2(0.6, 0.5)]

## Round by round there is no time for the belt: the next one comes off the front of the vest.
func _vest(s: int) -> Array:
	var side := -1.0 if s == 0 else 1.0
	var hips := _flat.transposed() * (_p.rp[AvatarPose.HIPS] - _mid)
	return [BELT, hips + Vector3(0.10 * side, 0.24, -0.21), _p._hand_basis(s, Vector3(-0.8 * side, -0.45, -0.2), Vector3(0, 0, 1)), 0.0, Vector2(0.6, 0.5)]

static func _is_grip(hold: String) -> bool:
	return hold == "r_grip" or hold == "r_off" or hold == "r_safe"

## One of the first-person view's holds (Grip) on this body: the palm and the hand's turn in weapon space, the part it is on
## and how much of that one's turning it follows, how far the fingers are closed.
func _hold(name: String) -> Dictionary:
	var key := gun.stem + name
	if _holds.has(key):
		return _holds[key]
	var g: Dictionary = Grip.holds(gun.stem).get(name, (ViewClip.tune(gun.stem).get("POSES", {}) as Dictionary).get(name, {}))
	assert(not g.is_empty(), "no hold %s for the %s" % [name, gun.stem])
	var size: float = gun.view.get("size", 1.0)      # its owner sees it this much larger than it is
	var h := {}
	if g.has("like"):
		h = _hold(g["like"]).duplicate()
		h["at"] += (g.get("by", Vector3.ZERO) as Vector3) / size
	else:
		var s := 0 if name.begins_with("l_") else 1
		var c: Array = g["curl"]
		var sum := func(a: int) -> float: return (float(c[a]) + float(c[a + 1]) + float(c[a + 2])) / 175.0      # AvatarPose bends a whole finger by this much for 1
		h = {"at": (g["at"] as Vector3) / size, "turn": _p._hand_basis(s, g["f"], -(g["b"] as Vector3)), "cam": g.get("cam", false), "on": g.get("on", ""), "with": float(g.get("turn", 1.0)),
			"curl": Vector2((sum.call(6) + sum.call(9) + sum.call(12)) / 3.0, sum.call(3))}
		if s == 1 and not h["cam"]:      # its owner's grip and this body's are not quite the same: what counts is how far it is from there
			var grip: Dictionary = Grip.holds(gun.stem)["r_grip"]
			var from := Transform3D(_lay["grip"], gun.grip) * Transform3D(_p._hand_basis(1, grip["f"], -(grip["b"] as Vector3)), (grip["at"] as Vector3) / size).affine_inverse() * Transform3D(h["turn"], h["at"])
			h["at"] = from.origin
			h["turn"] = from.basis
	_holds[key] = h
	return _holds[key]

## A hand in one of these while the weapon's palm is at `at`, turned `b`: as _left_on_gun. What it carries off further than a
## hand's length it takes to the belt.
func _in_hold(s: int, name: String, at: Vector3, b: Basis) -> Array:
	if _is_grip(name):
		return [GRIP, at, b * (_lay["grip"] as Basis), 0.0, Vector2(0.95, 0.35)]
	if name == "l_support":
		return _left_on_gun(at, b)
	var tube: bool = gun.spec.has("reload_shell")
	if name.contains("_pouch") or name == "l_quiver":
		return _vest(s) if tube else _belt(s)
	var h := _hold(name)
	if h["cam"]:
		var look := Basis(Vector3.RIGHT, _p.pitch)
		var eye := _flat.transposed() * (_p.rp[AvatarPose.HEAD] - _mid) + look * Vector3(0.0, 0.075, -0.09)
		return [WORK, eye + look * (h["at"] as Vector3), look * (h["turn"] as Basis), 0.0, h["curl"]]
	var with := Transform3D(Basis.IDENTITY, h["at"])
	if gun.parts.has(h["on"]):
		var gone := gun.gone(h["on"])
		var deep := smoothstep(0.0, 1.0, _to_belt) if h["on"] == _loose else 0.0
		if (tube and h["on"] == "round") or h["on"] == "bolt_arrow":
			# on their way in all the time; the first of it is for its owner's eye and would lead through the armpit
			var home: Vector3 = (gun.at_rest[h["on"]] as Transform3D).origin
			var off := gone * home - home
			deep = smoothstep(0.05, 0.32 if tube else 0.5, off.length())
			gone.origin += off.limit_length(0.12) - off
		with = Transform3D(Basis(Quaternion.IDENTITY.slerp(gone.basis.get_rotation_quaternion(), h["with"])), gone * (h["at"] as Vector3))
		if deep > 0.0:
			var belt := _vest(s) if tube else _belt(s)
			_brings = h["on"]
			_brought = name
			return [WORK, (at + b * (with.origin - gun.grip)).lerp(belt[1], deep), Basis((b * with.basis * (h["turn"] as Basis)).get_rotation_quaternion().slerp((belt[2] as Basis).get_rotation_quaternion(), deep)), 0.0, h["curl"]]
	return [WORK, at + b * (with.origin - gun.grip), b * with.basis * (h["turn"] as Basis), 0.0, h["curl"]]

## The same for a hand that a move takes from one hold to the next (AvatarMoves.hand).
func _on_the_way(s: int, way: Array, at: Vector3, b: Basis, dt: float) -> Array:
	var from := _in_hold(s, way[4], at, b)
	_brings = ""
	var to := _in_hold(s, way[0], at, b)
	var what := int(to[0]) % 16 + 16 * (MOVES + int(way[2]))
	var m := _hands[s]
	if what != m.by and m.by >= 16 * MOVES and (m.by / 16 - MOVES) / AvatarMoves.APART == moves.no:
		# the stretch before this one is over: it ends where it was going, however long a frame was
		var turn := (from[2] as Basis).get_rotation_quaternion()
		m.go(m.by, from[1], turn, 0.0, dt, m.bend, Vector3.ZERO, 1.0)
		_turn_hand(s, _flat.transposed() * (_p.rp[UA_L if s == 0 else UA_R] - _mid), from[1], turn, false)
	# the fingers let go first and take hold last
	var u: float = way[1]
	var open: float = (way[3] as Dictionary).get("open", 0.6 if way[0] != way[4] else 0.0)
	return [what, to[1], to[2], 0.0, (from[4] as Vector2).lerp(to[4], smoothstep(0.3, 1.0, u)) * (1.0 - 0.8 * open * smoothstep(0.0, 0.28, u) * (1.0 - smoothstep(0.62, 1.0, u)))]

## Which throwable it is about, also in the moment after that has left the hand.
func _what() -> String:
	if is_instance_valid(nade):
		_thrown = nade.scene_file_path.get_file().get_basename()
	return _thrown if THROWS.has(_thrown) else "flash"

## The throwable: held ready, back, forward and out of the hand at 0.20 s, through and down.
func _throwing(shoulder: Vector3) -> Transform3D:
	var keys: Array = THROWS[_what()]["keys"]
	var i := 1
	while i < keys.size() - 1 and throw_at > float(keys[i][0]):
		i += 1
	var u := smoothstep(float(keys[i - 1][0]), float(keys[i][0]), throw_at)
	var c := func(k: int) -> Vector3: return (keys[i - 1][k] as Vector3).lerp(keys[i][k], u)
	return Transform3D(_p._hand_basis(1, c.call(2), c.call(3)), shoulder + c.call(1))

## A left hand with nothing to hold: it pulls the pin or lights the rag, and swings against the throw.
func _free_hand(home: Vector3) -> Vector3:
	var how: Dictionary = THROWS[_what()]
	if throw_at >= 0.0:
		var i := 1
		while i < COUNTERS.size() - 1 and throw_at > float(COUNTERS[i][0]):
			i += 1
		return home + (COUNTERS[i - 1][1] as Vector3).lerp(COUNTERS[i][1], smoothstep(float(COUNTERS[i - 1][0]), float(COUNTERS[i][0]), throw_at))
	var done: float = how["prime"][2][0]      # from here on it takes the pin, or the lighter, away with it
	var away := smoothstep(done, done + 0.07, _primed) * (1.0 - smoothstep(done + 0.07, done + 0.34, _primed))
	return home.lerp(_hands[1].at + (how["at"] as Vector3), ViewmodelRig.curve(how["prime"], _primed)) + (how["off"] as Vector3) * away

const BACK := 0.05        # seconds into a stroke: the arm is as far back as it goes, and the blade is where it cuts
const LANDS := 0.125

## How fast a stroke goes now: the arm goes back for a heavy one until it is just in time for the blade to land.
func stroke_rate() -> float:
	return BACK / (heavy - (LANDS - BACK)) if heavy > 0.0 and stroke < BACK else 1.0

## The knife through a cut: from the right shoulder across and down, or back the other way. A heavy one comes from above the head.
func _cut(shoulder: Vector3) -> Transform3D:
	var home := Vector3(_h[AvatarHolds.SIDE], _h[AvatarHolds.HIGH], _h[AvatarHolds.AHEAD])
	var keys := [[0.0, home, 0.0], [0.05, Vector3(0.10, 0.07, 0.05), -35.0], [0.125, Vector3(-0.05, 0.0, 0.50), 10.0], [0.19, Vector3(-0.33, -0.10, 0.38), 70.0], [0.27, Vector3(-0.38, -0.14, 0.28), 85.0], [0.50, home, 0.0]]
	if heavy > 0.0:
		keys = [[0.0, home, 0.0], [BACK, Vector3(0.16, 0.30, 0.0), -50.0], [LANDS, Vector3(-0.05, 0.02, 0.52), 5.0], [0.19, Vector3(-0.28, -0.26, 0.36), 60.0], [0.27, Vector3(-0.32, -0.34, 0.24), 75.0], [0.50, home, 0.0]]
	elif backhand:
		keys = [[0.0, home, 0.0], [0.07, Vector3(-0.36, 0.02, 0.24), 80.0], [0.14, Vector3(-0.10, 0.06, 0.50), 20.0], [0.21, Vector3(0.20, 0.06, 0.42), -40.0], [0.29, Vector3(0.27, 0.03, 0.30), -55.0], [0.50, home, 0.0]]
	var i := 1
	while i < keys.size() - 1 and stroke > float(keys[i][0]):
		i += 1
	var u := clampf((stroke - float(keys[i - 1][0])) / (float(keys[i][0]) - float(keys[i - 1][0])), 0.0, 1.0)
	if i == 1 or i == keys.size() - 1:
		u = smoothstep(0.0, 1.0, u)      # it leaves and comes home gently and goes through the cut at speed
	var at: Vector3 = (keys[i - 1][1] as Vector3).lerp(keys[i][1], u)
	var look := Basis(Vector3.RIGHT, _p.pitch * 0.6)
	return Transform3D(look * Basis(Vector3.UP, deg_to_rad(lerpf(keys[i - 1][2], keys[i][2], u))) * _knife_out, shoulder + look * Vector3(at.x, at.y, -at.z))

## Where a weapon that is put away sits, by the bone that carries it: a rifle on the back, a sidearm at the right hip.
func _away(g: AvatarKit.Gun, inv: Basis) -> Transform3D:
	var where: Array = ON_BACK if g.hold["kind"] == &"rifle" else AT_HIP
	var bone := AvatarPose.UPPER if g.hold["kind"] == &"rifle" else AvatarPose.HIPS
	var frame := inv * _p.gb[bone] * HALF_ROUND
	var b: Basis = frame * (where[0] as Basis)
	if g.hold["kind"] == &"knife":      # drawn as the hand finds it
		b = Basis(_natural(1, inv * (_p.rp[bone] - _p.rp[UA_R]) + frame * (where[1] as Vector3))) * (_lay["knife"] as Basis).transposed()
	return Transform3D(b, inv * (_p.rp[bone] - _mid) + frame * (where[1] as Vector3) + b * (g.grip - (where[2] as Vector3)))

## The same on a corpse. The weapon in its right hand goes with the hand until that lets go of it (`held`).
var held: bool = false
func lie() -> void:
	for g in guns:
		if g == gun:
			if held:
				g.node.transform = Transform3D(_p.gb[HA_R], _p.gp[HA_R]) * _in_hand
			continue
		var rifle: bool = g.hold["kind"] == &"rifle"
		var where: Array = ON_BACK if rifle else AT_HIP
		var bone := AvatarPose.UPPER if rifle else AvatarPose.HIPS
		var frame := _p.gb[bone] * HALF_ROUND
		var b: Basis = frame * (where[0] as Basis)
		g.node.transform = Transform3D(b.scaled(Vector3.ONE / _p.unit), _p.gp[bone] + (frame * (where[1] as Vector3) - b * (where[2] as Vector3)) / _p.unit)

func keep_hold() -> void:
	held = true
	_in_hand = Transform3D(_p.gb[HA_R], _p.gp[HA_R]).affine_inverse() * gun.node.transform

## Whether the left hand can still be on the fore-end of a weapon that is being put away.
func _reaches(g: AvatarKit.Gun, sh_l: Vector3) -> bool:
	var to := g.mover.at + Basis(g.mover.turn) * _on_fore - sh_l
	return to.length() < 0.52 and to.z < 0.10

func _on_wall(at: Vector3, inv: Basis) -> Vector3:
	return inv * (_p._on_wall(_mid + _flat * at) - _mid)

## Which way an elbow hangs when the hand reaches along `to`.
func _elbow(s: int, to: Vector3) -> Vector3:
	return AvatarPose._bend(Vector3(0, 0, -1), Vector3(-0.35, -0.9, 0) if s == 0 else Vector3(0.55, -0.8, 0), to)

## The elbow of an arm the clip swings; a straight one has no side of its own.
func _swinging(s: int, to: Vector3, inv: Basis) -> Vector3:
	var a := UA_L if s == 0 else UA_R
	var off := inv * (_p.rp[a + 1] - _p.rp[a])
	off -= to * (off.dot(to) / to.length_squared())
	return _elbow(s, to).lerp(off.normalized(), smoothstep(0.02, 0.08, off.length()))

## A hand as it is by itself at the end of an arm that reaches along `to`: fingers on along the arm, and thumb up when that is ahead.
func _natural(s: int, to: Vector3) -> Quaternion:
	return Quaternion(Vector3.FORWARD, (to.normalized() + Vector3(0, 0.35, 0)).normalized()) * _ahead[s]

## Turns a hand over the way an arm can: by its thumb, never past what a wrist allows. What it holds pivots in it then.
func _turn_hand(s: int, shoulder: Vector3, palm: Vector3, hand: Quaternion, anew: bool) -> void:
	var m := _hands[s]
	if anew:
		_roll_from[s] = _roll[s]
		_swing_from[s] = _swing[s]
	var q := _natural(s, palm - shoulder).inverse() * hand
	var roll := 2.0 * atan2(Vector3(q.x, q.y, q.z).dot(_along[s]), q.w)
	_swing[s] = q * Quaternion(_along[s], -roll)
	var middle := -0.17 if s == 0 else 0.17
	var near := middle if anew else _roll_to[s]
	_roll_to[s] = clampf(near + wrapf(roll - near, -PI, PI), middle - 2.1, middle + 2.1)
	_roll[s] = lerpf(_roll_to[s], _roll_from[s], m.left)
	if m.left > 0.0:
		_swing[s] = _swing[s].slerp(_swing_from[s], m.left)
	m.turn = _natural(s, m.at - shoulder) * _swing[s] * Quaternion(_along[s], _roll[s])

## Moves a hand to what it is at and bends its arm there, on both bodies. `pole`: where its elbow goes, if not where it hangs by itself.
## `way`: the stretch of a move that takes it there, if one does (AvatarMoves.hand).
func _reach(s: int, what: int, palm: Vector3, hand: Basis, pole: Vector3, sec: float, dt: float, curl: Vector2, way: Array = []) -> void:
	var m := _hands[s]
	if WALL in [what, m.by] or LEDGE in [what, m.by]:      # the whole arm goes there and turns over
		sec = 0.28 if WALL in [what, m.by] else 0.2
	var shoulder := _flat.transposed() * (_p.rp[UA_L if s == 0 else UA_R] - _mid)
	var to := (palm - shoulder).normalized()
	var bend := 0.0
	if pole != Vector3.ZERO:
		var hangs := _elbow(s, to)
		bend = atan2(to.dot(hangs.cross(pole)), hangs.dot(pole))
	var anew := what != m.by or _p.snap
	var turn := hand.get_rotation_quaternion()
	if way.is_empty():
		m.go(what, palm, turn, sec, dt, bend)
	else:
		var how: Dictionary = way[3]
		m.go(what, palm, turn, sec, dt, bend, Basis(Vector3.RIGHT, _p.pitch) * (how.get("via", Vector3.ZERO) as Vector3), way[1], how.get("ease", ""))
	_turn_hand(s, shoulder, palm, turn, anew)
	var hb := Basis(m.turn)
	var wrist := m.at - hb * _palm[s]
	if what == ARM:      # never out straight: the elbow of a longer arm would be somewhere else than where it is hit
		var over := (wrist - shoulder) - (wrist - shoulder).limit_length(0.42)
		wrist -= over
		m.at -= over
	to = (wrist - shoulder).normalized()
	wrist = _mid + _flat * wrist
	_p._shoulder(s, wrist)
	if s == 0 and what % 16 == FORE and gun.hold["kind"] == &"rifle":      # this body's own arm may be shorter
		var back := _flat * Basis(gun.mover.turn).z
		_p._own += back * minf(_too_far(wrist + _p._own - _p.gp[UA_L] * _p.unit, back, (_p._off[HA_L - 1].length() + _p._off[HA_L].length()) * _p.unit * 0.985), _spare)
	_p._arm(s, wrist, _flat * (Basis(to, m.bend) * _elbow(s, to)), _flat * hb)
	_p._curl[s] = curl

## What the hands work on. A bomb to be set down comes round from the left hip, between both hands in front of the
## body, and down to the ground; one to be defused is there already.
func _bring(dt: float, inv: Basis) -> void:
	_busy_for += dt
	_thing = inv * (bench - _mid)
	if bomb != null:
		var hips := inv * (_p.rp[AvatarPose.HIPS] - _mid)
		var out := smoothstep(0.26, 0.58, _busy_for)
		var held := (hips + Vector3(-0.32, -0.04, 0.0)).lerp(IN_FRONT, out) + Vector3(-0.14, 0.0, 0.0) * sin(PI * out)
		_thing = held.lerp(_thing, smoothstep(0.5, 0.9, _busy_for))
		bomb.visible = _busy_for > 0.26
		_place(bomb, _thing, Basis(Vector3.UP, 1.2 * (1.0 - out)))
	# the right hand's own small movements are the take's
	var clip := inv * (_p.rp[HA_R] - _mid)
	_idle = clip if _busy_for < 0.9 else _idle.lerp(clip, 1.0 - exp(-dt))
	_fiddle = (clip - _idle).limit_length(0.09)

const CUTS := 1.34        # seconds for each wire, as its owner sees it (sets/Body.gd)
const KEYS := [Vector2(-0.018, 0.0), Vector2(0.016, -0.014), Vector2(0.0, 0.018), Vector2(0.018, 0.012)]      # where the finger goes on the keypad

## A hand on it. Both carry a bomb down; then the left one keeps it steady while the right one types. To defuse, the left one
## has a wire out and pulls it clear when the right one, sawing at it, is through.
func _at_work(s: int) -> Array:
	var side := -1.0 if s == 0 else 1.0
	var on := _thing if s == 0 or bomb == null or _busy_for > 0.58 else IN_FRONT      # the right hand waits for it there
	if bomb == null:
		var cut := fposmod(_busy_for - 0.4, CUTS)
		var works := smoothstep(0.35, 0.7, _busy_for)
		if s == 1:
			var saws := smoothstep(0.22, 0.32, cut) * (1.0 - smoothstep(0.90, 0.95, cut))
			var off := (1.0 - saws) * works
			return [ARM + 16, _thing + Vector3(0.075 + 0.028 * sin(cut * 30.0) * saws + 0.03 * off, 0.26 + 0.045 * off, 0.03 + 0.03 * off) + _fiddle * 0.3,
				_p._hand_basis(1, Vector3(-0.75, -0.35, -0.55), Vector3(-0.35, -0.85, 0.25)), Vector2(0.75, 0.7)]
		var clear := smoothstep(0.94, 1.06, cut) * (1.0 - smoothstep(1.12, 1.34, cut)) * works
		return [ARM, _thing + Vector3(-0.115, 0.26, 0.02) + Vector3(-0.07, 0.10, 0.07) * clear + _fiddle * 0.2,
			_p._hand_basis(0, Vector3(0.60, -0.55, -0.60), Vector3(0.55, -0.75, 0.30)), Vector2(lerpf(0.55, 0.25, smoothstep(1.06, 1.14, cut) * clear), 0.5)]
	if s == 1 and _busy_for > 1.0:
		var beat := (_busy_for - 1.0) * 2.6
		var key: Vector2 = (KEYS[int(beat) % KEYS.size()] as Vector2).lerp(KEYS[(int(beat) + 1) % KEYS.size()], smoothstep(0.55, 0.95, fposmod(beat, 1.0)))
		var press := smoothstep(0.10, 0.30, fposmod(beat, 1.0)) * (1.0 - smoothstep(0.38, 0.60, fposmod(beat, 1.0)))      # down, and held there a moment
		return [ARM + 16, _thing + Vector3(0.05 + key.x, 0.325 - 0.035 * press, 0.04 + key.y) + _fiddle * 0.3, _p._hand_basis(1, Vector3(-0.25, -0.5, -0.8), Vector3(-0.1, -0.8, 0.5)), Vector2(0.45, 0.35)]
	return [ARM, on + Vector3(0.165 * side, 0.24, 0.04), _p._hand_basis(s, Vector3(-0.15 * side, -0.35, -0.9), Vector3(-0.95 * side, -0.2, 0.0)), Vector2(0.3, 0.3)]

func _place(n: Node3D, at: Vector3, b: Basis) -> void:
	var m := 1.0 / _p.unit
	n.transform = Transform3D((_flat * b).scaled(Vector3.ONE * m), (_mid + _flat * at + _p._own) * m)

## Which part is off the weapon, and how far the hand that has it is on its way to the belt: to the eye of its owner it is
## out of sight for a moment; here the hand really goes there and back, at its own pace.
func _find_loose(dt: float) -> void:
	_brings = ""
	var off := 0.0
	for part: String in moves.clip.get("parts", {}):
		if gun.parts.has(part) and not gun.open.has(part) and gun.gone(part).origin.length() > maxf(off, 0.15) and not gun.spec.has("reload_shell"):
			off = gun.gone(part).origin.length()
			_loose = part
	if off > _off_by + 0.0001:
		_belt_goal = 1.0
	elif off < _off_by - 0.0001:
		_belt_goal = clampf((off - 0.16) / 0.26, 0.0, 1.0)
	_off_by = off
	_to_belt = move_toward(_to_belt, _belt_goal, dt / 0.2)
