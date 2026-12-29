# A weapon delivered as a Blender file by the designer (rifles, the knife): one file per finish, metres, forward -X,
# up +Z, moving parts as objects named part_*, anchors as empties named anchor_*, studio in a collection "90 ...".
#   blender -b --factory-startup --disable-autoexec <weapon>-<finish>.blend --python tools/blender/astra.py -- \
#       --id peregrine --finish carbon --work /tmp/arms/peregrine-carbon [--size 4096] [--quick] [--share <work folder>]
# --share: the finished work folder of another finish with the very same shape: what only the shape decides (hidden
# faces, atlas, occlusion, wear probes: two thirds of the time) is taken from there.
# Unwraps one atlas, bakes the node materials (colour, roughness, metalness, normal, glow, occlusion) and writes
# geometry + bakes into the work folder; wspack.py then builds the textures and the GLBs. Same chain as shrike.py.
import bpy, sys, os, json, shutil
sys.dont_write_bytecode = True
import numpy as np
from mathutils import Vector

sys.path.append(os.path.dirname(os.path.abspath(__file__)))
import wskit as K

argv = sys.argv[sys.argv.index('--') + 1:]
arg = lambda name, default=None, cast=str: cast(argv[argv.index(name) + 1]) if name in argv else default
ID = arg('--id')
FINISH = arg('--finish', 'carbon')
WORK = arg('--work', f'/tmp/arms/{ID}-{FINISH}')
SIZE = arg('--size', 4096, int)
QUICK = '--quick' in argv
LOD_TRIS = arg('--lod', 14000, int)
SHARE = arg('--share')
os.makedirs(WORK, exist_ok=True)
scene = bpy.context.scene

studio = lambda o: any(c.name.strip().startswith('90') for c in o.users_collection)
meshes = [o for o in scene.objects if o.type == 'MESH' and not studio(o) and not o.hide_render]
part_of = lambda o: o.name[5:].split('.')[0] if o.name.startswith('part_') else 'body'
parts = sorted({part_of(o) for o in meshes} - {'body'})
PART_ORDER = ['body'] + parts
entries = sorted([(o, part_of(o), float(o.get('dens', 1.0))) for o in meshes], key=lambda e: PART_ORDER.index(e[1]))
g = K.gather(entries)
K.fix_winding(g)
# The design is layered solids: most of their faces are buried in each other. Faces that can never be seen, whatever
# the moving parts do, are dropped from the game mesh (they still shade the bake), then the drop is proven harmless.
for f in ('hidden', 'uv', 'ao', 'wear1', 'wear2', 'wear3') if SHARE else ():
    shutil.copy(os.path.join(SHARE, f + '.npy'), WORK)
hid_file = os.path.join(WORK, 'hidden.npy')
if '--nocull' in argv:
    hidden = np.zeros(g.nfaces, bool)
elif os.path.exists(hid_file) and len(np.load(hid_file)) == g.nfaces:
    hidden = np.load(hid_file)
else:
    hidden = K.find_hidden(g, samples=24 if QUICK else 64)
    np.save(hid_file, hidden)
vis = g.subset(~hidden)
occ = g.subset(hidden) if hidden.any() else None
for p in vis.parts:
    K.log(f'  part {p}: {vis.tri_count(vis.part == vis.parts.index(p))} triangles')
checks = {}
if hidden.any() and '--noverify' not in argv and not SHARE:
    v_all = K.position_views([o for o, _, _ in entries], WORK, size=512)
    tmp = K.to_object(vis, '_check', uv=False, attrs=False)
    checks['culling_shows_px'] = K.same_views(v_all, K.position_views([tmp], WORK, size=512), 'all faces against visible faces only')
    me_ = tmp.data; bpy.data.objects.remove(tmp); bpy.data.meshes.remove(me_)
    del v_all

uv_file = os.path.join(WORK, 'uv.npy')
if SHARE:
    vis.uv = np.load(uv_file); atlas = {}
    assert len(vis.uv) == len(vis.lv), 'not the same shape'
elif QUICK and os.path.exists(uv_file) and len(np.load(uv_file)) == len(vis.lv):
    vis.uv = np.load(uv_file); atlas = {}
else:
    atlas = K.unwrap(vis, SIZE, margin_px=max(4, SIZE // 512))
    np.save(uv_file, vis.uv)

mats = [bpy.data.materials[m] for m in vis.materials if m]
K.use_ocoord(mats)
for o in list(scene.objects):
    if o.type == 'MESH':
        o.hide_render = True
bake_all = K.to_object(vis, 'bake_all')
K.check_normals(bake_all, vis)
part_obs = {p: K.to_object(vis.subset(vis.part == i), 'bake_' + p) for i, p in enumerate(vis.parts)}
occ_obs = {p: K.to_object(occ.subset(occ.part == i), 'occ_' + p, uv=False) for i, p in enumerate(vis.parts) if occ is not None and (occ.part == i).any()}
if scene.world is None:
    scene.world = bpy.data.worlds.new('World')
scene.world.light_settings.distance = 0.045      # occlusion reaches 45 mm: seams, recesses, under the optic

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
K.save_npy(os.path.join(WORK, 'rough.npy'), bk.channel([bake_all], mats, 'Roughness')[..., 0].astype(np.float16))
K.save_npy(os.path.join(WORK, 'metal.npy'), bk.channel([bake_all], mats, 'Metallic')[..., 0].astype(np.float16))
K.save_npy(os.path.join(WORK, 'normal.npy'), bk.run([bake_all], 'NORMAL', normal_space='TANGENT')[..., :3].astype(np.float16))
emit = bk.run([bake_all], 'EMIT', samples=4)
K.save_npy(os.path.join(WORK, 'emit.npy'), emit[..., :3].astype(np.float16))
# occlusion: the body with everything in place; each moving part alone, so its shading holds when it moves
bk.clear()
for pname, ob in part_obs.items() if not SHARE else ():
    show([ob] + ([occ_obs[pname]] if pname in occ_obs else []) if pname != 'body' else [*part_obs.values(), *occ_obs.values()])
    bk.run([ob], 'AO', samples=16 if QUICK else 32, clear=False)
if not SHARE:
    K.save_npy(os.path.join(WORK, 'ao.npy'), K._pixels(bk.image)[..., 0].astype(np.float16))

# ---- what the wear pass needs (wspack.py paints the wear, so its amount can change without baking again) ----------
# 1: how sharp the surface is (edges wear first), a blotchy noise, and streaks along the barrel (scratches)
# 2: which way the surface faces (dust settles on top)   3: where it is (scratches gather round the bolt and the well)
def probe(name, build):
    m = bpy.data.materials.new(name); m.use_nodes = True
    nt = m.node_tree; nt.nodes.clear()
    out = nt.nodes.new('ShaderNodeOutputMaterial'); em = nt.nodes.new('ShaderNodeEmission')
    nt.links.new(build(nt), em.inputs['Color']); nt.links.new(em.outputs['Emission'], out.inputs['Surface'])
    ob = K.to_object(vis, name)
    ob.data.materials.clear(); ob.data.materials.append(m)
    ob.data.polygons.foreach_set('material_index', [0] * len(ob.data.polygons))
    show([])
    px = bk.run([ob], 'EMIT', samples=12)
    me_ = ob.data; bpy.data.objects.remove(ob); bpy.data.meshes.remove(me_)
    return px[..., :3]


def wear1(nt):
    geo = nt.nodes.new('ShaderNodeNewGeometry'); comb = nt.nodes.new('ShaderNodeCombineColor')
    n1 = nt.nodes.new('ShaderNodeTexNoise'); n1.inputs['Scale'].default_value = 38.0; n1.inputs['Detail'].default_value = 6.0; n1.inputs['Roughness'].default_value = 0.62
    mp = nt.nodes.new('ShaderNodeMapping'); mp.inputs['Scale'].default_value = (14.0, 900.0, 900.0)
    n2 = nt.nodes.new('ShaderNodeTexNoise'); n2.inputs['Scale'].default_value = 1.0; n2.inputs['Detail'].default_value = 3.0
    nt.links.new(geo.outputs['Position'], n1.inputs['Vector']); nt.links.new(geo.outputs['Position'], mp.inputs['Vector']); nt.links.new(mp.outputs['Vector'], n2.inputs['Vector'])
    # an edge is where a normal rounded over 2.5 mm leaves the true one
    bev = nt.nodes.new('ShaderNodeBevel'); bev.samples = 12; bev.inputs['Radius'].default_value = 0.0025
    dot = nt.nodes.new('ShaderNodeVectorMath'); dot.operation = 'DOT_PRODUCT'
    inv = nt.nodes.new('ShaderNodeMath'); inv.operation = 'SUBTRACT'; inv.inputs[0].default_value = 1.0
    gain = nt.nodes.new('ShaderNodeMath'); gain.operation = 'MULTIPLY'; gain.inputs[1].default_value = 6.0
    nt.links.new(bev.outputs['Normal'], dot.inputs[0]); nt.links.new(geo.outputs['Normal'], dot.inputs[1])
    nt.links.new(dot.outputs['Value'], inv.inputs[1]); nt.links.new(inv.outputs['Value'], gain.inputs[0])
    nt.links.new(gain.outputs['Value'], comb.inputs['Red']); nt.links.new(n1.outputs['Fac'], comb.inputs['Green']); nt.links.new(n2.outputs['Fac'], comb.inputs['Blue'])
    return comb.outputs['Color']


def wear2(nt):
    geo = nt.nodes.new('ShaderNodeNewGeometry'); ma = nt.nodes.new('ShaderNodeVectorMath'); ma.operation = 'MULTIPLY_ADD'
    ma.inputs[1].default_value = (0.5, 0.5, 0.5); ma.inputs[2].default_value = (0.5, 0.5, 0.5)
    nt.links.new(geo.outputs['Normal'], ma.inputs[0])
    return ma.outputs['Vector']


plo, phi = vis.co.min(0), vis.co.max(0)


def wear3(nt):
    geo = nt.nodes.new('ShaderNodeNewGeometry'); mr = nt.nodes.new('ShaderNodeMapRange'); mr.data_type = 'FLOAT_VECTOR'; mr.clamp = True
    mr.inputs['From Min'].default_value = tuple(plo); mr.inputs['From Max'].default_value = tuple(phi)
    mr.inputs['To Min'].default_value = (0, 0, 0); mr.inputs['To Max'].default_value = (1, 1, 1)
    nt.links.new(geo.outputs['Position'], mr.inputs['Vector'])
    return mr.outputs['Vector']


for name, build in (('wear1', wear1), ('wear2', wear2), ('wear3', wear3)) if not SHARE else ():
    K.save_npy(os.path.join(WORK, name + '.npy'), probe(name, build).astype(np.float16))
bk.free()

# ---- nodes --------------------------------------------------------------------------------------------------------
empties = {o.name[7:]: tuple(o.matrix_world.translation) for o in scene.objects if o.type == 'EMPTY' and o.name.startswith('anchor_')}
pivots = {part_of(o): tuple(o.matrix_world.translation) for o in meshes if part_of(o) != 'body'}
notes = {part_of(o): str(o.get('motion', '')) for o in meshes if part_of(o) != 'body'}
hangs = {part_of(o): o.parent.name.split('.')[0] for o in meshes if part_of(o) != 'body' and o.parent and o.parent.name.startswith('part_')}      # a part on another part goes with it


def box(part):
    v = vis.co[np.unique(np.concatenate([vis.lv[vis.ls[f]:vis.ls[f] + vis.lt[f]] for f in np.nonzero(vis.part == vis.parts.index(part))[0]]))]
    return v.min(0), v.max(0)


ANCHORS = dict(empties)
grip = np.array(ANCHORS.get('grip', (0.06, 0.0, -0.05)))
if 'trigger' not in ANCHORS and 'trigger' in parts:      # the face of the trigger blade, where the fingertip rests
    lo, hi = box('trigger')
    ANCHORS['trigger'] = (float(lo[0]) + 0.002, 0.0, float(lo[2] + (hi[2] - lo[2]) * 0.45))
if 'mag' not in ANCHORS and 'mag' in parts:
    lo, hi = box('mag')
    ANCHORS['mag'] = (float((lo[0] + hi[0]) / 2), 0.0, float(hi[2]))
ORIGIN = tuple(grip + np.array([0.0, 0.0, 0.033])) if ID != 'knife' else tuple(grip)   # the web of the trigger hand
M = K.weapon_matrix(1.0, ORIGIN)
wp = lambda p: K.to_weapon(M, p)
bl = lambda p: (M[:3, :3] @ np.asarray(p, float) + M[:3, 3])
nodes = []
for pname in PART_ORDER:
    sub = vis.subset(vis.part == vis.parts.index(pname))
    nodes.append({'name': 'body' if pname == 'body' else 'part_' + pname, 'parent': hangs.get(pname), 'pivot': bl(pivots.get(pname, ORIGIN)), 'geo': sub, 'xform': M,
                  'extras': {'note': notes[pname]} if notes.get(pname) else None})
for an, p in ANCHORS.items():
    nodes.append({'name': 'anchor_' + an, 'pivot': bl(p)})
K.export_glb(os.path.join(WORK, 'geom.glb'), nodes)
K.export_glb(os.path.join(WORK, 'geom_lod.glb'), nodes, ratio=min(1.0, LOD_TRIS / vis.tri_count()))

pts = np.array([wp(p) for p in vis.co[::5]])
lo, hi = pts.min(0), pts.max(0)
meta = {'id': ID, 'finish': FINISH, 'source': os.path.basename(bpy.data.filepath),
        'triangles': {('body' if p == 'body' else 'part_' + p): vis.tri_count(vis.part == vis.parts.index(p)) for p in vis.parts},
        'triangles_total': vis.tri_count(), 'triangles_source': g.tri_count(), 'checks': checks, 'bounds': [[round(float(v), 4) for v in lo], [round(float(v), 4) for v in hi]],
        'length_m': round(float(hi[2] - lo[2]), 4), 'anchors': {k: [round(v, 5) for v in wp(p)] for k, p in ANCHORS.items()},
        'parts': {'part_' + k: {'pivot': [round(v, 5) for v in wp(pivots[k])], 'note': notes.get(k, '')} for k in parts},
        'wear': {'lo': [float(v) for v in plo], 'hi': [float(v) for v in phi], 'spots': [list(map(float, pivots[k])) for k in ('bolt', 'mag') if k in pivots] + [list(map(float, ANCHORS[k])) for k in ('eject', 'mag') if k in ANCHORS]},
        'atlas': atlas, 'bake_size': SIZE, 'emission_peak': float(emit[..., :3].max())}
json.dump(meta, open(os.path.join(WORK, 'meta.json'), 'w'), indent=1)
K.log('done', json.dumps({k: meta[k] for k in ('triangles_total', 'length_m', 'anchors')}))
