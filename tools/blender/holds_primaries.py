# Where the hands are laid on the Açor, the Brecha and the Virote (see holds.py for how a hold is written).
R = {"stiff": 0.25, "start": {"index": (10, 30, 14, 4), "thumb": (0, 14, 14, 45)}, "rest": {"index": (12, 40, 20, 0), "thumb": (0, 14, 12, 45)}}
OFF = {"from": "r_grip", "start": {"index": (4, 8, 6, 6)}, "rest": {"index": (4, 8, 6, 6)}, "touch": {"index1": 0.6, "index2": 1.0}, "keep_start": True, "loose": 0.1}
UNDER = {"stiff": 0.12, "start": {"thumb": (-6, 6, 8, 30)}, "rest": {"thumb": (-4, 8, 8, 25)}, "touch": {"index1": 0.9, "index2": 1.0, "index0": 0.5}}

NONE = {**{k + n: 0 for k in ("thumb", "index", "middle", "ring", "pinky") for n in "012"}, "web": 0, "roots": 0, "heel": 0, "ball": 0}
PINCH = {"thumb": (6, 14, 14, 40), "index": (34, 40, 22), "middle": (40, 46, 26), "ring": (50, 54, 30), "pinky": (54, 58, 32)}
AWAY = (0, 5, 0, 0, 0, 0)

# the Açor turned over to its loading gate, a round lying before it (as in sets/Acor.gd)
ROUND = (0.0120, 0.0005, -0.1520, 0, 12, 0)
GATE = (-0.085, 0.060, -0.020, 24, 4, 58)
# the Brecha's port from below, a slug on its way in (as in sets/Brecha.gd); and its side port from above
SLUG = (0.0, 0.0440, -0.2250, 0, 0, 0)
PORT = (-0.100, 0.110, -0.040, 14, 34, -52)
OVER = (-0.060, 0.030, 0.000, 12, 10, 34)
# the Virote: turned to its drum; bare, no string and no bolt in the way
DRUM = (-0.120, 0.105, -0.030, 14, 40, -16)
BARE = {"part_string_l": AWAY, "part_string_r": AWAY, "part_bolt_arrow": AWAY}
HOOK = {"thumb": (4, 14, 16, 30), "index": (20, 40, 26), "middle": (50, 70, 40), "ring": (78, 92, 56), "pinky": (82, 94, 58)}

HOLDS = {
    # Açor: a straight stock; three fingers under the wrist of it, through the loop of the lever
    "acor": {
        "model": "assets/models/weapons/acor_carbon.glb",
        "r_grip": {**R, "at": (0.022, -0.024, 0.014), "f": (0.30, -0.56, -0.77), "b": (0.92, 0.19, 0.23),
                   "start": {"index": (10, 30, 14, 4), "middle": (34, 70, 40), "ring": (36, 72, 42), "pinky": (38, 74, 42), "thumb": (0, 14, 14, 45)},
                   "goals": [("index2", (0.0, -0.043, -0.073), 0.6), ("web", (0.003, -0.004, 0.022), 0.5), ("thumb2", (-0.024, -0.010, -0.030), 0.4)],
                   "elbow": (0.28, -0.40, -0.06)},
        # the first finger straight along its side: bent, it would go in by one of the slots
        "l_support": {**UNDER, "at": (-0.018, -0.018, -0.275), "f": (0.45, 0.05, -0.89), "b": (-0.62, -0.78, 0.0), "elbow": (-0.26, -0.44, -0.40),
                      "start": {**UNDER["start"], "index": (2, 6, 4)}, "rest": {**UNDER["rest"], "index": (2, 6, 4)}, "touch": {"index0": 0.3, "index1": 0.1, "index2": 0.15}},
        "r_off": {**OFF, "goals": [("index2", (0.028, -0.022, -0.090), 1.0)]},
        # the lever let down a little: the palm stays on the stock, three fingers push the loop away
        "r_crack": {"moved": {"part_lever": (0, 0, 0, 17, 0, 0)}, "on": "lever", "turn": 0.25, "at": (0.024, -0.034, 0.006), "f": (0.30, -0.50, -0.81), "b": (0.92, 0.19, 0.23), "stiff": 0.25, "push": (-0.010, 0.012, 0.010, 5, 3, -20),
                    "start": {"index": (6, 14, 8, 6), "middle": (26, 58, 34), "ring": (28, 60, 36), "pinky": (30, 62, 36), "thumb": (0, 14, 14, 45)}, "rest": {"index": (6, 14, 8, 6), "thumb": (0, 14, 12, 45)},
                    "touch": {"index0": 0.0, "index1": 0.0, "index2": 0.4}, "elbow": (0.34, -0.44, -0.16)},
        # the lever thrown open: the hand has gone along with it, a fist round the back of the loop
        "r_lever": {"moved": {"part_lever": (0, 0, 0, 61, 0, 0)}, "on": "lever", "turn": 0.25, "at": (0.014, -0.156, -0.076), "f": (0.25, 0.05, -0.97), "b": (0.94, 0.0, 0.33), "stiff": 0.2, "push": (-0.010, 0.012, 0.010, 5, 3, -20),
                    "start": {"index": (6, 14, 8, 6), "middle": (40, 70, 38), "ring": (42, 72, 40), "pinky": (44, 74, 40), "thumb": (-2, 10, 12, 20)}, "rest": {"index": (6, 14, 8, 6), "thumb": (-2, 10, 12, 20)},
                    "goals": [("index2", (0.020, -0.098, -0.128), 0.4)], "touch": {"web": 0.0, "heel": 0.2, "ball": 0.0, "roots": 0.6, "index0": 0.0, "index1": 0.0, "index2": 0.5, "thumb0": 0.0, "thumb1": 0.0, "thumb2": 0.0}, "elbow": (0.30, -0.46, -0.06)},
        # a round between thumb and finger, its nose in the gate ..
        "r_round": {"with": {"round_acor": ROUND}, "slid": (0.016, 0.0, 0.022), "on": "round", "at": (0.075, -0.020, -0.058), "f": (-0.42, 0.20, -0.88), "b": (0.80, 0.50, -0.27), "stiff": 0.5, "wrist": 0.15, "push": GATE,
                    "start": PINCH, "rest": PINCH, "goals": [("index2", (0.037, -0.004, -0.150), 0.6), ("thumb2", (0.032, 0.009, -0.136), 0.6)], "touch": {**NONE, "index2": 1.0, "thumb2": 0.8}, "elbow": (0.40, -0.42, -0.12)},
        # .. and the thumb behind it
        "r_push": {"with": {"round_acor": ROUND}, "on": "round", "at": (0.078, -0.012, -0.072), "f": (-0.42, 0.20, -0.88), "b": (0.80, 0.50, -0.27), "stiff": 0.5, "wrist": 0.15, "push": GATE,
                   "start": {**PINCH, "thumb": (10, 24, 30, 40), "index": (26, 34, 18)}, "rest": {**PINCH, "thumb": (10, 24, 30, 40), "index": (26, 34, 18)}, "goals": [("thumb2", (0.022, 0.002, -0.142), 0.9)], "touch": {**NONE, "index2": 0.5, "middle2": 0.4, "thumb2": 0.6}, "elbow": (0.40, -0.42, -0.12)},
    },
    # Brecha: the front hand on the pump and going with it
    "brecha": {
        "model": "assets/models/weapons/brecha_carbon.glb",
        "r_grip": {**R, "at": (0.022, -0.038, 0.020), "f": (0.30, -0.12, -0.93), "b": (0.92, 0.05, 0.30),
                   "goals": [("index2", (0.0, 0.006, -0.066), 0.6), ("web", (0.003, -0.006, 0.022), 0.5), ("thumb2", (-0.030, -0.024, -0.030), 0.4)],
                   "elbow": (0.27, -0.48, -0.10)},
        "l_support": {**UNDER, "on": "pump", "at": (-0.014, 0.020, -0.375), "f": (0.50, 0.05, -0.86), "b": (-0.45, -0.89, 0.0), "elbow": (-0.24, -0.46, -0.40)},
        "r_off": {**OFF, "goals": [("index2", (0.030, 0.034, -0.086), 1.0)]},
        # a slug held under the port ..
        "l_shell": {"with": {"round_brecha": SLUG}, "slid": (0.0, -0.046, 0.075), "on": "round", "at": (-0.058, -0.058, -0.100), "f": (0.50, 0.50, -0.70), "b": (-0.47, -0.52, -0.71), "stiff": 0.4, "wrist": 0.2, "push": PORT,
                    "start": PINCH, "rest": PINCH, "goals": [("index2", (0.011, -0.004, -0.170), 0.6), ("middle2", (0.008, -0.010, -0.156), 0.4), ("thumb2", (-0.012, 0.000, -0.158), 0.6)], "touch": {**NONE, "index2": 1.0, "middle2": 0.6, "thumb2": 0.8}, "elbow": (-0.28, -0.46, -0.28)},
        # .. and driven up into the tube with the thumb
        "l_shove": {"with": {"round_brecha": SLUG}, "slid": (0.0, -0.010, 0.020), "on": "round", "at": (-0.046, -0.034, -0.138), "f": (0.50, 0.50, -0.70), "b": (-0.47, -0.52, -0.71), "stiff": 0.4, "wrist": 0.2, "push": PORT,
                    "start": {**PINCH, "thumb": (8, 20, 24, 45)}, "rest": {**PINCH, "thumb": (8, 20, 24, 45)}, "goals": [("thumb2", (0.0, 0.026, -0.190), 0.9)], "touch": {**NONE, "index2": 0.6, "middle2": 0.6, "thumb2": 0.4}, "elbow": (-0.28, -0.46, -0.28)},
        # over the top of the receiver to the open port on the far side
        "l_over": {"moved": {"part_bolt": (0, 0, 0.086, 0, 0, 0), "part_pump": (0, 0, 0.080, 0, 0, 0)}, "with": {"round_brecha": SLUG}, "slid": (0.030, 0.040, 0.070), "on": "round", "at": (-0.024, 0.140, -0.120), "f": (0.66, -0.28, -0.70), "b": (-0.10, 0.88, -0.45), "stiff": 0.4, "wrist": 0.2, "push": OVER,
                   "start": PINCH, "rest": PINCH, "goals": [("index2", (0.041, 0.088, -0.180), 0.6), ("thumb2", (0.024, 0.093, -0.160), 0.6)], "touch": {**NONE, "index2": 1.0, "middle2": 0.6, "thumb2": 0.8}, "elbow": (-0.26, -0.36, -0.26)},
    },
    # TAC-15: supporting the auto-cocking drum
    "virote": {
        "model": "assets/models/weapons/virote_carbon.glb",
        "r_grip": {**R, "at": (0.022, -0.038, 0.020), "f": (0.30, -0.12, -0.93), "b": (0.92, 0.05, 0.30),
                   "goals": [("index2", (0.0, 0.001, -0.067), 0.6), ("web", (0.003, -0.012, 0.022), 0.5), ("thumb2", (-0.030, -0.030, -0.030), 0.4)],
                   "elbow": (0.24, -0.50, -0.14)},
        "l_support": {**UNDER, "at": (-0.017, -0.056, -0.205), "f": (0.50, 0.42, -0.76), "b": (-0.45, -0.80, -0.40), "elbow": (-0.26, -0.44, -0.34)},
        "r_off": {**OFF, "goals": [("index2", (0.026, 0.030, -0.086), 1.0)]},
        # the drum cupped from below and turned a pocket on, like the lid of a jar, the thumb down its near side
        "l_drum": {**UNDER, "at": (-0.038, -0.040, -0.222), "f": (0.646, 0.091, -0.76), "b": (-0.806, -0.44, -0.40), "push": DRUM, "touch": {"index1": 0.9, "index2": 1.0, "index0": 0.5, "thumb1": 0.8, "thumb2": 1.0}, "elbow": (-0.28, -0.46, -0.30)},
        "l_drum_b": {"from": "l_drum", "at": (-0.0055, -0.0542, -0.2353), "f": (0.0688, 0.617, -0.784), "b": (-0.3787, -0.7109, -0.5927), "push": DRUM, "loose": 0.1},
        # the near ear of the shuttle that has the string, a finger hooked before it and the thumb behind; laid on where it
        # latches, the rail being at its widest there, and good all the way
        "l_draw": {"moved": BARE, "on": "carriage", "at": (-0.085, 0.060, -0.020), "f": (0.66, 0.30, -0.68), "b": (-0.70, 0.20, -0.68), "stiff": 0.3, "wrist": 0.2, "push": (-0.070, 0.050, 0.030, 6, 12, -14),
                   "start": HOOK, "rest": HOOK, "goals": [("index2", (-0.018, 0.083, -0.052), 0.8), ("thumb2", (-0.022, 0.083, -0.025), 0.6)], "touch": {**NONE, "index2": 1.0, "index1": 0.4, "middle2": 0.6, "thumb2": 0.8}, "elbow": (-0.30, -0.44, -0.30)},
        # a bolt by its shaft, from above, before the feathers
        "l_bolt": {"moved": {"part_string_l": AWAY, "part_string_r": AWAY}, "on": "bolt_arrow", "at": (-0.048, 0.132, -0.150), "f": (0.45, -0.52, -0.72), "b": (-0.42, 0.60, -0.68), "stiff": 0.4, "wrist": 0.2, "push": (-0.070, 0.050, 0.030, 6, 12, -14),
                   "start": PINCH, "rest": PINCH, "goals": [("index2", (0.006, 0.088, -0.216), 0.6), ("middle2", (0.006, 0.088, -0.232), 0.4), ("thumb2", (-0.007, 0.088, -0.206), 0.6)], "touch": {**NONE, "index2": 1.0, "middle2": 0.6, "thumb2": 0.8}, "elbow": (-0.28, -0.46, -0.30)},
    },
}
