"""Rebuild the throwables. Run from the repository root (Blender 4.5, Python 3 + NumPy/Pillow).

    blender -b --factory-startup --python-exit-code 1 -P tools/blender/utility_v3.py -- smoke molly flash lighter
    python3 tools/blender/check_utility_geo.py

--out DIR redirects the GLBs. --renders DIR also photographs each exported hero in Cycles (DIR/<item>/).
All dimensions below are millimetres. Blender -Y is the printed face (+Z in Godot).
"""
import argparse
import json
import math
from pathlib import Path
import struct
import subprocess
import sys
import tempfile

import numpy as np

ROOT = Path(__file__).resolve().parents[2]
ASSETS = ROOT / 'assets'
LEVELS = [('', 1024, 2500), ('_lod1', 512, 800), ('_lod2', 256, 250), ('_shadow', 0, 60)]
LIGHTER = [('', 256, 400)]      # what the free hand lights the rag with: only ever seen in the player's own hand
RADII = {'smoke': 31, 'molly': 32, 'flash': 21.5, 'lighter': 6}      # from the axis to the floor, lying down
# Two rolled lips, bands with exhaust wells, grip ribs, flat print bed and threaded neck.
PROFILES = [
    [(27,-56), (31,-54), (31,-52), (30,-51), (30,-42), (31,-41), (31,-39),
     (28,-37), (28,-34), (30,-32), (30,-28), (28,-26), (28,-23), (30,-21),
     (30,-17), (28,-15), (28,29), (30,31), (30,34), (28,36), (30,38),
     (30,49), (31,50), (31,53), (27,56), (16,58), (16,62), (13,64)],
    [(27,-56), (31,-53), (31,-40), (28,-37), (30,-32), (30,-28), (28,-25),
     (30,-21), (30,-17), (28,-15), (28,29), (30,32), (30,49), (31,52),
     (27,56), (16,58), (16,64)],
    [(31,-56), (31,-39), (28,-36), (28,33), (31,38), (31,53), (14,59), (14,64)],
    [(31,-56), (31,54), (12,59), (12,83)]
]
# Axis wrapping runs horizontally. The last third of the atlas is for the end plates and
# strips of brushed stock reused on the small fittings. UV coordinates here are pixels.
STOCK = {'steel': (726,733), 'graphite': (917,733), 'brass': (726,927), 'iron': (917,927)}


def band_uv(turn, z):
    return (16 + 992 * turn, 345 - z * 5)


class Shell:
    def __init__(self, stock=STOCK, lever=(34, 50, lambda y,z: (578+4*y, 995-4.9*z))):
        self.vertices, self.faces, self.uvs, self.radial = [], [], [], []
        self.lookup = {}
        self.stock = stock          # name -> its place in the atlas (x, y, and how many pixels it may take up)
        self.lever = lever          # the spoon's outer face: past this x, longer than this, and its place in the atlas
        self.sheer = set()          # faces of the see-through surface

    def face(self, points, uv, radial=False):
        pts = np.asarray(points, dtype=float)
        if isinstance(uv, str):
            # Project on the two dominant axes of the face, preserving aspect ratio.
            axis = np.argmax(abs(np.cross(pts[1]-pts[0], pts[2]-pts[0])))
            plane = np.delete(pts, axis, axis=1)
            x, y, *room = self.stock[uv]
            uv = (x,y) + (plane - (plane.max(0)+plane.min(0))/2) * min(6, (room or [148])[0]/np.ptp(plane, axis=0).max())
        face = []
        for p in pts:
            key = tuple(np.round(p, 6))
            if key not in self.lookup:
                self.lookup[key] = len(self.vertices)
                self.vertices.append(p / 1000)
            face.append(self.lookup[key])
        self.faces.append(face)
        self.uvs.extend((x/1024, 1-y/1024) for x, y in uv)
        self.radial.append(radial)

    def bridge(self, a, b, stock):
        for i in range(len(a)):
            pts = [a[i-1], a[i], b[i], b[i-1]]
            uv = stock
            x, drop, channel = self.lever
            if stock == 'steel' and min(p[0] for p in pts) >= x and pts[0][2]-pts[1][2]>drop:
                uv = [channel(y, z) for _,y,z in pts]
            self.face(pts, uv)

    def prism(self, profile, half_width, stock):
        # Clockwise outline in the XZ plane, extruded along Y.
        edges = [[(x,y,z) for x,z in profile] for y in (-half_width, half_width)]
        self.bridge(*edges, stock)
        self.face(edges[0][::-1], stock)
        self.face(edges[1], stock)

    def stud(self, center, axis, profile, sides, stock):
        axis = np.array(axis)
        along = np.cross(axis, [0,0,1])
        rings = [[center + axis*d + r*(along*math.cos(t) - np.array([0,0,1])*math.sin(t))
                  for t in np.arange(sides)*math.tau/sides] for d,r in profile]
        for a,b in zip(rings, rings[1:]):
            self.bridge(a, b, stock)
        self.face(rings[0][::-1], stock)
        self.face(rings[-1], stock)

    def turned(self, profile, n, wrap, flat=False, hole=lambda row,i: False, crease=40):
        """A shape off the lathe, (r, z) from the foot up (and down again on the inside), closed at both ends."""
        rings = [[polar(i/n, r, z) for i in range(n+1)] for r,z in profile]
        out = []
        for (r,z),(s,h) in zip(profile, profile[1:]):
            out.append(np.array([h-z, r-s])/math.hypot(h-z, r-s))
        soft = lambda k,j: out[k]+out[j] if 0<=j<len(out) and out[k]@out[j]>math.cos(math.radians(crease)) else out[k]
        for k,(a,b) in enumerate(zip(rings, rings[1:])):
            for i in range(n):
                if hole(k,i):
                    continue
                quad = [(a,i,k-1), (a,i+1,k-1), (b,i+1,k+1), (b,i,k+1)]
                normals = []
                for _,j,by in quad:
                    m = soft(k,by)
                    normals.append(tuple(polar(j/n, m[0], m[1])/math.hypot(*m)))
                self.face([ring[j] for ring,j,_ in quad],
                          [wrap(j/n, ring[j][2], ring[j]) for ring,j,_ in quad], False if flat else normals)
        for ring in (rings[0][-2::-1], rings[-1][:-1]):
            self.face(ring, [wrap(None, p[2], p) for p in ring])
        return rings

    def loft(self, loops, wrap, foot=True, hole=()):
        """A skin over equally long closed loops, (loop, point) -> pixels. The top is shut, the foot if asked."""
        for k,(a,b) in enumerate(zip(loops, loops[1:])):
            for i in range(len(a)):
                j = (i+1)%len(a)
                if (k,i) not in hole:
                    self.face([a[i],a[j],b[j],b[i]], [wrap(k,i), wrap(k,i+1), wrap(k+1,i+1), wrap(k+1,i)])
        if foot:
            self.face(loops[0][::-1], [wrap(0,i) for i in range(len(loops[0]))][::-1])
        self.face(loops[-1], [wrap(len(loops)-1,i) for i in range(len(loops[-1]))])

    def soften(self, first, crease=60):
        """Smooth normals for every face since number `first`, but not over edges sharper than `crease` degrees."""
        flat, at = {}, {}
        for f in range(first, len(self.faces)):
            v = np.array([self.vertices[i] for i in self.faces[f]])*1000
            n = sum(np.cross(v[i]-v[0], v[i+1]-v[0]) for i in range(1, len(v)-1))
            flat[f] = n
            for i in self.faces[f]:
                at.setdefault(i, []).append(f)
        unit = {f: n/np.linalg.norm(n) for f,n in flat.items()}
        for f in flat:
            normals = []
            for i in self.faces[f]:
                n = sum(flat[g] for g in at[i] if unit[f]@unit[g] > math.cos(math.radians(crease)))
                normals.append(tuple(n/np.linalg.norm(n)))
            self.radial[f] = normals

    def export(self, name, path, mapped):
        import bpy
        bpy.ops.wm.read_factory_settings(use_empty=True)
        mesh = bpy.data.meshes.new(name)
        mesh.from_pydata(self.vertices, [], self.faces)
        mesh.update()
        assert not mesh.validate(), 'invalid shell'
        if mapped:
            layer = mesh.uv_layers.new()
            layer.data.foreach_set('uv', np.asarray(self.uvs, dtype=np.float32).ravel())
        for i in self.sheer:
            mesh.polygons[i].material_index = 1
        normals = []
        for poly, smooth in zip(mesh.polygons, self.radial):
            if isinstance(smooth, list):
                poly.use_smooth = True
                normals += smooth
                continue
            poly.use_smooth = smooth
            for v in poly.vertices:
                n = poly.normal.copy()
                if smooth:
                    x,y,_ = self.vertices[v]
                    slope = math.hypot(n.x, n.y)/math.hypot(x, y)
                    n.x, n.y = slope*x, slope*y
                normals.append(n)
        mesh.normals_split_custom_set(normals)
        for _ in range(2 if self.sheer else 0):
            mesh.materials.append(bpy.data.materials.new(name))
        obj = bpy.data.objects.new(name, mesh)
        bpy.context.scene.collection.objects.link(obj)
        bpy.context.view_layer.objects.active = obj
        triangulate = obj.modifiers.new('Triangulate before MikkTSpace', 'TRIANGULATE')
        triangulate.keep_custom_normals = True
        bpy.ops.export_scene.gltf(filepath=str(path), export_format='GLB', export_yup=True,
                                  export_materials='PLACEHOLDER' if self.sheer else 'NONE', export_tangents=mapped, export_apply=True)


def polar(turn, r, z):
    a = math.tau * turn - math.pi
    return np.array([math.cos(a)*r, math.sin(a)*r, z])


def exhaust(shell, rim, uv, turn, z, half=(6.2,2.8), radii=(29.8,27.1), girth=(188,202,280), wrap=band_uv):
    """Replace two side quads with a chamfered aperture and the blackened well behind it."""
    w,h = half
    corners = [(1.2-w,-h), (w-1.2,-h), (w,1.2-h), (w,h-1.2),
               (w-1.2,h), (1.2-w,h), (-w,h-1.2), (-w,1.2-h)]
    mouth = [polar(turn + x/girth[0], radii[0], z+y) for x,y in corners]
    hole_uv = [wrap(turn + x/girth[0], z+y) for x,y in corners]
    # Walk the six outer and eight inner vertices counterclockwise.
    for i, j, k in [(0,1,0), (1,2,1), (2,3,2), (3,4,4), (4,5,5), (5,0,6)]:
        shell.face([rim[i],rim[j],mouth[k]], [uv[i],uv[j],hole_uv[k]])
    for i, j in enumerate([1,2,3,3,4,5,0,0]):
        shell.face([rim[j],mouth[(i+1)%8],mouth[i]], [uv[j],hole_uv[(i+1)%8],hole_uv[i]])
    well = [polar(turn + x/girth[1], radii[1], z+y*.8) for x,y in corners]
    shell.bridge(mouth, well, 'graphite')
    shell.face(well, [wrap(turn+x/girth[2], z+y*.65) for x,y in corners])


def barrel(shell, level):
    n = [24,16,12,8][level]
    profile = PROFILES[level]
    rings = [[polar(i/n, r, z) for i in range(n+1)] for r,z in profile]
    for row,(a,b) in enumerate(zip(rings, rings[1:])):
        z, top = profile[row][1], profile[row+1][1]
        for i in range(n):
            if level == 0 and z in (-51,38) and i%3 < 2:
                if i%3 == 0:
                    rim = a[i:i+3] + b[i:i+3][::-1]
                    uv = [band_uv((i+k)/n,p[2]) for k,p in zip([0,1,2,2,1,0], rim)]
                    exhaust(shell, rim, uv, (i+1)/n, (z+top)/2)
                continue
            shell.face([a[i],a[i+1],b[i+1],b[i]], [band_uv(j/n,h) for j,h in
                       [(i,z),(i+1,z),(i+1,top),(i,top)]], True)
    for center, ring in [(160,rings[0][-2::-1]), (472,rings[-1][:-1])]:
        shell.face(ring, [(center+4.7*x,830-4.7*y) for x,y,z in ring])
    if level == 0:
        # Hex heads sit tangent to the flats between upper exhausts.
        for k in range(8):
            axis = polar((k*3+2.5)/n,1,0)
            at = axis*(30*math.cos(math.pi/n)) + [0,0,43.5]
            shell.stud(at, axis, [(0,2.45), (1,2.15)], 6, 'steel')


def fittings(shell, level):
    if level == 3:
        return
    head = [(-11,64), (-11,78), (-8,81), (9,81), (11,79), (11,64)]
    shell.prism(head, 9, 'graphite')
    if level == 2:
        shell.prism([(-7,81), (-7,84), (18,84), (35,67), (35,1), (32,1), (32,66), (16,81)], 6, 'steel')
        return
    shell.prism([(-8,81), (-8,84), (16,84), (20,82), (34,68), (35,65),
                 (34,7), (37,1), (34,0), (31.7,6), (32.5,66), (17,81)], 6, 'steel')
    if level == 0:
        for side in (-1,1):
            for x in (-5.5,6):
                shell.stud([x,9*side,73], [0,side,0], [(0,3.25), (1.6,2.5)], 6, 'steel')
    shell.stud([-11,0,73.5], [-1,0,0], [(0,1.6), (4.75,1.6)], 6 if not level else 5, 'brass')
    # The split ring meets the end of the pin at its innermost point.
    steps, sides = (14,6) if not level else (10,3)
    rings = []
    for t in np.arange(steps)*math.tau/steps:
        radius = np.array([math.cos(t), 0, math.sin(t)])
        rings.append([[-27.5,0,73.5] + radius*(10.4+1.35*math.cos(s)) + [0,1.35*math.sin(s),0]
                      for s in np.arange(sides)*math.tau/sides])
    for i in range(steps):
        shell.bridge(rings[i-1], rings[i], 'brass')


def smoke(shell, level):
    barrel(shell, level)
    fittings(shell, level)


# ---- flash: a slim perforated steel tube between two hexagon caps, so it lies on a flat ----
FLASH = {'steel': (726,790), 'graphite': (917,790), 'brass': (726,940), 'iron': (917,940)}
HEX = RADII['flash']/math.cos(math.pi/6)


def flash_uv(turn, z, p=None):
    if turn is None:
        return (160+5.3*p[0], 862-5.3*p[1]) if z<0 else (418+4.7*p[0], 862-4.7*p[1])
    return (16+992*turn, 360-7*z)


def flash(shell, level):
    if level == 3:
        shell.turned([(HEX,-50), (HEX,50), (11,52), (11,71)], 6, flash_uv, flat=True)
        return
    for foot in (-50,36):
        rim = [(HEX-1.7,foot), (HEX,foot+1.7), (HEX,foot+12.3), (HEX-1.7,foot+14)] if level < 2 else [(HEX,foot), (HEX,foot+14)]
        shell.turned(rim, 6, flash_uv, flat=True)
    n = [32,16,10][level]
    tube = [[(16.6,-36), (18,-34.8), (18,-19.4), (19.7,-18.6), (19.7,-13.4), (18.5,-12.6), (18.5,12.6),
             (19.7,13.4), (19.7,18.6), (18,19.4), (18,34.8), (16.6,36)],
            [(17,-36), (18,-34), (18,-19.4), (19.7,-18), (19.7,-13.4), (18.5,-12.4), (18.5,12.4),
             (19.7,13.4), (19.7,18), (18,19.4), (18,34), (17,36)],
            [(18,-36), (18.6,-19), (18.6,19), (18,36)]][level]
    ports = (lambda row,i: row in (1,9) and i%4 in (1,2)) if not level else (lambda row,i: False)
    rings = shell.turned(tube, n, flash_uv, hole=ports)
    for row in (1,9) if not level else ():
        for i in range(1,n,4):
            rim = rings[row][i:i+3] + rings[row+1][i:i+3][::-1]
            uv = [flash_uv((i+k)/n,p[2]) for k,p in zip([0,1,2,2,1,0], rim)]
            exhaust(shell, rim, uv, (i+1)/n, (tube[row][1]+tube[row+1][1])/2, (2.7,5.6), (17.85,14.2), (112.5,108,200), flash_uv)
    head = [(-9,55), (-9,66), (-6.5,69), (6.5,69), (9,66.5), (9,55)]
    if level == 2:
        shell.prism([(x,max(z,50) if z>55 else 50) for x,z in head], 7, 'graphite')
        shell.prism([(-6,69), (-6,71.4), (17,71.4), (27.8,58), (27.8,8), (25.4,8), (25.4,57), (15.5,69)], 5, 'steel')
        return
    thread = lambda turn,z,p: (917+((turn or .5)-.5)*140, 940-10*(z-52.5)) if turn is not None else (917+5*p[0], 940+5*p[1])
    shell.turned([(10.4,50), (10.4,55)], 12-4*level, thread)
    shell.prism(head, 7, 'graphite')
    shell.prism([(-6,69), (-6,71.4), (12.5,71.4), (17,70), (27.4,57.5), (27.8,55), (27.8,12), (31,5),
                 (28.6,4.2), (25.4,11), (25.4,55.5), (15.8,68), (12,69)], 5, 'steel')
    if level == 0:
        for side in (-1,1):
            for x in (-5.2,5.2):
                shell.stud([x,7*side,62], [0,side,0], [(0,2.5), (1.3,1.8)], 6, 'steel')
    shell.stud([-9,0,62], [-1,0,0], [(0,1.45), (4.4,1.45)], 6-level, 'brass')
    # The pull ring is a rounded triangle, one corner on the pin: nothing like the round one of the smoke.
    first = len(shell.faces)
    steps, sides, wire = (15,6,1.25) if not level else (9,3,1.25)
    wide = lambda t: 7.4+2.6*(.5+.5*math.cos(3*t))**1.5
    rings = []
    for t in np.arange(steps)*math.tau/steps:
        out = np.array([math.cos(t), 0, math.sin(t)])
        rings.append([[-13.4-10-wire,0,62] + out*(wide(t)+wire*math.cos(s)) + [0,wire*math.sin(s),0]
                      for s in np.arange(sides)*math.tau/sides])
    for i in range(steps):
        shell.bridge(rings[i-1], rings[i], 'brass')
    shell.soften(first, 75)


# ---- molly: a ribbed returnable bottle, its fuel, a peeling ration label, three turns of wire and a kitchen cloth ----
MOLLY = {'wire': (636,948,100), 'paper': (744,948,100)}
GLASS_ALPHA = .34
FUEL_AT = 6                      # where the fuel stands in the bottle
LABEL = (-58,-12)                # foot and head of the label, on the front third of the bottle


def glass_uv(turn, z, p=None):
    if turn is None:
        return (960+1.7*p[0], 948+1.7*p[1])
    return (16+992*turn, 196-2.2*z)


def fuel_uv(turn, z, p=None):
    if turn is None:
        return (852+1.7*p[0], 948+1.7*p[1])
    return (16+992*turn, 396-1.6*(z-FUEL_AT))


def label_uv(turn, z):
    return (16+544*(turn*3-.25), 944-(z-LABEL[0])*396/46)


def rag_uv(share, along):
    return (584+296*share, 860-312*along)


BOTTLE = [
    [(27.5,-80), (32,-76), (32,-69.5), (30.2,-67.5), (30.2,12.5), (32,14.5), (32,20), (30.9,26), (27.6,33),
     (22.4,40), (17.2,46.6), (14.2,53), (13,59), (13,74), (15.9,76.5), (15.9,81.5), (14.4,84), (11,84), (10.2,58), (14.6,46), (25.2,32.5), (28,22), (28,-73)],
    [(28,-80), (32,-76), (32,-69), (30.2,-67), (30.2,12.5), (32,15), (32,20), (27.6,33), (17.2,46.6), (13,59), (13,75), (15.9,77), (15.9,82), (14.4,84)],
    [(32,-80), (32,20), (27,34), (13,58), (13,75), (15.5,77), (15.5,84)],
    [(32,-80), (32,20), (13,56), (10,122)]
]


def molly(shell, level):
    n = [24,16,12,8][level]
    shell.turned(BOTTLE[level], n, glass_uv)
    if level == 3:
        return
    if level == 0:
        shell.sheer.update(range(len(shell.faces)))
        shell.turned([(28,-72.4), (28,FUEL_AT)], n, fuel_uv)
        # The paper is on the glass but for the corners the damp has got under.
        lift = {(8,4):8.5, (8,3):5, (8,2):1.2, (7,4):4, (7,3):1.8, (6,4):.9, (0,0):2.6, (0,1):.5, (1,0):.7}
        rows = [LABEL[0], -44, -28, -18, LABEL[1]]
        first = len(shell.faces)
        front, back = ([[polar((i+2)/24, 30.2+thick+lift.get((i,k),0), z-(.4 if z>-30 else -.4)*lift.get((i,k),0))
                         for k,z in enumerate(rows)] for i in range(9)] for thick in (.35,0))
        for i in range(8):
            for k in range(4):
                spots = [(i,k), (i+1,k), (i+1,k+1), (i,k+1)]
                shell.face([front[a][b] for a,b in spots], [label_uv((a+2)/24, rows[b]) for a,b in spots])
                shell.face([back[a][b] for a,b in spots[::-1]], 'paper')
        edge = [(i,0) for i in range(8)] + [(8,k) for k in range(4)] + [(i,4) for i in range(8,0,-1)] + [(0,k) for k in range(4,0,-1)]
        for a,b in zip(edge, edge[1:]+edge[:1]):
            shell.face([back[a[0]][a[1]], back[b[0]][b[1]], front[b[0]][b[1]], front[a[0]][a[1]]], 'paper')
        shell.soften(first)
    # Three turns of fence wire hold the cloth's tail down, the end twisted off.
    if level < 2:
        first = len(shell.faces)
        wire, turns = (1.1,(62,64.6,67.2)) if not level else (2.2,(64.6,))
        sides = 12-4*level
        for z in turns:
            loops = [[polar((i+.5)/sides, 13/math.cos(math.pi/sides)+wire*(1-math.cos(s)), z+wire*math.sin(s))
                      for s in np.arange(4)*math.tau/4] for i in range(sides)]
            for i in range(sides):
                shell.bridge(loops[i-1], loops[i], 'wire')
        if not level:
            # its loose end, bent up
            out = polar(1/48,1,0)
            side = np.cross([0,0,1], out)
            shell.loft([[out*(13*math.cos(math.pi/24)+r-.8*bent*math.sin(t))+side*(s+math.cos(t))+[0,0,z+math.sin(t)*(1-.6*bent)]
                         for t in np.arange(5)*math.tau/5] for r,z,s,bent in [(0,70.2,0,0), (3.2,70.4,.4,.2), (6.2,72,-.2,.7), (7.6,75.4,.5,1)]],
                       lambda k,i: (600+i*14, 990-k*24))
        shell.soften(first, 100)
    rag(shell, level)


# height, radius, lean to the left, depth of the folds, how far it is wrung
CLOTH = [(84,12.4,0,0,0), (87,11.5,0,.04,.1), (91.5,11.3,.1,.12,.3), (97,13,.3,.2,.5), (103,14.6,.9,.28,.7), (108.5,14,2.2,.34,.95),
         (114,11.4,4.4,.38,1.2), (118.5,8.2,7,.4,1.45), (122,4.9,9.8,.34,1.7), (123.8,2.1,12,.2,1.9)]


def pleats(a, wrung):
    return .66*np.cos(5*a+1+wrung) + .34*np.cos(3*a-2*wrung)


def rag(shell, level):
    """Wrung cloth standing out of the mouth of the bottle, one end of it hanging down outside."""
    first = len(shell.faces)
    m = [16,8,6][level]
    rows = [CLOTH, [CLOTH[i] for i in (0,2,4,6,9)], [CLOTH[i] for i in (0,4,9)]][level]
    loops = []
    for z,r,lean,fold,wrung in rows:
        a = np.arange(m)*math.tau/m
        deep = r*(1 + fold*pleats(a, wrung))
        loops.append([np.array([x-lean, y-.35*lean, z+4.2*fold*math.sin(2*t+.12*z)]) for x,y,t in zip(deep*np.cos(a), deep*np.sin(a), a)])
    span = lambda k: (rows[k][0]-84)/40
    cut = [(2 if not level else 1,m-1), (2 if not level else 1,0)] if level < 2 else []
    shell.loft(loops, lambda k,i: rag_uv(i/m, span(k)), hole=cut)
    if cut:
        # The tail leaves through the two sides taken out above, turns over the lip and hangs past the wire.
        a,b = (loops[k] for k in (cut[0][0], cut[0][0]+1))
        root = [a[-1],a[0],a[1],b[1],b[0],b[-1]]
        out = sum(root)/6*[1,1,0]
        out /= np.linalg.norm(out)
        side = np.cross([0,0,1], out)
        path = [(16.8,96.4,6.6,-.2), (20.6,93,7.6,.1), (21.6,85,8.4,.5), (20.2,75,8.7,.2), (19.7,65,8.4,-.4), (21.4,55.5,7.4,-1), (23,49.5,4.8,-2.2)]
        if level:
            path = path[1::2]
        tail = [root]
        for j,(r,z,w,skew) in enumerate(path):
            before = path[j-1] if j else (12,94)
            along = np.array([r-before[0], z-before[1]])
            along /= np.linalg.norm(along)
            thick = np.array([-along[1], along[0]])*1.25          # to the outside of the bend
            inner, outer = (out*(r-q*thick[0]) + [0,0,z-q*thick[1]] for q in (1,-1))
            sag = out*.9*(1 if j%2 else -1)
            tail.append([inner-side*(w-skew), inner+sag, inner+side*(w+skew), outer+side*(w+skew), outer+sag, outer-side*(w-skew)])
        flat = [0,.42,.84,.95,1.42,1.95]
        shell.loft(tail, lambda k,i: (888+120*(flat[i%6] if i<6 else 2)/2, 548+312*k/(len(tail)-1)), foot=False)
    shell.soften(first, 50)


def lettering():
    from PIL import Image, ImageDraw, ImageFont
    sheet = Image.new('L', (1024,1024))
    draw = ImageDraw.Draw(sheet)
    font = ImageFont.truetype(str(ASSETS/'ui/fonts/bigshoulders-stencil-var.ttf'), 160)
    font.set_variation_by_name('ExtraBold')

    def stamp(text, x, y, w, h):
        src = Image.new('L', (3200,240))
        ImageDraw.Draw(src).text((8,0), text, font=font, fill=255)
        glyphs = src.crop(src.getbbox()).resize((w,h), Image.Resampling.LANCZOS)
        sheet.paste(glyphs, (x-w//2,y-h//2))

    # A watchtower eye above the two banks of the river.
    for cx in (264,760):
        x,y = cx-88,312
        draw.polygon([(x-26,y-3),(x,y-30),(x+26,y-3),(x,y+11)], fill=255)
        draw.ellipse((x-10,y-15,x+10,y+5), fill=0)
        draw.ellipse((x-5,y-10,x+5,y), fill=255)
        for k in (8,17):
            draw.line([(x-25,y+k),(x,y+14+k),(x+25,y+k)], fill=255, width=5)
        stamp('DIR-CIV · ZONA 04', cx, 264, 214, 18)
        stamp('FUMO' if cx == 264 else 'DC–04', cx+32,312,158,58)
        stamp('CONTROLO DE MULTIDÕES', cx, 362, 232, 21)
        stamp('S/N   RB4-7193-08', cx, 392, 161, 13)
        for sign in (-1,1):
            for i in range(3):
                a = cx + sign*(148+i*18)
                draw.line([(a,288),(a+sign*13,312),(a,336)], fill=255, width=8)
            draw.line([(cx+sign*88,392),(cx+sign*115,392)], fill=255, width=3)
    for cx in (16,512,1008):
        for i in range(21):
            x = cx-39+i*4
            draw.line([(x,280),(x,330)], width=1+(i*7%3), fill=255)
        stamp('04  /  LOTE 71', cx,353,94,15)
    stamp('DC  04', 160,830,125,44)
    return np.asarray(sheet, dtype=np.float32)/255


class Paint:
    """Colour, roughness and metal of one atlas, laid on in coats."""

    def __init__(self, seed, rgb, rough, metal):
        self.rng = np.random.default_rng(seed)
        self.y, self.x = np.indices((1024,1024), dtype=np.float32)
        self.metal = np.full(self.x.shape, metal, np.float32)
        self.rough = np.full_like(self.metal, rough)
        self.color = np.empty(self.x.shape+(3,), np.float32)
        self.color[:] = rgb

    def noise(self, w, h):
        from PIL import Image
        field = self.rng.standard_normal((h,w), dtype=np.float32)
        return np.asarray(Image.fromarray(field).resize((1024,1024), Image.Resampling.BICUBIC))

    def coat(self, mask, rgb, r, m):
        a = np.clip(np.asarray(mask, np.float32), 0, 1)
        self.color[:] += a[...,None] * (np.array(rgb, np.float32)-self.color)
        self.rough[:] += a * (r-self.rough)
        self.metal[:] += a * (m-self.metal)

    def scratches(self, count):
        from PIL import Image, ImageDraw
        sheet = Image.new('L', (1024,1024))
        d = ImageDraw.Draw(sheet)
        for _ in range(count):
            a,b = self.rng.integers(0,1024,2)
            dx,dy = self.rng.normal(0,[12,6])
            d.line((a,b,a+dx,b+dy), fill=int(self.rng.integers(60,256)))
        return np.asarray(sheet, dtype=np.float32)/255

    def maps(self, ao, height):
        gy,gx = np.gradient(height)
        normal = np.stack([-gx,gy,np.ones_like(self.x)], axis=-1)
        normal /= np.linalg.norm(normal, axis=-1, keepdims=True)
        return {'basecolor':self.color/255, 'normal':.5+normal*.5, 'orm':np.stack([ao,self.rough,self.metal],-1)}


def smoke_maps(level):
    """Bake the cylindrical relief and the material masks straight into the shared UV layout."""
    from wspack import sstep
    paint = Paint(411, [103,112,81], .46, .23)
    x,y,noise,coat = paint.x,paint.y,paint.noise,paint.coat
    color,rough,metal = paint.color,paint.rough,paint.metal
    z = (345-y)/5
    stain = noise(26,22)
    pits = noise(180,180)
    grain = noise(1024,1024)
    brush = noise(9,896)
    blot = .54*noise(65,65) + .36*pits + .26*grain
    scrape = paint.scratches(910)

    collar = (z > 36) | (z < -37)
    coat(collar, [77,91,103], .35, .63)
    coat((z>56) | (z<-54), [114,124,127], .32, .78)
    coat((x>625)&(y>650)&(x>823), [59,68,74], .39, .66)
    coat((x>625)&(y>650)&(x<=823), [160,169,170], .31, .75)
    coat((x>625)&(x<=823)&(y>830), [226,174,79], .34, .67)
    coat((x>823)&(y>830), [34,37,39], .57, .41)
    radial = np.hypot((x-4)%312-156,y-830)
    rings = (x<622)&(y>=650)
    seam = np.zeros_like(x)
    raised = np.zeros_like(x)
    for h in [-52,-41,-37,-34,-25,-23,-15,29,36,49,56,62]:
        seam += np.exp(-((z-h)/1.15)**2)
    for h in [-54,-39,-32,-28,-21,-17,31,34,50,53,58]:
        raised += np.exp(-((z-h)/.65)**2)
    seam += rings * np.exp(-((radial-104)/4)**2)
    raised += rings * np.exp(-((radial-112)/4)**2)
    coat(seam*.67, [31,35,34], .53, .42)
    coat(raised*.54, [160,165,155], .33, .71)
    # Warning paint and the serial plate. Worn edges reveal a layer of red oxide primer.
    band = ((z>=19.1)&(z<28.5)) | ((z>-32)&(z<-28))
    coat(band, [239,175,38], .42, .16)
    coat(band & (z>0) & (((x+y*.55)%62)<19), [43,48,42], .45, .2)
    coat(((z>13.3)&(z<19.1)) | ((z<-38)&(z>-40.5)), [172,47,28], .43, .14)
    coat((z<-6.8)&(z>-12.5), [55,64,59], .43, .38)
    ink = lettering() * (1-sstep(.86,1.45,blot))
    coat(ink, [240,234,201], .47, .12)
    # Both lower meshes also retain the recesses and fasteners in their normal and AO maps.
    u = (x-16)%124
    dx = (u-124/3)/5.27
    dy = np.minimum(abs(z-43.5),abs(z+46.5))
    lip = np.hypot(np.maximum(abs(dx)-4.3,0),dy)
    soot = sstep(5.1,2.2,lip+.22*pits)
    hole = sstep(2.95,2.35,lip)
    bolt = np.hypot(((u-103.333+62)%124-62)/5.27,dy)
    coat(soot, [40,35,31], .72, .19)
    coat(hole, [10,12,14], .8, .06)
    coat(np.exp(-((lip-3.1)/.27)**2)*.75, [145,146,136], .37, .72)
    coat(sstep(3.4,2.8,bolt), [36,36,34], .49, .4)
    fastener = sstep(2.56,2.17,bolt)
    coat(fastener, [153,153,139], .32, .8)
    coat(sstep(1.2,.9,bolt), [30,34,38], .62, .28)
    # Pressed reinforcement channel in the spring lever, with two chipped red witness marks.
    spoon = (x>540)&(x<616)&(y>650)
    slot = np.hypot(abs(x-578),np.maximum(abs(y-810)-82,0))
    pressed = sstep(14,9,slot)*spoon
    coat(spoon, [129,141,143], .32, .71)
    coat(pressed, [80,93,99], .39, .59)
    coat(spoon & (((y>934)&(y<948))|((y>918)&(y<925))), [181,48,29], .41, .18)
    rust = sstep(.24,1.05,blot+.26*stain)*np.clip(seam+.15*raised+.4*soot,0,1)
    coat(rust, [152,74,38], .69, .14)
    chip = sstep(1.37,1.66,blot+.55*raised+.36*band+scrape)
    coat(chip+scrape*.52, [181,176,154], .3, .81)
    color *= (1+.075*stain+.083*blot+.032*grain+.043*brush*metal)[...,None]
    rough += .067*blot+.04*brush+.035*grain-.095*sstep(.54,1.4,stain)
    ao = 1-.34*seam-.36*soot-.22*hole-.16*rust-.21*np.exp(-((bolt-2.6)/.6)**2)
    height = (.055*grain+.11*blot+.038*brush+.23*ink+.25*band-.58*scrape
              -1.6*pressed-.64*chip-.88*seam+.67*raised-2.6*hole+1.32*fastener-.7*sstep(1.2,.85,bolt))
    return paint.maps(ao, height)


class Print:
    """A sheet of marks in white on black, the size of the atlas, one per ink."""

    def __init__(self, font='bigshoulders-stencil-var.ttf', weight='ExtraBold'):
        from PIL import Image, ImageDraw, ImageFont
        self.sheet = Image.new('L', (1024,1024))
        self.draw = ImageDraw.Draw(self.sheet)
        self.font = ImageFont.truetype(str(ASSETS/'ui/fonts'/font), 160)
        self.font.set_variation_by_name(weight)

    def text(self, words, x, y, w, h, turn=0):
        """`words` stretched to w x h pixels about (x, y)."""
        from PIL import Image, ImageDraw
        src = Image.new('L', (4200,260))
        ImageDraw.Draw(src).text((8,8), words, font=self.font, fill=255)
        glyphs = src.crop(src.getbbox()).resize((w,h), Image.Resampling.LANCZOS).rotate(turn, Image.Resampling.BICUBIC, expand=True)
        self.sheet.paste(255, (x-glyphs.width//2, y-glyphs.height//2), glyphs)

    def eye(self, x, y, k=1.):
        """The watchtower eye above the two banks of the river."""
        d = self.draw
        d.polygon([(x+a*k,y+b*k) for a,b in [(-26,-3),(0,-30),(26,-3),(0,11)]], fill=255)
        d.ellipse((x-10*k,y-15*k,x+10*k,y+5*k), fill=0)
        d.ellipse((x-5*k,y-10*k,x+5*k,y), fill=255)
        for b in (8,17):
            d.line([(x-25*k,y+b*k),(x,y+(14+b)*k),(x+25*k,y+b*k)], fill=255, width=max(2,round(5*k)))

    def bars(self, x, y, w, h):
        a = x-w/2
        i = 0
        while a < x+w/2:
            thick = 1+(i*7%3)
            self.draw.rectangle((a,y-h/2,a+thick-1,y+h/2), fill=255)
            a += thick+2+(i*5%2)
            i += 1

    def mask(self):
        return np.asarray(self.sheet, dtype=np.float32)/255


def flash_maps(level):
    """Turned bright steel with burnt ports, a knurled ring each side of the enamelled compliance band, blackened caps."""
    from wspack import sstep
    q = Paint(707, [164,169,171], .30, .86)
    x,y,coat = q.x,q.y,q.coat
    z = (360-y)/7
    wall = y<712
    stain,pits,grain = q.noise(26,22),q.noise(180,180),q.noise(1024,1024)
    brush = q.noise(7,940)
    blot = .54*q.noise(65,65) + .36*pits + .26*grain
    scrape = q.scratches(760)

    cap = wall & (abs(z)>36)
    knurl = wall & (abs(z)>13.4) & (abs(z)<18.6)
    band = wall & (abs(z)<12.6)
    plates = ~wall & (x<540)
    coat(cap|plates, [58,66,74], .40, .74)
    spoon = (x>=540)&(x<620)&~wall
    stock = lambda name: ~wall & (abs(x-FLASH[name][0])<96) & (abs(y-FLASH[name][1])<75)
    coat(stock('graphite'), [52,59,66], .42, .7)
    coat(stock('steel')|spoon, [170,176,178], .30, .8)
    coat(stock('brass'), [186,46,30], .38, .22)
    coat(stock('iron'), [112,116,116], .40, .78)
    thread = stock('iron')*(.5+.5*np.cos(math.tau*(y-940)/7))

    # The knurl is two threads cut across each other.
    saw = lambda a: abs((a%1)-.5)*2
    diamond = knurl*np.minimum(saw((x-16)/992*71+y/11.3), saw((x-16)/992*71-y/11.3))
    coat(knurl, [120,126,130], .36, .82)
    coat(knurl*sstep(.34,.05,diamond), [40,42,42], .62, .4)

    # Enamel, stamped through to the steel.
    coat(band, [226,226,212], .36, .06)
    coat(band&(abs(z)>10.5)&(abs(z)<11.7), [184,44,28], .40, .08)
    ink, small = Print(), Print('bigshoulders-var.ttf')
    for cx,big,low in ((264,'SILÊNCIO','CONFORMIDADE'),(760,'CONFORMIDADE','SILÊNCIO')):
        ink.text('DIR-CIV · ZONA 04', cx, 306, 236, 19)
        ink.text(big, cx, 357, 250 if big == 'SILÊNCIO' else 276, 62 if big == 'SILÊNCIO' else 50)
        ink.text(low, cx, 409, 176 if low == 'CONFORMIDADE' else 128, 22)
        for sign in (-1,1):
            for i in range(2):
                a = cx+sign*(158+i*15)
                ink.draw.line([(a,338),(a+sign*11,357),(a,376)], fill=255, width=7)
            ink.draw.line([(cx+sign*104,409),(cx+sign*146,409)], fill=255, width=3)
    for cx in (16,512,1008):
        ink.eye(cx, 345, 1.05)
        ink.text('LOTE 22-B', cx, 398, 66, 14)
    # Caps: one code or a pair of arrows to a flat; a number under the foot; an order along the lever.
    mark = Print()
    for k in range(6):
        cx = round(16+992*(k+.5)/6)
        if k%2:
            mark.text('DC-04', cx, 661, 78, 30)
        else:
            mark.text('F  22 / 04', cx, 661, 100, 22)
        for i in range(2):
            mark.draw.line([(cx-16+i*18,42),(cx-4+i*18,59),(cx-16+i*18,76)], fill=255, width=7)
    mark.text('04', 160, 862, 74, 62)
    mark.text('NÃO LARGAR', 578, 868, 164, 20, 90)
    ink = ink.mask()*(1-sstep(1.0,1.6,blot))
    mark = mark.mask()*(1-sstep(.8,1.4,blot))
    coat(ink, [30,34,37], .5, .2)
    coat(mark*~spoon, [214,216,204], .46, .1)

    # Pressed channel of the lever, its order in it, and two red witness marks at the foot.
    slot = np.hypot(abs(x-578), np.maximum(abs(y-866)-92,0))
    pressed = sstep(21,16,slot)*spoon
    coat(pressed, [128,136,140], .36, .7)
    coat(mark*spoon, [32,35,38], .5, .3)
    coat(spoon&(((y>976)&(y<988))|((y>962)&(y<969))), [186,46,30], .4, .18)

    # Ports: a sharp lip, soot thrown outward, and the straw and blue the heat leaves in steel.
    dx = ((x-16)%124-62)/8.8
    dz = np.minimum(abs(z-27.1),abs(z+27.1))
    lip = np.hypot(np.maximum(abs(dx)-1.5,0), np.maximum(abs(dz)-4.4,0))*wall + 99*~wall
    lip[abs(z)<20] = 99
    heat = lip+.5*stain+.25*pits
    coat(sstep(5.0,3.2,heat)*.34, [176,142,96], .32, .82)
    coat(sstep(3.4,2.2,heat)*.55, [92,98,126], .34, .8)
    coat(sstep(2.7,1.3,lip+.35*pits), [42,38,35], .66, .3)
    hole = sstep(1.32,1.05,lip)
    coat(hole, [9,10,11], .85, .05)
    coat(np.exp(-((lip-1.42)/.16)**2)*.8, [206,208,204], .26, .85)

    seam = np.zeros_like(x)
    for h in (12.9,19.2,35.6):
        seam += np.exp(-((abs(z)-h)/.55)**2)*wall
    raised = np.zeros_like(x)
    for h in (13.5,18.5,37.4,48.6):
        raised += np.exp(-((abs(z)-h)/.35)**2)*wall
    corner = np.minimum((x-16)%(992/6), (-(x-16))%(992/6))
    raised += cap*np.exp(-(corner/2.4)**2)
    foot = np.hypot(x-160,y-862)
    seam += plates*(np.exp(-((foot-54)/2.5)**2)+np.exp(-((foot-104)/2.5)**2))
    coat(seam*.72, [28,31,31], .6, .35)
    coat(raised*.6, [186,190,188], .27, .85)
    rust = sstep(.5,1.25,blot+.3*stain)*np.clip(seam+.12*cap+.18*stock('iron')+.1*stock('graphite'),0,1)
    coat(rust, [146,72,38], .7, .16)
    enamel = np.maximum(band, stock('brass'))
    chip = sstep(1.35,1.62,blot+.42*raised+.32*enamel+.8*scrape)
    coat(np.maximum(chip*np.maximum(enamel,cap), scrape*.35), [182,186,184], .28, .84)
    grime = sstep(.35,1.4,stain+.5*pits)
    coat(grime*.15*(1-hole), [66,62,52], .55, .3)
    q.color *= (1+.05*stain+.05*blot+.03*grain+.075*brush*q.metal)[...,None]
    q.rough += .05*blot+.055*brush*q.metal+.03*grain-.08*sstep(.5,1.4,stain)
    ao = 1-.38*seam-.55*hole-.22*sstep(2.4,1.3,lip)-.3*knurl*sstep(.5,.05,diamond)-.12*rust-.25*thread
    height = (.05*grain+.08*blot+.06*brush*(q.metal>.5)+1.5*sstep(0,.8,diamond)*knurl-.9*ink-.5*mark+.3*band-.5*scrape
              -.6*chip*enamel-1.0*seam+.6*raised-2.4*hole-1.8*pressed-1.1*thread)
    return q.maps(ao, height)


def ration_label():
    """The paper on the bottle: 544 x 396 pixels at (16, 548). Returns the masks of its black and its red ink."""
    black, red, stamp = Print('bigshoulders-var.ttf'), Print(), Print()
    left,top = 16,548
    red.draw.rectangle((left+14,top+14,left+530,top+72), fill=255)
    knock = Print()
    knock.text('DIR-CIV · ZONA 04', left+272, top+43, 430, 36)
    black.text('COMBUSTÍVEL', left+272, top+128, 492, 78)
    # what it is, in a rhomb, as on any drum of it
    d = black.draw
    cx,cy = left+92,top+252
    d.polygon([(cx-72,cy),(cx,cy-72),(cx+72,cy),(cx,cy+72)], outline=255, width=7)
    d.polygon([(cx-6,cy-48),(cx+25,cy-2),(cx+22,cy+20),(cx,cy+34),(cx-23,cy+20),(cx-26,cy-4),(cx-14,cy-14),(cx-13,cy-28)], fill=255)
    d.polygon([(cx+2,cy-8),(cx+10,cy+10),(cx+2,cy+26),(cx-9,cy+16),(cx-6,cy+4)], fill=0)
    black.text('INFLAMÁVEL', left+262, top+202, 158, 27)
    black.text('RAÇÃO', left+232, top+250, 98, 42)
    black.text('0,5 L', left+262, top+302, 158, 44)
    black.bars(left+448, top+246, 142, 88)
    black.text('SENHA Nº 0471-B', left+448, top+308, 142, 18)
    d.line([(left+14,top+342),(left+530,top+342)], fill=255, width=3)
    black.text('VASILHAME A DEVOLVER  ·  SÓ COM SENHA', left+272, top+365, 470, 20)
    # the office's stamp, never straight
    stamp.draw.ellipse((left+300,top+170,left+470,top+340), outline=255, width=8)
    stamp.draw.ellipse((left+318,top+188,left+452,top+322), outline=255, width=3)
    stamp.eye(left+385, top+236, 1.25)
    stamp.text('CONFORMIDADE', left+385, top+290, 116, 21, 9)
    return black.mask(), red.mask()*(1-knock.mask()), stamp.mask()


def molly_maps(level):
    """Glass, fuel, paper, cloth and wire. The lower levels are one opaque skin: what shows through the glass is painted on."""
    from wspack import sstep
    q = Paint(233, [120,116,106], .5, .1)
    x,y,coat = q.x,q.y,q.coat
    turn = (x-16)/992
    stain,pits,grain = q.noise(26,22),q.noise(180,180),q.noise(1024,1024)
    blot = .54*q.noise(65,65) + .36*pits + .26*grain
    wisp,chalk = q.noise(60,11),.6*q.noise(150,340)+.4*q.noise(420,940)        # (the glass is squeezed upright in the atlas)
    scrape = q.scratches(700)
    height = (.05*grain+.05*blot)*(y>540)*(1-(abs(x-852)<52)*(y>880))
    ao = np.ones_like(x)
    rib = np.cos(math.tau*30*turn)

    # --- glass, bottle green, chalked where it has rubbed along with others in the crate
    glass = y<380
    z = (196-y)/2.2
    body = glass&(z>-67)&(z<12.4)
    coat(glass|((x>905)&(y>880)), [26,60,48], .06, 0)
    coat(body*(.5-.5*rib)*.5, [10,28,22], .10, 0)
    coat(body*sstep(.8,1,rib)*.62, [168,208,188], .05, 0)
    crate = np.exp(-((z-17.2)/2.6)**2)+np.exp(-((z+72.8)/3)**2)+.55*np.exp(-((z-79)/2.4)**2)
    coat(glass*crate*sstep(-.6,1.1,chalk)*.62, [176,194,182], .5, 0)
    coat(glass*sstep(.5,1.7,chalk+.5*stain)*.3, [96,92,66], .5, 0)
    # drops of the morning on it
    beads = Print()
    for _ in range(330):
        a,b = q.rng.integers(16,1008), q.rng.integers(12,372)
        r = float(q.rng.uniform(1.2,3.6))
        beads.draw.ellipse((a-r,b-r*1.25,a+r,b+r*1.25), fill=255)
    beads = beads.mask()*glass
    coat(beads*.3, [150,190,174], .03, 0)
    height += body*1.5*np.sqrt(np.clip(.5+.5*rib,0,1)) + beads*1.1

    # --- fuel: thin and bright at the top, a dark red-brown at the foot, ribbed by the glass in front of it
    fuel = (y>=380)&(y<536)
    deep = np.clip((y-396)/126,0,1)
    coat(fuel, [238,140,26], .12, 0)
    coat(fuel*sstep(.05,.6,deep), [198,88,14], .14, 0)
    coat(fuel*sstep(.45,1.05,deep), [118,42,10], .16, 0)
    coat(fuel*(.5-.5*rib)*.34, [92,38,10], .2, 0)
    coat(fuel*sstep(.6,1,rib)*sstep(1.2,.2,deep)*.42, [255,190,86], .1, 0)
    coat(fuel*sstep(.5,1.5,wisp)*.25, [255,176,70], .16, 0)
    coat(fuel*sstep(2.6,1.2,y-396), [255,214,120], .08, 0)
    coat(fuel*np.exp(-((y-399.6)/1.2)**2)*.85, [122,54,10], .2, 0)
    top = (abs(x-852)<52)&(y>880)
    coat(top, [236,150,48], .06, 0)
    coat(top*np.exp(-((np.hypot(x-852,y-948)-47)/1.6)**2), [255,214,120], .08, 0)

    # --- the label
    paper = (x<572)&(y>=540)&(y<952)
    coat(paper|((x>690)&(x<798)&(y>880)), [214,199,158], .82, 0)
    edge = np.minimum.reduce([x-16,560-x,y-548,944-y])
    black,red,stamp = ration_label()
    worn = 1-.85*sstep(1.15,1.75,blot+.3*stain)
    coat(paper*red*worn, [176,42,28], .74, 0)
    coat(paper*black*worn, [34,32,30], .7, 0)
    coat(paper*stamp*sstep(-.7,.6,blot+.5*pits)*.72, [62,58,132], .7, 0)
    wet = sstep(.2,.9,stain+.4*pits+.9*sstep(120,0,944-y))*paper
    coat(wet*.5, [142,112,66], .45, 0)
    coat(paper*sstep(1.35,1.85,blot+.25*stain+1.1*sstep(12,0,edge)), [232,222,192], .9, 0)
    coat(paper*sstep(9,0,edge)*.55, [122,98,62], .85, 0)
    fold = np.exp(-((y-746+2*wisp)/1.6)**2)*paper
    coat(fold*.6, [236,226,200], .9, 0)
    height += paper*(.22*pits+.3*stain*sstep(.2,.9,wet)) - fold*.8

    # --- the cloth: a kitchen towel, soaked in the fuel, burnt at the end
    cloth = (x>572)&(y>=540)&(y<872)
    tail = cloth&(x>884)
    along = np.where(tail, .56*(860-y)/312, (860-y)/312)
    weave = np.sin(x*math.pi/1.9)*np.sin(y*math.pi/1.9)
    coat(cloth, [206,196,172], .92, 0)
    check = sstep(3.4,2.2,abs((x-584)%74-37))+sstep(1.8,1.0,abs((x-584)%74-28))
    check += sstep(3.6,2.4,abs((y-560)%78-39))
    coat(cloth*np.clip(check,0,1)*.85, [168,52,42], .92, 0)
    soak = sstep(.56,.26,along+.09*stain+.04*pits)
    coat(cloth*soak*.86, [84,56,24], .26, 0)
    coat(cloth*sstep(.4,1.4,stain+.5*pits)*.5, [58,40,22], .3, 0)
    burnt = along+.055*stain+.04*pits+tail*sstep(800,868,y)*.75
    coat(cloth*sstep(.52,.68,burnt)*.8, [92,52,26], .8, 0)
    coat(cloth*sstep(.62,.74,burnt), [22,19,17], .95, 0)
    coat(cloth*sstep(.86,.97,burnt+.05*grain)*.5, [88,86,82], .96, 0)
    share = np.array(CLOTH).T
    rise = (share[0]-84)/40
    inward = np.interp(along, rise, share[3])*sstep(.35,-.9,pleats(math.tau*(x-584)/296, np.interp(along, rise, share[4])))*(cloth&~tail)
    q.color *= (1-1.5*inward)[...,None]
    ao -= 1.6*inward
    crease = q.noise(34,9)
    height += cloth*(.55*weave*(1-.6*sstep(.62,.74,burnt))+1.6*crease)
    ao -= cloth*.28*sstep(.2,1.4,-crease)

    # --- wire
    wire = (abs(x-636)<54)&(y>880)
    coat(wire, [122,124,120], .40, .8)
    coat(wire*sstep(.7,1.5,blot+.3*stain)*.8, [120,70,44], .7, .3)
    chip = glass*sstep(1.45,1.7,blot+.9*scrape)
    coat(chip*.7, [206,220,212], .4, 0)
    height -= .4*chip

    if level:
        # one skin: sample the fuel below its line and the paper in front, darken the empty glass, keep the ribs' shine
        put = lambda mask,sx,sy: [a.__setitem__(mask, a[np.clip(sy,0,1023).astype(int)[mask], np.clip(sx,0,1023).astype(int)[mask]]) for a in (q.color,q.rough,ao)]
        coat(glass&(z>FUEL_AT), [30,56,46], .08, 0)
        coat(glass*(z>FUEL_AT)*sstep(.55,1,np.cos(math.tau*4*turn))*.55, [150,184,170], .06, 0)
        filled = glass&(z<=FUEL_AT)&(z>-74)
        put(filled, x, 396-1.6*(z-FUEL_AT))
        third = turn*3-.25
        put(glass&(third>0)&(third<1)&(z>LABEL[0])&(z<LABEL[1]), 16+544*third, 944-(z-LABEL[0])*396/46)
        for h,w in ((62,1.2),(64.6,1.2),(67.2,1.2)):
            coat(glass*sstep(w,w*.6,abs(z-h)), [140,130,114], .45, .7)
    q.color *= (1+.05*stain+.05*blot+.03*grain)[...,None]
    q.rough += .03*blot+.03*grain
    return q.maps(ao, height)


# ---- the free hand's lighter: petrol-station plastic, its flame end towards the bottle, the wheel under the thumb ----
LIGHT = {'case': (128,128,230), 'print': (384,128,230), 'hood': (640,128,230), 'wheel': (896,128,230), 'lever': (128,384,230)}


def lighter(shell, level):
    def box(rows, stock, face=None):
        loops = [[np.array(p) for p in [(a+c,-h,z),(b-c,-h,z),(b,c-h,z),(b,h-c,z),(b-c,h,z),(a+c,h,z),(a,h-c,z),(a,c-h,z)]] for a,b,h,c,z in rows]
        for k,(a,b) in enumerate(zip(loops, loops[1:])):
            for i in range(8):
                shell.face([a[i-1],a[i],b[i],b[i-1]], face if face and k==1 and i==1 else stock)
        shell.face(loops[0][::-1], stock)
        shell.face(loops[-1], stock)
    box([(-11,11,5,2.6,-31), (-12,12,6,3,-29.6), (-12,12,6,3,24)], 'case', 'print')
    box([(-.6,11.7,5.3,2.6,24), (-.6,11.7,5.3,2.6,36), (.4,10.7,4.4,2.2,37.4)], 'hood')
    box([(-11.6,-9.3,3.4,.6,24), (-11.6,-9.3,3.4,.6,28.6)], 'lever')
    shell.stud([-5,0,28.1], [0,1,0], [(-2.6,3.5), (-1.9,4.1), (1.9,4.1), (2.6,3.5)], 8, 'wheel')


def lighter_maps(level):
    """Yellow plastic gone matt in a pocket, the eye printed on it, a blued hood with the soot of its flame."""
    from wspack import sstep
    q = Paint(90, [206,146,34], .44, .02)
    x,y,coat = q.x,q.y,q.coat
    blot = .54*q.noise(65,65)+.36*q.noise(180,180)+.26*q.noise(1024,1024)
    scrape = q.scratches(900)
    at = lambda name: (abs(x-LIGHT[name][0])<124)&(abs(y-LIGHT[name][1])<124)
    coat(at('hood'), [150,156,160], .32, .86)
    coat(at('hood')*sstep(4,2.6,np.hypot(np.maximum(abs(x-640)-14,0),y-128)), [16,16,17], .8, .1)
    coat(at('hood')*sstep(136,190,y+7*blot)*.7, [62,60,76], .4, .7)
    coat(at('wheel'), [98,100,102], .46, .8)
    coat(at('wheel')*(x%8<3), [30,31,32], .6, .5)
    coat(at('lever'), [176,40,28], .4, .02)
    ink = Print()
    ink.eye(384, 98, .95)
    ink.text('ZONA 04', 384, 144, 64, 17)
    ink = ink.mask()
    ink[:256] = ink[255::-1]                            # (stock is laid on upside down)
    coat(ink*(1-sstep(.9,1.5,blot)), [40,38,34], .5, 0)
    case = at('case')|at('print')
    coat(case*sstep(.9,1.6,blot+.5*scrape), [226,190,110], .6, 0)
    coat(case*sstep(.4,1.5,-blot)*.4, [112,74,26], .6, 0)
    q.color *= (1+.06*blot)[...,None]
    q.rough += .06*blot
    return q.maps(1-.2*sstep(.2,1.2,-blot), .06*blot-.3*ink-.5*scrape-.8*at('wheel')*(x%8<3))


def levels(item):
    return LIGHTER if item == 'lighter' else LEVELS


def square_tangents(path):
    """Blender leaves a few tangents askew to their normals. One is enough for Godot to store the whole mesh uncompressed: a
    second vertex layout, which needs shader pipelines of its own. Those few are put right, the others not touched."""
    data = bytearray(path.read_bytes())
    head = struct.unpack_from('<I', data, 12)[0]
    j = json.loads(data[20:20+head])
    def column(name):
        a = j['accessors'][primitive['attributes'][name]]
        start = 28 + head + j['bufferViews'][a['bufferView']].get('byteOffset',0)
        return np.frombuffer(data, '<f4', a['count']*int(a['type'][3]), start).reshape(a['count'],-1)
    for primitive in j['meshes'][0]['primitives']:
        n, t = column('NORMAL').astype(float), column('TANGENT')
        off = (n*t[:,:3]).sum(1)
        bad = abs(off) > 1e-4
        square = t[bad,:3] - n[bad]*off[bad,None]
        t[bad,:3] = square/np.linalg.norm(square,axis=1)[:,None]
    path.write_bytes(data)


def pack_set(work, out, item):
    import wspack
    maps = None
    for level,(suffix,size,limit) in enumerate(levels(item)):
        if size:
            name = item + suffix
            if level < 2 and item == 'molly' or not maps:      # (its lower levels are painted differently)
                maps = ITEMS[item][2](level)
            square_tangents(work/(name+'.glb'))
            count = wspack.pack(work/(name+'.glb'), out/(name+'.glb'), name, maps, size, sheer=GLASS_ALPHA)
            assert count <= limit, (name,count,limit)


def photos(path, out):
    import bpy
    from mathutils import Vector
    bpy.ops.wm.read_factory_settings(use_empty=True)
    bpy.ops.import_scene.gltf(filepath=str(path))
    box = np.array([o.matrix_world @ Vector(c) for o in bpy.context.scene.objects for c in o.bound_box])
    foot,tall = box[:,2].min(), np.ptp(box[:,2])
    k = tall/.141
    scene = bpy.context.scene
    scene.render.engine = 'CYCLES'
    scene.cycles.device = 'CPU'
    scene.cycles.samples = 12
    scene.cycles.use_denoising = True
    scene.render.resolution_x, scene.render.resolution_y = 760,1120
    scene.render.resolution_percentage = 100
    scene.world = bpy.data.worlds.new('Overcast')
    scene.world.color = (.28,.32,.38)
    scene.view_settings.view_transform = 'AgX'
    scene.view_settings.look = 'AgX - Medium High Contrast'
    target = Vector((0,0,foot+tall/2))
    for pos, power, size, tint in [((-.16,-.21,.23),1.6,.18,(1,.94,.84)),
                                   ((.18,-.13,.08),.67,.12,(.72,.87,1)),
                                   ((.10,.15,.15),2.3,.14,(.77,.91,1))]:
        bpy.ops.object.light_add(type='AREA',location=[v*k for v in pos])
        key = bpy.context.object
        key.data.energy, key.data.size, key.data.color = power*k*k,size*k,tint
        key.rotation_euler = (target-key.location).to_track_quat('-Z','Y').to_euler()
    bpy.ops.mesh.primitive_plane_add(size=10,location=(0,0,foot-.0001))
    mat = bpy.data.materials.new('Ground')
    mat.diffuse_color = (.045,.057,.068,1)
    bpy.context.object.data.materials.append(mat)
    bpy.ops.object.camera_add()
    cam = scene.camera = bpy.context.object
    cam.data.type = 'ORTHO'
    cam.data.ortho_scale = .164*k
    cam.data.clip_start = .01
    out.mkdir(exist_ok=True,parents=True)
    for label, angle, elevation in [('front',0,.065), ('side',90,.105), ('back',180,.06), ('three_quarter',-38,.32)]:
        a = math.radians(angle)
        cam.location = target + Vector((math.sin(a),-math.cos(a),elevation))
        cam.rotation_euler = (target-cam.location).to_track_quat('-Z','Y').to_euler()
        scene.render.filepath = str(out/(label+'.png'))
        bpy.ops.render.render(write_still=True)


ITEMS = {'smoke': (smoke, Shell, smoke_maps),
         'molly': (molly, lambda: Shell(MOLLY), molly_maps),
         'flash': (flash, lambda: Shell(FLASH, (27, 40, lambda y,z: (578+5*y, 985-5.4*(z-12)))), flash_maps),
         'lighter': (lighter, lambda: Shell(LIGHT), lighter_maps)}


def build():
    parser = argparse.ArgumentParser()
    parser.add_argument('items', nargs='+', choices=list(ITEMS))
    parser.add_argument('--out',type=Path,default=ASSETS/'models/weapons')
    parser.add_argument('--renders',type=Path)
    args = parser.parse_args(sys.argv[sys.argv.index('--')+1:])
    args.out.mkdir(exist_ok=True, parents=True)
    for item in args.items:
        with tempfile.TemporaryDirectory() as work:
            for i,(suffix,size,limit) in enumerate(levels(item)):
                shell = ITEMS[item][1]()
                ITEMS[item][0](shell,i)
                tris = sum(len(f)-2 for f in shell.faces)
                assert tris <= limit, (item+suffix,tris,limit)
                shell.export(item+suffix, (Path(work) if size else args.out)/(item+suffix+'.glb'), bool(size))
            # Match the existing weapon packer's system Python environment, including Pillow.
            subprocess.run(['python3', __file__, '--pack', work, args.out, item],check=True)
        if args.renders:
            photos(args.out/(item+'.glb'),args.renders/item)


if __name__ == '__main__':
    if sys.argv[1:2] == ['--pack']:
        pack_set(Path(sys.argv[2]), Path(sys.argv[3]), sys.argv[4])
    else:
        build()
