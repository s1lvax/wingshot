# Builds the first-person arm: a clean, bendable mesh wrapped round a dense sculpt, with the sculpt's detail baked on.
#
#   blender -b --factory-startup --disable-autoexec --python tools/blender/build_hand.py -- \
#       <sculpt.glb> <work dir> [stage]          stage: fit (mesh only), or all (bake and export too)
#
# sculpt.glb  the dense glove and sleeve (tools/tripo-ledger.md has its model id; undo the export's meshopt first)
# template    hands-src/hand_right.glb (MIT): a hand with rings of quads round every joint, and its skin weights
#
# Only the right arm is built. The game mirrors it for the left, so both arms share one mesh and one set of pictures.
#
# Space: "hand space", metres: fingers along -Y, back of the hand +X, thumb towards -Z. hand_rig.json, written beside
# the model, describes the skeleton in it: where each joint is, which way it bends, how thick each segment is.
import bpy, bmesh, json, math, os, struct, sys
import numpy as np
from mathutils import Vector, Matrix
from mathutils.bvhtree import BVHTree

argv = sys.argv[sys.argv.index('--') + 1:]
SCULPT, WORK = argv[0], argv[1]
STAGE = argv[2] if len(argv) > 2 else 'all'
HERE = os.path.dirname(os.path.abspath(__file__))
TEMPLATE = os.path.join(HERE, 'hands-src', 'hand_right.glb')
OUT = os.path.join(HERE, '..', '..', 'assets', 'models', 'hands')
os.makedirs(WORK, exist_ok=True)

FINGERS = ['index', 'middle', 'ring', 'pinky']
SCALE = 0.37                 # sculpt units to metres: wrist crease to middle fingertip 195 mm
SHIFT = np.array([0.010, 0.2300, -0.0050])       # puts the sculpt's palm where the old hand's was (hand space)


def B(v):
    """Hand space to Blender."""
    return Vector((v[0], -v[2], v[1]))


def W(v):
    """Blender back to hand space."""
    return (v[0], v[2], -v[1])


def from_sculpt(p):
    """Sculpt file space (fingers +Y, back +X, thumb +Z) to hand space."""
    p = np.asarray(p, float)
    return p * np.array([SCALE, -SCALE, -SCALE]) + SHIFT


def unit(v):
    v = np.asarray(v, float)
    return v / np.linalg.norm(v, axis=-1, keepdims=True)


def ease(a, b, x):
    t = np.clip((x - a) / (b - a), 0.0, 1.0)
    return t * t * (3 - 2 * t)


# ---------- the skeleton: joints read off the sculpt's own creases and knuckles (sculpt units: x, y, z) --------------
# Depth (x) is measured below from the surface itself; the third value here is only a first guess.

JOINTS = {
    'thumb': [(-0.010, 0.520, 0.050), (-0.030, 0.612, 0.116), (-0.042, 0.690, 0.157), (-0.045, 0.767, 0.190)],
    'index': [(0.040, 0.712, 0.040), (0.036, 0.822, 0.056), (0.026, 0.888, 0.064), (0.012, 0.964, 0.066)],
    'middle': [(0.040, 0.720, -0.027), (0.034, 0.838, -0.026), (0.026, 0.912, -0.028), (0.012, 1.000, -0.028)],
    'ring': [(0.036, 0.708, -0.086), (0.028, 0.822, -0.101), (0.018, 0.888, -0.110), (0.000, 0.974, -0.114)],
    'pinky': [(0.024, 0.682, -0.146), (0.010, 0.770, -0.171), (0.000, 0.820, -0.183), (-0.012, 0.893, -0.187)],
}
WRIST = (0.008, 0.492, -0.034)                    # where the hand turns on the arm
STUB = (0.010, 0.466, -0.036)                     # where the glove goes under the strap


# ---------- the sculpt, brought into hand space ------------------------------------------------------------------------

bpy.ops.wm.read_factory_settings(use_empty=True)
bpy.ops.import_scene.gltf(filepath=SCULPT)
high = next(o for o in bpy.context.scene.objects if o.type == 'MESH')
high.name = 'sculpt'
high.parent = None
hm = high.data
if hm.has_custom_normals:
    bpy.context.view_layer.objects.active = high
    bpy.ops.mesh.customdata_custom_splitnormals_clear()
STRAP_Y = 0.462                                   # the strap's upper edge in the sculpt
CUT_Y = 0.055                                     # the sleeve is used down to here, then goes on as its own mirror image
JOIN_Y = 0.305                                    # the other end of the piece of cloth that repeats
# into the sculpt's own space (fingers +Y), welded (the file splits points along its picture seams), and cut clean
# through at both ends of the piece of cloth that repeats, so the repeats meet edge to edge
bm = bmesh.new()
bm.from_mesh(hm)
bm.transform(Matrix(((1, 0, 0, 0), (0, 0, 1, 0), (0, -1, 0, 0), (0, 0, 0, 1))) @ high.matrix_world)
bmesh.ops.remove_doubles(bm, verts=bm.verts[:], dist=1e-6)
for y_ in (CUT_Y, JOIN_Y):
    bmesh.ops.bisect_plane(bm, geom=bm.verts[:] + bm.edges[:] + bm.faces[:], dist=1e-7, plane_co=(0, y_, 0), plane_no=(0, 1, 0))
bm.to_mesh(hm)
bm.free()
hm.shade_smooth()
hm.update()
n = len(hm.vertices)
raw = np.empty(n * 3, np.float32)
hm.vertices.foreach_get('co', raw)
file_xyz = raw.reshape(-1, 3).astype(float)
hs = from_sculpt(file_xyz)
nrm = np.empty(n * 3, np.float32)
hm.vertices.foreach_get('normal', nrm)
nrm = nrm.reshape(-1, 3) * np.array([1, -1, -1])             # hand space


def seg_param(p, a, b):
    d = b - a
    return ((p - a) @ d) / (d @ d)


# ---- the sculpt's hand is a little stubby and its wrist as thick as its sleeve: put human proportions on it --------

def centre_line():
    """Joint centres in hand space, each finger's put in the middle of the flesh by looking at the slice through it."""
    out = {}
    for f, pts in JOINTS.items():
        q = [from_sculpt(p) for p in pts]
        for k in (1, 2):
            axis = unit(q[k + 1] - q[k - 1])
            d = hs - q[k]
            near = np.abs(d @ axis) < 0.0012
            d = d[near]
            d = d - np.outer(d @ axis, axis)
            d = d[np.linalg.norm(d, axis=1) < 0.019]
            side = unit(np.cross(axis, [1.0, 0, 0]))
            back = np.cross(side, axis)
            u, v = d @ side, d @ back
            q[k] = q[k] + side * (u.min() + u.max()) / 2 + back * (v.min() + v.max()) / 2
        out[f] = q
    return out


joints = centre_line()

SLIM = {'thumb': (0.93, 0.92, 0.89), 'index': (0.89, 0.89, 0.83), 'middle': (0.88, 0.89, 0.83), 'ring': (0.88, 0.89, 0.83), 'pinky': (0.89, 0.90, 0.85)}   # first bone, middle joint, tip
TIP = {'thumb': 0.92, 'index': 0.86, 'middle': 0.88, 'ring': 0.86, 'pinky': 0.88}                                              # length of the last bone


def reshape(p):
    """Fingers slimmer towards the tip and their last joint shorter; the wrist drawn in; the sleeve less of a bell."""
    p = p.copy()
    # which finger a point belongs to: the nearest bone past the web
    best = np.full(len(p), 1e9)
    who = np.full(len(p), -1)
    for i, f in enumerate(joints):
        q = joints[f]
        for a, b in ((q[0] * 0.80 + q[1] * 0.20, q[1]), (q[1], q[2]), (q[2], q[3])):
            t = np.clip(seg_param(p, a, b), 0, 1)
            off = p - (a + np.outer(t, b - a))
            d = np.linalg.norm(off, axis=1)
            d = np.where((off * nrm).sum(1) < 0, d * 2.0, d)       # a wall that faces the bone is the next finger's
            m = d < best
            best[m], who[m] = d[m], i
    for i, f in enumerate(joints):
        q = joints[f]
        m = who == i
        c = p[m]
        l0 = np.linalg.norm(q[1] - q[0])
        t0 = seg_param(c, q[0], q[1])
        t1 = seg_param(c, q[1], q[2])
        t2 = seg_param(c, q[2], q[3])
        root, mid, tip = SLIM[f]
        k = 1 + (root - 1) * ease(0.12, 0.52, t0) + (mid - root) * ease(0.55, 1.0, t0) + (tip - mid) * ease(0.0, 1.35, t1)
        k = 1 + (k - 1) * (1 - ease(0.0165, 0.0215, best[m]))            # the finger only, not the web beside it
        # the bone's own line under each point
        foot = np.where((t1 < 0)[:, None], q[0] + np.outer(t0, q[1] - q[0]), np.where((t2 < 0)[:, None], q[1] + np.outer(t1, q[2] - q[1]), q[2] + np.outer(t2, q[3] - q[2])))
        c = foot + (c - foot) * k[:, None]
        past = np.clip(t2, 0, None)
        c = c - np.outer(past, q[3] - q[2]) * (1 - TIP[f])
        p[m] = c
    return p


def arm_centre(y):
    """The arm's middle line in sculpt units, by height."""
    ys = [0.0, 0.10, 0.20, 0.30, 0.38, 0.42, 0.46, 0.50, 0.56]
    xs = [0.002, 0.002, 0.005, 0.007, 0.012, 0.0125, 0.0115, 0.008, 0.004]
    zs = [-0.040, -0.038, -0.037, -0.037, -0.036, -0.0385, -0.037, -0.032, -0.028]
    return np.interp(y, ys, xs), np.interp(y, ys, zs)


# half widths of the finished arm in metres by distance down it from the strap's upper edge
ARM_D = [-0.030, -0.012, 0.000, 0.028, 0.045, 0.090, 0.150, 0.220, 0.300, 0.420]
ARM_R = [None, None, 0.0345, 0.0355, 0.0360, 0.0400, 0.0455, 0.0500, 0.0530, 0.0550]


def main_radius(y):
    """The sculpt's mean radius by height (sculpt units), smoothed: folds stay, the bell shape goes."""
    return np.interp(y, RAD_Y, RAD_R)


cx, cz = arm_centre(file_xyz[:, 1])
rad = np.hypot(file_xyz[:, 0] - cx, file_xyz[:, 2] - cz)
RAD_Y = np.arange(0.0, 0.57, 0.01)
RAD_R = np.array([np.median(rad[np.abs(file_xyz[:, 1] - y) < 0.012]) if y > 0.004 else 0 for y in RAD_Y])
RAD_R[0] = RAD_R[1]
ks = np.exp(-0.5 * (np.arange(-6, 7) / 2.6) ** 2)
low = RAD_Y < 0.375                               # smooth the cloth only: the strap's step stays a step
RAD_R[low] = np.convolve(np.pad(RAD_R[low], 6, 'edge'), ks / ks.sum(), 'valid')


def arm_shape(p_file, p_hand, down):
    """`down`: metres down the arm where a point ends up (it differs from its own height in the repeated sleeve)."""
    y = p_file[:, 1]
    ccx, ccz = arm_centre(y)
    dx, dz = (p_file[:, 0] - ccx) * SCALE, -(p_file[:, 2] - ccz) * SCALE
    want = np.interp(down, ARM_D[2:], ARM_R[2:])
    k_arm = want / (main_radius(y) * SCALE)
    # from the heel of the hand down to the strap the wrist draws in
    neck = ease(0.575, STRAP_Y + 0.004, y)
    k0 = ARM_R[2] / (main_radius(np.full_like(y, 0.45)) * SCALE)
    k = np.where(y > STRAP_Y, 1 + (k0 - 1) * neck, k_arm)
    kx = k * np.where(y > STRAP_Y, 1 - 0.05 * neck, 0.95)          # a wrist is flatter than it is wide
    move = np.stack([dx * (kx - 1), np.where(y > STRAP_Y, 0.0, from_sculpt((0, STRAP_Y, 0))[1] + down - from_sculpt(p_file)[:, 1]), dz * (k - 1)], 1)
    return p_hand + move * (y < 0.58)[:, None]


STRETCH = (1.22, 1.38)                            # each later length has longer folds than the one before


def twist(p, down):
    """The cloth winds slowly round the arm, so its repeats do not line up."""
    a = np.radians(64.0) * ease(0.10, 0.36, down)
    ccx, ccz = arm_centre(np.zeros(1))
    c = from_sculpt((ccx[0], 0.0, ccz[0]))
    dx, dz = p[:, 0] - c[0], p[:, 2] - c[2]
    return np.stack([c[0] + dx * np.cos(a) - dz * np.sin(a), p[:, 1], c[2] + dx * np.sin(a) + dz * np.cos(a)], 1)


down = (STRAP_Y - file_xyz[:, 1]) * SCALE
hs = reshape(hs)
hs = arm_shape(file_xyz, hs, np.maximum(down, 0))
m = down > 0.05
hs[m] = twist(hs[m], down[m])
for f in joints:                                  # the skeleton takes the same new proportions
    joints[f][3] = joints[f][2] + (joints[f][3] - joints[f][2]) * TIP[f]
wrist = from_sculpt(WRIST)
stub = from_sculpt(STUB)
arm_axis = np.array([0.0, 1.0, 0.0])


def write_back(mesh, p):
    co = np.stack([p[:, 0], -p[:, 2], p[:, 1]], 1).astype(np.float32)
    mesh.vertices.foreach_set('co', co.ravel())
    mesh.update()


high.matrix_world = Matrix.Identity(4)
write_back(hm, hs)

# the sleeve goes on past the hem: the same cloth mirrored, then again the right way round
sleeve_len = (STRAP_Y - CUT_Y) * SCALE


def sleeve_copy(name, flip, start):
    bm = bmesh.new()
    bm.from_mesh(hm)
    bm.verts.ensure_lookup_table()
    y = file_xyz[:, 1]
    keep = (y > CUT_Y - 1e-6) & (y < JOIN_Y + 1e-6)
    kill = [v for v, k in zip(bm.verts, keep) if not k]
    bmesh.ops.delete(bm, geom=kill, context='VERTS')
    me = bpy.data.meshes.new(name)
    bm.to_mesh(me)
    bm.free()
    fy = file_xyz[keep]
    d = start + ((fy[:, 1] - CUT_Y) * STRETCH[0] if flip else (JOIN_Y - fy[:, 1]) * STRETCH[1]) * SCALE
    p = twist(arm_shape(fy, from_sculpt(fy), d), d)
    write_back(me, p)
    if flip:
        me.flip_normals()
    me.shade_smooth()
    me.materials.append(hm.materials[0])
    o = bpy.data.objects.new(name, me)
    bpy.context.scene.collection.objects.link(o)
    return o


# trim the original at the cut, so the hem's edge and the inside of the sleeve are gone
bm = bmesh.new()
bm.from_mesh(hm)
bm.verts.ensure_lookup_table()
second = sleeve_len + (JOIN_Y - CUT_Y) * SCALE * STRETCH[0]
copies = [sleeve_copy('sleeve_b', True, sleeve_len), sleeve_copy('sleeve_c', False, second)]
inner = file_xyz[:, 1] < CUT_Y - 1e-6
# (the sculpt is closed: its hollow end is a floor inside the hem)
bmesh.ops.delete(bm, geom=[v for v, k in zip(bm.verts, inner) if k], context='VERTS')
bm.to_mesh(hm)
bm.free()
hm.shade_smooth()
ARM_LEN = second + (JOIN_Y - CUT_Y) * SCALE * STRETCH[1] - 0.002
print(f'[hand] sleeve {ARM_LEN * 1000:.0f} mm from the strap')



def stage(name):
    if STAGE == name:
        bpy.ops.wm.save_as_mainfile(filepath=os.path.join(WORK, name + '.blend'))
        sys.exit(0)


stage('shape')

# ---------- the template: the clean hand, its joints and its weights --------------------------------------------------

def read_joints(path):
    f = open(path, 'rb').read()
    k = struct.unpack('<I', f[12:16])[0]
    j = json.loads(f[20:20 + k])
    return {nd['name']: (np.array(nd['translation']), nd['rotation']) for nd in j['nodes'] if 'translation' in nd and 'rotation' in nd}


def qrot(q, v):
    x, y, z, w = q
    u, v = np.array([x, y, z]), np.asarray(v, float)
    return v + 2 * np.cross(u, np.cross(u, v) + w * v)


tj = read_joints(TEMPLATE)
CHAIN = {'thumb': ['thumb-metacarpal', 'thumb-phalanx-proximal', 'thumb-phalanx-distal', 'thumb-tip']}
for f in FINGERS:
    CHAIN[f] = [f'{f}-finger-phalanx-proximal', f'{f}-finger-phalanx-intermediate', f'{f}-finger-phalanx-distal', f'{f}-finger-tip']

before = set(bpy.data.objects)
bpy.ops.import_scene.gltf(filepath=TEMPLATE, merge_vertices=True)
new = [o for o in bpy.data.objects if o not in before]
t_arm = next(o for o in new if o.type == 'ARMATURE')
hand = next(o for o in new if o.type == 'MESH' and o.parent == t_arm)
hand.matrix_world = Matrix.Identity(4)
hand.parent = None
hand.modifiers.clear()
for o in new:
    if o is not hand:
        bpy.data.objects.remove(o, do_unlink=True)
hand.name = 'hand'
me = hand.data
if me.has_custom_normals:
    bpy.context.view_layer.objects.active = hand
    bpy.ops.mesh.customdata_custom_splitnormals_clear()
bm = bmesh.new()
bm.from_mesh(me)
bmesh.ops.remove_doubles(bm, verts=bm.verts[:], dist=1e-5)       # the file splits points along its picture seams
# triangles back into the quads they came from, and the stub's lid off
tuv = bm.loops.layers.uv.active
for e_ in bm.edges:
    if len(e_.link_loops) == 2:
        a, b_ = e_.link_loops
        e_.seam = (a[tuv].uv - b_.link_loop_next[tuv].uv).length > 1e-4 or (a.link_loop_next[tuv].uv - b_[tuv].uv).length > 1e-4
bmesh.ops.join_triangles(bm, faces=bm.faces[:], cmp_seam=True, angle_face_threshold=0.9, angle_shape_threshold=0.9)
lid = [f for f in bm.faces if W(f.calc_center_median())[1] > 0.066 and W(f.normal)[1] > 0.75]
bmesh.ops.delete(bm, geom=lid, context='FACES')
bm.to_mesh(me)
bm.free()


def read_co(mesh):
    a = np.empty(len(mesh.vertices) * 3, np.float32)
    mesh.vertices.foreach_get('co', a)
    a = a.reshape(-1, 3).astype(float)
    return np.stack([a[:, 0], a[:, 2], -a[:, 1]], 1)


def bvh_of(*objs):
    dg = bpy.context.evaluated_depsgraph_get()
    return [BVHTree.FromObject(o, dg) for o in objs]


bpy.context.view_layer.update()
t_bvh = bvh_of(hand)[0]
s_bvh = bvh_of(high)[0]


def ray(bvh, p, d, far):
    hit = bvh.ray_cast(B(p), B(d), far)
    return None if hit[0] is None else (np.array(W(hit[0])), np.array(W(hit[1])), hit[3])


# ---- landmarks: the same point on both hands ------------------------------------------------------------------------

src, dst = [], []
for f, names in CHAIN.items():
    n0, n1 = tj[names[2]][0], tj[names[3]][0]
    deep = np.linalg.norm(ray(t_bvh, n0, unit(n1 - n0), 0.08)[0] - n1)
    along = unit(joints[f][3] - joints[f][2])
    joints[f][3] = ray(s_bvh, joints[f][2], along, 0.08)[0] - along * deep

def pair(a, b):
    if a is not None and b is not None:
        src.append(np.asarray(a, float))
        dst.append(np.asarray(b, float))


def surface(bvh, p, d, far=0.05):
    h = ray(bvh, p, d, far)
    return None if h is None else h[0]


# where each finger bends round: the template says it for its own bones; carried over by the bone's own turn
frames = {}
for f, names in CHAIN.items():
    for k in range(4):
        a_t = tj[names[k]][0]
        a_s = joints[f][k]
        kk = min(k, 2)
        along_t = unit(tj[names[kk + 1]][0] - tj[names[kk]][0])
        along_s = unit(joints[f][kk + 1] - joints[f][kk])
        back_t = qrot(tj[names[kk]][1], (0, 1, 0))
        back_t = unit(back_t - along_t * (back_t @ along_t))
        if f == 'thumb':
            turn = np.array(Vector(along_t).rotation_difference(Vector(along_s)).to_matrix())
            back_s = turn @ back_t
        else:
            back_s = np.array([1.0, 0.0, 0.0])
        back_s = unit(back_s - along_s * (back_s @ along_s))
        side_t, side_s = np.cross(along_t, back_t), np.cross(along_s, back_s)
        frames[(f, k)] = (a_s, along_s, back_s, side_s)
        pair(a_t, a_s)
        for u in (back_t, -back_t):
            pair(surface(t_bvh, a_t, u), surface(s_bvh, a_s, back_s if u is back_t else -back_s))
        if k == 3:
            continue
        for sgn in (1, -1):
            if k == 0 and f != 'thumb' and not ((f == 'index' and sgn * side_t[2] < 0) or (f == 'pinky' and sgn * side_t[2] > 0)):
                continue                                      # the walls between the fingers are looked after further out
            if k == 0 and f == 'thumb':
                continue
            pair(surface(t_bvh, a_t, side_t * sgn), surface(s_bvh, a_s, side_s * sgn))
    # the very tip
    n0, n1 = tj[names[2]][0], tj[names[3]][0]
    pair(surface(t_bvh, n0, unit(n1 - n0)), surface(s_bvh, joints[f][2], unit(joints[f][3] - joints[f][2])))
# the wrist: where the hand turns, and the end that goes under the strap
tw = tj['wrist'][0]
ta = unit(np.array([0.10, 0.99, -0.02]))
t_end = tw + ta * 0.0165
for d in ((1, 0, 0), (-1, 0, 0), (0, 0, 1), (0, 0, -1)):
    d = np.array(d, float)
    pair(surface(t_bvh, tw, d), surface(s_bvh, wrist, d))
    pair(surface(t_bvh, t_end, d), stub + np.array([0, 0.0085, 0]) + d * np.array([0.0312, 0, 0.0330]))
pair(tw, wrist)
pair(t_end, stub + np.array([0, 0.0085, 0]))
# the hollow of the palm and the back over it
for t in (0.35, 0.7):
    for f in ('index', 'middle', 'ring', 'pinky'):
        a_t = tj[f'{f}-finger-metacarpal'][0] * (1 - t) + tj[CHAIN[f][0]][0] * t
        base = wrist + (joints[f][0] - wrist) * (0.30 if t < 0.5 else 0.68)
        for d in ((1, 0, 0), (-1, 0, 0)):
            pair(surface(t_bvh, a_t, np.array(d, float)), surface(s_bvh, base, np.array(d, float)))
src, dst = np.array(src), np.array(dst)
print(f'[hand] {len(src)} landmarks')


def rbf(src, dst, smooth=0.0):
    """A warp that carries every landmark to its partner and everything between them smoothly along."""
    m = len(src)
    K = np.linalg.norm(src[:, None] - src[None], axis=2) + np.eye(m) * smooth
    P = np.hstack([np.ones((m, 1)), src])
    A = np.block([[K, P], [P.T, np.zeros((4, 4))]])
    w = np.linalg.solve(A, np.vstack([dst, np.zeros((4, 3))]))

    def go(p):
        k = np.linalg.norm(p[:, None] - src[None], axis=2)
        return k @ w[:m] + np.hstack([np.ones((len(p), 1)), p]) @ w[m:]
    return go


warp = rbf(src, dst, 0.0008)
v = warp(read_co(me))

# ---- then the skin settles on the sculpt ----------------------------------------------------------------------------

def edges_of(mesh):
    e = np.empty(len(mesh.edges) * 2, np.int32)
    mesh.edges.foreach_get('vertices', e)
    return e.reshape(-1, 2)


def average(e, x, count):
    s_ = np.zeros_like(x)
    np.add.at(s_, e[:, 0], x[e[:, 1]])
    np.add.at(s_, e[:, 1], x[e[:, 0]])
    return s_ / count.reshape((-1,) + (1,) * (x.ndim - 1))


def normals_of(mesh, p):
    write_back(mesh, p)
    a = np.empty(len(mesh.vertices) * 3, np.float32)
    mesh.vertices.foreach_get('normal', a)
    a = a.reshape(-1, 3).astype(float)
    return np.stack([a[:, 0], a[:, 2], -a[:, 1]], 1)


CUFF = from_sculpt((0, 0.516, 0))[1]               # past this the glove is laid on a smoothed wrist: its loop and
RING_Y = np.arange(0.528, 0.4655, -0.005)          # gathers are pictures only, and its end goes in under the strap
RING_N = 40


def ring_map():
    r_ = np.zeros((len(RING_Y), RING_N))
    for i, y in enumerate(RING_Y):
        ccx, ccz = arm_centre(np.array([y]))
        c = from_sculpt((ccx[0], y, ccz[0]))
        for k in range(RING_N):
            a = 2 * math.pi * k / RING_N
            u = np.array([math.sin(a), 0, math.cos(a)])
            h = ray(s_bvh, c + u * 0.085, -u, 0.085)
            r_[i, k] = 0.085 - h[2] if h is not None else np.nan
    r_ = np.where(np.isnan(r_), np.nanmean(r_, axis=1, keepdims=True), r_)
    for _ in range(2):                                         # the pull loop goes, the wrist's shape stays
        w_ = np.concatenate([r_[:, -2:], r_, r_[:, :2]], 1)
        r_ = np.median(np.stack([w_[:, k:k + RING_N] for k in range(5)]), axis=0)
    for _ in range(3):
        r_ = 0.5 * r_ + 0.25 * np.roll(r_, 1, 1) + 0.25 * np.roll(r_, -1, 1)
        r_[1:-1] = 0.5 * r_[1:-1] + 0.25 * r_[:-2] + 0.25 * r_[2:]
    return r_


RING = ring_map()


def lay_wrist(v):
    y = (SHIFT[1] - v[:, 1]) / SCALE                           # height in the sculpt
    ccx, ccz = arm_centre(y)
    cx_, cz_ = ccx * SCALE + SHIFT[0], -ccz * SCALE + SHIFT[2]
    dx, dz = v[:, 0] - cx_, v[:, 2] - cz_
    a = np.arctan2(dx, dz) / (2 * math.pi) * RING_N % RING_N
    k0 = np.floor(a).astype(int) % RING_N
    t = a - np.floor(a)
    row = np.clip((RING_Y[0] - y) / 0.005, 0, len(RING_Y) - 1.001)
    i0 = row.astype(int)
    f_ = row - i0
    pick = lambda i: RING[i, k0] * (1 - t) + RING[i, (k0 + 1) % RING_N] * t
    r_ = pick(i0) * (1 - f_) + pick(i0 + 1) * f_
    r_ = r_ - 0.0016 * ease(0.474, 0.462, y)
    have = np.hypot(dx, dz)
    w_ = ease(0.530, 0.514, y)
    k = 1 + (r_ / np.maximum(have, 1e-6) - 1) * w_
    return np.stack([cx_ + dx * k, v[:, 1], cz_ + dz * k], 1)


def settle(mesh, v, rounds, reach, hold=None):
    e = edges_of(mesh)
    count = np.bincount(e.ravel(), minlength=len(v)).astype(float)
    for r in rounds:
        nrm_ = normals_of(mesh, v)
        move = np.zeros(len(v))
        ok = np.zeros(len(v))
        for i in range(len(v)):
            if v[i][1] > CUFF:
                continue
            best = None
            for sgn in (1, -1):
                h = ray(s_bvh, v[i] - nrm_[i] * sgn * 1e-5, nrm_[i] * sgn, reach)
                if h is not None and h[1] @ nrm_[i] > 0.15 and (best is None or h[2] < abs(best)):
                    best = h[2] * sgn
            if best is not None:
                move[i], ok[i] = best, 1.0
        # spread over those that found nothing, and even out
        val, w_ = move * ok, ok.copy()
        for _ in range(12):
            val, w_ = np.where(ok > 0, move, average(e, val, count)), np.where(ok > 0, 1.0, average(e, w_, count))
        d = np.where(w_ > 1e-6, val / np.maximum(w_, 1e-6), 0)
        for _ in range(r):
            d = 0.5 * d + 0.5 * average(e, d, count)
        d *= 1 - ease(CUFF - 0.006, CUFF, v[:, 1])
        v = v + nrm_ * d[:, None]
        # slide along the surface towards an even mesh
        lap = average(e, v, count) - v
        lap -= nrm_ * (lap * nrm_).sum(1)[:, None]
        slide = np.full(len(v), 0.25 if r else 0.0)
        if hold is not None:
            slide[hold] = 0
        v = lay_wrist(v + lap * slide[:, None])
    return v


bmh = bmesh.new()
bmh.from_mesh(me)
rim = np.array([q.is_boundary for q in bmh.verts])
bmh.free()
v = settle(me, v, [10, 8, 6, 4, 3, 2, 2, 1, 1, 0], 0.012, rim)
write_back(me, v)
me.shade_smooth()
stage('fit0')

# twice as many rings, laid on the sculpt again
sub = hand.modifiers.new('sub', 'SUBSURF')
sub.levels = 1
sub.uv_smooth = 'PRESERVE_BOUNDARIES'
sub.boundary_smooth = 'PRESERVE_CORNERS'
bpy.context.view_layer.objects.active = hand
bpy.ops.object.modifier_apply(modifier='sub')
v = read_co(me)
bmh = bmesh.new()
bmh.from_mesh(me)
rim = np.array([q.is_boundary for q in bmh.verts])
bmh.free()
v = settle(me, v, [2, 1, 0, 0], 0.006, rim)
write_back(me, v)
me.shade_smooth()
print(f'[hand] hand {len(me.vertices)} points, {sum(len(p.vertices) - 2 for p in me.polygons)} triangles')

# ---------- the strap and the sleeve: rings sampled straight off the sculpt -------------------------------------------

arm_bvh = [s_bvh] + bvh_of(*copies)
STRAP_TOP = from_sculpt((0, STRAP_Y, 0))[1]


def arm_mid(d):
    """The arm's middle, `d` metres down from the strap's upper edge."""
    ccx, ccz = arm_centre(np.array([STRAP_Y - d / SCALE]))
    w_ = float(ease(0.0, 0.06, d))
    ccx = ccx[0] * (1 - w_) + 0.003 * w_
    ccz = ccz[0] * (1 - w_) - 0.0385 * w_
    q = from_sculpt((ccx, 0, ccz))
    return np.array([q[0], STRAP_TOP + d, q[2]])


def skin_radius(d, a):
    c = arm_mid(d)
    u = np.array([math.sin(a), 0, math.cos(a)])               # 0 = little-finger side, 90 = back of the hand
    best = None
    for b_ in arm_bvh:
        h = ray(b_, c + u * 0.085, -u, 0.085)
        if h is not None and (best is None or 0.085 - h[2] > best):
            best = 0.085 - h[2]
    return best


def tube(name, rows, seg):
    """rows: (distance down the arm, fn(angle) -> radius). One seam down the little-finger side."""
    bm = bmesh.new()
    uv = bm.loops.layers.uv.new('UVMap')
    grid = []
    for d, fn in rows:
        c = arm_mid(d)
        rs = [fn(2 * math.pi * k / seg) for k in range(seg)]
        known = [r for r in rs if r is not None]
        rs = [r if r is not None else sum(known) / len(known) for r in rs]
        grid.append([bm.verts.new(B(c + np.array([math.sin(2 * math.pi * k / seg), 0, math.cos(2 * math.pi * k / seg)]) * rs[k])) for k in range(seg)])
    long = [0.0]
    for i in range(1, len(rows)):
        flat = 0.25 if abs(rows[i][0] - rows[i - 1][0]) < 0.0021 else 1.0       # a floor or a lip needs no picture
        long.append(long[-1] + (grid[i][0].co - grid[i - 1][0].co).length * flat)
    for i in range(len(rows) - 1):
        for k in range(seg):
            k1 = (k + 1) % seg
            f_ = bm.faces.new((grid[i][k], grid[i][k1], grid[i + 1][k1], grid[i + 1][k]))
            f_.smooth = True
            around = 2 * math.pi * 0.042 / seg
            for loop, (a, b_) in zip(f_.loops, ((k, i), (k + 1, i), (k + 1, i + 1), (k, i + 1))):
                loop[uv].uv = (a * around, long[b_])
    bm.normal_update()
    bm.faces.ensure_lookup_table()
    mid = bm.faces[seg * (len(rows) // 2)]                    # (a wall, not the floor)
    if (np.array(W(mid.calc_center_median())) - arm_mid(rows[len(rows) // 2][0])) @ np.array(W(mid.normal)) < 0:
        bmesh.ops.reverse_faces(bm, faces=bm.faces[:])
    mesh = bpy.data.meshes.new(name)
    bm.to_mesh(mesh)
    bm.free()
    o = bpy.data.objects.new(name, mesh)
    bpy.context.scene.collection.objects.link(o)
    return o


def at(d, less=0.0):
    return lambda a: (skin_radius(d, a) or 0.036) - less


# (the strap's mouth is closed by a dark floor: with the wrist bent no daylight shows between glove and strap)
strap = tube('strap', [(0.0085, lambda a: 0.0006), (0.0070, at(0.0040, 0.0120)), (0.0050, at(0.0040, 0.0045)), (0.0005, at(0.0030, 0.0009)), (0.0022, at(0.0030)), (0.0140, at(0.0140)), (0.0262, at(0.0255)), (0.0282, at(0.0255, 0.0009)), (0.0240, lambda a: 0.019)], 44)

# ---- a tight glove: the sculpt's hand is flatter and narrower from here on, the wrist most of all ---------------------

SLEEK_HAND, SLEEK_WRIST = (0.88, 0.93), (0.825, 0.835)       # thickness, width


def sleek(p):
    p = np.array(p, float)
    one = p.ndim == 1
    p = p.reshape(-1, 3)
    w_ = ease(0.022, 0.060, p[:, 1])
    c0, c1 = np.array([0.0150, 0.0040]), arm_mid(0.0)[[0, 2]]
    c = c0 * (1 - w_[:, None]) + c1 * w_[:, None]
    kx = SLEEK_HAND[0] + (SLEEK_WRIST[0] - SLEEK_HAND[0]) * w_
    kz = SLEEK_HAND[1] + (SLEEK_WRIST[1] - SLEEK_HAND[1]) * w_
    tight = 1 - 0.06 * ease(0.0575, 0.0600, p[:, 1])          # the strap pulls the wrist in
    kx, kz = kx * tight, kz * tight
    p[:, 0] = c[:, 0] + (p[:, 0] - c[:, 0]) * kx
    p[:, 2] = c[:, 1] + (p[:, 2] - c[:, 1]) * kz
    return p[0] if one else p


# ---- the sleeve: canvas with its folds laid by hand (sleeve.py), on the arm's line --------------------------------------

sys.path.insert(0, os.path.dirname(os.path.abspath(__file__)))
import sleeve as canvas
SLEEVE_AT = 0.0185                                # how far below the strap's upper edge the cloth begins
sc_, faces_ = canvas.points(420, 640)
q = np.hypot(sc_[:, 0], sc_[:, 2])
tuck = 0.0062 * (1 - ease(0.008, 0.020, sc_[:, 1]))          # its end goes in under the strap
sc_[:, 0] *= 1 - tuck / q
sc_[:, 2] *= 1 - tuck / q
mids = np.array([arm_mid(SLEEVE_AT + y_) for y_ in sc_[:, 1]])
me_ = bpy.data.meshes.new('cloth')
me_.from_pydata([tuple(B(p_)) for p_ in np.stack([mids[:, 0] + sc_[:, 0], mids[:, 1], mids[:, 2] + sc_[:, 2]], 1)], [], faces_.tolist())
cloth = bpy.data.objects.new('cloth', me_)
bpy.context.scene.collection.objects.link(cloth)
me_.shade_smooth()
p_ = me_.polygons[len(me_.polygons) // 2]
if np.array(W(p_.normal)) @ (np.array(W(p_.center)) - arm_mid(W(p_.center)[1] - STRAP_TOP)) < 0:
    me_.flip_normals()
for c_ in copies:                                 # the sculpt's own quilted sleeve is not used
    bpy.data.objects.remove(c_)
copies = [cloth]
arm_bvh = bvh_of(cloth)
ARM_LEN = SLEEVE_AT + sc_[:, 1].max() - 0.001


def cloth_at(d):
    # the mean of a few looks close by: the fine folds are the picture's work
    def go(a):
        r_ = [skin_radius(min(d + dd, ARM_LEN - 0.001), a + da) for dd, da in ((0, 0), (0.003, 0), (-0.003, 0), (0, 0.05), (0, -0.05)) if d + dd > SLEEVE_AT + 0.001]
        r_ = [q_ for q_ in r_ if q_ is not None]
        return sum(r_) / len(r_) if r_ else None
    return go


rows = [(SLEEVE_AT + 0.0025, cloth_at(SLEEVE_AT + 0.0025))]
d, step = 0.0290, 0.0068
while d < ARM_LEN - 0.004:
    rows.append((d, cloth_at(d)))
    d += step
    step = min(0.0098, step * 1.02)
rows.append((ARM_LEN, cloth_at(ARM_LEN - 0.002)))
rows.append((ARM_LEN, lambda a: 0.0006))
sleeve = tube('sleeve', rows, 44)
print(f'[hand] strap {sum(len(p.vertices) - 2 for p in strap.data.polygons)}, sleeve {sum(len(p.vertices) - 2 for p in sleeve.data.polygons)} triangles')

# ---------- the knuckle guard: a hard plate of its own, cut from the sculpt where its roughness says "shell" ---------

def picture(name_part):
    for m_ in hm.materials:
        for nd in m_.node_tree.nodes:
            if nd.type == 'TEX_IMAGE' and nd.image and nd.image.name.split('.')[0].endswith(name_part):
                w_, h_ = nd.image.size
                a = np.empty(w_ * h_ * 4, np.float32)
                nd.image.pixels.foreach_get(a)
                return a.reshape(h_, w_, 4)


GUARD = [(170, 262), (270, 222), (370, 205), (430, 222), (500, 225), (550, 200), (610, 162), (730, 163), (840, 178), (890, 215), (960, 245), (1040, 258),
         (1090, 248), (1135, 220), (1240, 245), (1330, 272), (1355, 295), (1400, 350), (1480, 378), (1560, 372), (1640, 412), (1700, 455), (1718, 490),
         (1735, 560), (1725, 640), (1700, 730), (1650, 822), (1560, 838), (1460, 848), (1390, 832), (1320, 838), (1262, 866), (1150, 862), (1050, 856),
         (1010, 825), (940, 808), (850, 800), (755, 820), (650, 803), (560, 790), (500, 752), (430, 728), (345, 718), (250, 690), (170, 650), (130, 600),
         (112, 520), (115, 420), (130, 340)]              # traced on a picture of the sculpt's back; (z, y) of the sculpt below
GUARD = np.array([(-(x_ - 571) / 6900, 0.70 - (y_ - 290) / 6920) for x_, y_ in GUARD])


def within(poly, x_, y_):
    out = np.zeros(len(x_), bool)
    for (x0, y0), (x1, y1) in zip(poly, np.roll(poly, -1, 0)):
        cross = (y0 > y_) != (y1 > y_)
        with np.errstate(divide='ignore', invalid='ignore'):
            out ^= cross & (x_ < (x1 - x0) * (y_ - y0) / (y1 - y0) + x0)
    return out


kept = file_xyz[~inner]
inside = (kept[:, 0] > 0.025) & within(GUARD, kept[:, 2], kept[:, 1])
gm = bmesh.new()
gm.from_mesh(hm)
gm.verts.ensure_lookup_table()
bmesh.ops.delete(gm, geom=[q for q, k in zip(gm.verts, inside) if not k], context='VERTS')
gmesh = bpy.data.meshes.new('guard')
gm.to_mesh(gmesh)
gm.free()
guard = bpy.data.objects.new('guard', gmesh)
bpy.context.scene.collection.objects.link(guard)
gmesh.materials.clear()
bpy.context.view_layer.objects.active = guard
bpy.ops.object.select_all(action='DESELECT')
guard.select_set(True)
dec = guard.modifiers.new('d', 'DECIMATE')
dec.ratio = 620.0 / max(1, len(gmesh.polygons))
bpy.ops.object.modifier_apply(modifier='d')
gm = bmesh.new()
gm.from_mesh(gmesh)
bmesh.ops.delete(gm, geom=[q for q in gm.verts if not q.link_faces], context='VERTS')
# its rim turns down into the glove
rim_e = [e_ for e_ in gm.edges if e_.is_boundary]
gm.normal_update()
res = bmesh.ops.extrude_edge_only(gm, edges=rim_e)
for q in [x for x in res['geom'] if isinstance(x, bmesh.types.BMVert)]:
    q.co += B((-0.0034, 0, 0))
bmesh.ops.recalc_face_normals(gm, faces=gm.faces[:])
if sum(W(f_.normal)[0] * f_.calc_area() for f_ in gm.faces) < 0:
    bmesh.ops.reverse_faces(gm, faces=gm.faces[:])
for ul in list(gm.loops.layers.uv):
    gm.loops.layers.uv.remove(ul)
uv = gm.loops.layers.uv.new('UVMap')
for f_ in gm.faces:
    f_.smooth = True
    for loop in f_.loops:
        q = W(loop.vert.co)
        loop[uv].uv = (q[2], q[1] + (q[0] - 0.05) * 0.35)
gm.to_mesh(gmesh)
gm.free()
gmesh.set_sharp_from_angle(angle=math.radians(46))
print(f'[hand] guard {len(gmesh.polygons)} faces from {int(inside.sum())} points of the sculpt')
# the glove dips under it
v = read_co(me)
g_bvh = bvh_of(guard)[0]
under = np.zeros(len(v))
for i in range(len(v)):
    if v[i][0] > 0.03 and -0.055 < v[i][1] < 0.02:
        hit = ray(g_bvh, v[i] - np.array([0.012, 0, 0]), (1.0, 0, 0), 0.03)
        under[i] = 0 if hit is None else 1
e = edges_of(me)
count = np.bincount(e.ravel(), minlength=len(v)).astype(float)
full = under.copy()
for _ in range(2):
    under = np.maximum(full, 0.5 * under + 0.5 * average(e, under, count))
v[:, 0] -= 0.0022 * under
write_back(me, sleek(v))
for o in (high, strap, guard):
    write_back(o.data, sleek(read_co(o.data)))
for f in joints:
    joints[f] = [sleek(q) for q in joints[f]]
wrist = sleek(wrist)
s_bvh = bvh_of(high)[0]
stage('fit')

# ---------- one mesh, one set of pictures -----------------------------------------------------------------------------

BONES = ['wrist'] + [f'{f}-finger-metacarpal' for f in ('ring', 'pinky')] + CHAIN['thumb'][:3] + [q for f in FINGERS for q in CHAIN[f][:3]]
HALF = CHAIN['thumb'][1:3] + [q for f in FINGERS for q in CHAIN[f][:3]]       # joints that get a bone turning half way
PARENT = {'wrist': None, 'thumb-metacarpal': 'wrist', 'forearm': None, 'forearm_mid': None, 'forearm_twist': None, 'wrist_half': None}
for f in ('ring', 'pinky'):
    PARENT[f'{f}-finger-metacarpal'] = 'wrist'
for f, names in CHAIN.items():
    for a, b_ in zip(names, names[1:3]):
        PARENT[b_] = a
    if f != 'thumb':
        PARENT[names[0]] = f'{f}-finger-metacarpal' if f in ('ring', 'pinky') else 'wrist'
for q in HALF:
    PARENT[q + '_half'] = PARENT[q]
ALL = BONES + [q + '_half' for q in HALF] + ['wrist_half', 'forearm_twist', 'forearm_mid', 'forearm']
col_of = {q: i for i, q in enumerate(ALL)}

# the hand: the template's weights, then half of every bend given to the half bones
gname = {g.index: g.name for g in hand.vertex_groups}
Wt = np.zeros((len(me.vertices), len(ALL)))
for q in me.vertices:
    for g in q.groups:
        nm = gname[g.group]
        if nm.endswith('-tip'):
            continue
        if nm not in col_of:
            nm = 'wrist'                                      # index and middle metacarpals do not move
        Wt[q.index, col_of[nm]] += g.weight
Wt /= np.maximum(Wt.sum(1, keepdims=True), 1e-9)
# the joints' blends even out along the skin
for _ in range(2):
    Wt = 0.6 * Wt + 0.4 * average(e, Wt, count)
v = read_co(me)
over = ease(wrist[1] - 0.011, wrist[1] + 0.0125, v[:, 1])
Wt *= 1 - over[:, None]
Wt[:, col_of['forearm_twist']] = over
palm_cols = [col_of['wrist'], col_of['ring-finger-metacarpal'], col_of['pinky-finger-metacarpal']]


def halve(parents, child, half):
    a, b_ = Wt[:, parents].sum(1), Wt[:, child].copy()
    h = 2 * np.minimum(a, b_)
    keep_a = np.where(a > 1e-6, np.maximum(a - b_, 0) / np.maximum(a, 1e-6), 0)
    Wt[:, parents] *= keep_a[:, None]
    Wt[:, child] = np.maximum(b_ - a, 0)
    Wt[:, half] += h


for q in HALF:
    halve(palm_cols if PARENT[q] in ('wrist', 'ring-finger-metacarpal', 'pinky-finger-metacarpal') else [col_of[PARENT[q]]], col_of[q], col_of[q + '_half'])
halve(palm_cols + [col_of['thumb-metacarpal']], col_of['forearm_twist'], col_of['wrist_half'])
keep4 = np.argsort(-Wt, axis=1)[:, 4:]
np.put_along_axis(Wt, keep4, 0, axis=1)
Wt /= Wt.sum(1, keepdims=True)


def set_weights(o, mat):
    o.vertex_groups.clear()
    for i, nm in enumerate(ALL):
        idx = np.nonzero(mat[:, i] > 0.002)[0]
        g = o.vertex_groups.new(name=nm)
        for k in idx:
            g.add([int(k)], float(mat[k, i]), 'REPLACE')


set_weights(hand, Wt)
q = (Wt[:, palm_cols].sum(1) > 0.8) & (normals_of(me, v)[:, 0] < -0.6)
Wt_palm = (v[q], normals_of(me, v)[q])

# The glove runs on inside the strap, down past its floor: a bent wrist must not open a view into the hollow glove.
b_strap = bvh_of(strap)[0]
bm = bmesh.new()
bm.from_mesh(me)
layer = bm.verts.layers.deform.verify()
own = hand.vertex_groups['forearm_twist'].index
top = sleek(np.array([0.0, STRAP_TOP, 0.0]))[1]
edge = [q for q in bm.edges if q.is_boundary]
for down, less in ((0.0045, 0.0048), (0.0110, 0.0062)):
    old = {q for e_ in edge for q in e_.verts}
    seam = {q for q in old if any(e_.seam for e_ in q.link_edges)}
    res = bmesh.ops.extrude_edge_only(bm, edges=edge)
    new = [q for q in res['geom'] if isinstance(q, bmesh.types.BMVert)]
    for q in new:
        x_, y_, z_ = W(q.co)
        d_ = max(down, y_ - top + 0.0025)
        c_ = sleek(arm_mid(d_))
        u_ = unit(np.array([x_ - c_[0], 0, z_ - c_[2]]))
        hit = ray(b_strap, c_ + u_ * 0.085, -u_, 0.085)
        r_ = (0.085 - hit[2] if hit is not None else 0.030) - less
        r_ = min(r_, math.hypot(x_ - c_[0], z_ - c_[2]))
        q.co = B(c_ + u_ * r_)
        q[layer].clear()
        q[layer][own] = 1.0
        for e_ in q.link_edges:
            if e_.other_vert(q) in seam:
                e_.seam = True
    for f_ in [q for q in res['geom'] if isinstance(q, bmesh.types.BMFace)]:
        f_.smooth = True
        f_.normal_update()
        m_ = np.array(W(f_.calc_center_median()))
        c_ = sleek(arm_mid(m_[1] - top))
        if np.array(W(f_.normal)) @ np.array([m_[0] - c_[0], 0, m_[2] - c_[2]]) < 0:
            f_.normal_flip()
    edge = [q for q in res['geom'] if isinstance(q, bmesh.types.BMEdge) and q.is_boundary]
bm.to_mesh(me)
bm.free()
print(f'[hand] glove edge {len(edge)} edges, strap top {top * 1000:.1f} mm')


def along_arm(o):
    d_ = read_co(o.data)[:, 1] - STRAP_TOP
    m_ = np.zeros((len(d_), len(ALL)))
    a, b_ = ease(0.045, 0.190, d_), ease(0.185, 0.340, d_)
    m_[:, col_of['forearm_twist']] = 1 - a
    m_[:, col_of['forearm_mid']] = a - b_
    m_[:, col_of['forearm']] = b_
    return m_


set_weights(strap, along_arm(strap))
set_weights(sleeve, along_arm(sleeve))
rigid = np.zeros((len(gmesh.vertices), len(ALL)))
rigid[:, 0] = 1
set_weights(guard, rigid)

# what each piece is, for the colours: red the sleeve, green the strap, blue the guard
for o, c_ in ((hand, (0, 0, 0, 1)), (sleeve, (1, 0, 0, 1)), (strap, (0, 1, 0, 1)), (guard, (0, 0, 1, 1))):
    while o.data.color_attributes:
        o.data.color_attributes.remove(o.data.color_attributes[0])
    a = o.data.color_attributes.new('Col', 'BYTE_COLOR', 'CORNER')
    tint = np.tile(np.array(c_, np.float32), (len(o.data.loops), 1))
    if o is strap:                                # (half green: the strap's inside, which the game keeps in the dark)
        rows_ = np.arange(len(o.data.loops)) // (4 * 44)
        tint[(rows_ < 3) | (rows_ == rows_.max())] = (0, 0.5, 0, 1)
    a.data.foreach_set('color', tint.ravel())
    o.data.materials.clear()
    if o.data.uv_layers:
        o.data.uv_layers[0].name = 'UVMap'

# the hand's two halves laid out again for its new shape, along the template's own seams
bpy.ops.object.select_all(action='DESELECT')
bpy.context.view_layer.objects.active = hand
hand.select_set(True)
bpy.ops.object.mode_set(mode='EDIT')
bpy.ops.mesh.select_all(action='SELECT')
bpy.ops.uv.select_all(action='SELECT')
bpy.ops.uv.unwrap(method='MINIMUM_STRETCH', iterations=60, no_flip=True, margin=0.002)
bpy.ops.object.mode_set(mode='OBJECT')


def density(o):
    """Picture lengths per metre, by area."""
    m_ = o.data
    m_.calc_loop_triangles()
    uvl = np.empty(len(m_.loops) * 2, np.float32)
    m_.uv_layers.active.data.foreach_get('uv', uvl)
    uvl = uvl.reshape(-1, 2)
    t_ = np.array([t.loops for t in m_.loop_triangles])
    a_, b_, c_ = uvl[t_[:, 0]], uvl[t_[:, 1]], uvl[t_[:, 2]]
    flat = np.abs((b_[:, 0] - a_[:, 0]) * (c_[:, 1] - a_[:, 1]) - (b_[:, 1] - a_[:, 1]) * (c_[:, 0] - a_[:, 0])).sum() / 2
    return math.sqrt(flat / sum(t.area for t in m_.loop_triangles)), uvl


for o, share in ((hand, 1.0), (guard, 1.0), (strap, 0.95), (sleeve, 0.60)):
    now, uvl = density(o)
    o.data.uv_layers.active.data.foreach_set('uv', (uvl * share / now).astype(np.float32).ravel())

bpy.ops.object.select_all(action='DESELECT')
for o in (sleeve, strap, guard, hand):
    o.select_set(True)
bpy.context.view_layer.objects.active = hand
bpy.ops.object.join()
hand.name = 'arm'
me = hand.data
bpy.ops.object.mode_set(mode='EDIT')
bpy.ops.mesh.select_all(action='SELECT')
bpy.ops.uv.select_all(action='SELECT')
bpy.ops.uv.pack_islands(rotate=True, margin_method='FRACTION', margin=0.004)
bpy.ops.object.mode_set(mode='OBJECT')
print(f'[hand] whole arm {len(me.vertices)} points, {sum(len(p.vertices) - 2 for p in me.polygons)} triangles, {density(hand)[0] * 2048 / 1000:.1f} dots a millimetre')
stage('uv')

# ---------- the skeleton ----------------------------------------------------------------------------------------------

arm_data = bpy.data.armatures.new('skeleton')
rig = bpy.data.objects.new('skeleton', arm_data)
bpy.context.scene.collection.objects.link(rig)
bpy.context.view_layer.objects.active = rig
bpy.ops.object.mode_set(mode='EDIT')
where = {'wrist': (wrist, joints['middle'][0]), 'wrist_half': (wrist, wrist + arm_axis * 0.02)}
for q, a, b_ in (('forearm_twist', 0.0, 0.14), ('forearm_mid', 0.14, 0.28), ('forearm', 0.28, ARM_LEN)):
    where[q] = (arm_mid(a), arm_mid(b_))
for f in ('ring', 'pinky'):
    where[f'{f}-finger-metacarpal'] = (wrist + (joints[f][0] - wrist) * 0.30, joints[f][0])
for f, names in CHAIN.items():
    for k in range(3):
        where[names[k]] = (joints[f][k], joints[f][k + 1])
for q in HALF:
    where[q + '_half'] = where[q]
for q in ALL:
    b_ = arm_data.edit_bones.new(q)
    b_.head, b_.tail = B(where[q][0]), B(where[q][1])
for q in ALL:
    if PARENT[q]:
        arm_data.edit_bones[q].parent = arm_data.edit_bones[PARENT[q]]
bpy.ops.object.mode_set(mode='OBJECT')
hand.parent = rig
mod = hand.modifiers.new('skin', 'ARMATURE')
mod.object = rig

# ---------- what the game needs to know about it -----------------------------------------------------------------------

old_bend = {}
for f, names in CHAIN.items():
    for k in range(3):
        a_t = unit(tj[names[k + 1]][0] - tj[names[k]][0])
        back = qrot(tj[names[k]][1], (0, 1, 0))
        a_s = unit(joints[f][k + 1] - joints[f][k])
        turn = np.array(Vector(a_t).rotation_difference(Vector(a_s)).to_matrix())
        back = turn @ back
        back = unit(back - a_s * (back @ a_s))
        old_bend[(f, k)] = (np.cross(a_s, back), back)


def fat(f, k):
    """Half the finger's thickness, palm to back, half way along a bone."""
    a, b_ = joints[f][k], joints[f][k + 1]
    m_ = a * 0.45 + b_ * 0.55
    back = old_bend[(f, k)][1]
    ins = [ray(s_bvh, m_, back * sg, 0.03) for sg in (1, -1)]
    ins = [h[2] for h in ins if h is not None]
    return sum(ins) / len(ins) if ins else 0.01


mid_hand = wrist + (sum(joints[f][0] for f in FINGERS) / 4 - wrist) * 0.60
hollow = ray(s_bvh, mid_hand, np.array([-1.0, 0, 0]), 0.05)[0]
out = {
    'space': 'right hand, metres: fingers along -Y, back of the hand +X, thumb side -Z; the left hand is this mirrored',
    'wrist': wrist.round(5).tolist(),
    'armAxis': arm_axis.tolist(),
    'armLength': round(ARM_LEN + STRAP_TOP - wrist[1], 4),
    'palmAt': hollow.round(5).tolist(),
    'bones': {q: {'parent': PARENT[q]} for q in ALL},
    'half': [q + '_half' for q in HALF],
    'fingers': {},
}
for f, names in CHAIN.items():
    out['fingers'][f] = {'segments': [{
        'bone': names[k], 'at': joints[f][k].round(5).tolist(), 'to': joints[f][k + 1].round(5).tolist(),
        'bend': old_bend[(f, k)][0].round(4).tolist(), 'back': old_bend[(f, k)][1].round(4).tolist(), 'radius': round(fat(f, k), 5)} for k in range(3)]}
# points all over the palm with the way out of it, for the check that nothing runs through the hand
ph, nh = Wt_palm
pick = [int(np.argmin(np.linalg.norm(ph - hollow, axis=1)))]
gap = np.linalg.norm(ph - ph[pick[0]], axis=1)
while len(pick) < 48:
    pick.append(int(np.argmax(gap)))
    gap = np.minimum(gap, np.linalg.norm(ph - ph[pick[-1]], axis=1))
out['palm'] = [{'at': ph[k].round(5).tolist(), 'out': nh[k].round(3).tolist()} for k in pick]
print('[hand] palm', out['palmAt'], ' finger radii mm', {f: [round(q['radius'] * 1000, 1) for q in d_['segments']] for f, d_ in out['fingers'].items()})
print('[hand] bones mm', {f: [round(float(np.linalg.norm(joints[f][k + 1] - joints[f][k])) * 1000) for k in range(3)] for f in joints}, ' hand', round(float(wrist[1] - v[:, 1].min()) * 1000))
stage('rig')

# ---------- the pictures ----------------------------------------------------------------------------------------------

SIZE = 2048
sc = bpy.context.scene
sc.render.engine = 'CYCLES'
try:
    prefs = bpy.context.preferences.addons['cycles'].preferences
    prefs.compute_device_type = 'HIP'
    prefs.get_devices()
    for d_ in prefs.devices:
        d_.use = d_.type == 'HIP'
    sc.cycles.device = 'GPU' if any(d_.use for d_ in prefs.devices) else 'CPU'
except Exception as e_:
    print('[hand] no graphics card for baking:', e_)
sc.cycles.use_denoising = False
if sc.world is None:
    sc.world = bpy.data.worlds.new('w')
sc.world.light_settings.distance = 0.02
bk = sc.render.bake
bk.use_selected_to_active = True
bk.cage_extrusion = 0.0040
bk.max_ray_distance = 0.0095
bk.margin = 14
bk.margin_type = 'EXTEND'
mat = bpy.data.materials.new('arm')
mat.use_nodes = True
nt = mat.node_tree
slot = nt.nodes.new('ShaderNodeTexImage')
me.materials.clear()
me.materials.append(mat)

hmat = hm.materials[0]
hn = hmat.node_tree
bsdf = next(q for q in hn.nodes if q.type == 'BSDF_PRINCIPLED')
end = next(q for q in hn.nodes if q.type == 'OUTPUT_MATERIAL')
emit = hn.nodes.new('ShaderNodeEmission')
tex = {}
for nd in hn.nodes:
    if nd.type == 'TEX_IMAGE' and nd.image:
        tex[nd.image.name.split('.')[0].rsplit('_', 1)[-1]] = nd
print('[hand] sculpt pictures', sorted(tex))


cm = bpy.data.materials.new('cloth')
cm.use_nodes = True
c_out = next(q for q in cm.node_tree.nodes if q.type == 'OUTPUT_MATERIAL')
c_bsdf = next(q for q in cm.node_tree.nodes if q.type == 'BSDF_PRINCIPLED')
c_emit = cm.node_tree.nodes.new('ShaderNodeEmission')
cloth.data.materials.append(cm)
PLAIN = {'base': (0.2, 0.2, 0.2, 1), 'rm': (0.0, 0.85, 0.0, 1)}


def bake(name, kind, source=None, samples=4, own=False, **kw):
    img = bpy.data.images.new(name, SIZE, SIZE, float_buffer=True, alpha=False)
    img.colorspace_settings.name = 'Non-Color'
    slot.image = img
    nt.nodes.active = slot
    sc.cycles.samples = samples
    if source is not None:
        hn.links.new(source, emit.inputs['Color'])
        hn.links.new(emit.outputs[0], end.inputs['Surface'])
        c_emit.inputs['Color'].default_value = PLAIN[name]
        cm.node_tree.links.new(c_emit.outputs[0], c_out.inputs['Surface'])
    else:
        hn.links.new(bsdf.outputs[0], end.inputs['Surface'])
        cm.node_tree.links.new(c_bsdf.outputs[0], c_out.inputs['Surface'])
    bpy.ops.object.select_all(action='DESELECT')
    bk.use_selected_to_active = not own
    if not own:
        for o in [high] + copies:
            o.select_set(True)
    hand.select_set(True)
    bpy.context.view_layer.objects.active = hand
    bpy.ops.object.bake(type=kind, **kw)
    a = np.empty(SIZE * SIZE * 4, np.float32)
    img.pixels.foreach_get(a)
    print(f'[hand] baked {name}')
    return a.reshape(SIZE, SIZE, 4)[:, :, :3].astype(np.float32)


mod.show_render = False
base = bake('base', 'EMIT', tex['basecolor'].outputs['Color'])
rm_ = bake('rm', 'EMIT', tex['rm'].outputs['Color'])
nrm_map = bake('normal', 'NORMAL', samples=16, normal_space='TANGENT')
occ = bake('ao', 'AO', samples=96)[:, :, 0]
# which piece each dot belongs to
attr = nt.nodes.new('ShaderNodeVertexColor')
attr.layer_name = 'Col'
em2 = nt.nodes.new('ShaderNodeEmission')
o2 = next(q for q in nt.nodes if q.type == 'OUTPUT_MATERIAL')
nt.links.new(attr.outputs['Color'], em2.inputs['Color'])
nt.links.new(em2.outputs[0], o2.inputs['Surface'])
piece = bake('piece', 'EMIT', own=True)


def places(of):
    '''Hand space under every dot of the picture that belongs to triangles picked by `of` (their first corner's colour).'''
    me.calc_loop_triangles()
    uvl = np.empty(len(me.loops) * 2, np.float32)
    me.uv_layers.active.data.foreach_get('uv', uvl)
    uvl = uvl.reshape(-1, 2) * SIZE - 0.5
    col = np.empty(len(me.loops) * 4, np.float32)
    me.color_attributes[0].data.foreach_get('color', col)
    pts = read_co(me)
    out_ = np.zeros((SIZE, SIZE, 3), np.float32)
    for t in me.loop_triangles:
        l0, l1, l2 = t.loops
        if col[l0 * 4 + of] < 0.5:
            continue
        a, b_, c_ = uvl[l0], uvl[l1], uvl[l2]
        x0, y0 = np.floor(np.minimum(np.minimum(a, b_), c_)).astype(int)
        x1, y1 = np.ceil(np.maximum(np.maximum(a, b_), c_)).astype(int) + 1
        gx, gy = np.meshgrid(np.arange(max(x0, 0), min(x1, SIZE)), np.arange(max(y0, 0), min(y1, SIZE)))
        den = (b_[1] - c_[1]) * (a[0] - c_[0]) + (c_[0] - b_[0]) * (a[1] - c_[1])
        if abs(den) < 1e-9 or not gx.size:
            continue
        u_ = ((b_[1] - c_[1]) * (gx - c_[0]) + (c_[0] - b_[0]) * (gy - c_[1])) / den
        v_ = ((c_[1] - a[1]) * (gx - c_[0]) + (a[0] - c_[0]) * (gy - c_[1])) / den
        w_ = 1 - u_ - v_
        ok = (u_ > -0.01) & (v_ > -0.01) & (w_ > -0.01)
        p0, p1, p2 = (pts[me.loops[l_].vertex_index] for l_ in (l0, l1, l2))
        out_[gy[ok], gx[ok]] = u_[ok, None] * p0 + v_[ok, None] * p1 + w_[ok, None] * p2
    return out_


where_ = places(0)                                            # for what is drawn on the sleeve
np.savez(os.path.join(WORK, 'bake.npz'), base=base, rm=rm_, normal=nrm_map, ao=occ, piece=piece, where=where_)
stage('bake')

# ---------- from the bake to the game's pictures ------------------------------------------------------------------------
# arm_detail  the sculpt's colour with each material's own middle tone divided out: the game multiplies its dyes by it
# arm_normal  the sculpt's relief
# arm_orm     R shade in the folds, G roughness, B on the sleeve: the stripe in the side's colour; on the glove: hard ribs

def step_(a, b_, x):
    t = np.clip((x - a) / (b_ - a), 0, 1)
    return t * t * (3 - 2 * t)


L = base @ np.array([0.2126, 0.7152, 0.0722], np.float32)
on = {'sleeve': piece[..., 0] > 0.5, 'strap': piece[..., 1] > 0.5, 'guard': piece[..., 2] > 0.5}
on['glove'] = ~(on['sleeve'] | on['strap'] | on['guard'])
hit = base.max(2) > 1e-4

# ---- drawn on the sleeve: a stitched hem, the stripe as a tape sewn on it, two felled seams along the arm ------------

px, py, pz = where_[..., 0], where_[..., 1], where_[..., 2]
dn = py - STRAP_TOP
mid0, mid1 = arm_mid(0.0), arm_mid(0.10)
wm = ease(0.0, 0.06, dn)
rx, rz = px - (mid0[0] * (1 - wm) + mid1[0] * wm), pz - (mid0[2] * (1 - wm) + mid1[2] * wm)
an = np.arctan2(rx / canvas.FLAT, rz)
rr = np.hypot(rx / canvas.FLAT, rz)
HEM = SLEEVE_AT + canvas.CUFF


def dashes(along, across, pitch=0.0036, wide=0.00042):
    '''One row of stitches: the thread's height 0..1 and the groove it pulls into the cloth.'''
    t = np.abs((along / pitch) % 1.0 - 0.5) * 2
    return np.exp(-(across / wide) ** 2) * step_(0.80, 0.58, t), np.exp(-(across / (wide * 2.3)) ** 2)


H = 0.0007 * step_(HEM + 0.0006, HEM - 0.0006, dn)
thread, groove = np.zeros_like(dn), np.zeros_like(dn)
for at_ in (0.0318, HEM - 0.0034):
    a_, b_ = dashes(an * 0.030, dn - at_)
    thread, groove = np.maximum(thread, a_), np.maximum(groove, b_)
TAPE = (0.0372, 0.0448)
stripe = on['sleeve'] * step_(TAPE[0] - 0.0002, TAPE[0] + 0.0002, dn) * step_(TAPE[1] + 0.0002, TAPE[1] - 0.0002, dn)
H += 0.00045 * stripe
for deg in (128, 308):
    ax_ = ((an - np.radians(deg) - 0.35 * step_(0.05, 0.40, dn) + np.pi) % (2 * np.pi) - np.pi) * rr
    below = step_(HEM - 0.0002, HEM + 0.0010, dn)
    H += 0.00050 * step_(0.0040, 0.0034, np.abs(ax_)) * below
    for side_ in (-0.0025, 0.0025):
        a_, b_ = dashes(dn, ax_ - side_)
        thread, groove = np.maximum(thread, a_ * below), np.maximum(groove, b_ * below)
H += 0.00040 * thread - 0.00042 * groove
S_ = on['sleeve']
S_ = S_ & (np.abs(where_).sum(2) > 1e-6)
near_ = S_[:-1, :-1] & S_[1:, :-1] & S_[:-1, 1:]
per_dot = np.median(np.linalg.norm(np.diff(where_, axis=1)[:-1][near_], axis=1))
print(f'[hand] sleeve {per_dot * 1000:.2f} mm a dot')
gu, gv = np.zeros_like(H), np.zeros_like(H)
solid = S_ & np.roll(S_, 1, 0) & np.roll(S_, -1, 0) & np.roll(S_, 1, 1) & np.roll(S_, -1, 1) & (np.abs(np.roll(dn, 1, 0) - np.roll(dn, -1, 0)) < 0.004) & (np.abs(np.roll(dn, 1, 1) - np.roll(dn, -1, 1)) < 0.004)
gu[solid] = ((np.roll(H, -1, 1) - np.roll(H, 1, 1)) / (2 * per_dot))[solid]
gv[solid] = ((np.roll(H, -1, 0) - np.roll(H, 1, 0)) / (2 * per_dot))[solid]
detail = np.ones_like(base)
for nm, m_ in on.items():
    q = m_ & hit & (stripe < 0.1)
    detail[m_] = base[m_] / np.median(base[q], axis=0)
grey = detail @ np.array([0.2126, 0.7152, 0.0722], np.float32)
detail = grey[..., None] + (detail - grey[..., None]) * 0.5
# the canvas: worn pale on the crests of its folds and along its edges, grimy by the cuff
crest = np.clip((rr - np.interp(dn - SLEEVE_AT, canvas.D, canvas.R)) / 0.005, -1, 1)
spots = canvas.wobble(21, an, dn, 0.05) * 0.5 + canvas.wobble(22, an, dn, 0.014) * 0.35
rag = 1 + 0.10 * crest + 0.07 * spots - 0.16 * step_(0.085, 0.045, dn) * (0.7 + 0.3 * spots) + 0.22 * np.exp(-((dn - HEM) / 0.0011) ** 2)
rag = rag * (1 - 0.34 * groove) * (1 + 0.42 * thread)
rag = np.where(stripe > 0.5, 1 + 0.10 * spots - 0.10 * groove, rag)
detail = np.clip(detail, 0.02, 4.0) ** 1.12
detail[S_] = np.clip(rag, 0.2, 2.0)[S_][:, None]
detail[~hit & on['strap']] = 0.4
detail[~hit & on['glove']] = 1.0
lin = np.clip(detail * 0.25, 0, 1)
detail8 = np.where(lin <= 0.0031308, 12.92 * lin, 1.055 * lin ** (1 / 2.4) - 0.055)
nn = nrm_map * 2 - 1
nn[S_] = nn[S_] - np.stack([gu, gv, np.zeros_like(gu)], 2)[S_] * np.maximum(nn[S_][:, 2:3], 0.2)
ok_ = np.where(on['guard'], step_(0.10, 0.30, nn[..., 2]), step_(0.30, 0.55, nn[..., 2]))[..., None]      # a ray that met the next finger says nothing
nn = nn * ok_ + np.array([0, 0, 1], np.float32) * (1 - ok_)
nn /= np.maximum(np.linalg.norm(nn, axis=2, keepdims=True), 1e-6)
ribs = on['glove'] * step_(0.60, 0.54, rm_[..., 1]) * step_(1.0, 1.07, base[..., 2] / (base[..., 1] + 0.001)) * hit      # the ribs are violet in the sculpt, worn leather is not
rm_[..., 1] = np.where(S_, 0.86 + 0.03 * spots - 0.10 * stripe - 0.08 * thread, rm_[..., 1])
orm = np.stack([np.where(hit, occ, np.where(on['glove'], 1.0, 0.2)), np.where(hit, rm_[..., 1], 0.7), np.maximum(stripe, ribs)], 2)
for nm, a in (('arm_detail', detail8), ('arm_normal', nn * 0.5 + 0.5), ('arm_orm', orm)):
    np.save(os.path.join(WORK, nm + '.npy'), (np.clip(a[::-1], 0, 1) * 255 + 0.5).astype(np.uint8))
import subprocess
subprocess.run(['python3', '-I', '-c', """
import sys, numpy as np
from PIL import Image
for n, q in (('arm_detail', 93), ('arm_normal', 95), ('arm_orm', 92)):
    Image.fromarray(np.load(f'{sys.argv[1]}/{n}.npy')).save(f'{sys.argv[2]}/{n}.jpg', quality=q, subsampling=0)
""", WORK, OUT], check=True)

# ---------- out --------------------------------------------------------------------------------------------------------

mod.show_render = True
for nd in list(nt.nodes):
    if nd not in (o2,):
        nt.nodes.remove(nd)
pb = nt.nodes.new('ShaderNodeBsdfPrincipled')
nt.links.new(pb.outputs[0], o2.inputs['Surface'])
json.dump(out, open(os.path.join(OUT, 'hand_rig.json'), 'w'), indent=1)
bpy.ops.object.select_all(action='DESELECT')
rig.select_set(True)
hand.select_set(True)
bpy.context.view_layer.objects.active = hand
bpy.ops.export_scene.gltf(filepath=os.path.join(OUT, 'arm.glb'), export_format='GLB', use_selection=True, export_yup=True, export_skins=True,
                          export_animations=False, export_image_format='NONE', export_vertex_color='ACTIVE', export_influence_nb=4)
print('[hand] written', {f: os.path.getsize(os.path.join(OUT, f)) // 1024 for f in ('arm.glb', 'arm_detail.jpg', 'arm_normal.jpg', 'arm_orm.jpg')}, 'kB')
stage('all')

