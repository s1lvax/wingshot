#!/usr/bin/env python3
"""Prepares operator GLBs for Godot's humanoid retarget.

  prep_glb.py body  in.glb out.glb     turn the rig to face +Z, drop its own clips
  prep_glb.py clips in.glb out.glb     same turn, keep only skeleton + clips (no mesh, no textures)
  prep_glb.py takes in.glb out.glb Walk_Loop,Jog_Fwd_Loop    only these clips and the skeleton, not turned, and of the
                                       clips only how each joint turns and where the hips are (no fingers: the game poses them)

Input must be plain glTF: the browser copies are meshopt-compressed, run
`npx @gltf-transform/cli dequantize in.glb out.glb` on them first.
Tripo exports face +X; Godot's SkeletonProfileHumanoid expects +Z.
"""
import json, re, struct, sys

def read(path):
    data = open(path, 'rb').read()
    jlen = struct.unpack_from('<I', data, 12)[0]
    doc = json.loads(data[20:20 + jlen])
    boff = 20 + jlen
    blen = struct.unpack_from('<I', data, boff)[0]
    return doc, bytearray(data[boff + 8: boff + 8 + blen])

def write(path, doc, blob):
    js = json.dumps(doc, separators=(',', ':')).encode()
    js += b' ' * (-len(js) % 4)
    blob += b'\0' * (-len(blob) % 4)
    with open(path, 'wb') as f:
        f.write(struct.pack('<4sII', b'glTF', 2, 28 + len(js) + len(blob)))
        f.write(struct.pack('<I4s', len(js), b'JSON') + js)
        f.write(struct.pack('<I4s', len(blob), b'BIN\0') + blob)

def face_z(doc):
    arm = next(n for n in doc['nodes'] if n.get('name') == 'Armature')
    arm['rotation'] = [0.0, -0.70710678, 0.0, 0.70710678]

def repack(doc, blob):
    """Keep only the buffer views still referenced by accessors."""
    used = sorted({a['bufferView'] for a in doc['accessors'] if 'bufferView' in a})
    out, remap, views = bytearray(), {}, []
    for i in used:
        v = dict(doc['bufferViews'][i])
        start = v.get('byteOffset', 0)
        out += b'\0' * (-len(out) % 4)
        remap[i] = len(views)
        chunk = blob[start:start + v['byteLength']]
        v['byteOffset'] = len(out)
        out += chunk
        views.append(v)
    for a in doc['accessors']:
        if 'bufferView' in a:
            a['bufferView'] = remap[a['bufferView']]
    doc['bufferViews'] = views
    doc['buffers'] = [{'byteLength': len(out) + (-len(out) % 4)}]
    return out

mode, src, dst = sys.argv[1:4]
doc, blob = read(src)
if mode == 'takes':
    wanted = sys.argv[4].split(',')
    doc['animations'] = [a for a in doc['animations'] if a['name'] in wanted]
    missing = set(wanted) - {a['name'] for a in doc['animations']}
    if missing:
        sys.exit('no such clip: %s' % ', '.join(sorted(missing)))
    names = [n.get('name', '') for n in doc['nodes']]
    for a in doc['animations']:
        a['channels'] = [c for c in a['channels'] if not re.search('thumb|index|middle|ring|pinky|_leaf|_end', names[c['target']['node']])
            and (c['target']['path'] == 'rotation' or (c['target']['path'] == 'translation' and re.search('hips|pelvis|root', names[c['target']['node']])))]
        used = sorted({c['sampler'] for c in a['channels']})
        a['samplers'] = [a['samplers'][i] for i in used]
        for c in a['channels']:
            c['sampler'] = used.index(c['sampler'])
else:
    face_z(doc)
if mode == 'body':
    doc.pop('animations', None)
else:
    for n in doc['nodes']:
        n.pop('mesh', None)
    keep = set()
    for a in doc['animations']:
        for s in a['samplers']:
            keep |= {s['input'], s['output']}
    for s in doc['skins']:
        keep.add(s['inverseBindMatrices'])
    # accessors not kept lose their view so repack drops the data; indices stay valid
    for i, a in enumerate(doc['accessors']):
        if i not in keep:
            a.pop('bufferView', None)
    for k in ('meshes', 'materials', 'textures', 'images', 'samplers'):
        doc.pop(k, None)
    for k in ('extensionsUsed', 'extensionsRequired'):
        if k in doc:
            doc[k] = [e for e in doc[k] if e != 'KHR_mesh_quantization']
    blob = repack(doc, blob)
write(dst, doc, blob)
print(dst, len(blob) // 1024, 'KB', [a['name'] for a in doc.get('animations', [])])
