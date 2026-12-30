"""Finish and check the compact weapons: pack_weapons_v3.py with their stencils, the same options.

    python3 -B tools/blender/pack_weapons_v4b.py brecha --share <scratch>/brecha-carbon
"""
import json
import sys

sys.dont_write_bytecode = True
import weapons_v3_finish
from weapons_v4b_far import LABELS

weapons_v3_finish.LABELS.update(LABELS)
import pack_weapons_v3 as v3

coat = v3.coat


def coat_all(work, meta, finish):
    """The finishing looks for its painted, woven and wrapped faces by name: a weapon without one of them has none."""
    names = meta['materials']
    return coat(work, dict(meta, materials=[*names, *(n for n in ('shell', 'carbon', 'tape') if n not in names)]), finish)


v3.coat = coat_all
if __name__ == '__main__':
    v3.ImageFile.MAXBLOCK = max(v3.ImageFile.MAXBLOCK, 8 << 20)
    parser = v3.argparse.ArgumentParser(description=__doc__)
    parser.add_argument('asset', choices=LABELS)
    parser.add_argument('--share', type=v3.Path, required=True, help='Shared carbon bake directory')
    parser.add_argument('--far-only', action='store_true', help='Use published hero data and rebuild only the distance model')
    parser.add_argument('--finish', choices=['carbon', 'gilt', 'ember'])
    args = parser.parse_args()
    for finish in [args.finish] if args.finish else ['carbon', 'gilt', 'ember']:
        path = v3.OUT/f'{args.asset}_{finish}.json'
        if args.far_only:
            path.write_text(json.dumps({**json.loads(path.read_text()), 'id': args.asset}))
        v3.pack(args.share, args.asset, finish, args.far_only)
        meta = json.loads(path.read_text())
        meta['id'] = {'karambit': 'knife'}.get(args.asset, args.asset)          # (what the game calls it)
        path.write_text(json.dumps(meta, indent=1)+'\n')
        print(f"# {path.stem}: {meta['triangles_total']} / {meta['triangles_lod']} / {meta['triangles_far']} triangles, inverted {meta['checks']['inverted_triangles']}")
