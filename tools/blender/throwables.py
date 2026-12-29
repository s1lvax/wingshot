# The three throwables as small worn props: flash (slim perforated canister), smoke (fat canister with vents) and
# molly (a bottle with a rag). And what the hands bring to a weapon: rounds, a speedloader, the empties that fly out.
# Turned on a lathe from profiles, wear painted into the vertices, no textures.
#
#   blender -b --factory-startup --python tools/blender/throwables.py -- assets/models/weapons
#
# Space: metres, upright (+Y up in the game), origin where the palm closes on it. Rounds and what holds them lie
# along the barrel instead (nose to -Z), origin in the middle of the round's head.

import bpy, bmesh, math, sys
from mathutils import Vector, Matrix, noise

OUT = sys.argv[sys.argv.index('--') + 1]
SEG = 28


def mat(name, colour, metal, rough):
    m = bpy.data.materials.new(name)
    m.use_nodes = True
    b = m.node_tree.nodes['Principled BSDF']
    vc = m.node_tree.nodes.new('ShaderNodeVertexColor')
    vc.layer_name = 'Col'
    m.node_tree.links.new(vc.outputs['Color'], b.inputs['Base Color'])     # the colour itself is painted in, with the wear
    m['colour'] = colour
    b.inputs['Metallic'].default_value = metal
    b.inputs['Roughness'].default_value = rough
    return m


CUR = []     # the materials of the object being built, in slot order


def tint(material, v):
    c = CUR[material]['colour']
    return (c[0] * v[0], c[1] * v[1], c[2] * v[2], 1.0)


def lathe(bm, profile, material, y0=0.0, seed=0.0, wear=0.35, segs=SEG, squash=1.0):
    """profile: [(radius, height)] bottom to top, metres. Long runs are cut into rings so the wear has somewhere to sit."""
    pts = []
    for (r0, h0), (r1, h1) in zip(profile, profile[1:]):
        n = max(1, int(math.hypot(r1 - r0, h1 - h0) / 0.004))
        pts += [(r0 + (r1 - r0) * i / n, h0 + (h1 - h0) * i / n) for i in range(n)]
    pts.append(profile[-1])
    col = bm.loops.layers.color.verify()
    rings = []
    for r, h in pts:
        rings.append([bm.verts.new((math.cos(a) * r, math.sin(a) * r * squash, h + y0)) for a in (2 * math.pi * k / segs for k in range(segs))])
    faces = []
    for a, b in zip(rings, rings[1:]):
        for k in range(segs):
            faces.append(bm.faces.new((a[k], a[(k + 1) % segs], b[(k + 1) % segs], b[k])))
    for ring, flip in ((rings[0], True), (rings[-1], False)):
        if pts[0 if flip else -1][0] > 1e-5:
            faces.append(bm.faces.new(ring[::-1] if flip else ring))
    for f in faces:
        f.material_index = material
        f.smooth = True
        for l in f.loops:
            p = l.vert.co
            n = noise.noise(Vector((p.x * 60 + seed, p.y * 60, p.z * 45))) * 0.5 + noise.noise(Vector((p.x * 220, p.y * 220 + seed, p.z * 200))) * 0.5
            v = 1.0 - wear * max(0.0, min(1.0, 0.5 + n * 1.3))
            l[col] = tint(material, (v, v, v * 0.97))


def finish(name, bm, mats, lay=False):
    bmesh.ops.remove_doubles(bm, verts=bm.verts[:], dist=1e-6)
    if lay:                                          # laid down along the barrel
        bmesh.ops.rotate(bm, verts=bm.verts[:], matrix=Matrix.Rotation(math.radians(-90), 3, 'X'))
    bmesh.ops.recalc_face_normals(bm, faces=bm.faces[:])
    me = bpy.data.meshes.new(name)
    bm.to_mesh(me)
    bm.free()
    for m in mats:
        me.materials.append(m)
    ob = bpy.data.objects.new(name, me)
    bpy.context.scene.collection.objects.link(ob)
    bpy.ops.object.select_all(action='DESELECT')
    ob.select_set(True)
    bpy.context.view_layer.objects.active = ob
    bpy.ops.export_scene.gltf(filepath=f'{OUT}/{name}.glb', export_format='GLB', use_selection=True, export_yup=True,
                              export_vertex_color='ACTIVE', export_all_vertex_colors=True, export_apply=True)
    print(f'[throwables] {name}: {len(me.polygons)} faces')
    bpy.data.objects.remove(ob)


def fuze(bm, y, body, steel, accent):
    """The top every canister shares: a collar, the fuze body, a spoon down the side and the pin's ring."""
    lathe(bm, [(0.016, 0.0), (0.016, 0.006), (0.011, 0.008), (0.011, 0.024), (0.008, 0.027), (0.0, 0.027)], steel, y, 3.0, 0.5, 16)
    col = bm.loops.layers.color.verify()
    # spoon: a bent strip from the fuze head down the side of the body
    w = 0.007
    path = [(0.006, y + 0.028), (0.018, y + 0.027), (body + 0.004, y + 0.012), (body + 0.0035, y - 0.045), (body + 0.006, y - 0.052)]
    for (x0, z0), (x1, z1) in zip(path, path[1:]):
        for t in (0.0, 0.0018):
            f = bm.faces.new([bm.verts.new(p) for p in ((x0 + t, -w, z0), (x0 + t, w, z0), (x1 + t, w, z1), (x1 + t, -w, z1))])
            f.material_index = steel
            for l in f.loops:
                l[col] = tint(steel, (0.8, 0.8, 0.8))
    # pin ring, on the other side
    ring = []
    for k in range(14):
        a = 2 * math.pi * k / 14
        c = Vector((-0.02 - 0.009 * math.cos(a), 0.0, y + 0.017 + 0.009 * math.sin(a)))
        ring.append([bm.verts.new(c + Vector((0.0012 * math.cos(b) * math.cos(a) * -1, 0.0012 * math.sin(b), 0.0012 * math.cos(b) * math.sin(a)))) for b in (0, 2.1, 4.2)])
    for i in range(14):
        a, b = ring[i], ring[(i + 1) % 14]
        for j in range(3):
            f = bm.faces.new((a[j], a[(j + 1) % 3], b[(j + 1) % 3], b[j]))
            f.material_index = accent
            for l in f.loops:
                l[col] = tint(accent, (1, 1, 1))


bpy.ops.wm.read_factory_settings(use_empty=True)
STEEL = mat('steel', (0.20, 0.21, 0.23), 0.9, 0.42)
CARBON = mat('carbon', (0.045, 0.048, 0.055), 0.6, 0.5)
MARK = mat('mark', (0.95, 0.62, 0.08), 0.1, 0.55)
PALE = mat('pale', (0.62, 0.64, 0.62), 0.2, 0.6)
OLIVE = mat('olive', (0.16, 0.19, 0.13), 0.3, 0.62)
GLASS = mat('glass', (0.16, 0.07, 0.02), 0.0, 0.12)
RAG = mat('rag', (0.55, 0.50, 0.42), 0.0, 0.95)
TAPE = mat('tape', (0.32, 0.33, 0.34), 0.0, 0.8)

# flash: slim, ribbed, a pale band with the mark
CUR[:] = [CARBON, PALE, MARK, STEEL]
bm = bmesh.new()
R = 0.021
prof = [(0.0, -0.05), (R - 0.003, -0.05), (R, -0.047)]
h = -0.047
for i in range(5):
    prof += [(R, h + 0.011), (R - 0.0025, h + 0.0125), (R - 0.0025, h + 0.0165), (R, h + 0.018)]
    h += 0.018
prof += [(R, 0.047), (R - 0.004, 0.05), (0.014, 0.05)]
lathe(bm, prof, 0, 0.0, 1.0)
lathe(bm, [(R + 0.0006, 0.022), (R + 0.0006, 0.032)], 1, 0.0, 5.0, 0.25)
lathe(bm, [(R + 0.0008, 0.012), (R + 0.0008, 0.016)], 2, 0.0, 6.0, 0.4)
fuze(bm, 0.05, R, 3, 2)
finish('flash', bm, [CARBON, PALE, MARK, STEEL])

# smoke: fat, smooth, vents round the top, a broad mark
CUR[:] = [OLIVE, MARK, STEEL]
bm = bmesh.new()
R = 0.029
lathe(bm, [(0.0, -0.058), (R - 0.004, -0.058), (R, -0.054), (R, -0.046), (R - 0.0015, -0.045), (R - 0.0015, 0.04), (R, 0.041), (R, 0.05), (R - 0.005, 0.055), (0.016, 0.055)], 0, 0.0, 2.0, 0.45)
lathe(bm, [(R - 0.0008, -0.012), (R - 0.0008, 0.006)], 1, 0.0, 7.0, 0.45)
lathe(bm, [(R + 0.0004, 0.043), (R + 0.0004, 0.048)], 2, 0.0, 8.0, 0.2)
fuze(bm, 0.055, R, 2, 1)
finish('smoke', bm, [OLIVE, MARK, STEEL])

# molly: a bottle, tape round its middle, a rag stuffed in the neck and hanging over
CUR[:] = [GLASS, TAPE, RAG]
bm = bmesh.new()
lathe(bm, [(0.0, -0.085), (0.028, -0.085), (0.031, -0.08), (0.031, 0.02), (0.027, 0.04), (0.014, 0.065), (0.012, 0.07), (0.012, 0.108), (0.014, 0.110), (0.014, 0.116), (0.0105, 0.118)], 0, 0.0, 3.0, 0.25)
lathe(bm, [(0.0318, -0.03), (0.0318, -0.004)], 1, 0.0, 9.0, 0.5)
lathe(bm, [(0.0098, 0.112), (0.0125, 0.122), (0.015, 0.134), (0.011, 0.146), (0.004, 0.152), (0.0, 0.153)], 2, 0.0, 4.0, 0.5, 10)
col = bm.loops.layers.color.verify()
# the tail of the rag, hanging down one side
tail = [(0.012, 0.126, 0.012), (0.022, 0.118, 0.013), (0.027, 0.098, 0.011), (0.03, 0.07, 0.009), (0.036, 0.046, 0.006)]
for (x0, z0, w0), (x1, z1, w1) in zip(tail, tail[1:]):
    for side in (1, -1):
        vs = [bm.verts.new(p) for p in ((x0, -w0, z0), (x0, w0, z0), (x1, w1, z1), (x1, -w1, z1))]
        f = bm.faces.new(vs if side > 0 else vs[::-1])
        f.material_index = 2
        for l in f.loops:
            l[col] = tint(2, (0.62, 0.56, 0.48) if z1 > 0.09 else (0.80, 0.76, 0.68))   # darker where it is wet, by the neck
finish('molly', bm, [GLASS, TAPE, RAG])

BRASS = mat('brass', (0.62, 0.40, 0.13), 1.0, 0.34)
COPPER = mat('copper', (0.42, 0.17, 0.075), 1.0, 0.36)
DARK = mat('dark', (0.030, 0.031, 0.034), 0.2, 0.62)
SOOT = mat('soot', (0.035, 0.028, 0.022), 0.6, 0.8)


def cartridge(bm, r, case, nose, at=(0.0, 0.0), segs=20, seed=0.0, empty=False, neck=1.0):
    """A round standing on its head at `at`: brass in slot 0, the bullet in 1, the primer in 2. empty: the bullet is gone.
    neck: a rifle's, drawn in to so much of its width."""
    n = len(bm.verts)
    lathe(bm, [(0.0, 0.0), (r * 0.42, 0.0)], 2, 0.0, seed, 0.3, segs)
    head = [(r * 0.42, 0.0), (r * 0.44, 0.0003), (r * 1.05, 0.0003), (r * 1.10, 0.0009), (r * 1.10, 0.0017), (r * 0.94, 0.0021), (r * 0.94, 0.0031), (r, 0.0038)]
    if neck < 1.0:
        head += [(r * 0.94, case * 0.70), (r * neck * 1.02, case * 0.80)]
    r *= neck
    if empty:
        lathe(bm, head + [(r * 0.985, case), (r * 0.90, case + 0.0001), (r * 0.89, case - 0.0004)], 0, 0.0, seed, 0.4, segs)
        lathe(bm, [(r * 0.89, case - 0.0004), (r * 0.86, case * 0.75), (0.0, case * 0.73)], 1, 0.0, seed, 0.2, segs)
    else:
        lathe(bm, head + [(r * 0.985, case - 0.0006), (r * 0.93, case)], 0, 0.0, seed, 0.35, segs)
        lathe(bm, [(r * 0.93, case)] + [(r * 0.93 * math.cos(a) ** 0.75, case + (nose - case) * math.sin(a)) for a in (0.0, 0.35, 0.7, 1.0, 1.25, 1.45)] + [(0.0, nose)], 1, 0.0, seed, 0.25, segs)
    bm.verts.ensure_lookup_table()
    for v in bm.verts[n:]:
        v.co.x += at[0]
        v.co.y += at[1]


# the Shrike's round, and an empty
CUR[:] = [BRASS, COPPER, STEEL]
bm = bmesh.new()
cartridge(bm, 0.0053, 0.031, 0.041)
finish('round_shrike', bm, [BRASS, COPPER, STEEL], True)
CUR[:] = [BRASS, SOOT, STEEL]
bm = bmesh.new()
cartridge(bm, 0.0053, 0.031, 0.0, segs=14, empty=True)
finish('case', bm, [BRASS, SOOT, STEEL], True)
bm = bmesh.new()
cartridge(bm, 0.0047, 0.033, 0.0, segs=14, empty=True, neck=0.62)
finish('case_rifle', bm, [BRASS, SOOT, STEEL], True)

# its speedloader: six rounds held by their heads in a scalloped disc, a knurled knob behind
CUR[:] = [BRASS, COPPER, STEEL, DARK, MARK]
bm = bmesh.new()
for k in range(6):
    a = math.radians(90 + 60 * k)
    cartridge(bm, 0.0053, 0.031, 0.041, (0.014 * math.cos(a), 0.014 * math.sin(a)), 16, k * 3.1)
n = len(bm.verts)
lathe(bm, [(0.0, 0.0040), (0.0185, 0.0040), (0.0205, 0.0028), (0.0205, -0.0062), (0.0190, -0.0080), (0.0090, -0.0085), (0.0066, -0.0095), (0.0066, -0.0120)], 3, 0.0, 2.0, 0.5, 48)
bm.verts.ensure_lookup_table()
for v in bm.verts[n:]:                               # pinched in between the rounds
    r = math.hypot(v.co.x, v.co.y)
    if r > 0.012:
        q = 1.0 - 0.10 * (0.5 - 0.5 * math.cos(6 * (math.atan2(v.co.y, v.co.x) - math.radians(90)))) * min(1.0, (r - 0.012) / 0.006)
        v.co.x *= q
        v.co.y *= q
lathe(bm, [(0.0068, -0.0120), (0.0068, -0.0132)], 4, 0.0, 6.0, 0.3, 36)
n = len(bm.verts)
lathe(bm, [(0.0066, -0.0132), (0.0084, -0.0142), (0.0086, -0.0150), (0.0086, -0.0245), (0.0078, -0.0256), (0.0, -0.0256)], 3, 0.0, 4.0, 0.5, 48)
bm.verts.ensure_lookup_table()
for v in bm.verts[n:]:
    r = math.hypot(v.co.x, v.co.y)
    if r > 0.0080 and round(math.degrees(math.atan2(v.co.y, v.co.x)) / 7.5) % 2:
        v.co.x *= 0.93
        v.co.y *= 0.93
finish('loader_shrike', bm, [BRASS, COPPER, STEEL, DARK, MARK], True)

# the Açor's round, blunt with an amber tip, and its empty; the Brecha's slug in its hull, and what the pump throws out
AMBER = mat('amber', (0.80, 0.33, 0.035), 0.0, 0.42)
CUR[:] = [BRASS, COPPER, STEEL, AMBER]
bm = bmesh.new()
cartridge(bm, 0.0058, 0.037, 0.0462, seed=5.0)
lathe(bm, [(0.0030, 0.0450), (0.0026, 0.0478), (0.0014, 0.0492), (0.0, 0.0494)], 3, 0.0, 4.0, 0.2, 14)
finish('round_acor', bm, [BRASS, COPPER, STEEL, AMBER], True)
CUR[:] = [BRASS, SOOT, STEEL]
bm = bmesh.new()
cartridge(bm, 0.0058, 0.037, 0.0, segs=14, seed=5.0, empty=True)
finish('case_acor', bm, [BRASS, SOOT, STEEL], True)
R = 0.0096
HEAD = [(R * 0.30, 0.0), (R * 0.32, 0.0004), (R * 1.08, 0.0004), (R * 1.14, 0.0010), (R * 1.14, 0.0020), (R * 1.02, 0.0026), (R * 1.02, 0.0125), (R * 0.985, 0.0130)]
for name, empty in (('round_brecha', False), ('case_brecha', True)):
    CUR[:] = [BRASS, AMBER, STEEL, SOOT, DARK]
    segs = 16 if empty else 24
    bm = bmesh.new()
    lathe(bm, [(0.0, 0.0), (R * 0.30, 0.0)], 2, 0.0, 1.0, 0.3, segs)
    lathe(bm, HEAD, 0, 0.0, 2.0, 0.4, segs)
    if empty:
        lathe(bm, [(R * 0.985, 0.0130), (R * 0.99, 0.0560), (R * 1.03, 0.0610), (R * 0.95, 0.0612), (R * 0.90, 0.0560)], 1, 0.0, 3.0, 0.45, segs)
        lathe(bm, [(R * 0.90, 0.0560), (R * 0.88, 0.0300), (0.0, 0.0290)], 3, 0.0, 3.0, 0.2, segs)
    else:
        lathe(bm, [(R * 0.985, 0.0130), (R * 0.985, 0.0240)], 1, 0.0, 3.0, 0.3, segs)
        lathe(bm, [(R * 0.992, 0.0240), (R * 0.992, 0.0290)], 4, 0.0, 3.0, 0.3, segs)
        lathe(bm, [(R * 0.985, 0.0290), (R * 0.985, 0.0530), (R * 0.93, 0.0552), (R * 0.80, 0.0555)], 1, 0.0, 3.0, 0.3, segs)
        lathe(bm, [(R * 0.80, 0.0550), (R * 0.78, 0.0585), (R * 0.62, 0.0622), (R * 0.36, 0.0642), (0.0, 0.0648)], 2, 0.0, 6.0, 0.3, segs)
    finish(name, bm, [BRASS, AMBER, STEEL, SOOT, DARK], True)
