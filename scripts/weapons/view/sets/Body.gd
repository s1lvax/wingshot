extends RefCounted
# What the body does to whatever the hands hold, whichever weapon it is: jumping and landing, a slide, a run along a wall,
# a ledge, the thrusters, a throw, the work at the bomb. (Keys, letters and poses: ViewClip.gd, Grip.gd.)

# What has just happened. Each is a short curve from nothing to nothing on top of all the rest; a heavy weapon shows more,
# and so does a harder landing, a faster slide, a stronger jump (ViewmodelRig says how hard). "eye" is how much of it is
# left with the sights at the eye (0.3 where it does not say), "calm" how much under Reduce Motion (nothing).
const JOLTS := {
	# the legs push off and the weapon stays behind; where the climb ends it floats up
	"jump": {"y": [[0.0, 0.0], [0.07, -0.034], [0.28, 0.026], [0.66, 0.0]], "z": [[0.0, 0.0], [0.08, 0.016], [0.36, 0.0]],
		"p": [[0.0, 0.0], [0.08, -6.0], [0.30, 6.0], [0.70, 0.0]], "t": [[0.0, 0.0], [0.12, 1.5], [0.40, -1.5], [0.72, 0.0]], "r": [[0.0, 0.0], [0.10, 3.0], [0.34, -5.5], [0.74, 0.0]]},
	# the feet stop, the weapon does not: down, up past where it was, and still
	"land": {"y": [[0.0, 0.0], [0.065, -0.050], [0.20, 0.012], [0.34, -0.003], [0.46, 0.0]], "z": [[0.0, 0.0], [0.07, 0.020], [0.26, 0.0]],
		"p": [[0.0, 0.0], [0.05, -7.5], [0.18, 4.0], [0.34, -0.8], [0.46, 0.0]], "r": [[0.0, 0.0], [0.08, -4.5], [0.24, 2.4], [0.46, 0.0]]},
	# into a run: it drops with the first step, is swept across and falls into the stride; out of it: the feet brake, it
	# swings on, up past the hip, and is caught
	"dash": {"x": [[0.0, 0.0], [0.11, 0.016], [0.30, -0.006], [0.46, 0.0]], "y": [[0.0, 0.0], [0.10, -0.032], [0.27, 0.012], [0.48, 0.0]], "z": [[0.0, 0.0], [0.10, 0.022], [0.30, -0.006], [0.46, 0.0]],
		"p": [[0.0, 0.0], [0.09, -6.0], [0.27, 3.5], [0.50, 0.0]], "t": [[0.0, 0.0], [0.13, -4.0], [0.32, 1.5], [0.50, 0.0]], "r": [[0.0, 0.0], [0.12, 7.0], [0.32, -3.0], [0.52, 0.0]]},
	"halt": {"x": [[0.0, 0.0], [0.13, -0.010], [0.34, 0.0]], "y": [[0.0, 0.0], [0.12, 0.018], [0.27, -0.012], [0.40, 0.003], [0.52, 0.0]], "z": [[0.0, 0.0], [0.10, -0.026], [0.28, 0.008], [0.46, 0.0]],
		"p": [[0.0, 0.0], [0.11, 3.5], [0.26, -4.0], [0.40, 0.9], [0.54, 0.0]], "r": [[0.0, 0.0], [0.12, -6.0], [0.29, 3.0], [0.50, 0.0]]},
	# down on the hip: thrown out to the side and caught low; and whipped up out of it again
	"slide": {"x": [[0.0, 0.0], [0.10, 0.018], [0.30, -0.006], [0.46, 0.0]], "y": [[0.0, 0.0], [0.09, -0.056], [0.23, 0.014], [0.42, 0.0]], "z": [[0.0, 0.0], [0.10, -0.036], [0.32, 0.008], [0.48, 0.0]],
		"p": [[0.0, 0.0], [0.08, -8.5], [0.22, 6.0], [0.46, 0.0]], "t": [[0.0, 0.0], [0.10, -6.0], [0.28, 3.0], [0.48, 0.0]], "r": [[0.0, 0.0], [0.10, 11.0], [0.27, -4.5], [0.48, 0.0]]},
	"rise": {"x": [[0.0, 0.0], [0.10, -0.012], [0.30, 0.0]], "y": [[0.0, 0.0], [0.09, -0.032], [0.24, 0.018], [0.46, 0.0]], "z": [[0.0, 0.0], [0.10, 0.020], [0.30, 0.0]],
		"p": [[0.0, 0.0], [0.10, -7.0], [0.26, 4.5], [0.48, 0.0]], "t": [[0.0, 0.0], [0.11, 5.0], [0.30, -2.0], [0.48, 0.0]], "r": [[0.0, 0.0], [0.10, -10.0], [0.28, 4.0], [0.50, 0.0]]},
	# the first foot on the wall, and pushing off it (as written: the wall on the right)
	"wall": {"x": [[0.0, 0.0], [0.08, 0.034], [0.32, 0.0]], "y": [[0.0, 0.0], [0.08, -0.028], [0.24, 0.010], [0.42, 0.0]], "p": [[0.0, 0.0], [0.08, -5.0], [0.24, 2.0], [0.42, 0.0]], "t": [[0.0, 0.0], [0.10, -4.0], [0.32, 0.0]], "r": [[0.0, 0.0], [0.10, -10.0], [0.30, 3.0], [0.48, 0.0]]},
	"off": {"x": [[0.0, 0.0], [0.09, 0.040], [0.34, -0.008], [0.56, 0.0]], "y": [[0.0, 0.0], [0.08, -0.028], [0.30, 0.020], [0.60, 0.0]], "z": [[0.0, 0.0], [0.08, 0.018], [0.32, 0.0]],
		"p": [[0.0, 0.0], [0.08, -6.0], [0.28, 6.0], [0.60, 0.0]], "t": [[0.0, 0.0], [0.11, -7.0], [0.36, 3.0], [0.60, 0.0]], "r": [[0.0, 0.0], [0.11, -12.0], [0.36, 5.0], [0.62, 0.0]]},
	# the thrusters light: the weapon settles by a centimetre, is drawn in and rolls into the shoulder, and the arms of the suit
	# take it up like a damper. They go out: its weight comes back, once and lightly. (In between it floats: _burn in the rig)
	"boost": {"eye": 0.05, "calm": 0.4, "y": [[0.0, 0.0], [0.06, -0.009], [0.19, 0.0012], [0.32, 0.0]], "z": [[0.0, 0.0], [0.08, 0.012], [0.30, 0.0]],
		"p": [[0.0, 0.0], [0.06, -0.9], [0.19, 0.2], [0.32, 0.0]], "r": [[0.0, 0.0], [0.10, 3.5], [0.26, -0.3], [0.38, 0.0]]},
	"boost_off": {"eye": 0.05, "calm": 0.4, "y": [[0.0, 0.0], [0.07, -0.005], [0.18, 0.0008], [0.28, 0.0]],
		"p": [[0.0, 0.0], [0.07, -0.6], [0.18, 0.1], [0.28, 0.0]], "r": [[0.0, 0.0], [0.08, -0.9], [0.24, 0.0]]},
	# over a ledge with the hands full: the body goes up and the weapon is left hanging in the arms
	"ledge": {"y": [[0.0, 0.0], [0.05, -0.046], [0.20, 0.014], [0.42, 0.0]], "z": [[0.0, 0.0], [0.05, 0.032], [0.28, 0.0]],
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
	"slide": {"pos": Vector3(0.026, -0.036, 0.030), "rot": Vector3(9.0, 10.0, 25.0), "L": "l_ground"},
	"wall_l": {"pos": Vector3(0.032, -0.014, 0.020), "rot": Vector3(5.0, -7.0, 22.0), "L": "l_wall"},
	"wall_r": {"pos": Vector3(-0.036, -0.018, 0.024), "rot": Vector3(5.0, 9.0, -26.0)},
}
const WALL_LIGHT: Array[String] = ["shrike", "estalo", "fagulha", "merlin", "kestrel"]
const SLIDE_LIGHT: Array[String] = ["shrike", "estalo", "fagulha"]
# feet along a wall: short hard steps, each a pull away from it
const WALL := {"x": [0.009, 0.0, 0.004, 0.4], "y": [0.0, 0.0, -0.017, 1.1], "z": [0.010, 1.57, 0.004, 0.0], "p": [0.8, 0.6, 3.0, 1.6], "t": [2.2, 0.2, 0.0, 0.0], "r": [3.4, 0.0, 1.2, 0.9]}

# the bomb as the hands have it: metres and degrees in the eye's space, tipped up to be read
const BOMB := {"scene": "res://assets/models/props/bomb.glb", "scale": 0.45, "at": Vector3(0.0, -0.318, -0.62), "rot": Vector3(40.0, 0.0, 0.0)}
const KEY_SEC := 0.32                                # between two keys, as AudioManager plays them
const KEYS: Array[Vector2] = [Vector2(-0.020, 0.0), Vector2(0.010, 0.022), Vector2(-0.006, -0.018), Vector2(0.020, 0.004), Vector2(-0.018, 0.022), Vector2(0.006, 0.0), Vector2(0.018, -0.018)]      # (metres across and down the pad)

const FLAT := [-14, 4, 6, 2, 8, 6, 2, 8, 6, 4, 10, 8, 8, 14, 10, 34, 8, 2, -4, -10]
const FIST := [26, 30, 34, 58, 70, 40, 64, 76, 44, 68, 78, 46, 70, 80, 46, 34]
const POKE := [18, 24, 26, 26, 24, 12, 58, 70, 40, 66, 76, 44, 70, 80, 46, 20]
const NIP := [24, 26, 30, 44, 50, 26, 56, 62, 34, 64, 72, 40, 68, 78, 44, 26]
const POSES := {
	"l_wall": {"cam": true, "at": Vector3(-0.355, -0.075, -0.50), "f": Vector3(-0.10, 0.72, -0.70), "b": Vector3(0.93, 0.22, 0.28), "curl": FLAT,
		"swing": {"x": [0.016, 1.57, 0.0, 0.0], "z": [0.055, 0.0, 0.0, 0.0], "y": [0.012, 1.57, 0.0, 0.0], "p": [8.0, 0.0, 0.0, 0.0]}},
	"l_ground": {"cam": true, "at": Vector3(-0.300, -0.215, -0.40), "f": Vector3(-0.55, 0.20, -0.81), "b": Vector3(-0.10, 0.96, 0.24), "curl": FLAT},
	# over a ledge: the palm down on it, then the body goes up past it
	"l_ledge": {"cam": true, "at": Vector3(-0.115, -0.190, -0.48), "f": Vector3(0.30, 0.10, -0.95), "b": Vector3(-0.12, 0.98, 0.10), "curl": FLAT},
	"l_press": {"cam": true, "at": Vector3(-0.170, -0.420, -0.30), "f": Vector3(0.30, 0.25, -0.92), "b": Vector3(-0.12, 0.96, 0.24), "curl": FLAT},
	# the throw. The other hand points where it is to go
	"r_back": {"cam": true, "at": Vector3(0.275, 0.010, -0.30), "f": Vector3(-0.42, 0.55, -0.72), "b": Vector3(0.62, 0.70, 0.17), "curl": FIST},
	"r_out": {"cam": true, "at": Vector3(0.030, 0.000, -0.60), "f": Vector3(-0.22, 0.10, -0.97), "b": Vector3(0.10, 0.98, 0.10), "curl": FLAT},
	"r_down": {"cam": true, "at": Vector3(-0.130, -0.290, -0.42), "f": Vector3(-0.55, -0.62, -0.56), "b": Vector3(0.05, 0.64, -0.76), "curl": [6, 12, 12, 20, 26, 14, 24, 30, 16, 28, 34, 18, 32, 38, 20, 20]},
	"l_aim": {"cam": true, "at": Vector3(-0.150, -0.085, -0.50), "f": Vector3(0.22, 0.66, -0.72), "b": Vector3(-0.38, 0.62, 0.68), "curl": FLAT},
	"l_drop": {"cam": true, "at": Vector3(-0.230, -0.330, -0.30), "f": Vector3(0.30, 0.10, -0.95), "b": Vector3(-0.60, 0.80, 0.0), "curl": FIST},
	# the bomb: a hand on the handle at each side of it, a finger on its keys (at: the fingertip)
	"l_case": {"cam": true, "held": true, "at": Vector3(-0.152, -0.225, -0.528), "f": Vector3(0.16, 0.50, -0.85), "b": Vector3(-0.97, 0.22, 0.0), "curl": [10, 16, 18, 16, 24, 18, 18, 26, 20, 20, 28, 20, 22, 30, 20, 44, 4, 0, -2, -6]},
	"r_case": {"cam": true, "held": true, "at": Vector3(0.152, -0.225, -0.528), "f": Vector3(-0.16, 0.50, -0.85), "b": Vector3(0.97, 0.22, 0.0), "curl": [10, 16, 18, 16, 24, 18, 18, 26, 20, 20, 28, 20, 22, 30, 20, 44, 4, 0, -2, -6]},
	"r_key": {"cam": true, "held": true, "by": "index", "at": Vector3(0.0, -0.168, -0.436), "f": Vector3(-0.30, -0.10, -0.95), "b": Vector3(0.36, 0.90, -0.24), "curl": POKE},
	# a wire out of it between two fingers (the knife that cuts it: "saw", "cut" in Karambit.gd)
	"l_fish": {"cam": true, "by": "pinch", "at": Vector3(-0.060, -0.300, -0.50), "f": Vector3(0.50, -0.52, -0.70), "b": Vector3(-0.40, 0.55, -0.72), "curl": NIP},
	"l_wire": {"cam": true, "by": "pinch", "at": Vector3(-0.100, -0.050, -0.46), "f": Vector3(0.62, -0.18, -0.76), "b": Vector3(-0.42, 0.72, -0.54), "curl": NIP},
	"l_yank": {"cam": true, "by": "pinch", "at": Vector3(-0.150, -0.015, -0.43), "f": Vector3(0.62, 0.02, -0.78), "b": Vector3(-0.50, 0.74, -0.42), "curl": NIP},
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
	# A throw over the shoulder. In the hand at 0.10, where it waits for the click (ViewmodelRig.throw_hold); it leaves at
	# 0.30, with the arm out in front, and the weapon is back at 0.46 (the match's own times). While it waits the free hand
	# makes it ready ("prime", on a clock of its own from the moment it was picked): never longer than the throw itself.
	# The flash snaps up; the pin sticks, then comes free with a jerk; the thumb has the spoon until it flies.
	"throw": {"dur": 0.66, "mix": 0.10, "gun": AWAY,
		"head": {"p": [[0.0, 0.0], [0.10, 0.0], [0.22, 0.9], [0.33, -1.5], [0.60, 0.0]], "t": [[0.0, 0.0], [0.10, 0.0], [0.22, -1.0], [0.34, 0.9], [0.60, 0.0]], "r": [[0.0, 0.0], [0.10, 0.0], [0.22, -0.9], [0.34, 0.9], [0.62, 0.0]]},
		"R": [[0.0, "r_grip"], [0.10, "r_show"], [0.215, "r_back", {"open": 0.0}], [0.30, "r_out", {"ease": "hit", "open": 0.0, "via": Vector3(0.050, 0.110, 0.0)}], [0.41, "r_down", {"ease": "go", "via": Vector3(-0.02, 0.02, -0.03)}], [0.46, "r_down"], [0.56, "r_grip"]],
		"L": [[0.0, "l_support"], [0.10, "l_away"], [0.21, "l_aim"], [0.25, "l_aim"], [0.38, "l_drop"], [0.46, "l_drop"], [0.64, "l_support", {"open": 0.6}]],
		"prime": {
			"hand": {"x": [[0.30, 0.0], [0.345, 0.010], [0.42, 0.0]], "y": [[0.0, -0.07], [0.10, 0.014], [0.17, -0.004], [0.24, 0.0]],
				"p": [[0.0, -26.0], [0.10, 7.0], [0.18, -2.0], [0.26, 0.0]], "r": [[0.0, 10.0], [0.10, -4.0], [0.20, 0.0], [0.30, 0.0], [0.35, -6.0], [0.46, 0.0]]},
			"L": [[0.0, "l_support"], [0.05, "l_support"], [0.23, "l_ring_flash", {"open": 0.5}], [0.28, "l_tug_flash", {"open": 0.0}], [0.32, "l_tug_flash"], [0.42, "l_pull_flash", {"ease": "go", "open": 0.0}], [0.58, "l_away", {"open": 0.0}]],
			"do": [[0.32, "kick", Vector3(0.30, 0.05, 0.10), Vector3(-1.0, -1.4, -2.0)], [0.55, "drop", "pin", UtilityTunables.PIN_OFF]]}},
	# The smoke is heavy: up slowly, in both hands. Its pin takes a pull that turns the whole canister, and the free hand
	# goes back under it. It is put, not flicked: a deep swing with the body behind it
	"throw_smoke": {"dur": 0.66, "mix": 0.10, "gun": AWAY,
		"head": {"p": [[0.0, 0.0], [0.10, 0.0], [0.22, 1.3], [0.34, -2.3], [0.62, 0.0]], "t": [[0.0, 0.0], [0.10, 0.0], [0.22, -1.5], [0.35, 1.2], [0.62, 0.0]], "r": [[0.0, 0.0], [0.10, 0.0], [0.22, -1.3], [0.35, 1.4], [0.64, 0.0]]},
		"R": [[0.0, "r_grip"], [0.10, "r_show"], [0.215, "r_back", {"open": 0.0, "via": Vector3(0.030, -0.070, 0.030)}], [0.30, "r_out", {"ease": "hit", "open": 0.0, "via": Vector3(0.030, 0.075, 0.0)}], [0.42, "r_down", {"ease": "go", "via": Vector3(-0.02, 0.0, -0.05)}], [0.46, "r_down"], [0.56, "r_grip"]],
		"L": [[0.0, "l_support"], [0.10, "l_away"], [0.225, "l_aim", {"via": Vector3(0.0, -0.05, 0.0)}], [0.27, "l_aim"], [0.40, "l_drop"], [0.46, "l_drop"], [0.64, "l_support", {"open": 0.6}]],
		"prime": {
			"hand": {"x": [[0.26, 0.0], [0.33, 0.004], [0.38, 0.018], [0.50, 0.0]], "y": [[0.0, -0.12], [0.12, -0.07], [0.30, 0.008], [0.38, -0.004], [0.46, 0.0]],
				"p": [[0.0, -16.0], [0.12, -9.0], [0.32, 2.0], [0.44, 0.0]], "r": [[0.26, 0.0], [0.34, 3.0], [0.385, -9.0], [0.50, 0.0]]},
			"L": [[0.0, "l_support"], [0.05, "l_support"], [0.25, "l_ring_smoke", {"open": 0.5}], [0.31, "l_tug_smoke", {"open": 0.0}], [0.37, "l_tug_smoke"], [0.47, "l_pull_smoke", {"ease": "go", "open": 0.0}], [0.64, "l_brace", {"open": 0.8}]],
			"do": [[0.37, "kick", Vector3(0.55, 0.05, 0.15), Vector3(-1.5, -2.2, -3.0)], [0.50, "drop", "pin", UtilityTunables.PIN_OFF]]}},
	# The bottle comes up slopping. The free hand fetches a lighter: the thumb strikes it, the rag catches
	"throw_molly": {"dur": 0.66, "mix": 0.10, "gun": AWAY,
		"head": {"p": [[0.0, 0.0], [0.10, 0.0], [0.22, 1.1], [0.33, -1.7], [0.60, 0.0]], "t": [[0.0, 0.0], [0.10, 0.0], [0.22, -1.4], [0.34, 1.1], [0.60, 0.0]], "r": [[0.0, 0.0], [0.10, 0.0], [0.22, -1.6], [0.34, 1.5], [0.62, 0.0]]},
		"R": [[0.0, "r_grip"], [0.10, "r_show"], [0.215, "r_back", {"open": 0.0, "via": Vector3(0.050, 0.030, 0.0)}], [0.30, "r_out", {"ease": "hit", "open": 0.0, "via": Vector3(0.085, 0.130, 0.0)}], [0.41, "r_down", {"ease": "go", "via": Vector3(-0.03, 0.03, -0.03)}], [0.46, "r_down"], [0.56, "r_grip"]],
		"L": [[0.0, "l_support"], [0.10, "l_away"], [0.21, "l_aim"], [0.25, "l_aim"], [0.38, "l_drop"], [0.46, "l_drop"], [0.64, "l_support", {"open": 0.6}]],
		"prime": {
			"hand": {"y": [[0.0, -0.11], [0.10, -0.055], [0.30, 0.006], [0.42, 0.0]], "p": [[0.0, -10.0], [0.14, 5.0], [0.30, -1.0], [0.42, 0.0]],
				"r": [[0.0, 16.0], [0.10, 10.0], [0.26, -5.0], [0.40, 2.0], [0.52, 0.0]]},
			"L": [[0.0, "l_support"], [0.10, "l_away"], [0.27, "l_flint", {"open": 0.0}], [0.31, "l_flint"], [0.345, "l_lit", {"open": 0.0}], [0.47, "l_lit"], [0.64, "l_away", {"open": 0.0}]],
			"do": [[0.33, "strike"], [0.40, "catch"], [0.47, "snuff"], [0.64, "drop", "lighter", UtilityTunables.LIGHTER_OFF]]}},
	# the bomb brought up in front, its code typed in, and set down hard
	"plant": {"dur": 3.20, "mix": 0.10,
		"gun": {"y": [[0.0, 0.0], [0.20, -0.34]], "x": [[0.0, 0.0], [0.20, 0.06]], "z": [[0.0, 0.0], [0.20, 0.10]], "p": [[0.0, 0.0], [0.20, -34.0]], "t": [[0.0, 0.0], [0.20, 20.0]]},
		"case": {"y": [[0.0, -0.40], [0.14, -0.40], [0.40, 0.012], [0.52, 0.0], [2.62, 0.0], [2.78, 0.026], [3.10, -0.44]], "z": [[0.14, 0.10], [0.42, 0.0], [2.62, 0.0], [2.78, 0.020], [3.10, -0.06]],
			"p": [[0.14, -26.0], [0.42, 3.0], [0.54, 0.0], [2.62, 0.0], [2.80, 6.0], [3.08, -24.0]], "r": [[0.14, 9.0], [0.44, -1.5], [0.56, 0.0]]},
		"head": {"p": [[0.0, 0.0], [0.40, -2.2], [2.62, -2.2], [2.80, -1.0], [3.08, -3.4], [3.20, -2.4]]},
		"L": [[0.0, "l_support"], [0.14, "l_case", {"via": Vector3(-0.06, -0.10, 0.0)}], [3.20, "l_case"]],
		"R": [[0.0, "r_grip"], [0.14, "r_case", {"via": Vector3(0.05, -0.10, 0.0)}], [0.46, "r_case"], [0.62, "r_key", {"open": 0.3}], [2.42, "r_key"], [2.62, "r_case", {"open": 0.5}], [3.20, "r_case"]],
		"do": [[0.16, "snd", "cloth", -14.0, 0.95], [2.60, "snd", "cloth", -17.0, 1.2], [3.06, "snd", "mag_in", -13.0, 0.75]]},
	# and taken apart: a wire is fished out of it, laid over the Karambit and cut; the next one
	"defuse": {"dur": 1.30, "mix": 0.24, "loop": true, "wire": [0.12, 0.92],
		"gun": {"y": [[0.0, -0.34]], "x": [[0.0, 0.06]], "z": [[0.0, 0.10]], "p": [[0.0, -34.0]], "t": [[0.0, 20.0]]},
		"head": {"p": [[0.0, -2.0], [0.90, -2.4], [0.98, -1.5], [1.30, -2.0]]},
		"L": [[0.0, "l_fish"], [0.12, "l_fish"], [0.44, "l_wire", {"via": Vector3(-0.02, 0.0, 0.03)}], [0.92, "l_wire"], [1.00, "l_yank", {"ease": "go"}], [1.30, "l_fish"]],
		"R": [[0.0, "r_knife_off"], [0.30, "r_knife_off"], [0.50, "r_knife_saw", {"open": 0.0}], [0.62, "r_knife_cut", {"open": 0.0}], [0.70, "r_knife_saw", {"open": 0.0}], [0.80, "r_knife_cut", {"open": 0.0}],
			[0.86, "r_knife_saw", {"open": 0.0}], [0.95, "r_knife_off", {"ease": "go", "open": 0.0}], [1.30, "r_knife_off"]],
		"do": [[0.40, "snd", "cloth", -22.0, 1.4], [0.62, "snd", "cloth", -20.0, 1.9, 0.0, 0.12], [0.80, "snd", "cloth", -19.0, 2.0, 0.0, 0.12], [0.92, "snd", "dry_fire", -17.0, 1.5]]},
}
