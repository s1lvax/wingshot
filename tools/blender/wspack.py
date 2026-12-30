#!/usr/bin/env python3
# Turns a work folder written by a weapon script (geom.glb, geom_lod.glb and the baked *.npy maps) into the game's
# files: <out>.glb (first person, full textures) and <out>_lod.glb (other players' hands, 1K textures).
#   python3 tools/blender/wspack.py <work> <out without .glb> [--name shrike_carbon] [--wear 1.0]
# Maps: base colour (sRGB), normal, and one occlusion/roughness/metal image (R, G, B), plus glow if anything glows.
import re
import sys, os, io, json, struct
import numpy as np
from PIL import Image

Image.MAX_IMAGE_PIXELS = None


def srgb(a):
    a = np.clip(a, 0, 1)
    return np.where(a <= 0.0031308, a * 12.92, 1.055 * np.power(a, 1 / 2.4) - 0.055)


def dilate(img, cover, passes=24):
    """Bleed covered texels outwards so mip-maps and seams never pick up the empty background."""
    h, w = cover.shape
    out = img.reshape(h * w, -1).copy(); cov = cover.copy(); flat = cov.ravel()      # (a view: the two change together)
    for _ in range(passes):                                                           # only the texels next to a covered one
        near = np.roll(cov, 1, 0) | np.roll(cov, -1, 0) | np.roll(cov, 1, 1) | np.roll(cov, -1, 1)
        new = np.flatnonzero(near & ~cov); y, x = np.divmod(new, w)
        acc = np.zeros((len(new), out.shape[1]), out.dtype); n = np.zeros(len(new), np.float32)
        for dy, dx in ((0, 1), (0, -1), (1, 0), (-1, 0)):
            k = (y - dy) % h * w + (x - dx) % w; on = flat[k]
            acc += out[k] * on[:, None]; n += on
        out[new] = acc / n[:, None]; flat[new] = True
    return out.reshape(img.shape)


def encode(a, size, quality=93):
    im = Image.fromarray(np.clip(np.rint(a * 255), 0, 255).astype(np.uint8))
    if im.size[0] != size:
        im = im.resize((size, size), Image.LANCZOS)
    b = io.BytesIO(); im.save(b, 'JPEG', quality=quality, subsampling=0, optimize=True)
    return b.getvalue()


def lin(a):
    return np.where(a <= 0.04045, a / 12.92, np.power((a + 0.055) / 1.055, 2.4))


def sstep(a, b, x):
    t = np.clip((x - a) / (b - a), 0, 1)
    return t * t * (3 - 2 * t)


def wear(work, col, rough, metal, ao, amount):
    """Twenty years of use, painted from the probes the bake wrote: edges down to bare metal, scratches (most of
    them round the bolt and the magazine well), grime in the recesses, dust on what faces up, pale parts dulled.
    `col` is linear. amount 1 = the default; 0 = factory new."""
    L = lambda n: np.load(os.path.join(work, n + '.npy')).astype(np.float32)
    w1, w2, w3 = L('wear1'), L('wear2'), L('wear3')
    meta = json.load(open(os.path.join(work, 'meta.json')))['wear']
    lo, hi = np.array(meta['lo'], np.float32), np.array(meta['hi'], np.float32)
    pos = lo + w3 * (hi - lo)
    point, blot, streak = w1[..., 0], w1[..., 1], w1[..., 2]
    up = w2[..., 2] * 2 - 1
    hard = (metal > 0.3).astype(np.float32)                    # cloth and rubber do not wear to metal
    near = np.zeros(point.shape, np.float32)
    for sp in meta['spots']:
        d2 = ((pos - np.array(sp, np.float32)) ** 2).sum(-1)
        near = np.maximum(near, np.exp(-d2 / (2 * 0.055 ** 2)))
    a = amount
    lum = col @ np.array([0.2126, 0.7152, 0.0722], np.float32)
    # pale pieces (the cheek rests): yellowed and dulled, handled
    pale = sstep(0.28, 0.5, lum) * a
    dull = pale * (0.25 + 0.5 * sstep(0.35, 0.7, blot))
    col = col * (1 - dull[..., None]) + np.array([0.33, 0.29, 0.21], np.float32) * lum[..., None] * 1.6 * dull[..., None]
    rough = rough + pale * 0.16
    # edges worn through the finish
    # (the probe ramps up over the last 2.5 mm before an edge: only its top is rubbed through, in patches)
    edge = sstep(1.5, 3.2, np.clip(point, 0, 5.0) * (0.50 + 0.9 * sstep(0.44, 0.60, blot) + 0.6 * near)) * hard * np.clip(a, 0, 1.5)
    edge *= sstep(0.15, 0.6, ao)                               # corners in a recess are not rubbed
    steel = np.array([0.36, 0.37, 0.38], np.float32)
    col = col * (1 - edge[..., None] * 0.82) + steel * edge[..., None] * 0.82
    metal = np.maximum(metal, edge * 0.95)
    rough = rough * (1 - edge) + 0.30 * edge
    # scratches along the barrel's line: a few everywhere, many where the hand works the bolt and the magazine
    # (none on a face that looks along the barrel: there each of them would be a dot)
    scr = sstep(0.625, 0.66, streak) * (0.12 + 0.88 * near) * sstep(0.35, 0.6, blot + near * 0.4) * hard * a * sstep(0.75, 0.35, np.abs(w2[..., 0] * 2 - 1))
    col = col * (1 - scr[..., None] * 0.7) + steel * 1.25 * scr[..., None] * 0.7
    metal = np.maximum(metal, scr * 0.9)
    rough = rough * (1 - scr) + 0.24 * scr
    # grime packed into the recesses
    grime = sstep(0.30, 0.78, (1 - ao) + (blot - 0.5) * 0.5) * 0.8 * a * (1 - edge)
    col = col * (1 - grime[..., None]) + np.array([0.030, 0.024, 0.017], np.float32) * grime[..., None]
    rough = rough * (1 - grime) + 0.88 * grime
    metal = metal * (1 - grime * 0.75)
    # dust on what faces the sky
    dust = sstep(0.45, 0.95, up) * sstep(0.42, 0.68, blot) * 0.14 * a * (1 - edge)
    col = col * (1 - dust[..., None]) + np.array([0.11, 0.095, 0.075], np.float32) * dust[..., None]
    rough = rough * (1 - dust) + 0.92 * dust
    metal = metal * (1 - dust * 0.6)
    # handled metal is never evenly smooth
    rough = np.clip(rough + (blot - 0.5) * 0.14 * a, 0.04, 1.0)
    return np.clip(col, 0, 1), rough, np.clip(metal, 0, 1)


def shut(a, n=17):
    """Fills dark specks smaller than `n` texels both ways (the bake leaves some along the triangles' edges)."""
    out = []
    for ax in (0, 1):
        d = a
        for s in range(1, n): d = np.maximum(d, np.roll(a, -s, ax))
        e = d
        for s in range(1, n): e = np.minimum(e, np.roll(d, s, ax))
        out.append(e)
    return np.minimum(*out)


def blade(work, col, rough, metal, ao):
    """The Karambit's ground steel: belt lines across it, a soft temper line, a polished cutting edge, a few scratches.
    Everything is placed by the position probe: how thick the blade is there (0 at the edge), and how far round its
    curve, which is close to a circle about `mid` (metres, Blender's axes: -x to the point, +z to the spine)."""
    L = lambda n: np.load(os.path.join(work, n + '.npy')).astype(np.float32)
    meta = json.load(open(os.path.join(work, 'meta.json')))['wear']
    lo, hi = np.array(meta['lo'], np.float32), np.array(meta['hi'], np.float32)
    x, y, z = np.moveaxis(lo + L('wear3') * (hi - lo), -1, 0)
    blot, streak = L('wear1')[..., 1], L('wear1')[..., 2]
    mid = np.array([-0.0420, -0.1120], np.float32)
    turn = np.arctan2(x - mid[0], z - mid[1])
    along = turn * 105.0                                              # mm round the curve
    # mm from the middle plane: 0 at the edge, 2.1 at the grind. The blade thins from -60 mm to the point, so it is
    # measured in shares of its own thickness there, and the honed edge and the temper line run out to the tip
    thick = np.abs(y) * 1000 * 2.15 / np.clip(2.19 + (along + 60) * 0.0305, 0.15, 2.15)
    def lines(step, seed):                                            # smooth random values every `step` mm round the curve
        v = np.random.default_rng(seed).random(4096).astype(np.float32)
        f = along / step + 2000; i = np.floor(f).astype(np.int32); u = f - i; u = u * u * (3 - 2 * u)
        return v[i % 4096] * (1 - u) + v[(i + 1) % 4096] * u
    # what the designer left bare: bright metal of a cool colour (the gold and orange inlays are warm)
    raw = L('color'); lum = raw @ np.array([0.2126, 0.7152, 0.0722], np.float32)
    steel = sstep(-0.0585, -0.0600, x) * sstep(0.10, 0.17, lum) * sstep(0.5, 0.7, L('metal')) * sstep(0.10, 0.02, raw[..., 0] - raw[..., 2])
    brush = 0.55 * lines(0.13, 1) + 0.30 * lines(0.37, 2) + 0.15 * lines(1.7, 3) - 0.5
    temper = 1.05 + 0.40 * (lines(4.2, 4) - 0.5) + 0.12 * (lines(1.6, 5) - 0.5)
    hard = sstep(temper + 0.16, temper - 0.04, thick)                 # below the temper line: whiter, a little frosted
    line = np.exp(-((thick - temper) / 0.055) ** 2)                   # the line itself catches the light
    edge = sstep(0.50, 0.46, thick)                                   # the last millimetre and a half, honed bright
    lip = np.exp(-((thick - 0.53) / 0.035) ** 2)
    scr = sstep(0.60, 0.66, streak) * sstep(0.45, 0.6, blot)
    c = np.array([0.50, 0.52, 0.545], np.float32) * (1 + 0.34 * brush + 0.20 * hard + 0.30 * line - 0.35 * lip + 0.35 * scr + 0.20 * (blot - 0.5))[..., None]
    c = c * (1 - edge[..., None]) + np.array([0.86, 0.87, 0.88], np.float32) * edge[..., None]
    r = 0.25 + 0.16 * brush + 0.09 * hard - 0.05 * line + 0.06 * (blot - 0.5)
    r = r * (1 - edge) + 0.13 * edge
    m = 0.80 + 0.12 * edge
    return (col * (1 - steel[..., None]) + np.clip(c, 0, 1) * steel[..., None],
            rough * (1 - steel) + np.clip(r, 0.08, 1) * steel, metal * (1 - steel) + m * steel, ao * (1 - steel) + shut(ao) * steel)


def maps(work, amount=0.0):
    L = lambda n: np.load(os.path.join(work, n + '.npy')).astype(np.float32)
    cover = np.load(os.path.join(work, 'cover.npy'))
    col, rough, metal = L('color'), L('rough'), L('metal')
    ao = np.clip(L('ao'), 0, 1)
    if amount > 0 and os.path.exists(os.path.join(work, 'wear1.npy')):
        col, rough, metal = wear(work, col, rough, metal, ao, amount)
        if json.load(open(os.path.join(work, 'meta.json')))['id'] == 'knife':
            col, rough, metal, ao = blade(work, col, rough, metal, ao)
    col = dilate(srgb(col), cover)
    nrm = L('normal'); nrm[~cover] = (0.5, 0.5, 1.0); nrm = dilate(nrm, cover)
    orm = dilate(np.stack([ao, rough, metal], -1), cover)
    out = {'basecolor': col, 'normal': nrm, 'orm': orm}
    emit = L('emit')
    if emit.max() > 0.02:
        e = emit / max(1.0, float(emit.max())); e[~cover] = 0
        out['emissive'] = srgb(e); out['emissive_strength'] = float(emit.max())
    return out


def pack(geom, out, name, m, size, *, emissive_max=1024, glass=None, sheer=None):
    d = open(geom, 'rb').read()
    jl = struct.unpack('<I', d[12:16])[0]
    j = json.loads(d[20:20 + jl]); binc = bytearray(d[20 + jl + 8:])
    for nd in j.get('nodes', []):                       # Blender numbers a name it already has: part_bolt.001
        nd['name'] = re.sub(r'\.\d{3}$', '', nd.get('name', ''))
    j.setdefault('bufferViews', []); j['images'] = []; j['textures'] = []; j['samplers'] = [{'magFilter': 9729, 'minFilter': 9987}]
    idx = {}
    for key in ('basecolor', 'normal', 'orm', 'emissive'):
        if key not in m:
            continue
        data = encode(m[key], size if key != 'emissive' else min(size, emissive_max), 95 if key == 'normal' else 92)
        while len(binc) % 4:
            binc.append(0)
        j['bufferViews'].append({'buffer': 0, 'byteOffset': len(binc), 'byteLength': len(data)}); binc += data
        j['images'].append({'name': f'{name}_{key}', 'mimeType': 'image/jpeg', 'bufferView': len(j['bufferViews']) - 1})
        j['textures'].append({'sampler': 0, 'source': len(j['images']) - 1}); idx[key] = len(j['textures']) - 1
    mat = {'name': name, 'pbrMetallicRoughness': {'baseColorTexture': {'index': idx['basecolor']}, 'metallicRoughnessTexture': {'index': idx['orm']},
                                                   'metallicFactor': 1.0, 'roughnessFactor': 1.0},
           'normalTexture': {'index': idx['normal']}, 'occlusionTexture': {'index': idx['orm']}}
    if 'emissive' in idx:
        mat['emissiveTexture'] = {'index': idx['emissive']}; mat['emissiveFactor'] = [1.0, 1.0, 1.0]
    j['materials'] = [mat]
    tris = 0
    for me in j['meshes']:
        for p in me['primitives']:
            p['material'] = 0; tris += j['accessors'][p['indices']]['count'] // 3
        if sheer and len(me['primitives']) > 1:         # a second surface with the same maps, seen through
            j['materials'].append({**mat, 'name': name + '_glass', 'alphaMode': 'BLEND',
                                   'pbrMetallicRoughness': {**mat['pbrMetallicRoughness'], 'baseColorFactor': [1, 1, 1, sheer]}})
            me['primitives'][1]['material'] = 1
    if glass:
        for nd in j['nodes']:
            if nd['name'] in glass:
                tint, metal, rough = glass[nd['name']]
                j['materials'].append({'name': nd['name'], 'alphaMode': 'BLEND', 'pbrMetallicRoughness':
                                       {'baseColorFactor': tint, 'metallicFactor': metal, 'roughnessFactor': rough}})
                for p in j['meshes'][nd['mesh']]['primitives']:
                    p['material'] = len(j['materials']) - 1
    while len(binc) % 4:
        binc.append(0)
    j['buffers'][0]['byteLength'] = len(binc)
    js = json.dumps(j, separators=(',', ':')).encode()
    js += b' ' * (-len(js) % 4)
    with open(out, 'wb') as f:
        f.write(struct.pack('<III', 0x46546C67, 2, 28 + len(js) + len(binc)))
        f.write(struct.pack('<II', len(js), 0x4E4F534A)); f.write(js)
        f.write(struct.pack('<II', len(binc), 0x004E4942)); f.write(binc)
    print(f'{os.path.basename(out)}: {tris} triangles, {size}px, {os.path.getsize(out) / 1e6:.1f} MB')
    return tris


if __name__ == '__main__':
    work, out = sys.argv[1], sys.argv[2]
    name = sys.argv[sys.argv.index('--name') + 1] if '--name' in sys.argv else os.path.basename(out)
    amount = float(sys.argv[sys.argv.index('--wear') + 1]) if '--wear' in sys.argv else 0.0
    m = maps(work, amount)
    full = m['basecolor'].shape[0]
    t = pack(os.path.join(work, 'geom.glb'), out + '.glb', name, m, full)
    tl = pack(os.path.join(work, 'geom_lod.glb'), out + '_lod.glb', name + '_lod', m, 1024)
    meta = json.load(open(os.path.join(work, 'meta.json')))
    meta['triangles_lod'] = tl
    json.dump(meta, open(out + '.json', 'w'), indent=1)
