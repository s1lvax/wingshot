# The Shrike: the owner's revolver, exactly as designed, converted for the game.
#   blender -b --factory-startup --disable-autoexec tools/blender/shrike-src/shrike-02-carbon.blend \
#       --python tools/blender/shrike.py -- --finish carbon --work /tmp/arms/shrike-carbon [--size 4096] [--quick]
# Splits the ~410 objects into the static body and the moving parts, drops faces nobody can see, unwraps one atlas,
# bakes the node materials (colour, roughness, metalness, normal, glow, occlusion) and writes geometry + bakes into
# the work folder. wspack.py then builds the textures and the GLBs. build.sh runs the whole chain.
import bpy, sys, os, re, json, math
sys.dont_write_bytecode = True
import numpy as np
from mathutils import Vector, Matrix

sys.path.append(os.path.dirname(os.path.abspath(__file__)))  # appended, not first: this folder has an inspect.py
import wskit as K

argv = sys.argv[sys.argv.index('--') + 1:]


def arg(name, default=None, cast=str):
    return cast(argv[argv.index(name) + 1]) if name in argv else default


FINISH = arg('--finish', 'carbon')
WORK = arg('--work', f'/tmp/arms/shrike-{FINISH}')
SIZE = arg('--size', 4096, int)
QUICK = '--quick' in argv            # fewer samples, no hidden-face search: for trying things out
STAGE = arg('--stage', 'all')        # uv: stop after the unwrap
os.makedirs(WORK, exist_ok=True)

# ---- what the file is: one unit is 35 mm (trigger reach 69 mm, grip 35 mm thick: it sits in a gloved hand) --------
SCALE = 0.035
WEB = (1.475, 0.0, -0.75)            # the notch under the tang where the web of the hand sits: weapon-space origin
BORE_Z = 0.175
HAMMER_PIVOT = (1.08, 0.0, 0.166)    # the file's own "Hammer control"
CYL_AXIS_YZ = (0.0, 0.0)
CYLINDER = {'Sixfold drum', 'Drum band', 'Index', 'Land', 'Land marks', 'Lock ring'}
TRIGGER = {'Trigger', 'Trigger edge'}
LATCH = {'Thumb latch', 'Thumb latch pad', 'Latch rib'}
DENSITY = {'Lettering': 3.0, 'Wing insignia': 2.0, 'Front index': 3.0, 'Rear index': 2.0, 'Nighthawk inlay': 1.5, 'Rank': 1.5}

scene = bpy.context.scene
stem = lambda n: re.sub(r'\.\d+$', '', n)

# ---- the hammer animation is the reference for its travel: read it, then put the hammer down ----------------------
ctl = bpy.data.objects['Hammer control']
act = ctl.animation_data.action if ctl.animation_data else None
keys = []
if act:
    for fc in act.fcurves:
        if fc.data_path == 'rotation_euler' and fc.array_index == 1:
            keys = [(k.co[0], k.co[1]) for k in fc.keyframe_points]
cocked = keys[-1][1] if keys else 0.685
over = max(v for _, v in keys) if keys else cocked
fps = scene.render.fps
fall = next((f for f, v in keys if v == 0), 4) - keys[0][0] if keys else 3
rest_end = [f for f, v in keys if v == 0][-1] if keys else 18
peak = next((f for f, v in keys if v == over), 39) if keys else 39
hammer_ref = {'cockedDeg': round(math.degrees(cocked), 2), 'overshootDeg': round(math.degrees(over), 2),
              'fallSeconds': round(fall / fps, 3), 'cockSeconds': round((peak - rest_end) / fps, 3),
              'settleSeconds': round((keys[-2][0] - peak) / fps, 3) if len(keys) > 2 else 0.08}
ctl.animation_data_clear()
ctl.rotation_euler = (0, 0, 0)
bpy.context.view_layer.update()
K.log('hammer reference', hammer_ref, 'pivot', tuple(ctl.matrix_world.translation))

# ---- what the design does not have, because it never shows: the mechanism behind the cylinder ----------------------
# The cylinder's ends are blank discs pressed against the frame and nothing carries it when it swings out. These
# pieces are all buried in the frame while the gun is closed, so the design as drawn is untouched; they exist for
# the reload. Chambers follow the muzzle's own trick: a black disc inside a ring reads as a hole.
import wsmodel as W
W.collection('Shrike mechanism')
REAR_X, FRONT_X = 0.248, -1.404          # the drum's two end faces
CH_R, CH_RADIUS = 0.40, 0.150             # chambers: on a circle of 14 mm radius, 10.5 mm bores (under the six lands)
CRANE_PIVOT = (-1.44, -0.30, -0.80)       # inside the deck, low on the left: the cylinder swings out and down to the left
CYL_CENTRE = (-0.5715, 0.0, 0.0)
brass = W.noise_material('Cartridge brass', (0.40, 0.21, 0.038), (0.83, 0.43, 0.078), 0.80, 0.24, 0.40, 0.10)
steel, dark, recess, hole = 'Satin alloy', 'Titanium  /  dark', 'Carbon  /  recess', 'Occlusion'
for i in range(6):
    a = math.radians(30 + 60 * i)
    c = (CH_R * math.cos(a), CH_R * math.sin(a))
    W.lathe(f'Chamber mouth.{i}', [(REAR_X - 0.01, CH_RADIUS + 0.028), (REAR_X + 0.004, CH_RADIUS + 0.028), (REAR_X + 0.004, CH_RADIUS + 0.004), (REAR_X - 0.01, CH_RADIUS + 0.004)],
            dark, centre=c, segs=32, bevel=0.003, part='cylinder', cap=False)
    W.disc(f'Chamber.{i}', REAR_X - 0.004, CH_RADIUS + 0.006, 0.006, hole, centre=c, segs=32, part='cylinder')
    W.disc(f'Chamber front.{i}', FRONT_X + 0.004, CH_RADIUS - 0.012, -0.006, hole, centre=c, segs=32, part='cylinder')
    W.lathe(f'Chamber front mouth.{i}', [(FRONT_X + 0.01, CH_RADIUS + 0.014), (FRONT_X - 0.004, CH_RADIUS + 0.014), (FRONT_X - 0.004, CH_RADIUS - 0.010), (FRONT_X + 0.01, CH_RADIUS - 0.010)],
            dark, centre=c, segs=32, bevel=0.003, part='cylinder', cap=False)
    # a cartridge head: the rim, the stamped ring, the primer
    W.lathe(f'Cartridge.{i}', [(REAR_X - 0.004, CH_RADIUS), (REAR_X + 0.010, CH_RADIUS), (REAR_X + 0.010, 0.0)], brass, centre=c, segs=32, bevel=0.004, part='rounds')
    W.lathe(f'Cartridge ring.{i}', [(REAR_X + 0.008, 0.098), (REAR_X + 0.0115, 0.098), (REAR_X + 0.0115, 0.086), (REAR_X + 0.008, 0.086)], recess, centre=c, segs=32, part='rounds', cap=False)
    W.lathe(f'Primer.{i}', [(REAR_X + 0.006, 0.052), (REAR_X + 0.0125, 0.052), (REAR_X + 0.0125, 0.0)], steel, centre=c, segs=24, bevel=0.003, part='rounds')
    W.disc(f'Primer seat.{i}', REAR_X + 0.0102, 0.060, 0.001, recess, centre=c, segs=24, part='rounds')
# the extractor star and its pin in the middle of the rear face; the hub the crane holds at the front
star = []
for i in range(12):
    a = math.radians(30 * i)
    r = 0.235 if i % 2 == 0 else 0.150
    star.append((r * math.cos(a), r * math.sin(a)))
W.cross('Extractor star', star, REAR_X - 0.004, REAR_X + 0.008, steel, bevel=0.006, part='cylinder')
W.lathe('Extractor pin', [(REAR_X, 0.070), (REAR_X + 0.014, 0.070), (REAR_X + 0.014, 0.0)], dark, segs=24, bevel=0.004, part='cylinder')
W.disc('Extractor slot', REAR_X + 0.0142, 0.034, 0.001, recess, segs=6, part='cylinder')
W.lathe('Crane hub', [(FRONT_X + 0.004, 0.205), (FRONT_X - 0.050, 0.205), (FRONT_X - 0.050, 0.0)], dark, segs=32, bevel=0.008, part='crane')
W.lathe('Crane hub cap', [(FRONT_X - 0.046, 0.105), (FRONT_X - 0.062, 0.105), (FRONT_X - 0.062, 0.0)], steel, segs=6, bevel=0.005, part='crane')
# the crane arm: a link from the pivot up to the hub, in front of the cylinder, and the barrel it turns on
py, pz = CRANE_PIVOT[1], CRANE_PIVOT[2]
ux, uz = -py, -pz
ln = math.hypot(ux, uz); ux, uz = ux / ln, uz / ln
nx, nz = -uz, ux
arm = [(py + nx * 0.085 - ux * 0.06, pz + nz * 0.085 - uz * 0.06), (py - nx * 0.085 - ux * 0.06, pz - nz * 0.085 - uz * 0.06),
       (-nx * 0.150 + ux * 0.10, -nz * 0.150 + uz * 0.10), (-nx * 0.095 + ux * 0.19, -nz * 0.095 + uz * 0.19),
       (nx * 0.095 + ux * 0.19, nz * 0.095 + uz * 0.19), (nx * 0.150 + ux * 0.10, nz * 0.150 + uz * 0.10)]
W.cross('Crane arm', arm, FRONT_X - 0.044, FRONT_X - 0.004, 'DLC  /  graphite', bevel=0.012, part='crane')
W.cross('Crane arm inlay', [(py * 0.72 + nx * 0.035, pz * 0.72 + nz * 0.035), (py * 0.72 - nx * 0.035, pz * 0.72 - nz * 0.035), (py * 0.34 - nx * 0.05, pz * 0.34 - nz * 0.05), (py * 0.34 + nx * 0.05, pz * 0.34 + nz * 0.05)],
        FRONT_X - 0.048, FRONT_X - 0.040, recess, bevel=0.004, part='crane')
W.lathe('Crane barrel', [(CRANE_PIVOT[0] - 0.02, 0.0), (CRANE_PIVOT[0] - 0.02, 0.066), (CRANE_PIVOT[0] + 0.52, 0.066), (CRANE_PIVOT[0] + 0.52, 0.0)], dark,
        centre=(py, pz), segs=20, bevel=0.006, part='crane')
bpy.context.view_layer.update()

# ---- sort the objects into parts ----------------------------------------------------------------------------------
PART_ORDER = ['body', 'hammer', 'crane', 'cylinder', 'rounds', 'trigger', 'latch']
entries = []
for o in scene.objects:
    if o.type != 'MESH' or o.hide_render:
        continue
    s = stem(o.name)
    part = o.get('part') or ('hammer' if o.parent == ctl else 'cylinder' if s in CYLINDER else 'trigger' if s in TRIGGER else 'latch' if s in LATCH else 'body')
    entries.append((o, part, DENSITY.get(s, 1.0)))
entries.sort(key=lambda e: PART_ORDER.index(e[1]))
tritium = {o.name for o, _, _ in entries for sl in o.material_slots if sl.material and sl.material.name.startswith('Sight')}
entries = [(o, p, max(d, 3.0) if o.name in tritium else d) for o, p, d in entries]   # the glow map is small: give the dots texels
g = K.gather(entries)
for p in g.parts:
    K.log(f'  part {p}: {int((g.part == g.parts.index(p)).sum())} faces, {g.tri_count(g.part == g.parts.index(p))} triangles')
muzzle_x = float(min((o.matrix_world @ v.co).x for o in scene.objects if o.type == 'MESH' and stem(o.name) == 'Muzzle lip' for v in o.data.vertices))
tv = np.concatenate([g.co[g.lv[g.ls[f]:g.ls[f] + g.lt[f]]] for f in np.nonzero(g.part == g.parts.index('trigger'))[0]])
trig_front = float(tv[np.abs(tv[:, 2] + 1.05) < 0.05][:, 0].min())
K.log(f'muzzle at x={muzzle_x:.3f}, trigger face at x={trig_front:.3f}')

# ---- faces nobody can see are dropped from the game mesh (they still shade the bake as occluders) -----------------
hid_file = os.path.join(WORK, 'hidden.npy')
if QUICK and os.path.exists(hid_file) and len(np.load(hid_file)) == g.nfaces:
    hidden = np.load(hid_file)
elif '--nocull' in argv:
    hidden = np.zeros(g.nfaces, bool)
else:
    hidden = K.find_hidden(g)
    np.save(hid_file, hidden)
vis = g.subset(~hidden)
occ = g.subset(hidden) if hidden.any() else None
# which of the added mechanism pieces can be seen while the gun is closed (they should all be buried)
mech = np.isin(g.src, [i for i, n in enumerate(g.sources) if bpy.data.objects[n].get('part')])
if '--mech' in argv:
    seen = K.face_visibility(g, per_part=False, only=mech, samples=96, size=2048, density=400)
    for i, n in enumerate(g.sources):
        m = (g.src == i) & mech
        if m.any() and (seen[m] > 0).any():
            K.log(f'  shows while closed: {n}: {int((seen[m] > 0).sum())} of {int(m.sum())} faces, up to {float(seen[m].max()):.3f} of the sky')
K.log(f'visible: {vis.nfaces} faces, {vis.tri_count()} triangles')

# ---- one atlas ----------------------------------------------------------------------------------------------------
uv_file = os.path.join(WORK, 'uv.npy')
if QUICK and os.path.exists(uv_file) and len(np.load(uv_file)) == len(vis.lv):
    vis.uv = np.load(uv_file); atlas = {}
else:
    atlas = K.unwrap(vis, SIZE, margin_px=max(4, SIZE // 512))
    np.save(uv_file, vis.uv)
if STAGE == 'uv':
    # the layout, for uvpreview.py to draw
    tri, tf = K.triangulate(vis)
    np.savez(os.path.join(WORK, 'uv-layout.npz'), uv=vis.uv, tri=tri, part=vis.part[tf], src=vis.src[tf], mat=vis.mat[tf])
    sys.exit(0)

# ---- bake -----------------------------------------------------------------------------------------------------------
mats = [bpy.data.materials[m] for m in vis.materials if m]
checks = {}
if not QUICK or '--verify' in argv:
    # proof, from 26 directions plus the studio camera: the added mechanism does not show while the gun is closed,
    # and no face that was dropped could be seen
    src_all = [o for o, _, _ in entries]
    src_design = [o for o in src_all if not o.get('part')]
    studio = [o for o in scene.objects if o.type == 'CAMERA'][:1]
    v_design = K.position_views(src_design, WORK, extra=studio)
    v_all = K.position_views(src_all, WORK, extra=studio)
    checks['mechanism_shows_px'] = K.same_views(v_design, v_all, 'design alone against design + mechanism')
    tmp = K.to_object(vis, '_check', uv=False, attrs=False)
    v_vis = K.position_views([tmp], WORK, extra=studio)
    checks['culling_shows_px'] = K.same_views(v_all, v_vis, 'all faces against visible faces only')
    me_ = tmp.data; bpy.data.objects.remove(tmp); bpy.data.meshes.remove(me_)
    del v_design, v_all, v_vis
K.use_ocoord(mats)
for o in list(scene.objects):          # the source objects have done their job
    if o.type == 'MESH':
        o.hide_render = True
bake_all = K.to_object(vis, 'bake_all')
K.check_normals(bake_all, vis)
part_obs, occ_obs = {}, {}
for pi, pname in enumerate(vis.parts):
    part_obs[pname] = K.to_object(vis.subset(vis.part == pi), 'bake_' + pname)
    if occ is not None and (occ.part == pi).any():
        occ_obs[pname] = K.to_object(occ.subset(occ.part == pi), 'occ_' + pname, uv=False)
scene.world.light_settings.distance = 1.2     # occlusion reaches 42 mm: seams, recesses, the guard, under the barrel

bk = K.Baker(SIZE, samples=4 if QUICK else 16)


def show(objs):
    for o in [bake_all, *part_obs.values(), *occ_obs.values()]:
        o.hide_render = o not in objs


show([bake_all])
col = bk.channel([bake_all], mats, 'Base Color')
cover = col[..., 3] > 0.5
K.log(f'coverage {cover.mean() * 100:.1f}% of the atlas')
np.save(os.path.join(WORK, 'cover.npy'), cover)
K.save_npy(os.path.join(WORK, 'color.npy'), col[..., :3].astype(np.float16))
rough = bk.channel([bake_all], mats, 'Roughness')[..., 0]
metal = bk.channel([bake_all], mats, 'Metallic')[..., 0]
K.save_npy(os.path.join(WORK, 'rough.npy'), rough.astype(np.float16))
K.save_npy(os.path.join(WORK, 'metal.npy'), metal.astype(np.float16))
nrm = bk.run([bake_all], 'NORMAL', normal_space='TANGENT')
K.save_npy(os.path.join(WORK, 'normal.npy'), nrm[..., :3].astype(np.float16))
emit = bk.run([bake_all], 'EMIT', samples=4)
K.save_npy(os.path.join(WORK, 'emit.npy'), emit[..., :3].astype(np.float16))

# occlusion: the body with everything in place; hammer, cylinder (and crane) each alone, so their shading stays
# right when they turn; the small sliders with everything in place
ALONE = {'hammer', 'cylinder', 'crane', 'rounds'}
ao = np.zeros((SIZE, SIZE), np.float32)
bk.clear()
everything = [*part_obs.values(), *occ_obs.values()]
for pname, ob in part_obs.items():
    show([ob] + ([occ_obs[pname]] if pname in occ_obs else []) if pname in ALONE else everything)
    bk.run([ob], 'AO', samples=16 if QUICK else 48, clear=False)
ao = K._pixels(bk.image)[..., 0]
K.save_npy(os.path.join(WORK, 'ao.npy'), ao.astype(np.float16))
bk.free()

# ---- nodes: parts turn about their own origin, anchors are empty nodes ---------------------------------------------
M = K.weapon_matrix(SCALE, WEB)
wp = lambda p: K.to_weapon(M, p)                       # file point -> weapon space
bl = lambda p: (M[:3, :3] @ np.asarray(p, float) + M[:3, 3])   # file point -> Blender coordinates for the exporter
rear_sight_x, sight_z = 1.136, 1.30
PIVOT = {'body': WEB, 'hammer': HAMMER_PIVOT, 'crane': CRANE_PIVOT, 'cylinder': CYL_CENTRE, 'rounds': CYL_CENTRE,
         'trigger': (-0.25, 0.0, -0.66), 'latch': (0.70, -0.49, -0.01)}
PARENT = {'cylinder': 'part_crane', 'rounds': 'part_cylinder'}
EXTRAS = {
    'hammer': {'axis': [1, 0, 0], 'restDeg': 0.0, **hammer_ref, 'note': 'rotation.x = cockedDeg cocks it; exported at rest (down)'},
    'crane': {'axis': [0, 0, 1], 'openDeg': 100.0, 'note': 'rotation.z = openDeg swings the cylinder out to the left'},
    'cylinder': {'axis': [0, 0, 1], 'stepDeg': 60.0, 'chambers': 6, 'note': 'turns about its local Z, one chamber per shot'},
    'rounds': {'count': 6, 'note': 'the six cartridge heads; hide while the chambers are empty'},
    'trigger': {'axis': [1, 0, 0], 'pullDeg': -14.0},
    'latch': {'slide': [0.0, 0.0, round(0.09 * SCALE, 5)], 'note': 'slides back to free the cylinder'},
}
ANCHORS = {
    'muzzle': (muzzle_x, 0.0, BORE_Z),
    'eye': (rear_sight_x + 0.22 / SCALE, 0.0, sight_z),
    'grip': (1.50, 0.0, -1.70),
    'trigger': (trig_front, 0.0, -1.05),
    'support': (0.72, 0.0, -1.78),
    'mag': CYL_CENTRE,
    'eject': (REAR_X, 0.62, 0.20),
}
ANCHOR_EXTRAS = {'eye': {'sightLine': True, 'rearSight': [round(v, 5) for v in wp((rear_sight_x, 0, sight_z))], 'frontSight': [round(v, 5) for v in wp((muzzle_x + 0.80, 0, sight_z))],
                         'note': 'on the line through both sights, 22 cm behind the rear one'},
                 'eject': {'note': 'a revolver keeps its brass until the reload: this is where it falls from then'},
                 'mag': {'note': 'the middle of the cylinder (closed)'}}
nodes = []
for pname in PART_ORDER:
    if pname not in vis.parts:
        continue
    sub = vis.subset(vis.part == vis.parts.index(pname))
    nodes.append({'name': 'body' if pname == 'body' else 'part_' + pname, 'parent': PARENT.get(pname), 'pivot': bl(PIVOT[pname]),
                  'geo': sub, 'xform': M, 'extras': EXTRAS.get(pname)})
for an, p in ANCHORS.items():
    nodes.append({'name': 'anchor_' + an, 'pivot': bl(p), 'extras': ANCHOR_EXTRAS.get(an)})
K.export_glb(os.path.join(WORK, 'geom.glb'), nodes)
K.export_glb(os.path.join(WORK, 'geom_lod.glb'), nodes, ratio=min(1.0, 14000 / vis.tri_count()))

lo, hi = np.array([wp(p) for p in vis.co[::7]]).min(0), np.array([wp(p) for p in vis.co[::7]]).max(0)
meta = {
    'id': 'shrike', 'finish': FINISH, 'source': os.path.basename(bpy.data.filepath), 'scale': SCALE, 'unit_mm': SCALE * 1000,
    'triangles': {('body' if p == 'body' else 'part_' + p): vis.tri_count(vis.part == vis.parts.index(p)) for p in vis.parts},
    'triangles_total': vis.tri_count(), 'triangles_source': g.tri_count(), 'hidden_dropped': g.tri_count() - vis.tri_count(),
    'bounds': [[round(float(v), 4) for v in lo], [round(float(v), 4) for v in hi]],
    'length_m': round(float(hi[2] - lo[2]), 4),
    'anchors': {k: [round(v, 5) for v in wp(p)] for k, p in ANCHORS.items()},
    'parts': {('part_' + k): {'pivot': [round(v, 5) for v in wp(PIVOT[k])], 'parent': PARENT.get(k), **(EXTRAS.get(k) or {})} for k in PART_ORDER if k != 'body' and k in vis.parts},
    'atlas': atlas, 'bake_size': SIZE, 'texels_per_mm': round(atlas.get('texels_per_unit', 0) / (SCALE * 1000), 2) if atlas else None,
    'emission_peak': float(emit[..., :3].max()), 'checks': checks,
}
json.dump(meta, open(os.path.join(WORK, 'meta.json'), 'w'), indent=1)
K.log('done', json.dumps({k: meta[k] for k in ('triangles_total', 'length_m', 'anchors')}))
