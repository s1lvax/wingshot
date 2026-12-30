"""The four compact weapons: 870 Slug, R-357, DB-45 and the Karambit. Recipe: weapons_v4b.md

The drawing tools, the bake and the export are those of weapons_v3.py, and so are the units: mm as (forward, right, up).
Run in Blender 4.5 with -- <id> <preview|bake|far|render> <scratch> <pictures>.
"""
import sys
from math import radians
from pathlib import Path

from mathutils import Matrix

sys.dont_write_bytecode = True
HERE = Path(__file__).resolve().parent
sys.path.insert(0, str(HERE))
import weapons_v3_finish
import weapons_v4b_far

weapons_v3_finish.LABELS.update(weapons_v4b_far.LABELS)
sys.modules['weapons_v3_far'] = weapons_v4b_far
TOOLS = (HERE/'weapons_v3.py').read_text().split("\nif mode == 'render':")[0]
exec(compile(TOOLS, str(HERE/'weapons_v3.py'), 'exec'))


# ---- more tools ------------------------------------------------------------------------------------------------------

def curve(points, n):
    """A smooth line through points, n steps of equal length."""
    p = np.array(points, float)
    q = np.concatenate([[2*p[0]-p[1]], p, [2*p[-1]-p[-2]]])
    fine = []
    for a, b, c, d in zip(q, q[1:], q[2:], q[3:]):
        for t in np.linspace(0, 1, 24, endpoint=False):
            fine.append(.5*(2*b + (c-a)*t + (2*a-5*b+4*c-d)*t*t + (3*b-a-3*c+d)*t**3))
    fine = np.array(fine+[p[-1]])
    s = np.concatenate([[0], np.cumsum(np.linalg.norm(np.diff(fine, axis=0), axis=1))])
    at = np.linspace(0, s[-1], n+1)
    return np.stack([np.interp(at, s, fine[:, k]) for k in range(p.shape[1])], 1)


def loft(sections, mat, r=0, smooth=False, **kw):
    """Closed outlines of the same number of points, joined one to the next."""
    n = len(sections[0])
    verts = [tuple(p) for s in sections for p in s]
    faces = [(j*n+i, j*n+(i+1) % n, (j+1)*n+(i+1) % n, (j+1)*n+i) for j in range(len(sections)-1) for i in range(n)]
    return solid(verts, faces+[list(range(n)), list(range(len(verts)-n, len(verts)))], mat, r, smooth=smooth, **kw)


def hoop(at, section, mat, axis=1, n=72, **kw):
    """A closed section (along the axis, radius) turned all the way round: a ring with any inside."""
    c = list(at)
    base = c.pop(axis)
    verts, faces, m = [], [], len(section)
    for i in range(n):
        for u, r in section:
            p = [c[0]+r*cos(tau*i/n), c[1]+r*sin(tau*i/n)]
            p.insert(axis, base+u)
            verts.append(p)
    for i in range(n):
        for k in range(m):
            a, b = i*m+k, i*m+(k+1) % m
            faces.append((a, b, (b+m) % len(verts), (a+m) % len(verts)))
    return solid(verts, faces, mat, **kw)


def warp(ob, move):
    """Push the points of a solid about: move(forward, right, up) says where each one goes."""
    p = Vector(ob.location)
    for v in ob.data.vertices:
        q = (v.co+p)*1000
        v.co = xyz(move(-q.x, q.y, q.z))-p
    return ob


def tools(cutters):
    """Many cutters as one, for one boolean."""
    first = entries.index(next(e for e in entries if e[0] == cutters[0]))
    bm = bmesh.new()
    for ob in cutters:
        me = ob.data.copy()
        me.transform(ob.matrix_basis)
        bm.from_mesh(me)
    del entries[first:]
    me = bpy.data.meshes.new('cutters')
    bm.to_mesh(me)
    ob = bpy.data.objects.new('cutters', me)
    scene.collection.objects.link(ob)
    entries.append((ob, group, 1.))
    for c in cutters:
        bpy.data.objects.remove(c, do_unlink=True)
    return ob


def bolt_head(x, y, z, r, mat='tin', n=20):
    """A flush torx bolt in a chamfered seat, on either flank."""
    s = 1 if y > 0 else -1
    hoop((x, y, z), [(-.5*s, r*.86), (.35*s, r*.86), (.35*s, r*1.12), (-.5*s, r*1.12)][::s], 'black', n=n)
    pin(x, y+.05*s, z, r*.84, 1.1, mat, n=n, e=.3)
    pin(x, y+.62*s, z, r*.42, .24, 'rubber', n=6, e=0, phase=.4)


def studs(inside, y, h, r, step, mat, top=None):
    """A hexagonal field of low studs wherever inside(x, z) says so: stippling the fingers can feel."""
    s = 1 if y > 0 else -1
    xs = np.arange(-300, 300, step)
    for j, z in enumerate(np.arange(-120, 120, step*.866)):
        for x in xs+(step/2 if j % 2 else 0):
            if inside(x, z):
                yy = y(x, z) if callable(y) else y
                lathe((x, yy, z), [(-.6*s, r*1.12), (h*.35*s, r), (h*s, r*.55)][::s], mat, 1, 6, phase=pi/6, density=.7)


def inside(poly, shrink=0):
    """Whether a point is in an outline, `shrink` mm or more from its edge."""
    a = np.array(poly, float)
    b = np.roll(a, -1, axis=0)
    e = b-a

    def ask(x, z):
        p = np.array((x, z))
        t = np.clip(((p-a)*e).sum(1)/(e*e).sum(1), 0, 1)
        far = np.linalg.norm(a+e*t[:, None]-p, axis=1).min()
        c = ((a[:, 1] > z) != (b[:, 1] > z)) & (x < e[:, 0]*(z-a[:, 1])/np.where(e[:, 1] == 0, 1e-9, e[:, 1])+a[:, 0])
        return c.sum() % 2 == 1 and far >= shrink
    return ask


# ---- Karambit --------------------------------------------------------------------------------------------------------

def karambit():
    global anchors
    # (the wear of the packer looks for where a gun is handled: on a knife the ring, the guard and the belly of the blade)
    class Datums(dict):
        def __missing__(self, k):
            return {'mag': (-63, 0, -14), 'eject': (42, 0, 4), 'trigger': (92, 0, -14)}[k]
    anchors = Datums(grip=(0, 0, 0), ring=(-63, 0, -14), tip=(136, 0, -77))
    cx, cz = -63, -14

    # -- the frame: one piece of plate from the ring to the root of the blade
    top = [(-57.4, 3.1), (-50, 5.2), (-42, 8.4), (-32, 11.9), (-20, 14.8), (-6, 16.9), (10, 17.9), (24, 18.2), (34, 18.2)]
    low = [(33, -15.6), (27, -13.2), (21, -11.6), (15, -13.2), (10.5, -14.6), (6, -13), (1, -11.3), (-4.5, -13), (-9, -14.8), (-13.5, -13.2),
           (-19, -11.6), (-24.5, -13.2), (-29, -14.8), (-33.5, -13.6), (-39, -13.2), (-44, -16.2), (-47.4, -23)]
    top, low = curve(top, 40).tolist(), curve(low, 76).tolist()
    ring = [(cx+17.6*cos(a), cz+17.6*sin(a)) for a in np.linspace(tau-.58, tau*.232+.06, 44)][1:-1]
    frame = [tuple(p) for p in top]+[tuple(p) for p in low]+ring
    hole = [(cx+14.2*cos(a), cz+14.2*sin(a)) for a in np.linspace(0, tau, 48, endpoint=False)]
    plate(frame, 0, 4.6, 'iron', .55, [hole], seg=3)
    # jimping for the thumb on the back of the frame, and between the fingers
    for i in range(9):
        x = 4+i*3.1
        z = np.interp(x, [p[0] for p in top], [p[1] for p in top])
        box(x, 0, z-.35, 1.5, 5.4, 2.1, 'steel', .3, 1)

    # -- the ring: a gold lining with wide chamfers in a painted hoop (steps of 3 mm: the line drawing leaves out what is
    #    shorter; none of them is more than .08 mm off the round)
    hoop((cx, 0, cz), [(-4, 14.5), (-2.3, 12.94), (2.3, 12.94), (4, 14.5), (3.5, 15), (-3.5, 15)], 'tin', n=30)
    hoop((cx, 0, cz), [(-3.8, 14.7), (3.8, 14.7), (3.8, 16.5), (2.4, 18), (1.35, 18), (1.1, 17.6), (-1.1, 17.6), (-1.35, 18), (-2.4, 18), (-3.8, 16.5)], 'mid', n=34)
    for i in range(34):
        a = .62+i*.112
        if not 1.45 < a < 1.62:
            plate([(cx+rr*cos(a+k), cz+rr*sin(a+k)) for rr, k in ((17.2, -.026), (18.2, -.02), (18.2, .02), (17.2, .026))], 0, 2, 'steel', .16, seg=1)
    for s in SIDES:
        for i in range(3):
            a = -2.2+i*.13
            plate([(cx+rr*cos(a+k), cz+rr*sin(a+k)) for rr, k in ((14.95, -.036), (16.3, -.034), (16.3, .034), (14.95, .036))], s*3.75, .5, 'amber', 0, density=2.4)

    # -- the scales: a titanium liner, a carbon slab with rolled edges, and what is let into it
    def inset(d, a=0, b=0):
        """The handle's outline, d mm in from the frame's, from `a` behind the guard to `b` before the ring."""
        t = np.array([p for p in top if -46+b < p[0] < 33-a])
        l = np.array([p for p in low if -45+b < p[0] < 33-a])
        return [(x, z-d) for x, z in t]+[(x, z+d) for x, z in l]
    for s in SIDES:
        plate(inset(.9), s*2.9, 1.3, 'tin', .25, seg=1)
        plate(inset(1.5, .6, .8), s*4.9, 3.4, 'carbon', 1.5, seg=7)
        upper = [(-35.5, 6.6), (-26, 9.9), (-14, 12.5), (0, 14.1), (14, 14.9), (28.5, 15.1), (28.5, 5.2), (24.5, 2.6), (-24, .6), (-31, 1.4)]
        plate(upper, s*6.5, 1.9, 'carbon', .5, rounding=1.6, seg=3)
        plate([(-32.6, 6.2), (-25, 8.8), (-13.6, 11.2), (.2, 12.8), (14, 13.6), (20.5, 13.7), (24, 10.6), (22.4, 5), (-22, 2.7), (-29.6, 3.2)],
              s*7.05, 1.5, 'shell', .35, [slot(-20.2, 6.4, 7, 2.3, .4)], rounding=1.2, seg=2)
        for i in range(3):
            box(-22.4+i*2.3+.2, s*7.2, 6.4, 1.25, .7, 1.7, 'amber', 0, density=2.4)
        # a line of light under it, in a milled channel
        plate(slot(-1, -.7, 48, 2.5, -.0), s*6.55, .6, 'black', .1, seg=1)
        plate(slot(1, -.7, 38, 1.1), s*6.75, .6, 'amber', 0, density=2.2)
        # stippling in the finger hollows
        grippy = inside(inset(3.1, 3.4, 4), .2)
        bolts = (25.2, -5.6), (-36.6, -3)
        studs(lambda x, z: grippy(x, z) and z < -2.5 and all(math.hypot(x-a, z-b) > 4.6 for a, b in bolts), s*6.55, 1.05, .98, 2.3, 'rubber')
        for a, b in bolts:
            bolt_head(a, s*6.75, b, 3.1, n=28)
        bolt_head(26.4, s*7.4, 9.9, 1.9, 'steel', 28)

    # -- the guard: a clamped bolster, open where the light goes through
    guard = [(33.4, 19.2), (37.2, 23), (44.6, 23), (49.2, 18.6), (52.6, 12.5), (52.6, -9.2), (47, -24.4), (43.2, -27), (38.4, -23.6), (33.4, -14.6)]
    for s in SIDES:
        plate(guard, s*4.9, 5.2, 'mid', .9, [slot(42.4, 11.4, 3.6, 10.6, .26)], rounding=1.2, seg=3)
        plate([(35.6, 17.6), (38.6, 21.2), (44, 21.2), (47.8, 17.4), (50.8, 11.8), (50.8, -8.4), (46, -22), (43, -24), (39.6, -21.2), (35.6, -13.4)], s*7.6, 1.2, 'shell', .4,
              [slot(42.4, 11.4, 5.2, 12.2, .26), [(42.6+5.4*cos(a), -4+5.4*sin(a)) for a in np.linspace(0, tau, 28, endpoint=False)]], rounding=1, seg=2)
        plate(slot(42.4, 11.4, 2.1, 9.2, .26), s*6.1, .9, 'amber', 0, density=2.2)
        bolt_head(42.6, s*7.5, -4, 4.3, n=28)
        for i in range(3):
            plate(slot(41.4+i*2.1, -14.8, 1.1, 4.8, .3), s*8.15, .5, 'black', 0)
    plate(guard, 0, 5, 'black', .4, rounding=1.2, seg=1)
    for i in range(4):
        box(37.8+i*2.3, 0, 23.1, 1.2, 11, 1.7, 'steel', .3, 1)

    # -- the blade: a coated flat over a hollow grind, and a second bevel along the edge
    spine = curve([(44, 17.4), (58, 17), (68, 15.2), (78, 12.6), (88, 9), (98, 4), (107.4, -2.4), (116, -10.4), (123.6, -20.2), (129.6, -31.6), (133.4, -44.2), (135.4, -58.5), (136, -76.2)], 180)
    edge = curve([(44, -17.8), (58, -19.2), (68, -20.6), (78, -23.2), (88, -27.2), (98, -32.9), (107, -40.2), (115, -48.6), (122, -57.4), (128, -65.4), (132.6, -71.8), (135.2, -75.8), (136, -77)], 180)
    along = np.linspace(0, 1, 181)
    thick = np.interp(along, [0, .45, .8, 1], [2.9, 2.35, 1.4, .22])

    def at(t, u):
        a, b = (np.array([np.interp(t, along, e[:, k]) for k in (0, 1)]) for e in (spine, edge))
        return a+(b-a)*u

    def thickness(x, z):
        i = np.argmin(np.linalg.norm(spine*.6+edge*.4-(x, z), axis=1))
        return thick[i]
    keep = [at(t, 0) for t in np.linspace(0, .985, 130)]+[at(t, .43) for t in np.linspace(.985, 0, 130)]
    slots = []
    for a, b in ((.155, .285), (.315, .425), (.455, .545), (.575, .645)):
        u = np.linspace(0, 1, 13)
        slots.append([tuple(at(a+(b-a)*k+.012, .13)) for k in u]+[tuple(at(b-(b-a)*k-.004, .3)) for k in u])
    ob = plate([tuple(p) for p in keep], 0, 2, 'mid', .34, slots, seg=3)
    warp(ob, lambda x, y, z: (x, y*thickness(x, z), z))
    # three cuts and a gold line at the root of it, on both flats
    for s in SIDES:
        for i in range(3):
            x = 56.4+i*2.5
            plate(slot(x, 6.2, 1.2, 7.4, .25), s*thickness(x, 6), .34, 'tin' if i == 2 else 'black', 0)
    grind, bevel, wire = [], [], []
    for i, t in enumerate(along[1:-1]):
        h = float(np.interp(t, along, thick))-.12
        rows = [(.36, h), (.47, h*.93), (.6, h*.70), (.74, h*.46), (.9, max(.1, h*.24))]
        pts = [(*at(t, u), w) for u, w in rows]
        grind.append([(x, w, z) for x, z, w in pts]+[(x, -w, z) for x, z, w in pts[::-1]])
        rows = [(.885, max(.12, h*.27)), (.955, max(.08, h*.13)), (1, .025)]
        pts = [(*at(t, u), w) for u, w in rows]
        bevel.append([(x, w, z) for x, z, w in pts]+[(x, -w, z) for x, z, w in pts[::-1]])
        a, b = at(t, .2), at(t, .235)
        wire.append([(a[0], -.35, a[1]), (a[0], .35, a[1]), (b[0], .35, b[1]), (b[0], -.35, b[1])])
    loft(grind, 'steel')
    loft(bevel, 'honed', density=1.3)
    loft(wire[23:115], 'amber', density=1.6)


# ---- 870 Slug --------------------------------------------------------------------------------------------------------

def radial(x, a, poly, near, far, up, mat='black'):
    """A wedge standing on a tube at the angle a: its outline (along, around) is that of its foot, `far` from the axis at `up`."""
    verts = [(x+u, r*cos(a)-v*r/far*sin(a), up+r*sin(a)+v*r/far*cos(a)) for r in (near, far) for u, v in poly]
    n = len(poly)
    faces = [(i, (i+1) % n, n+(i+1) % n, n+i) for i in range(n)]
    return solid(verts, faces+[list(range(n)), list(range(n, 2*n))], mat)


def arc(r, a, b, n=32, at=(0, 0)):
    return [(at[0]+r*cos(t), at[1]+r*sin(t)) for t in np.linspace(a, b, n)]


def slug(x, y, z):
    """One round in the rack, its brass up."""
    r = 10.7
    lathe((x, y, z), [(0, r-1.6), (1, r-.5), (2.4, r-.2), (40.6, r-.2), (41.2, r-.7), (44, r-.7)], 'copper', 2, 28)
    for i in range(4):
        hoop((x, y, z+7+i*2.6), [(-.7, r-.4), (0, r+.12), (.7, r-.4)], 'copper', 2, 24)
    lathe((x, y, z), [(43.4, r-.25), (44, r), (58.2, r), (58.6, r+.7), (60.4, r+.7), (61, r+.2), (61, 5.4), (60.4, 5)], 'brass', 2, 28)
    pin(x, y, z+60.5, 4.6, .7, 'steel', 2, 20, .2)
    pin(x, y, z+60.9, 1.5, .3, 'black', 2, 12, 0)


def brecha():
    bore, tube = 78.72, 40.19
    grip(62.02, 24.68)

    # -- the receiver: two milled walls, a cover, and the shells' way through the floor
    side = [(40, 30), (50, 22), (236, 22), (240, 28), (240, 94), (232, 101), (78, 101), (40, 84)]
    for s in SIDES:
        port = rect(175.5, 78.5, 85, 29)
        wall = plate(side, 17.75*s, 4.5, 'steel', .8, [fillet(port, 3)] if s > 0 else (), rounding=3)
        # lightening cuts: shallow pockets with round ends, and long flutes
        plate([(44, 33), (52, 26), (118, 26), (112, 40), (112, 58), (60, 58), (44, 48)], 20.3*s, 1.2, 'mid', .5,
              [fillet([(54, 34), (66, 31), (104, 31), (101, 52), (62, 52), (54, 45)], 5)], rounding=2)
        plate([(44, 62), (112, 62), (118, 68), (126, 68), (126, 96), (80, 96), (44, 80)], 20.4*s, 1.5, 'mid', .55, [slot(94, 80, 44, 6.6)], rounding=2.4)
        plate(slot(94, 80, 41, 4.4), 20.05*s, .8, 'amber', .15, density=2.2)
        # painted panel over the magazine, with the stencil
        plate([(128, 25), (231, 25), (236.5, 31), (236.5, 52), (227, 60), (142, 60), (128, 47)], 19.9*s, 1.8, 'shell', .5,
              [slot(147, 42.5, 6, 24, .5), slot(157, 42.5, 6, 24, .5)] if s > 0 else (), rounding=2.2, seg=3)
        for x, z in ((56, 28), (118, 62), (231.5, 90), (231.5, 65)):
            bolt_head(x, 20.1*s, z, 3.1, 'steel')
        for i in range(5):
            plate(slot(203+i*4.4, 97.2, 2, 5.4, .3), 19.7*s, 1.2, 'black', 0)
    # the port: a honed frame, a deflector behind it
    plate(fillet(rect(175.5, 78.5, 93, 36), 4), 20.4, 1.6, 'honed', .55, [fillet(rect(175.5, 78.5, 85.6, 29.6), 3)], seg=3)
    plate([(116, 69), (129, 71), (129, 88), (120, 86)], 22, 5, 'iron', 1.6, rounding=2)
    # inside: cover, floor behind the way in, the breech ring with the barrel's shank in it
    plate([(-15.4, 94.5), (15.4, 94.5), (15.4, 98.6), (11.6, 102.4), (-11.6, 102.4), (-15.4, 98.6)], 156, 154, 'iron', .8, axis=0, seg=2)
    plate([(40.5, 79), (40.5, 84.6), (79, 101.6), (84, 101.6), (84, 98.4), (79.6, 98.4)], 0, 31.4, 'iron', .6)
    for i in range(3):
        plate([(50+i*8, 88.2+i*3.54), (54+i*8, 89.97+i*3.54), (54+i*8, 90.9+i*3.54), (50+i*8, 89.1+i*3.54)], 0, 20, 'black', .1, seg=1)
    box(81, 0, 40, 78, 31, 40, 'iron', 1)
    box(228, 0, 60.5, 22, 31, 4, 'iron', .4, 1)
    box(131, 0, 60.4, 26, 31, 4, 'iron', .4, 1)
    lathe((0, 0, bore), [(219.5, 14.2), (221, 15.2), (236, 15.2)], 'honed', n=40, bore=9.4)
    lathe((0, 0, bore), [(218.8, 11), (219.6, 11.2)], 'black', n=32, bore=9.5)
    plate([(-20, 25), (-13, 21), (13, 21), (20, 25), (20, 96), (14, 102.6), (-14, 102.6), (-20, 96)], 246, 13, 'iron', 1.1,
          [arc(12.6, 0, tau, 33, (0, bore))[:-1], arc(13.6, 0, tau, 33, (0, tube))[:-1]], axis=0, seg=2)
    for s in SIDES:
        bolt_head(246, 19.9*s, 60, 3.6)
    # the tail: a boss for the stock, a sling plate
    plate([(-17, 30), (17, 30), (19, 36), (19, 80), (13, 87), (-13, 87), (-19, 80), (-19, 36)], 36, 12, 'iron', 1.4, axis=0, seg=2)
    plate([(-21, 40), (21, 40), (24, 44), (24, 72), (19, 80), (-19, 80), (-24, 72), (-24, 44)], 27.5, 3.2, 'steel', .7,
          [slot(-20, 58, 4.4, 20), slot(20, 58, 4.4, 20)], axis=0, rounding=2, seg=2)
    lathe((0, 0, 58), [(-34, 16.6), (-32, 18), (-12, 18), (-10, 16.6), (24, 16.6), (26, 17.4)], 'iron', n=40)
    ring = lathe((0, 0, 58), [(8, 19.4), (9.4, 20.8), (22.6, 20.8), (24, 19.4)], 'tin', n=48)
    cut(ring, tools([radial(20.4, i*tau/8+.2, rect(0, 0, 9, 5.4), 18.4, 24, 58) for i in range(8)]))
    lip(ring, .4)

    # -- on top: a rail, and a ring to look through
    dovetail(100, 232, 101)
    plate([(75, 103), (113, 103), (113, 107.6), (105, 110.4), (84, 110.4), (75, 107)], 0, 21, 'mid', .8, rounding=1.4)
    sight = 117.24
    hoop((95, 0, sight), [(-6, 7.4), (-4.6, 6.7), (4.6, 6.7), (6, 7.4), (6, 9), (5, 9.7), (-5, 9.7), (-6, 9)], 'iron', 0, 48)
    hoop((95, 0, sight), [(-6.4, 7), (-5.6, 6.6), (-5.6, 8.6), (-6.4, 8.4)], 'tin', 0, 48)
    for s in SIDES:
        plate([(78, 108), (112, 108), (109, 121), (103, 130), (93, 130), (85, 122)], 13.4*s, 3.4, 'mid', .8, [slot(96.5, 120, 7, 9, .2)], rounding=2.2)
        pin(95, 17.2*s, 113, 5, 4.4, 'iron', 1, 24, .5)
        for i in range(12):
            pin(95+5*cos(i*tau/12), 17.2*s, 113+5*sin(i*tau/12), .55, 4, 'steel', 1, 6, 0)

    # -- the barrel in its shield, the magazine under it
    lathe((0, 0, bore), [(236, 14.6), (262, 14.6), (266, 12.2), (566, 12.2), (646, 12.2)], 'tin', n=48, bore=9.3)
    a, b = -.62, pi+.62
    skin = arc(21.2, a, b, 44, (0, bore))+arc(19.5, b, a, 44, (0, bore))
    shield = loft([[(x, y, z) for y, z in skin] for x in (257, 559)], 'mid')
    capsule = [(s*(6.7+3.8*cos(a)), s*3.8*sin(a)) for s in (1, -1) for a in np.linspace(-pi/2, pi/2, 6)]
    cut(shield, tools([radial(281+k*29.5+(14.7 if row % 2 else 0), a+(row+.5)*(b-a)/6, capsule, 16, 25, bore)
                       for row in range(6) for k in range(9 if row % 2 else 10)]))
    lip(shield, .4)
    shield.modifiers['Port radius'].segments = 1
    for x in (260, 556):
        rim = arc(22, a, b, 44, (0, bore))+arc(21, b, a, 44, (0, bore))
        plate(rim, x, 6, 'iron', .3, axis=0, seg=1)
    # a spine on the shield, to look along
    plate([(-4.6, 98.6), (4.6, 98.6), (3.4, 101.6), (-3.4, 101.6)], 408, 292, 'iron', .4, axis=0, seg=1)
    for i in range(36):
        box(270+i*7.8, 0, 101.5, 3, 6.4, .7, 'black', 0)
    lathe((0, 0, tube), [(238, 13.2), (592, 13.2)], 'iron', n=44)
    # the band that ties them together, with the front sight on it
    band = plate([(-16, 30), (-9, 24.6), (9, 24.6), (16, 30), (17, 48), (14, 58), (17, 66), (22.6, 74), (22.6, 88), (13, 101), (-13, 101), (-22.6, 88), (-22.6, 74), (-17, 66), (-14, 58), (-17, 48)],
                 574, 17, 'mid', 1.2, [arc(12.3, 0, tau, 33, (0, bore))[:-1], arc(13.3, 0, tau, 33, (0, tube))[:-1]], axis=0, rounding=2.5, seg=3)
    for s in SIDES:
        bolt_head(574, 14.6*s, 58, 3.6, 'steel')
        plate([(562, 100), (587, 100), (583, 116), (578, 130.3), (571, 130.3), (569, 116)], 7.6*s, 2.6, 'iron', .7, [slot(575.4, 117, 4, 12, .1)], rounding=1.6)
    plate([(560, 99.5), (588, 99.5), (586, 104), (562, 104)], 0, 18, 'iron', .7)
    plate([(570, 103), (581, 103), (577.5, sight), (572.5, sight)], 0, 2.6, 'steel', .3)
    pin(571.4, 0, sight-2.1, 1.25, 3.4, 'amber', 0, 14, .2, density=2.6)
    # the cap of the magazine: knurled, a line of gold, a loop for a sling
    lathe((0, 0, tube), [(588, 14.6), (590, 15.6), (612, 15.6), (615, 14.4), (620, 12), (622, 9)], 'iron', n=44)
    for i in range(40):
        pin(601, 15.6*cos(i*tau/40), tube+15.6*sin(i*tau/40), .8, 16, 'steel', 0, 6, 0)
    pin(613.6, 0, tube, 15.1, 1.6, 'tin', 0, 44, .3)
    hoop((597, 0, tube-20), [(-2, 6.6), (2, 6.6), (2.2, 9), (-2.2, 9)], 'steel', 0, 28)

    # -- the breacher: ports through it, teeth at the front of it
    pin(634, 0, bore, 15.4, 4.4, 'amber', 0, 44, .3, 12.4, density=2)
    lathe((0, 0, bore), [(624, 14.4), (626, 16.4), (630.4, 16.4), (631, 15.8)], 'steel', n=40, bore=12.3)
    lathe((0, 0, bore), [(637, 16.4), (640, 17.2), (644, 17.2)], 'steel', n=40, bore=12.3)
    end = 699.58
    head = lathe((0, 0, bore), [(642, 17), (646, 21), (650, 21.8), (690, 21.8), (694, 21), (end, 18.4)], 'iron', n=48, bore=11)
    teeth = [radial(end-1, i*tau/10+tau/20, [(-7.4, -1.3), (6, -4.8), (6, 4.8), (-7.4, 1.3)], 8, 26, bore) for i in range(10)]
    ports = [radial(668, i*tau/6, slot(0, 0, 27, 6.6), 13.6, 26, bore) for i in range(6)]
    cut(head, tools(teeth+ports))
    lip(head, .5)
    for i in range(6):
        radial(668, (i+.5)*tau/6, fillet([(-15, -4), (15, -4), (15, 4), (-15, 4)], 2), 21, 22.5, bore, 'mid')
    lathe((0, 0, bore), [(652, 12.4), (686, 12.4)], 'black', n=32, bore=10.6)

    # -- the rack on the left: five more, brass up
    out = -20.6
    plate([(58, 32), (66, 27.5), (116, 27.5), (182, 62), (182, 86), (176, 92), (64, 92), (58, 86)], out-.5, 2.6, 'iron', .7,
          [slot(76+i*22.8, 87, 13, 4) for i in range(5)], rounding=3)
    centres = [74.4+i*22.8 for i in range(5)]
    rail = [(61, out-1), (178.6, out-1)]
    front = out-19
    rail.append((178.6, front))
    for x in centres[::-1]:
        rail += [(x+u, w) for u, w in arc(11, -.36, pi+.36, 15, (0, out-13.4))]
    rail.append((61, front))
    for z, h in ((50, 9), (66, 9)):
        plate([(x, w) for x, w in rail], z, h, 'rubber', .6, axis=2, seg=2)
    plate(rect(119.8, out-2.6, 117, 3.4), 58, 27, 'black', .5, axis=2, seg=1)
    for x in centres:
        slug(x, out-13.4, 33)
    for x in (63.5, 176.5):
        bolt_head(x, out-1.6, 88 if x > 100 else 34, 2.8, 'steel')

    # -- the stock: one web of carbon between a steel boss and the pad
    pad(-259.4, -55, 71, 40)
    plate([(-229, -52), (-197, -52), (-190, -38), (-92, 22), (-46, 25), (-33, 32), (-24, 40), (-24, 74), (-36, 79), (-229, 69)], 0, 27, 'carbon', 2.4, [
        fillet([(-217, -35), (-201, -35), (-112, 20), (-117, 33), (-197, 33), (-217, 12)], 6),
        fillet([(-216, 43), (-152, 43), (-159, 59), (-216, 58)], 4),
        fillet([(-141, 43), (-58, 43), (-52, 50), (-58, 64), (-148, 60)], 4)], rounding=5, seg=3)
    for s in SIDES:
        plate([(-44, 38), (-22, 38), (-22, 76), (-34, 81), (-48, 76)], 14.4*s, 3, 'iron', .9, rounding=3)
        for x, z in ((-31, 45), (-33, 70), (-222, 62), (-222, -44)):
            bolt_head(x, (15.8 if x > -100 else 13.4)*s, z, 3.4, 'steel')
        plate([(-208, 71), (-66, 77), (-58, 73), (-70, 68.6), (-204, 62.4)], 14*s, 2.4, 'tin', .4, rounding=1.4, seg=1)
    plate([(-211, 66), (-70, 73), (-58, 78), (-62, 86), (-74, 88), (-200, 84), (-212, 78)], 0, 34, 'shell', 3.4, rounding=5, seg=3)
    for i in range(3):
        box(-186+i*10, 0, 84.9+i*.45, 4, 22, .9, 'black', .2, 1)
    pin(-207, 0, -17, 9.4, 24, 'steel', 1, 32, .8, 5.6)

    # -- what moves
    part('bolt', (175.67, 0, 78.72), 'Slides back .086 with the pump.')
    body = plate([(133.3, 66), (136, 64.8), (217, 64.8), (218, 66), (218, 91.4), (216.6, 92.5), (150, 92.5), (133.3, 83)], 0, 27.6, 'honed', .8, seg=2)
    cut(body, plate(slot(172, 79.6, 52, 6.4), 13.8, 5, 'black', 0))
    lip(body, .3)
    plate(slot(172, 79.6, 50, 5), 11.6, .8, 'black', 0)
    plate([(188, 84.6), (221, 84.6), (221, 88.4), (217, 90), (188, 89)], 14, 2.6, 'iron', .5)           # the extractor's claw
    pin(196, 15.2, 86.8, 1.5, .8, 'steel', 1, 14, .2)
    for i in range(4):
        plate(slot(142+i*4, 84, 1.7, 9 if i > 1 else 6, .3), 13.75, .6, 'black', 0)
    pin(218.2, 0, bore, 9.2, 1.2, 'iron', 0, 32, .2)
    pin(218.9, 0, bore, 1.6, .8, 'black', 0, 12, 0)
    for s in SIDES:
        plate([(140, 60), (200, 60), (200, 65.6), (140, 65.6)], 11.4*s, 3.6, 'steel', .5)

    part('shell_port', (124.82, 0, 29.41), 'Tips up 22 degrees as a round goes in.')
    plate([(120.4, -9.6), (205, -9.6), (210.6, -5), (210.6, -3.4), (190, -2.6), (190, 2.6), (210.6, 3.4), (210.6, 5), (205, 9.6), (120.4, 9.6)], 25.4, 2.6, 'brass', .7,
          [slot(160, 0, 36, 7.4)], axis=2, rounding=1.6, seg=3)
    for s in SIDES:
        plate([(119.8, 24.4), (206, 24.4), (210.4, 26.2), (196, 29.2), (134, 29.2), (131, 32.5), (119.8, 32.5)], 10.2*s, 2, 'brass', .6, [slot(166, 26.7, 34, 2)], seg=2)
        for i in range(4):
            box(185+i*4, 6.4*s, 24, 1.5, 4.6, .7, 'black', 0)
    pin(124.82, 0, 29.41, 3, 23, 'steel', 1, 20, .4)

    part('safety', (211.88, 21.57, 46.36), 'Slides .012.')
    plate([(194, 42), (198, 41.3), (213, 41.3), (217.6, 46.4), (213, 51.4), (198, 51.4), (194, 50.6)], 22.1, 3.2, 'iron', .8, rounding=1)
    for i in range(5):
        box(198.4+i*3, 24, 46.4, 1.4, 1.3, 7.4, 'steel', .3, 1)
    box(214.6, 23.8, 46.4, 1.2, .5, 3, 'amber', 0, density=2)

    part('pump', (415.28, 0, 40.19), 'Slides back .080 and home again.')
    hollow = arc(13.7, 0, tau, 41, (0, tube))[:-1]

    def octagon(w, lo, hi, k):
        return [(-w+k, lo), (w-k, lo), (w, lo+k), (w, hi-k*.8), (w-k*.8, hi), (-w+k*.8, hi), (-w, hi-k*.8), (-w, lo+k)]
    plate(octagon(22.6, 12, 60, 11), 420, 156, 'black', .8, [hollow], axis=0, seg=1)
    for x, w in ((345, 14), (494, 14)):
        plate(octagon(27.6, 8.4, 62, 12), x, w, 'shell', 1.3, [hollow], axis=0, seg=3, rounding=1.4)
        for s in SIDES:
            bolt_head(x, 27.5*s, 38, 2.9, 'steel')
    plate(octagon(26.4, 4.4, 60, 13), 504, 7, 'mid', 1.4, [hollow], axis=0, seg=3)
    for i in range(14):
        w = 26.4 if i % 7 not in (0, 6) else 25.6
        plate(octagon(w, 9.6, 60.8, 12.4), 359.6+i*9.3, 5.5, 'rubber', 1.1, axis=0, seg=2)
    for s in SIDES:
        plate([(354, 45), (485, 45), (479, 54.5), (360, 54.5)], 26.2*s, 3, 'shell', .8, [slot(380+i*26, 49.6, 17, 3.2, .4) for i in range(4)], rounding=1.6, seg=2)
        for i in range(4):
            plate(slot(380+i*26, 49.6, 15, 1.6, .4), 26.4*s, .8, 'amber' if i == 3 else 'black', 0, density=2 if i == 3 else 1)
        # the bars that drive the bolt
        plate([(194.5, 47), (206, 45.6), (342, 45.6), (342, 54.4), (206, 54.4), (194.5, 58)], 14.4*s, 2, 'steel', .4,
              [slot(272+i*20, 50, 13, 3.4) for i in range(3)], seg=2)
    lathe((0, 0, tube), [(330, 15.6), (331.4, 16.8), (339, 16.8)], 'steel', n=40, bore=13.7)
    part()


# ---- R-357 -----------------------------------------------------------------------------------------------------------
# The outlines are those of the owner's own drawing (shrike-src/shrike-02-carbon.blend); what is inside them is new.

WINGS = [[(8.3, -34), (-6.7, -36.2), (-3.2, -39.8), (5.1, -37.5)], [(4.1, -39.1), (-1.8, -40.6), (.1, -43), (2.1, -42.2)],
         [(-8.4, -36.7), (-4.5, -36.8), (.7, -43.9), (-.8, -46.4)]]


def wings(x, z, k, y, mat):
    """The eagle the maker signs with."""
    for p in WINGS:
        plate([(x+u*k, z+(v+40.2)*k) for u, v in p], y, .6, mat, .1, seg=1)


def both(poly, inner, outer, mat, r=1, holes=(), **kw):
    """The same plate on either flank, from `inner` to `outer` off the middle."""
    for s in SIDES:
        plate(poly, s*(inner+outer)/2, outer-inner, mat, r, holes, **kw)


def shrike():
    axle, bore = 26.25, 32.38

    # -- the grip: a steel frame, two carbon scales cut to the fingers
    core = [(48.2, 2.5), (7.8, 16.9), (-5.4, 9.4), (-3.3, 7.1), (-1.8, 4.8), (-.7, 2.6), (-.3, .5), (-.3, -1.6), (-.9, -3.5), (-2, -5.4), (-3.7, -7.3), (-10.4, -13.6), (-16.1, -19.6),
            (-20.8, -25.4), (-24.6, -31), (-27.3, -36.4), (-29.1, -41.5), (-29.9, -46.4), (-29.7, -51), (-29.4, -53.9), (-28.8, -56.4), (-27.9, -58.5), (-26.6, -60.3), (-25, -61.7),
            (-23, -62.8), (-20.7, -63.6), (-18, -64), (3.3, -61.1), (10, -57.7), (12.2, -50.3), (13.3, -48.1), (14.5, -46.2), (15.7, -44.8), (16.9, -43.7), (18.2, -42.9), (19.6, -42.6),
            (21, -42.6), (22.4, -42.9), (24.3, -39.8), (24.6, -37.7), (25.2, -35.7), (26.1, -33.9), (27.3, -32.4), (28.7, -31.1), (30.5, -30), (32.6, -29.1), (34.9, -28.5), (38.8, -26.1),
            (38.7, -23.1), (38.9, -20.5), (39.6, -18.1), (40.7, -16), (42.2, -14.2), (44.1, -12.6), (46.5, -11.4), (49.3, -10.4)]
    rim = [(36, -6.3), (38.5, -10.6), (36.9, -11.3), (35.6, -12.5), (34.7, -14), (34, -15.8), (33.7, -18), (33.6, -20.6), (33.9, -23.5), (34.5, -26.8), (32.1, -27.8), (30, -29), (28, -30.5),
           (26.3, -32.3), (24.7, -34.3), (23.4, -36.5), (22.3, -39.1), (21.4, -41.9), (19.3, -42.9), (17.3, -44.2), (15.5, -45.6), (13.8, -47.3), (12.3, -49.1), (10.9, -51.2), (9.7, -53.4),
           (8.7, -55.9), (3.3, -59.5), (-18.9, -62.3), (-20.9, -62), (-22.6, -61.5), (-24.2, -60.7), (-25.6, -59.7), (-26.7, -58.4), (-27.6, -56.9), (-28.3, -55.1), (-28.8, -53.1),
           (-28.8, -47.6), (-28, -42.1), (-26.2, -36.7), (-23.6, -31.2), (-20.1, -25.7), (-15.7, -20.2), (-10.4, -14.8), (-4.3, -9.3), (-1.9, -7.3), (-.2, -5.2), (1, -2.9), (1.5, -.4),
           (1.5, 2.3), (.8, 5.1), (-.5, 8), (-2.3, 11.2), (22.5, 6.4)]
    scale = [(31.9, -6.5), (20.6, 3.9), (3.1, 7.5), (4.4, 5), (5.1, 2.5), (5.2, .1), (4.7, -2.4), (3.7, -4.8), (2.1, -7.3), (-.1, -9.8), (-2.8, -12.2), (-8.5, -17.1), (-13.4, -22), (-17.4, -26.9),
             (-20.7, -31.9), (-23.2, -36.9), (-24.9, -42), (-25.8, -47.2), (-25.9, -52.3), (-25.3, -53.9), (-24.7, -55.2), (-23.9, -56.4), (-22.9, -57.3), (-21.9, -58), (-20.7, -58.5),
             (-19.4, -58.8), (-17.9, -58.9), (.6, -56.5), (6.6, -52.8), (7.7, -50.7), (8.9, -48.8), (10.2, -46.9), (11.7, -45.1), (13.3, -43.4), (15, -41.8), (16.9, -40.3), (19, -38.9),
             (19.9, -36.6), (21, -34.5), (22.3, -32.5), (23.8, -30.7), (25.4, -29), (27.2, -27.4), (29.1, -26.1), (31.3, -24.9), (30.9, -22.9), (30.7, -21), (30.7, -19.2), (31, -17.4),
             (31.4, -15.7), (32.1, -14.1), (33, -12.6), (34.2, -11.2)]
    plate(core, 0, 26.4, 'mid', 1.6, seg=3)
    both(rim, 9, 14.6, 'iron', 1.5, seg=3)
    both(scale, 12, 17, 'carbon', 2.6, seg=5)
    palm = inside(scale, 3.6)
    held = [(24.6, -9.6), (-15.4, -52.6)]
    for s in SIDES:
        # a panel let into the scale, cut with the maker's three strokes; studs where the fingers close
        plate([(21.5, -1.2), (5.4, 3.2), (8, -.6), (7.8, -5), (5, -9), (-9, -22), (-16, -31), (-19.6, -40), (-20.6, -47.6), (-14, -46.4), (-7, -45), (4, -42), (10, -36), (15.6, -27), (19.6, -16)],
              16.9*s, 1.3, 'rubber', .55, rounding=2, seg=2)
        for tip in ([(16.4, -6.6), (1.5, -32.5), (4.9, -31.6)], [(10.7, -10.9), (-2, -32.5), (1.1, -31.6)], [(5, -15.2), (-5.4, -32.5), (-2.7, -31.6)]):
            plate(tip, 17.5*s, .7, 'steel', .12, seg=1)
        wings(-1, -40.2, 1.1, 17.6*s, 'tin')
        studs(lambda x, z: palm(x, z) and (x > 13+(z+18)*.36 or z < -47.5) and all(math.hypot(x-a, z-b) > 5 for a, b in held), 16.9*s, .75, .78, 2.05, 'rubber')
        for a, b in held:
            bolt_head(a, 17*s, b, 3, 'steel')
    plate([(7.3, -3.7), (-9.1, -27.3), (-18.9, -51.9), (-28.4, -54), (-29.7, -48.5), (-29.1, -43), (-27.4, -37.4), (-24.8, -31.7), (-21, -26), (-16.3, -20.2), (-10.5, -14.3), (-3.6, -8.3), (-.8, -1.8)],
          0, 21, 'rubber', 1.4, seg=3)
    for i in range(9):                                                                # ribs down the back of it
        x, z = [(-6.4, -10.6), (-10.4, -14.6), (-14.2, -18.4), (-17.6, -22.4), (-20.6, -26.6), (-23.3, -31), (-25.6, -35.6), (-27.4, -40.6), (-28.5, -45.8)][i]
        box(x, 0, z, 1.5, 15.6, 1.5, 'black', .3, 1)
    plate([(7, -55.5), (6.6, -59.7), (1.2, -62.7), (-19, -65.2), (-21, -64.6), (-22.7, -63.8), (-24.1, -62.6), (-25.3, -61.2), (-26.1, -59.4), (-26.6, -57.4), (-26.9, -55.1), (-26.8, -52.5)],
          0, 25, 'steel', 1.3, seg=3)
    for i in range(4):
        box(-7-i*3.5, 0, -65+i*-.38, 1.5, 12, 1.2, 'black', .2, 1)

    # -- the frame: two cheeks with the hammer between them, and the shield behind the chambers
    frame = [(42.2, 51.8), (42.2, 12.7), (53.7, 1.2), (46.1, -13.3), (27.7, -7.8), (3.8, 1.8), (2.5, 7.4), (-5.5, 9.3), (-6, 14.2), (2.7, 22), (4.1, 29), (4.7, 40.2), (9.6, 46.3), (19.3, 52)]
    both(frame, 5.4, 12.9, 'mid', 1.1, seg=3)
    plate([(42, 51), (42, 10), (50, 0), (30, -4), (4, 6), (4, 14), (17.6, 19), (21, 30), (20, 42), (17, 51)], 0, 11.4, 'black', .4)
    both([(41.6, 50.3), (41.6, 11.2), (38.2, 4.2), (31.8, 10.1), (31.2, 35.5), (35.3, 49.4)], 3, 18.4, 'iron', 1.1, seg=3, rounding=1.2)
    pin(41.5, 0, axle+14, 6.6, .9, 'honed', 0, 32, .2)                                 # where the pin comes through
    pin(41.9, 0, axle+14, 1.5, .8, 'black', 0, 14, 0)
    pin(41.4, 0, axle, 5, 1.2, 'steel', 0, 24, .3)
    both([(41, 45.5), (41, 13.6), (40, 9.6), (35.6, 18), (34.2, 38.2), (37, 45.5)], 16, 20, 'iron', 1, seg=3)
    both([(33, 47.4), (19.1, 47.4), (9.2, 41.6), (5, 24), (-3.2, 14.8), (-2.6, 12.9), (10.1, 10.4), (22.1, 3.6), (31, 8), (30.6, 34)], 12, 15, 'mid', .9, [arc(4.9, 0, tau, 25, (14.4, 32))[:-1]], rounding=1, seg=3)
    both([(36.6, 6.3), (41.3, 10.3), (45.4, 5.6), (58.3, 4.4), (64.2, .5), (35.9, -4.4), (9.9, 10.2), (17.3, 13.4)], 12, 15.3, 'shell', .8, rounding=1, seg=2)
    both([(31.7, 2.9), (28.1, 4.7), (25.4, 4.5), (28.8, 2.5)], 15, 15.8, 'tin', .15, seg=1)
    for s in SIDES:
        bolt_head(14.4, 13.6*s, 32, 4.1, 'steel', 28)                                  # the hammer's axle
        bolt_head(6.4, 14.9*s, 17.2, 2.6, 'steel')
        bolt_head(35.2, 15.1*s, 2.2, 2.7, 'steel')
        for i in range(2):
            plate([(25.4-i*1.6, 16.6-i*1.9), (16.9-i*1.6, 19.4-i*1.9), (17.1-i*1.6, 20-i*1.9), (25.6-i*1.6, 17.2-i*1.9)], 15*s, .5, 'steel', .08, seg=1)
        plate([(4.6, 25.2), (1.4, 25.4), (2.3, 36.8), (5.5, 36.5)], 7.6*s, 2.2, 'shell', .3, seg=1)
    # under the chambers: the bridge, hollowed for the cylinder, and the yoke's hinge along it
    deck = plate([(113.8, 12.4), (109.6, 1.9), (102.6, -2.5), (62.6, -1.7), (33.6, -5), (21.2, 4.6), (36.4, 13.6), (41.4, 13.6), (102, 13.6)], 0, 26.8, 'iron', 0)
    cut(deck, pin(71.4, 0, axle, 24.3, 59.8, 'iron', 0, 64, 0))
    lip(deck, .8)
    for s in SIDES:
        plate(slot(76, 1.6, 24, 1.7), 13.4*s, .6, 'black', 0)
    pin(110, -10.5, -1.75, 4, 19, 'steel', 0, 28, .7)
    pin(110, -10.5, -1.75, 4.3, 3, 'tin', 0, 28, .3)
    # over them: the strap, with a rough channel along it so that it does not shine
    plate([(110.6, 53.8), (106.2, 51), (43, 51), (35.9, 47.4), (18, 47.4), (14, 50.6), (23.6, 58.3), (101.3, 58.3)], 0, 24.4, 'iron', .9, seg=2)
    both([(108.5, 55.9), (105.8, 52.4), (43.5, 52.4), (40.9, 51.4), (25.2, 51.4), (18.3, 54.3), (28.2, 59), (105.4, 59)], 8.8, 13.7, 'mid', .9, seg=3)
    for i in range(3):
        both([(59.7-i*3.3, 53.4), (57.6-i*3.3, 56.9), (58.9-i*3.3, 57.7), (61-i*3.3, 54.1)], 13.5, 14.1, 'tin' if i == 0 else 'steel', .08, seg=1)
    box(59.2, 0, 58.6, 54.6, 16, 2.6, 'black', .3, 1)
    for i in range(17):
        box(35.4+i*3, 0, 60, 1.5, 12.6, 1.1, 'iron', .2, 1)

    # -- the sights: a square notch, a ramp with a light in it. Both tops lie at 72.0
    plate([(35.2, 56.6), (13.8, 56.6), (13.8, 61), (35.2, 61)], 0, 26.6, 'black', .4)
    plate([(32.8, 59.8), (13.5, 59.8), (13.5, 63.9), (32.8, 63.9)], 0, 28.6, 'iron', .8, seg=2)
    both([(32.2, 63.1), (12.1, 62.6), (12.1, 72), (18.3, 72), (25.9, 69.2)], 4, 13.8, 'mid', .7, seg=2)
    both([(12.8, 63.6), (11.7, 63.6), (11.7, 71.6), (12.8, 71.6)], 4.1, 13.6, 'black', .1, seg=1)
    for s in SIDES:
        pin(11.6, 8.9*s, 68.2, 1.05, .5, 'amber', 0, 14, 0, density=2.6)
        for i in range(3):
            box(11.6, 9.3*s, 64.2+i*.9, .4, 7, .35, 'steel', 0)
        bolt_head(23.4, 14.1*s, 66.4, 2.6, 'steel', 24)
        for i in range(14):
            pin(23.4+3.3*cos(i*tau/14), 13.9*s, 66.4+3.3*sin(i*tau/14), .34, .7, 'steel', 1, 6, 0)
    plate([(255.7, 56.9), (232.6, 56.9), (232.6, 60), (255.7, 60)], 0, 13.4, 'iron', .6)
    plate([(252.9, 59.3), (234.5, 59.3), (234.5, 61.9), (252.9, 61.9)], 0, 10.6, 'black', .4)
    plate([(252.2, 61.5), (236.7, 60.8), (236.7, 72), (243.3, 72)], 0, 6.8, 'mid', .4, [arc(1.7, 0, tau, 15, (242.4, 65.6))[:-1]])
    box(236.6, 0, 67.6, .8, 3.4, 6.2, 'amber', .1, 1, density=2.6)

    # -- the shroud: two walls round a gilded barrel, open where the heat goes out
    lathe((0, 0, bore+1.4), [(103, 9.6), (120, 9.6), (121, 10.4), (124, 10.4), (125, 9.6), (252, 9.6)], 'tin', n=48)
    plate([(101.6, 50.2), (101.6, 5.4), (112.6, -1.2), (118.3, 4), (114, 49.9), (108.9, 57.1), (103.4, 55)], 0, 28.6, 'iron', 1, seg=2)
    pin(101.4, 0, axle+14, 7.4, 1.4, 'steel', 0, 36, .5, 5)                           # the forcing cone, in line with the top chamber
    pin(101.2, 0, axle+14, 5, 1, 'black', 0, 28, 0)
    vents = [[(x, 22.4), (x+6.6, 22.4), (x+14.6, 34.4), (x+8, 34.4)] for x in (155.6, 166.4, 177.2, 188)]
    both([(234, 15.5), (104.9, 15.5), (104.9, 52.1), (234, 52.1)], 12.4, 15.6, 'mid', .7, [fillet(v, 1.6) for v in vents], seg=2)
    both([(223.2, 47.6), (212.2, 20.3), (112.3, 20.4), (107.7, 32.9), (116.7, 47.6)], 15, 16.6, 'black', .5, [fillet([(x-.9 if i in (0, 3) else x+.9, z+(-.7 if i < 2 else .7)) for i, (x, z) in enumerate(v)], 2) for v in vents], rounding=1.4, seg=2)
    both([(218.9, 44.3), (119.1, 44.3), (125.4, 38.6), (207.6, 37)], 16.3, 17.1, 'steel', .25, rounding=.8, seg=1)
    both([(209.6, 19), (116.9, 19), (116.9, 19.9), (209.6, 19.9)], 15.4, 16.3, 'tin', .15, seg=1)
    for s in SIDES:
        wings(124.2, 29.1, 1.06, 16.8*s, 'tin')
        # the brace across it, with a line of light
        plate([(227.5, 56.9), (207.5, 17.4), (200, 17), (198.5, 19.9), (216.9, 55.8)], 17.2*s, 2.4, 'iron', .7, rounding=1, seg=2)
        plate([(221.2, 51.9), (204.2, 21.1), (202.8, 21.8), (219.8, 52.7)], 18.4*s, .7, 'amber', .15, seg=1, density=2.4)
        bolt_head(202.6, 18.2*s, 19.6, 1.9, 'steel')
        bolt_head(108, 14.4*s, 46.4, 2.6, 'steel')
        for x in (210, 168.2, 126.3):
            box(x, 12.4*s, 55.2, 3.2, 2.8, 6, 'iron', .4, 1)
            bolt_head(x, 13.8*s, 55.4, 1.25, 'steel', 14)
    plate([(258, 51.6), (99.3, 51.6), (99.3, 58.3), (258, 58.3)], 0, 25.2, 'mid', 1, seg=2)
    plate([(236.8, 57.2), (105.5, 57.2), (105.5, 60.4), (236.8, 60.4)], 0, 14.6, 'black', .4)
    for i in range(27):
        box(109+i*4.6, 0, 60.5, 2.5, 12.8, 1.2, 'iron', .25, 1)

    # -- the weight under the barrel, bored through as well
    gaps = [[(x, 4.6), (x+9, 4.6), (x+12.4, 10.4), (x+3.4, 10.4)] for x in (154, 168, 182)]
    plate([(257, 22.3), (264, 1.7), (253.6, -2.4), (244.5, -2.4), (229.4, 0), (111.6, .1), (103, 5.6), (103, 22.2)], 0, 26, 'iron', 1, [fillet(g, 1.6) for g in gaps], seg=2)
    both([(203.8, 13.6), (119.9, 13.6), (113.3, 8.6), (118.7, 1.2), (198.7, 1.1)], 12, 14.4, 'shell', .7,
         [fillet([(x-.9 if i in (0, 3) else x+.9, z+(-.6 if i < 2 else .6)) for i, (x, z) in enumerate(g)], 2) for g in gaps], rounding=1.2, seg=2)
    for s in SIDES:
        bolt_head(119.4, 14.3*s, 7.4, 2.5, 'steel')
        bolt_head(198, 14.3*s, 4.4, 1.5, 'steel', 14)
    plate([(195.4, -.3), (130, -.3), (130, -1.6), (195.4, -1.6)], 0, 15, 'black', .3, seg=1)
    for i in range(12):
        box(136+i*5, 0, -1.7, 2.6, 11.6, .9, 'iron', .2, 1)

    # -- the muzzle: a bell with slits, a chin under it, rings inside one another round the bore
    slits = [[(x, 26.9), (x+3.3, 27.5), (x+6.2, 43.4), (x+2.9, 43.8)] for x in (233.2, 239, 244.9)]
    plate([(258, 50.5), (255, 56.4), (232.8, 56.4), (222.8, 47.1), (227.8, 16.2), (253.9, 15.3), (258, 18.4)], 0, 33.6, 'iron', 1.3, seg=3)
    both([(254.6, 46.5), (254.7, 24.1), (250.4, 20.2), (230.3, 20.2), (226.2, 45.8), (234, 53.1), (249.3, 53.1)], 16.4, 18, 'mid', .7, [fillet(q, 1.2) for q in slits], rounding=1.2, seg=3)
    both([(248, 48.4), (236.8, 48.4), (236.8, 49.6), (248, 49.6)], 17.8, 18.3, 'steel', .1, seg=1)
    both([(255.7, 16.9), (206.3, 17.4), (198.5, 6.6), (205.1, -1.9), (237, -1.9), (247.9, -6.3), (266.5, -3.9), (266.8, 1.2)], 0, 14.8, 'iron', 1, seg=2)
    both([(251, 13.9), (259.9, -.8), (247.4, -2.3), (237.8, 1.2), (208.1, 1.2), (203.5, 7.6), (207.8, 14)], 14, 15.7, 'shell', .7, [slot(226+i*5, 7.4, 2.4, 8, .4) for i in range(3)], rounding=1, seg=2)
    plate([(257.4, 14.9), (267.4, 1.2), (267.1, -4), (249.8, -6), (248.6, -3.4), (260.8, .4), (251.6, 15.5)], 0, 30.8, 'mid', .8, seg=2)
    for s in SIDES:
        bolt_head(212, 15.6*s, 4.8, 2, 'steel')
        bolt_head(250.6, 15.6*s, 2.4, 2, 'steel')
    for i in range(3):
        box(232.6-i*6.8, 0, -2.2, 3.4, 16.6, 1.1, 'mid', .3, 1)
    lathe((0, 0, bore), [(252, 14.9), (258.8, 14.9), (259.8, 13.9)], 'mid', n=56, bore=9.8)
    lathe((0, 0, bore), [(256, 12.2), (260.6, 12.2), (261.6, 11.2)], 'steel', n=52, bore=8.4)
    lathe((0, 0, bore), [(256, 9.8), (264.2, 9.8), (265.3, 8.6), (265.3, 6.4), (263.6, 5)], 'tin', n=48, bore=4.6)
    pin(257, 0, bore, 4.65, 2, 'black', 0, 28, 0)
    for i in range(6):
        a = i*tau/6+tau/12
        pin(259.7, 13.1*cos(a), bore+13.1*sin(a), .8, .9, 'black', 0, 12, 0)

    # -- the guard
    plate([(94.1, 4.5), (77.3, -.6), (80, -.9), (82.4, -1.4), (84.4, -2.2), (86, -3.1), (87.2, -4.2), (88, -5.5), (88.4, -7), (88.4, -8.6), (85.9, -16.6), (85.6, -17.9), (85.2, -19.1), (84.7, -20.1),
           (84, -20.9), (83.3, -21.6), (82.5, -22.2), (81.7, -22.6), (80.7, -22.9), (63.5, -24.8), (45.2, -22.5), (42.3, -18.9), (36, -14.7), (38.8, -27.9), (62.5, -29.9), (82, -28.3), (83.2, -28.2),
           (84.3, -27.9), (85.4, -27.4), (86.4, -26.7), (87.3, -25.8), (88.1, -24.8), (88.9, -23.6), (89.6, -22.2), (95.4, -2.6)], 0, 14.4, 'iron', 1.1, seg=3)
    plate([(121, 8), (121, -1.3), (110, -2.4), (102.7, -8.5), (89, -28.4), (82.8, -25.6), (87.8, -1.7), (97.9, 6)], 0, 21, 'iron', 1, seg=2)
    both([(106.5, -1), (104, .8), (88.4, -21.4), (90.9, -23.1)], 9.8, 11.4, 'shell', .4, seg=2)
    both([(103, -2.7), (102.1, -2), (90.8, -18.2), (91.7, -18.9)], 11.2, 11.8, 'steel', .1, seg=1)
    for i in range(6):
        box(47+i*6.4, 0, -29.2-(.7 if 1 < i < 4 else .3), 3, 10, 1, 'black', .2, 1)
    # the shelf the latch runs on
    plate([(36.6, 20.4), (20, 20.4), (15.4, 24.2), (15.4, 27.4), (23.4, 32), (36.6, 32)], -14.8, 2.4, 'black', .5, rounding=1)

    # -- what moves
    part('hammer', (13.83, 0, 32.06), 'Drawn at full cock: falls forward 39 degrees.')
    plate([(17.4, 29.8), (10.3, 27.7), (6.5, 31.9), (2.4, 43.3), (-2.6, 50.6), (-9.6, 52.4), (-11.5, 56), (-9.5, 58.8), (-4.3, 57.9), (2, 52.2), (6.5, 47), (12.4, 44.5), (16.6, 37.6)], 0, 9.4, 'steel', .9,
          [arc(2.1, 0, tau, 19, (8.6, 39.4))[:-1], arc(1.4, 0, tau, 15, (4.6, 45.6))[:-1]], seg=3)
    both([(12.6, 43), (8.6, 44), (4, 48.6), (-3.6, 54.2), (-2.4, 51.6), (3.6, 45.9), (10, 42.6)], 4.5, 5.1, 'black', .15, seg=1)
    plate([(18, 34), (15.4, 40.4), (17.7, 41), (18.6, 35)], 0, 5, 'honed', .3)                    # the face that strikes
    plate([(2.4, 53.8), (-.2, 51.1), (-5, 54.9), (-11.3, 55.4), (-12.6, 58.4), (-10.1, 61.1), (-4.9, 60.6)], 0, 15.8, 'steel', .8, seg=3)
    for i in range(7):
        x, z = [(.6, 55.4), (-1, 56.9), (-2.6, 58.4), (-4.2, 59.9), (-6.1, 60.7), (-8, 60.9), (-9.9, 60.9)][i]
        plate([(x-.45, z-.5), (x+.45, z-.4), (x+.55, z+.75), (x-.35, z+.75)], 0, 13.4, 'black', .12, seg=1)
    pin(13.83, 0, 32.06, 4.2, 10.6, 'tin', 1, 28, .5)
    pin(-8.3, 0, 58.2, 1.3, 16.4, 'tin', 1, 18, .3)

    part('crane', (102.03, -10.5, -1.75), 'Swings the cylinder out to the left.')
    a = np.linspace(0, tau, 40, endpoint=False)
    hub, foot = [(7.2*cos(t), axle+7.2*sin(t)) for t in a], [(-10.5+4.6*cos(t), -1.75+4.6*sin(t)) for t in a]
    hull = np.array(hub+foot)                                                          # both ends and the straight sides between them
    order = sorted(range(len(hull)), key=lambda i: tuple(hull[i]))

    def half(ids):
        out = []
        for i in ids:
            while len(out) > 1 and np.cross(hull[out[-1]]-hull[out[-2]], hull[i]-hull[out[-1]]) <= 0:
                out.pop()
            out.append(i)
        return out[:-1]
    yoke = [tuple(hull[i]) for i in half(order)+half(order[::-1])]
    plate(yoke, 102.6, 3.2, 'steel', .8, [slot(-5.4, 11.4, 3.6, 11, .42)], axis=0, seg=3)
    lathe((0, 0, axle), [(83.8, 3.9), (101, 3.9)], 'honed', n=28)
    pin(102.4, 0, axle, 4.6, 3.8, 'iron', 0, 28, .4)
    pin(101.6, -10.5, -1.75, 3, 5.4, 'tin', 0, 24, .4)

    part('cylinder', (71.63, 0, axle), 'Six chambers; a sixth of a turn for each.', 'crane')
    drum = lathe((0, 0, axle), [(44.2, 21.6), (45.4, 22.8), (51.6, 22.8), (52.4, 23.6), (98.6, 23.6), (100.9, 21.6)], 'iron', n=84, bore=4.1)
    mills = [pin(72, 14*cos(tau*(i+.5)/6), axle+14*sin(tau*(i+.5)/6), 5.25, 80, 'black', 0, 28, 0) for i in range(6)]
    for i in range(6):                                                                 # the flutes, run out in a ball at the back
        t = tau*i/6
        path = [(62+7.4*(1-cos(u*pi/12)), max(.05, 7.4*sin(u*pi/12))) for u in range(1, 7)]+[(110, 7.4)]
        ob = lathe((0, 27.2*cos(t), axle+27.2*sin(t)), path, 'black', 0, 28)
        mills.append(ob)
    cut(drum, tools(mills))
    lip(drum, .45)
    lathe((0, 0, axle), [(46.6, 23), (47, 23.4), (50.2, 23.4), (50.6, 23)], 'steel', n=84, bore=22)
    for i in range(12):                                                                # where the bolt locks it
        t = tau*(i+.5)/12
        radial(48.4, t, [(-1.2, -1.7), (1.2, -1.7), (1.2, 1.7), (-1.2, 1.7)] if i % 2 else [(-1, -1), (1, -1), (1, 1), (-1, 1)], 22.6, 23.6, axle, 'black')
    for i in range(6):
        t = tau*(i+.5)/6
        radial(57.4, t, rect(0, 0, 6, 2.2), 23.3, 23.85, axle, 'black')
        radial(57.4, t, rect(0, 0, 4, 1.1), 23.6, 24, axle, 'tin')
        radial(88, t, slot(0, 0, 13, 2.6), 23.3, 23.85, axle, 'steel')
    star = [(r*cos(tau*k/24), axle+r*sin(tau*k/24)) for k in range(24) for r in [(9.8, 17.4, 9.8, 7.6)[k % 4]]]
    plate(star, 43.8, 1.1, 'honed', .2, axis=0, seg=1)
    lathe((0, 0, axle), [(42.4, 2.6), (42.8, 3.4), (44.6, 3.4)], 'steel', n=24)
    for i in range(6):
        t = tau*i/6
        pin(43, 5.6*cos(t), axle+5.6*sin(t), 1, 1, 'iron', 0, 10, .2)

    part('rounds', (71.63, 0, axle), 'Six cartridges.', 'cylinder')
    for i in range(6):
        t = tau*(i+.5)/6
        at = (0, 14*cos(t), axle+14*sin(t))
        lathe(at, [(42.5, 5), (42.8, 5.55), (43.5, 5.55), (43.9, 4.9), (77, 4.9)], 'brass', n=26)
        lathe(at, [(76.6, 4.75), (80, 4.7), (84, 3.9), (87, 2.6), (87.6, 1.6)], 'copper', n=22)
        pin(42.6, at[1], at[2], 2.1, .5, 'steel', 0, 18, .1)

    part('trigger', (60.38, 0, 3.15), 'Rotate -14 degrees about X to squeeze.')
    plate([(63.4, 4.6), (56.2, 2.6), (56.8, -3.9), (58.9, -6.1), (60.9, -8.2), (63, -10), (65.1, -11.6), (67.2, -13.1), (69.3, -14.3), (71.5, -15.3), (73.6, -16.1), (75.1, -14.7), (73, -13.4), (71.1, -12),
           (69.5, -10.4), (68.1, -8.8), (67, -7), (66.1, -5.1), (65.4, -3.1), (65, -.9)], 0, 7.4, 'steel', .7, seg=3)
    for i in range(3):
        cable([(65.55, (i-1)*2.1, -1), (66.4, (i-1)*2.1, -4.6), (68.3, (i-1)*2.1, -8.6), (71.3, (i-1)*2.1, -12), (73.6, (i-1)*2.1, -13.7)], .34, 'black', 6)

    part('latch', (27.13, -17.15, 25.9), 'Pushed back .00315 to free the crane.')
    plate([(36, 21.6), (24, 21.6), (18, 27), (18, 28), (23.8, 31), (33.4, 31)], -18, 3.4, 'steel', .8, rounding=1.2, seg=3)
    for i in range(4):
        plate([(31.6-i*2.6, 23), (32.6-i*2.6, 23.4), (29.8-i*2.6, 29.4), (28.8-i*2.6, 29)], -20.1, 1.2, 'black', .2, seg=1)
    part()


# ---- DB-45 -----------------------------------------------------------------------------------------------------------

def estalo():
    eye, off = 43.69, 17                                                               # both bores: how high, how far apart

    # -- the grip: a steel frame, a carbon scale wrapped over each side, stippled where the palm and the fingers lie
    def skin(v, t, extra=0.):
        c, s = cos(t), sin(t)
        u = (22.6+1.5*cos((v+40)*.05)+extra)*math.copysign(abs(c)**.6, c)
        if c > 0:
            u -= .8*c*(1-cos((v+9)*tau/20.5))                                          # a seat for every finger
        return 14.8+.36*(v-4)+u, (14.1+2.1*math.exp(-((v+34)/26)**2)+extra)*math.copysign(abs(s)**.6, s), v-.3*u
    rows = np.linspace(17, -79, 33)
    loft([[skin(v, t) for t in np.linspace(0, tau, 48, endpoint=False)] for v in rows], 'iron')
    for s in SIDES:
        a = [.36, pi-.44] if s > 0 else [pi+.44, tau-.36]
        span, back = np.linspace(*a, 18), np.linspace(a[1]-.05, a[0]+.05, 18)
        loft([[skin(v, t, 1.5) for t in span]+[skin(v, t, -.6) for t in back] for v in np.linspace(1, -73, 27)], 'carbon', .5)
        field = inside([(-15.5, -5), (13.5, -2), (14.5, -24), (11, -40), (13, -64), (-13, -67), (-16, -36)], .6)
        for j, v in enumerate(np.arange(-70, 0, 2.5)):
            for u in np.arange(-18, 18, 2.9)+(1.45 if j % 2 else 0):
                if field(u, v) and not -31 < v < -17.5:
                    side = math.sqrt(max(0, 1-(abs(u)/(24.1+1.5*cos((v+40)*.05)))**(2/.6)))**.6
                    y = (15.6+2.1*math.exp(-((v+34)/26)**2))*side
                    lathe((14.8+.36*(v-4)+u, s*y, v-.3*u), [(-.6*s, 1.12), (.3*s, 1), (.8*s, .56)][::s], 'rubber', 1, 6, phase=pi/6, density=.7)
        # a gold coin with a snap of the fingers cut in it
        x, y, z = 14.8+.36*-28, s*17.8, -24.2
        lathe((x, y, z), [(-1.6*s, 6), (.2*s, 6), (.6*s, 5.5)][::s], 'tin', 1, 36)
        lathe((x, y, z), [(.3*s, 4.7), (.8*s, 4.4)][::s], 'black', 1, 32)
        for i in range(2):
            plate([(x-2.6+i*2.7, z-2.8), (x-1+i*2.7, z-2.8), (x+1.4+i*2.7, z+2.8), (x-.2+i*2.7, z+2.8)], y+.8*s, .5, 'tin', .08, seg=1)
    loft([[skin(v, t, e) for t in np.linspace(0, tau, 48, endpoint=False)] for v, e in ((-76, .4), (-77, 2), (-83, 2), (-84.4, .6))], 'mid')
    plate([(-15, -80), (-34, -74), (-35, -84), (-29.6, -89.4), (-17.4, -91)], 0, 5.4, 'steel', .9, [[(-19, -82.6), (-30.6, -79), (-31, -82.6), (-28, -85.8), (-19.8, -87)]], rounding=1.6)

    # -- the frame: a spine with the thumb piece on it, a well for a hammer on either side
    plate([(51.6, 52), (36, 49), (16, 47), (-8, 41), (-37, 31), (-40.7, 24.6), (-37, 15), (-20, 12), (-6, 3), (30, -1), (51.6, -4)], 0, 22.4, 'mid', 1.4, rounding=2.4, seg=3)
    for i in range(6):                                                                 # a rough back for the web of the hand
        plate([(-15-i*3.3, 38.6-i*1.15), (-13.4-i*3.3, 39.2-i*1.15), (-13.4-i*3.3, 40.6-i*1.15), (-15-i*3.3, 40-i*1.15)], 0, 15, 'black', .15, seg=1)
    both([(51.6, 26), (18, 26), (-12, 22), (-30, 20), (-33, 15), (-18, 12), (-4, 3), (30, -1), (51.6, -4)], 10, 23, 'iron', .8)
    outer = [(51.6, 41), (38, 41), (27, 38), (10, 31.5), (-27, 25), (-32.6, 19), (-28, 13.6), (-15, 12), (2, 2.4), (32, 0), (51.6, -4)]
    both(outer, 21.8, 26.6, 'mid', 1.1, rounding=2, seg=3)
    both([(24, 33.4), (10, 28.6), (-21, 23), (-25.6, 19), (-22, 15.6), (-12, 14.6), (3, 5.4), (24, 3.6), (30, 9), (30, 28)], 26, 28, 'carbon', .6, [slot(9, 17.6, 17, 6.4)], rounding=2, seg=2)
    both(slot(9, 17.6, 15.4, 4.4), 26.2, 27.2, 'black', .1, seg=1)
    both(slot(9, 17.6, 12.6, 1.7), 26.9, 27.7, 'amber', .1, seg=1, density=2.2)
    for s in SIDES:
        bolt_head(34, 26.7*s, 33, 4.4, 'tin', 28)                                      # what the hammers turn on
        for x, z, r in ((44, 8, 3.2), (-20, 19.4, 2.5)):
            bolt_head(x, (26.7 if x > 0 else 28)*s, z, r, 'steel')
    # the standing breech, with a bush for each striker
    block = [(-27, 18.4), (27, 18.4), (32, 24), (32, 57), (24, 66.4), (-24, 66.4), (-32, 57), (-32, 24)]
    plate(block, 58, 12.8, 'steel', 1.1, axis=0, seg=3)
    plate([(-13, 52), (13, 52), (13, 60), (8, 66), (-8, 66), (-13, 60)], 50, 4, 'mid', .9, axis=0)
    for s in SIDES:
        pin(64.5, off*s, eye, 6.2, .7, 'honed', 0, 32, .2)
        pin(64.9, off*s, eye, 1.7, .5, 'black', 0, 14, 0)
        pin(51.4, off*s, eye, 6.4, 1.6, 'iron', 0, 28, .4)
        pin(50.3, off*s, eye, 2.7, 2, 'honed', 0, 20, .5)
        plate([(51.6, 29), (64.2, 29), (64.2, 55), (60, 59.4), (55, 59.4), (51.6, 54)], 33*s, 2.6, 'shell', .8, rounding=1.4, seg=3)
        for i in range(3):
            box(55+i*3, 34.3*s, 42, 1.3, .7, 15, 'black', .1, 1)
        plate([(47, 21), (64, 21), (64, 27.6), (47, 27.6)], 27.4*s, 3, 'iron', .7)
    # the bar under the barrels: two rails, a flat between them with the seats of the lock
    rail = [(51.6, 17.2), (51.6, -4), (96, -7.4), (124, -6.4), (129.4, 1), (129.4, 14), (125, 17.2)]
    both(rail, 10, 21.6, 'mid', 1, seg=3, rounding=1.4)
    plate([(51.6, 2), (51.6, -4.6), (96, -8), (124, -7), (127, -2), (104, 0)], 0, 21, 'iron', .8)
    both([(56, 12.6), (56, 0), (92, -3.4), (100, 2.4), (98, 12.6)], 21, 23, 'carbon', .6, [slot(75+i*7, 5, 3.6, 8.4, .4) for i in range(3)], rounding=1.6, seg=2)
    for s in SIDES:
        box(85, 15.8*s, 17.5, 62, 9.6, .8, 'honed', .15, 1)
        for x in (70, 92):
            plate(rect(x, 15.8*s, 9, 5), 17.8, .5, 'black', 0, axis=2)
        # the hinge: a gold drum, turned in steps, on a steel axle
        lathe((116.07, s*21, 8.45), [(0, 12.4), (8.6*s, 12.4), (9.8*s, 11.2)][::s], 'tin', 1, 60)
        lathe((116.07, s*30.4, 8.45), [(0, 9.4), (1.1*s, 9.4), (1.5*s, 9)][::s], 'iron', 1, 48)
        lathe((116.07, s*31.4, 8.45), [(0, 7.2), (.9*s, 7.2), (1.4*s, 6.6)][::s], 'tin', 1, 44)
        pin(116.07, s*32.8, 8.45, 3.7, 1.1, 'steel', 1, 28, .4)
        pin(116.07, s*33.3, 8.45, 1.9, .4, 'black', 1, 6, 0)
        for i in range(12):
            t = i*tau/12
            pin(116.07+10.7*cos(t), s*30.6, 8.45+10.7*sin(t), .62, .7, 'black', 1, 8, 0)
    pin(116.07, 0, 8.45, 5.2, 42, 'steel', 1, 32, .5)
    for i in range(7):
        box(62+i*5.4, 0, -5.9-i*.42, 2.6, 13, 1, 'black', .2, 1)

    # -- the guard
    plate([(97, -4), (84, -26.6), (80, -28.4), (49, -28.4), (45, -26.6), (34, -15), (28, 2), (97, 0)], 0, 13, 'iron', 1.3,
          [fillet([(88, -5.4), (77.6, -22.6), (51, -22.6), (41, -12.4), (38.6, -4)], 3)], rounding=3, seg=3)
    for i in range(5):
        box(54+i*5.4, 0, -28.6, 2.6, 9, 1, 'black', .2, 1)

    # -- what moves: the barrels, as one block with the forend
    part('barrel', (116.07, 0, 8.45), 'Break open: 46 degrees about the hinge.')
    breech = [(-27, 18.4), (27, 18.4), (32.2, 24), (32.2, 57), (24, 66.8), (-24, 66.8), (-32.2, 57), (-32.2, 24)]
    mouths = [arc(10.3, 0, tau, 41, (off*s, eye))[:-1] for s in SIDES]
    plate(breech, 85.4, 40, 'steel', 1, mouths+[fillet([(-6.4, 36), (6.4, 36), (6.4, 51), (-6.4, 51)], 1.4)], axis=0, seg=3)
    plate([(-6.6, 35.6), (6.6, 35.6), (6.6, 51.4), (-6.6, 51.4)], 88, 26, 'black', .2, axis=0, seg=1)
    for s in SIDES:
        at = (0, off*s, eye)
        hoop(at, [(65.4, 10.4), (66, 11.6), (65.6, 13.1), (65.5, 13.1), (66.6, 13.4), (68, 10.3)], 'honed', 0, 48)
        hoop(at, [(66, 10.24), (103, 10.24), (106, 9.3), (196, 9.3), (198.4, 10), (199.32, 11), (199.32, 13.6), (198, 14.8), (190, 14.8), (189, 14), (112, 14), (109, 15.4), (100, 15.4), (100, 11), (66, 11)], 'tin', 0, 56)
        hoop(at, [(196.4, 9.32), (199.6, 10.9), (199.6, 12.2), (197.6, 12.2)], 'honed', 0, 48)
    # the stencilled plate on each side of it, a line of light over it
    both([(66.6, 32.6), (66.6, 53.4), (70, 57), (110, 57), (127, 47), (127, 38), (119, 32.6)], 32, 34.8, 'shell', .8, rounding=1.2, seg=3)
    both([(70, 59.6), (96, 59.6), (101, 62.4), (70, 62.4)], 28.2, 30.4, 'amber', .2, seg=1, density=2.2)
    # a jacket: a roof with a sighting trough, a floor, and between them the barrels themselves
    roof = [(-26, 57), (26, 57), (31.6, 60), (31.6, 62), (24.6, 70.2), (-24.6, 70.2), (-31.6, 62), (-31.6, 60)]
    plate(roof, 140.6, 72, 'mid', 1, axis=0, seg=3)
    plate([(-30, 21), (-25, 17.4), (25, 17.4), (30, 21), (30, 30), (-30, 30)], 141, 71, 'mid', 1, axis=0, seg=3)
    for i in range(3):
        both([(141.4+i*13, 57.4), (146+i*13, 57.4), (141.2+i*13, 29), (136.6+i*13, 29)], 29, 31.4, 'iron', .5, seg=2)
    plate([(-11, 69), (11, 69), (11, 71), (8.6, 72.2), (-8.6, 72.2), (-11, 71)], 130, 125, 'iron', .5, axis=0, seg=2)
    for s in SIDES:
        box(130, 5.6*s, 72.1, 119, 1, .5, 'steel', .1, 1)
    for i in range(24):
        box(80+i*4.7, 0, 72.2, 2.1, 7.4, .6, 'black', .1, 1)
    # the muzzle: a collar round both, slit for the gas
    collar = plate([(-28, 17.6), (28, 17.6), (33.6, 23.4), (33.6, 60), (25, 70.6), (-25, 70.6), (-33.6, 60), (-33.6, 23.4)], 185.4, 20, 'mid', 1.2,
                   [arc(14.95, 0, tau, 45, (off*s, eye))[:-1] for s in SIDES], axis=0, seg=3)
    cut(collar, tools([plate([(x-2.2, 32), (x+1, 32), (x+5, 55), (x+1.8, 55)], 0, 90, 'black', 0) for x in (178.6, 184.2, 189.8)]))
    lip(collar, .45)
    for s in SIDES:
        bolt_head(180, 33.6*s, 27.4, 2.3, 'steel')
        bolt_head(191, 33.6*s, 27.4, 2.3, 'steel')
        bolt_head(72.4, 34.8*s, 43, 2.7, 'steel')
        bolt_head(120.6, 34.8*s, 42.6, 2.7, 'steel')
    plate([(-4.4, 37), (4.4, 37), (4.4, 50.6), (-4.4, 50.6)], 187, 24, 'black', .4, [slot(0, 43.8, 4.4, 8)], axis=0)
    # the sights
    plate([(178, 70), (195.6, 70), (194.6, 74.1), (188.6, 74.1)], 0, 6, 'iron', .5)
    box(188.2, 0, 72.6, .9, 2.4, 2.2, 'amber', .15, 1, density=2.8)
    both([(67.4, 66), (78, 66), (76, 73.2), (69, 73.2)], 3.7, 9.4, 'iron', .5)
    for s in SIDES:
        pin(68.2, 6.5*s, 71.2, .8, .5, 'amber', 0, 12, 0, density=2.6)
    # the forend rides on them: carbon, ribs for the fingers, a hook round the axle
    plate([(132, 20), (131, 2), (138, -3.2), (174, .4), (189, 8.6), (192.6, 18), (192.6, 20)], 0, 40, 'carbon', 2.6, rounding=3, seg=4)
    for i in range(7):
        both([(140+i*5.4, 13.4), (143+i*5.4, 13.4), (141.4+i*5.4, 1.4+i*.5), (138.4+i*5.4, 1.4+i*.5)], 19, 21.2, 'rubber', .6, seg=2)
    plate([(136, 17.8), (184, 17.8), (184, 21), (136, 21)], 0, 46, 'iron', .8)
    for s in SIDES:
        bolt_head(182, 20.1*s, 12, 2.4, 'steel')
    hook = [(74, 19), (74, 9.6), (80, 4), (88, 4), (90, 9), (98, 9), (102.6, 2.6)]+[(116.07+6.4*cos(t), 8.45+6.4*sin(t)) for t in np.linspace(pi*1.12, pi*2.02, 12)]+[(132, 9), (132, 19)]
    plate(hook, 0, 18.4, 'steel', .8, seg=2)

    part('ejector', (67.02, 0, 43.34), 'Lifts both rims .014.', 'barrel')
    cut_in = [(off*s, eye) for s in SIDES]
    claw = [(-3.6, 53)]+[(3.6, 53)]+arc(10.7, pi*.80, pi*1.20, 11, cut_in[1])+[(3.6, 34.4), (-3.6, 34.4)]+arc(10.7, -pi*.20, pi*.20, 11, cut_in[0])
    plate(claw, 67, 2.6, 'honed', .35, axis=0, seg=2)
    pin(78, 0, 43.4, 2.8, 20, 'steel', 0, 24, .4)
    pin(65.6, 0, 43.4, 1.4, .5, 'black', 0, 6, 0)

    part('shells', (65.98, 0, 43.69), 'Two slugs.', 'barrel')
    for s in SIDES:
        at = (0, off*s, eye)
        lathe(at, [(65.5, 9.2), (65.9, 9.9), (67.4, 9.9), (67.9, 9.5), (79.6, 9.5), (80, 9.2)], 'brass', n=36)
        lathe(at, [(79.4, 9), (80, 9.35), (97.4, 9.35), (99.4, 8.6), (100.2, 7.4)], 'copper', n=32)
        for i in range(3):
            hoop((83+i*2.4, off*s, eye), [(-.6, 9.1), (0, 9.7), (.6, 9.1)], 'copper', 0, 28)
        pin(65.5, off*s, eye, 3, .5, 'steel', 0, 20, .15)
        pin(65.3, off*s, eye, 1, .3, 'black', 0, 10, 0)

    part('latch', (38.34, 0, 43), 'Thumbed over 17 degrees.')
    plate([(47, 48), (47, 60), (43, 64), (28, 63.6), (18, 62), (18, 58.6), (27, 57.4), (33, 53), (34, 42), (44, 40)], 0, 9.6, 'iron', 1, [arc(2.4, 0, tau, 21, (40.4, 57))[:-1]], rounding=1.6, seg=3)
    plate([(20.6, 58), (8, 57), (6.4, 59.4), (7, 64), (9.4, 65.2), (18.4, 64.8), (21, 62.4)], 0, 17, 'steel', 1.1, rounding=1, seg=3)
    for i in range(4):
        plate([(8.6+i*2.7, 63.6), (9.9+i*2.7, 63.6), (10.2+i*2.7, 66), (8.9+i*2.7, 66)], 0, 14.4, 'black', .25, seg=1)
    box(24, 0, 63.4, 3.4, 5, .8, 'amber', .1, 1, density=2.4)

    for s, name in ((-1, 'hammer_l'), (1, 'hammer_r')):
        part(name, (34, off*s, 33), 'Drawn cocked: falls forward 40 degrees on its striker.')
        y = off*s
        plate([(40.6, 31), (41.2, 37), (40.4, 43), (41.3, 47), (35.2, 54.3), (31, 57), (24, 55.6), (16.4, 57.4), (13.4, 55.2), (14.8, 52.2), (23, 50), (27, 45.5), (28, 39), (27.4, 33), (29.5, 28.6), (34, 26.8), (38.4, 28.2)],
              y, 7.6, 'steel', .9, [arc(2, 0, tau, 19, (34.2, 41.6))[:-1]], seg=3)
        plate([(23, 54.8), (16.6, 56.4), (13.2, 55.6), (13.6, 51.8), (15.6, 51.2), (23, 49.4)], y, 9.4, 'steel', .9, seg=3)
        for i in range(4):
            plate([(14.2+i*2.1, 56.3-i*.42), (15.2+i*2.1, 56.1-i*.42), (15.4+i*2.1, 57.7-i*.42), (14.4+i*2.1, 57.9-i*.42)], y, 7.8, 'black', .15, seg=1)
        plate([(40.7, 46.6), (41.8, 47.2), (36, 54.2), (34.9, 53.5)], y, 5.4, 'honed', .3, seg=1)
        pin(34, y, 33, 4.6, 8.4, 'tin', 1, 28, .5)

    part('trigger', (54.58, 0, 3.62), 'Rotate -14 degrees about X to squeeze.')
    plate([(50.4, 6), (60.4, 6), (60, -1), (58.6, -7), (59.4, -12.6), (62, -17), (60, -18.6), (54.6, -14.6), (51.6, -8)], 0, 8.4, 'steel', 1, [slot(55.6, -3.4, 1.7, 7, -.12)], rounding=1.4, seg=3)
    pin(54.58, 0, 3.62, 2.8, 10, 'tin', 1, 20, .4)
    part()


# ---- pictures --------------------------------------------------------------------------------------------------------

# the close-up: its middle (forward, right, up) and how wide it is, from where, and the parts out of their place in it:
# metres back, degrees up, degrees over to the left (as the moves in scripts/weapons/view/sets have them)
DETAIL = {
    'brecha': ((178, 0, 54, .31), (.80, -.36, .40), dict(bolt=(.086, 0, 0), pump=(.080, 0, 0), safety=(.012, 0, 0))),
    'shrike': ((38, -12, 16, .24), (-.66, -.66, .46), dict(crane=(0, 0, 100), rounds=(.009, 0, 0), latch=(.0032, 0, 0))),
    'estalo': ((66, 0, 22, .27), (-.56, -.70, .60), dict(barrel=(0, -46, 0), ejector=(.014, 0, 0), shells=(.014, 0, 0), latch=(0, 17, 0), hammer_r=(0, -40, 0))),
    'karambit': ((60, 0, -22, .17), (-.90, .22, .30), {}),
}


def render():
    """From the finished files: the carbon one all round, the other two from the side."""
    for finish in ('carbon', 'gilt', 'ember'):
        for obj in list(scene.objects):
            if obj.type in ('MESH', 'EMPTY'):
                bpy.data.objects.remove(obj, do_unlink=True)
        bpy.ops.import_scene.gltf(filepath=str(out/f'{asset}_{finish}.glb'))
        if finish != 'carbon':
            studio((-1, -.17, .22), f'{asset}_{finish}.png', (1280, 540), samples=7)
            continue
        studio((1, .055, .09), asset+'_right.png', (1920, 780), samples=9)
        studio((-1, -.04, .075), asset+'_left.png', (1920, 780), samples=9)
        studio((-.74, -.58, .42), asset+'_three_quarter.png', (1920, 980), samples=11)
        focus, view, moved = DETAIL[asset]
        for name, (back, up, over) in moved.items():
            ob = scene.objects['part_'+name]
            ob.matrix_basis = ob.matrix_basis @ Matrix.Translation((0, -back, 0)) @ Matrix.Rotation(radians(up), 4, 'X') @ Matrix.Rotation(radians(-over), 4, 'Y')
        studio(view, asset+'_detail.png', (1560, 960), focus, samples=12)


BUILD = dict(karambit=karambit, brecha=brecha, shrike=shrike, estalo=estalo)
if mode == 'render':
    render()
elif mode == 'far':
    baked = work/'meta.json'
    write_far(json.loads((baked if baked.exists() else out/(asset+'_carbon.json')).read_text()))
else:
    BUILD[asset]()
    parts.update({k: v for k, v in weapons_v4b_far.PIVOTS.get(asset, {}).items()})
    anchors.update(weapons_v4b_far.ANCHORS[asset])
    g = gather(entries)
    print(f'# {asset}: {g.tri_count()} triangles in {len(entries)} solids')
    if mode == 'preview':
        deps, heavy = bpy.context.evaluated_depsgraph_get(), []
        for ob, *_ in entries:
            me = ob.evaluated_get(deps).data
            me.calc_loop_triangles()
            heavy.append((len(me.loop_triangles), ob.name, [round(v*1000) for v in ob.dimensions]))
        print('# heaviest:', *sorted(heavy, reverse=True)[:22], sep='\n#   ')
    if mode == 'preview':
        work.mkdir(parents=True, exist_ok=True)
        np.savez_compressed(work/'raw.npz', co=g.co, tris=g.lv.reshape(-1, 3), part=g.part, parts=np.array(g.parts))
        for view, name in (((-.05, -1, .09), 'left'), ((.05, 1, .09), 'right'), ((.5, -.62, .42), 'q')):      # (this side of the export forward is -x)
            studio(view, f'{asset}_{name}.png', (1540, 900 if name == 'q' else 720), samples=5)
    else:
        bake(g)
        meta = json.loads((work/'meta.json').read_text())
        meta['source'] = 'weapons_v4b.py'
        (work/'meta.json').write_text(json.dumps(meta, indent=1))
