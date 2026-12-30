"""Every pair of bodies that meet in the hands, posed from the numbers the game uses (UtilityTunables.gd), glove and GLB as
they are skinned and packed: how many triangles of one cut the other. All of them have to be 0.
    python3 tools/blender/check_utility_grips.py"""
import re
import sys

import numpy as np

from check_utility_geo import segment_face
from fit_grip import Hand, Glb, place, ROOT
from utility_v3 import ASSETS

SRC = open(ROOT+'/scripts/fx/UtilityTunables.gd').read()
CUFF = .062                                 # metres from the wrist: from here on the sleeve hides the glove
MIRROR = np.diag([-1.,1,1,1])               # the left arm works in a world with x turned round


def floats(s):
    return np.array([float(x) for x in re.findall(r'-?\d+(?:\.\d+)?(?:e-?\d+)?',s)])


def matrix(basis, origin):
    m = np.eye(4)
    m[:3,:3] = floats(basis.replace('Vector3','')).reshape(3,3).T
    m[:3,3] = floats(origin)
    return m


FRAME = r'Transform3D\(Basis\((.*?)\)\), Vector3\((.*?)\)\)'


def block(name):
    return re.search(r'const '+name+r' :?= ?(.*?)(?=\n(?:const|static|func|#|$))',SRC,re.S)[1]


def fits(name):
    """what is held -> where the glove is, and its 20 joints"""
    return {k:(matrix(b,o),floats(c)) for k,b,o,c in re.findall(r'"(\w+)": \['+FRAME+r', \[(.*?)\]\]',block(name),re.S)}


def shift(v):
    m = np.eye(4)
    m[:3,3] = v
    return m


def moved(m, tris):
    return tris@m[:3,:3].T+m[:3,3]


def cuts(a, b):
    """How many triangles of the one go through one of the other, and about where (mm)."""
    lo,hi = b.min(1),b.max(1)
    near = a[((a.max(1)>lo.min(0))&(a.min(1)<hi.max(0))).all(1)]
    count,where = 0,[]
    for part in np.array_split(near,max(1,len(near)//128)):
        i,j = np.where(((part.max(1)[:,None]>=lo)&(part.min(1)[:,None]<=hi)).all(-1))
        x,y = part[i],b[j]
        cross = np.zeros(len(i),bool)
        for k in range(3):
            for m,n in [(x,y),(y,x)]:
                cross |= segment_face(m[:,k-1],m[:,k],n)
        count += int(cross.sum())
        where.append(y[cross].reshape(-1,3))
    return count,np.concatenate(where)*1000


hand = Hand()
GLOVE = hand.tri[(hand.v[hand.tri][:,:,1]<CUFF).all(1)]
HOLD,LEFT = fits('HOLD'),fits('LEFT')
PIN = {k:floats(v) for k,v in re.findall(r'"(\w+)": Vector3\((.*?)\)',block('PIN_AT'))}
TUG,PULL,TURN = (floats(block(k).split('(')[1]) for k in ('TUG','PULL','PULL_TURN'))
LIGHTER = matrix(*re.search(FRAME,block('LIGHTER_AT')).groups())


def model(name):
    return Glb(ASSETS/f'models/weapons/{name}.glb').triangles()


def right(item):
    m,curl = HOLD[item]
    return moved(np.linalg.inv(shift(hand.palm)@m),hand.mesh(curl)[GLOVE])


def left(pose, off=np.eye(4)):
    m,curl = LEFT[pose]
    return moved(off@MIRROR@m,hand.mesh(curl)[GLOVE])


def split(item):
    """The thing without its pin, and the pin with its ring turned flat, as the fingers have it."""
    tris = model(item)
    x,y,_ = PIN[item]
    ring = (tris[:,:,0]<x-1e-4).all(1)&(tris[:,:,1]>.045).all(1)&(abs(tris[:,:,2])<.002).all(1)
    pin = tris[ring]
    return tris[~ring],np.stack([pin[...,0],y-pin[...,2],pin[...,1]-y],-1)


total = 0


def say(what, a, b):
    global total
    n,where = cuts(a,b)
    total += n
    print(f'{what:58s} {n:4d}'+(f'   near {where.mean(0).round(1)} mm' if n else ''))


for item in HOLD:
    say(f'right glove / {item}',right(item),model(item))
for item in PIN:
    body,pin = split(item)
    at = shift(PIN[item])
    for pose,m in [('ring',np.eye(4)),('tug',shift(TUG)),('pull',shift(PULL)@place((0,0,0,*TURN)))]:
        off = at@m@np.linalg.inv(at)
        glove = left('l_ring_'+item,off)
        say(f'left glove at the {pose} / {item}',glove,body)
        say(f'left glove at the {pose} / its pin',glove,moved(off,pin))
        say(f'left glove at the {pose} / right glove on the {item}',glove,right(item))
say('left glove under the smoke / smoke',left('l_brace'),model('smoke'))
say('left glove under the smoke / right glove',left('l_brace'),right('smoke'))
lighter = moved(LIGHTER,model('lighter'))
say('lighter / bottle',lighter,model('molly'))
say('lighter / right glove on the bottle',lighter,right('molly'))
for pose in ('l_flint','l_lit'):
    glove = left(pose,LIGHTER)
    say(f'{pose} / lighter',glove,lighter)
    say(f'{pose} / bottle',glove,model('molly'))
    say(f'{pose} / right glove on the bottle',glove,right('molly'))
print('TOTAL',total)
sys.exit(total>0)
