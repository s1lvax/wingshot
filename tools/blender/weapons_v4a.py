"""R700 Scout, WA-200 and 1894 Ranger, drawn with the kit of weapons_v3.py: same axes, modes and folders.

Everything up to the last lines of that script (solids, atlas, bake, interchange, studio) is run here as it is, and
this file adds the three builders, their cameras and a few ways of setting a solid at an angle. See weapons_v4a.md.
"""
import sys
from pathlib import Path

HERE = Path(__file__).resolve().parent
sys.dont_write_bytecode = True
sys.path.insert(0, str(HERE))
import weapons_v4a_far                                      # (adds the three names to the stencil table)
sys.modules['weapons_v3_far'] = weapons_v4a_far             # what the kit's write_far asks for its silhouettes
kit = (HERE/'weapons_v3.py').read_text().split("\nif mode == 'render':\n")
assert len(kit) == 2, 'weapons_v3.py no longer ends in its dispatch'
exec(compile(kit[0], str(HERE/'weapons_v3.py'), 'exec'))
from mathutils import Matrix

# Lenses and panes are meshes of their own, so that no skin is painted over them
PANES = {'window': 'inspection_glass', 'eyepiece_glass': 'eyepiece_glass', 'objective_glass': 'objective_glass'}


def name_of(key):
    return {'body': 'body', **PANES}.get(key, 'part_'+key)


# --- more ways to place a solid ---
def aim(ob, at, way):
    """Swing what was drawn along +forward about `at` until it runs along `way`."""
    p = xyz(at)-ob.location
    turn = Vector((-1,0,0)).rotation_difference(xyz(way)).to_matrix().to_4x4()
    ob.data.transform(Matrix.Translation(p) @ turn @ Matrix.Translation(-p))
    return ob


def roll(ob, at, degrees, axis='X'):
    """Turn a solid about a principal axis through `at`."""
    p = xyz(at)-ob.location
    ob.data.transform(Matrix.Translation(p) @ Matrix.Rotation(math.radians(degrees),4,axis) @ Matrix.Translation(-p))
    return ob


def sweep(path, sizes, mat, n=20, up=(0,0,1), square=1., density=1.):
    """A forged arm: sections (half width, half height) carried along a path; square < 1 flattens their sides."""
    path = list(map(Vector,path))
    verts, faces = [], []
    for j,(p,(a,b)) in enumerate(zip(path,sizes)):
        d = (path[min(j+1,len(path)-1)]-path[max(j-1,0)]).normalized()
        u = d.cross(Vector(up)).normalized()
        v = u.cross(d)
        for i in range(n):
            c,s = cos(tau*i/n),sin(tau*i/n)
            verts.append(tuple(p + a*math.copysign(abs(c)**square,c)*u + b*math.copysign(abs(s)**square,s)*v))
            if j:
                q,k = (j-1)*n+i,(j-1)*n+(i+1)%n
                faces.append((q,k,k+n,q+n))
    faces.extend([list(range(n)),list(range(len(verts)-n,len(verts)))])
    return solid(verts,faces,mat,smooth=True,density=density)


def truss(nodes, web, corner=3.):
    """Triangular pockets between neighbouring nodes of a zigzag, `web` mm of metal left between them."""
    out = []
    for tri in zip(nodes,nodes[1:],nodes[2:]):
        a,b,c = map(Vector,tri)
        la,lb,lc = (b-c).length,(c-a).length,(a-b).length
        mid = (la*a+lb*b+lc*c)/(la+lb+lc)
        r = abs((b-a).cross(c-a))/(la+lb+lc)
        out.append(fillet([tuple(mid+(p-mid)*(1-web/2/r)) for p in (a,b,c)],corner))
    return out


def ring_plate(outline, x, d, mat, r=1, hole=0, at=(0,0), n=32):
    """A yoke square to the bore, with a round eye of radius `hole` at `at`."""
    eye = [[(at[0]+hole*cos(tau*i/n),at[1]+hole*sin(tau*i/n)) for i in range(n)]] if hole else []
    return plate(outline,x,d,mat,r,eye,axis=0)


def knurl(x, y, z, r, d, axis, mat='steel', n=24, tooth=.8):
    for i in range(n):
        t = tau*i/n
        c = [x,y,z]
        for k,q in zip([k for k in range(3) if k != axis],(cos(t),sin(t))):
            c[k] += r*q
        pin(*c,tooth,d,mat,axis,6,0)


def lens(name, x, z, r, way, parent=None, y=0):
    """A domed pane in its own node; `way` is +1 for one that looks forward."""
    part(name,parts[parent] if parent else (0,0,0),'Lens, a material of its own.',parent)
    dome = [(-1.6,r),(0,r),(1.1,r*.86),(2.0,r*.6),(2.5,r*.3)]
    lathe((x,y,z),dome if way>0 else [(-a,b) for a,b in dome[::-1]],'glass',0,36)
    part()


def cartridge(base, way, length, r, bottle=True):
    """A round from its rim forward: necked, or straight-walled with a blunt lead nose."""
    neck = [(length*.60,r*.97),(length*.67,r*.70),(length*.77,r*.68)] if bottle else [(length*.73,r*.955)]
    aim(lathe(base,[(0,r*.94),(.7,r*1.05),(1.6,r*1.05),(2.1,r*.86),(3,r*.86),(4,r),*neck],'brass',n=18),base,way)
    nose = [(.76,.64),(.86,.62),(.95,.34),(1,.09)] if bottle else [(.72,.90),(.82,.88),(.93,.66),(.985,.36),(1,.12)]
    aim(lathe(base,[(length*a,r*b) for a,b in nose],'copper',n=18),base,way)


# --- R700 Scout ---
def merlin():
    z = 59
    grip(70,17)
    anchors.update(trigger=(84,0,7.05),muzzle=(658,0,z),eject=(126,24,60),support=(320,0,23),
                   eye=(-79,0,120),mag=(168.19,0,21),laser=(445,-27.1,66))
    # One slab carries the lock, the magazine well and the hinge. The bolt runs over it in the open.
    slab = plate([(-24,6),(-26,38),(-18,44.4),(36,44.4),(46,42),(206,42),(214,36),(214,16),(207,1),(128,-4),
                  (121,12),(118,21),(20,21),(12,6)],0,36,'mid',2,rounding=4)
    # The well is open: right across below, a feed slot above. Its walls are the pierced plates further down.
    cut(slab,box(168.4,0,12,73.6,60,48,'black',0))
    cut(slab,box(167,0,40,70,22,16,'black',0))
    lip(slab,.7)
    plate([(-66,10),(-58,4),(-24,4),(-20,10),(-20,39),(-30,44.4),(-48.4,45),(-49,73),(-56,82),(-69,82),(-74,76),
           (-74,54),(-66,40)],0,32,'iron',2.2,[slot(-62,64,7,22)],rounding=3)
    box(-61,0,80.6,14,20,4,'trim',.8)
    pin(-42,0,25,13.5,39,'black',1,32,1.2)
    for s in SIDES:
        pin(-42,s*19.6,25,10,1.4,'trim',1,28,.4)
        screw(-42,s*20.4,25,6.4)
        screw(-61,s*16,14,3.8)
    # Receiver: a light bridge on two pierced cheeks, everything between them the bolt's own way
    plate([(52,74.2),(214,74.2),(214,82),(60,82)],0,42,'iron',1.5,rounding=2)
    # Dark floor of the action, open over the magazine
    plate([(50,40),(140,40),(140,44.4),(50,44.4)],0,33,'rubber',.8)
    ring_plate(fillet([(-21,40),(-21,74),(-15,82),(15,82),(21,74),(21,40)],3),208,14,'iron',1.2,15.6,(0,z))
    for s in SIDES:
        plate([(50,74),(60,85),(216,85),(216,16),(208,4),(196,2),(192,24),(94,24),(84,34),(62,34),(50,42)],
              s*24,6.4,'shell',1.4,[slot(123,60.5,130,23.5,corner=7)],rounding=3,density=1.6)
        # The lip round the window, proud of the cheek, and a chamfered brow over it
        plate(slot(123,60.5,137,30.5,corner=9),s*26.7,2.2,'iron',.6,[slot(123,60.5,128,21.5,corner=6.5)])
        for x,h in [(201,78),(68,78),(204,31),(203,12)]:
            screw(x,s*27.4,h,4.1)
        box(102,s*27.3,29.5,26,1,4.6,'black',.4)
        box(98,s*27.8,29.5,14,1,2.4,'amber',.25,density=2)
        plate([(126,22),(189,22),(186,3),(128,-3)],s*21.8,4.4,'iron',1.1,
              [fillet([(134,2),(152,4),(143,16)],2.5),fillet([(150,16),(168,16),(159,5)],2.5),
               fillet([(165,6),(181,7.5),(174,16)],2.5)],rounding=2.5)
        plate([(126,-1.5),(188,5.5),(188,2.5),(127,-4.5)],s*24.2,2,'trim',.5)
    # Right wall of the open tang, and on the left the track the handle runs along, with its locking horn
    plate([(-46,30),(52,30),(52,66),(38,66),(20,54),(-40,52),(-46,46)],20.5,6,'mid',1.3,
          [slot(-12,42,46,8,.3)],rounding=3)
    for x in (-36,28):
        screw(x,23.4,38,3.6)
    plate([(-46,32),(56,32),(56,44.5),(36,44.5),(33.5,52),(29.5,55.5),(24,54),(21,44.5),(-46,44.5)],
          -20.8,6.6,'iron',1.,[slot(-13,38,52,5)],rounding=2.2)
    box(-12,-23,46,62,3.2,2.4,'steel',.6)
    for i in range(8):
        box(-39+i*7,-24.3,41.5 if i%3 else 40.6,1.4,.8,3.2 if i%3 else 5,'amber' if i==0 else 'steel',.15,1)
    for x in (-40,14):
        screw(x,-24.2,35.5,2.9)
    safety(38,30,24)
    # Bolt. Three lugs on the nose, straight flutes, a shroud with its cocking ring
    part('bolt',(43,0,z),'Lift 58 degrees about -Z, then draw +Z 70 mm along the open track.')
    body = lathe((0,0,z),[(36,10.4),(170,10.4),(171.5,8.6),(177,8.6)],'honed',n=48)
    for i in range(6):
        cut(body,roll(pin(108,0,z+11.6,2.9,96,'iron',0,14,2.2),(0,0,z),30+60*i))
    lip(body,.3)
    for i in range(3):
        lug = plate([(-4.6,z+6),(4.6,z+6),(5.6,z+13.4),(-5.6,z+13.4)],181.5,10,'steel',.9,axis=0)
        roll(lug,(0,0,z),90+120*i)
    lathe((0,0,z),[(176,9.6),(187,9.6),(188,8.6)],'steel',n=36,bore=5)
    pin(184,8.4,z+1,2.4,9,'tin',0,10,.5)
    lathe((0,0,z),[(25,8),(27,10.6),(30,12.4),(47,12.4),(49,11)],'iron',n=36)
    for x in (32,35,38):
        pin(x,0,z,12.8,1.4,'black',0,36,.2)
    pin(25.4,0,z,6.2,2.6,'amber',0,24,.4,density=2)
    pin(24.4,0,z,4.2,3,'steel',0,20,.5)
    pin(44.5,0,z,13.6,9,'steel',0,36,1)
    # The crank and its knob: the hand's holds are laid on this very line
    way = Vector((-.3616,-.5654,-.7413))
    knob = Vector((19.4,-59.1,31.6))
    sweep([(45,-9,z),(44,-18,z+.6),(41,-28,z+.4),(36.5,-37,z-1.4),(32.5,-42.5,z-5.4),tuple(knob-20*way)],
          [(8,6.6),(7.4,6),(6.4,5.4),(5.8,5.2),(5.6,5.4),(5.6,5.6)],'steel',20,square=.72)
    knurled = lathe(tuple(knob),[(-22,5),(-20,6.4),(-15,6.6),(-9,9.8),(-6,11.2),(20,11.2),(23,9.6)],'iron',n=40)
    for i in range(8):
        cut(knurled,roll(pin(knob.x+7,knob.y,knob.z+12.6,2.7,23,'black',0,10,2),tuple(knob),45*i))
    aim(knurled,tuple(knob),way)
    lip(knurled,.35)
    for a,r,d,mat in ((-7.2,11.5,1.6,'trim'),(21.4,10.6,3.4,'trim'),(24.4,8.2,3,'black'),(25.8,3.4,1.4,'steel')):
        aim(pin(knob.x+a,knob.y,knob.z,r,d,mat,0,28,.4),tuple(knob),way)
    part()
    # Short magazine, cut right through: the brass shows without a pane
    part('mag',(166,0,5),'Withdraw down -Y, reseat +Y.')
    def rake(poly):
        return [(168+u-.03*v,v) for u,v in poly]
    plate(rake(rect(0,11,65,19)),0,36,'black',1.2)
    # Feed lips and the round they hold up, under the bolt
    for s in SIDES:
        plate(rake([(-29,18),(31,18),(31,32),(20,38.6),(-24,38.6),(-29,34)]),s*8.6,2.4,'iron',.6,rounding=2)
    cartridge((140,0,37.6),(1,0,0),58,6)
    plate(rake(rect(0,-31,73,7)),0,38.6,'iron',1.8)
    plate(rake(rect(0,-36.6,69,4.6)),0,36,'black',1.4)
    for s in SIDES:
        plate(rake(rect(s*30.5,-10,7,40)),0,36,'iron',1.3)
        plate(rake([(-34,10),(34,10),(34,-31),(-34,-31)]),s*17.6,3.2,'mid',.8,
              [slot(148+i*17.2,-11,8.4,29,-.28) for i in range(3)])
        for i in range(4):
            box(197.6,s*19.5,-21+i*6,3.4,.9,2,'amber' if i<3 else 'black',.15,1)
        for u in (-31,31):
            screw(168+u+.9,s*19.4,-31,2.7)
        plate(rake([(-34.5,-24.6),(34.5,-24.6),(34.5,-26.6),(-34.5,-26.6)]),s*19.2,1.2,'trim',.3)
    for i in range(3):
        for s in SIDES:
            cartridge((139.5+(.6 if s>0 else 0),s*6.4,2-i*12.2-(0 if s>0 else 6)),(1,0,0),57,6)
    part()
    scout_scope(120)
    dovetail(54,492,81.5,step=10)
    # Fore-end: two trussed cheeks round a barrel that touches neither
    zig = [(218,24),(222,86),(268,16),(312,86),(356,16),(396,86),(436,25),(464,86),(496,50)]
    for s in SIDES:
        plate([(212,82),(478,82),(508,75),(514,62),(486,38),(394,15),(212,15)],s*23.6,7,'carbon',1.7,
              truss([(x,min(max(h,22),77)) for x,h in zig],8.5,3.4),rounding=4)
        plate([(226,82.6),(436,82.6),(430,77),(232,77)],s*26.4,2.4,'shell',.7,density=1.4)
        box(258,s*27.8,79.8,38,.8,2.2,'amber',.2,density=2)
        ticks(410,s*27.6,79.8,4,3.4,3.4,'trim')
        for x,h in [(222,30),(222,70),(500,66),(478,42),(392,22)]:
            screw(x,s*27.2,h,3.5)
    plate([(212,14.8),(392,14.8),(398,22),(212,22)],0,44,'black',1.6,[],rounding=2)
    for i in range(5):
        plate(slot(236+i*34,0,24,9),15.2,1.4,'iron',.3,[slot(236+i*34,0,19,4.6)],axis=2)
    plate([(398,20),(479,39.3),(479,46),(398,27)],0,42,'black',1.2)
    box(350,0,80,280,42,5,'iron',1)
    ring_plate(fillet([(-24,44),(-24,74),(-17,83),(17,83),(24,74),(24,44),(15,37),(-15,37)],4),507,9,'iron',1.3,17.4,(0,z))
    # Hand stop ahead of the palm
    plate([(398,19),(430,27),(424,8),(414,2),(405,4)],0,24,'rubber',2.4,rounding=4)
    screw(414,12.4,14,3.4)
    screw(414,-12.4,14,3.4)
    part('barrel',(214,0,z),'Recoil along +Z 0-10 mm; tube, vented sleeve and brake together.')
    tube = lathe((0,0,z),[(200,14.6),(236,14.6),(252,12.4),(500,11.2),(592,10.6)],'steel',n=48,bore=5)
    for i in range(8):
        cut(tube,roll(pin(376,0,z+13.4,3.5,226,'iron',0,12,2.8),(0,0,z),45*i))
    lip(tube,.3)
    pin(234,0,z,15.4,6,'tin',0,36,.8,8)
    sleeve = lathe((0,0,z),[(494,14),(497,15.8),(580,15.8),(583,14.4)],'mid',n=40,bore=12.6)
    for i in range(3):
        for k in range(5):
            tool = plate([(a+(b-z)*.34,b) for a,b in fillet(rect(521+k*13.4,z,7.4,11.6),3.2,2)],0,50,'black',0)
            cut(sleeve,roll(tool,(0,0,z),30+60*i))
    lip(sleeve,.45)
    sleeve.modifiers['Port radius'].segments = 1
    pin(588,0,z,14.6,8,'trim',0,6,.8,8)
    crown = lathe((0,0,z),[(593,13.4),(596,15.8),(652,15.8),(658,13.6)],'tin',n=8,bore=6.4,phase=pi/8)
    for k in range(3):
        x = 606+k*14.4
        cut(crown,plate(fillet([(x-3,z+10),(x+4.5,z+10),(x+.5,z),(x+4.5,z-10),(x-3,z-10),(x-7,z)],1.4,2),0,44,'black',0))
        cut(crown,plate(slot(x+1,0,4.6,11),z+14,14,'black',0,axis=2))
    for i in range(2):
        cut(crown,roll(box(657,0,z,8,44,4.2,'black',0),(0,0,z),45+90*i))
    lip(crown,.7)
    lathe((0,0,z),[(596,10.6),(650,10.6)],'iron',n=24,bore=5)
    part()
    # Stock: a carbon spar over two tie rods, and nothing else behind the hinge
    pad(-290,-70,78,34)
    plate([(-262,-66),(-238,-66),(-231,-56),(-233,-40),(-246,-14),(-246,36),(-233,54),(-233,79),(-262,79)],
          0,27,'mid',2.2,[slot(-254.5,12,7,46),slot(-248,-54,16,8),slot(-247,66,17,10)],rounding=4)
    pin(-150,0,66,12.6,186,'carbon',0,36,1.2)
    for x in (-74,-229):
        pin(x,0,66,14.4,9,'iron',0,32,1)
        pin(x,0,66,14.9,2.2,'trim',0,32,.4)
    for s in SIDES:
        cable([(-56,s*9.5,18),(-242,s*9.5,-50)],4.3,'steel',16)
        for t in (.07,.5,.93):
            p = Vector((-56,s*9.5,18)).lerp(Vector((-242,s*9.5,-50)),t)
            aim(pin(*p,6.6,13 if t!=.5 else 9,'iron' if t!=.5 else 'tin',0,20,.9),tuple(p),(186,0,68))
        for x,h in [(-240,-60),(-240,73)]:
            screw(x,s*13.4,h,3.6)
    aim(box(-149,0,-16,6,26,6,'iron',1),(-149,0,-16),(186,0,68))
    for x in (-128,-196):
        pin(x,0,80,4.4,20,'steel',2,18,.4)
        pin(x,0,80.5,8,5,'iron',2,20,.8)
    plate([(-226,84),(-226,93),(-214,98.5),(-112,98.5),(-96,91),(-96,84)],0,35,'carbon',3.4,rounding=5)
    for s in SIDES:
        plate([(-218,88),(-108,88),(-104,85),(-218,85)],s*17.4,1.4,'trim',.4)
        ticks(-202,s*17.8,92.4,4,3.4,3.6,'steel')


def scout_scope(a):
    # A slim tube in two split rings on a pierced cantilever, wheel on the left
    plate([(74,88),(208,88),(208,93),(194,104),(86,104),(74,94)],0,27,'mid',1.6,
          truss([(88,90),(104,104),(120,90),(136,104),(152,90),(168,104),(184,90)],4,1.4),rounding=2.5)
    for x in (92,184):
        ring_plate(fillet([(-15,a-19),(-19,a-14),(-19,a+7),(-11,a+17),(11,a+17),(19,a+7),(19,a-14),(15,a-19)],2),
                   x,13,'iron',1.1,13.8,(0,a))
        for s in SIDES:
            box(x,s*19.4,a,11,3.4,3,'black',.4)
            for h in (-7,6):
                screw(x,s*19.6,a+h,3)
    lathe((0,0,a),[(56,13.8),(200,13.8)],'black',n=40)
    lathe((0,0,a),[(22,19.6),(27,19.6),(28,20.7),(46,20.7),(47,19.4),(55,19.4),(68,13.9)],'black',n=44)
    lathe((0,0,a),[(13,18.4),(14.6,20.4),(23,20.4)],'rubber',n=44,bore=16.6)
    lens('eyepiece_glass',19.5,a,16.7,-1)
    knurl(37,0,a,20.7,16,0,'steel',28,.9)
    pin(50,0,a,20,2,'trim',0,40,.4)
    lathe((0,0,a),[(192,13.9),(209,20.8),(215,22.2),(232,22.2)],'black',n=44)
    lathe((0,0,a),[(231,22.4),(246,22.4),(248,21.4)],'iron',n=44,bore=19.4)
    pin(228,0,a,22.8,3,'trim',0,44,.5)
    lens('objective_glass',236,a,19.5,1)
    plate([(112,a-13),(110,a+8),(120,a+18),(156,a+18),(167,a+8),(165,a-13)],0,33,'shell',2.6,rounding=4)
    for s in SIDES:
        plate([(118,a-9),(117,a+6),(123,a+12),(153,a+12),(160,a+5),(159,a-9)],s*16.4,1.8,'black',.5,rounding=3)
    pin(138,0,a+21,12.4,7,'iron',2,36,1)
    pin(138,0,a+26,11,6,'black',2,36,.9)
    knurl(138,0,a+22,12.5,4.6,2,'steel',24,.75)
    box(138,0,a+29.2,1.8,13,.9,'amber',.2,1)
    # Parallax wheel, spoked, big enough for a glove
    wheel = [(138+19.5*cos(tau*i/48),a+19.5*sin(tau*i/48)) for i in range(48)]
    spokes = [fillet([(138+r*cos(t+tau*k/5),a+r*sin(t+tau*k/5)) for r,t in ((8,-.36),(15,-.46),(15.6,0),(15,.46),(8,.36))],1.6,2)
              for k in range(5)]
    plate(wheel,-26,6.4,'black',1.,spokes)
    knurl(138,-26,a,19.6,5.6,1,'steel',36,.8)
    pin(138,-22,a,7.4,14,'iron',1,28,.8)
    pin(138,-29.6,a,7.6,1.6,'trim',1,28,.4)
    screw(138,-30.2,a,4.2)
    box(138,-29.3,a+17.2,1.8,1,3.6,'amber',.2,1)
    pin(138,21,a,11,10,'iron',1,32,1)
    knurl(138,22,a,11,5,1,'steel',22,.7)
    screw(138,26,a,4.4)


def wrap(a, b, sa, sb, turns, lean=4.5, fray=1.):
    """Cloth wound round a straight arm: overlapping turns, no two leaning or fraying alike."""
    a,b = Vector(a),Vector(b)
    length = (b-a).length
    d = (b-a)/length
    u = Vector((0,1,0))
    v = d.cross(u)
    pitch = (length-14)/turns
    rows = [(-2,-.8),(-.8,1.4),(0,2.3),(.9,2.45),(2.2,1.95),(pitch*.6,2.05),(pitch*.72,1.4),(pitch*.85,1.85),
            (pitch*1.5,1.3),(pitch*1.8,-.6)]
    n = 36
    # The turn beneath, so that nothing shows through where two of them part
    sweep([tuple(a+d*4),tuple(b-d*4)],[(sa[0]+.9,sa[1]+.9),(sb[0]+.9,sb[1]+.9)],'tape',n,square=.68)
    for k in range(turns):
        verts, faces = [], []
        for j,(along,thick) in enumerate(rows):
            for i in range(n):
                t = tau*i/n
                s = 5+k*pitch+along+lean*cos(t+k*.9)+fray*(1.7*sin(2*t+.7*k)+.4*cos(6*t-k))
                e = thick+.17*sin(9*t+k+j*.8)+.1*cos(13*t+j)
                c,q = cos(t),sin(t)
                w,h = (sa[m]+(sb[m]-sa[m])*s/length+e for m in (0,1))
                verts.append(tuple(a+s*d+w*math.copysign(abs(c)**.68,c)*u+h*math.copysign(abs(q)**.68,q)*v))
                if j:
                    p,r = (j-1)*n+i,(j-1)*n+(i+1)%n
                    faces.append((p,r,r+n,p+n))
        faces.extend([list(range(n)),list(range(len(verts)-n,len(verts)))])
        solid(verts,faces,'tape',smooth=True,density=1.2)


# --- WA-200 ---
def kestrel():
    z = 61
    grip(60,19)
    anchors.update(trigger=(74,0,9.05),muzzle=(501,0,z),eject=(-167,28,66),support=(211,0,26),
                   eye=(-147,0,137),mag=(-176.32,0,11),laser=(330,-28.6,28))
    # Two beams from the lock to one yoke. The barrel hangs between them, and the gas block runs on it.
    plate([(-94,79),(-94,88),(396,88),(406,81),(406,79)],0,30,'mid',1.6,
          [slot(150+i*52,83.4,38,3.6) for i in range(5)])
    plate([(112,31),(404,31),(404,21),(394,17),(118,17),(112,22)],0,38,'mid',1.8,
          [slot(158+i*48,24.4,34,5.4) for i in range(5)],rounding=2)
    for x,d in ((397,17),(119,16)):
        ring_plate(fillet([(-26,30),(-26,76),(-17,90),(17,90),(26,76),(26,30),(18,15),(-18,15)],5),x,d,'iron',1.5,
                   14 if x>300 else 21,(0,z))
    for s in SIDES:
        for h in (24,84):
            screw(397,s*(20 if h<50 else 21),h,4.6)
        pin(397,s*24.6,53,5.2,5,'trim',1,20,.6)
    dovetail(166,388,86.6,step=10)
    dovetail(268,384,18,True,step=10)
    # Fluted barrel, a cup at the lock that swallows the return spring
    tube = lathe((0,0,z),[(108,13.4),(250,13.4),(262,12),(432,11.4)],'steel',n=48,bore=5)
    for i in range(8):
        cut(tube,roll(pin(388,0,z+14.2,3.6,92,'iron',0,12,3),(0,0,z),22.5+45*i))
    lip(tube,.3)
    lathe((0,0,z),[(108,19.8),(146,19.8),(150,18.8)],'black',n=40,bore=17.4)
    pin(143,0,z,20.3,3,'trim',0,40,.6,17.6)
    cage = lathe((0,0,z),[(426,12.4),(434,17),(490,17.6),(497,17),(501,15)],'tin',n=48,bore=9)
    for i in range(3):
        cut(cage,roll(plate(slot(464,z,43,7.4,0,3.2),0,50,'black',0),(0,0,z),30+60*i))
    lip(cage,.6)
    lathe((0,0,z),[(428,8.4),(498,8.4)],'iron',n=24,bore=5)
    pin(436,0,z,17.8,3,'trim',0,48,.5,12)
    pin(420,0,z,14.4,9,'iron',0,6,1,9)
    # Gas block. Named barrel, like every part that a shot throws back: the view then never eases it in.
    part('barrel',(300,0,z),'Gas block, spring and rods: recoil along +Z 0-22 mm on the fixed barrel.')
    outline = fillet([(-26,46),(-26,66),(-17,77.6),(17,77.6),(26,66),(26,46),(19,35),(-19,35)],3)
    for x,d,mat in ((282,20,'tin'),(326,20,'tin')):
        ring_plate(outline,x,d,mat,1.5,13.4,(0,z))
    ring_plate(fillet([(-23,47),(-23,64),(-15,75),(15,75),(23,64),(23,47),(17,37),(-17,37)],3),304,28,'iron',1.2,13.4,(0,z))
    for s in SIDES:
        plate([(274,61),(334,61),(334,52),(326,46),(282,46),(274,52)],s*25.6,3,'shell',.9,
              [slot(304,54,34,5.4)],rounding=2)
        box(304,s*25.4,54,30,1.6,3,'amber',.3,density=2)
        for x in (279,329):
            screw(x,s*26.6,65.4,3.4)
        for i in range(4):
            box(294+i*6.4,s*22.6,68.4,3,2.6,4.2,'black',.3,1)
        lathe((0,s*15.3,40.7),[(146,3.6),(150,4.6),(268,4.6),(272,6.4),(278,6.4)],'steel',n=20)
        for x in (264,270):
            pin(x,s*15.3,40.7,6.2,2.4,'iron',0,20,.4)
        lathe((0,s*15.3,40.7),[(334,6.2),(346,6.2),(348,5.2)],'copper',n=20)
    turns = 11
    cable([(136+136*t,15.2*cos(t*tau*turns),z+15.2*sin(t*tau*turns)) for t in (k/(turns*15) for k in range(turns*15+1))],
          1.9,'honed',7,ref=(1,0,0))
    part()
    for s in SIDES:
        lathe((0,s*15.3,40.7),[(120,8),(150,8),(152,7)],'iron',n=22,bore=5.2)
    # Fore-end: shallow cheeks under the open works
    for s in SIDES:
        plate([(126,16.8),(126,47),(236,47),(248,40),(372,40),(386,31),(386,22),(378,16.8)],s*25,6.4,'shell',1.6,
              [slot(154+i*30,33.6,21,8.6,.4) for i in range(3)]+[slot(262+i*27,29.4,18,7.4,.4) for i in range(4)],
              rounding=3,density=1.5)
        plate([(130,20.6),(378,20.6),(374,18),(130,18)],s*28,1.6,'trim',.4)
        for x,h in [(133,41),(240,41),(376,31)]:
            screw(x,s*28.4,h,3.5)
    # Lock: cheeks with the charging handle's slot cut in the left one
    plate([(-98,20),(-98,79),(112,79),(112,27),(20,27),(8,18),(-20,10),(-44,14)],0,34,'black',1.5,rounding=2)
    for s in SIDES:
        slit = [slot(36,70.6,142,14.6,corner=7)] if s<0 else []
        plate([(114,89),(114,25),(104,21),(96,29),(24,29),(10,18),(-12,9),(-42,12),(-98,26),(-98,89)],
              s*25.4,7.2,'shell',1.7,slit,rounding=3,density=1.6)
        if s>0:
            plate(slot(36,70.6,142,14.6,corner=7),29.2,1.4,'black',.4)
            for i in range(7):
                box(-22+i*19,30,70.6,9,1,4,'iron',.3,1)
            box(96,30.1,70.6,6,1,4,'amber',.3,density=2)
        for x,h in [(104,82),(-88,82),(104,33),(-88,33),(-30,22)]:
            screw(x,s*28.8,h,4.3)
        box(62,s*28.8,40,46,1,5.4,'black',.45)
        box(70,s*29.4,40,26,1,3,'amber',.3,density=2)
    safety(9,37,29)
    # Hand guard: one blade from the fore-end to the heel of the grip
    plate([(152,18),(132,18),(108,-20),(34,-62),(6,-70),(4,-97),(20,-99),(34,-90),(116,-42),(126,-32)],0,15,'carbon',2.4,
          [fillet([(126,4),(118,-16),(124,-20),(135,2)],2.2),slot(74,-52,46,6.6,0) and
           fillet([(100,-32),(50,-60.5),(54,-67),(105,-38)],2.4)],rounding=5)
    for s in SIDES:
        screw(140,s*7.6,12,3.6)
        screw(14,s*7.6,-84,3.6)
    # Rear housing: a pierced frame with the carrier's window through it
    ribs = [slot(-163,66,104,25,corner=6),fillet([(-236,4),(-302,-22),(-302,24),(-262,34),(-236,34)],6),
            fillet([(-240,50),(-302,40),(-302,78),(-240,84)],6)]
    plate([(-94,88),(-128,101),(-264,101),(-300,93),(-318,84),(-318,-38),(-302,-38),(-254,-9),(-226,-7),
           (-124,-7),(-104,8),(-94,14)],0,36,'mid',2.4,ribs,rounding=5)
    for s in SIDES:
        plate([(-100,86),(-126,96),(-226,96),(-232,88),(-232,-4),(-128,-4),(-108,10),(-100,14)],s*21.8,7,'shell',1.7,
              [slot(-163,66,112,30,corner=9)]+[slot(-128-i*24,20,15,17,.42) for i in range(4)],rounding=3,density=1.5)
        plate(slot(-163,66,113,31,corner=9),s*24.8,2,'iron',.6,[slot(-163,66,104,22.6,corner=6.5)])
        plate([(-122,-2),(-229,-2),(-229,-8),(-124,-8)],s*22,6.6,'iron',1.2)
        plate([(-126,3.4),(-228,3.4),(-228,.8),(-126,.8)],s*25.2,1.4,'trim',.4)
        for x,h in [(-110,84),(-224,88),(-224,8),(-112,22)]:
            screw(x,s*25.2,h,4.2)
        for x,h in [(-310,76),(-310,-26)]:
            screw(x,s*18,h,4.6)
        ticks(-216,s*25.4,38,5,4,4.4)
    plate([(-272,92),(-272,101),(-258,107),(-142,107),(-114,98),(-104,90)],0,42,'carbon',3.2,rounding=5)
    for i in range(5):
        box(-172-i*14,0,106.4,8,30,2.4,'rubber',.9)
    pad(-348,-42,88,42)
    # Bolt: the carrier in its window, an operating bar outside, the handle at the end of it
    part('bolt',(-9,0,70),'Charging handle, bar and carrier: slide +Z 60 mm.')
    lathe((0,0,66),[(-217,9),(-214,11.4),(-122,11.4),(-118,9.6),(-109,9.6)],'honed',n=40)
    for x in (-205,-199,-134):
        pin(x,0,66,11.8,2.2,'iron',0,40,.4)
    for i in range(5):
        cable([(-190+t*48,11*cos(tau*i/5+t*1.1),66+11*sin(tau*i/5+t*1.1)) for t in (0,.25,.5,.75,1)],1.1,'iron',6,ref=(1,0,0))
    pin(-112,6,69,2.2,8,'tin',0,10,.5)
    box(-36,-30.7,70.6,164,3.4,8.4,'steel',.9)
    for i in range(6):
        box(-104+i*9,-32.6,70.6,4.4,1,5.4,'iron',.25,1)
    box(-104,-24,70.6,14,14,7,'iron',1)
    pin(46,-28,70.6,6.6,14,'iron',1,24,.8)
    handle = plate([(98,-31),(97,-42),(88,-56),(80,-59),(56,-59),(48,-54),(40,-42),(38,-31)],69,22,'iron',3,
                   [fillet([(85,-38),(79,-50),(61,-50),(55,-38)],4)],axis=2,rounding=5)
    for i in range(5):
        aim(box(92.4-i*2.9,-49.4-i*2.1 if i<4 else -58,69,1.6,3.4,18,'steel',.4,1),(92.4-i*2.9,-49.4-i*2.1,69),(.8,-.6,0))
    for h in (58.4,79.6):
        plate([(94,-34),(86,-54),(80,-56.4),(57,-56.4),(50,-52),(43,-34)],h,1.6,'trim',.4,
              [fillet([(87,-36.4),(80.4,-52),(60,-52),(53,-36.4)],4)],axis=2,rounding=4)
    part()
    # Magazine: ten rounds behind smoked panes
    part('mag',(-168,0,-5),'Withdraw down -Y along the well, reseat +Y.')
    def rake(poly):
        return [(-166.4+u+.172*v,v) for u,v in poly]
    plate(rake(rect(0,3,69,15)),0,37,'black',1.2)
    plate(rake(rect(0,-80,84,9)),0,39,'iron',1.8)
    plate(rake(rect(0,-86,79,5)),0,37,'black',1.6)
    plate(rake(rect(0,-67,66,19)),0,30,'black',1.2)
    for s in SIDES:
        plate(rake([(s*37,-3),(s*31,-3),(s*32,-78),(s*39,-78)]),0,36,'iron',1.3)
        y = 18*s
        plate(rake([(-36.5,8),(36.5,8),(39,-78),(-39,-78)]),y,3,'iron',.8,
              [rake(h) for h in (fillet([(-28,-5),(-4,-5),(-4.4,-58),(-29.4,-58)],4),
                                 fillet([(3,-5),(28,-5),(29.4,-58),(2.6,-58)],4),slot(0,-68,44,4.4))],rounding=2)
        part('window',(-168,0,-5),'Smoked inspection pane, follows the magazine.','mag')
        plate(rake([(-31,-2),(31,-2),(32.4,-61),(-32.4,-61)]),s*15.9,.9,'window',.2)
        part('mag')
        plate(rake([(-39.5,-73.6),(39.5,-73.6),(39.5,-75.6),(-39.5,-75.6)]),s*19.4,1,'trim',.3)
        for i in range(5):
            a,b = rake([(-33.2,-8-i*11)])[0]
            box(a,s*19.6,b,2.6,.8,4.6,'amber' if i<4 else 'black',.15,1)
        for u in (-34,34):
            a,b = rake([(u,-80)])[0]
            screw(a,s*19.8,b,3)
        for i in range(5):
            a,b = rake([(-30,-4-i*12.2-(0 if s>0 else 3))])[0]
            cartridge((a,s*6.9,b),(1,0,0),59,6.1)
    part()
    bridge_scope(137)


def bridge_scope(a):
    # One bridge milled hollow, the glass in a flat-topped shroud: nothing above the sight line but its own index
    plate([(-72,90),(154,90),(150,98),(126,103),(112,117),(-26,117),(-42,103),(-66,98)],0,25,'mid',1.8,
          [fillet([(-30,97),(-18,112),(20,112),(8,97)],3),fillet([(18,97),(30,112),(62,112),(50,97)],3),
           fillet([(60,97),(72,112),(106,112),(116,97)],3)],rounding=4)
    for s in SIDES:
        plate([(-68,89),(150,89),(146,95.6),(-62,95.6)],s*15.4,6,'iron',1.1,rounding=2)
        for x in (-46,40,128):
            screw(x,s*18.4,92.4,3.8,'trim')
    lathe((0,0,a),[(-66,19.4),(-62,20.4),(-46,20.4),(-42,18.4),(116,18.4),(132,23.4),(140,24.6),(160,24.6)],'black',n=44)
    lathe((0,0,a),[(-84,20.4),(-82,22.4),(-67,22.4),(-65,20.8)],'rubber',n=44,bore=17.8)
    lens('eyepiece_glass',-77,a,18,-1)
    knurl(-54,0,a,20.6,13,0,'steel',30,.9)
    lathe((0,0,a),[(158,25),(175,25),(177,23.8)],'iron',n=44,bore=21.6)
    pin(156,0,a,25.4,3,'trim',0,44,.5)
    lens('objective_glass',165,a,21.8,1)
    plate([(-40,a-9),(-40,a+17),(-28,a+25),(92,a+25),(112,a+30),(172,a+30),(180,a+24),(172,a+15),(136,a+7),(118,a-9),
           (104,a-15),(-26,a-15)],0,42,'shell',3,rounding=5)
    for s in SIDES:
        plate([(-30,a-6),(-30,a+13),(-20,a+18),(20,a+18),(30,a+10),(30,a-6),(22,a-11),(-22,a-11)],s*21,2,'black',.6,rounding=3)
        plate([(44,a+17),(108,a+17),(100,a+3),(52,a+3)],s*21,1.8,'black',.5,rounding=2.5)
        for i in range(4):
            plate(slot(62+i*11,a+10,5,10,.5),s*21.8,1.2,'iron',.3)
        box(140,s*21.2,a+23.4,44,1.4,2.6,'amber',.3,density=2)
        for x,h in [(-34,a-10),(110,a-4),(114,a+22)]:
            screw(x,s*21,h,3.4)
    # Readout on the near side, elevation drum on the far one
    box(0,-22.4,a+4,42,1.4,16,'iron',.6)
    box(0,-23,a+4,37,1.2,12,'black',.5)
    for i in range(6):
        h = (3,5,8,6.4,4,2.4)[i]
        box(-13+i*3.6,-23.7,a-.6+h/2,2,.7,h,'cyan',.15,1)
    box(12,-23.7,a+7.4,9,.7,2,'cyan',.15,1)
    box(12,-23.7,a+3.4,9,.7,2,'cyan',.15,1)
    pin(0,25,a+3,12.4,9,'iron',1,32,1)
    knurl(0,25,a+3,12.4,5,1,'steel',24,.75)
    pin(0,30,a+3,9.4,2,'black',1,28,.5)
    screw(0,30.6,a+3,4.4)
    # Range finder in a barrel of its own under the bell
    for s in SIDES[:1]:
        pin(116,s*21,a-15,8.6,58,'black',0,28,1)
        pin(143,s*21,a-15,9,5,'trim',0,28,.6,6.6)
        lens('objective_glass',143.4,a-15,6.7,1,y=s*21)
        ring_plate(fillet([(s*21-10,a-24),(s*21-10,a-8),(s*21+12,a-8),(s*21+12,a-24)],3),104,8,'iron',.9)
    box(66,0,a+26,40,3,2.4,'iron',.6)
    box(150,0,a+30.6,12,2.4,1.6,'amber',.3,1)


# --- 1894 Ranger ---
def acor():
    z = 21.2
    anchors.update(grip=(0,0,-33),trigger=(70.32,0,-44.12),muzzle=(646,0,21.21),eject=(153.7,20.79,21.95),
                   support=(334.14,0,-6.27),eye=(-54.95,0,72.44),mag=(159.64,20.05,.41),laser=(402,-21.2,25),
                   floorplate=(184,0,-23))
    # Receiver: top strap, front ring and belly, and two pierced cheeks. The works in between are all there.
    plate([(60,28),(202,28),(202,37),(72,37)],0,32,'iron',1.2,rounding=1.5)
    ring_plate(fillet([(-19,-22),(-19,30),(-12,38),(12,38),(19,30),(19,-22)],3),199,11,'iron',1.2)
    plate([(150,-25),(202,-22),(202,-12),(146,-12)],0,30,'iron',1.2)
    plate([(52,-6),(76,-6),(84,-14),(84,-25),(70,-25),(52,-18)],0,28,'iron',1.4,rounding=2)
    windows = {1: [slot(149,22,88,13.6,corner=6),slot(159,.4,49,18,corner=8.4)],
               -1: [slot(147,22,92,13.6,corner=6),fillet([(132,10),(188,10),(188,-7),(140,-7)],4)]}
    for s in SIDES:
        plate([(203,36),(75,36),(61,25),(53,8),(55,-10),(70,-25),(152,-26),(203,-23)],s*16.4,6.2,'shell',1.5,
              [*windows[s],fillet([(72,10),(88,10),(78,-10),(68,-8)],3),fillet([(96,10),(122,10),(110,-9),(87,-9)],3)],
              rounding=3,density=1.7)
        plate([(100,34),(200,34),(200,31.4),(100,31.4)],s*19.2,1.4,'trim',.4)
        for x,h in [(196,29),(82,29),(64,14),(196,-18),(76,-19)]:
            screw(x,s*19.4,h,3.6)
    plate(slot(149,22,94,19.4,corner=8.6),19.2,1.8,'iron',.5,[slot(149,22,86,11.8,corner=5.4)])
    plate(slot(159,.4,55,24,corner=11),19.2,1.8,'iron',.5,[slot(159,.4,47.4,16.6,corner=7.8)])
    plate(slot(147,22,98,19.4,corner=8.6),-19.2,1.8,'iron',.5,[slot(147,22,90,11.8,corner=5.4)])
    # Rails: a fine one along the top, short ones under and beside the nose
    dovetail(76,438,36.4,w=17,step=8)
    # Barrel, tube and the works that show between the fore-end's ribs
    lathe((0,0,z),[(196,12.4),(604,11.8)],'steel',n=8,bore=5,phase=pi/8)
    pin(385,0,-1.6,9.3,356,'tin',0,32,.8)
    lathe((0,0,-1.6),[(556,9.6),(570,9.6),(573,8.4)],'iron',n=28)
    knurl(564,0,-1.6,9.6,9,0,'steel',20,.7)
    ring_plate(fillet([(-13.6,-6),(-13.6,26),(-8,35),(8,35),(13.6,26),(13.6,-6),(7,-13),(-7,-13)],4),545,14,'tin',1.3)
    for s in SIDES:
        screw(545,s*14,9.6,3.8)
    for s in SIDES:
        plate([(205,33),(428,33),(442,24),(442,-12),(430,-23),(205,-23)],s*18,6.4,'carbon',1.6,
              [slot(232+i*41,-1,32,9.6) for i in range(5)]+[slot(232+i*41,20.6,32,9.6) for i in range(5)],rounding=3)
        plate([(210,12.4),(436,12.4),(436,7.4),(210,7.4)],s*21.2,1.6,'shell',.5,density=1.4)
        for x in (214,434):
            screw(x,s*21.4,9.9,3.4)
        for x,h in [(214,27),(214,-17),(424,-17),(424,27)]:
            screw(x,s*21.2,h,3)
        box(258,s*22.1,9.9,30,.8,2.2,'amber',.2,density=2)
    plate([(206,-23),(430,-23),(436,-16),(206,-16)],0,33,'black',1.4)
    box(318,0,33.6,224,34,5,'iron',1)
    ring_plate(fillet([(-21,-14),(-21,25),(-13,35),(13,35),(21,25),(21,-14),(13,-23),(-13,-23)],4),441,8,'iron',1.2)
    dovetail(382,430,-21.6,True,w=17,step=8)
    # Muzzle and a bead on a ramp
    crown = lathe((0,0,z),[(598,12.4),(602,14.2),(640,14.2),(646,12.2)],'tin',n=8,bore=6,phase=pi/8)
    for i in range(3):
        x = 611+i*11.4
        cut(crown,plate(fillet([(x-2,z+8.6),(x+3,z+8.6),(x+.4,z-8.6),(x-4.6,z-8.6)],1.4,2),0,40,'black',0))
        cut(crown,plate(slot(x,0,3.8,9),z+12,12,'black',0,axis=2))
    lip(crown,.6)
    pin(598,0,z,13.4,6,'iron',0,8,.8,9,phase=pi/8)
    plate([(560,32),(592,32),(588,36),(582,49),(574,49),(566,38)],0,6,'iron',1,[slot(577,41,4.6,7)],rounding=1.5)
    pin(577,0,46,1.6,14,'amber',0,12,.4,density=2)
    # Bolt, hammer, carrier
    part('bolt',(149.25,0,21.95),'Slides +Z 83 mm with the lever, out over the wrist.')
    lathe((0,0,21.95),[(63,6.4),(65,7.6),(182,7.6),(184,6.6),(189,6.6)],'honed',n=32)
    box(146,0,21.95,72,19,7,'honed',1.2)
    for s in SIDES:
        for i in range(5):
            box(116+i*5,s*9.6,21.95,2.4,1,5,'iron',.2,1)
        box(170,s*9.7,24,30,1.2,2,'steel',.3)
    pin(66,0,21.95,8,2.4,'trim',0,32,.4)
    pin(62.6,0,21.95,2.6,3,'steel',0,14,.4)
    part('hammer',(54,0,-2),'Cocked at rest. Falls -36 degrees about X on the shot; the bolt rides it down +28.')
    # (drawn where it strikes, then drawn back to the notch)
    for ob in [plate([(59.4,23.4),(53,23.8),(47,27),(40,29.2),(38.6,26.2),(44.4,22),(47.6,17),(48.6,5),(47,-4),(52,-8.6),
                      (58,-8),(61,-3),(60.2,11)],0,9,'steel',1.2,[slot(54.6,11,4,10)],rounding=2),
               *[box(41+i*2.3,0,28.6-i*.8,1.2,9.6,1.6,'iron',.2,1) for i in range(3)],
               pin(54,0,-2,5.6,13,'iron',1,24,.7)]:
        roll(ob,(54,0,-2),36,'Y')
    part('carrier',(88,0,-8),'Brass carrier: lifts +11 degrees about X to the line of the bore.')
    plate([(82,-13),(92,-14),(180,-13),(188,-8),(188,2),(178,4),(150,-1),(100,-2),(84,-3)],0,17,'brass',1.4,
          [fillet([(100,-5),(140,-4.4),(140,-10),(104,-10.6)],2)],rounding=2.5)
    for s in SIDES:
        plate([(148,-4),(186,-1),(186,7),(178,9.4),(156,5)],s*7.4,3,'brass',.8,rounding=2)
    pin(88,0,-8,5.4,20,'steel',1,22,.7)
    part('gate',(158.16,20.79,7.84),'Loading gate: swings 32 degrees inward about its top edge.')
    plate(slot(159,.4,45,15.2,corner=7.4),20.2,2.6,'brass',.8,[],density=1.8)
    plate(slot(167,.4,23,9.4,corner=4.4),21.4,1.2,'honed',.4)
    for i in range(4):
        box(143+i*3,21.7,.4,1.3,.8,8,'iron',.2,1)
    part('trigger',(67.57,0,-29.29),'Rotate -14 degrees about X to squeeze.')
    plate([(60.9,-27.2),(61.8,-25),(74,-25),(71,-34.5),(70,-40.3),(71.4,-46.8),(76,-54.3),(74.8,-56),(71.2,-55),
           (66,-49.6),(62.4,-42.2),(61.4,-33)],0,7.6,'steel',.9,rounding=1.5)
    ranger_lever()
    # Glass on a riser, its hood round the clear window
    part('optic',(145.54,0,39.03),'Open sight. Slides -Z 3 mm to release the projector.')
    box(170,0,47.4,48,26,8,'iron',1.3)
    for s in SIDES:
        screw(158,s*13.2,47.4,3.4)
        screw(184,s*13.2,47.4,3.4)
    reflex(180,72.5)
    part()
    ranger_stock()


def ranger_lever():
    part('lever',(135.88,0,-33.74),'Throws 61 degrees forward and down about X.')
    # Bracket and guard; the bow behind it, where three fingers sit. Their corners are run out into curves.
    bow = [(133,-25),(142.8,-28.4),(144.4,-33.8),(142.6,-39),(139,-42),(117,-44.4),(111.8,-48),(107.4,-59.2),(97.9,-67),
           (79.1,-71.8),(70.9,-71),(63.4,-67.4),(58.7,-74.6),(52,-78.2),(2.4,-103.6),(-3.8,-104.4),(-9.8,-103.2),(-15,-99.8),
           (-19.5,-93.6),(-21.4,-87.7),(-21,-81.5),(-18.7,-75.8),(-14.5,-71.2),(34.8,-45.2),(43.8,-43.2),(53.8,-39.5),
           (60.2,-28.9),(70.9,-22.9),(89.9,-19.5),(121,-21.8)]
    guard = [(105.2,-50.2),(100.6,-58),(92.5,-62.6),(77.2,-65.9),(67.6,-62.6),(59.4,-44.2),(62.2,-35.6),(69.4,-29.7),
             (86.2,-25.4),(97,-28.6),(102.4,-38)]
    ring = [(54.6,-66.6),(49.8,-73.6),(1,-99),(-3.6,-99.6),(-8,-98.6),(-14.4,-92.8),(-16.5,-87.1),(-16.3,-82.5),
            (-11.7,-75.2),(37,-49.6),(46,-48.2),(51.4,-57)]
    plate(fillet(bow,8,3),0,14,'iron',2,[fillet(guard,12,4),fillet(ring,9,3),
          fillet([(112,-28),(130,-28.6),(126,-38),(112,-39)],2.4)])
    pin(135.88,0,-33.74,6.2,20,'trim',1,24,.7)
    for s in SIDES:
        screw(135.88,s*10,-33.74,4)
        box(107,s*7.4,-43,3.6,1,2.4,'amber',.2,1)
    wrap((48,0,-77.4),(4,0,-100.1),(7.6,2.7),(7.6,2.7),4,1.6,.4)
    part()


def ranger_stock():
    # Tang and wrist: a carbon arm bound in cloth where the hand goes round it
    wrist = sweep([(64,0,-2),(48,0,-9),(28,0,-22),(0,0,-36),(-28,0,-50),(-46,0,-58)],
                  [(14,17),(15.4,21),(16,22.6),(16,23.6),(15.6,26),(15,29)],'carbon',28,square=.62)
    # A channel for the hammer to lie down in under the bolt
    cut(wrist,roll(box(30,0,4,52,11.4,18,'iron',0),(30,0,4),-28,'Y'))
    lip(wrist,.6)
    wrap((21,0,-25.5),(-27,0,-49.5),(16.4,22.8),(16,25.6),5)
    plate([(-36,-20),(-52,-23),(-66,-19),(-84,-6),(-250,-16),(-250,-146),(-234,-144),(-222,-128),(-86,-84),(-44,-98),
           (-34,-88)],0,25,'carbon',2.6,
          [fillet([(-66,-46),(-90,-34),(-226,-39),(-234,-52),(-226,-113),(-90,-71)],8)],rounding=6)
    for s in SIDES:
        plate([(-44,-30),(-64,-29),(-70,-40),(-60,-52),(-72,-68),(-60,-84),(-46,-86)],s*13,3.4,'shell',1.1,
              [slot(-54,-42,8,14),slot(-55,-70,8,16)],rounding=3)
        for x,h in [(-52,-33),(-54,-80),(-78,-22),(-240,-26),(-240,-132)]:
            screw(x,s*(14.4 if x>-70 else 12.6),h,4)
        plate([(-96,-10.4),(-238,-19.2),(-238,-21.6),(-96,-12.8)],s*12.6,1.4,'trim',.4)
        plate([(-96,-80),(-220,-121),(-219,-124),(-96,-83.4)],s*12.6,1.4,'trim',.4)
    # Six rounds in a clip under the comb
    box(-161,0,-39.4,92,15,7,'rubber',1.6)
    for s in SIDES:
        for h in (-52,-66):
            box(-161,s*6.4,h,92,2.6,6,'rubber',1)
    for i in range(6):
        cartridge((-123-i*15.2,0,-37.6),(0,0,-1),48.6,6.3,False)
    for x in (-116,-206):
        box(x,0,-55,3.4,14,30,'iron',1)
    plate([(-100,-9),(-104,-1),(-116,3),(-206,-2),(-220,-8),(-222,-16),(-100,-14)],0,31,'rubber',3.4,rounding=4)
    for i in range(6):
        aim(box(-122-i*15,0,2.2-i*.82,8,24,1.8,'black',.6),(-122-i*15,0,2.2-i*.82),(-1,0,-.055))
    pad(-274,-146,-15,38)


def preview():
    """The draft before any texture: both sides, from ahead, as the player sees it, and the action close to."""
    def quick(name, right, ahead, above, res, focus=None):
        # (the studio is laid out for a finished file: right, ahead, up)
        studio((-ahead,right,above),f'{asset}_p_{name}.png',res,
               (focus[1],-focus[0],*focus[2:]) if focus else None,samples=4)
    quick('left',-1,.04,.075,(1700,600))
    quick('right',1,.055,.09,(1700,600))
    quick('front',-.70,.72,.46,(1700,900))
    quick('player',-.52,-.80,.46,(1700,1000))
    quick('detail',-.88,-.40,.42,(1500,900),FOCUS[asset])


# Camera of the close look: forward, right, up of its centre and its width in metres
FOCUS = {'merlin': (112,-14,72,.31), 'kestrel': (150,-14,70,.36), 'acor': (130,14,20,.27)}


def render():
    for finish in ['carbon','gilt','ember','carbon_lod','carbon_far']:
        for obj in list(scene.objects):
            if obj.type in ('MESH','EMPTY'):
                bpy.data.objects.remove(obj,do_unlink=True)
        bpy.ops.import_scene.gltf(filepath=str(out/(asset+'_'+finish+'.glb')))
        if finish.startswith('carbon_'):
            studio((-1,-.04,.075),asset+finish[6:]+'.png',(1200,490),samples=7)
        elif finish == 'carbon':
            studio((1,.055,.09),asset+'_right.png',(1920,780),samples=9)
            studio((-1,-.04,.075),asset+'_left.png',(1920,780),samples=9)
            studio((.78,.74,.38),asset+'_three_quarter.png',(1920,980),samples=11)
            studio((.88,.48,.30) if asset == 'acor' else (-.88,.40,.34),asset+'_detail.png',(1560,960),FOCUS[asset],samples=12)
        else:
            studio((1,.17,.22),asset+'_'+finish+'.png',(1280,540),samples=7)


if mode == 'render':
    render()
elif mode == 'far':
    write_far(json.loads((out/(asset+'_carbon.json')).read_text()))
else:
    globals()[asset]()
    g = gather(entries)
    print('TRIS',asset,g.tri_count(),{k:int((g.lt[g.part==i]-2).sum()) for i,k in enumerate(g.parts)})
    heavy = np.bincount(g.src,weights=g.lt-2)
    print('HEAVY',[(entries[i][0].name,int(heavy[i]),tuple(int(v) for v in np.round(np.mean([entries[i][0].matrix_world @ v.co for v in entries[i][0].data.vertices],0)*1000)))
                   for i in np.argsort(-heavy)[:16]])
    if mode == 'preview':
        preview()
    else:
        bake(g)
        meta = json.loads((work/'meta.json').read_text())
        meta['source'] = 'weapons_v4a.py'
        for pane in PANES.values():                         # (glass is no moving part: nothing looks it up)
            meta['parts'].pop(pane,None)
        (work/'meta.json').write_text(json.dumps(meta,indent=1))
