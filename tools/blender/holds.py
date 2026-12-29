# Where each hand is laid on each weapon, for fit_grip.py to close and seat. Weapon space, metres: x right, y up, -z to
# the muzzle, as the player sees it. at: the hollow of the palm; f: along the fingers; b: out of the back of the hand;
# goals: a part of the glove, the place it belongs, how much that matters; elbow: camera space, handed on as it is.
# (Where the weapon itself sits comes from WeaponDB.VIEW: fit again after changing hip, hip_rot or size there.)
# on: the part of the weapon the hand holds: it goes along with it. push: how the weapon is held at that moment.
R = {"stiff": 0.25, "start": {"index": (10, 30, 14, 4), "thumb": (0, 14, 14, 45)}, "rest": {"index": (12, 40, 20, 0), "thumb": (0, 14, 12, 45)}}

NONE = {**{k + n: 0 for k in ("thumb", "index", "middle", "ring", "pinky") for n in "012"}, "web": 0, "roots": 0, "heel": 0, "ball": 0}
# the Shrike's cylinder swung out, and what goes into it (as in sets/Shrike.gd)
OPEN = (0, 0, 0, 0, 0, 100)
LOADER = (-0.0399, 0.0037, -0.0428, 0, 0, 40)
ROUND = (-0.0351, 0.0169, -0.0428, 0, 0, 0)
LOADING = (-0.129, 0.083, 0.128, -14, 14, -30)
F_LOAD, B_LOAD = (0.72, 0.55, -0.42), (-0.46, 0.83, 0.30)

HOLDS = {
    "shrike": {
        "model": "assets/models/weapons/shrike_carbon.glb",
        "r_grip": {**R, "at": (0.020, -0.046, 0.020), "f": (0.30, -0.12, -0.93), "b": (0.92, 0.05, 0.30),
                   "goals": [("index2", (0.0, -0.013, -0.0855), 0.6), ("web", (0.003, -0.018, 0.016), 0.5), ("thumb2", (-0.022, -0.012, -0.030), 0.4)],
                   "elbow": (0.24, -0.42, -0.12)},
        "l_support": {"over": "r_grip", "at": (-0.036, -0.056, -0.004), "f": (0.50, -0.35, -0.79), "b": (-0.80, -0.20, -0.56), "stiff": 0.15,
                      "start": {"thumb": (-4, 6, 6, 10)}, "rest": {"thumb": (-4, 6, 8, 10)}, "touch": {"index1": 0.8, "index2": 0.8, "web": 0.0},
                      "goals": [("thumb2", (-0.026, -0.016, -0.072), 0.4)], "elbow": (-0.16, -0.42, -0.14)},
        "r_off": {"from": "r_grip", "goals": [("index2", (0.026, 0.010, -0.092), 1.0)], "start": {"index": (4, 8, 6, 6)}, "rest": {"index": (4, 8, 6, 6)}, "touch": {"index1": 0.6, "index2": 1.0},
                  "keep_start": True, "loose": 0.1},
        # the gun has sunk back into the hand and brought its hammer to the thumb: down ..
        "r_reach": {"moved": {"part_hammer": (0, 0, 0, -39, 0, 0)}, "at": (0.0165, -0.017, 0.022), "f": (0.10, -0.08, -0.99), "b": (0.96, 0.20, 0.12), "stiff": 0.25, "hold": 0.35, "push": (0, 0.01, 0, 14, 0, -8),
                    "start": {"thumb": (-10, 0, 0, 5), "index": (8, 16, 8, 0), "middle": (30, 36, 20), "ring": (44, 40, 22)}, "rest": {"thumb": (-6, 4, 6, 5), "index": (8, 16, 8, 0), "middle": (30, 36, 20), "ring": (44, 40, 22)},
                    "goals": [("thumb2", (-0.001, 0.080, -0.012), 0.9)],
                    "touch": {"web": 0.3, "ball": 0.0, "heel": 0.1, "roots": 0.4, "thumb1": 0.0, "index1": 0.5, "index2": 0.8}, "elbow": (0.24, -0.42, -0.12)},
        # .. and drawn back
        "r_cock": {"at": (0.0165, -0.022, 0.024), "f": (0.10, -0.08, -0.99), "b": (0.96, 0.20, 0.12), "stiff": 0.25, "hold": 0.35, "push": (0, 0.01, 0, 14, 0, -8),
                   "start": {"thumb": (4, 10, 14, 5), "index": (8, 16, 8, 0), "middle": (34, 40, 22), "ring": (48, 40, 22)}, "rest": {"thumb": (4, 10, 14, 5), "index": (8, 16, 8, 0), "middle": (34, 40, 22), "ring": (48, 40, 22)},
                   "goals": [("thumb2", (-0.001, 0.075, 0.009), 0.9)],
                   "touch": {"web": 0.3, "ball": 0.0, "heel": 0.1, "roots": 0.4, "thumb1": 0.0, "index1": 0.5, "index2": 0.8}, "elbow": (0.24, -0.42, -0.12)},
        # the support hand goes along with it
        "l_reach": {"over": "r_reach", "at": (-0.036, -0.036, 0.004), "f": (0.50, -0.35, -0.79), "b": (-0.80, -0.20, -0.56), "stiff": 0.15, "push": (0, 0.01, 0, 14, 0, -8),
                    "start": {"thumb": (-4, 6, 6, 10)}, "rest": {"thumb": (-4, 6, 8, 10)}, "touch": {"index1": 0.8, "index2": 0.8, "web": 0.0}, "elbow": (-0.16, -0.42, -0.14)},
        # the cylinder swung out, cradled from below, the thumb on the end of its rod
        "l_cyl": {"moved": {"part_crane": OPEN}, "at": (-0.080, -0.020, -0.072), "f": (0.50, -0.12, -0.86), "b": (-0.74, -0.62, -0.25), "stiff": 0.12, "push": (-0.11, 0.04, 0.115, 34, 16, -18),
                  "start": {"thumb": (0, 20, 30, 20)}, "rest": {"thumb": (0, 20, 30, 20)}, "goals": [("thumb2", (-0.047, 0.008, -0.124), 0.8)], "touch": {"index1": 0.8, "index2": 0.8, "web": 0.0, "ball": 0.2}, "elbow": (-0.30, -0.46, -0.20)},
        # the palm on the side of the shut cylinder
        "l_shut": {"at": (-0.052, 0.018, -0.078), "f": (0.42, 0.30, -0.86), "b": (-0.88, -0.10, -0.46), "stiff": 0.2, "push": (-0.09, 0.05, 0.08, 6, 12, -30),
                   "start": {"thumb": (0, 10, 12, 30)}, "rest": {"thumb": (0, 10, 12, 30)}, "touch": {"index1": 0.6, "index2": 0.6, "web": 0.3}, "elbow": (-0.32, -0.44, -0.22)},
        # the speedloader by its knob, from the left, so that the eye sees it go in
        "l_load": {"moved": {"part_crane": OPEN}, "with": {"loader_shrike": LOADER}, "on": "loader", "at": (-0.108, 0.012, -0.010), "f": F_LOAD, "b": B_LOAD, "stiff": 0.5, "wrist": 0.15, "push": LOADING,
                   "start": {"thumb": (6, 14, 14, 40), "index": (34, 40, 22), "middle": (38, 44, 24), "ring": (46, 50, 28), "pinky": (50, 54, 30)}, "rest": {"thumb": (6, 14, 14, 40), "index": (34, 40, 22), "middle": (38, 44, 24), "ring": (46, 50, 28), "pinky": (50, 54, 30)},
                   "goals": [("index2", (-0.046, 0.015, -0.028), 0.5), ("middle2", (-0.040, 0.012, -0.032), 0.4), ("thumb2", (-0.051, -0.005, -0.024), 0.6)],
                   "touch": {**NONE, "index2": 1.0, "middle2": 0.8, "thumb2": 0.8}, "elbow": (-0.46, -0.32, -0.22)},
        # one round between thumb and finger ..
        "l_round": {"moved": {"part_crane": OPEN}, "with": {"round_shrike": ROUND}, "slid": (0, 0, 0.022), "on": "round", "at": (-0.102, 0.028, -0.014), "f": F_LOAD, "b": B_LOAD, "stiff": 0.5, "wrist": 0.15, "push": LOADING,
                    "start": {"thumb": (6, 14, 14, 40), "index": (34, 40, 22), "middle": (40, 46, 26), "ring": (50, 54, 30), "pinky": (54, 58, 32)}, "rest": {"thumb": (6, 14, 14, 40), "index": (34, 40, 22), "middle": (40, 46, 26), "ring": (50, 54, 30), "pinky": (54, 58, 32)},
                    "goals": [("index2", (-0.041, 0.027, -0.036), 0.6), ("thumb2", (-0.043, 0.013, -0.032), 0.6)], "touch": {**NONE, "index2": 1.0, "thumb2": 0.8}, "elbow": (-0.46, -0.32, -0.22)},
        # .. and pushed home with the thumb
        "l_push": {"moved": {"part_crane": OPEN}, "with": {"round_shrike": ROUND}, "on": "round", "at": (-0.108, 0.030, -0.028), "f": F_LOAD, "b": B_LOAD, "stiff": 0.5, "wrist": 0.15, "push": LOADING,
                   "start": {"thumb": (10, 24, 30, 40), "index": (26, 34, 18), "middle": (32, 40, 22), "ring": (44, 50, 28), "pinky": (50, 54, 30)}, "rest": {"thumb": (10, 24, 30, 40), "index": (26, 34, 18), "middle": (32, 40, 22), "ring": (44, 50, 28), "pinky": (50, 54, 30)},
                   "goals": [("thumb2", (-0.042, 0.020, -0.046), 0.9)], "touch": {**NONE, "index2": 0.5, "middle2": 0.4, "thumb2": 0.6}, "elbow": (-0.46, -0.32, -0.22)},
        # two fingertips on the shut cylinder, to run it round
        "l_flick": {"at": (-0.082, 0.036, -0.020), "f": (0.66, 0.20, -0.72), "b": (-0.66, 0.62, -0.42), "stiff": 0.15, "push": (-0.150, 0.092, 0.080, 44, 24, -18),
                    "start": {"thumb": (0, 8, 10, 40), "index": (20, 26, 14), "middle": (22, 28, 16), "ring": (30, 38, 20), "pinky": (36, 42, 22)}, "keep_start": True,
                    "goals": [("index2", (-0.024, 0.049, -0.074), 0.6), ("middle2", (-0.028, 0.038, -0.092), 0.6)], "touch": {**NONE, "index2": 1.0, "middle2": 1.0}, "elbow": (-0.32, -0.46, -0.16)},
        # let go of, but for the finger through the guard: it hangs and turns there
        "r_spin": {"at": (0.068, -0.036, -0.050), "f": (-0.88, 0.0, -0.47), "b": (0.47, 0.0, -0.88), "stiff": 0.5, "hold": 0.1, "loose": 0.12, "keep_start": True,
                   "start": {"thumb": (-8, 4, 6, 20), "index": (18, 24, 14), "middle": (52, 72, 40), "ring": (62, 80, 46), "pinky": (66, 82, 48)}, "goals": [("index1", (0.004, -0.013, -0.078), 0.9)],
                   "touch": NONE, "elbow": (0.36, -0.42, -0.20)},
    },
    "merlin": {
        "model": "assets/models/weapons/merlin_carbon.glb",
        "r_grip": {**R, "at": (0.022, -0.036, 0.020), "f": (0.30, -0.12, -0.93), "b": (0.92, 0.05, 0.30),
                   "goals": [("index2", (0.0, 0.004, -0.087), 0.6), ("web", (0.003, -0.024, 0.026), 0.5), ("thumb2", (-0.030, -0.034, -0.030), 0.4)],
                   "elbow": (0.26, -0.46, -0.10)},
        # the fore-end lies in the hand: thumb up along the near side, fingers round under it
        "l_support": {"at": (-0.018, 0.012, -0.235), "f": (0.45, 0.05, -0.89), "b": (-0.62, -0.78, 0.0), "stiff": 0.12,
                      "start": {"thumb": (-6, 6, 8, 30)}, "rest": {"thumb": (-4, 8, 8, 25)}, "touch": {"index1": 0.9, "index2": 1.0, "index0": 0.5},
                      "elbow": (-0.26, -0.44, -0.40)},
        "r_off": {"from": "r_grip", "goals": [("index2", (0.030, 0.028, -0.100), 1.0)], "start": {"index": (4, 8, 6, 6)}, "rest": {"index": (4, 8, 6, 6)}, "touch": {"index1": 0.6, "index2": 1.0},
                  "keep_start": True, "loose": 0.1},
        # the bolt's knob in the hollow of the hand, forearm in line with the handle
        "l_bolt": {"on": "bolt", "turn": 0.45, "at": (-0.077, 0.032, -0.014), "f": (0.72, 0.60, -0.34), "b": (-0.60, 0.76, 0.10), "stiff": 0.2, "push": (-0.015, 0.010, 0.01, 4, 4, -16),
                   "start": {"thumb": (10, 16, 16, 40)}, "rest": {"thumb": (8, 16, 18, 40)}, "touch": {"web": 0.5, "heel": 0.2, "ball": 0.6, "roots": 0.8, "index1": 0.8, "index2": 0.8, "pinky2": 0.4},
                   "elbow": (-0.30, -0.44, -0.30)},
        # the heel of the hand behind it
        "l_drive": {"on": "bolt", "turn": 0.3, "at": (-0.072, 0.030, 0.004), "f": (0.45, 0.86, -0.22), "b": (-0.46, 0.20, 0.86), "stiff": 0.3, "loose": 0.12, "push": (-0.03, 0.03, 0.0, 8, 12, -22),
                    "start": {"thumb": (-4, 6, 6, 30), "index": (12, 18, 12), "middle": (14, 20, 12), "ring": (16, 22, 14), "pinky": (18, 24, 14)}, "keep_start": True,
                    "touch": {k + n: 0 for k in ("thumb", "index", "middle", "ring", "pinky") for n in "012"}, "elbow": (-0.30, -0.44, -0.30)},
        # the short magazine ahead of the trigger: two fingers and the thumb on its sides, the palm under it
        "l_mag": {"on": "mag", "at": (-0.012, -0.050, -0.166), "f": (0.60, 0.42, -0.68), "b": (-0.10, -0.86, -0.50), "stiff": 0.12, "push": (-0.09, 0.085, -0.04, 16, 28, -36),
                  "start": {"thumb": (-6, 6, 8, 40)}, "rest": {"thumb": (0, 10, 12, 40)}, "touch": {"index1": 0.9, "index2": 1.0, "index0": 0.5, "web": 0.4, "heel": 0.3},
                  "elbow": (-0.24, -0.46, -0.34)},
    },
    # Kairos: the still one. The hand further back under the fore-end, the thumb straight along its side.
    "peregrine": {
        "model": "assets/models/weapons/peregrine_carbon.glb",
        "r_grip": {**R, "at": (0.020, -0.036, 0.018), "f": (0.30, -0.12, -0.93), "b": (0.92, 0.05, 0.30),
                   "goals": [("index2", (0.0, 0.003, -0.087), 0.6), ("web", (0.003, -0.022, 0.018), 0.5), ("thumb2", (-0.030, -0.028, -0.036), 0.4)],
                   "elbow": (0.25, -0.46, -0.10)},
        "l_support": {"at": (-0.014, 0.012, -0.255), "f": (0.30, 0.04, -0.95), "b": (-0.55, -0.83, 0.0), "stiff": 0.12,
                      "start": {"thumb": (-6, 4, 4, 20)}, "rest": {"thumb": (-6, 4, 6, 15)}, "touch": {"index1": 0.9, "index2": 1.0, "index0": 0.5},
                      "elbow": (-0.24, -0.44, -0.36)},
        "r_off": {"from": "r_grip", "goals": [("index2", (0.030, 0.028, -0.100), 1.0)], "start": {"index": (4, 8, 6, 6)}, "rest": {"index": (4, 8, 6, 6)}, "touch": {"index1": 0.6, "index2": 1.0},
                  "keep_start": True, "loose": 0.1},
        # the bolt's knob between the thumb and two fingers
        "l_tips": {"on": "bolt", "turn": 0.4, "at": (-0.124, 0.004, 0.006), "f": (0.78, 0.40, -0.48), "b": (-0.42, 0.90, 0.08), "stiff": 0.12, "push": (-0.012, 0.008, 0.01, 3, 4, -12),
                   "start": {"thumb": (6, 14, 14, 50), "index": (34, 40, 22), "middle": (40, 44, 24), "ring": (50, 54, 30), "pinky": (54, 58, 32)}, "rest": {"thumb": (6, 14, 14, 50), "index": (34, 40, 22), "middle": (40, 44, 24), "ring": (50, 54, 30), "pinky": (54, 58, 32)},
                   "goals": [("index2", (-0.077, 0.027, -0.026), 0.5), ("middle2", (-0.084, 0.010, -0.024), 0.4), ("thumb2", (-0.082, 0.020, 0.008), 0.6)],
                   "touch": {"web": 0.0, "heel": 0.0, "ball": 0.0, "roots": 0.0, "index1": 0.2, "index2": 1.0, "middle0": 0.0, "middle1": 0.2, "ring0": 0.0, "ring1": 0.0, "ring2": 0.2, "pinky0": 0.0, "pinky1": 0.0, "pinky2": 0.0}, "elbow": (-0.30, -0.44, -0.28)},
        "l_mag": {"on": "mag", "at": (-0.012, -0.068, -0.176), "f": (0.60, 0.45, -0.66), "b": (-0.05, -0.84, -0.54), "stiff": 0.12, "push": (-0.10, 0.10, -0.06, 16, 28, -34),
                  "start": {"thumb": (-6, 6, 8, 40)}, "rest": {"thumb": (0, 10, 12, 40)}, "touch": {"index1": 0.9, "index2": 1.0, "index0": 0.5, "web": 0.4, "heel": 0.3},
                  "elbow": (-0.24, -0.46, -0.34)},
        # the scope's dial between thumb and forefinger
        "l_dial": {"at": (-0.088, 0.090, -0.070), "f": (0.74, 0.44, -0.52), "b": (-0.62, 0.74, -0.26), "stiff": 0.12, "push": (0, 0.01, 0, 1, 2, -5),
                   "start": {"thumb": (0, 12, 12, 40), "index": (30, 36, 20), "middle": (40, 50, 28), "ring": (50, 58, 32), "pinky": (54, 60, 34)}, "rest": {"thumb": (0, 12, 12, 40), "index": (30, 36, 20), "middle": (40, 50, 28), "ring": (50, 58, 32), "pinky": (54, 60, 34)},
                   "goals": [("index2", (-0.036, 0.147, -0.110), 0.6), ("thumb2", (-0.036, 0.103, -0.104), 0.6)],
                   "touch": {"web": 0.0, "heel": 0.0, "ball": 0.0, "roots": 0.0, "index1": 0.0, "index2": 1.0, "middle0": 0.0, "middle1": 0.0, "middle2": 0.2, "ring0": 0.0, "ring1": 0.0, "ring2": 0.0, "pinky0": 0.0, "pinky1": 0.0, "pinky2": 0.0}, "elbow": (-0.28, -0.44, -0.34)},
    },
    # Velox: short and quick, the front hand close in with the first finger along the rail.
    "kestrel": {
        "model": "assets/models/weapons/kestrel_carbon.glb",
        "r_grip": {**R, "at": (0.022, -0.040, 0.024), "f": (0.30, -0.12, -0.93), "b": (0.92, 0.05, 0.30),
                   "goals": [("index2", (0.0, 0.006, -0.077), 0.6), ("web", (0.003, -0.026, 0.024), 0.5), ("thumb2", (-0.030, -0.032, -0.030), 0.4)],
                   "elbow": (0.24, -0.50, -0.14)},
        "l_support": {"at": (-0.022, 0.018, -0.215), "f": (0.42, 0.02, -0.91), "b": (-0.72, -0.68, 0.0), "stiff": 0.12,
                      "start": {"thumb": (-6, 6, 8, 30)}, "rest": {"thumb": (-4, 8, 8, 25)}, "touch": {"index1": 0.9, "index2": 1.0, "index0": 0.5},
                      "elbow": (-0.26, -0.42, -0.34)},
        # the trigger finger off the trigger, along the receiver
        # and the forearm out of the magazine's way, on the far side of it
        "r_safe": {**R, "at": (0.024, -0.040, 0.026), "f": (-0.18, 0.06, -0.98), "b": (0.96, 0.18, -0.18), "stiff": 0.12, "push": (-0.14, 0.145, -0.17, 27, 41, -31),
                   "goals": [("index2", (0.030, 0.030, -0.080), 0.8), ("web", (0.003, -0.026, 0.024), 0.5), ("thumb2", (-0.026, -0.030, -0.026), 0.5)],
                   "start": {"index": (4, 8, 6, 6), "thumb": (0, 14, 14, 45)}, "rest": {"index": (6, 10, 6, 6), "thumb": (0, 14, 12, 45)}, "touch": {"index1": 0.6, "index2": 1.0},
                   "elbow": (0.34, -0.34, -0.46), "wrist": 0.5},
        "r_off": {"from": "r_grip", "goals": [("index2", (0.030, 0.030, -0.092), 1.0)], "start": {"index": (4, 8, 6, 6)}, "rest": {"index": (4, 8, 6, 6)}, "touch": {"index1": 0.6, "index2": 1.0},
                  "keep_start": True, "loose": 0.1},
        # the magazine sits behind the grip: taken from the left, thumb up its near side
        "l_mag": {"on": "mag", "at": (-0.008, -0.090, 0.172), "f": (0.76, 0.12, -0.64), "b": (-0.40, -0.90, 0.10), "stiff": 0.10, "push": (-0.14, 0.145, -0.17, 27, 41, -31),
                  "start": {"thumb": (-6, 6, 8, 40)}, "rest": {"thumb": (0, 10, 12, 40)}, "touch": {"index1": 0.9, "index2": 1.0, "index0": 0.5, "web": 0.4},
                  "elbow": (-0.22, -0.46, -0.30)},
        # the flat of the hand under it
        "l_slap": {"on": "mag", "at": (0.0, -0.090, 0.176), "f": (0.55, 0.20, -0.80), "b": (-0.10, -0.99, 0.0), "stiff": 0.3, "loose": 0.2, "push": (-0.14, 0.145, -0.17, 27, 41, -31),
                   "start": {"thumb": (-8, 0, 0, 20), "index": (4, 8, 6), "middle": (4, 8, 6), "ring": (6, 10, 6), "pinky": (8, 12, 8)}, "keep_start": True,
                   "touch": {k + n: 0 for k in ("thumb", "index", "middle", "ring", "pinky") for n in "012"}, "elbow": (-0.22, -0.46, -0.30)},
        # the heel of the hand behind the bolt handle
        "l_smack": {"on": "bolt", "at": (-0.052, 0.072, -0.044), "f": (0.42, 0.88, -0.22), "b": (-0.50, 0.05, 0.86), "stiff": 0.3, "loose": 0.12, "push": (-0.05, 0.05, -0.05, 8, 14, -16),
                    "start": {"thumb": (-6, 4, 4, 30), "index": (10, 16, 10), "middle": (12, 18, 10), "ring": (14, 20, 12), "pinky": (16, 22, 12)}, "keep_start": True,
                    "touch": {k + n: 0 for k in ("thumb", "index", "middle", "ring", "pinky") for n in "012"}, "elbow": (-0.26, -0.42, -0.34)},
        # the bolt handle between two hooked fingers and the thumb
        "l_handle": {"on": "bolt", "at": (-0.066, 0.052, -0.074), "f": (0.74, 0.28, -0.60), "b": (-0.62, 0.62, -0.48), "stiff": 0.15, "push": (-0.05, 0.05, -0.05, 8, 14, -16),
                     "goals": [("index1", (-0.045, 0.069, -0.108), 0.5), ("thumb2", (-0.062, 0.069, -0.044), 0.5)], "touch": {"index1": 1.0, "index2": 0.8, "ball": 0.0, "heel": 0.0, "roots": 0.3},
                     "elbow": (-0.26, -0.42, -0.34)},
    },
    # Tormenta: a slab. The whole forearm under it, palm flat, fingers up the far side.
    "harrier": {
        "model": "assets/models/weapons/harrier_carbon.glb",
        "r_grip": {**R, "at": (0.022, -0.038, 0.020), "f": (0.30, -0.12, -0.93), "b": (0.92, 0.05, 0.30),
                   "goals": [("index2", (0.0, 0.003, -0.079), 0.6), ("web", (0.003, -0.024, 0.022), 0.5), ("thumb2", (-0.030, -0.034, -0.032), 0.4)],
                   "elbow": (0.27, -0.48, -0.10)},
        "l_support": {"at": (-0.012, 0.002, -0.270), "f": (0.62, 0.05, -0.78), "b": (-0.30, -0.95, 0.0), "stiff": 0.12,
                      "start": {"thumb": (-6, 6, 8, 35)}, "rest": {"thumb": (-4, 8, 8, 30)}, "touch": {"index1": 0.9, "index2": 1.0, "index0": 0.5},
                      "elbow": (-0.24, -0.46, -0.36)},
        "r_off": {"from": "r_grip", "goals": [("index2", (0.032, 0.030, -0.094), 1.0)], "start": {"index": (4, 8, 6, 6)}, "rest": {"index": (4, 8, 6, 6)}, "touch": {"index1": 0.6, "index2": 1.0},
                  "keep_start": True, "loose": 0.1},
        # the bolt takes the whole arm: hooked from the front to haul it back ..
        "l_haul": {"on": "bolt", "turn": 0.5, "at": (-0.104, 0.030, 0.006), "f": (0.78, 0.56, -0.28), "b": (-0.42, 0.18, -0.89), "stiff": 0.2, "push": (-0.03, 0.02, 0.02, 5, 6, -22),
                   "start": {"thumb": (10, 16, 16, 40)}, "rest": {"thumb": (8, 16, 18, 40)}, "touch": {"web": 0.3, "heel": 0.3, "ball": 0.6, "roots": 0.9, "index1": 0.8, "index2": 0.8, "pinky2": 0.4},
                   "elbow": (-0.36, -0.44, -0.18)},
        # .. and the heel of the hand behind it to ram it home
        "l_ram": {"on": "bolt", "turn": 0.3, "at": (-0.100, 0.030, 0.046), "f": (0.48, 0.84, -0.25), "b": (-0.42, 0.45, 0.79), "stiff": 0.3, "loose": 0.12, "push": (-0.03, 0.02, 0.02, 5, 6, -22),
                  "start": {"thumb": (-4, 6, 6, 30), "index": (12, 18, 12), "middle": (14, 20, 12), "ring": (16, 22, 14), "pinky": (18, 24, 14)}, "keep_start": True,
                  "touch": {k + n: 0 for k in ("thumb", "index", "middle", "ring", "pinky") for n in "012"}, "elbow": (-0.36, -0.44, -0.18)},
        # a box as big as the hand
        "l_mag": {"on": "mag", "at": (-0.012, -0.094, -0.178), "f": (0.60, 0.50, -0.62), "b": (0.05, -0.80, -0.60), "stiff": 0.12, "push": (-0.12, 0.11, -0.07, 14, 30, -34),
                  "start": {"thumb": (-6, 6, 8, 40)}, "rest": {"thumb": (0, 10, 12, 40)}, "touch": {"index1": 0.9, "index2": 1.0, "index0": 0.5, "web": 0.4, "heel": 0.3},
                  "elbow": (-0.24, -0.48, -0.34)},
        # the flat of the hand on its near side
        "l_pat": {"at": (-0.034, 0.060, -0.200), "f": (0.10, 0.62, -0.78), "b": (-0.98, 0.12, -0.10), "stiff": 0.3, "loose": 0.10, "push": (-0.12, 0.11, -0.07, 14, 30, -34),
                  "start": {"thumb": (-6, 4, 4, 20), "index": (4, 10, 6), "middle": (4, 10, 6), "ring": (6, 12, 8), "pinky": (8, 14, 8)}, "keep_start": True, "elbow": (-0.28, -0.46, -0.34)},
        # hammered in with the heel of a half-closed fist
        "l_hammer": {"on": "mag", "at": (0.0, -0.088, -0.176), "f": (0.60, 0.34, -0.72), "b": (0.05, -0.92, -0.38), "stiff": 0.3, "loose": 0.2, "push": (-0.12, 0.11, -0.07, 14, 30, -34),
                     "start": {"thumb": (4, 20, 20, 20), "index": (40, 70, 40), "middle": (44, 74, 44), "ring": (48, 78, 46), "pinky": (50, 80, 46)}, "keep_start": True,
                     "touch": {**{k + n: 0 for k in ("thumb", "index", "middle", "ring", "pinky") for n in "012"}, "web": 0.0, "roots": 0.0, "heel": 1.5, "ball": 1.2}, "elbow": (-0.22, -0.50, -0.32)},
    },
}
