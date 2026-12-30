class_name MoveBody
extends RefCounted
## Everything the movement model remembers about one body. Plain numbers (double precision, feet at the origin),
## so a step gives the same answer on every machine and a predicted body can be rewound to the server's.

enum { GROUNDED, AIRBORNE, SLIDING, WALLRUN_LEFT, WALLRUN_RIGHT }
const STATE_NAMES: Array[String] = ["grounded", "airborne", "sliding", "wallrun_left", "wallrun_right"]

var px: float = 0.0
var py: float = 0.0
var pz: float = 0.0
var vx: float = 0.0
var vy: float = 0.0
var vz: float = 0.0
var state: int = GROUNDED
## Thruster meter, 0 to 100.
var boost: float = 100.0
var wnx: float = 0.0
var wnz: float = 0.0
var slide_timer: float = 0.0
var crouching: bool = false
var wallrun_cooldown: float = 0.0
var wallrun_timer: float = 0.0
var boost_regen_delay: float = 0.0
## Box last run on, -1 for none.
var last_wall_box: int = -1
## The thrusters fired on the last step.
var was_thrusting: bool = false
var coyote: float = 0.0
var jump_buffer: float = 0.0
## Wall-runs since the feet last touched the ground.
var wall_chain: int = 0
var last_wall_nx: float = 0.0
var last_wall_nz: float = 0.0
var last_wall_offset: float = 0.0
## Where along that wall the run left it (z on a wall that faces x, x on one that faces z): see MoveSim._past_gap.
var last_wall_at: float = 0.0
## A bumped head or the flight ceiling cuts the thrusters until jump is let go.
var thrust_cut: bool = false
## Seconds left of a ledge climb (0 when not climbing), its length, and where it runs from and to.
var mantle_time: float = 0.0
var mantle_dur: float = 0.0
var mfx: float = 0.0
var mfy: float = 0.0
var mfz: float = 0.0
var mtx: float = 0.0
var mty: float = 0.0
var mtz: float = 0.0
## Speed the feet hit the ground at on the last landing, and seconds since. For the view and for sound.
var land_impact: float = 0.0
var land_age: float = 10.0
## Seconds of heavy legs left after a hard landing.
var land_slow: float = 0.0
## Thruster work done since the feet last touched the ground (in the units of one jump's allowance).
var air_burn: float = 0.0
## Momentum kept by a chain made in time or a jump off a wall: the speed this airtime may carry (0 = the usual). See MoveSim.CHAIN_*.
var carry: float = 0.0
## The chain made on this very step (0 none, 1 slide into jump, 2 wall kick, 3 landing into slide).
var chain: int = 0
## Metres the feet were moved at once on this step by a stair or a kerb: the eye smooths it out.
var snap_y: float = 0.0

func pos() -> Vector3:
	return Vector3(px, py, pz)

func vel() -> Vector3:
	return Vector3(vx, vy, vz)

func speed_xz() -> float:
	return sqrt(vx * vx + vz * vz)

func on_ground() -> bool:
	return state == GROUNDED or state == SLIDING

func wallrunning() -> bool:
	return state == WALLRUN_LEFT or state == WALLRUN_RIGHT

func mantling() -> bool:
	return mantle_time > 0.0

func state_name() -> String:
	return STATE_NAMES[state]

## A body standing still at a place.
func reset(p: Vector3) -> void:
	from_array(MoveBody.new().to_array())
	px = p.x; py = p.y; pz = p.z

func copy_from(o: MoveBody) -> void:
	from_array(o.to_array())

func to_array() -> Array:
	return [px, py, pz, vx, vy, vz, state, boost, wnx, wnz, slide_timer, crouching, wallrun_cooldown, wallrun_timer,
		boost_regen_delay, last_wall_box, was_thrusting, coyote, jump_buffer, wall_chain, last_wall_nx, last_wall_nz,
		last_wall_offset, thrust_cut, mantle_time, mantle_dur, mfx, mfy, mfz, mtx, mty, mtz, land_impact, land_age,
		land_slow, snap_y, air_burn, carry, chain, last_wall_at]

func from_array(a: Array) -> void:
	px = a[0]; py = a[1]; pz = a[2]; vx = a[3]; vy = a[4]; vz = a[5]
	state = a[6]; boost = a[7]; wnx = a[8]; wnz = a[9]; slide_timer = a[10]; crouching = a[11]
	wallrun_cooldown = a[12]; wallrun_timer = a[13]; boost_regen_delay = a[14]; last_wall_box = a[15]
	was_thrusting = a[16]; coyote = a[17]; jump_buffer = a[18]; wall_chain = a[19]
	last_wall_nx = a[20]; last_wall_nz = a[21]; last_wall_offset = a[22]; thrust_cut = a[23]
	mantle_time = a[24]; mantle_dur = a[25]; mfx = a[26]; mfy = a[27]; mfz = a[28]
	mtx = a[29]; mty = a[30]; mtz = a[31]; land_impact = a[32]; land_age = a[33]; land_slow = a[34]; snap_y = a[35]
	air_burn = a[36]; carry = a[37]; chain = a[38]; last_wall_at = a[39]

## The same 40 values as exact doubles in one block: what the network sends a player about their own body.
func to_packed() -> PackedFloat64Array:
	var out := PackedFloat64Array()
	for v: Variant in to_array():
		out.append(float(v))
	return out

func from_packed(p: PackedFloat64Array) -> void:
	if p.size() < 40:
		return
	var a: Array = Array(p)
	for i: int in [6, 15, 19, 38]:
		a[i] = int(p[i])
	for i: int in [11, 16, 23]:
		a[i] = p[i] > 0.5
	from_array(a)

## Largest difference between two bodies over every number they hold (INF when a state or flag differs).
func diff(o: MoveBody) -> float:
	var a := to_array()
	var b := o.to_array()
	var worst := 0.0
	for i in a.size():
		if a[i] is bool or a[i] is int:
			if a[i] != b[i]:
				return INF
		else:
			worst = maxf(worst, absf(float(a[i]) - float(b[i])))
	return worst
