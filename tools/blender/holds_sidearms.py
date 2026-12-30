# The hands on the two other sidearms (as holds.py; fit_grip.py writes holds_sidearms.json from this).
import math
import numpy as np
from fit_grip import place
R = {"stiff": 0.25, "start": {"index": (10, 40, 20, 4), "thumb": (0, 14, 14, 45)}, "rest": {"index": (12, 46, 24, 0), "thumb": (0, 14, 12, 45)}}
OFF = {"start": {"index": (4, 8, 6, 6)}, "rest": {"index": (4, 8, 6, 6)}, "touch": {"index1": 0.6, "index2": 1.0}, "keep_start": True, "loose": 0.1}
NONE = {**{k + n: 0 for k in ("thumb", "index", "middle", "ring", "pinky") for n in "012"}, "web": 0, "roots": 0, "heel": 0, "ball": 0}


# ---- Estalo: size 1.0. Broken open, its chambers look up and back; what loads them is thought out as if it were shut.
OPEN = (0, 0, 0, -46, 0, 0)
HINGE = (0.0085, -0.1161)
C, S = math.cos(math.radians(-46)), math.sin(math.radians(-46))


def way(v):
    """a direction beside the shut barrel, for the open one"""
    return (v[0], v[1] * C - v[2] * S, v[1] * S + v[2] * C)


def at(v):
    x, y, z = way((v[0], v[1] - HINGE[0], v[2] - HINGE[1]))
    return (x, y + HINGE[0], z + HINGE[1])


# a pair of shells side by side: two fingers over them, the thumb under and behind
PAIR = {"thumb": (4, 16, 20, 40), "index": (30, 34, 18), "middle": (32, 36, 20), "ring": (44, 46, 26), "pinky": (50, 52, 28)}
LOADING = (-0.075, 0.034, 0.100, 6, 10, -6)

# ---- Fagulha: size 0.93. Its battery stands right behind the grip, so the right hand holds it from the side, the wrist out
# past the battery. Its left hand is thought out as the eye sees it: right, up, back.
SWUNG = (0, 0, 0, 0, 86, 0)
RACKING = (-0.070, 0.030, 0.060, 12, 10, 14)
LAID = (-0.105, 0.085, 0.050, 32, -14, 62)          # on its side in the left hand, the well up


def seen(v, push, hip=(2.0, 8.5, -7.0)):
    return tuple(place((0, 0, 0, *(np.array(push[3:]) + hip)))[:3, :3].T @ np.array(v, float))


# the grip as it is, but for the thumb reaching up over the back of the frame
THUMBED = {"at": (0.0175, -0.024, 0.026), "f": (0.22, -0.10, -0.97), "b": (0.95, 0.12, 0.22), "stiff": 0.25, "hold": 0.25, "push": (-0.115, 0.080, 0.050, 20, 42, -30),
           "start": {"thumb": (-4, 6, 10, 10), "index": (10, 34, 18, 4)}, "rest": {"thumb": (-4, 6, 10, 10), "index": (10, 34, 18, 4)},
           "touch": {"web": 0.5, "ball": 0.0, "heel": 0.3, "roots": 0.6, "thumb1": 0.0, "index1": 0.4, "index2": 0.6}, "elbow": (0.24, -0.42, -0.12)}

HOLDS = {
    "estalo": {
        "model": "assets/models/weapons/estalo_carbon.glb",
        "r_grip": {**R, "at": (0.020, -0.030, 0.024), "f": (0.30, -0.14, -0.93), "b": (0.92, 0.05, 0.30),
                   "goals": [("index2", (0.0, -0.0085, -0.0575), 0.6), ("web", (0.003, 0.0, 0.016), 0.5), ("thumb2", (-0.021, 0.006, -0.034), 0.4)],
                   "elbow": (0.24, -0.42, -0.12)},
        "l_support": {"over": "r_grip", "at": (-0.0193, -0.0560, -0.0115), "f": (0.44, 0.12, -0.89), "b": (-0.86, -0.24, -0.45), "stiff": 0.15,
                      "start": {"thumb": (-4, 6, 6, 10)}, "rest": {"thumb": (-4, 6, 8, 10)}, "touch": {"index1": 0.8, "index2": 0.8, "web": 0.0},
                      "goals": [("thumb2", (-0.024, 0.002, -0.066), 0.4)], "elbow": (-0.16, -0.42, -0.14)},
        "r_off": {"from": "r_grip", "goals": [("index2", (0.022, 0.012, -0.076), 1.0)], **OFF},
        # the thumb on the catch
        "r_latch": {"moved": {"part_latch": (0, 0, 0, 17, 0, 0)}, "at": (0.0175, -0.022, 0.026), "f": (0.16, -0.10, -0.98), "b": (0.95, 0.12, 0.20), "stiff": 0.25, "hold": 0.25, "push": (-0.03, 0.02, 0.04, 10, 6, -10),
                    "start": {"thumb": (-4, 6, 10, 10), "index": (6, 12, 8, 4)}, "rest": {"thumb": (-4, 6, 10, 10), "index": (6, 12, 8, 4)},
                    "goals": [("thumb2", (0.0, 0.060, -0.010), 0.9), ("index2", (0.023, 0.012, -0.072), 0.6)],
                    "touch": {"web": 0.5, "ball": 0.0, "heel": 0.3, "roots": 0.6, "thumb1": 0.0, "index1": 0.4, "index2": 0.8}, "elbow": (0.24, -0.42, -0.12)},
        # the thumb on the left hammer, drawn and down on its striker
        "r_ham": {**THUMBED, "goals": [("thumb2", (-0.014, 0.0665, -0.012), 0.9), ("index2", (0.010, -0.006, -0.066), 0.5)]},
        "r_ham_down": {**THUMBED, "moved": {"part_hammer_l": (0, 0, 0, -40, 0, 0)}, "goals": [("thumb2", (-0.014, 0.0705, -0.031), 0.9), ("index2", (0.010, -0.006, -0.066), 0.5)]},
        # two shells at the mouths of the chambers ..
        "l_load": {"moved": {"part_barrel": OPEN, "part_shells": (0, 0, 0.024, 0, 0, 0)}, "on": "shells", "at": at((-0.066, 0.074, -0.004)), "f": (0.80, 0.24, -0.55), "b": (-0.36, 0.90, -0.24), "stiff": 0.4, "wrist": 0.3, "push": LOADING,
                   "start": PAIR, "rest": PAIR,
                   "goals": [("index2", at((0.010, 0.055, -0.052)), 0.6), ("middle2", at((0.006, 0.055, -0.070)), 0.4), ("thumb2", at((-0.012, 0.033, -0.048)), 0.6)],
                   "touch": {**NONE, "index2": 1.0, "middle2": 0.8, "thumb2": 0.8}, "elbow": (-0.44, -0.27, -0.20)},
        # .. and the thumb behind them
        "l_push": {"moved": {"part_barrel": OPEN}, "on": "shells", "at": at((-0.066, 0.078, -0.012)), "f": (0.80, 0.24, -0.55), "b": (-0.36, 0.90, -0.24), "stiff": 0.4, "wrist": 0.3, "push": LOADING,
                   "start": {**PAIR, "thumb": (12, 26, 30, 38)}, "rest": {**PAIR, "thumb": (12, 26, 30, 38)},
                   "goals": [("thumb2", at((-0.002, 0.044, -0.062)), 0.9)], "touch": {**NONE, "index2": 0.5, "middle2": 0.4, "thumb2": 0.7}, "elbow": (-0.44, -0.27, -0.20)},
    },
    "fagulha": {
        "model": "assets/models/weapons/fagulha_carbon.glb",
        "r_grip": {**R, "at": (0.026, -0.046, 0.020), "f": (-0.25, 0.20, -0.94), "b": (0.95, 0.05, -0.25),
                   "goals": [("index2", (0.0, 0.0, -0.056), 0.6), ("web", (0.010, -0.014, 0.022), 0.3)], "elbow": (0.32, -0.46, -0.12)},
        "l_support": {"over": "r_grip", "at": (-0.037, -0.036, 0.002), "f": (0.50, -0.35, -0.79), "b": (-0.80, -0.20, -0.56), "stiff": 0.15,
                      "start": {"thumb": (-4, 6, 6, 10)}, "rest": {"thumb": (-4, 6, 8, 10)}, "touch": {"index1": 0.8, "index2": 0.8, "web": 0.0},
                      "goals": [("thumb2", (-0.025, 0.014, -0.068), 0.4)], "elbow": (-0.16, -0.42, -0.14)},
        "r_off": {"from": "r_grip", "goals": [("index2", (0.0225, 0.014, -0.078), 1.0)], **OFF},           # (under the rail, which opens over it)
        # over the lock on top, to rack it back
        "l_rack": {"on": "shroud", "at": tuple(np.array((0.0, 0.097, 0.043)) + seen((-0.052, 0.046, 0.010), RACKING)), "f": seen((0.78, -0.02, -0.62), RACKING), "b": seen((-0.20, 0.94, -0.26), RACKING), "stiff": 0.3, "wrist": 0.3, "push": RACKING,
                   "start": {"thumb": (4, 14, 16, 36), "index": (34, 40, 22), "middle": (36, 42, 24), "ring": (42, 48, 26), "pinky": (48, 52, 28)}, "rest": {"thumb": (4, 14, 16, 36), "index": (34, 40, 22), "middle": (36, 42, 24), "ring": (42, 48, 26), "pinky": (48, 52, 28)},
                   "goals": [("index2", (0.020, 0.093, 0.034), 0.6), ("middle2", (0.020, 0.093, 0.052), 0.4), ("thumb2", (-0.020, 0.093, 0.042), 0.6)],
                   "touch": {**NONE, "index2": 1.0, "middle2": 0.8, "thumb2": 0.8}, "elbow": (-0.40, -0.30, -0.18)},
        # the battery in the right hand, its flank in the palm, the thumb behind it: as it is pressed into the open well ..
        "r_core": {"moved": {"part_cell": SWUNG, "part_shroud": (0, 0, 0.014, 0, 0, 0)}, "on": "core", "at": (0.026, -0.092, 0.090), "f": (-0.10, 0.62, -0.78), "b": (0.98, 0.05, -0.10), "stiff": 0.3, "wrist": 0.3, "push": LAID,
                   "start": {"thumb": (0, 20, 24, 30), "index": (14, 18, 12), "middle": (14, 20, 12), "ring": (16, 22, 14), "pinky": (18, 24, 14)}, "keep_start": True,
                   "goals": [("thumb2", (-0.006, -0.060, 0.098), 0.6)], "touch": {"web": 0.2, "heel": 0.4, "ball": 0.4, "thumb2": 1.0}, "elbow": (0.36, -0.40, -0.10)},
        # .. and the flat of it on the shut door
        "r_slap": {"on": "cell", "turn": 0.3, "at": (0.030, -0.010, 0.108), "f": (-0.10, 0.25, -0.96), "b": (0.99, 0.05, -0.10), "stiff": 0.3, "loose": 0.10, "wrist": 0.3, "push": (-0.085, 0.045, 0.055, 18, -4, 44),
                   "start": {"thumb": (-6, 6, 6, 24), "index": (8, 12, 8), "middle": (8, 12, 8), "ring": (10, 14, 10), "pinky": (12, 16, 10)}, "keep_start": True, "elbow": (0.36, -0.38, -0.10)},
        # the left palm slapped up under the heel
        "l_tap": {"over": "r_off", "on": "core", "at": (-0.012, -0.122, 0.080), "f": (0.92, 0.05, -0.38), "b": (-0.10, -0.98, -0.16), "stiff": 0.3, "wrist": 0.3, "push": (-0.085, 0.105, 0.045, 20, 40, -24),
                  "start": {"thumb": (0, 8, 10, 24), "index": (10, 16, 10), "middle": (10, 16, 10), "ring": (12, 18, 12), "pinky": (14, 20, 14)}, "keep_start": True,
                  "touch": {"heel": 1.0, "ball": 1.0, "roots": 0.6, "web": 0.2}, "elbow": (-0.28, -0.46, -0.10)},
    },
}
