class_name UtilityTunables
extends RefCounted
## Everything about the look of flash, smoke and molly that is a number. Metres, seconds and degrees; none of it is known to the match.

# ---- in the air and on the ground (ThrowableVisual, FXManager) ----

# which model stands in for it, by the distance from the eye
const LOD2_AT := 12.0
const FADE_AT := 35.0
const HIDE_AT := 45.0
const SHADOW_AT := 5.0                                 # a can's shadow is a few pixels past this, and costs four draw calls each

const RADIUS := {"flash": 0.0215, "smoke": 0.031, "molly": 0.032}
# On its side the middle of the model lies this far from the middle of the match's ball, so that it touches the floor.
const REST_OFFSET := {"flash": 0.0215 - MapData.BALL_RADIUS, "smoke": 0.031 - MapData.BALL_RADIUS, "molly": 0.032 - MapData.BALL_RADIUS}
# The rims it can stand on: [height on the model, radius there]. The flash's two are hexagons with a flat towards the label.
const RIMS := {
	"flash": [Vector2(-0.050, 0.0215), Vector2(0.050, 0.0215), Vector2(0.069, 0.0114)],
	"smoke": [Vector2(-0.056, 0.031), Vector2(0.058, 0.031), Vector2(0.081, 0.0142)],
	"molly": [Vector2(-0.080, 0.032), Vector2(0.020, 0.031), Vector2(0.118, 0.010)],     # (its rag leans: within a centimetre; it never lies)
}
const REST_YAW := -1.15                                 # which way it lies when it never rolled
const REST_SIDES := {"flash": 6, "smoke": 1, "molly": 1} # a flat of the hexagon, or the label, ends up on top
const LIE_SEC := 0.18                                   # from tumbling to lying along the floor
const DROP_FROM := 0.45                                 # the ball is wider than the model: from this height down it is let sink to the floor

const SPIN := {"flash": 1.25, "smoke": 0.80, "molly": 0.62}      # turns with the throw: radians for every metre a second
const SPIN_MOST := {"flash": 26.0, "smoke": 15.0, "molly": 13.0} # radians a second
const SPIN_LEAN := {"flash": 0.55, "smoke": 0.20, "molly": 0.26} # how far the axis is off square to the way it flies: the flash tumbles any way it likes, the can goes end over end
const BOUNCE_ARM := 0.055                               # a bounce sets it rolling about as if it were a ball this big
const BOUNCE_GRIP := {"flash": 0.80, "smoke": 0.60, "molly": 0.60} # how much of the spin a bounce makes new
const BOUNCE_KICK := {"flash": 1.6, "smoke": 0.6, "molly": 0.9}  # and what chance adds: radians a second for every metre a second
const WOBBLE := {"flash": 9.0, "smoke": 6.0, "molly": 5.0}       # degrees it rocks from end to end as it comes down on its side,
const WOBBLE_HZ := {"flash": 8.5, "smoke": 5.5, "molly": 5.0}    # how quickly,
const WOBBLE_SEC := 0.55                                # and for how long
const ROLL_MOST := 45.0                                 # radians a second: faster than this it skids
const KNOCK_FULL := 9.0                                 # a bounce at this speed throws up as much as it can

const TRAIL := 60.0                                     # flames a second from the rag of a flying bottle
const TRAIL_KEEPS := 1.35                               # they fly on with it, and the air holds them back

const SHARDS := 28
const SHARDS_LOW := 10
const SHARD_SIZE := Vector2(0.022, 0.066)               # the smallest and the largest, across: a little over life, or nobody sees them
const SHARD_LIFE := 1.5
const SPLASH := 26                                      # drops of fuel; when it catches, as many again fly burning
const DROP_SIZE := Vector2(0.035, 0.11)

const FIRE_REACH := 7.0                                 # metres a fire lights up: past this it was hardly seen, and every thing it touches costs
const FLASH_RING := 3.4                                 # metres the pressure wave of a flash runs out to
const SMOKE_INSIDE := Color(0.39, 0.415, 0.44)           # what fills the screen in a cloud

# ---- in the hands (ViewmodelRig, sets/Body.gd) ----

# Where the throwable is held, behind a 68 degree lens: place, then pitch, yaw and roll. Its label looks at the eye.
const HELD := {
	"flash": [Vector3(0.152, -0.150, -0.365), Vector3(-7.0, -32.0, 2.0)],
	"smoke": [Vector3(0.128, -0.128, -0.395), Vector3(-7.0, -32.0, 2.0)],
	"molly": [Vector3(0.166, -0.160, -0.380), Vector3(-7.0, -32.0, 2.0)],
}

# The right glove: from the palm hollow to the model's origin, then the fingers in HandRig's order, degrees from the thumb to
# the little finger, then swing and spread. Solved with tools/blender/fit_grip.py on the skinned glove; not one triangle may go
# through another (tools/blender/check_utility_grips.py). Flash: the thumb lies over the spoon. Smoke: the broad label faces the eye.
const HOLD := {
	"flash": [Transform3D(Basis(
		Vector3(0.198978, 0.961406, -0.190018),
		Vector3(-0.173356, -0.156308, -0.972376),
		Vector3(-0.964549, 0.226423, 0.135563)), Vector3(-0.022147, -0.019234, 0.007107)), [
		-8.0, -3.87, 58.84, 37.03, 60.58, -7.84, 63.03, 31.97, 15.12,
		59.87, 31.86, 16.43, 49.54, 25.94, -1.05, 51.24, -8.34, 0.64, -0.89, 1.97]],
	"smoke": [Transform3D(Basis(
		Vector3(-0.006003, 0.999812, 0.018435),
		Vector3(-0.094126, 0.017789, -0.995401),
		Vector3(-0.995542, -0.007711, 0.094001)), Vector3(-0.029778, -0.007728, -0.004175)), [
		34.33, 27.27, 40.49, 66.17, 20.47, 15.72, 69.83, 24.51, 8.03,
		62.86, 22.51, 15.04, 49.32, 16.35, 32.92, -10.0, 5.27, 1.76, 2.08, 0.25]],
	"molly": [Transform3D(Basis(
		Vector3(0.032737, 0.999380, 0.012927),
		Vector3(-0.128782, 0.017044, -0.991526),
		Vector3(-0.991132, 0.030795, 0.129260)), Vector3(-0.033431, -0.009546, -0.022909)), [
		30.55, 26.0, 42.66, 60.12, 29.09, 2.98, 65.15, 26.23, 4.45,
		54.95, 30.27, 16.4, 37.14, 34.76, 28.71, -9.74, 3.74, 0.11, 0.82, 2.84]],
}
# The left glove, in the space of what it holds, mirrored as everything of that arm is: thumb and finger on the pull ring turned
# flat, the palm under the canister's foot, the fist round the lighter with the thumb on its wheel and then down on its lever.
const LEFT := {
	"l_ring_flash": [Transform3D(Basis(
		Vector3(0.406810, 0.891004, 0.201537),
		Vector3(0.702878, -0.446214, 0.553945),
		Vector3(0.583496, -0.083694, -0.807792)), Vector3(0.087121, 0.078496, 0.012301)), [
		9.21, 0.52, 4.22, 43.95, 40.56, 5.61, 56.0, 62.0, 34.0,
		64.0, 72.0, 40.0, 68.0, 78.0, 44.0, 25.28, -5.22, 0.0, 0.0, 0.0]],
	"l_ring_smoke": [Transform3D(Basis(
		Vector3(0.210251, 0.929509, 0.302997),
		Vector3(0.746903, -0.352694, 0.563686),
		Vector3(0.630817, 0.107794, -0.768408)), Vector3(0.094681, 0.090839, 0.013176)), [
		13.23, -8.0, -8.0, 40.54, 42.79, 18.07, 56.0, 62.0, 34.0,
		64.0, 72.0, 40.0, 68.0, 78.0, 44.0, 18.85, -9.75, 0.0, 0.0, 0.0]],
	"l_brace": [Transform3D(Basis(
		Vector3(-0.097442, -0.982775, -0.157028),
		Vector3(0.387844, -0.182803, 0.903416),
		Vector3(-0.916560, 0.027128, 0.398976)), Vector3(0.016122, -0.067170, 0.005948)), [
		8.5, 7.39, 9.79, 14.42, 16.22, 8.52, 16.38, 16.57, 9.07,
		5.94, 12.0, 8.0, -5.22, 19.58, 9.65, -2.47, 1.68, 1.26, -1.25, -4.74]],
	"l_flint": [Transform3D(Basis(
		Vector3(-0.059548, -0.036676, -0.997551),
		Vector3(0.996034, -0.068368, -0.056943),
		Vector3(-0.066112, -0.996986, 0.040601)), Vector3(0.026391, -0.019779, -0.011054)), [
		-8.0, 7.13, 47.23, 48.3, 73.54, 39.6, 53.89, 82.56, 38.49,
		73.5, 77.85, 40.87, 70.0, 82.0, 46.0, 15.26, 1.72, 0.09, -4.39, 0.0]],
	"l_lit": [Transform3D(Basis(
		Vector3(-0.060355, -0.036843, -0.997497),
		Vector3(0.995910, -0.069530, -0.057691),
		Vector3(-0.067230, -0.996899, 0.040889)), Vector3(0.026474, -0.019768, -0.011107)), [
		-8.0, 7.73, 53.13, 48.0, 73.74, 39.63, 53.89, 82.57, 38.49,
		73.47, 77.87, 40.87, 70.0, 82.0, 46.0, 15.5, 1.7, 0.09, -3.86, 0.0]],
}
# The pin on the model (its axis is -x), and the hand on its ring as it takes up the slack, then with the pin out.
const PIN_AT := {"flash": Vector3(-0.009, 0.062, 0.0), "smoke": Vector3(-0.011, 0.0735, 0.0)}
const TUG := Vector3(-0.0022, 0.0, 0.0)
# ... and both arms against it, the instant before it comes: the flash's straight, the smoke's twisted about the pin
const STRAIN := {"flash": [Vector3(-0.0052, -0.0008, 0.0010), Vector3(4.0, 3.0, 2.0)], "smoke": [Vector3(-0.0045, 0.0, 0.0), Vector3(-34.0, 0.0, 0.0)]}
const PULL := Vector3(-0.085, -0.020, 0.045)
const PULL_TURN := Vector3(6.0, 18.0, 24.0)
const SPOON_OFF := Vector3(1.9, 1.2, 0.5)           # how the spoon leaves with the throw, metres a second in the eye's space
const PIN_OFF := Vector3(-2.5, 0.60, 0.25)
const LIGHTER_OFF := Vector3(-1.1, -0.5, 0.10)
# The lighter on its way up, closed in the fist: lower, tipped over, and the thumb still cocked above the wheel (its first joint, spread)
const FLICK := [Vector3(-0.022, -0.034, 0.010), Vector3(0.0, 0.0, 34.0)]
const FLICK_THUMB := {0: -24.0, 1: -8.0, 2: 10.0, 15: 34.0}

# The lighter beside the rag, in the bottle's space, its flame and the rag's tip.
const LIGHTER_AT := Transform3D(Basis(Vector3(0.500000, 0.500000, -0.707107), Vector3(0.500000, 0.500000, 0.707107), Vector3(0.707107, -0.707107, 0.000000)), Vector3(-0.042750, 0.089250, -0.003567))
const LIGHTER_FLAME := Vector3(0.0055, 0.036, 0.0)
const LIGHTER_SIZE := Vector2(0.016, 0.040)
const RAG_AT := Vector3(-0.007, 0.104, 0.002)
# The burning rag: tongues of flame one above the other, each [height of its foot, width, height, seed]; how far the draught of a
# move bends the topmost over (metres for every metre a second, and at most); how soon it stands up again (Hz, damping).
const TONGUES: Array = [[0.0, 0.050, 0.082, 0.37], [0.020, 0.046, 0.080, 0.81], [0.046, 0.034, 0.074, 0.13], [0.008, 0.028, 0.066, 0.58]]
const DRAUGHT := 0.030
const DRAUGHT_MOST := 0.072
const DRAUGHT_BACK := [2.6, 0.50]
const FLARE := 0.95                                     # when it catches it is so much larger, for a moment
const FLARE_SEC := 0.24
const FLAME_BRIGHT := 0.42                              # brighter than this the lens washes the orange out of it

const PRIME_CUT := 0.12                                 # a throw, a run or a wind-up takes the free hand off its work in this long
const PRIME_BACK := 0.20                                # and back to it when the run is over

# The fuel lies level whichever way the bottle is held, and slops about that: how quickly (Hz), how soon it is still, how much
# a jerk of the hand moves it, how steep it may stand against the glass.
const SLOSH := {"freq": 2.1, "damp": 0.17, "jerk": 0.80, "most": 0.46}
