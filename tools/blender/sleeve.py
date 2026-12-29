# The jacket sleeve of the first-person arm, as a dense tube: canvas on a forearm, its folds laid one by one where a
# sleeve folds: stacked short ones pushed up behind the cuff, a few long ones dragged slantwise along the forearm, deep
# ones at the elbow. Used by build_hand.py (plain numpy, no Blender).
# Space: the arm's line runs along +Y from 0 (under the glove's strap) to LEN at the elbow; +X the back of the hand,
# -Z the thumb's side. Metres; angles from +Z towards +X.
import numpy as np

LEN = 0.402
CUFF = 0.036                                      # a doubled hem that does not fold
# half widths of the arm by distance from the start: a wrist, the swell of the forearm, the elbow
D = [0.0, 0.018, 0.036, 0.070, 0.110, 0.160, 0.220, 0.300, 0.402]
R = [0.0292, 0.0296, 0.0305, 0.0345, 0.0398, 0.0452, 0.0492, 0.0525, 0.0555]
FLAT = 0.94                                       # an arm is a little flatter than it is wide

# angle (deg), distance (mm), slant (deg from round the arm), half length, width, height, bow : mm
FOLDS = [
    # pushed up behind the cuff
    (95, 46, 9, 46, 6.0, 3.4, 5), (250, 49, -8, 44, 5.5, 3.2, -4), (20, 60, 16, 40, 6.5, 3.6, 5), (170, 63, 12, 42, 7.0, 3.8, 6),
    (300, 70, -14, 44, 7.0, 3.6, -5), (85, 79, 20, 46, 8.0, 4.0, 7), (215, 88, 15, 38, 7.5, 3.4, 4),
    # dragged along the forearm: slack hanging from the inside of the elbow
    (330, 112, 38, 66, 9.0, 4.0, 9), (120, 122, 44, 74, 10.0, 4.4, 10), (225, 146, 34, 60, 9.5, 3.8, -7), (40, 170, 47, 80, 11.0, 4.6, 9),
    (150, 196, 36, 62, 10.0, 3.6, -8), (290, 204, 42, 70, 11.0, 4.6, 8),
    # the elbow
    (75, 236, 24, 66, 12.0, 5.4, 9), (200, 252, 18, 70, 12.5, 5.6, -8), (330, 268, 26, 62, 12.0, 5.2, 9), (100, 290, 16, 76, 13.5, 6.4, 10),
    (240, 306, 21, 70, 13.0, 6.0, -9), (10, 326, 14, 66, 13.0, 6.0, 8), (150, 344, 22, 74, 13.5, 6.2, 9), (290, 366, 15, 70, 13.0, 5.6, -7), (60, 382, 18, 60, 12.0, 5.0, 6)]


def ease(a, b, x):
    t = np.clip((x - a) / (b - a), 0, 1)
    return t * t * (3 - 2 * t)


def wobble(seed, a, d, size, count=26):
    """Soft unevenness: a sum of a few waves round and along the arm."""
    rng = np.random.default_rng(seed)
    h = np.zeros_like(a)
    for _ in range(count):
        k, fy, ph = rng.integers(0, max(2, int(0.045 * 2 * np.pi / size))), rng.uniform(-1, 1) / size, rng.uniform(0, 2 * np.pi)
        h += np.sin(k * a + 2 * np.pi * fy * d + ph)
    return h / np.sqrt(count / 2)


def radius(a, d):
    """The cloth's distance from the arm's line at angle `a` (rad), `d` metres along."""
    r0 = np.interp(d, D, R)
    # the paths of the folds wander a little
    a1 = a + 0.10 * wobble(3, a, d, 0.11)
    d1 = d + 0.0032 * wobble(4, a, d, 0.09)
    up = np.zeros_like(a)
    down = np.zeros_like(a)
    for ang, at, slant, half, width, high, bow in FOLDS:
        x = ((a1 - np.radians(ang) + np.pi) % (2 * np.pi) - np.pi) * np.interp(at / 1000, D, R)
        y = d1 - at / 1000
        t = np.radians(slant)
        u = x * np.cos(t) + y * np.sin(t)
        v = -x * np.sin(t) + y * np.cos(t) - bow / 1000 * (u / (half / 1000)) ** 2
        s = np.abs(u) / (half / 1000)
        fade = 1 - ease(0.25, 1.0, s)
        w = width / 1000 * (0.62 + 0.36 * fade)
        # one flank steep and tucked under, the other running out softly
        ridge = np.where(v < 0, np.exp(-(v / (0.55 * w)) ** 2), np.exp(-(v / (1.15 * w)) ** 2))
        tuck = np.exp(-((v + 1.05 * w) / (0.50 * w)) ** 2)
        up = np.maximum(up, high / 1000 * ridge * fade) + 0.12 * np.minimum(up, high / 1000 * ridge * fade)
        down = np.maximum(down, 0.36 * high / 1000 * tuck * fade)
    loose = ease(CUFF - 0.002, CUFF + 0.016, d)
    slack = 0.0011 * wobble(5, a, d, 0.060) + 0.00035 * wobble(6, a, d, 0.020)
    pucker = 0.00045 * np.sin(a * 23 + 2.0 * np.sin(3 * a)) * np.exp(-((d - CUFF - 0.004) / 0.006) ** 2)
    return r0 + (up - down * (1 - np.clip(up / 0.003, 0, 1)) + slack) * loose + pucker


def points(seg, rows):
    a, d = np.meshgrid(np.linspace(0, 2 * np.pi, seg, endpoint=False), np.linspace(0, LEN, rows))
    r = radius(a, d)
    co = np.stack([r * np.sin(a) * FLAT, d, r * np.cos(a)], 2).reshape(-1, 3)
    i, k = np.meshgrid(np.arange(rows - 1), np.arange(seg), indexing='ij')
    k1 = (k + 1) % seg
    return co, np.stack([i * seg + k, i * seg + k1, (i + 1) * seg + k1, (i + 1) * seg + k], 2).reshape(-1, 4)


if __name__ == '__main__':
    import sys
    co, faces = points(int(sys.argv[2]), int(sys.argv[3]))
    np.savez(sys.argv[1], co=co, faces=faces)
