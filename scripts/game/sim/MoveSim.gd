class_name MoveSim
extends RefCounted
## The movement model: walk, sprint, crouch, jump, thrust, wall-run, slide, climb. One fixed step of one body
## against the map's boxes. Ported line for line from the browser overhaul's shared/src/physics.ts; the numbers
## are the "fixed movement numbers" the map was designed to, and tests/test_movement.gd has a test for every row.

const TICK := 1.0 / 60.0

const PLAYER_RADIUS := 0.42
const PLAYER_HEIGHT := 1.82
const CROUCH_HEIGHT := 1.15
const SLIDE_HEIGHT := 0.85
## Standing eye: 2 cm over the centre of the standing head hit shape (1.51 m, CHARS), so nobody sees over cover
## that hides nothing of them. Shots leave from here too.
const EYE_HEIGHT := 1.53
const CROUCH_EYE_HEIGHT := 0.98
const SLIDE_EYE_HEIGHT := 0.72

## Tallest riser walked up without a jump.
const STEP_HEIGHT := 0.48
## Deepest drop walked down while staying on the ground.
const STEP_DOWN := 0.35

const GRAVITY := 22.5
## Coming down is heavier than going up: the same jump height, less time hanging in the air.
const FALL_GRAVITY := 28.0

## On foot the body is deliberate: the exo is the fast option (slide 10, wall-run 8.5, a chain up to 9.5).
const WALK_SPEED := 4.9
const SPRINT_SPEED := 6.85
const CROUCH_SPEED := 3.4
const ADS_SPEED_MULT := 0.62
## A body has mass: it takes a moment to get going, a longer one to reach a sprint, and it stops quicker than it
## starts. Starting and turning use GROUND_ACCEL (a walk in 0.17 s), the last stretch from a walk up to a sprint
## uses SPRINT_ACCEL (another 0.16 s), letting go of the keys brakes at GROUND_BRAKE (a sprint is still in 0.18 s).
const GROUND_ACCEL := 32.0
const SPRINT_ACCEL := 14.0
const GROUND_BRAKE := 42.0

# In the air you steer a jump; you cannot stop or reverse it
const AIR_ACCEL := 5.0
const AIR_STEER := 7.0
const AIR_BRAKE := 3.5
## Speed the air carries: anything faster (a slide jump, a wall jump) bleeds down to this.
const AIR_CARRY_SPEED := 7.7
## While the thrusters burn they lift, they do not carry: forward speed sags to this.
const THRUST_CARRY_SPEED := 6.6
const AIR_DRAG := 9.0

const JUMP_SPEED := 7.2
const JUMP_BUFFER := 0.1
const COYOTE_TIME := 0.1

# Thrusters carry a jump, they do not lift a standing body: a full meter is THRUST_TIME of sustained thrust.
# While it burns, upward speed is held on a line that falls from TOP (full) to FLOOR (empty).
const THRUST_TIME := 0.77
const THRUST_TOP_VY := 7.2
const THRUST_FLOOR_VY := 3.0
## A jump is a jump: the press that leaves the ground (or a wall) never burns fuel, however long it is held. The
## boost is the SECOND press, in the air, held for as long as it should burn.
## The tank holds two full boosts: a jump's allowance (THRUST_TIME of thrust, what the map's heights and gaps were
## built to) is 100 / METER_JUMPS percent of it, and no single jump goes higher or further than before.
const METER_JUMPS := 2.0
const THRUST_BURST_ACCEL := 60.0
## Refill starts this long after the last use, and only on the ground.
const BOOST_REGEN_DELAY := 0.4
## Meter per second on the ground: empty to full in 2 s.
const BOOST_REGEN_GROUND := 50.0
## Meter per second while running on a wall: a third of a boost each second, so chained walls keep you up.
const WALLRUN_REFUEL := 100.0 / METER_JUMPS / 3.0

const WALLRUN_SPEED := 8.5
const WALLRUN_ACCEL := 30.0
const WALLRUN_DETECT_DIST := 0.42
const WALLRUN_MIN_SPEED := 3.5
const WALLRUN_MAX_DURATION := 1.9
## Runs in a row without landing: first, second, third. There is no fourth.
const WALLRUN_CHAIN: Array[float] = [1.0, 0.6, 0.35]
const WALLRUN_MAX_RISE := 2.5
const WALLRUN_LEVEL_PART := 0.65
const WALLRUN_SINK := 0.2
const WALLRUN_LATE_GRAVITY := 2.0
const WALLRUN_PULL := 1.5
## A jump off a wall is a launch: out from it, up, and on the way the run was going (or where the runner looks, if that
## is away from the wall). Up is weaker off the second and the third wall of a chain.
const WALLRUN_KICK_OUT := 3.8
const WALLRUN_KICK_UP := 6.2
const WALLRUN_KICK_FORWARD := 1.8
const WALLRUN_KICK_CHAIN: Array[float] = [1.0, 0.9, 0.8]
## The launch counts this long after the wall has ended (or the grip on it): jumping right at the lip is not a matter of a frame.
const WALL_COYOTE := 0.12
## The same wall can be run again only past a gap in it: the new stretch starts at least this far on from where the run left it.
const WALL_GAP := 3.0

const SLIDE_SPEED := 10.0
const SLIDE_DURATION := 0.8
const SLIDE_DECEL := 6.0
const SLIDE_STEER := 1.2
## A slide is a commitment: for this long after it starts it goes where it was pointed, no steering.
const SLIDE_COMMIT := 0.25
const SLIDE_MIN_SPEED := 3.0
const SLIDE_BOOST_COST := 15.0
## A slide starts only from faster than a walk (times this), so crouching while walking is just crouching.
const SLIDE_ENTRY := 1.08

## Momentum: a chain made in time keeps its speed through the air instead of sagging to AIR_CARRY_SPEED.
##   slide into jump   jump in the CHAIN_WINDOW right after the slide's commit ends
##   wall jump         every one: a quick kick off (within CHAIN_WALL_WINDOW of taking the wall, the one called a chain),
##                     a jump out of a full run, a jump at the lip. It may carry WALL_SPEED_CAP
##   landing into slide  slide within CHAIN_WINDOW of touching down: it costs CHAIN_SLIDE_COST, not the full price
## Too early or too late and it is the plain move: the air bleeds the extra speed off.
const CHAIN_WINDOW := 0.15
const CHAIN_WALL_WINDOW := 0.25
const CHAIN_SPEED_CAP := 9.5
const WALL_SPEED_CAP := 10.5
const CHAIN_SLIDE_COST := 10.0
const CHAIN_NAMES: Array[String] = ["", "slide_jump", "wall_jump", "land_slide"]

## Nothing moves faster than this over the ground, whatever it chains.
const MAX_EXO_HORIZ_SPEED := 11.5

const MANTLE_HEIGHT := 1.25
const MANTLE_TIME := 0.25
const MANTLE_REACH := 0.25
const MANTLE_MAX_FALL := 6.0
const MANTLE_EXIT_SPEED := 2.0

const LAND_SOFT := 8.5
const LAND_HARD := 20.0
const LAND_MAX_LOSS := 0.5
const LAND_RECOVER := 0.25
const LAND_SLOW := 0.45

const THRUST_SUSTAIN := GRAVITY - (THRUST_TOP_VY - THRUST_FLOOR_VY) / THRUST_TIME
const THRUST_IMPULSE := THRUST_SUSTAIN * THRUST_TIME
const THRUST_LINE := (THRUST_TOP_VY - THRUST_FLOOR_VY) / THRUST_IMPULSE
const SKIN := 0.0005
## A box the body is already this deep inside is not a wall in its way: it walks out instead of being thrown out.
const EMBED := 0.05

const MANTLE_NUDGE: Array[float] = [0.0, 0.1, -0.1, 0.2, -0.2, 0.3, -0.3]

static var _cand := PackedInt32Array()
static var _strip := PackedInt32Array()
# Result of _find_wall_beside()
static var _wf_nx: float = 0.0
static var _wf_nz: float = 0.0
static var _wf_offset: float = 0.0
static var _wf_box: int = -1

static func eye_height(b: MoveBody) -> float:
	if b.state == MoveBody.SLIDING:
		return SLIDE_EYE_HEIGHT
	return CROUCH_EYE_HEIGHT if b.crouching else EYE_HEIGHT

static func body_height(b: MoveBody) -> float:
	if b.state == MoveBody.SLIDING:
		return SLIDE_HEIGHT
	return CROUCH_HEIGHT if b.crouching else PLAYER_HEIGHT

static func height_for(crouching: bool, sliding: bool) -> float:
	return SLIDE_HEIGHT if sliding else (CROUCH_HEIGHT if crouching else PLAYER_HEIGHT)

static func eye_for(crouching: bool, sliding: bool) -> float:
	return SLIDE_EYE_HEIGHT if sliding else (CROUCH_EYE_HEIGHT if crouching else EYE_HEIGHT)

## Unit vector for a view direction. Yaw 0 looks down -Z, positive pitch looks up.
static func forward_dir(yaw: float, pitch: float) -> Vector3:
	var cp := cos(pitch)
	return Vector3(-sin(yaw) * cp, sin(pitch), -cos(yaw) * cp)

static func _approach(v: float, target: float, step: float) -> float:
	return minf(target, v + step) if v < target else maxf(target, v - step)

static func _overlaps(m: MapData, cand: PackedInt32Array, px: float, py: float, pz: float, r: float, h: float) -> bool:
	for i in cand:
		if px + r > m.x0[i] and px - r < m.x1[i] and py + h > m.y0[i] and py < m.y1[i] and pz + r > m.z0[i] and pz - r < m.z1[i]:
			return true
	return false

## Is there room for a body standing with its feet at p?
static func fits(m: MapData, p: Vector3) -> bool:
	m.query_xz(p.x - PLAYER_RADIUS, p.x + PLAYER_RADIUS, p.z - PLAYER_RADIUS, p.z + PLAYER_RADIUS, _cand)
	return not _overlaps(m, _cand, p.x, p.y + 0.05, p.z, PLAYER_RADIUS, PLAYER_HEIGHT - 0.05)

## How far along the line from (px, pz) to (sx, sz) a box starts, 0 to 1, or INF when the line misses it. The hand feels
## for a wall along the whole line, not only at its end: a body hugging a thin wall has the end already behind it.
static func _reach(m: MapData, i: int, px: float, pz: float, sx: float, sz: float) -> float:
	var t0 := 0.0
	var t1 := 1.0
	for axis in 2:
		var from := px if axis == 0 else pz
		var d := (sx if axis == 0 else sz) - from
		var lo: float = m.x0[i] if axis == 0 else m.z0[i]
		var hi: float = m.x1[i] if axis == 0 else m.z1[i]
		if absf(d) < 1e-9:
			if from < lo or from > hi:
				return INF
			continue
		var a := (lo - from) / d
		var z := (hi - from) / d
		t0 = maxf(t0, minf(a, z))
		t1 = minf(t1, maxf(a, z))
	return t0 if t0 <= t1 else INF

## A runnable wall beside a body moving along (dir_x, dir_z): right side first, then left. Skips the plane last run on.
static func _find_wall_beside(m: MapData, cand: PackedInt32Array, b: MoveBody, dir_x: float, dir_z: float) -> bool:
	var probe := PLAYER_RADIUS + WALLRUN_DETECT_DIST
	var y_min := b.py + 0.25
	var y_max := b.py + PLAYER_HEIGHT - 0.2
	for side: float in [1.0, -1.0]:
		var off_x := -dir_z * side * probe
		var off_z := dir_x * side * probe
		var sx := b.px + off_x
		var sz := b.pz + off_z
		var nearest := INF
		for i in cand:
			if m.runnable[i] == 0 or y_max <= m.y0[i] or y_min >= m.y1[i]:
				continue
			var t := _reach(m, i, b.px, b.pz, sx, sz)
			if t >= nearest:
				continue
			var out_x := -1.0 if b.px <= m.x0[i] else (1.0 if b.px >= m.x1[i] else 0.0)
			var out_z := -1.0 if b.pz <= m.z0[i] else (1.0 if b.pz >= m.z1[i] else 0.0)
			if out_x == 0.0 and out_z == 0.0:
				continue
			var on_x := out_x != 0.0 and (out_z == 0.0 or absf(off_x) >= absf(off_z))
			var nx := out_x if on_x else 0.0
			var nz := 0.0 if on_x else out_z
			var offset := (m.x0[i] if out_x < 0.0 else m.x1[i]) if on_x else (m.z0[i] if out_z < 0.0 else m.z1[i])
			# Never twice in a row on the same wall: a wall is its plane, however many boxes it is built from
			if b.last_wall_box >= 0 and nx == b.last_wall_nx and nz == b.last_wall_nz and absf(offset - b.last_wall_offset) < 0.75 \
					and not _past_gap(m, b, i, on_x, signf(dir_z if on_x else dir_x)):
				continue
			_wf_nx = nx
			_wf_nz = nz
			_wf_offset = offset
			_wf_box = i
			nearest = t
		if nearest < INF:
			return true
	return false

## The one way back on to the wall last run on: is box i of it a new stretch, across a gap? It is when the stretch starts
## at least WALL_GAP on from where the run left the wall, the way the body flies (`way`, 1 or -1 along the plane). So there is no
## climbing on the spot and no second run on an unbroken wall, however far along it the body has flown. Boxes less
## than a body's width apart are one stretch.
static func _past_gap(m: MapData, b: MoveBody, i: int, on_x: bool, way: float) -> bool:
	var from := b.last_wall_at
	var a0 := m.z0 if on_x else m.x0
	var a1 := m.z1 if on_x else m.x1
	var start := a0[i] if way > 0.0 else a1[i]
	if (start - from) * way < WALL_GAP:
		return false
	# Whatever carries on from it at chest height, back towards the place the run left
	var face := b.last_wall_offset
	var chest := b.py + PLAYER_HEIGHT * 0.5
	if on_x:
		m.query_xz(face - 0.75, face + 0.75, minf(from, start), maxf(from, start), _strip)
	else:
		m.query_xz(minf(from, start), maxf(from, start), face - 0.75, face + 0.75, _strip)
	var faces := (m.x1 if b.last_wall_nx > 0.0 else m.x0) if on_x else (m.z1 if b.last_wall_nz > 0.0 else m.z0)
	var more := true
	while more:
		more = false
		for k in _strip:
			if m.runnable[k] == 0 or chest <= m.y0[k] or chest >= m.y1[k] or absf(faces[k] - face) >= 0.75:
				continue
			var near := a0[k] if way > 0.0 else a1[k]
			var far := a1[k] if way > 0.0 else a0[k]
			if (start - near) * way > 1e-6 and (far - start) * way > -2.0 * PLAYER_RADIUS:
				start = near
				if (start - from) * way < WALL_GAP:
					return false
				more = true
	return true

## The runnable box still under the hand of a body running on a wall, or -1.
static func _find_wall_under_hand(m: MapData, cand: PackedInt32Array, b: MoveBody) -> int:
	var probe := PLAYER_RADIUS + WALLRUN_DETECT_DIST
	var sx := b.px - b.wnx * probe
	var sz := b.pz - b.wnz * probe
	var y_min := b.py + 0.25
	var y_max := b.py + PLAYER_HEIGHT - 0.2
	for i in cand:
		if m.runnable[i] == 1 and y_max > m.y0[i] and y_min < m.y1[i] and _reach(m, i, b.px, b.pz, sx, sz) <= 1.0:
			return i
	return -1

## The launch off a wall (its normal is nx, nz), from the wall itself or a moment past its end: out from it, up, and
## forward. Forward is where the runner looks, kept between the way of the run and straight off the wall: looking into
## the wall or back over the shoulder it is along the run.
static func _wall_jump(b: MoveBody, nx: float, nz: float, look_x: float, look_z: float) -> void:
	var tx := -nz
	var tz := nx
	var along := b.vx * tx + b.vz * tz
	if along < 0.0:
		tx = -tx
		tz = -tz
		along = -along
	var ahead := maxf(0.0, look_x * tx + look_z * tz)
	var off := maxf(0.0, look_x * nx + look_z * nz)
	var l := sqrt(ahead * ahead + off * off)
	if l < 1e-6:
		ahead = 1.0
		l = 1.0
	var go := minf(along, WALLRUN_SPEED) + WALLRUN_KICK_FORWARD * ahead / l
	var out := WALLRUN_KICK_OUT + WALLRUN_KICK_FORWARD * off / l
	b.carry = minf(sqrt(go * go + out * out), WALL_SPEED_CAP)
	var k := b.carry / sqrt(go * go + out * out)
	b.vx = (tx * go + nx * out) * k
	b.vz = (tz * go + nz * out) * k
	b.vy = WALLRUN_KICK_UP * WALLRUN_KICK_CHAIN[clampi(b.wall_chain, 1, WALLRUN_KICK_CHAIN.size()) - 1]
	b.thrust_cut = true
	b.coyote = 0.0
	b.wallrun_cooldown = 0.2

static func _end_mantle(b: MoveBody) -> void:
	var dx := b.mtx - b.mfx
	var dz := b.mtz - b.mfz
	var l := sqrt(dx * dx + dz * dz)
	b.px = b.mtx
	b.py = b.mty
	b.pz = b.mtz
	b.vx = (dx / l) * MANTLE_EXIT_SPEED if l > 1e-6 else 0.0
	b.vy = 0.0
	b.vz = (dz / l) * MANTLE_EXIT_SPEED if l > 1e-6 else 0.0
	b.mantle_time = 0.0
	b.state = MoveBody.GROUNDED
	b.wall_chain = 0
	b.last_wall_box = -1
	b.wallrun_timer = 0.0
	b.thrust_cut = false

## The climb: up the face, then over the edge as the top comes level. No teleport, and the same in prediction.
static func _step_mantle(b: MoveBody, dt: float) -> void:
	b.mantle_time = maxf(0.0, b.mantle_time - dt)
	if b.mantle_time <= 0.0:
		_end_mantle(b)
		return
	var u := 1.0 - b.mantle_time / b.mantle_dur
	var up_t := minf(1.0, u / 0.75)
	var up := 1.0 - (1.0 - up_t) * (1.0 - up_t)
	var over_t := minf(1.0, maxf(0.0, (u - 0.3) / 0.7))
	var over := over_t * over_t * (3.0 - 2.0 * over_t)
	var x := b.mfx + (b.mtx - b.mfx) * over
	var y := b.mfy + (b.mty - b.mfy) * up
	var z := b.mfz + (b.mtz - b.mfz) * over
	b.vx = (x - b.px) / dt
	b.vy = (y - b.py) / dt
	b.vz = (z - b.pz) / dt
	b.px = x
	b.py = y
	b.pz = z

## The body has just been stopped by a face while moving along one axis. Starts a climb onto the lowest top of
## that face within reach that has room on it: room to stand, or room to crouch (a window opening).
static func _start_mantle(b: MoveBody, m: MapData, cand: PackedInt32Array, is_x: bool, sgn: float, h: float, ceiling_y: float) -> bool:
	var r := PLAYER_RADIUS
	var feet := b.py
	var px := b.px + sgn * 4.0 * SKIN if is_x else b.px
	var pz := b.pz if is_x else b.pz + sgn * 4.0 * SKIN
	var tops: Array[float] = []
	for i in cand:
		if not (px + r > m.x0[i] and px - r < m.x1[i] and feet + h > m.y0[i] and feet < m.y1[i] and pz + r > m.z0[i] and pz - r < m.z1[i]):
			continue
		var top := m.y1[i]
		if top > feet + 1e-6 and top - feet <= MANTLE_HEIGHT + 1e-6 and top <= ceiling_y and not tops.has(top):
			tops.append(top)
	if tops.is_empty():
		return false
	tops.sort()
	var onto := (b.px if is_x else b.pz) + sgn * (r + SKIN + MANTLE_REACH)
	for top in tops:
		for nudge in MANTLE_NUDGE:
			var to_x := onto if is_x else b.px + nudge
			var to_z := b.pz + nudge if is_x else onto
			var stand := not _overlaps(m, cand, to_x, top, to_z, r, PLAYER_HEIGHT)
			if not stand and _overlaps(m, cand, to_x, top, to_z, r, CROUCH_HEIGHT):
				continue
			# Room to rise along the face first
			var h_up := minf(h, PLAYER_HEIGHT if stand else CROUCH_HEIGHT)
			if _overlaps(m, cand, b.px, feet, b.pz, r, top - feet + h_up):
				continue
			var rise := top - feet
			b.mantle_dur = MANTLE_TIME * (0.6 + 0.4 * minf(1.0, rise / MANTLE_HEIGHT))
			b.mantle_time = b.mantle_dur
			b.mfx = b.px; b.mfy = feet; b.mfz = b.pz
			b.mtx = to_x; b.mty = top; b.mtz = to_z
			b.vx = 0.0; b.vy = 0.0; b.vz = 0.0
			b.crouching = not stand
			b.jump_buffer = 0.0
			b.coyote = 0.0
			b.was_thrusting = false
			return true
	return false

## One step. `move_mult` is the held weapon's speed (times 1.2 during a Stoop); `frozen` is buy time, planting, defusing.
static func step(b: MoveBody, inp: MoveInput, m: MapData, move_mult: float, frozen: bool) -> void:
	var dt := clampf(inp.dt, 0.001, 0.05) if is_finite(inp.dt) else TICK
	var r := PLAYER_RADIUS

	b.wallrun_cooldown = maxf(0.0, b.wallrun_cooldown - dt)
	b.boost_regen_delay = maxf(0.0, b.boost_regen_delay - dt)
	b.jump_buffer = maxf(0.0, b.jump_buffer - dt)
	b.coyote = maxf(0.0, b.coyote - dt)
	b.land_slow = maxf(0.0, b.land_slow - dt)
	b.land_age = minf(10.0, b.land_age + dt)
	b.snap_y = 0.0
	b.was_thrusting = false
	b.chain = 0
	if b.on_ground() and b.land_age > CHAIN_WINDOW:
		b.carry = 0.0
	if not inp.jump:
		b.thrust_cut = false

	# Every box this step can touch: the move itself, the wall probes, a ledge to climb, the next landing
	var cand := _cand
	var reach := r + 1.4
	m.query_xz(b.px - reach, b.px + reach, b.pz - reach, b.pz + reach, cand)
	var X0 := m.x0
	var Y0 := m.y0
	var Z0 := m.z0
	var X1 := m.x1
	var Y1 := m.y1
	var Z1 := m.z1

	var start_state := b.state
	var low_before := b.crouching or start_state == MoveBody.SLIDING

	if frozen:
		if b.mantle_time > 0.0:
			_end_mantle(b)
		b.vx = 0.0
		b.vz = 0.0
		b.vy = minf(0.0, b.vy)
		b.slide_timer = 0.0
		if b.state == MoveBody.SLIDING:
			b.state = MoveBody.GROUNDED
		b.crouching = inp.crouch or (low_before and _overlaps(m, cand, b.px, b.py, b.pz, r, PLAYER_HEIGHT))
		b.boost = minf(100.0, b.boost + BOOST_REGEN_GROUND * dt)
		return

	if b.mantle_time > 0.0:
		_step_mantle(b, dt)
		return

	var yaw := inp.yaw if is_finite(inp.yaw) else 0.0
	var in_forward := clampf(inp.forward, -1.0, 1.0) if is_finite(inp.forward) else 0.0
	var in_right := clampf(inp.right, -1.0, 1.0) if is_finite(inp.right) else 0.0
	var fwd_x := -sin(yaw)
	var fwd_z := -cos(yaw)
	var right_x := cos(yaw)
	var right_z := -sin(yaw)
	var wish_x := fwd_x * in_forward + right_x * in_right
	var wish_z := fwd_z * in_forward + right_z * in_right
	var wish_len := sqrt(wish_x * wish_x + wish_z * wish_z)
	var has_wish := wish_len > 1e-4
	if has_wish:
		wish_x /= wish_len
		wish_z /= wish_len
	else:
		wish_x = 0.0
		wish_z = 0.0

	var start_grounded := start_state == MoveBody.GROUNDED or start_state == MoveBody.SLIDING
	if start_grounded:
		b.air_burn = 0.0
	var start_wall := start_state == MoveBody.WALLRUN_LEFT or start_state == MoveBody.WALLRUN_RIGHT
	# A jump pressed just before touching down was kept for this moment
	var press_jump := inp.jump_pressed or (start_grounded and b.jump_buffer > 0.0)
	var gravity := FALL_GRAVITY if b.vy < 0.0 else GRAVITY
	var jumped := false
	var use_gravity := true
	var thrust_dv := 0.0

	# Thrust slide: only from faster than a walk
	var slide_cost := CHAIN_SLIDE_COST if b.land_age <= CHAIN_WINDOW else SLIDE_BOOST_COST
	if start_state == MoveBody.GROUNDED and inp.crouch_pressed and not inp.ads and b.boost >= slide_cost:
		var sp0 := sqrt(b.vx * b.vx + b.vz * b.vz)
		if sp0 > WALK_SPEED * move_mult * SLIDE_ENTRY:
			if slide_cost < SLIDE_BOOST_COST:
				b.chain = 3
				b.land_slow = 0.0
			var k0 := minf(MAX_EXO_HORIZ_SPEED, maxf(sp0, SLIDE_SPEED)) / sp0
			b.vx *= k0
			b.vz *= k0
			b.state = MoveBody.SLIDING
			b.slide_timer = SLIDE_DURATION
			b.crouching = true
			b.boost = maxf(0.0, b.boost - slide_cost)
			b.boost_regen_delay = BOOST_REGEN_DELAY

	if b.state == MoveBody.SLIDING:
		b.slide_timer -= dt
		# The slide is thruster work for as long as it lasts: the refill waits from its end
		b.boost_regen_delay = BOOST_REGEN_DELAY
		var sp := sqrt(b.vx * b.vx + b.vz * b.vz)
		var slid := SLIDE_DURATION - b.slide_timer
		var cancel_slide := false
		if sp > 1e-4:
			var ux := b.vx / sp
			var uz := b.vz / sp
			if slid >= 0.12:
				if start_state == MoveBody.SLIDING and inp.crouch_pressed:
					cancel_slide = true
				elif has_wish and (wish_x * ux + wish_z * uz) < 0.35:
					cancel_slide = true
			if not cancel_slide and has_wish and b.slide_timer < SLIDE_DURATION - SLIDE_COMMIT:
				# Steer a little: the heading turns, the speed does not grow
				var turn := (wish_x * -uz + wish_z * ux) * SLIDE_STEER * dt
				var tx0 := ux - uz * turn
				var tz0 := uz + ux * turn
				var tl := sqrt(tx0 * tx0 + tz0 * tz0)
				ux = tx0 / tl
				uz = tz0 / tl
			sp = maxf(0.0, sp - SLIDE_DECEL * dt)
			b.vx = ux * sp
			b.vz = uz * sp
		if press_jump:
			# Slide jump: keeps the speed it has, adds none. Timed right after the commit, the air keeps it too.
			if slid >= SLIDE_COMMIT and slid <= SLIDE_COMMIT + CHAIN_WINDOW + 1e-6:
				b.carry = minf(sp, CHAIN_SPEED_CAP)
				b.chain = 1
			b.vy = JUMP_SPEED
			b.thrust_cut = true
			b.state = MoveBody.AIRBORNE
			b.slide_timer = 0.0
			b.crouching = false
			b.jump_buffer = 0.0
			jumped = true
		elif b.slide_timer <= 0.0 or sp < SLIDE_MIN_SPEED or cancel_slide:
			if not _overlaps(m, cand, b.px, b.py, b.pz, r, CROUCH_HEIGHT):
				b.state = MoveBody.GROUNDED
				b.slide_timer = 0.0
				b.crouching = (inp.crouch and not cancel_slide) or _overlaps(m, cand, b.px, b.py, b.pz, r, PLAYER_HEIGHT)
				if cancel_slide:
					var cap := (CROUCH_SPEED if b.crouching else WALK_SPEED) * move_mult
					if has_wish:
						b.vx = wish_x * minf(sp, cap)
						b.vz = wish_z * minf(sp, cap)
					elif sp > cap and sp > 1e-4:
						var sk := cap / sp
						b.vx *= sk
						b.vz *= sk
			else:
				# Under something too low even to crouch: keep sliding out
				b.slide_timer = 0.0
				if has_wish and sp < 2.5:
					b.vx = wish_x * 2.5
					b.vz = wish_z * 2.5
	elif start_grounded:
		b.crouching = inp.crouch or (low_before and _overlaps(m, cand, b.px, b.py, b.pz, r, PLAYER_HEIGHT))
		b.last_wall_box = -1
		b.wallrun_timer = 0.0
		b.wall_chain = 0

		var sprinting := inp.sprint and in_forward > 0.1 and not inp.ads and not b.crouching
		var target_speed := SPRINT_SPEED if sprinting else (CROUCH_SPEED if b.crouching else WALK_SPEED)
		if inp.ads:
			target_speed *= ADS_SPEED_MULT
		target_speed *= move_mult
		if b.land_slow > 0.0:
			target_speed *= 1.0 - LAND_SLOW * minf(1.0, b.land_slow / LAND_RECOVER)

		# Starting, stopping and turning all move the velocity toward the wanted one at one rate
		var ax := wish_x * target_speed - b.vx
		var az := wish_z * target_speed - b.vz
		var al := sqrt(ax * ax + az * az)
		if al > 1e-9:
			var rate := GROUND_BRAKE
			if has_wish:
				var sp_g := sqrt(b.vx * b.vx + b.vz * b.vz)
				# Already at a walk and going the way it wants: the build-up to a sprint is the slow part
				var building := sp_g >= WALK_SPEED * move_mult * 0.98 and b.vx * wish_x + b.vz * wish_z > sp_g * 0.9
				# Pushing against the way it is moving stops it as hard as letting go does
				rate = SPRINT_ACCEL if building else (GROUND_BRAKE if b.vx * wish_x + b.vz * wish_z < 0.0 else GROUND_ACCEL)
			var k1 := minf(1.0, (rate * dt) / al)
			b.vx += ax * k1
			b.vz += az * k1

		if b.boost_regen_delay <= 0.0:
			b.boost = minf(100.0, b.boost + BOOST_REGEN_GROUND * dt)

		if press_jump:
			b.vy = JUMP_SPEED
			b.thrust_cut = true
			b.state = MoveBody.AIRBORNE
			b.crouching = false
			b.jump_buffer = 0.0
			jumped = true
	elif start_wall:
		b.crouching = false
		b.wallrun_timer += dt
		b.boost = minf(100.0, b.boost + WALLRUN_REFUEL * dt)
		var chain := mini(WALLRUN_CHAIN.size(), maxi(1, b.wall_chain)) - 1
		var limit := WALLRUN_MAX_DURATION * WALLRUN_CHAIN[chain]
		# Along the wall, the way the body is already going
		var tx := -b.wnz
		var tz := b.wnx
		var along := b.vx * tx + b.vz * tz
		if along < 0.0:
			tx = -tx
			tz = -tz
			along = -along
		var wall := _find_wall_under_hand(m, cand, b)
		if wall >= 0:
			b.last_wall_at = b.pz if b.wnx != 0.0 else b.px

		if inp.jump_pressed:
			_wall_jump(b, b.wnx, b.wnz, fwd_x, fwd_z)
			if b.wallrun_timer <= CHAIN_WALL_WINDOW:
				b.chain = 2
			b.state = MoveBody.AIRBORNE
			b.wallrun_timer = 0.0
			b.wnx = 0.0
			b.wnz = 0.0
			jumped = true
		elif wall < 0 or b.wallrun_timer >= limit or in_forward <= 0.1 or along < WALLRUN_MIN_SPEED:
			# The wall ended, the grip ran out, or the runner let go: a small step off it
			if wall < 0 or b.wallrun_timer >= limit:
				b.coyote = WALL_COYOTE
			b.vx += b.wnx * 1.5
			b.vz += b.wnz * 1.5
			b.state = MoveBody.AIRBORNE
			b.wallrun_cooldown = 0.12
			b.wallrun_timer = 0.0
			b.wnx = 0.0
			b.wnz = 0.0
		else:
			b.last_wall_box = wall
			along = _approach(along, WALLRUN_SPEED, (WALLRUN_ACCEL if along < WALLRUN_SPEED else AIR_DRAG) * dt)
			b.vx = tx * along - b.wnx * WALLRUN_PULL
			b.vz = tz * along - b.wnz * WALLRUN_PULL
			if b.wallrun_timer > limit * WALLRUN_LEVEL_PART:
				b.vy = b.vy - WALLRUN_LATE_GRAVITY * dt
			else:
				b.vy = _approach(b.vy, -WALLRUN_SINK, 12.0 * dt)
			use_gravity = false
			# Which side of the screen the wall is on (you may look anywhere while you run)
			var side := right_x * -b.wnx + right_z * -b.wnz
			if absf(side) > 0.2:
				b.state = MoveBody.WALLRUN_RIGHT if side > 0.0 else MoveBody.WALLRUN_LEFT
	else:
		# Airborne
		var coyote_jump := false
		if inp.jump_pressed and b.coyote > 0.0:
			if b.last_wall_box >= 0: # off the end of a wall, not off an edge: feet on the ground forget the last wall
				_wall_jump(b, b.last_wall_nx, b.last_wall_nz, fwd_x, fwd_z)
			else:
				b.vy = JUMP_SPEED
				b.thrust_cut = true
				b.coyote = 0.0
			jumped = true
			coyote_jump = true
		b.crouching = inp.crouch or (low_before and _overlaps(m, cand, b.px, b.py, b.pz, r, PLAYER_HEIGHT))

		# A jump pressed just above the ground is a jump on landing, not a burst of thrust
		if inp.jump_pressed and not coyote_jump:
			var t := JUMP_BUFFER
			var y1 := b.py + b.vy * t - 0.5 * FALL_GRAVITY * t * t
			if y1 < b.py:
				var xe := b.px + b.vx * t
				var ze := b.pz + b.vz * t
				var ax0 := minf(b.px, xe) - r
				var ax1 := maxf(b.px, xe) + r
				var az0 := minf(b.pz, ze) - r
				var az1 := maxf(b.pz, ze) + r
				for i in cand:
					if Y1[i] > y1 and Y1[i] <= b.py + 1e-6 and X0[i] < ax1 and X1[i] > ax0 and Z0[i] < az1 and Z1[i] > az0:
						b.jump_buffer = JUMP_BUFFER
						break

		# Thrusters: hold jump in the air. They keep upward speed on a line that falls as the meter empties,
		# pushing hard to catch up to it and paying for every m/s, so no timing gets more than a held jump does.
		if inp.jump and not coyote_jump and not b.thrust_cut and b.jump_buffer <= 0.0 and b.boost > 0.0:
			# What this jump may still burn: its own allowance, or less if the meter holds less
			var fuel := minf(b.boost * METER_JUMPS, 100.0 - b.air_burn) * (THRUST_IMPULSE / 100.0)
			var line := THRUST_FLOOR_VY + THRUST_LINE * fuel
			var dv := minf(minf((line - b.vy + gravity * dt) / (1.0 + THRUST_LINE), THRUST_BURST_ACCEL * dt), fuel)
			if dv > 0.0:
				thrust_dv = dv
				b.air_burn += dv * (100.0 / THRUST_IMPULSE)
				b.boost -= dv * (100.0 / THRUST_IMPULSE) / METER_JUMPS
				if b.boost < 1e-6:
					b.boost = 0.0
				b.boost_regen_delay = BOOST_REGEN_DELAY
				b.was_thrusting = true

		# Air control: steer well, speed up a little, brake weakly. A jump cannot be turned around.
		if thrust_dv > 0.0:
			b.carry = 0.0 # the thrusters lift, they do not carry
		var carry := THRUST_CARRY_SPEED if thrust_dv > 0.0 else maxf(AIR_CARRY_SPEED, b.carry)
		var spa := sqrt(b.vx * b.vx + b.vz * b.vz)
		if has_wish:
			var air_max := minf(maxf(SPRINT_SPEED * move_mult, b.carry), carry)
			var uxa := b.vx / spa if spa > 0.5 else wish_x
			var uza := b.vz / spa if spa > 0.5 else wish_z
			var want_x := wish_x * air_max - b.vx
			var want_z := wish_z * air_max - b.vz
			var par := want_x * uxa + want_z * uza
			var perp_x := want_x - par * uxa
			var perp_z := want_z - par * uza
			var perp_len := sqrt(perp_x * perp_x + perp_z * perp_z)
			var par_step := minf(par, AIR_ACCEL * dt) if par > 0.0 else maxf(par, -AIR_BRAKE * dt)
			var perp_step := minf(perp_len, AIR_STEER * dt) / perp_len if perp_len > 1e-9 else 0.0
			b.vx += uxa * par_step + perp_x * perp_step
			b.vz += uza * par_step + perp_z * perp_step
		# The air does not carry more than this for long
		var sp_now := sqrt(b.vx * b.vx + b.vz * b.vz)
		if sp_now > carry:
			var k2 := maxf(carry, sp_now - AIR_DRAG * dt) / sp_now
			b.vx *= k2
			b.vz *= k2

		# Wall-run: moving forward beside a wall, no longer rising fast, not on the wall just left
		if not jumped and thrust_dv <= 0.0 and b.wallrun_cooldown <= 0.0 and in_forward > 0.1 \
				and b.wall_chain < WALLRUN_CHAIN.size() and b.vy <= WALLRUN_MAX_RISE and b.vy > -9.0:
			var spd := sqrt(b.vx * b.vx + b.vz * b.vz)
			if spd >= WALLRUN_MIN_SPEED and _find_wall_beside(m, cand, b, b.vx / spd, b.vz / spd):
				var wtx := -_wf_nz
				var wtz := _wf_nx
				if b.vx * wtx + b.vz * wtz < 0.0:
					wtx = -wtx
					wtz = -wtz
				var view_side := right_x * -_wf_nx + right_z * -_wf_nz
				var travel_side := -wtz * -_wf_nx + wtx * -_wf_nz
				b.state = MoveBody.WALLRUN_RIGHT if (view_side if absf(view_side) > 0.2 else travel_side) > 0.0 else MoveBody.WALLRUN_LEFT
				b.wnx = _wf_nx
				b.wnz = _wf_nz
				b.last_wall_box = _wf_box
				b.last_wall_nx = _wf_nx
				b.last_wall_nz = _wf_nz
				b.last_wall_offset = _wf_offset
				b.last_wall_at = b.pz if _wf_nx != 0.0 else b.px
				b.coyote = 0.0
				b.air_burn = 0.0 # a new allowance of thrust for the jump off it, as far as the tank goes
				b.wallrun_timer = 0.0
				b.wall_chain += 1
				b.crouching = false
				# The speed carried in turns along the wall; the climb does not come with it
				b.vx = wtx * spd
				b.vz = wtz * spd
				b.vy = maxf(-2.0, minf(0.3, b.vy))
				use_gravity = false

	# Standing up needs the room for it
	if b.state != MoveBody.SLIDING and not b.crouching and low_before and _overlaps(m, cand, b.px, b.py, b.pz, r, PLAYER_HEIGHT):
		b.crouching = true

	# The top speed, whatever was chained to get there
	var sp2 := b.vx * b.vx + b.vz * b.vz
	if sp2 > MAX_EXO_HORIZ_SPEED * MAX_EXO_HORIZ_SPEED:
		var k3 := MAX_EXO_HORIZ_SPEED / sqrt(sp2)
		b.vx *= k3
		b.vz *= k3

	var h := body_height(b)

	# Sideways first, one axis at a time: walls stop it, low steps are walked up, a ledge met in the air is climbed
	for axis in 2:
		var is_x := axis == 0
		var v := b.vx if is_x else b.vz
		if v == 0.0:
			continue
		var start := b.px if is_x else b.pz
		var target := start + v * dt
		var blocked := false
		# The face of the body that leads, and the face of a box it would meet
		var lead := start + r - EMBED if v > 0.0 else start - r + EMBED
		# Walls: the nearest face in the way
		for i in cand:
			var tx1 := target if is_x else b.px
			var tz1 := b.pz if is_x else target
			if not (tx1 + r > X0[i] and tx1 - r < X1[i] and b.py + h > Y0[i] and b.py < Y1[i] and tz1 + r > Z0[i] and tz1 - r < Z1[i]):
				continue
			if Y1[i] - b.py <= STEP_HEIGHT:
				continue
			var near := (X0[i] if is_x else Z0[i]) if v > 0.0 else (X1[i] if is_x else Z1[i])
			if (lead > near) if v > 0.0 else (lead < near):
				continue
			target = near - r - SKIN if v > 0.0 else near + r + SKIN
			blocked = true
		# Steps: the highest low top in the way, if there is room on it
		var step_top := -INF
		var step_face := target
		for i in cand:
			var tx2 := target if is_x else b.px
			var tz2 := b.pz if is_x else target
			if not (tx2 + r > X0[i] and tx2 - r < X1[i] and b.py + h > Y0[i] and b.py < Y1[i] and tz2 + r > Z0[i] and tz2 - r < Z1[i]):
				continue
			if Y1[i] - b.py > STEP_HEIGHT:
				continue
			var near2 := (X0[i] if is_x else Z0[i]) if v > 0.0 else (X1[i] if is_x else Z1[i])
			if (lead > near2) if v > 0.0 else (lead < near2):
				continue
			if Y1[i] > step_top:
				step_top = Y1[i]
			var face := near2 - r - SKIN if v > 0.0 else near2 + r + SKIN
			if (face < step_face) if v > 0.0 else (face > step_face):
				step_face = face
		var step_blocked := false
		if step_top > -INF:
			if not _overlaps(m, cand, target if is_x else b.px, step_top, b.pz if is_x else target, r, h):
				b.snap_y += step_top - b.py
				b.py = step_top
			else:
				target = step_face
				step_blocked = true
		if is_x:
			b.px = target
		else:
			b.pz = target

		if blocked or step_blocked:
			# A ledge within reach, met in the air while pushing at it (or holding jump): climb it
			var pushing := (wish_x if is_x else wish_z) * signf(v) > 0.2 or inp.jump
			if b.state == MoveBody.AIRBORNE and pushing and b.vy >= -MANTLE_MAX_FALL and _start_mantle(b, m, cand, is_x, signf(v), h, m.bmax.y):
				if thrust_dv > 0.0:
					b.boost = minf(100.0, b.boost + thrust_dv * (100.0 / THRUST_IMPULSE) / METER_JUMPS)
				return
			if is_x:
				b.vx = 0.0
			else:
				b.vz = 0.0

	# Keep players inside the playable bounds
	var clamped_x := minf(m.bmax.x - r, maxf(m.bmin.x + r, b.px))
	var clamped_z := minf(m.bmax.z - r, maxf(m.bmin.z + r, b.pz))
	if clamped_x != b.px:
		b.px = clamped_x
		b.vx = 0.0
	if clamped_z != b.pz:
		b.pz = clamped_z
		b.vz = 0.0

	# Up and down. Under gravity the step is the exact arc (average of the speed before and after).
	var vy0 := b.vy
	var vy1 := vy0 + thrust_dv - (GRAVITY if jumped else gravity) * dt if use_gravity else vy0
	var dy := ((vy0 + vy1) * 0.5 if use_gravity else vy1) * dt
	b.vy = vy1
	var feet := b.py
	var next_y := feet + dy
	var px0 := b.px - r
	var px1 := b.px + r
	var pz0 := b.pz - r
	var pz1 := b.pz + r
	var grounded := false
	var impact := 0.0

	if dy <= 0.0:
		# The highest top between the old and the new feet. Walking (not jumping) also reaches down a stair riser.
		var reach_down := STEP_DOWN if start_grounded and not jumped else 0.0
		var floor_y := -INF
		for i in cand:
			var top := Y1[i]
			if top > floor_y and top > next_y - reach_down and top <= feet + 1e-6 and px1 > X0[i] and px0 < X1[i] and pz1 > Z0[i] and pz0 < Z1[i]:
				floor_y = top
		if floor_y > -INF:
			if floor_y < next_y:
				b.snap_y += floor_y - feet
			impact = -vy1
			b.py = floor_y
			b.vy = 0.0
			grounded = true
		else:
			b.py = next_y
	else:
		# The lowest underside between the old and the new head
		var head := feet + h
		var ceiling := INF
		for i in cand:
			var under := Y0[i]
			if under < ceiling and under >= head - 1e-6 and under < next_y + h and px1 > X0[i] and px0 < X1[i] and pz1 > Z0[i] and pz0 < Z1[i]:
				ceiling = under
		if ceiling < INF:
			b.py = ceiling - h - SKIN
			b.vy = 0.0
			b.thrust_cut = true
		else:
			b.py = next_y

	# Flight ceiling: feet never rise above the top of the map's bounds
	if b.py > m.bmax.y:
		b.py = m.bmax.y
		if b.vy > 0.0:
			b.vy = 0.0
		b.thrust_cut = true
	# World floor safety net
	if b.py < m.bmin.y:
		b.py = 0.0
		b.vy = 0.0
		grounded = true

	if grounded:
		if not start_grounded:
			# Touchdown: a hard one costs speed and a moment of heavy legs
			b.land_impact = impact
			b.land_age = 0.0
			b.carry = minf(b.carry, CHAIN_SPEED_CAP) # (a wall jump's extra speed is for the air: hops do not take it along the ground)
			if impact > LAND_SOFT:
				var kl := minf(1.0, (impact - LAND_SOFT) / (LAND_HARD - LAND_SOFT))
				b.vx *= 1.0 - kl * LAND_MAX_LOSS
				b.vz *= 1.0 - kl * LAND_MAX_LOSS
				b.land_slow = LAND_RECOVER * kl
			b.thrust_cut = false
		if b.state != MoveBody.SLIDING:
			b.state = MoveBody.GROUNDED
		b.wnx = 0.0
		b.wnz = 0.0
		b.last_wall_box = -1
		b.wallrun_timer = 0.0
		b.wall_chain = 0
		b.coyote = 0.0
	elif b.state == MoveBody.GROUNDED or b.state == MoveBody.SLIDING:
		# Walked or slid off an edge: a jump still counts for a moment
		b.state = MoveBody.AIRBORNE
		b.slide_timer = 0.0
		if not jumped:
			b.coyote = COYOTE_TIME

## Moves a body horizontally by (ox, oz) only if it stays inside map bounds and clear of solid geometry.
static func _try_nudge(m: MapData, b: MoveBody, ox: float, oz: float, r: float) -> bool:
	var nx := b.px + ox
	var nz := b.pz + oz
	if nx < m.bmin.x + r or nx > m.bmax.x - r or nz < m.bmin.z + r or nz > m.bmax.z - r:
		return false
	var h := body_height(b)
	m.query_xz(nx - r - 0.05, nx + r + 0.05, nz - r - 0.05, nz + r + 0.05, _cand)
	if _overlaps(m, _cand, nx, b.py, nz, r, h):
		return false
	b.px = nx
	b.pz = nz
	return true

## Deterministic player-to-player cylinder separation on host/offline. Respects walls so nobody is pushed inside geometry.
static func separate_bodies(m: MapData, bodies: Array, radius: float = PLAYER_RADIUS) -> void:
	var min_d := radius * 2.0
	var min_d2 := min_d * min_d
	var n := bodies.size()
	for i in n:
		var a: MoveBody = bodies[i]
		var ha := body_height(a)
		for j in range(i + 1, n):
			var b: MoveBody = bodies[j]
			var hb := body_height(b)
			if not (a.py < b.py + hb - 0.05 and b.py < a.py + ha - 0.05):
				continue
			var dx := b.px - a.px
			var dz := b.pz - a.pz
			var d2 := dx * dx + dz * dz
			if d2 >= min_d2:
				continue
			var nx := 1.0
			var nz := 0.0
			var dist := 0.0
			if d2 > 1e-8:
				dist = sqrt(d2)
				nx = dx / dist
				nz = dz / dist
			var pen := min_d - dist
			var half := pen * 0.5
			var moved_a := _try_nudge(m, a, -nx * half, -nz * half, radius)
			var moved_b := _try_nudge(m, b, nx * half, nz * half, radius)
			if moved_a and not moved_b:
				_try_nudge(m, a, -nx * half, -nz * half, radius)
			elif moved_b and not moved_a:
				_try_nudge(m, b, nx * half, nz * half, radius)
			# Cancel inward relative velocity along the separation normal so players slide past each other cleanly
			var rel_vn := (b.vx - a.vx) * nx + (b.vz - a.vz) * nz
			if rel_vn < 0.0:
				var imp := -rel_vn * 0.5
				a.vx -= nx * imp
				a.vz -= nz * imp
				b.vx += nx * imp
				b.vz += nz * imp

## Client prediction: pushes only `me` away from other alive players' [Vector3 pos, float height] pairs.
static func separate_one(m: MapData, me: MoveBody, others: Array, radius: float = PLAYER_RADIUS) -> void:
	var min_d := radius * 2.0
	var min_d2 := min_d * min_d
	var hm := body_height(me)
	for o: Array in others:
		var op: Vector3 = o[0]
		var ho: float = float(o[1])
		if not (me.py < op.y + ho - 0.05 and op.y < me.py + hm - 0.05):
			continue
		var dx := me.px - op.x
		var dz := me.pz - op.z
		var d2 := dx * dx + dz * dz
		if d2 >= min_d2:
			continue
		var nx := 1.0
		var nz := 0.0
		var dist := 0.0
		if d2 > 1e-8:
			dist = sqrt(d2)
			nx = dx / dist
			nz = dz / dist
		var pen := min_d - dist
		_try_nudge(m, me, nx * pen, nz * pen, radius)
		var vn := me.vx * nx + me.vz * nz
		if vn < 0.0:
			me.vx -= nx * vn
			me.vz -= nz * vn
