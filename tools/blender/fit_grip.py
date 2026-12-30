# Lays the hands on a weapon by measurement instead of by eye.
#
#   python3 tools/blender/fit_grip.py [weapon or hold ...]      reads holds.py, writes assets/models/hands/holds.json
#                                                               (and every holds_<name>.py beside it, into holds_<name>.json)
#
# The weapon is turned into a distance field (1.2 mm a cell). A hand is 6 numbers for where it is and 20 for its
# joints (the same 20 as HandRig.gd); all of them are moved until the web, the palm and every finger bone lie on the
# surface, nothing sinks in, the sleeve behind the wrist no more than the glove, and the joints stay near a natural pose.
# The second hand also sees the first.
# A hold can start `from` another one, and `push` says how a move holds the weapon at that moment (x y z, pitch yaw
# roll on top of the hip pose), so that the wrist is right for it. `moved`: parts of the weapon that are not at rest then
# ({"part_crane": (0, 0, 0, 0, 0, 100)}, as in a set's tables), `with`: a prop lying in the weapon ({"loader_shrike": the same}),
# `slid`: x y z it is taken away from there while the hand is laid on it.
# Weapon space: x right, y up, -z to the muzzle, metres. The left hand is solved as a right one in a mirrored world.
import sys, os, re, glob, json, struct
import numpy as np

HERE = os.path.dirname(os.path.abspath(__file__))
ROOT = os.path.dirname(os.path.dirname(HERE))
CELL = 0.0012
FINGERS = ["thumb", "index", "middle", "ring", "pinky"]
LIMIT = np.array([50, 55, 75] + [88, 104, 66] * 4, float)
BEND = 62.0                                       # degrees the wrist bends to let the sleeve head for the elbow (as in HandRig.gd)
# a hand at rest, fingers half closed: what a joint returns to when nothing holds it (degrees)
REST = np.array([8, 14, 14, 34, 42, 24, 38, 46, 26, 42, 48, 28, 46, 50, 30, 30, 0, 0, 0, 0], float)
SWING = np.array([0.0, 0.594, -0.804])            # the thumb's swing: straight out in front of the palm (as in HandRig.gd)
CT = {5120: np.int8, 5121: np.uint8, 5122: np.int16, 5123: np.uint16, 5125: np.uint32, 5126: np.float32}
NC = {"SCALAR": 1, "VEC2": 2, "VEC3": 3, "VEC4": 4, "MAT4": 16}


# ---- files ----------------------------------------------------------------------------------------------------------

class Glb:
    def __init__(self, path):
        b = open(path, "rb").read()
        k = struct.unpack("<I", b[12:16])[0]
        self.j = json.loads(b[20:20 + k])
        self.bin = b[20 + k + 8:]

    def acc(self, i):
        a = self.j["accessors"][i]
        v = self.j["bufferViews"][a["bufferView"]]
        t, n = CT[a["componentType"]], NC[a["type"]]
        o, size = v.get("byteOffset", 0) + a.get("byteOffset", 0), np.dtype(t).itemsize * n
        stride = v.get("byteStride", 0) or size
        raw = np.frombuffer(self.bin, np.uint8, stride * (a["count"] - 1) + size, o)
        rows = np.lib.stride_tricks.as_strided(raw, (a["count"], size), (stride, 1)).copy()
        r = rows.view(t).reshape(a["count"], n).astype(np.float64)
        return r / np.iinfo(t).max if a.get("normalized") else r

    def pose(self, name, moved={}):
        """A node's frame on the weapon, with whatever it hangs on, when a move has some parts elsewhere."""
        nodes = self.j["nodes"]
        up = {c: i for i, n in enumerate(nodes) for c in n.get("children", [])}
        i, m = next(i for i, n in enumerate(nodes) if n.get("name") == name), np.eye(4)
        while i is not None:
            t = place(moved.get(nodes[i].get("name", ""), (0,) * 6))
            t[:3, 3] += nodes[i].get("translation", [0, 0, 0])          # (parts are never turned at rest)
            m, i = t @ m, up.get(i)
        return m

    def where(self, name):
        return self.pose(name)[:3, 3]

    def triangles(self, skip=(), moved={}):
        out = []

        def walk(i, m):
            n = self.j["nodes"][i]
            if n.get("name", "") in skip:
                return
            t = np.eye(4)
            if "matrix" in n:
                t = np.array(n["matrix"]).reshape(4, 4).T
            else:
                t[:3, :3] = quat(n.get("rotation", [0, 0, 0, 1])) * np.array(n.get("scale", [1, 1, 1]))
                t[:3, 3] = n.get("translation", [0, 0, 0])
            m = m @ t @ place(moved.get(n.get("name", ""), (0,) * 6))
            if "mesh" in n:
                for p in self.j["meshes"][n["mesh"]]["primitives"]:
                    v = self.acc(p["attributes"]["POSITION"]) @ m[:3, :3].T + m[:3, 3]
                    out.append(v[self.acc(p["indices"]).astype(int).reshape(-1, 3)])
            for c in n.get("children", []):
                walk(c, m)
        for r in self.j["scenes"][self.j.get("scene", 0)]["nodes"]:
            walk(r, np.eye(4))
        return np.concatenate(out)


def quat(q):
    x, y, z, w = q
    return np.array([[1 - 2 * (y * y + z * z), 2 * (x * y - z * w), 2 * (x * z + y * w)],
                     [2 * (x * y + z * w), 1 - 2 * (x * x + z * z), 2 * (y * z - x * w)],
                     [2 * (x * z - y * w), 2 * (y * z + x * w), 1 - 2 * (x * x + y * y)]])


def turn(axis, a):
    c, s = np.cos(a), np.sin(a)
    x, y, z = axis
    k = np.array([[0, -z, y], [z, 0, -x], [-y, x, 0]])
    return np.eye(3) + s * k + (1 - c) * (k @ k)


def share(r, k):
    """as much as `k` of a turn"""
    a = np.arccos(np.clip((np.trace(r) - 1) / 2, -1, 1))
    return r if a < 1e-6 or k == 1 else turn(np.array([r[2, 1] - r[1, 2], r[0, 2] - r[2, 0], r[1, 0] - r[0, 1]]) / (2 * np.sin(a)), a * k)


def unit(v):
    v = np.asarray(v, float)
    return v / np.linalg.norm(v)


def place(q):
    """x y z metres, pitch yaw roll degrees (the engine's YXZ order) as a matrix."""
    m = np.eye(4)
    p, y, r = np.radians(q[3:])
    m[:3, :3] = turn([0, 1, 0], y) @ turn([1, 0, 0], p) @ turn([0, 0, 1], r)
    m[:3, 3] = q[:3]
    return m


# ---- distance to a solid --------------------------------------------------------------------------------------------

class Field:
    """Signed distance to a heap of triangles: negative inside (anything the outside air cannot reach)."""

    def __init__(self, tris, lo, hi, reach=0.03):
        self.lo = np.asarray(lo, float)
        self.n = np.ceil((np.asarray(hi) - self.lo) / CELL).astype(int) + 1
        wall = self._wall(tris[((tris.max(1) > self.lo) & (tris.min(1) < np.asarray(hi))).all(1)], self.lo, self.n, CELL)
        # What is outside is seen on the whole of it, coarsely: the box may cut a hollow thing open, and its inside is no air
        big = 0.003
        at = np.minimum(tris.reshape(-1, 3).min(0), self.lo) - 2 * big
        n = np.ceil((np.maximum(tris.reshape(-1, 3).max(0), hi) - at) / big).astype(int) + 3
        out = np.zeros(n, bool)
        out[[0, -1]] = out[:, [0, -1]] = out[:, :, [0, -1]] = True
        out = self._air(self._wall(tris, at, n, big), out)
        i, j, k = (np.round((self.lo[a] + np.arange(self.n[a]) * CELL - at[a]) / big).astype(int) for a in range(3))
        air = self._air(wall, out[np.ix_(i, j, k)])
        k = int(reach / CELL)

        def near(there):
            d = np.where(there, 0.0, 1e6).astype(np.float32)
            for ax in range(3):
                d = np.moveaxis(d, ax, 0)
                new = d.copy()
                for s in range(1, k + 1):
                    np.minimum(new[s:], d[:-s] + s * s, out=new[s:])
                    np.minimum(new[:-s], d[s:] + s * s, out=new[:-s])
                d = np.moveaxis(new, 0, ax)
            return np.minimum(np.sqrt(d), k) * CELL
        # (inside, how far it is to the air and not to the next wall: a drum has walls in it)
        self.d = np.where(air, np.maximum(near(wall) - CELL * 0.35, 0.0), CELL - near(air))
        self.solid = ~air

    @staticmethod
    def _wall(t, lo, n, cell):
        """The cells a heap of triangles runs through."""
        wall = np.zeros(n, bool)
        edge = np.maximum.reduce([np.linalg.norm(t[:, a] - t[:, b], axis=1) for a, b in ((0, 1), (1, 2), (2, 0))])
        steps = np.maximum(1, np.ceil(edge / (cell * 0.6))).astype(int)
        for s in np.unique(steps):
            q = t[steps == s]
            i, k = np.meshgrid(np.arange(s + 1), np.arange(s + 1), indexing="ij")
            ok = i + k <= s
            u, v = i[ok] / s, k[ok] / s
            for part in np.array_split(q, max(1, len(q) * len(u) // 2000000 + 1)):
                p = part[:, None, 0] * (1 - u - v)[None, :, None] + part[:, None, 1] * u[None, :, None] + part[:, None, 2] * v[None, :, None]
                c = np.round((p.reshape(-1, 3) - lo) / cell).astype(int)
                c = c[((c >= 0) & (c < n)).all(1)]
                wall[c[:, 0], c[:, 1], c[:, 2]] = True
        return wall

    @staticmethod
    def _air(wall, air):
        """Air spreads from where there is some until walls stop it."""
        air = air & ~wall
        while True:
            before = air.sum()
            for ax in range(3):
                for back in (False, True):
                    a, w = np.moveaxis(air, ax, 0), np.moveaxis(wall, ax, 0)
                    if back:
                        a, w = a[::-1], w[::-1]
                    i = np.arange(a.shape[0], dtype=np.int16)[:, None, None]
                    lw = np.maximum.accumulate(np.where(w, i, -1), 0)
                    la = np.maximum.accumulate(np.where(a, i, -1), 0)
                    a |= (la > lw) & ~w
            if air.sum() == before:
                return air

    def __call__(self, p):
        g = (p - self.lo) / CELL
        c = np.clip(g, 0, self.n - 1.001)
        i = c.astype(int)
        f = c - i
        v = 0.0
        for a in (0, 1):
            for b in (0, 1):
                for e in (0, 1):
                    w = (f[:, 0] if a else 1 - f[:, 0]) * (f[:, 1] if b else 1 - f[:, 1]) * (f[:, 2] if e else 1 - f[:, 2])
                    v = v + w * self.d[i[:, 0] + a, i[:, 1] + b, i[:, 2] + e]
        return v + np.linalg.norm(g - c, axis=1) * CELL


# ---- the hand -------------------------------------------------------------------------------------------------------

class Hand:
    def __init__(self):
        g = Glb(os.path.join(ROOT, "assets/models/hands/arm.glb"))
        r = json.load(open(os.path.join(ROOT, "assets/models/hands/hand_rig.json")))
        names = [g.j["nodes"][i]["name"] for i in g.j["skins"][0]["joints"]]
        v, nrm, jt, wt, tri, base = [], [], [], [], [], 0
        for m in g.j["meshes"]:
            for p in m["primitives"]:
                at = p["attributes"]
                v.append(g.acc(at["POSITION"]))
                nrm.append(g.acc(at["NORMAL"]))
                jt.append(g.acc(at["JOINTS_0"]).astype(int))
                wt.append(g.acc(at["WEIGHTS_0"]))
                tri.append(g.acc(p["indices"]).astype(int).reshape(-1, 3) + base)
                base += len(v[-1])
        self.v, self.nrm, self.jt, self.wt, self.tri = (np.concatenate(q) for q in (v, nrm, jt, wt, tri))
        self.wt /= self.wt.sum(1, keepdims=True)
        self.palm = np.array(r["palmAt"])
        self.wrist = np.array(r["wrist"])
        self.names = names
        self.seg = []                                # per finger: at, to, axis, side axis, back, radius, bone, half bone
        for f in FINGERS:
            rows = []
            for k, s in enumerate(r["fingers"][f]["segments"]):
                at, to, ax, back = np.array(s["at"]), np.array(s["to"]), unit(s["bend"]), unit(s["back"])
                aim = (self.palm + [-0.03, -0.03, 0.0] if f != "thumb" else self.palm + [0.0, -0.04, 0.02]) - to
                if (turn(ax, 0.3) @ (to - at) - (to - at)) @ aim < 0:
                    ax = -ax
                side = (SWING if f == "thumb" else back if f == "index" else -back) if k == 0 else None
                half = s["bone"] + "_half"
                rows.append(dict(at=at, to=to, axis=ax, side=side, back=back, r=s["radius"], bone=names.index(s["bone"]),
                                 half=names.index(half) if half in names else -1))
            self.seg.append(rows)
        self._zones()

    def _zones(self):
        """The points of the glove that matter: a thinned skin for sinking in, and the pads that should touch."""
        top = self.jt[np.arange(len(self.v)), self.wt.argmax(1)]
        glove = np.where(self.v[:, 1] < 0.062)[0]
        seen, keep = set(), []
        for i in glove:                                # one point every 5 mm is enough
            k = tuple(np.round(self.v[i] / 0.005).astype(int))
            if k not in seen:
                seen.add(k)
                keep.append(i)
        self.skin = np.array(keep)
        near = np.where((self.v[:, 1] > 0.062) & (self.v[:, 1] < 0.16))[0]
        self.sleeve = self.v[near[np.unique(np.round(self.v[near] / 0.010).astype(int), axis=0, return_index=True)[1]]] - self.wrist
        self.zone = {}
        for fi, f in enumerate(FINGERS):
            for k, s in enumerate(self.seg[fi]):
                own = (top == s["bone"]) | (top == s["half"])
                if f == "thumb" and k == 0:
                    continue
                along = (self.v - s["at"]) @ unit(s["to"] - s["at"]) / np.linalg.norm(s["to"] - s["at"])
                z = np.where(own & (self.nrm @ -s["back"] > 0.55) & (along > 0.2))[0]
                self.zone[f"{f}{k}"] = z
        palm = self.nrm @ np.array([-1.0, 0, 0]) > 0.35
        x, y, z = self.v.T
        def box(y0, y1, z0, z1):
            return np.where(palm & (y > y0) & (y < y1) & (z > z0) & (z < z1) & (x < 0.02))[0]
        self.zone["roots"] = box(-0.040, -0.016, -0.012, 0.050)          # the ridge under the fingers
        self.zone["heel"] = box(0.012, 0.042, 0.022, 0.050)              # little finger's side of the palm
        self.zone["ball"] = box(0.004, 0.036, -0.022, 0.018)             # the ball of the thumb
        web = np.linalg.norm(self.v - [0.008, -0.012, -0.030], axis=1)
        self.zone["web"] = np.where((web < 0.015) & (self.nrm @ unit([-0.6, -0.6, -0.5]) > 0.3))[0]
        self.use = np.unique(np.concatenate([self.skin] + list(self.zone.values())))
        back = np.full(len(self.v), -1)
        back[self.use] = np.arange(len(self.use))
        self.zone = {k: back[z] for k, z in self.zone.items()}
        self.skin = back[self.skin]
        self.w = np.zeros((len(self.use), len(self.names)))
        for k in range(self.jt.shape[1]):
            np.add.at(self.w, (np.arange(len(self.use)), self.jt[self.use, k]), self.wt[self.use, k])
        h = np.concatenate([self.v[self.use], np.ones((len(self.use), 1))], 1)
        self.h = h

    def moves(self, a):
        """What each bone does to the rest shape, for 20 angles in degrees, and the joints' places."""
        a = np.radians(a)
        d = {}
        pts = []
        for fi in range(5):
            t = np.eye(4)
            row = []
            for k, s in enumerate(self.seg[fi]):
                full, half = turn(s["axis"], a[fi * 3 + k]), turn(s["axis"], a[fi * 3 + k] / 2)
                if k == 0:
                    full, half = turn(s["side"], a[15 + fi]) @ full, turn(s["side"], a[15 + fi] / 2) @ half
                for m, b in ((half, s["half"]), (full, s["bone"])):
                    q = np.eye(4)
                    q[:3, :3] = m
                    q[:3, 3] = s["at"] - m @ s["at"]
                    if b >= 0:
                        d[b] = t @ q
                t = t @ q
                row.append(t[:3, :3] @ s["at"] + t[:3, 3])
            row.append(t[:3, :3] @ s["to"] + t[:3, 3])
            pts.append(row)
        return d, np.array(pts)

    def points(self, d):
        """The chosen points of the glove, in hand space."""
        m = np.tile(np.eye(4)[:3], (len(self.names), 1, 1))
        for b, q in d.items():
            m[b] = q[:3]
        return np.einsum("nij,nj->ni", np.tensordot(self.w, m, 1), self.h)

    def mesh(self, a):
        """Every point of the arm, posed, hand space (the forearm stays straight)."""
        d, _ = self.moves(a)
        h = np.concatenate([self.v, np.ones((len(self.v), 1))], 1)
        out = np.zeros_like(self.v)
        for k in range(self.jt.shape[1]):
            for b in np.unique(self.jt[:, k]):
                m = (self.jt[:, k] == b) & (self.wt[:, k] > 0)
                out[m] += self.wt[m, k][:, None] * (h[m] @ d[b][:3].T if b in d else self.v[m])
        return out


def frame(f, b):
    y = -unit(f)
    x = unit(np.asarray(b, float) - y * (np.asarray(b, float) @ y))
    return np.stack([x, y, np.cross(x, y)], 1)


# ---- fitting --------------------------------------------------------------------------------------------------------

TOUCH = {"web": 1.6, "ball": 0.6, "heel": 0.7, "roots": 1.0,
         "thumb1": 0.5, "thumb2": 0.8, "index0": 0.0, "index1": 0.0, "index2": 0.0,
         "middle0": 0.6, "middle1": 0.9, "middle2": 1.0, "ring0": 0.6, "ring1": 0.9, "ring2": 1.0, "pinky0": 0.5, "pinky1": 0.8, "pinky2": 0.9}
FREE = {"thumb0": 1, "thumb1": 1, "thumb2": 1}


def fit(hand, field, s, left, elbow=None, rounds=60, say=True):
    m = np.array([-1.0, 1, 1]) if left else np.ones(3)
    r0 = frame(np.array(s["f"]) * m, np.array(s["b"]) * m)
    o0 = np.array(s["at"]) * m - r0 @ hand.palm
    ang0 = np.array(s.get("angles", REST), float)
    for k, v in s.get("start", {}).items():
        i = FINGERS.index(k)
        ang0[i * 3:i * 3 + 3] = v[:3]
        if len(v) > 3:
            ang0[15 + i] = v[3]
    rest = ang0.copy() if s.get("keep_start") or "angles" in s else REST.copy()
    for k, v in s.get("rest", {}).items():
        i = FINGERS.index(k)
        rest[i * 3:i * 3 + 3] = v[:3]
        if len(v) > 3:
            rest[15 + i] = v[3]
    touch = dict(TOUCH)
    touch.update(s.get("touch", {}))
    lo = np.concatenate([[-1e9] * 6, np.zeros(15) - np.array([12, 8, 8] + [12, 0, 0] * 4), [-10, -14, -8, -14, -20]])
    hi = np.concatenate([[1e9] * 6, LIMIT, [68, 14, 8, 14, 20]])
    lo[6 + 3], lo[6 + 6], lo[6 + 9], lo[6 + 12] = -12, -8, -8, -8
    goals = [(k, np.array(p) * m, w) for k, p, w in s.get("goals", [])]
    stiff = s.get("stiff", 0.10)                       # mm for each degree the hand turns away from where it was laid
    dent = s.get("dent", 0.8)                          # mm the glove may give
    loose = s.get("loose", 0.022)                      # mm for each degree a joint leaves its rest

    def pose(x):
        r = turn(unit(x[3:6]), np.radians(np.linalg.norm(x[3:6]))) if np.linalg.norm(x[3:6]) > 1e-9 else np.eye(3)
        pivot = r0 @ hand.palm + o0
        rr = r @ r0
        return rr, pivot + x[:3] / 1000 - rr @ hand.palm

    def residual(x):
        rr, o = pose(x)
        a = x[6:]
        d, pts = hand.moves(a)
        p = hand.points(d)
        dist = field(p @ rr.T + o) * 1000
        out = [np.minimum(dist[hand.skin] + dent, 0) * 0.55]
        for k, z in hand.zone.items():
            w = touch.get(k, 0)
            if w and len(z):
                q = np.maximum(dist[z], -dent)
                near = -np.log(np.mean(np.exp(-(q - q.min()) / 1.5))) * 1.5 * 0.5 + q.min()   # nearest, leaning to more than one
                out.append([w * near / (1 + max(near, 0) / 25)])
        for k, g, w in goals:
            q = hand.palm if k == "palm" else p[hand.zone[k]].mean(0) if k in hand.zone and k[-1] not in "012" else pad(hand, pts, d, k)
            out.append(w * ((rr @ q + o) - g) * 1000)
        # the thumb and the fingers keep out of each other
        th = np.concatenate([np.linspace(pts[0, 1], pts[0, 2], 4), np.linspace(pts[0, 2], pts[0, 3], 4)])
        tr = np.repeat([hand.seg[0][1]["r"], hand.seg[0][2]["r"]], 4)
        for fi in range(1, 5):
            fs = np.concatenate([np.linspace(pts[fi, k], pts[fi, k + 1], 4) for k in range(3)])
            fr = np.repeat([hand.seg[fi][k]["r"] for k in range(3)], 4)
            gap = (np.linalg.norm(th[:, None] - fs[None], axis=2) - tr[:, None] - fr[None]) * 1000
            out.append([0.8 * min(gap.min() + 1.5, 0)])
        for fi in range(1, 4):                          # and so do neighbours
            for k in range(1, 4):
                gap = (np.linalg.norm(pts[fi, k] - pts[fi + 1, k]) - hand.seg[fi][min(k, 2)]["r"] - hand.seg[fi + 1][min(k, 2)]["r"]) * 1000
                out.append([0.5 * min(gap + 2.5, 0)])
        out.append(loose * (a - rest) * np.concatenate([np.ones(15), [0.6, 2, 2, 2, 2]]))
        for fi in range(1, 5):                          # the last joint follows the middle one
            out.append([0.05 * (a[fi * 3 + 2] - 0.55 * a[fi * 3 + 1])])
        out.append(stiff * x[3:6])
        if elbow is not None:
            to = rr.T @ unit(elbow - (rr @ hand.wrist + o))
            bent = np.degrees(np.arccos(np.clip(to[1], -1, 1)))
            out.append([s.get("wrist", 0.35) * max(0.0, bent - 22.0)])
            lie = turn(unit([to[2], 0, -to[0]]), np.radians(min(bent, BEND))) if bent > 0.1 else np.eye(3)
            out.append(np.minimum(field((hand.sleeve @ lie.T + hand.wrist) @ rr.T + o) * 1000 + dent, 0) * 0.3)
        out.append(s.get("hold", 0.05) * x[:3])
        return np.concatenate([np.atleast_1d(np.asarray(q, float)) for q in out])

    x = np.concatenate([np.zeros(6), ang0])
    lam = 1.0
    r = residual(x)
    cost = r @ r
    step = np.concatenate([[0.25] * 3, [0.25] * 3, [0.5] * 20])
    slow = 0
    for it in range(rounds):
        j = np.empty((len(r), len(x)))
        for i in range(len(x)):
            y = x.copy()
            h = step[i] if x[i] + step[i] <= hi[i] else -step[i]
            y[i] += h
            j[:, i] = (residual(y) - r) / h
        jj, g = j.T @ j, j.T @ r
        better = False
        for _ in range(8):
            dx = np.linalg.solve(jj + lam * np.diag(np.diag(jj) + 1e-3), -g)
            big = np.abs(dx).max()
            if big > 14:
                dx *= 14 / big
            y = np.clip(x + dx, lo, hi)
            q = residual(y)
            if q @ q < cost - 1e-9:
                gain = cost - q @ q
                x, r, cost = y, q, q @ q
                lam = max(lam * 0.4, 1e-4)
                better = True
                break
            lam *= 3
        slow = slow + 1 if better and gain < 8e-4 * cost else 0
        if not better or slow >= 4:
            break
    rr, o = pose(x)
    d, pts = hand.moves(x[6:])
    dist = field(hand.points(d) @ rr.T + o) * 1000
    out = dict(at=(rr @ hand.palm + o) * m, f=-rr[:, 1] * m, b=rr[:, 0] * m, curl=x[6:], r=rr, o=o, pts=pts)
    if say:
        deep = -min(0, dist[hand.skin].min())
        print(f"#   cost {cost:.1f} after {it + 1} rounds; deepest {deep:.1f} mm, moved {np.round(x[:3], 1)} mm, turned {np.round(x[3:6], 1)} deg")
        if elbow is not None:
            print(f"#   wrist bent {np.degrees(np.arccos(np.clip(rr[:, 1] @ unit(elbow - (rr @ hand.wrist + o)), -1, 1))):.0f} deg")
        print("#   touch (mm): " + "  ".join(f"{k} {dist[z].min():.1f}" for k, z in hand.zone.items() if len(z)))
    return out


def pad(hand, pts, d, k):
    """The middle of a finger pad ("index2") for these joints, hand space."""
    fi, n = FINGERS.index(k[:-1]), int(k[-1])
    s = hand.seg[fi][n]
    return pts[fi, n] * 0.4 + pts[fi, n + 1] * 0.6 - d[s["bone"]][:3, :3] @ s["back"] * s["r"]


def solid(hand, g):
    """A posed hand as triangles in the world it was solved in, closed at the wrist."""
    v = hand.mesh(g["curl"]) @ g["r"].T + g["o"]
    t = v[hand.tri[(hand.v[hand.tri][:, :, 1] < 0.075).all(1)]]
    n = 24
    ring = [hand.wrist + np.array([np.cos(q) * 0.034, 0.012, np.sin(q) * 0.040]) for q in np.linspace(0, 2 * np.pi, n + 1)]
    cap = np.array([[hand.wrist + [0, 0.012, 0], ring[i], ring[i + 1]] for i in range(n)]) @ g["r"].T + g["o"]
    return np.concatenate([t, cap])


KEEP = ("elbow", "on", "turn", "about", "cam", "ease_off")  # these go through as they are


def view(weapon):
    """hip, hip_rot and size of a weapon, as the game has them (WeaponDB.VIEW)."""
    row = re.search(r'^\t"%s": \{[^\n]*"hip": [^\n]*' % weapon, open(os.path.join(ROOT, "scripts/weapons/WeaponDB.gd")).read(), re.M).group(0)
    vec = lambda k: [float(q) for q in re.search(r'"%s": Vector3\(([^)]*)\)' % k, row).group(1).split(",")]
    size = re.search(r'"size": ([\d.]+)', row)
    return vec("hip"), vec("hip_rot"), float(size.group(1)) if size else 1.0


def main():
    hand = Hand()
    for src in sorted(glob.glob(os.path.join(HERE, "holds*.py"))):
        lay(src, hand, sys.argv[1:])


def lay(src, hand, want):
    ns = {}
    exec(open(src).read(), ns)
    path = os.path.join(ROOT, "assets/models/hands", os.path.basename(src)[:-3] + ".json")
    book = json.load(open(path)) if os.path.exists(path) else {}
    for w, spec in ns["HOLDS"].items():
        holds = [k for k in spec if isinstance(spec[k], dict)]
        names = [k for k in holds if not want or w in want or f"{w}.{k}" in want]
        if not names:
            continue
        hip, hip_rot, size = view(w)
        gun = Glb(os.path.join(ROOT, spec["model"]))
        tris = gun.triangles(spec.get("skip", ())) * size
        for k in names:
            s = dict(spec[k])
            if "from" in s:                                  # the same hand as in another hold, some of it moved
                g = book[w][s["from"]]
                s = {"at": g["at"], "f": g["f"], "b": g["b"], "angles": g["curl"], "elbow": g["elbow"], "stiff": 4.0, "hold": 4.0, **s}
            left = k.startswith("l_")
            m = np.array([-1.0, 1, 1]) if left else np.ones(3)
            c = np.array(s["at"]) * m
            box = np.array(s.get("box", [0.105, 0.105, 0.125]))
            t = tris
            if "moved" in s:
                t = gun.triangles(spec.get("skip", ()), s["moved"]) * size
            slid = np.array(s.get("slid", [0] * 3), float)
            for prop, q in s.get("with", {}).items():
                q = place(np.array(q, float) + [*slid, 0, 0, 0])
                t = np.concatenate([t, (Glb(os.path.join(ROOT, f"assets/models/weapons/{prop}.glb")).triangles() @ q[:3, :3].T + q[:3, 3]) * size])
            t = t * m
            if s.get("over"):                                # the other hand is there already: it is solid too
                g = book[w][s["over"]]
                r = frame(np.array(g["f"]), np.array(g["b"]))
                o = np.array(g["at"]) - r @ hand.palm
                t = np.concatenate([t, solid(hand, dict(curl=np.array(g["curl"], float), r=r, o=o)) * m])
            fld = Field(t, c - box, c + box)
            e = None
            if "elbow" in s:                                 # from the eye's space into the weapon's, as the move holds it then
                push = np.array(s.get("push", [0] * 6), float)
                p, y, r = np.radians(np.array(hip_rot) + push[3:])
                turned = turn([0, 1, 0], y) @ turn([1, 0, 0], p) @ turn([0, 0, 1], r)
                e = turned.T @ (np.array(s["elbow"]) - np.array(hip) - push[:3]) * m
            g = fit(hand, fld, s, left, e)
            print(f"# {w} {k}  at {np.round(g['at'] * 1000, 1)}  f {np.round(g['f'], 2)}  b {np.round(g['b'], 2)}\n#   curl {[int(round(a)) for a in g['curl']]}")
            if "moved" in s and "part_" + str(s.get("on")) in [n.get("name") for n in gun.j["nodes"]]:      # kept as it would be with the part at rest
                part = "part_" + s["on"]
                q = gun.pose(part, s["moved"]) @ np.linalg.inv(gun.pose(part))
                g["at"] = q[:3, :3].T @ (g["at"] - q[:3, 3] * size)
                r = share(q[:3, :3], s.get("turn", 1.0))
                g["f"], g["b"] = r.T @ g["f"], r.T @ g["b"]
            g["at"] = g["at"] - slid * size
            row = {"at": [round(float(q), 5) for q in g["at"]], "f": [round(float(q), 4) for q in g["f"]], "b": [round(float(q), 4) for q in g["b"]],
                   "curl": [round(float(q), 1) for q in g["curl"]]}
            row.update({q: s[q] for q in KEEP if q in s})
            book.setdefault(w, {})[k] = row
            with open(path, "w") as out:
                json.dump(book, out, indent=1)


if __name__ == "__main__":
    main()
