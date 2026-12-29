class_name Feel
extends RefCounted
## How the game feels in the hands and the eyes: one place for every number that gives the body weight.
## What is here is drawn or heard only (the camera, the cadence of the feet) plus two rules of the match (the slow
## after a rifle shot). The numbers of the body itself (how fast it starts, stops, lands, slides, how long the
## thrusters burn) are the constants at the top of scripts/game/sim/MoveSim.gd: both machines of a network game
## must step those identically, so they stay with the model.

# ---- Steps: one stride per footfall, for the head bob and for the sound of the feet alike ----
## Metres per step = STRIDE_BASE + STRIDE_PER_SPEED x speed: a walk is 2.1 steps a second, a sprint 2.4 longer ones.
const STRIDE_BASE := 0.9
const STRIDE_PER_SPEED := 0.3
const STRIDE_CROUCH := 1.6
const STRIDE_WALL := 2.6

static func stride(speed: float, crouching: bool, on_wall: bool) -> float:
	if on_wall:
		return STRIDE_WALL
	return STRIDE_CROUCH if crouching else STRIDE_BASE + STRIDE_PER_SPEED * speed

# ---- Head bob: the eye drops on to each foot and is lifted off it slower, and sways from foot to foot ----
const BOB_WALK := 0.020          # metres down per step at a walk
const BOB_SPRINT := 0.044        # at a sprint: more than double, and the strides are longer
const BOB_SWAY := 0.55           # sideways sway as a share of the drop
const BOB_ROLL_DEG := 0.8        # the head tips toward the foot that lands
const BOB_FADE := 9.0            # how fast it comes and goes (1/s)
const BOB_LILT := 0.42           # how much of a hurry the drop is in (0 = down as slowly as up)
const BOB_LEAD := 0.14           # how much harder one foot is trodden than the other
const BOB_LATE := 0.3            # radians of the stride before the head is over the foot that landed

## Where the stride has the eye: x to the side and y up (metres), z the tip of the head (radians): a leaning figure of
## eight, without a corner anywhere. A foot comes down each time `phase` passes a whole pi. `amount`: metres down per step.
static func bob(phase: float, amount: float) -> Vector3:
	var over := cos(phase - BOB_LATE)                 # 1 with the weight on one foot, -1 on the other
	var step := 2.0 * phase + BOB_LILT * sin(2.0 * phase)
	return Vector3(over * BOB_SWAY, -0.5 * sin(step) * (1.0 + BOB_LEAD * over), -over * deg_to_rad(BOB_ROLL_DEG) / BOB_SPRINT) * amount

# ---- Landing: the knees take it ----
const LAND_MIN_IMPACT := 3.0     # m/s; softer touchdowns do nothing
const LAND_DIP_PER_MS := 0.017   # metres of dip per m/s of impact above the minimum
const LAND_DIP_MAX := 0.28
const LAND_DIP_SEC := 0.44       # down fast (a quarter of it), back up slower
const LAND_NOD_LATE := 0.025     # the head follows the knees (s)
const LAND_NOD_DEG := 0.55       # degrees the view nods down per m/s of impact above the minimum
const LAND_NOD_MAX_DEG := 6.0

## How far the knees are bent (0 to 1) this long after touching down. It starts at the speed of a fall, not at once, and
## runs out to nothing.
static func land_bend(age: float) -> float:
	var u := clampf(age / LAND_DIP_SEC, 0.0, 1.0)
	return 8.39 * u * pow(1.0 - u, 2.6)               # (8.39: so that the deepest is 1)

# ---- Lean ----
const STRAFE_ROLL_DEG := 1.8     # at full walking speed sideways, into the strafe
const WALLRUN_ROLL_DEG := 10.0   # away from the wall
const SLIDE_ROLL_DEG := -3.0
const ROLL_FREQ := 2.0           # Hz: the lean is a soft spring, it gathers and settles
const ROLL_DAMP := 0.85

# ---- Recoil on the view: up in a snap, back down slower. The bullet has already gone where it was aimed. ----
const RECOIL_VIEW := 1.5         # times the weapon's own recoil numbers
const RECOIL_AIMED := 0.6        # share of it when aimed
const RECOIL_SNAP := 40.0        # 1/s going up
const RECOIL_RECOVER := 5.0      # 1/s coming back

# ---- Being hit: the view is knocked, more for more damage ----
const FLINCH_DEG_PER_HP := 0.07
const FLINCH_MAX_DEG := 5.0
const FLINCH_RECOVER := 7.0

# ---- Field of view opening with speed (degrees) ----
const FOV_SPRINT := 4.0
const FOV_SLIDE := 8.0
const FOV_WALLRUN := 6.5
const FOV_THRUST := 4.5
const FOV_SPEED := 6.0           # 1/s

# ---- Rules: a rifle shot roots you for a moment (the Shrike and the knife do not) ----
const HEAVY_SHOT_SLOW := 0.7     # times normal speed
const HEAVY_SHOT_SLOW_SEC := 0.35

# ---- Momentum on the screen (idea 10). All of it is off under GameConfig.reduce_motion.
const FOV_MOMENTUM := 7.0        # degrees more at the speed cap, growing from sprint speed
const TURN_ROLL_DEG := 2.2       # lean into a turn at speed: degrees at TURN_ROLL_RATE radians a second
const TURN_ROLL_RATE := 3.0

# --- Aim punch (G8): a hit kicks the aim itself, so the shot you fire back goes where the kicked view points ---------
const AIM_PUNCH_MIN_DEG := 1.0     # the lightest gun (Pilum, Shrike, Karambit)
const AIM_PUNCH_MAX_DEG := 2.5     # the Tormenta
const AIM_PUNCH_RECOVER_SEC := 0.3

## How far a hit from this weapon kicks the aim, in degrees, by the weapon's handling weight (0.6 to 1.8). Fire and the
## falling ash kick nothing. A charged shot, known by hurting more than the plain one can, kicks the hardest there is.
## (The one kicked is this machine's player: their Deadeye takes some of it away.)
static func aim_punch_deg(weapon_id: String, amount: int = 0, zone: String = "body") -> float:
	if not WeaponDB.VIEW.has(weapon_id):
		return 0.0
	var spec := WeaponDB.get_spec(weapon_id)
	var calm := float(LoadoutDB.perk(MatchManager.local_combatant().get("perks", []), "punch_mult"))
	if spec.has("charged") and amount > int(spec["damage_" + zone]):
		return AIM_PUNCH_MAX_DEG * calm
	return calm * lerpf(AIM_PUNCH_MIN_DEG, AIM_PUNCH_MAX_DEG, clampf((float(WeaponDB.VIEW[weapon_id]["weight"]) - 0.6) / 1.2, 0.0, 1.0))
