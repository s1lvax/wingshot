# WINGSHOT weapon kit, the Blender side: turns a set of Blender objects (the owner's revolver, or a rifle built by
# script) into game-ready parts: one mesh soup with exact normals, hidden faces dropped, one UV atlas, the node
# materials baked to textures, and a GLB with part and anchor nodes. Used by shrike.py and the rifle scripts.
# Everything here works in "file units" (whatever the source was modelled in) until export, because the source
# materials (noise scale, bump distance) are tuned to that scale.
import bpy, json, math, os, sys, time
import numpy as np
from mathutils import Vector, Matrix
from mathutils.bvhtree import BVHTree

T0 = time.time()


def log(*a):
    print(f'[kit {time.time() - T0:6.1f}s]', *a, flush=True)


# ---------------------------------------------------------------------------------------------------------------
# geometry as flat arrays
# ---------------------------------------------------------------------------------------------------------------
class Geo:
    """A polygon soup: positions `co` and source-object coordinates `oco` per vertex, `lv` (vertex of each corner),
    `ls` (first corner of each face) and `lt` (corners per face), per-face `mat` (index into `materials`), `part`
    (index into `parts`), `src` (index into `sources`, the object it came from) and `dens` (texel density
    multiplier), per-corner normals `cn` and, after unwrap(), per-corner `uv`."""

    def __init__(self):
        self.co = np.zeros((0, 3), np.float64); self.oco = np.zeros((0, 3), np.float32)
        self.lv = np.zeros(0, np.int32); self.ls = np.zeros(0, np.int32); self.lt = np.zeros(0, np.int32)
        self.mat = np.zeros(0, np.int32); self.part = np.zeros(0, np.int32); self.src = np.zeros(0, np.int32)
        self.dens = np.zeros(0, np.float32); self.cn = np.zeros((0, 3), np.float32); self.uv = None
        self.materials = []; self.parts = []; self.sources = []

    @property
    def nfaces(self):
        return len(self.ls)

    def face_of_corner(self):
        return np.repeat(np.arange(self.nfaces), self.lt)

    def tri_count(self, mask=None):
        lt = self.lt if mask is None else self.lt[mask]
        return int((lt - 2).sum())

    def subset(self, mask):
        """A new Geo with only the faces where mask is true (vertices compacted)."""
        g = Geo(); g.materials, g.parts, g.sources = self.materials, self.parts, self.sources
        cmask = np.repeat(mask, self.lt)
        lv = self.lv[cmask]
        used, inv = np.unique(lv, return_inverse=True)
        g.co, g.oco, g.lv = self.co[used], self.oco[used], inv.astype(np.int32)
        g.lt = self.lt[mask]; g.ls = np.concatenate([[0], np.cumsum(g.lt)[:-1]]).astype(np.int32) if mask.any() else np.zeros(0, np.int32)
        g.mat, g.part, g.src, g.dens = self.mat[mask], self.part[mask], self.src[mask], self.dens[mask]
        g.cn = self.cn[cmask]
        g.uv = self.uv[cmask] if self.uv is not None else None
        return g


def gather(entries):
    """entries: list of (object, part name, density multiplier). Evaluates modifiers and returns one Geo in world
    (file) coordinates with the exact corner normals the source renders with."""
    g = Geo()
    dg = bpy.context.evaluated_depsgraph_get()
    cos, ocos, lvs, lts, mats, parts, srcs, denss, cns = [], [], [], [], [], [], [], [], []
    base = 0
    for o, part, dens in entries:
        if part not in g.parts:
            g.parts.append(part)
        ev = o.evaluated_get(dg)
        me = ev.to_mesh()
        nv, nl, npo = len(me.vertices), len(me.loops), len(me.polygons)
        if npo == 0:
            ev.to_mesh_clear(); continue
        co = np.empty(nv * 3, np.float32); me.vertices.foreach_get('co', co); co = co.reshape(-1, 3)
        M = np.array(o.matrix_world, dtype=np.float64)
        wco = co.astype(np.float64) @ M[:3, :3].T + M[:3, 3]
        lv = np.empty(nl, np.int32); me.loops.foreach_get('vertex_index', lv)
        lt = np.empty(npo, np.int32); me.polygons.foreach_get('loop_total', lt)
        ls = np.empty(npo, np.int32); me.polygons.foreach_get('loop_start', ls)
        assert (ls == np.concatenate([[0], np.cumsum(lt)[:-1]])).all(), 'faces not stored in corner order: ' + o.name
        cn = np.empty(nl * 3, np.float32); me.corner_normals.foreach_get('vector', cn); cn = cn.reshape(-1, 3)
        N = np.linalg.inv(M[:3, :3]).T
        wcn = cn.astype(np.float64) @ N.T
        wcn /= np.maximum(np.linalg.norm(wcn, axis=1, keepdims=True), 1e-20)
        mi = np.empty(npo, np.int32); me.polygons.foreach_get('material_index', mi)
        slot = []
        for s in o.material_slots:
            name = s.material.name if s.material else None
            if name not in g.materials:
                g.materials.append(name)
            slot.append(g.materials.index(name))
        if not slot:
            if None not in g.materials:
                g.materials.append(None)
            slot = [g.materials.index(None)]
        gmi = np.array(slot, np.int32)[np.clip(mi, 0, len(slot) - 1)]
        if np.linalg.det(M[:3, :3]) < 0:  # a mirrored object: turn every face over so it still faces out
            idx = np.concatenate([np.arange(s, s + t)[::-1] for s, t in zip(ls, lt)])
            lv, wcn = lv[idx], wcn[idx]
        cos.append(wco); ocos.append(co); lvs.append(lv + base); lts.append(lt); mats.append(gmi)
        parts.append(np.full(npo, g.parts.index(part), np.int32)); srcs.append(np.full(npo, len(g.sources), np.int32))
        denss.append(np.full(npo, dens, np.float32)); cns.append(wcn.astype(np.float32))
        g.sources.append(o.name)
        base += nv
        ev.to_mesh_clear()
    g.co, g.oco, g.lv, g.lt = np.concatenate(cos), np.concatenate(ocos), np.concatenate(lvs), np.concatenate(lts)
    g.ls = np.concatenate([[0], np.cumsum(g.lt)[:-1]]).astype(np.int32)
    g.mat, g.part, g.src, g.dens, g.cn = np.concatenate(mats), np.concatenate(parts), np.concatenate(srcs), np.concatenate(denss), np.concatenate(cns)
    log(f'gathered {len(entries)} objects: {g.nfaces} faces, {g.tri_count()} triangles, {len(g.co)} vertices, parts {g.parts}')
    return g


def face_normals_centres(g):
    """Newell normals and corner-average centres of every face (works for n-gons)."""
    p = g.co[g.lv]
    foc = g.face_of_corner()
    nxt = np.arange(len(g.lv)) + 1
    last = g.ls + g.lt - 1
    nxt[last] = g.ls
    q = p[nxt]
    n = np.zeros((g.nfaces, 3))
    np.add.at(n, foc, np.stack([(p[:, 1] - q[:, 1]) * (p[:, 2] + q[:, 2]), (p[:, 2] - q[:, 2]) * (p[:, 0] + q[:, 0]), (p[:, 0] - q[:, 0]) * (p[:, 1] + q[:, 1])], 1))
    area = np.linalg.norm(n, axis=1) / 2
    n /= np.maximum(np.linalg.norm(n, axis=1, keepdims=True), 1e-30)
    c = np.zeros((g.nfaces, 3))
    np.add.at(c, foc, p)
    c /= g.lt[:, None]
    return n, c, area


def fix_winding(g):
    """Faces whose winding disagrees with their own corner normals are turned over (a source may shade right through
    custom normals and still be wound inside out, which a bake of occlusion or of tangent normals cannot survive)."""
    n, _, _ = face_normals_centres(g)
    foc = g.face_of_corner()
    mean = np.zeros((g.nfaces, 3)); np.add.at(mean, foc, g.cn)
    bad = np.nonzero((n * mean).sum(1) < 0)[0]
    if len(bad):
        idx = np.arange(len(g.lv))
        for f in bad:
            s_, t = g.ls[f], g.lt[f]
            idx[s_:s_ + t] = idx[s_:s_ + t][::-1]
        g.lv, g.cn = g.lv[idx], g.cn[idx]
        if g.uv is not None:
            g.uv = g.uv[idx]
    log(f'winding: {len(bad)} of {g.nfaces} faces turned over')
    return len(bad)


def triangulate(g, mask=None):
    """Fan triangles (corner indices) of the faces; returns (tri corner index array (n,3), face index per triangle)."""
    faces = np.arange(g.nfaces) if mask is None else np.nonzero(mask)[0]
    tris, tf = [], []
    for k in range(3, int(g.lt[faces].max()) + 1 if len(faces) else 3):
        f = faces[g.lt[faces] >= k]
        if not len(f):
            break
        tris.append(np.stack([g.ls[f], g.ls[f] + k - 2, g.ls[f] + k - 1], 1)); tf.append(f)
    return (np.concatenate(tris), np.concatenate(tf)) if tris else (np.zeros((0, 3), np.int64), np.zeros(0, np.int64))


def _cells(g, density, lo, hi):
    """For the visibility test every face gets a rectangle of its own: returns its size in texels (w, h) and where
    each corner sits inside it (0..1)."""
    P = g.co[g.lv]
    w = np.zeros(g.nfaces); h = np.zeros(g.nfaces)
    luv = np.zeros((len(g.lv), 2))
    nrm = lambda v: np.linalg.norm(v, axis=1)
    s = g.ls[g.lt == 3]
    if len(s):
        a, b, c = P[s], P[s + 1], P[s + 2]
        e = nrm(b - a)
        w[g.lt == 3] = e; h[g.lt == 3] = nrm(np.cross(b - a, c - a)) / np.maximum(e, 1e-12)
        luv[s + 1] = (1, 0); luv[s + 2] = (0, 1)
    s = g.ls[g.lt == 4]
    if len(s):
        a, b, c, d = P[s], P[s + 1], P[s + 2], P[s + 3]
        w[g.lt == 4] = np.maximum(nrm(b - a), nrm(c - d)); h[g.lt == 4] = np.maximum(nrm(d - a), nrm(c - b))
        luv[s + 1] = (1, 0); luv[s + 2] = (1, 1); luv[s + 3] = (0, 1)
    n, cen, _ = face_normals_centres(g)
    for f in np.nonzero(g.lt > 4)[0]:
        s0, t = g.ls[f], g.lt[f]
        p = P[s0:s0 + t]
        e = np.roll(p, -1, 0) - p
        u = e[np.argmax((e * e).sum(1))]; u = u / max(np.linalg.norm(u), 1e-20)
        v = np.cross(n[f], u)
        q = np.stack([(p - cen[f]) @ u, (p - cen[f]) @ v], 1)
        mn, ext = q.min(0), np.maximum(q.max(0) - q.min(0), 1e-12)
        w[f], h[f] = ext
        luv[s0:s0 + t] = (q - mn) / ext
    cw = np.clip(np.ceil(w * density), lo, hi).astype(np.int64); ch = np.clip(np.ceil(h * density), lo, hi).astype(np.int64)
    return cw, ch, luv


def _shelves(cw, ch, size):
    """Rows of rectangles, tallest first, one texel apart. Returns top-left corners or None if they do not fit."""
    order = np.argsort(-ch, kind='stable')
    x = y = row = 0
    pos = np.zeros((len(cw), 2), np.int64)
    for f in order:
        a, b = int(cw[f]), int(ch[f])
        if x + a > size:
            x = 0; y += row + 1; row = 0
        if y + b > size:
            return None
        pos[f] = (x, y); x += a + 1; row = max(row, b)
    return pos


def _plain_object(g, name, uv=None, mat=None):
    """Geometry only, every face flat: for tests that are about shape."""
    me = bpy.data.meshes.new(name)
    me.vertices.add(len(g.co)); me.vertices.foreach_set('co', g.co.astype(np.float32).ravel())
    me.loops.add(len(g.lv)); me.loops.foreach_set('vertex_index', g.lv)
    me.polygons.add(g.nfaces); me.polygons.foreach_set('loop_start', g.ls)
    me.polygons.foreach_set('use_smooth', np.zeros(g.nfaces, bool))
    me.update(calc_edges=True)
    if uv is not None:
        me.uv_layers.new(name='UVMap').data.foreach_set('uv', uv.astype(np.float32).ravel())
    if mat:
        me.materials.append(mat)
    ob = bpy.data.objects.new(name, me)
    bpy.context.scene.collection.objects.link(ob)
    return ob


def face_visibility(g, per_part=True, only=None, samples=48, size=4096, density=90.0):
    """How much open sky each face can see, 0 for none at all (the brightest spot on the face is what counts).
    Cycles does the looking: every tested face gets its own patch of a throwaway image and an occlusion bake with no
    distance limit fills it, jittered over the whole face and over all directions. per_part: only geometry of the
    same rigid part counts as cover, so a face that a moving part merely happens to cover is still 'seen'.
    only: test just these faces (the others still cover). Untested or unmeasurable faces come back as 1."""
    s = bpy.context.scene
    test = np.ones(g.nfaces, bool) if only is None else only.copy()
    _, _, area = face_normals_centres(g)
    seen = np.ones(g.nfaces, np.float32)
    seen[test & (area < 1e-12)] = 0.0            # nothing to see of a face without area
    test &= area >= 1e-12
    gt = g.subset(test)
    tf = np.nonzero(test)[0]
    d = density
    while True:
        cw, ch, luv = _cells(gt, d, 4, 384)
        pos = _shelves(cw, ch, size)
        if pos is not None:
            break
        d *= 0.85
    foc = gt.face_of_corner()
    uv = np.stack([(pos[foc, 0] + luv[:, 0] * cw[foc]) / size, 1 - (pos[foc, 1] + luv[:, 1] * ch[foc]) / size], 1)
    ids = np.full((size, size), -1, np.int32)
    for f in range(gt.nfaces):
        x, y = pos[f]
        ids[y:y + ch[f], x:x + cw[f]] = f
    log(f'visibility: {gt.nfaces} faces, {int((ids >= 0).sum()) / 1e6:.1f} M texels at {d:.0f} per unit, {samples} samples')
    mat = bpy.data.materials.new('_vis'); mat.use_nodes = True
    keep = {o: o.hide_render for o in s.objects}
    for o in s.objects:
        o.hide_render = True
    old_dist = s.world.light_settings.distance
    s.world.light_settings.distance = 1e5
    bk = Baker(size, samples)
    made = []
    groups = [(gt.part == pi, g.part == pi) for pi in range(len(g.parts))] if per_part else [(np.ones(gt.nfaces, bool), np.ones(g.nfaces, bool))]
    # the baked object holds all tested faces (their UVs address the image); per group the others are parked far away
    for tm, gm in groups:
        if not tm.any():
            continue
        sub = gt.subset(tm)
        ob = _plain_object(sub, '_vis_test', uv=uv[np.repeat(tm, gt.lt)], mat=mat)
        rest = g.subset(gm & ~test)
        cover = _plain_object(rest, '_vis_cover', mat=mat) if rest.nfaces else None
        made += [ob] + ([cover] if cover else [])
        bk.run([ob], 'AO', clear=False)
        ob.hide_render = True
        if cover:
            cover.hide_render = True
    px = _pixels(bk.image)
    ok = (ids >= 0) & (px[..., 3] > 0)
    best = np.full(gt.nfaces, -1.0, np.float32)
    np.maximum.at(best, ids[ok], px[..., 0][ok])
    seen[tf[best >= 0]] = best[best >= 0]
    log(f'visibility: {int((best < 0).sum())} faces got no texel (kept), {int((best == 0).sum())} see nothing')
    bk.free()
    for ob in made:
        me = ob.data; bpy.data.objects.remove(ob); bpy.data.meshes.remove(me)
    bpy.data.materials.remove(mat)
    s.world.light_settings.distance = old_dist
    for o, hdn in keep.items():
        try:
            o.hide_render = hdn
        except ReferenceError:
            pass
    return seen


def find_hidden(g, **kw):
    """True for faces nobody can ever see, whatever the moving parts do."""
    seen = face_visibility(g, per_part=True, **kw)
    hidden = seen <= 0
    for pi, pname in enumerate(g.parts):
        m = g.part == pi
        log(f'  hidden faces in {pname}: {int((hidden & m).sum())} of {int(m.sum())}')
    log(f'hidden: {int(hidden.sum())} of {g.nfaces} faces, {g.tri_count(hidden)} of {g.tri_count()} triangles')
    return hidden


# ---------------------------------------------------------------------------------------------------------------
# Blender meshes from the arrays
# ---------------------------------------------------------------------------------------------------------------
def to_mesh(g, name, xform=None, uv=True, attrs=True):
    """A Blender mesh from a Geo. xform: optional 4x4 (numpy) applied to positions and normals (rotation, uniform
    scale and translation only)."""
    co, cn = g.co, g.cn
    if xform is not None:
        R = np.asarray(xform)[:3, :3]
        co = co @ R.T + np.asarray(xform)[:3, 3]
        cn = cn @ (R / np.cbrt(np.linalg.det(R))).T
    me = bpy.data.meshes.new(name)
    me.vertices.add(len(co)); me.vertices.foreach_set('co', co.astype(np.float32).ravel())
    me.loops.add(len(g.lv)); me.loops.foreach_set('vertex_index', g.lv)
    me.polygons.add(g.nfaces); me.polygons.foreach_set('loop_start', g.ls)
    me.polygons.foreach_set('material_index', g.mat)
    me.polygons.foreach_set('use_smooth', np.ones(g.nfaces, bool))
    me.update(calc_edges=True)
    for m in g.materials:
        me.materials.append(bpy.data.materials.get(m) if m else None)
    if uv and g.uv is not None:
        me.uv_layers.new(name='UVMap').data.foreach_set('uv', g.uv.astype(np.float32).ravel())
    if attrs:
        me.attributes.new('ocoord', 'FLOAT_VECTOR', 'POINT').data.foreach_set('vector', g.oco.astype(np.float32).ravel())
    me.normals_split_custom_set(cn.astype(np.float32).tolist())
    return me


def to_object(g, name, xform=None, collection=None, **kw):
    ob = bpy.data.objects.new(name, to_mesh(g, name, xform, **kw))
    (collection or bpy.context.scene.collection).objects.link(ob)
    return ob


def check_normals(ob, g, xform=None, tol=2e-3):
    """The mesh must shade with exactly the normals we asked for."""
    me = ob.data
    cn = np.empty(len(me.loops) * 3, np.float32); me.corner_normals.foreach_get('vector', cn); cn = cn.reshape(-1, 3)
    want = g.cn if xform is None else g.cn @ (np.asarray(xform)[:3, :3] / np.cbrt(np.linalg.det(np.asarray(xform)[:3, :3]))).T
    err = 1 - (cn * want).sum(1)
    log(f'normals of {ob.name}: worst deviation {math.degrees(math.acos(max(-1, 1 - float(err.max())))):.3f} deg, {(err > tol).sum()} corners off')
    return float(err.max())


def only(*objs):
    """Select exactly these objects, the first one active."""
    for o in bpy.context.view_layer.objects:
        o.select_set(False)
    for o in objs:
        o.select_set(True)
    bpy.context.view_layer.objects.active = objs[0]


# ---------------------------------------------------------------------------------------------------------------
# "do these two show the same thing": pictures from all round with the surface position as the colour
# ---------------------------------------------------------------------------------------------------------------
def position_views(objs, tmp, size=640, extra=()):
    """Renders the objects from 40 directions (and any `extra` camera objects) with no lighting, each surface point
    coloured by where it is. Two sets of objects that show the same surfaces give exactly the same pictures, so this
    proves that dropped faces were invisible and that added hidden parts stay hidden. Returns float arrays."""
    s = bpy.context.scene
    keep = {o: o.hide_render for o in s.objects}
    for o in s.objects:
        if o.type == 'MESH':
            o.hide_render = o not in objs
    pts = np.concatenate([np.array([o.matrix_world @ Vector(c) for c in o.bound_box]) for o in objs])
    lo, hi = pts.min(0), pts.max(0)
    centre, radius = (lo + hi) / 2, float(np.linalg.norm(hi - lo)) / 2
    mat = bpy.data.materials.get('_position')
    if not mat:
        mat = bpy.data.materials.new('_position'); mat.use_nodes = True
        nt = mat.node_tree; nt.nodes.clear()
        geo = nt.nodes.new('ShaderNodeNewGeometry'); mp = nt.nodes.new('ShaderNodeMapping'); em = nt.nodes.new('ShaderNodeEmission')
        out = nt.nodes.new('ShaderNodeOutputMaterial')
        mp.vector_type = 'POINT'
        nt.links.new(geo.outputs['Position'], mp.inputs['Vector']); nt.links.new(mp.outputs['Vector'], em.inputs['Color'])
        nt.links.new(em.outputs['Emission'], out.inputs['Surface'])
    mp = next(n for n in mat.node_tree.nodes if n.bl_idname == 'ShaderNodeMapping')
    mp.inputs['Scale'].default_value = [1 / (2 * radius)] * 3
    mp.inputs['Location'].default_value = [float(0.5 - c / (2 * radius)) for c in centre]
    vl = bpy.context.view_layer
    old = (vl.material_override, s.camera, s.render.resolution_x, s.render.resolution_y, s.render.resolution_percentage, s.cycles.samples,
           s.render.film_transparent, s.render.image_settings.file_format, s.render.image_settings.color_depth,
           s.render.image_settings.color_mode, s.cycles.pixel_filter_type, s.render.filepath, s.cycles.use_denoising)
    vl.material_override = mat
    s.render.engine = 'CYCLES'; s.cycles.device = 'CPU'; s.cycles.samples = 1; s.cycles.use_denoising = False
    s.cycles.use_adaptive_sampling = False; s.cycles.pixel_filter_type = 'BOX'
    s.render.resolution_x = s.render.resolution_y = size; s.render.resolution_percentage = 100
    s.render.film_transparent = True
    s.render.image_settings.file_format = 'OPEN_EXR'; s.render.image_settings.color_depth = '32'; s.render.image_settings.color_mode = 'RGBA'
    cam = bpy.data.objects.new('_viewcam', bpy.data.cameras.new('_viewcam')); s.collection.objects.link(cam)
    cam.data.type = 'ORTHO'; cam.data.ortho_scale = radius * 2.05; cam.data.clip_start = 0.01; cam.data.clip_end = radius * 6
    dirs = [Vector(v).normalized() for v in [(x, y, z) for x in (-1, 0, 1) for y in (-1, 0, 1) for z in (-1, 0, 1)] if any(v)]
    rng = np.random.default_rng(7)                       # and 14 odd angles, so the test is not only about the neat ones
    dirs += [Vector(v).normalized() for v in rng.normal(size=(14, 3))]
    out = []
    path = os.path.join(tmp, '_view.exr')
    for d in dirs + list(extra):
        if isinstance(d, Vector):
            cam.location = Vector(centre) + d * radius * 3
            cam.rotation_euler = (-d).to_track_quat('-Z', 'Y').to_euler()
            s.camera = cam
        else:
            s.camera = d
        s.render.filepath = path
        bpy.ops.render.render(write_still=True)
        img = bpy.data.images.load(path, check_existing=False)
        out.append(_pixels(img).copy())
        bpy.data.images.remove(img)
    os.remove(path)
    (vl.material_override, s.camera, s.render.resolution_x, s.render.resolution_y, s.render.resolution_percentage, s.cycles.samples,
     s.render.film_transparent, s.render.image_settings.file_format, s.render.image_settings.color_depth,
     s.render.image_settings.color_mode, s.cycles.pixel_filter_type, s.render.filepath, s.cycles.use_denoising) = old
    bpy.data.objects.remove(cam)
    for o, h in keep.items():
        o.hide_render = h
    return out


def same_views(a, b, what, tol=2e-4):
    """Compares two results of position_views; logs and returns the number of pixels that differ in the worst view."""
    worst, total = 0, 0
    for x, y in zip(a, b):
        n = int((np.abs(x - y).max(-1) > tol).sum())
        worst = max(worst, n); total += n
    px = a[0].shape[0] * a[0].shape[1]
    log(f'{what}: {total} pixels differ over {len(a)} views of {px} (worst view {worst})')
    return worst


# ---------------------------------------------------------------------------------------------------------------
# UV atlas
# ---------------------------------------------------------------------------------------------------------------
def unwrap(g, size, margin_px=6, angle=66.0, shape='CONCAVE'):
    """Smart-projects the whole soup, scales each source object's islands by its density multiplier, packs
    everything into one square atlas with margin_px pixels between islands at `size`. Fills g.uv."""
    g.uv = None
    ob = to_object(g, '_unwrap', uv=False, attrs=False)
    me = ob.data
    me.uv_layers.new(name='UVMap')
    only(ob)
    bpy.ops.object.mode_set(mode='EDIT')
    bpy.ops.mesh.select_all(action='SELECT')
    t = time.time()
    bpy.ops.uv.smart_project(angle_limit=math.radians(angle), margin_method='ADD', island_margin=0.0, area_weight=0.0,
                             correct_aspect=True, scale_to_bounds=False)
    bpy.ops.object.mode_set(mode='OBJECT')
    log(f'smart project: {time.time() - t:.1f}s')
    uv = np.empty(len(me.loops) * 2, np.float32); me.uv_layers[0].data.foreach_get('uv', uv); uv = uv.reshape(-1, 2)
    # density: scale every source object's UVs about its own centre (islands are re-packed afterwards)
    foc = g.face_of_corner()
    cd = g.dens[foc]
    if (cd != 1).any():
        cs = g.src[foc]
        for s in np.unique(cs[cd != 1]):
            m = cs == s
            c = uv[m].mean(0)
            uv[m] = (uv[m] - c) * cd[m][:, None] + c
        me.uv_layers[0].data.foreach_set('uv', uv.ravel())
    bpy.ops.object.mode_set(mode='EDIT')
    bpy.ops.mesh.select_all(action='SELECT')
    bpy.ops.uv.select_all(action='SELECT')
    t = time.time()
    bpy.ops.uv.pack_islands(udim_source='CLOSEST_UDIM', rotate=True, rotate_method='AXIS_ALIGNED', scale=True, merge_overlap=False,
                            margin_method='FRACTION', margin=margin_px / size, pin=False, shape_method=shape)
    bpy.ops.object.mode_set(mode='OBJECT')
    log(f'pack islands ({shape}): {time.time() - t:.1f}s')
    me.uv_layers[0].data.foreach_get('uv', uv.ravel())
    uv = np.empty(len(me.loops) * 2, np.float32); me.uv_layers[0].data.foreach_get('uv', uv); uv = uv.reshape(-1, 2)
    g.uv = uv.astype(np.float64)
    bpy.data.objects.remove(ob); bpy.data.meshes.remove(me)
    # report: how much of the atlas is used and the texel density
    tri, tf = triangulate(g)
    a, b, c = g.uv[tri[:, 0]], g.uv[tri[:, 1]], g.uv[tri[:, 2]]
    uv_area = np.abs((b[:, 0] - a[:, 0]) * (c[:, 1] - a[:, 1]) - (c[:, 0] - a[:, 0]) * (b[:, 1] - a[:, 1])) / 2
    p0, p1, p2 = g.co[g.lv[tri[:, 0]]], g.co[g.lv[tri[:, 1]]], g.co[g.lv[tri[:, 2]]]
    w_area = np.linalg.norm(np.cross(p1 - p0, p2 - p0), axis=1) / 2
    base = g.dens[tf] == 1
    dens = math.sqrt(uv_area[base].sum() / max(w_area[base].sum(), 1e-30)) * size
    log(f'atlas: {uv_area.sum() * 100:.1f}% used, {dens:.1f} texels per file unit at {size}px, uv range {g.uv.min(0)} .. {g.uv.max(0)}')
    return {'fill': float(uv_area.sum()), 'texels_per_unit': dens}


# ---------------------------------------------------------------------------------------------------------------
# baking
# ---------------------------------------------------------------------------------------------------------------
def use_ocoord(materials):
    """Point every 'Texture Coordinate > Object' at the ocoord attribute instead, so joined and moved meshes keep the
    exact noise pattern of the source objects."""
    n = 0
    for m in materials:
        if not m or not m.use_nodes:
            continue
        nt = m.node_tree
        for node in list(nt.nodes):
            if node.bl_idname == 'ShaderNodeTexCoord' and node.outputs['Object'].is_linked:
                attr = nt.nodes.new('ShaderNodeAttribute'); attr.attribute_type = 'GEOMETRY'; attr.attribute_name = 'ocoord'
                attr.location = (node.location.x, node.location.y - 200)
                for l in list(node.outputs['Object'].links):
                    nt.links.new(attr.outputs['Vector'], l.to_socket)
                n += 1
    log(f'object coordinates redirected to the ocoord attribute in {n} materials')


def _principled(m):
    for n in m.node_tree.nodes:
        if n.bl_idname == 'ShaderNodeBsdfPrincipled':
            return n
    return None


def _output(m):
    for n in m.node_tree.nodes:
        if n.bl_idname == 'ShaderNodeOutputMaterial' and n.is_active_output:
            return n
    return None


class as_emission:
    """Within the block every material emits one Principled input (colour or a number) instead of being lit, so a plain
    emission bake reads that input exactly: no lighting, no black metals."""

    def __init__(self, materials, channel):
        self.materials, self.channel, self.undo = [m for m in materials if m and m.use_nodes], channel, []

    def __enter__(self):
        for m in self.materials:
            nt = m.node_tree
            p, out = _principled(m), _output(m)
            if not p or not out:
                continue
            em = nt.nodes.new('ShaderNodeEmission')
            sock = p.inputs[self.channel]
            if sock.is_linked:
                nt.links.new(sock.links[0].from_socket, em.inputs['Color'])
            else:
                v = sock.default_value
                em.inputs['Color'].default_value = tuple(v) if hasattr(v, '__len__') else (v, v, v, 1.0)
            old = out.inputs['Surface'].links[0].from_socket if out.inputs['Surface'].is_linked else None
            nt.links.new(em.outputs['Emission'], out.inputs['Surface'])
            self.undo.append((nt, em, out, old))
        return self

    def __exit__(self, *exc):
        for nt, em, out, old in self.undo:
            if old:
                nt.links.new(old, out.inputs['Surface'])
            nt.nodes.remove(em)


def _target(materials, image):
    """Every material gets an image node that is the active one: that is where a bake is written."""
    for m in materials:
        if not m or not m.use_nodes:
            continue
        nt = m.node_tree
        node = nt.nodes.get('_bake_target') or nt.nodes.new('ShaderNodeTexImage')
        node.name = '_bake_target'; node.image = image
        for n in nt.nodes:
            n.select = False
        node.select = True; nt.nodes.active = node


def _pixels(image):
    w, h = image.size
    a = np.empty(w * h * 4, np.float32); image.pixels.foreach_get(a)
    return a.reshape(h, w, 4)[::-1]  # top row first, like an image file


class Baker:
    """Bakes passes of a set of objects that share one atlas. Results are float arrays (H, W, C), top row first."""

    def __init__(self, size, samples=8):
        self.size, self.samples = size, samples
        s = bpy.context.scene
        s.render.engine = 'CYCLES'; s.cycles.device = 'CPU'; s.cycles.use_denoising = False
        s.cycles.use_adaptive_sampling = False
        s.render.bake.use_selected_to_active = False
        s.render.bake.target = 'IMAGE_TEXTURES'
        s.render.use_bake_multires = False
        self.image = bpy.data.images.new('_bake', size, size, alpha=True, float_buffer=True)
        self.image.colorspace_settings.name = 'Non-Color'
        self.zero = np.zeros(size * size * 4, np.float32)

    def clear(self):
        self.image.pixels.foreach_set(self.zero)

    def run(self, objects, kind, samples=None, clear=True, **kw):
        """kind: EMIT, NORMAL or AO. Bakes the objects one after the other into the shared image."""
        s = bpy.context.scene
        s.cycles.samples = samples or self.samples
        if clear:
            self.clear()
        mats = {m for o in objects for m in o.data.materials if m}
        _target(mats, self.image)
        t = time.time()
        for o in objects:
            only(o)
            bpy.ops.object.bake(type=kind, margin=0, use_clear=False, **kw)
        log(f'  bake {kind} x{len(objects)} at {self.size}px, {s.cycles.samples} samples: {time.time() - t:.1f}s')
        return _pixels(self.image)

    def channel(self, objects, materials, name, samples=None):
        with as_emission(materials, name):
            return self.run(objects, 'EMIT', samples)

    def free(self):
        for m in bpy.data.materials:
            if m.use_nodes and m.node_tree.nodes.get('_bake_target'):
                m.node_tree.nodes.remove(m.node_tree.nodes['_bake_target'])
        bpy.data.images.remove(self.image)


def save_npy(path, a):
    np.save(path, a)
    log(f'  wrote {os.path.basename(path)} {a.shape} {a.dtype}')


def to8(a):
    return np.clip(np.rint(a * 255), 0, 255).astype(np.uint8)


def srgb(a):
    a = np.clip(a, 0, 1)
    return np.where(a <= 0.0031308, a * 12.92, 1.055 * np.power(a, 1 / 2.4) - 0.055)


# ---------------------------------------------------------------------------------------------------------------
# export
# ---------------------------------------------------------------------------------------------------------------
def weapon_matrix(scale, origin):
    """File coordinates (weapon along X, muzzle at -X, up +Z, the shooter's right at +Y) to Blender coordinates that
    the glTF exporter turns into weapon space (metres, origin at the grip, barrel along -Z, up +Y, right +X)."""
    o = np.asarray(origin, float)
    R = np.array([[0, 1, 0], [-1, 0, 0], [0, 0, 1]], float) * scale  # (x, y, z) -> (y, -x, z)
    M = np.eye(4); M[:3, :3] = R; M[:3, 3] = -R @ o
    return M


def to_weapon(M, p):
    """A file-space point as weapon-space [x, y, z] (what ends up in the GLB)."""
    b = M[:3, :3] @ np.asarray(p, float) + M[:3, 3]
    return [float(b[0]), float(b[2]), float(-b[1])]


def export_glb(path, nodes, ratio=None):
    """nodes: list of dicts {name, parent, pivot and turn (Blender coords, turn optional), geo (optional), extras}. Writes geometry, UVs,
    normals, node names and extras; materials and textures are added afterwards by pack.py."""
    s = bpy.context.scene
    col = bpy.data.collections.new('_export'); s.collection.children.link(col)
    made = {}
    for nd in nodes:
        piv = np.asarray(nd.get('pivot', (0, 0, 0)), float)
        if nd.get('geo') is not None and nd['geo'].nfaces:
            X = np.eye(4); X[:3, 3] = -piv
            ob = bpy.data.objects.new(nd['name'], to_mesh(nd['geo'], nd['name'], xform=X @ nd['xform'], attrs=False))
            ob.data.materials.clear()
            if ratio:   # the reduced copy for other players' hands
                dm = ob.modifiers.new('Decimate', 'DECIMATE'); dm.ratio = ratio
        else:
            ob = bpy.data.objects.new(nd['name'], None)
            ob.empty_display_size = 0.01
        col.objects.link(ob)
        for k, v in (nd.get('extras') or {}).items():
            ob[k] = v
        made[nd['name']] = (ob, piv)
    for nd in nodes:
        ob, piv = made[nd['name']]
        if nd.get('parent'):
            pob, ppiv = made[nd['parent']]
            ob.parent = pob
            ob.location = Vector(piv - ppiv)
        else:
            ob.location = Vector(piv)
        if nd.get('turn'):
            ob.rotation_euler = nd['turn']
    bpy.context.view_layer.update()
    only(*[m[0] for m in made.values()])
    bpy.ops.export_scene.gltf(filepath=path, export_format='GLB', use_selection=True, export_apply=bool(ratio), export_yup=True,
                              export_normals=True, export_tangents=False, export_texcoords=True, export_materials='NONE',
                              export_extras=True, export_animations=False, export_skins=False, export_morph=False,
                              export_cameras=False, export_lights=False, export_attributes=False,
                              export_vertex_color='NONE', export_all_vertex_colors=False)
    log(f'exported {os.path.basename(path)}: {os.path.getsize(path) / 1e6:.2f} MB, {len(nodes)} nodes')
    for ob, _ in made.values():
        me = ob.data
        bpy.data.objects.remove(ob)
        if me:
            bpy.data.meshes.remove(me)
    bpy.data.collections.remove(col)
