extends RefCounted
# What the body does to whatever the hands hold, whichever weapon it is: jumping and landing, a slide, a run along a wall,
# a ledge, the thrusters, a throw, the work at the bomb. (Keys, letters and poses: ViewClip.gd, Grip.gd.)

# What has just happened. Each is a short curve from nothing to nothing on top of all the rest; a heavy weapon shows more,
# and so does a harder landing, a faster slide, a stronger jump (ViewmodelRig says how hard). "eye" is how much of it is
# left with the sights at the eye (0.3 where it does not say), "calm" how much under Reduce Motion (nothing).
const JOLTS := {
	# the legs push off and the weapon stays behind; where the climb ends it floats up
	"jump": {"calm": 0.4, "y": [[0.0, 0.0], [0.07, -0.036], [0.28, 0.027], [0.66, 0.0]], "z": [[0.0, 0.0], [0.08, 0.018], [0.36, 0.0]],
		"p": [[0.0, 0.0], [0.08, -6.5], [0.30, 6.0], [0.70, 0.0]], "t": [[0.0, 0.0], [0.12, 1.5], [0.40, -1.5], [0.72, 0.0]], "r": [[0.0, 0.0], [0.10, 3.5], [0.34, -5.5], [0.74, 0.0]]},
	# the feet stop, the weapon does not: down, up past where it was, and still
	"land": {"calm": 0.45, "y": [[0.0, 0.0], [0.065, -0.050], [0.20, 0.012], [0.34, -0.003], [0.46, 0.0]], "z": [[0.0, 0.0], [0.07, 0.020], [0.26, 0.0]],
		"p": [[0.0, 0.0], [0.05, -7.5], [0.18, 4.0], [0.34, -0.8], [0.46, 0.0]], "r": [[0.0, 0.0], [0.08, -4.5], [0.24, 2.4], [0.46, 0.0]]},
	# and from high up the knees go with it: it is driven down on top of that, stays there as they take the weight, and is lifted out of it
	"thud": {"calm": 0.45, "x": [[0.0, 0.0], [0.10, 0.010], [0.34, -0.004], [0.62, 0.0]], "y": [[0.0, 0.0], [0.10, -0.034], [0.23, -0.026], [0.46, 0.006], [0.70, 0.0]], "z": [[0.0, 0.0], [0.10, 0.026], [0.28, 0.012], [0.58, 0.0]],
		"p": [[0.0, 0.0], [0.09, -6.0], [0.24, -2.5], [0.46, 2.0], [0.70, 0.0]], "t": [[0.0, 0.0], [0.12, 2.0], [0.44, 0.0]], "r": [[0.0, 0.0], [0.11, 7.0], [0.32, 1.5], [0.50, -1.5], [0.72, 0.0]]},
	# into a run: it drops with the first step, is swept across and falls into the stride; out of it: the feet brake, it
	# swings on, up past the hip, and is caught
	"dash": {"calm": 0.35, "x": [[0.0, 0.0], [0.11, 0.016], [0.30, -0.006], [0.46, 0.0]], "y": [[0.0, 0.0], [0.10, -0.032], [0.27, 0.012], [0.48, 0.0]], "z": [[0.0, 0.0], [0.10, 0.022], [0.30, -0.006], [0.46, 0.0]],
		"p": [[0.0, 0.0], [0.09, -6.0], [0.27, 3.5], [0.50, 0.0]], "t": [[0.0, 0.0], [0.13, -4.0], [0.32, 1.5], [0.50, 0.0]], "r": [[0.0, 0.0], [0.12, 7.0], [0.32, -3.0], [0.52, 0.0]]},
	"halt": {"calm": 0.35, "x": [[0.0, 0.0], [0.13, -0.010], [0.34, 0.0]], "y": [[0.0, 0.0], [0.12, 0.018], [0.27, -0.012], [0.40, 0.003], [0.52, 0.0]], "z": [[0.0, 0.0], [0.10, -0.026], [0.28, 0.008], [0.46, 0.0]],
		"p": [[0.0, 0.0], [0.11, 3.5], [0.26, -4.0], [0.40, 0.9], [0.54, 0.0]], "r": [[0.0, 0.0], [0.12, -6.0], [0.29, 3.0], [0.50, 0.0]]},
	# down on the hip: thrown out to the side, canted hard and caught low; and whipped up out of it again, past where it was
	"slide": {"calm": 0.45, "x": [[0.0, 0.0], [0.09, 0.022], [0.27, -0.007], [0.42, 0.0]], "y": [[0.0, 0.0], [0.08, -0.064], [0.20, 0.016], [0.32, -0.003], [0.42, 0.0]], "z": [[0.0, 0.0], [0.09, -0.042], [0.29, 0.009], [0.44, 0.0]],
		"p": [[0.0, 0.0], [0.08, -9.2], [0.21, 6.2], [0.42, 0.0]], "t": [[0.0, 0.0], [0.10, -6.8], [0.27, 3.0], [0.44, 0.0]], "r": [[0.0, 0.0], [0.10, 12.0], [0.25, -4.8], [0.44, 0.0]]},
	"rise": {"calm": 0.45, "x": [[0.0, 0.0], [0.09, -0.014], [0.28, 0.003], [0.42, 0.0]], "y": [[0.0, 0.0], [0.08, -0.034], [0.21, 0.021], [0.34, -0.003], [0.44, 0.0]], "z": [[0.0, 0.0], [0.09, 0.022], [0.28, 0.0]],
		"p": [[0.0, 0.0], [0.09, -7.5], [0.23, 5.5], [0.36, -0.8], [0.46, 0.0]], "t": [[0.0, 0.0], [0.10, 5.5], [0.28, -2.0], [0.46, 0.0]], "r": [[0.0, 0.0], [0.13, -9.0], [0.28, 3.8], [0.46, 0.0]]},
	# the first foot on the wall: slammed away from it and rolled over, past the bank it will run at; and pushing off it, a leg's
	# whole strength: it is left behind, then flung round after the body (as written: the wall on the right)
	"wall": {"calm": 0.45, "x": [[0.0, 0.0], [0.07, 0.040], [0.24, -0.007], [0.40, 0.0]], "y": [[0.0, 0.0], [0.07, -0.034], [0.21, 0.013], [0.40, 0.0]], "z": [[0.0, 0.0], [0.07, 0.016], [0.26, 0.0]],
		"p": [[0.0, 0.0], [0.07, -6.0], [0.21, 2.8], [0.40, 0.0]], "t": [[0.0, 0.0], [0.09, -5.0], [0.28, 1.2], [0.42, 0.0]], "r": [[0.0, 0.0], [0.09, -13.5], [0.26, 4.0], [0.46, 0.0]]},
	"off": {"calm": 0.45, "x": [[0.0, 0.0], [0.08, 0.046], [0.31, -0.011], [0.56, 0.0]], "y": [[0.0, 0.0], [0.07, -0.034], [0.27, 0.024], [0.58, 0.0]], "z": [[0.0, 0.0], [0.07, 0.024], [0.28, -0.004], [0.46, 0.0]],
		"p": [[0.0, 0.0], [0.07, -7.5], [0.25, 7.0], [0.58, 0.0]], "t": [[0.0, 0.0], [0.10, -8.0], [0.33, 3.5], [0.60, 0.0]], "r": [[0.0, 0.0], [0.10, -14.5], [0.33, 6.0], [0.62, 0.0]]},
	# the thrusters light: the weapon settles by a centimetre, is drawn in and rolls into the shoulder, and the arms of the suit
	# take it up like a damper. They go out: its weight comes back, it sinks, and is lifted to where it was. (In between it
	# floats: _burn in the rig)
	"boost": {"eye": 0.05, "calm": 0.4, "y": [[0.0, 0.0], [0.06, -0.0112], [0.20, 0.0016], [0.33, 0.0]], "z": [[0.0, 0.0], [0.08, 0.017], [0.22, -0.002], [0.34, 0.0]],
		"p": [[0.0, 0.0], [0.06, -1.1], [0.19, 0.25], [0.32, 0.0]], "r": [[0.0, 0.0], [0.10, 3.5], [0.26, -0.3], [0.38, 0.0]]},
	"boost_off": {"eye": 0.05, "calm": 0.4, "y": [[0.0, 0.0], [0.075, -0.0085], [0.20, 0.0020], [0.33, 0.0]], "z": [[0.0, 0.0], [0.08, -0.006], [0.28, 0.0]],
		"p": [[0.0, 0.0], [0.07, -0.9], [0.19, 0.25], [0.32, 0.0]], "r": [[0.0, 0.0], [0.08, -1.4], [0.22, 0.3], [0.34, 0.0]]},
	# over a ledge with the hands full: the body goes up and the weapon is left hanging in the arms
	"ledge": {"calm": 0.45, "y": [[0.0, 0.0], [0.05, -0.046], [0.20, 0.014], [0.42, 0.0]], "z": [[0.0, 0.0], [0.05, 0.032], [0.28, 0.0]],
		"p": [[0.0, 0.0], [0.05, -9.0], [0.18, 5.0], [0.44, 0.0]], "r": [[0.0, 0.0], [0.06, 4.0], [0.22, -2.0], [0.40, 0.0]]},
}

# Which way the feet go, at a full walk to the right (side), straight ahead (ahead) and crouched (low). Metres and degrees:
# first as long as it lasts (the weapon is laid into the strafe, tucked in and canted in a crouch), then what it does in the
# moment the speed is still building up (it trails behind the shoulders; when the feet stop it runs on, and is caught).
const LEAN := {
	"side": [Vector3(-0.005, -0.004, 0.0), Vector3(0.0, 1.4, -5.0), Vector3(-0.024, -0.004, 0.0), Vector3(0.0, 4.0, 2.5)],
	"ahead": [Vector3(0.0, -0.003, 0.006), Vector3(-0.9, 0.0, 0.0), Vector3(0.0, -0.008, 0.022), Vector3(2.6, 0.0, -1.0)],
	"low": [Vector3(-0.016, -0.006, 0.024), Vector3(2.0, 3.0, -9.0), Vector3(0.0, 0.010, 0.006), Vector3(2.0, 0.0, 2.0)],
}

# How it is carried meanwhile. L: where the free hand is, of a weapon that one hand can hold (WALL_LIGHT, SLIDE_LIGHT)
const STANCE := {
	"air": {"pos": Vector3(0.0, 0.012, 0.015), "rot": Vector3(5.0, 2.0, -3.0)},
	"slide": {"pos": Vector3(0.028, -0.038, 0.030), "rot": Vector3(9.0, 10.0, 28.0), "L": "l_ground"},
	"wall_l": {"pos": Vector3(0.032, -0.014, 0.020), "rot": Vector3(5.0, -7.0, 22.0), "L": "l_wall"},
	"wall_r": {"pos": Vector3(-0.036, -0.018, 0.024), "rot": Vector3(5.0, 9.0, -26.0)},
}
const WALL_LIGHT: Array[String] = ["shrike", "estalo", "fagulha", "merlin", "kestrel"]
const SLIDE_LIGHT: Array[String] = ["shrike", "estalo", "fagulha"]
# feet along a wall: short hard steps, each a pull away from it
const WALL := {"x": [0.0105, 0.0, 0.005, 0.4], "y": [0.0, 0.0, -0.019, 1.1], "z": [0.011, 1.57, 0.005, 0.0], "p": [0.9, 0.6, 3.4, 1.6], "t": [2.4, 0.2, 0.0, 0.0], "r": [4.0, 0.0, 1.5, 0.9]}
# In the air it trails after the body, which goes where it is steered: for the way it flies, over 9 m/s (right, ahead). The
# thrusters carry it, so it is looser then. Metres and degrees
const DRIFT := {"right": [Vector3(-0.020, 0.0, 0.0), Vector3(0.0, 2.2, 5.0)], "ahead": [Vector3(0.0, -0.004, 0.016), Vector3(1.4, 0.0, 0.0)]}

# the bomb as the hands have it: metres and degrees in the eye's space, tipped up to be read
const BOMB := {"scene": "res://assets/models/props/bomb.glb", "scale": 0.45, "at": Vector3(0.0, -0.318, -0.62), "rot": Vector3(40.0, 0.0, 0.0),
	# taken apart it is turned round, and only the end of it that is open is in the picture: the wires, the middle of them there
	"block": Vector3(0.0, -0.162, -0.475), "open_rot": Vector3(-40.0, 180.0, 0.0)}
const KEY_SEC := 0.32                                # between two keys, as AudioManager plays them
const KEYS: Array[Vector2] = [Vector2(-0.020, 0.0), Vector2(0.010, 0.022), Vector2(-0.006, -0.018), Vector2(0.020, 0.004), Vector2(-0.018, 0.022), Vector2(0.006, 0.0), Vector2(0.018, -0.018)]      # (metres across and down the pad)

const FLAT := [-14, 4, 6, 2, 8, 6, 2, 8, 6, 4, 10, 8, 8, 14, 10, 34, 8, 2, -4, -10]
const FIST := [26, 30, 34, 58, 70, 40, 64, 76, 44, 68, 78, 46, 70, 80, 46, 34]
const POKE := [18, 24, 26, 26, 24, 12, 58, 70, 40, 66, 76, 44, 70, 80, 46, 20]
const NIP := [24, 26, 30, 44, 50, 26, 56, 62, 34, 64, 72, 40, 68, 78, 44, 26]
const LIMP := [6, 12, 12, 20, 26, 14, 24, 30, 16, 28, 34, 18, 32, 38, 20, 20]
const REACH := [10, 14, 16, 26, 30, 14, 40, 46, 26, 54, 60, 34, 60, 68, 38, 34]
const POSES := {
	"l_wall": {"cam": true, "at": Vector3(-0.355, -0.075, -0.50), "f": Vector3(-0.10, 0.72, -0.70), "b": Vector3(0.93, 0.22, 0.28), "curl": FLAT,
		"swing": {"x": [0.016, 1.57, 0.0, 0.0], "z": [0.055, 0.0, 0.0, 0.0], "y": [0.012, 1.57, 0.0, 0.0], "p": [8.0, 0.0, 0.0, 0.0]}},
	"l_ground": {"cam": true, "at": Vector3(-0.300, -0.215, -0.40), "f": Vector3(-0.55, 0.20, -0.81), "b": Vector3(-0.10, 0.96, 0.24), "curl": FLAT},
	# over a ledge: the palm down on it, then the body goes up past it
	"l_ledge": {"cam": true, "at": Vector3(-0.115, -0.190, -0.48), "f": Vector3(0.30, 0.10, -0.95), "b": Vector3(-0.12, 0.98, 0.10), "curl": FLAT},
	"l_press": {"cam": true, "at": Vector3(-0.170, -0.420, -0.30), "f": Vector3(0.30, 0.25, -0.92), "b": Vector3(-0.12, 0.96, 0.24), "curl": FLAT},
	# The throw, a way of its own for each. The flash: cocked tight by the ear, snapped flat and straight, the other hand's finger
	# on the line. The smoke: hung low behind the hip, heaved up and let go off the palm. The bottle: out wide, its neck laid
	# back, slung across the body.
	"r_back": {"cam": true, "at": Vector3(0.218, 0.036, -0.290), "f": Vector3(-0.42, 0.55, -0.72), "b": Vector3(0.62, 0.70, 0.17), "curl": FIST},
	"r_out": {"cam": true, "at": Vector3(0.026, 0.012, -0.625), "f": Vector3(-0.16, 0.02, -0.99), "b": Vector3(0.10, 0.99, 0.02), "curl": FLAT},
	"r_down": {"cam": true, "at": Vector3(-0.130, -0.290, -0.42), "f": Vector3(-0.55, -0.62, -0.56), "b": Vector3(0.05, 0.64, -0.76), "curl": LIMP},
	"r_low": {"cam": true, "at": Vector3(0.232, -0.172, -0.350), "f": Vector3(-0.30, 0.58, -0.76), "b": Vector3(0.93, 0.02, -0.36), "curl": FIST},
	"r_heave": {"cam": true, "at": Vector3(0.088, 0.052, -0.550), "f": Vector3(-0.14, 0.66, -0.74), "b": Vector3(0.42, 0.70, 0.55), "curl": FLAT},
	"r_sink": {"cam": true, "at": Vector3(0.075, -0.330, -0.400), "f": Vector3(-0.22, -0.55, -0.80), "b": Vector3(0.20, 0.78, -0.59), "curl": LIMP},
	"r_wide": {"cam": true, "at": Vector3(0.236, -0.048, -0.365), "f": Vector3(-0.296, 0.465, -0.834), "b": Vector3(0.783, -0.385, -0.493), "curl": FIST},
	"r_sling": {"cam": true, "at": Vector3(-0.030, 0.026, -0.590), "f": Vector3(-0.46, 0.06, -0.89), "b": Vector3(0.34, 0.93, -0.11), "curl": FLAT},
	"r_across": {"cam": true, "at": Vector3(-0.245, -0.235, -0.380), "f": Vector3(-0.80, -0.38, -0.46), "b": Vector3(0.10, 0.70, -0.71), "curl": LIMP},
	"l_sight": {"cam": true, "at": Vector3(-0.118, -0.082, -0.500), "f": Vector3(0.24, 0.50, -0.83), "b": Vector3(-0.36, 0.80, 0.48), "curl": POKE},
	"l_poise": {"cam": true, "at": Vector3(-0.205, -0.135, -0.470), "f": Vector3(0.10, 0.36, -0.93), "b": Vector3(-0.22, 0.91, 0.33), "curl": FLAT},
	"l_aim": {"cam": true, "at": Vector3(-0.150, -0.085, -0.50), "f": Vector3(0.22, 0.66, -0.72), "b": Vector3(-0.38, 0.62, 0.68), "curl": FLAT},
	"l_drop": {"cam": true, "at": Vector3(-0.230, -0.330, -0.30), "f": Vector3(0.30, 0.10, -0.95), "b": Vector3(-0.60, 0.80, 0.0), "curl": FIST},
	# the bomb: a hand on the handle at each side of it, a finger on its keys (at: the fingertip)
	"l_case": {"cam": true, "held": true, "at": Vector3(-0.152, -0.225, -0.528), "f": Vector3(0.16, 0.50, -0.85), "b": Vector3(-0.97, 0.22, 0.0), "curl": [10, 16, 18, 16, 24, 18, 18, 26, 20, 20, 28, 20, 22, 30, 20, 44, 4, 0, -2, -6]},
	"r_case": {"cam": true, "held": true, "at": Vector3(0.152, -0.225, -0.528), "f": Vector3(-0.16, 0.50, -0.85), "b": Vector3(0.97, 0.22, 0.0), "curl": [10, 16, 18, 16, 24, 18, 18, 26, 20, 20, 28, 20, 22, 30, 20, 44, 4, 0, -2, -6]},
	"r_key": {"cam": true, "held": true, "by": "index", "at": Vector3(0.0, -0.168, -0.436), "f": Vector3(-0.30, -0.10, -0.95), "b": Vector3(0.36, 0.90, -0.24), "curl": POKE},
	# a wire between two fingers: open over it, shut on it, drawn up, pulled out and dropped (the knife's hand: BombWork.gd)
	"l_hover": {"cam": true, "held": true, "by": "pinch", "at": Vector3(-0.012, -0.108, -0.448), "f": Vector3(0.56, -0.44, -0.70), "b": Vector3(-0.36, 0.66, -0.66), "curl": REACH},
	"l_fish": {"cam": true, "held": true, "by": "pinch", "at": Vector3(-0.004, -0.136, -0.464), "f": Vector3(0.54, -0.48, -0.69), "b": Vector3(-0.38, 0.62, -0.69), "curl": NIP},
	"l_wire": {"cam": true, "held": true, "by": "pinch", "at": Vector3(-0.044, -0.062, -0.375), "f": Vector3(0.64, -0.16, -0.75), "b": Vector3(-0.44, 0.74, -0.51), "curl": NIP},
	"l_yank": {"cam": true, "held": true, "by": "pinch", "at": Vector3(-0.135, -0.020, -0.345), "f": Vector3(0.60, 0.10, -0.79), "b": Vector3(-0.56, 0.72, -0.42), "curl": NIP},
	"l_toss": {"cam": true, "held": true, "by": "pinch", "at": Vector3(-0.330, -0.300, -0.340), "f": Vector3(0.44, -0.10, -0.89), "b": Vector3(-0.70, 0.66, -0.28), "curl": REACH},
}

# the weapon goes down out of the picture while a throwable is in the hand
const AWAY := {"y": [[0.0, 0.0], [0.08, -0.34], [0.46, -0.34], [0.47, 0.0]], "z": [[0.0, 0.0], [0.08, 0.06], [0.46, 0.06], [0.47, 0.0]], "p": [[0.0, 0.0], [0.08, -26.0], [0.46, -26.0], [0.47, 0.0]]}

const CLIPS := {
	# over a ledge: the match takes a quarter of a second over it. The hand slaps down, pushes, and comes back from below
	"mantle": {"dur": 0.50, "mix": 0.07, "aimed": 0.6,
		"gun": {"x": [[0.0, 0.0], [0.10, 0.040], [0.24, 0.050], [0.46, 0.0]], "y": [[0.0, 0.0], [0.08, 0.018], [0.22, -0.060], [0.36, 0.010], [0.50, 0.0]], "z": [[0.0, 0.0], [0.12, 0.050], [0.44, 0.0]],
			"p": [[0.0, 0.0], [0.10, 13.0], [0.24, -6.0], [0.38, 3.0], [0.50, 0.0]], "t": [[0.0, 0.0], [0.12, -11.0], [0.44, 0.0]], "r": [[0.0, 0.0], [0.12, 24.0], [0.26, 16.0], [0.46, 0.0]]},
		"head": {"p": [[0.0, 0.0], [0.09, -1.6], [0.26, 1.0], [0.46, 0.0]], "r": [[0.0, 0.0], [0.12, 1.8], [0.40, 0.0]]},
		"L": [[0.0, "l_support"], [0.085, "l_ledge", {"ease": "hit", "open": 1.0}], [0.21, "l_press", {"ease": "go", "open": 0.0}], [0.27, "l_press"], [0.50, "l_support", {"open": 0.7}]],
		"do": [[0.07, "snd", "cloth", -15.0, 1.25]]},
	# A throw. In the hand at 0.10, where it waits for the click (ViewmodelRig.throw_hold); it leaves at 0.30, with the arm out
	# in front, and the weapon is back at 0.46 (the match's own times). While it waits the free hand makes it ready ("prime", on
	# a clock of its own from the moment it was picked): never longer than the throw itself. "ready" is what the hand does after
	# that: letters as in gun, each [how much, turns a second, where it begins], and nothing under Reduce Motion.
	# The flash snaps up with a flick of the wrist. The pin takes the strain, both arms trembling against it, and then comes free
	# all at once: the can jumps in the hand and the ring is gone. The thumb has the spoon until it flies.
	"throw": {"dur": 0.66, "mix": 0.10, "gun": AWAY,
		"head": {"p": [[0.0, 0.0], [0.10, 0.0], [0.21, 0.9], [0.31, -1.9], [0.42, 0.3], [0.56, 0.0]], "t": [[0.0, 0.0], [0.10, 0.0], [0.21, -1.2], [0.32, 1.1], [0.56, 0.0]], "r": [[0.0, 0.0], [0.10, 0.0], [0.21, -1.0], [0.32, 1.2], [0.58, 0.0]]},
		"R": [[0.0, "r_grip"], [0.10, "r_show"], [0.215, "r_back", {"open": 0.0, "via": Vector3(0.012, 0.020, 0.0)}], [0.30, "r_out", {"ease": "hit", "open": 0.0, "via": Vector3(0.030, 0.080, 0.0)}], [0.385, "r_down", {"ease": "go", "via": Vector3(-0.02, 0.02, -0.03)}], [0.46, "r_down"], [0.56, "r_grip"]],
		"L": [[0.0, "l_support"], [0.10, "l_away"], [0.20, "l_sight"], [0.26, "l_sight"], [0.36, "l_drop"], [0.46, "l_drop"], [0.64, "l_support", {"open": 0.6}]],
		"do": [[0.30, "kick", Vector3(0.0, -0.35, -0.70), Vector3(-7.0, 0.0, 3.0)], [0.30, "eye", Vector3(-0.9, 0.35, 0.5)]],
		"ready": {"x": [0.0006, 0.9, 0.0], "y": [0.0011, 0.45, 0.0], "p": [0.35, 0.45, 0.8], "t": [0.30, 1.3, 0.0], "r": [0.25, 2.1, 1.0]},
		"prime": {
			"hand": {"x": [[0.27, 0.0], [0.33, -0.007], [0.385, -0.012], [0.415, 0.020], [0.49, -0.004], [0.56, 0.0]], "y": [[0.0, -0.10], [0.085, 0.024], [0.15, -0.008], [0.22, 0.0], [0.385, 0.004], [0.42, -0.008], [0.50, 0.0]],
				"z": [[0.0, 0.03], [0.10, -0.008], [0.20, 0.0]],
				"p": [[0.0, -38.0], [0.085, 14.0], [0.155, -4.5], [0.23, 0.0], [0.385, 1.5], [0.42, -5.0], [0.51, 1.2], [0.59, 0.0]], "t": [[0.0, -24.0], [0.10, 8.0], [0.19, 0.0], [0.385, -3.0], [0.43, 5.0], [0.54, 0.0]],
				"r": [[0.0, 26.0], [0.09, -11.0], [0.17, 3.5], [0.25, 0.0], [0.30, 0.0], [0.385, 5.5], [0.42, -10.0], [0.50, 2.5], [0.58, 0.0]]},
			"L": [[0.0, "l_support"], [0.04, "l_support"], [0.21, "l_ring_flash", {"open": 0.5}], [0.25, "l_tug_flash", {"open": 0.0}], [0.30, "l_tug_flash"], [0.385, "l_strain_flash", {"open": 0.0}], [0.465, "l_pull_flash", {"ease": "go", "open": 0.0}], [0.63, "l_away", {"open": 0.6}]],
			"do": [[0.27, "snd", "dry_fire", -24.0, 1.7], [0.385, "kick", Vector3(0.75, 0.10, 0.35), Vector3(-2.6, -3.4, -5.0)], [0.385, "eye", Vector3(0.25, -0.35, 0.5)], [0.385, "snd", "dry_fire", -17.0, 2.1], [0.475, "drop", "pin", UtilityTunables.PIN_OFF]]}},
	# The smoke is heavy. It comes off the belt in two pulls, its pin is twisted loose and yanked, and the whole arm gives with
	# it; then it hangs in the one hand and its weight goes slowly from side to side
	"throw_smoke": {"dur": 0.66, "mix": 0.10, "gun": AWAY,
		"head": {"p": [[0.0, 0.0], [0.10, 0.0], [0.215, -1.4], [0.33, 2.1], [0.46, -0.5], [0.62, 0.0]], "t": [[0.0, 0.0], [0.10, 0.0], [0.22, -1.6], [0.35, 1.0], [0.62, 0.0]], "r": [[0.0, 0.0], [0.10, 0.0], [0.22, -1.7], [0.35, 1.3], [0.64, 0.0]]},
		"R": [[0.0, "r_grip"], [0.10, "r_show"], [0.215, "r_low", {"open": 0.0, "via": Vector3(0.030, -0.030, 0.030)}], [0.30, "r_heave", {"ease": "hit", "open": 0.0, "via": Vector3(0.020, -0.085, -0.020)}], [0.45, "r_sink", {"ease": "go", "open": 0.2, "via": Vector3(0.02, 0.03, -0.03)}], [0.46, "r_sink"], [0.58, "r_grip"]],
		"L": [[0.0, "l_support"], [0.10, "l_away"], [0.225, "l_poise", {"via": Vector3(0.0, -0.05, 0.0)}], [0.28, "l_poise"], [0.42, "l_drop"], [0.46, "l_drop"], [0.64, "l_support", {"open": 0.6}]],
		"do": [[0.30, "kick", Vector3(0.0, 0.85, -0.50), Vector3(6.0, 0.0, -2.0)], [0.30, "eye", Vector3(0.9, -0.2, -0.4)]],
		"ready": {"x": [0.0022, 0.28, 0.0], "y": [0.0017, 0.56, 1.2], "p": [0.45, 0.28, 0.5], "t": [0.0, 0.0, 0.0], "r": [1.05, 0.28, 0.2]},
		"prime": {
			"hand": {"x": [[0.0, 0.03], [0.26, 0.0], [0.33, 0.003], [0.40, -0.006], [0.44, 0.026], [0.53, -0.005], [0.63, 0.0]], "y": [[0.0, -0.20], [0.09, -0.060], [0.145, -0.080], [0.27, 0.015], [0.36, -0.010], [0.43, 0.0], [0.455, -0.016], [0.54, 0.004], [0.64, 0.0]],
				"z": [[0.0, 0.05], [0.28, -0.006], [0.38, 0.0]],
				"p": [[0.0, -24.0], [0.10, -13.0], [0.145, -17.0], [0.29, 6.0], [0.38, -2.0], [0.46, -4.0], [0.56, 1.0], [0.65, 0.0]],
				"r": [[0.0, 14.0], [0.12, 5.0], [0.27, -3.0], [0.34, 2.0], [0.405, 5.0], [0.445, -12.0], [0.54, 3.5], [0.65, 0.0]]},
			"L": [[0.0, "l_support"], [0.05, "l_support"], [0.27, "l_ring_smoke", {"open": 0.5}], [0.315, "l_tug_smoke", {"open": 0.0}], [0.335, "l_tug_smoke"], [0.405, "l_strain_smoke", {"open": 0.0}], [0.495, "l_pull_smoke", {"ease": "go", "open": 0.0}], [0.66, "l_away", {"open": 0.6}]],
			"do": [[0.02, "snd", "cloth", -17.0, 0.8], [0.34, "snd", "dry_fire", -23.0, 1.2], [0.405, "kick", Vector3(1.10, 0.05, 0.40), Vector3(-2.8, -4.2, -6.0)], [0.405, "eye", Vector3(0.35, -0.5, 0.7)], [0.405, "snd", "dry_fire", -16.0, 1.5], [0.51, "drop", "pin", UtilityTunables.PIN_OFF]]}},
	# The bottle is swung up slopping. The free hand snaps a lighter up beside the rag: the thumb comes down over the wheel, the
	# rag catches with a flare the hand flinches from, and the lighter is flicked away
	"throw_molly": {"dur": 0.66, "mix": 0.10, "gun": AWAY,
		"head": {"p": [[0.0, 0.0], [0.10, 0.0], [0.22, 0.7], [0.32, -2.0], [0.44, 0.4], [0.60, 0.0]], "t": [[0.0, 0.0], [0.10, 0.0], [0.22, -2.0], [0.33, 2.0], [0.60, 0.0]], "r": [[0.0, 0.0], [0.10, 0.0], [0.22, -2.0], [0.34, 2.1], [0.62, 0.0]]},
		"R": [[0.0, "r_grip"], [0.10, "r_show"], [0.215, "r_wide", {"open": 0.0, "via": Vector3(0.040, -0.030, 0.0)}], [0.30, "r_sling", {"ease": "hit", "open": 0.0, "via": Vector3(0.095, 0.100, 0.0)}], [0.41, "r_across", {"ease": "go", "via": Vector3(-0.05, 0.04, -0.03)}], [0.46, "r_across"], [0.56, "r_grip"]],
		"L": [[0.0, "l_support"], [0.10, "l_away"], [0.21, "l_aim"], [0.25, "l_aim"], [0.36, "l_drop", {"via": Vector3(-0.08, 0.02, 0.0)}], [0.46, "l_drop"], [0.64, "l_support", {"open": 0.6}]],
		"do": [[0.295, "streak"], [0.30, "kick", Vector3(-0.70, 0.10, -0.60), Vector3(-5.0, 5.0, 6.0)], [0.30, "eye", Vector3(-1.0, 0.9, 0.9)]],
		"ready": {"x": [0.0013, 0.62, 0.0], "y": [0.0012, 0.41, 0.6], "p": [0.55, 0.62, 0.0], "t": [0.45, 0.41, 1.0], "r": [0.80, 0.41, 0.0]},
		"prime": {
			"hand": {"x": [[0.0, 0.05], [0.12, -0.010], [0.24, 0.0], [0.40, 0.0], [0.455, 0.012], [0.58, 0.0]], "y": [[0.0, -0.14], [0.10, 0.020], [0.19, -0.010], [0.28, 0.0]], "z": [[0.40, 0.0], [0.46, -0.010], [0.60, 0.0]],
				"p": [[0.0, -20.0], [0.10, 10.0], [0.20, -4.0], [0.31, 0.0], [0.40, 0.0], [0.455, -4.5], [0.60, 0.0]],
				"r": [[0.0, 32.0], [0.10, -13.0], [0.20, 7.0], [0.30, -2.5], [0.39, 0.0], [0.455, -5.0], [0.55, 1.5], [0.64, 0.0]]},
			"L": [[0.0, "l_support"], [0.125, "l_away"], [0.25, "l_wheel", {"open": 0.0}], [0.268, "l_wheel"], [0.305, "l_flint", {"open": 0.0}], [0.34, "l_lit", {"open": 0.0}], [0.45, "l_lit"], [0.495, "l_wheel", {"open": 0.0}], [0.65, "l_away", {"open": 0.0}]],
			"do": [[0.0, "snd", "cloth", -19.0, 1.3], [0.315, "strike"], [0.315, "snd", "dry_fire", -20.0, 2.4], [0.40, "catch"], [0.40, "eye", Vector3(0.45, 0.2, -0.3)], [0.49, "snuff"], [0.60, "drop", "lighter", UtilityTunables.LIGHTER_OFF]]}},
	# The bomb brought up in front, its code typed in; then both hands take it, lift it and set it down hard: it lands, gives, and
	# is pushed home
	"plant": {"dur": 3.20, "mix": 0.10,
		"gun": {"y": [[0.0, 0.0], [0.20, -0.34]], "x": [[0.0, 0.0], [0.20, 0.06]], "z": [[0.0, 0.0], [0.20, 0.10]], "p": [[0.0, 0.0], [0.20, -34.0]], "t": [[0.0, 0.0], [0.20, 20.0]]},
		"case": {"y": [[0.0, -0.40], [0.14, -0.40], [0.38, 0.016], [0.50, -0.003], [0.58, 0.0], [2.58, 0.0], [2.76, 0.034], [2.89, -0.150, 1], [2.93, -0.176], [2.99, -0.160], [3.04, -0.168], [3.17, -0.46]],
			"z": [[0.14, 0.10], [0.42, 0.0], [2.58, 0.0], [2.76, 0.030], [2.92, -0.030], [3.17, -0.06]],
			"p": [[0.14, -26.0], [0.40, 4.0], [0.52, -0.8], [0.60, 0.0], [2.58, 0.0], [2.76, 9.0], [2.92, -5.0], [3.00, -2.0], [3.16, -22.0]], "r": [[0.14, 9.0], [0.44, -1.5], [0.56, 0.0], [2.62, 0.0], [2.78, 2.5], [2.92, -1.0], [3.02, 0.0]]},
		"head": {"p": [[0.0, 0.0], [0.40, -2.2], [2.58, -2.2], [2.76, -0.8], [2.93, -4.2], [3.02, -3.2], [3.20, -2.4]], "r": [[2.60, 0.0], [2.78, 0.5], [2.94, -0.6], [3.08, 0.0]]},
		"L": [[0.0, "l_support"], [0.14, "l_case", {"via": Vector3(-0.06, -0.10, 0.0)}], [3.20, "l_case"]],
		"R": [[0.0, "r_grip"], [0.14, "r_case", {"via": Vector3(0.05, -0.10, 0.0)}], [0.46, "r_case"], [0.62, "r_key", {"open": 0.3, "via": Vector3(0.010, 0.020, 0.0)}], [2.42, "r_key"], [2.60, "r_case", {"open": 0.5, "via": Vector3(0.015, 0.020, 0.0)}], [3.20, "r_case"]],
		"do": [[0.16, "snd", "cloth", -14.0, 0.95], [2.58, "snd", "cloth", -17.0, 1.2], [2.90, "snd", "mag_in", -11.0, 0.62], [2.90, "eye", Vector3(-1.1, 0.0, 0.5)]]},
	# And taken apart, a wire at a time: the fingers go in open, nip it and draw it up tight; the knife is laid on it, saws once
	# and goes through; one end springs back, the other is pulled out and dropped, while the hands move on to the next one.
	# wire: the fingers have it, it is cut; next: when the hands go over to the next one
	"defuse": {"dur": 1.34, "mix": 0.24, "loop": true, "wire": [0.25, 0.94], "next": [1.12, 1.32],
		"gun": {"y": [[0.0, -0.34]], "x": [[0.0, 0.06]], "z": [[0.0, 0.10]], "p": [[0.0, -34.0]], "t": [[0.0, 20.0]]},
		"case": {"y": [[0.24, 0.0], [0.46, 0.0035], [0.92, 0.0045], [0.96, -0.0045], [1.04, 0.0012], [1.12, 0.0]], "p": [[0.24, 0.0], [0.46, 0.5], [0.92, 0.7], [0.96, -0.7], [1.05, 0.2], [1.14, 0.0]]},
		"head": {"p": [[0.0, -2.0], [0.48, -2.3], [0.92, -2.5], [1.02, -1.5], [1.34, -2.0]], "r": [[0.0, 0.0], [0.60, 0.35], [0.92, 0.5], [1.00, -0.5], [1.20, 0.0]]},
		"L": [[0.0, "l_hover"], [0.08, "l_hover"], [0.24, "l_fish", {"open": 0.0}], [0.27, "l_fish"], [0.46, "l_wire", {"via": Vector3(-0.012, 0.0, 0.012), "open": 0.0}], [0.94, "l_wire"], [1.01, "l_yank", {"ease": "go", "open": 0.0}],
			[1.14, "l_toss", {"open": 0.0, "via": Vector3(-0.020, 0.010, 0.0)}], [1.34, "l_hover", {"open": 0.0}]],
		"R": [[0.0, "r_knife_off"], [0.40, "r_knife_off"], [0.56, "r_knife_saw", {"open": 0.0}], [0.67, "r_knife_cut", {"open": 0.0}], [0.77, "r_knife_saw", {"open": 0.0}], [0.94, "r_knife_cut", {"ease": "hit", "open": 0.0}],
			[1.10, "r_knife_off", {"ease": "go", "open": 0.0}], [1.34, "r_knife_off"]],
		"do": [[0.36, "snd", "cloth", -22.0, 1.4], [0.60, "snd", "cloth", -20.0, 1.9, 0.0, 0.12], [0.84, "snd", "cloth", -19.0, 2.0, 0.0, 0.12], [0.94, "snd", "dry_fire", -15.0, 1.5],
			[0.94, "eye", Vector3(-0.45, 0.30, 0.55)]]},
}
