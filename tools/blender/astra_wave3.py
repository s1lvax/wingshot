"""Wave 3 hard surfaces. Run inside Blender with -- <asset> <finish> <scratch> clay|bake|icon.
Coordinates below are mm, (forward, right, up) on guns, (right, back, up) on the case.
The assembly is drawn in the open position. Every solid on a part shares its pin origin.
"""
import json
import math
import os
import runpy
import sys
from pathlib import Path

import bmesh
import bpy
import numpy as np
from mathutils import Vector

sys.dont_write_bytecode = True
HERE = Path(__file__).resolve().parent
sys.path.insert(0, str(HERE))
import wskit as K

asset, finish, scratch, mode = sys.argv[sys.argv.index('--') + 1:][:4]
case = asset == 'supply_case'
knife = asset == 'butterfly'
work = Path(scratch).resolve() / (asset + '-' + finish)
work.mkdir(parents=True, exist_ok=True)
bpy.ops.wm.read_factory_settings(use_empty=True)
scene = bpy.context.scene
part = 'body'
pivots = {'body': (0, 0, 0), 'handle_safe': (68, 0, 7.3), 'handle_bite': (68, 0, -7.3),
          'lid': (0, 161, 168)}
anchors = {}


def xyz(p):
    x, y, z = p
    return Vector((-y, x, z) if case else (-x, y, z)) * .001


def paint(name, color, metal=.7, rough=.35, glow=0):
    m = bpy.data.materials.new(name)
    m.use_nodes = True
    b = m.node_tree.nodes.get('Principled BSDF')
    rgb = tuple((int(color[i:i+2], 16) / 255) ** 2.2 for i in (0, 2, 4)) + (1,)
    b.inputs['Base Color'].default_value = rgb
    b.inputs['Metallic'].default_value = metal
    b.inputs['Roughness'].default_value = rough
    if glow:
        b.inputs['Emission Color'].default_value = rgb
        b.inputs['Emission Strength'].default_value = glow
    return m


rubber = paint('rubber', '20232b', .05, .62)
black = paint('cerakote', '282e39', .52, .43)
gun = paint('phosphate', '465363', .68, .39)
steel = paint('steel', '94a1ac', .84, .29)
silver = paint('honed', 'e1e9ee', .82, .18)
brass = paint('brass', 'eab654', .72, .29)
ivory = paint('ivory', 'e7e3cc', .2, .47)
amber = paint('amber', 'ff9c23', .31, .35)
red = paint('diode', 'ff2010', .15, .16, 1)
glass = paint('lens', '77242e', .58, .13)
palette = {
    'carbon': ('414d5e', '242d3c', 'e6ad40'), 'gilt': ('e4d7b8', '292735', 'f4bd51'),
    'ember': ('803039', '392334', 'ff691b'), 'field': ('657061', '323d43', 'b3d5a5'),
    'tactical': ('395475', '263341', '35d3fa'), 'apex': ('552740', '2b2034', 'ffb438')}
shell, bed, stripe = palette[finish]
frame = paint('anodized', shell, .65, .34)
inset = paint('inset', bed, .55, .4)
trim = paint('inlay', stripe, .55, .28)
lamp = paint('light', stripe, .1, .2, 1)


def mesh(verts, faces, mat, radius=0, segments=2):
    origin = xyz(pivots[part])
    data = bpy.data.meshes.new(part)
    data.from_pydata([xyz(v) - origin for v in verts], [], faces)
    bm = bmesh.new()
    bm.from_mesh(data)
    bmesh.ops.recalc_face_normals(bm, faces=list(bm.faces))
    bm.to_mesh(data)
    bm.free()
    data.update()
    obj = bpy.data.objects.new('part_' + part if part != 'body' else 'shell', data)
    scene.collection.objects.link(obj)
    obj.location = origin
    data.materials.append(mat)
    if radius:
        b = obj.modifiers.new('Milled edges', 'BEVEL')
        b.width, b.segments = radius * .001, segments
        b.harden_normals = True
        b.limit_method = 'ANGLE'
        b.angle_limit = .36
        n = obj.modifiers.new('Face normals', 'WEIGHTED_NORMAL')
        n.keep_sharp = True
    return obj


def prism(points, center, depth, mat, radius=0, axis=1, segments=2):
    verts = []
    for side in (-1, 1):
        for a, b in points:
            v = [a, b]
            v.insert(axis, center + depth * side / 2)
            verts.append(v)
    n = len(points)
    return mesh(verts, [list(range(n)), list(range(n, 2*n))] +
                [(i, (i+1) % n, (i+1) % n + n, i+n) for i in range(n)], mat, radius, segments)


def box(x, y, z, w, d, h, mat, r=0, bevel=2):
    return prism([(x+w*i*.5, z+h*j*.5) for i, j in [(-1,-1), (1,-1), (1,1), (-1,1)]], y, d, mat, r, segments=bevel)


def pin(x, y, z, r, depth, mat, edge=.12, axis=1, count=24):
    c = [x, y, z]
    u = c.pop(axis)
    return prism([(c[0]+r*math.cos(math.tau*i/count), c[1]+r*math.sin(math.tau*i/count))
                  for i in range(count)], u, depth, mat, edge, axis, 1)


def screw(x, y, z, r, side, rim=steel):
    for scale, off, m, n in [(1, 0, black, 24), (.83, .21, rim, 24), (.53, .42, gun, 16), (.36, .62, rubber, 6)]:
        pin(x, y + off*side, z, r*scale, .29, m, .055, count=n)


def butterfly():
    global part
    anchors.update(grip=(0, 0, 0), tip=(186, 0, 5), muzzle=(186, 0, 5))
    # A broken-back swedge and a hollow primary grind. Each station runs right around
    # the spine, the shoulder of the grind and the small secondary cutting bevel.
    stations = [(61, 8, -8, 1.8), (65, 12, -12, 1.95), (73, 12, -12, 1.95),
                (78, 10.2, -9.7, 1.95), (82, 10, -8.1, 1.95), (85, 10.4, -10.5, 1.95),
                (96, 10.8, -10.1, 1.9), (114, 11.6, -9.5, 1.85), (135, 11.9, -10.7, 1.8),
                (148, 12, -11.2, 1.75), (156, 10.7, -11.1, 1.62), (165, 9.5, -9.9, 1.38),
                (172, 8.5, -6.4, 1.06), (181, 6.6, .3, .48), (186, 5.03, 4.97, .01)]
    verts, faces = [], []
    for i, (x, top, low, thick) in enumerate(stations):
        cross = [(.56, 1), (1, .86), (1, .56), (.26, .086), (.035, 0)]
        for s in (1, -1):
            for d, h in (cross if s == 1 else reversed(cross)):
                verts.append((x, s*d*thick, low+(top-low)*h))
        if i:
            for j in range(10):
                a, b = 10*(i-1)+j, 10*(i-1)+(j+1) % 10
                faces.append((a, b, b+10, a+10))
    obj = mesh(verts, faces + [list(range(10)), list(range(len(verts)-10, len(verts)))], steel)
    for m in (inset, silver, gun):
        obj.data.materials.append(m)
    for i, f in enumerate(obj.data.polygons[:-2]):
        f.material_index = 1 if i < 50 else [3, 1, 0, 2, 2, 2, 0, 1, 3, 3][i % 10]
    obj['dens'] = 1.65
    for i in range(6):
        x = 81 + i*2.7
        box(x, 0, 10.5+i*.14, 1.55, 2.2, 1.25, gun, .22)
    pin(77.8, 0, 0, 2.3, 5.1, steel)
    for s, name in [(1, 'handle_safe'), (-1, 'handle_bite')]:
        part = name
        # Both cheeks are open latticework. The clear 4.7 mm channel accepts the
        # blade when folded. Only the heel spacer bridges it beyond the tip.
        def rail(points, y, d, m, r=.28):
            return prism([(x, s*z) for x, z in points], y, d, m, r)
        for side in (1, -1):
            y = side*4.05
            rail([(-65, 7),(-53, 9.8),(47, 9.4),(62, 7),(70, 10),(68, 13.2),
                  (57, 14),(42, 12.9),(-42, 13.3),(-60, 15),(-67, 12)], y, 3.4, frame, .6)
            rail([(-66, 2),(-59, .7),(-40, 1.6),(47, 1.4),(65, .6),(69, 3.5),
                  (44, 5.4),(-51, 5.2),(-66, 8)], y, 3.4, frame, .5)
            rail([(39, 2),(48, 12.7),(68, 13.4),(74, 10),(74.7, 6),(71, 1.4),(55, .6)],
                 y, 3.45, frame, .6)
            rail([(-68, 5),(-66, 12),(-61, 14.8),(-44, 13.5),(-52, 1),(-62, .5)], y, 3.45, frame, .6)
            for i, x in enumerate([-47, -29, -11, 7, 25, 43]):
                rail([(x-4, 4),(x+.7, 10.5),(x+6, 10.5),(x+1, 4)], y, 3.38, frame, .37)
                rail([(x-2.8, 4),(x+1.6, 10.5),(x+4.4, 10.5),(x, 4)], side*5.82, .32,
                     trim if i in (0, 1) and s < 0 else inset, .12)
            rail([(-62,13.7),(-42,11.9),(42,11.4),(55,12.4),(49,10),(40,9.85),(-41,10.25)],
                 side*5.8, .47, inset, .12)
            rail([(-58,13),(-40,11.55),(34,11.1),(43,10.45),(-40,10.85)], side*6.05, .23, trim, .06)
            rail([(-56,2),(-42,3.8),(37,4),(48,2.4),(-40,2.1)], side*5.81, .38, inset, .15)
            rail([(48,6),(52,11),(65,11.6),(61,4),(54,3)], side*5.89, .65, inset)
            for j in range(3):
                x = 51 + 2.6*j
                rail([(x, 6.8),(x+1.9, 9.6),(x+3.5,9.6),(x+1.6,6.8)], side*6.26, .3, trim, .07)
            for x, z, r in [(68,7.3,5.6),(-59,7.6,4.35)]:
                pin(x, side*5.68, s*z, r+.4, .58, gun, .16, count=32)
                screw(x, side*6.1, s*z, r, side, trim if x > 0 else steel)
            for x in range(-39, 40, 4):
                box(x, side*4.1, s*13.12, 2.25, 3, .83, gun, .19, 1)
        pin(68, 0, s*7.3, 2, 11, steel)
        box(-60.5, 0, s*7.5, 10.5, 6.1, 11.5, black, 1)
        for x in (-64,-61,-58):
            box(x, 0, s*13.12, 1.55, 5, 1.1, trim if s < 0 else gun, .21)
        if s < 0:
            rail([(-72,3),(-65,3),(-65,11),(-70,11),(-73,8)], 0, 4, trim, .6)
    part = 'body'


def attach_laser():
    anchors['emitter'] = (44, 0, -16)
    box(-4, 0, -3, 54, 25, 7, gun, 1)
    for s in (-1, 1):
        box(-4, s*12, -1, 53, 5, 6, black, 1)
        for x in (-23, 16):
            screw(x, s*14.6, -2.6, 2.8, s)
    prism([(-36,-9),(-28,-5),(26,-5),(31,-10),(31,-22),(24,-28),(-20,-28),(-36,-21)],
          0, 27, frame, 2)
    for s in (-1, 1):
        prism([(-31,-10),(23,-10),(25,-13),(25,-22),(20,-24),(-20,-24),(-31,-19)],
              s*13.4, 1.8, black, .65)
        for i in range(5):
            x = -26 + i*3.4
            prism([(x,-12),(x+1.6,-12),(x+5,-20),(x+3.4,-20)], s*14.55, .9, gun, .21)
        box(4, s*14.5, -16.7, 13, .6, 7.8, amber, .28)
        box(4, s*14.9, -18.9, 12, .3, 1.2, black)
        pin(18, s*14.7, -16, 5.3, 2, steel)
        screw(18, s*16, -16, 4.7, s, gun)
    for x, r, w, m in [(30,11.4,8,black),(34,10.8,3,steel),(37.4,11.5,5,gun),
                       (40,10.8,1.3,trim),(41.8,11,2.4,black),(43,9.3,.5,steel),
                       (43.3,8.4,.4,rubber),(43.6,6,.45,glass),(43.9,3.8,.4,red)]:
        pin(x, 0, -16, r, w, m, .26, 0, 32)
    for i in range(16):
        t = i*math.tau/16
        pin(37, 11.4*math.cos(t), -16+11.4*math.sin(t), .61, 4.2, black, 0, 0, 6)
    pin(-36, 0, -15.5, 7, 4, rubber, .3, 0)


def mag_collar():
    box(0,0,-1, 62,32,8, black, 2)
    box(0,0,-4, 64,34,4, gun, 1)
    for s in (-1, 1):
        for x in (-24,24):
            screw(x, s*17, -4, 2.1, s)


def attach_ext_mag():
    mag_collar()
    prism([(-30,-5),(30,-5),(33,-29),(31,-39),(-23,-39),(-29,-35)],0,30,frame,2)
    box(4,0,-39,61,33,5,black,1.5)
    box(4,0,-42,58,31,3,rubber,.95)
    for s in (-1,1):
        prism([(-25,-8),(25,-8),(29,-33),(-21,-33)],s*15.1,1.6,black,.7)
        for i in range(5):
            x = -23+i*10
            prism([(x,-9),(x+7,-9),(x+10,-31),(x+3,-31)],s*16,1.8,gun,.65)
        box(6,s*16,-36,43,1,1.65,trim,.25)
        for i in range(3):
            pin(21-i*.78,s*17,-26+6*i,1.8,.4,brass,.06,count=12)
    for i in range(5):
        box(31.3+i*.46,0,-10-4*i,2,23,1.85,gun,.4)


def attach_fast_mag():
    mag_collar()
    # Actual opening in the pull loop.
    for s in (-1,1):
        prism([(s*x,z) for x,z in [(12,-6),(30,-6),(26,-31),(21,-38),(13,-39),(18,-28),(21,-15)]],
              0,24,rubber,1.5)
        for y in (-1,1):
            prism([(s*x,z) for x,z in [(18,-10),(27,-10),(23,-30),(18,-35),(21,-21)]],
                  y*12,1.7,frame,.55)
            for i in range(3):
                box(s*(23-i*.75),y*13,-14-i*4,5,1.2,2,trim,.28)
    box(0,0,-36,40,24,9,black,2)
    for i in range(-4,5):
        box(i*3.8,0,-36,1.9,25,10,gun,.6)
    box(0,0,-9,45,24,8,gun,1.5)
    box(0,0,-9.6,21,25,5,amber,.75)


def supply_case():
    global part
    anchors['light'] = (0,0,158)
    # A real recessed well and recessed lid liner, with a tongue-and-groove seam.
    box(0,0,22,510,310,38,black,11)
    box(0,0,57,478,284,64,rubber,8)
    box(0,0,90,456,264,12,inset,4)
    for s in (-1,1):
        box(0,s*143,95,490,24,137,frame,6)
        box(s*242,0,95,26,292,137,frame,6)
        box(0,s*147,154,499,22,15,black,3)
        box(s*245,0,154,24,299,15,black,3)
        box(0,s*139,164,470,11,9,steel,2)
        box(s*234,0,164,12,271,9,steel,2)
        box(0,s*118,107,446,26,33,rubber,3)
        box(s*215,0,107,22,222,33,rubber,3)
        box(0,s*113,125,392,4,3,lamp,1)
        for t in (-1,1):
            box(s*231,t*130,85,58,60,159,black,9)
            box(s*231,t*130,23,65,66,40,gun,7)
            box(s*231,t*130,145,64,65,29,gun,5)
            box(s*229,t*158,91,36,9,91,gun,4)
            box(s*258,t*130,91,8,32,100,gun,3)
            for z in (59,122):
                screw(s*229,t*163,z,6,t)
            box(s*185,t*155,91,16,14,109,inset,3)
            box(s*255,t*72,90,12,19,116,inset,3)
        # Recessed side grips, corner straps, sprung catches.
        box(s*255,0,94,8,117,73,inset,4)
        box(s*261,0,100,10,95,49,black,4)
        for t in (-1,1):
            box(s*268,t*42,103,23,20,34,gun,4)
        box(s*275,0,105,14,89,18,rubber,5)
        x = s*135
        box(x,-160,118,63,18,92,black,5)
        box(x,-171,121,48,13,72,gun,4)
        box(x,-180,113,35,9,45,steel,3)
        box(x,-185,118,27,5,27,inset,2)
        box(x,-189,118,18,4,15,trim,1)
        pin(x,-176,145,8,54,steel,1,0,16)
        box(x,-165,75,43,11,9,trim,2)
        box(x,160,137,44,21,56,gun,4)
        pin(x,161,168,12,46,steel,1,0,16)
    box(0,-158,96,189,12,79,inset,5)
    box(0,-166,107,163,9,42,black,3)
    for s in (-1,1):
        box(s*62,-182,86,24,52,29,gun,5)
        screw(s*62,-209,86,8,-1)
    box(0,-197,86,121,23,23,rubber,6)
    for i in range(-5,6):
        box(i*8, -197,86,4,25,25,gun,1.5)
    box(0,-166,137,135,12,15,black,3)
    box(0,-173,137,104,4,6,lamp,1)
    for i in range(3):
        box(-21+i*21,-166,57,14,6,6,trim if i < {'field':1,'tactical':2,'apex':3}[finish] else gun,1)
    part = 'lid'
    box(0,0,189,512,311,48,frame,10)
    box(0,0,166,506,307,7,black,3)
    box(0,0,160,445,254,13,rubber,4)
    box(0,0,153,392,204,8,inset,3)
    box(0,0,213,362,239,9,inset,4)
    box(0,0,218,292,193,7,frame,3)
    for s in (-1,1):
        box(s*230,0,196,62,317,57,black,8)
        box(s*232,0,221,35,304,14,gun,4)
        box(s*137,0,218,28,305,16,black,4)
        box(s*137,0,225,13,265,5,trim,2)
        box(s*175,0,217,11,285,12,gun,3)
        box(s*135,-157,189,58,21,49,black,4)
        box(s*135,-169,188,42,8,30,gun,3)
        box(s*135,-174,188,24,5,11,trim,1)
        for t in (-1,1):
            box(s*230,t*132,183,67,65,37,gun,6)
            screw(s*230,t*165,185,7,t)
            box(s*85,t*143,211,55,18,13,inset,3)
            x = s*135+t*35
            box(x,153,185,20,31,37,gun,3)
            pin(x,161,168,12,21,black,1,0,16)
        box(0,s*100,219,218,4,4,trim,1)
    part = 'body'


def render(clay):
    # The export stage maps the model's long axis to Blender Y. Same lighting
    # either way, including for the geometry gate before using any materials.
    if clay:
        mat = paint('clay', 'bbbbbb', 0, .6)
        for obj in scene.objects:
            if obj.type == 'MESH':
                obj.data.materials.clear()
                obj.data.materials.append(mat)
    if not clay:
        bpy.ops.import_scene.gltf(filepath=str(work / 'packed.glb'))
    scene.render.engine = 'CYCLES'
    scene.cycles.samples = 5 if clay else (24 if knife else 12)
    scene.cycles.max_bounces = 4
    scene.cycles.use_denoising = True
    scene.render.film_transparent = True
    scene.world = bpy.data.worlds.new('Studio')
    scene.world.use_nodes = True
    scene.world.node_tree.nodes.get('Background').inputs[0].default_value = (.46, .52, .66, 1)
    scene.view_settings.view_transform = 'AgX'
    scene.view_settings.look = 'AgX - Medium High Contrast'
    bpy.context.view_layer.update()
    view = (.38, -.91, .47) if case else ((1, .015, .07) if knife else (1, .67, .42))
    def orient(v):
        return Vector((-v[1], v[0], v[2]) if clay else v)
    v = orient(view).normalized()
    q = (-v).to_track_quat('-Z', 'Y')
    pts = [q.inverted() @ (o.matrix_world @ p.co) for o in scene.objects if o.type == 'MESH' for p in o.data.vertices]
    lo = Vector([min(p[i] for p in pts) for i in range(3)])
    hi = Vector([max(p[i] for p in pts) for i in range(3)])
    at = q @ ((lo+hi)*.5)
    span = hi-lo
    width = max(span.x, span.y)*1.08
    bpy.ops.object.camera_add(location=at+v*1.6)
    cam = scene.camera = bpy.context.object
    cam.rotation_euler = q.to_euler()
    cam.data.type = 'ORTHO'
    cam.data.ortho_scale = width
    cam.data.clip_start = .001
    def softbox(x, y, z, w, h, power, color):
        bpy.ops.object.light_add(type='AREA', location=at + q @ Vector((x, y, z))*width)
        lamp = bpy.context.object
        lamp.rotation_euler = (at - lamp.location).to_track_quat('-Z','Y').to_euler()
        lamp.data.shape = 'RECTANGLE'
        lamp.data.size, lamp.data.size_y = width*w, width*h
        lamp.data.energy = power*width*width
        lamp.data.color = color
    softbox(-.45, .85, .72, 1.65, .56, 22, (1,.89,.77))
    softbox(.54, -.67, .93, .93, .28, 12, (.6,.76,1))
    softbox(.19, .23, -1, 1.6, .51, 24, (.59,.77,1))
    softbox(.22, .21, 1.2, .28, 1.3, 5, (1,1,1))
    res = 1152 if clay else (2048 if knife else 1024)
    scene.render.resolution_x = int(res*span.x/max(span.x, span.y))
    scene.render.resolution_y = int(res*max(span.y, .19*width)/max(span.x, span.y))
    scene.render.filepath = str(work / ('clay.png' if clay else 'icon.png'))
    bpy.ops.render.render(write_still=True)


def bake():
    # ASTRA's conventional grip offset is for a trigger hand. Here the source
    # origin is already the mount, so re-export its baked nodes with no offset.
    for name, pos in anchors.items():
        anchor = bpy.data.objects.new('anchor_' + name, None)
        scene.collection.objects.link(anchor)
        anchor.location = xyz(pos)
    bpy.context.view_layer.update()
    size = 2048 if knife or case else 1024
    sys.argv = ['blender', '--', '--work', str(work), '--id', asset, '--finish', finish,
                '--size', str(size), '--quick', '--nocull']
    base = work.parent / (asset + ('-field' if case else '-carbon'))
    if (knife or case) and work != base:
        sys.argv.extend(['--share', str(base)])
    result = runpy.run_path(str(HERE / 'astra.py'))
    np.save(work / 'hidden.npy', result['hidden'])
    nodes, meta = result['nodes'], result['meta']
    M = K.weapon_matrix(1, (0, 0, 0))
    coord = lambda p: [round(v, 6) for v in K.to_weapon(M, xyz(p))]
    for node in nodes:
        key = node['name'].removeprefix('part_')
        if key.startswith('anchor_'):
            p = anchors[key[7:]]
        else:
            p = pivots[key]
            if knife and key == 'body':
                key, p = 'blade', pivots['handle_safe']
            node.update(name=key, xform=M)
        node['pivot'] = M[:3, :3] @ np.asarray(xyz(p))
    K.export_glb(str(work / 'geom.glb'), nodes)
    if knife:
        K.export_glb(str(work / 'geom_lod.glb'), nodes, 10000 / meta['triangles_total'])
    meta['source'] = 'astra_wave3.py'
    meta['anchors'] = {name: coord(p) for name, p in anchors.items()}
    meta['parts'] = {node['name']: {'pivot': K.to_weapon(np.eye(4), node['pivot'])}
                     for node in nodes if 'geo' in node}
    meta['triangles'] = {n['name']: n['geo'].tri_count() for n in nodes if 'geo' in n}
    points = np.array([K.to_weapon(M, p) for p in result['vis'].co])
    meta['bounds'] = [points.min(0).round(6).tolist(), points.max(0).round(6).tolist()]
    (work / 'meta.json').write_text(json.dumps(meta, indent=1))


if mode != 'icon':
    globals()[asset]()
if mode == 'bake':
    bake()
else:
    render(mode == 'clay')
