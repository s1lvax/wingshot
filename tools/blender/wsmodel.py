# WINGSHOT weapon kit, modelling side: builds parts the way the Shrike was built, so new weapons speak its language.
# The Shrike is ~410 separate objects in one collection, almost all of them a flat outline pushed through a
# thickness, with a Bevel modifier (angle limit 0.33 rad, 3 segments, profile 0.5) and a Weighted Normal modifier
# (face area, weight 65, keep sharp), flat shaded. Details are not cut in: a dark piece laid on a lighter one reads
# as a recess, a bright sliver as a machined edge. Round parts are lathed, smooth shaded, with the same modifiers.
# Units are the Shrike's: 1 unit = 35 mm, weapon along X (muzzle at -X), up +Z, the shooter's right +Y.
import bpy, math
import numpy as np
from mathutils import Vector, Matrix

_collection = None


def collection(name='Weapon'):
    """All parts go into one collection (made on first use)."""
    global _collection
    if _collection is None or _collection.name not in bpy.data.collections:
        _collection = bpy.data.collections.new(name)
        bpy.context.scene.collection.children.link(_collection)
    return _collection


def material(name):
    m = bpy.data.materials.get(name) if isinstance(name, str) else name
    if m is None:
        raise KeyError(f'no material named {name!r}')
    return m


def finish_object(ob, bevel=None, segs=3, part=None, dens=None):
    """The Shrike's two modifiers, with its numbers. bevel=None or 0 leaves the part sharp (flat inlays, lettering)."""
    if bevel:
        b = ob.modifiers.new('Bevel', 'BEVEL')
        b.width = bevel; b.segments = segs; b.limit_method = 'ANGLE'; b.angle_limit = 0.33; b.profile = 0.5
        b.use_clamp_overlap = True; b.harden_normals = False; b.miter_outer = 'MITER_SHARP'
        w = ob.modifiers.new('WeightedNormal', 'WEIGHTED_NORMAL')
        w.mode = 'FACE_AREA'; w.weight = 65; w.keep_sharp = True
    if part:
        ob['part'] = part
    if dens:
        ob['dens'] = dens
    return ob


def add_mesh(name, verts, faces, mat, bevel=None, segs=3, smooth=None, sharp_edges=None, part=None, dens=None):
    """A new object from points and faces. smooth: per-face flags (default all flat). sharp_edges: vertex pairs."""
    me = bpy.data.meshes.new(name)
    me.from_pydata([tuple(v) for v in verts], [], [tuple(f) for f in faces])
    if smooth is not None:
        me.polygons.foreach_set('use_smooth', [bool(s) for s in smooth])
    else:
        me.polygons.foreach_set('use_smooth', [False] * len(me.polygons))
    if sharp_edges:
        keys = {tuple(sorted(e)) for e in sharp_edges}
        for e in me.edges:
            if tuple(sorted(e.vertices)) in keys:
                e.use_edge_sharp = True
    me.update()
    if isinstance(mat, (list, tuple)):
        for m in mat:
            me.materials.append(material(m))
    else:
        me.materials.append(material(mat))
    ob = bpy.data.objects.new(name, me)
    collection().objects.link(ob)
    return finish_object(ob, bevel, segs, part, dens)


AXES = {'x': (1, 2, 0), 'y': (2, 0, 1), 'z': (0, 1, 2)}   # the two axes of the outline, then the axis it is pushed along


def _place(axis, u, v, w):
    p = [0.0, 0.0, 0.0]
    a, b, c = AXES[axis]
    p[a], p[b], p[c] = u, v, w
    return p


def signed_area(pts):
    return 0.5 * sum(pts[i][0] * pts[(i + 1) % len(pts)][1] - pts[(i + 1) % len(pts)][0] * pts[i][1] for i in range(len(pts)))


def prism(name, outline, lo, hi, mat, axis='y', bevel=None, segs=3, part=None, dens=None, taper=None):
    """An outline pushed through a thickness: the Shrike's basic part. `outline` is a list of 2D points in the plane
    across `axis` (for axis 'y' they are (z, x)... use side() for the common side view), from `lo` to `hi` along it.
    taper: (scale at lo, scale at hi) about the outline's centre, for wedges."""
    pts = [tuple(map(float, p)) for p in outline]
    if signed_area(pts) < 0:
        pts.reverse()
    n = len(pts)
    cu, cv = sum(p[0] for p in pts) / n, sum(p[1] for p in pts) / n
    t0, t1 = taper or (1.0, 1.0)
    verts = [_place(axis, cu + (u - cu) * t0, cv + (v - cv) * t0, lo) for u, v in pts] + [_place(axis, cu + (u - cu) * t1, cv + (v - cv) * t1, hi) for u, v in pts]
    faces = [tuple(reversed(range(n))), tuple(range(n, 2 * n))] + [(i, (i + 1) % n, n + (i + 1) % n, n + i) for i in range(n)]
    return add_mesh(name, verts, faces, mat, bevel, segs, part=part, dens=dens)


def side(name, xz, y0, y1, mat, **kw):
    """A side-view outline (list of (x, z) points) with thickness from y0 to y1: a plate, a panel, an inlay."""
    return prism(name, [(z, x) for x, z in xz], min(y0, y1), max(y0, y1), mat, axis='y', **kw)


def both(name, xz, y_in, y_out, mat, **kw):
    """The same side plate on the left (-Y) and the right (+Y) of the weapon; y_in and y_out are distances from the
    centre plane."""
    return [side(name, xz, -y_out, -y_in, mat, **kw), side(name, xz, y_in, y_out, mat, **kw)]


def top(name, xy, z0, z1, mat, **kw):
    """A plan-view outline (list of (x, y)) with thickness from z0 to z1: a deck, a rail, a rib across the top."""
    return prism(name, xy, min(z0, z1), max(z0, z1), mat, axis='z', **kw)


def cross(name, yz, x0, x1, mat, **kw):
    """A cross-section outline (list of (y, z)) pushed along the weapon from x0 to x1: a barrel shroud, a rail."""
    return prism(name, yz, min(x0, x1), max(x0, x1), mat, axis='x', **kw)


def box(name, lo, hi, mat, **kw):
    (x0, y0, z0), (x1, y1, z1) = lo, hi
    return side(name, [(x0, z0), (x1, z0), (x1, z1), (x0, z1)], y0, y1, mat, **kw)


def ngon(cx, cy, r, n, phase=0.0, sx=1.0, sy=1.0):
    return [(cx + math.cos(phase + 2 * math.pi * i / n) * r * sx, cy + math.sin(phase + 2 * math.pi * i / n) * r * sy) for i in range(n)]


def lathe(name, profile, mat, axis='x', centre=(0.0, 0.0), segs=48, bevel=None, bsegs=3, crease=25.0, part=None, dens=None, cap=True, phase=0.0):
    """A turned part: `profile` is a list of (position along the axis, radius), revolved about the axis through
    `centre` (given in the two other axes, in the order of AXES). Smooth shaded round the turn, with a crease where
    the profile bends by more than `crease` degrees; flat end caps."""
    a, b, c = AXES[axis]
    profile = [(float(p), float(r)) for p, r in profile]
    # a profile that runs in to the axis across a flat end is simply a capped end
    cap_lo = cap_hi = cap
    if len(profile) > 2 and profile[0][1] < 1e-9 and abs(profile[0][0] - profile[1][0]) < 1e-9:
        profile = profile[1:]; cap_lo = True
    if len(profile) > 2 and profile[-1][1] < 1e-9 and abs(profile[-1][0] - profile[-2][0]) < 1e-9:
        profile = profile[:-1]; cap_hi = True
    verts, faces, smooth, sharp = [], [], [], []
    ang = [phase + 2 * math.pi * i / segs for i in range(segs)]
    for pos, r in profile:
        for t in ang:
            verts.append(_place(axis, centre[0] + math.cos(t) * r, centre[1] + math.sin(t) * r, pos))
    np_ = len(profile)
    for i in range(np_ - 1):
        for j in range(segs):
            k = (j + 1) % segs
            faces.append((i * segs + j, i * segs + k, (i + 1) * segs + k, (i + 1) * segs + j)); smooth.append(True)
    for i in range(np_):
        bend = 180.0
        if 0 < i < np_ - 1:
            d0 = (profile[i][0] - profile[i - 1][0], profile[i][1] - profile[i - 1][1])
            d1 = (profile[i + 1][0] - profile[i][0], profile[i + 1][1] - profile[i][1])
            bend = abs(math.degrees(math.atan2(d0[0] * d1[1] - d0[1] * d1[0], d0[0] * d1[0] + d0[1] * d1[1])))
        if bend > crease:
            sharp += [(i * segs + j, i * segs + (j + 1) % segs) for j in range(segs)]
    if cap_lo and profile[0][1] > 1e-9:
        faces.append(tuple(range(segs))); smooth.append(False)
    if cap_hi and profile[-1][1] > 1e-9:
        faces.append(tuple(reversed(range((np_ - 1) * segs, np_ * segs)))); smooth.append(False)
    ob = add_mesh(name, verts, faces, mat, bevel, bsegs, smooth=smooth, sharp_edges=sharp, part=part, dens=dens)
    # faces must look outwards whichever way the profile runs
    me = ob.data
    import bmesh
    bm = bmesh.new(); bm.from_mesh(me)
    if any(r < 1e-9 for _, r in profile):       # a point: one vertex, not a ring of them
        bmesh.ops.remove_doubles(bm, verts=bm.verts, dist=1e-7)
    bmesh.ops.recalc_face_normals(bm, faces=bm.faces)
    bm.to_mesh(me); bm.free()
    return ob


def disc(name, pos, r, thick, mat, axis='x', centre=(0.0, 0.0), segs=32, bevel=None, **kw):
    """A short round plate from `pos` to `pos + thick` along the axis (thick may be negative)."""
    a, b = (pos, pos + thick) if thick > 0 else (pos + thick, pos)
    return lathe(name, [(a, r), (b, r)], mat, axis, centre, segs, bevel, **kw)


def noise_material(name, dark, light, metallic, rough_lo, rough_hi, bump=0.15, scale=72.0):
    """A material wired exactly like the Shrike's: one noise drives colour (dark..light), roughness (lo..hi) and a
    small bump. Colours are linear RGB."""
    m = bpy.data.materials.get(name)
    if m:
        return m
    m = bpy.data.materials.new(name); m.use_nodes = True
    nt = m.node_tree; nt.nodes.clear()
    out = nt.nodes.new('ShaderNodeOutputMaterial'); p = nt.nodes.new('ShaderNodeBsdfPrincipled')
    tc = nt.nodes.new('ShaderNodeTexCoord'); nz = nt.nodes.new('ShaderNodeTexNoise'); bp = nt.nodes.new('ShaderNodeBump')
    ramp = nt.nodes.new('ShaderNodeValToRGB'); mr = nt.nodes.new('ShaderNodeMapRange')
    nz.inputs['Scale'].default_value = scale; nz.inputs['Detail'].default_value = 2.0; nz.inputs['Roughness'].default_value = 0.65
    ramp.color_ramp.elements[0].color = (*dark, 1.0); ramp.color_ramp.elements[1].color = (*light, 1.0)
    mr.inputs['To Min'].default_value = rough_lo; mr.inputs['To Max'].default_value = rough_hi
    bp.inputs['Strength'].default_value = bump; bp.inputs['Distance'].default_value = bump * 0.0104
    p.inputs['Metallic'].default_value = metallic
    L = nt.links.new
    L(tc.outputs['Object'], nz.inputs['Vector']); L(nz.outputs['Fac'], ramp.inputs['Fac']); L(nz.outputs['Fac'], mr.inputs['Value'])
    L(nz.outputs['Fac'], bp.inputs['Height']); L(ramp.outputs['Color'], p.inputs['Base Color']); L(mr.outputs['Result'], p.inputs['Roughness'])
    L(bp.outputs['Normal'], p.inputs['Normal']); L(p.outputs['BSDF'], out.inputs['Surface'])
    return m


def flat_material(name, colour, metallic, rough, emission=None, strength=0.0, specular=0.5):
    m = bpy.data.materials.get(name)
    if m:
        return m
    m = bpy.data.materials.new(name); m.use_nodes = True
    p = next(n for n in m.node_tree.nodes if n.bl_idname == 'ShaderNodeBsdfPrincipled')
    p.inputs['Base Color'].default_value = (*colour, 1.0); p.inputs['Metallic'].default_value = metallic
    p.inputs['Roughness'].default_value = rough; p.inputs['Specular IOR Level'].default_value = specular
    if emission:
        p.inputs['Emission Color'].default_value = (*emission, 1.0); p.inputs['Emission Strength'].default_value = strength
    return m
