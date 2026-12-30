# Where each hand is laid on each weapon, for fit_grip.py to close and seat. Weapon space, metres: x right, y up, -z to
# the muzzle, as the player sees it. at: the hollow of the palm; f: along the fingers; b: out of the back of the hand;
# goals: a part of the glove, the place it belongs, how much that matters; elbow: camera space, handed on as it is.
# (Where the weapon itself sits comes from WeaponDB.VIEW: fit again after changing hip, hip_rot or size there.)
# on: the part of the weapon the hand holds: it goes along with it. push: how the weapon is held at that moment.
R = {"stiff": 0.25, "start": {"index": (10, 30, 14, 4), "thumb": (0, 14, 14, 45)}, "rest": {"index": (12, 40, 20, 0), "thumb": (0, 14, 12, 45)}}

NONE = {**{k + n: 0 for k in ("thumb", "index", "middle", "ring", "pinky") for n in "012"}, "web": 0, "roots": 0, "heel": 0, "ball": 0}
# a hold finished by hand: fitted again it stays what it is
FAST = {"stiff": 4.0, "hold": 4.0, "loose": 0.5, "touch": NONE}
# the same, but it gives way where the metal is in it
SOFT = {"stiff": 0.6, "hold": 0.25, "loose": 0.15, "touch": NONE}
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
        "l_shut": {"at": (-0.028, 0.022, -0.072), "f": (0.009, 0.771, -0.637), "b": (-0.957, -0.179, -0.230), "stiff": 0.2, "push": (-0.09, 0.05, 0.08, 6, 12, -30),
                   "start": {"thumb": (0, 10, 12, 30), "index": (30, 30, 15), "middle": (28, 30, 15), "ring": (24, 28, 14), "pinky": (18, 26, 12)}, "rest": {"thumb": (0, 10, 12, 30), "index": (30, 30, 15), "middle": (28, 30, 15), "ring": (24, 28, 14), "pinky": (18, 26, 12)}, "touch": {"index1": 0.6, "index2": 0.6, "web": 0.3}, "elbow": (-0.32, -0.44, -0.22)},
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
                  "keep_start": True, "loose": 0.1, "elbow": (0.26, -0.56, -0.24)},
        # the bolt's knob from below, on hooked fingers with the thumb on its end (`about` it the hand turns). Tuned in the game's own
        # view: `angles` are the finished joints, held fast, so that fitting again only eases them off the surface
        "l_bolt": {"on": "bolt", "turn": 0.5, "about": (-0.06179, 0.02804, -0.018), "at": (-0.05708, -0.01991, -0.0142), "f": (0.2562, 0.8089, -0.5292), "b": (0.1882, -0.5787, -0.7935), **FAST, "push": (-0.034, 0.030, 0.0, 6, 10, -28),
                   "angles": (14.6, 10.6, 17.0, 34.7, 78.2, 33.0, 46.5, 69.1, 36.5, 53.5, 68.3, 37.1, 55.5, 69.9, 38.2, 25.1, -9.1, -7.5, 4.3, 0.5), "elbow": (-0.3, -0.44, -0.28)},
        # the web of the hand behind it, to throw it home
        "l_drive": {"on": "bolt", "turn": 0.4, "about": (-0.06179, 0.02804, -0.018), "at": (-0.02614, 0.01476, 0.02965), "f": (0.2966, 0.5986, -0.7441), "b": (0.1895, -0.8006, -0.5685), **FAST, "push": (-0.034, 0.030, 0.0, 6, 10, -28),
                    "angles": (2.9, -8.0, 21.6, 39.1, 91.9, 36.7, 65.7, 69.2, 38.0, 74.2, 84.0, 46.1, 84.8, 94.7, 47.7, -10.0, 5.1, 2.9, 0.1, 2.6), "elbow": (-0.32, -0.42, -0.2)},
        # the short magazine ahead of the trigger: two fingers and the thumb on its sides, the palm under it
        "l_mag": {"on": "mag", "at": (-0.012, -0.050, -0.166), "f": (0.60, 0.42, -0.68), "b": (-0.10, -0.86, -0.50), "stiff": 0.12, "push": (-0.09, 0.085, -0.04, 16, 28, -36),
                  "start": {"thumb": (-6, 6, 8, 40)}, "rest": {"thumb": (0, 10, 12, 40)}, "touch": {"index1": 0.9, "index2": 1.0, "index0": 0.5, "web": 0.4, "heel": 0.3},
                  "elbow": (-0.24, -0.46, -0.34)},
    },
    # Kairos: the still one. The hand further back under the fore-end, the thumb straight along its side.
    "peregrine": {
        "model": "assets/models/weapons/peregrine_carbon.glb",
        "r_grip": {**R, "at": (0.020, -0.036, 0.018), "f": (0.30, -0.12, -0.93), "b": (0.92, 0.05, 0.30),
                   "goals": [("index2", (0.0, 0.002, -0.077), 0.6), ("web", (0.003, -0.022, 0.018), 0.5), ("thumb2", (-0.030, -0.028, -0.036), 0.4)],
                   "elbow": (0.25, -0.46, -0.10)},
        # The fore-end is hollow, and to the fitter that is air. This hand was solved with the hollow filled in, and is held to that pose
        "l_support": {"at": (-0.0144, 0.0163, -0.3219), "f": (0.7773, 0.0885, -0.6228), "b": (-0.0066, -0.9889, -0.1487), "stiff": 4.0, "hold": 4.0,
                      "start": {"thumb": (10.7, -8, -8, 37.2), "index": (11.8, 44.3, 25.1, -1.7), "middle": (42, 34, 13.2, -6.5), "ring": (58.4, 19, 7.3, -4.4), "pinky": (63.8, 10.5, 6, -3.5)}, "keep_start": True, "loose": 2.0,
                      "touch": {"index1": 0.8, "index2": 1.0, "index0": 0.5}, "elbow": (-0.24, -0.44, -0.36)},
        "r_off": {"from": "r_grip", "goals": [("index2", (0.026, 0.028, -0.100), 1.0)], "start": {"index": (4, 8, 6, 6)}, "rest": {"index": (4, 8, 6, 6)}, "touch": {"index1": 0.6, "index2": 1.0},
                  "keep_start": True, "loose": 0.1, "elbow": (0.40, -0.68, -0.08)},      # the forearm out from under the stock
        # the bolt's knob from below, on two hooked fingers with the thumb on its end, so that the eye sees it (and `about` it the hand turns)
        "l_tips": {"on": "bolt", "turn": 0.3, "about": (-0.0724, 0.0270, -0.0230), "at": (-0.077, -0.020, -0.020), "f": (0.396, 0.753, -0.526), "b": (0.028, -0.583, -0.812), "stiff": 0.6, "hold": 0.12, "push": (-0.034, 0.030, 0.0, 6, 10, -28),
                   "start": {"thumb": (11, 14, 20, 25), "index": (40, 78, 39, -6), "middle": (47, 73, 24, -4), "ring": (59, 60, 32, 6), "pinky": (56, 70, 38, 0)}, "keep_start": True, "loose": 0.05,
                   "goals": [("index2", (-0.078, 0.021, -0.037), 0.6), ("middle2", (-0.068, 0.013, -0.021), 0.5), ("thumb2", (-0.090, 0.029, -0.018), 0.6)],
                   "touch": {k + n: 0 for k in ("thumb", "index", "middle", "ring", "pinky") for n in "012"} | {"index2": 1.0, "middle2": 0.8, "thumb2": 1.0, "web": 0.0, "heel": 0.0, "ball": 0.0, "roots": 0.0}, "elbow": (-0.30, -0.44, -0.28)},
        "l_mag": {"on": "mag", "at": (-0.012, -0.088, -0.176), "f": (0.60, 0.45, -0.66), "b": (-0.05, -0.84, -0.54), "stiff": 0.12, "push": (-0.10, 0.10, -0.06, 16, 28, -34),
                  "start": {"thumb": (-6, 6, 8, 40)}, "rest": {"thumb": (0, 10, 12, 40)}, "touch": {"index1": 0.9, "index2": 1.0, "index0": 0.5, "web": 0.4, "heel": 0.3},
                  "elbow": (-0.24, -0.46, -0.34)},
        # the same with the thumb down off its window
        "l_count": {"from": "l_mag", "on": "mag", "goals": [("thumb2", (-0.026, -0.086, -0.222), 1.0)], "start": {"thumb": (4, 8, 8, 20)}, "rest": {"thumb": (4, 8, 8, 20)}, "touch": {"thumb1": 0.4, "thumb2": 1.0}, "keep_start": True, "loose": 0.1},
        # the scope's dial between thumb and forefinger
        "l_dial": {"at": (-0.088, 0.090, -0.070), "f": (0.74, 0.44, -0.52), "b": (-0.62, 0.74, -0.26), "stiff": 0.12, "push": (0, 0.01, 0, 1, 2, -5),
                   "start": {"thumb": (0, 12, 12, 40), "index": (30, 36, 20), "middle": (40, 50, 28), "ring": (50, 58, 32), "pinky": (54, 60, 34)}, "rest": {"thumb": (0, 12, 12, 40), "index": (30, 36, 20), "middle": (40, 50, 28), "ring": (50, 58, 32), "pinky": (54, 60, 34)},
                   "goals": [("index2", (-0.036, 0.149, -0.089), 0.6), ("thumb2", (-0.036, 0.128, -0.089), 0.6)],
                   "touch": {"web": 0.0, "heel": 0.0, "ball": 0.0, "roots": 0.0, "index1": 0.0, "index2": 1.0, "middle0": 0.0, "middle1": 0.0, "middle2": 0.2, "ring0": 0.0, "ring1": 0.0, "ring2": 0.0, "pinky0": 0.0, "pinky1": 0.0, "pinky2": 0.0}, "elbow": (-0.28, -0.44, -0.34)},
    },
    # Velox: short and quick, the front hand close in with the first finger along the rail.
    "kestrel": {
        "model": "assets/models/weapons/kestrel_carbon.glb",
        "r_grip": {**R, "at": (0.022, -0.040, 0.024), "f": (0.30, -0.12, -0.93), "b": (0.92, 0.05, 0.30),
                   "goals": [("index2", (0.0, 0.006, -0.077), 0.6), ("web", (0.003, -0.026, 0.024), 0.5), ("thumb2", (-0.030, -0.032, -0.030), 0.4)],
                   "elbow": (0.24, -0.50, -0.14)},
        # fitted with the gas block run back, so that it never passes through a finger
        "l_support": {"moved": {"part_barrel": (0, 0, 0.022, 0, 0, 0)}, "at": (-0.020, 0.010, -0.203), "f": (0.74, 0.0, -0.67), "b": (-0.36, -0.86, -0.36), "stiff": 0.25, "hold": 0.6,
                      "start": {"index": (44, 70, 24), "middle": (32, 66, 28), "thumb": (10, -4, 0, 28)}, "rest": {"thumb": (-4, 8, 8, 25)}, "touch": {"index1": 0.9, "index2": 1.0, "index0": 0.5},
                      "elbow": (-0.26, -0.42, -0.34)},
        # the trigger finger off the trigger, along the receiver
        # and the forearm out of the magazine's way, on the far side of it
        "r_safe": {**R, "at": (0.024, -0.040, 0.026), "f": (-0.18, 0.06, -0.98), "b": (0.96, 0.18, -0.18), "stiff": 0.12, "push": (-0.14, 0.145, -0.17, 27, 41, -31),
                   "goals": [("index2", (0.030, 0.030, -0.080), 0.8), ("web", (0.003, -0.026, 0.024), 0.5), ("thumb2", (-0.026, -0.030, -0.026), 0.5)],
                   "start": {"index": (4, 8, 6, 6), "thumb": (0, 14, 14, 45)}, "rest": {"index": (6, 10, 6, 6), "thumb": (0, 14, 12, 45)}, "touch": {"index1": 0.6, "index2": 1.0},
                   "elbow": (0.30, -0.42, -0.58), "wrist": 0.5},
        "r_off": {"from": "r_grip", "goals": [("index2", (0.030, 0.030, -0.092), 1.0)], "start": {"index": (4, 8, 6, 6)}, "rest": {"index": (4, 8, 6, 6)}, "touch": {"index1": 0.6, "index2": 1.0},
                  "keep_start": True, "loose": 0.1},
        # the magazine sits behind the grip: taken from the left, thumb up its near side (tuned in the game's own view)
        "l_mag": {"on": "mag", "at": (-0.00905, -0.07669, 0.17657), "f": (0.5871, 0.6823, -0.4357), "b": (0.2753, -0.6744, -0.6851), **SOFT, "push": (-0.14, 0.145, -0.17, 27, 41, -31),
                  "angles": (19.1, 8.0, 9.8, 23.9, 17.4, 11.2, 26.5, 57.0, 39.1, 60.2, 14.4, 7.9, 83.2, 15.9, 9.8, -1.6, -12.7, -1.4, 12.9, 1.5), "elbow": (-0.22, -0.46, -0.3)},
        # the flat of the hand under it
        "l_slap": {"on": "mag", "at": (0.0, -0.090, 0.176), "f": (0.55, 0.20, -0.80), "b": (-0.10, -0.99, 0.0), "stiff": 0.3, "loose": 0.2, "push": (-0.14, 0.145, -0.17, 27, 41, -31),
                   "start": {"thumb": (-8, 0, 0, 20), "index": (4, 8, 6), "middle": (4, 8, 6), "ring": (6, 10, 6), "pinky": (8, 12, 8)}, "keep_start": True,
                   "touch": {k + n: 0 for k in ("thumb", "index", "middle", "ring", "pinky") for n in "012"}, "elbow": (-0.22, -0.46, -0.30)},
        # a fist coming down behind the bolt handle (tuned the same way)
        "l_smack": {"on": "bolt", "at": (-0.03909, 0.04284, -0.00622), "f": (0.4978, 0.4269, -0.755), "b": (-0.3159, -0.7214, -0.6162), **SOFT, "push": (-0.05, 0.05, -0.05, 8, 14, -16),
                    "angles": (23.6, -8.0, -8.0, 47.6, 62.0, 31.4, 70.2, 69.7, 38.1, 78.3, 85.8, 46.0, 76.8, 85.8, 46.4, -10.0, -11.9, 0.5, 1.2, -5.0), "elbow": (-0.32, -0.42, -0.18)},
        # two fingers hooked round the front of the gas block, to draw it back against its spring
        "l_gas": {"on": "barrel", "at": (-0.052, 0.050, -0.312), "f": (0.55, 0.15, -0.82), "b": (-0.80, -0.10, -0.55), "stiff": 0.3, "push": (-0.13, 0.125, -0.14, 19, 46, -36),
                    "goals": [("index2", (-0.014, 0.066, -0.353), 0.6), ("middle2", (-0.014, 0.046, -0.353), 0.6)],
                    "start": {"index": (30, 60, 30), "middle": (34, 60, 30), "ring": (50, 60, 30), "pinky": (56, 60, 30), "thumb": (0, 8, 8, 20)}, "elbow": (-0.28, -0.42, -0.34)},
        # the bolt handle between two hooked fingers and the thumb
        # (the others folded away: straight, they would run into the receiver as it is drawn)
        "l_handle": {"on": "bolt", "at": (-0.07444, 0.03977, -0.08835), "f": (0.7346, 0.349, -0.5819), "b": (-0.6754, 0.2944, -0.6761), **FAST, "push": (-0.05, 0.05, -0.05, 8, 14, -16),
                     "angles": (13.7, -1.5, 69.2, 36.2, 70.4, 15.8, 36.9, 101.7, 55.3, 49.1, 62.1, 13.3, 56.0, 25.3, 35.7, 39.8, -10.9, 7.0, -14.0, -1.2), "elbow": (-0.26, -0.42, -0.34)},
    },
    # Tormenta: a slab. The whole forearm under it, palm flat, fingers up the far side.
    "harrier": {
        "model": "assets/models/weapons/harrier_carbon.glb",
        "r_grip": {**R, "at": (0.022, -0.038, 0.020), "f": (0.30, -0.12, -0.93), "b": (0.92, 0.05, 0.30),
                   "goals": [("index2", (0.0, 0.002, -0.071), 0.6), ("web", (0.003, -0.024, 0.022), 0.5), ("thumb2", (-0.030, -0.034, -0.032), 0.4)],
                   "elbow": (0.27, -0.48, -0.10)},
        "l_support": {"at": (-0.0110, -0.0037, -0.2878), "f": (0.6178, 0.0768, -0.7826), "b": (-0.1283, -0.9720, -0.1966), "stiff": 4.0, "hold": 4.0,
                      "start": {"thumb": (2.4, -8, -8, 68), "index": (3.5, 11, 14.8, -6), "middle": (25.6, 28.4, 12.5, -3.6), "ring": (52.4, 2.3, 0, -13.4), "pinky": (75, 0, 0, 16)}, "keep_start": True, "loose": 2.0,
                      "touch": {"index1": 0.9, "index2": 1.0, "index0": 0.5}, "elbow": (-0.26, -0.52, -0.41)},
        "r_off": {"from": "r_grip", "goals": [("index2", (0.032, 0.030, -0.094), 1.0)], "start": {"index": (4, 8, 6, 6)}, "rest": {"index": (4, 8, 6, 6)}, "touch": {"index1": 0.6, "index2": 1.0},
                  "keep_start": True, "loose": 0.1, "elbow": (0.29, -0.65, -0.11)},      # the forearm out from under the stock
        # the bolt takes the whole arm: hooked from the front to haul it back ..
        "l_haul": {"on": "bolt", "turn": 0.4, "about": (-0.0904, 0.0280, 0.0040), "at": (-0.077, -0.019, 0.005), "f": (0.308, 0.772, -0.556), "b": (0.034, -0.593, -0.804), "stiff": 0.6, "hold": 0.12, "push": (-0.040, 0.036, 0.012, 7, 10, -28),
                   "start": {"thumb": (-2, 14, 6, 26), "index": (49, 83, 60, 5), "middle": (61, 79, 38, -4), "ring": (51, 70, 37, 1), "pinky": (52, 70, 38, 0)}, "keep_start": True, "loose": 0.05,
                   "goals": [("index1", (-0.092, 0.024, -0.016), 0.5), ("thumb2", (-0.110, 0.031, 0.008), 0.5)],
                   "touch": {k + n: 0 for k in ("thumb", "index", "middle", "ring", "pinky") for n in "012"} | {"index1": 0.8, "index2": 1.0, "middle1": 0.6, "middle2": 0.6, "thumb2": 0.8, "web": 0.2, "heel": 0.0, "ball": 0.0, "roots": 0.0}, "elbow": (-0.34, -0.44, -0.20)},
        # .. and the heel of the hand behind it to ram it home
        "l_ram": {"on": "bolt", "turn": 0.4, "about": (-0.0904, 0.0280, 0.0040), "at": (-0.055, 0.013, 0.050), "f": (0.326, 0.597, -0.733), "b": (0.238, -0.803, -0.547), "stiff": 0.6, "hold": 0.12, "push": (-0.043, 0.026, 0.0, 3, 9, -27),
                  "start": {"thumb": (-3, -8, 3, -10), "index": (34, 82, 35, 5), "middle": (58, 70, 38, 0), "ring": (74, 84, 46, 0), "pinky": (78, 86, 46, 0)}, "keep_start": True, "loose": 0.05,
                  "touch": {k + n: 0 for k in ("thumb", "index", "middle", "ring", "pinky") for n in "012"} | {"web": 1.6, "thumb1": 0.5, "index1": 0.5, "heel": 0.0, "ball": 0.0, "roots": 0.0}, "elbow": (-0.36, -0.42, -0.12)},
        # a box as big as the hand
        "l_mag": {"on": "mag", "at": (-0.012, -0.094, -0.178), "f": (0.60, 0.50, -0.62), "b": (0.05, -0.80, -0.60), "stiff": 0.12, "push": (-0.12, 0.11, -0.07, 14, 30, -34),
                  "start": {"thumb": (-6, 6, 8, 40)}, "rest": {"thumb": (0, 10, 12, 40)}, "touch": {"index1": 0.9, "index2": 1.0, "index0": 0.5, "web": 0.4, "heel": 0.3},
                  "elbow": (-0.24, -0.48, -0.34)},
        # the thermal's round hood, shut: the hand comes up on its near side with the fingers along it, clear of the bolt's knob, and
        # rolls round its fingertips a little less than the hood turns (solved with its forearm for the whole flip, and held as `l_support`)
        "l_hood": {"on": "thermal", "turn": 0.85, "about": (-0.0386, 0.1711, -0.2840), "at": (-0.0362, 0.1516, -0.1962), "f": (0.2264, 0.3525, -0.9080), "b": (-0.8812, 0.4713, -0.0368), "stiff": 4.0, "hold": 4.0, "push": (-0.094, 0.038, -0.018, 10, 12, -16),
                   "start": {"thumb": (15.2, 11, 38.5, -3.2), "index": (30, 0, 0, -11.5), "middle": (17.6, 9.3, 4.2, -7.9), "ring": (6.6, 0, 1.7, -14), "pinky": (10.4, 6.4, 1.9, 10.3)}, "keep_start": True, "loose": 2.0,
                   "touch": {"index1": 0.8, "index2": 1.0, "middle1": 0.8, "ring1": 0.6, "ring2": 0.8, "pinky1": 0.3, "pinky2": 0.5, "ball": 0.5, "heel": 0.0, "web": 0.4, "thumb1": 0.3, "thumb2": 0.7}, "elbow": (-0.093, -0.352, -0.588)},
        # hammered in with the heel of a half-closed fist
        "l_hammer": {"on": "mag", "at": (0.0, -0.106, -0.176), "f": (0.60, 0.34, -0.72), "b": (0.05, -0.92, -0.38), "stiff": 0.3, "loose": 0.2, "push": (-0.12, 0.11, -0.07, 14, 30, -34),
                     "start": {"thumb": (4, 20, 20, 20), "index": (40, 70, 40), "middle": (44, 74, 44), "ring": (48, 78, 46), "pinky": (50, 80, 46)}, "keep_start": True,
                     "touch": {**{k + n: 0 for k in ("thumb", "index", "middle", "ring", "pinky") for n in "012"}, "web": 0.0, "roots": 0.0, "heel": 1.5, "ball": 1.2}, "elbow": (-0.22, -0.50, -0.32)},
    },
}
