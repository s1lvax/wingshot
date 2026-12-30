extends RefCounted
# Karambit, all wrist. The blade goes in circles that run into each other: a hook from the right, a rip up from
# below, a scythe down from the shoulder, and round again. The heavy one is a lunge with the shoulder behind it and a
# tear on the way back. It never lies quite still in the hand. (How a move is written: KnifeMoves.gd)

const CARRY := {"pos": Vector3.ZERO, "rot": Vector3.ZERO}
const WALK := {"x": [0.012, 0.2, 0.0, 0.0], "y": [0.0, 0.0, -0.0088, 1.0], "p": [1.0, 0.6, 1.8, 1.6], "t": [1.8, 0.3, 0.0, 0.0], "r": [4.0, 0.0, 0.0, 0.0]}
const RUN := {"x": [0.0108, 0.0, 0.0, 0.0], "y": [0.0, 0.0, -0.0175, 1.1], "p": [0.0, 0.0, 2.43, 1.7], "r": [3.51, 0.0, 0.0, 0.0]}

const OUT := Vector3(0.95, -0.15, 0.10)              # the elbow out to the side
const UP := Vector3(0.75, 0.65, 0.05)                # ... and up, over the hand
const UNDER := Vector3(0.05, -1.0, 0.15)             # ... and right below it

# The knife hand. at: the fist (metres in the eye's space); blade: which way the blade points; twist: degrees the fist
# is rolled about that line from where a straight wrist has it; pole: which way the elbow stands out; phi: the turn of
# the knife round the finger this is meant for (0 = out below the little finger, 180 = out past the thumb).
# Or f, b: along the fingers and the back of the hand. Or from, turn: the rest hold, moved (metres) and turned (p t r)
const FIST := {
	"a_back": {"at": Vector3(0.235, -0.085, -0.34), "blade": Vector3(0.62, 0.62, 0.48), "pole": OUT},
	"a_mid": {"at": Vector3(0.060, -0.085, -0.50), "blade": Vector3(0.72, 0.66, -0.20), "pole": OUT},
	"a_end": {"at": Vector3(-0.170, -0.105, -0.42), "blade": Vector3(-0.25, 0.92, -0.30), "pole": UP},
	"a_over": {"at": Vector3(-0.215, -0.130, -0.40), "blade": Vector3(-0.62, 0.72, -0.10), "pole": UP},
	"a_float": {"at": Vector3(-0.190, -0.150, -0.40), "blade": Vector3(-0.45, 0.85, 0.0), "pole": UP},
	"b_back": {"at": Vector3(-0.070, -0.270, -0.36), "blade": Vector3(0.80, -0.55, -0.25)},
	"b_mid": {"at": Vector3(0.060, -0.100, -0.50), "blade": Vector3(0.95, 0.15, -0.25)},
	"b_end": {"at": Vector3(0.165, 0.030, -0.45), "blade": Vector3(0.45, 0.88, -0.10), "pole": OUT},
	"b_over": {"at": Vector3(0.205, 0.035, -0.40), "blade": Vector3(-0.05, 0.98, 0.12), "pole": OUT},
	"b_float": {"at": Vector3(0.205, 0.000, -0.39), "blade": Vector3(0.05, 0.98, 0.12), "pole": OUT},
	"c_back": {"at": Vector3(0.235, 0.050, -0.32), "blade": Vector3(0.35, 0.70, 0.62), "pole": OUT},
	"c_mid": {"at": Vector3(0.080, 0.030, -0.46), "blade": Vector3(0.25, 0.85, -0.46), "pole": UP},
	"c_end": {"at": Vector3(-0.100, -0.150, -0.44), "blade": Vector3(-0.55, 0.80, -0.20), "pole": UP},
	"c_over": {"at": Vector3(-0.135, -0.170, -0.41), "blade": Vector3(-0.80, 0.55, 0.10), "pole": UP},
	"h_back": {"at": Vector3(0.235, -0.085, -0.31), "blade": Vector3(0.62, 0.66, 0.42), "pole": Vector3(0.5, -0.6, 0.6)},
	"h_hit": {"at": Vector3(0.020, -0.060, -0.60), "blade": Vector3(0.80, 0.55, -0.25), "pole": OUT},
	"h_deep": {"at": Vector3(-0.020, -0.040, -0.62), "blade": Vector3(0.55, 0.80, -0.20), "pole": OUT},
	"h_tear": {"at": Vector3(0.180, 0.030, -0.39), "blade": Vector3(-0.05, 0.98, 0.20), "pole": OUT},
	"h_over": {"at": Vector3(0.215, 0.015, -0.36), "blade": Vector3(0.10, 0.97, 0.20), "pole": OUT},
	# in a slide (and over a ledge), the guard up; in the air; the wall on the left, and on the right
	"slide": {"at": Vector3(0.150, -0.090, -0.38), "blade": Vector3(0.72, 0.66, -0.20), "pole": OUT},
	"air": {"from": Vector3(0.030, 0.045, 0.010), "turn": Vector3(12.0, -8.0, -12.0)},
	"wall_l": {"from": Vector3(0.030, 0.020, 0.0), "turn": Vector3(6.0, 0.0, -10.0)},
	"wall_r": {"at": Vector3(0.225, -0.120, -0.42), "blade": Vector3(0.45, 0.60, -0.66), "pole": OUT},
	# cutting the wires of the bomb, in the forward grip: waiting, drawn back, and drawn through
	"off": {"at": Vector3(0.175, -0.165, -0.42), "blade": Vector3(-0.80, 0.58, 0.10), "phi": 180.0, "pole": UNDER},
	"saw": {"at": Vector3(0.064, -0.170, -0.44), "blade": Vector3(-0.95, 0.24, -0.18), "phi": 180.0, "pole": UNDER},
	"cut": {"at": Vector3(0.104, -0.185, -0.43), "blade": Vector3(-0.95, 0.18, -0.18), "phi": 180.0, "pole": UNDER},
	"low": {"at": Vector3(0.170, -0.400, -0.26), "blade": Vector3(0.85, -0.30, -0.40)},
	"lift": {"from": Vector3(-0.012, 0.030, 0.010), "turn": Vector3(10.0, 6.0, -8.0)},
	"flick": {"from": Vector3(-0.030, 0.045, 0.020), "turn": Vector3(16.0, 10.0, -16.0)},
	"glint": {"from": Vector3(-0.030, 0.050, 0.030), "turn": Vector3(4.0, 14.0, 26.0)},
	"glint_2": {"from": Vector3(-0.036, 0.056, 0.036), "turn": Vector3(10.0, -6.0, 34.0)},
	"run": {"at": Vector3(0.175, -0.205, -0.36), "blade": Vector3(0.80, -0.45, -0.35),
		"swing": {"x": [-0.030, 0.0, 0.0, 0.0], "y": [0.075, 0.2, -0.010, 0.0], "z": [-0.110, 0.0, 0.0, 0.0], "p": [22.0, 0.2, 0.0, 0.0], "r": [6.0, 0.0, 0.0, 0.0]}},
	"show": {"at": Vector3(0.080, -0.110, -0.36), "blade": Vector3(-0.93, 0.36, 0.0), "phi": 180.0, "pole": UNDER},
	"show_b": {"at": Vector3(0.080, -0.120, -0.37), "blade": Vector3(-0.55, 0.55, 0.62), "phi": 180.0, "pole": UNDER},
	"show_c": {"at": Vector3(0.070, -0.110, -0.36), "blade": Vector3(-0.80, 0.50, 0.30), "phi": 180.0, "twist": -30.0, "pole": UNDER},
	# the index finger pointing up, the knife to go round on it; the wrist cocked to throw it; and under it again
	"up": {"at": Vector3(0.050, -0.130, -0.42), "f": Vector3(-0.12, 0.90, -0.42), "b": Vector3(0.15, 0.42, 0.90), "pole": UNDER},
	"dip": {"at": Vector3(0.050, -0.175, -0.41), "f": Vector3(-0.12, 0.80, -0.58), "b": Vector3(0.15, 0.56, 0.80), "pole": UNDER},
	"cast": {"at": Vector3(0.045, -0.105, -0.42), "f": Vector3(-0.06, 1.00, -0.18), "b": Vector3(0.15, 0.18, 0.98), "pole": UNDER},
	"wait": {"at": Vector3(0.045, -0.140, -0.42), "f": Vector3(-0.06, 0.99, -0.14), "b": Vector3(0.15, 0.14, 0.98), "pole": UNDER},
	"catch": {"at": Vector3(0.042, -0.110, -0.42), "f": Vector3(-0.06, 1.00, -0.20), "b": Vector3(0.15, 0.20, 0.98), "pole": UNDER},
	"give": {"at": Vector3(0.050, -0.180, -0.41), "f": Vector3(-0.12, 0.84, -0.52), "b": Vector3(0.15, 0.50, 0.84), "pole": UNDER},
}

# The empty hand, left. at: as above; f: along the fingers; b: the back of the hand; curl: 20 angles (HandRig).
# on: the index fingertip on a point of the knife (its own space), held as in that pose of the other hand
const SLACK := [6, 12, 12, 24, 30, 16, 28, 34, 18, 32, 38, 20, 36, 40, 22]
const PALM := [-6, 4, 6, 6, 12, 8, 6, 14, 8, 8, 16, 10, 12, 20, 12, 30, 6, 0, 3, 8]
const CLENCH := [28, 34, 38, 66, 78, 44, 70, 82, 46, 72, 84, 48, 74, 84, 48, 34]
const POINT := [4, 14, 16, 22, 14, 8, 62, 68, 30, 62, 68, 37, 61, 70, 40, 17]
const FREE := {
	# dipped out of the way of a knife that goes round
	"aside": {"from": Vector3(-0.050, -0.105, 0.035), "turn": Vector3(-6.0, 6.0, 10.0)},
	# round the blade to its back; on it, from the guard to the point (the glove lies on it, the other fingers clear); and off it again
	"round": {"at": Vector3(-0.134, -0.142, -0.316), "f": Vector3(0.38, 0.29, -0.88), "b": Vector3(-0.56, 0.67, 0.49), "curl": POINT},
	"near": {"on": ["show", Vector3(-0.031, 0.022, -0.080)], "f": Vector3(0.66, 0.31, -0.68), "b": Vector3(-0.03, 0.93, -0.38), "curl": POINT},
	"touch": {"on": ["show", Vector3(0.0, 0.0250, -0.062)], "f": Vector3(0.73, 0.23, -0.64), "b": Vector3(-0.12, 0.99, -0.12), "curl": [8, 13, 17, 52, 14, 16, 66, 82, 34, 67, 80, 40, 61, 76, 48, 16]},
	"touch_1": {"on": ["show", Vector3(0.0, 0.0219, -0.077)], "f": Vector3(0.73, 0.24, -0.64), "b": Vector3(-0.12, 0.985, -0.125), "curl": [6, 12, 18, 40, 18, 12, 70, 74, 32, 65, 72, 38, 61, 72, 44, 16]},
	"touch_2": {"on": ["show", Vector3(0.0, 0.0166, -0.092)], "f": Vector3(0.73, 0.25, -0.64), "b": Vector3(-0.12, 0.98, -0.13), "curl": [4, 11, 18, 27, 21, 8, 74, 66, 31, 63, 65, 36, 61, 68, 39, 17]},
	"touch_3": {"on": ["show", Vector3(0.0, 0.0070, -0.110)], "f": Vector3(0.71, 0.27, -0.65), "b": Vector3(-0.12, 0.98, -0.12), "curl": [6, 15, 17, 21, 16, 5, 58, 57, 31, 60, 63, 36, 61, 69, 39, 17]},
	"point": {"on": ["show", Vector3(0.0, -0.0078, -0.125)], "f": Vector3(0.70, 0.28, -0.66), "b": Vector3(-0.11, 0.99, -0.11), "curl": [8, 18, 15, 17, 12, 3, 48, 55, 33, 59, 64, 37, 61, 71, 39, 17]},
	"lifted": {"on": ["show", Vector3(-0.012, -0.011, -0.169)], "f": Vector3(0.28, 0.83, -0.47), "b": Vector3(-0.42, 0.89, -0.16), "curl": POINT},
	"off": {"at": Vector3(-0.210, -0.160, -0.35), "f": Vector3(0.40, 0.62, -0.68), "b": Vector3(-0.60, 0.70, 0.38), "curl": PALM},
	"guard": {"at": Vector3(-0.115, -0.125, -0.43), "f": Vector3(0.35, 0.80, -0.48), "b": Vector3(-0.50, 0.55, 0.67), "curl": PALM},
	"tuck": {"at": Vector3(-0.200, -0.280, -0.30), "f": Vector3(0.45, 0.35, -0.82), "b": Vector3(-0.62, 0.76, 0.0), "curl": CLENCH},
	"flung": {"at": Vector3(-0.330, -0.200, -0.30), "f": Vector3(-0.35, 0.25, -0.90), "b": Vector3(-0.35, 0.90, 0.25), "curl": PALM},
	"slide": {"at": Vector3(-0.300, -0.200, -0.40), "f": Vector3(-0.55, 0.20, -0.81), "b": Vector3(-0.10, 0.96, 0.24), "curl": PALM},
	"air": {"from": Vector3(-0.045, 0.045, 0.020), "turn": Vector3(12.0, 8.0, 14.0)},
	"wall_l": {"at": Vector3(-0.350, -0.075, -0.50), "f": Vector3(-0.10, 0.72, -0.70), "b": Vector3(0.93, 0.22, 0.28), "curl": PALM,
		"swing": {"x": [0.016, 1.57, 0.0, 0.0], "z": [0.055, 0.0, 0.0, 0.0], "y": [0.012, 1.57, 0.0, 0.0], "p": [8.0, 0.0, 0.0, 0.0]}},
	"ledge": {"at": Vector3(-0.115, -0.190, -0.48), "f": Vector3(0.30, 0.10, -0.95), "b": Vector3(-0.12, 0.98, 0.10), "curl": PALM},
	"press": {"at": Vector3(-0.170, -0.420, -0.30), "f": Vector3(0.30, 0.25, -0.92), "b": Vector3(-0.12, 0.96, 0.24), "curl": PALM},
	"low": {"at": Vector3(-0.190, -0.420, -0.28), "f": Vector3(0.40, 0.10, -0.90), "b": Vector3(-0.60, 0.80, 0.0), "curl": SLACK},
	"run": {"at": Vector3(-0.175, -0.215, -0.36), "f": Vector3(0.30, 0.45, -0.84), "b": Vector3(-0.90, 0.38, -0.12), "curl": CLENCH,
		"swing": {"x": [-0.030, 0.0, 0.0, 0.0], "y": [-0.070, 0.2, -0.010, 0.0], "z": [0.110, 0.0, 0.0, 0.0], "p": [-22.0, 0.2, 0.0, 0.0], "r": [6.0, 0.0, 0.0, 0.0]}},
}

const CLIPS := {
	# out of the sheath spinning on the finger, one turn and a half, caught in the fist
	"draw": {"dur": 0.50, "stop": 0.243, "mix": 0.0,
		"R": [[0.0, "low"], [0.12, "flick", 1], [0.24, "lift", 1], [0.42, "rest"]],
		"L": [[0.0, "low"], [0.36, "rest"]],
		"phi": [[0.0, 720.0, 1], [0.13, 190.0, 1], [0.180, 95.0, 1], [0.243, 0.0]],
		"idx": [[0.0, 1.0], [0.243, 1.0], [0.318, 0.0]],
		"open": [[0.0, 0.0], [0.115, 0.0], [0.165, 1.0], [0.303, 1.0], [0.372, 0.0]]},
	"away": {"dur": 0.07, "mix": 0.0, "R": [[0.0, "rest"], [0.07, "low", 1]], "L": [[0.0, "rest"], [0.07, "low", 1]]},

	# hooked in from the right, the blade standing up out of the fist
	"light_a": {"dur": 0.78, "hit": 0.105, "next": 0.36, "mix": 0.06, "kick": Vector3(-0.6, 2.4, 0.6),
		"R": [[0.0, "a_back"], [0.05, "a_back"], [0.10, "a_mid", 1], [0.15, "a_end", 1], [0.21, "a_over"], [0.36, "a_float"], [0.78, "rest"]],
		"L": [[0.0, "guard"], [0.06, "guard"], [0.20, "tuck"], [0.40, "tuck"], [0.78, "rest"]],
		"eye": {"t": [[0.0, 0.0], [0.05, -0.5], [0.15, 1.1], [0.45, 0.0]], "r": [[0.0, 0.0], [0.05, -0.4], [0.16, 1.0], [0.45, 0.0]]}},
	# and up again from below
	"light_b": {"dur": 0.80, "hit": 0.125, "next": 0.38, "mix": 0.07, "kick": Vector3(2.4, -0.8, -0.8),
		"R": [[0.0, "b_back"], [0.07, "b_back"], [0.12, "b_mid", 1], [0.17, "b_end", 1], [0.23, "b_over"], [0.37, "b_float"], [0.80, "rest"]],
		"L": [[0.0, "tuck"], [0.08, "tuck"], [0.20, "flung"], [0.40, "flung"], [0.80, "rest"]],
		"eye": {"p": [[0.0, 0.0], [0.06, -0.6], [0.18, 1.2], [0.48, 0.0]], "r": [[0.0, 0.0], [0.07, 0.4], [0.19, -0.9], [0.48, 0.0]]}},
	# down over the top
	"light_c": {"dur": 0.72, "hit": 0.115, "next": 0.36, "mix": 0.06, "kick": Vector3(-2.8, 1.4, 0.4),
		"R": [[0.0, "c_back"], [0.06, "c_back"], [0.11, "c_mid", 1], [0.16, "c_end", 1], [0.22, "c_over"], [0.32, "c_over"], [0.72, "rest"]],
		"L": [[0.0, "guard"], [0.07, "guard"], [0.18, "tuck"], [0.34, "tuck"], [0.72, "rest"]],
		"eye": {"p": [[0.0, 0.0], [0.05, 0.5], [0.17, -1.4], [0.46, 0.0]], "r": [[0.0, 0.0], [0.06, -0.5], [0.18, 1.2], [0.46, 0.0]]}},
	# the shoulder goes back, the whole arm goes in, and the blade is torn out again
	"heavy": {"dur": 1.22, "hit": 0.355, "next": 0.95, "mix": 0.09, "kick": Vector3(-3.4, 0.8, 0.0),
		"R": [[0.0, "rest"], [0.24, "h_back"], [0.28, "h_back"], [0.355, "h_hit", 1], [0.41, "h_deep"], [0.53, "h_tear", 1], [0.61, "h_over"], [0.76, "h_over"], [1.22, "rest"]],
		"L": [[0.0, "rest"], [0.22, "guard"], [0.29, "guard"], [0.40, "tuck"], [0.56, "flung"], [0.70, "flung"], [1.18, "rest"]],
		"phi": [[0.0, 0.0], [0.61, 0.0], [0.74, 118.0], [0.80, 100.0, 1], [0.90, -170.0, 1], [0.96, -262.0, 1], [1.04, -360.0]],
		"idx": [[0.0, 0.0], [0.56, 0.0], [0.67, 1.0], [1.04, 1.0], [1.12, 0.0]],
		"open": [[0.0, 0.0], [0.53, 0.0], [0.60, 1.0], [0.70, 1.0], [0.80, 0.0], [0.88, 0.0], [0.965, 1.0], [1.10, 1.0], [1.18, 0.0]],
		"stops": [1.04],
		"eye": {"p": [[0.0, 0.0], [0.24, 0.8], [0.40, -2.2], [0.58, 1.0], [0.90, 0.0]], "t": [[0.0, 0.0], [0.24, -1.0], [0.40, 0.8], [0.90, 0.0]], "r": [[0.0, 0.0], [0.24, -1.4], [0.42, 1.6], [0.60, -1.0], [0.95, 0.0]]}},
	# over a ledge on both fists
	"mantle": {"dur": 0.50, "mix": 0.07,
		"R": [[0.0, "rest"], [0.12, "slide"], [0.27, "wall_l", 1], [0.50, "rest"]],
		"L": [[0.0, "rest"], [0.075, "ledge"], [0.20, "press", 1], [0.26, "press"], [0.50, "rest"]],
		"eye": {"p": [[0.0, 0.0], [0.09, -1.6], [0.26, 1.0], [0.46, 0.0]], "r": [[0.0, 0.0], [0.12, 1.4], [0.40, 0.0]]},
		"do": [[0.07, "snd", "cloth", -15.0, 1.25]]},
	# flicked over into the forward grip and held flat to the eye; a fingertip goes along its back to the point; then
	# the fist turns and the light runs down the blade; rolled home
	"inspect_a": {"dur": 3.35, "stops": [0.62, 2.97], "mix": 0.10,
		"R": [[0.0, "rest"], [0.30, "flick"], [0.80, "show"], [1.50, "show"], [1.95, "show_b"], [2.42, "show_c"], [2.80, "lift"], [3.35, "rest"]],
		"L": [[0.0, "rest"], [0.21, "aside"], [0.54, "aside"], [0.70, "round", 1], [0.84, "near", 1], [0.96, "touch"], [1.08, "touch_1", 1], [1.18, "touch_2", 1], [1.31, "touch_3", 1], [1.44, "point"], [1.56, "lifted", 1], [1.82, "off"], [2.80, "off"], [3.20, "rest"]],
		"phi": [[0.0, 0.0], [0.17, 0.0], [0.31, 118.0], [0.38, 100.0, 1], [0.62, -180.0], [2.50, -180.0], [2.66, -530.0, 1], [2.78, -620.0, 1], [2.97, -720.0]],
		"idx": [[0.0, 0.0], [0.11, 0.0], [0.23, 1.0], [0.60, 1.0], [0.74, 0.0], [2.40, 0.0], [2.52, 1.0], [2.97, 1.0], [3.07, 0.0]],
		"open": [[0.0, 0.0], [0.08, 0.0], [0.15, 1.0], [0.26, 1.0], [0.36, 0.0], [2.66, 0.0], [2.77, 1.0], [3.05, 1.0], [3.16, 0.0]],
		"do": [[0.10, "snd", "cloth", -20.0, 1.2], [0.60, "snd", "swap_rifle", -22.0, 1.5, 0.30, 0.48], [2.95, "snd", "swap_rifle", -21.0, 1.4, 0.30, 0.48]],
		"eye": {"p": [[0.0, 0.0], [0.8, -0.8], [2.4, -0.6], [3.2, 0.0]], "t": [[0.0, 0.0], [0.8, -0.6], [1.5, 0.5], [2.4, 0.0], [3.2, 0.0]]}},
	# round and round on a pointing finger, thrown up off it, caught on it, and shut in the fist
	"inspect_b": {"dur": 3.20, "stops": [2.40], "toss": [1.42, 1.80, 0.145], "mix": 0.10,
		"R": [[0.0, "rest"], [0.34, "up"], [1.16, "up"], [1.30, "dip"], [1.42, "cast"], [1.60, "wait"], [1.78, "catch"], [1.94, "give"], [2.20, "lift"], [2.55, "glint"], [2.76, "glint_2"], [3.20, "rest"]],
		"L": [[0.0, "rest"], [0.50, "low"], [2.30, "low"], [3.00, "rest"]],
		"phi": [[0.0, 0.0], [0.15, 0.0], [0.29, 118.0], [0.36, 100.0, 1], [0.60, -260.0, 1], [1.42, -1500.0, 1], [1.80, -2080.0, 1], [2.12, -2510.0, 1], [2.24, -2680.0, 1], [2.40, -2880.0]],
		"idx": [[0.0, 0.0], [0.09, 0.0], [0.21, 1.0], [1.20, 1.0], [1.40, 2.0], [1.82, 2.0], [2.02, 1.0], [2.40, 1.0], [2.50, 0.0]],
		"open": [[0.0, 0.0], [0.06, 0.0], [0.13, 1.0], [0.24, 1.0], [0.34, 0.0], [2.205, 0.0], [2.305, 1.0], [2.48, 1.0], [2.58, 0.0]],
		"do": [[0.10, "snd", "cloth", -20.0, 1.2], [1.80, "snd", "swap_rifle", -22.0, 1.6, 0.30, 0.48], [2.38, "snd", "swap_rifle", -21.0, 1.4, 0.30, 0.48]],
		"eye": {"p": [[0.0, 0.0], [1.32, -0.6], [1.60, 1.4], [1.95, -0.9], [2.6, 0.0]]}},
	# standing about: once round the finger
	"idle_a": {"dur": 1.15, "stops": [0.76], "mix": 0.08,
		"R": [[0.0, "rest"], [0.24, "flick"], [0.62, "lift"], [1.15, "rest"]],
		"L": [[0.0, "rest"], [0.20, "aside"], [0.64, "aside"], [1.10, "rest"]],
		"phi": [[0.0, 0.0], [0.13, 0.0], [0.27, 118.0], [0.34, 100.0, 1], [0.52, -170.0, 1], [0.62, -262.0, 1], [0.76, -360.0]],
		"idx": [[0.0, 0.0], [0.07, 0.0], [0.19, 1.0], [0.76, 1.0], [0.86, 0.0]],
		"open": [[0.0, 0.0], [0.04, 0.0], [0.11, 1.0], [0.22, 1.0], [0.32, 0.0], [0.51, 0.0], [0.615, 1.0], [0.84, 1.0], [0.95, 0.0]],
		"do": [[0.74, "snd", "swap_rifle", -24.0, 1.5, 0.30, 0.48]]},
	# or the fist turned up, the light along the blade, the fingers taking a new hold one after the other
	"idle_b": {"dur": 2.20, "mix": 0.10,
		"R": [[0.0, "rest"], [0.50, "glint"], [1.30, "glint_2"], [2.20, "rest"]],
		"ripple": [[0.0, 0.0], [0.70, 0.0], [1.40, 1.0], [2.20, 1.0]]},
}
