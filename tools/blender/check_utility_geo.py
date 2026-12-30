"""Check the packed throwables with Python 3, NumPy and Pillow. Use --compare DIR for rebuilds."""
import argparse
from collections import defaultdict
import hashlib
import io
from pathlib import Path
import struct

import numpy as np
from PIL import Image

from fit_grip import Glb
from utility_v3 import ASSETS, GLASS_ALPHA, ITEMS, RADII, levels

EPS = 1e-7  # metres, for float32 positions at the mating surfaces


def dot(a,b):
    return np.sum(a*b, axis=-1)


def shells(faces):
    """Weld UV/normal splits, then walk edge-connected shells, checking winding on every edge."""
    _, ids = np.unique(faces.reshape(-1,3), axis=0, return_inverse=True)
    links = defaultdict(list)
    for i, face in enumerate(ids.reshape(-1,3)):
        for a,b in zip(face, np.roll(face,-1)):
            links[min(a,b),max(a,b)].append((i,a<b))
    adjacent = defaultdict(list)
    for edge, link in links.items():
        assert len(link)==2 and link[0][1]!=link[1][1], ('open or miswound edge',edge,link)
        a,b = (p[0] for p in link)
        adjacent[a].append(b)
        adjacent[b].append(a)
    groups = []
    left = set(range(len(faces)))
    while left:
        group = [left.pop()]
        for i in group:
            for j in adjacent[i]:
                if j in left:
                    left.remove(j)
                    group.append(j)
        groups.append(faces[group])
    return groups


def point_face(p, tri):
    a,b,c = np.moveaxis(tri,1,0)
    n = np.cross(b-a,c-a)
    n /= np.linalg.norm(n,axis=-1)[:,None]
    inside = np.ones(len(p),bool)
    distance = np.full(len(p), np.inf)
    for v,w in [(a,b),(b,c),(c,a)]:
        e = w-v
        inside &= dot(n,np.cross(e,p-v))>=0
        t = np.clip(dot(p-v,e)/dot(e,e),0,1)
        distance = np.minimum(distance,np.linalg.norm(p-v-e*t[:,None],axis=-1))
    return np.where(inside,abs(dot(n,p-a)),distance)


def segment_face(p, q, tri):
    """Proper crossings only. A screw seated flush on a plate is a contact."""
    a,b,c = np.moveaxis(tri,1,0)
    n = np.cross(b-a,c-a)
    n /= np.linalg.norm(n,axis=-1)[:,None]
    d,e = dot(p-a,n),dot(q-a,n)
    crosses = ((d>EPS)&(e<-EPS)) | ((d<-EPS)&(e>EPS))
    hit = p+(q-p)*(d/np.where(crosses,d-e,1))[:,None]
    for v,w in [(a,b),(b,c),(c,a)]:
        crosses &= dot(n,np.cross(w-v,hit-v)) > EPS*np.linalg.norm(w-v,axis=1)
    return crosses


def inside(points, tri):
    # Solid angle catches containment and penetration exactly through a shared edge.
    lo,hi = tri.min((0,1)),tri.max((0,1))
    points = points[((points>lo+EPS)&(points<hi-EPS)).all(axis=1)]
    for p in points:
        r = tri-p
        lengths = np.linalg.norm(r,axis=2)
        if lengths.min()<EPS:
            continue
        a,b,c = np.moveaxis(r/lengths[:,:,None],1,0)
        winding = np.arctan2(dot(a,np.cross(b,c)),1+dot(a,b)+dot(b,c)+dot(c,a)).sum()
        if abs(winding)>1.5*np.pi and point_face(np.broadcast_to(p,a.shape),tri).min()>EPS:
            return True
    return False


def separation(a,b):
    # Trim candidates by triangle AABBs using an actual vertex distance as upper bound.
    bound = np.min(np.linalg.norm(a-b[0,0],axis=2))
    alo,ahi = a.min(1),a.max(1)
    blo,bhi = b.min(1),b.max(1)
    lower = np.maximum(0,np.maximum(alo[:,None]-bhi,blo-ahi[:,None]))
    i,j = np.where(dot(lower,lower) <= (bound+EPS)**2)
    x,y = a[i],b[j]
    gap = bound
    for k in range(3):
        for m,n in [(x,y),(y,x)]:
            if segment_face(m[:,k-1],m[:,k],n).any():
                return -1
            gap = min(gap,point_face(m[:,k],n).min())
        # Interior edge-edge minima. Endpoints are covered by point_face.
        u = x[:,k]-x[:,k-1]
        for l in range(3):
            v = y[:,l]-y[:,l-1]
            d = y[:,l-1]-x[:,k-1]
            normal = np.cross(u,v)
            den = dot(normal,normal)
            s = dot(np.cross(d,v),normal)
            t = dot(np.cross(d,u),normal)
            valid = (den>1e-30)&(s>0)&(s<den)&(t>0)&(t<den)
            if valid.any():
                gap = min(gap,(abs(dot(d,normal)[valid])/np.sqrt(den[valid])).min())
    if gap<=EPS:
        return 0
    return gap


def inspect_parts(groups):
    contacts = overlaps = 0
    minimum = free = np.inf
    for i,a in enumerate(groups):
        for b in groups[:i]:
            lo = np.maximum(a.min((0,1)),b.min((0,1)))
            hi = np.minimum(a.max((0,1)),b.max((0,1)))
            if np.linalg.norm(np.maximum(lo-hi,0)) > free:
                continue
            gap = separation(a,b)
            if np.all(hi-lo>EPS) and any(inside(np.unique(u.reshape(-1,3),axis=0),v) for u,v in [(a,b),(b,a)]):
                gap = -1
            if gap<0:
                overlaps += 1
            elif gap==0:
                contacts += 1
            else:
                free = min(free,gap)
            minimum = min(minimum,max(0,gap))
    fmt = lambda d: 'n/a' if not np.isfinite(d) else f'{d:.6f}m'
    print(f'  parts={len(groups)} gap={fmt(minimum)} contacts={contacts} nearest_noncontact={fmt(free)} overlaps={overlaps}')
    assert overlaps==0 and contacts>=len(groups)-1


def textures(glb, size):
    j = glb.j
    if not size:
        assert not j.get('images')
        return 'none'
    mat, *glass = j['materials']
    pbr = mat['pbrMetallicRoughness']
    assert mat['occlusionTexture']['index']==pbr['metallicRoughnessTexture']['index'] and 'alphaMode' not in mat
    for see in glass:           # the same maps, seen through
        assert see['alphaMode']=='BLEND' and see['pbrMetallicRoughness']['baseColorFactor']==[1,1,1,GLASS_ALPHA]
        assert {**see['pbrMetallicRoughness'], 'baseColorFactor':0}=={**pbr, 'baseColorFactor':0}
        assert (see['normalTexture'],see['occlusionTexture'])==(mat['normalTexture'],mat['occlusionTexture'])
    maps = {'BaseColor':pbr['baseColorTexture'], 'Normal':mat['normalTexture'], 'ORM':mat['occlusionTexture']}
    result = []
    for name,tex in maps.items():
        image = j['images'][j['textures'][tex['index']]['source']]
        view = j['bufferViews'][image['bufferView']]
        k = view['byteOffset']
        with Image.open(io.BytesIO(glb.bin[k:k+view['byteLength']])) as im:
            im.load()
            assert im.size==(size,size) and np.asarray(im).std(axis=(0,1)).max()>1
            result.append(f'{name}={im.width}x{im.height}')
    return ' '.join(result)


def check(path, item, size, limit, compare):
    data = path.read_bytes()
    assert struct.unpack_from('<4sII',data)==(b'glTF',2,len(data))
    glb = Glb(path)
    node, = glb.j['nodes']
    assert not any(key in node for key in ('matrix','rotation','translation'))
    scale = tuple(node.get('scale',[1,1,1]))
    assert scale==(1,1,1)
    primitives = glb.j['meshes'][node['mesh']]['primitives']
    # (only the bottle in the hand is seen through: a second surface)
    assert len(primitives)==(2 if path.stem=='molly' else 1)
    faces, normals = [], []
    for primitive in primitives:
        attrs = primitive['attributes']
        assert primitive.get('mode',4)==4
        if size:
            assert 'COLOR_0' not in attrs and 'TANGENT' in attrs
            askew = abs(dot(glb.acc(attrs['TANGENT'])[:,:3],glb.acc(attrs['NORMAL']))).max()
            assert askew<=1e-4, f'a tangent {askew:.6f} off square: Godot would store the mesh uncompressed'
            uv = glb.acc(attrs['TEXCOORD_0'])
            assert uv.min()>=0 and uv.max()<=1
        idx = glb.acc(primitive['indices']).astype(int).reshape(-1,3)
        faces.append(glb.acc(attrs['POSITION'])[idx])
        normals.append(glb.acc(attrs['NORMAL'])[idx])
    faces, normals = np.concatenate(faces), np.concatenate(normals)
    n = np.cross(faces[:,1]-faces[:,0],faces[:,2]-faces[:,0])
    assert np.isfinite(faces).all() and np.linalg.norm(n,axis=1).min()>1e-12
    assert np.allclose(np.linalg.norm(normals,axis=2),1,atol=.001)
    inverted = int((dot(n[:,None],normals)<=0).any(1).sum())
    groups = shells(faces)
    for group in groups:
        a,b,c = np.moveaxis(group,1,0)
        if dot(a,np.cross(b,c)).sum()<0:
            inverted += len(group)
    lo,hi = faces.min((0,1)),faces.max((0,1))
    # Narrower end is the fuse. -90 degrees about X puts local -Z on the floor.
    up = item=='lighter' or np.argmax(hi-lo)==1 and np.ptp(faces[faces[:,:,1]>hi[1]-.001],axis=0)[2] < hi[2]-lo[2]
    floor = RADII[item]*.001 + lo[2]
    print(f'{path.name} {len(data)} bytes tris={len(faces)}/{limit} textures={textures(glb,size)}')
    print(f'  scale={scale} facing={"+Y" if up else "INVALID"} side_floor_gap={abs(floor):.6f}m inverted={inverted}')
    inspect_parts(groups)
    assert up and abs(floor)<EPS and inverted==0 and len(faces)<=limit
    if compare:
        other = (compare/path.name).read_bytes()
        assert other==data, 'GLB rebuild differs'
        print('  byte-identical sha256='+hashlib.sha256(data).hexdigest())


if __name__ == '__main__':
    parser = argparse.ArgumentParser(description=__doc__)
    parser.add_argument('--dir', type=Path, default=ASSETS/'models/weapons')
    parser.add_argument('--compare', type=Path)
    args = parser.parse_args()
    for item in ITEMS:
        for suffix,size,limit in levels(item):
            check(args.dir/(item+suffix+'.glb'),item,size,limit,args.compare)
