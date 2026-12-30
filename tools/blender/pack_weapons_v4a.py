"""Pack R700 Scout, WA-200 and 1894 Ranger: pack_weapons_v3.py with their stencils, and glass on their lenses.

    python3 tools/blender/pack_weapons_v4a.py merlin --share <scratch>/merlin-carbon
"""
import json
import struct
import sys
from pathlib import Path

sys.dont_write_bytecode = True
import weapons_v4a_far                                      # (before the packer reads the stencil table)
import pack_weapons_v3 as v3

# Linear tint and opacity, metallic, roughness. Being blended keeps skins off them, the lenses too, though those are opaque.
GLASS = {'inspection_glass': ([.12,.18,.24,.19],.13,.14),
         'eyepiece_glass': ([.0086,.0331,.0648,1.],.58,.105),
         'objective_glass': ([.0086,.0331,.0648,1.],.58,.105)}
plain = v3.W.pack


def glazed(geom, out, *rest, **options):
    """The usual file, then a material of its own for every pane in it."""
    count = plain(geom, out, *rest, **{**options,'glass':None})
    data = Path(out).read_bytes()
    size = struct.unpack('<I',data[12:16])[0]
    j, tail = json.loads(data[20:20+size]), data[20+size:]
    for node in j['nodes']:
        if node['name'] in GLASS:
            tint, metal, rough = GLASS[node['name']]
            j['materials'].append({'name':node['name'],'alphaMode':'BLEND','pbrMetallicRoughness':
                                   {'baseColorFactor':tint,'metallicFactor':metal,'roughnessFactor':rough}})
            for p in j['meshes'][node['mesh']]['primitives']:
                p['material'] = len(j['materials'])-1
    text = json.dumps(j,separators=(',',':')).encode()
    text += b' '*(-len(text)%4)
    Path(out).write_bytes(struct.pack('<IIIII',0x46546C67,2,20+len(text)+len(tail),len(text),0x4E4F534A)+text+tail)
    return count


if __name__ == '__main__':
    v3.ImageFile.MAXBLOCK = max(v3.ImageFile.MAXBLOCK, 8 << 20)         # (a busy ORM needs more than Pillow reckons)
    v3.W.pack = glazed
    options = v3.argparse.ArgumentParser(description=__doc__)
    options.add_argument('asset',choices=['merlin','kestrel','acor'])
    options.add_argument('--share',type=Path,required=True,help='Shared carbon bake directory')
    options.add_argument('--far-only',action='store_true',help='Use published hero data and rebuild only the distance model')
    args = options.parse_args()
    for finish in ['carbon','gilt','ember']:
        v3.pack(args.share,args.asset,finish,args.far_only)
