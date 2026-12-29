# Cuts a finished game model down to a triangle budget without re-baking: same parts, anchors, UVs and textures.
#   blender -b --factory-startup --python tools/blender/slim.py -- <in.glb> <out.glb> <triangles> [picture size]
# The geometry goes through Blender's collapse decimation; the materials and pictures are then copied back from the
# source file byte for byte, so nothing is re-encoded (unless a picture size is given: then they are shrunk to it). A skinned model (the arm) keeps its skin and vertex paint.
import bpy, sys, json, struct, os

args = sys.argv[sys.argv.index('--') + 1:]
src, dst, budget = args[0], args[1], int(args[2])
tex = int(args[3]) if len(args) > 3 else 0

bpy.ops.wm.read_factory_settings(use_empty=True)
bpy.ops.import_scene.gltf(filepath=src, merge_vertices=True)
meshes = [o for o in bpy.context.scene.objects if o.type == 'MESH']
total = sum(sum(len(p.vertices) - 2 for p in o.data.polygons) for o in meshes)
if tex:
    # a far model: screws, pins and other loose pieces under 6% of the model's length only turn into spikes
    import bmesh
    size = max(max((o.matrix_world @ v.co).length for v in o.data.vertices) for o in meshes) * 2
    for o in meshes:
        bm = bmesh.new()
        bm.from_mesh(o.data)
        seen, drop = set(), []
        for v in bm.verts:
            if v in seen:
                continue
            island, todo = [], [v]
            seen.add(v)
            while todo:
                a = todo.pop()
                island.append(a)
                for e in a.link_edges:
                    b = e.other_vert(a)
                    if b not in seen:
                        seen.add(b)
                        todo.append(b)
            lo = [min(a.co[i] for a in island) for i in range(3)]
            hi = [max(a.co[i] for a in island) for i in range(3)]
            if sum((hi[i] - lo[i]) ** 2 for i in range(3)) ** 0.5 < size * 0.06:
                drop += island
        if len(drop) < len(bm.verts):
            bmesh.ops.delete(bm, geom=drop, context='VERTS')
        bm.to_mesh(o.data)
        bm.free()
    total = sum(sum(len(p.vertices) - 2 for p in o.data.polygons) for o in meshes)
ratio = min(1.0, budget / max(total, 1))
skinned = any(o.find_armature() for o in meshes)
for o in meshes:
    bpy.context.view_layer.objects.active = o
    mod = o.modifiers.new('slim', 'DECIMATE')
    mod.ratio = ratio
    mod.use_collapse_triangulate = True
    if skinned:
        bpy.ops.object.modifier_move_to_index(modifier='slim', index=0)   # before the armature
    bpy.ops.object.modifier_apply(modifier='slim')
    me = o.data
    if 'custom_normal' in me.attributes:
        me.attributes.remove(me.attributes['custom_normal'])
    for p in me.polygons:
        p.use_smooth = True
    me.set_sharp_from_angle(angle=0.7)
after = sum(sum(len(p.vertices) - 2 for p in o.data.polygons) for o in meshes)

tmp = dst + '.tmp.glb'
bpy.ops.export_scene.gltf(filepath=tmp, export_format='GLB', export_yup=True, export_skins=True, export_animations=False,
                          export_materials='EXPORT', export_image_format='NONE', export_vertex_color='ACTIVE',
                          export_all_vertex_colors=True, export_texcoords=True, export_normals=True, export_apply=False,
                          export_all_influences=False, export_def_bones=False, export_extras=False, export_cameras=False,
                          export_lights=False)


def read(path):
    d = open(path, 'rb').read()
    n = struct.unpack_from('<I', d, 12)[0]
    j = json.loads(d[20:20 + n])
    rest = d[20 + n:]
    b = rest[8:8 + struct.unpack_from('<I', rest, 0)[0]] if rest else b''
    return j, b


old, old_bin = read(src)
new, new_bin = read(tmp)
os.remove(tmp)
if old.get('images'):
    # materials by name, with the source file's textures; picture bytes appended to the new buffer
    names = [m.get('name') for m in new.get('materials', [])]
    assert all(n in [m.get('name') for m in old['materials']] for n in names), names
    new['materials'] = [next(m for m in old['materials'] if m.get('name') == n) for n in names]
    new['textures'], new['samplers'] = old['textures'], old.get('samplers', [])
    blob = bytearray(new_bin)
    new['images'] = []
    for im in old['images']:
        v = old['bufferViews'][im['bufferView']]
        data = old_bin[v.get('byteOffset', 0):v.get('byteOffset', 0) + v['byteLength']]
        if tex:
            pic = bpy.data.images[im['name']]
            pic.scale(tex, tex)
            pic.file_format = 'JPEG'
            pic.save(filepath=dst + '.tmp.jpg', quality=90)
            data = open(dst + '.tmp.jpg', 'rb').read()
            os.remove(dst + '.tmp.jpg')
            im = {**im, 'mimeType': 'image/jpeg'}
        while len(blob) % 4:
            blob.append(0)
        new['bufferViews'].append({'buffer': 0, 'byteOffset': len(blob), 'byteLength': len(data)})
        blob += data
        new['images'].append({**im, 'bufferView': len(new['bufferViews']) - 1})
    new_bin = bytes(blob)
    for k in ('extensionsUsed', 'extensionsRequired'):
        if k in old:
            new[k] = old[k]
while len(new_bin) % 4:
    new_bin += b'\0'
new['buffers'] = [{'byteLength': len(new_bin)}]
js = json.dumps(new, separators=(',', ':')).encode()
js += b' ' * (-len(js) % 4)
with open(dst, 'wb') as f:
    f.write(struct.pack('<4sII', b'glTF', 2, 28 + len(js) + len(new_bin)))
    f.write(struct.pack('<I4s', len(js), b'JSON') + js)
    f.write(struct.pack('<I4s', len(new_bin), b'BIN\0') + new_bin)
print('SLIM %s: %d -> %d triangles' % (os.path.basename(dst), total, after))
