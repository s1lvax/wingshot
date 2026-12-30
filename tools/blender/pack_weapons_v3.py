"""Pack the indexed Blender bake, then validate the finished glTF and its rig.

    python3 tools/blender/pack_weapons_v3.py peregrine --share <scratch>/peregrine-carbon

The three finishes read the same hidden mask, atlas, AO, normals, wear probes
and material IDs in place. No per-finish copy or second UV solve.
"""
import argparse
import io
import json
import sys
from pathlib import Path

import numpy as np
from PIL import Image, ImageDraw, ImageFont, ImageFile

sys.dont_write_bytecode = True
import wspack as W
from fit_grip import Glb
from weapons_v3_finish import palette, LABELS

ASSETS = Path(__file__).resolve().parents[2] / 'assets'
OUT = ASSETS/'models/weapons'
# Panes with a material of their own: linear tint and opacity, metallic, roughness. Being blended keeps
# the skins off them, the lenses too, although nothing shows through those.
GLASS = {'inspection_glass':([.12,.18,.24,.19],.13,.14),
         'eyepiece_glass':([.0086,.0331,.0648,1.],.58,.105),
         'objective_glass':([.0086,.0331,.0648,1.],.58,.105)}


def marking(asset, finish, color, orm, x, y, z, plate, grain):
    """Project the stencil onto both outer flats, in reading order on each."""
    name, cx, cz, width, height, wall, *left = LABELS[asset]
    if left:
        cx, cz = (np.where(y<0,l,r) for l,r in zip(left,(cx,cz)))
    font = ImageFont.truetype(str(ASSETS/'ui/fonts/bigshoulders-stencil-var.ttf'),180)
    font.set_variation_by_name('Bold')
    image = Image.new('L',(2048,270))
    ImageDraw.Draw(image).text((12,8),name,font=font,fill=255)
    image = image.crop(image.getbbox()).resize((int(width*5),int(height*5)),Image.Resampling.LANCZOS)
    u = ((x-cx)*np.sign(y)/width+.5)*image.width
    v = (.5-(z-cz)/height)*image.height
    hit = (u>=0)&(u<image.width)&(v>=0)&(v<image.height)&(abs(abs(y)-wall)<.75)&plate
    ink = [ .12,.115,.10 ] if finish == 'gilt' else [.93,.91,.83]
    a = np.asarray(image)[v[hit].astype(int),u[hit].astype(int)]/255
    a *= .93 - .19*grain[hit]
    assert (a>.5).sum()>150, (name,'missing stencil')
    color[hit] += a[:,None]*(np.array(ink)-color[hit])
    orm[hit,1:] += a[:,None]*(np.array([.47,.16])-orm[hit,1:])


def coat(work, meta, finish):
    read = lambda k: np.load(work/(k+'.npy'))
    names = [None,*meta['materials']]
    lut = palette(finish)
    table = np.array([[0,0,0,.4,0,0]]+[[*lut[k][0],*lut[k][1:]] for k in names[1:]],np.float32)
    ids = read('id')
    mask = read('cover') & (ids>0)
    samples = table[ids]
    albedo = samples[...,:3]
    metal,rough,glow = samples[...,3],samples[...,4],samples[...,5]
    emit = W.srgb(albedo*glow[...,None])
    ao = np.clip(read('ao').astype(np.float32),0,1)
    amount = {'carbon':.67,'gilt':.42,'ember':.73}[finish]
    col,rough,metal = W.wear(str(work),albedo,rough,metal,ao,amount)
    normal = read('normal').astype(np.float32)
    normal[~mask] = [.5,.5,1.]
    lo,hi = (np.array(meta['wear'][k],np.float32) for k in ('lo','hi'))
    x,y,z = np.moveaxis((lo + read('wear3')*(hi-lo))*1000,-1,0)
    x = -x
    nx,_,nz = np.moveaxis(read('wear2').astype(np.float32)*2-1,-1,0)
    rng = np.random.default_rng(338)
    grain = rng.random(mask.shape,dtype=np.float32)-.5
    blot,streak = np.moveaxis(read('wear1')[...,1:].astype(np.float32)-.5,-1,0)
    color = W.srgb(col)
    orm = np.stack([ao,rough,metal],-1)
    # Brush along the length of the billet. Exposed metal takes faint tool
    # streaks, the paint blooms around them and loses gloss where handled.
    hard = metal>.45
    color *= (1+.16*blot+.066*grain+hard*.13*streak)[...,None]
    orm[...,1] += .092*grain + .22*streak*hard
    normal[...,0] += .012*grain
    normal[...,1] += .035*streak*hard
    carbon = ids==names.index('carbon')
    tape = ids==names.index('tape')
    # Diagonal twill in object space. Continue across seams and around the
    # comb instead of aligning it to the packed texture.
    u = x[carbon]+y[carbon]*abs(nx[carbon])
    v = z[carbon]+y[carbon]*abs(nz[carbon])
    warp = (u+.68*v)*.55
    weft = (v-.68*u)*.55
    over = (np.floor(warp)+np.floor(weft))%4 < 2
    thread = np.where(over,warp,weft)
    weave = (.13*np.cos(thread*6.283)+.22*(over-.5)).astype(np.float32)
    color[carbon] *= (1+weave[:,None])
    orm[carbon,1] -= .48*weave
    normal[carbon,0] += .22*weave
    normal[carbon,1] += .11*weave
    # Chalk, cotton flecks and grime in the overlaps.
    lint = .12*grain[tape]+.24*blot[tape]+.035*np.sin((x[tape]+z[tape]*2.1)*2.87)
    color[tape] *= (1+lint[:,None])*(.81+.19*ao[tape,None])
    normal[tape,0] += lint*.6
    normal[tape,1] += grain[tape]*.10
    marking(meta['id'],finish,color,orm,x,y,z,ids==names.index('shell'),grain)
    # Bleed all channels together, including the small status indicators.
    # This keeps a hot pixel on its own island when Godot generates mips.
    all_maps = np.concatenate([color,normal,orm,emit],-1)
    all_maps = W.dilate(np.clip(all_maps,0,1),mask,8)
    return dict(zip(('basecolor','normal','orm','emissive'), np.split(all_maps,4,axis=2)))


def verify(path,meta,size):
    model = Glb(path)
    j = model.j
    counts, bounds = {}, []
    assert len(j['images']) == 4
    for im in j['images']:
        v = j['bufferViews'][im['bufferView']]
        off = v['byteOffset']
        with Image.open(io.BytesIO(model.bin[off:off+v['byteLength']])) as image:
            assert image.size == (size,size)
            if im['name'].endswith('emissive'):
                assert image.getbbox()
    for name,p in [('anchor_'+k,p) for k,p in meta['anchors'].items()] + [
            (k,v['pivot']) for k,v in meta['parts'].items()]:
        assert np.allclose(model.where(name),p,atol=1e-6), (name,model.where(name),p)
    for node in j['nodes']:
        if 'mesh' not in node:
            continue
        name = node['name']
        counts[name] = 0
        for prim in j['meshes'][node['mesh']]['primitives']:
            a = prim['attributes']
            co = model.acc(a['POSITION'])
            norm = model.acc(a['NORMAL'])
            uv = model.acc(a['TEXCOORD_0'])
            idx = model.acc(prim['indices']).astype(int).reshape(-1,3)
            assert np.isfinite(co).all() and np.isfinite(uv).all()
            assert np.allclose(np.linalg.norm(norm,axis=1),1,atol=.002)
            x,y,z = co[idx].transpose(1,0,2)
            bad = (np.cross(y-x,z-x)*norm[idx].sum(1)).sum(1)<=0
            assert not bad.any(), (name,'inverted or degenerate triangles',bad.sum())
            bounds.append(co+model.where(name))
            counts[name] += len(idx)
    assert set(meta['parts']).issubset(counts)
    pts = np.concatenate(bounds)
    if size==meta['bake_size']:
        meta['triangles'] = counts
        meta['bounds'] = [v.round(6).tolist() for v in (pts.min(0),pts.max(0))]
        meta['length_m'] = round(float(np.ptp(pts[:,2])),6)
    return sum(counts.values())


def far_maps(finish):
    """Match the 5 by 4 patch layout used by the distance models."""
    colors = list(palette(finish).values())
    assert len(colors) <= 20
    colors += [palette(finish)['black']] * (20-len(colors))
    y,x = np.indices((256,256))
    index = (x*5//256)+(y*4//256)*5
    table = np.array([[*color,metal,rough,glow] for color,metal,rough,glow in colors],np.float32)
    samples = table[index]
    metal,rough,glow = np.moveaxis(samples[...,3:],-1,0)
    grain = np.random.default_rng(338).normal(0,.018,index.shape).astype(np.float32)
    base = samples[...,:3]
    normal = np.stack([.5+grain*.35,.5+grain*.2,np.ones_like(grain)],-1)
    orm = np.stack([.97+grain,rough+grain,metal],-1)
    return dict(basecolor=W.srgb(base)*(1+grain[...,None]),normal=normal,orm=orm,
                emissive=W.srgb(base*glow[...,None]))


def pack(work, asset, finish, far_only=False):
    stem = asset+'_'+finish
    path_json = OUT/(stem+'.json')
    meta = json.loads((path_json if far_only else work/'meta.json').read_text())
    assert meta['id']==asset
    levels = [('_far','far',256)]
    if not far_only:
        maps = coat(work,meta,finish)
        meta.pop('materials')
        meta.update(finish=finish,emission_peak=float(maps['emissive'].max()))
        levels = [('', 'total',meta['bake_size']),('_lod','lod',1024)] + levels
    for suffix,key,size in levels:
        if key=='far':
            maps = far_maps(finish)
        path = OUT/(stem+suffix+'.glb')
        # Far embedded image names match Godot's existing extracted files.
        n = W.pack(work/('geom'+suffix+'.glb'),path,stem+('_lod' if suffix else ''),
                   maps,size,emissive_max=size,glass=GLASS)
        verified = verify(path,meta,size)
        assert verified == n
        meta['triangles_'+key] = n
    meta['checks'].update(inverted_triangles=0)
    assert 45000 <= meta['triangles_total'] <= 105000
    assert 13000 <= meta['triangles_lod'] <= 15000
    assert 1300 <= meta['triangles_far'] <= 1750
    path_json.write_text(json.dumps(meta,indent=1)+'\n')


if __name__ == '__main__':
    # A busy 256px ORM can exceed libjpeg's one-byte-per-pixel output estimate.
    ImageFile.MAXBLOCK = max(ImageFile.MAXBLOCK, 8 << 20)
    parser = argparse.ArgumentParser(description=__doc__)
    parser.add_argument('asset',choices=LABELS)
    parser.add_argument('--share',type=Path,required=True,help='Shared carbon bake directory')
    parser.add_argument('--far-only',action='store_true',help='Use published hero data and rebuild only the distance model')
    parser.add_argument('--finish',choices=['carbon','gilt','ember'])
    args = parser.parse_args()
    for coating in [args.finish] if args.finish else ['carbon','gilt','ember']:
        pack(args.share,args.asset,coating,args.far_only)
